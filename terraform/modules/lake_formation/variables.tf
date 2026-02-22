variable "project_name" {
  type = string
}

variable "caller_arn" {
  type        = string
  description = "ARN del caller de Terraform (tu usuario/role IAM). Se agrega como admin de Lake Formation."
}

variable "glue_role_arn" {
  type = string
}

variable "redshift_role_arn" {
  type = string
}

variable "airflow_ec2_role_arn" {
  type = string
}

variable "lf_registration_role_arn" {
  type = string
}

variable "raw_bucket_arn" {
  type = string
}

variable "silver_bucket_arn" {
  type = string
}

variable "gold_bucket_arn" {
  type = string
}

variable "raw_database_name" {
  type        = string
  description = "Nombre de la base de datos Glue para la capa raw."
}

variable "silver_database_name" {
  type        = string
  description = "Nombre de la base de datos Glue para la capa silver."
}

variable "gold_database_name" {
  type        = string
  description = "Nombre de la base de datos Glue para la capa gold."
}
