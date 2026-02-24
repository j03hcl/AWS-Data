locals {
  name_prefix = "${var.project_name}-${var.environment}"
}

# ─── IAM: Domain Execution Role ───────────────────────────────────────────────
resource "aws_iam_role" "domain_execution" {
  name = "${local.name_prefix}-dz-domain-execution"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "datazone.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
      Condition = {
        StringEquals = { "aws:SourceAccount" = var.account_id }
      }
    }]
  })

  tags = { Component = "datazone" }
}

resource "aws_iam_role_policy_attachment" "domain_execution" {
  role       = aws_iam_role.domain_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonDataZoneDomainExecutionRolePolicy"
}

# ─── IAM: Manage Access Role (DefaultDataLake blueprint) ──────────────────────
# Gestiona permisos de Lake Formation en nombre de suscriptores del dominio
resource "aws_iam_role" "manage_access" {
  name = "${local.name_prefix}-dz-manage-access"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "datazone.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
      Condition = {
        StringEquals = { "aws:SourceAccount" = var.account_id }
      }
    }]
  })

  tags = { Component = "datazone" }
}

resource "aws_iam_role_policy_attachment" "manage_access_glue" {
  role       = aws_iam_role.manage_access.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonDataZoneGlueManageAccessRolePolicy"
}

# ─── IAM: Provisioning Role (DefaultDataLake blueprint) ───────────────────────
# Provisiona/desprovisiona entornos: Glue DBs, Athena workgroups, S3 locations
resource "aws_iam_role" "provisioning" {
  name = "${local.name_prefix}-dz-provisioning"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "datazone.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
      Condition = {
        StringEquals = { "aws:SourceAccount" = var.account_id }
      }
    }]
  })

  tags = { Component = "datazone" }
}

resource "aws_iam_role_policy" "provisioning" {
  name = "${local.name_prefix}-dz-provisioning-policy"
  role = aws_iam_role.provisioning.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "GlueCatalogManage"
        Effect = "Allow"
        Action = [
          "glue:CreateDatabase", "glue:DeleteDatabase", "glue:UpdateDatabase",
          "glue:GetDatabase", "glue:GetDatabases",
          "glue:GetTable", "glue:GetTables", "glue:SearchTables",
          "glue:CreateTable", "glue:UpdateTable", "glue:DeleteTable",
        ]
        Resource = ["*"]
      },
      {
        Sid    = "AthenaWorkgroups"
        Effect = "Allow"
        Action = [
          "athena:CreateWorkGroup", "athena:DeleteWorkGroup",
          "athena:GetWorkGroup", "athena:UpdateWorkGroup",
          "athena:ListWorkGroups",
        ]
        Resource = ["*"]
      },
      {
        Sid    = "S3DataLakeAccess"
        Effect = "Allow"
        Action = [
          "s3:GetBucketLocation", "s3:ListBucket",
          "s3:GetObject", "s3:PutObject", "s3:DeleteObject",
          "s3:GetBucketPolicy", "s3:PutBucketPolicy",
        ]
        Resource = [
          var.gold_bucket_arn,   "${var.gold_bucket_arn}/*",
          var.silver_bucket_arn, "${var.silver_bucket_arn}/*",
        ]
      },
      {
        Sid    = "LakeFormationAccess"
        Effect = "Allow"
        Action = [
          "lakeformation:GetDataLakeSettings", "lakeformation:PutDataLakeSettings",
          "lakeformation:GrantPermissions", "lakeformation:RevokePermissions",
          "lakeformation:ListPermissions",
          "lakeformation:RegisterResource", "lakeformation:ListResources",
        ]
        Resource = ["*"]
      },
      {
        Sid    = "IAMPassRole"
        Effect = "Allow"
        Action = ["iam:GetRole", "iam:PassRole"]
        Resource = ["arn:aws:iam::${var.account_id}:role/${local.name_prefix}-dz-*"]
      },
      {
        Sid    = "CloudFormationManage"
        Effect = "Allow"
        Action = [
          "cloudformation:CreateStack", "cloudformation:DeleteStack",
          "cloudformation:DescribeStacks", "cloudformation:UpdateStack",
          "cloudformation:DescribeStackEvents",
        ]
        Resource = "arn:aws:cloudformation:${var.aws_region}:${var.account_id}:stack/DataZone-*"
      },
      {
        Sid    = "CloudWatchLogs"
        Effect = "Allow"
        Action = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = ["arn:aws:logs:${var.aws_region}:${var.account_id}:log-group:/aws/datazone/*"]
      },
    ]
  })
}

