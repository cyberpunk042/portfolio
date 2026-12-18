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
