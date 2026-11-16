# Tencent Cloud stack: VPC -> CVMs -> CLB -> TKE -> TencentDB for PostgreSQL -> TCR.
# Each building block is switched on/off by var.features (count = 0 | 1).
terraform {
  required_providers {
    tencentcloud = { source = "tencentcloudstack/tencentcloud", version = ">= 1.81" }
    random       = { source = "hashicorp/random", version = ">= 3.5" }
  }
}

locals {
  # t-shirt size -> Tencent SKU (override with var.instance_types; db = memory in GB)
  vm_types   = { small = "S5.SMALL2", medium = "S5.MEDIUM4", large = "S5.LARGE8" }
  node_types = { small = "S5.MEDIUM4", medium = "S5.LARGE8", large = "S5.2XLARGE16" }
  db_types   = { small = "2", medium = "4", large = "8" }

  vm_type   = coalesce(var.instance_types.vm, local.vm_types[var.profile.vm_size])
  node_type = coalesce(var.instance_types.node, local.node_types[var.profile.node_size])
  db_type   = coalesce(var.instance_types.db, local.db_types[var.profile.db_size])
}

module "network" {
  source      = "../network"
  name        = var.name
  cidr        = var.network_cidr
  zones       = var.zones
  nat_enabled = var.features.nat_gateway
  tags        = var.tags
}

module "compute" {
  source              = "../compute"
  count               = var.features.compute ? 1 : 0
  name                = var.name
  vpc_id              = module.network.vpc_id
  vpc_cidr            = module.network.vpc_cidr
  zones               = var.zones
  subnet_ids          = module.network.private_subnet_ids
  instance_count      = var.profile.vm_count
  instance_type       = local.vm_type
  app_port            = var.app_port
  user_data           = var.user_data
  ssh_public_key      = var.ssh_public_key
  deletion_protection = var.profile.deletion_protection
  tags                = var.tags
}

module "load_balancer" {
  source              = "../loadbalancer"
  count               = var.features.load_balancer ? 1 : 0
  name                = var.name
  vpc_id              = module.network.vpc_id
  target_ids          = var.features.compute ? module.compute[0].instance_ids : []
  target_count        = var.features.compute ? var.profile.vm_count : 0
  target_port         = var.app_port
  deletion_protection = var.profile.deletion_protection
  tags                = var.tags
}

module "kubernetes" {
  source              = "../kubernetes"
  count               = var.features.kubernetes ? 1 : 0
  name                = var.name
  region              = var.region
  vpc_id              = module.network.vpc_id
  vpc_cidr            = module.network.vpc_cidr
  subnet_ids          = module.network.private_subnet_ids
  kubernetes_version  = var.kubernetes_version
  cluster_level       = var.profile.high_availability ? "L20" : "L5"
  node_instance_type  = local.node_type
  node_min            = var.profile.node_min
  node_max            = var.profile.node_max
  node_desired        = var.profile.node_desired
  spot                = var.profile.spot_nodes
  admin_cidrs         = var.admin_cidrs
  deletion_protection = var.profile.deletion_protection
  tags                = var.tags
}

module "database" {
  source                = "../database"
  count                 = var.features.database ? 1 : 0
  name                  = var.name
  vpc_id                = module.network.vpc_id
  vpc_cidr              = module.network.vpc_cidr
  zones                 = var.zones
  subnet_ids            = module.network.database_subnet_ids
  memory_gb             = tonumber(local.db_type)
  storage_gb            = var.profile.db_storage_gb
  high_availability     = var.profile.high_availability
  backup_retention_days = var.profile.backup_retention_days
  deletion_protection   = var.profile.deletion_protection
  tags                  = var.tags
}

module "registry" {
  source              = "../registry"
  count               = var.features.registry ? 1 : 0
  name                = var.name
  region              = var.region
  vpc_id              = module.network.vpc_id
  subnet_id           = module.network.private_subnet_ids[0]
  repositories        = var.registry_repositories
  instance_type       = var.profile.high_availability ? "standard" : "basic"
  public_cidrs        = var.admin_cidrs
  deletion_protection = var.profile.deletion_protection
  tags                = var.tags
}

check "egress_for_private_workloads" {
  assert {
    condition     = var.features.nat_gateway || !(var.features.kubernetes || var.features.compute)
    error_message = "features.nat_gateway is off: private CVMs / TKE nodes cannot reach the internet."
  }
}
