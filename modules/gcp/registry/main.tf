# GCP container registry: one Artifact Registry Docker repository with a
# keep-last-N cleanup policy.
terraform {
  required_providers {
    google = { source = "hashicorp/google", version = ">= 6.0" }
  }
}

# COST: ~USD 0.10 per GB-month above the 0.5 GB free tier.
resource "google_artifact_registry_repository" "this" {
  location               = var.region
  repository_id          = "${var.name}-docker"
  format                 = "DOCKER"
  labels                 = var.labels
  cleanup_policy_dry_run = false

  # Delete images older than 30 days, but always keep the newest N versions.
  cleanup_policies {
    id     = "delete-old"
    action = "DELETE"

    condition {
      tag_state  = "ANY"
      older_than = "2592000s"
    }
  }

  cleanup_policies {
    id     = "keep-recent"
    action = "KEEP"

    most_recent_versions {
      keep_count = var.keep_images
    }
  }
}
