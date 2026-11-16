variable "name" {
  type = string
}

variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "repositories" {
  type    = list(string)
  default = ["app"]
}

variable "keep_images" {
  type    = number
  default = 30
}

variable "labels" {
  type    = map(string)
  default = {}
}
