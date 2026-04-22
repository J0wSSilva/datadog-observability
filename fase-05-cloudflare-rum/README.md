# Fase 05 — O que o usuário vê: RUM + Synthetics

> *"Seu p95 de API é 80ms. Seu frontend demora 6 segundos para renderizar a primeira tela. Os dois são verdades ao mesmo tempo — e só o RUM te conta a segunda."*

⏱️ **Tempo real:** 30–40 minutos · 👤 **Por:** [Jonathan Santos Silva](https://www.linkedin.com/in/jhowsantos1999/) · 📦 **Depende de:** [Fase 01](../fase-01-fundacao/README.md) ✅ + site no Cloudflare Pages

---

## 🎯 Backend saudável ≠ usuário feliz

A parte mais ingrata da observabilidade tradicional é que ela para no servidor. Todos os gráficos são verdes, todos os SLOs de API batem — e o usuário está sentado em frente a uma tela branca, praguejando.

**Real User Monitoring (RUM)** muda isso. Um script leve no frontend captura:

- **Core Web Vitals** (LCP, INP, CLS) — os mesmos que o Google usa para SEO
- **Erros JavaScript** com stack trace completo e contexto da sessão
- **Session Replay** — literalmente um vídeo do que o usuário viu (com dados sensíveis mascarados)
- **Traces end-to-end** ligando o clique do botão à query no PostgreSQL

Já o **Synthetic Monitoring** é a sua barreira de *uptime*: testes automatizados rodando de várias regiões do mundo, 24/7, avisando antes do usuário.

Nesta fase cobrimos tudo isso para **SvelteKit, Vite + React e HTML puro**, mais a integração nativa com o **Cloudflare** para ver métricas do CDN (cache hit ratio, bandwidth, threats bloqueadas).

> 🔐 **Segurança:** o `clientToken` do RUM é feito para ser público. Ele só consegue *enviar* eventos — nunca ler. Pode commitar sem medo (mas prefiro manter em env vars por higiene).

## 📖 Nesta fase

1. [Integração Cloudflare (métricas CDN)](#1-integração-cloudflare-métricas-cdn)
2. [Real User Monitoring (RUM)](#2-real-user-monitoring-rum)
3. [Synthetic Monitoring (Uptime)](#3-synthetic-monitoring-uptime)
4. [Monitores para Frontend](#4-monitores-para-frontend)
5. [Validação](#5-validação)
6. [Checklist](#6-checklist)

---

## 1. Integração Cloudflare (métricas CDN)

### 1.1 Criar API Token no Cloudflare

1. Acesse [Cloudflare Dashboard](https://dash.cloudflare.com/)
2. Vá em **My Profile → API Tokens → Create Token**
3. Use o template **Custom token** com as permissões:

| Permissão        | Nível |
| ---------------- | ----- |
| Zone — Zone      | Read  |
| Zone — Analytics | Read  |
| Zone — DNS       | Read  |

4. Selecione a zona (domínio) do seu portfólio
5. Copie o token gerado

### 1.2 Configurar no Datadog

1. No Datadog, vá em **Integrations → Cloudflare**
2. Clique em **Add Account**
3. Preencha:
   - **Account name:** Seu nome descritivo (ex: `portfolio-cloudflare`)
   - **API Token:** Cole o token criado acima
   - **Email:** Seu e-mail da conta Cloudflare
4. Clique em **Install Integration**

### Métricas disponíveis após integração

| Métrica                        | Descrição                       |
| ------------------------------ | ------------------------------- |
| `cloudflare.requests.all`      | Total de requisições            |
| `cloudflare.requests.cached`   | Requisições servidas do cache   |
| `cloudflare.requests.uncached` | Requisições que foram ao origin |
| `cloudflare.bandwidth.all`     | Largura de banda total          |
| `cloudflare.threats.all`       | Ameaças detectadas              |
| `cloudflare.requests.status_*` | Requisições por status code     |
| `cloudflare.cache.hit_ratio`   | Taxa de acerto do cache         |

---

## 2. Real User Monitoring (RUM)

O RUM captura a experiência real dos usuários: page loads, erros JavaScript, Web Vitals e sessões.

### 2.1 Criar uma RUM Application no Datadog

1. No Datadog, vá em **RUM → Applications**
2. Clique em **New Application**
3. Preencha:
   - **Application name:** `portfolio-frontend`
   - **Application type:** JavaScript (JS)
4. Copie o **Client Token** e **Application ID**

### 2.2 Adicionar o snippet RUM ao seu site

Adicione no `<head>` do seu HTML principal (ou no layout raiz do framework):

#### SvelteKit (Cloudflare Pages) ✅ Seu framework

```bash
npm install @datadog/browser-rum
```

Crie o arquivo `src/lib/datadog.ts`:

```typescript
// src/lib/datadog.ts
import { datadogRum } from '@datadog/browser-rum'
import { browser } from '$app/environment'

export function initDatadog() {
  if (!browser) return  // só executa no client-side

  datadogRum.init({
    clientToken: import.meta.env.PUBLIC_DD_CLIENT_TOKEN,
    applicationId: import.meta.env.PUBLIC_DD_APPLICATION_ID,
    site: 'us5.datadoghq.com',
    service: import.meta.env.PUBLIC_DD_SERVICE || 'frontend',
    env: 'production',
    version: import.meta.env.PUBLIC_APP_VERSION || '1.0.0',
    sessionSampleRate: 100,
    sessionReplaySampleRate: 20,
    trackUserInteractions: true,
    trackResources: true,
    trackLongTasks: true,
    defaultPrivacyLevel: 'mask-user-input',
  })

  datadogRum.startSessionReplayRecording()
}
```

Chame no layout raiz `src/routes/+layout.svelte`:

```svelte
<script>
  import { onMount } from 'svelte'
  import { initDatadog } from '$lib/datadog'

  onMount(() => {
    initDatadog()
  })
</script>

<slot />
```

> 💡 **Por que `onMount`?** O SvelteKit faz SSR por padrão. O RUM só funciona no browser — o `onMount` garante que só execute no client-side.

#### Vite + React

```bash
npm install @datadog/browser-rum
```

```typescript
// src/main.tsx — ANTES do ReactDOM.render
import { datadogRum } from '@datadog/browser-rum'

datadogRum.init({
  clientToken: import.meta.env.VITE_DD_CLIENT_TOKEN,
  applicationId: import.meta.env.VITE_DD_APPLICATION_ID,
  site: 'us5.datadoghq.com',
  service: import.meta.env.VITE_DD_SERVICE || 'frontend',
  env: 'production',
  version: import.meta.env.VITE_APP_VERSION || '1.0.0',
  sessionSampleRate: 100,
  sessionReplaySampleRate: 20,
  trackUserInteractions: true,
  trackResources: true,
  trackLongTasks: true,
  defaultPrivacyLevel: 'mask-user-input',
})

datadogRum.startSessionReplayRecording()

// Restante do código...
import ReactDOM from 'react-dom/client'
import App from './App'

ReactDOM.createRoot(document.getElementById('root')!).render(<App />)
```

#### Vite genérico (Vue, Vanilla, Astro)

```typescript
// src/main.ts
import { datadogRum } from '@datadog/browser-rum'

datadogRum.init({
  clientToken: import.meta.env.VITE_DD_CLIENT_TOKEN,
  applicationId: import.meta.env.VITE_DD_APPLICATION_ID,
  site: 'us5.datadoghq.com',
  service: 'frontend',
  env: 'production',
  sessionSampleRate: 100,
  sessionReplaySampleRate: 20,
  trackUserInteractions: true,
  trackResources: true,
  trackLongTasks: true,
})

datadogRum.startSessionReplayRecording()
```

#### React (Create React App / Next.js)

```bash
npm install @datadog/browser-rum
```

```javascript
// src/index.js (CRA) ou pages/_app.tsx (Next.js)
import { datadogRum } from '@datadog/browser-rum'

datadogRum.init({
  clientToken: process.env.REACT_APP_DD_CLIENT_TOKEN,   // CRA
  // clientToken: process.env.NEXT_PUBLIC_DD_CLIENT_TOKEN, // Next.js
  applicationId: process.env.REACT_APP_DD_APPLICATION_ID,
  site: 'us5.datadoghq.com',
  service: 'frontend',
  env: 'production',
  sessionSampleRate: 100,
  sessionReplaySampleRate: 20,
  trackUserInteractions: true,
  trackResources: true,
  trackLongTasks: true,
})

datadogRum.startSessionReplayRecording()
```

#### HTML puro / Vanilla JS

```html
<!-- Datadog RUM — Adicione antes de outros scripts -->
<script
  src="https://www.datadoghq-browser-agent.com/us5/v6/datadog-rum.js"
  type="text/javascript"
></script>
<script>
  window.DD_RUM && window.DD_RUM.init({
    clientToken: '<SEU_CLIENT_TOKEN>',
    applicationId: '<SEU_APPLICATION_ID>',
    site: 'us5.datadoghq.com',
    service: 'portfolio-frontend',
    env: 'production',
    version: '1.0.0',
    sessionSampleRate: 100,
    sessionReplaySampleRate: 20,
    trackUserInteractions: true,
    trackResources: true,
    trackLongTasks: true,
    defaultPrivacyLevel: 'mask-user-input',
  })
  window.DD_RUM && window.DD_RUM.startSessionReplayRecording()
</script>
```

#### Variáveis de ambiente no Cloudflare Pages

No dashboard do Cloudflare Pages, vá em **Settings → Environment Variables**:

| Variável | Framework | Valor |
|----------|-----------|-------|
| `PUBLIC_DD_CLIENT_TOKEN` | SvelteKit | Seu Client Token |
| `PUBLIC_DD_APPLICATION_ID` | SvelteKit | Seu Application ID |
| `PUBLIC_DD_SERVICE` | SvelteKit | Ex: `web-service-01` |
| `VITE_DD_CLIENT_TOKEN` | Vite + React/Vue | Seu Client Token |
| `VITE_DD_APPLICATION_ID` | Vite + React/Vue | Seu Application ID |
| `VITE_DD_SERVICE` | Vite + React/Vue | Ex: `frontend-app` |
| `NEXT_PUBLIC_DD_CLIENT_TOKEN` | Next.js | Seu Client Token |
| `NEXT_PUBLIC_DD_APPLICATION_ID` | Next.js | Seu Application ID |

> ⚠️ **Segurança:** O `clientToken` é público por design — ele só tem permissão de **enviar dados**, nunca ler. Pode ser commitado no código ou exposto como variável de ambiente de build.

#### Arquivo `.env` local para desenvolvimento

```bash
# .env.local (SvelteKit)
PUBLIC_DD_CLIENT_TOKEN=pub_xxxxxxxxxxxx
PUBLIC_DD_APPLICATION_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
PUBLIC_DD_SERVICE=web-service-01
PUBLIC_APP_VERSION=1.0.0

# .env.local (Vite + React)
VITE_DD_CLIENT_TOKEN=pub_xxxxxxxxxxxx
VITE_DD_APPLICATION_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
VITE_DD_SERVICE=frontend-app
```

---

## 3. Synthetic Monitoring (Uptime)

### 3.1 Criar um API Test (uptime do site)

1. No Datadog, vá em **Synthetic Monitoring → Tests**
2. Clique em **New Test → API Test**
3. Configure:

| Campo            | Valor                                      |
| ---------------- | ------------------------------------------ |
| **Request type** | HTTP                                       |
| **URL**          | `https://seu-portfolio.pages.dev`          |
| **Method**       | GET                                        |
| **Name**         | `[Synthetics] Portfolio Uptime`            |
| **Locations**    | São Paulo, Virginia, Frankfurt (3+ locais) |
| **Frequency**    | Every 5 minutes                            |

4. **Assertions** (condições de sucesso):

```
✅ Status code is 200
✅ Response time is less than 3000ms
✅ Body contains "Portfolio"  (ou texto do seu site)
```

5. **Tags:**

```
env:production
service:portfolio-frontend
team:frontend
project:portfolio
```

6. **Notifications:** Configure alerta para Slack/Email se o teste falhar

### 3.2 Criar um Browser Test (fluxo completo)

1. **Synthetic Monitoring → Tests → New Test → Browser Test**
2. **URL:** `https://seu-portfolio.pages.dev`
3. **Gravar o fluxo:**
   - Página carregou
   - Navegar para seção "Projetos"
   - Verificar que um projeto aparece
   - Navegar para seção "Contato"
   - Verificar que o formulário existe
4. **Frequência:** Every 1 hour
5. **Locais:** 2–3 regiões

> 💡 Browser Tests são ótimos para portfólio: demonstram que você monitora a experiência do usuário end-to-end.

---

## 4. Monitores para Frontend

### 4.1 Monitor: Page Load Lento (Latência)

```json
{
  "name": "[Frontend] Page Load Lento — portfolio",
  "type": "rum alert",
  "query": "rum(\"view.loading_time\").rollup(\"p75\").by(\"view.url_path\").last(\"15m\") > 5000",
  "message": "⚠️ **Page load p75 acima de 5 segundos no portfólio**\n\n**Impacto:** Visitantes podem abandonar o site. SEO negativamente impactado.\n\n**Ação:**\n1. Verifique **RUM → Performance → Views** para identificar a página lenta\n2. Analise o waterfall de recursos (imagens grandes? JS pesado?)\n3. Verifique cache hit ratio no Cloudflare\n4. Otimize imagens (WebP), lazy load, code splitting\n\n@slack-frontend",
  "tags": ["env:production", "service:portfolio-frontend", "team:frontend"],
  "options": {
    "thresholds": {
      "critical": 5000,
      "warning": 3000
    }
  }
}
```

### 4.2 Monitor: Erros JavaScript (Erros)

```json
{
  "name": "[Frontend] Erros JS Elevados — portfolio",
  "type": "rum alert",
  "query": "rum(\"error.count\").rollup(\"sum\").last(\"15m\") > 50",
  "message": "🚨 **Mais de 50 erros JS nos últimos 15 minutos**\n\n**Impacto:** Funcionalidades quebradas para os usuários.\n\n**Ação:**\n1. Verifique **RUM → Errors** para ver stack traces\n2. Filtre por browser/OS para identificar padrão\n3. Verifique se houve deploy recente\n4. Corrija e faça rollback se necessário\n\n@slack-frontend",
  "tags": ["env:production", "service:portfolio-frontend", "team:frontend"],
  "options": {
    "thresholds": {
      "critical": 50,
      "warning": 10
    }
  }
}
```

### 4.3 Monitor: Core Web Vitals (Saturação)

```json
{
  "name": "[Frontend] Core Web Vitals Degradados",
  "type": "rum alert",
  "query": "rum(\"view.largest_contentful_paint\").rollup(\"p75\").last(\"1h\") > 2500",
  "message": "⚠️ **LCP (Largest Contentful Paint) p75 acima de 2.5s**\n\n**Impacto:** Google considera LCP > 2.5s como 'Needs Improvement'. Impacta SEO.\n\n**Referência Core Web Vitals:**\n- LCP: Bom < 2.5s | Ruim > 4s\n- FID/INP: Bom < 100ms | Ruim > 300ms\n- CLS: Bom < 0.1 | Ruim > 0.25\n\n**Ação:**\n1. Otimize o maior elemento visível (hero image, heading)\n2. Preload de fontes e imagens críticas\n3. Server-side rendering se possível\n\n@slack-frontend",
  "tags": ["env:production", "service:portfolio-frontend", "team:frontend"]
}
```

### 4.4 Monitor: Synthetic Test Falhando (Disponibilidade)

```json
{
  "name": "[Synthetics] Portfolio Down",
  "type": "synthetics alert",
  "message": "🚨 **Site do portfólio está DOWN!**\n\nO teste synthetic falhou em múltiplas localidades.\n\n**Ação:**\n1. Verifique o Cloudflare Pages dashboard\n2. Verifique se o DNS está resolvendo corretamente\n3. Verifique se houve deploy recente que quebrou o build\n4. Verifique status do Cloudflare: https://www.cloudflarestatus.com/\n\n@slack-alerts @pagerduty",
  "tags": ["env:production", "service:portfolio-frontend", "team:frontend"]
}
```

---

## 5. Validação

### Verificar integração Cloudflare

1. **Metrics → Explorer** → busque `cloudflare.requests.all`
2. Dados devem aparecer em 5–10 minutos

### Verificar RUM

1. Acesse seu site em uma aba anônima
2. Navegue por 2–3 páginas
3. No Datadog: **RUM → Sessions** — sua sessão deve aparecer em ~1 min
4. **RUM → Performance** — verifique Web Vitals

### Verificar Synthetics

1. **Synthetic Monitoring → Tests** — seu teste deve estar verde
2. Clique no teste para ver o histórico de execuções
3. Verifique o response time por localidade

### Teste rápido do RUM (Console do browser)

```javascript
// Abra o DevTools (F12) no seu site e execute:
window.DD_RUM && console.log('RUM ativo:', window.DD_RUM.getInternalContext())
```

---

## 6. Checklist

- [ ] API Token do Cloudflare criado com permissões corretas
- [ ] Integração Cloudflare configurada no Datadog
- [ ] Métricas Cloudflare visíveis no Metrics Explorer
- [ ] RUM Application criada no Datadog
- [ ] Snippet RUM adicionado ao site (HTML ou via npm)
- [ ] Client Token e Application ID configurados
- [ ] Sessões RUM visíveis em **RUM → Sessions**
- [ ] Web Vitals sendo coletados em **RUM → Performance**
- [ ] Synthetic API Test criado e passando (site retorna 200)
- [ ] (Opcional) Synthetic Browser Test criado
- [ ] Monitor de Page Load criado
- [ ] Monitor de Erros JS criado
- [ ] Monitor de Core Web Vitals criado

---

## 🔗 Referências

- [Datadog Cloudflare Integration](https://docs.datadoghq.com/integrations/cloudflare/)
- [RUM Browser SDK](https://docs.datadoghq.com/real_user_monitoring/browser/)
- [Synthetic Monitoring](https://docs.datadoghq.com/synthetics/)
- [Core Web Vitals — Google](https://web.dev/vitals/)

---

## ➡️ E agora?

Coletamos de tudo — agora é hora de **costurar tudo numa história única**. A Fase 06 monta o dashboard executivo e define os SLOs que vão guiar os alertas depois.

👉 **[Fase 06 — Amarrando tudo](../fase-06-dashboard/README.md)**
