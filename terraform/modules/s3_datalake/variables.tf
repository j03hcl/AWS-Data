variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "account_id" {
  type        = string
  description = "AWS account ID usado como sufijo para asegurar nombres únicos de buckets."
}
