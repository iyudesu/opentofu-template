variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "target_ids" {
  description = "EC2 instance IDs to register."
  type        = list(string)
}

variable "target_count" {
  description = "Number of targets (must be known at plan time, unlike the IDs)."
  type        = number
}

variable "target_port" {
  type = number
}

variable "health_check_path" {
  type    = string
  default = "/"
}

variable "allowed_cidrs" {
  description = "Who may reach the ALB on :80."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "deletion_protection" {
  type    = bool
  default = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
