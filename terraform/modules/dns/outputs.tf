output "primary_health_check_id"   { value = aws_route53_health_check.primary.id }
output "secondary_health_check_id" { value = aws_route53_health_check.secondary.id }
output "api_fqdn"                  { value = aws_route53_record.primary.fqdn }
