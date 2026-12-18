---
name: Maneeo Pharmacy
description: The calmer clinical sibling of Maneeo, a free readiness page, dashboard and counter sign for UP chemists at pharma.maneeo.shop.
colors:
  green: "#246B45"
  green-deep: "#1A5134"
  green-night: "#143D28"
  sage: "#DCEBDF"
  sage-soft: "#EDF5EF"
  sage-deep: "#C3D9C6"
  turmeric: "#D8892B"
  turmeric-soft: "#F8E5C7"
  turmeric-ink: "#5B4526"
  danger: "#A62B2B"
  danger-soft: "#FBE9E9"
  danger-deep: "#821F1F"
  ivory: "#F7F3E9"
  paper: "#FFFFFF"
  paper-warm: "#FCF9F2"
  raised: "#F0EADF"
  line: "#D8D2C6"
  line-strong: "#C6BEB0"
  ink: "#242722"
  ink-soft: "#3D4239"
  muted: "#4C524A"
  placeholder: "#676D64"
  on-green-muted: "#DCEBDF"
  print-black: "#000000"
typography:
  display:
    fontFamily: "'Baloo 2', 'Mukta', system-ui, sans-serif"
    fontSize: "clamp(2.25rem, 4.3vw, 3.6rem)"
    fontWeight: 800
    lineHeight: 1.06
    letterSpacing: "-0.025em"
  headline:
    fontFamily: "'Baloo 2', 'Mukta', system-ui, sans-serif"
    fontSize: "clamp(1.75rem, 3.2vw, 2.45rem)"
    fontWeight: 800
    lineHeight: 1.12
    letterSpacing: "-0.02em"
  screen-title:
    fontFamily: "'Baloo 2', 'Mukta', system-ui, sans-serif"
    fontSize: "clamp(1.65rem, 3.2vw, 2.25rem)"
    fontWeight: 800
    lineHeight: 1.12
    letterSpacing: "-0.02em"
  pharmacy-name:
    fontFamily: "'Baloo 2', 'Mukta', system-ui, sans-serif"
    fontSize: "clamp(1.65rem, 3.8vw, 2.5rem)"
    fontWeight: 800
    lineHeight: 1.12
    letterSpacing: "-0.02em"
  title:
    fontFamily: "'Baloo 2', 'Mukta', system-ui, sans-serif"
    fontSize: "clamp(1.3rem, 2.5vw, 1.65rem)"
    fontWeight: 800
    lineHeight: 1.12
    letterSpacing: "-0.02em"
  lede:
    fontFamily: "'Mukta', system-ui, sans-serif"
    fontSize: "clamp(1.05rem, 1.35vw, 1.1875rem)"
    fontWeight: 400
    lineHeight: 1.55
  body:
    fontFamily: "'Mukta', system-ui, sans-serif"
    fontSize: "1.0625rem"
    fontWeight: 400
    lineHeight: 1.6
  table:
    fontFamily: "'Mukta', system-ui, sans-serif"
    fontSize: "0.95rem"
    fontWeight: 400
    lineHeight: 1.6
    fontFeature: "tnum"
  button:
    fontFamily: "'Mukta', system-ui, sans-serif"
    fontSize: "1rem"
    fontWeight: 700
    lineHeight: 1.15
  label:
    fontFamily: "'Mukta', system-ui, sans-serif"
    fontSize: "0.95rem"
    fontWeight: 700
    lineHeight: 1.3
  chip:
    fontFamily: "'Mukta', system-ui, sans-serif"
    fontSize: "0.875rem"
    fontWeight: 700
    lineHeight: 1.2
  tab:
    fontFamily: "'Mukta', system-ui, sans-serif"
    fontSize: "0.78rem"
    fontWeight: 700
    lineHeight: 1.1
rounded:
  xs: "8px"
  sm: "12px"
  sheet: "16px"
  card: "20px"
  phone-screen: "29px"
  phone: "38px"
  pill: "999px"
spacing:
  wrap: "1180px"
  gutter: "clamp(16px, 4vw, 36px)"
  card-padding: "clamp(18px, 3vw, 26px)"
  section-block: "clamp(44px, 6.5vw, 76px)"
  app-padding: "clamp(18px, 3.2vw, 36px)"
  app-main-max: "1040px"
  public-max: "960px"
  rail: "248px"
  touch: "44px"
