# ── Identidad AWS ────────────────────────────────────────────────────────────
output "aws_account_id" {
  description = "ID de la cuenta AWS."
  value       = data.aws_caller_identity.current.account_id
}

output "aws_region" {
  description = "Región AWS del despliegue."
  value       = data.aws_region.current.name
}

# ── Networking ────────────────────────────────────────────────────────────────
output "vpc_id" {
  description = "ID de la VPC."
  value       = module.networking.vpc_id
}

# ── S3 DataLake ───────────────────────────────────────────────────────────────
output "raw_bucket_name" {
  description = "Nombre del bucket S3 de la capa raw (bronze)."
  value       = module.s3_datalake.raw_bucket_name
}

output "silver_bucket_name" {
  description = "Nombre del bucket S3 de la capa silver."
  value       = module.s3_datalake.silver_bucket_name
}

output "gold_bucket_name" {
  description = "Nombre del bucket S3 de la capa gold."
  value       = module.s3_datalake.gold_bucket_name
}

output "scripts_bucket_name" {
  description = "Nombre del bucket S3 para scripts de Glue."
  value       = module.s3_datalake.scripts_bucket_name
}

output "airflow_bucket_name" {
  description = "Nombre del bucket S3 para Airflow (DAGs, logs)."
  value       = module.s3_datalake.airflow_bucket_name
}

output "athena_results_bucket_name" {
  description = "Nombre del bucket S3 para resultados de Athena."
  value       = module.s3_datalake.athena_results_bucket_name
}

# ── Glue ─────────────────────────────────────────────────────────────────────
output "raw_crawler_name" {
  description = "Nombre del Glue Crawler para la capa raw."
  value       = module.glue.raw_crawler_name
}

output "silver_crawler_name" {
  description = "Nombre del Glue Crawler para la capa silver."
  value       = module.glue.silver_crawler_name
}

output "gold_crawler_name" {
  description = "Nombre del Glue Crawler para la capa gold."
  value       = module.glue.gold_crawler_name
}

output "bronze_to_silver_job_name" {
  description = "Nombre del Glue Job bronze→silver."
  value       = module.glue.bronze_to_silver_job_name
}

output "silver_to_gold_job_name" {
  description = "Nombre del Glue Job silver→gold."
  value       = module.glue.silver_to_gold_job_name
}

output "redshift_loader_job_name" {
  description = "Nombre del Glue Job que carga Redshift."
  value       = module.glue.redshift_loader_job_name
}

# ── Redshift ──────────────────────────────────────────────────────────────────
output "redshift_workgroup_endpoint" {
  description = "Endpoint del Redshift Serverless workgroup."
  value       = module.redshift.workgroup_endpoint
}

output "redshift_secret_arn" {
  description = "ARN del secret en Secrets Manager con credenciales Redshift."
  value       = module.redshift.redshift_secret_arn
  sensitive   = true
}

# ── Airflow EC2 ───────────────────────────────────────────────────────────────
output "airflow_elastic_ip" {
  description = "Elastic IP de la instancia EC2 con Airflow."
  value       = module.airflow_ec2.elastic_ip
}

output "airflow_ui_url" {
  description = "URL de la interfaz web de Airflow."
  value       = "http://${module.airflow_ec2.elastic_ip}:8080"
}

output "airflow_ssh_command" {
  description = "Comando SSH para conectarse a la EC2 de Airflow."
  value       = "ssh -i ~/.ssh/id_rsa ec2-user@${module.airflow_ec2.elastic_ip}"
}

# ── QuickSight ────────────────────────────────────────────────────────────────
output "quicksight_dashboard_url" {
  description = "URL del dashboard de QuickSight (solo si enable_quicksight = true)."
  value       = var.enable_quicksight ? module.quicksight[0].dashboard_url : "QuickSight no habilitado (enable_quicksight = false)."
}

output "quicksight_console_url" {
  description = "URL de la consola de QuickSight."
  value       = var.enable_quicksight ? module.quicksight[0].quicksight_console_url : "QuickSight no habilitado."
}

# ── Lake Formation ────────────────────────────────────────────────────────────
output "raw_database_name" {
  description = "Nombre de la base de datos Glue para la capa raw."
  value       = module.lake_formation.raw_database_name
}

output "silver_database_name" {
  description = "Nombre de la base de datos Glue para la capa silver."
  value       = module.lake_formation.silver_database_name
}

output "gold_database_name" {
  description = "Nombre de la base de datos Glue para la capa gold."
  value       = module.lake_formation.gold_database_name
}
