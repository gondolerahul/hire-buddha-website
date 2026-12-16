# Deploying hirebuddha.com

**Last updated:** 30 November 2026 (status re-checked 16 December 2026)

> **Just want to know what to do next?** Follow **[STEP-BY-STEP.md](STEP-BY-STEP.md)**. It is the single checklist, with the current status. The rest of this folder explains the design.

hirebuddha.com runs on the **same Azure VM as FluidBuddha** (`vm-fb-prod-01`, `20.219.167.194`, Central India). It is a Docker container next to FluidBuddha's containers, and FluidBuddha's Caddy serves it over HTTPS. This folder covers deploying, operating and maintaining it, both by script and by hand.

| Document | What it covers |
|---|---|
| **This page** | How it fits together, the first launch step by step, routine deploys |
| [fluidbuddha-edge-change.md](fluidbuddha-edge-change.md) | The one-time change in the **fluid-buddha** repo that lets its Caddy serve a second site ([patch](fluidbuddha-edge.patch)) |
| [godaddy-dns.md](godaddy-dns.md) | Every DNS change at GoDaddy, in order, with checks |
| [pragya-integration.md](pragya-integration.md) | Connecting "Talk to Pragya" to FluidBuddha, and what you need to do |
| [maintenance.md](maintenance.md) | Runbook: deploy, roll back, logs, content changes, upgrades, incidents, manual steps without the script |
| [../connector-approvals-status-2026-11-30.md](../connector-approvals-status-2026-11-30.md) | What is still pending for the Google, YouTube, Meta, WhatsApp, LinkedIn, X and Microsoft approvals |
| [../website-audit-2026-11-30.md](../website-audit-2026-11-30.md) | The pre-deployment audit and what this change fixed |

---

## 1. How it fits together

```
Visitor ──HTTPS──▶ 20.219.167.194 (Azure NSG: 80, 443 open)
                     │
                     ▼
        ┌──────────────────────────── vm-fb-prod-01 (Ubuntu 24.04, Docker) ─────────────────────────┐
        │  fluidbuddha-edge-1  (Caddy, owns :80/:443, Let's Encrypt certificates)                     │
        │    ├─ fluidbuddha.com, app., gateway.fluidbuddha.com ─▶ FluidBuddha containers (unchanged)  │
        │    └─ import /etc/caddy/sites.d/*.caddy  ◀── /opt/edge-sites/hirebuddha.caddy               │
        │           hirebuddha.com      ─▶ hirebuddha-web:3000  (over the `edge-sites` network)        │
        │           www.hirebuddha.com  ─▶ 301 to https://hirebuddha.com                              │
        │                                                                                             │
        │  hirebuddha-web-1  (this repo: Next.js standalone server, 512 MB cap, no host ports)         │
        └─────────────────────────────────────────────────────────────────────────────────────────────┘
                     │ visitor's browser, when they click "Talk to Pragya"
                     ▼
        gateway.fluidbuddha.com  (same VM: Pragya's SDK, chat and voice WebSocket)
```

| Piece | Where |
|---|---|
| Image | `acrfbprodx47mf6.azurecr.io/hirebuddha/website:<git sha>`, in FluidBuddha's registry, under its own `hirebuddha/` repository |
| Image recipe | [`Dockerfile`](../../Dockerfile). Build-time settings are in [`deploy/azure-vm/build.env`](../../deploy/azure-vm/build.env) |
| Compose project | `hirebuddha` ([`deploy/azure-vm/docker-compose.yml`](../../deploy/azure-vm/docker-compose.yml)), separate from the `fluidbuddha` project |
| Caddy site file | [`deploy/azure-vm/hirebuddha.caddy`](../../deploy/azure-vm/hirebuddha.caddy), copied to `/opt/edge-sites/hirebuddha.caddy` |
| VM deploy script | [`deploy/azure-vm/hirebuddha-deploy`](../../deploy/azure-vm/hirebuddha-deploy). It rolls back by itself if a release does not come up healthy |
| Operator command on the VM | `hirebuddha status | logs | releases | rollback <sha> | edge-check | stop` ([source](../../deploy/azure-vm/hirebuddha)) |
| Deploy from your laptop | [`deploy/azure-vm/deploy.ps1`](../../deploy/azure-vm/deploy.ps1): build, push, then deploy through Azure Run Command (no SSH) |
| Runtime settings | `/opt/hirebuddha/web.env` (mode 600), made from [`deploy/azure-vm/web.env`](../../deploy/azure-vm/web.env) plus `SMTP_PASS` from Key Vault secret `HB-SMTP-PASS` in `kv-fb-prod-x47mf6` |
| On the VM | `/opt/hirebuddha/{releases/<sha>, current, .env, web.env, releases.log}`, logs in `/var/log/hirebuddha/` |

**Why this design:**
- FluidBuddha's Caddy owns ports 80 and 443, and its Caddyfile ships with every FluidBuddha release, so hand edits on the VM are lost. With one small, generic change in fluid-buddha, any site can drop a file into `/opt/edge-sites`. After that, the two products deploy independently.
- No new Azure resources and no new cost. It uses the same VM, registry, Key Vault and managed identity. The site uses about 80 MB of RAM; the VM had 6.2 GB available on 30 Nov 2026.
- Security headers (CSP, HSTS and the rest) are set in `next.config.ts`, so they are reviewed and deployed with the code. Caddy only hides its name.

