---
name: Maneeo
description: The Maneeo app's home screen at page scale, the public website for a kirana store app.
colors:
  ivory: "#F7F3E9"
  paper: "#FCF9F2"
  raised: "#F0EADF"
  line: "#D8D2C6"
  green: "#246B45"
  green-deep: "#1A5134"
  green-night: "#143D28"
  sage: "#DCEBDF"
  sage-deep: "#C3D9C6"
  turmeric: "#D8892B"
  turmeric-soft: "#F8E5C7"
  turmeric-ink: "#5B4526"
  ink: "#242722"
  card-ink: "#3D4239"
  muted: "#4C524A"
  white: "#FFFFFF"
typography:
  display:
    fontFamily: "'Baloo 2', 'Mukta', system-ui, sans-serif"
    fontSize: "clamp(2.6rem, 6.4vw, 5.4rem)"
    fontWeight: 800
    lineHeight: 1.08
    letterSpacing: "-0.03em"
  headline:
    fontFamily: "'Baloo 2', 'Mukta', system-ui, sans-serif"
    fontSize: "clamp(2.4rem, 4.6vw, 4rem)"
    fontWeight: 800
    lineHeight: 1
    letterSpacing: "-0.025em"
  headline-billing:
    fontFamily: "'Baloo 2', 'Mukta', system-ui, sans-serif"
    fontSize: "clamp(3.4rem, 8vw, 7rem)"
    fontWeight: 800
    lineHeight: 1
    letterSpacing: "-0.025em"
  section:
    fontFamily: "'Baloo 2', 'Mukta', system-ui, sans-serif"
    fontSize: "clamp(2.2rem, 4.4vw, 3.6rem)"
    fontWeight: 700
    lineHeight: 1.08
    letterSpacing: "-0.015em"
  title:
    fontFamily: "'Baloo 2', 'Mukta', system-ui, sans-serif"
    fontSize: "clamp(1.5rem, 2.4vw, 2rem)"
    fontWeight: 700
    lineHeight: 1.15
  subtitle:
    fontFamily: "'Mukta', system-ui, sans-serif"
    fontSize: "1.25rem"
    fontWeight: 400
    lineHeight: 1.6
  lede:
    fontFamily: "'Mukta', system-ui, sans-serif"
    fontSize: "clamp(1.125rem, 1.6vw, 1.3rem)"
    fontWeight: 400
    lineHeight: 1.6
  body:
    fontFamily: "'Mukta', system-ui, sans-serif"
    fontSize: "1.0625rem"
    fontWeight: 400
    lineHeight: 1.6
  fine:
    fontFamily: "'Mukta', system-ui, sans-serif"
    fontSize: "0.95rem"
    fontWeight: 400
    lineHeight: 1.6
  button:
    fontFamily: "'Mukta', system-ui, sans-serif"
    fontSize: "1.0625rem"
    fontWeight: 700
    lineHeight: 1
  label:
    fontFamily: "'Mukta', system-ui, sans-serif"
    fontSize: "0.85rem"
    fontWeight: 800
    lineHeight: 1
    letterSpacing: "0.1em"
rounded:
  xs: "8px"
  sm: "12px"
  md: "16px"
  strip: "20px"
  card-mobile: "22px"
  card: "28px"
  device: "44px"
  full: "999px"
spacing:
  gutter: "clamp(16px, 4vw, 40px)"
  wrap: "1240px"
  card-gap: "clamp(16px, 2vw, 24px)"
  card-padding: "clamp(24px, 3.4vw, 44px)"
  card-padding-mobile: "22px 18px"
  strip-padding: "14px"
  section-block: "clamp(56px, 8vw, 104px)"
  band-block: "clamp(48px, 7vw, 88px)"
