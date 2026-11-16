variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "zones" {
  type = list(string)
}

variable "subnet_ids" {
  description = "Database subnets, same order as zones."
  type        = list(string)
}

variable "engine_version" {
  type    = string
  default = "16"
}

variable "memory_gb" {
  type = number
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
  default = 3
}

variable "deletion_protection" {
  type    = bool
  default = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
