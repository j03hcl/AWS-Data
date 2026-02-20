locals {
  name_prefix = "${var.project_name}-${var.environment}"
}

# ── Glue Service Role ─────────────────────────────────────────────────────────
resource "aws_iam_role" "glue" {
  name = "${local.name_prefix}-glue-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "glue.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = { Component = "glue" }
}

resource "aws_iam_role_policy_attachment" "glue_service" {
  role       = aws_iam_role.glue.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}

resource "aws_iam_policy" "glue_custom" {
  name        = "${local.name_prefix}-glue-custom"
  description = "Permisos adicionales para Glue: S3 DataLake + Lake Formation."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3DataLakeAccess"
        Effect = "Allow"
        Action = [
          "s3:GetObject", "s3:PutObject", "s3:DeleteObject",
          "s3:GetObjectVersion", "s3:ListBucket", "s3:GetBucketLocation"
        ]
        Resource = [
          var.raw_bucket_arn, "${var.raw_bucket_arn}/*",
          var.silver_bucket_arn, "${var.silver_bucket_arn}/*",
          var.gold_bucket_arn, "${var.gold_bucket_arn}/*",
          var.scripts_bucket_arn, "${var.scripts_bucket_arn}/*",
        ]
      },
      {
        Sid    = "LakeFormationVendedCredentials"
        Effect = "Allow"
        Action = ["lakeformation:GetDataAccess"]
        Resource = ["*"]
      },
      {
        Sid    = "GlueCatalogAccess"
        Effect = "Allow"
        Action = [
          "glue:GetDatabase", "glue:GetDatabases",
          "glue:GetTable", "glue:GetTables",
          "glue:CreateTable", "glue:UpdateTable", "glue:DeleteTable",
          "glue:GetPartition", "glue:GetPartitions",
          "glue:CreatePartition", "glue:BatchCreatePartition",
        ]
        Resource = ["*"]
      },
      {
        Sid    = "CloudWatchLogs"
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup", "logs:CreateLogStream",
          "logs:PutLogEvents", "logs:AssociateKmsKey"
        ]
        Resource = ["arn:aws:logs:${var.aws_region}:${var.account_id}:log-group:/aws-glue/*"]
      },
      {
        Sid    = "SecretsManagerGlueConnection"
        Effect = "Allow"
        Action = ["secretsmanager:GetSecretValue"]
        Resource = ["arn:aws:secretsmanager:${var.aws_region}:${var.account_id}:secret:${local.name_prefix}-redshift-*"]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "glue_custom" {
  role       = aws_iam_role.glue.name
  policy_arn = aws_iam_policy.glue_custom.arn
}

# ── Redshift Serverless IAM Role ───────────────────────────────────────────────
resource "aws_iam_role" "redshift" {
  name = "${local.name_prefix}-redshift-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "redshift.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = { Component = "redshift" }
}

resource "aws_iam_policy" "redshift_custom" {
  name        = "${local.name_prefix}-redshift-custom"
  description = "Permisos para Redshift Serverless: S3 gold (COPY) + Lake Formation."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3GoldAccess"
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:ListBucket", "s3:GetBucketLocation"]
        Resource = [
          var.gold_bucket_arn,
          "${var.gold_bucket_arn}/*",
        ]
      },
      {
        Sid      = "LakeFormationAccess"
        Effect   = "Allow"
        Action   = ["lakeformation:GetDataAccess"]
        Resource = ["*"]
      },
      {
        Sid    = "GlueCatalogRead"
        Effect = "Allow"
        Action = ["glue:GetDatabase", "glue:GetTable", "glue:GetTables"]
        Resource = ["*"]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "redshift_custom" {
  role       = aws_iam_role.redshift.name
  policy_arn = aws_iam_policy.redshift_custom.arn
}

# ── Airflow EC2 Instance Role ──────────────────────────────────────────────────
resource "aws_iam_role" "airflow_ec2" {
  name = "${local.name_prefix}-airflow-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = { Component = "airflow" }
}

resource "aws_iam_instance_profile" "airflow" {
  name = "${local.name_prefix}-airflow-profile"
  role = aws_iam_role.airflow_ec2.name
}

resource "aws_iam_policy" "airflow_custom" {
  name        = "${local.name_prefix}-airflow-custom"
  description = "Permisos para Airflow EC2: Glue, S3, Redshift Serverless."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "GlueOrchestration"
        Effect = "Allow"
        Action = [
          "glue:StartJobRun", "glue:GetJobRun", "glue:GetJobRuns",
          "glue:BatchStopJobRun",
          "glue:StartCrawler", "glue:GetCrawler", "glue:GetCrawlerMetrics",
          "glue:StopCrawler",
          "glue:GetJob", "glue:GetJobs",
          "glue:ListJobs", "glue:ListCrawlers",
        ]
        Resource = ["*"]
      },
      {
        Sid    = "S3DagsAndScripts"
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:PutObject", "s3:ListBucket"]
        Resource = [
          var.airflow_bucket_arn,
          "${var.airflow_bucket_arn}/*",
          var.scripts_bucket_arn,
          "${var.scripts_bucket_arn}/*",
        ]
      },
      {
        Sid    = "S3DataLakeRead"
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:HeadObject", "s3:ListBucket", "s3:GetBucketLocation"]
        Resource = [
          var.raw_bucket_arn,    "${var.raw_bucket_arn}/*",
          var.silver_bucket_arn, "${var.silver_bucket_arn}/*",
          var.gold_bucket_arn,   "${var.gold_bucket_arn}/*",
        ]
      },
      {
        Sid    = "AthenaResults"
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:PutObject", "s3:ListBucket"]
        Resource = [
          var.athena_results_bucket_arn,
          "${var.athena_results_bucket_arn}/*",
        ]
      },
      {
        Sid    = "RedshiftServerlessQuery"
        Effect = "Allow"
        Action = [
          "redshift-serverless:GetWorkgroup",
          "redshift-serverless:GetNamespace",
          "redshift-data:ExecuteStatement",
          "redshift-data:DescribeStatement",
          "redshift-data:GetStatementResult",
          "redshift-data:ListStatements",
        ]
        Resource = ["*"]
      },
      {
        Sid    = "SecretsManagerRedshift"
        Effect = "Allow"
        Action = ["secretsmanager:GetSecretValue"]
        Resource = ["arn:aws:secretsmanager:${var.aws_region}:${var.account_id}:secret:${local.name_prefix}-redshift-*"]
      },
      {
        Sid    = "CloudWatchLogs"
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:GetLogEvents",
          "logs:FilterLogEvents",
          "logs:DescribeLogGroups",
          "logs:DescribeLogStreams",
        ]
        Resource = ["*"]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "airflow_custom" {
  role       = aws_iam_role.airflow_ec2.name
  policy_arn = aws_iam_policy.airflow_custom.arn
}

# SSM Session Manager (acceso alternativo sin SSH key)
resource "aws_iam_role_policy_attachment" "airflow_ssm" {
  role       = aws_iam_role.airflow_ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# ── Lake Formation Registration Role ──────────────────────────────────────────
# Usado al registrar las ubicaciones S3 en Lake Formation
resource "aws_iam_role" "lf_registration" {
  name = "${local.name_prefix}-lf-registration-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lakeformation.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = { Component = "lake-formation" }
}

resource "aws_iam_policy" "lf_registration" {
  name        = "${local.name_prefix}-lf-registration"
  description = "Permisos para que Lake Formation acceda a las ubicaciones S3 registradas."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "S3DataLakeLocations"
      Effect = "Allow"
      Action = [
        "s3:GetObject", "s3:PutObject", "s3:DeleteObject",
        "s3:ListBucket", "s3:GetBucketLocation",
      ]
      Resource = [
        var.raw_bucket_arn, "${var.raw_bucket_arn}/*",
        var.silver_bucket_arn, "${var.silver_bucket_arn}/*",
        var.gold_bucket_arn, "${var.gold_bucket_arn}/*",
      ]
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lf_registration" {
  role       = aws_iam_role.lf_registration.name
  policy_arn = aws_iam_policy.lf_registration.arn
}
