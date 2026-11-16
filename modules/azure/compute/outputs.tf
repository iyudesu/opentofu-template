output "instance_ids" {
  value = azurerm_linux_virtual_machine.this[*].id
}

output "private_ips" {
  value = azurerm_network_interface.this[*].private_ip_address
}

output "nic_ids" {
  value = azurerm_network_interface.this[*].id
}

output "nic_ip_configuration_name" {
  value = "internal"
}

output "generated_ssh_private_key" {
  description = "Only set when no ssh_public_key was supplied."
  value       = try(tls_private_key.ssh[0].private_key_openssh, null)
  sensitive   = true
}
