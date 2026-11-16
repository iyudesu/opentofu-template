output "url" {
  value = azurerm_container_registry.this.login_server
}

output "repository_urls" {
  description = "ACR creates repositories on first push; these are the push targets."
  value       = { for r in var.repositories : r => "${azurerm_container_registry.this.login_server}/${var.name}/${r}" }
}
