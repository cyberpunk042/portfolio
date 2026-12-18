# Service agents that must hold a key before the resource they encrypt can
# exist. Google creates most of them lazily, on first use, which is after the
# grant would be needed; these resources create them now. They exist only in
# the google-beta provider. Cloud Storage's agents are created by the data
# source below, which the GA provider has.
resource "google_project_service_identity" "this" {
  provider = google-beta
  for_each = {
    "ml/artifactregistry"    = { project = var.projects.ml, service = "artifactregistry.googleapis.com" }
    "ml/sqladmin"            = { project = var.projects.ml, service = "sqladmin.googleapis.com" }
    "training/secretmanager" = { project = var.projects.training, service = "secretmanager.googleapis.com" }
    "serving/secretmanager"  = { project = var.projects.serving, service = "secretmanager.googleapis.com" }
  }

  project = each.value.project
  service = each.value.service

  depends_on = [google_project_service.this]
}

data "google_storage_project_service_account" "this" {
  for_each = toset(["security", "ml"])

  project = var.projects[each.key]

  depends_on = [google_project_service.this]
}
