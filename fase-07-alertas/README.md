# Fase 07 — Alertas que resolvem (e não acordam ninguém à toa)

> *"O pior alerta não é o falso positivo. É o verdadeiro positivo que virou ruído porque você teve mil falsos antes."*

⏱️ **Tempo real:** 30 minutos · 👤 **Por:** [Jonathan Santos Silva](https://www.linkedin.com/in/jhowsantos1999/) · 📦 **Depende de:** [Fase 06](../fase-06-dashboard/README.md) ✅

---

## 🎯 Alerta bom é alerta acionável

Todo lugar que passei tinha o mesmo problema: **fadiga de alertas**. O Slack de `#alerts` com 400 mensagens por dia, ninguém olhando mais, e aí o alerta que importava escapava.

A cura não é desligar alertas — é **desenhá-los melhor**. Um bom alerta tem 5 coisas:

1. **Um título que diz o que está ruim** (não "CPU Alta" — "API p95 acima de 800ms")
2. **O impacto concreto no negócio** (não "métrica elevada" — "usuários não conseguem fazer checkout")
3. **Um runbook com os 3 primeiros passos** (não "investigar" — "verificar logs em X, checar fila em Y, reiniciar serviço Z se necessário")
4. **O grupo certo notificado** (não `@all` — `@platform-team` para infra, `@frontend` para JS)
5. **Um `evaluation_delay` pensado** (métricas de CloudWatch chegam com 15 min de atraso — alerta sem delay vira `no data` infinito)

Nesta fase fechamos o ciclo: **monitores** das fases anteriores ganham runbooks acionáveis, canais de notificação são configurados (Slack, e-mail, PagerDuty opcional) e aplicamos as boas práticas que separam um alerta útil do barulho.

> 🚨 **Regra pessoal:** se eu não consigo escrever os 3 primeiros passos do runbook na hora de criar o monitor, significa que eu não sei o que estou monitorando. Aí eu volto e repenso a métrica.

## 📖 Nesta fase

1. [Configurar canais de notificação](#1-configurar-canais-de-notificação)
2. [Padrão de mensagens de alerta](#2-padrão-de-mensagens-de-alerta)
3. [Boas práticas para evitar fadiga de alertas](#3-boas-práticas-para-evitar-fadiga-de-alertas)
4. [Evaluation Delay por tipo de métrica](#4-evaluation-delay-por-tipo-de-métrica)
5. [Organização de monitores com tags](#5-organização-de-monitores-com-tags)
6. [Downtimes (silenciar alertas planejados)](#6-downtimes-silenciar-alertas-planejados)
7. [Composite Monitors (alertas compostos)](#7-composite-monitors-alertas-compostos)
8. [Checklist final do projeto](#8-checklist-final-do-projeto)

---

## 1. Configurar canais de notificação

### 1.1 Slack

1. No Datadog, vá em **Integrations → Slack**
2. Clique em **Connect Slack Account**
3. Autorize o Datadog no seu workspace Slack
4. Configure canais padrão:

| Canal Slack        | Uso                                          |
| ------------------ | -------------------------------------------- |
| `#alerts-critical` | Alertas CRITICAL (requer ação imediata)      |
| `#alerts-warning`  | Alertas WARNING (investigar quando possível) |
| `#alerts-ci`       | Alertas de CI/CD                             |
| `#monitoring-info` | Recuperações e informações                   |

5. Nos monitores, use a sintaxe:

```
@slack-alerts-critical   → para alertas críticos
@slack-alerts-warning    → para warnings
@slack-alerts-ci         → para CI/CD
```

### 1.2 Email

```
@contato.b.info@gmail.com
@contato.b.info@gmail.com
```

### 1.3 Microsoft Teams (se aplicável)

1. **Integrations → Microsoft Teams**
2. Instalar o bot do Datadog no Teams
3. Configurar o canal e usar `@teams-nome-do-canal`

### 1.4 PagerDuty (para produção real)

1. **Integrations → PagerDuty**
2. Usar `@pagerduty-nome-do-servico` nos monitores critical

---

## 2. Padrão de mensagens de alerta

> ⚠️ **Regra:** Todo monitor DEVE ter uma mensagem clara com: o que significa, qual o impacto, e como remediar.

### Template padrão

```markdown
{{#is_alert}}
🚨 **CRITICAL: {{monitor_name}}**

**O que está acontecendo:**
<descrição clara do problema>

**Impacto:**
<qual o impacto para o usuário/negócio>

**Ação imediata:**

1. <passo 1>
2. <passo 2>
3. <passo 3>

**Runbook:** <link-para-runbook-detalhado>
**Dashboard:** <link-para-dashboard-relevante>

@slack-alerts-critical
{{/is_alert}}

{{#is_warning}}
⚠️ **WARNING: {{monitor_name}}**

**O que está acontecendo:**
<descrição do warning>

**Ação:**
<o que investigar>

@slack-alerts-warning
{{/is_warning}}

{{#is_recovery}}
✅ **RECUPERADO: {{monitor_name}}**

O alerta foi resolvido automaticamente.

@slack-monitoring-info
{{/is_recovery}}

{{#is_no_data}}
❓ **SEM DADOS: {{monitor_name}}**

O monitor não está recebendo dados. Verifique se o Agent está rodando.

@slack-alerts-critical
{{/is_no_data}}
```

### Exemplo aplicado: Monitor de CPU

```markdown
{{#is_alert}}
🚨 **CRITICAL: CPU acima de 90% em {{host.name}}**

**O que está acontecendo:**
A utilização de CPU do host {{host.name}} ultrapassou 90% nos últimos 5 minutos.

**Impacto:**
Requisições podem ficar lentas ou timeout. Usuários podem perceber lentidão.

**Ação imediata:**

1. Acesse o host: `ssh ec2-user@{{host.ip}}`
2. Verifique processos: `top -o %CPU -b -n1 | head -20`
3. Verifique deploys recentes: `git log --oneline -5`
4. Se necessário, reinicie o serviço: `sudo systemctl restart app`
5. Se persistir, considere scale-out via ASG

**Runbook:** https://wiki.empresa.com/runbooks/ec2-cpu-alta
**Dashboard:** https://app.datadoghq.com/dashboard/xxx-xxx

@slack-alerts-critical
{{/is_alert}}

{{#is_warning}}
⚠️ **WARNING: CPU acima de 75% em {{host.name}}**

Monitorar se a tendência é de subida. Se continuar subindo, pode virar CRITICAL.

**Quick check:** `ssh ec2-user@{{host.ip}} && top -b -n1 | head -10`

@slack-alerts-warning
{{/is_warning}}

{{#is_recovery}}
✅ **RECUPERADO: CPU de {{host.name}} voltou ao normal**
@slack-monitoring-info
{{/is_recovery}}
```

---

## 3. Boas práticas para evitar fadiga de alertas

### 3.1 Tabela de severidade

| Severidade   | Quando usar                                             | Ação esperada            | Notificação       |
| ------------ | ------------------------------------------------------- | ------------------------ | ----------------- |
| **CRITICAL** | Serviço down, dados em risco, impacto direto no usuário | Ação imediata (< 15 min) | Slack + PagerDuty |
| **WARNING**  | Degradação, tendência preocupante                       | Investigar (< 4h)        | Slack only        |
| **INFO**     | Informativo, recuperações                               | Nenhuma ação necessária  | Canal de info     |

### 3.2 Renotification

Configure `renotify_interval` para não spammar o canal:

```json
{
  "options": {
    "renotify_interval": 60, // Renotificar a cada 60 minutos
    "renotify_occurrences": 3, // Máximo 3 renotificações
    "renotify_statuses": ["alert"] // Só renotificar se ainda em alerta
  }
}
```

### 3.3 Auto-resolve

```json
{
  "options": {
    "timeout_h": 24 // Auto-resolver se não houver dados por 24h
  }
}
```

### 3.4 Require full window

Para métricas voláteis, exija que o threshold seja atingido durante toda a janela:

```json
{
  "options": {
    "require_full_window": true // Precisa da janela completa de dados
  }
}
```

---

## 4. Evaluation Delay por tipo de métrica

> O `evaluation_delay` faz o monitor esperar X segundos antes de avaliar, compensando atrasos na coleta.

| Fonte da métrica              | Evaluation Delay        | Motivo                                    |
| ----------------------------- | ----------------------- | ----------------------------------------- |
| **Datadog Agent** (EC2)       | `60` segundos           | Métricas chegam quase em tempo real       |
| **AWS CloudWatch** (RDS, ELB) | `900` segundos (15 min) | CloudWatch tem delay de 5–10 min          |
| **Cloudflare**                | `300` segundos (5 min)  | API com delay moderado                    |
| **CI Pipeline**               | `120` segundos          | Dados processados após pipeline finalizar |
| **RUM**                       | `60` segundos           | Dados chegam em near real-time            |

### Aplicar via JSON do monitor

```json
{
  "options": {
    "evaluation_delay": 900 // Para métricas AWS CloudWatch
  }
}
```

### Aplicar via Terraform

```hcl
resource "datadog_monitor" "rds_cpu" {
  # ...
  evaluation_delay = 900
}
```

---

## 5. Organização de monitores com tags

### Tags obrigatórias em todos os monitores

```
env:production
service:<nome-do-servico>
team:<nome-da-equipe>
project:portfolio
layer:<camada>
```

### Valores de `layer`

| Tag                    | Para quê                               |
| ---------------------- | -------------------------------------- |
| `layer:infrastructure` | Monitores de EC2 (CPU, memória, disco) |
| `layer:database`       | Monitores de RDS                       |
| `layer:application`    | Monitores de APM / backend             |
| `layer:frontend`       | Monitores de RUM / Cloudflare          |
| `layer:cicd`           | Monitores de GitHub Actions            |

### Filtrar no Manage Monitors

1. **Monitors → Manage Monitors**
2. Use a barra de busca: `tag:layer:database AND tag:env:production`
3. Isso facilita encontrar e gerenciar monitores por camada

---

## 6. Downtimes (silenciar alertas planejados)

Para manutenções programadas, configure downtimes para evitar alertas falsos:

### Via UI

1. **Monitors → Manage Downtimes → Schedule Downtime**
2. Configure:
   - **Scope:** `host:ec2-api-backend-01` (ou `env:production` para tudo)
   - **Schedule:** Data/hora de início e fim
   - **Message:** "Manutenção planejada — upgrade de instância EC2"

### Via API

```bash
curl -X POST "https://api.${DD_SITE}/api/v1/downtime" \
  -H "DD-API-KEY: ${DD_API_KEY}" \
  -H "DD-APPLICATION-KEY: ${DD_APP_KEY}" \
  -H "Content-Type: application/json" \
  -d '{
    "scope": ["host:ec2-api-backend-01"],
    "start": 1700000000,
    "end": 1700003600,
    "message": "Manutenção planejada — upgrade de instância EC2",
    "monitor_tags": ["env:production"]
  }'
```

---

## 7. Composite Monitors (alertas compostos)

Composite monitors combinam múltiplos monitores para reduzir falsos positivos.

### Exemplo: Alerta só se CPU E Memória estiverem altos

```json
{
  "name": "[Composite] EC2 Sobrecarregado — {{host.name}}",
  "type": "composite",
  "query": "monitor_A && monitor_B",
  "message": "🚨 **Host {{host.name}} com CPU E Memória em nível crítico!**\n\nIsso indica sobrecarga real (não é spike isolado).\n\n**Ação:** Considere scale-out imediato.\n\n@slack-alerts-critical @pagerduty",
  "options": {
    "notify_no_data": false
  }
}
```

Onde:

- `monitor_A` = Monitor de CPU > 90%
- `monitor_B` = Monitor de Memória < 10%

> 💡 Composite monitors são excelentes para evitar fadiga de alertas. Um spike de CPU sozinho pode ser normal; CPU + Memória juntos indicam problema real.

---

## 8. Checklist final do projeto

### Fase 07 — Alertas

- [ ] Canal Slack (ou Teams/Email) configurado no Datadog
- [ ] Template de mensagem padrão aplicado em todos os monitores
- [ ] Todos os monitores têm: o que significa, impacto e ação
- [ ] `evaluation_delay` configurado corretamente por tipo de métrica
- [ ] `renotify_interval` configurado (evitar spam)
- [ ] Tags de organização (`layer`, `env`, `service`, `team`) em todos os monitores
- [ ] (Opcional) Composite monitor criado para EC2
- [ ] (Opcional) Downtime configurado para janela de manutenção

### ✅ Checklist geral do projeto completo

- [ ] **Fase 01:** Conta Datadog + Integração AWS ✅
- [ ] **Fase 02:** Agent EC2 + Monitores de infra ✅
- [ ] **Fase 03:** RDS CloudWatch + DBM + Monitores de DB ✅
- [ ] **Fase 04:** CI Visibility no GitHub Actions ✅
- [ ] **Fase 05:** Cloudflare + RUM + Synthetics ✅
- [ ] **Fase 06:** Dashboard unificado + SLOs ✅
- [ ] **Fase 07:** Alertas e notificações ✅

---

## 🎉 Parabéns!

Se você chegou até aqui e completou todas as fases, você tem:

- 📊 **Dashboard unificado** mostrando toda a stack
- 🎯 **SLOs** definidos para cada camada
- 🔔 **Alertas inteligentes** com runbooks e canais corretos
- 🧪 **Synthetic tests** monitorando uptime
- 👁️ **RUM** capturando experiência real do usuário
- 🚀 **CI Visibility** monitorando seus pipelines
- 🗄️ **Database Monitoring** com visibilidade de queries

Isso é um **setup de observabilidade profissional** — excelente para demonstrar em entrevistas e portfólio!

---

## 🔗 Referências

- [Datadog Monitor Types](https://docs.datadoghq.com/monitors/types/)
- [Composite Monitors](https://docs.datadoghq.com/monitors/types/composite/)
- [Downtime API](https://docs.datadoghq.com/api/latest/downtimes/)
- [Alerting Best Practices](https://docs.datadoghq.com/monitors/guide/alert-on-no-change-in-value/)
- [Google SRE Book — Monitoring](https://sre.google/sre-book/monitoring-distributed-systems/)

---

## 🎉 Você chegou ao fim

Se você veio da Fase 01 até aqui, tem hoje uma stack de observabilidade **real, funcional e documentada** — a mesma coisa que times maduros levam meses para montar.

O trabalho não para: observabilidade é um **produto vivo**. A cada nova feature, serviço ou incidente, o sistema evolui. O que importa é que a base está de pé.

Se esse guia te ajudou, me avisa — adoro saber que serviu para alguém.

👉 **[⬅️ Voltar ao início](../README.md)**
