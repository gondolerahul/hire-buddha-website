# One-time change in the fluid-buddha repo: let the edge serve other sites

**Status:** ✅ **Applied and live.** Merged as fluid-buddha PR #39 and released on 2 Dec 2026 (`01d1817`). The merged version also validates `/opt/edge-sites/*.caddy` before every FluidBuddha release. A file that fails is moved to `/opt/edge-sites.quarantine/`, and the watchdog e-mails until it is fixed. Re-checked 16 Dec: the edge is on `edge-sites` and reaches `hirebuddha-web:3000`.
**Patch:** [fluidbuddha-edge.patch](fluidbuddha-edge.patch). It is checked against fluid-buddha `main` at `3a4c694` (`git apply --check` passes).

## Why it's needed

FluidBuddha's Caddy (the `edge` container) owns ports 80 and 443 on the VM. Its `Caddyfile` and `docker-compose.yml` ship inside every FluidBuddha release, and `vm/fluidbuddha-deploy` replaces them on every deploy, so hand edits on the VM don't survive. hirebuddha.com therefore needs a small, permanent hook in the fluid-buddha repo. The hook is generic: it names no HireBuddha details, and with no site files present the edge behaves exactly as it does today.

## What the patch changes (3 files, 23 lines added, nothing removed)

| File | Change |
|---|---|
| `deploy/azure/Caddyfile` | At the end: `import /etc/caddy/sites.d/*.caddy`. If the folder is empty, Caddy logs a warning ("No files matching import glob pattern") and carries on |
| `deploy/azure/docker-compose.yml` | The `edge` service mounts `/opt/edge-sites` read-only at `/etc/caddy/sites.d` and joins a second network, `edge-sites`, which is declared `external`. Other services are unchanged and stay on the private default network |
| `deploy/azure/vm/fluidbuddha-deploy` | Before `compose pull`, create the `edge-sites` network and `/opt/edge-sites` if they don't exist. hirebuddha's deploy does the same, so the order doesn't matter |

**Isolation:** the hirebuddha container shares only the `edge-sites` network with Caddy. It cannot reach FluidBuddha's backend, Postgres or Redis, which stay on `fluidbuddha_default`.

## How it was tested (30 Nov 2026, locally with Docker)

- `caddy validate` on the patched Caddyfile, with an empty `sites.d`: valid, with only the expected warning.
- `caddy validate` with `deploy/azure-vm/hirebuddha.caddy` in `sites.d`: valid.
- `docker compose config` on the patched compose file: the edge is on `default` and `edge-sites`, the backend only on `default`, and `edge-sites` is external.
- A Caddy container proxying to the hirebuddha image over a shared network, using the alias `hirebuddha-web:3000`: HTTP 200.

## How to apply it

In PowerShell:

```powershell
cd C:\Workspace\Development\fluid-buddha
git checkout main; git pull
git checkout -b feat/edge-sites
git apply --check ..\hire-buddha-website\docs\deployment\fluidbuddha-edge.patch
git apply ..\hire-buddha-website\docs\deployment\fluidbuddha-edge.patch
git add deploy/azure; git commit -m "Edge: import other sites' Caddy files from /opt/edge-sites"
git push -u origin feat/edge-sites
gh pr create --fill
```

Then:

1. Merge the PR once FluidBuddha's CI is green. The Release workflow refuses commits with red CI.
2. In GitHub, go to **Actions → Release → Run workflow** (ref `main`) and approve the `production` environment.
3. Check on the VM:

   ```powershell
   az vm run-command invoke -g rg-fb-prod-core -n vm-fb-prod-01 --command-id RunShellScript --scripts "docker network inspect edge-sites --format '{{range .Containers}}{{.Name}} {{end}}'; docker exec fluidbuddha-edge-1 ls /etc/caddy/sites.d" --query "value[0].message" -o tsv
   ```

   `fluidbuddha-edge-1` should be listed. If hirebuddha is already staged, `hirebuddha-web-1` should be listed too.
4. FluidBuddha's own Release checks (`ci/verify.sh`) still cover fluidbuddha.com, app., gateway. and TURN, so a FluidBuddha regression would show there.

**Downtime:** one normal FluidBuddha release, about 10–30 seconds. The edge container is recreated because its mounts and networks changed.

## Rolling it back

Revert the commit in fluid-buddha and run Release again. hirebuddha.com then stops being served: Caddy no longer imports its file. Its container keeps running harmlessly until you run `hirebuddha stop` on the VM.

## Things to keep in mind afterwards

- **Don't run `fluidbuddha compose down`** while hirebuddha is running. Compose would try to remove networks that another project still uses. The normal FluidBuddha deploy uses `up`, which is fine.
- Rolling FluidBuddha back to a release from **before** this change drops the hirebuddha site until FluidBuddha is deployed forward again.
- Files in `/opt/edge-sites` are config for a shared Caddy. A broken file there would block reloads, and on the next FluidBuddha release the edge would **fail to start, taking FluidBuddha down too**. hirebuddha's deploy therefore runs `caddy validate` before every reload and puts the previous file back if validation fails. Never hand-edit files in `/opt/edge-sites`. If you must, run `hirebuddha edge-check` afterwards. Any future site needs the same validate-first rule.
