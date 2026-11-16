output "address" {
  value = aws_lb.this.dns_name
}

output "url" {
  value = "http://${aws_lb.this.dns_name}"
}

output "arn" {
  value = aws_lb.this.arn
}
