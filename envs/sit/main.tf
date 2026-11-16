# ---------------------------------------------------------------------------
# Root module for ONE environment. The environment name is the FOLDER NAME
# (envs/dev -> "dev"), so a dev tfvars file can never deploy prod sizing.
#
# main.tf, variables.tf, outputs.tf and tests/ are IDENTICAL in envs/dev, sit,
# uat and prod (`make check` fails if they drift; `make sync-envs` copies dev
# to the others). Per-environment values live only in:
#   backend.tf        - where the state is stored
#   terraform.tfvars  - which clouds are declared/enabled, regions, CIDRs, features
#
# How multi-cloud works (two levels of OpenTofu for_each):
#   provider "<cloud>" { for_each = clouds DECLARED in tfvars }   -> credentials
#   module   "<cloud>" { for_each = clouds ENABLED  in tfvars }   -> resources
# A cloud that is not declared gets no provider instance, so it never asks for
# credentials. Keeping a declared-but-disabled entry keeps its provider alive
# long enough to destroy that cloud cleanly (see README "Remove a cloud").
# ---------------------------------------------------------------------------

terraform {
  required_version = ">= 1.9.0" # provider for_each

  required_providers {
    aws          = { source = "hashicorp/aws", version = "~> 6.0" }
    azurerm      = { source = "hashicorp/azurerm", version = "~> 5.0" }
    google       = { source = "hashicorp/google", version = "~> 8.0" }
    tencentcloud = { source = "tencentcloudstack/tencentcloud", version = "~> 1.83" }
    random       = { source = "hashicorp/random", version = "~> 3.6" }
    tls          = { source = "hashicorp/tls", version = "~> 4.0" }
  }
}

locals {
  environment = basename(abspath(path.root))
}

# ---- 1. Validate inputs + derive per-cloud settings (no cloud API calls) ------
module "platform" {
  source = "../../modules/platform"

  project               = var.project
  environment           = local.environment
  clouds                = var.clouds
  features              = var.features
  profile_overrides     = var.profile_overrides
  admin_cidrs           = var.admin_cidrs
  lb_allowed_cidrs      = var.lb_allowed_cidrs
  app_port              = var.app_port
  user_data             = var.user_data
  registry_repositories = var.registry_repositories
  tags                  = var.tags
}

# ---- 2. Providers: one instance per DECLARED cloud ----------------------------
# for_each must be known at `tofu init`, so it reads var.clouds directly.
# Credentials come from your shell / CLI login, never from code:
#   AWS    : AWS_PROFILE or `aws sso login`
#   Azure  : `az login`
#   GCP    : `gcloud auth application-default login`
#   Tencent: TENCENTCLOUD_SECRET_ID / TENCENTCLOUD_SECRET_KEY

provider "aws" {
  alias    = "by_cloud"
  for_each = { for k, c in var.clouds : k => c if k == "aws" }

  region = each.value.region
  # Refuses to touch any other AWS account when account_id is set.
  allowed_account_ids = try(each.value.account_id, null) == null ? null : [each.value.account_id]
}

provider "azurerm" {
  alias    = "by_cloud"
  for_each = { for k, c in var.clouds : k => c if k == "azure" }

  features {}
  subscription_id = try(each.value.account_id, null)
}

provider "google" {
  alias    = "by_cloud"
  for_each = { for k, c in var.clouds : k => c if k == "gcp" }

  project = try(each.value.account_id, null)
  region  = each.value.region
}

provider "tencentcloud" {
  alias    = "by_cloud"
  for_each = { for k, c in var.clouds : k => c if k == "tencentcloud" }

  region = each.value.region
}

# ---- 3. Cloud stacks: one instance per ENABLED cloud ----------------------------
# Every stack takes the same inputs (modules/_interface/variables.tf).

module "aws" {
  source    = "../../modules/aws/stack"
  for_each  = { for k, s in module.platform.stacks : k => s if k == "aws" }
  providers = { aws = aws.by_cloud[each.key] }

  name                  = each.value.name
  environment           = module.platform.environment
  region                = each.value.region
  zones                 = each.value.zones
  network_cidr          = each.value.cidr
  account_id            = each.value.account_id
  features              = each.value.features
  profile               = module.platform.stack_profile
  instance_types        = each.value.instance_types
  admin_cidrs           = var.admin_cidrs
  lb_allowed_cidrs      = var.lb_allowed_cidrs
  app_port              = var.app_port
  user_data             = each.value.user_data
  kubernetes_version    = each.value.kubernetes_version
  ssh_public_key        = var.ssh_public_key
  registry_repositories = var.registry_repositories
  tags                  = each.value.tags
}

module "azure" {
  source    = "../../modules/azure/stack"
  for_each  = { for k, s in module.platform.stacks : k => s if k == "azure" }
  providers = { azurerm = azurerm.by_cloud[each.key] }

  name                  = each.value.name
  environment           = module.platform.environment
  region                = each.value.region
  zones                 = each.value.zones
  network_cidr          = each.value.cidr
  account_id            = each.value.account_id
  features              = each.value.features
  profile               = module.platform.stack_profile
  instance_types        = each.value.instance_types
  admin_cidrs           = var.admin_cidrs
  lb_allowed_cidrs      = var.lb_allowed_cidrs
  app_port              = var.app_port
  user_data             = each.value.user_data
  kubernetes_version    = each.value.kubernetes_version
  ssh_public_key        = var.ssh_public_key
  registry_repositories = var.registry_repositories
  tags                  = each.value.tags
}

module "gcp" {
  source    = "../../modules/gcp/stack"
  for_each  = { for k, s in module.platform.stacks : k => s if k == "gcp" }
  providers = { google = google.by_cloud[each.key] }

  name                  = each.value.name
  environment           = module.platform.environment
  region                = each.value.region
  zones                 = each.value.zones
  network_cidr          = each.value.cidr
  account_id            = each.value.account_id
  features              = each.value.features
  profile               = module.platform.stack_profile
  instance_types        = each.value.instance_types
  admin_cidrs           = var.admin_cidrs
  lb_allowed_cidrs      = var.lb_allowed_cidrs
  app_port              = var.app_port
  user_data             = each.value.user_data
  kubernetes_version    = each.value.kubernetes_version
  ssh_public_key        = var.ssh_public_key
  registry_repositories = var.registry_repositories
  tags                  = each.value.tags
}

module "tencentcloud" {
  source    = "../../modules/tencentcloud/stack"
  for_each  = { for k, s in module.platform.stacks : k => s if k == "tencentcloud" }
  providers = { tencentcloud = tencentcloud.by_cloud[each.key] }

  name                  = each.value.name
  environment           = module.platform.environment
  region                = each.value.region
  zones                 = each.value.zones
  network_cidr          = each.value.cidr
  account_id            = each.value.account_id
  features              = each.value.features
  profile               = module.platform.stack_profile
  instance_types        = each.value.instance_types
  admin_cidrs           = var.admin_cidrs
  lb_allowed_cidrs      = var.lb_allowed_cidrs
  app_port              = var.app_port
  user_data             = each.value.user_data
  kubernetes_version    = each.value.kubernetes_version
  ssh_public_key        = var.ssh_public_key
  registry_repositories = var.registry_repositories
  tags                  = each.value.tags
}
