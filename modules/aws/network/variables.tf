variable "name" {
  description = "Name prefix for all resources, e.g. dojo-dev-aws."
  type        = string
}

variable "cidr" {
  description = "VPC CIDR. A /16 is recommended (split into /20 blocks)."
  type        = string
}

variable "zones" {
  description = "Availability zones to spread subnets across (2-4)."
  type        = list(string)

  validation {
    condition     = length(var.zones) >= 2 && length(var.zones) <= 4
    error_message = "AWS needs 2-4 AZs (ALB and EKS require at least two)."
  }
}

variable "nat_mode" {
  description = "none | single | per_az. per_az is HA but costs one NAT gateway per AZ."
  type        = string
  default     = "single"

  validation {
    condition     = contains(["none", "single", "per_az"], var.nat_mode)
    error_message = "nat_mode must be none, single or per_az."
  }
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
