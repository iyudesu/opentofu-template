# AWS stack: composes network -> compute -> load balancer -> EKS -> RDS -> ECR.
# Each building block is switched on/off by var.features (count = 0 | 1).
terraform {
  required_providers {
    aws = { source = "hashicorp/aws", version = ">= 6.0" }
  }
}

locals {
  # t-shirt size -> AWS SKU (override per cloud with var.instance_types)
  vm_types   = { small = "t3.small", medium = "t3.medium", large = "m6i.large" }
  node_types = { small = "t3.medium", medium = "t3.large", large = "m6i.xlarge" }
  db_types   = { small = "db.t4g.micro", medium = "db.t4g.medium", large = "db.m6g.large" }

  vm_type   = coalesce(var.instance_types.vm, local.vm_types[var.profile.vm_size])
  node_type = coalesce(var.instance_types.node, local.node_types[var.profile.node_size])
  db_type   = coalesce(var.instance_types.db, local.db_types[var.profile.db_size])

  nat_mode = !var.features.nat_gateway ? "none" : (var.profile.high_availability ? "per_az" : "single")
}

module "network" {
  source   = "../network"
  name     = var.name
  cidr     = var.network_cidr
  zones    = var.zones
  nat_mode = local.nat_mode
  tags     = var.tags
}

module "compute" {
  source         = "../compute"
  count          = var.features.compute ? 1 : 0
  name           = var.name
  vpc_id         = module.network.vpc_id
  vpc_cidr       = module.network.vpc_cidr
  subnet_ids     = module.network.private_subnet_ids
  instance_count = var.profile.vm_count
  instance_type  = local.vm_type
  app_port       = var.app_port
  user_data      = var.user_data
  tags           = var.tags
}

module "load_balancer" {
  source              = "../loadbalancer"
  count               = var.features.load_balancer ? 1 : 0
  name                = var.name
  vpc_id              = module.network.vpc_id
  vpc_cidr            = module.network.vpc_cidr
  public_subnet_ids   = module.network.public_subnet_ids
  target_ids          = var.features.compute ? module.compute[0].instance_ids : []
  target_count        = var.features.compute ? var.profile.vm_count : 0
  target_port         = var.app_port
  allowed_cidrs       = var.lb_allowed_cidrs
  deletion_protection = var.profile.deletion_protection
  tags                = var.tags
}

module "kubernetes" {
  source              = "../kubernetes"
  count               = var.features.kubernetes ? 1 : 0
  name                = var.name
  region              = var.region
  kubernetes_version  = var.kubernetes_version
  subnet_ids          = module.network.private_subnet_ids
  admin_cidrs         = var.admin_cidrs
  node_instance_type  = local.node_type
  node_min            = var.profile.node_min
  node_max            = var.profile.node_max
  node_desired        = var.profile.node_desired
  spot                = var.profile.spot_nodes
  deletion_protection = var.profile.deletion_protection
  tags                = var.tags
}

module "database" {
  source                = "../database"
  count                 = var.features.database ? 1 : 0
  name                  = var.name
  vpc_id                = module.network.vpc_id
  vpc_cidr              = module.network.vpc_cidr
  subnet_ids            = module.network.database_subnet_ids
  instance_class        = local.db_type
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
  repositories        = var.registry_repositories
  deletion_protection = var.profile.deletion_protection
  tags                = var.tags
}

# Warn (does not fail) when nodes/VMs would have no route to the internet.
check "egress_for_private_workloads" {
  assert {
    condition     = var.features.nat_gateway || !(var.features.kubernetes || var.features.compute)
    error_message = "features.nat_gateway is off: private VMs / EKS nodes cannot pull packages or images unless you add VPC endpoints."
  }
}
