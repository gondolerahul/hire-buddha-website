# "Talk to Pragya": integrating hirebuddha.com with FluidBuddha

**Last updated:** 30 November 2026

Pragya is FluidBuddha's voice-first website agent. "Pragya" is the default agent name in FluidBuddha, set by `DEFAULT_AGENT_NAME` in the backend's `orchestrator/profile.py`. hirebuddha.com embeds her through the FluidBuddha SDK, served by the production gateway `gateway.fluidbuddha.com` on the same VM.

## 1. How it works now (this change)

1. Every "Talk to Pragya" button dispatches a `toggle-pragya` browser event ([`src/lib/pragya.ts`](../../src/lib/pragya.ts)). A button can carry a question, which Pragya answers right away.
2. [`src/components/FluidBuddha.tsx`](../../src/components/FluidBuddha.tsx) shows an AI and voice disclosure the first time. This is required by the approval content rules (11 §4.5).
3. It checks `https://gateway.fluidbuddha.com/healthz`. Only if the gateway answers, and a widget key is configured, does it load `https://gateway.fluidbuddha.com/sdk/fluid-buddha.global.js` and call `FluidBuddha.init({ backend, key, site: 'hirebuddha', … })`.
4. Otherwise the visitor sees "Pragya is offline right now", with contact@, the phone number and the contact form. A dead chat never opens.
5. Pragya can move visitors between pages: her `onNavigate` hook uses the Next.js router.

**Changed in this release:**