components:
  button-primary:
    backgroundColor: "{colors.green}"
    textColor: "{colors.white}"
    typography: "{typography.button}"
    rounded: "{rounded.full}"
    padding: "0.95em 1.35em"
  button-primary-hover:
    backgroundColor: "{colors.green-deep}"
    textColor: "{colors.white}"
  button-small:
    backgroundColor: "{colors.green}"
    textColor: "{colors.white}"
    rounded: "{rounded.full}"
    padding: "0.7em 1.1em"
  button-light:
    backgroundColor: "{colors.ivory}"
    textColor: "{colors.green-night}"
    typography: "{typography.button}"
    rounded: "{rounded.full}"
    padding: "0.95em 1.35em"
  button-light-hover:
    backgroundColor: "{colors.white}"
    textColor: "{colors.green-night}"
  pill-tag:
    backgroundColor: "{colors.sage}"
    textColor: "{colors.green}"
    typography: "{typography.label}"
    rounded: "{rounded.full}"
    padding: "0.45em 0.9em"
  chip:
    backgroundColor: "{colors.raised}"
    textColor: "{colors.muted}"
    rounded: "{rounded.full}"
    padding: "0.25em 0.7em"
  chip-warn:
    backgroundColor: "{colors.turmeric}"
    textColor: "{colors.ink}"
  chip-ok:
    backgroundColor: "{colors.sage}"
    textColor: "{colors.green}"
  card-sage:
    backgroundColor: "{colors.sage}"
    textColor: "{colors.ink}"
    rounded: "{rounded.card}"
    padding: "{spacing.card-padding}"
  card-turmeric:
    backgroundColor: "{colors.turmeric-soft}"
    textColor: "{colors.ink}"
    rounded: "{rounded.card}"
    padding: "{spacing.card-padding}"
  screen-strip:
    backgroundColor: "rgb(255 255 255 / 0.72)"
    rounded: "{rounded.strip}"
    padding: "{spacing.strip-padding}"
  lang-toggle:
    backgroundColor: "{colors.raised}"
    textColor: "{colors.muted}"
    rounded: "{rounded.full}"
    padding: "3px"
  lang-toggle-active:
    backgroundColor: "{colors.white}"
    textColor: "{colors.ink}"
---

# Design System: Maneeo

<!-- Sibling world: Maneeo Pharmacy (pharma.maneeo.shop, frontend/pharma/src) is documented in frontend/pharma/DESIGN.md with its sidecar frontend/pharma/.impeccable/design.json. This file stays authoritative for the shop app and maneeo.shop. -->

## Overview

**Creative North Star: "The App's Home Screen at Page Scale"**

The Maneeo website is not a marketing layer laid over the product. It is the product's own home screen enlarged: the app's header row becomes the hero, and the app's module cards (Billing, Orders, Customers, Inventory, Staff) become the page's sections, each opened to show a slice of its real screen at work. The palette, the card colours, the clay illustrations and the small chrome (pill tag, Pay button, qty steppers, status chips) all originate in the Maneeo Android app (`store/app/lib/core/theme/app_colors.dart` and `store/app/assets/illustrations/home/`); the website extends them to page scale and adds only the deeper greens it needs for large type and a closing band.

The feel is warm, rounded and counter-ready: an ivory ground, big soft cards in pale green and turmeric-soft, chunky Baloo 2 headlines, and plain Mukta body text sized for bright light on small screens. Density is low at page level and high inside the drawn app screens, which use the app's own compact rhythm. Motion is reserved for the in-card screens: each plays its loop once when scrolled into view and settles to a final state, and the final state is what reduced-motion and no-JS visitors see.

The page rejects the generic SaaS layout (hero, three icon cards, testimonial strip, pricing table). Trust comes from the product's screens being shown working, not from decoration.

**Key Characteristics:**
- Ivory page, module cards in the app's two container colours (pale green and turmeric-soft).
- Baloo 2 display at heavy weights, Mukta body; Hindi gets more line height and no negative tracking.
- Very round geometry: fully round controls, 28px cards, a 44px phone.
- App screens drawn in code with example data, labelled "Example".
- Clay illustrations from the app carry the imagery; no photographs, no stock art.
- Bilingual (English and Hindi) with a segmented language toggle.

