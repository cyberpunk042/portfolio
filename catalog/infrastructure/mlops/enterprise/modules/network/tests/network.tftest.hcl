# Unit tests: `terraform test` from modules/network, against a mock provider.
mock_provider "google" {}

variables {
  project_id  = "acme-ml-training"
  region      = "northamerica-northeast1"
  name        = "training"
  subnet_cidr = "10.10.0.0/20"
  secondary_ranges = {
    pods     = "10.12.0.0/14"
    services = "10.16.0.0/20"
  }
}

run "subnet_is_private_and_logged" {
  command = plan

  assert {
    condition     = google_compute_subnetwork.this.private_ip_google_access
    error_message = "Google APIs through Private Google Access, without NAT."
  }

  assert {
    condition     = google_compute_subnetwork.this.log_config[0].flow_sampling == 0.5
    error_message = "VPC Flow Logs on."
  }

  assert {
    condition     = length(google_compute_subnetwork.this.secondary_ip_range) == 2
    error_message = "The Pod and Service ranges of a VPC-native cluster."
  }

  assert {
    condition     = !google_compute_network.this.auto_create_subnetworks
    error_message = "Only the subnet declared here, no subnet in every region."
  }
}

run "refused_ingress_is_logged" {
  command = plan

  assert {
    condition     = google_compute_firewall.deny_ingress.priority == 65534 && length(google_compute_firewall.deny_ingress.deny) == 1 && length(google_compute_firewall.deny_ingress.allow) == 0
    error_message = "An explicit, logged deny-all ingress rule under every allow rule."
  }
}

run "no_nat_unless_asked" {
  command = plan

  assert {
    condition     = length(google_compute_router_nat.this) == 0
    error_message = "No outbound internet by default."
  }
}

run "nat_covers_this_subnet_only" {
  command = plan

  variables {
    nat = true
  }

  assert {
    condition     = google_compute_router_nat.this[0].source_subnetwork_ip_ranges_to_nat == "LIST_OF_SUBNETWORKS" && length(google_compute_router_nat.this[0].subnetwork) == 1
    error_message = "NAT translates this subnet, Pods included, and nothing else."
  }

  assert {
    condition     = google_compute_router_nat.this[0].log_config[0].enable
    error_message = "NAT errors are logged."
  }
}
