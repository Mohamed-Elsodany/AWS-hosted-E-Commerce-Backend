terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = { source = "hashicorp/aws"; version = "~> 5.0" }
  }

  backend "s3" {
    bucket         = "ecommerce-tfstate-global"
    key            = "environments/dns/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "ecommerce-tfstate-lock"
  }
}

provider "aws" {
  region = "us-east-1"
}

data "terraform_remote_state" "global" {
  backend = "s3"
  config = {
    bucket = "ecommerce-tfstate-global"
    key    = "global/terraform.tfstate"
    region = "us-east-1"
  }
}

data "terraform_remote_state" "primary" {
  backend = "s3"
  config = {
    bucket = "ecommerce-tfstate-global"
    key    = "environments/primary/terraform.tfstate"
    region = "us-east-1"
  }
}

data "terraform_remote_state" "secondary" {
  backend = "s3"
  config = {
    bucket = "ecommerce-tfstate-global"
    key    = "environments/secondary/terraform.tfstate"
    region = "us-east-1"
  }
}

module "dns" {
  source = "../../modules/dns"

  project        = var.project
  hosted_zone_id = data.terraform_remote_state.global.outputs.hosted_zone_id
  api_domain     = "api.${var.domain_name}"

  primary_alb_dns       = data.terraform_remote_state.primary.outputs.alb_dns_name
  primary_alb_zone_id   = data.terraform_remote_state.primary.outputs.alb_zone_id
  secondary_alb_dns     = data.terraform_remote_state.secondary.outputs.alb_dns_name
  secondary_alb_zone_id = data.terraform_remote_state.secondary.outputs.alb_zone_id

  alarm_sns_arns = [data.terraform_remote_state.primary.outputs.alarm_sns_arn]

  common_tags = {
    Project   = var.project
    ManagedBy = "Terraform"
  }
}
