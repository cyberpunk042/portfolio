variable "admin_principal_arns" {
  description = "IAM principals with cluster-admin access (the Terraform apply role of this environment, break-glass roles). Nobody else."
  type        = list(string)
}

variable "api_client_security_group_ids" {
  description = "Security groups allowed to reach the private API endpoint on 443, keyed by a static name (the in-VPC runner)."
  type        = map(string)
  default     = {}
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
  description = "Retention of the control-plane logs. One year: the audit log is evidence for change and access reviews."
  type        = number
  default     = 365
}

variable "name" {
  description = "Cluster name (EKS_CLUSTER)."
  type        = string
}

variable "permissions_boundary_arn" {
  description = "Platform permissions boundary for the roles this module creates."
  type        = string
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

variable "viewer_secret_namespaces" {
  description = "Namespaces in which viewers may also read Secrets (AmazonEKSAdminViewPolicy, namespace scope). Only namespaces whose Secrets hold no credential."
  type        = list(string)
  default     = []
}
