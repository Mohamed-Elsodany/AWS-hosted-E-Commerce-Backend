terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket         = "ecommerce-tfstate-global"
    key            = "environments/secondary/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "ecommerce-tfstate-lock"
  }
}

provider "aws" {
  region = var.aws_region
}

locals {
  common_tags = {
    Project     = var.project
    Environment = var.environment
    Region      = var.aws_region
    ManagedBy   = "Terraform"
    Repository  = "aws-hosted-e-commerce-backend"
  }
}

# ─── Networking ───────────────────────────────────────────────────────────────

module "networking" {
  source = "../../modules/networking"

  project            = var.project
  environment        = var.environment
  vpc_cidr           = var.vpc_cidr
  availability_zones = var.availability_zones
  app_port           = var.app_port
  common_tags        = local.common_tags
}

# ─── Security ────────────────────────────────────────────────────────────────

module "security" {
  source = "../../modules/security"

  project     = var.project
  environment = var.environment
  is_primary  = false
  common_tags = local.common_tags

  alb_arn     = module.compute.alb_arn
  db_host     = module.database.cluster_endpoint
  db_name     = var.db_name
  db_username = var.db_username
  db_password = var.db_password
}

# ─── Compute ─────────────────────────────────────────────────────────────────

module "compute" {
  source = "../../modules/compute"

  project     = var.project
  environment = var.environment
  common_tags = local.common_tags

  vpc_id                = module.networking.vpc_id
  public_subnet_ids     = module.networking.public_subnet_ids
  private_subnet_ids    = module.networking.private_subnet_ids
  alb_security_group_id = module.networking.alb_security_group_id
  app_security_group_id = module.networking.app_security_group_id

  container_image     = var.container_image
  app_version         = var.app_version
  app_port            = var.app_port
  task_cpu            = var.task_cpu
  task_memory         = var.task_memory
  desired_count       = var.desired_count
  min_capacity        = var.min_capacity
  max_capacity        = var.max_capacity

  db_secret_arn       = module.security.db_secret_arn
  kms_key_arn         = module.security.kms_key_arn
  acm_certificate_arn = var.acm_certificate_arn
  alb_logs_bucket     = module.security.alb_logs_bucket
  alarm_sns_arns      = [module.security.alarm_sns_arn]

  depends_on = [module.security]
}

# ─── Database (Aurora PostgreSQL — secondary reader cluster) ──────────────────

module "database" {
  source = "../../modules/database"

  project     = var.project
  environment = var.environment
  is_primary  = false
  common_tags = local.common_tags

  database_subnet_ids        = module.networking.database_subnet_ids
  database_security_group_id = module.networking.database_security_group_id
  global_cluster_identifier  = var.global_cluster_identifier
  kms_key_arn                = module.security.kms_key_arn

  instance_class  = var.db_instance_class
  instance_count  = var.db_instance_count
  alarm_sns_arns  = [module.security.alarm_sns_arn]
}

# ─── DNS Failover (only deployed once, from primary; referenced here for output)
# The dns module is deployed from the primary environment once both ALBs exist.
