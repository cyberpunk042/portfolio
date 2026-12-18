# -----------------------------------------------------------------------------
# The ml VPC exists for one path: MLflow (Cloud Run, Direct VPC egress) to its
# database (Cloud SQL, private IP only). No NAT, no other workload.
# -----------------------------------------------------------------------------
module "network" {
  source = "../../modules/network"

  project_id  = local.ml
  region      = local.region
  name        = "ml"
  subnet_cidr = var.network.subnet_cidr
}

# Private services access: a range of this VPC that Google's service
# producer network (where Cloud SQL runs) is peered into.
resource "google_compute_global_address" "services" {
  name          = "google-managed-services"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  address       = var.network.services_range_start
  prefix_length = var.network.services_range_size
  network       = module.network.network.id
}

resource "google_service_networking_connection" "services" {
  network                 = module.network.network.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.services.name]

  # Removing the peering would cut MLflow from its database; abandon it
  # instead if this root is ever destroyed.
  deletion_policy = "ABANDON"
}
