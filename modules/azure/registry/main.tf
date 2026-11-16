# Azure container registry: ACR (admin user disabled) + optional AcrPull for AKS.
terraform {
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = ">= 4.0" }
    random  = { source = "hashicorp/random", version = ">= 3.5" }
  }
}

resource "random_string" "suffix" {
  length  = 5
  special = false
  upper   = false
}

# COST: Basic ~USD 0.167/day, Standard ~0.667/day, Premium ~1.667/day.
resource "azurerm_container_registry" "this" {
  # ACR names are global, alphanumeric only, 5-50 chars.
  name                = substr("${replace(var.name, "-", "")}acr${random_string.suffix.result}", 0, 50)
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = var.sku
  admin_enabled       = false
  tags                = var.tags
}

resource "azurerm_role_assignment" "aks_pull" {
  count                = var.grant_pull_to_kubernetes ? 1 : 0
  scope                = azurerm_container_registry.this.id
  role_definition_name = "AcrPull"
  principal_id         = var.kubelet_object_id
}
