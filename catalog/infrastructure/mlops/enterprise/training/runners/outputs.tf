output "private_key_secret" {
  description = "Secret Manager secret the administrator adds the training App's private key to (README §6.3)."
  value       = module.arc.private_key_secret
}
