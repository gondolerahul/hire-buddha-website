# hirebuddha.com maintenance runbook

**Last updated:** 30 November 2026. See [README.md](README.md) for how the deployment fits together.

All commands are PowerShell on your laptop unless marked **(VM)**. You never need SSH: run a command on the VM through Azure Run Command like this.

```powershell
function Invoke-Vm($cmd) { az vm run-command invoke -g rg-fb-prod-core -n vm-fb-prod-01 --command-id RunShellScript --scripts $cmd --query "value[0].message" -o tsv }
Invoke-Vm "hirebuddha status"
```

Run Command returns only the last 4 KB of output and takes 20–40 seconds. For long sessions, use SSH as described in FluidBuddha's runbook: key `$env:USERPROFILE\.ssh\fluidbuddha_prod`, user `fbadmin`, allowed only from the IP in NSG rule `ssh-operator`. Then `sudo hirebuddha …`.

---

## 1. Deploy a change

```powershell
git checkout main; git pull
npm ci; npm run lint; npm run typecheck   # optional; CI runs these too
powershell -ExecutionPolicy Bypass -File .\deploy\azure-vm\deploy.ps1
```

| Flag | Use |
|---|---|
| `-Edge` | `deploy/azure-vm/hirebuddha.caddy` changed, or this is the first launch |
| `-Ref <sha> -SkipBuild` | Redeploy an older commit whose image is in the registry |
| `-AllowDirty` | Build from uncommitted changes. Emergencies only: the image tag then doesn't match its code |

The script prints the VM's deploy log tail and ends with `HB_DEPLOY_EXIT=0`. The full log is in `/var/log/hirebuddha/deploy-<time>-<sha>.log` **(VM)**.

## 2. After every deploy: checks

```powershell
$env:BASE_URL = "https://hirebuddha.com"; npm run smoke
```

The smoke test covers every route at desktop and phone size, metadata, legal identity, e-mail addresses, portal links, security headers, the lead API and keyboard access. If Playwright's Chromium isn't installed, run `npx playwright install chromium` or set `CHROMIUM_PATH`.

