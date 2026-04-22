#!/bin/bash
# ============================================================
# Script: Criar IAM Role para integração Datadog
# Fase 01 — Fundação
# ============================================================

set -euo pipefail

EXTERNAL_ID="<YOUR_EXTERNAL_ID>"
ROLE_NAME="DatadogIntegrationRole"
DATADOG_AWS_ACCOUNT="464622532012"

echo "🔧 Criando trust policy..."
cat > /tmp/datadog-trust-policy.json << EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "AWS": "arn:aws:iam::${DATADOG_AWS_ACCOUNT}:root"
      },
      "Action": "sts:AssumeRole",
      "Condition": {
        "StringEquals": {
          "sts:ExternalId": "${EXTERNAL_ID}"
        }
      }
    }
  ]
}
EOF

echo "🔧 Criando IAM Role: ${ROLE_NAME}..."
aws iam create-role \
  --role-name "${ROLE_NAME}" \
  --assume-role-policy-document file:///tmp/datadog-trust-policy.json \
  --description "Role para integração Datadog - monitoramento read-only" \
  --tags Key=env,Value=production Key=service,Value=datadog-integration Key=team,Value=platform

echo "🔧 Anexando política ReadOnlyAccess..."
aws iam attach-role-policy \
  --role-name "${ROLE_NAME}" \
  --policy-arn arn:aws:iam::aws:policy/ReadOnlyAccess

echo "🔧 Anexando política SecurityAudit..."
aws iam attach-role-policy \
  --role-name "${ROLE_NAME}" \
  --policy-arn arn:aws:iam::aws:policy/SecurityAudit

# Obter o ARN da Role
ROLE_ARN=$(aws iam get-role --role-name "${ROLE_NAME}" --query 'Role.Arn' --output text)

echo ""
echo "✅ Role criada com sucesso!"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "📋 Role ARN: ${ROLE_ARN}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "👉 Próximo passo: Cole esse Role ARN na tela de integração AWS do Datadog"

# Limpar arquivo temporário
rm -f /tmp/datadog-trust-policy.json
