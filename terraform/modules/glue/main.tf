locals {
  scripts_base = "s3://${var.scripts_bucket_name}/glue_jobs"
}

# ── Upload de scripts Glue a S3 ───────────────────────────────────────────────
resource "aws_s3_object" "glue_scripts" {
  for_each = toset(["bronze_to_silver", "silver_to_gold", "redshift_loader"])

  bucket = var.scripts_bucket_name
  key    = "glue_jobs/${each.key}.py"
  source = "${path.root}/../glue_jobs/${each.key}.py"
  etag   = filemd5("${path.root}/../glue_jobs/${each.key}.py")
}

# ── Clasificador CSV (para crawlers de la capa raw) ────────────────────────────
resource "aws_glue_classifier" "csv" {
  name = "${var.project_name}-csv-with-header"

  csv_classifier {
    contains_header = "PRESENT"
    delimiter       = ","
    quote_symbol    = "\""
  }
}

# ── Glue Crawlers ─────────────────────────────────────────────────────────────
# Crawler Raw: detecta schema de los CSVs subidos
resource "aws_glue_crawler" "raw" {
  name          = "${var.project_name}-raw-crawler"
  role          = var.glue_role_arn
  database_name = var.raw_database_name
  description   = "Crawler para la capa raw: mapea CSVs de cencommerce al catálogo Glue."
  classifiers   = [aws_glue_classifier.csv.name]

  s3_target {
    path = "s3://${var.raw_bucket_name}/customers/"
  }

  s3_target {
    path = "s3://${var.raw_bucket_name}/products/"
  }

  s3_target {
    path = "s3://${var.raw_bucket_name}/orders/"
  }

  s3_target {
    path = "s3://${var.raw_bucket_name}/order_items/"
  }

  # Sin schedule: disparado por Airflow
  schedule = null

  configuration = jsonencode({
    Version = 1.0
    CrawlerOutput = {
      Partitions = { AddOrUpdateBehavior = "InheritFromTable" }
    }
    Grouping = {
      TableGroupingPolicy     = "CombineCompatibleSchemas"
      TableLevelConfiguration = 3
    }
  })

  schema_change_policy {
    update_behavior = "UPDATE_IN_DATABASE"
    delete_behavior = "LOG"
  }
}

# Crawler Silver: detecta schema de los Parquet procesados
resource "aws_glue_crawler" "silver" {
  name          = "${var.project_name}-silver-crawler"
  role          = var.glue_role_arn
  database_name = var.silver_database_name
  description   = "Crawler para la capa silver: mapea Parquet limpio al catálogo."

  s3_target {
    path = "s3://${var.silver_bucket_name}/customers/"
  }

  s3_target {
    path = "s3://${var.silver_bucket_name}/products/"
  }

  s3_target {
    path = "s3://${var.silver_bucket_name}/orders/"
  }

  s3_target {
    path = "s3://${var.silver_bucket_name}/order_items/"
  }

  schedule = null

  configuration = jsonencode({
    Version = 1.0
    CrawlerOutput = {
      Partitions = { AddOrUpdateBehavior = "InheritFromTable" }
    }
  })

  schema_change_policy {
    update_behavior = "UPDATE_IN_DATABASE"
    delete_behavior = "LOG"
  }
}

# Crawler Gold: detecta schema del star schema
resource "aws_glue_crawler" "gold" {
  name          = "${var.project_name}-gold-crawler"
  role          = var.glue_role_arn
  database_name = var.gold_database_name
  description   = "Crawler para la capa gold: mapea star schema al catálogo."

  s3_target {
    path = "s3://${var.gold_bucket_name}/dim_customers/"
  }

  s3_target {
    path = "s3://${var.gold_bucket_name}/dim_products/"
  }

  s3_target {
    path = "s3://${var.gold_bucket_name}/fact_orders/"
  }

  s3_target {
    path = "s3://${var.gold_bucket_name}/agg_daily_revenue/"
  }

  schedule = null

  configuration = jsonencode({
    Version = 1.0
    CrawlerOutput = {
      Partitions = { AddOrUpdateBehavior = "InheritFromTable" }
    }
  })

  schema_change_policy {
    update_behavior = "UPDATE_IN_DATABASE"
    delete_behavior = "LOG"
  }
}

