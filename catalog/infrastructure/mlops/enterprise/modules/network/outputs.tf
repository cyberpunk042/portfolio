output "network" {
  description = "The VPC: id and self link."
  value = {
    id        = google_compute_network.this.id
    self_link = google_compute_network.this.self_link
    name      = google_compute_network.this.name
  }
}

output "subnetwork" {
  description = "The subnet: id, self link and name."
  value = {
    id        = google_compute_subnetwork.this.id
    self_link = google_compute_subnetwork.this.self_link
    name      = google_compute_subnetwork.this.name
  }
}

output "secondary_range_names" {
  description = "Names of the subnet's secondary ranges."
  value       = sort(keys(var.secondary_ranges))
}
