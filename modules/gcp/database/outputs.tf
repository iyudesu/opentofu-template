output "endpoint" {
  value = google_sql_database_instance.this.private_ip_address
}

output "port" {
  value = 5432
}

output "username" {
  value = google_sql_user.admin.name
}

output "password" {
  value     = random_password.admin.result
  sensitive = true
}

output "connection_name" {
  value = google_sql_database_instance.this.connection_name
}
