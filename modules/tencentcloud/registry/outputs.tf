output "url" {
  value = "${local.instance_name}.tencentcloudcr.com"
}

output "repository_urls" {
  description = "TCR creates repositories on first push into the namespace."
  value       = { for r in var.repositories : r => "${local.instance_name}.tencentcloudcr.com/${local.namespace}/${r}" }
}
