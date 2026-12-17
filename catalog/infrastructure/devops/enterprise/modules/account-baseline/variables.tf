variable "github_connection" {
  description = "Create the CodeConnections connection to GitHub used by the account's in-VPC runner and by Argo CD. Its handshake is done once by an administrator in the console (README §6.3)."
  type        = bool
  default     = false
}

variable "hub_apply_role_arn" {
  description = "The hub role (shared-services account) that alone may assume this account's terraform-apply role."
  type        = string

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/terraform/hub-apply-[a-z]+$", var.hub_apply_role_arn))
    error_message = "hub_apply_role_arn is a /terraform/hub-apply-<scope> role ARN."
  }
}

variable "hub_plan_role_arn" {
  description = "The hub role (shared-services account) that alone may assume this account's terraform-plan role."
  type        = string

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/terraform/hub-plan$", var.hub_plan_role_arn))
    error_message = "hub_plan_role_arn is the /terraform/hub-plan role ARN."
  }
}

variable "pass_role_services" {
  description = "Services the apply role may pass /platform/ roles to (iam:PassedToService)."
  type        = list(string)
  default     = []
}

variable "pass_role_unconditioned" {
  description = "Role names under /platform/ the apply role may pass without a service condition: for services whose iam:PassedToService value is not documented (the EKS Argo CD capability role). Exact names, no wildcard."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for n in var.pass_role_unconditioned : can(regex("^[A-Za-z0-9+=,.@_-]+$", n))])
    error_message = "Give exact role names."
  }
}

variable "scope" {
  description = "What this account holds: shared, staging or production. Names the GitHub environment (infra-<scope>) and the hub role allowed in."
  type        = string

  validation {
    condition     = contains(["shared", "staging", "production"], var.scope)
    error_message = "scope is shared, staging or production."
  }
}

variable "state_bucket" {
  description = "Name of the account's state bucket, created by hand before the first apply and imported by the calling root (README §6.1)."
  type        = string
}
