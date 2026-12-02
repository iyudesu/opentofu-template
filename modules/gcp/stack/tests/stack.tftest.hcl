# Zero-cost unit tests for the GCP stack: every provider call is mocked,
# no credentials are needed and nothing is created in GCP.
#   cd modules/gcp/stack && tofu init -backend=false && tofu test

# The google provider validates some ID formats even on mocked values.
mock_provider "google" {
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

mock_provider "random" {}

# Give the load balancer a realistic IP (the PSA range address is configured, so
# a type-wide default would clash with it).
override_resource {
  target = module.load_balancer[0].google_compute_global_address.this
  values = { address = "34.120.0.10" }
}

variables {
  name         = "dojo-dev-gcp"
  environment  = "dev"
  region       = "asia-southeast1"
  zones        = ["asia-southeast1-a", "asia-southeast1-b"]
  network_cidr = "10.30.0.0/16"
  account_id   = "mock-project"
  user_data    = "#!/bin/bash\necho hello"
  admin_cidrs  = ["203.0.113.10/32"]
  tags         = { project = "dojo", environment = "dev", "Managed By" = "OpenTofu" }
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
    vm_count              = 3
    node_size             = "small"
    node_min              = 1
    node_max              = 2
    node_desired          = 1
    spot_nodes            = true
    db_size               = "small"
    db_storage_gb         = 10
    high_availability     = false
    deletion_protection   = false
    backup_retention_days = 1
  }
}

run "all_features_dev_profile" {
  command = apply

  assert {
    condition     = length(module.compute[0].instance_ids) == 3
    error_message = "vm_count not honoured."
  }
  assert {
    condition     = module.compute[0].group_count == 2
    error_message = "Expected one instance group per zone that has VMs."
  }
  assert {
    condition     = output.summary.load_balancer.url == "http://34.120.0.10"
    error_message = "LB URL output is wrong."
  }
  assert {
    condition     = output.summary.registry.url == "asia-southeast1-docker.pkg.dev/mock-project/dojo-dev-gcp-docker"
    error_message = "Registry URL output is wrong."
  }
  assert {
    condition     = output.summary.kubernetes.kubeconfig_command == "gcloud container clusters get-credentials dojo-dev-gcp --location asia-southeast1-a --project mock-project"
    error_message = "Non-HA profile must use a zonal cluster."
  }
  assert {
    condition     = local.labels["managed_by"] == "opentofu"
    error_message = "Labels must be sanitised for GCP."
  }
  assert {
    condition     = length(google_project_service.this) == 7
    error_message = "Expected the seven APIs needed by all features."
  }
}

run "prod_profile_uses_regional_cluster" {
  command = plan

  variables {
    zones = ["asia-southeast1-a", "asia-southeast1-b", "asia-southeast1-c"]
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
    condition     = output.summary.kubernetes.kubeconfig_command == "gcloud container clusters get-credentials dojo-dev-gcp --location asia-southeast1 --project mock-project"
    error_message = "HA profile must use a regional cluster."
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
    condition     = output.summary.compute == null && output.summary.database == null
    error_message = "Disabled features must not create anything."
  }
  assert {
    condition     = length(google_project_service.this) == 2
    error_message = "Only compute + iam APIs should be enabled."
  }
}