## Colors

A warm, food-shop palette: ivory paper, a confident shop green, and turmeric as the warm second voice, all taken from the app's approved brand primitives.

### Primary
- **Maneeo Green** (green): the action colour, from the app's `maneeoGreen`/`action`. Primary buttons, the header CTA, links, list markers, ticks, "ok" chip text and the pill tag's text.
- **Pressed Green** (green-deep): website-only. Hover state for green buttons and links.
- **Night Green** (green-night): website-only. Large display headlines (hero, legal titles, promise titles), the closing band background, the active bill tab, and the phone body gradient's dark end.

### Secondary
- **Turmeric** (turmeric): from the app's `turmeric`/`copper`. Warning chips ("Low", "Due 28 Nov"), always with charcoal text. Never a large fill.
- **Turmeric Soft** (turmeric-soft): the app's `copperContainer`. Background of the Customers (udhaar) and Inventory cards, and text selection.
- **Turmeric Ink** (turmeric-ink): the warm brown for subtitle and body text on turmeric-soft cards, replacing grey-green muted text there.

### Tertiary
- **Pale Sage** (sage): the app's `paleGreen`/`actionContainer`. Background of the Billing, Orders and Staff cards, the pill tag, "ok" chips, the hero avatar disc and outgoing chat bubbles.
- **Deep Sage** (sage-deep): website-only. Scrollbar thumb and the loose-quantity stepper border.

### Neutral
- **Warm Ivory** (ivory): the app's `warmIvory`/`canvas`. Page background, header (at 92% with blur), footer, and the light button on the green band.
- **Paper** (paper): the app's `surfaceLow`. The promises band and the avatar's inner ring.
- **Raised** (raised): the app's `raised`. Language toggle track and neutral chips.
- **Soft Line** (line): the app's `outlineSoft`. Hairlines: scrolled header border, band borders, legal-page divider.
- **Charcoal Ink** (ink): the app's `charcoal`. All primary text and card titles.
- **Card Ink** (card-ink): body text inside sage cards.
- **Muted Ink** (muted): secondary text (lede, subtitles, fine print, inactive toggle). Slightly darker than the app's `mutedInk` for page-scale legibility.

### Named Rules
**The Two Containers Rule.** Module cards use only the app's two container colours: pale sage for Billing, Orders and Staff; turmeric-soft for Customers and Inventory. A new module card takes one of these two, never a third tint.

**The Warm Text On Warm Ground Rule.** Secondary text on turmeric-soft is turmeric ink, not the grey-green muted ink.

**The Brand Primitives Come From The App Rule.** Ivory, green, pale green, turmeric and charcoal are the app's approved primitives. The website may add deeper shades for scale, but never re-tint the primitives.

## Typography

**Display Font:** Baloo 2 (with Mukta, system-ui fallback), self-hosted, weights 500 to 800, Latin and Devanagari subsets.
**Body Font:** Mukta (with system-ui fallback), self-hosted, weights 400, 600 and 700, Latin and Devanagari subsets.

**Character:** Baloo 2 is round, heavy and friendly, the app's own headline voice at poster size. Mukta is a quiet, highly legible Indian sans that handles English and Hindi with the same rhythm.

### Hierarchy
- **Display** (800, clamp 2.6 to 5.4rem, -0.03em, max 13ch): the hero headline only, in night green.
- **Headline** (800, clamp 2.4 to 4rem, line-height 1, -0.025em): module card titles in charcoal. The Billing card scales to clamp 3.4 to 7rem as the lead card.
- **Section** (700, clamp 2.2 to 3.6rem): the closing band headline; legal page titles use clamp 2.2 to 3.2rem in night green.
- **Title** (700, clamp 1.5 to 2rem, 1.15): promise statements; legal h2 at 1.6rem.
- **Subtitle** (400, 1.25rem): the module's one-line app subtitle under each card title.
- **Body** (400, 1.0625rem, 1.6): running text, card body at max 46ch, legal text at max 70ch.
- **Fine** (400, 0.95rem, muted): availability notes and footer text.
- **Label** (800, 0.85rem, 0.1em, uppercase): the pill tag only.

