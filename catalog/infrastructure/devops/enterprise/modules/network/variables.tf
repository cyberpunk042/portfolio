variable "availability_zone_ids" {
  description = "Three availability zone IDs (not names) of the region. Default: ca-central-1."
  type        = list(string)
  default     = ["cac1-az1", "cac1-az2", "cac1-az4"]

  validation {
    condition     = length(var.availability_zone_ids) == 3 && length(distinct(var.availability_zone_ids)) == 3
    error_message = "Give three distinct zone IDs."
  }
}

variable "cidr_block" {
  description = "VPC CIDR. A /16 leaves room for three /20 private and three /24 public subnets and future growth."
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.cidr_block, 0)) && tonumber(split("/", var.cidr_block)[1]) <= 16
    error_message = "cidr_block must be a valid CIDR of /16 or larger."
  }
}

variable "cluster_name" {
  description = "EKS cluster that will use the subnets; tagged so its load balancers find them."
  type        = string
}

variable "flow_log_retention_days" {
  description = "Retention of the VPC flow logs. One year, for incident investigation."
  type        = number
  default     = 365
}

variable "kms_key_arn" {
  description = "KMS key that encrypts the flow-log group."
  type        = string
}

variable "name" {
  description = "Name prefix for every resource."
  type        = string
}

variable "single_nat_gateway" {
  description = "One NAT gateway for all zones (cheaper; staging) or one per zone (an AZ outage does not cut egress; production)."
  type        = bool
}

variable "permissions_boundary_arn" {
  description = "Platform permissions boundary for the roles this module creates."
  type        = string
}
