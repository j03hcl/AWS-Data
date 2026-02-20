output "glue_role_arn" {
  value = aws_iam_role.glue.arn
}

output "glue_role_name" {
  value = aws_iam_role.glue.name
}

output "redshift_role_arn" {
  value = aws_iam_role.redshift.arn
}

output "airflow_ec2_role_arn" {
  value = aws_iam_role.airflow_ec2.arn
}

output "airflow_instance_profile_name" {
  value = aws_iam_instance_profile.airflow.name
}

output "lf_registration_role_arn" {
  value = aws_iam_role.lf_registration.arn
}