# ── Glue ETL Jobs ─────────────────────────────────────────────────────────────
# Job 1: Bronze → Silver (limpieza y tipado)
resource "aws_glue_job" "bronze_to_silver" {
  name              = "${var.project_name}-bronze-to-silver"
  role_arn          = var.glue_role_arn
  description       = "ETL: lee CSVs raw, limpia y tipad, escribe Parquet en silver."
  glue_version      = "4.0"
  worker_type       = "G.1X" # 2 vCPU, 8GB RAM - mínimo disponible
  number_of_workers = 2      # 1 driver + 1 executor (mínimo = 2)
  max_retries       = 0      # Sin reintentos en demo (control de costos)
  timeout           = 30     # 30 minutos hard limit

  command {
    name            = "glueetl"
    script_location = "${local.scripts_base}/bronze_to_silver.py"
    python_version  = "3"
  }

  default_arguments = {
    "--job-language"                     = "python"
    "--job-bookmark-option"              = "job-bookmark-enable"
    "--enable-metrics"                   = "true"
    "--enable-continuous-cloudwatch-log" = "true"
    "--enable-spark-ui"                  = "false"
    "--TempDir"                          = "s3://${var.scripts_bucket_name}/temp/"
    "--RAW_BUCKET"                       = var.raw_bucket_name
    "--SILVER_BUCKET"                    = var.silver_bucket_name
    "--RAW_DATABASE"                     = var.raw_database_name
    "--SILVER_DATABASE"                  = var.silver_database_name
  }

  execution_property {
    max_concurrent_runs = 1
  }
}

# Job 2: Silver → Gold (star schema y agregados)
resource "aws_glue_job" "silver_to_gold" {
  name              = "${var.project_name}-silver-to-gold"
  role_arn          = var.glue_role_arn
  description       = "ETL: construye star schema (dim/fact) y agregados en la capa gold."
  glue_version      = "4.0"
  worker_type       = "G.1X"
  number_of_workers = 2
  max_retries       = 0
  timeout           = 30

  command {
    name            = "glueetl"
    script_location = "${local.scripts_base}/silver_to_gold.py"
    python_version  = "3"
  }

  default_arguments = {
    "--job-language"                     = "python"
    "--job-bookmark-option"              = "job-bookmark-enable"
    "--enable-metrics"                   = "true"
    "--enable-continuous-cloudwatch-log" = "true"
    "--TempDir"                          = "s3://${var.scripts_bucket_name}/temp/"
    "--SILVER_BUCKET"                    = var.silver_bucket_name
    "--GOLD_BUCKET"                      = var.gold_bucket_name
    "--SILVER_DATABASE"                  = var.silver_database_name
    "--GOLD_DATABASE"                    = var.gold_database_name
  }

  execution_property {
    max_concurrent_runs = 1
  }
}

# Job 3: Redshift Loader (gold → Redshift Serverless)
resource "aws_glue_job" "redshift_loader" {
  name              = "${var.project_name}-redshift-loader"
  role_arn          = var.glue_role_arn
  description       = "ETL: carga tablas gold desde S3 a Redshift Serverless via JDBC."
  glue_version      = "4.0"
  worker_type       = "G.1X"
  number_of_workers = 2
  max_retries       = 0
  timeout           = 30
  connections       = [aws_glue_connection.redshift.name]

  command {
    name            = "glueetl"
    script_location = "${local.scripts_base}/redshift_loader.py"
    python_version  = "3"
  }

  default_arguments = {
    "--job-language"                     = "python"
    "--job-bookmark-option"              = "job-bookmark-disable" # Siempre full load a Redshift
    "--enable-metrics"                   = "true"
    "--enable-continuous-cloudwatch-log" = "true"
    "--TempDir"                          = "s3://${var.scripts_bucket_name}/temp/"
    "--GOLD_BUCKET"                      = var.gold_bucket_name
    "--REDSHIFT_CONNECTION"              = aws_glue_connection.redshift.name
    "--REDSHIFT_DATABASE"                = "cenco-demo"
    "--REDSHIFT_SCHEMA"                  = "gold"
    "--REDSHIFT_WORKGROUP"               = var.redshift_workgroup_name
  }

  execution_property {
    max_concurrent_runs = 1
  }
}

# ── Glue Connection a Redshift Serverless ─────────────────────────────────────
resource "aws_glue_connection" "redshift" {
  name            = "${var.project_name}-redshift-connection"
  description     = "Conexión JDBC de Glue a Redshift Serverless."
  connection_type = "JDBC"

  connection_properties = {
    JDBC_CONNECTION_URL = "jdbc:redshift://${var.redshift_endpoint}/${var.redshift_db_name}"
    USERNAME            = var.redshift_admin_username
    PASSWORD            = var.redshift_admin_password
  }

  physical_connection_requirements {
    subnet_id              = var.private_subnet_id
    security_group_id_list = [var.redshift_sg_id]
    availability_zone      = null
  }
}
