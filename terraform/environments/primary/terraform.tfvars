project     = "ecommerce"
environment = "primary"
aws_region  = "us-east-1"

vpc_cidr           = "10.0.0.0/16"
availability_zones = ["us-east-1a", "us-east-1b", "us-east-1c"]

# Set via CI/CD environment variable: TF_VAR_container_image
container_image = "123456789012.dkr.ecr.us-east-1.amazonaws.com/ecommerce/app:latest"

task_cpu      = 512
task_memory   = 1024
desired_count = 2
min_capacity  = 2
max_capacity  = 20

# Set via CI/CD or AWS Secrets Manager bootstrap
# acm_certificate_arn = "arn:aws:acm:us-east-1:..."
# global_cluster_identifier = "ecommerce-global"
# db_password set via TF_VAR_db_password environment variable

db_instance_class = "db.r7g.large"
db_instance_count = 2
db_name           = "ecommerce"
db_username       = "ecommerceadmin"
