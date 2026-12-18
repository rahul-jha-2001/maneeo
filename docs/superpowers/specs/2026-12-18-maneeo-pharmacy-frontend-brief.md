# Maneeo Pharmacy frontend: design brief (2026-12-18)

Status: approved with the live-preview landing page (2026-12-18). Planning only: no code yet.
Backend: `pharma/backend` on branch `pharma-mvp`. Backend design: `2026-12-18-maneeo-pharmacy-mvp-design.md`.

## Decisions so far (user, 2026-12-18)

- **Look:** the same family as Maneeo, in its own tone. Keep Maneeo's green, its round geometry, Baloo 2 headlines and Mukta body. Make it calmer and more precise for a medicine and regulatory product: more white space, sharper data tables, and few playful clay illustrations.
- **Public page:** it belongs to the pharmacy. The pharmacy's name, licence and pharmacist lead, and Maneeo appears only as a small footer credit.
- **Landing audience:** retail chemists first. Hospital pharmacies get their own section, covering PTR/PTC.
- **Landing structure:** a live preview, where the visitor types their shop name (user decision 2026-12-18). It overrides the dealt "inspector's checklist" from the decision page (surface seed `ba4acc3f`), though the checklist stays as the thread below. Build path is code-led, since no image generation is available.

## The thread through all four surfaces

The order's four items form one checklist: **licence, pharmacist, weekly stock, counter QR**.

- **Landing:** under the live preview, the checklist shows what is left after the shop name.
- **Dashboard:** the checklist is the home screen.
- **Public page:** it shows the same four items, in the same order.
- **Counter sign:** the sign is the last item ticked.

A chemist sees one checklist from the first visit to the inspector's visit. Status is always called **readiness**, never "compliant" or "certified" (FR-19).

## 1. Landing page (`pharma.maneeo.shop/`): persuade

- **Who:** a neighbourhood chemist in UP who has heard about the FSDA website order and probably has no website. They arrive mostly on an Android phone, often from a WhatsApp forward, and may use Marg or another billing tool.
- **Action:** **Sign up free**, by phone number with an OTP. The secondary action is "Message us on WhatsApp".
- **First viewport:**
  - The headline (draft: "Your medical store's website, in one minute. Free.") and one field, **"Your shop's name"**, with a district picker beside it.
  - Next to them, a phone showing **their** public page, with the typed name and district live in the header. Under it, a small preview of **their** counter sign: the QR code with their name.
  - Under the phone, the four-item checklist. The name already ticks the first part. Licence, pharmacist and weekly stock show as "add after sign up", and the QR ticks once published.
  - The primary button, **"Make this page — free"**, sits right under the field. It carries the typed name and district into sign-up, so shop details start prefilled.
- **Signature interaction:** typing updates the page header and the sign's name on every keystroke. Both update instantly in the browser, with no network call.
  - Empty field: the placeholder pharmacy "Sharma Medical Store, Lucknow", labelled "Example".
  - Long names wrap. Devanagari input renders in Mukta.
  - Reduced motion: no transition, the text just updates.
  - No-JS: a static example, with the button going straight to sign-up.
  - Below the fold, the example page's licence, pharmacist and stock blocks show greyed sample content labelled "Example". A tick in each checklist row explains what the chemist adds there.
- **Then, in order:**
  1. **"Free, and it keeps your stock":** the stock ledger and the Marg, Vyapar and Excel import. This is the reason to come back weekly.
  2. **Hospital pharmacies:** PTR and PTC per medicine.
  3. **An honest note:** "Based on UP FSDA circular FSDA/OC/2026-27/3208 as reported. Confirm details with your drug inspector."
  4. **Close:** sign up, or WhatsApp us.
  5. **Footer:** "a product of Rahul Enterprise", privacy, and data deletion.
- **Anti-goals:**
  - no fear marketing about licence suspensions
  - no "FSDA approved" or "100% compliant"
  - no invented counts of pharmacies or testimonials
  - no competitor names
  - no AI vendor names

## 2. Owner dashboard (`/app/`): operate

