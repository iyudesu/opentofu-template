output "endpoint" {
  value = aws_db_instance.this.address
}

output "port" {
  value = aws_db_instance.this.port
}

output "username" {
  value = aws_db_instance.this.username
}

output "password_reference" {
  description = "Secrets Manager ARN that holds the master password."
  value       = try(aws_db_instance.this.master_user_secret[0].secret_arn, null)
}
