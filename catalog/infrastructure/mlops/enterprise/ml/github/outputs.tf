output "ml_repository_variables" {
  description = "The ML repository's variables, as set by this root (pipeline README §5.1, same names)."
  value       = local.ml_variables
}

output "runner_groups" {
  description = "Runner groups the scale sets register into (training/runners, serving/platform)."
  value = {
    ml_training = github_actions_runner_group.ml_training.name
    ml_deploy   = github_actions_runner_group.ml_deploy.name
  }
}
