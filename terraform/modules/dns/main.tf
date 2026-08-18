resource "aws_route53_health_check" "primary" {
  fqdn              = var.primary_alb_dns
  port              = 443
  type              = "HTTPS"
  resource_path     = "/health"
  failure_threshold = 3
  request_interval  = 30

  tags = merge(var.common_tags, { Name = "${var.project}-primary-health-check" })
}

resource "aws_route53_health_check" "secondary" {
  fqdn              = var.secondary_alb_dns
  port              = 443
  type              = "HTTPS"
  resource_path     = "/health"
  failure_threshold = 3
  request_interval  = 30

  tags = merge(var.common_tags, { Name = "${var.project}-secondary-health-check" })
}

# ─── Failover routing records ─────────────────────────────────────────────────

resource "aws_route53_record" "primary" {
  zone_id = var.hosted_zone_id
  name    = var.api_domain
  type    = "A"

  failover_routing_policy {
    type = "PRIMARY"
  }

  alias {
    name                   = var.primary_alb_dns
    zone_id                = var.primary_alb_zone_id
    evaluate_target_health = true
  }

  health_check_id = aws_route53_health_check.primary.id
  set_identifier  = "primary"
}

resource "aws_route53_record" "secondary" {
  zone_id = var.hosted_zone_id
  name    = var.api_domain
  type    = "A"

  failover_routing_policy {
    type = "SECONDARY"
  }

  alias {
    name                   = var.secondary_alb_dns
    zone_id                = var.secondary_alb_zone_id
    evaluate_target_health = true
  }

  health_check_id = aws_route53_health_check.secondary.id
  set_identifier  = "secondary"
}

# ─── CloudWatch alarm for DNS health ─────────────────────────────────────────

resource "aws_cloudwatch_metric_alarm" "primary_health" {
  alarm_name          = "${var.project}-primary-endpoint-health"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  metric_name         = "HealthCheckStatus"
  namespace           = "AWS/Route53"
  period              = 60
  statistic           = "Minimum"
  threshold           = 1
  alarm_description   = "Primary region health check failed — failover may be active"
  alarm_actions       = var.alarm_sns_arns
  ok_actions          = var.alarm_sns_arns

  dimensions = { HealthCheckId = aws_route53_health_check.primary.id }
  tags       = var.common_tags
}
