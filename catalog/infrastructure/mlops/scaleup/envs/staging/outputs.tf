output "environment_variables" {
  description = "The variables of the ML repository's GitHub environment, as set by this root."
  value       = module.serving.environment_variables
}

output "service_url" {
  description = "HTTPS URL of the model service."
  value       = module.serving.service_url
}

output "prediction_table" {
  description = "Where this environment's prediction log lands."
  value       = module.serving.prediction_table
}