components:
  button-primary:
    backgroundColor: "{colors.green}"
    textColor: "{colors.paper}"
    typography: "{typography.button}"
    rounded: "{rounded.pill}"
    padding: "0.72em 1.35em"
    height: "44px"
  button-primary-hover:
    backgroundColor: "{colors.green-deep}"
    textColor: "{colors.paper}"
  button-light:
    backgroundColor: "{colors.paper}"
    textColor: "{colors.green-night}"
    typography: "{typography.button}"
    rounded: "{rounded.pill}"
    padding: "0.72em 1.35em"
  button-light-hover:
    backgroundColor: "{colors.ivory}"
    textColor: "{colors.green-night}"
  button-secondary:
    backgroundColor: "{colors.paper}"
    textColor: "{colors.green-night}"
    rounded: "{rounded.pill}"
    padding: "0.72em 1.35em"
  button-secondary-hover:
    backgroundColor: "{colors.sage-soft}"
    textColor: "{colors.green-night}"
  button-ghost:
    backgroundColor: "transparent"
    textColor: "{colors.green}"
    rounded: "{rounded.pill}"
  button-danger:
    backgroundColor: "{colors.danger}"
    textColor: "{colors.paper}"
    rounded: "{rounded.pill}"
  input:
    backgroundColor: "{colors.paper}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    padding: "0.65em 1.15em"
    height: "46px"
  card:
    backgroundColor: "{colors.paper}"
    textColor: "{colors.ink}"
    rounded: "{rounded.card}"
    padding: "{spacing.card-padding}"
  status-chip-ready:
    backgroundColor: "{colors.sage}"
    textColor: "{colors.green-night}"
    typography: "{typography.chip}"
    rounded: "{rounded.pill}"
    padding: "0.3em 0.8em"
  status-chip-missing:
    backgroundColor: "{colors.turmeric-soft}"
    textColor: "{colors.turmeric-ink}"
    typography: "{typography.chip}"
    rounded: "{rounded.pill}"
    padding: "0.3em 0.8em"
  banner-stale:
    backgroundColor: "{colors.turmeric-soft}"
    textColor: "{colors.turmeric-ink}"
    rounded: "{rounded.card}"
    padding: "14px 18px"
  rail-link-active:
    backgroundColor: "{colors.sage}"
    textColor: "{colors.green-night}"
    rounded: "{rounded.pill}"
    padding: "8px 14px"
    height: "44px"
  bottom-tab-active:
    backgroundColor: "{colors.sage-soft}"
    textColor: "{colors.green-night}"
    typography: "{typography.tab}"
    rounded: "{rounded.sm}"
    height: "50px"
  sign-sheet:
    backgroundColor: "{colors.paper}"
    textColor: "{colors.print-black}"
    rounded: "{rounded.sheet}"
    padding: "28px 24px 22px"
---

# Design System: Maneeo Pharmacy

<!-- Sibling of the Maneeo world in /DESIGN.md. That file stays authoritative for the shop app and maneeo.shop; this file covers only pharma.maneeo.shop (frontend/pharma/src): the landing page, the /app/ dashboard, the /p/<slug> public page and the printed counter sign. Recorded from the shipped CSS and HTML at commit a86a1b9. -->

## Overview

**Creative North Star: "The Chemist's Green Cross, On White Paper"**

Maneeo Pharmacy belongs to the Maneeo family: the same green, the same round geometry, the same Baloo 2 and Mukta pairing. Its tone is calmer and more exact, because the product handles medicine and regulation. Maneeo green appears once as a full field, the hero, which carries the colour of an Indian chemist's green cross. Below it the ground goes to ivory, and everything a customer or inspector reads sits on white paper with warm hairlines. The playful material of the parent world is left out on purpose: there are no clay illustrations, no tinted module cards and no animated in-card loops. White space, sharp tables and plain status words do that work instead.

The four surfaces share one thread, the four-item readiness checklist: **licence, pharmacist, weekly stock, counter QR**, always in that order. On the landing page it shows what is left after you type the shop name. On the dashboard it is the home screen. On the public page the sections follow the same order. The counter sign is the last item ticked. Status is always called readiness.

Two objects are drawn in code, not photographed: a portrait phone showing the visitor's own public page, and the counter sign as a printed placard. The page belongs to the pharmacy, so on the public page the pharmacy's name, licence and pharmacist lead, and Maneeo appears only as a footer credit.

