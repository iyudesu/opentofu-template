# ---------------------------------------------------------------------------
# Platform logic (no providers, no cloud resources):
#   * validates every input (variables.tf + guardrails below)
#   * picks the environment profile (profiles.tf) and applies overrides
#   * derives, per ENABLED cloud, everything its stack needs: name, zones,
#     effective features, tags, rendered user-data
#
#   var.clouds --filter enabled--> output.stacks --for_each--> module.<cloud>
#                                                (in envs/<env>/main.tf)
# ---------------------------------------------------------------------------

locals {
  targets = { for k, c in var.clouds : k => c if c.enabled }

  short_names = { aws = "aws", azure = "az", gcp = "gcp", tencentcloud = "tc" }

  default_zones = {
    aws          = ["a", "b", "c"] # -> ap-southeast-1a ...
    azure        = ["1", "2", "3"] # Azure availability zone numbers
    gcp          = ["a", "b", "c"] # -> asia-southeast1-a ...
    tencentcloud = ["1", "2"]      # -> ap-bangkok-1, ap-bangkok-2
  }

  stacks = {
    for k, c in local.targets : k => {
      name   = "${var.project}-${var.environment}-${local.short_names[k]}"
      region = c.region
      cidr   = c.network_cidr
      zones = slice(
        c.zones != null ? c.zones : [
          for z in local.default_zones[k] :
          k == "azure" ? z : (k == "aws" ? "${c.region}${z}" : "${c.region}-${z}")
        ],
        0,
        min(local.profile.az_count, length(c.zones != null ? c.zones : local.default_zones[k])),
      )
      features = merge(var.features, c.features)
      tags = merge(
        { project = var.project, environment = var.environment, managed_by = "opentofu", cloud = k },
        var.tags,
      )
      user_data = var.user_data != null ? var.user_data : templatefile("${path.module}/templates/user-data.sh.tftpl", {
        project     = var.project
        environment = var.environment
        cloud       = k
        app_port    = var.app_port
      })
      account_id         = c.account_id
      kubernetes_version = c.kubernetes_version
      instance_types     = c.instance_types
    }
  }

  stack_profile = { for k, v in local.profile : k => v if k != "az_count" }
}

# Guardrails evaluated at plan time (fail fast, zero cost).
resource "terraform_data" "guardrails" {
  lifecycle {
    precondition {
      condition     = !anytrue([for k, s in local.stacks : s.features.kubernetes]) || length(var.admin_cidrs) > 0
      error_message = "Set admin_cidrs (your office/VPN egress IP) when Kubernetes is enabled - API endpoints are locked to it."
    }
    precondition {
      condition     = !(var.environment == "prod" && !local.profile.deletion_protection)
      error_message = "prod must keep deletion_protection = true."
    }
  }
}
