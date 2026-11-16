variable "name" {
  type = string
}

variable "network_id" {
  type = string
}

variable "subnet_self_link" {
  type = string
}

variable "zones" {
  type = list(string)
}

variable "instance_count" {
  type = number
}

variable "machine_type" {
  type = string
}

variable "disk_size_gb" {
  type    = number
  default = 20
}

variable "app_port" {
  type = number
}

variable "user_data" {
  type = string
}

variable "labels" {
  type    = map(string)
  default = {}
}
