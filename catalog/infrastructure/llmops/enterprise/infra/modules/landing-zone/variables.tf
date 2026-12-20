variable "environment" {
  description = "Which environment's subscription this is."
  type        = string

  validation {
    condition     = contains(["staging", "production"], var.environment)
    error_message = "environment must be \"staging\" or \"production\"."
  }
}

variable "name" {
  description = "The bootstrap's short name."
  type        = string
}

variable "unique_suffix" {
  description = "The bootstrap's suffix for globally unique names."
  type        = string
}

variable "location" {
  description = "Azure region of the network, the runners and every service of the environment."
  type        = string
}

variable "address_space" {
  description = <<-EOT
    The environment's virtual network, a /22 (1,024 addresses) that overlaps
    no other network you will peer or connect. It is split into:
      snet-apps       /24  Container Apps environment (workload profiles)
      snet-runners    /24  GitHub-hosted runners (one address per running job)
      snet-endpoints  /25  private endpoints
      snet-gateway    /25  API Management v2 outbound integration
    and 256 addresses left for later.
  EOT
  type        = string

  validation {
    condition     = can(cidrhost(var.address_space, 0)) && endswith(var.address_space, "/22")
    error_message = "address_space must be an IPv4 /22, e.g. 10.40.0.0/22."
  }
}

variable "github_business_id" {
  description = "The GitHub organisation's databaseId: GitHub's network settings resource is tied to it (README §6.3)."
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.github_business_id))
    error_message = "github_business_id is the numeric databaseId of the organisation."
  }
}

variable "registry_id" {
  description = "The shared container registry: it gets a private endpoint in this network."
  type        = string
}

variable "identities" {
  description = "Principal IDs of the Terraform identities this subscription grants roles to."
  type = object({
    tf_plan  = string
    tf_apply = string
  })
}

variable "role_assignment_condition" {
  description = "The condition that limits which roles tf-apply may grant (bootstrap iam.tf)."
  type        = string
}

variable "deny_policies" {
  description = <<-EOT
    Assign the built-in policies that refuse, in this subscription, any AI
    Services or Search resource with public network access or keys, and any
    Container Apps environment outside a virtual network (policy.tf). Turn
    off only in a subscription you share with workloads that need them.
  EOT
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags added to every resource that supports them."
  type        = map(string)
  default     = {}
}
