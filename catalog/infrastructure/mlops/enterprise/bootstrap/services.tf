# APIs per project. Removing one from these lists only stops managing it
# ("ABANDON"): disabling an API breaks whatever else uses it.
locals {
  common_services = [
    "cloudresourcemanager.googleapis.com",
    "iam.googleapis.com",
    "logging.googleapis.com",
    "serviceusage.googleapis.com",
  ]

  cluster_services = [
    "artifactregistry.googleapis.com", # nodes pull from the ml project's registry
    "compute.googleapis.com",
    "container.googleapis.com",
    "monitoring.googleapis.com",
    "secretmanager.googleapis.com",
  ]

  services = {
    security = concat(local.common_services, [
      "cloudkms.googleapis.com",
      "iamcredentials.googleapis.com",
      "storage.googleapis.com",
      "sts.googleapis.com",
    ])
    ml = concat(local.common_services, [
      "artifactregistry.googleapis.com",
      "compute.googleapis.com",
      "run.googleapis.com",
      "servicenetworking.googleapis.com",
      "sqladmin.googleapis.com",
      "storage.googleapis.com",
    ])
    training = concat(local.common_services, local.cluster_services)
    serving  = concat(local.common_services, local.cluster_services)
  }

  project_services = merge([
    for key, list in local.services : { for svc in list : "${key}/${svc}" => { project = var.projects[key], service = svc } }
  ]...)
}

resource "google_project_service" "this" {
  for_each = local.project_services

  project         = each.value.project
  service         = each.value.service
  deletion_policy = "ABANDON"
}
