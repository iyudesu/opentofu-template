# ---------------------------------------------------------------------------
# Environment profiles: the ONLY place where dev / sit / uat / prod differ in
# size, redundancy and safety. Cloud stacks translate the t-shirt sizes into
# provider SKUs (see modules/<cloud>/stack/main.tf).
#
#   dev  - cheapest, single NAT, spot nodes, destroy any time
#   sit  - like dev, a bit more autoscaling head-room for integration tests
#   uat  - production-like sizes, still single-zone NAT / DB, no delete locks
#   prod - HA everywhere (NAT per AZ, DB standby, regional control planes),
#          deletion protection ON, longer backups
# ---------------------------------------------------------------------------
locals {
  profiles = {
    dev = {
      vm_size               = "small"
      vm_count              = 1
      node_size             = "small"
      node_min              = 1
      node_max              = 2
      node_desired          = 1
      spot_nodes            = true
      db_size               = "small"
      db_storage_gb         = 20
      high_availability     = false
      deletion_protection   = false
      backup_retention_days = 1
      az_count              = 2
    }
    sit = {
      vm_size               = "small"
      vm_count              = 1
      node_size             = "small"
      node_min              = 1
      node_max              = 3
      node_desired          = 1
      spot_nodes            = true
      db_size               = "small"
      db_storage_gb         = 20
      high_availability     = false
      deletion_protection   = false
      backup_retention_days = 3
      az_count              = 2
    }
    uat = {
      vm_size               = "medium"
      vm_count              = 2
      node_size             = "medium"
      node_min              = 2
      node_max              = 4
      node_desired          = 2
      spot_nodes            = false
      db_size               = "medium"
      db_storage_gb         = 50
      high_availability     = false
      deletion_protection   = false
      backup_retention_days = 7
      az_count              = 2
    }
    prod = {
      vm_size               = "medium"
      vm_count              = 2
      node_size             = "large"
      node_min              = 3
      node_max              = 6
      node_desired          = 3
      spot_nodes            = false
      db_size               = "large"
      db_storage_gb         = 100
      high_availability     = true
      deletion_protection   = true
      backup_retention_days = 14
      az_count              = 3
    }
  }

  profile = merge(
    local.profiles[var.environment],
    { for k, v in var.profile_overrides : k => v if v != null },
  )
}
