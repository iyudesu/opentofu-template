# GCP network: custom-mode VPC + one regional private subnet (GCP subnets span
# all zones) with secondary ranges for GKE, Cloud Router + Cloud NAT, and a
# reserved range for Cloud SQL private service access.
# IP plan (newbits = 4 on the CIDR):
#   index 4  private subnet (VMs, GKE nodes)
#   index 8  Cloud SQL private service access (peering range)
#   index 11 GKE services          index 12-15 (/18) GKE pods
terraform {
  required_providers {
    google = { source = "hashicorp/google", version = ">= 6.0" }
  }
}

locals {
  private_cidr  = cidrsubnet(var.cidr, 4, 4)
  psa_cidr      = cidrsubnet(var.cidr, 4, 8)
  services_cidr = cidrsubnet(var.cidr, 4, 11)
  pods_cidr     = cidrsubnet(var.cidr, 2, 3)
}

resource "google_compute_network" "this" {
  name                    = "${var.name}-vpc"
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

resource "google_compute_subnetwork" "private" {
  name                     = "${var.name}-private"
  region                   = var.region
  network                  = google_compute_network.this.id
  ip_cidr_range            = local.private_cidr
  private_ip_google_access = true

  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = local.pods_cidr
  }

  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = local.services_cidr
  }
}

# ---- Cloud NAT (COST: ~USD 0.0014/VM-hour (max 32 VMs) + data processed) --
resource "google_compute_router" "this" {
  count   = var.nat_enabled ? 1 : 0
  name    = "${var.name}-router"
  region  = var.region
  network = google_compute_network.this.id
}

resource "google_compute_router_nat" "this" {
  count                              = var.nat_enabled ? 1 : 0
  name                               = "${var.name}-nat"
  region                             = var.region
  router                             = google_compute_router.this[0].name
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

# Admin access over Identity-Aware Proxy TCP forwarding (no public IPs):
#   gcloud compute ssh <vm> --tunnel-through-iap
resource "google_compute_firewall" "iap_ssh" {
  name          = "${var.name}-allow-iap-ssh"
  network       = google_compute_network.this.id
  direction     = "INGRESS"
  source_ranges = ["35.235.240.0/20"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}
