# Barcode Resolution Contract

**Status:** Proposed contract — boundary and data contracts only; no implementation, no scraping  
**Scope:** Backend data model, resolution API and ingestion boundary  
**Parent workflow:** [`2026-10-12-product-entry-stock-and-billing-workflow.md`](2026-10-12-product-entry-stock-and-billing-workflow.md)  
**Related research:** [`2026-10-12-loose-and-packaged-retail-research.md`](../research/2026-10-12-loose-and-packaged-retail-research.md)

## Decision

A scanned code can be answered by two different kinds of record. They are never
merged and never interchangeable.

| | `StoreBarcodeAssignment` | `SharedBarcodeCatalogEntry` |
|---|---|---|
| Purpose | Authoritative mapping used by inventory and billing | Product discovery and form prefilling only |
| Owner | One store | No store; shared by all stores |
| Written by | Store staff with `catalog.write` | Asynchronous ingestion only |
| Points to | A product, and optionally one fixed selling option | Nothing in any store |
| May be billed | Yes | Never |
| Carries price, stock, tax or selling options | Through the product it points to | Never |

Store-specific assignments always take precedence. A shared-catalogue result is
a suggestion that an operator must confirm before it becomes store data.

## Resolution Order

```mermaid
flowchart TD
    A[Scanned code] --> N[Normalize code]
    N --> B{Active StoreBarcodeAssignment<br/>for this store?}
    B -->|Yes| C[store_assignment<br/>product + optional fixed option]
    B -->|No| D{SharedBarcodeCatalogEntry<br/>for this code?}
    D -->|Yes| E[catalog_suggestion<br/>prefill only, not billable]
    D -->|No| F[unknown<br/>unknown-barcode flow]
    C --> G[Billing resolution matrix<br/>in the workflow spec]
    E --> H[Operator confirms: create product<br/>or assign to existing product]
    H --> I[New StoreBarcodeAssignment]
    F --> J[Find, Create, Assign or Scan again]
```

1. **Store assignment.** If the store has an active assignment for the code, the
   result is that product and, when present, that selling option. The shared
   catalogue is not consulted.
2. **Shared catalogue suggestion.** Otherwise, if the catalogue holds the code,
   the result is a suggestion with its provenance.
3. **Unknown.** Otherwise the existing unknown-barcode flow applies.

**Normalization:** trim surrounding whitespace; reject empty values and values
longer than 64 characters; compare case-sensitively. Leading zeros are
significant and the code is never reformatted or converted between symbologies.
The same normalization applies to both records.

## StoreBarcodeAssignment

Authoritative, store-scoped, and the only barcode record billing may read.

| Field | Type | Meaning |
|---|---|---|
| `id` | uuid | Primary key |
| `store_id` | uuid, FK `stores` | Owning store |
| `code` | string(64) | Normalized code |
| `product_id` | uuid, FK `products` | Target product |
| `selling_option_id` | uuid, FK `selling_options`, nullable | Set only for a fixed pack barcode |
| `is_active` | boolean | Only active rows resolve |
| `origin` | `manual` \| `catalog_import` | How the assignment was created |
| `catalog_entry_id` | uuid, nullable, `SET NULL` on delete | Suggestion it was imported from; provenance only |
| `created_by_user_id` | uuid, FK `users` | Actor |
| `created_at` | timestamptz | |
| `deactivated_at`, `deactivated_by_user_id` | nullable | Set when deactivated |

Invariants:

- At most one **active** row per `(store_id, code)`, enforced by a partial unique
  index. An ambiguous in-store resolution is therefore impossible.
- The MVP permits one active generic code per product and one active code per
  fixed option. Partial unique indexes enforce both target rules. Multiple
  aliases per target require a later explicit contract change.
- `product_id` belongs to `store_id`. When `selling_option_id` is set, the option
  belongs to that product and its kind is `fixed`.
- Ownership is enforced by composite foreign keys, not only service checks:
  `(product_id, store_id)` references the product and
  `(selling_option_id, product_id, store_id)` references the option.
- A row with no `selling_option_id` is the generic product barcode. A row with a
  `selling_option_id` is a pack barcode.
- Rows are deactivated, never deleted. Reassigning a code deactivates the old row
  and inserts the new one in one transaction.
- A duplicate active code returns `409 duplicate_barcode` naming the conflicting
  product and option; nothing is overwritten silently.
- `catalog_entry_id` is provenance only. Later changes to the catalogue entry
  never propagate to the store's product, price, stock or options.

**Compatibility:** `StoreBarcodeAssignment` is authoritative.
`products.barcode` remains a temporary transactional mirror so the current
product API can keep exposing `barcode`; every service write updates both in
one transaction and response construction reads the assignment. The migration
moves each existing value into one generic assignment row. The legacy
`GET /api/v1/products/by-barcode/{code}` resolves generic assignments only; a
pack code returns 404 there so an older client cannot mistake it for the
product's default sale option.

## SharedBarcodeCatalogEntry

Externally sourced, global, read-only to the API.

Every entry references a `SharedBarcodeCatalogSource` registry row containing
the source key, display name, licence name/URL, required attribution and
`permitted_use = pending | approved | blocked`. Only entries from approved
sources may resolve. This makes the licence rule below representable and
enforceable rather than a comment attached to ingestion code.

