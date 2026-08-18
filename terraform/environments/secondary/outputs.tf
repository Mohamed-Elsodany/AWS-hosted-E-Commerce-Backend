output "alb_dns_name"        { value = module.compute.alb_dns_name }
output "alb_zone_id"         { value = module.compute.alb_zone_id }
output "ecs_cluster_name"    { value = module.compute.ecs_cluster_name }
output "db_cluster_endpoint" { value = module.database.cluster_endpoint }
output "alarm_sns_arn"       { value = module.security.alarm_sns_arn }
