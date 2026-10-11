# Product Form Base Unit and Selling Options Remediation

**Status:** Requires revision before implementation
**Scope:** Flutter product form and compatibility tests
**Backend migration:** Not required for this repair
**Implementation rule:** Complete and verify one task at a time. Do not combine this work with unrelated inventory, deletion, scanner, or billing changes.

> **Workflow update:** Research and cross-feature design exposed contract changes that this Flutter-only plan cannot safely represent, particularly measured versus fixed options, option-specific barcodes, receipt-oriented cost, and bill-line snapshots. Use [`2026-10-12-product-entry-stock-and-billing-workflow.md`](../specs/2026-10-12-product-entry-stock-and-billing-workflow.md) as the current product and UX authority. Do not execute this plan unchanged; replace it with smaller backend and Flutter plans derived from the workflow specification.

## Approved UX Mock

![Product form, loose-product pricing and selling-option flow](../assets/product-form-selling-options-flow-v1.png)

Implementation reference: [`docs/inventory/assets/product-form-selling-options-flow-v1.png`](../assets/product-form-selling-options-flow-v1.png)

The mock defines the intended hierarchy and interaction model. Exact text must follow this plan if image-generation text and the written copy differ. Existing application theme tokens should replace sampled mock colors rather than introducing a parallel visual system.

## Objective

Make product creation understandable to a small shopkeeper:

- every product has a clearly explained stock base unit;
- the regular way the product is sold is configured without exposing internal billing fields;
- additional pack sizes or alternate selling options are optional and absent by default;
- a base unit that already has inventory history cannot appear editable and then fail only after Save;
- the existing billing contract remains compatible.

## What Is Wrong Today

### 1. A selling-option card is created before the user asks for one

`ProductFormPage` initializes `_options` with `_OptionControllers.piece()`. The form therefore always displays a Selling options card containing internal fields.

This communicates that selling options are mandatory user configuration. They should instead represent optional alternate quantities or packages.

### 2. Internal data-model language is exposed to the shopkeeper

The form uses labels such as:

- `Base units per entered unit`
- `Base quantity covered by price`

These describe storage and pricing calculations, not the decision the shopkeeper is trying to make.

### 3. The base unit and selling unit are not explained

The form does not clearly distinguish:

- **Base unit:** the smallest unit used for stock and ledger history;
- **Regular selling unit:** the quantity normally entered during billing;
- **Additional selling option:** an optional package, quantity shortcut, or alternate price.

This makes it easy to choose `piece` for a loose product or attempt to change `gram` after stock movements exist.

### 4. The base-unit dropdown permits an operation the backend may reject

The backend correctly rejects a base-unit change after any inventory ledger entry exists. The Flutter form still presents the dropdown as editable and only explains the restriction after Save fails.

### 5. The first option is both UI state and an internal billing invariant

The backend requires at least one `SellingOption`, and every `BillLine` requires `selling_option_id`. Billing also uses a product with exactly one simple option as the fast path for adding a whole piece.

Therefore, changing the API to allow zero selling-option records would require a wider billing redesign. That is unnecessary for this UX repair.

### 6. Option identity is inferred from list position

`InventoryController` currently assigns existing selling-option IDs by index. Once optional entries can be added and removed independently, index-based identity can associate the wrong persisted ID with a different option.

### 7. Regular price exists in two representations

`default_selling_price_paise` and the primary selling option's `price_paise` represent the same regular price. The current controller attempts to synchronize them, but the relationship is implicit.

## Approved Product Model

### Stock base unit

The base unit is the smallest quantity stored in inventory:

- `piece` for countable products;
- `gram` for weight-based loose products;
- `millilitre` for volume-based loose products.

Helper copy:

> The smallest unit used to track stock. Choose gram for loose goods, millilitre for liquids, or piece for countable items. It cannot be changed after stock activity begins.

### Primary selling option

Every product continues to have exactly one primary selling option internally. It is created and maintained automatically by the app because billing requires its ID.

It must not appear as an “additional selling option” card.

Examples:

| Product | Base unit | Regular sale | Internal primary option |
|---|---|---|---|
| Biscuit packet | piece | ₹10 per piece | piece, factor 1, priced quantity 1 |
| Loose rice | gram | ₹60 per 1 kg | kg, factor 1000, priced quantity 1000 |
| Cooking oil | millilitre | ₹140 per 1 litre | litre, factor 1000, priced quantity 1000 |

The primary option's `price_paise` and the product's `default_selling_price_paise` must always be identical.

### Additional selling options

Additional selling options are optional. The list starts empty for a new product.

Examples:

- 5 kg bag for ₹290;
- 25 kg sack for ₹1,400;
- packet of 10 for ₹95;
- 5 litre can for ₹670.

