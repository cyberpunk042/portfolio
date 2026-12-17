# AWS Config in every member account, and one view of all of them here.
#
# A service-managed StackSet, run by the security account as StackSets'
# delegated administrator, deploys templates/config-recorder.yaml to every
# account under the root, now and as accounts join. The management account
# is never a StackSet target; bootstrap records it (bootstrap/management.tf).
# Each recorder delivers to ../log-archive's history bucket, under its own
# account's prefix.
resource "aws_cloudformation_stack_set" "config_recorder" {
  name             = local.names.config_stack_set
  description      = "AWS Config recorder and delivery channel in every member account, delivering to the log archive."
  permission_model = "SERVICE_MANAGED"
  call_as          = "DELEGATED_ADMIN"
  capabilities     = ["CAPABILITY_NAMED_IAM"]
  template_body    = file("${path.module}/templates/config-recorder.yaml")

  parameters = {
    RecorderRoleName = local.names.config_recorder_role
    BucketName       = local.names.config_bucket
    KeyArn           = local.log_key_arn
  }

  auto_deployment {
    enabled = true
    # An account that leaves the organisation keeps its recorder; removing
    # it would erase its configuration history going forward.
    retain_stacks_on_account_removal = true
  }

  managed_execution {
    active = true
  }

  operation_preferences {
    failure_tolerance_percentage = 10
    max_concurrent_percentage    = 25
  }
}

resource "aws_cloudformation_stack_set_instance" "config_recorder" {
  stack_set_name            = aws_cloudformation_stack_set.config_recorder.name
  call_as                   = "DELEGATED_ADMIN"
  stack_set_instance_region = var.region

  deployment_targets {
    organizational_unit_ids = [local.root_id]
  }

  operation_preferences {
    failure_tolerance_percentage = 10
    max_concurrent_percentage    = 25
  }
}

# Every account's resources and their compliance, queried from here. The
# role (bootstrap/roles.tf) lets AWS Config list the organisation's
# accounts.
resource "aws_config_configuration_aggregator" "organization" {
  name = local.names.config_aggregator

  organization_aggregation_source {
    role_arn = "arn:${local.partition}:iam::${var.accounts.security}:role/${local.names.config_aggregator_role}"
    # Every region, not only the home one: a recorder left running in a
    # region the SCP later allows is still seen.
    all_regions = true
  }
}
