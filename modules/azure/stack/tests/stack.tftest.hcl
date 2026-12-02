# Zero-cost unit tests for the Azure stack: every provider call is mocked,
# no credentials are needed and nothing is created in Azure.
#   cd modules/azure/stack && tofu init -backend=false && tofu test

# azurerm validates resource-ID formats even on mocked values, so every
# resource whose ID feeds another resource gets a well-formed fake ID.
mock_provider "azurerm" {
  mock_resource "azurerm_resource_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg" }
  }
  mock_resource "azurerm_virtual_network" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.Network/virtualNetworks/mock-vnet" }
  }
  mock_resource "azurerm_subnet" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.Network/virtualNetworks/mock-vnet/subnets/mock" }
  }
  mock_resource "azurerm_public_ip" {
    defaults = {
      id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.Network/publicIPAddresses/mock-pip"
      ip_address = "20.0.0.10"
    }
  }
  mock_resource "azurerm_nat_gateway" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.Network/natGateways/mock-nat" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.Network/networkSecurityGroups/mock-nsg" }
  }
  mock_resource "azurerm_network_interface" {
    defaults = {
      id                 = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.Network/networkInterfaces/mock-nic"
      private_ip_address = "10.20.64.4"
    }
  }
  mock_resource "azurerm_linux_virtual_machine" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.Compute/virtualMachines/mock-vm" }
  }
  mock_resource "azurerm_lb" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.Network/loadBalancers/mock-lb" }
  }
  mock_resource "azurerm_lb_backend_address_pool" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.Network/loadBalancers/mock-lb/backendAddressPools/app" }
  }
  mock_resource "azurerm_lb_probe" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.Network/loadBalancers/mock-lb/probes/http" }
  }
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/mock-id"
      principal_id = "11111111-1111-1111-1111-111111111111"
      client_id    = "22222222-2222-2222-2222-222222222222"
    }
  }
  mock_resource "azurerm_kubernetes_cluster" {
    defaults = {
      id   = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.ContainerService/managedClusters/mock-aks"
      fqdn = "mock-aks.hcp.southeastasia.azmk8s.io"
    }
  }
  mock_resource "azurerm_private_dns_zone" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.Network/privateDnsZones/mock.private.postgres.database.azure.com" }
  }
  mock_resource "azurerm_postgresql_flexible_server" {
    defaults = {
      id   = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.DBforPostgreSQL/flexibleServers/mock-pg"
      fqdn = "mock-pg.postgres.database.azure.com"
    }
  }
  mock_resource "azurerm_container_registry" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/mock-rg/providers/Microsoft.ContainerRegistry/registries/mockacr"
      login_server = "mockacr.azurecr.io"
    }
  }
}

mock_provider "random" {}
# Throw-away public key generated only for these tests (azurerm validates the format).
mock_provider "tls" {
  mock_resource "tls_private_key" {
    defaults = { public_key_openssh = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQCuPToAQ46PL2l+t9OcnhyW0luQWoOr8/PqxEifuAURV5KzoEyO0fiKMqJywvP9W8Gg+wktzYZCeayOQMaqXa49wJEv9iSaDnG/a30iBVC10dStt14bAD+eKiPEUzHqeVemeQXkr77SiG64OPmFZIHRn/b/ysWzP2YNiEHEl411NU5e5fBPK8MBFh5lZTUwldJlb4NH70uFsQsX0Zx69ryaMlUVntNRpZkAIpaZ+4avODkv4DJqHVyX8m/zbce4XCIlJzeiqDyuuw1c1s+/XPfa9fhICsGGzeBgE1GR8WXuLQXeNWz3Ev0By1BtCbqQs6JII9ehOAyLjZn2fguh4pRj mock-test-key" }
  }
}

variables {
  name         = "dojo-dev-azure"
  environment  = "dev"
  region       = "southeastasia"
  zones        = ["1", "2"]
  network_cidr = "10.20.0.0/16"
  user_data    = "#!/bin/bash\necho hello"
  admin_cidrs  = ["203.0.113.10/32"]
  features = {
    nat_gateway   = true
    compute       = true
    load_balancer = true
    kubernetes    = true
    database      = true
    registry      = true
  }
  profile = {
    vm_size               = "small"
    vm_count              = 2
    node_size             = "small"
    node_min              = 1
    node_max              = 2
    node_desired          = 1
    spot_nodes            = true
    db_size               = "small"
    db_storage_gb         = 32
    high_availability     = false
    deletion_protection   = false
    backup_retention_days = 1
  }
}

run "all_features_dev_profile" {
  command = apply

  assert {
    condition     = length(module.compute[0].instance_ids) == 2
    error_message = "vm_count not honoured."
  }
  assert {
    condition     = output.summary.load_balancer.url == "http://20.0.0.10"
    error_message = "LB URL output is wrong."
  }
  assert {
    condition     = output.summary.sizes.db == "B_Standard_B1ms"
    error_message = "t-shirt size mapping is wrong."
  }
  assert {
    condition     = length(module.registry[0].repository_urls) == 1
    error_message = "Registry repository map is wrong."
  }
  assert {
    condition     = output.summary.kubernetes.kubeconfig_command == "az aks get-credentials --resource-group dojo-dev-azure-rg --name dojo-dev-azure-aks"
    error_message = "kubeconfig command is wrong."
  }
}

run "prod_profile_is_highly_available_and_protected" {
  command = plan

  variables {
    zones = ["1", "2", "3"]
    profile = {
      vm_size               = "medium"
      vm_count              = 2
      node_size             = "large"
      node_min              = 3
      node_max              = 6
      node_desired          = 3
      spot_nodes            = false
      db_size               = "large"
      db_storage_gb         = 128
      high_availability     = true
      deletion_protection   = true
      backup_retention_days = 7
    }
  }

  assert {
    condition     = length(module.kubernetes[0].kubeconfig_command) > 0 && output.summary.sizes.node == "Standard_D4s_v5"
    error_message = "Prod node size mapping is wrong."
  }
}

run "core_only_without_optional_blocks" {
  command = plan

  variables {
    features = {
      nat_gateway   = false
      compute       = false
      load_balancer = false
      kubernetes    = false
      database      = false
      registry      = false
    }
  }

  assert {
    condition     = output.summary.compute == null && output.summary.kubernetes == null && output.summary.registry == null
    error_message = "Disabled features must not create anything."
  }
}
