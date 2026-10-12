# Product Entry, Stock and Billing Workflow

**Status:** Proposed build specification
**Mode:** Phone-first Android, operator workflow
**Primary audience:** Small-shop owner or inventory worker
**Related research:** [`2026-10-12-loose-and-packaged-retail-research.md`](../research/2026-10-12-loose-and-packaged-retail-research.md)
**Earlier remediation plan:** [`2026-10-11-product-form-base-unit-and-selling-options-remediation.md`](../plans/2026-10-11-product-form-base-unit-and-selling-options-remediation.md)

## Decision

The product is not classified as either “loose” or “packaged.” It owns one stock pool and one immutable stock basis, then exposes one or more ways to sell from that pool.

Examples:

| Product | Stock basis | Measured sale | Fixed sale |
|---|---|---|---|
| Rice | gram | ₹60 per 1 kg; customer may buy 2.5 kg | 25 kg sack for ₹1,350 |
| Oil | millilitre | disabled by default pending applicable policy | sealed 15 litre container |
| Cigarettes | individual item | a single item only when policy permits | packet containing 12 items |
| Biscuits | individual item | none | one packet |

Kilograms and litres are friendly input/display units. Inventory remains stored in grams, millilitres or individual items.

## Approved Mockups

### Product setup and stock receipt

![Product setup, fixed-pack editor and stock receipt workflow](../assets/product-entry-and-stock-workflow-v1.png)

Build reference: [`product-entry-and-stock-workflow-v1.png`](../assets/product-entry-and-stock-workflow-v1.png)

### Billing selection and scanner fast path

![Loose quantity selection, package barcode fast path and bill-cart workflow](../assets/product-to-billing-workflow-v1.png)

Build reference: [`product-to-billing-workflow-v1.png`](../assets/product-to-billing-workflow-v1.png)

The images establish hierarchy and interaction intent. This document is authoritative when generated image text or behavior conflicts with the specification.

## Complete Workflow Diagram

```mermaid
flowchart TD
    A[Add product] --> B{Entry point}
    B -->|Inventory action| C[Enter identity]
    B -->|Unknown barcode| C1[Keep scanned barcode<br/>and enter identity]
    C1 --> D
    C --> D{How is stock counted?}

    D -->|By item| E1[Base unit: item]
    D -->|By weight| E2[Base unit: gram]
    D -->|By volume| E3[Base unit: millilitre]

    E1 --> F[Define usual way to sell]
    E2 --> F
    E3 --> F

    F -->|Flexible quantity| G[Measured option<br/>price for a clear basis]
    F -->|Exact quantity| H[Fixed option<br/>contained base quantity]
    G --> I[Optionally add fixed packs]
    H --> I
    I --> J[Review conversion summaries]
    J --> K[Save product]

    K --> L{Add stock now?}
    L -->|No| M[Product saved with zero stock]
    L -->|Yes| N[Choose receipt unit or Custom]
    N --> O[Enter receipt count/quantity<br/>and optional total purchase cost]
    O --> P[Convert once to base quantity]
    P --> Q[Append stock ledger entry]

    M --> R[Product available to billing]
    Q --> R

    R --> S{Product selected or barcode scanned}
    S -->|Fixed-option barcode| T[Add one fixed option directly]
    S -->|Generic product barcode| U{Sale decision required?}
    S -->|Manual product selection| U
    S -->|Unknown barcode| V[Pause scanner<br/>Find, Create or Scan again]

    U -->|One direct fixed item| T
    U -->|Measured or multiple options| W[Open quantity/option sheet]
    W --> X{Selected option kind}
    X -->|Measured| Y[Enter weight/volume<br/>show price and projected stock use]
    X -->|Fixed| Z[Enter whole-pack count]
    Y --> AA[Add bill line snapshot]
    Z --> AA
    T --> AA

    AA --> AB[Draft bill remains editable<br/>stock is not yet decremented]
    AB --> AC[Checkout]
    AC --> AD{Stock still sufficient?}
    AD -->|No| AE[Keep bill intact<br/>show shortage and correction]
    AD -->|Yes| AF[Atomic checkout:<br/>lock stock, append sale ledger,<br/>save settlement, complete bill]
```

