variable "project"          { type = string }
variable "hosted_zone_id"   { type = string }
variable "api_domain"       { type = string }
variable "common_tags"      { type = map(string); default = {} }

variable "primary_alb_dns"     { type = string }
variable "primary_alb_zone_id" { type = string }
variable "secondary_alb_dns"   { type = string }
variable "secondary_alb_zone_id" { type = string }
variable "alarm_sns_arns"      { type = list(string); default = [] }
