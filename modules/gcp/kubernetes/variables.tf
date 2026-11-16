variable "name" {
  type = string
}

variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "zones" {
  type = list(string)
}

variable "regional" {
  description = "Regional (HA, 3 control-plane replicas) vs zonal control plane."
  type        = bool
  default     = false
}

variable "network_id" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "pods_range_name" {
  type = string
}

variable "services_range_name" {
  type = string
}

variable "kubernetes_version" {
  description = "Minimum master version, e.g. \"1.33\". null = release-channel default."
  type        = string
  default     = null
}

variable "admin_cidrs" {
  type    = list(string)
  default = []
}

variable "machine_type" {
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

variable "spot" {
  type    = bool
  default = false
}

variable "deletion_protection" {
  type    = bool
  default = false
}

variable "labels" {
  type    = map(string)
  default = {}
}
