#!/bin/bash
# ============================================================
# Script: Instalar Datadog Agent 7 em instâncias EC2 Ubuntu
# Fase 02 — Monitoramento EC2
#
# USO: Execute em CADA instância EC2 via SSH
#   scp install-agent.sh ec2-user@<IP>:~/
#   ssh ec2-user@<IP> "chmod +x install-agent.sh && sudo ./install-agent.sh <HOSTNAME>"
#
# HOSTNAMES:
#   cache-server-01
#   app-server-01
#   api-server-01
#   web-server-01
# ============================================================

set -euo pipefail

# ── Configurações ─────────────────────────────────────────
DD_API_KEY="${DD_API_KEY:?Erro: Variável DD_API_KEY não definida. Export antes de rodar.}"
DD_SITE="us5.datadoghq.com"
HOSTNAME="${1:?Erro: Informe o hostname. Ex: ./install-agent.sh api-server-01}"

# Determinar o service baseado no hostname
case "${HOSTNAME}" in
  cache-server-01)
    SERVICE="cache-redis"
    EXTRA_TAGS="role:cache,db_engine:redis"
    ;;
  app-server-01)
    SERVICE="app-service"
    EXTRA_TAGS="role:application"
    ;;
  api-server-01)
    SERVICE="api-service"
    EXTRA_TAGS="role:api,framework:django"
    ;;
  web-server-01)
    SERVICE="web-service"
    EXTRA_TAGS="role:web,framework:frontend"
    ;;
  *)
    SERVICE="unknown"
    EXTRA_TAGS="role:unknown"
    ;;
esac

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "🐕 Instalando Datadog Agent 7"
echo "   Host:    ${HOSTNAME}"
echo "   Service: ${SERVICE}"
echo "   Site:    ${DD_SITE}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# ── 1. Instalar o Agent ───────────────────────────────────
echo ""
echo "📦 [1/5] Instalando Datadog Agent..."
DD_API_KEY="${DD_API_KEY}" \
DD_SITE="${DD_SITE}" \
DD_HOST_TAGS="env:production,service:${SERVICE},team:platform,project:portfolio,${EXTRA_TAGS}" \
bash -c "$(curl -L https://s3.amazonaws.com/dd-agent/scripts/install_script_agent7.sh)"

# ── 2. Configurar datadog.yaml ────────────────────────────
echo ""
echo "⚙️  [2/5] Configurando datadog.yaml..."
cat > /etc/datadog-agent/datadog.yaml << EOF
## Datadog Agent Configuration
## Host: ${HOSTNAME}
## Gerado em: $(date -u +"%Y-%m-%dT%H:%M:%SZ")

api_key: ${DD_API_KEY}
site: ${DD_SITE}

hostname: ${HOSTNAME}

tags:
  - env:production
  - service:${SERVICE}
  - team:platform
  - project:portfolio
  - ${EXTRA_TAGS}

# Logs
logs_enabled: true

# APM (Application Performance Monitoring)
apm_config:
  enabled: true

# Process Monitoring
process_config:
  process_collection:
    enabled: true

# Network Performance Monitoring (opcional)
# network_config:
#   enabled: true
EOF

# ── 3. Configurar coleta de logs do sistema ───────────────
echo ""
echo "📝 [3/5] Configurando coleta de logs..."
mkdir -p /etc/datadog-agent/conf.d/syslog.d/
cat > /etc/datadog-agent/conf.d/syslog.d/conf.yaml << EOF
logs:
  - type: file
    path: /var/log/syslog
    service: ${SERVICE}
    source: syslog
    tags:
      - env:production
      - team:platform
EOF

# Permissão para o Agent ler logs
usermod -aG adm dd-agent 2>/dev/null || true
usermod -aG syslog dd-agent 2>/dev/null || true

# ── 4. Configurações específicas por serviço ──────────────
echo ""
echo "🔧 [4/5] Configurações específicas para ${SERVICE}..."

case "${HOSTNAME}" in
  cache-server-01)
    echo "   → Configurando Redis check..."
    mkdir -p /etc/datadog-agent/conf.d/redisdb.d/
    cat > /etc/datadog-agent/conf.d/redisdb.d/conf.yaml << EOF
init_config:

instances:
  - host: localhost
    port: 6379
    password: "${REDIS_PASSWORD:-}"
    tags:
      - env:production
      - service:cache-redis
      - team:platform
EOF
    ;;

  api-server-01)
    echo "   → Configurando logs do Django..."
    mkdir -p /etc/datadog-agent/conf.d/django.d/
    cat > /etc/datadog-agent/conf.d/django.d/conf.yaml << EOF
logs:
  - type: file
    path: /var/log/app/*.log
    service: api-service
    source: python
    tags:
      - env:production
      - team:backend
      - framework:django
EOF
    ;;

  web-server-01)
    echo "   → Configurando Nginx stub_status + check + logs..."

    # Habilitar stub_status numa porta dedicada (não conflita com o site)
    cat > /etc/nginx/conf.d/datadog-status.conf << 'NGINXEOF'
server {
    listen 81;
    server_name localhost;
    access_log off;

    location /nginx_status {
        stub_status;
        allow 127.0.0.1;
        allow ::1;
        deny all;
    }
}
NGINXEOF

    echo "   → Testando config do Nginx..."
    nginx -t
    echo "   → Recarregando Nginx..."
    systemctl reload nginx

    mkdir -p /etc/datadog-agent/conf.d/nginx.d/
    cat > /etc/datadog-agent/conf.d/nginx.d/conf.yaml << EOF
init_config:

instances:
  - nginx_status_url: http://localhost:81/nginx_status

logs:
  - type: file
    path: /var/log/nginx/access.log
    service: web-service
    source: nginx
  - type: file
    path: /var/log/nginx/error.log
    service: web-service
    source: nginx
EOF
    ;;

  app-server-01)
    echo "   → Configurando logs da aplicação..."
    mkdir -p /etc/datadog-agent/conf.d/app.d/
    cat > /etc/datadog-agent/conf.d/app.d/conf.yaml << EOF
logs:
  - type: file
    path: /var/log/app/*.log
    service: app-service
    source: python
    tags:
      - env:production
      - team:backend
EOF
    ;;
esac

# ── 5. Reiniciar e validar ────────────────────────────────
echo ""
echo "🔄 [5/5] Reiniciando Agent..."
systemctl restart datadog-agent
sleep 5

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "✅ Datadog Agent instalado em ${HOSTNAME}!"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Status do Agent
echo "📊 Status do Agent:"
datadog-agent status 2>&1 | head -20

echo ""
echo "📊 Checks rodando:"
datadog-agent status 2>&1 | grep -A 2 "Running Checks" || true

echo ""
echo "🔗 Verifique no Datadog UI em ~2 min:"
echo "   https://us5.datadoghq.com/infrastructure?host=${HOSTNAME}"
