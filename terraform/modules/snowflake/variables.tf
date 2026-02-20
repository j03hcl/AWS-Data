variable "gold_bucket_name" {
  type        = string
  description = "Nombre del bucket S3 gold (External Stage apuntará aquí)."
}

variable "gold_bucket_arn" {
  type        = string
  description = "ARN del bucket S3 gold para permisos IAM."
}

variable "aws_account_id" {
  type        = string
  description = "AWS Account ID (necesario para la política de trust de Snowflake)."
}

variable "aws_region" {
  type = string
}

variable "username" {
  type      = string
  sensitive = false
}

variable "password" {
  type      = string
  sensitive = true
}
