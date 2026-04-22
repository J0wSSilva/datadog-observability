#!/bin/bash
# ============================================================
# Fix: Habilitar stub_status no Nginx para Datadog Agent
# Executar na instância: web-server-01
# ============================================================

set -euo pipefail

echo "🔧 Criando configuração stub_status para o Datadog..."

# Criar config do stub_status
cat > /etc/nginx/conf.d/datadog-status.conf << 'EOF'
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
EOF

echo "🔍 Testando configuração do Nginx..."
nginx -t

echo "🔄 Recarregando Nginx..."
systemctl reload nginx

echo "✅ Testando endpoint..."
sleep 1
curl -s http://localhost:81/nginx_status

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "✅ stub_status habilitado na porta 81!"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
