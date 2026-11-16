output "address" {
  value = azurerm_public_ip.lb.ip_address
}

output "url" {
  value = "http://${azurerm_public_ip.lb.ip_address}"
}
