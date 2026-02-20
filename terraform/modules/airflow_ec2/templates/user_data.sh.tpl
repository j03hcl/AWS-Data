#!/bin/bash
set -euo pipefail
exec > >(tee /var/log/airflow-init.log) 2>&1

echo "========================================="
echo " Airflow Bootstrap - $(date -u)"
echo " Proyecto: ${project_name}"
echo " Región:   ${aws_region}"
echo " Airflow:  ${airflow_version}"
echo "========================================="

# ── 1. Actualizar sistema ──────────────────────────────────────────────────────
echo "[1/10] Actualizando paquetes del sistema..."
dnf update -y --quiet

# ── 2. Crear swap de 2GB (t2.micro = 1GB RAM; swap evita OOM en Docker) ───────
echo "[2/10] Creando swap de 2GB..."
if [ ! -f /swapfile ]; then
  dd if=/dev/zero of=/swapfile bs=128M count=16
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo '/swapfile swap swap defaults 0 0' >> /etc/fstab
  echo "  Swap activo: $(free -h | grep Swap)"
else
  echo "  Swap ya existe, omitiendo."
fi

# ── 3. Instalar Docker ────────────────────────────────────────────────────────
echo "[3/10] Instalando Docker..."
dnf install -y docker git
systemctl enable docker
systemctl start docker
usermod -aG docker ec2-user
usermod -aG docker root

# ── 4. Instalar Docker Compose v2 ─────────────────────────────────────────────
echo "[4/10] Instalando Docker Compose v2..."
COMPOSE_VERSION="v2.24.6"
COMPOSE_URL="https://github.com/docker/compose/releases/download/$${COMPOSE_VERSION}/docker-compose-linux-x86_64"
mkdir -p /usr/local/lib/docker/cli-plugins
curl -fsSL "$COMPOSE_URL" -o /usr/local/lib/docker/cli-plugins/docker-compose
chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
docker compose version

# ── 5. Instalar AWS CLI v2 (ya viene en AL2023, verificar) ───────────────────
echo "[5/10] Verificando AWS CLI..."
aws --version

# ── 6. Crear estructura de directorios de Airflow ─────────────────────────────
echo "[6/10] Creando directorios de Airflow..."
mkdir -p /opt/airflow/{dags,logs,plugins,config,data}
chown -R 50000:0 /opt/airflow
chmod -R 755 /opt/airflow

# ── 7. Descargar docker-compose.yml y DAGs desde S3 ──────────────────────────
echo "[7/10] Descargando configuración de Airflow desde S3..."
AIRFLOW_BUCKET="${airflow_bucket}"
AWS_REGION="${aws_region}"

# Intentar con reintentos (S3 puede tardar en estar disponible)
MAX_RETRIES=5
RETRY=0
until aws s3 cp "s3://$${AIRFLOW_BUCKET}/docker-compose.yml" /opt/airflow/docker-compose.yml \
      --region "$AWS_REGION" 2>/dev/null || [ $RETRY -eq $MAX_RETRIES ]; do
  echo "  Intento $${RETRY}/$${MAX_RETRIES}: esperando S3..."
  sleep 15
  RETRY=$((RETRY + 1))
done

if [ ! -f /opt/airflow/docker-compose.yml ]; then
  echo "ADVERTENCIA: No se encontró docker-compose.yml en S3."
  echo "  Subir con: aws s3 cp airflow/docker-compose.yml s3://$${AIRFLOW_BUCKET}/"
  # Crear un docker-compose mínimo de fallback
  cat > /opt/airflow/docker-compose.yml << 'COMPOSE_FALLBACK'
# Subir el docker-compose.yml correcto con:
# aws s3 cp airflow/docker-compose.yml s3://BUCKET/
# Luego en la EC2: aws s3 sync s3://BUCKET/ /opt/airflow/ && docker compose up -d
COMPOSE_FALLBACK
fi

# Sincronizar DAGs desde S3
aws s3 sync "s3://$${AIRFLOW_BUCKET}/dags/" /opt/airflow/dags/ \
  --region "$AWS_REGION" 2>/dev/null || echo "ADVERTENCIA: No se encontraron DAGs en S3."

