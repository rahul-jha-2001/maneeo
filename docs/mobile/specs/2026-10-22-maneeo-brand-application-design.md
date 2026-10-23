# Maneeo Brand Application Design

## Canonical logo assets

The four vectors in `unknown/assets/brand/maneeo/exact/` are the only logo
masters. `maneeo-lockup-exact.svg` is the approved full lockup. Platform icons,
splash images, notification silhouettes, and store exports must be generated
from the matching exact mark vectors by
`tools/brand/generate_android_brand_assets.sh`; concept images, screenshots,
preview PNGs, and manually edited logo variants must not be used as sources.

**Status:** Approved on 2026-10-22
**Direction:** Cooperative Countermark with a subtle elephant reading
**Mode:** Operate (Android product UI); Persuade (future website)

## Job and audience

Maneeo is the daily operating workspace for small-shop owners and staff using affordable Android phones for billing, barcode scanning, inventory, customers, and staff access. The identity must feel friendly, dependable, quick to learn, and distinctly Maneeo without making high-frequency work decorative.

## Approved identity

- The master symbol is a continuous lowercase `m` built from two rounded arches, ending in a small turmeric-orange countermark.
- The mark may suggest an elephant through its arches and curled terminal, but must remain ambiguous. Do not add an eye, ears, tusks, deity cues, or mascot features.
- The same continuous-line idea represents connected store work: scan → recognise → bill → stock.
- The wordmark is lowercase `maneeo`, rounded but sturdy, with no playful bounce or bubble treatment.
- The visual world takes discipline from Indian cooperative utility print: warm stock, economical colour, clear counting marks, stable placement, and visible transaction state. It must not become distressed, rustic, nostalgic, or costume-like.

## Colour system

| Role | Value | Use |
|---|---:|---|
| Warm ivory canvas | `#F7F3E9` | App and website ground |
| White | `#FFFFFF` | Primary surfaces |
| Maneeo green | `#246B45` | Primary action, active navigation, brand mark |
| Pale green | `#DCEBDF` | Selected/action containers and gentle success surfaces |
| Turmeric countermark | `#D8892B` | Logo terminal, low-stock/warning emphasis, never a second primary |
| Charcoal | `#242722` | Primary text and dark utility surfaces |

Semantic error red remains separate. Green is not decorative: it communicates brand, actionable controls, money, successful completion, or healthy stock. The product is light-only; no dark theme is required.

## Product application

- Preserve familiar Material 3 navigation, controls, sheets, dialogs, and at least 48×48 touch targets.
- Billing continues to open directly into active work. Do not replace it with a dashboard.
- Brand expression belongs in the launcher icon, splash, welcome identity, home header, palette, focus/selection states, and one connected counting-line detail—not repeated logo decoration.
- Changing quantities and totals retain stable positions.
- Pending, committed, cancelled, warning, and error states remain visible and distinguishable without colour alone.
- Body text and controls use the platform UI family. The custom lettering is reserved for brand assets.

## Deliverables

- Precise master SVG symbol, horizontal wordmark, and monochrome mark.
- Android adaptive launcher foreground/background, legacy launcher sizes, notification-safe monochrome asset, and light splash asset.
- Flutter brand constants/widget plus Maneeo colour tokens and visible application name.
- Website-ready SVG/PNG/favicons stored with the brand source even though no web client currently exists in this repository.
- Updated design documentation and asset-generation provenance.

## Boundaries

- Keep Android `applicationId`, Firebase project identifiers, Dart package name, persistence identifiers, API contracts, and authentication behavior unchanged.
- Do not rename `com.rahul.unknown`, Firebase `some-shit-69380`, or the Dart package as part of visual branding; those require a separate migration.
- Do not introduce a dark theme, mascot, currency symbol, coin, cart, storefront, barcode, leaf, gem, or religious imagery into the mark.
- Existing transactional behavior, accessibility semantics, localization, scanner lifecycle, and offline behavior must remain unchanged.

## Reference

Approved production lockup: `unknown/assets/brand/maneeo/exact/maneeo-lockup-exact.svg`. It is the source of truth; concept boards and screenshots are not production inputs.
