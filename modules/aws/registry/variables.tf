variable "name" {
  type = string
}

variable "repositories" {
  type = list(string)
}

variable "keep_images" {
  type    = number
  default = 30
}

variable "deletion_protection" {
  description = "When false, repositories are deleted together with their images."
  type        = bool
  default     = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
