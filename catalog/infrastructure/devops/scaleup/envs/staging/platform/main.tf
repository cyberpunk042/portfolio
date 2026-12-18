# Staging: what differs between environments is in this file, and
# only here; everything else is modules/environment.
module "environment" {
  source = "../../../modules/environment"

  name               = "staging"
  kubernetes_version = "1.36" # upgrade staging first, then production
  vpc_cidr           = "10.10.0.0/16"
  app_url            = "https://staging.app.example.com" # EXAMPLE: your application URL

  # One NAT gateway: an AZ outage in staging is acceptable.
  single_nat_gateway = true

  # Staging is rebuilt freely.
  deletion_protection = false

  # No human gate: staging deploys on every merge to main.
  reviewers = null

  app_repository = var.app_repository
  subject_format = var.subject_format
}
