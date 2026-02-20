variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "public_subnet_id" {
  type        = string
  description = "Subnet pública donde se despliega la EC2 de Airflow."
}

variable "airflow_sg_id" {
  type        = string
  description = "Security group para la EC2 de Airflow."
}

variable "airflow_instance_profile_name" {
  type        = string
  description = "Nombre del IAM Instance Profile para la EC2."
}

variable "airflow_bucket_name" {
  type        = string
  description = "Bucket S3 con docker-compose.yml y DAGs de Airflow."
}

variable "ssh_public_key" {
  type        = string
  description = "Clave pública SSH para acceder a la EC2."
  sensitive   = true
}

variable "instance_type" {
  type        = string
  default     = "t3.small" # 2 vCPU, 2GB RAM. ~$0.023/hr. Recomendado para Airflow+Docker.
  description = "Tipo de instancia EC2."
}

variable "root_volume_size_gb" {
  type    = number
  default = 30 # Free Tier: 30GB gp2; AL2023 AMI requiere >= 30GB
}

variable "airflow_version" {
  type    = string
  default = "2.8.4"
}

# ── Variables para configurar Airflow automáticamente ─────────────────────────
variable "raw_bucket_name" {
  type        = string
  description = "Nombre del bucket S3 raw (para Airflow Variable)."
}

variable "raw_crawler_name" {
  type        = string
  description = "Nombre del Glue Crawler raw."
}

variable "silver_crawler_name" {
  type        = string
  description = "Nombre del Glue Crawler silver."
}

variable "gold_crawler_name" {
  type        = string
  description = "Nombre del Glue Crawler gold."
}

variable "bronze_to_silver_job_name" {
  type        = string
  description = "Nombre del Glue Job bronze → silver."
}

variable "silver_to_gold_job_name" {
  type        = string
  description = "Nombre del Glue Job silver → gold."
}

variable "redshift_loader_job_name" {
  type        = string
  description = "Nombre del Glue Job que carga Redshift."
}
