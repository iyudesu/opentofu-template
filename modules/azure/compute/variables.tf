variable "name" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "zones" {
  description = "Availability zones (e.g. [\"1\",\"2\"]); empty for regions without zones."
  type        = list(string)
  default     = []
}

variable "instance_count" {
  type = number
}

variable "vm_size" {
  type = string
}

variable "disk_size_gb" {
  type    = number
  default = 30
}

variable "app_port" {
  type = number
}

variable "allowed_cidrs" {
  description = "Client CIDRs (an Azure Standard LB preserves the client source IP)."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "user_data" {
  type = string
}

variable "ssh_public_key" {
  type    = string
  default = null
}

variable "tags" {
  type    = map(string)
  default = {}
}
