output "kms_key_arn"      { value = aws_kms_key.main.arn }
output "kms_key_id"       { value = aws_kms_key.main.key_id }
output "db_secret_arn"    { value = aws_secretsmanager_secret.db.arn }
output "waf_acl_arn"      { value = aws_wafv2_web_acl.main.arn }
output "alb_logs_bucket"  { value = aws_s3_bucket.alb_logs.bucket }
output "alarm_sns_arn"    { value = aws_sns_topic.alarms.arn }
