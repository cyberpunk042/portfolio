# APIs per project. Removing one from these lists only stops managing it
# ("ABANDON"): disabling an API breaks whatever else uses it.
locals {
  services = {
    shared = [
      "artifactregistry.googleapis.com",
      "cloudresourcemanager.googleapis.com",
      "iam.googleapis.com",
      "iamcredentials.googleapis.com",
      "run.googleapis.com",
      "secretmanager.googleapis.com",
      "serviceusage.googleapis.com",
      "sqladmin.googleapis.com",
      "storage.googleapis.com",
      "sts.googleapis.com",
    ]
    staging    = local.serving_services
    production = local.serving_services
  }

  serving_services = [
    "bigquery.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "logging.googleapis.com",
    "run.googleapis.com",
    "serviceusage.googleapis.com",
    "workloadidentity.googleapis.com",
  ]

  # Keyed by project ID, so the stack also works with one project for all
  # three (each API is then managed once).
  project_services = merge([
    for key, list in local.services : { for svc in list : "${local.project_ids[key]}/${svc}" => { project = local.project_ids[key], service = svc } }
  ]...)
}

resource "google_project_service" "this" {
  for_each = local.project_services

  project         = each.value.project
  service         = each.value.service
  deletion_policy = "ABANDON"
}