They remain persisted as normal `SellingOption` records after the primary option.

## Impeccable UX Direction

### Design principles

1. **Ask shopkeeper questions, not database questions.** Use “How do you track this product?” instead of “Base unit,” and never expose conversion-field names.
2. **Reveal complexity only when needed.** A normal piece product should require only a name, price, stock count and Save. Weight, volume and package controls appear contextually.
3. **Keep one clear decision per visual group.** Use section headings and whitespace rather than nested cards around every field.
4. **Show the result of a conversion.** When the user selects 1 kg, show that stock remains stored in grams.
5. **Prevent invalid actions before submission.** Locked base units look intentionally read-only and explain why.
6. **Preserve momentum.** Numeric keyboards, sensible defaults, Next actions and a persistent Save action should make repeated inventory entry fast.

### Information architecture

The form should use one vertical column on phones. Do not place Cost price and Selling price side by side on narrow screens.

```text
┌──────────────────────────────────────┐
│ ←  Add product                      │
├──────────────────────────────────────┤
│ PRODUCT                             │
│ Product name                        │
│ Barcode (optional)                  │
│ Category (optional)                 │
│                                      │
│ HOW IS STOCK COUNTED?               │
│ [ Per piece ] [ By weight ]          │
│ [ By volume ]                        │
│ Contextual explanation               │
│                                      │
│ REGULAR SALE                         │
│ Usually sold in  [ 1 ] [ kg ▼ ]      │
│ Selling price     [ ₹ 60.00 ]         │
│ Cost price        [ ₹ 42.00 ] optional│
│ “Stock is stored in grams.”          │
│                                      │
│ STOCK                                │
│ Opening stock     [ 25 ] [ kg ]       │
│ Low-stock alert   [ 5  ] [ kg ]       │
│                                      │
│ PACK SIZES & OTHER OPTIONS           │
│ Optional explanation                 │
│ ＋ Add pack size or another option    │
│                                      │
│              [ Save product ]        │
└──────────────────────────────────────┘
```

### Product identity

- Keep **Product name** first and autofocus it only when the page was not opened from a barcode scan.
- When a barcode initiated the flow, show the scanned value and move focus to Product name.
- Keep Category and photo optional and visually secondary.
- Do not use placeholder text as the only explanation; labels remain visible after entry.

### Replace “Base unit” with a shopkeeper decision

Heading:

> How is stock counted?

Choices:

- **Per piece** — packets, bottles, bars and other countable items.
- **By weight** — rice, flour, pulses and other loose goods. Stored in grams.
- **By volume** — oil, milk and other liquids. Stored in millilitres.

Use a responsive segmented control or three compact choice tiles. At 200% text scaling, allow choices to wrap vertically rather than shrinking text.

Once a choice is made, show a short confirmation rather than a permanent paragraph:

> Stock will be stored in grams. You can sell it in grams, kilograms or packs.

The underlying values remain `piece`, `gram` and `millilitre`.

### Regular sale section

This section creates the hidden primary selling option.

For a piece product, show:

- **Selling price per piece**;
- **Cost price per piece (optional)**.

Derive factor `1` and priced quantity `1` without showing quantity controls.

For weight and volume, show:

- **Usually sold in**: amount plus unit;
- **Selling price for this amount**;
- **Cost price for this amount (optional)**.

Provide quick presets while retaining Custom:

- weight: 100 g, 250 g, 500 g, 1 kg, Custom;
- volume: 100 ml, 250 ml, 500 ml, 1 litre, Custom.

The selected amount applies to both regular selling price and cost price so neither price has an ambiguous unit. The current `cost_price_paise` field therefore means cost for the primary option's priced quantity during this MVP phase.

Show an inline interpretation below the controls:

> Customers enter quantity in kg · ₹60 per 1 kg · stock stored in grams

Do not show this summary until the required amount, unit and selling price are valid.

### Stock section

- Display Opening stock and Low-stock alert using the same friendly unit selected for regular sale where practical.
- Convert values to base units only when constructing the request.
- Always display the unit as a suffix so `25` cannot be mistaken for 25 grams when the user intended 25 kg.
- Label the threshold **Low-stock alert (optional)** rather than “threshold.”
- On edit, show current stock as read-only; adjustments continue through the existing stock-entry flow.

### Optional pack sizes and selling options

Title:

> Pack sizes and other selling options

Description:

> Optional. Add a packet, bag, sack, carton, or another quantity with its own price.

Empty state action:

> Add pack size or another selling option

Do not show an empty option card. Tapping Add opens a focused bottom sheet rather than expanding four technical fields inside the long product form.

