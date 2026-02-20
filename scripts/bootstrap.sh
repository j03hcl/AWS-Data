#!/usr/bin/env bash
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

OK()   { echo -e "${GREEN}  ✓${NC} $1"; }
WARN() { echo -e "${YELLOW}  ⚠${NC} $1"; }
FAIL() { echo -e "${RED}  ✗${NC} $1"; ERRORS=$((ERRORS + 1)); }

ERRORS=0
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

echo ""
echo -e "${BLUE}============================================================${NC}"
echo -e "${BLUE}  AWS Data Stack - Bootstrap Pre-flight Checks${NC}"
echo -e "${BLUE}  $(date -u '+%Y-%m-%d %H:%M:%S UTC')${NC}"
echo -e "${BLUE}============================================================${NC}"
echo ""

# ── 1. Herramientas requeridas ─────────────────────────────────────────────────
echo -e "${BLUE}[1/6] Verificando herramientas...${NC}"

check_tool() {
    local tool=$1
    local min_version=${2:-""}
    if command -v "$tool" &>/dev/null; then
        local version
        version=$("$tool" --version 2>&1 | head -1 || true)
        OK "$tool: $version"
    else
        FAIL "$tool no encontrado. Instalar y reintentar."
    fi
}

check_tool "aws"
check_tool "terraform"
check_tool "python3"
check_tool "docker"
check_tool "jq"

echo ""

# ── 2. Credenciales AWS ────────────────────────────────────────────────────────
echo -e "${BLUE}[2/6] Verificando credenciales AWS...${NC}"

IDENTITY=$(aws sts get-caller-identity --output json 2>&1) || {
    FAIL "Credenciales AWS no configuradas o inválidas."
    FAIL "Configurar con: aws configure"
    echo ""
    echo -e "${RED}  No se puede continuar sin credenciales AWS.${NC}"
    exit 1
}

ACCOUNT_ID=$(echo "$IDENTITY" | jq -r '.Account')
USER_ARN=$(echo "$IDENTITY" | jq -r '.Arn')

OK "Account ID : $ACCOUNT_ID"
OK "User ARN   : $USER_ARN"
echo ""

# ── 3. Región AWS ─────────────────────────────────────────────────────────────
echo -e "${BLUE}[3/6] Verificando región AWS...${NC}"

CONFIGURED_REGION=$(aws configure get region 2>/dev/null || echo "not-set")
TARGET_REGION="us-east-1"

if [ "$CONFIGURED_REGION" = "$TARGET_REGION" ]; then
    OK "Región: $CONFIGURED_REGION (correcto)"
else
    WARN "Región configurada: '$CONFIGURED_REGION' — el stack usa us-east-1"
    WARN "Configurar con: aws configure set region us-east-1"
    WARN "O usar: export AWS_DEFAULT_REGION=us-east-1"
fi
echo ""

# ── 4. Versión de Terraform ────────────────────────────────────────────────────
echo -e "${BLUE}[4/6] Verificando Terraform...${NC}"

TF_VERSION=$(terraform version -json 2>/dev/null | jq -r '.terraform_version' 2>/dev/null || echo "unknown")
TF_REQUIRED="1.7.0"

if [ "$TF_VERSION" != "unknown" ]; then
    # Comparación de versiones usando sort -V
    if printf '%s\n' "$TF_REQUIRED" "$TF_VERSION" | sort -V -C 2>/dev/null; then
        OK "Terraform: $TF_VERSION (>= $TF_REQUIRED requerido)"
    else
        FAIL "Terraform $TF_VERSION < $TF_REQUIRED requerido. Actualizar desde: https://developer.hashicorp.com/terraform/install"
    fi
else
    WARN "No se pudo verificar la versión de Terraform."
fi
echo ""

# ── 5. Archivo de variables Terraform ─────────────────────────────────────────
echo -e "${BLUE}[5/6] Verificando configuración de Terraform...${NC}"

TFVARS_FILE="${PROJECT_ROOT}/terraform/terraform.tfvars"
TFVARS_EXAMPLE="${PROJECT_ROOT}/terraform/terraform.tfvars.example"

if [ -f "$TFVARS_FILE" ]; then
    OK "terraform.tfvars encontrado"

    # Verificar que se completaron los valores obligatorios
    if grep -q "<TU_IP>" "$TFVARS_FILE" 2>/dev/null; then
        FAIL "your_ip_cidr no configurado en terraform.tfvars (aún tiene el placeholder)"
        FAIL "Obtener tu IP con: curl ifconfig.me"
    else
        OK "your_ip_cidr parece configurado"
    fi

    if grep -q "ssh-rsa AAAA" "$TFVARS_FILE" 2>/dev/null; then
        OK "ssh_public_key parece configurado"
    elif grep -q "ssh_public_key" "$TFVARS_FILE" 2>/dev/null; then
        WARN "ssh_public_key presente en tfvars - verificar que tenga tu clave real"
        WARN "Generar con: ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa"
    else
        FAIL "ssh_public_key no encontrado en terraform.tfvars"
    fi
else
    FAIL "terraform.tfvars no encontrado."
    FAIL "Copiar: cp terraform/terraform.tfvars.example terraform/terraform.tfvars"
    FAIL "Luego completar: your_ip_cidr y ssh_public_key"
fi
echo ""

# ── 6. Permisos IAM (verificar servicios necesarios) ──────────────────────────
echo -e "${BLUE}[6/6] Verificando permisos IAM básicos...${NC}"

check_permission() {
    local service=$1
    local command=$2
    local args=${3:-""}

    if aws "$service" $command $args &>/dev/null; then
        OK "Permiso $service:$command"
    else
        WARN "No se pudo verificar permiso $service:$command (puede ser normal según el rol)"
    fi
}

check_permission "s3" "ls" ""
check_permission "glue" "list-jobs" "--region us-east-1"
check_permission "lakeformation" "get-data-lake-settings" "--region us-east-1"
check_permission "ec2" "describe-vpcs" "--region us-east-1"

# Verificar Lake Formation específicamente
LF_SETTINGS=$(aws lakeformation get-data-lake-settings --region us-east-1 2>&1) || true
if echo "$LF_SETTINGS" | grep -q "DataLakeAdmins\|DataLakeSettings" 2>/dev/null; then
    CURRENT_ADMINS=$(echo "$LF_SETTINGS" | jq -r '.DataLakeSettings.DataLakeAdmins[].DataLakePrincipalIdentifier' 2>/dev/null || echo "ninguno")
    OK "Lake Formation accesible. Admins actuales: ${CURRENT_ADMINS:-ninguno}"
else
    WARN "Lake Formation: no se pudo leer configuración. Tu ARN debe quedar como admin post-apply."
fi

echo ""

if [ "$ERRORS" -gt 0 ]; then
    echo -e "${RED}============================================================${NC}"
    echo -e "${RED}  ✗ $ERRORS error(s) encontrado(s). Corregir antes de continuar.${NC}"
    echo -e "${RED}============================================================${NC}"
    exit 1
else
    echo -e "${GREEN}============================================================${NC}"
    echo -e "${GREEN}  ✓ Todos los checks pasaron. Listo para desplegar.${NC}"
    echo -e "${GREEN}============================================================${NC}"
    echo ""
    echo "  Próximos pasos:"
    echo "    cd terraform"
    echo "    terraform init"
    echo "    terraform plan -out=demo.tfplan"
    echo "    terraform apply demo.tfplan"
fi
echo ""
