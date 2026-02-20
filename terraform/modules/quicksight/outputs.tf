output "dashboard_url" {
  description = "URL del análisis interactivo de QuickSight (analysis = dashboard para demo)."
  value       = "https://${var.aws_region}.quicksight.aws.amazon.com/sn/analyses/${aws_quicksight_analysis.main.analysis_id}"
}

output "analysis_url" {
  description = "URL del análisis de QuickSight."
  value       = "https://${var.aws_region}.quicksight.aws.amazon.com/sn/analyses/${aws_quicksight_analysis.main.analysis_id}"
}

output "quicksight_console_url" {
  description = "URL de la consola de QuickSight."
  value       = "https://${var.aws_region}.quicksight.aws.amazon.com/"
}

output "vpc_connection_id" {
  description = "ID de la VPC Connection de QuickSight to Redshift."
  value       = aws_quicksight_vpc_connection.redshift.vpc_connection_id
}
