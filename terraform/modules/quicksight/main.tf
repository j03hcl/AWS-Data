locals {
  name_prefix = "${var.project_name}-${var.environment}"
}

# =============================================================================
# MÓDULO QUICKSIGHT
# =============================================================================

# ── QuickSight Account Subscription ──────────────────────────────────────────
resource "aws_quicksight_account_subscription" "main" {
  account_name          = "${local.name_prefix}-qs"
  authentication_method = "IAM_AND_QUICKSIGHT"
  edition               = "ENTERPRISE"
  notification_email    = var.quicksight_email
}

# ── Security Group para la VPC Connection ────────────────────────────────────
# QuickSight crea ENIs en tu VPC usando este SG para alcanzar Redshift
resource "aws_security_group" "quicksight_vpc_conn" {
  name        = "${local.name_prefix}-quicksight-sg"
  description = "SG para QuickSight VPC Connection: egress a Redshift 5439."
  vpc_id      = var.vpc_id

  egress {
    description     = "QuickSight ENI to Redshift Serverless"
    from_port       = 5439
    to_port         = 5439
    protocol        = "tcp"
    security_groups = [var.redshift_sg_id]
  }

  tags = { Name = "${local.name_prefix}-quicksight-sg" }
}

# Ingress en el SG de Redshift: acepta conexiones desde el SG de QuickSight
resource "aws_security_group_rule" "redshift_from_quicksight" {
  type                     = "ingress"
  from_port                = 5439
  to_port                  = 5439
  protocol                 = "tcp"
  description              = "QuickSight VPC Connection to Redshift 5439"
  security_group_id        = var.redshift_sg_id
  source_security_group_id = aws_security_group.quicksight_vpc_conn.id
}

# ── QuickSight VPC Connection → Redshift Serverless ──────────────────────────
resource "aws_quicksight_vpc_connection" "redshift" {
  aws_account_id     = var.aws_account_id
  vpc_connection_id  = "${local.name_prefix}-redshift-vpc"
  name               = "${local.name_prefix} to Redshift"
  role_arn           = aws_iam_role.quicksight.arn
  security_group_ids = [aws_security_group.quicksight_vpc_conn.id]
  subnet_ids         = var.private_subnet_ids

  depends_on = [
    aws_quicksight_account_subscription.main,
    aws_security_group_rule.redshift_from_quicksight,
  ]
}

# ── Data Source: Redshift Serverless ──────────────────────────────────────────
resource "aws_quicksight_data_source" "redshift" {
  aws_account_id = var.aws_account_id
  data_source_id = "${local.name_prefix}-redshift"
  name           = "Redshift Serverless (${var.environment})"
  type           = "REDSHIFT"

  parameters {
    redshift {
      host     = var.redshift_host
      port     = var.redshift_port
      database = var.redshift_database
    }
  }

  credentials {
    secret_arn = var.redshift_secret_arn
  }

  vpc_connection_properties {
    vpc_connection_arn = aws_quicksight_vpc_connection.redshift.arn
  }

  depends_on = [aws_quicksight_vpc_connection.redshift]
}
