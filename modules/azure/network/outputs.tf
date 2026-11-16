output "vnet_id" {
  value = azurerm_virtual_network.this.id
}

output "vnet_cidr" {
  value = var.cidr
}

output "subnet_ids" {
  description = "Map of tier -> subnet ID (public, private, aks, database)."
  value       = { for k, s in azurerm_subnet.this : k => s.id }
}

output "nat_public_ips" {
  value = azurerm_public_ip.nat[*].ip_address
}

# Exposed so dependants can wait until egress is wired up.
output "nat_association_ids" {
  value = [for a in azurerm_subnet_nat_gateway_association.this : a.id]
}