The bottom sheet asks for:

- **Option name**, for example “25 kg sack” or “Packet of 10”;
- **Contains**, expressed as amount and friendly unit;
- **Selling price**.

Derived fields such as `base_units_per_input_unit` and `priced_base_quantity` are never displayed.

After Save, render a compact editable row:

```text
25 kg sack                         ₹1,400
Contains 25 kg                 Edit  Remove
```

- Use Edit and Remove text/icon actions with at least 48×48 logical-pixel targets.
- Do not rely on swipe gestures because they are undiscoverable.
- Removing a newly added unsaved option needs no confirmation.
- If a persisted option cannot be removed because a bill references it, retain the row and show the backend explanation next to it.

### Editing and locking the base unit

When opening an existing product, determine whether inventory ledger entries exist using the existing product-ledger repository path.

- While history is loading, show the existing value but disable mutation. Do not block the rest of the form.
- If no entries exist, keep the choices editable.
- If entries exist, present a read-only summary with a lock icon:

  > Counted by weight · stored in grams
  >
  > Locked because this product already has stock history.

- Provide an adjacent **Why?** action that opens a short explanation:

  > Previous stock and sales are recorded in this unit. Changing it would make those quantities incorrect. Create a new product if the original unit was wrong.

- Do not use disabled low-contrast text as the only indication. The value must remain readable.
- The backend validation remains the final authority if inventory history is created concurrently.

Do not weaken or remove the backend ledger guard.

### Saving, validation and recovery

- Use one prominent **Save product** action; disable it only during an active submission.
- Keep entered values after validation, network and version-conflict failures.
- Put field-specific errors directly under the responsible control.
- Reserve the existing top error container for request-level failures such as network, conflict or permission errors.
- On a base-unit race conflict, reload only the lock state and retain every other entered value.
- While saving, keep button width stable and replace its label with a compact progress indicator plus **Saving…** semantics.
- After success, return to inventory and announce **Product saved**. Do not add an extra success dialog.

### Visual system

- Use the existing Material theme; do not introduce a one-off color palette.
- Section spacing: 28–32 logical pixels. Related field spacing: 12–16 pixels.
- Use subtle dividers or whitespace between sections, not stacked elevation cards.
- Maintain a minimum 48-pixel interactive target and visible focus states.
- Keep currency prefix and unit suffix visually attached to their fields.
- Avoid explanatory paragraphs longer than two short lines in the main flow; move deeper education into the Why sheet.

### Accessibility and device behavior

- Support 360×640 screens with the keyboard open without horizontal or bottom overflow.
- Support at least 200% text scaling by wrapping choice controls and summary rows.
- Give every choice a semantic label that includes its consequence, such as “By weight, stock stored in grams.”
- Announce newly added or removed options and submission errors to assistive technology.
- Preserve logical keyboard order: identity → stock method → regular sale → stock → optional options → Save.
- Use decimal-capable numeric keyboards for money and quantities while rejecting unsupported precision with inline guidance.
- Never communicate locked, invalid or selected state through color alone.

### Required UI states

The implementation and widget tests must cover:

1. New piece product, minimal form.
2. New weight product with a preset quantity.
3. New volume product using Custom quantity.
4. No additional options.
5. One or more saved additional options.
6. Existing product while ledger presence loads.
7. Existing product with editable stock method.
8. Existing product with locked stock method.
9. Field validation error.
10. Backend conflict or network error with input preserved.
11. Saving state.
12. Narrow screen, open keyboard and enlarged text.

## Compatibility Constraints

1. Do not change the backend requirement that a product has at least one selling option.
2. Do not make `BillLine.selling_option_id` optional.
3. Do not add a database migration for this repair.
4. Preserve the primary option's persisted ID when editing.
5. Preserve each additional option's ID independently of its list index.
6. Continue sending at least the synthesized primary option to both remote and Drift repositories.
7. Keep the primary option first by `sort_order` so current billing fast-path behavior remains valid.
8. A piece product with only its simple primary option must still scan directly into a bill without showing a quantity sheet.
9. Weight- and volume-based products must still open quantity selection during billing.
10. Existing products and imported snapshots must remain readable without data migration.

## Small Implementation Tasks

### Task 1: Make option identity explicit

**Ownership:** Flutter inventory domain and application input models only.

- Add an optional persisted ID to the form-level selling-option input.
- Stop assigning IDs by list position.
- Preserve primary and additional option IDs across editing, removal and insertion.
- Add controller tests covering removal of the first additional option without changing the IDs of remaining options.

**Stop gate:** Run only the relevant inventory-controller tests. Commit separately.

### Task 2: Separate the primary option from additional options

