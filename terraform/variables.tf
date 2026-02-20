variable "project_name" {
  description = "Nombre base del proyecto. Se usa como prefijo en todos los recursos."
  type        = string
  default     = "acl-aws"

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.project_name))
    error_message = "project_name solo puede contener letras minúsculas, números y guiones."
  }
}

variable "environment" {
  description = "Nombre del entorno (demo, dev, prod)."
  type        = string
  default     = "demo"
}

variable "aws_region" {
  description = "Región AWS donde se despliega el stack."
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "CIDR block para la VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "your_ip_cidr" {
  description = "Tu IP pública en notación CIDR (ej: 1.2.3.4/32). Usada en Security Groups para SSH y Airflow UI. Obtener con: curl ifconfig.me"
  type        = string

  validation {
    condition     = can(cidrhost(var.your_ip_cidr, 0))
    error_message = "your_ip_cidr debe ser un CIDR válido, ej: 1.2.3.4/32"
  }
}

variable "ssh_public_key" {
  description = "Tu clave pública SSH para acceder a la EC2 de Airflow. Obtener con: cat ~/.ssh/id_rsa.pub"
  type        = string
  sensitive   = true
}

variable "redshift_base_capacity" {
  description = "Capacidad base en RPUs para Redshift Serverless. Mínimo: 8. Cada RPU cuesta ~$0.36/hr mientras hay queries activos."
  type        = number
  default     = 8

  validation {
    condition     = var.redshift_base_capacity >= 8 && var.redshift_base_capacity <= 512
    error_message = "redshift_base_capacity debe estar entre 8 y 512 RPUs."
  }
}

variable "enable_quicksight" {
  description = "Habilitar el módulo de QuickSight (Subscription + Dashboard). Free Trial 30 días."
  type        = bool
  default     = false
}

variable "quicksight_email" {
  description = "Email del administrador de QuickSight. Requerido si enable_quicksight = true."
  type        = string
  default     = ""
}

variable "quicksight_admin_user" {
  description = "Nombre del usuario IAM en QuickSight que recibe permisos de admin. Por defecto 'admin'."
  type        = string
  default     = "admin"
}

variable "enable_snowflake" {
  description = "Habilitar el módulo de Snowflake (External Stage). Requiere credenciales Snowflake."
  type        = bool
  default     = false
}

variable "snowflake_organization" {
  description = "Organization name de Snowflake (parte antes del guión en el account ID). Solo necesario si enable_snowflake = true."
  type        = string
  default     = ""
}

variable "snowflake_account_name" {
  description = "Account name de Snowflake (parte después del guión en el account ID). Solo necesario si enable_snowflake = true."
  type        = string
  default     = ""
}

variable "snowflake_username" {
  description = "Usuario de Snowflake. Solo necesario si enable_snowflake = true."
  type        = string
  default     = ""
}

variable "snowflake_password" {
  description = "Password de Snowflake. Solo necesario si enable_snowflake = true."
  type        = string
  default     = ""
  sensitive   = true
}
