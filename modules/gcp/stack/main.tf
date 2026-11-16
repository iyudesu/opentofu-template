# GCP stack: APIs -> VPC -> VMs -> global HTTP LB -> GKE -> Cloud SQL -> Artifact Registry.
# Each building block is switched on/off by var.features (count = 0 | 1).
terraform {
  required_providers {
    google = { source = "hashicorp/google", version = ">= 6.0" }
    random = { source = "hashicorp/random", version = ">= 3.5" }
  }
}

locals {
  # t-shirt size -> GCP machine type / Cloud SQL tier (override with var.instance_types)
  vm_types   = { small = "e2-small", medium = "e2-medium", large = "e2-standard-2" }
  node_types = { small = "e2-medium", medium = "e2-standard-2", large = "e2-standard-4" }
  db_types   = { small = "db-f1-micro", medium = "db-custom-2-7680", large = "db-custom-4-16384" }

  vm_type   = coalesce(var.instance_types.vm, local.vm_types[var.profile.vm_size])
  node_type = coalesce(var.instance_types.node, local.node_types[var.profile.node_size])
  db_type   = coalesce(var.instance_types.db, local.db_types[var.profile.db_size])

  # GCP labels: lowercase letters, digits, "_" and "-" only.
  labels = { for k, v in var.tags : lower(replace(k, "/[^a-zA-Z0-9_-]/", "_")) => lower(replace(v, "/[^a-zA-Z0-9_-]/", "_")) }

  apis = toset(concat(
    ["compute.googleapis.com", "iam.googleapis.com"],
    var.features.kubernetes ? ["container.googleapis.com", "cloudresourcemanager.googleapis.com"] : [],
    var.features.database ? ["sqladmin.googleapis.com", "servicenetworking.googleapis.com"] : [],
    var.features.registry ? ["artifactregistry.googleapis.com"] : [],
  ))
}

# Enabling an API is free. Kept enabled on destroy so other workloads in the
# project are never broken by `tofu destroy`.
resource "google_project_service" "this" {
  for_each           = local.apis
  project            = var.account_id
  service            = each.value
  disable_on_destroy = false
}

module "network" {
  source      = "../network"
  name        = var.name
  region      = var.region
  cidr        = var.network_cidr
  nat_enabled = var.features.nat_gateway
  depends_on  = [google_project_service.this]
}

module "compute" {
  source           = "../compute"
  count            = var.features.compute ? 1 : 0
  name             = var.name
  network_id       = module.network.network_id
  subnet_self_link = module.network.private_subnet_self_link
  zones            = var.zones
  instance_count   = var.profile.vm_count
  machine_type     = local.vm_type
  app_port         = var.app_port
  user_data        = var.user_data
  labels           = local.labels
}

module "load_balancer" {
  source          = "../loadbalancer"
  count           = var.features.load_balancer ? 1 : 0
  name            = var.name
  instance_groups = var.features.compute ? module.compute[0].instance_groups : []
  group_count     = var.features.compute ? module.compute[0].group_count : 0
  target_port     = var.app_port
}

module "kubernetes" {
  source              = "../kubernetes"
  count               = var.features.kubernetes ? 1 : 0
  name                = var.name
  project_id          = var.account_id
  region              = var.region
  zones               = var.zones
  regional            = var.profile.high_availability
  network_id          = module.network.network_id
  subnet_id           = module.network.private_subnet_id
  pods_range_name     = module.network.pods_range_name
  services_range_name = module.network.services_range_name
  kubernetes_version  = var.kubernetes_version
  admin_cidrs         = var.admin_cidrs
  machine_type        = local.node_type
  node_min            = var.profile.node_min
  node_max            = var.profile.node_max
  node_desired        = var.profile.node_desired
  spot                = var.profile.spot_nodes
  deletion_protection = var.profile.deletion_protection
  labels              = local.labels
  depends_on          = [google_project_service.this]
}

module "database" {
  source                = "../database"
  count                 = var.features.database ? 1 : 0
  name                  = var.name
  region                = var.region
  network_id            = module.network.network_id
  psa_cidr              = module.network.psa_cidr
  tier                  = local.db_type
  storage_gb            = var.profile.db_storage_gb
  high_availability     = var.profile.high_availability
  backup_retention_days = var.profile.backup_retention_days
  deletion_protection   = var.profile.deletion_protection
  labels                = local.labels
  depends_on            = [google_project_service.this]
}

module "registry" {
  source       = "../registry"
  count        = var.features.registry ? 1 : 0
  name         = var.name
  project_id   = var.account_id
  region       = var.region
  repositories = var.registry_repositories
  labels       = local.labels
  depends_on   = [google_project_service.this]
}

check "egress_for_private_workloads" {
  assert {
    condition     = var.features.nat_gateway || !(var.features.kubernetes || var.features.compute)
    error_message = "features.nat_gateway is off: private VMs / GKE nodes cannot reach the internet (Google APIs still work via Private Google Access)."
  }
}
