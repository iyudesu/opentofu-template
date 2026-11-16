# Zero-cost tests for this environment root. Every provider is mocked: no
# credentials, no API calls, nothing created, no cost.
#   cd envs/<env> && tofu init -backend=false && tofu test
#
# This file is IDENTICAL in every envs/<env>/tests folder; assertions are
# written in terms of output.environment so they hold for dev/sit/uat/prod.

# ---- Mocks (same as modules/<cloud>/stack/tests) ----------------------------
# Cloud providers are configured with alias "by_cloud" + for_each in main.tf, so
# the mocks mirror that shape (one mocked instance per cloud key).
mock_provider "aws" {
  alias    = "by_cloud"
  for_each = { aws = true }

  mock_data "aws_ssm_parameter" {
    defaults = { value = "ami-0123456789abcdef0" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111111111111:role/mock-role" }
  }

  mock_resource "aws_lb" {
    defaults = {
      arn      = "arn:aws:elasticloadbalancing:ap-southeast-1:111111111111:loadbalancer/app/mock/0123456789abcdef"
      dns_name = "mock-alb.ap-southeast-1.elb.amazonaws.com"
    }
  }

  mock_resource "aws_lb_target_group" {
    defaults = { arn = "arn:aws:elasticloadbalancing:ap-southeast-1:111111111111:targetgroup/mock/0123456789abcdef" }
  }

  mock_resource "aws_eks_cluster" {
    defaults = {
      arn      = "arn:aws:eks:ap-southeast-1:111111111111:cluster/mock"
      endpoint = "https://MOCK.gr7.ap-southeast-1.eks.amazonaws.com"
    }
  }

  mock_resource "aws_ecr_repository" {
    defaults = { repository_url = "111111111111.dkr.ecr.ap-southeast-1.amazonaws.com/mock" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address = "mock-db.abcdefghij.ap-southeast-1.rds.amazonaws.com"
      port    = 5432
    }
  }
}

mock_provider "azurerm" {
  alias    = "by_cloud"
  for_each = { azure = true }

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

mock_provider "tls" {
  mock_resource "tls_private_key" {
    defaults = { public_key_openssh = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQCuPToAQ46PL2l+t9OcnhyW0luQWoOr8/PqxEifuAURV5KzoEyO0fiKMqJywvP9W8Gg+wktzYZCeayOQMaqXa49wJEv9iSaDnG/a30iBVC10dStt14bAD+eKiPEUzHqeVemeQXkr77SiG64OPmFZIHRn/b/ysWzP2YNiEHEl411NU5e5fBPK8MBFh5lZTUwldJlb4NH70uFsQsX0Zx69ryaMlUVntNRpZkAIpaZ+4avODkv4DJqHVyX8m/zbce4XCIlJzeiqDyuuw1c1s+/XPfa9fhICsGGzeBgE1GR8WXuLQXeNWz3Ev0By1BtCbqQs6JII9ehOAyLjZn2fguh4pRj mock-test-key" }
  }
}

mock_provider "google" {
  alias    = "by_cloud"
  for_each = { gcp = true }

  mock_resource "google_compute_network" {
    defaults = {
      id        = "projects/mock-project/global/networks/mock-vpc"
      self_link = "https://www.googleapis.com/compute/v1/projects/mock-project/global/networks/mock-vpc"
    }
  }
  mock_resource "google_compute_subnetwork" {
    defaults = {
      id        = "projects/mock-project/regions/asia-southeast1/subnetworks/mock-private"
      self_link = "https://www.googleapis.com/compute/v1/projects/mock-project/regions/asia-southeast1/subnetworks/mock-private"
    }
  }
  mock_resource "google_service_account" {
    defaults = { email = "mock@mock-project.iam.gserviceaccount.com" }
  }
}

mock_provider "tencentcloud" {
  alias    = "by_cloud"
  for_each = { tencentcloud = true }

  mock_data "tencentcloud_images" {
    defaults = {
      images = [{ image_id = "img-mockubuntu", image_name = "Ubuntu Server 24.04 LTS 64bit", architecture = "x86_64", created_time = "", image_creator = "", image_description = "", image_size = 20, image_source = "OFFICIAL", image_state = "NORMAL", image_type = "PUBLIC_IMAGE", os_name = "Ubuntu Server 24.04 LTS 64bit", platform = "Ubuntu", snapshots = [], support_cloud_init = true, sync_percent = 100 }]
    }
  }
  mock_resource "tencentcloud_clb_instance" {
    defaults = { clb_vips = ["43.0.0.10"] }
  }
  mock_resource "tencentcloud_eip" {
    defaults = { public_ip = "43.0.0.20" }
  }
}


override_resource {
  target = module.gcp["gcp"].module.load_balancer[0].google_compute_global_address.this
  values = { address = "34.120.0.10" }
}

# 1) Plan exactly what terraform.tfvars describes.
run "plan_this_environment_as_configured" {
  command = plan

  assert {
    condition     = contains(["dev", "sit", "uat", "prod"], output.environment)
    error_message = "Folder name must be dev, sit, uat or prod."
  }
  assert {
    condition     = output.profile.deletion_protection == (output.environment == "prod")
    error_message = "Only prod may (and must) have deletion protection."
  }
  assert {
    condition     = output.profile.high_availability == (output.environment == "prod")
    error_message = "Only prod should pay for HA."
  }
  assert {
    condition     = length(output.enabled_clouds) >= 1
    error_message = "terraform.tfvars should enable at least one cloud."
  }
}

# 2) Apply (mocked) the same environment on ALL four clouds with ALL features.
run "apply_all_clouds_all_features_mocked" {
  command = apply

  variables {
    features = {
      database = true
      registry = true
    }
    clouds = {
      aws = {
        region       = "ap-southeast-1"
        network_cidr = "10.10.0.0/16"
        account_id   = "111111111111"
      }
      azure = {
        region       = "southeastasia"
        network_cidr = "10.11.0.0/16"
        account_id   = "00000000-0000-0000-0000-000000000000"
      }
      gcp = {
        region       = "asia-southeast1"
        network_cidr = "10.12.0.0/16"
        account_id   = "mock-project"
      }
      tencentcloud = {
        region       = "ap-bangkok"
        network_cidr = "10.13.0.0/16"
      }
    }
  }

  assert {
    condition     = join(",", output.enabled_clouds) == "aws,azure,gcp,tencentcloud"
    error_message = "Expected one stack per cloud."
  }
  assert {
    condition     = alltrue([for c, e in output.endpoints : e.app_url != null && e.kubeconfig != null])
    error_message = "Every cloud should expose an app URL and a kubeconfig command."
  }
  assert {
    condition     = alltrue([for c, s in output.clouds : s.database != null && s.registry != null])
    error_message = "database/registry features were not applied."
  }
}

# 3) Decommission: a declared-but-disabled cloud loses its resources while its
#    provider instance stays alive to perform the destroy.
run "disable_one_cloud_after_apply" {
  command = plan

  variables {
    clouds = {
      aws = {
        region       = "ap-southeast-1"
        network_cidr = "10.10.0.0/16"
        account_id   = "111111111111"
      }
      azure = {
        enabled      = false
        region       = "southeastasia"
        network_cidr = "10.11.0.0/16"
        account_id   = "00000000-0000-0000-0000-000000000000"
      }
    }
  }

  assert {
    condition     = join(",", output.enabled_clouds) == "aws"
    error_message = "Disabled / removed clouds must drop out of the module for_each."
  }
}
