# Tencent Cloud container registry: TCR Enterprise instance + namespace,
# attached to the VPC so TKE pulls over the private network. Public access is
# opened only for admin_cidrs (e.g. CI runners / office) when provided.
terraform {
  required_providers {
    tencentcloud = { source = "tencentcloudstack/tencentcloud", version = ">= 1.81" }
    random       = { source = "hashicorp/random", version = ">= 3.5" }
  }
}

resource "random_string" "suffix" {
  length  = 4
  special = false
  upper   = false
}

locals {
  # TCR instance names form a global domain: <name>.tencentcloudcr.com
  instance_name = substr("${var.name}-${random_string.suffix.result}", 0, 50)
  namespace     = substr(replace(var.name, "-", ""), 0, 30)
}

# COST: TCR Enterprise is billed hourly by edition (basic < standard < premium).
resource "tencentcloud_tcr_instance" "this" {
  name                  = local.instance_name
  instance_type         = var.instance_type
  open_public_operation = length(var.public_cidrs) > 0
  delete_bucket         = !var.deletion_protection
  deletion_protection   = var.deletion_protection
  tags                  = var.tags

  dynamic "security_policy" {
    for_each = var.public_cidrs
    content {
      cidr_block  = security_policy.value
      description = "admin"
    }
  }
}

resource "tencentcloud_tcr_namespace" "this" {
  instance_id  = tencentcloud_tcr_instance.this.id
  name         = local.namespace
  is_public    = false
  is_auto_scan = true
}

resource "tencentcloud_tcr_vpc_attachment" "this" {
  instance_id           = tencentcloud_tcr_instance.this.id
  vpc_id                = var.vpc_id
  subnet_id             = var.subnet_id
  region_name           = var.region
  enable_vpc_domain_dns = true
}
