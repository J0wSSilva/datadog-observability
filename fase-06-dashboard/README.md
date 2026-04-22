# Fase 06 — Amarrando tudo: dashboard executivo + SLOs

> *"Um dashboard bom responde três perguntas em cinco segundos: está tudo bem? Se não está, onde? E quão ruim é?"*

⏱️ **Tempo real:** 45–60 minutos · 👤 **Por:** [Jonathan Santos Silva](https://www.linkedin.com/in/jhowsantos1999/) · 📦 **Depende de:** Fases [02](../fase-02-ec2/README.md), [03](../fase-03-rds/README.md), [04](../fase-04-github-actions/README.md) e [05](../fase-05-cloudflare-rum/README.md) ✅

---

## 🎯 A hora de parar de coletar e começar a contar uma história

Até agora a gente **coletou** muita coisa — métricas de EC2, queries do RDS, builds do CI, Web Vitals do frontend. Agora a pergunta muda de "o que está acontecendo?" para **"o que isso significa para o negócio?"**.

Um dashboard executivo não é um "painel com todos os gráficos". É um documento visual que responde:

- 🟢 **Está tudo bem agora?** (saúde geral — uma linha, um número)
- 📍 **Se algo está ruim, onde?** (infra, banco, frontend, pipeline)
- 📈 **Estamos melhorando ou piorando ao longo do tempo?** (trends de 7/30 dias)
- 🎯 **Estamos cumprindo os SLOs que prometemos?** (error budget restante)

E os **SLOs (Service Level Objectives)** são o que amarra tudo. Em vez de alertar em "CPU > 90%", você alerta quando **a disponibilidade do mês está prestes a furar 99.5%**. É a diferença entre monitoramento reativo e engenharia de confiabilidade.

Nesta fase, construímos:

- Um dashboard unificado com 6 seções (infra, banco, CI, frontend, SLOs, saúde geral)
- **3 SLOs** realistas para portfólio (disponibilidade, latência, taxa de erro)
- Visualizações que funcionam **em telão da sala de guerra** ou **no celular do gestor**

## 📖 Nesta fase

1. [Criar o Dashboard Unificado](#1-criar-o-dashboard-unificado)
2. [Seção: Infraestrutura (EC2)](#2-seção-infraestrutura-ec2)
3. [Seção: Database (RDS)](#3-seção-database-rds)
4. [Seção: CI/CD (GitHub Actions)](#4-seção-cicd-github-actions)
5. [Seção: Frontend (Cloudflare + RUM)](#5-seção-frontend-cloudflare--rum)
6. [Definir SLOs](#6-definir-slos)
7. [Seção: SLO Overview](#7-seção-slo-overview)
8. [Exportar Dashboard como Código (Terraform)](#8-exportar-dashboard-como-código-terraform)
9. [Checklist](#9-checklist)

---

## 1. Criar o Dashboard Unificado

1. No Datadog, vá em **Dashboards → New Dashboard**
2. Selecione **New Screenboard** (layout livre) ou **New Timeboard** (sincronizado)
3. Configure:
   - **Title:** `🎯 Portfolio Observability Overview`
   - **Description:** `Dashboard unificado de monitoramento — EC2, RDS, GitHub Actions, Cloudflare Pages`
   - **Tags:** `env:production`, `project:portfolio`, `team:platform`

### Layout recomendado (Screenboard)

```
┌──────────────────────────────────────────────────────────────┐
│  🎯 Portfolio Observability Overview                          │
│  ┌─────────────────────────┬─────────────────────────────┐   │
│  │  ⬆️ Uptime (SLO Widget) │  📊 Quick Stats (Query Val) │   │
│  └─────────────────────────┴─────────────────────────────┘   │
│                                                               │
│  ── 🖥️ Infraestrutura (EC2) ──────────────────────────────   │
│  ┌──────────┬──────────┬──────────┬──────────┐               │
│  │ CPU %    │ Memory % │ Disk %   │ Network  │               │
│  │(timeseries)(timeseries)(timeseries)(timeseries)            │
│  └──────────┴──────────┴──────────┴──────────┘               │
│                                                               │
│  ── 🗄️ Database (RDS) ────────────────────────────────────   │
│  ┌──────────┬──────────┬──────────┬──────────┐               │
│  │ CPU %    │Connections│ Storage  │ Latency  │               │
│  │(timeseries)(query val)(timeseries)(timeseries)             │
│  └──────────┴──────────┴──────────┴──────────┘               │
│                                                               │
│  ── 🚀 CI/CD (GitHub Actions) ─────────────────────────────  │
│  ┌──────────────────────┬────────────────────────┐           │
│  │ Pipeline Duration    │ Failure Rate            │           │
│  │ (timeseries)         │ (query value + change)  │           │
│  └──────────────────────┴────────────────────────┘           │
│                                                               │
│  ── 🌐 Frontend (Cloudflare + RUM) ─────────────────────────  │
│  ┌──────────┬──────────┬──────────┬──────────┐               │
│  │ Page Load│ JS Errors│ Web Vital│ Cache Hit│               │
│  │(timeseries)(toplist) │(heatmap) │(query val)│              │
│  └──────────┴──────────┴──────────┴──────────┘               │
│                                                               │
│  ── 🎯 SLOs ──────────────────────────────────────────────   │
│  ┌──────────┬──────────┬──────────┬──────────┐               │
│  │ API SLO  │ DB SLO   │Frontend  │ CI SLO   │               │
│  │ 99.5%    │ 99.9%    │  95%     │  90%     │               │
│  └──────────┴──────────┴──────────┴──────────┘               │
└──────────────────────────────────────────────────────────────┘
```

---

## 2. Seção: Infraestrutura (EC2)

Adicione um **Group Widget** com título `🖥️ Infraestrutura — EC2` e insira:

### Widget 1: CPU Usage (Timeseries)

```
Metric: system.cpu.user
From: env:production
Display: Line graph
Title: CPU Usage %
```

### Widget 2: Memory Usage (Timeseries)

```
Metric: system.mem.used / system.mem.total * 100
  (ou system.mem.pct_usable invertido)
From: env:production
Display: Line graph
Title: Memory Usage %
```

### Widget 3: Disk Usage (Timeseries)

```
Metric: system.disk.in_use
From: env:production
Display: Line graph
Title: Disk Usage %
Markers: warning = 80%, critical = 90%
```

### Widget 4: Network I/O (Timeseries)

```
Metric A: system.net.bytes_sent (as "Sent")
Metric B: system.net.bytes_rcvd (as "Received")
From: env:production
Display: Area graph
Title: Network I/O
```

### Widget 5: Host Status (Query Value)

```
Metric: system.cpu.user
Aggregation: count (number of reporting hosts)
From: env:production
Display: Query Value
Title: Active Hosts
Conditional formatting: green = expected count
```

---

## 3. Seção: Database (RDS)

Adicione um **Group Widget** com título `🗄️ Database — RDS`:

### Widget 1: RDS CPU (Timeseries)

```
Metric: aws.rds.cpuutilization
From: env:production
Display: Line graph
Title: RDS CPU %
Markers: warning = 75%, critical = 90%
```

### Widget 2: Active Connections (Query Value + Timeseries)

```
Metric: aws.rds.database_connections
From: env:production
Display: Query Value (current) + Timeseries (trend)
Title: DB Connections
```

### Widget 3: Free Storage (Timeseries)

```
Metric: aws.rds.free_storage_space
From: env:production
Display: Line graph (formatado em GB)
Title: Free Storage
Markers: warning = 5GB, critical = 1GB
```

### Widget 4: Read/Write Latency (Timeseries)

```
Metric A: aws.rds.read_latency (as "Read")
Metric B: aws.rds.write_latency (as "Write")
From: env:production
Display: Line graph
Title: Read/Write Latency (ms)
```

### Widget 5: Top Queries (Toplist) — requer DBM

```
Query: Top queries by avg execution time
Source: Database Monitoring
Title: Top 10 Slowest Queries
```

---

## 4. Seção: CI/CD (GitHub Actions)

Adicione um **Group Widget** com título `🚀 CI/CD — GitHub Actions`:

### Widget 1: Pipeline Duration (Timeseries)

```
Source: CI Pipeline Metrics
Metric: ci.pipeline.duration (avg)
By: pipeline_name
Display: Bars
Title: Avg Pipeline Duration
```

### Widget 2: Pipeline Success/Failure (Timeseries stacked)

```
Source: CI Pipeline Metrics
Metric A: ci.pipeline.completed (status:success)
Metric B: ci.pipeline.completed (status:error)
Display: Stacked bars
Title: Pipeline Runs (Success vs Failure)
```

### Widget 3: Failure Rate (Query Value)

```
Source: CI Pipeline Metrics
Metric: ci.pipeline.failure_rate (avg, last 24h)
Display: Query Value
Title: 24h Failure Rate
Conditional formatting: green < 10%, yellow < 20%, red >= 20%
```

### Widget 4: Recent Pipelines (Toplist)

```
Source: CI Pipeline Metrics
Metric: ci.pipeline.duration (avg)
By: @pipeline.name
Display: Toplist (top 5 slowest)
Title: Slowest Pipelines
```

---

## 5. Seção: Frontend (Cloudflare + RUM)

Adicione um **Group Widget** com título `🌐 Frontend — Cloudflare + RUM`:

### Widget 1: Page Load Time (Timeseries)

```
Source: RUM
Metric: rum.view.loading_time (p75)
Display: Line graph
Title: Page Load Time (p75)
Markers: warning = 3s, critical = 5s
```

### Widget 2: JavaScript Errors (Toplist)

```
Source: RUM
Metric: rum.error.count
By: error.message
Display: Toplist
Title: Top JS Errors
```

### Widget 3: Core Web Vitals (Heatmap ou Query Values)

```
Source: RUM
Widget A: rum.view.largest_contentful_paint (p75) — "LCP"
Widget B: rum.view.first_input_delay (p75) — "FID/INP"
Widget C: rum.view.cumulative_layout_shift (p75) — "CLS"
Display: 3 Query Values side-by-side
Title: Core Web Vitals
Conditional formatting:
  LCP: green < 2.5s, yellow < 4s, red >= 4s
  FID: green < 100ms, yellow < 300ms, red >= 300ms
  CLS: green < 0.1, yellow < 0.25, red >= 0.25
```

### Widget 4: Cloudflare Cache Hit Ratio (Query Value)

```
Metric: cloudflare.requests.cached / cloudflare.requests.all * 100
Display: Query Value
Title: Cache Hit Ratio
Conditional formatting: green > 80%, yellow > 50%, red <= 50%
```

### Widget 5: Synthetic Uptime (Check Status)

```
Source: Synthetics
Test: [Synthetics] Portfolio Uptime
Display: Check Status widget
Title: Site Uptime
```

---

## 6. Definir SLOs

### 6.1 SLO: API Backend (EC2)

1. No Datadog, vá em **Service Management → SLOs → New SLO**
2. Configure:

| Campo            | Valor                                                      |
| ---------------- | ---------------------------------------------------------- |
| **Type**         | Metric-based                                               |
| **Good events**  | `trace.web.request.hits` com `http.status_code:2*` OR `3*` |
| **Total events** | `trace.web.request.hits` (todos)                           |
| **Target**       | 99.5% over 30 days                                         |
| **Warning**      | 99.7%                                                      |
| **Name**         | `[SLO] API Backend — Availability`                         |
| **Tags**         | `env:production`, `service:api-backend`, `team:platform`   |

> 💡 Se não tiver APM, use um SLO baseado em monitor: selecione o monitor de "Host não reportando".

### 6.2 SLO: Database (RDS)

| Campo       | Valor                                        |
| ----------- | -------------------------------------------- |
| **Type**    | Monitor-based                                |
| **Monitor** | Selecione o monitor de CPU e Conexões do RDS |
| **Target**  | 99.9% over 30 days                           |
| **Warning** | 99.95%                                       |
| **Name**    | `[SLO] Database — Availability`              |

### 6.3 SLO: Frontend (RUM)

| Campo            | Valor                             |
| ---------------- | --------------------------------- |
| **Type**         | Metric-based (RUM)                |
| **Good events**  | `rum.view.loading_time` < 3000ms  |
| **Total events** | `rum.view.count` (todos)          |
| **Target**       | 95% over 30 days                  |
| **Warning**      | 97%                               |
| **Name**         | `[SLO] Frontend — Page Load < 3s` |

### 6.4 SLO: CI/CD (GitHub Actions)

| Campo            | Valor                                        |
| ---------------- | -------------------------------------------- |
| **Type**         | Metric-based                                 |
| **Good events**  | `ci.pipeline.completed` com `status:success` |
| **Total events** | `ci.pipeline.completed` (todos)              |
| **Target**       | 90% over 30 days                             |
| **Warning**      | 93%                                          |
| **Name**         | `[SLO] CI/CD — Pipeline Success Rate`        |

---

## 7. Seção: SLO Overview

No dashboard, adicione um **Group Widget** com título `🎯 SLOs`:

### Para cada SLO, adicione um **SLO Widget**:

```
Widget type: SLO
SLO: [selecione o SLO criado]
Time window: 30 days
Display: Number + Status + Error Budget
```

Organize 4 SLO widgets lado a lado:

| API Backend |  Database   | Frontend  |   CI/CD   |
| :---------: | :---------: | :-------: | :-------: |
| 99.5% / 30d | 99.9% / 30d | 95% / 30d | 90% / 30d |

---

## 8. Exportar Dashboard como Código (Terraform)

### 8.1 Exportar JSON do dashboard

1. No dashboard, clique em **⚙️ Settings → Export Dashboard JSON**
2. Salve como `terraform/dashboard-portfolio.json`

### 8.2 Criar recurso Terraform

```hcl
# terraform/main.tf

terraform {
  required_providers {
    datadog = {
      source  = "DataDog/datadog"
      version = "~> 3.0"
    }
  }
}

provider "datadog" {
  api_key = var.dd_api_key
  app_key = var.dd_app_key
  api_url = "https://api.datadoghq.com/"  # ajuste conforme seu site
}

variable "dd_api_key" {
  type      = string
  sensitive = true
}

variable "dd_app_key" {
  type      = string
  sensitive = true
}
```

### 8.3 SLO como Terraform

```hcl
# terraform/slos.tf

resource "datadog_service_level_objective" "api_availability" {
  name        = "[SLO] API Backend — Availability"
  type        = "metric"
  description = "Porcentagem de requisições com sucesso (2xx/3xx)"

  query {
    numerator   = "sum:trace.web.request.hits{env:production,http.status_class:2xx}.as_count() + sum:trace.web.request.hits{env:production,http.status_class:3xx}.as_count()"
    denominator = "sum:trace.web.request.hits{env:production}.as_count()"
  }

  thresholds {
    timeframe = "30d"
    target    = 99.5
    warning   = 99.7
  }

  tags = ["env:production", "service:api-backend", "team:platform", "project:portfolio"]
}

resource "datadog_service_level_objective" "frontend_performance" {
  name        = "[SLO] Frontend — Page Load < 3s"
  type        = "metric"
  description = "Porcentagem de page views com loading time abaixo de 3 segundos"

  query {
    numerator   = "sum:rum.view.count{env:production,@view.loading_time:<3000000000}.as_count()"
    denominator = "sum:rum.view.count{env:production}.as_count()"
  }

  thresholds {
    timeframe = "30d"
    target    = 95.0
    warning   = 97.0
  }

  tags = ["env:production", "service:portfolio-frontend", "team:frontend", "project:portfolio"]
}

resource "datadog_service_level_objective" "ci_success_rate" {
  name        = "[SLO] CI/CD — Pipeline Success Rate"
  type        = "metric"
  description = "Porcentagem de pipelines CI com sucesso"

  query {
    numerator   = "sum:ci.pipeline.completed{status:success}.as_count()"
    denominator = "sum:ci.pipeline.completed{*}.as_count()"
  }

  thresholds {
    timeframe = "30d"
    target    = 90.0
    warning   = 93.0
  }

  tags = ["env:ci", "service:ci-pipeline", "team:devops", "project:portfolio"]
}
```

> 💡 **Dica para portfólio:** Ter os monitores, SLOs e dashboards como código Terraform demonstra maturidade em IaC e GitOps.

---

## 9. Checklist

- [ ] Dashboard criado com título "Portfolio Observability Overview"
- [ ] Seção EC2: CPU, Memory, Disk, Network widgets
- [ ] Seção RDS: CPU, Connections, Storage, Latency widgets
- [ ] Seção CI/CD: Duration, Success/Failure, Failure Rate widgets
- [ ] Seção Frontend: Page Load, JS Errors, Web Vitals, Cache Hit widgets
- [ ] SLO API Backend criado (99.5% / 30d)
- [ ] SLO Database criado (99.9% / 30d)
- [ ] SLO Frontend criado (95% / 30d)
- [ ] SLO CI/CD criado (90% / 30d)
- [ ] SLO widgets adicionados ao dashboard
- [ ] Dashboard compartilhado com a equipe
- [ ] (Opcional) Dashboard exportado como JSON / Terraform

---

## 🔗 Referências

- [Datadog Dashboard API](https://docs.datadoghq.com/api/latest/dashboards/)
- [SLO Management](https://docs.datadoghq.com/service_management/service_level_objectives/)
- [Terraform Datadog Provider](https://registry.terraform.io/providers/DataDog/datadog/latest/docs)

---

## ➡️ E agora?

Dashboards e SLOs prontos. Falta a camada mais delicada: **transformar tudo isso em alertas que resolvem, sem gerar fadiga**. A Fase 07 fecha o ciclo.

👉 **[Fase 07 — Alertas que resolvem](../fase-07-alertas/README.md)**
