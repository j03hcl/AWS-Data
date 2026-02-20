output "raw_crawler_name" {
  value = aws_glue_crawler.raw.name
}

output "silver_crawler_name" {
  value = aws_glue_crawler.silver.name
}

output "gold_crawler_name" {
  value = aws_glue_crawler.gold.name
}

output "bronze_to_silver_job_name" {
  value = aws_glue_job.bronze_to_silver.name
}

output "silver_to_gold_job_name" {
  value = aws_glue_job.silver_to_gold.name
}

output "redshift_loader_job_name" {
  value = aws_glue_job.redshift_loader.name
}

output "redshift_connection_name" {
  value = aws_glue_connection.redshift.name
}