### Named Rules
**The Hindi Breathing Rule.** Under `lang="hi"`, body line height rises to 1.7, headings to at least 1.3 (the hero to 1.6), and every negative or positive letter-spacing resets to 0. Uppercase tracking never applies to Devanagari.

**The Heavy Headline Rule.** Headlines are Baloo 2 at 700 or 800. Body copy is never Baloo 2; it is Mukta.

## Layout

A single centred column, `min(100% - 2 × gutter, 1240px)`, with a fluid gutter (16px to 40px). The page reads top to bottom as the app's home screen: a header row (headline, pill, lede, CTA; round avatar right), then the module cards in the app's home order, then a full-bleed paper band of three plain promises, a full-bleed night-green closing band, and an ivory footer.

Cards sit in a two-column grid with 16px to 24px gaps; the Billing card spans both columns and splits into copy left and phone right. The sticky header is 72px tall (64px on phones).

Responsive behaviour:
- At 960px and below, the Billing card stacks, the phone centres and the Billing illustration hides.
- At 860px and below, cards, promises and the closing grid go single column, and the avatar shrinks to 96px.
- At 560px and below, the avatar and the header CTA hide, cards tighten to 22px radius with 22px by 18px padding, and the phone stands upright at full width up to 300px.

Legal pages switch to reading mode: one 70ch column, generous block padding, green list markers.

## Elevation & Depth

A soft, lifted hybrid. Surfaces are flat colour fields; depth comes from diffuse, tinted shadows under objects that feel physical (buttons, the phone, the avatar disc, the clay illustrations) and from a small inset "bottom lip" on buttons that makes them feel pressable, like the app's. Cards themselves cast no shadow; their colour separates them from the ivory.

### Shadow Vocabulary
- **Green Lift** (`box-shadow: 0 10px 22px -10px rgb(36 107 69 / .7), inset 0 -3px 0 rgb(0 0 0 / .14)`): primary button at rest; deepens on hover.
- **Pressable Lip** (`box-shadow: inset 0 -3px 0 rgb(0 0 0 / .1)`): light button on the green band.
- **Device Drop** (`box-shadow: inset 0 0 0 2px rgb(255 255 255 / .12), 0 30px 50px -24px rgb(20 61 40 / .6), 0 8px 16px rgb(36 39 34 / .16)`): the drawn phone.
- **Strip Float** (`box-shadow: 0 1px 0 rgb(255 255 255 / .8) inset, 0 10px 24px -18px rgb(36 39 34 / .4)`): the white screen strips inside cards.
- **Clay Drop** (`filter: drop-shadow(0 16px 18px rgb(36 39 34 / .18))`): clay illustrations on cards; the closing illustration uses a deeper drop on green.

### Named Rules
**The Tinted Shadow Rule.** Shadows are tinted with charcoal or green and use negative spread so they pool under the object. No neutral grey or black hard-edged shadows.

**The Flat Card Rule.** Module cards are flat colour. Lift belongs to the objects on them.

## Shapes

Everything is round. Controls, pills, chips and the language toggle are fully round (999px). Module cards use 28px corners (22px on phones), in-card screen strips 20px, and the drawn phone 44px with a 35px screen. Small in-screen elements use 8px to 16px. The hero avatar is a full circle with a 10px paper ring, and the shopkeeper breaks out of its bottom edge. Chat bubbles use 16px corners with one 4px tail corner. There are no sharp corners anywhere on the landing page.

## Components

