# AWS CenCommerce Data

Stack completo de **Data Engineering y Analytics** desplegado con Terraform sobre AWS. Demuestra una arquitectura de producción que va desde la ingesta de datos crudos hasta un Data Warehouse consultable, pasando por tres capas de transformación orquestadas con Apache Airflow, con gobierno centralizado mediante AWS DataZone.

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
  │       │                    │
  │       │              [DataZone Data Source: Silver]
  │       │              catalogado para gobierno interno
  │       │
  └── gold            ← Star Schema en Parquet (Snappy)
          │                dim_customers, dim_products,
          │                fact_orders, agg_daily_revenue
          │
      [Glue Crawler] → Glue Catalog (gold database)
          │                    │
          │              [DataZone Data Source: Gold]
          │              publicado para descubrimiento
          │
    ┌─────┴──────────────────────────────────┐
    │                                         │
    ▼                                         ▼
Redshift Serverless                    Snowflake (opcional)
gold.dim_customers     (5,000)         External Stage sobre S3 gold
gold.dim_products      (500)           Lee Parquet directamente
gold.fact_orders       (25,000)        sin copiar datos
gold.agg_daily_revenue (17,755)

        +── Lake Formation ──► Gobierno y permisos del catálogo
        │
        └── AWS DataZone ────► Catálogo, descubrimiento y gobierno
                               Domain → Project → Environment
                               Data Sources: silver + gold
```

---

## Servicios AWS Utilizados

| Servicio | Rol en la arquitectura |
|---|---|
| S3 | DataLake multicapa (raw/silver/gold/airflow/scripts) |
| AWS Glue | ETL Spark + Data Catalog + Crawlers |
| Lake Formation | Gobierno de permisos sobre el catálogo |
| **AWS DataZone** | **Catálogo empresarial, descubrimiento y gobierno de datos** |
| Redshift Serverless | Data Warehouse analítico |
| Snowflake | Data Warehouse analítico (opcional) |
| EC2 t2.micro | Apache Airflow con Docker LocalExecutor |
| Secrets Manager | Credenciales Redshift (admin password) |
| IAM | Roles granulares por servicio |

---

## Estructura del Proyecto

```
aws-data-stack/
├── terraform/
│   ├── main.tf                 # Módulo raíz — orquesta los 9 módulos
│   ├── variables.tf
│   ├── outputs.tf
│   ├── terraform.tfvars        # Tus valores (no commitear)
│   ├── terraform.tfvars.example
│   └── modules/
│       ├── networking/         # VPC, subnets, security groups, VPC endpoints
│       ├── iam/                # Roles IAM (Glue, Redshift, Airflow EC2, LF)
│       ├── s3_datalake/        # 5 buckets: raw, silver, gold, airflow, scripts
│       ├── lake_formation/     # Gobierno del catálogo + permisos por capa
│       ├── glue/               # Crawlers x3, ETL jobs x3, clasificador CSV
│       ├── redshift/           # Namespace + Workgroup Serverless + Secrets Manager
│       ├── airflow_ec2/        # EC2 t2.micro + EIP + bootstrap Docker/Airflow
│       ├── datazone/           # Dominio + Proyecto + Entorno + Data Sources (silver/gold)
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
project_name   = "acl-aws"        # Prefijo para todos los recursos
environment    = "demo"
aws_region     = "us-east-1"
your_ip_cidr   = "X.X.X.X/32"    # curl ifconfig.me
ssh_public_key = "ssh-rsa AAA..."  # cat ~/.ssh/id_rsa.pub

# Módulos opcionales
enable_datazone  = true   # AWS DataZone: gobierno y catálogo
enable_snowflake = false  # Snowflake: External Stage sobre S3 gold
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

**Tiempo estimado:** 10-15 minutos. El orden de creación está gestionado por `depends_on`:

```
networking → iam → s3 → lake_formation → glue → redshift → airflow_ec2
                                      └──────────────────────────────→ datazone
```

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

### 8. Acceder al portal de DataZone

Una vez desplegado, obtener la URL del portal:

```bash
terraform -chdir=terraform output datazone_portal_url
```

En el portal puedes:
- Buscar y descubrir los assets de la capa gold (4 tablas publicadas automáticamente)
- Ver el linaje y metadata de cada tabla
- Gestionar suscripciones a datasets entre proyectos

---

## Datos de Ejemplo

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

