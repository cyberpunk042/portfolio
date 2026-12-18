# -----------------------------------------------------------------------------
# One VPC, one regional subnet, and optionally a NAT gateway. No external IP
# is ever attached by this stack: nodes are private, and Google APIs are
# reached through Private Google Access, without leaving Google's network.
# -----------------------------------------------------------------------------
resource "google_compute_network" "this" {
  project                 = var.project_id
  name                    = var.name
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

resource "google_compute_subnetwork" "this" {
  project       = var.project_id
  name          = var.name
  region        = var.region
  network       = google_compute_network.this.id
  ip_cidr_range = var.subnet_cidr

  private_ip_google_access = true

  dynamic "secondary_ip_range" {
    for_each = var.secondary_ranges
    content {
      range_name    = secondary_ip_range.key
      ip_cidr_range = secondary_ip_range.value
    }
  }

  # VPC Flow Logs: a record of every flow, for investigations. Sampled at
  # half, aggregated every five seconds: the documented middle ground
  # between visibility and Cloud Logging volume.
  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# VPC networks deny ingress by default, but that implied rule cannot log.
# This one says the same thing at the lowest priority, and records every
# refused connection. GKE adds the allow rules it needs above it.
#
# Accepted: GCP-0074 reads the port range of the rule without its action;
# this rule denies every port, it allows none.
#trivy:ignore:GCP-0074
resource "google_compute_firewall" "deny_ingress" {
  project   = var.project_id
  name      = "${var.name}-deny-all-ingress"
  network   = google_compute_network.this.id
  direction = "INGRESS"
  priority  = 65534

  source_ranges = ["0.0.0.0/0"]

  deny {
    protocol = "all"
  }

  log_config {
    metadata = "INCLUDE_ALL_METADATA"
  }
}

resource "google_compute_router" "this" {
  count = var.nat ? 1 : 0

  project = var.project_id
  name    = var.name
  region  = var.region
  network = google_compute_network.this.id
}

resource "google_compute_router_nat" "this" {
  count = var.nat ? 1 : 0

  project = var.project_id
  name    = var.name
  region  = var.region
  router  = google_compute_router.this[0].name

  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  # This subnet only, Pods included: runners and controllers in Pods call
  # GitHub; nothing else in the VPC is translated.
  subnetwork {
    name                    = google_compute_subnetwork.this.id
    source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
  }

  # Many Pods behind few nodes open many connections to the same GitHub
  # endpoints: ports are allocated to each node as it needs them.
  enable_dynamic_port_allocation = true
  min_ports_per_vm               = 64
  max_ports_per_vm               = 4096

  log_config {
    enable = true
    filter = "ERRORS_ONLY" # dropped connections: the signal that ports ran out
  }
}
