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

variable "raw_table_prefixes" {
  type        = list(string)
  description = "Lista de carpetas placeholder a crear en el bucket raw (estructura del DataLake)."
  default     = ["customers", "products", "orders", "order_items"]
}
