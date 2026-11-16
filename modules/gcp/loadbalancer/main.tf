# GCP load balancer: global external Application Load Balancer (HTTP :80)
# -> backend service -> per-zone instance groups on app_port.
terraform {
  required_providers {
    google = { source = "hashicorp/google", version = ">= 6.0" }
  }
}

resource "google_compute_health_check" "http" {
  name = "${var.name}-hc"

  http_health_check {
    port         = var.target_port
    request_path = var.health_check_path
  }
}

resource "google_compute_backend_service" "this" {
  name                  = "${var.name}-backend"
  protocol              = "HTTP"
  port_name             = "http"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  timeout_sec           = 30
  health_checks         = [google_compute_health_check.http.id]

  dynamic "backend" {
    for_each = range(var.group_count)
    content {
      group           = var.instance_groups[backend.value]
      balancing_mode  = "UTILIZATION"
      capacity_scaler = 1.0
    }
  }
}

resource "google_compute_url_map" "this" {
  name            = "${var.name}-urlmap"
  default_service = google_compute_backend_service.this.id
}

resource "google_compute_target_http_proxy" "this" {
  name    = "${var.name}-http-proxy"
  url_map = google_compute_url_map.this.id
}

resource "google_compute_global_address" "this" {
  name = "${var.name}-lb-ip"
}

# COST: ~USD 0.025/h per forwarding rule + data processed.
resource "google_compute_global_forwarding_rule" "http" {
  name                  = "${var.name}-http"
  target                = google_compute_target_http_proxy.this.id
  ip_address            = google_compute_global_address.this.id
  port_range            = "80"
  load_balancing_scheme = "EXTERNAL_MANAGED"
}
