variable "project_name" {
  type = string
}

variable "glue_role_arn" {
  type = string
}

variable "raw_bucket_name" {
  type = string
}

variable "silver_bucket_name" {
  type = string
}

variable "gold_bucket_name" {
  type = string
}

variable "scripts_bucket_name" {
  type = string
}

variable "raw_database_name" {
  type = string
}

variable "silver_database_name" {
  type = string
}

variable "gold_database_name" {
  type = string
}

variable "private_subnet_id" {
  type        = string
  description = "Subnet privada para la conexión JDBC de Glue a Redshift."
}

variable "redshift_sg_id" {
  type        = string
  description = "Security group de Redshift para la conexión Glue."
}

variable "redshift_endpoint" {
  type        = string
  description = "Endpoint host:port de Redshift Serverless (output del módulo redshift)."
}

variable "redshift_admin_username" {
  type        = string
  description = "Username del admin de Redshift."
  default     = "adminuser"
}

variable "redshift_admin_password" {
  type        = string
  description = "Password del admin de Redshift."
  sensitive   = true
}

variable "redshift_db_name" {
  type        = string
  description = "Nombre de la base de datos en Redshift."
  default     = "cenco-demo"
}

variable "redshift_schema" {
  type        = string
  description = "Schema de Redshift donde se cargan las tablas gold."
  default     = "gold"
}

variable "redshift_workgroup_name" {
  type        = string
  description = "Nombre del workgroup de Redshift Serverless (para Data API)."
}

# ── Configuración de Glue Jobs ─────────────────────────────────────────────────
variable "glue_version" {
  type        = string
  description = "Versión del runtime de Glue (ej: '4.0')."
  default     = "4.0"
}

variable "worker_type" {
  type        = string
  description = "Tipo de worker Glue (G.025X, G.1X, G.2X). G.1X = mínimo con soporte Spark."
  default     = "G.1X"
}

variable "num_workers" {
  type        = number
  description = "Número de workers Glue (mínimo 2: 1 driver + 1 executor)."
  default     = 2
}

variable "max_retries" {
  type        = number
  description = "Reintentos automáticos al fallar un job. 0 = sin reintentos (control de costos)."
  default     = 0
}

variable "job_timeout_minutes" {
  type        = number
  description = "Timeout en minutos para cada Glue Job."
  default     = 30
}

# ── Estructura de datos ────────────────────────────────────────────────────────
variable "raw_table_prefixes" {
  type        = list(string)
  description = "Lista de carpetas/tablas en la capa raw (y silver)."
  default     = ["customers", "products", "orders", "order_items"]
}

variable "gold_table_prefixes" {
  type        = list(string)
  description = "Lista de carpetas/tablas en la capa gold."
  default     = ["dim_customers", "dim_products", "fact_orders", "agg_daily_revenue"]
}
