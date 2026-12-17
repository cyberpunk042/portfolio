output "argocd_capability_arn" {
  description = "Argo CD capability."
  value       = aws_eks_capability.argocd.arn
}

output "argocd_role_arn" {
  description = "Argo CD capability role (its access entry carries the deploy permissions)."
  value       = aws_iam_role.argocd.arn
}

output "app_namespaces" {
  description = "Namespaces Argo CD may deploy to; the gitops root creates them."
  value       = local.app_namespaces
}

output "cluster_arn" {
  description = "Cluster ARN: what Argo CD registers the cluster by."
  value       = module.eks.arn
}

output "cluster_name" {
  description = "Cluster name."
  value       = module.eks.name
}

output "github_connection_arn" {
  description = "The account's GitHub connection (Argo CD repository URLs are built from it)."
  value       = data.aws_codestarconnections_connection.github.arn
}

output "runner_label_prefix" {
  description = "runs-on prefix of the in-VPC runner: append -<run_id>-<run_attempt>."
  value       = "codebuild-${aws_codebuild_project.runner.name}"
}
