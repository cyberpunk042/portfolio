output "cluster" {
  description = "Name and DNS endpoint of the serving cluster (serving/platform connects to it)."
  value = {
    name         = module.cluster.name
    dns_endpoint = module.cluster.dns_endpoint
  }
}
