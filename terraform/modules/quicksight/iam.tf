# ── QuickSight Service Role ────────────────────────────────────────────────────
# Usado por QuickSight para: acceder a S3/Athena/Glue y crear ENIs para VPC connection
resource "aws_iam_role" "quicksight" {
  name = "${local.name_prefix}-quicksight-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "quicksight.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = { Component = "quicksight" }
}

resource "aws_iam_policy" "quicksight" {
  name        = "${local.name_prefix}-quicksight-policy"
  description = "Permisos para QuickSight: S3, Athena, Glue Catalog, Redshift, VPC."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3DataLakeRead"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:GetObjectVersion",
          "s3:ListBucket",
          "s3:GetBucketLocation",
        ]
        Resource = [
          var.raw_bucket_arn,            "${var.raw_bucket_arn}/*",
          var.silver_bucket_arn,         "${var.silver_bucket_arn}/*",
          var.gold_bucket_arn,           "${var.gold_bucket_arn}/*",
          var.athena_results_bucket_arn, "${var.athena_results_bucket_arn}/*",
        ]
      },
      {
        Sid    = "AthenaAccess"
        Effect = "Allow"
        Action = [
          "athena:StartQueryExecution",
          "athena:GetQueryExecution",
          "athena:GetQueryResults",
          "athena:StopQueryExecution",
          "athena:GetWorkGroup",
          "athena:ListWorkGroups",
          "athena:ListDatabases",
          "athena:ListTableMetadata",
        ]
        Resource = ["*"]
      },
      {
        Sid    = "GlueCatalogRead"
        Effect = "Allow"
        Action = [
          "glue:GetDatabase",
          "glue:GetDatabases",
          "glue:GetTable",
          "glue:GetTables",
          "glue:GetPartition",
          "glue:GetPartitions",
        ]
        Resource = ["*"]
      },
      {
        Sid    = "RedshiftServerlessAccess"
        Effect = "Allow"
        Action = [
          "redshift-serverless:GetCredentials",
          "redshift-serverless:GetWorkgroup",
          "redshift-serverless:GetNamespace",
          "redshift-data:ExecuteStatement",
          "redshift-data:GetStatementResult",
          "redshift-data:DescribeStatement",
        ]
        Resource = ["*"]
      },
      {
        Sid    = "SecretsManagerRedshift"
        Effect = "Allow"
        Action = ["secretsmanager:GetSecretValue"]
        Resource = [var.redshift_secret_arn]
      },
      {
        # Necesario para crear/gestionar ENIs de la VPC Connection
        Sid    = "VPCConnectionEC2"
        Effect = "Allow"
        Action = [
          "ec2:CreateNetworkInterface",
          "ec2:ModifyNetworkInterfaceAttribute",
          "ec2:DeleteNetworkInterface",
          "ec2:DescribeNetworkInterfaces",
          "ec2:DescribeSubnets",
          "ec2:DescribeSecurityGroups",
          "ec2:DescribeVpcs",
          "ec2:DescribeAvailabilityZones",
        ]
        Resource = ["*"]
      },
    ]
  })
}

resource "aws_iam_role_policy_attachment" "quicksight" {
  role       = aws_iam_role.quicksight.name
  policy_arn = aws_iam_policy.quicksight.arn
}

# Nota: aws-quicksight-service-role-v0 es gestionado por QuickSight vía consola
# (Security & Permissions). No se gestiona en Terraform para evitar conflictos.
