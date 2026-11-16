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
  description = "Zones matching subnet_ids (same order)."
  type        = list(string)
}

variable "subnet_ids" {
  type = list(string)
}

variable "instance_count" {
  type = number
}

variable "instance_type" {
  type = string
}

variable "disk_size_gb" {
  type    = number
  default = 50
}

variable "image_id" {
  description = "Pin an image ID; null = latest public image matching image_name_regex."
  type        = string
  default     = null
}

variable "image_name_regex" {
  type    = string
  default = "^Ubuntu Server 24\\.04"
}

variable "app_port" {
  type = number
}

variable "user_data" {
  type = string
}

variable "ssh_public_key" {
  type    = string
  default = null
}

variable "deletion_protection" {
  type    = bool
  default = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
