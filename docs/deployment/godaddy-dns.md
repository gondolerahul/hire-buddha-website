# GoDaddy DNS changes for hirebuddha.com

**Checked:** 30 November 2026, against public DNS (1.1.1.1 and dns.google). Nameservers are GoDaddy's (`ns39`/`ns40.domaincontrol.com`), so every change below is made in **GoDaddy → My Products → hirebuddha.com → DNS → DNS Records**.

## Current records and what changes

| Name | Type | Now | Change to | Why | When |
|---|---|---|---|---|---|
| `@` | A | `34.60.58.173` (old Google Cloud VM, Apache), TTL 600 | **`20.219.167.194`**, TTL 600 | Moves the website to the Azure VM | Step 2 (launch) |
| `www` | CNAME | `@` (`hirebuddha.com`), TTL 3600 | No change | Follows `@`; Caddy redirects it to the apex | — |
| `portal` | A | `4.213.163.10` (HireBuddha app, Azure production) | No change | Target of every "Start free" and "Sign in" link | — |
| `app` | A | `34.60.58.173`: **the old Vite development server, which publishes the app's source code** (WEB-01) | **`20.219.167.194`**, then turn on the redirect to the portal | Takes the dev server off the internet and keeps old links working | Step 3 |
| `gateway` | A | `34.60.58.173` (old Google Cloud VM) | Decision for the HireBuddha **app** team (SH-12): point it at Azure production (`4.213.163.10`) or delete it. Don't leave it on the old VM | Provider OAuth callbacks and webhooks will be registered on the app's gateway host | With the app team |
| `@` | MX | `hirebuddha-com.mail.protection.outlook.com` (Microsoft 365) | No change | Mail works | — |
| `@` | TXT | `v=spf1 include:spf.protection.outlook.com -all` | No change now. If a transactional mail service is added later (MAIL-E5), add its `include:` to **this same record**. Never create a second SPF record | — | Later |
| `autodiscover` | CNAME | `autodiscover.outlook.com` | No change | — | — |
| `selector1._domainkey`, `selector2._domainkey` | CNAME | **missing** | Values from Microsoft 365 (step 4) | DKIM signing. Needed for WEB-02 and for mail to stay out of spam | Step 4 |
| `_dmarc` | TXT | **missing** | `v=DMARC1; p=none; rua=mailto:contact@hirebuddha.com; fo=1` | DMARC. Required for WEB-02 and checked by Google and Meta | Step 4 |
| Verification TXTs | TXT | **none** | One per provider (step 5) | Domain ownership for Google Search Console, Meta Business, Microsoft and GitHub | Step 5 |
| CAA | CAA | none | No change. If you ever add one, it must allow `letsencrypt.org`, or Caddy can't renew certificates | — | — |
| AAAA | AAAA | none | Keep it that way: the VM has no IPv6 | — | — |

Leave every other record, including GoDaddy's own `_domainconnect`, as it is.

---

## Step 1: Before the cutover (any time)

