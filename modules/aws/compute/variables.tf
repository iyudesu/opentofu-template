variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "vpc_cidr" {
  description = "Source CIDR allowed to reach the app port (the ALB lives in the VPC)."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnets; instances are spread round-robin."
  type        = list(string)
}

variable "instance_count" {
  type = number
}

variable "instance_type" {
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
  description = "Cloud-init / shell script run on first boot."
  type        = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
