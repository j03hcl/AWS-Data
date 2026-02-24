output "domain_id" {
  description = "ID del dominio DataZone."
  value       = aws_datazone_domain.main.id
}

output "domain_portal_url" {
  description = "URL del portal web de DataZone (descubrimiento y gobierno de datos)."
  value       = aws_datazone_domain.main.portal_url
}

output "domain_arn" {
  description = "ARN del dominio DataZone."
  value       = aws_datazone_domain.main.arn
}

output "project_id" {
  description = "ID del proyecto DataZone (e-commerce)."
  value       = aws_datazone_project.ecommerce.id
}

output "environment_id" {
  description = "ID del entorno DataZone conectado al data lake."
  value       = aws_datazone_environment.datalake.id
}

output "gold_data_source_id" {
  description = "ID del data source DataZone apuntando a la capa gold del Glue Catalog."
  value       = aws_datazone_data_source.gold.id
}

output "silver_data_source_id" {
  description = "ID del data source DataZone apuntando a la capa silver del Glue Catalog."
  value       = aws_datazone_data_source.silver.id
}
