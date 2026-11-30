# Connector approvals: what is still pending (30 November 2026)

This page checks two sources against the live state on 30 November 2026:
- [connector-approval-website-plan.md](connector-approval-website-plan.md), the plan dated 2 Nov.
- The approval requirements in `hire-buddha-app/docs/phase15/14_connector_approvals/`. Short names: 00 = shared prerequisites, 01 Meta, 02 Google, 03 LinkedIn, 04 Microsoft, 05 X, 06 GitHub, 08 website readiness, 09 YouTube and Google Ads, 10 code-fix plan, 11 website content.

**In one line:** the website *code* is approval-ready, but **none of it is live yet**, mail authentication is incomplete, no domain is verified with any provider, and nothing has been submitted to any provider.

## 1. The website plan (2 Nov): status

| Plan item | Status 30 Nov | Evidence |
|---|---|---|
| Phases 0–6 (build, identity and legal pages, claims, Pragya, SEO and headers, accessibility, lead form) | ✅ **Done in code** (commit `9b33cc1`) | The smoke test passes on all 63 routes in the production image |
| Sign-in and sign-up host | ✅ **Changed to `portal.hirebuddha.com`** in this release (it was `app.hirebuddha.com`) | `src/config/company.ts`; the smoke test enforces it |
| fluidbuddha.com linked once live (R3) | ✅ **Done in this release**: fluidbuddha.com now returns 200, so the footer links it | `otherProducts` in `company.ts` |
| **Deploy the new site** | ❌ **Open: launch blocker for every approval.** Live hirebuddha.com is still the old code on the Google Cloud VM: `/sitemap.xml` and `/data-deletion` return 404, `Server: Apache/2.4.58`, `X-Powered-By: Next.js`, no CSP or HSTS | `curl` 30 Nov. Fix: [deployment/README.md](deployment/README.md) |
| WEB-01: dev server on `app.hirebuddha.com` | ❌ **Open, critical.** It still serves `/@vite/client` and `/src/main.tsx` (publishes source code) | [godaddy-dns.md step 3](deployment/godaddy-dns.md#step-3-retire-the-old-app-host-apphirebuddhacom) |
| WEB-02: mail | ⚠️ **Partly.** MX and SPF on Microsoft 365 ✅. **DKIM ❌ and DMARC ❌.** "Done" needs DMARC to pass | [godaddy-dns.md step 4](deployment/godaddy-dns.md#step-4-mail-authentication-dkim-and-dmarc-for-approvals-and-deliverability) |
| Lead e-mail (Q4) | ⚠️ Code done (SMTP through `support@`). **Needs Authenticated SMTP on `support@` and the password in Key Vault** | [deployment/README.md step 3](deployment/README.md#2-first-launch-step-by-step) |
| Pragya backend (C3) | ⚠️ The FluidBuddha gateway is up (`/healthz` 200), but **chat needs a widget key** for hirebuddha.com (keyless requests return 500) | [pragya-integration.md](deployment/pragya-integration.md) |
| D1: Gharkul address is the registered office | ❓ **You confirm** against the certificate of incorporation | Meta and LinkedIn compare it character for character |
| D4: sub-processors | ❓ Confirm the telephony provider, the transactional mail service, direct model-provider keys and the Vertex region | The privacy page lists only confirmed rows |
| D6: Pragya retention | ✅ **Consistent.** FluidBuddha defaults are 90-day transcripts with personal details masked, matching the disclosure and privacy text. Keep those settings when registering the site in the FluidBuddha console | `fluid-buddha/backend/app/trust/settings.py` |
| D8 / GOOG-E6: the BabyBuddha sentence | ❓ You confirm the wording, and the training settings of any direct model-provider key | 11:49 |
| D10: counsel review of the six legal pages | ❓ Open | Needed before publishing to providers |
| buddhalab.in deploy (B4) | ❌ **Open.** buddhalab.in still serves the old empty SPA (`<div id="root"></div>`, "Todards Digital Enlightment"), with no CIN or address in the HTML. The footer of hirebuddha.com links to it, and Meta's business verification may use it | `curl` 30 Nov. Deploy `buddha-cognitive-lab-website` (it could go on the same VM, the same way) |
| WEB-06: `www` certificates | ⏳ Automatic after launch (Caddy) | — |
| WEB-15: register `buddhacognitive.com` | ❓ Open (optional) | — |

## 2. Shared prerequisites (needed by every provider)

| ID | What | Who | Status |
|---|---|---|---|
| SH-01 | One identity sheet (legal name, CIN, GSTIN, PAN, registered address, an officially recorded phone number), used identically in every form | You | Open |
| SH-02 | Receiving mailboxes. The docs assume Google Workspace (00:15, 08:89, 11:63) and the role addresses admin@, support@, privacy@, security@. **Mail is on Microsoft 365, and the site uses contact@, rahul@ and piyush@ (Q1).** Update the docs, or create these addresses as aliases of contact@ in M365 so forms that insist on them still deliver | You | Docs out of date |
| SH-03 / WEB-07 | Domain verification TXT records: Google Search Console, Meta Business, Microsoft (if asked), GitHub | You | **None exist.** See [godaddy-dns.md step 5](deployment/godaddy-dns.md#step-5-domain-verification-txt-records-for-approvals) |
| SH-04 | Two admins with 2FA on every provider account | You | Open |
| SH-05 | The LinkedIn company page shows the exact legal name and the website | You | Open |
| SH-07 / SH-08 | Counsel signs off privacy and terms | You and counsel | Open |
| SH-11 | Logos at 1024, 512 and 120 px, with no provider marks | You | Open |
| **SH-12** | **Customer hostnames, decided before any redirect URI or recording.** See §4 | You and engineering | **Open, blocking.** The new "portal" host changes this |
| SH-14 / SH-15 / SH-16 | Reviewer test business, a review environment that answers at any hour (dev stops 21:00–09:00 IST), and test assets at each provider | Engineering and you | Open |
| SH-17 | Demo recordings, after each provider's engineering work | Engineering | Open |
| SH-E5 | CASA pre-assessment (HSM key type, incident-response owner) | Engineering and you | Code done; pre-assessment open |
| MAIL-E5 | Platform mail through a transactional service with SPF, DKIM and DMARC on hirebuddha.com | Engineering | Open. Its SPF `include:` goes into the existing SPF record |
| Deploy items (10:103-110) | `PRIVACY_POLICY_URL`, `DATA_DELETION_URL`, `PRIVACY_CONTACT_EMAIL` set in the app; Picker API key restricted to the app hosts | Engineering | Open. These URLs only work once the new site is live |

## 3. Per provider (all **Open**; nothing submitted)

| Provider | Main steps still to do | Website or host dependency |
|---|---|---|
| **Google** (Gmail, Drive) | GOOG-01..07: projects, Search Console verification, branding (name, logo, support e-mail, homepage, privacy, terms, authorised domain), external and in-production status, scopes `gmail.modify` and `drive.file`. GOOG-10..13: brand verification, Gmail Verification Centre (justification, three doc links, demo video). **CASA security assessment** (GOOG-20..23, about US$540–1,800 a year, renewed yearly) | Live `/privacy`, `/terms`, `/data-deletion`. The demo video must show the production host in the address bar with `client_id=` (02:115). The CASA DAST scans the app and gateway hosts (02:126) |
| **YouTube and Google Ads** | YT-01..06: `hirebuddha-marketing` project on **paid** billing, branding, clients, scopes. YT-10/11: brand and sensitive-scope verification with a ~5-minute video. YT-12: YouTube API audit and quota extension before 100 uploads a day. GADS-10/11: Google Ads API access, Explorer → Basic → Standard. The docs disagree on the developer token: 09:65 says tokens were retired on 9 Sep 2026, while 10:118 still asks for one. Treat the approved project (GADS-10) as the gate | Production URL, privacy and terms on the audit form |
| **Meta** (Facebook Pages, Instagram, WhatsApp) | META-01..05: business portfolio named exactly as SH-01, **business verification** with documents, same-domain e-mail, hirebuddha.com verified, Tata agreement. META-06..10: app settings (icon, privacy, terms, app domains, **data deletion and deauthorize callbacks on the gateway host**, strict redirect URIs, Embedded Signup, webhooks). META-11..14: WhatsApp App Review, Tech Provider with Tata, Pages and Instagram review (~12 permissions). META-15..18: go live; each business's WhatsApp display name is reviewed by Meta | Site shows the legal identity (done in code, not live). META-03 needs working @hirebuddha.com mail. Callbacks must be on a host that answers (§4) |
| **LinkedIn** | LI-01..06: legal entity on the site, business e-mail, page super admin, an app with **only** Community Management API, app verification, redirect URLs. LI-10..12: development tier, vetting survey within 21 days. LI-20..22: standard tier with screencast. **A rejection is final: you can't apply again (03:6).** Submit only when everything is live | Privacy URL; the site must be the organisation's own |
| **Microsoft** (Outlook) | MS-01..05: AI Cloud Partner Program enrolment and verification, Partner One ID, tenant link. MS-06..12: work account, **publisher domain hirebuddha.com verified** (the tenant that verified it for M365 should hold the app registration), branding, redirect URIs, Graph permissions, 24-month secret, **verified publisher** | Home, privacy and terms URLs |
| **X** | X-01..05: Developer Agreement, app, callback URIs, website, terms and privacy, billing and spend limit, **Policy Support request for AI replies** | Website, terms, privacy |
| **GitHub** | GH-01..05: org apps, verified domain with 2FA, least permissions, public page, webhook URL | Homepage, privacy |
| HubSpot and others | No review. A HubSpot OAuth app is capped at 25 installs until its Marketplace review | — |

## 4. What the new "portal" host means for the approvals (decide before registering anything)

The approval docs were written for `app.hirebuddha.com` (sign-in) and `gateway.hirebuddha.com` (OAuth callbacks, webhooks). Today:

- **`portal.hirebuddha.com` is only a 302 redirect** to `app.azprod.hirebuddha.com` (recorded in `hire-buddha-app/infra/k8s/env/prod/hb-bootstrap.yaml`). It is fine for website links. **Don't register it as an OAuth redirect URI or webhook host**: it serves no `/oauth/callback/*` routes, and registration or the callback would fail.
- Google's demo videos must show the real host in the address bar (02:115, 09:175). After the redirect, that is `app.azprod.hirebuddha.com`, not portal.
- `app.hirebuddha.com` and `gateway.hirebuddha.com` still point to the **old Google Cloud VM**.

**Decision needed (SH-12), with the app team.** Recommended:
1. Choose one permanent customer host and serve the app on it directly, not through a redirect. Either make `portal.hirebuddha.com` a real hostname on the production ingress (move it from `gateway.redirects` to `gateway.hostnames`), or keep `app.azprod.hirebuddha.com`.
2. Point `gateway.hirebuddha.com` at Azure production (or use `gateway.azprod.hirebuddha.com`), and register every redirect URI, Meta deletion/deauthorize callback and webhook (META-06/09, GOOG-07, YT-04, LI-06, MS-09, X-03, GH-04) on that host only.
3. Update the published `/data-deletion` page if it names a callback host. Today it doesn't; the draft at `11_website_content/hirebuddha.com/data-deletion.md:5` has a `<gateway>` placeholder.
4. All hosts are under hirebuddha.com, so verifying the apex (Search Console, Meta, Microsoft) covers them all.

## 5. Recommended order from here

1. **This week:** launch the new site on the Azure VM ([deployment/README.md](deployment/README.md)). Retire `app.hirebuddha.com`'s dev server (WEB-01). Add DKIM and DMARC. Add the Search Console and Meta verification TXT records.
2. **This week:** decide SH-12 (§4) with the app team. Confirm D1, D4 and D8. Send the legal pages to counsel.
3. **Next:** Google Search Console → Google brand verification (sign-in project first, then Gmail/Drive) → CASA. In parallel: Meta business verification (it takes the longest), then the Microsoft partner and publisher verification.
4. **Last:** LinkedIn standard tier (one-shot), and only once everything is live and recorded.
5. **Before every submission:** run `npm run smoke` against https://hirebuddha.com and re-check the WEB-xx list in `08_website_readiness.md`.
