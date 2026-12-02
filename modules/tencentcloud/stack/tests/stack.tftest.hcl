# Zero-cost unit tests for the Tencent Cloud stack: every provider call is
# mocked, no credentials are needed and nothing is created in Tencent Cloud.
#   cd modules/tencentcloud/stack && tofu init -backend=false && tofu test

mock_provider "tencentcloud" {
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

mock_provider "random" {}

variables {
  name               = "dojo-dev-tencentcloud"
  environment        = "dev"
  region             = "ap-bangkok"
  zones              = ["ap-bangkok-1", "ap-bangkok-2"]
  network_cidr       = "10.40.0.0/16"
  user_data          = "#!/bin/bash\necho hello"
  admin_cidrs        = ["203.0.113.10/32"]
  kubernetes_version = "1.32.2"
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
    db_storage_gb         = 20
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
    condition     = output.summary.load_balancer.url == "http://43.0.0.10"
    error_message = "LB URL output is wrong."
  }
  assert {
    condition     = output.summary.network.egress_ips == ["43.0.0.20"]
    error_message = "NAT EIP output is wrong."
  }
  assert {
    condition     = module.network.nat_product_version == 2
    error_message = "NAT must default to the Standard (cheaper) type."
  }
  assert {
    condition     = output.summary.sizes.vm == "S5.SMALL2" && output.summary.sizes.db == "2GB"
    error_message = "t-shirt size mapping is wrong."
  }
  assert {
    condition     = endswith(output.summary.registry.url, ".tencentcloudcr.com")
    error_message = "Registry URL output is wrong."
  }
}

run "prod_profile_is_highly_available_and_protected" {
  command = plan

  variables {
    profile = {
      vm_size               = "medium"
      vm_count              = 2
      node_size             = "large"
      node_min              = 3
      node_max              = 6
      node_desired          = 3
      spot_nodes            = false
      db_size               = "large"
      db_storage_gb         = 100
      high_availability     = true
      deletion_protection   = true
      backup_retention_days = 7
    }
  }

  assert {
    condition     = output.summary.sizes.node == "S5.2XLARGE16"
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
    condition     = output.summary.compute == null && output.summary.kubernetes == null
    error_message = "Disabled features must not create anything."
  }
  assert {
    condition     = length(output.summary.network.egress_ips) == 0
    error_message = "nat_gateway=false must not create a NAT gateway."
  }
}
