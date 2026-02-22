locals {
  namespace_name = "${var.project_name}-${var.environment}-ns"
  workgroup_name = "${var.project_name}-${var.environment}-wg"
  secret_name    = "${var.project_name}-${var.environment}-redshift-admin"
}

# ── Password seguro para el admin de Redshift ──────────────────────────────────
resource "random_password" "redshift_admin" {
  length           = 16
  special          = true
  override_special = "!#$%^&*()_+"
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
}

# ── Secrets Manager: almacena las credenciales (nunca en tfstate plano) ─────────
resource "aws_secretsmanager_secret" "redshift_admin" {
  name                    = local.secret_name
  description             = "Credenciales admin para Redshift Serverless (${var.project_name})."
  recovery_window_in_days = 0 # Permite borrado inmediato en demo
}

resource "aws_secretsmanager_secret_version" "redshift_admin" {
  secret_id = aws_secretsmanager_secret.redshift_admin.id

  secret_string = jsonencode({
    username = var.admin_username
    password = random_password.redshift_admin.result
    engine   = "redshift"
    dbname   = var.db_name
  })
}

# ── Redshift Serverless Namespace ─────────────────────────────────────────────
# El namespace es el contenedor lógico: bases de datos, usuarios, snapshots
resource "aws_redshiftserverless_namespace" "main" {
  namespace_name       = local.namespace_name
  admin_username       = var.admin_username
  admin_user_password  = random_password.redshift_admin.result
  db_name              = var.db_name
  iam_roles            = [var.redshift_role_arn]
  default_iam_role_arn = var.redshift_role_arn

  # Retención de snapshots mínima (7 días) para demo
  log_exports = ["userlog", "connectionlog", "useractivitylog"]
}

# ── Redshift Serverless Workgroup ──────────────────────────────────────────────
# El workgroup es el compute: endpoints, capacidad, red
resource "aws_redshiftserverless_workgroup" "main" {
  workgroup_name = local.workgroup_name
  namespace_name = aws_redshiftserverless_namespace.main.namespace_name
  base_capacity  = var.base_capacity # 8 RPU mínimo; solo cobra en queries activos

  subnet_ids         = var.subnet_ids
  security_group_ids = var.security_group_ids
  publicly_accessible = false # Solo acceso desde VPC

  config_parameter {
    parameter_key   = "enable_user_activity_logging"
    parameter_value = "true"
  }

  config_parameter {
    parameter_key   = "auto_mv"
    parameter_value = "true" # Materialized views automáticas
  }

  lifecycle {
    ignore_changes = [config_parameter]
  }

  depends_on = [aws_redshiftserverless_namespace.main]
}
