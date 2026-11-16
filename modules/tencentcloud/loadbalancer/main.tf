# Tencent Cloud load balancer: public CLB, TCP :80 -> CVMs on app_port with an
# HTTP health check. pass-to-target lets the CLB security group be the only gate.
terraform {
  required_providers {
    tencentcloud = { source = "tencentcloudstack/tencentcloud", version = ">= 1.81" }
  }
}

# COST: CLB instance hourly fee (+ LCU / bandwidth depending on account type).
resource "tencentcloud_clb_instance" "this" {
  clb_name                     = "${var.name}-clb"
  network_type                 = "OPEN"
  vpc_id                       = var.vpc_id
  load_balancer_pass_to_target = true
  delete_protect               = var.deletion_protection
  tags                         = var.tags
}

resource "tencentcloud_clb_listener" "http" {
  clb_id                     = tencentcloud_clb_instance.this.id
  listener_name              = "http"
  protocol                   = "TCP"
  port                       = 80
  scheduler                  = "WRR"
  health_check_switch        = true
  health_check_type          = "HTTP"
  health_check_http_path     = var.health_check_path
  health_check_http_domain   = "localhost"
  health_check_http_method   = "GET"
  health_check_http_code     = 6 # 2xx + 3xx
  health_check_interval_time = 10
  health_check_health_num    = 2
  health_check_unhealth_num  = 3
}

resource "tencentcloud_clb_attachment" "this" {
  count       = var.target_count > 0 ? 1 : 0
  clb_id      = tencentcloud_clb_instance.this.id
  listener_id = tencentcloud_clb_listener.http.listener_id

  dynamic "targets" {
    for_each = range(var.target_count)
    content {
      instance_id = var.target_ids[targets.value]
      port        = var.target_port
      weight      = 10
    }
  }
}
