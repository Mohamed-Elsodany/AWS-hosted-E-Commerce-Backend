variable "project"     { type = string }
variable "environment" { type = string }
variable "common_tags" { type = map(string); default = {} }
variable "is_primary"  { type = bool; default = false }

variable "database_subnet_ids"         { type = list(string) }
variable "database_security_group_id"  { type = string }
variable "global_cluster_identifier"   { type = string }
variable "kms_key_arn"                 { type = string }

variable "instance_class"  { type = string; default = "db.r7g.large" }
variable "instance_count"  { type = number; default = 2 }
variable "db_name"         { type = string; default = "ecommerce" }
variable "db_username"     { type = string; default = "ecommerceadmin" }
variable "db_password"     { type = string; sensitive = true; default = "" }
variable "alarm_sns_arns"  { type = list(string); default = [] }