## Domain Model

### Product

A product owns:

- identity: store, name, optional generic barcode, category and image;
- one `base_unit`: `item`, `gram` or `millilitre`;
- one default selling option;
- zero or more other selling options;
- one base-unit stock balance backed by an append-only ledger.

The base unit becomes immutable after the first ledger entry. The UI must load that fact before presenting the choice as editable, while the backend remains the final authority against concurrent changes.

### Selling option kinds

#### Measured option

Used when the customer may choose a quantity.

Required meaning:

- `kind = measured`;
- allowed only for weight or volume in the initial build;
- price basis in base quantity, such as `₹60 per 1,000 g`;
- bill quantity may vary, such as `2,500 g`;
- no fractional floating-point arithmetic.

#### Fixed option

Used when only whole packages or items are sold.

Required meaning:

- `kind = fixed`;
- contained base quantity, such as `25,000 g` or `12 items`;
- independent selling price;
- integer package count during billing;
- optional option-specific barcode;
- a single ordinary item is a fixed option containing one item.

### Stock receipt

Stock receipt is not a selling option and must not inherit the default sales quantity.

The user records:

- how stock arrived: a known package or Custom quantity;
- number of packages or measured quantity;
- optional total purchase cost;
- a conversion summary before confirmation.

The client submits the original pack count or an exact decimal string plus its display unit; it does not submit a precomputed stock delta for a receipt. The backend converts the input to base quantity once, rejects nonrepresentable fractions, and records both the original input and normalized result. Purchase cost belongs here rather than forcing the shopkeeper to calculate cost per regular sale in the product form. Until this flow ships, the product-level cost remains a provisional estimate with an explicitly persisted base-quantity basis.

### Bill line

A bill line snapshots both commercial meaning and stock meaning:

- product and selling-option IDs;
- product and option display names at the time of sale;
- entered quantity and display unit;
- exact base quantity that checkout will remove;
- price basis and final line total;
- version/idempotency information required by the existing billing contract.

Later changes to names, conversions or prices must not rewrite old bills.

## Product Entry Flow

### Screen 1: Identity and stock basis

Show:

1. Product name.
2. Barcode, prefilled when the flow came from an unknown scan.
3. Optional category and image.
4. “How is stock counted?” with:
   - **By item** — packets, bars, bottles or individual pieces;
   - **By weight** — rice, flour, pulses and other measured goods;
   - **By volume** — liquids measured in millilitres or litres.

After selection, show one concise consequence:

> Stock will be stored in grams. You can sell it loose or in fixed packs.

Do not ask about cost, opening stock or technical conversion fields on this screen.

### Screen 2: Usual way to sell

Ask “How do you sell it most often?”

For item-based stock:

- default to **One item**;
- ask for selling price per item;
- allow fixed packs such as `Packet of 12` under Other ways to sell.

For weight or volume:

- offer **Loose quantity** or **Fixed pack only**;
- Loose quantity asks for the price basis using presets plus Custom;
- Fixed pack asks for name, contained quantity and price;
- the selected choice becomes the default when the generic product is selected during billing.

Preset behavior is exclusive:

- tapping a preset fills the basis and keeps the numeric field read-only;
- tapping Custom reveals the editable amount and unit;
- editing a preset-derived value automatically selects Custom.

### Screen 3: Other ways to sell

Keep this section collapsed until required. The empty action is:

> Add another way to sell

The fixed-pack sheet asks for:

- pack name;
- contained amount and compatible unit;
- independent selling price;
- optional package barcode.

The bottom sheet always shows a plain-language consequence:

> 1 sack removes 25 kg from stock.

Saved options appear as compact rows. A referenced option is deactivated for future bills rather than deleted from history.

