variable "name" {
  type = string
}

variable "instance_groups" {
  type = list(string)
}

variable "group_count" {
  type = number
}

variable "target_port" {
  type = number
}

variable "health_check_path" {
  type    = string
  default = "/"
}
