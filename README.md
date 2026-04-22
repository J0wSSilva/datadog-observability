# Observabilidade de ponta a ponta com Datadog

> Um guia real — do zero à produção — para quem quer parar de adivinhar e começar a **enxergar** o que acontece na sua stack.

<p align="center">
  <img src="https://img.shields.io/badge/Datadog-632CA6?style=for-the-badge&logo=datadog&logoColor=white" alt="Datadog">
  <img src="https://img.shields.io/badge/AWS-232F3E?style=for-the-badge&logo=amazon-aws&logoColor=white" alt="AWS">
  <img src="https://img.shields.io/badge/Cloudflare-F38020?style=for-the-badge&logo=cloudflare&logoColor=white" alt="Cloudflare">
  <img src="https://img.shields.io/badge/GitHub_Actions-2088FF?style=for-the-badge&logo=github-actions&logoColor=white" alt="GitHub Actions">
  <img src="https://img.shields.io/badge/Terraform-7B42BC?style=for-the-badge&logo=terraform&logoColor=white" alt="Terraform">
  <img src="https://img.shields.io/badge/PostgreSQL-4169E1?style=for-the-badge&logo=postgresql&logoColor=white" alt="PostgreSQL">
</p>

---

## 💭 Por que este projeto existe

Quase todo time que trabalhei passou pelo mesmo ciclo: o site cai, o cliente avisa primeiro, alguém abre um terminal, outra pessoa puxa log, um terceiro tenta adivinhar qual deploy quebrou. Duas horas depois, descobrimos que foi um disco cheio que vinha crescendo há dias.

Observabilidade não é sobre "ter um Datadog ligado". É sobre **virar a chave** — parar de reagir e começar a antecipar.

Este repositório é o caminho que percorri para montar, do zero, uma stack de observabilidade completa — cobrindo **infraestrutura, banco, pipelines e frontend** — usando **Datadog** como plataforma unificada. Cada fase é uma peça do quebra-cabeça, explicada com o "porquê" antes do "como".

Se você é recrutador, o que está vendo aqui é:

- Pensamento de **SRE** aplicado (Golden Signals, SLOs, runbooks acionáveis)
- Execução **hands-on** em AWS (EC2, RDS, IAM) e Cloudflare
- Integração com **CI/CD** (GitHub Actions) e **frontends modernos** (SvelteKit, Vite + React)
- Documentação técnica que qualquer pessoa do time consegue seguir

Se você é dev/ops e caiu aqui procurando um guia prático: bem-vindo. **Comece pela [Fase 01](./fase-01-fundacao/README.md)** e siga na ordem.

---

## 🗺️ O mapa da jornada

O projeto está dividido em **7 fases**, cada uma em um diretório independente com seu próprio README detalhado. A ordem importa — cada fase constrói sobre a anterior.

| Fase | O que você vai resolver | Pasta |
|------|-------------------------|-------|
| **01** | Criar a conta, conectar a AWS via IAM Role e estabelecer a base. *"Sem integração, sem métrica."* | [`fase-01-fundacao/`](./fase-01-fundacao/README.md) |
| **02** | Instalar o Agent nas EC2, coletar métricas de sistema, logs e APM para Node.js, Python e PHP 8.2. | [`fase-02-ec2/`](./fase-02-ec2/README.md) |
| **03** | Monitorar o RDS PostgreSQL com Database Monitoring (DBM) — queries lentas, bloqueios, conexões. | [`fase-03-rds/`](./fase-03-rds/README.md) |
| **04** | Ligar o CI Visibility no GitHub Actions — ver cada pipeline, cada job, cada falha. | [`fase-04-github-actions/`](./fase-04-github-actions/README.md) |
| **05** | Instrumentar o frontend (SvelteKit, Vite + React) com RUM e rodar Synthetic Tests no Cloudflare Pages. | [`fase-05-cloudflare-rum/`](./fase-05-cloudflare-rum/README.md) |
| **06** | Juntar tudo num dashboard executivo e definir **SLOs** que fazem sentido para o negócio. | [`fase-06-dashboard/`](./fase-06-dashboard/README.md) |
| **07** | Desenhar alertas que **não acordam ninguém à toa** e escrever runbooks que resolvem de verdade. | [`fase-07-alertas/`](./fase-07-alertas/README.md) |

