output "vpc_id" {
  value = tencentcloud_vpc.this.id
}

output "vpc_cidr" {
  value = var.cidr
}

output "public_subnet_ids" {
  value = [for z in var.zones : tencentcloud_subnet.public[z].id]
}

output "private_subnet_ids" {
  value = [for z in var.zones : tencentcloud_subnet.private[z].id]
}

output "database_subnet_ids" {
  value = [for z in var.zones : tencentcloud_subnet.database[z].id]
}

output "nat_public_ips" {
  value = tencentcloud_eip.nat[*].public_ip
}

output "nat_product_version" {
  value = var.nat_product_version
}
