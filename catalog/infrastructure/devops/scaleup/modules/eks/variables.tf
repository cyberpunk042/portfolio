variable "admin_principal_arns" {
  description = "IAM principals with cluster-admin access (the Terraform apply role of this environment, break-glass roles). Nobody else."
  type        = list(string)
}

variable "deletion_protection" {
  description = "Refuse cluster deletion through the EKS API (production)."
  type        = bool
}

variable "deployers" {
  description = "Deploy identities (AmazonEKSEditPolicy, namespace scope), keyed by a static name: the principal ARN may be unknown until apply, a for_each key may not."
  type = map(object({
    principal_arn = string
    namespaces    = list(string)
  }))
}

variable "kms_key_arn" {
  description = "Platform KMS key: envelope encryption of Kubernetes secrets and of the control-plane log group."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes minor version. Choose one in EKS standard support; upgrade staging first."
  type        = string

  validation {
    condition     = can(regex("^1\\.[0-9]{2}$", var.kubernetes_version))
    error_message = "kubernetes_version is a minor version such as \"1.36\"."
  }
}

variable "log_retention_days" {
  description = "Retention of the control-plane logs (api, audit, authenticator)."
  type        = number
  default     = 90
}

variable "name" {
  description = "Cluster name (EKS_CLUSTER)."
  type        = string
}

variable "permissions_boundary_arn" {
  description = "Platform permissions boundary for the roles this module creates."
  type        = string
}

variable "public_access_cidrs" {
  description = "Networks allowed to reach the public API endpoint. GitHub-hosted runners have no fixed range; restrict this when CI runs from known addresses."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "subnet_ids" {
  description = "Private subnets for the control-plane ENIs and the nodes."
  type        = list(string)
}

variable "viewer_principal_arns" {
  description = "IAM principals with read access to the cluster, Secrets excepted (the Terraform plan role)."
  type        = list(string)
  default     = []
}
