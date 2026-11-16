output "name" {
  value = azurerm_kubernetes_cluster.this.name
}

output "endpoint" {
  value = azurerm_kubernetes_cluster.this.fqdn
}

output "kubeconfig_command" {
  value = "az aks get-credentials --resource-group ${var.resource_group_name} --name ${azurerm_kubernetes_cluster.this.name}"
}

output "kubelet_object_id" {
  description = "Kubelet identity - grant it AcrPull on the registry."
  value       = azurerm_user_assigned_identity.kubelet.principal_id
}
