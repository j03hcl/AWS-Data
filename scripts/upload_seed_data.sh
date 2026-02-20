#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
DATA_DIR="${PROJECT_ROOT}/data"
SEED_DIR="${DATA_DIR}/seed"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo ""
echo -e "${BLUE}============================================================${NC}"
echo -e "${BLUE}  Upload Seed Data → S3 Raw Bucket${NC}"
echo -e "${BLUE}============================================================${NC}"
echo ""

# ── Obtener nombre del bucket desde Terraform outputs ─────────────────────────
echo -e "${BLUE}[1/4] Obteniendo raw_bucket_name desde Terraform...${NC}"

TF_DIR="${PROJECT_ROOT}/terraform"

if [ ! -f "${TF_DIR}/terraform.tfstate" ] && [ ! -d "${TF_DIR}/.terraform" ]; then
    echo -e "${RED}  ERROR: No se encontró estado de Terraform.${NC}"
    echo "  Ejecutar primero: cd terraform && terraform apply"
    exit 1
fi

RAW_BUCKET=$(terraform -chdir="${TF_DIR}" output -raw raw_bucket_name 2>/dev/null) || {
    echo -e "${RED}  ERROR: No se pudo obtener raw_bucket_name.${NC}"
    echo "  Verificar que 'terraform apply' se ejecutó correctamente."
    exit 1
}

echo -e "${GREEN}  ✓ Bucket raw: s3://${RAW_BUCKET}/${NC}"
echo ""

# ── Generar datos si no existen ───────────────────────────────────────────────
echo -e "${BLUE}[2/4] Verificando datos de ejemplo...${NC}"

REQUIRED_FILES=("customers.csv" "products.csv" "orders.csv" "order_items.csv")
MISSING=0

for f in "${REQUIRED_FILES[@]}"; do
    if [ ! -f "${SEED_DIR}/${f}" ]; then
        MISSING=$((MISSING + 1))
    fi
done

if [ "$MISSING" -gt 0 ]; then
    echo -e "${YELLOW}  ⚠ $MISSING archivo(s) de datos no encontrado(s). Generando...${NC}"

    # Verificar que Faker esté instalado
    if ! python3 -c "import faker" &>/dev/null; then
        echo -e "${YELLOW}  Instalando faker...${NC}"
        pip3 install faker --quiet
    fi

    cd "${DATA_DIR}"
    python3 generate_data.py
    cd "${PROJECT_ROOT}"
else
    echo -e "${GREEN}  ✓ Todos los archivos CSV encontrados${NC}"
fi

echo ""

# ── Verificar tamaño total ────────────────────────────────────────────────────
TOTAL_SIZE=$(du -sh "${SEED_DIR}" 2>/dev/null | cut -f1 || echo "desconocido")
echo -e "${BLUE}[3/4] Archivos a subir (tamaño: ${TOTAL_SIZE}):${NC}"

for f in "${REQUIRED_FILES[@]}"; do
    if [ -f "${SEED_DIR}/${f}" ]; then
        FILE_SIZE=$(du -sh "${SEED_DIR}/${f}" | cut -f1)
        FILE_ROWS=$(wc -l < "${SEED_DIR}/${f}")
        FILE_ROWS=$((FILE_ROWS - 1)) # Restar header
        printf "  %-25s %6s  %s filas\n" "$f" "$FILE_SIZE" "$(printf '%,d' $FILE_ROWS 2>/dev/null || echo $FILE_ROWS)"
    fi
done
echo ""

# ── Subir a S3 ────────────────────────────────────────────────────────────────
echo -e "${BLUE}[4/4] Subiendo datos a S3...${NC}"

TIMESTAMP=$(date -u +%Y%m%d_%H%M%S)
SUCCESS=0
FAILED=0

for entity in "customers" "products" "orders" "order_items"; do
    CSV_FILE="${SEED_DIR}/${entity}.csv"
    S3_KEY="${entity}/${entity}_${TIMESTAMP}.csv"
    S3_URI="s3://${RAW_BUCKET}/${S3_KEY}"

    if [ ! -f "$CSV_FILE" ]; then
        echo -e "${RED}  ✗ ${entity}.csv no encontrado, omitiendo.${NC}"
        FAILED=$((FAILED + 1))
        continue
    fi

    echo -n "  Subiendo ${entity}.csv → ${S3_URI} ... "

    if aws s3 cp "${CSV_FILE}" "${S3_URI}" \
        --content-type "text/csv" \
        --metadata "source=seed_generator,timestamp=${TIMESTAMP}" \
        --no-progress 2>/dev/null; then
        echo -e "${GREEN}✓${NC}"
        SUCCESS=$((SUCCESS + 1))
    else
        echo -e "${RED}✗${NC}"
        FAILED=$((FAILED + 1))
    fi
done

echo ""

# ── Verificar uploads ─────────────────────────────────────────────────────────
echo -e "${BLUE}Verificación de archivos subidos:${NC}"
aws s3 ls "s3://${RAW_BUCKET}/" --recursive --human-readable \
    | grep "${TIMESTAMP}" \
    | awk '{printf "  %-8s %-10s %s\n", $3, $4, $5}' \
    || echo "  (sin resultados - verificar bucket manualmente)"

echo ""
echo -e "${BLUE}============================================================${NC}"

if [ "$FAILED" -eq 0 ]; then
    echo -e "${GREEN}  ✓ Todos los archivos subidos correctamente ($SUCCESS/$((SUCCESS+FAILED))).${NC}"
    echo ""
    echo "  Próximos pasos:"
    echo ""
    echo "  # 1. Subir scripts Glue"
    echo "  aws s3 sync glue_jobs/ s3://\$(terraform -chdir=terraform output -raw scripts_bucket_name)/glue_jobs/"
    echo ""
    echo "  # 2. Subir configuración Airflow"
    echo "  aws s3 cp airflow/docker-compose.yml s3://\$(terraform -chdir=terraform output -raw airflow_bucket_name)/"
    echo "  aws s3 sync airflow/dags/ s3://\$(terraform -chdir=terraform output -raw airflow_bucket_name)/dags/"
    echo ""
    echo "  # 3. Acceder a Airflow (~5 min después del apply)"
    AIRFLOW_URL=$(terraform -chdir="${TF_DIR}" output -raw airflow_ui_url 2>/dev/null || echo "http://<elastic_ip>:8080")
    echo "  URL: ${AIRFLOW_URL}"
    echo "  Usuario: admin | Password: admin"
else
    echo -e "${RED}  ✗ $FAILED archivo(s) fallaron al subir. Verificar logs arriba.${NC}"
    exit 1
fi
echo -e "${BLUE}============================================================${NC}"
echo ""