**Trade-offs to know about:**
- A FluidBuddha outage, VM reboot (unattended upgrades reboot at 03:00 IST when needed) or VM resize also takes hirebuddha.com down. Both come back on their own (`restart: unless-stopped`).
- If FluidBuddha is ever **rolled back** to a release from before the edge change, its Caddy stops importing the hirebuddha site until FluidBuddha is deployed forward again.
- FluidBuddha's watchdog e-mails an alert if any container on the VM is unhealthy, including this one.

---

## 2. First launch, step by step

Who does each step: **You** = the owner (Azure, GitHub and GoDaddy access), **Script** = `deploy.ps1`.

| # | Step | Who | Done when |
|---|---|---|---|
| 0 | Prerequisites on the laptop: Docker Desktop running, Azure CLI signed in (`az account show` shows *Pay-As-You-Go*) | You | Both work |
| 1 | **Merge this branch** (`deploy/azure-vm`) into `main` | You | CI is green |
| 2 | ✅ **Done 2 Dec 2026** (fluid-buddha PR #39, released `01d1817`). It adds a safety check that sets aside any site file that fails validation. **FluidBuddha edge change**: apply [fluidbuddha-edge.patch](fluidbuddha-edge.patch) in the fluid-buddha repo, open a PR and merge it after its CI passes, then run its **Release** workflow and approve it ([details](fluidbuddha-edge-change.md)) | You | `docker network inspect edge-sites` on the VM lists `fluidbuddha-edge-1` |
| 3 | **SMTP password** for the contact form: turn on Authenticated SMTP for `support@hirebuddha.com` in Microsoft 365, then `az keyvault secret set --vault-name kv-fb-prod-x47mf6 --name HB-SMTP-PASS --value "<password>"`. You can skip this for now; the form then points visitors to contact@ | You | Secret exists |
| 4 | **Pragya key**: register hirebuddha.com in the FluidBuddha console and put the `fbk_…` key in `deploy/azure-vm/build.env` ([details](pragya-integration.md)). You can skip this for now; Pragya then shows "offline" with contact options | You | Key committed |
| 5 | **Stage the release** (no traffic yet): `powershell -ExecutionPolicy Bypass -File .\deploy\azure-vm\deploy.ps1` | Script | Ends with `HB_DEPLOY_EXIT=0` and "The edge reaches hirebuddha-web:3000" |
| 6 | **DNS cutover** at GoDaddy: `@` A record from `34.60.58.173` to `20.219.167.194` ([details](godaddy-dns.md), steps 1–2) | You | `Resolve-DnsName hirebuddha.com -Server 8.8.8.8` returns `20.219.167.194` |
| 7 | **Turn on the site in Caddy**: `.\deploy\azure-vm\deploy.ps1 -Edge`. Caddy gets the certificates for `hirebuddha.com` and `www` within about a minute | Script | `https://hirebuddha.com` loads with a valid certificate |
| 8 | **Verify**: `$env:BASE_URL="https://hirebuddha.com"; npm run smoke`, then the manual checks in [maintenance.md §2](maintenance.md#2-after-every-deploy-checks) | You | All checks pass |
| 9 | **Retire the old server**: after a few days with no traffic on the GCP VM (`34.60.58.173`), stop its Apache site and the Vite dev server on `app.hirebuddha.com`, rotate any secrets that VM could read, then delete or stop the VM ([godaddy-dns.md](godaddy-dns.md) step 3 covers `app.`) | You | The old VM is off |

Steps 5 to 8 take about 15 minutes. There is no downtime: until DNS changes, visitors keep reaching the old server.

> **Order matters for step 7.** Caddy can only get a certificate once `hirebuddha.com` and `www.hirebuddha.com` resolve to the VM. If `-Edge` runs too early, Caddy keeps retrying with growing delays and may hit Let's Encrypt's limit on failed validations. If that happens, wait an hour after DNS is correct, then run `deploy.ps1 -SkipBuild -Edge` again.

---

## 3. Routine deploys

After a change is merged to `main`:

```powershell
git checkout main; git pull
powershell -ExecutionPolicy Bypass -File .\deploy\azure-vm\deploy.ps1
```

- Add `-Edge` only when `deploy/azure-vm/hirebuddha.caddy` changed.
- The working tree must be clean, because the image is tagged with the commit SHA.
- Downtime is a few seconds while the container restarts. Caddy answers 502 during that gap.
- To redeploy an earlier commit whose image is still in the registry: `.\deploy\azure-vm\deploy.ps1 -Ref <sha> -SkipBuild`.
- Rollback, logs, manual deploys without the script, and other tasks are in [maintenance.md](maintenance.md).

**CI** (`.github/workflows/ci.yml`) runs lint, typecheck, build and the smoke test on every push. It doesn't deploy. Deploying from GitHub Actions is possible later with an OIDC identity, as FluidBuddha's Release workflow does; [maintenance.md §9](maintenance.md#9-optional-deploy-from-github-actions) describes how.
