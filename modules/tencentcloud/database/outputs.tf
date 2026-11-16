output "endpoint" {
  value = tencentcloud_postgresql_instance.this.private_access_ip
}

output "port" {
  value = tencentcloud_postgresql_instance.this.private_access_port
}

output "username" {
  value = "app_admin"
}

output "password" {
  value     = random_password.root.result
  sensitive = true
}
