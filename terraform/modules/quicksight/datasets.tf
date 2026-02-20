# =============================================================================
# DATASETS — QuickSight (SPICE import mode)
# SPICE = en memoria, se importa 1 vez → sin costo por query Athena en vivo.
# Los 10 GB iniciales de SPICE son gratuitos con Enterprise.
# =============================================================================

locals {
  # Columnas de fact_orders (gold layer)
  fact_orders_columns = [
    { name = "order_item_id",    type = "INTEGER"  },
    { name = "order_id",         type = "INTEGER"  },
    { name = "customer_id",      type = "INTEGER"  },
    { name = "product_id",       type = "INTEGER"  },
    { name = "order_date",       type = "DATETIME" },
    { name = "order_year",       type = "INTEGER"  },
    { name = "order_month",      type = "INTEGER"  },
    { name = "order_day",        type = "INTEGER"  },
    { name = "order_day_of_week",type = "INTEGER"  },
    { name = "order_status",     type = "STRING"   },
    { name = "quantity",         type = "INTEGER"  },
    { name = "unit_price",       type = "DECIMAL"  },
    { name = "line_total",       type = "DECIMAL"  },
    { name = "country",          type = "STRING"   },
    { name = "age_group",        type = "STRING"   },
    { name = "category",         type = "STRING"   },
    { name = "price_tier",       type = "STRING"   },
    { name = "margin_pct",       type = "DECIMAL"  },
  ]

  # Columnas de agg_daily_revenue (gold layer)
  agg_daily_columns = [
    { name = "order_date",          type = "DATETIME" },
    { name = "country",             type = "STRING"   },
    { name = "category",            type = "STRING"   },
    { name = "total_revenue",       type = "DECIMAL"  },
    { name = "num_distinct_orders", type = "INTEGER"  },
    { name = "unique_customers",    type = "INTEGER"  },
    { name = "avg_item_value",      type = "DECIMAL"  },
    { name = "total_units_sold",    type = "INTEGER"  },
  ]

}

# ── Dataset 1: Redshift → gold.fact_orders ────────────────────────────────────
resource "aws_quicksight_data_set" "redshift_fact_orders" {
  aws_account_id = var.aws_account_id
  data_set_id    = "${local.name_prefix}-redshift-fact-orders"
  name           = "Redshift Fact Orders"
  import_mode    = "SPICE"

  physical_table_map {
    physical_table_map_id = "redshift-fact-orders"
    relational_table {
      data_source_arn = aws_quicksight_data_source.redshift.arn
      schema          = "gold"
      name            = "fact_orders"

      dynamic "input_columns" {
        for_each = local.fact_orders_columns
        content {
          name = input_columns.value.name
          type = input_columns.value.type
        }
      }
    }
  }

  logical_table_map {
    logical_table_map_id = "redshift-fact-logical"
    alias                = "redshift_fact_orders"
    source {
      physical_table_id = "redshift-fact-orders"
    }
  }

  depends_on = [aws_quicksight_data_source.redshift]
}

# ── Dataset 4: Redshift → gold.agg_daily_revenue ──────────────────────────────
resource "aws_quicksight_data_set" "redshift_agg_daily" {
  aws_account_id = var.aws_account_id
  data_set_id    = "${local.name_prefix}-redshift-agg-daily"
  name           = "Redshift Agg Daily Revenue"
  import_mode    = "SPICE"

  physical_table_map {
    physical_table_map_id = "redshift-agg-daily"
    relational_table {
      data_source_arn = aws_quicksight_data_source.redshift.arn
      schema          = "gold"
      name            = "agg_daily_revenue"

      dynamic "input_columns" {
        for_each = local.agg_daily_columns
        content {
          name = input_columns.value.name
          type = input_columns.value.type
        }
      }
    }
  }

  logical_table_map {
    logical_table_map_id = "redshift-agg-logical"
    alias                = "redshift_agg_daily"
    source {
      physical_table_id = "redshift-agg-daily"
    }
  }

  depends_on = [aws_quicksight_data_source.redshift]
}