1. In GoDaddy, open **hirebuddha.com → Forwarding** and confirm **no domain forwarding** is set. Forwarding overrides the A record.
2. TTLs are already 600 seconds on `@` and `app`, so a change reaches most visitors within 10 minutes. No action needed.
3. Finish steps 2–5 of [README.md §2](README.md#2-first-launch-step-by-step): FluidBuddha edge change, staged release.

## Step 2: Cut over the website (launch)

1. Edit the **A** record **`@`**: set **Value** to `20.219.167.194`, keep TTL 600 seconds (or "Custom: 600"), and save. If GoDaddy shows a "Parked" A record on `@`, edit that one.
2. Wait until public resolvers return the new address:

   ```powershell
   "hirebuddha.com","www.hirebuddha.com" | ForEach-Object { Resolve-DnsName $_ -Type A -Server 8.8.8.8 -DnsOnly | Where-Object Type -eq 'A' | Select-Object Name, IPAddress }
   "hirebuddha.com","www.hirebuddha.com" | ForEach-Object { Resolve-DnsName $_ -Type A -Server 1.1.1.1 -DnsOnly | Where-Object Type -eq 'A' | Select-Object Name, IPAddress }
   ```

3. When both show `20.219.167.194`, run `.\deploy\azure-vm\deploy.ps1 -SkipBuild -Edge`. Caddy then gets the certificates.
4. Check: `curl.exe -sI https://hirebuddha.com` should show `HTTP/1.1 200` with a `content-security-policy` header and no `Server: Apache`. `curl.exe -sI https://www.hirebuddha.com` should show `301` to `https://hirebuddha.com/`.

**Rollback:** set `@` back to `34.60.58.173`. Keep the old VM running until the new site has run cleanly for a few days.

## Step 3: Retire the old app host (`app.hirebuddha.com`)

The old Google Cloud VM serves a Vite **development server** on `app.hirebuddha.com` that publishes the app's source code (`/@vite/client` and `/src/main.tsx` were still reachable on 30 Nov 2026). Approval reviewers flag this (WEB-01), and it is a security risk.

1. In [`deploy/azure-vm/hirebuddha.caddy`](../../deploy/azure-vm/hirebuddha.caddy), uncomment the `app.hirebuddha.com` block. It redirects to `https://portal.hirebuddha.com` and keeps the path. Commit the change.
2. At GoDaddy, edit the A record **`app`** to `20.219.167.194`.
3. When `Resolve-DnsName app.hirebuddha.com -Server 8.8.8.8` returns the new address, run `.\deploy\azure-vm\deploy.ps1 -Edge`.
4. Check: `curl.exe -sI https://app.hirebuddha.com/login` should show `301` to `https://portal.hirebuddha.com/login`.
5. Then stop the Vite server on the old VM and rotate any secrets it could read (API keys in its `.env`, database passwords).

If you'd rather not keep `app.` at all, delete the A record instead. Old links will then fail.

## Step 4: Mail authentication (DKIM and DMARC), for approvals and deliverability

**DKIM** (Microsoft 365):

1. Open **Microsoft Defender portal → Email & collaboration → Policies & rules → Threat policies → Email authentication settings → DKIM** (https://security.microsoft.com/authentication?viewid=DKIM), and select **hirebuddha.com**.
2. It shows two CNAME records for your tenant, `selector1._domainkey` and `selector2._domainkey`. Copy the exact **Points to** values. They look like `selector1-hirebuddha-com._domainkey.<tenant>.<…>`. Don't guess them.
3. At GoDaddy, add both as **CNAME** records (TTL 1 hour). Enter only `selector1._domainkey` in the Name field; GoDaddy adds the domain itself.
4. Back in Defender, turn on **Sign messages for this domain with DKIM signatures**. It can take a few hours before Microsoft sees the records.

**DMARC:**

1. At GoDaddy, add a **TXT** record named `_dmarc` with the value `v=DMARC1; p=none; rua=mailto:contact@hirebuddha.com; fo=1`.
2. After 2–4 weeks of clean aggregate reports at contact@, change `p=none` to `p=quarantine`. FluidBuddha's operator guide plans the same for fluidbuddha.com.

**Check:**

```powershell
Resolve-DnsName _dmarc.hirebuddha.com -Type TXT -Server 8.8.8.8
Resolve-DnsName selector1._domainkey.hirebuddha.com -Type CNAME -Server 8.8.8.8
```

Then send a message from an @hirebuddha.com mailbox to a Gmail address. In Gmail, **Show original** should report `SPF: PASS`, `DKIM: PASS` and `DMARC: PASS`.

## Step 5: Domain-verification TXT records (for approvals)

Each provider gives you a value to paste; add each one as its own TXT record. Multiple TXT records on `@` are fine. Only SPF must stay a single record.

| Provider | Where to get the value | Record |
|---|---|---|
| Google Search Console (needed for the OAuth brand verification of every Google project) | search.google.com/search-console → Add property → **Domain** → `hirebuddha.com` | TXT `@` `google-site-verification=…` |
| Meta Business (Business verification, app domains) | Business Settings → Brand safety → Domains → Add → DNS TXT | TXT `@` `facebook-domain-verification=…` |
| Microsoft (publisher verification) | Already verified in the tenant if it hosts your M365 mail. Only if Entra asks: Entra admin centre → Domain names → hirebuddha.com | TXT `@` `MS=ms…` |
| GitHub organisation | Organisation settings → Verified and approved domains | TXT `_github-challenge-<org>` `…` |

Keep the verification records after verifying. Google and Meta check them again from time to time.

---

## Summary of what you change at GoDaddy

1. **A `@` → `20.219.167.194`** (launch).
2. **A `app` → `20.219.167.194`** plus the Caddy redirect (or delete it) to retire the dev server.
3. **A `gateway`**: decide with the app team. Not on the old VM.
4. **CNAME `selector1._domainkey`, `selector2._domainkey`**: values from Microsoft 365.
5. **TXT `_dmarc`**: `v=DMARC1; p=none; rua=mailto:contact@hirebuddha.com; fo=1`.
6. **TXT verification records** for Google, Meta, GitHub (and Microsoft if asked).
7. Confirm **no forwarding**; keep `portal`, `www`, MX, SPF and `autodiscover` as they are.
