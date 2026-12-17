package main_test

import rego.v1

import data.main

# A plan with one resource change.
plan(type, actions, after) := {"resource_changes": [{
	"address": sprintf("%s.this", [type]),
	"mode": "managed",
	"type": type,
	"change": {"actions": actions, "after": after},
}]}

tags := {"managed-by": "terraform", "stack": "devops-enterprise", "root": "envs/staging/platform", "environment": "staging"}

test_private_cluster_passes if {
	count(main.deny) == 0 with input as plan("aws_eks_cluster", ["create"], {"vpc_config": [{"endpoint_public_access": false}], "tags_all": tags})
}

test_public_cluster_is_denied if {
	some msg in main.deny with input as plan("aws_eks_cluster", ["update"], {"vpc_config": [{"endpoint_public_access": true}], "tags_all": tags})
	contains(msg, "must not be public")
}

test_role_without_boundary_is_denied if {
	some msg in main.deny with input as plan("aws_iam_role", ["create"], {"permissions_boundary": null, "tags_all": tags})
	contains(msg, "permissions boundary")
}

test_role_with_boundary_passes if {
	count(main.deny) == 0 with input as plan("aws_iam_role", ["create"], {"permissions_boundary": "arn:aws:iam::111122223333:policy/platform-boundary", "tags_all": tags})
}

test_mutable_repository_is_denied if {
	some msg in main.deny with input as plan("aws_ecr_repository", ["create"], {"image_tag_mutability": "MUTABLE", "tags_all": tags})
	contains(msg, "IMMUTABLE")
}

test_open_ingress_rule_is_denied if {
	some msg in main.deny with input as plan("aws_vpc_security_group_ingress_rule", ["create"], {"cidr_ipv4": "0.0.0.0/0", "tags_all": tags})
	contains(msg, "0.0.0.0/0")
}

test_open_ipv6_ingress_in_a_group_is_denied if {
	some msg in main.deny with input as plan("aws_security_group", ["create"], {"ingress": [{"cidr_blocks": [], "ipv6_cidr_blocks": ["::/0"]}], "tags_all": tags})
	contains(msg, "::/0")
}

test_vpc_ingress_passes if {
	count(main.deny) == 0 with input as plan("aws_vpc_security_group_ingress_rule", ["create"], {"cidr_ipv4": "10.20.0.0/16", "tags_all": tags})
}

test_missing_tags_are_denied if {
	some msg in main.deny with input as plan("aws_s3_bucket", ["create"], {"tags_all": {"managed-by": "terraform"}})
	contains(msg, "environment")
}

test_untaggable_resources_are_not_checked if {
	count(main.deny) == 0 with input as plan("aws_iam_role_policy", ["create"], {"policy": "{}"})
}

test_deleting_a_cluster_is_denied if {
	some msg in main.deny with input as plan("aws_eks_cluster", ["delete"], null)
	contains(msg, "deleted or replaced")
}

test_replacing_a_key_is_denied if {
	some msg in main.deny with input as plan("aws_kms_key", ["delete", "create"], {"tags_all": tags})
	contains(msg, "deleted or replaced")
}

test_deleting_an_ordinary_resource_passes if {
	count(main.deny) == 0 with input as plan("aws_vpc_security_group_ingress_rule", ["delete"], null)
}

test_reads_and_no_ops_are_ignored if {
	count(main.deny) == 0 with input as plan("aws_eks_cluster", ["no-op"], {"vpc_config": [{"endpoint_public_access": true}]})
}