### Buttons
Rounded, chunky and pressable, like the app's.
- **Shape:** fully round (999px).
- **Primary:** green on white text, Mukta 700, padding 0.95em by 1.35em, with a leading stroke icon and the Green Lift shadow.
- **Hover / Focus:** hover darkens to green-deep and lifts 2px (0.25s, ease-out `cubic-bezier(.16, 1, .3, 1)`); active returns to rest. Focus shows a 3px outline at 3px offset in a colour that reaches at least 3:1 against the ground it sits on.
- **Small:** the header CTA, 0.95rem, padding 0.7em by 1.1em, no lift shadow. Hidden on phones.
- **Light:** ivory with night-green text, for use on the night-green band; hover goes white and lifts.
- **Text link:** green, 600, no underline at rest, underline on hover, with a trailing stroke arrow.

### Pill Tag
The app's uppercase status pill: sage fill, green text, Mukta 800 at 0.85rem with 0.1em tracking, fully round. It carries one real product status (on the site: "Free during early access") and sits below the headline it qualifies.

### Chips
- **Style:** fully round, 0.85rem, 700. Neutral chips are raised with muted text.
- **State:** "warn" is turmeric with charcoal text (due dates, low stock); "ok" is sage with green text (settled, in stock, owner). Every chip carries a word, so colour never carries meaning alone.

### Cards / Containers
- **Corner Style:** 28px (22px on phones).
- **Background:** sage or turmeric-soft, by module (see The Two Containers Rule).
- **Shadow Strategy:** none; see The Flat Card Rule.
- **Border:** none.
- **Internal Padding:** clamp 24px to 44px; 22px by 18px on phones.
- **Anatomy:** card title, app subtitle, a clay illustration top-right, body text, then a screen strip.

### Screen Strip
A slice of the module's real screen: 72% white on the card colour, 20px corners, 14px padding, rows divided by 8%-charcoal hairlines, amounts in tabular numerals, chips right-aligned, and a green "Example" note line.

### Navigation
A sticky ivory header (92% opacity, blur 10px) with the Maneeo lockup left and, on the right, a language toggle and the small CTA. The bottom border appears only after scrolling. The language toggle is a raised round track with two segments; the active segment is white with charcoal text and a faint shadow. Legal pages replace the actions with a "Back to Maneeo" text link.

### Drawn Phone (signature)
The Billing card's phone is drawn in HTML and CSS: a green gradient body (44px corners, rotated 2deg on desktop), a cream screen, a blurred viewfinder with a mint scan frame and scan line, bill tabs, item rows with letter thumbnails and qty steppers, a pay bar with a count-up total, and a "Paid · UPI" green panel. It plays once when scrolled into view and settles on the paid state, with an accessible label describing the example.

### Motion
Reveal transitions use opacity, an 8px rise and a 2px blur clearing over 0.45s to 0.55s on `cubic-bezier(.16, 1, .3, 1)`. Loops play once and settle. Under reduced motion or without JS the final state shows immediately.

## Do's and Don'ts

### Do:
- **Do** take every brand primitive from the app's `app_colors.dart`; add only deeper shades the page needs for scale.
- **Do** give each module card one of the two container colours and a clay illustration from `store/app/assets/illustrations/home/`.
- **Do** show the product by drawing its screens in code with example data labelled "Example".
- **Do** set headlines in Baloo 2 at 700 to 800 and body in Mukta, and reset letter-spacing to 0 for Hindi.
- **Do** keep controls fully round and cards at 28px.
- **Do** let in-card loops play once and settle, with the final state shown under reduced motion.
- **Do** pair every status colour with a word.

### Don't:
- **Don't** fall back to the hero, three-icon-cards, testimonial strip and pricing layout.
- **Don't** introduce a third card tint or re-tint the app's primitives.
- **Don't** use turmeric as a large fill; it is for warning chips.
- **Don't** put grey-green muted text on turmeric-soft cards; use turmeric ink.
- **Don't** use photographs, stock imagery or brand names on goods; the clay illustrations are the imagery.
- **Don't** give module cards drop shadows.
- **Don't** apply uppercase tracking to Devanagari.
