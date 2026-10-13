# Product and Selling-Option Lifecycle Design

**Status:** Approved and implemented  
**Date:** 2026-10-13  
**Supersedes only:** lifecycle and barcode-release details that conflict with this document in the 2026-10-12 loose-and-packaged selling plans  
**Preserves:** one stock pool per product, exact quantity arithmetic, bill-line snapshots, store isolation, optimistic concurrency and idempotent mutations

## Purpose

Let a shopkeeper temporarily stop carrying a product or one of its ways to sell without deleting history, splitting stock across artificial sub-products, or losing the printed barcode identity. When the product returns, the shopkeeper can restore it safely.

## Core Model

A `Product` is the merchandise identity and owns one stock pool. A `SellingOption` is one way to sell quantity from that stock pool. A selling option is not a sub-product.

Examples:

| Product and stock base | Selling option | Stock consumed |
|---|---|---:|
| Lotte Choco Pie, piece | Single pie | 1 piece |
| Lotte Choco Pie, piece | Box of 12 | 12 pieces |
| Cigarettes, piece | Single stick | 1 piece |
| Cigarettes, piece | Pack of 10 | 10 pieces |
| Rice, gram | Loose at a price per kg | Entered grams |
| Rice, gram | 25 kg sack | 25,000 grams |

The system must not create product rows for “single pie” and “box of 12.” That would create competing stock balances and conversion work. Both are stable selling-option rows under one product.

## Product Lifecycle

The normal shopkeeper-facing delete action is a reversible deactivation.

- An active product is available in Inventory, stock receipt, search and Billing.
- An inactive product retains stock, ledger entries, bill relationships, selling options and barcode ownership.
- Inactive products are absent from normal Inventory and Billing results.
- Inactive products cannot receive stock or be added to a new bill.
- Signed stock corrections remain available for inactive products so recorded stock can be reconciled without restoring the product. Every correction, positive or negative, requires a reason.
- Historical bills and ledger entries remain unchanged.
- Deactivation and restoration increment `Product.version`.
- Both mutations require `If-Match` and `Idempotency-Key` and are store-scoped.
- Physical deletion is not exposed by the API or Flutter repository. Products are deactivated and restored instead.

An **Inactive products** Inventory view must exist so a product without a barcode can also be restored.

## Product Restoration Workflow

### Inventory barcode scan

1. Inventory scans a barcode whose owner product is inactive.
2. The app shows the product identity and: **“This product is inactive. Restore it?”**
3. **Cancel** performs no mutation.
4. **Restore product** sends the current product version and a stable idempotency key.
5. On success, the same product becomes active with the same stock, selling options and barcode ownership.
6. The app refreshes Inventory and opens or highlights the restored product.
7. A stale version reloads the latest product and asks the user to review it; it must not restore blindly.

### Billing barcode scan

Billing never restores a product. It shows **“This product is not currently active. Restore it from Inventory before selling.”** and adds no line.

## Selling-Option Lifecycle

The product form shows all selling options in one **Ways to sell** list. Each row shows its label, price, contained or pricing quantity, optional barcode and an active switch.

```text
WAYS TO SELL

Single pie       Rs 15                 ON
Box of 12        Rs 160 · 890...       ON
Box of 24        Rs 300                OFF

+ Add selling option
```

- The owner may add an option, edit its commercial fields, or change its active state.
- Saving several edits and toggles is one atomic product update.
- Existing option IDs remain stable.
- Active-to-inactive does not delete the row or its barcode ownership.
- Inactive-to-active restores the same row; it does not create a replacement row.
- An active product must have at least one active selling option.
- Inactive options are excluded from Billing and stock-receipt choices.
- Old bill lines retain their saved snapshots and never read changed live labels or prices.
- Product and affected option versions increment on a successful save.
- Ordinary clients must express lifecycle intent explicitly; omission must not accidentally reactivate an option.

The UI uses **Active** and **Inactive** or **Not currently sold**. It does not expose the internal term “retired.”

## Barcode Ownership

A barcode identifies either the product generally or one exact fixed selling option.

```text
Product barcode              -> product_id, selling_option_id = null
Exact package barcode        -> product_id, selling_option_id = option ID
```

- Product and fixed-package barcodes remain optional.
- Measured/loose options do not receive option-specific barcodes.
- Deactivating a product or option must not release or reassign its barcode.
- Reactivating a product or option reuses the existing ownership.
- A code already owned by another product or option is rejected even when that owner is inactive.
- A wrongly entered saved barcode is corrected only through the deliberate **Change barcode** action. The mutation requires confirmation, optimistic versioning and idempotency; it keeps the replaced assignment as audit history. Lifecycle switches never alter barcode ownership.
- Shop-generated barcode namespaces, label printing and printer integration are outside this feature.

The current implementation deactivates an option barcode when its option is removed. That behavior must change: ownership remains resolvable even when sale availability is inactive.

## Barcode Resolution Contract

Resolution must distinguish availability instead of treating inactive ownership as unknown.

