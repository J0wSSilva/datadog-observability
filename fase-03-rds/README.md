# Fase 03 — Enxergando o banco por dentro (RDS + DBM)

> *"CPU alta no banco raramente é o problema — é o sintoma. O problema está escondido numa query que está lockando tabela há 40 minutos. CloudWatch não te mostra isso. DBM mostra."*

⏱️ **Tempo real:** 30–45 minutos · 👤 **Por:** [Jonathan Santos Silva](https://www.linkedin.com/in/jhowsantos1999/) · 📦 **Depende de:** [Fase 01](../fase-01-fundacao/README.md) ✅

---

## 🎯 A diferença entre "métricas de banco" e "entender o banco"

Com a integração AWS da Fase 01 já pronta, você já recebe métricas **externas** do RDS (CPU, IOPS, conexões). Isso é útil para ter a visão geral — mas é como olhar um carro pela janela.

**Database Monitoring (DBM)** abre o capô. Ele entra no PostgreSQL via usuário dedicado e te mostra:

- **Quais queries estão rodando agora** (e quanto tempo levam)
- **Histórico de queries lentas** (via `pg_stat_statements`)
- **Locks, deadlocks, conexões idle in transaction** (o pesadelo dos DBAs)
- **Plan changes** — quando o PostgreSQL decide mudar o plano de execução e você quer saber *por quê*

Nesta fase configuramos tudo isso num RDS PostgreSQL 15 — incluindo a parte chata: Parameter Group customizado, `shared_preload_libraries`, reboot controlado.

> ⚠️ **Armadilha que peguei na prática:** o Agent exige SSL (`ssl: require`) para conectar em RDS — o default do check `postgres` não ativa isso, e você ganha um `no pg_hba.conf entry` que parece erro de permissão, mas é TLS. Anotado na seção de troubleshooting.

## 📖 Nesta fase

1. [Métricas automáticas via CloudWatch](#1-métricas-automáticas-via-cloudwatch)
2. [Configurar Database Monitoring (DBM)](#2-configurar-database-monitoring-dbm)
3. [Monitores — 4 Sinais de Ouro para RDS](#3-monitores--4-sinais-de-ouro-para-rds)
4. [Validação](#4-validação)
5. [Checklist](#5-checklist)

---

## 1. Métricas automáticas via CloudWatch

Se a [Fase 01](../fase-01-fundacao/README.md) foi concluída com o namespace `AWS/RDS` habilitado, as seguintes métricas já estão sendo coletadas **automaticamente**:

| Métrica                               | Descrição                                |
| ------------------------------------- | ---------------------------------------- |
| `aws.rds.cpuutilization`              | % de uso de CPU                          |
| `aws.rds.database_connections`        | Número de conexões ativas                |
| `aws.rds.free_storage_space`          | Espaço livre em disco (bytes)            |
| `aws.rds.freeable_memory`             | Memória disponível (bytes)               |
| `aws.rds.read_latency`                | Latência média de leitura (segundos)     |
| `aws.rds.write_latency`               | Latência média de escrita (segundos)     |
| `aws.rds.read_iops`                   | Operações de leitura por segundo         |
| `aws.rds.write_iops`                  | Operações de escrita por segundo         |
| `aws.rds.network_receive_throughput`  | Bytes recebidos por segundo              |
| `aws.rds.network_transmit_throughput` | Bytes enviados por segundo               |
| `aws.rds.replica_lag`                 | Lag de replicação (se usar Read Replica) |

### Verificar métricas no Datadog

1. Vá em **Metrics → Explorer**
2. Busque por `aws.rds.cpuutilization`
3. Filtre por `dbinstanceidentifier:<nome-da-instancia>`

> ⚠️ Métricas CloudWatch têm **delay de 5–15 minutos**. Use `evaluation_delay: 900` nos monitores para evitar falsos positivos.

---

## 2. Configurar Database Monitoring (DBM)

O DBM permite ver queries individuais, planos de execução e métricas de performance por query. **Requer o Datadog Agent instalado em um EC2 com acesso ao RDS.**

### 2.1 Criar usuário de monitoramento no RDS

#### Para MySQL / Aurora MySQL

Conecte no banco:

```bash
mysql -h <RDS_ENDPOINT> -u admin -p
```

Execute:

```sql
-- Criar usuário dedicado para o Datadog
CREATE USER 'datadog'@'%' IDENTIFIED BY '<SENHA_SEGURA_AQUI>';

-- Permissões para DBM
GRANT REPLICATION CLIENT ON *.* TO 'datadog'@'%';
GRANT PROCESS ON *.* TO 'datadog'@'%';

-- Performance Schema (necessário para DBM)
GRANT SELECT ON performance_schema.* TO 'datadog'@'%';

-- (Opcional) Para ver schemas e tabelas
GRANT SELECT ON information_schema.* TO 'datadog'@'%';

-- Aplicar
FLUSH PRIVILEGES;
```

#### Para PostgreSQL / Aurora PostgreSQL

Conecte no banco:

```bash
psql -h <RDS_ENDPOINT> -U postgres
```

Execute:

```sql
-- Criar usuário dedicado para o Datadog
CREATE USER datadog WITH PASSWORD '<SENHA_SEGURA_AQUI>';

-- Permissões para DBM
GRANT pg_monitor TO datadog;

-- Habilitar pg_stat_statements (necessário para DBM)
-- NOTA: Isso requer que o Parameter Group do RDS tenha:
--   shared_preload_libraries = 'pg_stat_statements'
--   pg_stat_statements.track = 'all'
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;

-- Dar acesso ao schema
GRANT SELECT ON pg_stat_statements TO datadog;
```

### 2.2 Habilitar Performance Schema / pg_stat_statements no RDS

#### MySQL — Parameter Group

No console AWS (ou via CLI):

```bash
aws rds modify-db-parameter-group \
  --db-parameter-group-name <NOME_DO_PARAMETER_GROUP> \
  --parameters \
    "ParameterName=performance_schema,ParameterValue=1,ApplyMethod=pending-reboot" \
    "ParameterName=performance_schema_consumer_events_statements_current,ParameterValue=ON,ApplyMethod=pending-reboot" \
    "ParameterName=performance_schema_consumer_events_statements_history,ParameterValue=ON,ApplyMethod=pending-reboot" \
    "ParameterName=performance_schema_consumer_events_statements_history_long,ParameterValue=ON,ApplyMethod=pending-reboot"
```

> ⚠️ Requer **reboot** da instância RDS após a mudança.

#### PostgreSQL — Parameter Group

```bash
aws rds modify-db-parameter-group \
  --db-parameter-group-name <NOME_DO_PARAMETER_GROUP> \
  --parameters \
    "ParameterName=shared_preload_libraries,ParameterValue=pg_stat_statements,ApplyMethod=pending-reboot" \
    "ParameterName=pg_stat_statements.track,ParameterValue=all,ApplyMethod=pending-reboot"
```

### 2.3 Configurar o Agent para DBM

No EC2 onde o Agent está instalado (deve ter acesso de rede ao RDS):

#### MySQL

```bash
sudo tee /etc/datadog-agent/conf.d/mysql.d/conf.yaml << 'EOF'
init_config:

instances:
  - host: <RDS_ENDPOINT>
    port: 3306
    username: datadog
    password: <SENHA_SEGURA_AQUI>
    dbm: true
    tags:
      - env:production
      - service:database
      - team:platform
      - project:portfolio
      - db_engine:mysql
    options:
      replication: false
      extra_status_metrics: true
      extra_innodb_metrics: true
      schema_size_metrics: true
EOF
```

#### PostgreSQL

```bash
sudo tee /etc/datadog-agent/conf.d/postgres.d/conf.yaml << 'EOF'
init_config:

instances:
  - host: <RDS_ENDPOINT>
    port: 5432
    username: datadog
    password: <SENHA_SEGURA_AQUI>
    dbm: true
    dbname: postgres
    tags:
      - env:production
      - service:database
      - team:platform
      - project:portfolio
      - db_engine:postgresql
    collect_activity_metrics: true
    collect_database_size_metrics: true
EOF
```

### Reiniciar o Agent

```bash
sudo systemctl restart datadog-agent
sudo datadog-agent status | grep -A 10 "mysql\|postgres"
```

---

## 3. Monitores — 4 Sinais de Ouro para RDS

### 3.1 Monitor: CPU Alta (Saturação)

```json
{
  "name": "[RDS] CPU Alta — {{dbinstanceidentifier.name}}",
  "type": "metric alert",
  "query": "avg(last_10m):avg:aws.rds.cpuutilization{env:production} by {dbinstanceidentifier} > 90",
  "message": "🚨 **CPU acima de 90% no RDS {{dbinstanceidentifier.name}}**\n\n**Impacto:** Queries ficam lentas. Timeouts de conexão podem ocorrer.\n\n**Ação:**\n1. Verifique queries lentas no **Database Monitoring → Query Metrics**\n2. Identifique queries sem índice: `EXPLAIN` nas top queries\n3. Considere scale-up da instância RDS\n4. Verifique se há lock contention\n\n**Runbook:** <LINK_DO_RUNBOOK>\n\n@slack-alerts @equipe-dba",
  "tags": ["env:production", "service:database", "team:platform"],
  "options": {
    "thresholds": {
      "critical": 90,
      "warning": 75
    },
    "evaluation_delay": 900,
    "notify_no_data": true,
    "no_data_timeframe": 30
  }
}
```

### 3.2 Monitor: Conexões Altas (Saturação)

```json
{
  "name": "[RDS] Conexões Altas — {{dbinstanceidentifier.name}}",
  "type": "metric alert",
  "query": "avg(last_5m):avg:aws.rds.database_connections{env:production} by {dbinstanceidentifier} > 80",
  "message": "⚠️ **Mais de 80 conexões ativas no RDS {{dbinstanceidentifier.name}}**\n\n**Impacto:** Risco de atingir o max_connections. Novas conexões serão recusadas.\n\n**Ação:**\n1. Verifique `SHOW PROCESSLIST` (MySQL) ou `pg_stat_activity` (PostgreSQL)\n2. Identifique conexões idle: feche as que não estão em uso\n3. Verifique se o connection pooling está configurado (PgBouncer, ProxySQL)\n4. Considere aumentar `max_connections` no Parameter Group\n\n**Limite padrão por instância:**\n- db.t3.micro: ~66 conexões\n- db.t3.medium: ~150 conexões\n- db.r5.large: ~600 conexões\n\n@slack-alerts",
  "tags": ["env:production", "service:database", "team:platform"],
  "options": {
    "thresholds": {
      "critical": 100,
      "warning": 80
    },
    "evaluation_delay": 900
  }
}
```

### 3.3 Monitor: Espaço em Disco (Saturação)

```json
{
  "name": "[RDS] Disco Baixo — {{dbinstanceidentifier.name}}",
  "type": "metric alert",
  "query": "avg(last_15m):avg:aws.rds.free_storage_space{env:production} by {dbinstanceidentifier} < 1073741824",
  "message": "🚨 **Menos de 1GB de espaço livre no RDS {{dbinstanceidentifier.name}}**\n\n**Impacto:** Banco pode ficar read-only. Dados podem ser perdidos.\n\n**Ação:**\n1. Verifique tabelas grandes: `SELECT table_name, data_length FROM information_schema.tables ORDER BY data_length DESC`\n2. Limpe dados antigos / tabelas temporárias\n3. Aumente o storage via Console AWS (sem downtime para gp2/gp3)\n4. Ative storage autoscaling se não estiver habilitado\n\n@slack-alerts @equipe-dba",
  "tags": ["env:production", "service:database", "team:platform"],
  "options": {
    "thresholds": {
      "critical": 1073741824,
      "warning": 5368709120
    },
    "evaluation_delay": 900
  }
}
```

### 3.4 Monitor: Latência de Leitura (Latência)

```json
{
  "name": "[RDS] Latência de Leitura Alta — {{dbinstanceidentifier.name}}",
  "type": "metric alert",
  "query": "avg(last_10m):avg:aws.rds.read_latency{env:production} by {dbinstanceidentifier} > 0.05",
  "message": "⚠️ **Latência de leitura acima de 50ms no RDS {{dbinstanceidentifier.name}}**\n\n**Impacto:** Queries SELECT estão lentas. Impacto direto na experiência do usuário.\n\n**Ação:**\n1. Verifique queries lentas no DBM\n2. Verifique IOPS consumido vs provisionado\n3. Considere migrar de gp2 para gp3 ou io1\n4. Adicione índices faltantes\n\n@slack-alerts",
  "tags": ["env:production", "service:database", "team:platform"],
  "options": {
    "thresholds": {
      "critical": 0.05,
      "warning": 0.01
    },
    "evaluation_delay": 900
  }
}
```

### 3.5 Monitor: Latência de Escrita (Latência)

```json
{
  "name": "[RDS] Latência de Escrita Alta — {{dbinstanceidentifier.name}}",
  "type": "metric alert",
  "query": "avg(last_10m):avg:aws.rds.write_latency{env:production} by {dbinstanceidentifier} > 0.05",
  "message": "⚠️ **Latência de escrita acima de 50ms no RDS {{dbinstanceidentifier.name}}**\n\n**Impacto:** Operações INSERT/UPDATE/DELETE lentas. Possível lock contention.\n\n**Ação:**\n1. Verifique locks: `SHOW ENGINE INNODB STATUS` (MySQL) ou `pg_locks` (PostgreSQL)\n2. Verifique se há transações longas abertas\n3. Verifique IOPS e considere upgrade de storage\n\n@slack-alerts",
  "tags": ["env:production", "service:database", "team:platform"],
  "options": {
    "thresholds": {
      "critical": 0.05,
      "warning": 0.01
    },
    "evaluation_delay": 900
  }
}
```

### 3.6 Monitor: Replica Lag (se usar Read Replicas)

```json
{
  "name": "[RDS] Replica Lag Alto — {{dbinstanceidentifier.name}}",
  "type": "metric alert",
  "query": "avg(last_10m):avg:aws.rds.replica_lag{env:production} by {dbinstanceidentifier} > 30",
  "message": "⚠️ **Replica lag acima de 30s no RDS {{dbinstanceidentifier.name}}**\n\n**Impacto:** Dados desatualizados na réplica. Leituras inconsistentes.\n\n**Ação:**\n1. Verifique carga de escrita no primário\n2. Verifique se a réplica tem recursos suficientes\n3. Verifique long-running transactions no primário\n\n@slack-alerts",
  "tags": ["env:production", "service:database", "team:platform"],
  "options": {
    "thresholds": {
      "critical": 60,
      "warning": 30
    },
    "evaluation_delay": 900
  }
}
```

---

## 4. Validação

### Verificar integração CloudWatch

```bash
# No Datadog UI: Metrics → Explorer
# Busque: aws.rds.cpuutilization
# Filtre: dbinstanceidentifier:<nome-da-instancia>
```

### Verificar DBM

1. **Database Monitoring → Query Metrics** — deve mostrar top queries
2. **Database Monitoring → Query Samples** — deve mostrar explain plans
3. **Database Monitoring → Host Metrics** — deve mostrar métricas do host RDS

### Verificar check do Agent

```bash
sudo datadog-agent check mysql   # ou postgres
```

### Testar conectividade Agent → RDS

```bash
# MySQL
mysql -h <RDS_ENDPOINT> -u datadog -p -e "SELECT 1"

# PostgreSQL
psql -h <RDS_ENDPOINT> -U datadog -d postgres -c "SELECT 1"
```

---

## 5. Checklist

- [ ] Métricas CloudWatch do RDS visíveis no Metrics Explorer
- [ ] Usuário `datadog` criado no banco com permissões corretas
- [ ] Performance Schema (MySQL) ou pg_stat_statements (PostgreSQL) habilitado
- [ ] Agent configurado com `dbm: true` para a instância RDS
- [ ] Check do Agent passando sem erros (`datadog-agent check mysql/postgres`)
- [ ] Query Metrics visíveis no **Database Monitoring**
- [ ] Monitor de CPU RDS criado
- [ ] Monitor de Conexões criado
- [ ] Monitor de Disco criado
- [ ] Monitor de Latência de Leitura criado
- [ ] Monitor de Latência de Escrita criado
- [ ] `evaluation_delay: 900` configurado em todos os monitores RDS

---

## 🔗 Referências

- [Datadog Database Monitoring — MySQL](https://docs.datadoghq.com/database_monitoring/setup_mysql/)
- [Datadog Database Monitoring — PostgreSQL](https://docs.datadoghq.com/database_monitoring/setup_postgres/)
- [AWS RDS Integration](https://docs.datadoghq.com/integrations/amazon_rds/)

---

## ➡️ E agora?

Infra e banco resolvidos. Agora olhamos para **o que constrói e entrega o código**: os pipelines de CI/CD. A Fase 04 liga o GitHub Actions ao Datadog — em três cliques.

👉 **[Fase 04 — CI Visibility](../fase-04-github-actions/README.md)**
