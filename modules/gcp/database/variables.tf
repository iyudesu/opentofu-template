variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "network_id" {
  type = string
}

variable "psa_cidr" {
  description = "CIDR reserved for private service access (from the network module)."
  type        = string
}

variable "database_version" {
  type    = string
  default = "POSTGRES_16"
}

variable "tier" {
  description = "e.g. db-f1-micro (shared core, no SLA) or db-custom-2-7680."
  type        = string
}

variable "storage_gb" {
  type = number
}

variable "high_availability" {
  type    = bool
  default = false
}

variable "backup_retention_days" {
  type    = number
  default = 1
}

variable "deletion_protection" {
  type    = bool
  default = false
}

variable "labels" {
  type    = map(string)
  default = {}
}
