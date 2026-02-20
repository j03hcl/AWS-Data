resource "aws_iam_role" "snowflake_integration" {
  name        = "snowflake-s3-gold-integration"
  description = "IAM Role para que Snowflake acceda al bucket S3 gold via External Stage."

  # Trust policy inicial (placeholder - se actualiza con datos de Snowflake)
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        AWS = "arn:aws:iam::${var.aws_account_id}:root" # Placeholder
      }
      Action = "sts:AssumeRole"
      Condition = {
        StringEquals = {
          "sts:ExternalId" = "placeholder_update_with_snowflake_external_id"
        }
      }
    }]
  })
}

resource "aws_iam_policy" "snowflake_s3_access" {
  name        = "snowflake-s3-gold-read"
  description = "Permite a Snowflake leer datos del bucket S3 gold."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:GetObjectVersion",
          "s3:ListBucket",
          "s3:GetBucketLocation",
        ]
        Resource = [
          var.gold_bucket_arn,
          "${var.gold_bucket_arn}/*",
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "snowflake_s3" {
  role       = aws_iam_role.snowflake_integration.name
  policy_arn = aws_iam_policy.snowflake_s3_access.arn
}

# =============================================================================
# RECURSOS SNOWFLAKE
# =============================================================================

# Base de datos Snowflake
resource "snowflake_database" "ecommerce" {
  name    = "CENCO_DEMO"
  comment = "Base de datos de demo para cencommerce data lake."
}

# Storage Integration: conexión entre Snowflake y S3
resource "snowflake_storage_integration" "s3_gold" {
  name    = "CENCO_DEMO_S3_GOLD_INTEGRATION"
  type    = "EXTERNAL_STAGE"
  enabled = true

  storage_provider          = "S3"
  storage_aws_role_arn      = aws_iam_role.snowflake_integration.arn
  storage_allowed_locations = ["s3://${var.gold_bucket_name}/"]
}

# External Stage apuntando al S3 gold en formato Parquet
resource "snowflake_stage" "gold_stage" {
  name                = "CENCO_DEMO_GOLD_STAGE"
  url                 = "s3://${var.gold_bucket_name}/"
  database            = snowflake_database.ecommerce.name
  schema              = "PUBLIC"
  storage_integration = snowflake_storage_integration.s3_gold.name
  file_format         = "TYPE = PARQUET SNAPPY_COMPRESSION = TRUE"
  comment             = "External Stage sobre el DataLake gold layer en S3."
}

# Virtual Warehouse (compute) - tamaño XS para demo
resource "snowflake_warehouse" "demo" {
  name           = "CENCO_DEMO_WH"
  warehouse_size = "X-SMALL"
  auto_suspend   = 60   # Suspender después de 60 segundos de inactividad
  auto_resume    = true
  comment        = "Warehouse para demo de cencommerce. XS = mínimo costo."
}

# =============================================================================
# POST-APPLY: Crear tablas externas en Snowflake UI
# =============================================================================
# 1. Ejecutar: DESC INTEGRATION CENCO_DEMO_S3_GOLD_INTEGRATION;
# 2. Copiar STORAGE_AWS_IAM_USER_ARN y STORAGE_AWS_EXTERNAL_ID
# 3. Actualizar trust policy de aws_iam_role.snowflake_integration con esos valores
#    (terraform apply nuevamente o desde consola IAM)
#
# 4. Crear tablas externas en Snowflake UI:
# USE DATABASE CENCO_DEMO; USE SCHEMA PUBLIC;
# CREATE OR REPLACE EXTERNAL TABLE FACT_ORDERS (
#   order_item_id NUMBER AS ($1:order_item_id::NUMBER),
#   order_id      NUMBER AS ($1:order_id::NUMBER),
#   customer_id   NUMBER AS ($1:customer_id::NUMBER),
#   order_date    DATE   AS ($1:order_date::DATE),
#   order_status  VARCHAR AS ($1:order_status::VARCHAR),
#   quantity      NUMBER AS ($1:quantity::NUMBER),
#   unit_price    FLOAT  AS ($1:unit_price::FLOAT),
#   line_total    FLOAT  AS ($1:line_total::FLOAT),
#   country       VARCHAR AS ($1:country::VARCHAR),
#   age_group     VARCHAR AS ($1:age_group::VARCHAR),
#   category      VARCHAR AS ($1:category::VARCHAR),
#   price_tier    VARCHAR AS ($1:price_tier::VARCHAR),
#   margin_pct    FLOAT  AS ($1:margin_pct::FLOAT)
# ) LOCATION=@CENCO_DEMO_GOLD_STAGE/fact_orders/ AUTO_REFRESH=FALSE
#   FILE_FORMAT=(TYPE=PARQUET);
#
# CREATE OR REPLACE EXTERNAL TABLE AGG_DAILY_REVENUE (
#   order_date          DATE    AS ($1:order_date::DATE),
#   country             VARCHAR AS ($1:country::VARCHAR),
#   category            VARCHAR AS ($1:category::VARCHAR),
#   total_revenue       FLOAT   AS ($1:total_revenue::FLOAT),
#   num_distinct_orders NUMBER  AS ($1:num_distinct_orders::NUMBER),
#   unique_customers    NUMBER  AS ($1:unique_customers::NUMBER),
#   avg_item_value      FLOAT   AS ($1:avg_item_value::FLOAT),
#   total_units_sold    NUMBER  AS ($1:total_units_sold::NUMBER)
# ) LOCATION=@CENCO_DEMO_GOLD_STAGE/agg_daily_revenue/ AUTO_REFRESH=FALSE
#   FILE_FORMAT=(TYPE=PARQUET);
# =============================================================================