**Ownership:** `ProductFormPage` state mapping and serialization only.

- Replace the default visible `_OptionControllers.piece()` card with dedicated primary-sale state.
- Initialize additional-option controllers as an empty list for new products.
- When editing, map the first persisted option to primary-sale state and the rest to additional-option state.
- Always synthesize the primary `SellingOptionInput` before saving.
- Keep `defaultSellingPrice` synchronized with the synthesized primary option.

**Stop gate:** Test create and edit payload generation. Commit separately.

### Task 3: Build the stock-method and regular-sale UX

**Ownership:** Product-form presentation only.

- Replace the technical base-unit dropdown with the approved stock-method choices.
- Add contextual explanation and a live interpretation summary.
- Add regular-price quantity presets for weight and volume.
- Make cost and selling prices explicitly apply to the selected primary quantity.
- Translate friendly primary quantities into existing conversion fields.
- Verify a narrow mobile viewport and enlarged text without overflow.

**Stop gate:** Run only product-form widget tests. Review visually on the physical phone. Commit separately.

### Task 4: Build optional pack-size management

**Ownership:** Additional-option presentation and mapping only.

- Add the optional section and approved empty-state copy.
- Render no additional-option card by default.
- Add and edit one option through the focused bottom sheet.
- Render saved options as compact summary rows.
- Support removal while preserving every other option ID.
- Translate friendly package quantities into existing conversion fields.

**Stop gate:** Test empty, add, edit, remove and backend-rejected removal states. Review the bottom sheet on the physical phone. Commit separately.

### Task 5: Prevent invalid base-unit edits

**Ownership:** Product-form presentation and existing ledger provider integration only.

- Load ledger presence for an existing product.
- Disable base-unit editing when history exists.
- Show the approved locked-state explanation.
- Preserve backend rejection handling for race conditions.

**Stop gate:** Test loading, editable, locked and backend-race states. Commit separately.

### Task 6: Run cross-feature compatibility checks

**Ownership:** Tests only unless a regression is found.

- Piece product with only primary option scans directly into the bill.
- Loose product still requests quantity.
- Multiple options still allow selection.
- Remote create/update payloads contain the primary option and stable IDs.
- Drift create/update/reload preserves the same model.
- Existing catalog and billing tests remain green.

**Stop gate:** Run targeted inventory and billing tests with `--concurrency=1 --no-pub`, then `flutter analyze`. Do not run the full suite until targeted tests pass.

## Required Tests

### Product form

- New piece product displays no additional selling-option card.
- New piece product saves a synthesized `1 piece` primary option.
- Selecting gram exposes friendly price-basis controls.
- `₹60 per 1 kg` produces factor `1000` and priced quantity `1000`.
- Cost price is clearly interpreted against the same 1 kg quantity.
- Selecting millilitre supports a 1-litre basis.
- Tapping Add reveals exactly one removable additional option.
- The option editor uses shopkeeper-facing fields and never exposes base-unit conversion names.
- Removing an additional option does not remove or replace the primary option.
- Existing option IDs remain stable after another option is removed.
- The live interpretation summary matches the generated payload.
- Large text, a narrow viewport and an open keyboard do not overflow.
- Stock-method choices and locked state have meaningful semantic labels.

### Base-unit locking

- A new product has an editable base unit.
- Existing product with no ledger entries remains editable.
- Existing product with ledger entries shows a disabled control and explanation.
- A concurrent backend rejection still surfaces a clear error and preserves form input.

### Billing compatibility

- Simple piece product continues through the direct-add path.
- Gram and millilitre products require quantity input.
- Additional package options appear in quantity selection.
- Bill-line requests always contain a valid `selling_option_id`.

## Acceptance Criteria

- The default product form contains no visible selling-option card.
- The shopkeeper can understand base unit and regular price without knowing storage terminology.
- Piece products keep a minimal path with no unnecessary quantity controls.
- Weight and volume products show exactly what quantity each price applies to.
- Additional options appear only after an explicit action.
- Additional options are summarized compactly after creation rather than remaining as expanded forms.
- Saving always produces one valid primary option for billing.
- Existing selling-option IDs do not change because list positions changed.
- The form prevents known-invalid base-unit changes before Save.
- No backend schema or bill-line contract change is introduced.
- Targeted inventory, repository and billing tests pass before the full suite is attempted.

## Explicit Non-Goals

- Removing selling options from the backend.
- Making bill-line selling-option references nullable.
- Redesigning the quantity sheet or billing workspace.
- Adding arbitrary unit conversion beyond piece, gram and millilitre base units.
- Changing inventory-ledger history.
- Modifying or reverting the unrelated uncommitted product-deletion work currently present in the Flutter repository.
