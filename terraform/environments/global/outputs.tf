output "hosted_zone_id"              { value = aws_route53_zone.main.zone_id }
output "hosted_zone_name_servers"    { value = aws_route53_zone.main.name_servers }
output "global_cluster_identifier"   { value = aws_rds_global_cluster.main.id }
output "ecr_repository_url"          { value = aws_ecr_repository.app.repository_url }
output "tfstate_bucket"              { value = aws_s3_bucket.tfstate.bucket }