> 🕐 **Tempo total estimado:** ~8 horas de execução real (sem contar esperas de reboot de RDS, propagação de métricas, etc.)

---

## 🏗️ Arquitetura da solução

```
                       ┌──────────────────────────────────────────────┐
                       │              DATADOG (us5)                   │
                       │  ┌────────┐ ┌─────┐ ┌────┐ ┌──────────────┐  │
                       │  │ Infra  │ │ APM │ │RUM │ │ CI Visibility│  │
                       │  │  DBM   │ │     │ │    │ │              │  │
                       │  └───┬────┘ └──┬──┘ └─┬──┘ └──────┬───────┘  │
                       │      └─────────┴──────┴───────────┘          │
                       │              Dashboards · SLOs · Monitors    │
                       └──────┬──────────┬──────────┬─────────┬───────┘
                              │          │          │         │
         ┌────────────────────┘          │          │         └────────────────────┐
         │                               │          │                              │
    ┌────┴─────┐               ┌─────────┴───┐  ┌───┴──────────┐           ┌───────┴──────┐
    │   EC2    │               │     RDS     │  │  Cloudflare  │           │    GitHub    │
    │  (Agent) │◄─ rede VPC ──►│ PostgreSQL  │  │    Pages     │           │   Actions    │
    │          │               │     15      │  │ (SvelteKit)  │           │              │
    └──────────┘               └─────────────┘  └──────────────┘           └──────────────┘
    system, logs,                pg_stat_                RUM JS,              workflows,
    APM, processos              statements,           Synthetics             jobs, steps
                                   DBM
```

A ideia é simples: **um único painel** enxerga desde a CPU de uma EC2 até o Largest Contentful Paint do frontend, passando pelo tempo de uma query SQL e a duração de um deploy. Quando algo quebra, você segue o rastro sem mudar de ferramenta.

---

## 🎯 Os 4 Sinais de Ouro, aplicados em cada camada

Esse é o framework do livro *Site Reliability Engineering* (Google) que guia todo o projeto. Em **qualquer serviço** que você monitorar, comece perguntando:

| Sinal | O que eu meço | Exemplo real aqui |
|-------|---------------|-------------------|
| 🕐 **Latência** | Tempo de resposta — bom e ruim separados | p95 HTTP < 500ms · p95 de query SQL < 100ms |
| 🚦 **Tráfego** | Volume de demanda | Requests/s, conexões ativas no banco |
| 💥 **Erros** | Taxa de falhas | % HTTP 5xx, erros JS no RUM, falhas de CI |
| 🔥 **Saturação** | Quão próximo do limite | CPU > 90%, disco > 85%, pool de conexões cheio |

> 💡 **Por que isso importa:** se você só alerta em um sinal (tipo só CPU), vai perder problemas reais — um banco pode estar travado por locks com CPU em 20%. Os quatro juntos te dão a visão completa.

---

## 🏷️ A convenção de tags que sustenta tudo

Tags são o **DNA** do Datadog. Sem uma convenção clara, você acaba com "metrics chaos": métricas duplicadas, filtros impossíveis, dashboards inúteis.

Toda métrica, log, trace ou monitor neste projeto carrega pelo menos estas quatro tags:

```yaml
tags:
  - env:production              # ambiente (production, staging, dev)
  - service:<nome>              # serviço (api-service, web-service, etc.)
  - team:platform               # time dono
  - project:portfolio           # identificador do projeto
```

E uma tag extra que salvou o projeto: **`datadog:monitored`**.

Por quê? Quando a integração AWS é ativada, o Datadog começa a coletar métricas de **tudo** — inclusive recursos que não são seus (contas compartilhadas, recursos de teste, etc.). Filtrando por essa tag, só o que é taggeado aparece no faturamento do host count.

---

## 🧰 Pré-requisitos

Antes de começar, você precisa de:

