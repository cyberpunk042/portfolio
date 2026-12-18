# Unit tests: `terraform test` from modules/gke, against a mock provider.
mock_provider "google" {
  mock_resource "google_container_cluster" {
    defaults = {
      id = "projects/acme-ml-training/locations/northamerica-northeast1/clusters/training"
    }
  }
}

variables {
  project_id = "acme-ml-training"
  region     = "northamerica-northeast1"
  name       = "training"
  network = {
    network        = "projects/acme-ml-training/global/networks/training"
    subnetwork     = "projects/acme-ml-training/regions/northamerica-northeast1/subnetworks/training"
    pods_range     = "pods"
    services_range = "services"
  }
  kms_key              = "projects/acme-ml-security/locations/northamerica-northeast1/keyRings/mlops/cryptoKeys/training"
  node_service_account = "gke-nodes@acme-ml-training.iam.gserviceaccount.com"
  node_pools = {
    system = { machine_type = "e2-standard-4", min_nodes = 1, max_nodes = 3 }
    gpu = {
      machine_type = "g2-standard-8"
      min_nodes    = 0
      max_nodes    = 4
      gpu          = { type = "nvidia-l4", count = 1 }
    }
  }
}

run "control_plane_is_reached_through_dns_and_iam_only" {
  command = plan

  assert {
    condition     = !google_container_cluster.this.control_plane_endpoints_config[0].ip_endpoints_config[0].enabled
    error_message = "No IP-based endpoint, public or private."
  }

  assert {
    condition = (
      google_container_cluster.this.control_plane_endpoints_config[0].dns_endpoint_config[0].enable_k8s_tokens_via_dns &&
      !google_container_cluster.this.control_plane_endpoints_config[0].dns_endpoint_config[0].enable_k8s_certs_via_dns
    )
    error_message = "Google OAuth tokens through the DNS endpoint; no client certificates."
  }

  assert {
    condition     = google_container_cluster.this.private_cluster_config[0].enable_private_nodes
    error_message = "Nodes have no external IP."
  }
}

run "secrets_and_disks_use_the_project_key" {
  command = plan

  assert {
    condition = (
      google_container_cluster.this.database_encryption[0].state == "ENCRYPTED" &&
      google_container_cluster.this.database_encryption[0].key_name == var.kms_key
    )
    error_message = "Kubernetes Secrets are encrypted in etcd with the cluster's key."
  }

  assert {
    condition     = alltrue([for p in google_container_node_pool.this : p.node_config[0].boot_disk_kms_key == var.kms_key])
    error_message = "Every node's boot disk uses the cluster's key."
  }
}

run "pods_never_get_the_node_identity" {
  command = plan

  assert {
    condition     = google_container_cluster.this.workload_identity_config[0].workload_pool == "acme-ml-training.svc.id.goog"
    error_message = "Workload Identity Federation for GKE, in the project's pool."
  }

  assert {
    condition     = alltrue([for p in google_container_node_pool.this : p.node_config[0].workload_metadata_config[0].mode == "GKE_METADATA" && p.node_config[0].service_account == var.node_service_account])
    error_message = "GKE metadata server on every pool, nodes run as the dedicated account."
  }
}

run "hardening" {
  command = plan

  assert {
    condition = (
      google_container_cluster.this.anonymous_authentication_config[0].mode == "LIMITED" &&
      !google_container_cluster.this.rbac_binding_config[0].enable_insecure_binding_system_authenticated &&
      !google_container_cluster.this.rbac_binding_config[0].enable_insecure_binding_system_unauthenticated &&
      !google_container_cluster.this.enable_legacy_abac
    )
    error_message = "No anonymous API access beyond health checks, no bindings to every user, no ABAC."
  }

  assert {
    condition     = alltrue([for p in google_container_node_pool.this : p.node_config[0].shielded_instance_config[0].enable_secure_boot])
    error_message = "Secure Boot on every node."
  }

  assert {
    condition     = google_container_cluster.this.datapath_provider == "ADVANCED_DATAPATH" && google_container_cluster.this.enable_intranode_visibility && google_container_cluster.this.deletion_protection
    error_message = "Dataplane V2 (NetworkPolicy enforced), intranode visibility, deletion protection."
  }

  assert {
    condition     = google_container_cluster.this.secret_sync_config[0].enabled && google_container_cluster.this.secret_manager_config[0].enabled
    error_message = "Secret Manager is reachable from the cluster: mounted and synchronised."
  }
}

run "gpu_pool_scales_to_zero_with_a_managed_driver" {
  command = plan

  assert {
    condition     = google_container_node_pool.this["gpu"].autoscaling[0].total_min_node_count == 0 && google_container_node_pool.this["gpu"].autoscaling[0].location_policy == "ANY"
    error_message = "No GPU node runs without a job; capacity is taken in any zone that has it."
  }

  assert {
    condition     = google_container_node_pool.this["gpu"].node_config[0].guest_accelerator[0].gpu_driver_installation_config[0].gpu_driver_version == "LATEST"
    error_message = "GKE installs the NVIDIA driver."
  }

  assert {
    condition     = length(google_container_node_pool.this["system"].node_config[0].guest_accelerator) == 0
    error_message = "The system pool has no accelerator."
  }
}

run "a_system_pool_is_required" {
  command = plan

  variables {
    node_pools = {
      gpu = { machine_type = "g2-standard-8", min_nodes = 0, max_nodes = 4, gpu = { type = "nvidia-l4", count = 1 } }
    }
  }

  expect_failures = [var.node_pools]
}
