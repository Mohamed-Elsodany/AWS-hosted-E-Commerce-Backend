project     = "ecommerce"
environment = "secondary"
aws_region  = "us-west-2"

vpc_cidr           = "10.1.0.0/16"
availability_zones = ["us-west-2a", "us-west-2b", "us-west-2c"]

container_image = "123456789012.dkr.ecr.us-east-1.amazonaws.com/ecommerce/app:latest"

task_cpu      = 512
task_memory   = 1024
desired_count = 1     # Kept warm but lean; scales on failover
min_capacity  = 1
max_capacity  = 20

db_instance_class = "db.r7g.large"
db_instance_count = 1     # Reader only; promoted to writer on failover
db_name           = "ecommerce"
db_username       = "ecommerceadmin"
