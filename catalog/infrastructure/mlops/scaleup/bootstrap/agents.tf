# The Cloud Run service agent of each serving project pulls images from the
# registry in the shared project, and needs Artifact Registry Reader there
# (global/registry.tf). Google creates that agent on the project's first
# deployment; global/ runs before any, so its grant would name an account
# that does not exist yet. Creating the agents here removes the ordering
# problem. The resource exists only in the google-beta provider.
resource "google_project_service_identity" "run" {
  provider = google-beta
  for_each = toset([for env in local.environments : local.project_ids[env]])

  project = each.value
  service = "run.googleapis.com"

  depends_on = [google_project_service.this]
}

# The prediction log's sink in each serving project (modules/serving/logs.tf)
# writes as that project's Cloud Logging service agent, and the environment
# root grants that agent access to the prediction dataset. Google creates the
# agent when a service first needs it, which can be after that grant. A real
# run of MLOps · Startup failed exactly there: "Service account
# service-<number>@gcp-sa-logging.iam.gserviceaccount.com does not exist".
# Google's answer is to create the agent first, because "you can't grant roles
# to service agents that don't exist yet"
# (https://cloud.google.com/iam/docs/create-service-agents).
locals {
  # Serving project ID => project number. The `...` groups the two
  # environments when they share one project, so the agent is created once.
  serving_project_numbers = {
    for id, numbers in { for env in local.environments : local.project_ids[env] => data.google_project.this[env].number... } : id => numbers[0]
  }
}

resource "google_workload_identity_service_agent" "logging" {
  for_each = local.serving_project_numbers

  parent = "projects/${each.value}/locations/global/serviceProducers/logging.googleapis.com"

  depends_on = [google_project_service.this]
}

# An agent created on request is not given the role Google would grant it
# automatically, so grant it here (Cloud Logging Service Agent, on its project).
resource "google_project_iam_member" "logging_agent" {
  for_each = local.serving_project_numbers

  project = each.key
  role    = "roles/logging.serviceAgent"
  member  = "serviceAccount:service-${each.value}@gcp-sa-logging.iam.gserviceaccount.com"

  depends_on = [google_workload_identity_service_agent.logging]
}
