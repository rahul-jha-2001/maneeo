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