**Key Characteristics:**
- One committed green field (the landing hero), then ivory ground with white paper surfaces and #D8D2C6 hairlines.
- Turmeric only for missing and stale states, always paired with a word or an icon.
- Baloo 2 800 for headlines; Mukta for everything else; tabular figures for quantities, money, phone numbers and registration numbers.
- Fully round controls (999px) and 20px cards; flat cards with one soft shadow only on objects.
- A pressable lip on filled buttons.
- No shipping raster images: the QR codes are generated at runtime, and the fonts and brand mark are reused self-hosted assets.

## Colors

The parent's green and warm neutrals, with white paper in place of the parent's cream and turmeric moved from warmth to warning.

### Primary
- **Green-Cross Green** (green): the landing hero field, primary buttons, links, input focus border, checked radio cards, the active segment of segmented controls, and list ticks. It is the same value as the parent world's Maneeo Green.
- **Pressed Green** (green-deep): hover for primary buttons and links; the sign card's URL line.
- **Night Green** (green-night): headings on paper, the drawn phone body, the sign card border, the closing band, text on sage, and the default focus outline.

### Secondary
- **Sage** (sage): the "ready" state, as ready chips, done checklist dots and the active rail link. Also the pharmacist photo ring and monogram disc.
- **Sage Soft** (sage-soft): hover fills for secondary and ghost buttons, rail and menu links, the active bottom tab, the published-status card, the phone preview's status and title bars, and the "ok" banner.
- **Sage Deep** (sage-deep): the published-status card and ok-banner border, and the scrollbar thumb.

### Tertiary
- **Turmeric** (turmeric): only the border of stale and warning banners. Never a fill, never text.
- **Turmeric Soft** (turmeric-soft): the fill for missing and stale chips, missing checklist dots, the landing's pending checklist icons, the phone preview's "Add after sign up" value, and stale or warning banners. Two non-state uses ship: the focus colour on green and night-green fields, and text selection (see The Focus On Green Exception).
- **Turmeric Ink** (turmeric-ink): text on turmeric-soft (7.3:1).
- **Danger, Danger Soft, Danger Deep** (danger, danger-soft, danger-deep): destructive actions (close premises, revoke), the error banner and the danger zone. They are separate from turmeric: turmeric means "needs attention", danger means "this cannot be undone or failed".

### Neutral
- **Warm Ivory** (ivory): the page ground below the hero, and the inside of the dashboard's preview frame.
- **White Paper** (paper): every reading surface, including cards, tables, the phone screen, the sign, the public header, the dashboard rail and bottom bar, inputs, and the light button.
- **Warm Paper** (paper-warm): table header rows, radio cards, the landing checklist tiles and the greyed example blocks.
- **Raised** (raised): toggle and segmented-control tracks, neutral chips, skeleton blocks and image placeholders.
- **Hairline** (line): every 1px divider and card border.
- **Strong Hairline** (line-strong): input, select and secondary-button strokes, dashed example borders and the preview frame.
- **Ink, Ink Soft, Muted** (ink, ink-soft, muted): primary text, secondary body text on paper, and hints, sub-lines and table headers (muted is 8:1 on white).
- **Placeholder** (placeholder): input placeholder text only.
- **On Green Muted** (on-green-muted): the subhead and secondary text on the green fields.
- **Print Black** (print-black): the counter sign, printed black on white.

