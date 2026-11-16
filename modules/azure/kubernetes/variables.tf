variable "name" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "network_scope_id" {
  description = "Scope (resource group or VNet ID) on which the AKS identity gets Network Contributor."
  type        = string
}

variable "subnet_id" {
  type = string
}

variable "zones" {
  type    = list(string)
  default = []
}

variable "kubernetes_version" {
  description = "e.g. \"1.33\". null = AKS default version."
  type        = string
  default     = null
}

variable "sku_tier" {
  description = "Free (no SLA) or Standard (uptime SLA)."
  type        = string
  default     = "Free"
}

variable "node_vm_size" {
  type = string
}

variable "node_min" {
  type = number
}

variable "node_max" {
  type = number
}

variable "node_desired" {
  type = number
}

variable "nat_enabled" {
  type = bool
}

variable "admin_cidrs" {
  description = "Authorized IP ranges for the API server. Empty = unrestricted (AAD/RBAC still apply)."
  type        = list(string)
  default     = []
}

variable "pod_cidr" {
  description = "Overlay pod CIDR - must not overlap the VNet or peered networks."
  type        = string
  default     = "192.168.0.0/16"
}

variable "service_cidr" {
  type    = string
  default = "172.16.0.0/16"
}

variable "deletion_protection" {
  type    = bool
  default = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
