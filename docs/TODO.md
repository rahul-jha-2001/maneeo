# Project TODO

Deferred, non-blocking work for the whole project. Play-release gates live in
[compliance/TODO-COMPLIANCE.md](compliance/TODO-COMPLIANCE.md); feature backlog
lives next to the relevant design doc.

## App size

### Download the DINOv2 model on first use instead of bundling it

**Status:** Deferred — size and UX, not a Play compliance blocker.

**Today.** `assets/models/dinov2-small.onnx` is 78.2 MiB compressed and is the
largest single entry in the App Bundle. The arm64 per-device download is
~119 MiB of Play's 200 MB limit, and a device also keeps an ~88 MB extracted
copy under the app support directory.

**Target.** Fetch the model over HTTPS on first use and keep everything else
the same:

- Pin the URL, SHA-256 and expected size in the app; reject any mismatch, and
  never fetch a model the build did not expect.
- Write to a temporary file, verify, then rename atomically to
  `getApplicationSupportDirectory()/models/<model id>.onnx`.
- Cache keyed by the model id (`dinov2-small-onnx-v1`).
- While the file is absent, keep the existing `ModelUnavailableException` path
  so photo matching falls back to the backend.

`OnnxImageEmbedder._OrtEmbeddingSession.open()` already loads the model from
that path, so only the first-time copy changes from `rootBundle.load` to a
download. Expected effect: arm64 download drops from ~119 MiB to ~41 MiB, and
the device stops storing both the compressed asset and the extracted copy.

**Sideloaded APKs.** A universal `flutter build apk --release` measured
~290 MiB on 2026-12-27 (the APK sent with the Meta App Review): the model,
plus ONNX Runtime, Flutter and ML Kit native code for three ABIs (arm64-v8a,
armeabi-v7a, x86_64). Until the model is downloaded, build sideloaded APKs
with `--split-per-abi` when one ABI is enough (arm64 ~140 MiB).

**Decisions still open.**

- Host: Firebase Storage (no backend change, works in debug and sideloaded
  builds) versus Play Asset Delivery on-demand pack (Play-hosted, but
  Android-only plumbing that is awkward to exercise locally).
- Whether the download is Wi-Fi-only or allowed on any connection.
- Prompt, progress, cancel and retry UX for a 78 MB download.

## Features

### Promo codes: campaign reach and trade referral commissions

**Status:** Deferred, design not started. Captured 2026-11-24.

**Idea.** Stores hand out codes and record which code each bill or WhatsApp
order used. The codes serve two purposes:

- **Campaign reach.** One code per marketing effort (a pamphlet, a WhatsApp
  status, a festival offer). The shop sees how many customers, bills and how
  much in sales each campaign brought in.
- **Trade referrals.** A personal code for each electrician, plumber, mason or
  other trades worker who sends customers. The shop sees what each one brought
  in and the commission it owes them (for example a percentage of the bill).
- **Master switch.** A per-store on/off setting for the whole code programme.
  When it is off, no code entry shows at billing or in the bot.

**Today.** Nothing exists yet: there are no codes in the backend, the app or
the bot. Bills have a single `total_paise` and no discount line. Stores have
no settings table, so the master switch would be the first per-store setting.

**Where a code is entered.** The cashier enters it at billing, and the
customer enters it in the WhatsApp bot order flow. Either way it is stored on
the bill or order.

**Decisions still open.**

- Tracking only, or tracking plus a customer discount. Tracking only leaves
  billing totals untouched. A discount would be the first price reduction in
  billing, affecting totals, offline bill sync and the printed bill. A
  possible path is to ship tracking first and add discounts later.
- Commission rules: a percentage or a fixed amount; on the whole bill or on
  some categories; whether returns and cancelled orders reverse the
  commission; how payouts are marked as settled.
- Which store types this is for. Trade referrals fit hardware or electrical
  shops better than kirana stores.
- Whether a code can belong to one customer, or limit uses or dates.

## WhatsApp

### Disconnect the personal test number 9977636633

**Status:** Open. Captured 2026-12-29.

RAHUL STORE is connected on prod with the owner's personal number
(connection `2766817e…`, WABA `2230837874163733`). Connect, disconnect and
reconnect were all verified on 2026-12-29. When testing ends, disconnect in
both places: Maneeo (store page > WhatsApp Business > Disconnect), then the
WhatsApp Business app (Settings > Account > Business Platform > Disconnect).
Then confirm in the prod logs that no active connection is left.

### Per-shop public page and prefilled Embedded Signup

**Status:** Deferred, design not started. Captured 2026-12-29.

**Why.** When a shop connects WhatsApp, Meta's Embedded Signup makes the
owner create a business portfolio, and its form will not continue without a
website. Most shops have none. RAHUL STORE was connected with
`https://maneeo.shop`, which is Maneeo's site rather than the shop's; that is
acceptable for a test but not for real shops, and a page about the shop
itself also helps if the shop later does Meta business verification.

**Today.** Connect opens Meta's `dialog/oauth` in the same tab (see
`store/backend/src/bot/onboarding/static/page.mjs`) with
`extras = {setup: {}, featureType: "whatsapp_business_app_onboarding",
sessionInfoVersion: "3"}`. Nothing is prefilled, and shops have no public
page.

**Target.**

1. **First, a test:** check whether Meta applies prefill in the
   coexistence flow (number already on the WhatsApp Business app). Run one
   signup on a real phone with a new portfolio and a hand-filled
   `setup.business`. If Meta ignores it there, only the public page is
   worth building.
