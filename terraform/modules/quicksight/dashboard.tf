# =============================================================================
# ANÁLISIS + DASHBOARD — QuickSight
# 5 Sheets (solo Redshift):
#   1. Redshift — Executive Overview  (naranja #FF9900)
#   2. Sales & Geography              (verde  #2DC26B)
#   3. Customer Analytics             (púrpura #9B51E0)
#   4. Data Lineage                   (gris   #687078)
#   5. Tendencia Temporal             (azul   #0073BB)
# =============================================================================

locals {
  analysis_id = "${local.name_prefix}-ecommerce-analysis"

  # Datasets declarados (identifier → ARN) — solo Redshift
  all_ds_declarations = [
    {
      identifier   = "ds_redshift_fact"
      data_set_arn = aws_quicksight_data_set.redshift_fact_orders.arn
    },
    {
      identifier   = "ds_redshift_agg"
      data_set_arn = aws_quicksight_data_set.redshift_agg_daily.arn
    },
  ]

}

# ── Analysis ──────────────────────────────────────────────────────────────────
resource "aws_quicksight_analysis" "main" {
  aws_account_id = var.aws_account_id
  analysis_id    = local.analysis_id
  name           = "cencommerce Analytics (${var.environment})"

  definition {
    dynamic "data_set_identifiers_declarations" {
      for_each = local.all_ds_declarations
      content {
        identifier   = data_set_identifiers_declarations.value.identifier
        data_set_arn = data_set_identifiers_declarations.value.data_set_arn
      }
    }

    # ── Sheet 1: Redshift — Executive Overview ───────────────────────────────
    sheets {
      sheet_id = "sheet_redshift_exec"
      name     = "Redshift — Executive Overview"

      # KPI: Total Revenue (Redshift)
      visuals {
        kpi_visual {
          visual_id = "kpi_rs_revenue"
          title {
            format_text {
              plain_text = "Total Revenue (USD)"
            }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              values {
                numerical_measure_field {
                  field_id = "rs_revenue_sum.line_total"
                  column {
                    data_set_identifier = "ds_redshift_fact"
                    column_name         = "line_total"
                  }
                  aggregation_function {
                    simple_numerical_aggregation = "SUM"
                  }
                }
              }
            }
            kpi_options {
              primary_value_font_configuration {
                font_size { relative = "EXTRA_LARGE" }
                font_color = "#FF9900"
              }
            }
          }
        }
      }

      # KPI: Total Orders (Redshift)
      visuals {
        kpi_visual {
          visual_id = "kpi_rs_orders"
          title {
            format_text { plain_text = "Total Orders" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              values {
                numerical_measure_field {
                  field_id = "rs_orders_count.order_id"
                  column {
                    data_set_identifier = "ds_redshift_fact"
                    column_name         = "order_id"
                  }
                  aggregation_function {
                    simple_numerical_aggregation = "DISTINCT_COUNT"
                  }
                }
              }
            }
            kpi_options {
              primary_value_font_configuration {
                font_size { relative = "EXTRA_LARGE" }
                font_color = "#FF9900"
              }
            }
          }
        }
      }

      # KPI: Unique Customers (Redshift)
      visuals {
        kpi_visual {
          visual_id = "kpi_rs_customers"
          title {
            format_text { plain_text = "Unique Customers" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              values {
                numerical_measure_field {
                  field_id = "rs_customers_count.customer_id"
                  column {
                    data_set_identifier = "ds_redshift_fact"
                    column_name         = "customer_id"
                  }
                  aggregation_function {
                    simple_numerical_aggregation = "DISTINCT_COUNT"
                  }
                }
              }
            }
            kpi_options {
              primary_value_font_configuration {
                font_size { relative = "EXTRA_LARGE" }
                font_color = "#FF9900"
              }
            }
          }
        }
      }

      # Line Chart: Revenue por Mes (Redshift)
      visuals {
        line_chart_visual {
          visual_id = "line_rs_revenue_trend"
          title {
            format_text { plain_text = "Revenue Trend by Month" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              line_chart_aggregated_field_wells {
                category {
                  date_dimension_field {
                    field_id = "rs_trend_date.order_date"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "order_date"
                    }
                    date_granularity = "MONTH"
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "rs_trend_revenue.total_revenue"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "total_revenue"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
              }
            }
            type = "LINE"
          }
        }
      }

      # Bar Chart: Orders by Status (Redshift)
      visuals {
        bar_chart_visual {
          visual_id = "bar_rs_status"
          title {
            format_text { plain_text = "Orders by Status" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              bar_chart_aggregated_field_wells {
                category {
                  categorical_dimension_field {
                    field_id = "rs_status_dim.order_status"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "order_status"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "rs_status_count.order_id"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "order_id"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "DISTINCT_COUNT"
                    }
                  }
                }
              }
            }
            orientation = "HORIZONTAL"
          }
        }
      }
    }

    # ── Sheet 2: Sales & Geography ───────────────────────────────────────────
    sheets {
      sheet_id = "sheet_sales_geo"
      name     = "Sales & Geography"

      # Bar Chart: Revenue por País
      visuals {
        bar_chart_visual {
          visual_id = "bar_geo_country"
          title {
            format_text { plain_text = "Revenue by Country" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              bar_chart_aggregated_field_wells {
                category {
                  categorical_dimension_field {
                    field_id = "geo_country_dim.country"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "country"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "geo_country_revenue.total_revenue"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "total_revenue"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
              }
            }
            orientation         = "HORIZONTAL"
            bars_arrangement    = "CLUSTERED"
          }
        }
      }

      # Bar Chart: Revenue por Categoría
      visuals {
        bar_chart_visual {
          visual_id = "bar_geo_category"
          title {
            format_text { plain_text = "Revenue by Product Category" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              bar_chart_aggregated_field_wells {
                category {
                  categorical_dimension_field {
                    field_id = "geo_cat_dim.category"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "category"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "geo_cat_revenue.total_revenue"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "total_revenue"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
              }
            }
            orientation = "HORIZONTAL"
          }
        }
      }

      # Bar Chart: Revenue por Price Tier
      visuals {
        bar_chart_visual {
          visual_id = "bar_geo_price_tier"
          title {
            format_text { plain_text = "Revenue by Price Tier" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              bar_chart_aggregated_field_wells {
                category {
                  categorical_dimension_field {
                    field_id = "geo_tier_dim.price_tier"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "price_tier"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "geo_tier_revenue.line_total"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "line_total"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
              }
            }
            orientation = "VERTICAL"
          }
        }
      }

      # Donut Chart: Revenue % por Categoría
      visuals {
        pie_chart_visual {
          visual_id = "pie_cat_revenue"
          title {
            format_text { plain_text = "Revenue % by Category" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              pie_chart_aggregated_field_wells {
                category {
                  categorical_dimension_field {
                    field_id = "pie_cat_dim.category"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "category"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "pie_cat_val.total_revenue"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "total_revenue"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
              }
            }
            donut_options {
              arc_options {
                arc_thickness = "MEDIUM"
              }
            }
          }
        }
      }

      # Bar Chart: Margen Promedio por Categoría
      visuals {
        bar_chart_visual {
          visual_id = "bar_margin_category"
          title {
            format_text { plain_text = "Avg Margin % by Category" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              bar_chart_aggregated_field_wells {
                category {
                  categorical_dimension_field {
                    field_id = "margin_cat_dim.category"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "category"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "margin_cat_val.margin_pct"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "margin_pct"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "AVERAGE"
                    }
                  }
                }
              }
            }
            orientation = "HORIZONTAL"
          }
        }
      }

      # Table: Resumen por Categoría (Revenue + Órdenes + Margen)
      visuals {
        table_visual {
          visual_id = "table_product_summary"
          title {
            format_text { plain_text = "Product Category Summary" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              table_aggregated_field_wells {
                group_by {
                  categorical_dimension_field {
                    field_id = "tbl_cat_dim.category"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "category"
                    }
                  }
                }
                group_by {
                  categorical_dimension_field {
                    field_id = "tbl_tier_dim.price_tier"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "price_tier"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "tbl_revenue.line_total"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "line_total"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "tbl_orders.order_id"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "order_id"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "DISTINCT_COUNT"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "tbl_units.quantity"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "quantity"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "tbl_margin.margin_pct"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "margin_pct"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "AVERAGE"
                    }
                  }
                }
              }
            }
            table_options {
              header_style {
                height           = 25
                background_color = "#2DC26B"
                font_configuration {
                  font_color = "#FFFFFF"
                }
              }
            }
          }
        }
      }
    }

    # ── Sheet 4: Customer Analytics ──────────────────────────────────────────
    sheets {
      sheet_id = "sheet_customers"
      name     = "Customer Analytics"

      # Bar Chart: Orders por Age Group
      visuals {
        bar_chart_visual {
          visual_id = "bar_cust_age_group"
          title {
            format_text { plain_text = "Orders by Customer Age Group" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              bar_chart_aggregated_field_wells {
                category {
                  categorical_dimension_field {
                    field_id = "cust_age_dim.age_group"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "age_group"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "cust_age_orders.order_id"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "order_id"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "DISTINCT_COUNT"
                    }
                  }
                }
              }
            }
            orientation = "VERTICAL"
          }
        }
      }

      # Bar Chart: Revenue por Categoría + Age Group (stacked)
      visuals {
        bar_chart_visual {
          visual_id = "bar_cust_cat_age"
          title {
            format_text { plain_text = "Revenue by Category and Age Group" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              bar_chart_aggregated_field_wells {
                category {
                  categorical_dimension_field {
                    field_id = "cust_cat_dim.category"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "category"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "cust_cat_revenue.line_total"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "line_total"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
                colors {
                  categorical_dimension_field {
                    field_id = "cust_cat_age_color.age_group"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "age_group"
                    }
                  }
                }
              }
            }
            bars_arrangement = "STACKED"
            orientation      = "VERTICAL"
          }
        }
      }

      # KPI: Unique Customers
      visuals {
        kpi_visual {
          visual_id = "kpi_cust_total"
          title {
            format_text { plain_text = "Total Unique Customers" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              values {
                numerical_measure_field {
                  field_id = "cust_total.customer_id"
                  column {
                    data_set_identifier = "ds_redshift_fact"
                    column_name         = "customer_id"
                  }
                  aggregation_function {
                    simple_numerical_aggregation = "DISTINCT_COUNT"
                  }
                }
              }
            }
            kpi_options {
              primary_value_font_configuration {
                font_size { relative = "EXTRA_LARGE" }
                font_color = "#9B51E0"
              }
            }
          }
        }
      }

      # Bar Chart: Revenue por Age Group
      visuals {
        bar_chart_visual {
          visual_id = "bar_cust_age_revenue"
          title {
            format_text { plain_text = "Revenue by Age Group" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              bar_chart_aggregated_field_wells {
                category {
                  categorical_dimension_field {
                    field_id = "cust_age_rev_dim.age_group"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "age_group"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "cust_age_rev_val.line_total"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "line_total"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
              }
            }
            orientation = "VERTICAL"
          }
        }
      }

      # Bar Chart: Revenue por País
      visuals {
        bar_chart_visual {
          visual_id = "bar_cust_country_revenue"
          title {
            format_text { plain_text = "Revenue by Country" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              bar_chart_aggregated_field_wells {
                category {
                  categorical_dimension_field {
                    field_id = "cust_country_dim.country"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "country"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "cust_country_val.line_total"
                    column {
                      data_set_identifier = "ds_redshift_fact"
                      column_name         = "line_total"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
              }
            }
            orientation = "HORIZONTAL"
          }
        }
      }
    }

    # ── Sheet 4: Data Lineage ────────────────────────────────────────────────
    sheets {
      sheet_id = "sheet_lineage"
      name     = "Data Lineage"

      # Tabla: Volúmenes diarios del pipeline (Gold Layer - Redshift)
      visuals {
        table_visual {
          visual_id = "table_lineage_daily"
          title {
            format_text { plain_text = "Daily Pipeline Metrics (Gold Layer)" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              table_aggregated_field_wells {
                group_by {
                  date_dimension_field {
                    field_id = "lineage_date.order_date"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "order_date"
                    }
                    date_granularity = "DAY"
                  }
                }
                group_by {
                  categorical_dimension_field {
                    field_id = "lineage_country.country"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "country"
                    }
                  }
                }
                group_by {
                  categorical_dimension_field {
                    field_id = "lineage_cat.category"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "category"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "lineage_revenue.total_revenue"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "total_revenue"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "lineage_orders.num_distinct_orders"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "num_distinct_orders"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "lineage_customers.unique_customers"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "unique_customers"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
              }
            }
            table_options {
              header_style {
                height           = 25
                background_color = "#687078"
                font_configuration {
                  font_color = "#FFFFFF"
                }
              }
            }
          }
        }
      }
    }

    # ── Sheet 5: Tendencia Temporal ──────────────────────────────────────────
    sheets {
      sheet_id = "sheet_trends"
      name     = "Tendencia Temporal"

      # Line Chart: Revenue Diario Total
      visuals {
        line_chart_visual {
          visual_id = "line_daily_total"
          title {
            format_text { plain_text = "Daily Revenue (Total)" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              line_chart_aggregated_field_wells {
                category {
                  date_dimension_field {
                    field_id = "trend_daily_date.order_date"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "order_date"
                    }
                    date_granularity = "DAY"
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "trend_daily_rev.total_revenue"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "total_revenue"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
              }
            }
            type = "LINE"
          }
        }
      }

      # Line Chart: Revenue Mensual por Categoría (series de color)
      visuals {
        line_chart_visual {
          visual_id = "line_monthly_by_category"
          title {
            format_text { plain_text = "Monthly Revenue by Category" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              line_chart_aggregated_field_wells {
                category {
                  date_dimension_field {
                    field_id = "trend_cat_date.order_date"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "order_date"
                    }
                    date_granularity = "MONTH"
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "trend_cat_rev.total_revenue"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "total_revenue"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
                colors {
                  categorical_dimension_field {
                    field_id = "trend_cat_color.category"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "category"
                    }
                  }
                }
              }
            }
            type = "LINE"
          }
        }
      }

      # Bar Chart: Revenue Mensual Acumulado
      visuals {
        bar_chart_visual {
          visual_id = "bar_monthly_total"
          title {
            format_text { plain_text = "Monthly Revenue (Bar)" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              bar_chart_aggregated_field_wells {
                category {
                  date_dimension_field {
                    field_id = "monthly_bar_date.order_date"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "order_date"
                    }
                    date_granularity = "MONTH"
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "monthly_bar_rev.total_revenue"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "total_revenue"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
              }
            }
            orientation = "VERTICAL"
          }
        }
      }

      # Line Chart: Clientes Únicos Diarios
      visuals {
        line_chart_visual {
          visual_id = "line_daily_customers"
          title {
            format_text { plain_text = "Daily Unique Customers" }
            visibility = "VISIBLE"
          }
          chart_configuration {
            field_wells {
              line_chart_aggregated_field_wells {
                category {
                  date_dimension_field {
                    field_id = "trend_cust_date.order_date"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "order_date"
                    }
                    date_granularity = "DAY"
                  }
                }
                values {
                  numerical_measure_field {
                    field_id = "trend_cust_val.unique_customers"
                    column {
                      data_set_identifier = "ds_redshift_agg"
                      column_name         = "unique_customers"
                    }
                    aggregation_function {
                      simple_numerical_aggregation = "SUM"
                    }
                  }
                }
              }
            }
            type = "LINE"
          }
        }
      }
    }
  }

  # Permisos: usuario IAM registrado por null_resource.quicksight_admin_user.
  # El ARN de un usuario IAM en QuickSight es siempre predecible:
  #   arn:aws:quicksight:REGION:ACCOUNT_ID:user/default/USERNAME
  permissions {
    principal = "arn:aws:quicksight:${var.aws_region}:${var.aws_account_id}:user/default/${var.quicksight_admin_user}"
    actions = [
      "quicksight:RestoreAnalysis",
      "quicksight:UpdateAnalysisPermissions",
      "quicksight:DeleteAnalysis",
      "quicksight:QueryAnalysis",
      "quicksight:DescribeAnalysisPermissions",
      "quicksight:DescribeAnalysis",
      "quicksight:UpdateAnalysis",
    ]
  }

  depends_on = [
    null_resource.quicksight_admin_user,
    aws_quicksight_data_set.redshift_fact_orders,
    aws_quicksight_data_set.redshift_agg_daily,
  ]
}

# Nota: aws_quicksight_dashboard con source_entity.source_analysis no está soportado
# en el provider hashicorp/aws ~> 5.40. El análisis interactivo es accesible vía
# analysis_url del output — equivalente para demo/portfolio.
