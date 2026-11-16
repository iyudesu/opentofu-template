# GCP database: Cloud SQL for PostgreSQL with a private IP only, reached via
# private service access (VPC peering with servicenetworking).
terraform {
  required_providers {
    google = { source = "hashicorp/google", version = ">= 6.0" }
    random = { source = "hashicorp/random", version = ">= 3.5" }
  }
}

resource "google_compute_global_address" "psa" {
  name          = "${var.name}-psa"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  network       = var.network_id
  address       = cidrhost(var.psa_cidr, 0)
  prefix_length = tonumber(split("/", var.psa_cidr)[1])
}

resource "google_service_networking_connection" "this" {
  network                 = var.network_id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.psa.name]
  deletion_policy         = "ABANDON" # avoids "producer services still using" errors on destroy
}

# Cloud SQL names cannot be reused for ~7 days after deletion -> random suffix.
resource "random_id" "suffix" {
  byte_length = 3
}

resource "random_password" "admin" {
  length           = 32
  special          = true
  override_special = "!#%*-_=+"
}

# COST: tier-hours + storage + backups; REGIONAL availability doubles compute.
resource "google_sql_database_instance" "this" {
  name                = "${var.name}-pg-${random_id.suffix.hex}"
  region              = var.region
  database_version    = var.database_version
  deletion_protection = var.deletion_protection

  settings {
    tier                        = var.tier
    edition                     = "ENTERPRISE"
    availability_type           = var.high_availability ? "REGIONAL" : "ZONAL"
    disk_type                   = "PD_SSD"
    disk_size                   = var.storage_gb
    disk_autoresize             = true
    deletion_protection_enabled = var.deletion_protection
    user_labels                 = var.labels

    ip_configuration {
      ipv4_enabled    = false
      private_network = var.network_id
      ssl_mode        = "ENCRYPTED_ONLY"
    }

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = var.high_availability

      backup_retention_settings {
        retained_backups = max(1, var.backup_retention_days)
      }
    }
  }

  depends_on = [google_service_networking_connection.this]
}

resource "google_sql_database" "app" {
  name     = "app"
  instance = google_sql_database_instance.this.name
}

resource "google_sql_user" "admin" {
  name     = "app_admin"
  instance = google_sql_database_instance.this.name
  password = random_password.admin.result
}
