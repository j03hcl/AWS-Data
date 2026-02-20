# AWS CenCommerce Data

Stack completo de **Data Engineering y Analytics** desplegado con Terraform sobre AWS. Demuestra una arquitectura de producción que va desde la ingesta de datos crudos hasta un Data Warehouse consultable, pasando por tres capas de transformación orquestadas con Apache Airflow.

---

## Arquitectura del Pipeline

```
┌─────────────────────────────────────────────────────────────────────┐
│                        ORQUESTACIÓN                                  │
│              Apache Airflow en EC2 t2.micro (Docker)                │
│              Schedule: diario 2:00 AM UTC (8 tareas)                │
└───────────────────────────┬─────────────────────────────────────────┘
                            │
         ┌──────────────────▼──────────────────┐
         │  Task 1: check_raw_data_exists       │ S3KeySensor
         │  Task 2: crawl_raw_layer             │ Glue Crawler
         │  Task 3: bronze_to_silver_etl        │ Glue Job (G.1X x2)
         │  Task 4: crawl_silver_layer          │ Glue Crawler
         │  Task 5: silver_to_gold_etl          │ Glue Job (G.1X x2)
         │  Task 6: crawl_gold_layer            │ Glue Crawler
         │  Task 7: load_redshift               │ Glue Job (G.1X x2)
         │  Task 8: trigger_data_quality        │ TriggerDagRunOperator
         └──────────────────────────────────────┘

S3 DataLake
  ├── raw/bronze      ← CSV originales (customers, products, orders)
  │       │
  │   [Glue Crawler] → Glue Catalog (raw database)
  │       │
  ├── silver          ← Parquet limpio, tipado, sin duplicados
  │       │
  │   [Glue Crawler] → Glue Catalog (silver database)
  │       │
  └── gold            ← Star Schema en Parquet (Snappy)
          │                dim_customers, dim_products,
          │                fact_orders, agg_daily_revenue
          │
      [Glue Crawler] → Glue Catalog (gold database)
          │
    ┌─────┴──────────────────────────────────┐
    │                                         │
    ▼                                         ▼
Redshift Serverless                    Snowflake (opcional)
gold.dim_customers     (5,000)         External Stage sobre S3 gold
gold.dim_products      (500)           Lee Parquet directamente
gold.fact_orders       (25,000)        sin copiar datos
gold.agg_daily_revenue (17,755)

        +── Athena ──► Queries ad-hoc directas sobre S3 gold
        +── Lake Formation ──► Gobierno y permisos del catálogo
```

---

## Servicios AWS Utilizados

| Servicio | Rol en la arquitectura |
|---|---|
| S3 | DataLake multicapa (raw/silver/gold/airflow/scripts/athena) |
| AWS Glue | ETL Spark + Data Catalog + Crawlers |
| Lake Formation | Gobierno de permisos sobre el catálogo |
| Redshift Serverless | Data Warehouse analítico |
| SnowFlake | Data Warehouse analítico |
| EC2 t2.micro | Apache Airflow con Docker LocalExecutor |
| Secrets Manager | Credenciales Redshift (admin password) |
| Athena | Queries ad-hoc sobre gold layer |
| IAM | Roles granulares por servicio |

---

## Estructura del Proyecto

```
aws-data-stack/
├── terraform/
│   ├── main.tf                 # Módulo raíz — orquesta los 8 módulos
│   ├── variables.tf
│   ├── outputs.tf
│   ├── terraform.tfvars        # Tus valores (no commitear)
│   ├── terraform.tfvars.example
│   └── modules/
│       ├── networking/         # VPC, subnets, security groups, SG rules
│       ├── iam/                # Roles IAM (Glue, Redshift, Airflow EC2, Snowflake)
│       ├── s3_datalake/        # 6 buckets: raw, silver, gold, airflow, scripts, athena
│       ├── lake_formation/     # Gobierno del catálogo + permisos por capa
│       ├── glue/               # Crawlers x3, conexión JDBC, ETL jobs x3
│       ├── redshift/           # Namespace + Workgroup Serverless + Secrets Manager
│       ├── airflow_ec2/        # EC2 t2.micro + EIP + bootstrap Docker/Airflow
│       └── snowflake/          # External Stage sobre S3 gold (habilitación opcional)
│
├── airflow/
│   └── dags/
│       ├── ecommerce_pipeline.py   # Pipeline principal (8 tareas secuenciales)
│       └── data_quality.py         # Checks de calidad post-carga
│
├── glue_jobs/
│   ├── bronze_to_silver.py     # Limpieza, tipado, deduplicación → Parquet
│   ├── silver_to_gold.py       # Star schema: dims + facts + agregados
│   └── redshift_loader.py      # Carga Parquet gold → Redshift via COPY (S3)
│
├── data/
│   └── generate_data.py        # Generador de datos sintéticos (Faker)
│
└── scripts/
    ├── bootstrap.sh            # Validaciones pre-deploy (AWS CLI, Terraform, etc.)
    └── upload_seed_data.sh     # Sube CSVs generados al bucket raw de S3
```

