"""
Glue ETL Job: Silver → Gold
============================
Lee datos limpios (Parquet) de la capa silver y construye el star schema
de la capa gold: dimensiones, tabla de hechos y tabla de agregados.

Tablas gold generadas:
  - dim_customers      : Dimensión de clientes con segmentación
  - dim_products       : Dimensión de productos con margen calculado
  - fact_orders        : Tabla de hechos a nivel de order_item (grain)
  - agg_daily_revenue  : Agregado: revenue diario por país y categoría

Argumentos del job:
  --SILVER_BUCKET  : Nombre del bucket S3 silver
  --GOLD_BUCKET    : Nombre del bucket S3 gold
  --SILVER_DATABASE: Nombre de la BD Glue silver
  --GOLD_DATABASE  : Nombre de la BD Glue gold
  --TempDir        : Directorio temporal de Glue
"""

import sys
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from awsglue.context import GlueContext
from awsglue.job import Job
from pyspark.context import SparkContext
from pyspark.sql import functions as F, Window
from pyspark.sql.types import IntegerType, DecimalType, DoubleType

# ── Inicialización ────────────────────────────────────────────────────────────
args = getResolvedOptions(sys.argv, [
    "JOB_NAME",
    "SILVER_BUCKET",
    "GOLD_BUCKET",
    "TempDir",
])

sc          = SparkContext()
glueContext  = GlueContext(sc)
spark        = glueContext.spark_session
job          = Job(glueContext)
job.init(args["JOB_NAME"], args)

SILVER_BUCKET = args["SILVER_BUCKET"]
GOLD_BUCKET   = args["GOLD_BUCKET"]

spark.conf.set("spark.sql.shuffle.partitions", "4")
spark.conf.set("spark.default.parallelism", "4")

print(f"[silver_to_gold] SILVER_BUCKET = {SILVER_BUCKET}")
print(f"[silver_to_gold] GOLD_BUCKET   = {GOLD_BUCKET}")


# ── Helper: leer Parquet desde silver ────────────────────────────────────────
def read_parquet(table: str):
    path = f"s3://{SILVER_BUCKET}/{table}/"
    print(f"[silver_to_gold] Leyendo {path}")
    df = spark.read.parquet(path)
    print(f"  Filas leídas: {df.count()}")
    return df


# ── Helper: escribir Parquet en gold ─────────────────────────────────────────
def write_gold(df, table: str, partition_cols: list[str] | None = None):
    path = f"s3://{GOLD_BUCKET}/{table}/"
    count = df.count()
    print(f"[silver_to_gold] Escribiendo {path} ({count} filas)")

    writer = df.write.mode("overwrite").format("parquet")
    if partition_cols:
        writer = writer.partitionBy(*partition_cols)
    writer.save(path)
    print(f"[silver_to_gold] {table} escrito correctamente.")
    return count


# ── Leer capas silver ─────────────────────────────────────────────────────────
customers  = read_parquet("customers")
products   = read_parquet("products")
orders     = read_parquet("orders")
order_items = read_parquet("order_items")


# ═══════════════════════════════════════════════════════════════════════════════
# DIM_CUSTOMERS
# ═══════════════════════════════════════════════════════════════════════════════
print("\n[silver_to_gold] ─── Construyendo dim_customers ───")

dim_customers = (
    customers
    .select(
        "customer_id",
        "first_name",
        "last_name",
        F.concat_ws(" ", "first_name", "last_name").alias("full_name"),
        "email",
        "phone",
        "country",
        "city",
        "age",
        "gender",
        "created_at",
    )
    # Año de registro del cliente
    .withColumn("customer_since_year", F.year("created_at"))
    # Segmentación por edad
    .withColumn(
        "age_group",
        F.when(F.col("age") < 25, "18-24")
         .when(F.col("age") < 35, "25-34")
         .when(F.col("age") < 50, "35-49")
         .otherwise("50+")
    )
    # Ranking de actividad (se enriquece más abajo via fact_orders)
    .withColumn("_gold_created_at", F.current_timestamp())
)

write_gold(dim_customers, "dim_customers")


