# Tencent Cloud Kubernetes: TKE managed cluster (Global Router networking),
# one autoscaling node pool in private subnets, and the API endpoints
# (intranet always, internet only when admin_cidrs is set).
terraform {
  required_providers {
    tencentcloud = { source = "tencentcloudstack/tencentcloud", version = ">= 1.81" }
  }
}

locals {
  public_endpoint = length(var.admin_cidrs) > 0
}

resource "tencentcloud_security_group" "nodes" {
  name        = "${var.name}-tke-nodes"
  description = "TKE nodes: VPC + pod CIDR inside, all egress"
  tags        = var.tags
}

resource "tencentcloud_security_group_rule_set" "nodes" {
  security_group_id = tencentcloud_security_group.nodes.id

  ingress {
    action      = "ACCEPT"
    cidr_block  = var.vpc_cidr
    protocol    = "ALL"
    port        = "ALL"
    description = "VPC"
  }

  ingress {
    action      = "ACCEPT"
    cidr_block  = var.pod_cidr
    protocol    = "ALL"
    port        = "ALL"
    description = "pods (GR)"
  }

  egress {
    action      = "ACCEPT"
    cidr_block  = "0.0.0.0/0"
    protocol    = "ALL"
    port        = "ALL"
    description = "all egress"
  }
}

resource "tencentcloud_security_group" "api" {
  count       = local.public_endpoint ? 1 : 0
  name        = "${var.name}-tke-api"
  description = "TKE public API endpoint: admin CIDRs only"
  tags        = var.tags
}

resource "tencentcloud_security_group_rule_set" "api" {
  count             = local.public_endpoint ? 1 : 0
  security_group_id = tencentcloud_security_group.api[0].id

  dynamic "ingress" {
    for_each = var.admin_cidrs
    content {
      action      = "ACCEPT"
      cidr_block  = ingress.value
      protocol    = "TCP"
      port        = "443"
      description = "kube-apiserver from admin CIDR"
    }
  }
}

# COST: managed-cluster fee by cluster level (L5 < L20 < ...) + node CVMs.
resource "tencentcloud_kubernetes_cluster" "this" {
  vpc_id                  = var.vpc_id
  cluster_name            = var.name
  cluster_version         = var.kubernetes_version
  cluster_deploy_type     = "MANAGED_CLUSTER"
  cluster_level           = var.cluster_level
  network_type            = "GR"
  cluster_cidr            = var.pod_cidr
  cluster_max_pod_num     = 64
  cluster_max_service_num = 256
  container_runtime       = "containerd"
  cluster_os              = var.node_os
  deletion_protection     = var.deletion_protection
  tags                    = var.tags
}

resource "tencentcloud_kubernetes_node_pool" "default" {
  name                     = "default"
  cluster_id               = tencentcloud_kubernetes_cluster.this.id
  vpc_id                   = var.vpc_id
  subnet_ids               = var.subnet_ids
  node_os                  = var.node_os
  enable_auto_scale        = true
  min_size                 = var.node_min
  max_size                 = var.node_max
  desired_capacity         = var.node_desired
  multi_zone_subnet_policy = "EQUALITY"
  retry_policy             = "IMMEDIATE_RETRY"
  deletion_protection      = var.deletion_protection
  labels                   = { "node.kubernetes.io/pool" = "default" }
  tags                     = var.tags

  auto_scaling_config {
    instance_type              = var.node_instance_type
    instance_charge_type       = var.spot ? "SPOTPAID" : "POSTPAID_BY_HOUR"
    spot_instance_type         = var.spot ? "one-time" : null
    spot_max_price             = var.spot ? var.spot_max_price : null
    system_disk_type           = "CLOUD_PREMIUM"
    system_disk_size           = 50
    orderly_security_group_ids = [tencentcloud_security_group.nodes.id]
    public_ip_assigned         = false
    internet_max_bandwidth_out = 0
    enhanced_security_service  = false
    enhanced_monitor_service   = true
  }

  lifecycle {
    ignore_changes = [desired_capacity] # owned by the cluster autoscaler
  }
}

# Endpoints are opened after the node pool exists (TKE requirement).
resource "tencentcloud_kubernetes_cluster_endpoint" "this" {
  cluster_id                      = tencentcloud_kubernetes_cluster.this.id
  cluster_intranet                = true
  cluster_intranet_subnet_id      = var.subnet_ids[0]
  cluster_internet                = local.public_endpoint
  cluster_internet_security_group = local.public_endpoint ? tencentcloud_security_group.api[0].id : null

  depends_on = [tencentcloud_kubernetes_node_pool.default]
}
