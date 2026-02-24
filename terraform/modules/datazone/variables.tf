variable "project_name" {
  description = "Nombre base del proyecto. Usado como prefijo en todos los recursos DataZone."
  type        = string
}

variable "environment" {
  description = "Nombre del entorno (demo, dev, prod)."
  type        = string
}

variable "aws_region" {
  description = "Región AWS donde se despliega el dominio DataZone."
  type        = string
}

variable "account_id" {
  description = "ID de la cuenta AWS. Usado en trust policies y ARNs."
  type        = string
}

variable "gold_database_name" {
  description = "Nombre de la base de datos Glue de la capa gold (fuente principal de assets en DataZone)."
  type        = string
}

variable "silver_database_name" {
  description = "Nombre de la base de datos Glue de la capa silver."
  type        = string
}

variable "gold_bucket_arn" {
  description = "ARN del bucket S3 de la capa gold. Usado en la política del rol de provisioning."
  type        = string
}

variable "silver_bucket_arn" {
  description = "ARN del bucket S3 de la capa silver. Usado en la política del rol de provisioning."
  type        = string
}
