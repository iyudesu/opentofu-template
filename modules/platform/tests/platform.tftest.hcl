# Zero-cost tests for the platform logic module. It has no cloud providers, so
# these tests need no mocks and no credentials at all.
#   cd modules/platform && tofu init && tofu test
#
# Covers: enabled-cloud filtering (what drives for_each), zone and name
# derivation, environment profiles + overrides, per-cloud feature/SKU
# overrides, the default user-data, and every input guardrail.

variables {
  project     = "dojo"
  environment = "dev"
  admin_cidrs = ["203.0.113.10/32"]
  features = {
    database = true
    registry = true
  }
  clouds = {
    aws = {
      region       = "ap-southeast-1"
      network_cidr = "10.10.0.0/16"
      account_id   = "111111111111"
    }
    azure = {
      region       = "southeastasia"
      network_cidr = "10.11.0.0/16"
      account_id   = "00000000-0000-0000-0000-000000000000"
    }
    gcp = {
      region       = "asia-southeast1"
      network_cidr = "10.12.0.0/16"
      account_id   = "mock-project"
    }
    tencentcloud = {
      region             = "ap-bangkok"
      network_cidr       = "10.13.0.0/16"
      kubernetes_version = "1.32.2"
    }
  }
}

# ---- Happy paths -----------------------------------------------------------------
run "derives_one_stack_per_enabled_cloud" {
  command = apply # only terraform_data inside: nothing leaves this machine

  assert {
    condition     = join(",", output.enabled_clouds) == "aws,azure,gcp,tencentcloud"
    error_message = "Every enabled cloud must produce a stack."
  }
  assert {
    condition     = join(",", output.stacks.aws.zones) == "ap-southeast-1a,ap-southeast-1b"
    error_message = "AWS zone derivation is wrong."
  }
  assert {
    condition     = join(",", output.stacks.azure.zones) == "1,2"
    error_message = "Azure zone derivation is wrong."
  }
  assert {
    condition     = join(",", output.stacks.gcp.zones) == "asia-southeast1-a,asia-southeast1-b"
    error_message = "GCP zone derivation is wrong."
  }
  assert {
    condition     = join(",", output.stacks.tencentcloud.zones) == "ap-bangkok-1,ap-bangkok-2"
    error_message = "Tencent zone derivation is wrong."
  }
  assert {
    condition     = output.stacks.gcp.name == "dojo-dev-gcp" && output.stacks.tencentcloud.name == "dojo-dev-tc"
    error_message = "Naming convention broken."
  }
  assert {
    condition     = output.stacks.azure.features.database && output.stacks.azure.features.kubernetes
    error_message = "Global features must reach every cloud (with defaults filled in)."
  }
  assert {
    condition     = output.stacks.aws.tags.managed_by == "opentofu" && output.stacks.aws.tags.cloud == "aws"
    error_message = "Default tags missing."
  }
  assert {
    condition     = strcontains(output.stacks.aws.user_data, "dojo / dev / aws") && strcontains(output.stacks.aws.user_data, "listen 80 default_server")
    error_message = "Default user-data template not rendered."
  }
  assert {
    condition     = !contains(keys(output.stack_profile), "az_count")
    error_message = "stack_profile must match the stack interface (no az_count)."
  }
}

run "disabled_cloud_is_dropped" {
  command = plan

  variables {
    clouds = {
      aws = {
        region       = "ap-southeast-1"
        network_cidr = "10.10.0.0/16"
      }
      azure = {
        enabled      = false
        region       = "southeastasia"
        network_cidr = "10.11.0.0/16"
      }
    }
  }

  assert {
    condition     = join(",", output.enabled_clouds) == "aws"
    error_message = "enabled = false must drop the cloud from the stacks map."
  }
}

run "profiles_differ_per_environment" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = output.profile.high_availability && output.profile.deletion_protection && output.profile.az_count == 3
    error_message = "prod profile must be HA and protected."
  }
  assert {
    condition     = length(output.stacks.aws.zones) == 3 && length(output.stacks.tencentcloud.zones) == 2
    error_message = "az_count must be capped by the zones available (Tencent Bangkok has 2)."
  }
}

