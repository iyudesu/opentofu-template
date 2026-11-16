output "environment" {
  value = var.environment
}

output "profile" {
  description = "Effective sizing profile after overrides (includes az_count)."
  value       = local.profile
}

output "stack_profile" {
  description = "Profile in the shape the cloud stacks expect."
  value       = local.stack_profile
}

output "enabled_clouds" {
  value = sort(keys(local.targets))
}

output "stacks" {
  description = "Per enabled cloud: everything its stack module needs (drives module for_each)."
  value       = local.stacks
}
