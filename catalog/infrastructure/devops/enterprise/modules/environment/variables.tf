variable "argocd_private_endpoint" {
  description = "Serve the Argo CD UI and API through a VPC endpoint only. Operators then need a network path into the VPC (VPN, Direct Connect); false keeps the public endpoint, behind Identity Center sign-in."
  type        = bool
  default     = true
}

variable "argocd_rbac" {
  description = "Identity Center groups (or users) mapped to Argo CD's global roles. VIEWER and EDITOR see Applications only through project roles (gitops root)."
  type = list(object({
    role = string
    identities = list(object({
      id   = string
      type = string
    }))
  }))

  validation {
    condition = alltrue([
      for m in var.argocd_rbac : contains(["ADMIN", "EDITOR", "VIEWER"], m.role) && alltrue([for i in m.identities : contains(["SSO_USER", "SSO_GROUP"], i.type)])
    ])
    error_message = "Roles are ADMIN, EDITOR or VIEWER; identities are SSO_USER or SSO_GROUP."
  }

  validation {
    condition     = length([for m in var.argocd_rbac : m if m.role == "ADMIN"]) > 0
    error_message = "Map at least one identity to ADMIN: nobody else can manage Argo CD's settings."
  }
}

variable "break_glass_role_arns" {
  description = "Roles with cluster-admin besides Terraform: the incident role of the platform team, assumed through Identity Center. Keep the list short; every use is in CloudTrail and the audit log."
  type        = list(string)
  default     = []
}

variable "deletion_protection" {
  description = "Refuse deletion of the cluster through the EKS API."
  type        = bool
}

variable "identity_center" {
  description = "The organisation's IAM Identity Center instance: Argo CD signs users in through it."
  type = object({
    instance_arn = string
    region       = string
  })

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:sso:::instance/ssoins-[0-9a-f]{16}$", var.identity_center.instance_arn))
    error_message = "instance_arn is an arn:aws:sso:::instance/ssoins-... ARN (aws sso-admin list-instances)."
  }
}

variable "infra_repository" {
  description = "This infrastructure repository: the runner takes its jobs, and only its jobs."
  type = object({
    owner = string
    name  = string
  })
}

variable "kubernetes_version" {
  description = "Kubernetes minor version of the cluster."
  type        = string
}

variable "log_retention_days" {
  description = "Retention of every log group of the platform. One year: evidence for change and access reviews."
  type        = number
  default     = 365

  validation {
    condition     = var.log_retention_days >= 365
    error_message = "Keep platform logs at least a year."
  }
}

variable "environment" {
  description = "staging or production. Names the cluster (platform-<environment>), the Argo CD capability role that bootstrap lets the apply role pass (platform-<environment>-argocd) and the application namespaces (<service>-<environment>)."
  type        = string

  validation {
    condition     = contains(["staging", "production"], var.environment)
    error_message = "environment is staging or production."
  }
}

variable "services" {
  description = "The application's services (services.yaml)."
  type        = list(string)
}

variable "single_nat_gateway" {
  description = "One NAT gateway for all zones (staging) or one per zone (production)."
  type        = bool
}

variable "vpc_cidr" {
  description = "VPC CIDR of this environment; distinct per environment so they can be peered later."
  type        = string
}
