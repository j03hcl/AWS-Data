output "vpc_id" {
  value = aws_vpc.main.id
}

output "public_subnet_id" {
  value = aws_subnet.public_a.id
}

output "private_subnet_ids" {
  value = [aws_subnet.private_a.id, aws_subnet.private_b.id]
}

output "airflow_sg_id" {
  value = aws_security_group.airflow_sg.id
}

output "redshift_sg_id" {
  value = aws_security_group.redshift_sg.id
}

output "vpc_cidr" {
  value = aws_vpc.main.cidr_block
}
