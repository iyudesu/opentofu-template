# Azure Kubernetes: AKS with Azure CNI Overlay, a user-assigned control-plane
# identity (granted Network Contributor on the VNet before the cluster exists),
# autoscaling system node pool, OIDC + workload identity enabled.
terraform {
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = ">= 4.0" }
  }
}

resource "azurerm_user_assigned_identity" "aks" {
  name                = "${var.name}-aks-identity"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_role_assignment" "aks_network" {
  scope                = var.network_scope_id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.aks.principal_id
}

# Separate, pre-created kubelet identity: its object ID is known before the
# cluster exists, so registry pull rights can be granted up front.
resource "azurerm_user_assigned_identity" "kubelet" {
  name                = "${var.name}-kubelet-identity"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_role_assignment" "aks_kubelet_operator" {
  scope                = azurerm_user_assigned_identity.kubelet.id
  role_definition_name = "Managed Identity Operator"
  principal_id         = azurerm_user_assigned_identity.aks.principal_id
}

# COST: control plane free on the Free tier, ~USD 0.10/h on Standard (SLA),
# plus the VM price of every node.
resource "azurerm_kubernetes_cluster" "this" {
  name                      = "${var.name}-aks"
  location                  = var.location
  resource_group_name       = var.resource_group_name
  dns_prefix                = var.name
  kubernetes_version        = var.kubernetes_version
  sku_tier                  = var.sku_tier
  oidc_issuer_enabled       = true
  workload_identity_enabled = true
  tags                      = var.tags

  default_node_pool {
    name                        = "system"
    vm_size                     = var.node_vm_size
    vnet_subnet_id              = var.subnet_id
    auto_scaling_enabled        = true
    min_count                   = var.node_min
    max_count                   = var.node_max
    node_count                  = var.node_desired
    zones                       = length(var.zones) > 0 ? var.zones : null
    os_disk_size_gb             = 64
    temporary_name_for_rotation = "systemtmp"
    tags                        = var.tags

    upgrade_settings {
      max_surge = "10%"
    }
  }

  # Manual = classic node pools + cluster autoscaler ("Auto" enables Node Auto-Provisioning).
  node_provisioning_profile {
    mode = "Manual"
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.aks.id]
  }

  kubelet_identity {
    client_id                 = azurerm_user_assigned_identity.kubelet.client_id
    object_id                 = azurerm_user_assigned_identity.kubelet.principal_id
    user_assigned_identity_id = azurerm_user_assigned_identity.kubelet.id
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    pod_cidr            = var.pod_cidr
    service_cidr        = var.service_cidr
    dns_service_ip      = cidrhost(var.service_cidr, 10)
    load_balancer_sku   = "standard"
    outbound_type       = var.nat_enabled ? "userAssignedNATGateway" : "loadBalancer"
  }

  dynamic "api_server_access_profile" {
    for_each = length(var.admin_cidrs) > 0 ? [1] : []
    content {
      authorized_ip_ranges = var.admin_cidrs
    }
  }

  lifecycle {
    ignore_changes = [default_node_pool[0].node_count] # owned by the autoscaler
  }

  depends_on = [azurerm_role_assignment.aks_network, azurerm_role_assignment.aks_kubelet_operator]
}

resource "azurerm_management_lock" "aks" {
  count      = var.deletion_protection ? 1 : 0
  name       = "${var.name}-aks-lock"
  scope      = azurerm_kubernetes_cluster.this.id
  lock_level = "CanNotDelete"
  notes      = "Managed by OpenTofu: set profile deletion_protection=false to remove."
}
