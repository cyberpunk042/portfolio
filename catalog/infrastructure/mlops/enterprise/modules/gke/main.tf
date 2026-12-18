# -----------------------------------------------------------------------------
# A private, regional GKE Standard cluster.
#
#   control plane   reached only through its DNS-based endpoint, which
#                   checks the caller's IAM before anything reaches the
#                   Kubernetes API; the IP-based endpoints are disabled.
#                   Google's recommendation for control-plane access.
#   nodes           no external IP; Google APIs through Private Google
#                   Access, the internet (GitHub) through Cloud NAT
#   identity        Workload Identity Federation for GKE: a Pod is its
#                   Kubernetes service account, never the node's identity
#   data at rest    Secrets in etcd and boot disks under the project's key
# -----------------------------------------------------------------------------
# Accepted: authorized networks are an allowlist for the IP-based endpoints
# (GKE docs, "About network isolation"), which this cluster disables. Every
# request comes through the DNS-based endpoint, authorized by IAM. The same
# decision is the CKV_GCP_20 skip below.
#trivy:ignore:GCP-0061
resource "google_container_cluster" "this" {
  #checkov:skip=CKV_GCP_20:Master authorized networks restrict the IP-based endpoints, which are disabled here (ip_endpoints_config). The DNS-based endpoint authorizes every request with IAM; VPC Service Controls is the network-level control for it (README §9).
  #checkov:skip=CKV_GCP_12:Network policy is enforced by GKE Dataplane V2 (datapath_provider = ADVANCED_DATAPATH); the network_policy block configures the older Calico add-on, which GKE refuses together with Dataplane V2.
  #checkov:skip=CKV_GCP_69:The GKE metadata server is set on every node pool (workload_metadata_config, GKE_METADATA), where it takes effect; the cluster has no default node pool for a cluster-level node_config to apply to. modules/gke/tests asserts it.
  #checkov:skip=CKV_GCP_65:No Kubernetes RBAC binding to a person or group exists: people reach the clusters through IAM roles on the project, managed by the organisation. Google Groups for RBAC is the setting to add with the first group binding.
  #checkov:skip=CKV_GCP_66:Binary Authorization with an allow-all policy would be a control in name only. Images are pinned by digest in Git, and the serving images are verified (signature and provenance) by the pipeline before they are built; an attestation-enforcing policy is listed in README §9.
  project  = var.project_id
  name     = var.name
  location = var.region

  # On the cluster's Compute Engine resources too (nodes, disks), for cost
  # and inventory; the provider's default labels add stack and root.
  resource_labels = {
    cluster = var.name
  }

  # No default node pool: the pools below are the cluster's only nodes.
  # (initial_node_count and node_config omitted, min_master_version >= 1.36.)
  min_master_version = var.min_master_version

  deletion_protection = true

  network         = var.network.network
  subnetwork      = var.network.subnetwork
  networking_mode = "VPC_NATIVE"

  ip_allocation_policy {
    cluster_secondary_range_name  = var.network.pods_range
    services_secondary_range_name = var.network.services_range
  }

  # GKE Dataplane V2 (eBPF): Kubernetes NetworkPolicy is enforced without a
  # separate add-on, and policy decisions can be logged.
  datapath_provider = "ADVANCED_DATAPATH"

  # Pod-to-Pod traffic on the same node goes through the VPC too, so flow
  # logs and firewall rules see it: in the training cluster, that is code
  # from pull requests talking to whatever runs beside it.
  enable_intranode_visibility = true

  private_cluster_config {
    enable_private_nodes = true
  }

  control_plane_endpoints_config {
    dns_endpoint_config {
      # Callers outside the VPC (GitHub-hosted runners applying this stack,
      # an administrator) reach the API here, with a Google OAuth token:
      # no IAM permission, no request.
      allow_external_traffic    = true
      enable_k8s_tokens_via_dns = true
      enable_k8s_certs_via_dns  = false
    }
    ip_endpoints_config {
      enabled = false
    }
  }

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  database_encryption {
    state    = "ENCRYPTED"
    key_name = var.kms_key
  }

  release_channel {
    channel = var.release_channel
  }

  # Secret Manager in the cluster: the CSI add-on (secrets mounted as files,
  # Google's recommended way) and synchronisation into Kubernetes Secrets,
  # for software that only reads those (the runner controller). Rotation
  # picks up a new secret version within two minutes.
  secret_manager_config {
    enabled = true
    rotation_config {
      enabled           = true
      rotation_interval = "120s"
    }
  }

  secret_sync_config {
    enabled = true
    rotation_config {
      enabled           = true
      rotation_interval = "120s"
    }
  }

  # Unauthenticated requests reach health checks only, and no RoleBinding
  # may grant anything to all authenticated users or to anonymous ones.
  anonymous_authentication_config {
    mode = "LIMITED"
  }

  rbac_binding_config {
    enable_insecure_binding_system_authenticated   = false
    enable_insecure_binding_system_unauthenticated = false
  }

  enable_legacy_abac = false

  # No client certificate is issued; IAM is the only way in.
  master_auth {
    client_certificate_config {
      issue_client_certificate = false
    }
  }

  security_posture_config {
    mode               = "BASIC"
    vulnerability_mode = "VULNERABILITY_BASIC"
  }

  logging_config {
    enable_components = ["SYSTEM_COMPONENTS", "WORKLOADS", "APISERVER"]
  }

  monitoring_config {
    enable_components = ["SYSTEM_COMPONENTS"]

    managed_prometheus {
      enabled = true
    }
  }

  node_pool_defaults {
    node_config_defaults {
      insecure_kubelet_readonly_port_enabled = "FALSE"
    }
  }

  maintenance_policy {
    recurring_window {
      start_time = var.maintenance_window.start_time
      end_time   = var.maintenance_window.end_time
      recurrence = var.maintenance_window.recurrence
    }
  }

  lifecycle {
    # The release channel upgrades the control plane; Terraform must not
    # try to bring it back to the creation floor.
    ignore_changes = [min_master_version]
  }
}

