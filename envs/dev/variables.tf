# Thin pass-through: types and validation rules live in modules/platform/variables.tf.

variable "project" {
  description = "Short project code (2-8 lowercase chars) used in resource names."
  type        = string
}

variable "clouds" {
  description = "Cloud targets keyed by aws | azure | gcp | tencentcloud (see modules/platform/variables.tf)."
  type        = any
}

variable "features" {
  description = "Building blocks to create in every enabled cloud."
  type        = any
  default     = {}
}

variable "profile_overrides" {
  description = "Override fields of this environment's sizing profile (modules/platform/profiles.tf)."
  type        = any
  default     = {}
}

variable "admin_cidrs" {
  description = "Office/VPN egress CIDRs allowed to reach Kubernetes API endpoints."
  type        = list(string)
  default     = []
}

variable "lb_allowed_cidrs" {
  description = "Client CIDRs allowed to reach the public load balancers."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "app_port" {
  type    = number
  default = 80
}

variable "user_data" {
  description = "Custom VM first-boot script; null = nginx hello page."
  type        = string
  default     = null
}

variable "ssh_public_key" {
  type    = string
  default = null
}

variable "registry_repositories" {
  type    = list(string)
  default = ["app"]
}

variable "tags" {
  type    = map(string)
  default = {}
}
