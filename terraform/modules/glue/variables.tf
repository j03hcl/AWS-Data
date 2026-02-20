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

variable "redshift_workgroup_name" {
  type        = string
  description = "Nombre del workgroup de Redshift Serverless (para Data API)."
}