resource "google_container_node_pool" "this" {
  for_each = var.node_pools

  project  = var.project_id
  name     = each.key
  cluster  = google_container_cluster.this.id
  location = var.region

  node_locations = each.value.zones

  # Totals across the region's zones. ANY lets the autoscaler take capacity
  # where it exists, which matters for scarce accelerators.
  autoscaling {
    total_min_node_count = each.value.min_nodes
    total_max_node_count = each.value.max_nodes
    location_policy      = each.value.gpu == null ? "BALANCED" : "ANY"
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  upgrade_settings {
    strategy        = "SURGE"
    max_surge       = 1
    max_unavailable = 0
  }

  node_config {
    machine_type = each.value.machine_type
    image_type   = "COS_CONTAINERD"
    disk_type    = "pd-balanced"
    disk_size_gb = each.value.disk_size_gb

    boot_disk_kms_key = var.kms_key

    service_account = var.node_service_account
    # The account's roles decide what the node may do; the scope does not
    # restrict it further (Google's recommendation).
    oauth_scopes = ["https://www.googleapis.com/auth/cloud-platform"]

    # Pods see the GKE metadata server: their own identity, never the
    # node's, and no instance attributes.
    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }

    metadata = {
      disable-legacy-endpoints = "true"
    }

    labels = merge(each.value.labels, { "pool" = each.key })

    dynamic "taint" {
      for_each = each.value.taints
      content {
        key    = taint.value.key
        value  = taint.value.value
        effect = taint.value.effect
      }
    }

    dynamic "guest_accelerator" {
      for_each = each.value.gpu == null ? [] : [each.value.gpu]
      content {
        type  = guest_accelerator.value.type
        count = guest_accelerator.value.count

        # GKE installs the driver; LATEST follows the node version.
        gpu_driver_installation_config {
          gpu_driver_version = "LATEST"
        }
      }
    }
  }

  lifecycle {
    # The autoscaler owns the node count.
    ignore_changes = [initial_node_count]
  }
}
