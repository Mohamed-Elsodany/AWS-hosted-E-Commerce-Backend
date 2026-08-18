variable "project" {
  type        = string
  description = "Project name used as resource prefix"
}

variable "environment" {
  type        = string
  description = "Environment name (primary, secondary, staging)"
}

variable "vpc_cidr" {
  type        = string
  description = "VPC CIDR block"
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  type        = list(string)
  description = "List of AZs to deploy into (minimum 2, recommended 3)"
}

variable "app_port" {
  type        = number
  description = "Application container port"
  default     = 3000
}

variable "common_tags" {
  type        = map(string)
  description = "Tags applied to all resources"
  default     = {}
}
