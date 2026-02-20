output "instance_id" {
  value = aws_instance.airflow.id
}

output "elastic_ip" {
  value = aws_eip.airflow.public_ip
}

output "airflow_ui_url" {
  value = "http://${aws_eip.airflow.public_ip}:8080"
}

output "ssh_command" {
  value = "ssh -i ~/.ssh/id_rsa ec2-user@${aws_eip.airflow.public_ip}"
}

output "ami_id" {
  value = data.aws_ami.amazon_linux_2023.id
}
