mock_provider "aws" {
  source = "../../tests/mocks"
}

variables {
  name                     = "staging"
  cluster_name             = "staging"
  kms_key_arn              = "arn:aws:kms:ca-central-1:111122223333:key/00000000-0000-0000-0000-000000000000"
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  single_nat_gateway       = true
}

run "three_zones_with_non_overlapping_subnets" {
  assert {
    condition     = length(aws_subnet.private) == 3 && length(aws_subnet.public) == 3
    error_message = "One private and one public subnet per zone."
  }

  assert {
    condition     = [for s in aws_subnet.private : s.cidr_block] == ["10.0.0.0/20", "10.0.16.0/20", "10.0.32.0/20"]
    error_message = "Private subnets are the first three /20s."
  }

  assert {
    condition     = [for s in aws_subnet.public : s.cidr_block] == ["10.0.240.0/24", "10.0.241.0/24", "10.0.242.0/24"]
    error_message = "Public subnets are /24s at the top of the range."
  }

  assert {
    condition     = alltrue([for s in aws_subnet.public : !s.map_public_ip_on_launch])
    error_message = "Nothing gets a public IP by default."
  }
}

run "staging_shares_one_nat_gateway" {
  assert {
    condition     = length(aws_nat_gateway.this) == 1
    error_message = "single_nat_gateway = true creates one NAT gateway."
  }
}

run "production_has_one_nat_gateway_per_zone" {
  variables {
    single_nat_gateway = false
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 3
    error_message = "single_nat_gateway = false creates one NAT gateway per zone."
  }
}

run "subnets_are_tagged_for_load_balancers" {
  assert {
    condition     = alltrue([for s in aws_subnet.public : s.tags["kubernetes.io/role/elb"] == "1"]) && alltrue([for s in aws_subnet.private : s.tags["kubernetes.io/role/internal-elb"] == "1"])
    error_message = "EKS load balancers discover subnets by these tags."
  }
}

run "flow_logs_capture_everything_encrypted" {
  assert {
    condition     = aws_flow_log.this.traffic_type == "ALL"
    error_message = "Flow logs must capture accepted and rejected traffic."
  }

  assert {
    condition     = aws_cloudwatch_log_group.flow_logs.kms_key_id == var.kms_key_arn
    error_message = "The flow-log group must be encrypted with the platform key."
  }
}

run "zones_are_pinned_by_id" {
  assert {
    condition     = aws_subnet.private[*].availability_zone_id == ["cac1-az1", "cac1-az2", "cac1-az4"]
    error_message = "Subnets are placed by zone ID, in the order given."
  }
}

run "an_unavailable_zone_fails_the_plan" {
  command = plan

  override_data {
    target = data.aws_availability_zones.selected
    values = {
      zone_ids = ["cac1-az1", "cac1-az2"]
    }
  }

  expect_failures = [data.aws_availability_zones.selected]
}
