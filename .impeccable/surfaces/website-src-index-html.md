---
version: 1
slug: "website-src-index-html"
primary_target: "frontend/src/index.html"
related_targets: []
---

# Surface brief: Maneeo public website

**Scope:** the `frontend/` landing page plus `/privacy` and `/data-deletion`.

**Mode:** Persuade for the landing page, Read for the legal pages.

**Audience:**
- Kirana owners in India using Android phones. They should come away believing that their whole shop fits in their phone, then message the team on WhatsApp.
- Meta and Google Play reviewers, who need to find the product, "a product of Rahul Enterprise" and the policies within seconds.

**Constraints:**
- English and Hindi, with a toggle.
- Static HTML and CSS with vanilla JS, hosted on Firebase Hosting.
- The WhatsApp number is a placeholder value in config.
- Legal text is generated from `store/app/assets/legal/*.md`.
- Early access is free. Do not mention any other pricing.
- App screens are drawn in code with example data and labelled as examples.
- No brand names on goods, no WhatsApp logo, and no AI vendor names.
- WhatsApp ordering is one module, not the lead.

## Direction contract

THESIS: The website is the Maneeo app's home screen at page scale. The app header becomes the hero, and each module card (Billing, Inventory, Udhaar, Orders, Staff) opens to show its real screen at work. The page refuses the generic SaaS layout of hero, three icon cards, a testimonial strip and pricing.

OWN-WORLD:
- Grounds: an ivory page carrying the app's module cards at page scale. The cards are large and rounded (28px) and use the app's two real card colours: actionContainer pale green #DCEBDF for Billing, Orders and Staff, and copperContainer turmeric-soft #F8E5C7 for Customers (udhaar) and Inventory. The muted text on those cards is a warm #5B4526.
- Each card carries the app's clay illustration. Billing has a phone screen drawn in code. The other cards carry a slice of their module's screen.
- Type: Baloo 2 for display and Mukta for body text. Hindi gets more generous line height.
- The app's own chrome: the uppercase pill tag, the "Pay ₹" button, qty steppers and status chips.

STORY: My whole shop fits in my phone: I can bill fast, see stock, keep udhaar off paper, take WhatsApp orders and give staff limited access. It's free during early access, and the next step is "Message us on WhatsApp".

FIRST VIEWPORT:
- Desktop:
  - The app-style header row holds the headline "Run your whole kirana from one phone.", the pill "FREE DURING EARLY ACCESS", the lede and the CTA.
  - On the right is a round clay shopkeeper avatar, like the app's profile avatar (no chevron: it read as a fake button).
  - Below that, the full-width Billing card begins: "Billing" in huge type with "Scan items and create a bill" on the left, and a phone on the right playing a bill (items scanned in, total counting up, Pay, "Paid · UPI").
- Mobile: header block, CTA, then the Billing card with its phone.

FORM: App Home Is the Page, position 6 on the ranked list, seed key 002a4984.
- Signature interaction: the live bill in the Billing card's phone.
- Smaller in-card loops: low-stock chip, udhaar payment, WhatsApp order to Accept.
- All loops play once when scrolled into view and settle to a final state; reduced motion shows the final state.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