# ─── DataZone Domain ──────────────────────────────────────────────────────────
resource "aws_datazone_domain" "main" {
  name                  = "${local.name_prefix}-domain"
  description           = "Dominio DataZone para ${var.project_name}: gobierno, catálogo y descubrimiento de datos."
  domain_execution_role = aws_iam_role.domain_execution.arn

  tags = { Name = "${local.name_prefix}-datazone-domain" }

  depends_on = [aws_iam_role_policy_attachment.domain_execution]
}

# ─── DefaultDataLake Blueprint ─────────────────────────────────────────────────
data "aws_datazone_environment_blueprint" "datalake" {
  domain_id = aws_datazone_domain.main.id
  name      = "DefaultDataLake"
  managed   = true
}

resource "aws_datazone_environment_blueprint_configuration" "datalake" {
  domain_id                = aws_datazone_domain.main.id
  environment_blueprint_id = data.aws_datazone_environment_blueprint.datalake.id
  enabled_regions          = [var.aws_region]
  manage_access_role_arn   = aws_iam_role.manage_access.arn
  provisioning_role_arn    = aws_iam_role.provisioning.arn
}

# ─── DataZone Project ─────────────────────────────────────────────────────────
resource "aws_datazone_project" "ecommerce" {
  domain_identifier   = aws_datazone_domain.main.id
  name                = "${var.project_name}-ecommerce"
  description         = "Proyecto e-commerce: pipeline raw → silver → gold (${var.gold_database_name})."
  skip_deletion_check = true
}

# ─── Environment Profile (DefaultDataLake) ────────────────────────────────────
resource "aws_datazone_environment_profile" "datalake" {
  domain_identifier                = aws_datazone_domain.main.id
  name                             = "${var.project_name}-datalake-profile"
  description                      = "Perfil data lake: S3 + Glue Catalog (${var.aws_region})."
  environment_blueprint_identifier = data.aws_datazone_environment_blueprint.datalake.id
  project_identifier               = aws_datazone_project.ecommerce.id
  aws_account_id                   = var.account_id
  aws_account_region               = var.aws_region

  depends_on = [aws_datazone_environment_blueprint_configuration.datalake]
}

# ─── Environment ──────────────────────────────────────────────────────────────
resource "aws_datazone_environment" "datalake" {
  domain_identifier   = aws_datazone_domain.main.id
  name                = "${var.project_name}-datalake-env"
  description         = "Entorno conectado al Glue Catalog y S3 data lake."
  project_identifier  = aws_datazone_project.ecommerce.id
  profile_identifier  = aws_datazone_environment_profile.datalake.id
}

# ─── Data Source: Gold Layer ──────────────────────────────────────────────────
# Importa y publica assets desde la DB gold del Glue Catalog:
# dim_customers, dim_products, fact_orders, agg_daily_revenue
resource "aws_datazone_data_source" "gold" {
  domain_identifier      = aws_datazone_domain.main.id
  project_identifier     = aws_datazone_project.ecommerce.id
  environment_identifier = aws_datazone_environment.datalake.id
  name           = "Gold Layer - Star Schema"
  type           = "GLUE"
  description    = "Capa gold: tablas analíticas listas para BI."

  enable_setting    = "ENABLED"
  publish_on_import = true

  configuration {
    glue_run_configuration {
      relational_filter_configurations {
        database_name = var.gold_database_name
        filter_expressions {
          expression = "*"
          type       = "INCLUDE"
        }
      }
    }
  }

  schedule {
    schedule = "cron(0 2 * * ? *)"
    timezone = "UTC"
  }

  depends_on = [aws_datazone_environment.datalake]
}

# ─── Data Source: Silver Layer ────────────────────────────────────────────────
resource "aws_datazone_data_source" "silver" {
  domain_identifier      = aws_datazone_domain.main.id
  project_identifier     = aws_datazone_project.ecommerce.id
  environment_identifier = aws_datazone_environment.datalake.id
  name           = "Silver Layer - Cleaned Data"
  type           = "GLUE"
  description    = "Capa silver: datos limpios en Parquet."

  enable_setting    = "ENABLED"
  publish_on_import = false

  configuration {
    glue_run_configuration {
      relational_filter_configurations {
        database_name = var.silver_database_name
        filter_expressions {
          expression = "*"
          type       = "INCLUDE"
        }
      }
    }
  }

  schedule {
    schedule = "cron(0 2 * * ? *)"
    timezone = "UTC"
  }

  depends_on = [aws_datazone_environment.datalake]
}
