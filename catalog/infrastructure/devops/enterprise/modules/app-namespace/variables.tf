variable "name" {
  description = "Namespace name, <service>-<env>; Argo CD's access policy is scoped to it."
  type        = string
}

variable "quota" {
  description = "ResourceQuota `hard` values: the namespace's share of the cluster."
  type        = map(string)
  default = {
    "requests.cpu"    = "4"
    "requests.memory" = "8Gi"
    "limits.memory"   = "16Gi"
    "pods"            = "50"
  }
}
