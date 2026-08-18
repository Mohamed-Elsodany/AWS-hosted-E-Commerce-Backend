variable "project"     { type = string; default = "ecommerce" }
variable "environment" { type = string; default = "secondary" }
variable "aws_region"  { type = string; default = "us-west-2" }

variable "vpc_cidr"           { type = string; default = "10.1.0.0/16" }
variable "availability_zones" { type = list(string); default = ["us-west-2a", "us-west-2b", "us-west-2c"] }
variable "app_port"           { type = number; default = 3000 }

variable "container_image"      { type = string }
variable "app_version"          { type = string; default = "latest" }
variable "task_cpu"             { type = number; default = 512 }
variable "task_memory"          { type = number; default = 1024 }
variable "desired_count"        { type = number; default = 1 }
variable "min_capacity"         { type = number; default = 1 }
variable "max_capacity"         { type = number; default = 20 }
variable "acm_certificate_arn"  { type = string }

variable "global_cluster_identifier" { type = string }
variable "db_instance_class"         { type = string; default = "db.r7g.large" }
variable "db_instance_count"         { type = number; default = 1 }
variable "db_name"                   { type = string; default = "ecommerce" }
variable "db_username"               { type = string; default = "ecommerceadmin" }
variable "db_password"               { type = string; sensitive = true }
