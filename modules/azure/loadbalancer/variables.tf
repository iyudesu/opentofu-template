variable "name" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "target_nic_ids" {
  type = list(string)
}

variable "target_count" {
  type = number
}

variable "nic_ip_configuration_name" {
  type    = string
  default = "internal"
}

variable "target_port" {
  type = number
}

variable "health_check_path" {
  type    = string
  default = "/"
}

variable "tags" {
  type    = map(string)
  default = {}
}
