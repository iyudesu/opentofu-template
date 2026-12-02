# Tencent Cloud network: VPC + public/private/database subnets per zone,
# NAT gateway (EIP) and a private route table that sends 0.0.0.0/0 to the NAT.
# IP plan (newbits = 4): 0-3 public, 4-7 private, 8-11 database.
terraform {
  required_providers {
    tencentcloud = { source = "tencentcloudstack/tencentcloud", version = ">= 1.81" }
  }
}

locals {
  zones          = { for i, z in var.zones : z => i }
  public_cidrs   = { for z, i in local.zones : z => cidrsubnet(var.cidr, 4, i) }
  private_cidrs  = { for z, i in local.zones : z => cidrsubnet(var.cidr, 4, 4 + i) }
  database_cidrs = { for z, i in local.zones : z => cidrsubnet(var.cidr, 4, 8 + i) }
}

resource "tencentcloud_vpc" "this" {
  name       = "${var.name}-vpc"
  cidr_block = var.cidr
  tags       = var.tags
}

# Private subnets route through the NAT gateway; public and database subnets
# keep the VPC default route table (VPC-local routes only).
resource "tencentcloud_route_table" "private" {
  name   = "${var.name}-private"
  vpc_id = tencentcloud_vpc.this.id
  tags   = var.tags
}

resource "tencentcloud_subnet" "public" {
  for_each          = local.public_cidrs
  name              = "${var.name}-public-${each.key}"
  vpc_id            = tencentcloud_vpc.this.id
  availability_zone = each.key
  cidr_block        = each.value
  tags              = merge(var.tags, { tier = "public" })
}

resource "tencentcloud_subnet" "private" {
  for_each          = local.private_cidrs
  name              = "${var.name}-private-${each.key}"
  vpc_id            = tencentcloud_vpc.this.id
  availability_zone = each.key
  cidr_block        = each.value
  route_table_id    = tencentcloud_route_table.private.id
  tags              = merge(var.tags, { tier = "private" })
}

resource "tencentcloud_subnet" "database" {
  for_each          = local.database_cidrs
  name              = "${var.name}-database-${each.key}"
  vpc_id            = tencentcloud_vpc.this.id
  availability_zone = each.key
  cidr_block        = each.value
  tags              = merge(var.tags, { tier = "database" })
}

# ---- NAT (COST: Standard NAT ~USD 0.043/h + 0.043 per CU in Bangkok) --------
# nat_product_version = 2 (Standard) is ~3x cheaper than the provider default
# (1 = Classic, from USD 0.14/h) and is Tencent's recommended type.
resource "tencentcloud_eip" "nat" {
  count = var.nat_enabled ? 1 : 0
  name  = "${var.name}-nat-eip"
  tags  = var.tags
}

resource "tencentcloud_nat_gateway" "this" {
  count               = var.nat_enabled ? 1 : 0
  name                = "${var.name}-nat"
  vpc_id              = tencentcloud_vpc.this.id
  assigned_eip_set    = [tencentcloud_eip.nat[0].public_ip]
  nat_product_version = var.nat_product_version
  # Standard NAT sizes itself (5000 Mbps / 2M connections); bandwidth applies to Classic only.
  bandwidth = var.nat_product_version == 1 ? var.nat_bandwidth_mbps : null
  tags      = var.tags
}

resource "tencentcloud_route_table_entry" "private_nat" {
  count                  = var.nat_enabled ? 1 : 0
  route_table_id         = tencentcloud_route_table.private.id
  destination_cidr_block = "0.0.0.0/0"
  next_type              = "NAT"
  next_hub               = tencentcloud_nat_gateway.this[0].id
  description            = "default route via NAT"
}
