output "endpoint" {
  value = azurerm_postgresql_flexible_server.this.fqdn
}

output "port" {
  value = 5432
}

output "username" {
  value = azurerm_postgresql_flexible_server.this.administrator_login
}

output "password" {
  value     = random_password.admin.result
  sensitive = true
}
