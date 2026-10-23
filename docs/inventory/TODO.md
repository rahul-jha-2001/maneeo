# Inventory TODO

## Replace the locked stock-basis control on product edit

**Status:** Pending

### Problem

The product edit form currently shows **How is stock counted?** as a disabled
control. Although the underlying stock basis must remain stable after inventory
history exists, presenting the original selector as locked makes the form feel
arbitrarily restricted and exposes an internal accounting constraint as a UI
limitation.

### Required workflow

- During product creation, ask the user whether stock is tracked by item,
  weight, or volume.
- During product editing, do not show a disabled selector or padlock.
- Replace it with a compact summary, for example:
  - `Stock tracked in: pieces`
  - `10 pieces currently available`
- Keep selling options independently editable and active/inactive.
- Explain their stock effect where useful, for example:
  - `1 piece removes 1 piece from stock`
  - `5 pack removes 5 pieces from stock`
  - `25 kg sack removes 25 kg from stock`

### Accounting invariant

The backend stock basis remains authoritative. It must not be changed casually
after ledger or billing history exists because stock totals, selling-option
conversions, ledger entries, and historical bills depend on that basis.

This TODO changes how that invariant is presented; it does not remove the
invariant or weaken ledger correctness.

### Future correction flow

A deliberate **Correct stock basis** migration may be designed later for genuine
setup mistakes. It must explicitly reconcile current stock, selling options,
and historical data. It is out of scope for this TODO.

## Allow deliberate stock-counting changes

**Status:** Deferred — requires an inventory-accounting design before implementation

The shopkeeper must eventually have a safe way to correct how an existing
product's stock is counted, including changes such as:

- pieces to weight;
- pieces to volume;
- weight to volume, where the user supplies an explicit conversion;
- correcting an incorrectly selected base unit without losing historical data.

This must be a dedicated migration workflow rather than an unlocked dropdown.
The workflow must:

1. show the current stock basis, current balance and affected selling options;
2. require the user to enter or confirm the conversion into the new basis;
3. preview the resulting stock balance before confirmation;
4. create an auditable stock-basis migration or opening-balance adjustment;
5. preserve old ledger entries and completed bill-line snapshots in their
   original units;
6. update live selling options to the new basis or require the user to repair
   incompatible options;
7. block or explicitly resolve open draft bills that still use the old basis;
8. use version checks and idempotency so retrying cannot convert stock twice;
9. explain that the change affects future inventory and sales while historical
   bills remain unchanged.

Before implementation, define versioned inventory-basis records and the exact
rounding policy for conversions that do not produce whole base units. Add
backend migration, concurrency and rollback tests plus Flutter preview,
confirmation and recovery tests.

### Acceptance criteria

- New products still require a stock-basis selection.
- Existing products show a readable stock-basis summary instead of disabled
  selection controls.
- No padlock or generic locked-state treatment is shown for the stock basis.
- Selling-option editing and activation remain available.
- Existing backend base-unit and ledger safety rules remain enforced.
- Widget tests cover both new-product selection and existing-product summary
  states.

## Evolve the product model without importing full ERP complexity

**Status:** Planned — execute incrementally from concrete retail requirements

The current model is intentionally built around one store-owned `Product`
acting as the stock-owning SKU, with `SellingOption` records describing fixed
packs or measured sale rules. Preserve the core invariant that every selling
option consumes one shared base-unit stock pool.

Do not introduce a complete ERP product hierarchy as one migration. Apply the
following changes independently, with compatibility migrations and explicit
acceptance tests.

### Near-term cleanup

- Make `store_barcode_assignments` the sole server authority for product and
  fixed-pack identifiers. Remove the compatibility mirrors on `products` and
  device-side product/selling-option rows only after all readers use the
  assignment-derived projection.
- Evolve barcode assignments into typed identifiers that can represent GTIN,
  internal SKU, supplier code and retailer code without changing product
  identity.
- Support multiple active aliases for a product or fixed pack while preserving
  store-scoped uniqueness of each normalized code. Define collision and
  precedence rules before relaxing the current one-code-per-target constraints.
- Keep exact identifier resolution deterministic and ahead of text or visual
  matching. Image embeddings may rank candidates but must never silently choose
  a pack, create an identifier or mutate catalog truth.
- Introduce product tax classification inputs needed for Indian retail,
  including HSN/SAC, goods-versus-service classification, GST/cess references
  and effective dates.
- Snapshot resolved tax components and rule versions onto committed bill lines
  so historical invoices never depend on current catalog configuration.

### Add when pricing requirements expand

- Separate package/sale-rule identity from price. Today `SellingOption` combines
  fixed/measured behavior, base-unit conversion and current price; retain that
  shape until scheduled prices, promotions, channel prices or price history are
  required.
- When the split is justified, introduce effective-dated price records scoped
  to the store and selling option or pack. Continue resolving one compact,
  sale-ready price into the device catalog projection.
- Treat printed MRP as package-scoped, effective-dated data distinct from the
  store's sale price, and snapshot both where legally or operationally needed.

### Add only when the associated business capability exists

- Introduce a shared product family and explicit variant/SKU layer only when
  related variants require common identity, media, attributes or reporting.
  Until then, treat the current `Product` as the operational SKU.
- Introduce `StoreListing` only when a canonical SKU must be shared across
  multiple stores or channels. The current `Product.store_id` remains adequate
  while each store owns an independent catalog.
- Move the current product stock balance into a separate location-scoped
  inventory-state projection only when multiple stock locations are supported.
  Keep `InventoryLedgerEntry` as the auditable movement history.
- Add optional lot/batch/expiry and serial tracking only for categories that
  require physical-instance traceability. Do not add these joins to the normal
  grocery scan path.
- Split server-side embeddings from `ProductImage` when multiple model or
  preprocessing versions must coexist. Keep embeddings as derived cache data,
  never catalog identity.

### Device and migration requirements

- Keep the server model authoritative and publish a compact, store-specific
  device projection containing the SKU, active sale options or packs, effective
  price, tax inputs, availability, thumbnail reference, revision and tombstone.
- Maintain a separate indexed identifier projection so scanning remains a
  single deterministic local lookup followed by a compact catalog read.
- Preserve existing product IDs through compatibility mappings; do not rewrite
  historical bill or inventory references during product-family/variant work.
- Use additive migrations, shadow reads and parity metrics before switching
  scanners or billing to new identifier, pricing or catalog projections.
- Keep completed bill-line snapshots immutable throughout every migration.

### Required design decisions before implementation

- Whether retailer-created codes are unique per store or across a tenant.
- Whether multiple stores will share one canonical catalog in the near term.
- Barcode normalization, namespace and collision-precedence rules.
- Price and tax resolution precedence, validity windows and offline behavior.
- Which product categories require MRP, batch, expiry or serial enforcement.
- Whether weighted-price or other GS1 variable-measure barcodes are required.
- Whether offline billing may permit negative stock and how it reconciles.
