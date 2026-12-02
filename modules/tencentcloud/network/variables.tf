variable "name" {
  type = string
}

variable "cidr" {
  type = string
}

variable "zones" {
  description = "e.g. [\"ap-bangkok-1\", \"ap-bangkok-2\"]"
  type        = list(string)

  validation {
    condition     = length(var.zones) >= 1 && length(var.zones) <= 4
    error_message = "Use 1-4 zones."
  }
}

variable "nat_enabled" {
  type    = bool
  default = true
}

variable "nat_product_version" {
  description = "2 = Standard NAT (recommended, cheaper), 1 = Classic NAT."
  type        = number
  default     = 2

  validation {
    condition     = contains([1, 2], var.nat_product_version)
    error_message = "nat_product_version must be 1 (Classic) or 2 (Standard)."
  }
}

variable "nat_bandwidth_mbps" {
  description = "Classic NAT only."
  type        = number
  default     = 100
}

variable "tags" {
  type    = map(string)
  default = {}
}
