"""
Glue ETL Job: Redshift Loader
==============================
Lee tablas gold (Parquet) desde S3 y las carga a Redshift Serverless
usando el conector JDBC de Glue (DynamicFrame → from_jdbc_conf).

El schema "gold" se crea en Redshift si no existe.
Cada tabla se trunca y recarga en cada ejecución (full load).

Tablas cargadas:
  - gold.dim_customers
  - gold.dim_products
  - gold.fact_orders
  - gold.agg_daily_revenue

Argumentos del job:
  --GOLD_BUCKET         : Nombre del bucket S3 gold
  --REDSHIFT_CONNECTION : Nombre de la conexión Glue a Redshift
  --REDSHIFT_DATABASE   : Nombre de la BD en Redshift (default: cenco-demo)
  --REDSHIFT_SCHEMA     : Schema en Redshift (default: gold)
  --TempDir             : Directorio temporal para COPY de Redshift (en S3)
"""

import sys
import time
import boto3
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from awsglue.context import GlueContext
from awsglue.job import Job
from awsglue.dynamicframe import DynamicFrame
from pyspark.context import SparkContext

# ── Inicialización ────────────────────────────────────────────────────────────
args = getResolvedOptions(sys.argv, [
    "JOB_NAME",
    "GOLD_BUCKET",
    "REDSHIFT_CONNECTION",
    "REDSHIFT_DATABASE",
    "REDSHIFT_SCHEMA",
    "REDSHIFT_WORKGROUP",
    "TempDir",
])

sc          = SparkContext()
glueContext  = GlueContext(sc)
spark        = glueContext.spark_session
job          = Job(glueContext)
job.init(args["JOB_NAME"], args)

GOLD_BUCKET          = args["GOLD_BUCKET"]
REDSHIFT_CONNECTION  = args["REDSHIFT_CONNECTION"]
REDSHIFT_DATABASE    = args["REDSHIFT_DATABASE"]
REDSHIFT_SCHEMA      = args["REDSHIFT_SCHEMA"]
REDSHIFT_WORKGROUP   = args["REDSHIFT_WORKGROUP"]
TEMP_DIR             = args["TempDir"]

spark.conf.set("spark.sql.shuffle.partitions", "4")


# ── Crear schema via Data API ANTES de from_jdbc_conf ─────────────────────────
# El conector spark-redshift intenta DROP TABLE del staging ANTES de ejecutar
# preactions, lo que falla si el schema aún no existe.
def _ensure_schema_exists(workgroup: str, database: str, schema: str) -> None:
    client = boto3.client("redshift-data", region_name="us-east-1")
    resp = client.execute_statement(
        WorkgroupName=workgroup,
        Database=database,
        Sql=f"CREATE SCHEMA IF NOT EXISTS {schema}",
    )
    stmt_id = resp["Id"]
    for _ in range(30):
        desc = client.describe_statement(Id=stmt_id)
        if desc["Status"] in ("FINISHED", "FAILED", "ABORTED"):
            break
        time.sleep(1)
    if desc["Status"] != "FINISHED":
        raise RuntimeError(f"Schema creation failed: {desc.get('Error', 'unknown')}")
    print(f"[redshift_loader] Schema '{schema}' verificado/creado.")

_ensure_schema_exists(REDSHIFT_WORKGROUP, REDSHIFT_DATABASE, REDSHIFT_SCHEMA)

print(f"[redshift_loader] GOLD_BUCKET         = {GOLD_BUCKET}")
print(f"[redshift_loader] REDSHIFT_CONNECTION = {REDSHIFT_CONNECTION}")
print(f"[redshift_loader] REDSHIFT_DATABASE   = {REDSHIFT_DATABASE}")
print(f"[redshift_loader] REDSHIFT_SCHEMA     = {REDSHIFT_SCHEMA}")


