variable "project" {
  description = "Short project code used in every resource name (2-8 chars, lowercase)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,7}$", var.project))
    error_message = "project must be 2-8 lowercase letters/digits starting with a letter (cloud name limits)."
  }
}

variable "environment" {
  description = "dev | sit | uat | prod - selects the sizing profile in profiles.tf."
  type        = string

  validation {
    condition     = contains(["dev", "sit", "uat", "prod"], var.environment)
    error_message = "environment must be one of dev, sit, uat, prod."
  }
}

variable "clouds" {
  description = <<-EOT
    Cloud targets keyed by provider name (aws | azure | gcp | tencentcloud).
    The platform runs `for_each` over the ENABLED entries, so adding/removing a
    key (or flipping enabled) adds/removes that whole cloud stack.
  EOT
  type = map(object({
    enabled            = optional(bool, true)
    region             = string
    network_cidr       = string
    account_id         = optional(string) # AWS account / Azure subscription / GCP project
    zones              = optional(list(string))
    kubernetes_version = optional(string)
    features           = optional(map(bool), {}) # per-cloud overrides of var.features
    instance_types = optional(object({
      vm   = optional(string)
      node = optional(string)
      db   = optional(string)
    }), {})
  }))

  validation {
    condition     = alltrue([for k in keys(var.clouds) : contains(["aws", "azure", "gcp", "tencentcloud"], k)])
    error_message = "clouds keys must be aws, azure, gcp or tencentcloud."
  }

  validation {
    condition     = alltrue([for c in values(var.clouds) : can(cidrhost(c.network_cidr, 0)) && tonumber(split("/", c.network_cidr)[1]) <= 20])
    error_message = "Every network_cidr must be a valid IPv4 CIDR of /20 or larger (a /16 is recommended)."
  }

  validation {
    condition     = length(distinct([for c in values(var.clouds) : c.network_cidr if c.enabled])) == length([for c in values(var.clouds) : c if c.enabled])
    error_message = "Enabled clouds must use different network_cidr values (keeps VPN/peering possible later)."
  }

  validation {
    condition     = alltrue([for k, c in var.clouds : c.account_id != null if contains(["azure", "gcp"], k) && c.enabled])
    error_message = "clouds.azure.account_id (subscription ID) and clouds.gcp.account_id (project ID) are required when enabled."
  }

  validation {
    condition     = alltrue(flatten([for c in values(var.clouds) : [for f in keys(c.features) : contains(["nat_gateway", "compute", "load_balancer", "kubernetes", "database", "registry"], f)]]))
    error_message = "Unknown key in clouds.<name>.features."
  }
}

variable "features" {
  description = "Building blocks to create in every enabled cloud (override per cloud in clouds.<name>.features)."
  type = object({
    nat_gateway   = optional(bool, true)
    compute       = optional(bool, true)
    load_balancer = optional(bool, true)
    kubernetes    = optional(bool, true)
    database      = optional(bool, false)
    registry      = optional(bool, false)
  })
  default = {}
}

variable "profile_overrides" {
  description = "Override individual fields of the environment profile (see profiles.tf)."
  type = object({
    vm_size               = optional(string)
    vm_count              = optional(number)
    node_size             = optional(string)
    node_min              = optional(number)
    node_max              = optional(number)
    node_desired          = optional(number)
    spot_nodes            = optional(bool)
    db_size               = optional(string)
    db_storage_gb         = optional(number)
    high_availability     = optional(bool)
    deletion_protection   = optional(bool)
    backup_retention_days = optional(number)
    az_count              = optional(number)
  })
  default = {}
}

variable "admin_cidrs" {
  description = "Office/VPN egress CIDRs allowed to reach Kubernetes APIs (and TCR push on Tencent)."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.admin_cidrs : can(cidrhost(c, 0)) && c != "0.0.0.0/0"])
    error_message = "admin_cidrs must be valid CIDRs and must not be 0.0.0.0/0."
  }
}

variable "lb_allowed_cidrs" {
  description = "Client CIDRs allowed to reach the public load balancers."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "app_port" {
  description = "Port the application listens on inside the VMs (LB health checks hit '/')."
  type        = number
  default     = 80
}

variable "user_data" {
  description = "First-boot script for VMs. null = install nginx with a hello page (templates/user-data.sh.tftpl)."
  type        = string
  default     = null
}

variable "registry_repositories" {
  description = "Container image repositories to create / prepare."
  type        = list(string)
  default     = ["app"]
}

variable "tags" {
  description = "Extra tags/labels merged into the defaults (project, environment, managed_by, cloud)."
  type        = map(string)
  default     = {}
}