Then check by hand:
- **Start Free** goes to `https://portal.hirebuddha.com/register`, and **Sign in** to `/login`.
- **Talk to Pragya** → Continue opens the panel. If it shows "offline", see [pragya-integration.md §4](pragya-integration.md#4-if-pragya-shows-offline).
- The contact form sends a test lead to contact@. Without the SMTP secret, it shows the "write to contact@" message instead.
- `curl.exe -sI https://www.hirebuddha.com` returns `301` to the apex.

## 3. Roll back

The deploy script already rolls back by itself if the new container doesn't become healthy within 3 minutes. To go back by hand:

```powershell
Invoke-Vm "hirebuddha releases"                 # newest first; the VM keeps the last 5
Invoke-Vm "hirebuddha rollback <full sha>"
```

To go back to a release that is no longer on the VM but whose image is in the registry: `.\deploy\azure-vm\deploy.ps1 -Ref <sha> -SkipBuild`.

## 4. Logs, status and resources

```powershell
Invoke-Vm "hirebuddha status"                                  # container, live release, memory and CPU of all containers
Invoke-Vm "hirebuddha compose logs --tail 200 web"             # site logs (Next.js; lead-form errors)
Invoke-Vm "docker logs --tail 200 fluidbuddha-edge-1 2>&1 | grep hirebuddha"   # Caddy access logs and certificate events
Invoke-Vm "free -m; df -h /"
```

- Container logs rotate at 20 MB × 5 files.
- The site idles at about 80 MB of memory, capped at 512 MB. If it runs into the cap, Docker restarts it; `hirebuddha status` shows the restart count.
- Azure Monitor alerts (CPU, memory and VM health) and FluidBuddha's watchdog e-mails already cover the whole VM.

## 5. Content and configuration changes

| Change | Where | Then |
|---|---|---|
| Copy, pages, prices | `src/lib/*.ts`, `src/app/**` | Deploy |
| Company identity: address, CIN, phone, mailboxes, Grievance Officer | `src/config/company.ts` (single source), plus `public/.well-known/security.txt` | Deploy |
| Legal texts | `src/content/legal/*.md`; update `LEGAL_UPDATED` in `company.ts` | Deploy. Counsel signs off first |
| Sign-up or sign-in host | `APP_URL` in `src/config/company.ts`. The smoke test enforces `portal.hirebuddha.com/register` and `/login`, so update `scripts/smoke.mjs` as well if the host changes | Deploy |
| Pragya key or options | `deploy/azure-vm/build.env` | Deploy (always a rebuild) |
| SMTP password | `az keyvault secret set --vault-name kv-fb-prod-x47mf6 --name HB-SMTP-PASS --value "<new>"` | `deploy.ps1 -Ref <live sha> -SkipBuild` re-renders `web.env` |
| Contact form recipients and SMTP host | `deploy/azure-vm/web.env` | Deploy |
| Security headers or CSP | `next.config.ts` | Deploy, then check the browser console for CSP errors on `/` and with Pragya open |
| Domains, redirects, `app.` → portal | `deploy/azure-vm/hirebuddha.caddy` | Deploy with `-Edge`; the DNS must point at the VM first |

## 6. Certificates

Caddy gets and renews Let's Encrypt certificates for `hirebuddha.com` and `www.hirebuddha.com` automatically. They are stored in `/opt/fluidbuddha/data/caddy` with FluidBuddha's. Nothing to do. If renewal fails (wrong DNS, or a CAA record without letsencrypt.org), Caddy logs it: `docker logs fluidbuddha-edge-1 2>&1 | grep -i -E "hirebuddha.*(error|obtain)"`.

## 7. Dependencies and security updates (monthly)

```powershell
npm audit --omit=dev
npm outdated
```

- Keep `next` and `eslint-config-next` on the same patch version. Read `node_modules/next/dist/docs/` before changing framework code (see AGENTS.md).
- The base image is `node:24-alpine`. `deploy.ps1` builds with `--pull`, so every deploy picks up Alpine and Node security patches. Redeploy at least monthly even without code changes.
- The VM's OS updates are FluidBuddha's unattended upgrades, which reboot at 03:00 IST when needed; the site restarts by itself.
- Review the FluidBuddha SDK after FluidBuddha releases. It loads from the gateway, so test **Talk to Pragya** after each FluidBuddha release.

## 8. Incidents

| Symptom | Check | Fix |
|---|---|---|
| hirebuddha.com shows 502 | `Invoke-Vm "hirebuddha status"` | Container down or unhealthy: `hirebuddha compose up -d` **(VM)**, read the logs, or roll back |
| Certificate error | Edge log, DNS (`Resolve-DnsName hirebuddha.com -Server 8.8.8.8`) | Fix DNS, then `deploy.ps1 -SkipBuild -Ref <live sha> -Edge` |
| Site gone but fluidbuddha.com fine | `docker exec fluidbuddha-edge-1 ls /etc/caddy/sites.d` **(VM)** | FluidBuddha was redeployed without the edge change (rolled back), or the file was removed: redeploy with `-Edge` |
| Both sites down | `Invoke-Vm "fluidbuddha status"`, Azure Portal → VM | FluidBuddha's runbook (`fluid-buddha/docs/deployment/azure-runbook.md`) |
| Contact form says "write to contact@" | Is `SMTP_HOST` in `/opt/hirebuddha/web.env` **(VM)**? | Missing Key Vault secret `HB-SMTP-PASS`. Set it and redeploy. A wrong password shows as SMTP errors in the site logs |
| Pragya offline | [pragya-integration.md §4](pragya-integration.md#4-if-pragya-shows-offline) | — |
| VM short of memory | `hirebuddha status` | Resize the VM (FluidBuddha runbook: `az vm resize … --size Standard_D2as_v5`). That restarts both products |

**Take the site offline quickly:** `Invoke-Vm "hirebuddha stop"`. Caddy then answers 502 for hirebuddha.com only. Undo with `hirebuddha compose up -d` **(VM)**.

## 9. Optional: deploy from GitHub Actions

`deploy.ps1` is all that is needed. To deploy from GitHub instead, mirror FluidBuddha's Release workflow:
1. Create a user-assigned identity, for example `id-hb-web-deploy`, with **AcrPush** on `acrfbprodx47mf6` and **Virtual Machine Contributor** on `vm-fb-prod-01`. Add a federated credential for `repo:gondolerahul/hire-buddha-website:environment:production`. Check whether the account uses immutable OIDC subjects; FluidBuddha's did (AADSTS700213 in its launch record).
2. Add a `workflow_dispatch` workflow that signs in with `azure/login` (OIDC), then runs the same three steps as `deploy.ps1`: build with build.env, push, and `az vm run-command invoke` with the same remote script.
3. Protect it with a `production` environment that needs your approval.

## 10. Manual deployment without the script

This is what `deploy.ps1` does, step by step, if you need to do it by hand.

```powershell
$sha = git rev-parse HEAD
$img = "acrfbprodx47mf6.azurecr.io/hirebuddha/website:$sha"
az acr login --name acrfbprodx47mf6
# Build arguments: one --build-arg per line of deploy/azure-vm/build.env
docker build --platform linux/amd64 --pull `
  --build-arg NEXT_PUBLIC_HIREBUDDHA_VOICE_WSS=wss://gateway.fluidbuddha.com `
  --build-arg NEXT_PUBLIC_FB_KEY=<key> --build-arg NEXT_PUBLIC_FB_INTELLIGENCE=extreme `
  --build-arg NEXT_PUBLIC_FB_DESIGN=level3 --build-arg GIT_SHA=$sha -t $img .
docker push $img
```

Then on the VM (SSH, `sudo -i`):

```bash
SHA=<full sha>
. /etc/fluidbuddha/host.env
az login --identity --allow-no-subscriptions && az acr login --name "$ACR_NAME"
docker pull "$ACR_LOGIN_SERVER/hirebuddha/website:$SHA"
mkdir -p /opt/hirebuddha/releases/$SHA
CID=$(docker create "$ACR_LOGIN_SERVER/hirebuddha/website:$SHA")
docker cp "$CID:/deploy/." /opt/hirebuddha/releases/$SHA/ && docker rm "$CID"
chmod +x /opt/hirebuddha/releases/$SHA/hirebuddha*
/opt/hirebuddha/releases/$SHA/hirebuddha-deploy $SHA           # add --edge to install/refresh the Caddy site file
```

**Removing the site from the VM completely:**

```bash
hirebuddha compose down
rm -f /opt/edge-sites/hirebuddha.caddy
docker exec fluidbuddha-edge-1 caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
rm -rf /opt/hirebuddha /usr/local/sbin/hirebuddha
```
