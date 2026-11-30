# hirebuddha.com

The marketing website for **HireBuddha**, a product of Buddha Cognitive Lab Private Limited. Next.js 16 (App Router, Turbopack), React 19, every page statically generated except `/api/lead`.

> Next.js 16 differs from older versions. Check `node_modules/next/dist/docs/` before changing framework code (see `AGENTS.md`).

## Setup

```bash
npm ci
cp .env.example .env.local   # then fill in the values
npm run dev                  # http://localhost:3000
```

| Script | What it does |
|---|---|
| `npm run dev` | Development server |
| `npm run build` / `npm start` | Production build and server |
| `npm run lint` / `npm run typecheck` | ESLint and `tsc --noEmit` |
| `npm run smoke` | Checks a running build: every route at desktop and phone size, metadata, legal identity, placeholders, e-mail addresses, headers, the lead API and keyboard access. Set `BASE_URL` (default `http://localhost:3100`) and, if Playwright's Chromium isn't installed, `CHROMIUM_PATH` |
| `.\deploy\azure-vm\deploy.ps1` | Builds the Docker image and deploys it to the Azure VM (see Deploying) |

CI (`.github/workflows/ci.yml`) runs lint, typecheck, build and the smoke test on every push and pull request.

## Environment variables

All are listed in [`.env.example`](.env.example). `NEXT_PUBLIC_*` values are fixed at **build** time.

* **Pragya:** `NEXT_PUBLIC_HIREBUDDHA_VOICE_WSS` (the FluidBuddha gateway, `wss://gateway.fluidbuddha.com`), `NEXT_PUBLIC_FB_KEY` (the widget key, required in production), `NEXT_PUBLIC_FB_INTELLIGENCE`, `NEXT_PUBLIC_FB_DESIGN`. A production build without the backend or the key shows "Pragya is offline" rather than a chat that can't answer. Production values live in `deploy/azure-vm/build.env`.
* **Contact form:** `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`, `SMTP_USER`, `SMTP_PASS`, `LEAD_TO` (default `contact@hirebuddha.com`), `LEAD_FROM`, `LEAD_ALLOWED_ORIGINS`. Without SMTP the form tells visitors to write to `contact@` instead of pretending to succeed.

## Where things live

| What | Where |
|---|---|
| Company identity (legal name, CIN, registered office, phone, mailboxes, Grievance Officer, app URLs) | `src/config/company.ts`, the single source. Also update `public/.well-known/security.txt` if the contact changes |
| Legal pages | Markdown in `src/content/legal/`, with `{{tokens}}` filled from the company config by `src/components/legal/LegalPage.tsx`. The sub-processor table is shared by `/privacy` and `/subprocessors`. Change `LEGAL_UPDATED` in the config when a text changes |
| Per-page metadata | `buildMetadata()` in `src/lib/metadata.ts` (title, description, canonical, Open Graph, Twitter). Every page must use it |
| Connections named on the site | `CONNECTIONS` in `src/lib/site.ts`. Name only what is built, and keep it in step with privacy section 6 |
| Copy and data | `src/lib/` (`site.ts`, `content.ts`, `icp.ts`, `arcs.ts`) |
| Security headers (CSP, HSTS, …) | `next.config.ts` |

## Pragya (the FluidBuddha agent)

"Talk to Pragya" embeds FluidBuddha's agent. Nothing loads until a visitor clicks it: they see an AI and voice disclosure, the gateway's `/healthz` is checked, and only then is the SDK fetched from `https://gateway.fluidbuddha.com/sdk/fluid-buddha.global.js`, so it always matches the backend. The few types the site uses are copied into `src/types/fluid-buddha.ts`. Setup, the widget key and troubleshooting: [docs/deployment/pragya-integration.md](docs/deployment/pragya-integration.md).

## Deploying

The site runs as a Docker container on the **FluidBuddha Azure VM** (`vm-fb-prod-01`), behind FluidBuddha's Caddy, which handles HTTPS. Everything is in [docs/deployment/](docs/deployment/README.md):

- [README](docs/deployment/README.md): how it fits together, the first launch step by step, routine deploys
- [fluidbuddha-edge-change.md](docs/deployment/fluidbuddha-edge-change.md): the one-time change in the fluid-buddha repo
- [godaddy-dns.md](docs/deployment/godaddy-dns.md): DNS records
- [maintenance.md](docs/deployment/maintenance.md): rollback, logs, content changes, upgrades, incidents, manual steps

Routine deploy, from a clean `main`:

```powershell
powershell -ExecutionPolicy Bypass -File .\deploy\azure-vm\deploy.ps1
```

Then run `npm run smoke` with `BASE_URL=https://hirebuddha.com`.