# ── 8. Configurar variables de entorno de Airflow ─────────────────────────────
echo "[8/10] Configurando variables de entorno..."
cat > /opt/airflow/.env << EOF
AIRFLOW_UID=50000
AIRFLOW_GID=0
AIRFLOW__CORE__EXECUTOR=LocalExecutor
AIRFLOW__CORE__LOAD_EXAMPLES=False
AIRFLOW__CORE__DAGS_ARE_PAUSED_AT_CREATION=True
AIRFLOW__CORE__SQL_ALCHEMY_POOL_SIZE=2
AIRFLOW__SCHEDULER__MAX_THREADS=2
AIRFLOW__WEBSERVER__WORKERS=2
AIRFLOW__WEBSERVER__SECRET_KEY=$(python3 -c "import secrets; print(secrets.token_hex(32))")
AWS_DEFAULT_REGION=${aws_region}
AIRFLOW_WWW_USER_CREATE=True
AIRFLOW_WWW_USER_USERNAME=admin
AIRFLOW_WWW_USER_PASSWORD=admin
AIRFLOW_WWW_USER_ROLE=Admin
AIRFLOW_WWW_USER_EMAIL=admin@demo.local
EOF

chown ec2-user:ec2-user /opt/airflow/.env
chmod 600 /opt/airflow/.env

# ── 9. Iniciar Airflow con Docker Compose ─────────────────────────────────────
echo "[9/10] Iniciando Airflow..."
cd /opt/airflow

if [ -f docker-compose.yml ]; then
  # Inicializar base de datos de Airflow
  docker compose --env-file .env run --rm airflow-init || true
  sleep 10

  # Iniciar todos los servicios
  docker compose --env-file .env up -d || echo "ADVERTENCIA: docker compose up falló. Revisar logs con 'docker compose logs'."
else
  echo "ADVERTENCIA: docker-compose.yml no encontrado. Airflow no iniciado."
fi

# ── 10. Configurar sync automático de DAGs (cada 5 minutos) ──────────────────
echo "[10/10] Configurando sincronización automática de DAGs..."
cat >> /etc/crontab << EOF

# Sync DAGs desde S3 cada 5 minutos
*/5 * * * * ec2-user aws s3 sync s3://${airflow_bucket}/dags/ /opt/airflow/dags/ --region ${aws_region} >> /var/log/dags-sync.log 2>&1
EOF

# ── 10b. Setear Airflow Variables automáticamente ────────────────────────────
echo "[10b] Esperando que Airflow esté listo para configurar variables..."
MAX_WAIT=30
WAITED=0
until docker compose --env-file /opt/airflow/.env -f /opt/airflow/docker-compose.yml exec -T airflow-webserver airflow variables list >/dev/null 2>&1; do
  if [ "$WAITED" -ge "$MAX_WAIT" ]; then
    echo "ADVERTENCIA: Airflow no respondió en $${MAX_WAIT} intentos. Variables no seteadas."
    break
  fi
  sleep 10
  WAITED=$((WAITED + 1))
done

if docker compose --env-file /opt/airflow/.env -f /opt/airflow/docker-compose.yml exec -T airflow-webserver airflow variables list >/dev/null 2>&1; then
  docker compose --env-file /opt/airflow/.env -f /opt/airflow/docker-compose.yml exec -T airflow-webserver \
    airflow variables set raw_bucket_name           "${raw_bucket_name}"
  docker compose --env-file /opt/airflow/.env -f /opt/airflow/docker-compose.yml exec -T airflow-webserver \
    airflow variables set raw_crawler_name          "${raw_crawler_name}"
  docker compose --env-file /opt/airflow/.env -f /opt/airflow/docker-compose.yml exec -T airflow-webserver \
    airflow variables set silver_crawler_name       "${silver_crawler_name}"
  docker compose --env-file /opt/airflow/.env -f /opt/airflow/docker-compose.yml exec -T airflow-webserver \
    airflow variables set gold_crawler_name         "${gold_crawler_name}"
  docker compose --env-file /opt/airflow/.env -f /opt/airflow/docker-compose.yml exec -T airflow-webserver \
    airflow variables set bronze_to_silver_job_name "${bronze_to_silver_job_name}"
  docker compose --env-file /opt/airflow/.env -f /opt/airflow/docker-compose.yml exec -T airflow-webserver \
    airflow variables set silver_to_gold_job_name   "${silver_to_gold_job_name}"
  docker compose --env-file /opt/airflow/.env -f /opt/airflow/docker-compose.yml exec -T airflow-webserver \
    airflow variables set redshift_loader_job_name  "${redshift_loader_job_name}"
  docker compose --env-file /opt/airflow/.env -f /opt/airflow/docker-compose.yml exec -T airflow-webserver \
    airflow variables set aws_region                "${aws_region}"
  echo "  Variables de Airflow configuradas correctamente."
fi

echo ""
echo "========================================="
echo " Bootstrap completado: $(date -u)"
echo " Airflow UI: http://$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4):8080"
echo " Usuario: admin | Password: admin"
echo " Logs: /var/log/airflow-init.log"
echo "========================================="
