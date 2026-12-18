# Production: what differs between environments is in this file, and
# only here; everything else is modules/environment.
module "environment" {
  source = "../../../modules/environment"

  name               = "production"
  kubernetes_version = "1.36" # upgrade staging first, then production
  vpc_cidr           = "10.20.0.0/16"
  app_url            = "https://app.example.com" # EXAMPLE: your application URL

  # One NAT gateway per zone: losing a zone does not cut egress.
  single_nat_gateway = false

  # Deleting the cluster takes two changes: this flag, then the delete.
  deletion_protection = true

  # A second person approves every production deployment.
  reviewers = var.production_reviewers

  app_repository = var.app_repository
  subject_format = var.subject_format
}
