"""
Glue ETL Job: Bronze → Silver
==============================
Lee datos crudos (CSV) de la capa raw en S3, aplica limpieza y tipado,
y escribe Parquet particionado en la capa silver.

Transformaciones por tabla:
- customers  : Casteo de tipos, email lowercase, deduplicación por customer_id
- products   : Casteo de precios, filtro de precios <= 0, deduplicación
- orders     : Casteo de fechas y montos, normalización de status, filtro de fechas inválidas
- order_items: Casteo de cantidades y precios, cálculo de line_total, filtro de qty <= 0

Argumentos del job (--KEY=value):
  --RAW_BUCKET       : Nombre del bucket S3 raw
  --SILVER_BUCKET    : Nombre del bucket S3 silver
  --RAW_DATABASE     : Nombre de la base de datos Glue raw
  --SILVER_DATABASE  : Nombre de la base de datos Glue silver
  --TempDir          : Directorio temporal de Glue (en S3)
"""

import sys
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from awsglue.context import GlueContext
from awsglue.job import Job
from pyspark.context import SparkContext
from pyspark.sql import functions as F
from pyspark.sql.types import (
    IntegerType, LongType, DoubleType, DecimalType,
    StringType, TimestampType, DateType
)

# ── Inicialización ────────────────────────────────────────────────────────────
args = getResolvedOptions(sys.argv, [
    "JOB_NAME",
    "RAW_BUCKET",
    "SILVER_BUCKET",
    "TempDir",
])

sc         = SparkContext()
glueContext = GlueContext(sc)
spark       = glueContext.spark_session
job         = Job(glueContext)
job.init(args["JOB_NAME"], args)

RAW_BUCKET    = args["RAW_BUCKET"]
SILVER_BUCKET = args["SILVER_BUCKET"]

# Configuración Spark para t2.micro-friendly (menos shuffle)
spark.conf.set("spark.sql.shuffle.partitions", "4")
spark.conf.set("spark.default.parallelism", "4")

print(f"[bronze_to_silver] RAW_BUCKET    = {RAW_BUCKET}")
print(f"[bronze_to_silver] SILVER_BUCKET = {SILVER_BUCKET}")


# ── Helper: leer CSV desde S3 ─────────────────────────────────────────────────
def read_csv(table: str):
    path = f"s3://{RAW_BUCKET}/{table}/"
    print(f"[bronze_to_silver] Leyendo {path}")
    return (
        spark.read
        .option("header", "true")
        .option("inferSchema", "false")   # Siempre string primero, luego casteamos
        .option("encoding", "UTF-8")
        .option("nullValue", "")
        .option("emptyValue", "")
        .csv(path)
    )


# ── Helper: escribir Parquet en silver ────────────────────────────────────────
def write_parquet(df, table: str, partition_by: str | None = None):
    path = f"s3://{SILVER_BUCKET}/{table}/"
    print(f"[bronze_to_silver] Escribiendo {path} ({df.count()} filas)")

    writer = df.write.mode("overwrite").format("parquet")
    if partition_by:
        writer = writer.partitionBy(partition_by)
    writer.save(path)
    print(f"[bronze_to_silver] {table} escrito correctamente.")


# ═══════════════════════════════════════════════════════════════════════════════
# CUSTOMERS
# ═══════════════════════════════════════════════════════════════════════════════
print("\n[bronze_to_silver] ─── Procesando customers ───")

customers_raw = read_csv("customers")
print(f"  Filas raw: {customers_raw.count()}")

customers_silver = (
    customers_raw
    .withColumn("customer_id",  F.col("customer_id").cast(IntegerType()))
    .withColumn("first_name",   F.trim(F.col("first_name")))
    .withColumn("last_name",    F.trim(F.col("last_name")))
    .withColumn("email",        F.lower(F.trim(F.col("email"))))
    .withColumn("phone",        F.trim(F.col("phone")))
    .withColumn("country",      F.upper(F.trim(F.col("country"))))
    .withColumn("city",         F.trim(F.col("city")))
    .withColumn("age",          F.col("age").cast(IntegerType()))
    .withColumn("gender",       F.upper(F.trim(F.col("gender"))))
    .withColumn("created_at",   F.to_timestamp("created_at", "yyyy-MM-dd HH:mm:ss"))
    # Filtros de calidad
    .filter(F.col("customer_id").isNotNull())
    .filter(F.col("email").isNotNull() & (F.col("email") != ""))
    .filter(F.col("age").between(1, 120))
    # Deduplicación: mantener la primera ocurrencia por customer_id
    .dropDuplicates(["customer_id"])
    # Metadatos de ingesta
    .withColumn("_ingested_at", F.current_timestamp())
)

print(f"  Filas silver: {customers_silver.count()}")
write_parquet(customers_silver, "customers", partition_by="country")


