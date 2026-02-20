variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "account_id" {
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

variable "scripts_bucket_arn" {
  type = string
}

variable "airflow_bucket_arn" {
  type = string
}

variable "athena_results_bucket_arn" {
  type = string
}
