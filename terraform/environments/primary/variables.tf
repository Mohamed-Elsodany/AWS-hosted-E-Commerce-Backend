variable "project"     { type = string; default = "ecommerce" }
variable "environment" { type = string; default = "primary" }
variable "aws_region"  { type = string; default = "us-east-1" }

variable "vpc_cidr"           { type = string; default = "10.0.0.0/16" }
variable "availability_zones" { type = list(string); default = ["us-east-1a", "us-east-1b", "us-east-1c"] }
variable "app_port"           { type = number; default = 3000 }

variable "container_image"      { type = string }
variable "app_version"          { type = string; default = "latest" }
variable "task_cpu"             { type = number; default = 512 }
variable "task_memory"          { type = number; default = 1024 }
variable "desired_count"        { type = number; default = 2 }
variable "min_capacity"         { type = number; default = 2 }
variable "max_capacity"         { type = number; default = 20 }
variable "acm_certificate_arn"  { type = string }

variable "global_cluster_identifier" { type = string }
variable "db_instance_class"         { type = string; default = "db.r7g.large" }
variable "db_instance_count"         { type = number; default = 2 }
variable "db_name"                   { type = string; default = "ecommerce" }
variable "db_username"               { type = string; default = "ecommerceadmin" }
variable "db_password"               { type = string; sensitive = true }
