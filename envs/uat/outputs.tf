output "environment" {
  value = module.platform.environment
}

output "enabled_clouds" {
  value = module.platform.enabled_clouds
}

output "profile" {
  description = "Effective sizing profile for this environment."
  value       = module.platform.profile
}

output "clouds" {
  description = "Full per-cloud summary (network, compute, LB, Kubernetes, DB, registry)."
  value = merge(
    { for k, m in module.aws : k => m.summary },
    { for k, m in module.azure : k => m.summary },
    { for k, m in module.gcp : k => m.summary },
    { for k, m in module.tencentcloud : k => m.summary },
  )
}

output "endpoints" {
  description = "App URL and kubeconfig command per cloud."
  value = {
    for k, s in merge(
      { for k, m in module.aws : k => m.summary },
      { for k, m in module.azure : k => m.summary },
      { for k, m in module.gcp : k => m.summary },
      { for k, m in module.tencentcloud : k => m.summary },
      ) : k => {
      app_url    = try(s.load_balancer.url, null)
      kubeconfig = try(s.kubernetes.kubeconfig_command, null)
    }
  }
}

output "database_passwords" {
  description = "Generated DB admin passwords (AWS keeps its own in Secrets Manager). Read: tofu output -json database_passwords"
  sensitive   = true
  value = merge(
    { for k, m in module.azure : k => m.database_password },
    { for k, m in module.gcp : k => m.database_password },
    { for k, m in module.tencentcloud : k => m.database_password },
  )
}
