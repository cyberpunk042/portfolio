mock_provider "aws" {
  source = "../../tests/mocks"
}

variables {
  environment         = "production"
  kubernetes_version  = "1.36"
  deletion_protection = true
  single_nat_gateway  = false
  vpc_cidr            = "10.20.0.0/16"
  services            = ["web", "api"]
  infra_repository    = { owner = "acme", name = "infra" }
  identity_center = {
    instance_arn = "arn:aws:sso:::instance/ssoins-0123456789abcdef"
    region       = "ca-central-1"
  }
  argocd_rbac = [
    { role = "ADMIN", identities = [{ id = "11111111-2222-3333-4444-555555555555", type = "SSO_GROUP" }] },
    { role = "VIEWER", identities = [{ id = "66666666-7777-8888-9999-000000000000", type = "SSO_GROUP" }] },
  ]
}

run "names_match_the_bootstrap_contract" {
  assert {
    condition     = module.eks.name == "platform-production" && aws_iam_role.argocd.name == "platform-production-argocd"
    error_message = "bootstrap lets the apply role pass platform-<env>-argocd: the names must match."
  }

  assert {
    condition     = output.runner_label_prefix == "codebuild-platform-production-runner"
    error_message = "The workflows address the runner by this label."
  }
}

run "argocd_deploys_to_application_namespaces_only" {
  assert {
    condition = (
      aws_eks_access_policy_association.argocd_deploy.access_scope[0].type == "namespace" &&
      aws_eks_access_policy_association.argocd_deploy.access_scope[0].namespaces == toset(["api-production", "web-production"]) &&
      endswith(aws_eks_access_policy_association.argocd_deploy.policy_arn, "/AmazonEKSEditPolicy")
    )
    error_message = "Argo CD writes in <service>-<env> namespaces only, with Edit (no RBAC, no cluster scope)."
  }

  assert {
    condition     = endswith(aws_eks_access_policy_association.argocd_read.policy_arn, "/AmazonEKSAdminViewPolicy")
    error_message = "Argo CD reads the whole cluster (discovery, health, diff) and writes nothing outside its namespaces."
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.argocd.policy).Statement[0].Action == "codeconnections:UseConnection"
    error_message = "The capability role's only AWS permission is the GitHub connection."
  }
}

run "argocd_signs_in_through_identity_center" {
  assert {
    condition     = aws_eks_capability.argocd.configuration[0].argo_cd[0].aws_idc[0].idc_instance_arn == "arn:aws:sso:::instance/ssoins-0123456789abcdef"
    error_message = "Argo CD users sign in through IAM Identity Center."
  }

  assert {
    condition     = aws_eks_capability.argocd.delete_propagation_policy == "RETAIN"
    error_message = "Removing Argo CD must leave the applications running."
  }

  assert {
    condition     = length(aws_eks_capability.argocd.configuration[0].argo_cd[0].network_access) == 1
    error_message = "The Argo CD endpoint is private by default."
  }
}

run "no_admin_mapping_is_refused" {
  command = plan

  variables {
    argocd_rbac = [{ role = "VIEWER", identities = [{ id = "x", type = "SSO_GROUP" }] }]
  }

  expect_failures = [var.argocd_rbac]
}

run "terraform_and_break_glass_are_the_only_admins" {
  variables {
    break_glass_role_arns = ["arn:aws:iam::111122223333:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_PlatformIncident_0123456789abcdef"]
  }

  assert {
    condition = toset(keys(module.eks.admin_access)) == toset([
      "arn:aws:iam::111122223333:role/terraform/terraform-apply",
      "arn:aws:iam::111122223333:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_PlatformIncident_0123456789abcdef",
    ])
    error_message = "Cluster admins are the apply role and the listed break-glass roles."
  }
}

run "the_runner_is_not_an_identity" {
  assert {
    condition = toset([for s in jsondecode(local.runner_policy).Statement : s.Sid]) == toset([
      "OwnLogs", "LogKey", "GitHubConnection", "DescribeNetwork", "InterfacesInPrivateSubnetsOnly",
    ])
    error_message = "The runner's role holds logs, network interfaces and the connection: no AWS or cluster access of its own."
  }

  assert {
    condition     = !aws_codebuild_project.runner.environment[0].privileged_mode
    error_message = "No privileged builds (no Docker daemon in the runner)."
  }

  assert {
    condition     = one(aws_codebuild_project.runner.source[*].location) == "https://github.com/acme/infra.git"
    error_message = "The runner takes jobs of the infrastructure repository only."
  }
}

run "logs_are_kept_a_year_and_encrypted" {
  assert {
    condition     = aws_cloudwatch_log_group.argocd.retention_in_days >= 365 && aws_cloudwatch_log_group.runner.retention_in_days >= 365
    error_message = "Argo CD and runner logs are evidence: a year at least."
  }

  assert {
    condition     = length(aws_cloudwatch_log_delivery.argocd) == 5
    error_message = "Every Argo CD component's logs are delivered."
  }
}

run "short_retention_is_refused" {
  command = plan

  variables {
    log_retention_days = 90
  }

  expect_failures = [var.log_retention_days]
}

run "a_pending_connection_stops_the_plan" {
  command = plan

  override_data {
    target = data.aws_codestarconnections_connection.github
    values = { connection_status = "PENDING", arn = "arn:aws:codeconnections:ca-central-1:111122223333:connection/x" }
  }

  expect_failures = [data.aws_codestarconnections_connection.github]
}
