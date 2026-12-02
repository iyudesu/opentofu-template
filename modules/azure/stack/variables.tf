# ---------------------------------------------------------------------------
# Common stack interface - IDENTICAL in modules/<cloud>/stack/variables.tf.
# Edit it here, then run `make sync-interface` (scripts/check.sh fails if the
# copies drift). Every cloud stack accepts exactly these inputs so the platform
# module can drive any cloud the same way with for_each.
# ---------------------------------------------------------------------------

variable "name" {
  description = "Name prefix, e.g. dojo-dev-aws."
  type        = string
}

variable "environment" {
  description = "dev | sit | uat | prod"
  type        = string
}

variable "region" {
  description = "Cloud region / Azure location."
  type        = string
}

variable "zones" {
  description = "Zones to spread resources across (already trimmed to the profile's az_count)."
  type        = list(string)
}

variable "network_cidr" {
  description = "CIDR of the VPC / VNet (a /16 is recommended)."
  type        = string
}

variable "account_id" {
  description = "AWS account ID / Azure subscription ID / GCP project ID / unused on Tencent."
  type        = string
  default     = null
}

variable "features" {
  description = "Which building blocks to create."
  type = object({
    nat_gateway   = bool
    compute       = bool
    load_balancer = bool
    kubernetes    = bool
    database      = bool
    registry      = bool
  })
}

variable "profile" {
  description = "Environment sizing profile (see modules/platform/profiles.tf)."
  type = object({
    vm_size               = string # small | medium | large
    vm_count              = number
    node_size             = string # small | medium | large
    node_min              = number
    node_max              = number
    node_desired          = number
    spot_nodes            = bool
    db_size               = string # small | medium | large
    db_storage_gb         = number
    high_availability     = bool # multi-AZ NAT / DB standby / regional control plane
    deletion_protection   = bool
    backup_retention_days = number
  })
}

variable "instance_types" {
  description = "Optional per-cloud SKU overrides for the t-shirt sizes."
  type = object({
    vm   = optional(string)
    node = optional(string)
    db   = optional(string)
  })
  default = {}
}

variable "admin_cidrs" {
  description = "CIDRs allowed to reach the Kubernetes API endpoint."
  type        = list(string)
  default     = []
}

variable "lb_allowed_cidrs" {
  description = "CIDRs allowed to reach the public load balancer."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "app_port" {
  description = "Port the app listens on inside the VMs."
  type        = number
  default     = 80
}

variable "user_data" {
  description = "First-boot script for the VMs."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes version (format differs per cloud). null = cloud default where allowed."
  type        = string
  default     = null
}

variable "ssh_public_key" {
  description = "Optional SSH public key for VMs (Azure generates one when null)."
  type        = string
  default     = null
}

variable "registry_repositories" {
  description = "Image repositories / namespaces to create in the registry."
  type        = list(string)
  default     = ["app"]
}

variable "tags" {
  description = "Tags / labels applied to every resource."
  type        = map(string)
  default     = {}
}