### Save and next action

The primary action is **Save product**. After success, offer:

- **Add stock now** — recommended when the product is new;
- **Done** — leaves the product with zero stock.

Do not mix a supplier receipt into the product-definition transaction unless the backend later supports an explicitly atomic create-and-receive command. If product creation succeeds but stock entry is abandoned, show the product as saved with zero stock rather than pretending the entire operation failed.

## Stock Entry Flow

1. Show product and current stock.
2. Ask **Received as**:
   - known package, such as `25 kg sack`;
   - Custom amount.
3. For a fixed package, use an integer stepper.
4. For Custom, use a decimal-capable field plus a compatible unit selector.
5. Ask **Total purchase cost (optional)** for this receipt, not cost per sales unit.
6. Show the exact result before saving:

> Adding 50 kg to stock · total paid ₹2,100 · estimated cost ₹42/kg.

7. Submit one idempotent stock receipt command containing either:
   - fixed-pack option ID plus integer pack count; or
   - exact decimal input string plus `piece`, `gram`, `kilogram`, `millilitre` or `litre`.
8. The backend validates the unit family, performs the exact conversion and writes the computed base-unit delta with the receipt snapshots atomically.

Corrections must use a separate stock-adjustment action with a reason. The product edit screen shows current stock as read-only.

## Billing Behavior

### Resolution matrix

| Trigger | Product configuration | Behavior |
|---|---|---|
| Fixed-option barcode | Any product | Add one package immediately; show confirmation and projected base-stock use |
| Generic product barcode | One fixed one-item option | Add one item immediately |
| Generic product barcode | Measured option | Open quantity sheet |
| Generic product barcode | Multiple options | Open option/quantity sheet with default preselected |
| Manual search/select | One fixed one-item option | Add one item immediately |
| Manual search/select | Measured or multiple options | Open option/quantity sheet |
| Unknown barcode | No match | Pause scanner and offer Find, Create, Assign or Scan again |
| Ambiguous barcode | More than one active match | Never guess; require explicit correction |

### Quantity sheet

The sheet pins:

- active bill number;
- product name;
- currently available base stock;
- each active selling option with its price;
- the selected option’s controls;
- calculated price and projected stock use;
- the final action, including amount and target bill.

Measured option:

- useful presets plus Custom;
- a single editable quantity source;
- calculation such as `2.5 kg × ₹60/kg = ₹150`;
- helper such as `Uses 2.5 kg · 47.5 kg currently available afterward`.

Fixed option:

- integer package stepper only;
- calculation such as `1 sack × ₹1,350`;
- helper such as `Uses 25 kg from stock`.

The Flutter client may preview the amount, but the backend is authoritative. Quantity arithmetic uses integer base quantities or exact decimals; the current `double`-based total preview must not remain the financial source of truth.

### Draft bill and checkout

Adding a bill line does not decrement stock because several bills may remain active. The line records the quantity checkout intends to remove.

At checkout, the backend must atomically:

1. claim the checkout idempotency key;
2. lock affected product stock rows in deterministic order;
3. confirm the bill is still a draft and versions are current;
4. recalculate/validate canonical bill-line quantities and totals;
5. reject any stock shortage without partially modifying the bill;
6. append sale ledger entries;
7. decrement cached balances;
8. create settlement and customer changes;
9. complete the bill and commit once.

On stock shortage, retain the draft and identify the affected line. Do not silently reduce quantity or discard neighboring bills.

### Cart presentation

Every non-trivial line shows both meanings:

```text
Basmati Rice · Loose                         ₹150
2.5 kg at ₹60/kg

Basmati Rice · 25 kg sack                 ₹1,350
1 sack · uses 25 kg from stock
```

Measured quantities can be edited through the quantity sheet. Fixed package quantities use integer steppers. Changing option type replaces the line through one deliberate action; it must not reinterpret the existing number silently.

## Accessibility and Device Behavior

