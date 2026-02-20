locals {
  name_prefix = "${var.project_name}-${var.environment}"
}

# ── VPC ───────────────────────────────────────────────────────────────────────
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = { Name = "${local.name_prefix}-vpc" }
}

# ── Subnets ───────────────────────────────────────────────────────────────────
# Subnet pública: EC2 Airflow (acceso a internet para Docker pulls)
resource "aws_subnet" "public_a" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, 1) # 10.0.1.0/24
  availability_zone       = "${var.aws_region}a"
  map_public_ip_on_launch = true

  tags = { Name = "${local.name_prefix}-public-a" }
}

# Subnets privadas: Redshift Serverless (requiere mínimo 2 AZs)
resource "aws_subnet" "private_a" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 10) # 10.0.10.0/24
  availability_zone = "${var.aws_region}a"

  tags = { Name = "${local.name_prefix}-private-a" }
}

resource "aws_subnet" "private_b" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 11) # 10.0.11.0/24
  availability_zone = "${var.aws_region}b"

  tags = { Name = "${local.name_prefix}-private-b" }
}

# ── Internet Gateway (para subnet pública) ─────────────────────────────────────
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name_prefix}-igw" }
}

# ── Route Tables ──────────────────────────────────────────────────────────────
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = { Name = "${local.name_prefix}-rtb-public" }
}

resource "aws_route_table_association" "public_a" {
  subnet_id      = aws_subnet.public_a.id
  route_table_id = aws_route_table.public.id
}

# Route table privado (sin salida a internet; tráfico S3 por VPC endpoint)
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name_prefix}-rtb-private" }
}

resource "aws_route_table_association" "private_a" {
  subnet_id      = aws_subnet.private_a.id
  route_table_id = aws_route_table.private.id
}

resource "aws_route_table_association" "private_b" {
  subnet_id      = aws_subnet.private_b.id
  route_table_id = aws_route_table.private.id
}

# ── VPC Endpoints ─────────────────────────────────────────────────────────────
# S3 Gateway Endpoint - GRATIS, evita tráfico por internet
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"

  route_table_ids = [
    aws_route_table.public.id,
    aws_route_table.private.id,
  ]

  tags = { Name = "${local.name_prefix}-vpce-s3" }
}

# Glue Interface Endpoint - permite que Glue opere desde la VPC
resource "aws_vpc_endpoint" "glue" {
  vpc_id              = aws_vpc.main.id
  service_name        = "com.amazonaws.${var.aws_region}.glue"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.private_a.id]
  security_group_ids  = [aws_security_group.glue_endpoint_sg.id]
  private_dns_enabled = true

  tags = { Name = "${local.name_prefix}-vpce-glue" }
}

# ── Security Groups ───────────────────────────────────────────────────────────
# SG para Airflow EC2: SSH + UI desde tu IP
resource "aws_security_group" "airflow_sg" {
  name        = "${local.name_prefix}-airflow-sg"
  description = "Security group para EC2 Airflow: permite SSH y acceso a UI."
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH desde tu IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.your_ip_cidr]
  }

  ingress {
    description = "Airflow Web UI desde tu IP"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = [var.your_ip_cidr]
  }

  egress {
    description = "Todo el trafico saliente"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${local.name_prefix}-airflow-sg" }
}

# SG para Redshift Serverless: puerto 5439 desde Airflow y tu IP
resource "aws_security_group" "redshift_sg" {
  name        = "${local.name_prefix}-redshift-sg"
  description = "Security group para Redshift Serverless: acceso desde Airflow EC2 y usuario."
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "Redshift desde Airflow EC2"
    from_port       = 5439
    to_port         = 5439
    protocol        = "tcp"
    security_groups = [aws_security_group.airflow_sg.id]
  }

  ingress {
    description = "Redshift desde tu IP (para Query Editor)"
    from_port   = 5439
    to_port     = 5439
    protocol    = "tcp"
    cidr_blocks = [var.your_ip_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${local.name_prefix}-redshift-sg" }
}

# Regla self-referencing: requerida por AWS Glue para conexiones JDBC en VPC
# (Glue valida que el SG permita todo el tráfico desde sí mismo antes de lanzar el job)
resource "aws_security_group_rule" "redshift_sg_self" {
  type                     = "ingress"
  from_port                = 0
  to_port                  = 0
  protocol                 = "-1"
  security_group_id        = aws_security_group.redshift_sg.id
  source_security_group_id = aws_security_group.redshift_sg.id
  description              = "Glue JDBC self-referencing rule (required for Glue VPC connections)"
}

# SG para el VPC Endpoint de Glue
resource "aws_security_group" "glue_endpoint_sg" {
  name        = "${local.name_prefix}-glue-endpoint-sg"
  description = "Security group para el VPC Endpoint de Glue."
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "HTTPS para Glue API"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${local.name_prefix}-glue-endpoint-sg" }
}
