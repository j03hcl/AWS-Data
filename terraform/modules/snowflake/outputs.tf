output "snowflake_iam_role_arn" {
  description = "ARN del IAM Role para Snowflake Storage Integration. Usar al crear la integración en Snowflake."
  value       = aws_iam_role.snowflake_integration.arn
}

output "snowflake_iam_role_name" {
  value = aws_iam_role.snowflake_integration.name
}

output "gold_stage_s3_url" {
  description = "URL S3 del External Stage (para configurar en Snowflake)."
  value       = "s3://${var.gold_bucket_name}/"
}
