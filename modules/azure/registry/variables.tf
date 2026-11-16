variable "name" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "repositories" {
  type    = list(string)
  default = ["app"]
}

variable "sku" {
  type    = string
  default = "Basic"
}

variable "grant_pull_to_kubernetes" {
  description = "Create an AcrPull role assignment for the AKS kubelet identity."
  type        = bool
  default     = false
}

variable "kubelet_object_id" {
  type    = string
  default = null
}

variable "tags" {
  type    = map(string)
  default = {}
}
