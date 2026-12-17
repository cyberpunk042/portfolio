mock_provider "aws" {
  source = "../../tests/mocks"
}

variables {
  scope              = "production"
  state_bucket       = "acme-tfstate-production"
  hub_plan_role_arn  = "arn:aws:iam::999988887777:role/terraform/hub-plan"
  hub_apply_role_arn = "arn:aws:iam::999988887777:role/terraform/hub-apply-production"
  pass_role_services = ["eks.amazonaws.com"]
}

run "each_role_trusts_its_hub_role_only" {
  assert {
    condition     = jsondecode(local.trust_policies.plan).Statement[0].Principal == { AWS = "arn:aws:iam::999988887777:role/terraform/hub-plan" }
    error_message = "terraform-plan must trust hub-plan and nothing else."
  }

  assert {
    condition     = jsondecode(local.trust_policies.apply).Statement[0].Principal == { AWS = "arn:aws:iam::999988887777:role/terraform/hub-apply-production" }
    error_message = "terraform-apply must trust hub-apply-<its scope> and nothing else."
  }

  assert {
    condition     = length(jsondecode(local.trust_policies.apply).Statement) == 1
    error_message = "One trust statement: no GitHub federation in a workload account."
  }
}

run "a_hub_role_of_another_shape_is_refused" {
  command = plan

  variables {
    hub_apply_role_arn = "arn:aws:iam::999988887777:role/Admin"
  }

  expect_failures = [var.hub_apply_role_arn]
}

run "roles_live_out_of_the_boundary_reach" {
  assert {
    condition     = aws_iam_role.plan.path == "/terraform/" && aws_iam_role.apply.path == "/terraform/"
    error_message = "The Terraform roles live under /terraform/, which the boundary puts out of reach."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_policy.boundary.policy).Statement :
      !anytrue([for r in try(s.NotResource, []) : strcontains(r, ":role/terraform/")]) if s.Sid == "NoIamWritesOutsidePlatformPath"
    ])
    error_message = "IAM writes under /terraform/ must stay denied."
  }
}

run "pass_role_is_limited_to_listed_services" {
  assert {
    condition = contains(jsondecode(local.apply_policy).Statement, {
      Sid       = "PassPlatformRoles"
      Effect    = "Allow"
      Action    = "iam:PassRole"
      Resource  = "arn:aws:iam::111122223333:role/platform/*"
      Condition = { StringEquals = { "iam:PassedToService" = ["eks.amazonaws.com"] } }
    })
    error_message = "PassRole on /platform/ roles must carry the service condition."
  }

  assert {
    condition     = !contains([for s in jsondecode(local.apply_policy).Statement : s.Sid], "PassNamedPlatformRoles")
    error_message = "No unconditioned PassRole unless roles are named."
  }
}

run "unconditioned_pass_role_names_exact_roles" {
  variables {
    pass_role_unconditioned = ["platform-argocd"]
  }

  assert {
    condition = contains(
      [for s in jsondecode(local.apply_policy).Statement : s.Resource if s.Sid == "PassNamedPlatformRoles"],
      ["arn:aws:iam::111122223333:role/platform/platform-argocd"]
    )
    error_message = "Unconditioned PassRole must name exact /platform/ roles."
  }
}

run "the_connection_is_optional" {
  assert {
    condition     = length(aws_codeconnections_connection.github) == 0
    error_message = "No connection unless asked (the shared-services account runs nothing in a VPC)."
  }
}

run "the_connection_is_created_when_asked" {
  variables {
    github_connection = true
  }

  assert {
    condition     = aws_codeconnections_connection.github[0].name == "github" && aws_codeconnections_connection.github[0].provider_type == "GitHub"
    error_message = "The platform roots look the connection up by the name \"github\"."
  }
}

run "state_is_private_versioned_and_tls_only" {
  assert {
    condition     = aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled"
    error_message = "State versioning is the rollback mechanism."
  }

  assert {
    condition     = jsondecode(aws_s3_bucket_policy.state.policy).Statement[0].Condition == { Bool = { "aws:SecureTransport" = "false" } }
    error_message = "The bucket must refuse plain HTTP."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.state.rule[*].bucket_key_enabled) == false
    error_message = "No Bucket Key: each state read must be its own kms:Decrypt event."
  }
}
