data "google_project" "this" {
  for_each = local.project_ids

  project_id = each.value
}

locals {
  project_ids = var.projects

  # One apply identity, GitHub environment (infra-<scope>) and state prefix
  # (<scope>/) per scope; each scope owns one project and its roots:
  #   ml        ml/platform, ml/github           production: change-controlled
  #   training  training/cluster, training/runners   applied on merge
  #   serving   serving/cluster, serving/platform    production: change-controlled
  scopes = toset(["ml", "training", "serving"])

  # Scopes whose environment needs a change approver (production.yml).
  production_scopes = toset(["ml", "serving"])

  # The two clusters, each alone in its project (variables.tf).
  clusters = toset(["training", "serving"])

  pool = google_iam_workload_identity_pool.github.name

  # GitHub's `sub` claim (docs: "Immutable subject claims"):
  #   legacy     repo:OWNER/REPO:<context>
  #   immutable  repo:OWNER@OWNER_ID/REPO@REPO_ID:<context>
  subject_prefix = {
    for key, repo in { infra = var.infra_repository, ml = var.ml_repository } : key => (
      var.subject_format == "immutable"
      ? "repo:${repo.owner}@${repo.owner_id}/${repo.name}@${repo.id}"
      : "repo:${repo.owner}/${repo.name}"
    )
  }

  # Exact subjects. An identity bound to a GitHub environment can only be
  # impersonated by a job that passed that environment's gate (branch
  # policy, approvers); one bound to `main` only by a job on main.
  subjects = {
    infra_apply = { for scope in local.scopes : scope => "${local.subject_prefix.infra}:environment:infra-${scope}" }
    ml_main     = "${local.subject_prefix.ml}:ref:refs/heads/main"
  }

  # google.subject is limited to 127 bytes (Workload Identity Federation
  # attribute mapping); a longer `sub` would be rejected at token exchange.
  all_subjects = concat(values(local.subjects.infra_apply), [local.subjects.ml_main])

  principal = {
    infra_any_ref = "principalSet://iam.googleapis.com/${local.pool}/attribute.repository_id/${var.infra_repository.id}"
    ml_any_ref    = "principalSet://iam.googleapis.com/${local.pool}/attribute.repository_id/${var.ml_repository.id}"
    infra_apply   = { for scope, sub in local.subjects.infra_apply : scope => "principal://iam.googleapis.com/${local.pool}/subject/${sub}" }
    ml_main       = "principal://iam.googleapis.com/${local.pool}/subject/${local.subjects.ml_main}"
  }

  state_bucket_resource = "projects/_/buckets/${var.state_bucket}"

  # Google-managed service agents, by their documented formats. They exist
  # once the API is enabled (services.tf).
  #   container-engine-robot  GKE: encrypts Kubernetes Secrets in etcd
  #   compute-system          Compute Engine: encrypts node boot disks
  number = { for key, p in data.google_project.this : key => p.number }
  gke_agent = {
    for c in local.clusters : c => "serviceAccount:service-${local.number[c]}@container-engine-robot.iam.gserviceaccount.com"
  }
  compute_agent = {
    for c in local.clusters : c => "serviceAccount:service-${local.number[c]}@compute-system.iam.gserviceaccount.com"
  }
}