# ── Tablas a cargar ───────────────────────────────────────────────────────────
# (nombre_s3, nombre_tabla_redshift, DDL para CREATE TABLE)
TABLES = [
    {
        "s3_path":       f"s3://{GOLD_BUCKET}/dim_customers/",
        "table":         f"{REDSHIFT_SCHEMA}.dim_customers",
        "preactions":    f"""
            CREATE SCHEMA IF NOT EXISTS {REDSHIFT_SCHEMA};
            DROP TABLE IF EXISTS {REDSHIFT_SCHEMA}.dim_customers;
            CREATE TABLE {REDSHIFT_SCHEMA}.dim_customers (
                customer_id          INTEGER      NOT NULL,
                first_name           VARCHAR(100),
                last_name            VARCHAR(100),
                full_name            VARCHAR(200),
                email                VARCHAR(200),
                phone                VARCHAR(50),
                country              CHAR(5),
                city                 VARCHAR(100),
                age                  INTEGER,
                gender               CHAR(1),
                created_at           TIMESTAMP,
                customer_since_year  INTEGER,
                age_group            VARCHAR(10),
                _gold_created_at     TIMESTAMP,
                PRIMARY KEY (customer_id)
            )
            DISTSTYLE KEY DISTKEY (customer_id)
            SORTKEY (country, customer_since_year);
        """,
    },
    {
        "s3_path":    f"s3://{GOLD_BUCKET}/dim_products/",
        "table":      f"{REDSHIFT_SCHEMA}.dim_products",
        "preactions": f"""
            DROP TABLE IF EXISTS {REDSHIFT_SCHEMA}.dim_products;
            CREATE TABLE {REDSHIFT_SCHEMA}.dim_products (
                product_id    INTEGER          NOT NULL,
                product_name  VARCHAR(200),
                category      VARCHAR(100),
                brand         VARCHAR(100),
                sku           VARCHAR(50),
                price         DECIMAL(10,2),
                cost          DECIMAL(10,2),
                stock_qty     INTEGER,
                created_at    TIMESTAMP,
                margin_pct    DECIMAL(6,2),
                price_tier    VARCHAR(20),
                _gold_created_at TIMESTAMP,
                PRIMARY KEY (product_id)
            )
            DISTSTYLE ALL
            SORTKEY (category, price_tier);
        """,
    },
    {
        "s3_path":    f"s3://{GOLD_BUCKET}/fact_orders/",
        "table":      f"{REDSHIFT_SCHEMA}.fact_orders",
        "preactions": f"""
            DROP TABLE IF EXISTS {REDSHIFT_SCHEMA}.fact_orders;
            CREATE TABLE {REDSHIFT_SCHEMA}.fact_orders (
                order_item_id    INTEGER       NOT NULL,
                order_id         INTEGER,
                product_id       INTEGER,
                customer_id      INTEGER,
                order_date       DATE,
                order_year       INTEGER,
                order_month      INTEGER,
                order_day        INTEGER,
                order_day_of_week INTEGER,
                order_status     VARCHAR(20),
                quantity         INTEGER,
                unit_price       DECIMAL(10,2),
                line_total       DECIMAL(12,2),
                country          CHAR(5),
                age_group        VARCHAR(10),
                category         VARCHAR(100),
                price_tier       VARCHAR(20),
                margin_pct       DECIMAL(6,2),
                _gold_created_at TIMESTAMP,
                PRIMARY KEY (order_item_id)
            )
            DISTSTYLE KEY DISTKEY (order_id)
            SORTKEY (order_date, order_status);
        """,
    },
    {
        "s3_path":    f"s3://{GOLD_BUCKET}/agg_daily_revenue/",
        "table":      f"{REDSHIFT_SCHEMA}.agg_daily_revenue",
        "preactions": f"""
            DROP TABLE IF EXISTS {REDSHIFT_SCHEMA}.agg_daily_revenue;
            CREATE TABLE {REDSHIFT_SCHEMA}.agg_daily_revenue (
                order_date          DATE,
                country             CHAR(5),
                category            VARCHAR(100),
                total_revenue       DECIMAL(14,2),
                num_order_items     INTEGER,
                num_distinct_orders INTEGER,
                unique_customers    INTEGER,
                avg_item_value      DECIMAL(10,2),
                total_units_sold    INTEGER,
                _gold_created_at    TIMESTAMP
            )
            DISTSTYLE KEY DISTKEY (order_date)
            SORTKEY (order_date, country, category);
        """,
    },
]


# ── Función de carga ──────────────────────────────────────────────────────────
def load_table(table_config: dict) -> int:
    s3_path    = table_config["s3_path"]
    table_name = table_config["table"]
    preactions = table_config["preactions"].strip()

    print(f"\n[redshift_loader] Cargando {table_name} desde {s3_path}")

    # Leer Parquet desde S3 gold
    df = spark.read.parquet(s3_path)
    count = df.count()
    print(f"  Filas a cargar: {count:,}")

    # Convertir a DynamicFrame para el conector Glue Redshift
    dyn_frame = DynamicFrame.fromDF(df, glueContext, f"load_{table_name}")

    # Escribir en Redshift usando COPY via S3 (más eficiente que INSERT)
    glueContext.write_dynamic_frame.from_jdbc_conf(
        frame                  = dyn_frame,
        catalog_connection     = REDSHIFT_CONNECTION,
        connection_options     = {
            "dbtable":   table_name,
            "database":  REDSHIFT_DATABASE,
            "preactions": preactions,
        },
        redshift_tmp_dir       = TEMP_DIR,
        transformation_ctx    = f"write_{table_name.replace('.', '_')}",
    )

    print(f"  ✓ {table_name} cargada: {count:,} filas")
    return count


# ── Ejecutar todas las cargas secuencialmente ─────────────────────────────────
total_rows = 0
for table_cfg in TABLES:
    rows = load_table(table_cfg)
    total_rows += rows

# ── Finalizar ─────────────────────────────────────────────────────────────────
print(f"\n[redshift_loader] ✓ Carga completada.")
print(f"  Total de filas cargadas: {total_rows:,}")
print(f"  Tablas en schema '{REDSHIFT_SCHEMA}':")
for t in TABLES:
    print(f"    - {t['table']}")

job.commit()
