# Azure stack: resource group -> VNet -> VMs -> Standard LB -> AKS -> PostgreSQL -> ACR.
# Each building block is switched on/off by var.features (count = 0 | 1).
terraform {
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = ">= 4.0" }
    random  = { source = "hashicorp/random", version = ">= 3.5" }
    tls     = { source = "hashicorp/tls", version = ">= 4.0" }
  }
}

locals {
  # t-shirt size -> Azure SKU (override per cloud with var.instance_types)
  vm_types   = { small = "Standard_B2s", medium = "Standard_B2ms", large = "Standard_D2s_v5" }
  node_types = { small = "Standard_B2ms", medium = "Standard_D2s_v5", large = "Standard_D4s_v5" }
  db_types   = { small = "B_Standard_B1ms", medium = "GP_Standard_D2ds_v5", large = "GP_Standard_D4ds_v5" }

  vm_type   = coalesce(var.instance_types.vm, local.vm_types[var.profile.vm_size])
  node_type = coalesce(var.instance_types.node, local.node_types[var.profile.node_size])
  db_type   = coalesce(var.instance_types.db, local.db_types[var.profile.db_size])
}

resource "azurerm_resource_group" "this" {
  name     = "${var.name}-rg"
  location = var.region
  tags     = var.tags
}

module "network" {
  source              = "../network"
  name                = var.name
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  cidr                = var.network_cidr
  nat_enabled         = var.features.nat_gateway
  tags                = var.tags
}

module "compute" {
  source              = "../compute"
  count               = var.features.compute ? 1 : 0
  name                = var.name
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  subnet_id           = module.network.subnet_ids["private"]
  zones               = var.zones
  instance_count      = var.profile.vm_count
  vm_size             = local.vm_type
  app_port            = var.app_port
  allowed_cidrs       = var.lb_allowed_cidrs
  user_data           = var.user_data
  ssh_public_key      = var.ssh_public_key
  tags                = var.tags
}

module "load_balancer" {
  source              = "../loadbalancer"
  count               = var.features.load_balancer ? 1 : 0
  name                = var.name
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  target_nic_ids      = var.features.compute ? module.compute[0].nic_ids : []
  target_count        = var.features.compute ? var.profile.vm_count : 0
  target_port         = var.app_port
  tags                = var.tags
}

module "kubernetes" {
  source              = "../kubernetes"
  count               = var.features.kubernetes ? 1 : 0
  name                = var.name
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  network_scope_id    = azurerm_resource_group.this.id
  subnet_id           = module.network.subnet_ids["aks"]
  zones               = var.zones
  kubernetes_version  = var.kubernetes_version
  sku_tier            = var.profile.high_availability ? "Standard" : "Free"
  node_vm_size        = local.node_type
  node_min            = var.profile.node_min
  node_max            = var.profile.node_max
  node_desired        = var.profile.node_desired
  nat_enabled         = var.features.nat_gateway
  admin_cidrs         = var.admin_cidrs
  deletion_protection = var.profile.deletion_protection
  tags                = var.tags

  # AKS validates that the NAT gateway is attached to the node subnet at create time.
  depends_on = [module.network]
}

module "database" {
  source                = "../database"
  count                 = var.features.database ? 1 : 0
  name                  = var.name
  location              = azurerm_resource_group.this.location
  resource_group_name   = azurerm_resource_group.this.name
  vnet_id               = module.network.vnet_id
  subnet_id             = module.network.subnet_ids["database"]
  zones                 = var.zones
  sku_name              = local.db_type
  storage_gb            = var.profile.db_storage_gb
  high_availability     = var.profile.high_availability
  backup_retention_days = var.profile.backup_retention_days
  deletion_protection   = var.profile.deletion_protection
  tags                  = var.tags
}

module "registry" {
  source                   = "../registry"
  count                    = var.features.registry ? 1 : 0
  name                     = var.name
  location                 = azurerm_resource_group.this.location
  resource_group_name      = azurerm_resource_group.this.name
  repositories             = var.registry_repositories
  sku                      = var.profile.high_availability ? "Standard" : "Basic"
  grant_pull_to_kubernetes = var.features.kubernetes
  kubelet_object_id        = var.features.kubernetes ? module.kubernetes[0].kubelet_object_id : null
  tags                     = var.tags
}

check "egress_for_private_workloads" {
  assert {
    condition     = var.features.nat_gateway || !var.features.compute
    error_message = "features.nat_gateway is off: new Azure subnets have no default outbound access, so VMs cannot install packages."
  }
}

check "database_ha_needs_general_purpose_sku" {
  assert {
    condition     = !(var.features.database && var.profile.high_availability && startswith(local.db_type, "B_"))
    error_message = "Burstable (B_) PostgreSQL SKUs do not support high availability - HA will be skipped."
  }
}