- Minimum 48 × 48 logical-pixel touch targets.
- Support 360 × 640 screens with keyboard open.
- Support at least 200% text scaling; option cards stack and chips wrap.
- Keep bottom-sheet actions reachable above IME and navigation insets.
- Announce selected sale mode, calculated total, add success and validation errors.
- Never communicate selected, locked, invalid or unavailable state by color alone.
- Use Material typography and theme roles rather than mockup pixel values.
- System Back dismisses the keyboard before dismissing the sheet and never loses entered values unexpectedly.

## Failure and Recovery States

| State | Required response |
|---|---|
| Product save validation failure | Inline field error; retain all values |
| Network outcome unknown | Retain the same idempotency key and entered values; offer retry |
| Duplicate package barcode | Show the conflicting product/option; do not overwrite silently |
| Base-unit conflict | Reload only lock state; retain every other field |
| Stock changed before checkout | Keep bill draft; identify shortage and reopen correction path |
| Option became inactive | Refresh product; require another active option without losing intended quantity |
| Permission removed | Stop mutation, refresh session permissions and preserve safe local form state |

## Policy and MVP Boundaries

- The mathematical model does not authorize every possible sale.
- Loose edible-oil sale remains disabled by default pending applicable launch-state review.
- Single cigarette sale is not used in onboarding or automatically enabled; applicable store and jurisdiction policy is separate.
- The app does not claim a phone camera is a legal trade scale.
- Total pooled stock does not prove an unopened package exists.
- MVP excludes sealed/open package-instance tracking, lots, expiry, density conversion, electronic scales and variable-measure GS1 parsing.

## Backend and Contract Impact

The complete workflow requires a narrow backend follow-up. Do not simulate these fields only in Flutter:

1. Explicit selling-option `kind`: `measured` or `fixed`.
2. Store-scoped barcode assignment and shared-catalogue suggestions, defined in [`2026-10-12-barcode-resolution-contract.md`](2026-10-12-barcode-resolution-contract.md).
3. Active/deactivated lifecycle for historically referenced options.
4. Bill-line snapshots of option kind, product base unit, entered/base quantity, price basis and option label; base unit locks after ledger or bill-line history.
5. Receipt-oriented stock input with backend-owned conversion, original UOM/count and optional total purchase cost.
6. A persisted basis for the provisional product-level cost estimate.

Until those contracts exist, the UI may implement the simpler product-form clarification work, but package-barcode fast paths and reliable measured-versus-fixed behavior are not production-complete.

## Build Order

1. **Domain contract specification:** option kinds, barcode assignments, snapshots and receipt input.
2. **Backend migration and tests:** invariants, checkout compatibility, deactivation and exact arithmetic.
3. **Flutter domain/repository mapping:** stable option IDs and typed sale modes.
4. **Product setup screens:** identity, stock basis and ways to sell.
5. **Stock receipt screen:** package/Custom receipt and purchase-cost input.
6. **Billing resolver and quantity sheet:** barcode matrix, measured/fixed controls and exact preview.
7. **Cart and checkout recovery:** stock-facing summaries and shortage correction.
8. **Physical-device verification:** narrow screen, 200% text, keyboard, scanner and uncertain-network retry.

Do not implement all eight as one agent task. Each item requires its own small plan, verification gate and commit.

## Acceptance Criteria

- A shopkeeper can configure rice once and sell either 2.5 kg or one 25 kg sack from the same stock pool.
- Opening stock and purchase cost are not expressed in the usual sales quantity unless the shopkeeper deliberately chooses that receipt option.
- A generic loose-product scan opens quantity selection; a fixed-pack barcode adds exactly one pack.
- A bill line states both what the customer buys and what checkout will remove from stock.
- Multiple draft bills do not reserve or decrement stock before checkout.
- Checkout either completes every stock and settlement mutation or none of them.
- Base-unit changes are prevented after ledger activity.
- Old bills remain understandable after product or option edits.
- The workflow remains usable on a compact Android phone with large text and the keyboard open.
