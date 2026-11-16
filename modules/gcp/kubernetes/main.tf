# GCP Kubernetes: GKE Standard, VPC-native, private nodes, Workload Identity,
# a dedicated least-privilege node service account and one autoscaling pool.
# Zonal control plane for non-HA profiles (free tier covers one zonal cluster
# per billing account), regional control plane for HA (prod).
terraform {
  required_providers {
    google = { source = "hashicorp/google", version = ">= 6.0" }
  }
}

locals {
  location       = var.regional ? var.region : var.zones[0]
  node_locations = var.regional ? var.zones : [var.zones[0]]
}

resource "google_service_account" "nodes" {
  account_id   = substr("${var.name}-gke", 0, 30)
  display_name = "${var.name} GKE nodes"
}

resource "google_project_iam_member" "nodes" {
  for_each = toset([
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/monitoring.viewer",
    "roles/stackdriver.resourceMetadata.writer",
    "roles/artifactregistry.reader",
  ])
  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.nodes.email}"
}

# COST: USD 0.10/h cluster fee (one zonal cluster is covered by the GKE free
# tier credit) + node VM prices.
resource "google_container_cluster" "this" {
  name                = var.name
  location            = local.location
  node_locations      = var.regional ? var.zones : null
  network             = var.network_id
  subnetwork          = var.subnet_id
  min_master_version  = var.kubernetes_version
  deletion_protection = var.deletion_protection
  resource_labels     = var.labels

  # Managed node pool below; the bootstrap default pool is removed right away.
  # google >= 8 flags remove_default_node_pool as deprecated: on GKE >= 1.36.4
  # you can drop both lines instead. Kept for compatibility with older versions.
  remove_default_node_pool = true
  initial_node_count       = 1

  release_channel {
    channel = "REGULAR"
  }

  ip_allocation_policy {
    cluster_secondary_range_name  = var.pods_range_name
    services_secondary_range_name = var.services_range_name
  }

  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = false
  }

  master_authorized_networks_config {
    gcp_public_cidrs_access_enabled = false

    dynamic "cidr_blocks" {
      for_each = var.admin_cidrs
      content {
        cidr_block   = cidr_blocks.value
        display_name = "admin-${cidr_blocks.key}"
      }
    }
  }

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }
}

resource "google_container_node_pool" "default" {
  name     = "default"
  cluster  = google_container_cluster.this.id
  location = local.location

  initial_node_count = max(1, ceil(var.node_desired / length(local.node_locations)))

  autoscaling {
    total_min_node_count = var.node_min
    total_max_node_count = var.node_max
    location_policy      = "BALANCED"
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    machine_type    = var.machine_type
    spot            = var.spot
    disk_size_gb    = 50
    disk_type       = "pd-balanced"
    service_account = google_service_account.nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
    resource_labels = var.labels

    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }
  }

  lifecycle {
    ignore_changes = [initial_node_count]
  }
}
