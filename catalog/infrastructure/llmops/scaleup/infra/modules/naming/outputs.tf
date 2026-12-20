output "state_resource_group" {
  description = "Resource group of the Terraform state (created by hand, README §6.1)."
  value       = "rg-${var.name}-tfstate"
}

output "state_workspace" {
  description = "Log Analytics workspace that holds the Terraform state's access logs (bootstrap)."
  value       = "log-${var.name}-tfstate"
}

output "shared_resource_group" {
  description = "Resource group of what both environments share: the identities and the registry."
  value       = "rg-${var.name}-shared"
}

output "registry" {
  description = "Container registry name (globally unique, letters and digits only)."
  value       = "cr${var.name}${var.unique_suffix}"
}

output "tf_plan_identity" {
  description = "Name of the read-only Terraform identity."
  value       = "id-${var.name}-tf-plan"
}

output "deployments" {
  description = "Model deployment names, the same in both environments: the pipeline's variables name them, the environment module creates them."
  value = {
    chat      = "chat"
    embedding = "embedding"
    judge     = "judge"
  }
}

output "environments" {
  description = "Per environment: resource names, and the addresses derived from them."
  value = {
    for env, n in local.per_environment : env => merge(n, {
      foundry_endpoint = "https://${n.foundry}.openai.azure.com"
      project_endpoint = "https://${n.foundry}.services.ai.azure.com/api/projects/${n.project}"
      search_endpoint  = "https://${n.search}.search.windows.net"
      gateway_url      = "https://${n.gateway}.azure-api.net/${n.api_path}"
    })
  }
}
