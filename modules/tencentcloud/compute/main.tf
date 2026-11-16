# Tencent Cloud compute: Ubuntu CVMs (pay-as-you-go, no public IP) in private
# subnets behind a security group.
terraform {
  required_providers {
    tencentcloud = { source = "tencentcloudstack/tencentcloud", version = ">= 1.81" }
  }
}

data "tencentcloud_images" "ubuntu" {
  count            = var.image_id == null ? 1 : 0
  image_type       = ["PUBLIC_IMAGE"]
  image_name_regex = var.image_name_regex
}

locals {
  image_id = var.image_id != null ? var.image_id : data.tencentcloud_images.ubuntu[0].images[0].image_id
}

resource "tencentcloud_security_group" "vm" {
  name        = "${var.name}-vm"
  description = "App VMs: app port from the VPC/CLB, all egress"
  tags        = var.tags
}

resource "tencentcloud_security_group_rule_set" "vm" {
  security_group_id = tencentcloud_security_group.vm.id

  ingress {
    action      = "ACCEPT"
    cidr_block  = var.vpc_cidr
    protocol    = "TCP"
    port        = tostring(var.app_port)
    description = "app port from inside the VPC"
  }

  egress {
    action      = "ACCEPT"
    cidr_block  = "0.0.0.0/0"
    protocol    = "ALL"
    port        = "ALL"
    description = "all egress (via NAT)"
  }
}

resource "tencentcloud_key_pair" "this" {
  count      = var.ssh_public_key != null ? 1 : 0
  key_name   = substr(replace(var.name, "-", "_"), 0, 25)
  public_key = var.ssh_public_key
}

# COST: POSTPAID_BY_HOUR - billed while the instance exists (stopped instances
# keep billing unless "stop without charging" applies to the instance type).
resource "tencentcloud_instance" "this" {
  count                   = var.instance_count
  instance_name           = "${var.name}-vm-${count.index + 1}"
  availability_zone       = var.zones[count.index % length(var.zones)]
  subnet_id               = var.subnet_ids[count.index % length(var.subnet_ids)]
  vpc_id                  = var.vpc_id
  image_id                = local.image_id
  instance_type           = var.instance_type
  instance_charge_type    = "POSTPAID_BY_HOUR"
  system_disk_type        = "CLOUD_PREMIUM"
  system_disk_size        = var.disk_size_gb
  orderly_security_groups = [tencentcloud_security_group.vm.id]
  allocate_public_ip      = false
  key_ids                 = var.ssh_public_key != null ? [tencentcloud_key_pair.this[0].id] : null
  user_data_raw           = var.user_data
  disable_api_termination = var.deletion_protection
  running_flag            = true
  tags                    = var.tags

  lifecycle {
    ignore_changes = [image_id, user_data_raw]
  }
}
