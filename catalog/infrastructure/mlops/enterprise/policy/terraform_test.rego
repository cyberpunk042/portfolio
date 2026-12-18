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

labels := {"managed-by": "terraform", "stack": "mlops-enterprise", "root": "serving-cluster"}

cluster(ip_enabled, private) := {
	"control_plane_endpoints_config": [{"ip_endpoints_config": [{"enabled": ip_enabled}]}],
	"private_cluster_config": [{"enable_private_nodes": private}],
	"terraform_labels": labels,
}

bucket(key, pap) := {
	"encryption": [{"default_kms_key_name": key}],
	"public_access_prevention": pap,
	"terraform_labels": labels,
}

key := "projects/sec/locations/northamerica-northeast1/keyRings/mlops/cryptoKeys/ml-artifacts"

test_private_cluster_passes if {
	count(main.deny) == 0 with input as plan("google_container_cluster", ["create"], cluster(false, true))
}

test_ip_endpoint_is_denied if {
	some msg in main.deny with input as plan("google_container_cluster", ["update"], cluster(true, true))
	contains(msg, "IP endpoints")
}

test_public_nodes_are_denied if {
	some msg in main.deny with input as plan("google_container_cluster", ["create"], cluster(false, false))
	contains(msg, "private")
}

test_cluster_without_private_config_is_denied if {
	some msg in main.deny with input as plan("google_container_cluster", ["create"], {"control_plane_endpoints_config": [{"ip_endpoints_config": [{"enabled": false}]}], "private_cluster_config": [], "terraform_labels": labels})
	contains(msg, "private")
}

test_encrypted_private_bucket_passes if {
	count(main.deny) == 0 with input as plan("google_storage_bucket", ["create"], bucket(key, "enforced"))
}

test_bucket_without_cmek_is_denied if {
	some msg in main.deny with input as plan("google_storage_bucket", ["create"], {"encryption": [], "public_access_prevention": "enforced", "terraform_labels": labels})
	contains(msg, "Cloud KMS")
}

test_bucket_with_inherited_public_access_is_denied if {
	some msg in main.deny with input as plan("google_storage_bucket", ["update"], bucket(key, "inherited"))
	contains(msg, "public_access_prevention")
}

test_repository_without_cmek_is_denied if {
	some msg in main.deny with input as plan("google_artifact_registry_repository", ["create"], {"format": "DOCKER", "mode": "REMOTE_REPOSITORY", "kms_key_name": null, "terraform_labels": labels})
	contains(msg, "kms_key_name")
}

test_mutable_standard_repository_is_denied if {
	some msg in main.deny with input as plan("google_artifact_registry_repository", ["create"], {"format": "DOCKER", "mode": "STANDARD_REPOSITORY", "kms_key_name": key, "docker_config": [{"immutable_tags": false}], "terraform_labels": labels})
	contains(msg, "immutable")
}

test_remote_repository_passes if {
	count(main.deny) == 0 with input as plan("google_artifact_registry_repository", ["create"], {"format": "DOCKER", "mode": "REMOTE_REPOSITORY", "kms_key_name": key, "docker_config": [], "terraform_labels": labels})
}

test_public_database_is_denied if {
	some msg in main.deny with input as plan("google_sql_database_instance", ["create"], {"settings": [{"ip_configuration": [{"ipv4_enabled": true}]}], "terraform_labels": labels})
	contains(msg, "public IP")
}

test_private_database_passes if {
	count(main.deny) == 0 with input as plan("google_sql_database_instance", ["create"], {"settings": [{"ip_configuration": [{"ipv4_enabled": false}]}]})
}

test_open_ingress_is_denied if {
	some msg in main.deny with input as plan("google_compute_firewall", ["create"], {"direction": "INGRESS", "allow": [{"protocol": "tcp"}], "source_ranges": ["0.0.0.0/0"]})
	contains(msg, "0.0.0.0/0")
}

test_deny_all_from_anywhere_passes if {
	count(main.deny) == 0 with input as plan("google_compute_firewall", ["create"], {"direction": "INGRESS", "allow": [], "deny": [{"protocol": "all"}], "source_ranges": ["0.0.0.0/0"]})
}

test_editor_role_is_denied if {
	some msg in main.deny with input as plan("google_project_iam_member", ["create"], {"role": "roles/editor", "member": "serviceAccount:x@p.iam.gserviceaccount.com"})
	contains(msg, "basic role")
}

test_public_member_is_denied if {
	some msg in main.deny with input as plan("google_storage_bucket_iam_member", ["create"], {"role": "roles/storage.objectViewer", "member": "allUsers"})
	contains(msg, "allUsers")
}

test_public_member_in_a_binding_is_denied if {
	some msg in main.deny with input as plan("google_cloud_run_v2_service_iam_binding", ["create"], {"role": "roles/run.invoker", "members": ["user:a@example.com", "allAuthenticatedUsers"]})
	contains(msg, "allAuthenticatedUsers")
}

test_predefined_role_passes if {
	count(main.deny) == 0 with input as plan("google_project_iam_member", ["create"], {"role": "roles/container.defaultNodeServiceAccount", "member": "serviceAccount:x@p.iam.gserviceaccount.com"})
}

test_missing_labels_are_denied if {
	some msg in main.deny with input as plan("google_compute_network", ["create"], {"terraform_labels": {"managed-by": "terraform"}})
	contains(msg, "root")
}

test_unlabelled_resource_types_are_not_checked if {
	count(main.deny) == 0 with input as plan("google_compute_subnetwork", ["create"], {"ip_cidr_range": "10.10.0.0/20"})
}

test_deleting_a_cluster_is_denied if {
	some msg in main.deny with input as plan("google_container_cluster", ["delete"], null)
	contains(msg, "deleted or replaced")
}

test_replacing_a_database_is_denied if {
	some msg in main.deny with input as plan("google_sql_database_instance", ["delete", "create"], {"settings": [{"ip_configuration": [{"ipv4_enabled": false}]}], "terraform_labels": labels})
	contains(msg, "deleted or replaced")
}

test_deleting_an_ordinary_resource_passes if {
	count(main.deny) == 0 with input as plan("google_compute_firewall", ["delete"], null)
}

test_no_ops_are_ignored if {
	count(main.deny) == 0 with input as plan("google_container_cluster", ["no-op"], cluster(true, false))
}
