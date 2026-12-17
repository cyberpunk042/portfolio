# The staging platform: the same module as production, smaller and cheaper
# where an outage costs little (one NAT gateway), and deletable.
module "environment" {
  source = "../../../modules/environment"

  environment         = "staging"
  kubernetes_version  = "1.36"
  deletion_protection = false
  single_nat_gateway  = true
  vpc_cidr            = "10.10.0.0/16"
  services            = yamldecode(file("${path.root}/../../../services.yaml")).services

  infra_repository      = { owner = var.infra_repository.owner, name = var.infra_repository.name }
  identity_center       = var.identity_center
  argocd_rbac           = var.argocd_rbac
  break_glass_role_arns = var.break_glass_role_arns
}
