variable "project"     { type = string }
variable "environment" { type = string }
variable "common_tags" { type = map(string); default = {} }
variable "is_primary"  { type = bool; default = false }

variable "alb_arn"    { type = string }
variable "db_host"    { type = string }
variable "db_name"    { type = string; default = "ecommerce" }
variable "db_username" { type = string; default = "ecommerceadmin" }
variable "db_password" {
  type      = string
  sensitive = true
}
