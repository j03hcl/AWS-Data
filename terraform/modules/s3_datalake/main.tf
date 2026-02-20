locals {
  suffix = "${var.environment}-${var.account_id}"

  buckets = {
    raw            = "${var.project_name}-raw-${local.suffix}"
    silver         = "${var.project_name}-silver-${local.suffix}"
    gold           = "${var.project_name}-gold-${local.suffix}"
    airflow        = "${var.project_name}-airflow-${local.suffix}"
    scripts        = "${var.project_name}-scripts-${local.suffix}"
    athena_results = "${var.project_name}-athena-${local.suffix}"
  }
}

# ── Buckets S3 ────────────────────────────────────────────────────────────────
resource "aws_s3_bucket" "buckets" {
  for_each = local.buckets

  bucket        = each.value
  force_destroy = true

  tags = { Layer = each.key }
}

# ── Block Public Access (todos los buckets) ────────────────────────────────────
resource "aws_s3_bucket_public_access_block" "buckets" {
  for_each = local.buckets

  bucket                  = aws_s3_bucket.buckets[each.key].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ── Encriptación SSE-S3 (gratis, sin costo de KMS) ────────────────────────────
resource "aws_s3_bucket_server_side_encryption_configuration" "buckets" {
  for_each = local.buckets

  bucket = aws_s3_bucket.buckets[each.key].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled = false
  }
}

# ── Versioning (habilitado en capas de datos, suspendido en el resto) ──────────
resource "aws_s3_bucket_versioning" "data_layers" {
  for_each = toset(["raw", "silver", "gold"])

  bucket = aws_s3_bucket.buckets[each.key].id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_versioning" "operational" {
  for_each = toset(["airflow", "scripts", "athena_results"])

  bucket = aws_s3_bucket.buckets[each.key].id

  versioning_configuration {
    status = "Suspended"
  }
}

# ── Lifecycle Rules ───────────────────────────────────────────────────────────
# Raw: mover a S3-IA después de 30 días, expirar versiones antiguas en 7 días
resource "aws_s3_bucket_lifecycle_configuration" "raw" {
  bucket = aws_s3_bucket.buckets["raw"].id

  rule {
    id     = "move-to-ia"
    status = "Enabled"

    filter {}

    transition {
      days          = 30
      storage_class = "STANDARD_IA"
    }

    noncurrent_version_expiration {
      noncurrent_days = 7
    }
  }
}

# Silver: mover a S3-IA después de 60 días
resource "aws_s3_bucket_lifecycle_configuration" "silver" {
  bucket = aws_s3_bucket.buckets["silver"].id

  rule {
    id     = "move-to-ia"
    status = "Enabled"

    filter {}

    transition {
      days          = 60
      storage_class = "STANDARD_IA"
    }

    noncurrent_version_expiration {
      noncurrent_days = 7
    }
  }
}

# Athena results: expirar en 7 días (son efímeros)
resource "aws_s3_bucket_lifecycle_configuration" "athena_results" {
  bucket = aws_s3_bucket.buckets["athena_results"].id

  rule {
    id     = "expire-results"
    status = "Enabled"

    filter {}

    expiration {
      days = 7
    }
  }
}

# ── Carpetas placeholder en bucket raw ────────────────────────────────────────
# Crea la estructura de directorios para los crawlers de Glue
resource "aws_s3_object" "raw_folders" {
  for_each = toset(["customers/", "products/", "orders/", "order_items/"])

  bucket  = aws_s3_bucket.buckets["raw"].id
  key     = each.value
  content = ""

  lifecycle {
    ignore_changes = [content, etag]
  }
}
