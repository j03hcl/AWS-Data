resource "aws_lakeformation_data_lake_settings" "main" {
  admins = [
    var.caller_arn,           # Tu usuario/role IAM (Terraform)
    var.glue_role_arn,        # Glue también necesita admin para auto-registrar particiones
  ]

  # Habilitar control de acceso a tabla (column-level security)
  create_database_default_permissions {
    principal   = "IAM_ALLOWED_PRINCIPALS"
    permissions = []
  }

  create_table_default_permissions {
    principal   = "IAM_ALLOWED_PRINCIPALS"
    permissions = []
  }
}

# ── Bases de datos Glue (una por capa del DataLake) ────────────────────────────
resource "aws_glue_catalog_database" "raw" {
  name        = "cenco-demo_raw"
  description = "Capa raw (bronze): datos crudos de cencommerce en formato CSV."
}

resource "aws_glue_catalog_database" "silver" {
  name        = "cenco-demo_silver"
  description = "Capa silver: datos limpios y tipados en formato Parquet."
}

resource "aws_glue_catalog_database" "gold" {
  name        = "cenco-demo_gold"
  description = "Capa gold: star schema y agregados listos para análisis."
}

# ── Registrar ubicaciones S3 en Lake Formation ─────────────────────────────────
resource "aws_lakeformation_resource" "raw" {
  arn      = var.raw_bucket_arn
  role_arn = var.lf_registration_role_arn

  depends_on = [aws_lakeformation_data_lake_settings.main]
}

resource "aws_lakeformation_resource" "silver" {
  arn      = var.silver_bucket_arn
  role_arn = var.lf_registration_role_arn

  depends_on = [aws_lakeformation_data_lake_settings.main]
}

resource "aws_lakeformation_resource" "gold" {
  arn      = var.gold_bucket_arn
  role_arn = var.lf_registration_role_arn

  depends_on = [aws_lakeformation_data_lake_settings.main]
}

# ── Permisos Lake Formation para Glue Role ─────────────────────────────────────
# Glue necesita acceso completo a las 3 capas para crawlers y ETL jobs

resource "aws_lakeformation_permissions" "glue_raw_database" {
  principal   = var.glue_role_arn
  permissions = ["ALL"]

  database {
    name = aws_glue_catalog_database.raw.name
  }

  depends_on = [aws_lakeformation_data_lake_settings.main]
}

resource "aws_lakeformation_permissions" "glue_raw_tables" {
  principal                     = var.glue_role_arn
  permissions                   = ["ALL"]
  permissions_with_grant_option = []

  table {
    database_name = aws_glue_catalog_database.raw.name
    wildcard      = true
  }

  depends_on = [aws_lakeformation_data_lake_settings.main]
}

resource "aws_lakeformation_permissions" "glue_silver_database" {
  principal   = var.glue_role_arn
  permissions = ["ALL"]

  database {
    name = aws_glue_catalog_database.silver.name
  }

  depends_on = [aws_lakeformation_data_lake_settings.main]
}

resource "aws_lakeformation_permissions" "glue_silver_tables" {
  principal   = var.glue_role_arn
  permissions = ["ALL"]

  table {
    database_name = aws_glue_catalog_database.silver.name
    wildcard      = true
  }

  depends_on = [aws_lakeformation_data_lake_settings.main]
}

resource "aws_lakeformation_permissions" "glue_gold_database" {
  principal   = var.glue_role_arn
  permissions = ["ALL"]

  database {
    name = aws_glue_catalog_database.gold.name
  }

  depends_on = [aws_lakeformation_data_lake_settings.main]
}

resource "aws_lakeformation_permissions" "glue_gold_tables" {
  principal   = var.glue_role_arn
  permissions = ["ALL"]

  table {
    database_name = aws_glue_catalog_database.gold.name
    wildcard      = true
  }

  depends_on = [aws_lakeformation_data_lake_settings.main]
}

# ── Permisos Lake Formation para Redshift Role ─────────────────────────────────
# Redshift solo necesita SELECT en la capa gold

resource "aws_lakeformation_permissions" "redshift_gold_database" {
  principal   = var.redshift_role_arn
  permissions = ["DESCRIBE"]

  database {
    name = aws_glue_catalog_database.gold.name
  }

  depends_on = [aws_lakeformation_data_lake_settings.main]
}

resource "aws_lakeformation_permissions" "redshift_gold_tables" {
  principal   = var.redshift_role_arn
  permissions = ["SELECT", "DESCRIBE"]

  table {
    database_name = aws_glue_catalog_database.gold.name
    wildcard      = true
  }

  depends_on = [aws_lakeformation_data_lake_settings.main]
}

# ── Permisos Lake Formation para Airflow EC2 Role ─────────────────────────────
# Airflow solo necesita DESCRIBE para monitorear el catálogo

resource "aws_lakeformation_permissions" "airflow_raw_describe" {
  principal   = var.airflow_ec2_role_arn
  permissions = ["DESCRIBE"]

  database {
    name = aws_glue_catalog_database.raw.name
  }

  depends_on = [aws_lakeformation_data_lake_settings.main]
}

resource "aws_lakeformation_permissions" "airflow_silver_describe" {
  principal   = var.airflow_ec2_role_arn
  permissions = ["DESCRIBE"]

  database {
    name = aws_glue_catalog_database.silver.name
  }

  depends_on = [aws_lakeformation_data_lake_settings.main]
}

resource "aws_lakeformation_permissions" "airflow_gold_describe" {
  principal   = var.airflow_ec2_role_arn
  permissions = ["DESCRIBE"]

  database {
    name = aws_glue_catalog_database.gold.name
  }

  depends_on = [aws_lakeformation_data_lake_settings.main]
}
