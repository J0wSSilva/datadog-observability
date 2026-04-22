# Fase 02 — Colocando olhos nas EC2

> *"O Agent é o sensor. Sem ele, o Datadog só enxerga o que a AWS conta pelo CloudWatch — e o CloudWatch conta muito pouco."*

⏱️ **Tempo real:** 45–60 minutos por instância · 👤 **Por:** [Jonathan Santos Silva](https://www.linkedin.com/in/jhowsantos1999/) · 📦 **Depende de:** [Fase 01](../fase-01-fundacao/README.md) ✅

---

## 🎯 O que muda quando o Agent entra em cena

Sem Agent, você sabe que sua EC2 existe. Com Agent, você sabe:

- **O que está rodando dentro dela** (processos, portas, containers)
- **Como o sistema operacional está se sentindo** (CPU, memória, disco, I/O, rede)
- **O que seus logs estão dizendo** (syslog, nginx, aplicação)
- **Quanto tempo cada requisição demora** via APM — Node.js, Python, PHP 8.2
- **Quais serviços dependem de quais** via Service Map automático

Nesta fase, vamos instalar o Agent 7 em Ubuntu (22.04 / 24.04), habilitar logs, APM e process monitoring — e escrever os primeiros monitores baseados nos 4 Sinais de Ouro.

> 💡 **Dica de campo:** criei o script [`install-agent.sh`](./install-agent.sh) para automatizar isso em múltiplas instâncias. Ele detecta o hostname e aplica configurações específicas (Redis, Nginx com `stub_status`, Django, etc.).

## 📖 Nesta fase

1. [Instalar o Datadog Agent](#1-instalar-o-datadog-agent)
2. [Configurar o Agent](#2-configurar-o-agent)
3. [Habilitar coleta de Logs](#3-habilitar-coleta-de-logs)
4. [Habilitar Process Monitoring](#4-habilitar-process-monitoring)
5. [Habilitar APM (Application Performance Monitoring)](#5-habilitar-apm)
6. [Monitores — 4 Sinais de Ouro](#6-monitores--4-sinais-de-ouro)
7. [Validação](#7-validação)
8. [Troubleshooting](#8-troubleshooting)
9. [Checklist](#9-checklist)

---

## 1. Instalar o Datadog Agent

### Conectar na instância EC2

```bash
ssh -i ~/.ssh/sua-chave.pem ec2-user@<IP_PUBLICO_EC2>
```

### Instalação one-liner (recomendado)

```bash
DD_API_KEY="<SUA_API_KEY>" \
DD_SITE="datadoghq.com" \
DD_HOST_TAGS="env:production,service:api-backend,team:platform,project:portfolio" \
bash -c "$(curl -L https://s3.amazonaws.com/dd-agent/scripts/install_script_agent7.sh)"
```

### Instalação via pacote (alternativa para Amazon Linux 2 / Ubuntu)

```bash
# Amazon Linux 2 / RHEL / CentOS
sudo yum install -y datadog-agent

# Ubuntu / Debian
sudo apt-get install -y datadog-agent
```

### Verificar instalação

```bash
sudo datadog-agent version
# Esperado: Agent 7.x.x

sudo systemctl status datadog-agent
# Esperado: active (running)
```

---

## 2. Configurar o Agent

O arquivo principal de configuração fica em `/etc/datadog-agent/datadog.yaml`.

```bash
sudo nano /etc/datadog-agent/datadog.yaml
```

### Configuração mínima recomendada

```yaml
# /etc/datadog-agent/datadog.yaml

## Chave de API (já configurada na instalação)
api_key: <SUA_API_KEY>

## Site do Datadog
site: datadoghq.com

## Tags obrigatórias — FUNDAMENTAL para organização
tags:
  - env:production
  - service:api-backend
  - team:platform
  - project:portfolio
  - instance_type:t3.medium # ajuste conforme seu EC2

## Hostname customizado (opcional, mas recomendado)
hostname: ec2-api-backend-01

## Coleta de logs
logs_enabled: true

## APM (Application Performance Monitoring)
apm_config:
  enabled: true

## Process monitoring
process_config:
  process_collection:
    enabled: true
```

### Reiniciar o Agent após configuração

```bash
sudo systemctl restart datadog-agent
```

---

## 3. Habilitar coleta de Logs

### 3.1 Logs do sistema (syslog)

```bash
sudo mkdir -p /etc/datadog-agent/conf.d/syslog.d/
sudo tee /etc/datadog-agent/conf.d/syslog.d/conf.yaml << 'EOF'
logs:
  - type: file
    path: /var/log/syslog        # Ubuntu
    # path: /var/log/messages    # Amazon Linux / RHEL
    service: ec2-system
    source: syslog
    tags:
      - env:production
      - team:platform
EOF
```

### 3.2 Logs da aplicação (exemplo: Node.js / Python)

```bash
sudo mkdir -p /etc/datadog-agent/conf.d/app.d/
sudo tee /etc/datadog-agent/conf.d/app.d/conf.yaml << 'EOF'
logs:
  - type: file
    path: /var/log/app/*.log      # Ajuste para o path dos seus logs
    service: api-backend
    source: nodejs                 # ou python, java, etc.
    tags:
      - env:production
      - team:backend
EOF
```

### 3.3 Logs do Nginx (se aplicável)

```bash
sudo mkdir -p /etc/datadog-agent/conf.d/nginx.d/
sudo tee /etc/datadog-agent/conf.d/nginx.d/conf.yaml << 'EOF'
init_config:

instances:
  - nginx_status_url: http://localhost/nginx_status

logs:
  - type: file
    path: /var/log/nginx/access.log
    service: nginx
    source: nginx

  - type: file
    path: /var/log/nginx/error.log
    service: nginx
    source: nginx
    log_processing_rules:
      - type: multi_line
        name: nginx_error_log
        pattern: \d{4}/\d{2}/\d{2}
EOF
```

### Reiniciar e verificar logs

```bash
sudo systemctl restart datadog-agent
sudo datadog-agent status | grep -A 5 "Logs Agent"
```

---

## 4. Habilitar Process Monitoring

Já habilitado no `datadog.yaml` (passo 2). Verifique:

```bash
sudo datadog-agent status | grep -A 5 "Process Agent"
# Esperado: Status: OK
```

### Monitorar processos específicos

No Datadog UI: **Infrastructure → Processes**

- Filtre por `host:<seu-hostname>` para ver todos os processos
- Use para identificar processos com alto consumo de CPU/memória

---

## 5. Habilitar APM

### 5.1 Configuração do Agent (já feita no passo 2)

O APM está habilitado com `apm_config.enabled: true`.

### 5.2 Instrumentação da aplicação

#### Node.js (Express / NestJS / Fastify)

```bash
npm install dd-trace
```

```javascript
// app.js ou server.js — PRIMEIRA linha, antes de qualquer import
require('dd-trace').init({
  service: 'app-service',       // nome do serviço
  env: 'production',
  version: process.env.npm_package_version || '1.0.0',
  tags: {
    team: 'backend',
    project: 'portfolio',
  },
  // Habilitar logs correlacionados com traces
  logInjection: true,
  // APM para DB queries (postgres, redis, mongodb)
  dbmPropagationMode: 'full',
})

// Restante dos imports e código...
const express = require('express')
```

> 💡 **Para ESM (import/export)**, use a flag `--require`:
> ```bash
> node --require dd-trace/init src/server.js
> ```

#### Node.js com PM2

```bash
# ecosystem.config.js
module.exports = {
  apps: [{
    name: 'app-service',
    script: 'src/server.js',
    node_args: '--require dd-trace/init',
    env_production: {
      NODE_ENV: 'production',
      DD_SERVICE: 'app-service',
      DD_ENV: 'production',
      DD_TRACE_AGENT_URL: 'http://localhost:8126',
    }
  }]
}
```

#### PHP 8.2 (Laravel / Symfony / Puro)

```bash
# 1. Instalar a extensão dd-trace para PHP
curl -LO https://github.com/DataDog/dd-trace-php/releases/latest/download/datadog-setup.php
sudo php datadog-setup.php --php-bin=all --enable-appsec --enable-profiling

# 2. Verificar instalação
php --ri ddtrace
```

Configure as variáveis de ambiente no `.env` ou no serviço systemd:

```bash
# /etc/systemd/system/php-fpm.service.d/datadog.conf
# (ou adicione ao .env do Laravel)
[Service]
Environment="DD_SERVICE=api-service"
Environment="DD_ENV=production"
Environment="DD_VERSION=1.0.0"
Environment="DD_TRACE_AGENT_URL=http://localhost:8126"
Environment="DD_LOGS_INJECTION=true"
Environment="DD_PROFILING_ENABLED=true"
```

```bash
sudo systemctl daemon-reload
sudo systemctl restart php8.2-fpm
```

> 💡 **Laravel**: o tracer instrumenta automaticamente Eloquent, Cache, Queue e HTTP requests. Sem código adicional!

#### PHP 8.2 com Nginx + PHP-FPM (logs estruturados)

Adicione ao `config/logging.php` do Laravel:

```php
'datadog' => [
    'driver' => 'daily',
    'path'   => storage_path('logs/laravel.log'),
    'level'  => env('LOG_LEVEL', 'debug'),
    'days'   => 14,
    'tap'    => [App\Logging\AddDatadogContext::class],
],
```

```php
// app/Logging/AddDatadogContext.php
namespace App\Logging;

use DDTrace\GlobalTracer;

class AddDatadogContext
{
    public function __invoke($logger)
    {
        $logger->pushProcessor(function ($record) {
            $span = GlobalTracer::get()->getActiveSpan();
            if ($span) {
                $record['extra']['dd'] = [
                    'trace_id' => $span->getContext()->getTraceId(),
                    'span_id'  => $span->getContext()->getSpanId(),
                ];
            }
            return $record;
        });
    }
}
```

#### Python / Django

```bash
pip install ddtrace
```

```bash
# Execute a aplicação com o tracer
ddtrace-run python app.py

# Ou com gunicorn (Django / Flask)
ddtrace-run gunicorn app.wsgi:application --bind 0.0.0.0:8000

# Variáveis de ambiente
export DD_SERVICE="api-service"
export DD_ENV="production"
export DD_VERSION="1.0.0"
export DD_LOGS_INJECTION=true
```

#### Variáveis de ambiente universais

```bash
export DD_SERVICE="nome-do-servico"
export DD_ENV="production"
export DD_VERSION="1.0.0"
export DD_TRACE_AGENT_URL="http://localhost:8126"
export DD_LOGS_INJECTION=true
export DD_PROFILING_ENABLED=true
```

---

## 6. Monitores — 4 Sinais de Ouro

### 6.1 Monitor: CPU Alta (Saturação)

```json
{
  "name": "[EC2] CPU Alta — {{host.name}}",
  "type": "metric alert",
  "query": "avg(last_5m):avg:system.cpu.user{env:production} by {host} > 90",
  "message": "🚨 **CPU acima de 90% no host {{host.name}}**\n\n**Impacto:** Degradação de performance. Requisições podem ficar lentas ou falhar.\n\n**Ação:**\n1. Verifique processos com alto consumo: `top -o %CPU`\n2. Verifique se há deploy recente\n3. Considere scale-up ou scale-out\n\n**Runbook:** <LINK_DO_RUNBOOK>\n\n@slack-alerts @equipe-platform",
  "tags": ["env:production", "service:api-backend", "team:platform"],
  "options": {
    "thresholds": {
      "critical": 90,
      "warning": 75
    },
    "evaluation_delay": 60,
    "notify_no_data": true,
    "no_data_timeframe": 10,
    "renotify_interval": 30
  }
}
```

### 6.2 Monitor: Memória Baixa (Saturação)

```json
{
  "name": "[EC2] Memória Baixa — {{host.name}}",
  "type": "metric alert",
  "query": "avg(last_5m):avg:system.mem.pct_usable{env:production} by {host} < 10",
  "message": "🚨 **Memória disponível abaixo de 10% no host {{host.name}}**\n\n**Impacto:** Risco de OOM Kill. Processos podem ser terminados pelo kernel.\n\n**Ação:**\n1. Verifique consumo: `free -h` e `top -o %MEM`\n2. Identifique memory leaks\n3. Reinicie o serviço se necessário\n\n**Runbook:** <LINK_DO_RUNBOOK>\n\n@slack-alerts",
  "tags": ["env:production", "service:api-backend", "team:platform"],
  "options": {
    "thresholds": {
      "critical": 10,
      "warning": 20
    },
    "evaluation_delay": 60,
    "notify_no_data": true,
    "no_data_timeframe": 10
  }
}
```

### 6.3 Monitor: Disco Cheio (Saturação)

```json
{
  "name": "[EC2] Disco Cheio — {{host.name}}",
  "type": "metric alert",
  "query": "avg(last_5m):avg:system.disk.in_use{env:production} by {host,device} > 90",
  "message": "🚨 **Disco acima de 90% no host {{host.name}} (device: {{device.name}})**\n\n**Impacto:** Aplicação pode parar de escrever logs/dados. Banco local pode corromper.\n\n**Ação:**\n1. Verifique uso: `df -h`\n2. Limpe logs antigos: `journalctl --vacuum-size=500M`\n3. Verifique arquivos grandes: `du -sh /* | sort -rh | head`\n\n**Runbook:** <LINK_DO_RUNBOOK>\n\n@slack-alerts",
  "tags": ["env:production", "service:api-backend", "team:platform"],
  "options": {
    "thresholds": {
      "critical": 90,
      "warning": 80
    },
    "evaluation_delay": 60
  }
}
```

### 6.4 Monitor: I/O Wait Alto (Latência)

```json
{
  "name": "[EC2] I/O Wait Alto — {{host.name}}",
  "type": "metric alert",
  "query": "avg(last_5m):avg:system.cpu.iowait{env:production} by {host} > 50",
  "message": "⚠️ **I/O Wait acima de 50% no host {{host.name}}**\n\n**Impacto:** Operações de disco estão muito lentas. Latência de leitura/escrita elevada.\n\n**Ação:**\n1. Verifique I/O: `iostat -x 1 5`\n2. Identifique processos com alto I/O: `iotop`\n3. Verifique tipo de EBS (gp2 → gp3?)\n\n@slack-alerts",
  "tags": ["env:production", "service:api-backend", "team:platform"],
  "options": {
    "thresholds": {
      "critical": 50,
      "warning": 30
    },
    "evaluation_delay": 60
  }
}
```

### 6.5 Monitor: Tráfego de Rede (Anomaly Detection)

```json
{
  "name": "[EC2] Anomalia de Tráfego — {{host.name}}",
  "type": "query alert",
  "query": "avg(last_1h):anomalies(avg:system.net.bytes_sent{env:production} by {host}, 'agile', 3) >= 1",
  "message": "⚠️ **Anomalia de tráfego de rede detectada em {{host.name}}**\n\n**Impacto:** Pode indicar ataque DDoS, scraping ou vazamento de dados.\n\n**Ação:**\n1. Verifique conexões: `ss -tuln`\n2. Analise tráfego: `iftop`\n3. Verifique Security Groups\n\n@slack-alerts",
  "tags": ["env:production", "service:api-backend", "team:platform"]
}
```

### 6.6 Monitor: Host Não Reportando (Disponibilidade)

```json
{
  "name": "[EC2] Host Sem Dados — {{host.name}}",
  "type": "service check",
  "query": "\"datadog.agent.up\".over(\"env:production\").by(\"host\").last(2).count_by_status()",
  "message": "🚨 **Host {{host.name}} parou de reportar dados!**\n\n**Impacto:** Instância pode estar down. Serviço indisponível.\n\n**Ação:**\n1. Verifique status da instância na AWS Console\n2. Tente SSH: `ssh ec2-user@{{host.ip}}`\n3. Verifique CloudWatch alarm de StatusCheckFailed\n\n@slack-alerts @pagerduty",
  "tags": ["env:production", "team:platform"]
}
```

---

## 7. Validação

### Verificar status completo do Agent

```bash
sudo datadog-agent status
```

### Verificar métricas sendo coletadas

```bash
sudo datadog-agent status | grep -A 20 "Running Checks"
```

### No Datadog UI

1. **Infrastructure → Host Map** — seu EC2 deve aparecer com as tags corretas
2. **Metrics → Explorer** — busque `system.cpu.user` filtrado pelo seu host
3. **Logs → Search** — verifique se logs estão chegando
4. **APM → Services** — verifique se o serviço aparece (se APM configurado)

### Testar um monitor

```bash
# Gerar carga de CPU para testar o monitor (APENAS em ambiente de teste!)
stress --cpu 4 --timeout 300
# Instale com: sudo yum install -y stress (ou sudo apt install -y stress)
```

---

## 8. Troubleshooting

| Problema                | Solução                                                                     |
| ----------------------- | --------------------------------------------------------------------------- |
| Agent não inicia        | `sudo journalctl -u datadog-agent -f`                                       |
| Métricas não aparecem   | Verifique `DD_API_KEY` e `DD_SITE` em `/etc/datadog-agent/datadog.yaml`     |
| Logs não coletados      | Verifique `logs_enabled: true` e permissões do arquivo de log               |
| APM traces não chegam   | Verifique se a porta 8126 está acessível: `curl http://localhost:8126/info` |
| Host não aparece no Map | Aguarde 5 min. Verifique firewall/security group (saída 443 para Datadog)   |

### Portas de saída necessárias (Security Group)

| Porta | Destino                           | Protocolo | Uso                    |
| ----- | --------------------------------- | --------- | ---------------------- |
| 443   | `*.datadoghq.com`                 | HTTPS     | Envio de métricas/logs |
| 10516 | `agent-intake.logs.datadoghq.com` | TCP/TLS   | Envio de logs          |
| 10255 | `trace.agent.datadoghq.com`       | HTTPS     | APM traces             |

---

## 9. Checklist

- [ ] Agent instalado e rodando (`systemctl status datadog-agent`)
- [ ] Tags configuradas corretamente (`env`, `service`, `team`, `project`)
- [ ] Host aparece no **Infrastructure → Host Map**
- [ ] Métricas `system.cpu.user` visíveis no **Metrics Explorer**
- [ ] Coleta de logs habilitada e funcionando
- [ ] Process monitoring habilitado
- [ ] APM habilitado (se aplicável)
- [ ] Monitor de CPU criado e ativo
- [ ] Monitor de Memória criado e ativo
- [ ] Monitor de Disco criado e ativo
- [ ] Monitor de Host não reportando criado e ativo
- [ ] Security Group permite saída na porta 443 para Datadog

---

## 🔗 Referências

- [Datadog Agent Installation](https://docs.datadoghq.com/agent/basic_agent_usage/)
- [Agent Configuration](https://docs.datadoghq.com/agent/configuration/agent-configuration-files/)
- [Log Collection](https://docs.datadoghq.com/logs/log_collection/)
- [APM Setup](https://docs.datadoghq.com/tracing/setup_overview/)

---

## ➡️ E agora?

Servidores monitorados ✅. Próximo ponto cego: o **banco de dados**. A Fase 03 liga Database Monitoring no RDS para você ver cada query lenta, cada lock, cada plano de execução duvidoso.

👉 **[Fase 03 — Enxergando o banco por dentro](../fase-03-rds/README.md)**
