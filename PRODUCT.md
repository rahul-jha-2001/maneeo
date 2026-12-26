# Product

<!-- impeccable:product-schema 1 -->

## Platform

web (this record covers the public website in `frontend/`; the Maneeo app itself is a native Android app in `app/`)

## Stack

Website: static HTML/CSS with a small amount of vanilla JavaScript and a Python build. The production Compose stack serves the site through Nginx at `maneeo.shop`. Firebase Hosting is also available for previews.

## Users

- **Kirana owners and their staff** in India. They run a small counter shop, mostly from an Android phone, and handle billing, stock, udhaar (customer credit) and staff access.
- **Their customers**, who order from the shop over WhatsApp. They never install anything.
- **Reviewers** at Meta (WhatsApp Tech Provider and App Review) and Google Play. They need to see a real product, the business behind it, and the legal pages.

## Product Purpose

Maneeo is a store management (ERP) app for running a kirana shop from one Android phone:
- barcode-assisted billing, with UPI or cash
- stock tracking for loose and packaged goods
- udhaar ledgers (customer credit)
- staff roles and access
- orders, including orders taken on WhatsApp: a bot takes them on the shop's own WhatsApp number and the shop accepts them in the app

WhatsApp ordering is one feature of the store management app, not the product itself.

The website's job is to explain Maneeo as a store management app to shop owners, get them to contact the team on WhatsApp, and host the privacy and data deletion policies at a public URL.

## Positioning

- **One app for the whole shop:** billing, stock, udhaar, staff and orders live in one place, on the phone at the counter. Shop owners don't need a computer or a register book.
- **WhatsApp ordering:** the shop's existing WhatsApp number becomes an order counter. Customers type orders in their own words, in Hindi, English or a mix of the two, and confirm with buttons. Each order lands in the same app as counter sales.
- **The shop app:** built for a phone at the counter, with camera barcode scanning and loose-goods units (grams and millilitres).

## Operating Context

- Phone first, often on low-end Android devices in bright shop light and on patchy mobile data.
- The app supports English, Hindi and Odia.
- Money is handled in rupees and paise, and payments are by UPI QR or cash.
- Customers order on WhatsApp, and the shop accepts each order in the app.

## Capabilities and Constraints

- **Early access is free** (confirmed by the user on 2026-11-22). Do not state any other pricing.
- The app is **not yet on Google Play**. The website's main action is "message us on WhatsApp". A Play Store link is added at launch.
- The team's contact WhatsApp number for the website is still to be provided.
- Legal entity: **Rahul Enterprise**, the "Name of Enterprise" on the Udyam certificate, which is also the verified Meta business. Maneeo is presented as "a product of Rahul Enterprise". (An earlier draft wrongly said "Rasoi".)
- Privacy contact (temporary): rahul23082001jha@gmail.com
- Legal pages:
  - Canonical text lives in `store/app/assets/legal/privacy_policy.md` and `store/app/assets/legal/data_deletion.md`.
  - The website must publish that same text rather than a second copy.
  - Required URLs: `/privacy` and `/data-deletion`.
- The site must stay public with no login, and the legal pages must load reliably, because reviewers recheck them.
- Do not name the AI or LLM vendors on the site.

## Brand Commitments

- **Name:** Maneeo.
- **Logo files:** `store/app/assets/brand/maneeo/exact/` (mark, wordmark, lockup and monochrome mark, as SVG).
- **Approved brand colours**, from `store/app/lib/core/theme/app_colors.dart`:

  | Colour | Hex |
  |---|---|
  | Warm ivory | #F7F3E9 |
  | Maneeo green | #246B45 |
  | Pale green | #DCEBDF |
  | Turmeric | #D8892B |
  | Charcoal | #242722 |

- **Existing illustrations:** `store/app/assets/illustrations/home/` and `store/app/assets/illustrations/onboarding/welcome_shop.png`.

## Evidence on Hand

- Real product features, from the app and backend code. App screenshots have not been captured yet.
- None of the following exist yet: customers, testimonials, shop counts, pricing or press. Do not invent any of them.

## Product Principles

- Trust comes from things working reliably — clear amounts, clear order status, a reachable human — not from decoration.
- Speak the shop owner's language. Use plain words and Indian retail terms (udhaar, kirana, UPI), not SaaS jargon.
- Phone first and light enough for slow connections.
- Be honest about what exists today, and claim nothing the product does not do.

## Accessibility & Inclusion

- Readable in bright light on small screens: high contrast, generous text size.
- Never rely on colour alone to carry meaning.
- Respect reduced-motion settings.
