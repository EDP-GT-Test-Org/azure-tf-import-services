output "iam_user_access_output" {
  value       = module.core_iam_user_access
  description = "The IAM module user access output for the postgreSQL DB."
}

output "iam_service_provider_output" {
  value       = module.core_iam_service_provider
  description = "The IAM module service provider output."
}

output "iam_managed_group_output" {
  value       = module.core_iam_managed_group_access
  description = "The IAM module managed group output."
}

