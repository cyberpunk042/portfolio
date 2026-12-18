output "cluster" {
  description = "Name and DNS endpoint of the training cluster (training/runners connects to it)."
  value = {
    name         = module.cluster.name
    dns_endpoint = module.cluster.dns_endpoint
  }
}
