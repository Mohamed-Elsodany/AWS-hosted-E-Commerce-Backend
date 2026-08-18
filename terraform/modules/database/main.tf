data "aws_region" "current" {}

resource "aws_db_subnet_group" "main" {
  name       = "${var.project}-${var.environment}-db-subnet-group"
  subnet_ids = var.database_subnet_ids
  tags       = var.common_tags
}

resource "aws_rds_cluster_parameter_group" "main" {
  name        = "${var.project}-${var.environment}-cluster-pg"
  family      = "aurora-postgresql15"
  description = "Aurora PostgreSQL cluster parameter group"

  parameter {
    name  = "log_statement"
    value = "ddl"
  }

  parameter {
    name  = "log_min_duration_statement"
    value = "1000"
  }

  parameter {
    name  = "shared_preload_libraries"
    value = "pg_stat_statements"
  }

  tags = var.common_tags
}

resource "aws_rds_cluster" "main" {
  cluster_identifier        = "${var.project}-${var.environment}"
  engine                    = "aurora-postgresql"
  engine_version            = "15.4"
  global_cluster_identifier = var.global_cluster_identifier
  database_name             = var.is_primary ? var.db_name : null
  master_username           = var.is_primary ? var.db_username : null
  master_password           = var.is_primary ? var.db_password : null

  db_subnet_group_name            = aws_db_subnet_group.main.name
  vpc_security_group_ids          = [var.database_security_group_id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.main.name
  kms_key_id                      = var.kms_key_arn
  storage_encrypted               = true

  backup_retention_period   = 7
  preferred_backup_window   = "03:00-04:00"
  preferred_maintenance_window = "mon:04:00-mon:05:00"

  deletion_protection             = var.environment == "primary"
  skip_final_snapshot             = var.environment != "primary"
  final_snapshot_identifier       = var.environment == "primary" ? "${var.project}-${var.environment}-final-snapshot" : null
  copy_tags_to_snapshot           = true

  enabled_cloudwatch_logs_exports = ["postgresql"]

  tags = var.common_tags

  lifecycle {
    ignore_changes = [replication_source_identifier, global_cluster_identifier]
  }
}

resource "aws_rds_cluster_instance" "main" {
  count              = var.instance_count
  identifier         = "${var.project}-${var.environment}-${count.index}"
  cluster_identifier = aws_rds_cluster.main.id
  instance_class     = var.instance_class
  engine             = aws_rds_cluster.main.engine
  engine_version     = aws_rds_cluster.main.engine_version

  performance_insights_enabled          = true
  performance_insights_kms_key_id       = var.kms_key_arn
  performance_insights_retention_period = 7

  monitoring_interval = 60
  monitoring_role_arn = aws_iam_role.rds_enhanced_monitoring.arn

  auto_minor_version_upgrade = true

  tags = merge(var.common_tags, {
    Role = count.index == 0 ? "writer" : "reader"
  })
}

resource "aws_iam_role" "rds_enhanced_monitoring" {
  name = "${var.project}-${var.environment}-rds-monitoring"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "monitoring.rds.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "rds_enhanced_monitoring" {
  role       = aws_iam_role.rds_enhanced_monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}

# ─── CloudWatch Alarms ───────────────────────────────────────────────────────

resource "aws_cloudwatch_metric_alarm" "db_cpu" {
  alarm_name          = "${var.project}-${var.environment}-db-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 60
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "Aurora CPU > 80%"
  alarm_actions       = var.alarm_sns_arns

  dimensions = { DBClusterIdentifier = aws_rds_cluster.main.cluster_identifier }
  tags       = var.common_tags
}

resource "aws_cloudwatch_metric_alarm" "db_connections" {
  alarm_name          = "${var.project}-${var.environment}-db-connections"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = 60
  statistic           = "Average"
  threshold           = 500
  alarm_description   = "Aurora connections > 500"
  alarm_actions       = var.alarm_sns_arns

  dimensions = { DBClusterIdentifier = aws_rds_cluster.main.cluster_identifier }
  tags       = var.common_tags
}

resource "aws_cloudwatch_metric_alarm" "db_replica_lag" {
  count               = var.is_primary ? 0 : 1
  alarm_name          = "${var.project}-${var.environment}-db-replica-lag"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "AuroraGlobalDBReplicationLag"
  namespace           = "AWS/RDS"
  period              = 60
  statistic           = "Maximum"
  threshold           = 30000
  alarm_description   = "Global DB replication lag > 30s"
  alarm_actions       = var.alarm_sns_arns

  dimensions = { DBClusterIdentifier = aws_rds_cluster.main.cluster_identifier }
  tags       = var.common_tags
}
