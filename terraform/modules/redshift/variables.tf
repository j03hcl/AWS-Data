variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "subnet_ids" {
  type        = list(string)
  description = "Lista de subnet IDs privadas para Redshift Serverless (mínimo 2 AZs)."
}

variable "security_group_ids" {
  type = list(string)
}

variable "redshift_role_arn" {
  type = string
}

variable "base_capacity" {
  type        = number
  default     = 8
  description = "Capacidad base en RPUs (mínimo 8). Solo cobra cuando hay queries activos."
}

variable "db_name" {
  type        = string
  description = "Nombre de la base de datos en Redshift Serverless."
  default     = "cenco-demo"
}

variable "admin_username" {
  type        = string
  description = "Nombre del usuario admin de Redshift."
  default     = "adminuser"
}