- **Conta AWS** com permissão para criar IAM Roles, gerenciar EC2 e RDS
- **Conta Datadog** ativa — a [versão Student](https://www.datadoghq.com/student/) é perfeita para portfólio (grátis)
- **Conta GitHub** com algum repositório usando Actions
- **Site no Cloudflare Pages** (ou similar) para a parte de RUM
- **Opcional:** Terraform ≥ 1.5 se for seguir o caminho IaC

Se faltar alguma coisa, a [Fase 01](./fase-01-fundacao/README.md) cobre como conseguir.

---

## 📁 Como está organizado

```
datadog-observability/
├── README.md                     ← você está aqui
├── LICENSE                       MIT
├── fase-01-fundacao/             Conta, IAM Role, integração AWS
├── fase-02-ec2/                  Agent, logs, APM (Node/Python/PHP)
├── fase-03-rds/                  PostgreSQL + DBM + pg_stat_statements
├── fase-04-github-actions/       CI Visibility (GitHub App)
├── fase-05-cloudflare-rum/       RUM (SvelteKit, Vite, React) + Synthetics
├── fase-06-dashboard/            Dashboard unificado + SLOs
├── fase-07-alertas/              Alertas acionáveis + runbooks
├── terraform/                    IaC para dashboards e monitores
└── assets/                       Diagramas e screenshots
```

Cada fase tem:

- 🎯 **Contexto** — por que essa fase existe
- 🛠️ **Passo a passo** — comandos reais, testados
- ⚠️ **Armadilhas comuns** — os problemas que eu mesmo enfrentei
- ✅ **Checklist** — o que precisa estar verde antes de avançar

---

## 🧪 O que você vai aprender (e demonstrar)

No fim da jornada, você consegue:

- ✅ Projetar uma **estratégia de tags** que escala com o time
- ✅ Instalar e configurar o Datadog Agent em Linux (Ubuntu 22.04/24.04)
- ✅ Habilitar **Database Monitoring** em RDS PostgreSQL (incluindo Parameter Groups)
- ✅ Instrumentar aplicações em **Node.js, Python (Django) e PHP 8.2 (Laravel)**
- ✅ Configurar **CI Visibility** para pipelines do GitHub Actions
- ✅ Adicionar **RUM** em frontends modernos (SvelteKit, Vite + React)
- ✅ Rodar **Synthetic Tests** (API e Browser) do Cloudflare Pages
- ✅ Construir **dashboards** que contam uma história
- ✅ Definir **SLIs e SLOs** alinhados com o negócio
- ✅ Desenhar **alertas com runbook**, não "CPU > 80% @everyone"

---

## 📸 Algumas capturas (em breve)

> Screenshots dos dashboards finais, service map e SLOs estão em [`assets/`](./assets).

---

## 👤 Sobre mim

**Jonathan Santos Silva** · Especialista DevOps

Faço infraestrutura porque gosto da parte chata: a que ninguém vê funcionar, mas todo mundo sente quando quebra. Acredito em automação pragmática, observabilidade como cultura e documentação escrita para humanos.

- 📫 **E-mail:** [contato.b.info@gmail.com](mailto:contato.b.info@gmail.com)
- 💼 **LinkedIn:** [linkedin.com/in/jhowsantos1999](https://www.linkedin.com/in/jhowsantos1999/)
- 🐙 **GitHub:** [github.com/J0wSSilva](https://github.com/J0wSSilva)

Este projeto é resultado de horas de leitura de docs, troubleshooting real (veja a seção de armadilhas de cada fase) e uma obsessão saudável por fazer as coisas direito da primeira vez.

---

## 🤝 Contribuindo

Encontrou um erro? Um comando que não funciona mais na sua região? Uma forma melhor de fazer algo? Abra uma *issue* ou *pull request* — feedback real é ouro.

---

## 📄 Licença

[MIT](./LICENSE) — use, estude, adapte. Se te ajudou de alguma forma, me avisa. Adoro saber.

---

<p align="center">
  <strong>Pronto para começar?</strong><br>
  👉 <a href="./fase-01-fundacao/README.md">Fase 01 — Fundação</a>
</p>