| Resolution | Meaning | Inventory behavior | Billing behavior |
|---|---|---|---|
| Active generic product | Code identifies product | Open product | Apply active-option decision |
| Active exact option | Code identifies fixed option | Open product with option identified | Add one fixed selling unit directly |
| Inactive product | Ownership exists; product inactive | Offer restore | Refuse; direct user to Inventory |
| Inactive exact option | Product active; option inactive | Open product and show inactive option | Refuse; add nothing |
| Catalogue suggestion | No store ownership; approved catalogue match | Prefill product creation | Show suggestion/recovery; add nothing |
| Unknown | No ownership or approved suggestion | Manual creation flow | Unknown-code recovery; add nothing |

A stale or inactive exact-option barcode must never silently fall back to a different selling option.

## Billing Decision Workflow

After a generic active-product barcode or manual product selection, use only active selling options:

```text
0 active options
    -> reject as invalid product configuration

1 active fixed option
    -> add one selling unit directly

1 active measured option
    -> open quantity entry for the amount sold

2 or more active options
    -> open the bottom selling-option card
```

The bottom card lists all active options. Selecting a measured option opens measured quantity entry. Selecting a fixed option starts at one pack and permits an integer pack count. An exact active pack barcode bypasses the card and adds one pack directly.

The selected option and exact base quantity are sent through the existing bill-line mutation. Checkout and stock deduction continue using the shared product stock pool.

## Data and API Direction

### Product

Add lifecycle state and audit metadata equivalent to:

```text
is_active boolean not null default true
deactivated_at timestamp nullable
deactivated_by_user_id UUID nullable
```

Product responses expose lifecycle state. Normal list/search defaults to active products; an explicit Inventory-management query includes inactive products.

Use dedicated deactivate and restore mutations rather than overloading physical deletion. Both participate in current versioning, idempotency and permission rules.

### Selling options

Keep the existing create input unchanged: a newly created selling option is active.

For product updates, extend each selling-option input with optional `is_active` intent:

- The new Flutter client sends every existing option, active and inactive, and always sends `is_active` explicitly.
- An existing active option submitted by an older client without `is_active` remains active.
- An existing inactive option cannot be reactivated unless the request explicitly sends `is_active: true`.
- An inactive option sent with `is_active: false` may have its label, price or quantity definition edited while remaining inactive.
- An existing inactive option omitted by an older client remains inactive.
- An existing active option omitted from an update follows the current removal behavior and becomes inactive when it has history; it is never silently reactivated later.

The server computes and validates the complete resulting option set, including the rule that an active product has at least one active option, then commits the product and option changes once. This preserves old-client safety while giving the new client an explicit full-list lifecycle editor.

### Barcode resolution

Extend the discriminated resolution union with typed inactive-product and inactive-option results. Store ownership is checked before the shared catalogue, regardless of sale availability.

## Concurrency and Failure Handling

- All mutations remain tenant-scoped and permission-guarded.
- Stale `If-Match` returns `version_conflict`; Flutter reloads the product without discarding unsaved form intent.
- An uncertain network retry reuses the same idempotency key.
- A changed payload receives a new key.
- A failed multi-option save changes neither product nor option lifecycle.
- Concurrent attempts to claim one barcode for different owners produce exactly one winner.
- Deactivation or restoration must not rewrite stock or bill history.

## Permissions

- Existing product-management permission governs product deactivate/restore and selling-option lifecycle changes.
- Inventory scanning requires existing catalogue read access.
- Billing follows existing billing permissions and cannot restore lifecycle state.

## Accessibility and Copy

- Switch rows and actions have at least 48 × 48 logical-pixel targets.
- The product form, restore confirmation and billing option card work at 360 × 640, 200% text scale and with the keyboard open where applicable.
- State is communicated with text, not color alone.
- User copy says **Inactive**, **Not currently sold**, **Restore product**, and **Ways to sell**.

## Out of Scope

- Sub-product rows or multiple stock pools for packaging levels.
- Shop-generated barcodes, label templates and printers.
- External catalogue ingestion or scraping.
- Returns, batches, expiry, serial numbers and carton hierarchies.
- Automatic restoration from Billing.
- Silent restoration from an Inventory scan.

## Acceptance Scenarios

1. Deactivate a stocked and previously billed product; its history and stock remain, while normal Inventory and Billing hide it.
2. Scan that product in Inventory, cancel restoration, and observe no state change.
3. Scan it again, confirm restoration, and observe the same stock and active options.
4. Scan the inactive product in Billing and observe no restoration and no bill line.
5. Turn a box option off; its barcode continues to resolve as owned but unavailable for sale.
6. Turn the same option on; the same option ID and barcode work again.
7. Keep single-piece and box-of-12 options active under one Choco Pie stock pool; selling a box deducts twelve pieces.
8. Keep single-stick and pack options under one cigarette stock pool; the single-stick option needs no barcode.
9. Keep loose and 25 kg sack options under one rice stock pool; loose entry deducts entered grams and a sack deducts 25,000 grams.
10. Scan a generic product barcode with multiple active options and choose from the bottom card.
11. Scan an exact package barcode and add one package without the choice card.
12. Attempt to disable every option on an active product and receive a clear validation error without partial changes.
13. Save against a stale product version and receive conflict recovery without overwriting the other user.

