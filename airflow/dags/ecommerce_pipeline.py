"""
Tareas:
  1. check_raw_data        : Verifica que los CSVs estén en S3 raw.
  2. crawl_raw             : Ejecuta crawler Glue sobre la capa raw.
  3. bronze_to_silver      : Glue ETL job: limpia y tipad los datos.
  4. crawl_silver          : Ejecuta crawler Glue sobre la capa silver.
  5. silver_to_gold        : Glue ETL job: construye star schema.
  6. crawl_gold            : Ejecuta crawler Glue sobre la capa gold.
  7. load_redshift         : Glue ETL job: carga Redshift Serverless.
  8. trigger_quality       : Dispara el DAG de calidad de datos.
"""

from __future__ import annotations

import time
import logging
from datetime import datetime, timedelta

import boto3
from botocore.exceptions import ClientError

from airflow import DAG
from airflow.models import Variable
from airflow.operators.python import PythonOperator
from airflow.operators.trigger_dagrun import TriggerDagRunOperator
from airflow.providers.amazon.aws.operators.glue import GlueJobOperator
from airflow.providers.amazon.aws.sensors.s3 import S3KeySensor

log = logging.getLogger(__name__)

# ── Defaults ──────────────────────────────────────────────────────────────────
DEFAULT_ARGS = {
    "owner": "data-engineering",
    "depends_on_past": False,
    "email_on_failure": False,
    "email_on_retry": False,
    "retries": 1,
    "retry_delay": timedelta(minutes=5),
}

AWS_REGION = Variable.get("aws_region", default_var="us-east-1")


# ── Funciones helper ──────────────────────────────────────────────────────────
def start_and_wait_crawler(crawler_name: str, max_wait_minutes: int = 25, **context) -> None:
    """
    Inicia un Glue Crawler y espera hasta que termine (READY) o falle.
    Hace polling cada 30 segundos.
    """
    glue = boto3.client("glue", region_name=AWS_REGION)

    log.info("Iniciando crawler: %s", crawler_name)

    # Detener si ya está corriendo (puede pasar en re-runs)
    try:
        glue.stop_crawler(Name=crawler_name)
        time.sleep(5)
    except ClientError as e:
        if e.response["Error"]["Code"] != "CrawlerNotRunningException":
            raise

    # Iniciar el crawler
    glue.start_crawler(Name=crawler_name)
    log.info("Crawler %s iniciado. Esperando completación...", crawler_name)

    deadline = time.time() + (max_wait_minutes * 60)
    poll_interval = 30

    while time.time() < deadline:
        response = glue.get_crawler(Name=crawler_name)
        state = response["Crawler"]["State"]
        last_run = response["Crawler"].get("LastCrawl", {})
        log.info("  Estado del crawler %s: %s", crawler_name, state)

        if state == "READY":
            status = last_run.get("Status", "UNKNOWN")
            if status == "FAILED":
                error_msg = last_run.get("ErrorMessage", "Sin detalles.")
                raise RuntimeError(f"Crawler {crawler_name} falló: {error_msg}")
            log.info("Crawler %s completado con estado: %s", crawler_name, status)
            return

        time.sleep(poll_interval)

    raise TimeoutError(
        f"Crawler {crawler_name} no terminó en {max_wait_minutes} minutos."
    )


# ── DAG Definition ────────────────────────────────────────────────────────────
with DAG(
    dag_id="cenco-demo_pipeline",
    description="Pipeline cencommerce: raw → silver → gold → Redshift (orquestado por Airflow).",
    schedule="0 2 * * *",   # Diario a las 2am UTC
    start_date=datetime(2024, 1, 1),
    catchup=False,
    max_active_runs=1,       # Solo una ejecución a la vez (control de costos Glue)
    tags=["cenco-demo", "data-engineering", "demo"],
    default_args=DEFAULT_ARGS,
    doc_md=__doc__,
) as dag:

    # ── Task 1: Verificar datos raw en S3 ──────────────────────────────────────
    check_raw_data = S3KeySensor(
        task_id="check_raw_data_exists",
        bucket_name="{{ var.value.raw_bucket_name }}",
        bucket_key="customers/",
        aws_conn_id="aws_default",
        poke_interval=30,
        timeout=300,       # Falla si los datos no están en 5 minutos
        mode="poke",
    )

    # ── Task 2: Crawl capa raw ─────────────────────────────────────────────────
    crawl_raw = PythonOperator(
        task_id="crawl_raw_layer",
        python_callable=start_and_wait_crawler,
        op_kwargs={
            "crawler_name": "{{ var.value.raw_crawler_name }}",
            "max_wait_minutes": 20,
        },
    )

    # ── Task 3: ETL Bronze → Silver ────────────────────────────────────────────
    bronze_to_silver = GlueJobOperator(
        task_id="bronze_to_silver_etl",
        job_name="{{ var.value.bronze_to_silver_job_name }}",
        aws_conn_id="aws_default",
        region_name=AWS_REGION,
        wait_for_completion=True,
        verbose=True,
        retry_limit=0,
        num_of_dpus=None,   # Usa la config del job (G.1X x2)
    )

    # ── Task 4: Crawl capa silver ──────────────────────────────────────────────
    crawl_silver = PythonOperator(
        task_id="crawl_silver_layer",
        python_callable=start_and_wait_crawler,
        op_kwargs={
            "crawler_name": "{{ var.value.silver_crawler_name }}",
            "max_wait_minutes": 15,
        },
    )

    # ── Task 5: ETL Silver → Gold ──────────────────────────────────────────────
    silver_to_gold = GlueJobOperator(
        task_id="silver_to_gold_etl",
        job_name="{{ var.value.silver_to_gold_job_name }}",
        aws_conn_id="aws_default",
        region_name=AWS_REGION,
        wait_for_completion=True,
        verbose=True,
        retry_limit=0,
    )

    # ── Task 6: Crawl capa gold ────────────────────────────────────────────────
    crawl_gold = PythonOperator(
        task_id="crawl_gold_layer",
        python_callable=start_and_wait_crawler,
        op_kwargs={
            "crawler_name": "{{ var.value.gold_crawler_name }}",
            "max_wait_minutes": 15,
        },
    )

    # ── Task 7: Cargar Redshift ────────────────────────────────────────────────
    load_redshift = GlueJobOperator(
        task_id="load_redshift",
        job_name="{{ var.value.redshift_loader_job_name }}",
        aws_conn_id="aws_default",
        region_name=AWS_REGION,
        wait_for_completion=True,
        verbose=True,
        retry_limit=0,
    )

    # ── Task 8: Disparar DAG de calidad de datos ──────────────────────────────
    trigger_quality = TriggerDagRunOperator(
        task_id="trigger_data_quality",
        trigger_dag_id="data_quality_checks",
        wait_for_completion=False,
        reset_dag_run=True,
        poke_interval=60,
    )

    # ── Dependencias del pipeline ──────────────────────────────────────────────
    (
        check_raw_data
        >> crawl_raw
        >> bronze_to_silver
        >> crawl_silver
        >> silver_to_gold
        >> crawl_gold
        >> load_redshift
        >> trigger_quality
    )
