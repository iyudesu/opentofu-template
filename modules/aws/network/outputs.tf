output "vpc_id" {
  value = aws_vpc.this.id
}

output "vpc_cidr" {
  value = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  value = [for z in var.zones : aws_subnet.public[z].id]
}

output "private_subnet_ids" {
  value = [for z in var.zones : aws_subnet.private[z].id]
}

output "database_subnet_ids" {
  value = [for z in var.zones : aws_subnet.database[z].id]
}

output "nat_public_ips" {
  description = "Egress IPs (add these to partner allowlists)."
  value       = [for e in aws_eip.nat : e.public_ip]
}
