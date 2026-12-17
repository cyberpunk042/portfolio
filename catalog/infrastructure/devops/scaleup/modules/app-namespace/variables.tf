variable "name" {
  description = "Namespace name; the deploy role's access entry is scoped to it."
  type        = string
  default     = "app"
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
