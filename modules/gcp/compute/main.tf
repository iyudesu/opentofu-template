# GCP compute: Ubuntu 24.04 VMs without public IPs, a dedicated (role-less)
# service account, and per-zone unmanaged instance groups for the load balancer.
terraform {
  required_providers {
    google = { source = "hashicorp/google", version = ">= 6.0" }
  }
}

locals {
  vm_zones    = [for i in range(var.instance_count) : var.zones[i % length(var.zones)]]
  group_zones = toset(distinct(local.vm_zones))
  tag         = "${var.name}-app"
}

resource "google_service_account" "vm" {
  account_id   = substr("${var.name}-vm", 0, 30)
  display_name = "${var.name} app VMs"
}

# Health checks and the Google front ends come from these ranges.
resource "google_compute_firewall" "lb_to_app" {
  name          = "${var.name}-allow-lb-to-app"
  network       = var.network_id
  direction     = "INGRESS"
  source_ranges = ["35.191.0.0/16", "130.211.0.0/22"]
  target_tags   = [local.tag]

  allow {
    protocol = "tcp"
    ports    = [tostring(var.app_port)]
  }
}

# COST: billed per second while RUNNING (e2-small ~USD 0.017/h in asia-southeast1).
resource "google_compute_instance" "this" {
  count                     = var.instance_count
  name                      = "${var.name}-vm-${count.index + 1}"
  zone                      = local.vm_zones[count.index]
  machine_type              = var.machine_type
  tags                      = [local.tag]
  labels                    = var.labels
  allow_stopping_for_update = true

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2404-lts-amd64"
      size  = var.disk_size_gb
      type  = "pd-balanced"
    }
  }

  network_interface {
    subnetwork = var.subnet_self_link
    # no access_config block = no public IP
  }

  metadata = {
    enable-oslogin = "TRUE"
    user-data      = var.user_data
  }

  service_account {
    email  = google_service_account.vm.email
    scopes = ["cloud-platform"]
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  lifecycle {
    ignore_changes = [metadata["user-data"]]
  }
}

resource "google_compute_instance_group" "this" {
  for_each  = local.group_zones
  name      = "${var.name}-app-${each.key}"
  zone      = each.key
  network   = var.network_id
  instances = [for i, z in local.vm_zones : google_compute_instance.this[i].self_link if z == each.key]

  named_port {
    name = "http"
    port = var.app_port
  }
}
