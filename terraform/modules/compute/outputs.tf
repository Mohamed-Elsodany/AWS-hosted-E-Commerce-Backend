output "alb_arn"          { value = aws_lb.main.arn }
output "alb_arn_suffix"   { value = aws_lb.main.arn_suffix }
output "alb_dns_name"     { value = aws_lb.main.dns_name }
output "alb_zone_id"      { value = aws_lb.main.zone_id }
output "ecs_cluster_name" { value = aws_ecs_cluster.main.name }
output "ecs_service_name" { value = aws_ecs_service.app.name }
output "target_group_arn" { value = aws_lb_target_group.app.arn }
