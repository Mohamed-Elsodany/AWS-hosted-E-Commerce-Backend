output "cluster_endpoint"       { value = aws_rds_cluster.main.endpoint }
output "cluster_reader_endpoint" { value = aws_rds_cluster.main.reader_endpoint }
output "cluster_identifier"      { value = aws_rds_cluster.main.cluster_identifier }
output "cluster_arn"             { value = aws_rds_cluster.main.arn }
