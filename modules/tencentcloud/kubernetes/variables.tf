variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

variable "kubernetes_version" {
  description = <<-EOT
    TKE version. The provider's own default is very old, so a pinned default is
    used when null is passed. Check what your region offers with:
      tccli tke DescribeVersions --region ap-bangkok
  EOT
  type        = string
  default     = "1.32.2"
  nullable    = false
}

variable "cluster_level" {
  description = "Managed cluster level (L5, L20, L50...) - sizes the control plane and its fee."
  type        = string
  default     = "L5"
}

variable "pod_cidr" {
  description = "GR container CIDR - must not overlap the VPC or other clusters' CIDRs."
  type        = string
  default     = "172.20.0.0/16"
}

variable "node_os" {
  type    = string
  default = "tlinux3.1x86_64"
}

variable "node_instance_type" {
  type = string
}

variable "node_min" {
  type = number
}

variable "node_max" {
  type = number
}

variable "node_desired" {
  type = number
}

variable "spot" {
  type    = bool
  default = false
}

variable "spot_max_price" {
  type    = string
  default = "1000"
}

variable "admin_cidrs" {
  type    = list(string)
  default = []
}

variable "deletion_protection" {
  type    = bool
  default = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
