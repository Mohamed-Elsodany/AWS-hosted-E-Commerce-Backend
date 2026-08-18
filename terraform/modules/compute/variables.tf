variable "project"     { type = string }
variable "environment" { type = string }
variable "common_tags" { type = map(string); default = {} }

variable "vpc_id"                 { type = string }
variable "public_subnet_ids"      { type = list(string) }
variable "private_subnet_ids"     { type = list(string) }
variable "alb_security_group_id"  { type = string }
variable "app_security_group_id"  { type = string }

variable "container_image"    { type = string }
variable "app_version"        { type = string; default = "latest" }
variable "app_port"           { type = number; default = 3000 }
variable "task_cpu"           { type = number; default = 512 }
variable "task_memory"        { type = number; default = 1024 }
variable "desired_count"      { type = number; default = 2 }
variable "min_capacity"       { type = number; default = 2 }
variable "max_capacity"       { type = number; default = 20 }

variable "db_secret_arn"      { type = string }
variable "kms_key_arn"        { type = string }
variable "acm_certificate_arn" { type = string }
variable "alb_logs_bucket"    { type = string }
variable "alarm_sns_arns"     { type = list(string); default = [] }
