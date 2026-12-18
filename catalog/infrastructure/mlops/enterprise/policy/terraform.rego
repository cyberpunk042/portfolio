# Organisation rules on every Terraform plan, evaluated by Conftest on
# `terraform show -json tfplan` before a plan can be applied (_root.yml).
# Static scanners (Trivy, Checkov) read the code; these read the plan: the
# values after variables, modules and defaults are resolved, which is what
# Google Cloud will receive.
package main

import rego.v1

# Resources the plan creates or updates (their values after the change).
changed contains rc if {
	some rc in input.resource_changes
	some action in rc.change.actions
	action in {"create", "update"}
}

# 1. Cluster control planes have no IP endpoint (the DNS endpoint, checked
# by IAM, is the only way in) and nodes have no public address.
deny contains msg if {
	some rc in changed
	rc.type == "google_container_cluster"
	some cp in rc.change.after.control_plane_endpoints_config
	some ip in cp.ip_endpoints_config
	ip.enabled != false
	msg := sprintf("%s: the control plane's IP endpoints must be disabled (ip_endpoints_config)", [rc.address])
}

deny contains msg if {
	some rc in changed
	rc.type == "google_container_cluster"
	not private_nodes(rc.change.after)
	msg := sprintf("%s: nodes must be private (private_cluster_config.enable_private_nodes)", [rc.address])
}

private_nodes(after) if {
	some pcc in after.private_cluster_config
	pcc.enable_private_nodes == true
}

# 2. Data at rest is encrypted with the stack's keys (CMEK), and buckets are
# never public.
deny contains msg if {
	some rc in changed
	rc.type == "google_storage_bucket"
	not bucket_cmek(rc.change.after)
	msg := sprintf("%s: buckets must have a default Cloud KMS key (encryption.default_kms_key_name)", [rc.address])
}

bucket_cmek(after) if {
	some enc in after.encryption
	enc.default_kms_key_name != ""
}

deny contains msg if {
	some rc in changed
	rc.type == "google_storage_bucket"
	rc.change.after.public_access_prevention != "enforced"
	msg := sprintf("%s: public_access_prevention must be \"enforced\"", [rc.address])
}

deny contains msg if {
	some rc in changed
	rc.type == "google_artifact_registry_repository"
	object.get(rc.change.after, "kms_key_name", null) in {null, ""}
	msg := sprintf("%s: Artifact Registry repositories must have a Cloud KMS key (kms_key_name)", [rc.address])
}

# 3. Image tags never move in the repositories this stack writes to.
# (A remote repository caches another registry and has no such setting.)
deny contains msg if {
	some rc in changed
	rc.type == "google_artifact_registry_repository"
	rc.change.after.format == "DOCKER"
	rc.change.after.mode == "STANDARD_REPOSITORY"
	not immutable_tags(rc.change.after)
	msg := sprintf("%s: Docker repositories must have immutable tags", [rc.address])
}

immutable_tags(after) if {
	some dc in after.docker_config
	dc.immutable_tags == true
}

# 4. Databases have no public IP address.
deny contains msg if {
	some rc in changed
	rc.type == "google_sql_database_instance"
	some s in rc.change.after.settings
	some ip in s.ip_configuration
	ip.ipv4_enabled != false
	msg := sprintf("%s: Cloud SQL must not have a public IP (ipv4_enabled)", [rc.address])
}

# 5. Nothing is open to the internet inbound.
deny contains msg if {
	some rc in changed
	rc.type == "google_compute_firewall"
	rc.change.after.direction == "INGRESS"
	count(object.get(rc.change.after, "allow", [])) > 0
	some cidr in object.get(rc.change.after, "source_ranges", [])
	cidr in {"0.0.0.0/0", "::/0"}
	msg := sprintf("%s: no inbound allow rule from %s", [rc.address, cidr])
}

# 6. No basic roles that write, and nothing granted to the public, at any
# level (project, bucket, repository, service, secret, key...).
iam_types(t) if endswith(t, "_iam_member")

iam_types(t) if endswith(t, "_iam_binding")

deny contains msg if {
	some rc in changed
	iam_types(rc.type)
	rc.change.after.role in {"roles/owner", "roles/editor"}
	msg := sprintf("%s: %s is a basic role; grant a predefined role instead", [rc.address, rc.change.after.role])
}

deny contains msg if {
	some rc in changed
	iam_types(rc.type)
	some member in members(rc.change.after)
	member in {"allUsers", "allAuthenticatedUsers"}
	msg := sprintf("%s: nothing is granted to %s", [rc.address, member])
}

members(after) := [after.member] if is_string(after.member)

members(after) := after.members if is_array(after.members)

# 7. Resources carry the stack's labels (provider default_labels), so cost,
# ownership and the root that manages a resource can be read in the console.
# terraform_labels is what the provider sends: labels plus default_labels.
required_labels := {"managed-by", "stack", "root"}

deny contains msg if {
	some rc in changed
	rc.mode == "managed"
	labels := object.get(rc.change.after, "terraform_labels", null)
	is_object(labels)
	missing := required_labels - {k | some k, _ in labels}
	count(missing) > 0
	msg := sprintf("%s: missing labels %v (set them in the provider's default_labels)", [rc.address, sort(missing)])
}

# 8. Some resources are never deleted or replaced by a routine apply: a
# cluster, a key, a database, a bucket. Doing it on purpose means changing
# this list in a reviewed pull request first.
protected_types := {
	"google_container_cluster",
	"google_kms_key_ring",
	"google_kms_crypto_key",
	"google_sql_database_instance",
	"google_storage_bucket",
	"google_artifact_registry_repository",
}

deny contains msg if {
	some rc in input.resource_changes
	rc.type in protected_types
	"delete" in rc.change.actions
	msg := sprintf("%s: %s would be deleted or replaced; protected types need a policy change first", [rc.address, rc.type])
}
