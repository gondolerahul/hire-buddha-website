# hirebuddha.com go-live: step-by-step guide

**Re-checked:** 16 December 2026. Do the steps in order and tick each one. Each step says **what to do**, **how**, and **how you know it worked**. The other documents in this folder explain the why; you don't need them to follow this guide.

## Where things stand right now

| | Item | State on 16 Dec |
|---|---|---|
| ✅ | FluidBuddha edge change (fluid-buddha PR #39) | **Done.** Merged, Release ran on 2 Dec, and Caddy on the VM is ready to serve hirebuddha.com |
| ✅ | New website on the Azure VM | **Running and healthy** (container `hirebuddha-web-1`), but it **gets no visitors yet** |
| ❌ | Website changes merged into `main` | Not yet: branch `deploy/azure-vm` exists only on the laptop |
| ❌ | hirebuddha.com DNS | Still points to the **old** server (`34.60.58.173`). Visitors and reviewers still see the old site (no /data-deletion page) |
| ❌ | Pragya | Needs a widget key from the FluidBuddha console. Without it the site shows "Pragya is offline" |
| ❌ | Contact-form e-mail | SMTP password not stored yet. The form tells visitors to write to contact@ |
| ❌ | `app.hirebuddha.com` | Still the old **development server that exposes source code** |
| ❌ | DKIM, DMARC, verification records | Not added at GoDaddy |

**Time needed:** Part A takes about 45 minutes. Parts B and C take about 30 minutes each, plus waiting for DNS and mail. Part D is paperwork.

**Before you start, on your laptop:** Docker Desktop must be running. In PowerShell, `az account show` should show `Pay-As-You-Go` (if it doesn't, run `az login`). Open PowerShell in `C:\Workspace\Development\hire-buddha-website`.

---

## Part A: Put the new website live

### ☐ A1. Merge the website changes into `main`

```powershell
cd C:\Workspace\Development\hire-buddha-website
git push -u origin deploy/azure-vm
gh pr create --fill --base main
```

Wait for the PR's CI check to go green on GitHub, then merge it (**Merge pull request**). Then:

```powershell
git checkout main
git pull
```

✔ **Worked if:** `git log --oneline -3` shows the "Deploy hirebuddha.com to the FluidBuddha Azure VM" commit.

### ☐ A2. (Optional, can be done later) Store the contact-form mail password

1. Open the Microsoft 365 admin centre → **Users → Active users → support@hirebuddha.com → Mail → Manage email apps**. Tick **Authenticated SMTP** and save.
2. Store that mailbox's password (or an app password) in Key Vault:

   ```powershell
   az keyvault secret set --vault-name kv-fb-prod-x47mf6 --name HB-SMTP-PASS --value "PASTE-PASSWORD-HERE"
   ```

✔ **Worked if:** the command prints JSON with `"name": "HB-SMTP-PASS"`. A3 picks the password up automatically. If you skip this step, the site still works; the form just points visitors to contact@.

### ☐ A3. Deploy the merged code to the VM (visitors still see the old site)

```powershell
powershell -ExecutionPolicy Bypass -File .\deploy\azure-vm\deploy.ps1
```

It takes 3–6 minutes.

✔ **Worked if:** the output contains `Container healthy`, `The edge reaches hirebuddha-web:3000` and `HB_DEPLOY_EXIT=0`. A yellow warning saying hirebuddha.com "answers from the OLD server" is **expected** at this point.
✖ **If it fails:** the VM keeps the previous version running. Send the output to Claude, or see [maintenance.md](maintenance.md).
✖ **If Docker Desktop won't start** (errors mentioning `dockerDesktopLinuxEngine`): add `-CloudBuild`. The image is then built in Azure, and no local Docker is needed.

> ✅ **Done 16 Dec 2026:** `main` (`cd11d39`) is deployed on the VM and healthy, and the edge reaches it. Next is A4.

### ☐ A4. GoDaddy: point hirebuddha.com at the new server

1. Sign in at godaddy.com → **My Products** → **hirebuddha.com** → **DNS**.
2. First check the **Forwarding** section: there must be **no domain forwarding**. Remove it if there is.
3. In **DNS Records**, find the record **Type A**, **Name `@`**, Value `34.60.58.173`. Click the pencil (edit).
4. Change **Value** to **`20.219.167.194`** and keep TTL at **600 seconds** (or "½ hour"). Click **Save**.
5. Don't touch `www`, `portal`, MX, TXT or `autodiscover`.

Wait 10–15 minutes, then check:

```powershell
Resolve-DnsName hirebuddha.com -Type A -Server 8.8.8.8 -DnsOnly | Select-Object Name, IPAddress
Resolve-DnsName www.hirebuddha.com -Type A -Server 8.8.8.8 -DnsOnly | Where-Object Type -eq 'A' | Select-Object Name, IPAddress
```

✔ **Worked if:** both show `20.219.167.194`. Don't continue to A5 until they do.

### ☐ A5. Switch the site on in Caddy (HTTPS certificates)

```powershell
powershell -ExecutionPolicy Bypass -File .\deploy\azure-vm\deploy.ps1 -SkipBuild -Edge
```

✔ **Worked if:** the output contains `Caddy reloaded with hirebuddha.caddy`, `HB_DEPLOY_EXIT=0` and, at the end, "served by this deployment (CSP present)". If the last check still says OLD server, your PC is caching the old DNS answer: run `ipconfig /flushdns` and check again in a few minutes.

### ☐ A6. Check the live site

Open https://hirebuddha.com in a private browser window and check:

- [ ] The padlock shows a valid certificate.
- [ ] https://hirebuddha.com/data-deletion loads. It returned 404 on the old site, so this proves you're on the new one.
- [ ] **Start Free** opens `portal.hirebuddha.com/register`, which goes on to the app's sign-up page.
- [ ] **Sign in** opens `portal.hirebuddha.com/login`.
- [ ] https://www.hirebuddha.com goes to https://hirebuddha.com.
- [ ] **Talk to Pragya** → Continue shows "Pragya is offline right now". That's expected until Part B.

Then the automated check (about 5 minutes):

```powershell
$env:BASE_URL = "https://hirebuddha.com"; npm ci; npm run smoke
```

✔ **Worked if:** it ends with `✓ 63 routes checked … all checks passed`. If it complains that a browser is missing, run `npx playwright install chromium` once and try again.
**If something is badly wrong:** at GoDaddy, set the `@` record back to `34.60.58.173`. The old server is still running.

---

## Part B: Turn on "Talk to Pragya"

Do this after Part A, so FluidBuddha crawls the new site rather than the old one.

### ☐ B1. Add hirebuddha.com in the FluidBuddha console

1. Go to https://app.fluidbuddha.com and sign in. If you have no account, use **Create account**.
2. **Websites → Add website**. Domain: **`hirebuddha.com`**. Agent name: **Pragya**.
3. Start the **crawl** and wait for it to finish.
4. Open the site's **Privacy** settings and set them to match what hirebuddha.com's privacy policy promises:
   - Redact personal details: **On**
   - Transcript retention: **90 days**
   - Privacy policy URL: `https://hirebuddha.com/privacy`
   - Visitor memory: **Off**
   - Lead retention: pick a period (for example 365 days) and tell Claude, so the privacy policy can state it.
5. Open the **Install** tab and copy the key that starts with **`fbk_`**.

### ☐ B2. Put the key in the website and deploy

1. Open `deploy\azure-vm\build.env` and change the line `NEXT_PUBLIC_FB_KEY=` to `NEXT_PUBLIC_FB_KEY=fbk_...` (your key). The key is meant to be public; it is safe to commit.
2. Commit and deploy:

```powershell
git add deploy/azure-vm/build.env
git commit -m "Pragya: add the hirebuddha.com widget key"
git push
powershell -ExecutionPolicy Bypass -File .\deploy\azure-vm\deploy.ps1
```

### ☐ B3. Test Pragya

On https://hirebuddha.com, click **Talk to Pragya → Continue**, then:

- [ ] The chat panel opens instead of the "offline" message.
- [ ] Type "What does HireBuddha cost?". She answers from the pricing page.
- [ ] Ask by voice using the microphone, also from your phone on mobile data.
- [ ] Say "Take me to pricing". The page changes.
- [ ] The conversation appears in the FluidBuddha console.

If she still says offline, see [pragya-integration.md §4](pragya-integration.md#4-if-pragya-shows-offline).

---

## Part C: Security and mail clean-up

### ☐ C1. Take the old development server off `app.hirebuddha.com` (important)

1. Open `deploy\azure-vm\hirebuddha.caddy` and remove the `# ` at the start of these three lines near the end:

   ```
   # app.hirebuddha.com {
   # 	redir https://portal.hirebuddha.com{uri} permanent
   # }
   ```

   Save, then run `git commit -am "Redirect app.hirebuddha.com to the portal"` and `git push`.
2. At GoDaddy, edit the **A** record **`app`**: change `34.60.58.173` to **`20.219.167.194`** and save.
3. When `Resolve-DnsName app.hirebuddha.com -Server 8.8.8.8 -DnsOnly` shows `20.219.167.194`, run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\deploy\azure-vm\deploy.ps1 -Edge
   ```

4. ✔ Open https://app.hirebuddha.com/login. It should land on `portal.hirebuddha.com/login`.
5. On the **old Google Cloud VM** (`34.60.58.173`), stop the Vite dev server, and change any passwords or API keys that were in its `.env` files.

### ☐ C2. DKIM (Microsoft 365 mail signing)

1. Open https://security.microsoft.com/authentication?viewid=DKIM and click **hirebuddha.com**.
2. It shows two records, **selector1._domainkey** and **selector2._domainkey**, each with a "Points to" value. Copy them exactly.
3. At GoDaddy → DNS → **Add New Record**: Type **CNAME**, Name `selector1._domainkey`, Value = the first "Points to" value. Repeat for `selector2._domainkey`.
4. After about an hour, go back to the Defender page and switch **Sign messages for this domain with DKIM signatures** to **On**.

### ☐ C3. DMARC

At GoDaddy → **Add New Record**: Type **TXT**, Name **`_dmarc`**, Value:

```
v=DMARC1; p=none; rua=mailto:contact@hirebuddha.com; fo=1
```

✔ **Check C2 and C3:** from rahul@hirebuddha.com, send an e-mail to a Gmail address. In Gmail, open the message, then **⋮ → Show original**. It should say **SPF: PASS, DKIM: PASS, DMARC: PASS**.

### ☐ C4. Decide `gateway.hirebuddha.com` with the app team

It still points to the old Google Cloud VM. The HireBuddha app team must either point it at Azure production (`4.213.163.10`) or delete it. This host is where Google, Meta, LinkedIn and others will send OAuth callbacks.

### ☐ C5. Shut down the old Google Cloud VM

Do this one week after A4, once nothing points at `34.60.58.173` any more (`@`, `app` and `gateway` all moved). Stop, then delete, the old VM in Google Cloud.

---

## Part D: Before submitting to Google, YouTube, Meta, WhatsApp, LinkedIn, X or Microsoft

The website side is ready once Parts A–C are done. These items are yours. Details are in [../connector-approvals-status-2026-11-30.md](../connector-approvals-status-2026-11-30.md).

- [ ] **D1. Domain verification records at GoDaddy (TXT):**
  - Google Search Console: search.google.com/search-console → Add property → **Domain** → `hirebuddha.com` → copy the `google-site-verification=…` value → GoDaddy TXT, Name `@`.
  - Meta: Business Settings → Brand safety → Domains → Add `hirebuddha.com` → DNS verification → GoDaddy TXT, Name `@`.
  - GitHub (only if you use the GitHub connector): Organisation settings → Verified domains.
- [ ] **D2. Confirm** that the address on the site (52, Gharkul Society, … Nagpur 440037) matches the certificate of incorporation exactly.
- [ ] **D3. Confirm** the sub-processors: telephony provider, mail service, AI model providers and region.
- [ ] **D4. Lawyer review** of /privacy, /terms, /data-deletion, /refund-policy, /delivery and /subprocessors.
- [ ] **D5. Decide the app's permanent customer address** with the app team. `portal.hirebuddha.com` is only a redirect, so it **can't** be used as an OAuth redirect URI. Register all provider callbacks on one real host.
- [ ] **D6. Deploy buddhalab.in.** It still shows the old empty site, and Meta may check it.
- [ ] **D7. Submit in this order:** Google (Search Console → brand verification → Gmail/Drive review → CASA security assessment); Meta business verification (slowest, so start early); Microsoft partner and publisher verification; X; **LinkedIn last**, because a rejection there is final.

---

## Quick reference

| I want to… | Do this |
|---|---|
| Deploy a website change | Merge to `main`, `git pull`, then `.\deploy\azure-vm\deploy.ps1` |
| Undo a bad deploy | `.\deploy\azure-vm\deploy.ps1 -Ref <previous commit> -SkipBuild` |
| See if the site is healthy | `az vm run-command invoke -g rg-fb-prod-core -n vm-fb-prod-01 --command-id RunShellScript --scripts "hirebuddha status" --query "value[0].message" -o tsv` |
| Change text, prices or pages | Edit files in `src/`, merge, deploy |
| Change company address, phone or e-mails | `src/config/company.ts`, merge, deploy |
| Everything else | [maintenance.md](maintenance.md) |