run "uat_is_prod_like_but_not_ha" {
  command = plan

  variables {
    environment = "uat"
  }

  assert {
    condition     = !output.profile.high_availability && !output.profile.deletion_protection && output.profile.vm_count == 2
    error_message = "uat profile drifted."
  }
}

run "profile_and_per_cloud_overrides" {
  command = plan

  variables {
    profile_overrides = { vm_count = 3, node_max = 10 }
    clouds = {
      aws = {
        region         = "ap-southeast-1"
        network_cidr   = "10.10.0.0/16"
        features       = { kubernetes = false }
        instance_types = { vm = "t3a.small" }
        zones          = ["ap-southeast-1b", "ap-southeast-1c"]
      }
      gcp = {
        region       = "asia-southeast1"
        network_cidr = "10.12.0.0/16"
        account_id   = "mock-project"
      }
    }
  }

  assert {
    condition     = output.profile.vm_count == 3 && output.profile.node_max == 10 && output.profile.vm_size == "small"
    error_message = "profile_overrides must merge onto the environment profile."
  }
  assert {
    condition     = !output.stacks.aws.features.kubernetes && output.stacks.gcp.features.kubernetes
    error_message = "Per-cloud feature override ignored."
  }
  assert {
    condition     = output.stacks.aws.instance_types.vm == "t3a.small" && join(",", output.stacks.aws.zones) == "ap-southeast-1b,ap-southeast-1c"
    error_message = "Per-cloud instance_types / zones override ignored."
  }
}

run "custom_user_data_wins" {
  command = plan

  variables {
    user_data = "#!/bin/bash\necho custom"
  }

  assert {
    condition     = output.stacks.gcp.user_data == "#!/bin/bash\necho custom"
    error_message = "var.user_data must replace the default template."
  }
}

# ---- Guardrails: each must FAIL at plan time ------------------------------------
run "rejects_unknown_environment" {
  command = plan
  variables {
    environment = "staging"
  }
  expect_failures = [var.environment]
}

run "rejects_bad_project_code" {
  command = plan
  variables {
    project = "Freshket-Platform"
  }
  expect_failures = [var.project]
}

run "rejects_unknown_cloud" {
  command = plan
  variables {
    clouds = {
      oracle = { region = "ap-singapore-1", network_cidr = "10.50.0.0/16" }
    }
  }
  expect_failures = [var.clouds]
}

run "rejects_overlapping_cidrs" {
  command = plan
  variables {
    clouds = {
      aws          = { region = "ap-southeast-1", network_cidr = "10.10.0.0/16" }
      tencentcloud = { region = "ap-bangkok", network_cidr = "10.10.0.0/16" }
    }
  }
  expect_failures = [var.clouds]
}

run "rejects_tiny_network" {
  command = plan
  variables {
    clouds = {
      aws = { region = "ap-southeast-1", network_cidr = "10.10.0.0/24" }
    }
  }
  expect_failures = [var.clouds]
}

run "rejects_azure_without_subscription" {
  command = plan
  variables {
    clouds = {
      azure = { region = "southeastasia", network_cidr = "10.11.0.0/16" }
    }
  }
  expect_failures = [var.clouds]
}

run "rejects_feature_typo" {
  command = plan
  variables {
    clouds = {
      aws = { region = "ap-southeast-1", network_cidr = "10.10.0.0/16", features = { kubernets = false } }
    }
  }
  expect_failures = [var.clouds]
}

run "rejects_open_admin_cidr" {
  command = plan
  variables {
    admin_cidrs = ["0.0.0.0/0"]
  }
  expect_failures = [var.admin_cidrs]
}

run "requires_admin_cidrs_for_kubernetes" {
  command = plan
  variables {
    admin_cidrs = []
  }
  expect_failures = [terraform_data.guardrails]
}

run "prod_cannot_disable_deletion_protection" {
  command = plan
  variables {
    environment       = "prod"
    profile_overrides = { deletion_protection = false }
  }
  expect_failures = [terraform_data.guardrails]
}
