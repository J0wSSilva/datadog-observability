# Fase 04 — CI Visibility: sabendo por que o deploy demorou

> *"Pipeline verde não significa pipeline saudável. Ele pode estar passando, mas levando 18 minutos quando antes levava 6. Sem visibilidade, você só percebe quando alguém reclama."*

⏱️ **Tempo real:** 20–30 minutos · 👤 **Por:** [Jonathan Santos Silva](https://www.linkedin.com/in/jhowsantos1999/) · 📦 **Depende de:** [Fase 01](../fase-01-fundacao/README.md) ✅

---

## 🎯 O que CI Visibility resolve

Pipelines são aplicações — só que aplicações que geram outras aplicações. Elas também têm:

- **Latência** (duração do workflow, do job, do step)
- **Tráfego** (quantos builds por hora?)
- **Erros** (quais jobs falham mais? qual o MTTR para arrumar?)
- **Saturação** (fila de runners cheia?)

Com CI Visibility, o Datadog trata cada execução de pipeline como uma trace — você consegue responder perguntas como:

- Qual step é o gargalo do deploy?
- Esse teste ficou flaky nas últimas duas semanas?
- Nosso tempo médio de CI aumentou depois daquele PR de ontem?

A integração é **surpreendentemente simples**: um GitHub App, três cliques, e todos os workflows da organização começam a aparecer. Sem alterar um `.yml` sequer.

> 💰 **Cuidado com custos:** o toggle de "Job Logs Collection" é cobrado à parte. Para portfólio/Student, mantenha ele **desligado** — o CI Visibility base (com métricas e duração) é gratuito.

## 📖 Nesta fase

1. [Habilitar CI Visibility no Datadog](#1-habilitar-ci-visibility-no-datadog)
2. [Configurar GitHub Actions — Método 1: GitHub App (Recomendado)](#2-método-1-github-app-recomendado)
3. [Configurar GitHub Actions — Método 2: datadog-ci CLI](#3-método-2-datadog-ci-cli)
4. [Configurar GitHub Actions — Método 3: Agent Action](#4-método-3-agent-action)
5. [Monitores para CI/CD](#5-monitores-para-cicd)
6. [Validação](#6-validação)
7. [Checklist](#7-checklist)

---

## 1. Habilitar CI Visibility no Datadog

1. No Datadog, vá em **CI → Settings**
2. Clique em **Set Up CI Visibility**
3. Selecione **GitHub Actions**
4. Siga as instruções para o método escolhido abaixo

---

## 2. Método 1: GitHub App (Recomendado)

O método mais simples — instala um GitHub App que envia dados automaticamente.

### Passos

1. No Datadog **CI → Settings → GitHub Actions**, clique em **Configure GitHub App**
2. Será redirecionado para instalar o **Datadog CI Visibility** GitHub App
3. Selecione a organização ou conta pessoal
4. Escolha os repositórios:
   - **All repositories** (recomendado para portfólio)
   - Ou selecione repositórios específicos
5. Autorize a instalação

### Vantagens

- ✅ Zero configuração nos workflows
- ✅ Coleta automática de todos os jobs e steps
- ✅ Não precisa de secrets nos repos

> ⚠️ Este método pode não estar disponível em todas as contas Student. Se não estiver, use o Método 2 ou 3.

---

## 3. Método 2: datadog-ci CLI

Adicione o `datadog-ci` como step nos seus workflows.

### 3.1 Adicionar secrets no repositório

No GitHub: **Settings → Secrets and variables → Actions**

| Secret       | Valor                         |
| ------------ | ----------------------------- |
| `DD_API_KEY` | Sua API Key do Datadog        |
| `DD_SITE`    | `datadoghq.com` (ou seu site) |

### 3.2 Exemplo de workflow completo

```yaml
# .github/workflows/ci.yml
name: CI Pipeline

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main]

env:
  DD_SERVICE: api-backend
  DD_ENV: ci

jobs:
  build-and-test:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout code
        uses: actions/checkout@v4

      - name: Setup Node.js
        uses: actions/setup-node@v4
        with:
          node-version: '20'
          cache: 'npm'

      - name: Install dependencies
        run: npm ci

      - name: Run linter
        run: npm run lint

      - name: Run tests
        run: npm test
        env:
          NODE_ENV: test

      - name: Build
        run: npm run build

      # ── Datadog CI Visibility ──────────────────────────
      - name: Install datadog-ci
        run: npm install -g @datadog/datadog-ci

      - name: Upload test results to Datadog
        if: always() # Envia mesmo se os testes falharem
        env:
          DD_API_KEY: ${{ secrets.DD_API_KEY }}
          DATADOG_SITE: ${{ secrets.DD_SITE }}
        run: |
          datadog-ci tag --level pipeline \
            --tags env:ci,service:api-backend,team:backend,project:portfolio
```

### 3.3 Com JUnit test reports (mais detalhado)

```yaml
- name: Run tests with JUnit output
  run: npm test -- --reporter junit --outputFile test-results.xml

- name: Upload test results to Datadog
  if: always()
  env:
    DD_API_KEY: ${{ secrets.DD_API_KEY }}
    DATADOG_SITE: ${{ secrets.DD_SITE }}
  run: |
    datadog-ci junit upload \
      --service api-backend \
      --env ci \
      --tags team:backend,project:portfolio \
      test-results.xml
```

---

## 4. Método 3: Agent Action

Usa a GitHub Action oficial do Datadog para rodar um Agent durante o workflow.

### Exemplo

```yaml
# .github/workflows/ci-with-agent.yml
name: CI with Datadog Agent

on:
  push:
    branches: [main]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout code
        uses: actions/checkout@v4

      # Iniciar o Datadog Agent como serviço no runner
      - name: Start Datadog Agent
        uses: DataDog/agent-github-action@v1.1
        with:
          api_key: ${{ secrets.DD_API_KEY }}
          datadog_site: ${{ secrets.DD_SITE }}

      - name: Setup and test
        run: |
          npm ci
          npm test
        env:
          DD_SERVICE: api-backend
          DD_ENV: ci
          DD_TRACE_AGENT_URL: http://localhost:8126
```

> ℹ️ Este método é útil se sua aplicação já tem instrumentação APM — os traces dos testes serão enviados ao Datadog.

---

## 5. Monitores para CI/CD

### 5.1 Monitor: Pipeline com Duração Longa

```json
{
  "name": "[CI/CD] Pipeline Lento — {{pipeline_name.name}}",
  "type": "ci-pipelines alert",
  "query": "ci-pipeline-metrics(\"duration\").rollup(\"avg\").by(\"pipeline_name\").last(\"1d\") > 600",
  "message": "⚠️ **Pipeline {{pipeline_name.name}} está demorando mais de 10 minutos em média**\n\n**Impacto:** Feedback loop lento para os desenvolvedores. Produtividade reduzida.\n\n**Ação:**\n1. Verifique steps mais lentos no **CI → Pipeline Details**\n2. Otimize cache de dependências (`actions/cache`)\n3. Paralelizar jobs independentes\n4. Considere runners maiores ou self-hosted runners\n\n@slack-ci-alerts",
  "tags": ["env:ci", "team:devops", "project:portfolio"],
  "options": {
    "thresholds": {
      "critical": 600,
      "warning": 300
    }
  }
}
```

### 5.2 Monitor: Taxa de Falha Alta

```json
{
  "name": "[CI/CD] Taxa de Falha Alta — {{pipeline_name.name}}",
  "type": "ci-pipelines alert",
  "query": "ci-pipeline-metrics(\"failure_rate\").rollup(\"avg\").by(\"pipeline_name\").last(\"1d\") > 0.2",
  "message": "🚨 **Pipeline {{pipeline_name.name}} com mais de 20% de falha nas últimas 24h**\n\n**Impacto:** Deploys bloqueados. Features acumulando na fila.\n\n**Ação:**\n1. Verifique os erros nos últimos runs no **CI → Pipeline Executions**\n2. Identifique testes flaky (passam/falham aleatoriamente)\n3. Verifique se houve mudança de infra (runner, dependências)\n\n@slack-ci-alerts @equipe-backend",
  "tags": ["env:ci", "team:devops", "project:portfolio"],
  "options": {
    "thresholds": {
      "critical": 0.3,
      "warning": 0.2
    }
  }
}
```

### 5.3 Monitor: Testes Flaky

```json
{
  "name": "[CI/CD] Testes Flaky Detectados",
  "type": "ci-tests alert",
  "query": "ci-test-metrics(\"flaky_tests\").rollup(\"count\").last(\"1d\") > 5",
  "message": "⚠️ **Mais de 5 testes flaky detectados nas últimas 24h**\n\n**Impacto:** Builds instáveis. Perda de confiança no CI.\n\n**Ação:**\n1. Vá em **CI → Test Services → Flaky Tests**\n2. Corrija ou marque como known flaky\n3. Isolar testes com dependência de I/O ou timing\n\n@slack-ci-alerts",
  "tags": ["env:ci", "team:devops"]
}
```

---

## 6. Validação

### Verificar pipelines no Datadog

1. Vá em **CI → Pipelines**
2. Filtre por `@ci.provider.name:github` ou pelo nome do repo
3. Verifique se os pipelines aparecem com:
   - ✅ Duração por step
   - ✅ Status (success/failure)
   - ✅ Tags corretas (`env:ci`, `service:*`)

### Trigger um workflow de teste

```bash
# Faça um commit para disparar o pipeline
git commit --allow-empty -m "test: trigger CI visibility" && git push
```

### Verificar métricas de CI

1. **Metrics → Explorer**
2. Busque por `ci.pipeline.duration` ou `ci.pipeline.failure_rate`

---

## 7. Checklist

- [ ] CI Visibility habilitado no Datadog (**CI → Settings**)
- [ ] Método de integração escolhido e configurado (GitHub App, datadog-ci, ou Agent Action)
- [ ] Secrets `DD_API_KEY` e `DD_SITE` adicionados nos repos
- [ ] Workflow de exemplo funcionando e enviando dados
- [ ] Pipelines visíveis em **CI → Pipelines**
- [ ] Tags corretas nos pipelines (`env:ci`, `service:*`, `team:*`)
- [ ] Monitor de duração do pipeline criado
- [ ] Monitor de taxa de falha criado
- [ ] (Opcional) Upload de test results com JUnit configurado

---

## 🔗 Referências

- [Datadog CI Visibility — GitHub Actions](https://docs.datadoghq.com/continuous_integration/pipelines/github/)
- [datadog-ci npm package](https://www.npmjs.com/package/@datadog/datadog-ci)
- [DataDog/agent-github-action](https://github.com/DataDog/agent-github-action)

---

## ➡️ E agora?

Falta a ponta mais importante: **o usuário final**. A Fase 05 leva observabilidade para o frontend — RUM, Synthetics e integração com Cloudflare.

👉 **[Fase 05 — O que o usuário vê](../fase-05-cloudflare-rum/README.md)**
