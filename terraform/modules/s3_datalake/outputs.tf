output "raw_bucket_name" {
  value = aws_s3_bucket.buckets["raw"].id
}

output "raw_bucket_arn" {
  value = aws_s3_bucket.buckets["raw"].arn
}

output "silver_bucket_name" {
  value = aws_s3_bucket.buckets["silver"].id
}

output "silver_bucket_arn" {
  value = aws_s3_bucket.buckets["silver"].arn
}

output "gold_bucket_name" {
  value = aws_s3_bucket.buckets["gold"].id
}

output "gold_bucket_arn" {
  value = aws_s3_bucket.buckets["gold"].arn
}

output "scripts_bucket_name" {
  value = aws_s3_bucket.buckets["scripts"].id
}

output "scripts_bucket_arn" {
  value = aws_s3_bucket.buckets["scripts"].arn
}

output "airflow_bucket_name" {
  value = aws_s3_bucket.buckets["airflow"].id
}

output "airflow_bucket_arn" {
  value = aws_s3_bucket.buckets["airflow"].arn
}

output "athena_results_bucket_name" {
  value = aws_s3_bucket.buckets["athena_results"].id
}

output "athena_results_bucket_arn" {
  value = aws_s3_bucket.buckets["athena_results"].arn
}
