variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "target_ids" {
  type = list(string)
}

variable "target_count" {
  type = number
}

variable "target_port" {
  type = number
}

variable "health_check_path" {
  type    = string
  default = "/"
}

variable "deletion_protection" {
  type    = bool
  default = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
