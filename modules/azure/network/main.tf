# Azure network: VNet + public/private/aks/database subnets + optional NAT gateway.
# Azure subnets are regional (not zonal), so there is one subnet per tier.
# IP plan (newbits = 4 on the VNet CIDR):
#   index 0 public (App Gateway / Bastion later)   index 4 private (VMs)
#   index 5 aks (nodes; pods use an overlay CIDR)  index 8 database (delegated)
terraform {
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = ">= 4.0" }
  }
}

locals {
  subnets = {
    public   = cidrsubnet(var.cidr, 4, 0)
    private  = cidrsubnet(var.cidr, 4, 4)
    aks      = cidrsubnet(var.cidr, 4, 5)
    database = cidrsubnet(var.cidr, 4, 8)
  }
  nat_subnets = var.nat_enabled ? toset(["private", "aks"]) : toset([])
}

resource "azurerm_virtual_network" "this" {
  name                = "${var.name}-vnet"
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = [var.cidr]
  tags                = var.tags
}

resource "azurerm_subnet" "this" {
  for_each                        = local.subnets
  name                            = each.key
  resource_group_name             = var.resource_group_name
  virtual_network_name            = azurerm_virtual_network.this.name
  address_prefixes                = [each.value]
  default_outbound_access_enabled = false # private by default; egress via NAT

  dynamic "delegation" {
    for_each = each.key == "database" ? [1] : []
    content {
      name = "postgres-flexible"
      service_delegation {
        name    = "Microsoft.DBforPostgreSQL/flexibleServers"
        actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
      }
    }
  }
}

# ---- NAT (COST: ~USD 0.045/h + data processed + public IP) ----------------
resource "azurerm_public_ip" "nat" {
  count               = var.nat_enabled ? 1 : 0
  name                = "${var.name}-nat-pip"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_nat_gateway" "this" {
  count               = var.nat_enabled ? 1 : 0
  name                = "${var.name}-nat"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku_name            = "Standard"
  tags                = var.tags
}

resource "azurerm_nat_gateway_public_ip_association" "this" {
  count                = var.nat_enabled ? 1 : 0
  nat_gateway_id       = azurerm_nat_gateway.this[0].id
  public_ip_address_id = azurerm_public_ip.nat[0].id
}

resource "azurerm_subnet_nat_gateway_association" "this" {
  for_each       = local.nat_subnets
  subnet_id      = azurerm_subnet.this[each.key].id
  nat_gateway_id = azurerm_nat_gateway.this[0].id
}