# ═══════════════════════════════════════════════════════════════════════════════
# DIM_PRODUCTS
# ═══════════════════════════════════════════════════════════════════════════════
print("\n[silver_to_gold] ─── Construyendo dim_products ───")

dim_products = (
    products
    .select(
        "product_id",
        "product_name",
        "category",
        "brand",
        "sku",
        "price",
        "cost",
        "stock_qty",
        "created_at",
    )
    # Margen de ganancia en %
    .withColumn(
        "margin_pct",
        F.when(
            F.col("price") > 0,
            F.round(
                ((F.col("price").cast(DoubleType()) - F.col("cost").cast(DoubleType()))
                 / F.col("price").cast(DoubleType())) * 100,
                2
            )
        ).otherwise(F.lit(0.0))
    )
    # Tier de precio
    .withColumn(
        "price_tier",
        F.when(F.col("price") < 20,   "Economy")
         .when(F.col("price") < 100,  "Mid-range")
         .when(F.col("price") < 300,  "Premium")
         .otherwise("Luxury")
    )
    .withColumn("_gold_created_at", F.current_timestamp())
)

write_gold(dim_products, "dim_products")


# ═══════════════════════════════════════════════════════════════════════════════
# FACT_ORDERS
# Grain: una fila por order_item (no por orden)
# ═══════════════════════════════════════════════════════════════════════════════
print("\n[silver_to_gold] ─── Construyendo fact_orders ───")

# Join: order_items + orders + dim_customers + dim_products
fact_orders = (
    order_items
    .join(orders,       "order_id",   "inner")
    .join(dim_customers, "customer_id", "left")
    .join(dim_products,  "product_id",  "left")
    .select(
        # Claves
        order_items["order_item_id"],
        order_items["order_id"],
        order_items["product_id"],
        orders["customer_id"],

        # Dimensiones de fecha (para particionado eficiente)
        orders["order_date"],
        F.year("order_date").alias("order_year"),
        F.month("order_date").alias("order_month"),
        F.dayofmonth("order_date").alias("order_day"),
        F.dayofweek("order_date").alias("order_day_of_week"),

        # Estado de la orden
        orders["status"].alias("order_status"),

        # Métricas de la línea de pedido
        order_items["quantity"],
        order_items["unit_price"],
        order_items["line_total"],

        # Atributos desnormalizados de cliente (para queries directos)
        dim_customers["country"],
        dim_customers["age_group"],

        # Atributos desnormalizados de producto
        dim_products["category"],
        dim_products["price_tier"],
        dim_products["margin_pct"],

        # Metadatos
        F.current_timestamp().alias("_gold_created_at"),
    )
)

write_gold(fact_orders, "fact_orders", partition_cols=["order_year", "order_month"])


# ═══════════════════════════════════════════════════════════════════════════════
# AGG_DAILY_REVENUE
# Agregado pre-computado: revenue por día, país y categoría
# ═══════════════════════════════════════════════════════════════════════════════
print("\n[silver_to_gold] ─── Construyendo agg_daily_revenue ───")

agg_daily_revenue = (
    fact_orders
    .groupBy("order_date", "country", "category")
    .agg(
        F.sum("line_total").alias("total_revenue"),
        F.count("order_id").alias("num_order_items"),
        F.countDistinct("order_id").alias("num_distinct_orders"),
        F.countDistinct("customer_id").alias("unique_customers"),
        F.avg("line_total").alias("avg_item_value"),
        F.sum("quantity").alias("total_units_sold"),
    )
    .withColumn("total_revenue",  F.round("total_revenue",  2))
    .withColumn("avg_item_value", F.round("avg_item_value", 2))
    .withColumn("_gold_created_at", F.current_timestamp())
)

write_gold(agg_daily_revenue, "agg_daily_revenue", partition_cols=["order_date"])


# ── Finalizar ─────────────────────────────────────────────────────────────────
print("\n[silver_to_gold] ✓ Job completado exitosamente.")
print("  Tablas gold generadas:")
print("    - dim_customers")
print("    - dim_products")
print("    - fact_orders")
print("    - agg_daily_revenue")
job.commit()