### Named Rules
**The One Green Field Rule.** Solid green as a ground appears once per surface: the landing hero (#246B45), plus the night-green closing band on the landing page. The dashboard and public page have no green field; there, green is for actions and headings only.

**The White Paper Rule.** Anything a customer, inspector or owner reads closely (the public page, tables, the phone screen, the sign) sits on pure white #FFFFFF, not the parent's cream. Ivory is the ground around paper, never the paper itself.

**The Turmeric Means Attention Rule.** Turmeric is for things that are missing or stale (and close relatives: an expired licence, an offline copy, a duplicate import). It always comes with a word ("Add after sign up", "Stock may be out of date…", "Expired") and, on banners and the landing checklist, an icon. Colour never carries the state alone.

**The Focus On Green Exception.** On green and night-green fields the focus ring and input focus glow use turmeric-soft (5.2:1 against green), because night green on green is only 1.9:1. This is the only reason turmeric-soft appears outside a state.

## Typography

**Display Font:** Baloo 2 (with Mukta, system-ui fallback), self-hosted from the shop site's `/fonts/`, Latin and Devanagari.
**Body Font:** Mukta (with system-ui fallback), self-hosted from the same files.

**Character:** The parent's heavy, round Baloo 2 used sparingly, at one weight (800) and modest sizes, over a quiet Mukta that sets English and Hindi at the same rhythm. The result reads as a clean form rather than a poster.

### Hierarchy
- **Display** (800, clamp 2.25 to 3.6rem, 1.06, -0.025em, max 15ch): the landing hero headline only, in white on green. Hindi: clamp 2 to 3.1rem, 1.28, no tracking, max 18ch.
- **Headline** (800, clamp 1.75 to 2.45rem): landing section headings in night green, max 26ch; the closing band uses clamp 1.85 to 2.7rem.
- **Screen title** (800, clamp 1.65 to 2.25rem): the dashboard's screen h1 in night green.
- **Pharmacy name** (800, clamp 1.65 to 2.5rem): the public page header. Shop names wrap anywhere, so long Hindi or English names never overflow.
- **Title** (800, clamp 1.3 to 1.65rem): public section titles; dashboard card titles at 1.35 to 1.4rem.
- **Lede** (400, clamp 1.05 to 1.1875rem, 1.55, max 44ch): the hero subhead; section ledes at 1.0625rem, max 60ch.
- **Body** (400, 1.0625rem, 1.6; Hindi 1.7): running text.
- **Table** (400, 0.95 to 0.96rem, tabular figures in numeric columns): stock and price tables. Header cells are Mukta 700 at 0.875rem, muted, on warm paper.
- **Button / Label / Chip / Tab** (Mukta 700 at 1rem, 0.95rem, 0.875rem and 0.78rem): controls, field labels, status chips and bottom-bar labels.

All headings share line height 1.12 and -0.02em tracking (Hindi 1.32 and 0), with `text-wrap: balance`.

### Named Rules
**The One Weight Headline Rule.** Baloo 2 appears only at 800, and only on headings and on the names that act as headings: the brand wordmark, the shop name in the phone preview and on the sign, and the initials in pharmacist and example avatar discs. Body, labels, buttons, chips, tables and the sign's URL and copy are Mukta.

**The Tabular Figures Rule.** Quantities, money, phone numbers, licence and registration numbers, result counts and the phone status bar set `font-variant-numeric: tabular-nums`, and numeric table columns align right.

**The No Uppercase Rule.** No uppercase labels, eyebrows or tracked caps anywhere. The only positive tracking is the OTP input (0.25em), which spaces digits.

## Layout

The landing page is a single `min(100% - 2 × gutter, 1180px)` column. The first viewport is a green shell (a 62px header row, then the hero grid). The hero is two columns (about 1.02fr and 0.98fr): on the left the headline, subhead, then the shop-name field and district picker side by side, and the primary button directly under them; on the right the preview stage, a 272px phone with a 208px sign card overlapping its lower right corner (-14px across, -22px down). A white checklist band of four tiles follows immediately, then the below-the-fold sections at clamp 44 to 76px block padding, alternating ivory and white paper bands.

At 960px and below the hero, split and hospital grids go single column and the checklist goes to two columns. At 640px and below the fields stack and the stage becomes one column, in the order field, button, phone, then sign (sign up to 240px wide). The checklist goes to one column.

The dashboard is a 248px sticky white left rail beside a main column that is fluid up to 1040px. At 899px and below the rail disappears and a fixed four-tab bottom bar takes over, and the main column gains 88px bottom padding plus the safe-area inset. Forms use two- and three-column rows that collapse to one at 640px. Sign-in is a single 460px column.

The public page is one column up to 960px, with 24px between sections, in checklist order: header, licence, pharmacist, stock (search then table, first 50 with "Show more"), price lists, footer. Info cards sit in an auto-fit grid of at least 260px.

Every interactive target is at least 44px tall.

## Elevation & Depth

The system is mostly flat. Paper surfaces separate from the ivory with a 1px hairline, not a shadow. Lift is kept for objects that are physical in the story: buttons, the drawn phone, the sign card propped against it, and the dashboard dialog. Shadows are tinted night green and use negative spread, so they pool under the object.

### Shadow Vocabulary
- **Button Lift with Lip** (`box-shadow: 0 10px 22px -12px rgb(20 61 40 / 0.55), inset 0 -2px 0 rgb(0 0 0 / 0.14)`): primary buttons.
- **Light Lip** (`box-shadow: 0 8px 20px -12px rgb(10 34 22 / 0.45), inset 0 -2px 0 rgb(20 61 40 / 0.12)`): the white light button on green fields (the landing hero CTA).
- **Phone Drop** (`box-shadow: 0 24px 48px -24px rgb(12 36 24 / 0.52), 0 6px 16px rgb(12 36 24 / 0.14)`): the drawn phone.
- **Sign Drop** (`box-shadow: 0 18px 34px -20px rgb(10 34 22 / 0.55)`): the sign card on the landing page.
- **Dialog Drop** (`box-shadow: 0 24px 48px -20px rgb(20 61 40 / 0.45)`, backdrop `rgb(20 61 40 / 0.42)`): native dialogs.
- **Card Whisper** (`--shadow-card: 0 1px 2px rgb(36 39 34 / 0.05), 0 12px 28px -20px rgb(20 61 40 / 0.22)`): defined in the tokens but not applied by any shipped rule.
- **Focus Glow** (`box-shadow: 0 0 0 3px rgb(36 107 69 / 0.18)`): input focus on paper; turmeric-soft at full opacity on green.

### Named Rules
**The Pressable Lip Rule.** Filled buttons (primary and light) carry a 2px inset bottom lip and a soft tinted lift. Hover raises them 1px and active returns them to rest (0.18s, `cubic-bezier(0.16, 1, 0.3, 1)`). Secondary, ghost and danger buttons stay flat.

**The Flat Paper Rule.** Cards, tables, banners and the public header are flat white with a hairline. Shadows belong to objects, not containers.

## Shapes

All controls are fully round (999px): buttons, single-line inputs and selects, chips, rail and menu links, the language toggle and segmented controls. Cards, tables, banners, dialogs, radio cards, textareas and the public header use 20px. Smaller elements step down to 16px (dashed example blocks and the on-screen sign sheet), 12px (landing checklist tiles, bottom tabs and document previews) and 8px (the brand mark tile and the printed sign's QR frame). The drawn phone is 38px with a 29px screen. Status dots, avatars and photos are full circles. Borders are 1px hairlines; inputs and secondary buttons use 1.5px strokes; the example blocks use dashed 1px strokes to mark sample content.

## Components

### Buttons
Round, plain and pressable.
- **Shape:** fully round (999px), at least 44px tall, padding 0.72em by 1.35em, Mukta 700 at 1rem, with a 1.5px transparent border.
- **Primary:** green with white text and the Button Lift with Lip shadow. Hover goes green-deep and lifts 1px.
- **Light:** white with night-green text and the Light Lip. It is the primary action on green fields: "Make this page — free" in the hero (padding 0.85em by 1.65em, 1.0625rem).
- **Secondary:** white with night-green text and a line-strong stroke; hover fills sage-soft with a green stroke.
- **Ghost:** transparent green text; hover fills sage-soft.
- **Danger:** danger red with white text; hover danger-deep.
- **On-green outline:** translucent white fills (14% at rest, 24% on hover) with a 34% to 45% white stroke, for header sign-in and the WhatsApp close action.
- **Small:** padding 0.55em by 1.05em, 0.9375rem, still 44px tall.
- **Disabled / busy:** 58% opacity, no transform.
- **Focus:** 3px night-green outline at 3px offset (turmeric-soft on green).

### Chips
- **Style:** fully round, Mukta 700 at 0.875rem, padding 0.3em by 0.8em, never wrapping.
- **State:** ready (sage with night-green text), missing and stale (turmeric-soft with turmeric-ink), neutral (raised with muted), danger (danger-soft with danger-deep). Every chip states its meaning in words, such as "Ready", "Your page: 3 of 4 ready" or "Expired".

### Cards / Containers
- **Corner Style:** 20px.
- **Background:** white paper; published status in sage-soft with a sage-deep border; danger zone in danger-soft with a danger border.
- **Shadow Strategy:** none (The Flat Paper Rule).
- **Border:** 1px hairline.
- **Internal Padding:** clamp 18 to 26px.

### Banners
A row with an icon first, then plain text, 20px corners, padding 14px by 18px. Stale and warning: turmeric-soft fill, turmeric border, turmeric-ink text, with a warning icon on the public page. Error: danger tones. Ok: sage-soft with a sage-deep border. They are announced with `role="status"`.

### Inputs / Fields
- **Style:** white, 1.5px line-strong stroke, fully round single-line fields at least 46px tall, Mukta 400 at 1rem. Selects draw their own chevron. Textareas use 20px corners. Labels are Mukta 700 at 0.95rem above the field; hints are muted at 0.875rem. The stroke is 1.8:1 against white, which is under the 3:1 non-text target. It is recorded as the shipped value, not as a standard to copy.
- **Focus:** the border goes green with a 3px glow at 18% green. On the green hero the border goes white with a turmeric-soft ring.
- **Phone input:** one round field with a "+91" tabular prefix divided by a hairline, focused as a unit.
- **Radio cards and segmented controls:** radio cards are 20px warm-paper tiles that turn sage-soft with a green stroke when checked. Segmented controls are a raised round track whose active segment is solid green with white text.

### Tables
Stock, price and import tables sit in a white 20px wrapper with a hairline border and horizontal scroll. Cells are padded 11px by 14px (9px by 10px under 640px), header cells are warm paper and muted 700, rows are divided by hairlines, and numeric columns align right in tabular figures. Unknown quantities, prices and dates show "—", never 0. Money is rendered from integer paise as "₹1,234.50" in en-IN grouping, with no floating-point step.

### Navigation
- **Left rail (900px and up):** a 248px white column with a hairline right edge, sticky at full height. From top to bottom: the brand, a premises switcher when there is more than one, the primary links (Home, Stock, Page), a hairline, the secondary links (licences, pharmacists, price lists, sign, staff for owners only, settings), and a footer row with the language toggle and sign-out. Links are round 44px rows in ink-soft, 600. Hover is sage-soft and the active link is sage with night-green 700 text and `aria-current="page"`.
- **Bottom bar (899px and down):** fixed white bar with a hairline top edge and four equal tabs: Home, Stock, Page and More. Each tab is a stroke icon over a 0.78rem 700 label, 50px tall with 12px corners. The active tab is sage-soft with night-green text. More opens a native dialog listing the secondary links.
- **Landing header:** on green, the brand wordmark (white mark tile, Baloo 800), the on-green language toggle and an on-green outline "Sign in".
- **Language toggle:** a raised round track with two 38px segments ("EN" and "हिं"); the active one is white with a faint shadow.

### Readiness Checklist (signature thread)
The same four items in the same order on every surface: licence, pharmacist, weekly stock, counter QR.
- **Landing:** a white band directly under the hero with four 12px warm-paper tiles. Each tile has a 24px circular status icon, a 700 title and a muted status line. Pending items use a turmeric-soft disc with an exclamation icon and "Add after sign up"; the QR item uses a sage disc with a QR icon and "Ready when you publish".
- **Dashboard home:** a white card headed by a "Your page: N of 4 ready" chip, with one row per item divided by hairlines. Each row has a 26px status dot (sage tick or turmeric-soft mark), a status chip in words, a detail line indented 36px, and the row's next action as buttons.
- **Public page:** the sections follow the checklist order (licence, pharmacist, stock), and the sign is the QR.
- **Counter sign:** the last item, printed.

### Drawn Portrait Phone (signature)
A 272px phone at a 9:17 aspect ratio, drawn in HTML and CSS: a night-green body with 38px corners and 10px padding, a white 29px screen, a sage-soft status bar (tabular "9:41" and a drawn battery) and title bar ("Maneeo Pharmacy" with an "Example" pill), then the shop name (Baloo 800, 1.25rem, night green), the district, a green "Stock updated today" tick line, and hairline rows for licence, pharmacist and four sample medicines with tabular quantities. Typing a shop name updates the name and the sign on every keystroke with no transition. When a real name is typed, the sample stock rows collapse to one turmeric-soft "Add after sign up" row. It casts the Phone Drop. It is not tilted and does not animate.

### Counter Sign (signature, printed object)
- **On the landing page:** a white placard with a 6px night-green border and 20px corners, propped over the phone's corner with the Sign Drop. It holds the shop name (Baloo 800, two lines at most), a 112px QR on white in a 10px hairline frame, the full URL in green-deep 700, the English and Hindi scan lines in muted 0.72rem, and a small "Maneeo Pharmacy" credit.
- **In the dashboard (screen preview):** pure black on white with a 6px black border and 16px corners, up to 540px wide for A4 and 400px for A5. It holds the name (Baloo 800, clamp 1.8 to 2.6rem), a QR up to 280px (220px for A5) in a 2px black, 8px-radius frame, the URL in Mukta 700, the English copy (700) and the Hindi copy (600), and a credit line above a 1.5px black rule.

### Print Sheet
Print CSS turns the sign into the page. It uses named pages `sign-a4` (A4 portrait, 12mm margin) and `sign-a5` (A5 portrait, 10mm margin), forces white and black with `print-color-adjust: exact`, and hides the rail, bottom bar, skip link and every `.sign-no-print` control. The sheet fills the page width with a 4pt black border, 6pt corners and no shadow, and never breaks across pages.
- **A4:** name 28pt, QR 98mm square with 3mm padding, URL 13pt, English 14pt, Hindi 13pt, padding 14mm by 12mm.
- **A5:** name 20pt, QR 68mm with 2mm padding, URL 10pt, English 11pt, Hindi 10.5pt, padding 8mm, gap 6mm.

The QR alone downloads as a runtime-generated PNG for bills.

### Public Page States
A loading skeleton (raised blocks with 20px corners, pulsing opacity 0.55 to 1 over 1.3s, stopped under reduced motion) shows the header first. 404 and 410 states are a single plain column with a night-green heading and actions. A stale stock banner appears above the sections when stock is more than 7 days old.

### Motion
Motion is limited to state transitions: 0.16 to 0.18s on `cubic-bezier(0.16, 1, 0.3, 1)` for buttons and fields, and the skeleton pulse. There are no reveal animations, scroll effects or loops. Under reduced motion all transitions and animations collapse to 0.01ms and smooth scrolling turns off.

### Provenance
No raster images ship. The QR codes are generated at runtime by the vendored qrcode-generator 2.0.4 (see `frontend/pharma/VENDOR.lock.json`), and the landing page's no-JS fallback is a static SVG QR (`src/img/qr-default.svg`). Icons are inline stroke SVGs (1.85 stroke, round caps). The fonts are the shop site's self-hosted Baloo 2 and Mukta (`frontend/src/fonts`), and the brand mark and lockup are the existing exact brand SVGs, both copied in by `frontend/scripts/build.py`. Raster files are only ever user uploads (licence scans and pharmacist photos) and the runtime QR PNG download.

## Do's and Don'ts

### Do:
- **Do** keep the four-item checklist (licence, pharmacist, weekly stock, counter QR) in that order on every surface, and call its status "readiness" ("Your page: 3 of 4 ready").
- **Do** put reading surfaces on white #FFFFFF with #D8D2C6 hairlines over the ivory ground.
- **Do** keep solid green as a field only on the landing hero and the closing band.
- **Do** pair every turmeric state with words, plus an icon on banners and checklist icons.
- **Do** set headings in Baloo 2 800 and everything else in Mukta, with tabular figures for quantities, money and registration numbers.
- **Do** keep controls fully round (999px), cards at 20px and touch targets at least 44px.
- **Do** give filled buttons the 2px pressable lip and a 1px hover lift.
- **Do** show unknown data as "—" and money as ₹ from integer paise.
- **Do** label sample content "Example" and draw it in code.
- **Do** keep the printed sign black on white, with the full URL and English and Hindi copy.

### Don't:
- **Don't** use "compliant", "certified", "approved" or "FSDA approved" for status; it is readiness.
- **Don't** use fear marketing about licence suspension, invented counts of pharmacies, testimonials, competitor names or AI vendor names. Billing tools appear only as import formats ("Marg CSV / XLSX", "Vyapar Excel").
- **Don't** use any pricing word but "Free"; there are no prices, plans or pricing tables.
- **Don't** use turmeric as a decorative fill, for text, or as the only signal of a state.
- **Don't** bring in the parent world's clay illustrations, tinted module cards or in-card loops.
- **Don't** put drop shadows on cards, tables or banners.
- **Don't** use uppercase eyebrows, kickers or tracked labels.
- **Don't** show 0 for unknown stock, or format money through floating-point rupees.
- **Don't** ship raster images; generate QRs at runtime and keep imagery drawn in code.