2. **Per-shop public page**, for example `maneeo.shop/s/<shop>`: name,
   address, hours and a WhatsApp link, rendered from the store record.
   Its URL goes in the portfolio's website field.
3. **Prefill:** the server builds the `extras` value from the store record
   (`setup.business`: name, email, website, phone, address, timezone;
   `setup.phone`: display name, category) and hands it to the page with the
   state. Check Meta's current prefill field names before building.

Prefill only fills the form: the owner can edit every field, and an owner
who picks an existing portfolio skips it.

**Decisions still open.**

- The public page's address format (slug rules, renames) and what it shows.
- Which owner email to prefill, and whether to ask the owner first.
- Whether the page also serves customers (a menu or catalogue) or stays a
  simple business card.

## Pharmacy

### Visitor analytics on the customer store page

**Status:** Deferred, design not started. Captured 2026-12-24.

**Idea.** Measure how customers use the public store page
(`pharma.maneeo.shop/p/<slug>`): how many people open each pharmacy's page,
how many arrive by scanning the counter QR, and what they look at (licences,
pharmacist, stock search).

**Today.** No analytics anywhere: not on the pharmacy site, the main site or
the Android app. Every store page load already goes through the pharma API
(`GET /api/public/p/{slug}`), but it is not counted.

**Decisions still open.**

- Tool: Google Analytics (full reports, cookies, data goes to Google), a
  cookie-free tool such as Plausible or Umami, or a simple view counter in the
  pharma backend.
- Consent: the privacy policy needs a line on it; a cookie tool may also need
  a consent banner under the DPDP Act.
- The site's Content-Security-Policy must allow whichever script is chosen.
- Whether owners see their own page's view counts on Home.
- Related: AdSense on the store page is a separate later decision; it does not
  require analytics.

### Paid plans for pharmacies: ₹50/month or ₹500/year

**Status:** Deferred, design not started. Captured 2026-12-24.

**Idea.** Two plans per store: ₹50/month (₹600 a year) on UPI AutoPay, or
₹500/year paid once (shown first, as "₹42/month, 2 months free"). Paying
pharmacies are also leads for the main Maneeo billing app.

**Gateway fees found (estimates, 2026-12-24; confirm before building).**

| | Razorpay | Cashfree |
|---|---|---|
| One-time UPI payment | ~2% + 18% GST (≈ ₹11.80 on ₹500) | ~1.95% + GST (≈ ₹11.51 on ₹500) |
| AutoPay mandate setup | ₹3–5 (unconfirmed) | ₹7.50 |
| Each AutoPay debit | ~2% + 0.5–1% subscription fee; UPI rate "on request" | ₹5 flat under ₹1,000 |
| Account | ₹199 KYC; reported 0% for first 90 days | AutoPay enabled by support, not self-serve |

Kept per shop per year: yearly ≈ ₹488 on either; monthly ≈ ₹573–580 on
Razorpay, ≈ ₹520 (₹529 after year one) on Cashfree. A plain UPI QR keeps the
full ₹500 but payments must be matched to shops by hand.

**Decisions still open.**

- Ask Razorpay for its UPI AutoPay per-debit rate. If it is a flat ₹5 like
  Cashfree, raise monthly to ₹60–70 or offer yearly only.
- Free first period (first month, or until first publish).
- Lapsed payment: keep the store page up with a "renewal due" note for a grace
  period rather than taking it down.
- Show plan, next charge date and an easy cancel in Settings.
- GST registration once turnover nears ₹20 lakh; receipts for owners. Check
  with the CA.

### Proper robots.txt on pharma.maneeo.shop

**Status:** Small fix, not started. Captured 2026-12-24.

`https://pharma.maneeo.shop/robots.txt` returns the "page not found" HTML.
Serve a real robots.txt (allow the landing page and store pages, disallow
`/app/` and `/api/`, point at a sitemap if we add one). Needed before any
search or AdSense work, since Google's crawlers read it.

### Keep pharma data small: licence files out of the database, trim history

**Status:** Deferred. Captured 2026-12-24. Do before real shops arrive.

**Today.** Uploaded licence and pharmacist files are stored in the database
(`pharma.files.content`, average ~48 KB, largest ~108 KB on test). Every
publish keeps a full snapshot, and stock uploads add movement and audit rows.
Rough estimate 5–20 MB per shop per year, so 100 shops passes Supabase's free
500 MB (shared with the main app) within a year; Supabase Pro is $25/month.

**Target.**

- Move file bytes to Cloud Storage (private bucket, served through the API as
  today); keep only metadata in Postgres.
- Keep the current publication's snapshot and a limited number of older ones;
  trim or archive older snapshots, stock movements and audit rows after a set
  period (the period is a decision, see below).

**Decisions still open.** How long licence history and audit rows must be
kept for compliance before trimming.

### AdSense on the customer store page (later)

**Status:** Idea only. Captured 2026-12-24.

AdSense approves a whole domain (`maneeo.shop` covers `pharma.maneeo.shop`
and all `/p/<slug>` pages). Likely blockers: "low value content" (templated
store pages with little text, filled in by JavaScript) and restricted ad
demand if pages read as online sale of prescription medicines. Needs
`ads.txt`, a privacy policy line and CSP changes. Analytics is not required.
Revisit when the main site has real content and store pages have traffic.
