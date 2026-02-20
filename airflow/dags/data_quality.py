"""
Checks:
  1. customers_not_empty        : La tabla dim_customers tiene al menos 1 fila.
  2. no_null_customer_ids       : No hay customer_id nulos en dim_customers.
  3. products_not_empty         : La tabla dim_products tiene al menos 1 fila.
  4. orders_referential_integrity: Todas las órdenes tienen un cliente válido.
  5. revenue_values_positive    : Todos los line_total en fact_orders son >= 0.
  6. no_duplicate_order_items   : No hay order_item_id duplicados.
  7. quality_summary            : Log de resumen de los checks.
"""

from __future__ import annotations

import logging
from datetime import datetime, timedelta

from airflow import DAG
from airflow.operators.python import PythonOperator
from airflow.providers.common.sql.operators.sql import SQLCheckOperator

log = logging.getLogger(__name__)

DEFAULT_ARGS = {
    "owner": "data-engineering",
    "depends_on_past": False,
    "email_on_failure": False,
    "retries": 0,
}

REDSHIFT_CONN_ID = "redshift_default"


def log_quality_summary(**context) -> None:
    """Genera un resumen del resultado de los checks de calidad."""
    ti = context["ti"]
    dag_run = context["dag_run"]

    task_instances = ti.get_dagrun().get_task_instances()
    results = {
        t.task_id: t.state
        for t in task_instances
        if t.task_id.startswith("check_")
    }

    passed = sum(1 for s in results.values() if s == "success")
    failed = sum(1 for s in results.values() if s == "failed")
    total  = len(results)

    log.info("=" * 50)
    log.info("DATA QUALITY SUMMARY - %s", dag_run.execution_date)
    log.info("=" * 50)
    log.info("  Total checks : %d", total)
    log.info("  Passed       : %d ✓", passed)
    log.info("  Failed       : %d ✗", failed)
    log.info("")
    for task_id, state in results.items():
        icon = "✓" if state == "success" else "✗"
        log.info("  %s %s: %s", icon, task_id, state)
    log.info("=" * 50)

    if failed > 0:
        log.warning("ATENCIÓN: %d check(s) de calidad fallaron.", failed)


with DAG(
    dag_id="data_quality_checks",
    description="Checks de calidad de datos sobre Redshift Serverless gold layer.",
    schedule=None,          # Solo disparado por cenco-demo_pipeline (TriggerDagRunOperator)
    start_date=datetime(2024, 1, 1),
    catchup=False,
    max_active_runs=1,
    tags=["data-quality", "cenco-demo", "demo"],
    default_args=DEFAULT_ARGS,
    doc_md=__doc__,
) as dag:

    # ── Check 1: dim_customers no está vacía ──────────────────────────────────
    check_customers_not_empty = SQLCheckOperator(
        task_id="check_customers_not_empty",
        conn_id=REDSHIFT_CONN_ID,
        sql="SELECT COUNT(*) > 0 FROM gold.dim_customers",
    )

    # ── Check 2: No hay customer_id nulos ─────────────────────────────────────
    check_no_null_customer_ids = SQLCheckOperator(
        task_id="check_no_null_customer_ids",
        conn_id=REDSHIFT_CONN_ID,
        sql="""
            SELECT COUNT(*) = 0
            FROM gold.dim_customers
            WHERE customer_id IS NULL
        """,
    )

    # ── Check 3: dim_products no está vacía ───────────────────────────────────
    check_products_not_empty = SQLCheckOperator(
        task_id="check_products_not_empty",
        conn_id=REDSHIFT_CONN_ID,
        sql="SELECT COUNT(*) > 0 FROM gold.dim_products",
    )

    # ── Check 4: Integridad referencial órdenes → clientes ────────────────────
    check_orders_referential_integrity = SQLCheckOperator(
        task_id="check_orders_referential_integrity",
        conn_id=REDSHIFT_CONN_ID,
        sql="""
            SELECT COUNT(*) = 0
            FROM gold.fact_orders fo
            LEFT JOIN gold.dim_customers dc
              ON fo.customer_id = dc.customer_id
            WHERE dc.customer_id IS NULL
        """,
    )

    # ── Check 5: Revenue (line_total) siempre >= 0 ────────────────────────────
    check_revenue_positive = SQLCheckOperator(
        task_id="check_revenue_positive",
        conn_id=REDSHIFT_CONN_ID,
        sql="""
            SELECT COALESCE(MIN(line_total), 0) >= 0
            FROM gold.fact_orders
        """,
    )

    # ── Check 6: No hay order_item_id duplicados ──────────────────────────────
    check_no_duplicate_order_items = SQLCheckOperator(
        task_id="check_no_duplicate_order_items",
        conn_id=REDSHIFT_CONN_ID,
        sql="""
            SELECT COUNT(*) = 0
            FROM (
                SELECT order_item_id, COUNT(*) AS cnt
                FROM gold.fact_orders
                GROUP BY order_item_id
                HAVING COUNT(*) > 1
            ) duplicates
        """,
    )

    # ── Task final: Resumen de calidad ────────────────────────────────────────
    quality_summary = PythonOperator(
        task_id="quality_summary",
        python_callable=log_quality_summary,
        trigger_rule="all_done",  # Ejecutar siempre, aunque fallen checks
    )

    # ── Dependencias ──────────────────────────────────────────────────────────
    # Checks de customers en paralelo
    [check_customers_not_empty, check_no_null_customer_ids] >> check_orders_referential_integrity

    # Checks independientes
    check_products_not_empty >> quality_summary
    check_orders_referential_integrity >> quality_summary
    check_revenue_positive >> quality_summary
    check_no_duplicate_order_items >> quality_summary
