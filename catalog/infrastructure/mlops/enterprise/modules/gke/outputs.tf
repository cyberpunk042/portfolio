output "name" {
  description = "Cluster name."
  value       = google_container_cluster.this.name
}

output "id" {
  description = "Cluster resource ID."
  value       = google_container_cluster.this.id
}

output "dns_endpoint" {
  description = "Host name of the DNS-based control-plane endpoint: https://<this> with a Google OAuth token, verified against public CAs."
  value       = google_container_cluster.this.control_plane_endpoints_config[0].dns_endpoint_config[0].endpoint
}

output "workload_pool" {
  description = "Workload Identity pool of the cluster's project: Kubernetes service accounts are principal://iam.googleapis.com/projects/<number>/locations/global/workloadIdentityPools/<this>/subject/ns/<ns>/sa/<name>."
  value       = google_container_cluster.this.workload_identity_config[0].workload_pool
}

output "node_pools" {
  description = "Node pool names."
  value       = sort(keys(google_container_node_pool.this))
}