```bash
aws redshift-data execute-statement \
  --workgroup-name <workgroup_name> \
  --database cenco-demo \
  --sql "SELECT 'dim_customers' AS tabla, COUNT(*) FROM gold.dim_customers
         UNION ALL SELECT 'dim_products', COUNT(*) FROM gold.dim_products
         UNION ALL SELECT 'fact_orders', COUNT(*) FROM gold.fact_orders
         UNION ALL SELECT 'agg_daily_revenue', COUNT(*) FROM gold.agg_daily_revenue"
```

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

---

## AWS DataZone: Gobierno y Catálogo

El módulo `terraform/modules/datazone/` despliega un dominio completo de gobierno de datos.

### Recursos desplegados

| Recurso | Nombre | Descripción |
|---|---|---|
| Domain | `acl-aws-demo-domain` | Contenedor principal del catálogo |
| Blueprint | DefaultDataLake | Soporte para S3 + Glue + Athena |
| Project | `acl-aws-ecommerce` | Proyecto de datos e-commerce |
| Environment | `acl-aws-datalake-env` | Entorno conectado al Glue Catalog |
| Data Source | Gold Layer - Star Schema | Publica 4 tablas automáticamente |
| Data Source | Silver Layer - Cleaned Data | Cataloga sin publicar (gobierno interno) |

### Roles IAM creados

| Rol | Política | Uso |
|---|---|---|
| `dz-domain-execution` | `AmazonDataZoneDomainExecutionRolePolicy` | Acciones del dominio |
| `dz-manage-access` | `AmazonDataZoneGlueManageAccessRolePolicy` | Gestión de permisos LF |
| `dz-provisioning` | Política inline | Provisiona entornos Glue/Athena |

### Activación

Habilitado por defecto en `terraform.tfvars`:

```hcl
enable_datazone = true
```

Para deshabilitar:

```hcl
enable_datazone = false
```

### Acceso al portal

```bash
terraform -chdir=terraform output datazone_portal_url
```

---

## Snowflake: Activación y Configuración

El módulo `terraform/modules/snowflake/` está deshabilitado por defecto (`count = 0`).

### Pasos de activación

**1. Habilitar en `terraform.tfvars`:**

```hcl
enable_snowflake       = true
snowflake_organization = "ORGNAME"
snowflake_account_name = "ACCOUNT"
snowflake_username     = "usuario"
snowflake_password     = "password"
```

**2. Aplicar:**

```bash
terraform apply
```

**3. Actualizar trust policy del IAM Role (post-apply manual):**

En Snowflake Worksheets:

```sql
DESC INTEGRATION CENCO_DEMO_S3_GOLD_INTEGRATION;
```

Copiar `STORAGE_AWS_IAM_USER_ARN` y `STORAGE_AWS_EXTERNAL_ID` y actualizar el trust policy del role `snowflake-s3-gold-integration` en IAM.

**4. Crear las External Tables en Snowflake:**

```sql
USE DATABASE CENCO_DEMO;
USE SCHEMA PUBLIC;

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

```bash
cd terraform
terraform destroy     # ~5 min
terraform apply       # ~12 min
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

3. Si Snowflake está activo: repetir el paso de actualización del trust policy.

---

## Diagrama de Permisos (IAM + Lake Formation)

```
Lake Formation Admin
        │
        ├── Glue Role ──────────── ALL en raw/silver/gold databases
        │                          ALL en los 3 crawlers
        ├── Redshift Role ────────── SELECT en gold database
        │                          redshift-serverless:GetCredentials
        ├── Airflow EC2 Role ─────── glue:StartJobRun, glue:GetJobRun
        │                          glue:StartCrawler, glue:GetCrawler
        │                          s3:GetObject en raw bucket
        ├── DataZone Manage Access ─ lakeformation:GrantPermissions/RevokePermissions
        │   (dz-manage-access)       Glue catalog read
        ├── DataZone Provisioning ── glue:CreateDatabase, athena:CreateWorkGroup
        │   (dz-provisioning)        s3 gold/silver, cloudformation:CreateStack
        ├── Snowflake Role ────────── s3:GetObject, s3:ListBucket en gold bucket
        └── Tu usuario IAM ────────── Admin (gestión via Terraform)
```

## Outputs de Terraform

```bash
terraform -chdir=terraform output airflow_ui_url               # URL de Airflow
terraform -chdir=terraform output scripts_bucket_name          # Bucket de scripts
terraform -chdir=terraform output airflow_bucket_name          # Bucket de Airflow
terraform -chdir=terraform output redshift_workgroup_endpoint  # Host:port de Redshift
terraform -chdir=terraform output datazone_portal_url          # Portal de DataZone
terraform -chdir=terraform output datazone_domain_id           # ID del dominio DataZone
terraform -chdir=terraform output datazone_project_id          # ID del proyecto DataZone
```
