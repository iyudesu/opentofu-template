# Azure database: PostgreSQL Flexible Server injected into a delegated subnet
# (private access only) with its own private DNS zone.
terraform {
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = ">= 4.0" }
    random  = { source = "hashicorp/random", version = ">= 3.5" }
  }
}

locals {
  # Flexible Server only accepts these storage sizes (GB): round the request up.
  allowed_storage_gb = [32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 16384, 32768]
  storage_gb         = [for s in local.allowed_storage_gb : s if s >= var.storage_gb][0]
}

resource "random_string" "suffix" {
  length  = 5
  special = false
  upper   = false
}

resource "random_password" "admin" {
  length           = 32
  special          = true
  override_special = "!#%*-_=+"
}

resource "azurerm_private_dns_zone" "this" {
  name                = "${var.name}.private.postgres.database.azure.com"
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "this" {
  name                = "${var.name}-pg-link"
  private_dns_zone_id = azurerm_private_dns_zone.this.id
  virtual_network_id  = var.vnet_id
  tags                = var.tags
}

# COST: compute-hours + storage + backup; ZoneRedundant HA doubles compute.
resource "azurerm_postgresql_flexible_server" "this" {
  name                          = "${var.name}-pg-${random_string.suffix.result}"
  location                      = var.location
  resource_group_name           = var.resource_group_name
  version                       = var.engine_version
  sku_name                      = var.sku_name
  storage_mb                    = local.storage_gb * 1024
  auto_grow_enabled             = true
  backup_retention_days         = max(7, var.backup_retention_days) # Azure minimum is 7
  delegated_subnet_id           = var.subnet_id
  private_dns_zone_id           = azurerm_private_dns_zone.this.id
  public_network_access_enabled = false
  administrator_login           = "app_admin"
  administrator_password        = random_password.admin.result
  zone                          = length(var.zones) > 0 ? var.zones[0] : null
  tags                          = var.tags

  dynamic "high_availability" {
    for_each = var.high_availability && length(var.zones) > 1 && !startswith(var.sku_name, "B_") ? [1] : []
    content {
      mode                      = "ZoneRedundant"
      standby_availability_zone = var.zones[1]
    }
  }

  lifecycle {
    ignore_changes = [zone, high_availability[0].standby_availability_zone] # Azure may swap them on failover
  }

  depends_on = [azurerm_private_dns_zone_virtual_network_link.this]
}

resource "azurerm_postgresql_flexible_server_database" "app" {
  name      = "app"
  server_id = azurerm_postgresql_flexible_server.this.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

resource "azurerm_management_lock" "db" {
  count      = var.deletion_protection ? 1 : 0
  name       = "${var.name}-pg-lock"
  scope      = azurerm_postgresql_flexible_server.this.id
  lock_level = "CanNotDelete"
  notes      = "Managed by OpenTofu: set profile deletion_protection=false to remove."
}
