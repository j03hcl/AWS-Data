variable "project_name" {
  type        = string
  description = "Nombre base del proyecto."
}

variable "environment" {
  type        = string
  description = "Entorno (demo, dev, prod)."
}

variable "aws_region" {
  type        = string
  description = "Región AWS."
}

variable "aws_account_id" {
  type        = string
  description = "ID de la cuenta AWS."
}

# ── QuickSight ────────────────────────────────────────────────────────────────

variable "quicksight_email" {
  type        = string
  description = "Email del administrador de QuickSight. Recibe notificaciones y es el primer autor."
}

variable "quicksight_admin_user" {
  type        = string
  description = "Nombre del usuario IAM/QuickSight que recibe permisos de admin sobre todos los recursos. Ej: 'admin' o tu IAM username."
  default     = "admin"
}

# ── Networking ────────────────────────────────────────────────────────────────

variable "vpc_id" {
  type        = string
  description = "ID de la VPC donde se crea el SG de QuickSight y los subnets de la VPC Connection."
}

variable "private_subnet_ids" {
  type        = list(string)
  description = "Lista de subnets privadas para la VPC Connection de QuickSight → Redshift."
}

variable "redshift_sg_id" {
  type        = string
  description = "ID del Security Group de Redshift (se agrega regla ingress desde el SG de QuickSight)."
}

# ── S3 / Athena ───────────────────────────────────────────────────────────────

variable "raw_bucket_arn" {
  type        = string
  description = "ARN del bucket S3 raw."
}

variable "silver_bucket_arn" {
  type        = string
  description = "ARN del bucket S3 silver."
}

variable "gold_bucket_arn" {
  type        = string
  description = "ARN del bucket S3 gold."
}

variable "athena_results_bucket_arn" {
  type        = string
  description = "ARN del bucket S3 para resultados de Athena."
}

variable "athena_results_bucket_name" {
  type        = string
  description = "Nombre del bucket S3 para resultados de Athena."
}

# ── Glue Catalog ──────────────────────────────────────────────────────────────

variable "gold_database_name" {
  type        = string
  description = "Nombre de la base de datos Glue gold (cenco-demo_gold)."
}

variable "silver_database_name" {
  type        = string
  description = "Nombre de la base de datos Glue silver."
}

variable "raw_database_name" {
  type        = string
  description = "Nombre de la base de datos Glue raw."
}

# ── Redshift ──────────────────────────────────────────────────────────────────

variable "redshift_host" {
  type        = string
  description = "Host del Redshift Serverless workgroup (sin puerto)."
}

variable "redshift_port" {
  type        = number
  description = "Puerto de Redshift (default 5439)."
  default     = 5439
}

variable "redshift_database" {
  type        = string
  description = "Nombre de la base de datos en Redshift."
  default     = "cenco-demo"
}

variable "redshift_secret_arn" {
  type        = string
  description = "ARN del Secret Manager con credenciales de Redshift (para data source + IAM policy)."
  sensitive   = true
}

# ── Snowflake (opcional) ──────────────────────────────────────────────────────

variable "enable_snowflake" {
  type        = bool
  description = "Habilitar data source y datasets de Snowflake en QuickSight."
  default     = false
}

variable "snowflake_account" {
  type        = string
  description = "Account identifier de Snowflake (ej: DRZEQYZ-URC47891). Solo si enable_snowflake=true."
  default     = ""
}

variable "snowflake_username" {
  type        = string
  description = "Usuario de Snowflake. Solo si enable_snowflake=true."
  default     = ""
}

variable "snowflake_password" {
  type        = string
  description = "Password de Snowflake. Solo si enable_snowflake=true."
  default     = ""
  sensitive   = true
}

variable "snowflake_database" {
  type        = string
  description = "Base de datos en Snowflake."
  default     = "CENCO_DEMO"
}

variable "snowflake_warehouse" {
  type        = string
  description = "Warehouse de Snowflake."
  default     = "CENCO_DEMO_WH"
}