| Field | Type | Meaning |
|---|---|---|
| `id` | uuid | Primary key |
| `code` | string(64) | Normalized code |
| `suggested_name` | string(255) | Product name as published by the source |
| `brand` | string, nullable | |
| `suggested_category` | string, nullable | |
| `net_content_value`, `net_content_unit` | integer + `gram` \| `millilitre` \| `piece`, nullable | Declared pack content, when the source states it |
| `source` | string | Stable identifier of the external source |
| `source_record_ref` | string, nullable | The source's own record identifier or URL |
| `confidence` | `high` \| `medium` \| `low` | See below |
| `last_verified_at` | timestamptz, nullable | Last time the record was re-checked against its source |
| `first_ingested_at`, `updated_at` | timestamptz | |
| `status` | `active` \| `withdrawn` | Withdrawn rows never resolve |

Confidence is assigned by ingestion from provenance, not from store behavior:

- `high` — a brand-owner or registry feed;
- `medium` — a curated third-party dataset;
- `low` — any unverified or community source.

Rules:

- The entry has **no** price, cost, MRP, stock, tax or selling-option fields.
  These are store decisions and cannot be suggested.
- One row per `(code, source)`. When several sources hold a code, resolution
  returns one entry: highest confidence, then most recent `last_verified_at`.
- The catalogue has no `store_id` and no foreign key into store data. Store
  products and assignments are never copied into it in this step.
- Each source must have its licence and permitted use recorded, and be approved,
  before its active rows may resolve.

## Resolution API

`GET /api/v1/barcodes/resolve?code={code}` — permission `catalog.read`, requires
`X-Store-ID`.

```json
{ "resolution": "store_assignment",
  "product": { "...": "ProductResponse" },
  "selling_option_id": "uuid-or-null" }
```

```json
{ "resolution": "catalog_suggestion",
  "suggestion": {
    "catalog_entry_id": "uuid",
    "code": "8901719100012",
    "suggested_name": "Parle-G 100 g",
    "brand": "Parle",
    "suggested_category": "Biscuits",
    "net_content_value": 100,
    "net_content_unit": "gram",
    "source": "example-source",
    "confidence": "medium",
    "last_verified_at": "2026-09-30T00:00:00Z" } }
```

```json
{ "resolution": "unknown" }
```

Contract rules:

- The response is a discriminated union on `resolution`; exactly one branch is
  present.
- A `catalog_suggestion` contains no product ID and no selling-option ID.
  `POST /api/v1/bills/{bill_id}/lines` accepts only store-owned IDs, so a
  suggestion cannot be billed by construction.
- Resolution performs local database reads only and makes no outbound network
  call. An isolated catalogue-query failure is contained in a read savepoint
  and degrades to `unknown`. A database-wide connection failure may return 503;
  normal billing never reads the shared catalogue and therefore does not gain
  a catalogue dependency.
- A missing code is `200` with `resolution: "unknown"`, not `404`.

## Confirm and Import

A suggestion becomes store data only through an explicit operator action that
requires `catalog.write`:

1. **Create product** — the product form opens prefilled with `suggested_name`,
   `suggested_category`, the code and, when present, a stock-basis hint from
   `net_content_unit`. The operator reviews every field and enters price, stock
   and selling options. Saving creates the product and its assignment with
   `origin = catalog_import`.
2. **Assign to existing product** — the code is attached to a product or fixed
   option the store already has.

Prefilled values are editable defaults and must be visibly marked as suggested,
with source and confidence shown. Nothing is created until the operator saves.

Behavior by workspace:

| Scan context | `catalog_suggestion` behavior |
|---|---|
| Inventory | Offer the prefilled product form |
| Billing, operator has `catalog.write` | Pause scanner; unknown-barcode sheet with Create prefilled, plus Find, Assign and Scan again |
| Billing, operator lacks `catalog.write` | Pause scanner; show the suggested name for recognition and the existing ask-owner path; the item cannot be added |

## Ingestion Boundary

- Ingestion runs asynchronously, outside the API request path and outside every
  billing transaction. It is the only writer of `SharedBarcodeCatalogEntry`.
- Its input contract is one record per `(code, source)` carrying the catalogue
  fields above. It upserts on `(code, source)`, sets `last_verified_at` when the
  source confirms the record, and sets `status = withdrawn` when the source
  removes it.
- Ingestion never reads or writes store tables.
- This step defines the boundary only. No scraper, connector, scheduler or source
  is implemented or selected.

## Failure States

| State | Required response |
|---|---|
| Catalogue unavailable or slow | Resolve as `unknown`; continue the unknown-barcode flow |
| Suggestion withdrawn between scan and save | Product save still succeeds; `catalog_entry_id` is stored as null |
| Code assigned by another user before save | `409 duplicate_barcode` with the conflicting product and option; retain form input |
| Suggestion conflicts with what the operator sees on the pack | Operator edits or discards it; the store's saved data is authoritative |
| Pack barcode points to a deactivated option | Ignore that stale assignment and continue catalogue/unknown resolution for the same scanned code; never substitute a different generic barcode belonging to the product |

## Non-Goals

- Scraping, source selection, or any ingestion implementation.
- Contributing store data back to the shared catalogue.
- Suggesting prices, tax rates, stock or selling options.
- Weight- or price-encoded barcode parsing.
- Automatic product creation from a suggestion.

## Acceptance Criteria

- A code with an active store assignment resolves to it even when the shared
  catalogue holds a different record for the same code.
- No API path lets a shared-catalogue entry appear on a bill.
- A catalogue suggestion never changes store data until an operator saves.
- Every suggestion shown to an operator carries source, confidence and
  last-verification metadata.
- Resolution and billing behave identically with the catalogue empty,
  populated, or unavailable, apart from prefilling.
- Two operators cannot both hold an active assignment for one code in a store.