---

## Prerrequisitos

- [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.7
- [AWS CLI v2](https://aws.amazon.com/cli/) configurado (`aws configure`)
- Python 3.10+ con `pip install faker`
- Par de llaves SSH para acceder a la EC2 de Airflow (`ssh-keygen -t rsa`)
- Cuenta AWS con permisos de administrador (o equivalente para crear IAM roles)

---

## Despliegue Paso a Paso

### 1. Clonar y configurar variables

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
```

Editar `terraform.tfvars` con tus valores:

```hcl
project_name   = "acl-aws-demo"    # Prefijo para todos los recursos
aws_region     = "us-east-1"
your_ip_cidr   = "X.X.X.X/32"     # curl ifconfig.me
ssh_public_key = "ssh-rsa AAA..."  # cat ~/.ssh/id_rsa.pub
```

### 2. Validar el entorno

```bash
bash scripts/bootstrap.sh
```

Verifica AWS CLI, credenciales, Terraform y Python antes del deploy.

### 3. Desplegar la infraestructura

```bash
cd terraform
terraform init
terraform plan -out=demo.tfplan
terraform apply demo.tfplan
```

**Tiempo estimado:** 8-12 minutos. El orden de creación está gestionado por `depends_on`:
`networking → iam → s3 → lake_formation → glue → redshift → airflow_ec2`

> **Lake Formation:** El módulo `lake_formation` usa `aws_lakeformation_data_lake_settings`
> que elimina el fallback IAM. El ARN del caller de Terraform debe estar incluido en los admins
> antes del primer apply; esto está configurado automáticamente en el módulo `iam`.

### 4. Generar y subir datos de ejemplo

```bash
# Generar 5,000 customers, 500 products, 20,000 orders
cd data
pip install faker
python3 generate_data.py

# Subir CSVs al bucket raw en S3
cd ..
bash scripts/upload_seed_data.sh
```

### 5. Subir scripts de Glue y DAGs de Airflow

```bash
# Glue ETL jobs
aws s3 sync glue_jobs/ \
  s3://$(terraform -chdir=terraform output -raw scripts_bucket_name)/glue_jobs/

# Airflow: docker-compose y DAGs
aws s3 cp airflow/docker-compose.yml \
  s3://$(terraform -chdir=terraform output -raw airflow_bucket_name)/

aws s3 sync airflow/dags/ \
  s3://$(terraform -chdir=terraform output -raw airflow_bucket_name)/dags/
```

### 6. Acceder a la UI de Airflow

Esperar ~5 minutos para que el EC2 termine su inicialización (Docker + Airflow):

```bash
# Ver la URL con la Elastic IP
terraform -chdir=terraform output airflow_ui_url
```

```
http://<elastic_ip>:8080
Usuario: admin
Password: admin
```

### 7. Ejecutar el pipeline

En la UI de Airflow:
1. Habilitar el DAG `cenco-demo_pipeline`
2. Trigger manual → monitorear las 8 tareas
3. Tiempo estimado de completación: **25-35 minutos**

El pipeline ejecuta secuencialmente:

| # | Tarea | Servicio | Tiempo aprox. |
|---|---|---|---|
| 1 | `check_raw_data_exists` | S3KeySensor | ~5s |
| 2 | `crawl_raw_layer` | Glue Crawler | ~3 min |
| 3 | `bronze_to_silver_etl` | Glue Job G.1X x2 | ~8 min |
| 4 | `crawl_silver_layer` | Glue Crawler | ~3 min |
| 5 | `silver_to_gold_etl` | Glue Job G.1X x2 | ~8 min |
| 6 | `crawl_gold_layer` | Glue Crawler | ~3 min |
| 7 | `load_redshift` | Glue Job G.1X x2 | ~10 min |
| 8 | `trigger_data_quality` | TriggerDagRunOperator | ~5s |

---

## Datos de Ejemplo

El generador produce datos realistas de cencommerce:

| Entidad | Cantidad | Detalles |
|---|---|---|
| Customers | 5,000 | 8 países: US, CA, GB, AU, DE, FR, MX, BR |
| Products | 500 | 8 categorías, precios con margen real |
| Orders | 20,000 | Período 2022-2024 |
| Order Items | ~25,000 | ~1.25 items por orden |
| **Total** | **~50,500 filas** | **~8MB en CSV** |

---

## Schema del Data Warehouse (Redshift Serverless)

### `gold.dim_customers` — 5,000 filas

| Columna | Tipo | Descripción |
|---|---|---|
| customer_id | INTEGER PK | Identificador único |
| first_name, last_name | VARCHAR(100) | Nombre y apellido |
| full_name | VARCHAR(200) | Nombre completo |
| email | VARCHAR(200) | Email en minúsculas |
| country, city | VARCHAR | Ubicación geográfica |
| age, gender | INT/CHAR | Demografía |
| age_group | VARCHAR | Segmento: 18-24, 25-34, 35-49, 50+ |
| customer_since_year | INTEGER | Año de primera compra |
| DISTKEY | customer_id | Distribución por join con facts |

### `gold.dim_products` — 500 filas

| Columna | Tipo | Descripción |
|---|---|---|
| product_id | INTEGER PK | Identificador único |
| product_name, brand | VARCHAR | Nombre y marca |
| category | VARCHAR | Categoría de producto |
| sku | VARCHAR | Código de referencia |
| price, cost | DECIMAL(10,2) | Precio venta y costo |
| margin_pct | DECIMAL(6,2) | % de margen calculado |
| price_tier | VARCHAR | Budget / Mid-range / Premium / Luxury |
| DISTSTYLE | ALL | Tabla pequeña replicada en todos los nodos |

### `gold.fact_orders` — 25,000 filas

| Columna | Tipo | Descripción |
|---|---|---|
| order_item_id | INTEGER PK | Grain de la tabla (item por orden) |
| order_id, customer_id, product_id | INTEGER | Foreign keys |
| order_date | DATE | Fecha de la orden |
| order_year, order_month, order_day | INTEGER | Componentes de fecha |
| order_day_of_week | INTEGER | Día de la semana (0=Lunes) |
| order_status | VARCHAR | shipped, delivered, pending, cancelled |
| quantity, unit_price, line_total | DECIMAL | Métricas de ventas |
| country, age_group, category, price_tier, margin_pct | - | Desnormalizadas para BI |
| DISTKEY | order_id | Co-locate con agregados por orden |
| SORTKEY | order_date, order_status | Optimizado para filtros temporales |

### `gold.agg_daily_revenue` — 17,755 filas

Tabla pre-agregada: revenue diario por país y categoría.

| Columna | Tipo | Descripción |
|---|---|---|
| order_date | DATE | Fecha de agregación |
| country | CHAR(5) | País |
| category | VARCHAR | Categoría de producto |
| total_revenue | DECIMAL(14,2) | Revenue del día |
| num_order_items | INTEGER | Líneas de orden |
| num_distinct_orders | INTEGER | Órdenes únicas |
| unique_customers | INTEGER | Clientes únicos |
| avg_item_value | DECIMAL(10,2) | Ticket promedio por ítem |
| total_units_sold | INTEGER | Unidades vendidas |
| DISTKEY | order_date | Co-locate para series de tiempo |

---

## Verificación de Datos en Redshift

Usando el **Redshift Query Editor v2** (o AWS CLI con Data API):

```bash
# Contar filas en cada tabla gold
aws redshift-data execute-statement \
  --workgroup-name <workgroup_name> \
  --database cenco-demo \
  --sql "SELECT 'dim_customers' AS tabla, COUNT(*) FROM gold.dim_customers
         UNION ALL SELECT 'dim_products', COUNT(*) FROM gold.dim_products
         UNION ALL SELECT 'fact_orders', COUNT(*) FROM gold.fact_orders
         UNION ALL SELECT 'agg_daily_revenue', COUNT(*) FROM gold.agg_daily_revenue"
```

Resultado esperado tras un run completo:

| tabla | count |
|---|---|
| dim_customers | 5,000 |
| dim_products | 500 |
| fact_orders | 25,000 |
| agg_daily_revenue | 17,755 |

---

## Queries de Demo

### Redshift — Revenue por producto

```sql
-- Top 10 productos por revenue total
SELECT
    p.product_name,
    p.category,
    p.brand,
    p.price_tier,
    COUNT(DISTINCT f.order_id)   AS num_orders,
    SUM(f.quantity)              AS units_sold,
    SUM(f.line_total)            AS total_revenue,
    AVG(p.margin_pct)            AS avg_margin_pct
FROM gold.fact_orders f
JOIN gold.dim_products p ON f.product_id = p.product_id
WHERE f.order_status != 'cancelled'
GROUP BY p.product_name, p.category, p.brand, p.price_tier
ORDER BY total_revenue DESC
LIMIT 10;
```

```sql
-- Revenue mensual por categoría (últimos 12 meses)
SELECT
    DATE_TRUNC('month', order_date) AS mes,
    category,
    SUM(line_total)                  AS revenue,
    COUNT(DISTINCT order_id)         AS ordenes
FROM gold.fact_orders
WHERE order_status = 'delivered'
  AND order_date >= DATEADD(month, -12, CURRENT_DATE)
GROUP BY mes, category
ORDER BY mes DESC, revenue DESC;
```

```sql
-- Clientes de alto valor por segmento de edad
SELECT
    c.age_group,
    c.country,
    COUNT(DISTINCT c.customer_id) AS clientes,
    SUM(f.line_total)             AS gasto_total,
    AVG(f.line_total)             AS ticket_promedio
FROM gold.fact_orders f
JOIN gold.dim_customers c ON f.customer_id = c.customer_id
WHERE f.order_status != 'cancelled'
GROUP BY c.age_group, c.country
ORDER BY gasto_total DESC;
```

### Snowflake — Revenue por categoría (External Tables)

```sql
-- Revenue por categoría y price_tier (consulta directa sobre Parquet en S3)
SELECT
    category,
    price_tier,
    COUNT(*)              AS num_items,
    COUNT(DISTINCT order_id) AS num_orders,
    SUM(line_total)       AS total_revenue,
    AVG(line_total)       AS avg_line_value
FROM CENCO_DEMO.PUBLIC.FACT_ORDERS
WHERE order_status != 'cancelled'
GROUP BY category, price_tier
ORDER BY total_revenue DESC;
```

```sql
-- Tendencia diaria de revenue (últimos 30 días)
SELECT
    order_date,
    SUM(total_revenue)       AS revenue,
    SUM(num_distinct_orders) AS ordenes,
    SUM(unique_customers)    AS clientes
FROM CENCO_DEMO.PUBLIC.AGG_DAILY_REVENUE
WHERE order_date >= DATEADD('day', -30, CURRENT_DATE)
GROUP BY order_date
ORDER BY order_date DESC;
```

### Athena — Queries ad-hoc sobre gold layer

```sql
-- Consulta sobre la capa gold directamente desde S3 (sin cargar a ningún DW)
SELECT
    country,
    SUM(line_total)          AS revenue,
    COUNT(DISTINCT order_id) AS ordenes
FROM "cenco-demo_gold"."fact_orders"
WHERE order_status = 'delivered'
GROUP BY country
ORDER BY revenue DESC;
```

---

## Snowflake: Activación y Configuración

El módulo `terraform/modules/snowflake/` está deshabilitado por defecto (`count = 0`).

### Prerrequisito

Crear cuenta Snowflake (trial gratuito 30 días): https://signup.snowflake.com/

### Pasos de activación

**1. Habilitar en Terraform:**

```hcl
# terraform/terraform.tfvars
enable_snowflake       = true
snowflake_account      = "abc12345.us-east-1"   # URL de Snowflake
snowflake_username     = "usuario"
snowflake_password     = "password"
```

**2. Agregar el provider Snowflake en `terraform/versions.tf`:**

```hcl
snowflake = {
  source  = "Snowflake-Labs/snowflake"
  version = "~> 0.87"
}
```

**3. Aplicar:**

```bash
terraform apply
```

**4. Actualizar trust policy del IAM Role (post-apply manual):**

En Snowflake Worksheets (modo SQL):

```sql
DESC INTEGRATION CENCO_DEMO_S3_GOLD_INTEGRATION;
```

Copiar los valores de:
- `STORAGE_AWS_IAM_USER_ARN` → ej: `arn:aws:iam::837042614963:user/c59i1000-s`
- `STORAGE_AWS_EXTERNAL_ID` → ej: `PTC03580_SFCRole=2_YFbys...`

Actualizar el trust policy del role `snowflake-s3-gold-integration` en IAM con esos valores.

**5. Crear las External Tables en Snowflake:**

```sql
USE DATABASE CENCO_DEMO;
USE SCHEMA PUBLIC;

-- Tabla de hechos (lee Parquet desde S3 gold sin copiar datos)
CREATE OR REPLACE EXTERNAL TABLE FACT_ORDERS (
  order_item_id  NUMBER  AS ($1:order_item_id::NUMBER),
  order_id       NUMBER  AS ($1:order_id::NUMBER),
  customer_id    NUMBER  AS ($1:customer_id::NUMBER),
  order_date     DATE    AS ($1:order_date::DATE),
  order_status   VARCHAR AS ($1:order_status::VARCHAR),
  quantity       NUMBER  AS ($1:quantity::NUMBER),
  unit_price     FLOAT   AS ($1:unit_price::FLOAT),
  line_total     FLOAT   AS ($1:line_total::FLOAT),
  country        VARCHAR AS ($1:country::VARCHAR),
  age_group      VARCHAR AS ($1:age_group::VARCHAR),
  category       VARCHAR AS ($1:category::VARCHAR),
  price_tier     VARCHAR AS ($1:price_tier::VARCHAR),
  margin_pct     FLOAT   AS ($1:margin_pct::FLOAT)
) LOCATION=@CENCO_DEMO_GOLD_STAGE/fact_orders/
  AUTO_REFRESH=FALSE
  FILE_FORMAT=(TYPE=PARQUET);

-- Tabla pre-agregada
CREATE OR REPLACE EXTERNAL TABLE AGG_DAILY_REVENUE (
  order_date          DATE    AS ($1:order_date::DATE),
  country             VARCHAR AS ($1:country::VARCHAR),
  category            VARCHAR AS ($1:category::VARCHAR),
  total_revenue       FLOAT   AS ($1:total_revenue::FLOAT),
  num_distinct_orders NUMBER  AS ($1:num_distinct_orders::NUMBER),
  unique_customers    NUMBER  AS ($1:unique_customers::NUMBER),
  avg_item_value      FLOAT   AS ($1:avg_item_value::FLOAT),
  total_units_sold    NUMBER  AS ($1:total_units_sold::NUMBER)
) LOCATION=@CENCO_DEMO_GOLD_STAGE/agg_daily_revenue/
  AUTO_REFRESH=FALSE
  FILE_FORMAT=(TYPE=PARQUET);
```

---

## Re-deploy (terraform destroy + apply)

El stack está diseñado para re-crearse limpiamente:

```bash
cd terraform
terraform destroy     # ~5 min
terraform apply       # ~10 min
```

**Pasos manuales después de un apply desde cero:**

1. Re-subir datos al bucket raw:
   ```bash
   bash scripts/upload_seed_data.sh
   ```

2. Re-subir scripts de Glue y DAGs de Airflow:
   ```bash
   aws s3 sync glue_jobs/ s3://<scripts_bucket>/glue_jobs/
   aws s3 sync airflow/dags/ s3://<airflow_bucket>/dags/
   ```

3. Configurar variables en Airflow UI (`Admin → Variables`) o via CLI.

4. Si Snowflake está activo: repetir el paso de actualización del trust policy con los nuevos valores de `DESC INTEGRATION`.

---

### Lake Formation — Orden de dependencias

```
s3 → iam → lake_formation → glue
```

El recurso `aws_lakeformation_data_lake_settings` elimina el fallback IAM del catálogo.
Una vez activo, todos los permisos son explícitos: solo las entidades registradas en
Lake Formation pueden leer o escribir en el catálogo.

---

## Diagrama de Permisos (IAM + Lake Formation)

```
Lake Formation Admin
        │
        ├── Glue Role ───────── ALL en raw/silver/gold databases
        │                       ALL en los 3 crawlers
        ├── Redshift Role ────── SELECT en gold database
        │                       redshift-serverless:GetCredentials
        ├── Airflow EC2 Role ─── glue:StartJobRun, glue:GetJobRun
        │                       glue:StartCrawler, glue:GetCrawler
        │                       s3:GetObject en raw bucket
        ├── Snowflake Role ───── s3:GetObject, s3:ListBucket en gold bucket
        └── Tu usuario IAM ───── Admin (gestión via Terraform)
```

---

## AWS QuickSight: BI Dashboard

QuickSight despliega un dashboard interactivo sobre los datos del DataLake y Redshift Serverless, sin necesidad de infraestructura adicional.

### Activación

**1. Configurar en `terraform/terraform.tfvars`:**

```hcl
enable_quicksight     = true
quicksight_email      = "tu@acl.com"     # Recibe notificaciones de suscripción
quicksight_admin_user = "tu-iam-username"  # Nombre del usuario IAM en QuickSight
```

**2. Aplicar:**

```bash
terraform apply
```

**3. Ver el dashboard:**

```bash
terraform -chdir=terraform output quicksight_dashboard_url
```

### Arquitectura del Dashboard

```
QuickSight
├── Data Sources
│   ├── Athena      → S3 gold layer (via Glue Catalog)
│   ├── Redshift    → VPC Connection → private subnet → Redshift Serverless
│   └── Snowflake   → (opcional) CENCO_DEMO.PUBLIC.*
│
├── Datasets SPICE (import 1x, sin costo por query Athena en vivo)
│   ├── athena_fact_orders       ← cenco-demo_gold.fact_orders (Athena)
│   ├── athena_agg_daily         ← cenco-demo_gold.agg_daily_revenue (Athena)
│   ├── redshift_fact_orders     ← gold.fact_orders (Redshift)
│   ├── redshift_agg_daily       ← gold.agg_daily_revenue (Redshift)
│   ├── snowflake_fact_orders    ← FACT_ORDERS (Snowflake, si habilitado)
│   └── snowflake_agg_daily      ← AGG_DAILY_REVENUE (Snowflake, si habilitado)
│
└── Dashboard: "cencommerce Analytics"
    ├── Sheet 1: Redshift — Executive Overview
    │   └── KPIs (Revenue, Orders, Customers) + Line chart mensual + Bar por status
    ├── Sheet 2: Snowflake — Executive Overview
    │   └── Mismos KPIs desde Snowflake (comparación de motores)
    ├── Sheet 3: Ventas por Categoría & Producto
    │   └── Bar Revenue por país + Bar por categoría + Bar por price tier
    │       + Donut Revenue % por categoría + Bar margen por categoría
    │       + Table resumen (categoría, tier, revenue, órdenes, unidades, margen)
    ├── Sheet 4: Análisis de Clientes
    │   └── Bar Orders por age group + Bar Revenue por categoría x age group (stacked)
    │       + KPI Unique Customers + Bar Revenue por age group + Bar Revenue por país
    ├── Sheet 5: Data Lineage
    │   └── Table daily metrics del gold layer (fecha, país, categoría, revenue, órdenes)
    └── Sheet 6: Tendencia Temporal
        └── Line Revenue diario + Line Revenue mensual por categoría (series)
            + Bar Revenue mensual + Line Clientes únicos diarios
```

## Outputs de Terraform

```bash
terraform -chdir=terraform output airflow_ui_url           # URL de Airflow
terraform -chdir=terraform output scripts_bucket_name      # Bucket de scripts
terraform -chdir=terraform output airflow_bucket_name      # Bucket de Airflow
terraform -chdir=terraform output redshift_workgroup_endpoint  # Host:port de Redshift
terraform -chdir=terraform output quicksight_dashboard_url # URL del dashboard BI
terraform -chdir=terraform output quicksight_console_url   # URL de la consola QuickSight
```
