# Pre-deployment audit: hirebuddha.com (30 November 2026)

**Scope:** this repo at `9b33cc1` (the connector-approval rebuild) before its first deployment to the Azure VM. It also covers the live hirebuddha.com, its DNS, and the FluidBuddha gateway that Pragya uses.
**Previous audits:** [website-audit-2026-11-02.md](website-audit-2026-11-02.md) (full audit, 59 routes) and [website-quality-audit-2026-07-04.md](website-quality-audit-2026-07-04.md).

## How it was checked

| Check | Result |
|---|---|
| `npm run lint`, `npm run typecheck` | ✅ Clean |
| `npm audit --omit=dev` | Before: **2 vulnerabilities** (nodemailer high, 7 advisories; next 16.4.4 moderate, 7 advisories). After: **0** |
| Production Docker image (`node:24-alpine`, standalone server, 246 MB) | ✅ Builds and becomes healthy. ~80 MB of memory at idle |
| `npm run smoke` against the image: 63 routes at desktop (1440) and phone (390) width; metadata, canonical and OG tags, legal identity in server HTML, e-mail addresses, placeholders, prices, 404, headers, lead API abuse cases, keyboard menus | ✅ All pass (after the CRLF fix below) |
| Search for every sign-up, join, start and sign-in link | 26 call-to-action sites, all through `SIGNUP_URL`/`SIGNIN_URL`, pointed at `app.hirebuddha.com` |
| Pragya end to end against the production gateway (browser) | SDK loads; WebSocket opens; **chat fails without a widget key** (HTTP 500) |
| Live site, DNS and HTTP (read-only) | See §3 |

## 1. Fixed in this release

| # | Finding | Severity | Fix |
|---|---|---|---|
| F1 | **Every "Start free" and "Sign in" link went to `app.hirebuddha.com`**, which is the old Vite *development server* on the Google Cloud VM, not the product | Critical | `APP_URL` → `https://portal.hirebuddha.com` (`/register`, `/login`) in `src/config/company.ts`, and in `/delivery`. The smoke test now fails on any link to `app.` or `app.azprod.`, or to a portal path other than `/register` or `/login` |
| F2 | **Pragya pointed at `wss://api.fluidbuddha.com`, which has no DNS record.** She would always have shown "offline" | Critical | Use FluidBuddha's production gateway, `wss://gateway.fluidbuddha.com` (next.config.ts, .env.example, CI, Dockerfile) |
| F3 | The Pragya SDK was a committed 605 KB copy built before FluidBuddha's production launch (the gateway's current build is 139 KB). It could drift from the backend protocol | High | Load the SDK from `gateway.fluidbuddha.com/sdk/` on first use; delete the committed bundle and `npm run sync:agent`. CSP `script-src` allows the gateway and `blob:` (the microphone AudioWorklet) |
| F4 | The production gateway answers keyless chats with HTTP 500, so Pragya would open and then say "Connection error" | High | Support the widget key (`NEXT_PUBLIC_FB_KEY`). A production build without a key shows the "Pragya is offline" dialog with contact options. See [deployment/pragya-integration.md](deployment/pragya-integration.md) |
| F5 | nodemailer 7 had 7 advisories, including pre-auth denial of service and address-parser recipient injection, on the lead form's mail path | High | nodemailer 10.6.2. Its API is unchanged for our use; Node ≥ 20 is required, and the image runs Node 24 |
| F6 | next 16.4.4 had 7 moderate advisories (cache poisoning, SVG rejection bypass in image optimisation, cross-client response injection when self-hosted) | Medium | next and eslint-config-next 16.4.6 |
| F7 | Legal pages parse their title from the Markdown's first line; a Windows checkout with `core.autocrlf` (CRLF) broke it, giving `/delivery` two `<h1>` elements | Medium | Normalise line endings when reading; `.gitattributes` keeps `src/content/**`, deploy scripts and the Dockerfile on LF |
| F8 | fluidbuddha.com shown as "launching soon" (no link) although it is live | Low | `live: true` in `otherProducts` |
| F9 | No production packaging: the README described an Apache and `npm start` deploy outside the repo | — | Dockerfile (standalone output), compose file, Caddy site file, VM deploy script with automatic rollback, operator command, laptop deploy script, docs in `docs/deployment/` |

## 2. Open: things in this repo (not blocking launch)

These are from the 2 Nov audit backlog and were not re-measured in this pass:
- M9: em-dash policy.
- M10: meta description and title lengths.
- M11: internal linking between use cases, stories and arcs.
- L2: conflicting time-to-value claims ("10 minutes", "15 minutes", "an afternoon").
- L4: several labels for the primary call to action.
- L7: homepage length.
- `CTABand` and `PageHero` render the external portal link with Next's `<Link>`. It works (Next renders a plain `<a>`), but `<a>` would be clearer.

## 3. Open: outside this repo (live state, 30 Nov 2026)

| # | Finding | Severity | Owner | Where to fix |
|---|---|---|---|---|
| O1 | **Live hirebuddha.com is still the old build** on the Google Cloud VM (`34.60.58.173`, `Server: Apache/2.4.58 (Ubuntu)`, `X-Powered-By: Next.js`). `/sitemap.xml` and `/data-deletion` return 404, and there is no CSP or HSTS. None of the approval work is visible to reviewers | Critical | You | [deployment/README.md](deployment/README.md) |
| O2 | **`app.hirebuddha.com` serves a Vite dev server** (`/@vite/client`, `/src/main.tsx`), publishing the app's source (WEB-01) | Critical | You | [godaddy-dns.md step 3](deployment/godaddy-dns.md#step-3-retire-the-old-app-host-apphirebuddhacom) |
| O3 | **No DKIM and no DMARC** on hirebuddha.com (MX and SPF on Microsoft 365 are fine) | High | You | [godaddy-dns.md step 4](deployment/godaddy-dns.md#step-4-mail-authentication-dkim-and-dmarc-for-approvals-and-deliverability) |
| O4 | `gateway.hirebuddha.com` still points to the old Google Cloud VM | High | App team | [connector-approvals-status §4](connector-approvals-status-2026-11-30.md#4-what-the-new-portal-host-means-for-the-approvals-decide-before-registering-anything) |
| O5 | Pragya needs hirebuddha.com registered in the FluidBuddha console and its widget key in `build.env` | High | You | [pragya-integration.md](deployment/pragya-integration.md) |
| O6 | The FluidBuddha gateway returns 500 (not 4xx) for keyless chat requests | Low | FluidBuddha | fluid-buddha repo |
| O7 | The SMTP password for `support@` is not set; the lead form falls back to "write to contact@" | Medium | You | Key Vault secret `HB-SMTP-PASS` |
| O8 | No domain-verification TXT records (Google, Meta, GitHub) | High for approvals | You | [godaddy-dns.md step 5](deployment/godaddy-dns.md#step-5-domain-verification-txt-records-for-approvals) |
| O9 | buddhalab.in still serves the old empty SPA | High for approvals | You | Deploy `buddha-cognitive-lab-website` |

## 4. Verified good

- `portal.hirebuddha.com/register` and `/login` answer: 302 to `app.azprod.hirebuddha.com`, which returns 200.
- The gateway's CORS allows `https://hirebuddha.com`; `/healthz` and `/readyz` return 200.
- DNS TTL is 600 s on `@` and `app`, so the cutover is quick. There is no CAA record (Let's Encrypt is allowed) and no AAAA record.
- The VM has room: 1.7 of 7.9 GB memory used, 17% of the disk, load 0.3.
- FluidBuddha's defaults (90-day transcripts, personal details masked) match the Pragya disclosure and privacy text.