| Before | Now | Why |
|---|---|---|
| Backend `wss://api.fluidbuddha.com` | `wss://gateway.fluidbuddha.com` | `api.fluidbuddha.com` has **no DNS record**. FluidBuddha's production API is `gateway.` (deploy/azure/prod.env `PUBLIC_API_URL`). Pragya would always have shown "offline" |
| SDK from a committed copy, `public/fluid-buddha.global.js` (605 KB, built before FluidBuddha's 26 Nov launch) | SDK from the gateway, `/sdk/fluid-buddha.global.js` (139 KB), on first use | The widget and the backend it talks to are always the same release. No manual sync step. The site no longer ships 600 KB of stale code. `npm run sync:agent` is removed |
| No widget key | `NEXT_PUBLIC_FB_KEY` (in `deploy/azure-vm/build.env`) | The production gateway returns **HTTP 500** on `POST /chat` without a key, even for its own built-in sites (`site=hirebuddha` and `site=fluidbuddha`, tested 30 Nov). With a key, the backend serves HireBuddha's own crawled knowledge, with the key's tier and an Origin check |
| CSP `connect-src` for the backend only | Also `script-src https://gateway.fluidbuddha.com blob:` | The SDK script comes from the gateway, and the SDK loads its microphone AudioWorklet from a `blob:` URL |

**Verified on 30 Nov 2026** (production Docker image on localhost):
- The SDK loads from the gateway, the `<fluid-buddha>` element mounts, and there are no CSP violations.
- The voice WebSocket `wss://gateway.fluidbuddha.com/ws/voice` opens.
- The gateway's CORS allows `https://hirebuddha.com`.
- Without a key, chat fails with a 500. That is why production now shows "offline" until a key is set.

## 2. What you need to do

### Step 1: Register hirebuddha.com in the FluidBuddha console (about 10 minutes)

1. Sign in at **https://app.fluidbuddha.com** with the company account. If you don't have one, use **Create account** at `/register`; self-service sign-up is open.
2. **Websites → Add website**:
   - **Domain:** `hirebuddha.com`. The Origin check then also allows any subdomain, such as `www.`.
   - **Agent name:** Pragya. **Language:** English, plus Hindi if you want it.
3. **Crawl** the site. Do this **after** the new site is live on the VM (launch step 7), or the crawler reads the old GCP site. Re-crawl after major content changes.
4. **Privacy settings.** Keep these as below, because hirebuddha.com's Pragya disclosure and the Privacy Policy promise exactly this:
   - Redact personal details (PII): **on**.
   - Transcript retention: **90 days**.
   - Privacy policy URL: `https://hirebuddha.com/privacy`.
   - Visitor memory: **off**. If you turn it on, add it to the Privacy Policy first: it keeps returning-visitor data for up to 180 days by default.
   - Lead retention: choose a period. The default keeps leads indefinitely. If Pragya captures leads, Privacy §3 must state how long they are kept.
5. **Install** tab: copy the widget key (`fbk_…`).
6. Optional: set the tier (intelligence), suggested questions and the daily spend cap. The default public cap is US$25/day per site (`PUBLIC_DAILY_SPEND_CAP_USD`).

### Step 2: Put the key in the build and deploy

1. Edit [`deploy/azure-vm/build.env`](../../deploy/azure-vm/build.env) and set `NEXT_PUBLIC_FB_KEY=fbk_…`. The key is public by design: it ends up in the site's JavaScript and is protected by the domain check. Commit it.
2. Run `powershell -ExecutionPolicy Bypass -File .\deploy\azure-vm\deploy.ps1`. `NEXT_PUBLIC_*` values are compiled in, so changing the key always needs a rebuild.
3. For local development, put the same key in `.env.local`. Requests from `localhost` are refused by the Origin check, unless you add `localhost` as a second website in the console for testing.

### Step 3: Test on the live site

1. Open https://hirebuddha.com, click **Talk to Pragya** and choose **Continue**. The panel should open, not the "offline" dialog.
2. Type "What does HireBuddha cost?". She should answer from the pricing page and cite sources.
3. Click the microphone and ask by voice. Test on a phone on mobile data too: voice handoff over TURN is an open item in FluidBuddha's launch record.
4. Ask "Take me to pricing". The page should change.
5. In the console, check the conversation appears, with personal details masked.

### Step 4: Things to ask the FluidBuddha side (no change needed on hirebuddha.com)

- **Keyless requests return 500** (`POST /chat` with `site=hirebuddha` and with `site=fluidbuddha`). This is harmless once hirebuddha.com uses a key, but it is a FluidBuddha bug: it should return a clear 4xx. Report it in the fluid-buddha repo.
- The SDK's status dot should reflect the real socket state (audit item C3 / plan 3.4).
- FluidBuddha's Caddy serves `/sdk/*` with `Cache-Control: max-age=300`. After a FluidBuddha release, visitors get the new SDK within 5 minutes.

## 3. Settings reference

| Setting | Where | Default | Notes |
|---|---|---|---|
| `NEXT_PUBLIC_HIREBUDDHA_VOICE_WSS` | `deploy/azure-vm/build.env`, `.env.local` | `wss://gateway.fluidbuddha.com` | Also sets the CSP |
| `NEXT_PUBLIC_FB_KEY` | same | empty, which shows Pragya as offline in production | Required |
| `NEXT_PUBLIC_FB_SDK_SRC` | same (optional) | `<gateway>/sdk/fluid-buddha.global.js` | Only to pin or test another SDK build |
| `NEXT_PUBLIC_FB_INTELLIGENCE` | same | `extreme` in build.env | Ignored by the backend once a key is set; the key's tier wins |
| `NEXT_PUBLIC_FB_DESIGN` | same | `level3` | `level1` is a compact companion; `level3` is the full "Atmosphere" look |
| Accent colour | `FluidBuddha.tsx` (`accent: '#edab48'`) | HireBuddha gold | The site's settings in the console may override it |

## 4. If Pragya shows "offline"

1. `curl.exe -s https://gateway.fluidbuddha.com/healthz` should return 200. If not, FluidBuddha is down: `fluidbuddha status` on the VM, or the status page at https://gateway.fluidbuddha.com/status.
2. Check the build has a key: on https://hirebuddha.com, search the page's JavaScript for `fbk_` (browser DevTools → Sources). If it isn't there, set it in build.env and redeploy.
3. Check the browser console for CSP errors. The CSP must list the gateway, which `next.config.ts` derives from `NEXT_PUBLIC_HIREBUDDHA_VOICE_WSS`.
4. A 403 or "origin not allowed" means the console's website domain doesn't match `hirebuddha.com`.
5. The daily spend cap may have been reached. Check the console's usage page.
