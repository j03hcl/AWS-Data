variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "your_ip_cidr" {
  type        = string
  description = "Tu IP pública en CIDR para Security Groups (SSH + Airflow UI)."
}

variable "aws_region" {
  type = string
}
