variable "project_id" {
  description = "Project the network belongs to."
  type        = string
}

variable "region" {
  description = "Region of the subnet, the router and the NAT gateway."
  type        = string
}

variable "name" {
  description = "Name of the VPC; the subnet, router and NAT gateway are named after it."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,40}$", var.name))
    error_message = "Lowercase letters, digits and hyphens, starting with a letter, at most 41 characters."
  }
}

variable "subnet_cidr" {
  description = "Primary range of the subnet: node addresses (GKE) or Cloud Run instance addresses (Direct VPC egress)."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.subnet_cidr))
    error_message = "A CIDR block, e.g. 10.10.0.0/20."
  }
}

variable "secondary_ranges" {
  description = "Secondary ranges of the subnet, by name: a GKE cluster's Pod and Service ranges. Empty for a subnet without them."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for cidr in values(var.secondary_ranges) : can(cidrnetmask(cidr))])
    error_message = "Every secondary range is a CIDR block."
  }
}

variable "nat" {
  description = "Create a Cloud NAT gateway: outbound internet for addresses without an external IP (private nodes reaching GitHub, for example). Google APIs never need it: the subnet has Private Google Access."
  type        = bool
  default     = false
}