# ═══════════════════════════════════════════════════════════════════════════════
# PRODUCTS
# ═══════════════════════════════════════════════════════════════════════════════
print("\n[bronze_to_silver] ─── Procesando products ───")

products_raw = read_csv("products")
print(f"  Filas raw: {products_raw.count()}")

products_silver = (
    products_raw
    .withColumn("product_id",   F.col("product_id").cast(IntegerType()))
    .withColumn("product_name", F.trim(F.col("product_name")))
    .withColumn("category",     F.trim(F.col("category")))
    .withColumn("brand",        F.trim(F.col("brand")))
    .withColumn("sku",          F.upper(F.trim(F.col("sku"))))
    .withColumn("price",        F.col("price").cast(DecimalType(10, 2)))
    .withColumn("cost",         F.col("cost").cast(DecimalType(10, 2)))
    .withColumn("stock_qty",    F.col("stock_qty").cast(IntegerType()))
    .withColumn("created_at",   F.to_timestamp("created_at", "yyyy-MM-dd HH:mm:ss"))
    # Filtros de calidad
    .filter(F.col("product_id").isNotNull())
    .filter(F.col("price") > 0)
    .filter(F.col("cost") >= 0)
    .dropDuplicates(["product_id"])
    .withColumn("_ingested_at", F.current_timestamp())
)

print(f"  Filas silver: {products_silver.count()}")
write_parquet(products_silver, "products", partition_by="category")


# ═══════════════════════════════════════════════════════════════════════════════
# ORDERS
# ═══════════════════════════════════════════════════════════════════════════════
print("\n[bronze_to_silver] ─── Procesando orders ───")

orders_raw = read_csv("orders")
print(f"  Filas raw: {orders_raw.count()}")

orders_silver = (
    orders_raw
    .withColumn("order_id",      F.col("order_id").cast(IntegerType()))
    .withColumn("customer_id",   F.col("customer_id").cast(IntegerType()))
    .withColumn("order_date",    F.to_date("order_date", "yyyy-MM-dd"))
    .withColumn("status",        F.upper(F.trim(F.col("status"))))
    .withColumn("total_amount",  F.col("total_amount").cast(DecimalType(12, 2)))
    .withColumn("shipping_addr", F.trim(F.col("shipping_addr")))
    .withColumn("created_at",    F.to_timestamp("created_at", "yyyy-MM-dd HH:mm:ss"))
    # Filtros de calidad
    .filter(F.col("order_id").isNotNull())
    .filter(F.col("customer_id").isNotNull())
    .filter(F.col("order_date").isNotNull())
    .filter(F.col("order_date") >= F.lit("2020-01-01").cast(DateType()))
    .filter(F.col("order_date") <= F.current_date())
    .filter(F.col("status").isin(
        "PENDING", "PROCESSING", "SHIPPED", "DELIVERED", "CANCELLED", "REFUNDED"
    ))
    .dropDuplicates(["order_id"])
    .withColumn("_ingested_at", F.current_timestamp())
)

print(f"  Filas silver: {orders_silver.count()}")
write_parquet(orders_silver, "orders", partition_by="status")


# ═══════════════════════════════════════════════════════════════════════════════
# ORDER ITEMS
# ═══════════════════════════════════════════════════════════════════════════════
print("\n[bronze_to_silver] ─── Procesando order_items ───")

order_items_raw = read_csv("order_items")
print(f"  Filas raw: {order_items_raw.count()}")

order_items_silver = (
    order_items_raw
    .withColumn("order_item_id", F.col("order_item_id").cast(IntegerType()))
    .withColumn("order_id",      F.col("order_id").cast(IntegerType()))
    .withColumn("product_id",    F.col("product_id").cast(IntegerType()))
    .withColumn("quantity",      F.col("quantity").cast(IntegerType()))
    .withColumn("unit_price",    F.col("unit_price").cast(DecimalType(10, 2)))
    # Recalcular line_total desde la fuente
    .withColumn("line_total",    F.col("quantity").cast(DoubleType()) * F.col("unit_price").cast(DoubleType()))
    .withColumn("line_total",    F.round(F.col("line_total"), 2))
    # Filtros de calidad
    .filter(F.col("order_item_id").isNotNull())
    .filter(F.col("order_id").isNotNull())
    .filter(F.col("product_id").isNotNull())
    .filter(F.col("quantity") > 0)
    .filter(F.col("unit_price") > 0)
    .dropDuplicates(["order_item_id"])
    .withColumn("_ingested_at", F.current_timestamp())
)

print(f"  Filas silver: {order_items_silver.count()}")
write_parquet(order_items_silver, "order_items")  # Sin partición, tabla plana

# ── Finalizar ─────────────────────────────────────────────────────────────────
print("\n[bronze_to_silver] ✓ Job completado exitosamente.")
job.commit()
