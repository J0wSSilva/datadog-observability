# Fase 01 — A fundação: conta Datadog + integração AWS

> *"Antes de instalar qualquer Agent, plantar qualquer tag ou desenhar qualquer dashboard, precisamos de uma coisa: uma ponte confiável entre a AWS e o Datadog."*

⏱️ **Tempo real:** 30–45 minutos · 👤 **Por:** [Jonathan Santos Silva](https://www.linkedin.com/in/jhowsantos1999/) · 📦 **Dependências:** nenhuma

---

## 🎯 Por que começar por aqui

Essa fase não coleta métrica nenhuma — e é justamente isso que a torna importante. É onde definimos as **regras do jogo**:

- Qual conta Datadog estamos usando (site, API keys, permissões)
- Como a AWS vai falar com o Datadog (IAM Role com External ID — não vamos usar Access Keys, isso é 2015)
- Quais serviços AWS vão ser monitorados (e, mais importante, **quais não vão**)

Errar aqui custa caro depois: migrar de site do Datadog no meio do projeto é doloroso, e IAM Role mal configurada gera buracos de segurança silenciosos.

## 📖 Nesta fase

1. [Ativar conta Datadog Student](#1-ativar-conta-datadog-student)
2. [Obter API Key e APP Key](#2-obter-api-key-e-app-key)
3. [Criar IAM Role na AWS](#3-criar-iam-role-na-aws)
4. [Configurar integração AWS no Datadog](#4-configurar-integração-aws-no-datadog)
5. [Validação](#5-validação)
6. [Checklist](#6-checklist)

---

## 1. Ativar conta Datadog Student

1. Acesse [https://www.datadoghq.com/student/](https://www.datadoghq.com/student/)
2. Preencha com seu e-mail institucional (`.edu` ou equivalente)
3. Após ativação, anote o **site** da sua conta:

| Site         | URL                 |
| ------------ | ------------------- |
| US1 (padrão) | `datadoghq.com`     |
| US3          | `us3.datadoghq.com` |
| US5          | `us5.datadoghq.com` |
| EU1          | `datadoghq.eu`      |

> ⚠️ O site é importante — todas as configurações de Agent e CI usam esse valor.

---

## 2. Obter API Key e APP Key

### API Key (usada pelo Agent para enviar dados)

1. No Datadog, vá em **Organization Settings → API Keys**
2. Clique em **New Key**
3. Nome sugerido: `datadog-agent-production`
4. Copie e guarde em local seguro (ex: AWS Secrets Manager, 1Password, ou variável de ambiente protegida)

### APP Key (usada para criar recursos via API/Terraform)

1. Em **Organization Settings → Application Keys**
2. Clique em **New Key**
3. Nome sugerido: `terraform-datadog`
4. Copie e guarde em local seguro

> 🔒 **Segurança:** Nunca commite essas chaves em repositórios. Use secrets managers ou variáveis de ambiente.

### Exportar como variáveis de ambiente (para uso local)

```bash
# Adicione ao seu ~/.bashrc ou ~/.zshrc (NÃO commite isso)
export DD_API_KEY="sua-api-key-aqui"
export DD_APP_KEY="sua-app-key-aqui"
export DD_SITE="datadoghq.com"  # ajuste conforme seu site
```

```bash
# Recarregue o shell
source ~/.bashrc
```

### Validar as chaves

```bash
# Testar a API Key
curl -X GET "https://api.${DD_SITE}/api/v1/validate" \
  -H "DD-API-KEY: ${DD_API_KEY}" | jq .

# Resposta esperada:
# { "valid": true }
```

---

## 3. Criar IAM Role na AWS

A integração AWS do Datadog usa uma **IAM Role com trust policy** (mais seguro que access keys).

### 3.1 Via Console AWS (manual)

1. Acesse **IAM → Roles → Create Role**
2. Selecione **Another AWS account**
3. Informe o Account ID do Datadog: `464622532012`
4. Marque **Require external ID**
5. O External ID será fornecido pelo Datadog na tela de integração (passo 4)
6. Anexe a política **ReadOnlyAccess** (AWS Managed Policy)
   - ARN: `arn:aws:iam::aws:policy/ReadOnlyAccess`
7. Nome da Role: `DatadogIntegrationRole`
8. Anote o **Role ARN**: `arn:aws:iam::<SEU_ACCOUNT_ID>:role/DatadogIntegrationRole`

### 3.2 Via AWS CLI (recomendado)

```bash
# 1. Obtenha o External ID do Datadog (será mostrado na tela de integração)
EXTERNAL_ID="seu-external-id-do-datadog"

# 2. Crie o arquivo de trust policy
cat > datadog-trust-policy.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "AWS": "arn:aws:iam::464622532012:root"
      },
      "Action": "sts:AssumeRole",
      "Condition": {
        "StringEquals": {
          "sts:ExternalId": "EXTERNAL_ID_PLACEHOLDER"
        }
      }
    }
  ]
}
EOF

# Substitua o placeholder pelo External ID real
sed -i "s/EXTERNAL_ID_PLACEHOLDER/${EXTERNAL_ID}/" datadog-trust-policy.json

# 3. Crie a Role
aws iam create-role \
  --role-name DatadogIntegrationRole \
  --assume-role-policy-document file://datadog-trust-policy.json \
  --description "Role para integração Datadog - monitoramento read-only"

# 4. Anexe a política ReadOnlyAccess
aws iam attach-role-policy \
  --role-name DatadogIntegrationRole \
  --policy-arn arn:aws:iam::aws:policy/ReadOnlyAccess

# 5. (Opcional) Política adicional para Resource Collection
aws iam attach-role-policy \
  --role-name DatadogIntegrationRole \
  --policy-arn arn:aws:iam::aws:policy/SecurityAudit
```

### 3.3 Via Terraform (avançado)

```hcl
# terraform/aws-iam-datadog.tf

variable "datadog_external_id" {
  description = "External ID fornecido pelo Datadog"
  type        = string
  sensitive   = true
}

data "aws_iam_policy_document" "datadog_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::464622532012:root"]
    }
    condition {
      test     = "StringEquals"
      variable = "sts:ExternalId"
      values   = [var.datadog_external_id]
    }
  }
}

resource "aws_iam_role" "datadog" {
  name               = "DatadogIntegrationRole"
  assume_role_policy = data.aws_iam_policy_document.datadog_trust.json
  description        = "Role para integração Datadog - monitoramento read-only"

  tags = {
    env     = "production"
    service = "datadog-integration"
    team    = "platform"
  }
}

resource "aws_iam_role_policy_attachment" "readonly" {
  role       = aws_iam_role.datadog.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role_policy_attachment" "security_audit" {
  role       = aws_iam_role.datadog.name
  policy_arn = "arn:aws:iam::aws:policy/SecurityAudit"
}

output "datadog_role_arn" {
  value = aws_iam_role.datadog.arn
}
```

---

## 4. Configurar integração AWS no Datadog

1. No Datadog, vá em **Integrations → AWS**
2. Clique em **Add AWS Account**
3. Selecione **Role Delegation** (recomendado)
4. Copie o **External ID** gerado (use no passo 3 acima)
5. Cole o **Role ARN** que você criou: `arn:aws:iam::<ACCOUNT_ID>:role/DatadogIntegrationRole`
6. Em **Limit metric collection**, habilite os namespaces necessários:

### Namespaces obrigatórios

| Namespace                        | Para quê                   |
| -------------------------------- | -------------------------- |
| `AWS/EC2`                        | Métricas de instâncias EC2 |
| `AWS/RDS`                        | Métricas de bancos RDS     |
| `AWS/ELB` / `AWS/ApplicationELB` | Load Balancers (se usar)   |
| `AWS/CloudWatch`                 | Base de métricas           |

7. Clique em **Install Integration**

---

## 5. Validação

### Verificar se a integração AWS está funcionando

```bash
# Via API: listar hosts AWS detectados
curl -X GET "https://api.${DD_SITE}/api/v1/hosts?filter=aws" \
  -H "DD-API-KEY: ${DD_API_KEY}" \
  -H "DD-APPLICATION-KEY: ${DD_APP_KEY}" | jq '.host_list[] | {name, apps, sources}'
```

### No Datadog UI

1. Vá em **Infrastructure → Host Map**
2. Filtre por `source:aws`
3. Você deve ver suas instâncias EC2 aparecendo (pode levar 5–10 min)

### Verificar métricas AWS

1. Vá em **Metrics → Explorer**
2. Busque por `aws.ec2.cpuutilization`
3. Se aparecerem dados, a integração está funcionando ✅

---

## 6. Checklist

- [ ] Conta Datadog Student ativada
- [ ] Site da conta anotado (ex: `datadoghq.com`)
- [ ] API Key gerada e armazenada com segurança
- [ ] APP Key gerada e armazenada com segurança
- [ ] Variáveis `DD_API_KEY`, `DD_APP_KEY` e `DD_SITE` configuradas
- [ ] API Key validada com `curl` (resposta `"valid": true`)
- [ ] IAM Role `DatadogIntegrationRole` criada na AWS
- [ ] Integração AWS configurada no Datadog
- [ ] Namespaces EC2 e RDS habilitados
- [ ] Hosts AWS visíveis no Host Map do Datadog

---

## 🔗 Referências

- [Datadog AWS Integration Guide](https://docs.datadoghq.com/integrations/amazon_web_services/)
- [AWS IAM Role Setup](https://docs.datadoghq.com/integrations/amazon_web_services/#setup)
- [Datadog API — Validate Key](https://docs.datadoghq.com/api/latest/authentication/#validate-api-key)

---

## ➡️ E agora?

Com a fundação de pé, o próximo passo é colocar **olhos dentro das máquinas**. A Fase 02 instala o Agent nas EC2, captura logs, ativa APM e desenha os primeiros monitores.

👉 **[Fase 02 — Colocando olhos nas EC2](../fase-02-ec2/README.md)**