- **Who:** the owner, or staff the owner invites, at the counter on a phone, sometimes on a shop PC. Visits are weekly at most once set up, and the setup itself is a sitting of about 15 minutes.
- **Home is the readiness checklist.** It shows "Your page: 3 of 4 ready", one row per item, each with its status and next action. Rows open their own screens:
  - **Licence:** Form 20 or Form 21, number, holder, validity, and a document scan.
  - **Pharmacist:** name, UPPC registration, photo upload, and a consent toggle in plain words.
  - **Stock:** the item count and "verified N days ago", with two buttons: **Upload this week's stock** and **Stock is correct**.
  - **Counter QR:** available after publishing. Download the A4 or A5 sign.
- **Above the checklist:** Preview and **Publish**, owner only. Once published, home shows the public link, "Published on <date>", and a stale warning when stock is more than 7 days old.
- **Screens:**
  - sign in (phone, then OTP)
  - first-run "shop details" (name, address, district, retail or hospital, contact)
  - licences, pharmacists, stock list (search, paginated 50 at a time, add a medicine, record a receipt, issue or count)
  - **import** (upload, column match, preview with row errors and a downloadable error CSV, confirm; the full-replace mode asks twice before zeroing unlisted items)
  - price lists, preview and publish (blocked items listed with links to fix them), QR sign, staff (invite by phone, revoke), settings (export, close the premises)
- **Navigation:**
  - On phones, a bottom bar: Home, Stock, Page, More.
  - On desktop, a left rail with the same four.
  - Staff see the same screens without Publish, Staff, Export or Close.
- **Data:** money shows as ₹ with paise, and quantities as integers. Unknown stock shows as "—", never 0.

## 3. Public pharmacy page (`/p/<slug>`): read

- **Who:** a customer at the counter, or a drug inspector, who has just scanned the QR on a phone, possibly on weak data. Their questions: is this the licensed pharmacy, who is the pharmacist, and is this medicine in stock?
- **Order:** the four checklist items.
  1. **Header:** the pharmacy's name, address and contact, with "Stock updated <date>".
  2. **Drug licence:** form, number, holder and validity.
  3. **Pharmacist:** photo, name, registration and council.
  4. **Stock:** a search box first, then a table (medicine, strength, form, maker, quantity). Hospital pages add PTR and PTC columns.
  5. **Manufacturer price lists**, as downloadable files.
  6. **Footer:** "Website by Maneeo Pharmacy" and the publish date.
- **States:**
  - **Stale:** stock older than 7 days shows a turmeric "Stock may be out of date (last updated N days ago)" banner. It doesn't rely on colour alone.
  - **Not published:** 404, "This pharmacy page isn't available".
  - **Suspended or closed:** 410, with a plain message.
  - **Loading:** a skeleton, with the header first.
  - **Offline:** keep the last loaded page if the browser cached it.
- **Range:** 1 to about 5,000 medicines. Search filters in the browser. Show the first 50 matches with "Show more", since the table must stay fast on low-end Android.
- **Language:** labels toggle between English and Hindi. Pharmacy data shows as entered.

## 4. Counter sign (printed from `/app/` → QR)

- **Sizes:** A4 and A5, black on white, readable from about 1.5 m.
- **Content:** the pharmacy name, a large QR code, the URL in full under it, and "Scan to see our drug licence, pharmacist and medicine stock" in English and Hindi. A small "Maneeo Pharmacy" credit sits at the foot.
- **Format:** printed from the browser (print CSS). The PNG of the QR alone is also downloadable for printing on bills, which one source reports as required.

## Constraints

- **Where it lives:** the existing `frontend/` codebase and build (static HTML/CSS, vanilla JS modules, Python build), in a new source folder served by its own nginx server block for `pharma.maneeo.shop`. The CSP must allow Firebase Auth and reCAPTCHA, on that host only.
- **Libraries:** the Firebase JS SDK and a QR library are vendored, with no third-party CDNs. Fonts are the self-hosted Baloo 2 and Mukta (Latin and Devanagari).
- **Routing:** nginx serves the same shell for `/p/*` and for `/app/*` routes.
- **Accessibility and performance:** phone-first, with a light first load (public page target: usable on 3G). Target WCAG 2.2 AA, 44px touch targets, visible focus, and respect for reduced motion.
- **Already in the backend:** every action the dashboard needs. The one addition is nginx routing.

## Open items for the user (do not block design)

1. **The WhatsApp contact number for pharmacies.** Until it's supplied, it stays a placeholder in config.
2. **A privacy policy that covers pharmacist and pharmacy data.** The current `/privacy` covers only the shop app. This must exist before real onboarding.
3. **Hindi copy:** I'll draft it, and a native speaker should review it.
