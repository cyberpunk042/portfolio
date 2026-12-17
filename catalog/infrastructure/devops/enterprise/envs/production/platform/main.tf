# The production platform: one NAT gateway per zone (a zone outage does not
# cut egress), deletion protection, and the Kubernetes version staging has
# already run. Changes reach it only through the production change workflow.
module "environment" {
  source = "../../../modules/environment"

  environment         = "production"
  kubernetes_version  = "1.36"
  deletion_protection = true
  single_nat_gateway  = false
  vpc_cidr            = "10.20.0.0/16"
  services            = yamldecode(file("${path.root}/../../../services.yaml")).services

  infra_repository      = { owner = var.infra_repository.owner, name = var.infra_repository.name }
  identity_center       = var.identity_center
  argocd_rbac           = var.argocd_rbac
  break_glass_role_arns = var.break_glass_role_arns
}
