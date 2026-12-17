# Organisation rules on every Terraform plan, evaluated by Conftest on
# `terraform show -json tfplan` before a plan can be applied (_root.yml).
# Static scanners (Trivy, Checkov) read the code; these read the plan: the
# values after variables, modules and defaults are resolved, which is what
# AWS will receive.
package main

import rego.v1

# Resources the plan creates or updates (their values after the change).
changed contains rc if {
	some rc in input.resource_changes
	some action in rc.change.actions
	action in {"create", "update"}
}

# 1. Clusters have no public API endpoint.
deny contains msg if {
	some rc in changed
	rc.type == "aws_eks_cluster"
	some vpc in rc.change.after.vpc_config
	vpc.endpoint_public_access == true
	msg := sprintf("%s: the Kubernetes API must not be public (endpoint_public_access)", [rc.address])
}

# 2. Every IAM role carries a permissions boundary.
deny contains msg if {
	some rc in changed
	rc.type == "aws_iam_role"

	# Absent, null and "" all mean "no boundary" in a plan.
	object.get(rc.change.after, "permissions_boundary", null) in {null, ""}
	msg := sprintf("%s: IAM roles must carry the platform permissions boundary", [rc.address])
}

# 3. Image tags never move.
deny contains msg if {
	some rc in changed
	rc.type == "aws_ecr_repository"
	rc.change.after.image_tag_mutability != "IMMUTABLE"
	msg := sprintf("%s: ECR repositories must be IMMUTABLE", [rc.address])
}

# 4. Nothing is open to the internet inbound.
open_cidrs := {"0.0.0.0/0", "::/0"}

deny contains msg if {
	some rc in changed
	rc.type == "aws_vpc_security_group_ingress_rule"
	some cidr in [object.get(rc.change.after, "cidr_ipv4", ""), object.get(rc.change.after, "cidr_ipv6", "")]
	cidr in open_cidrs
	msg := sprintf("%s: no inbound rule from %s", [rc.address, cidr])
}

deny contains msg if {
	some rc in changed
	rc.type == "aws_security_group"
	some rule in object.get(rc.change.after, "ingress", [])
	some cidr in array.concat(object.get(rule, "cidr_blocks", []), object.get(rule, "ipv6_cidr_blocks", []))
	cidr in open_cidrs
	msg := sprintf("%s: no inbound rule from %s", [rc.address, cidr])
}

# 5. Resources carry the platform's tags (provider default_tags), so cost,
# ownership and the scope of a resource can be read from AWS itself.
required_tags := {"managed-by", "stack", "root", "environment"}

deny contains msg if {
	some rc in changed
	rc.mode == "managed"
	startswith(rc.type, "aws_")
	tags := rc.change.after.tags_all
	is_object(tags)
	missing := required_tags - {k | some k, _ in tags}
	count(missing) > 0
	msg := sprintf("%s: missing tags %v (set them in the provider's default_tags)", [rc.address, sort(missing)])
}

# 6. Some resources are never deleted or replaced by a routine apply: a
# cluster, an encryption key, a state or log bucket. Doing it on purpose
# means changing this list in a reviewed pull request first.
protected_types := {"aws_eks_cluster", "aws_kms_key", "aws_s3_bucket", "aws_eks_capability"}

deny contains msg if {
	some rc in input.resource_changes
	rc.type in protected_types
	"delete" in rc.change.actions
	msg := sprintf("%s: %s would be deleted or replaced; protected types need a policy change first", [rc.address, rc.type])
}
