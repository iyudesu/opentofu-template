variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "repositories" {
  type    = list(string)
  default = ["app"]
}

variable "instance_type" {
  description = "basic | standard | premium"
  type        = string
  default     = "basic"
}

variable "public_cidrs" {
  description = "Public CIDRs allowed to push/pull over the internet. Empty = VPC only."
  type        = list(string)
  default     = []
}

variable "deletion_protection" {
  type    = bool
  default = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
