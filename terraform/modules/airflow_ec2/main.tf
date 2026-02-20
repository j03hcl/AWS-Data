locals {
  name_prefix = "${var.project_name}-${var.environment}"
}

# ── AMI: Amazon Linux 2023 (siempre la más reciente) ──────────────────────────
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# ── SSH Key Pair ──────────────────────────────────────────────────────────────
resource "aws_key_pair" "airflow" {
  key_name   = "${local.name_prefix}-airflow-key"
  public_key = var.ssh_public_key
}

# ── EC2 Instance (t2.micro - FREE TIER) ───────────────────────────────────────
resource "aws_instance" "airflow" {
  ami                    = data.aws_ami.amazon_linux_2023.id
  instance_type          = var.instance_type
  subnet_id              = var.public_subnet_id
  vpc_security_group_ids = [var.airflow_sg_id]
  iam_instance_profile   = var.airflow_instance_profile_name
  key_name               = aws_key_pair.airflow.key_name

  root_block_device {
    volume_size           = var.root_volume_size_gb
    volume_type           = "gp2"
    encrypted             = true
    delete_on_termination = true
  }

  # user_data: inicializa Docker + Airflow al lanzar la instancia
  user_data = templatefile("${path.module}/templates/user_data.sh.tpl", {
    airflow_bucket            = var.airflow_bucket_name
    aws_region                = var.aws_region
    airflow_version           = var.airflow_version
    project_name              = var.project_name
    raw_bucket_name           = var.raw_bucket_name
    raw_crawler_name          = var.raw_crawler_name
    silver_crawler_name       = var.silver_crawler_name
    gold_crawler_name         = var.gold_crawler_name
    bronze_to_silver_job_name = var.bronze_to_silver_job_name
    silver_to_gold_job_name   = var.silver_to_gold_job_name
    redshift_loader_job_name  = var.redshift_loader_job_name
  })

  # Espera a que los health checks pasen antes de continuar
  user_data_replace_on_change = false

  tags = {
    Name      = "${local.name_prefix}-airflow-ec2"
    Component = "airflow"
  }

  lifecycle {
    ignore_changes = [ami] # No recrear si hay nueva AMI
  }
}

# ── Subir docker-compose.yml a S3 (Terraform lo mantiene sincronizado) ────────
resource "aws_s3_object" "docker_compose" {
  bucket = var.airflow_bucket_name
  key    = "docker-compose.yml"
  source = "${path.root}/../airflow/docker-compose.yml"
  etag   = filemd5("${path.root}/../airflow/docker-compose.yml")
}

# ── Subir DAGs a S3 ───────────────────────────────────────────────────────────
resource "aws_s3_object" "dags" {
  for_each = fileset("${path.root}/../airflow/dags/", "*.py")

  bucket = var.airflow_bucket_name
  key    = "dags/${each.value}"
  source = "${path.root}/../airflow/dags/${each.value}"
  etag   = filemd5("${path.root}/../airflow/dags/${each.value}")
}

# ── Elastic IP (IP fija para acceder a Airflow) ────────────────────────────────
resource "aws_eip" "airflow" {
  instance = aws_instance.airflow.id
  domain   = "vpc"

  tags = { Name = "${local.name_prefix}-airflow-eip" }

  depends_on = [aws_instance.airflow]
}
