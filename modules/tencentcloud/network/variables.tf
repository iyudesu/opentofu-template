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

variable "nat_bandwidth_mbps" {
  type    = number
  default = 100
}

variable "tags" {
  type    = map(string)
  default = {}
}
