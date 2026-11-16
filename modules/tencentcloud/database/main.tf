# Tencent Cloud database: TencentDB for PostgreSQL (pay-as-you-go) in the
# database subnet, private access only; optional cross-zone standby for HA.
terraform {
  required_providers {
    tencentcloud = { source = "tencentcloudstack/tencentcloud", version = ">= 1.81" }
    random       = { source = "hashicorp/random", version = ">= 3.5" }
  }
}

resource "random_password" "root" {
  length           = 24
  special          = true
  override_special = "!#%^*-_=+"
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
}

resource "tencentcloud_security_group" "db" {
  name        = "${var.name}-db"
  description = "PostgreSQL from the VPC only"
  tags        = var.tags
}

resource "tencentcloud_security_group_rule_set" "db" {
  security_group_id = tencentcloud_security_group.db.id

  ingress {
    action      = "ACCEPT"
    cidr_block  = var.vpc_cidr
    protocol    = "TCP"
    port        = "5432"
    description = "PostgreSQL from the VPC"
  }
}

# COST: POSTPAID_BY_HOUR instance + storage.
resource "tencentcloud_postgresql_instance" "this" {
  name              = "${var.name}-pg"
  availability_zone = var.zones[0]
  charge_type       = "POSTPAID_BY_HOUR"
  vpc_id            = var.vpc_id
  subnet_id         = var.subnet_ids[0]
  db_major_version  = var.engine_version
  root_user         = "app_admin"
  root_password     = random_password.root.result
  memory            = var.memory_gb
  storage           = var.storage_gb
  security_groups   = [tencentcloud_security_group.db.id]
  delete_protection = var.deletion_protection
  tags              = var.tags

  dynamic "db_node_set" {
    for_each = var.high_availability && length(var.zones) > 1 ? { Primary = var.zones[0], Standby = var.zones[1] } : {}
    content {
      role = db_node_set.key
      zone = db_node_set.value
    }
  }

  lifecycle {
    ignore_changes = [root_password]
  }
}

# Default backup plan of the instance (the inline backup_plan block is deprecated).
resource "tencentcloud_postgresql_backup_plan_config" "this" {
  db_instance_id               = tencentcloud_postgresql_instance.this.id
  base_backup_retention_period = max(3, var.backup_retention_days)
  backup_period                = ["monday", "wednesday", "friday"]
  min_backup_start_time        = "01:00:00"
  max_backup_start_time        = "03:00:00"
}
