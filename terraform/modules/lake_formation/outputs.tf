output "raw_database_name" {
  value = aws_glue_catalog_database.raw.name
}

output "silver_database_name" {
  value = aws_glue_catalog_database.silver.name
}

output "gold_database_name" {
  value = aws_glue_catalog_database.gold.name
}
