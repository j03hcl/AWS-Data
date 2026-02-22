output "workgroup_endpoint" {
  description = "Endpoint del Redshift Serverless workgroup (host:port)."
  value       = "${aws_redshiftserverless_workgroup.main.endpoint[0].address}:${aws_redshiftserverless_workgroup.main.endpoint[0].port}"
}

output "workgroup_name" {
  description = "Nombre del workgroup de Redshift Serverless."
  value       = aws_redshiftserverless_workgroup.main.workgroup_name
}

output "workgroup_arn" {
  value = aws_redshiftserverless_workgroup.main.arn
}

output "namespace_id" {
  value = aws_redshiftserverless_namespace.main.id
}

output "redshift_secret_arn" {
  description = "ARN del secret en Secrets Manager con credenciales Redshift admin."
  value       = aws_secretsmanager_secret.redshift_admin.arn
  sensitive   = true
}

output "redshift_db_name" {
  value = var.db_name
}

output "redshift_admin_username" {
  value = var.admin_username
}

output "redshift_admin_password" {
  description = "Password del admin de Redshift (generada por random_password)."
  value       = random_password.redshift_admin.result
  sensitive   = true
}
