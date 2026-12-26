# Product, Barcode, Selling Options and Billing Boundaries

**Status:** Architecture clarification and refactoring direction

**Date:** 2026-10-14

**Scope:** Store product identity, barcode lookup, ways to sell, bill lines and
stock deduction

## Why this document exists

The current workflow can make Product, Barcode and Billing feel like one large
feature. They are related, but they do not have the same responsibility.

The most important distinction is:

> A barcode finds something. A selling option defines how it may be sold. A
> bill line records what was sold. Checkout removes the recorded base quantity
> from stock.

Billing should not require a barcode. A cashier may reach the same sale through
a scan, product search, favourites, a recent-items list or a future voice/CV
interface. All entry paths should produce the same sale selection and use the
same bill-line command.

This document describes the current implementation, identifies necessary and
accidental coupling, and defines a cleaner target model. It does not authorize
an implementation by itself.

## Executive model

| Concept | Owns | Does not own |
|---|---|---|
| Product | Merchandise identity and one stock pool | Scan behavior, bill state, payment |
| Selling option | A permitted way to turn that stock into a sale | Separate stock, product identity, barcode search |
| Barcode assignment | A store-scoped code pointing to a product and optionally an exact fixed option | Price, quantity entry, stock deduction |
| Shared barcode catalogue | External suggestions and provenance | Store price, store stock, automatic product creation |
| Sale selection | The chosen product, option and exact base quantity for this sale | Historical billing or settlement |
| Bill line | Immutable commercial and stock snapshot for one draft/completed bill | Live barcode resolution |
| Checkout | Atomic validation, settlement and stock deduction | Barcode lookup or option selection UX |

## The core domain model

### Product is the stock-owning aggregate

A Product represents one merchandise identity inside one store. It owns exactly
one stock pool expressed in the smallest supported base unit:

- `piece` for discrete items;
- `gram` for weight;
- `millilitre` for volume.

It is deliberately not duplicated for package levels. A box of 12 Choco Pies
and a single Choco Pie draw from the same piece stock. A 25 kg sack and loose
rice draw from the same gram stock.

### Selling option is a sale rule, not a sub-product

Every way to sell is a stable SellingOption under the Product.

| Kind | Meaning | Quantity rule | Barcode |
|---|---|---|---|
| `fixed` | A whole item or package | Multiples of its contained base quantity | Optional exact-package barcode |
| `measured` | Customer chooses weight or volume | Any representable positive base quantity | No option-specific barcode |

The option owns its label, sale price, price basis, contained quantity and
active state. It never owns stock.

### Barcode assignment is a locator

A store barcode assignment has two valid target shapes:

| Assignment | `product_id` | `selling_option_id` | Meaning when scanned |
|---|---:|---:|---|
| Generic product code | Required | `null` | Locate product; normal sale decision still applies |
| Exact package code | Required | Fixed option ID | Locate product and preselect that exact package |

The optional option ID is a hint with strong identity: it says the printed code
belongs to that exact fixed package. It does not make the barcode responsible
for pricing or adding a bill line.

## Current authoritative data relationships

```mermaid
erDiagram
    STORE ||--o{ PRODUCT : owns
    PRODUCT ||--|{ SELLING_OPTION : offers
    PRODUCT ||--o{ STORE_BARCODE_ASSIGNMENT : identified_by
    SELLING_OPTION o|--o{ STORE_BARCODE_ASSIGNMENT : exact_package_target

    SHARED_BARCODE_CATALOG_SOURCE ||--o{ SHARED_BARCODE_CATALOG_ENTRY : publishes
    SHARED_BARCODE_CATALOG_ENTRY o|--o{ STORE_BARCODE_ASSIGNMENT : provenance_only

    STORE ||--o{ BILL : issues
    BILL ||--o{ BILL_LINE : contains
    PRODUCT ||--o{ BILL_LINE : stock_owner_snapshot
    SELLING_OPTION ||--o{ BILL_LINE : sale_rule_snapshot

    PRODUCT ||--o{ INVENTORY_LEDGER_ENTRY : stock_history
    BILL o|--o{ INVENTORY_LEDGER_ENTRY : sale_source

    PRODUCT {
        uuid id PK
        uuid store_id FK
        string name
        string base_unit
        int stock_base_quantity
        boolean is_active
        int version
        string barcode "temporary compatibility mirror"
    }

    SELLING_OPTION {
        uuid id PK
        uuid product_id FK
        string kind "fixed or measured"
        string label
        int base_units_per_input_unit
        int price_paise
        int priced_base_quantity
        boolean is_active
        int version
    }

    STORE_BARCODE_ASSIGNMENT {
        uuid id PK
        uuid store_id FK
        string code
        uuid product_id FK
        uuid selling_option_id FK "nullable"
        boolean is_active
        string origin
        uuid catalog_entry_id FK "nullable provenance"
    }

    BILL_LINE {
        uuid id PK
        uuid bill_id FK
        uuid product_id FK
        uuid selling_option_id FK
        string product_name
        string selling_option_label
        string selling_option_kind
        string product_base_unit
        int base_quantity
        int unit_price_paise
        int priced_base_quantity
        int line_total_paise
    }
```

### Relationships that are intentional

| Relationship | Why it should remain |
|---|---|
| SellingOption → Product | The option consumes the product's stock pool |
| BarcodeAssignment → Product | Every store-owned code must resolve to one merchandise identity |
| BarcodeAssignment → optional SellingOption | A real package may have its own manufacturer barcode |
| BillLine → Product | Checkout aggregates base quantity by stock owner |
| BillLine → SellingOption | Draft editing and validation need a stable sale-rule identity |
| BillLine snapshots | Completed bills must not change when live names, prices or options change |

These foreign keys are domain integrity, not harmful coupling.

## Current runtime flow

```mermaid
flowchart LR
    A[Camera or manual barcode] --> B[ProductRepository.resolveBarcode]
    B --> C[Barcode API]
    C --> D{Store assignment?}
    D -->|Yes| E[Load full Product + SellingOptions]
    D -->|No| F{Approved shared catalogue match?}
    F -->|Yes| G[Catalogue suggestion]
    F -->|No| H[Unknown]

    E --> I[Flutter decideSale Product]
    I -->|Exact fixed option| J[Direct add one package]
    I -->|One fixed option| J
    I -->|Measured or multiple| K[Option and quantity sheet]
    J --> L[AddBillLine productId optionId baseQuantity]
    K --> L

    L --> M[Backend validates Product + SellingOption]
    M --> N[Create or merge BillLine snapshot]
    N --> O[Checkout]
    O --> P[Aggregate BillLine.baseQuantity by Product]
    P --> Q[Lock product stock]
    Q --> R[Deduct stock and append ledger]
```

### What is already decoupled correctly

- `POST /bills/{id}/lines` accepts IDs and exact base quantity, not a barcode.
- Bill lines snapshot product name, option meaning, price basis and stock use.
- Checkout does not resolve or inspect barcodes.
- Checkout groups lines by `product_id` and deducts summed `base_quantity`.
- Manual product selection and barcode scanning converge before bill mutation.
- The shared catalogue cannot be billed directly; it only suggests product
  data for operator review.

### Where coupling is currently too strong

| Current behavior | Problem | Desired boundary |
|---|---|---|
| Barcode resolution imports catalogue response construction and returns a full Product | Identifier lookup owns a catalogue presentation concern | Identifier lookup returns a target; a catalogue query builds a sellable read model |
| Flutter Billing calls `ProductRepository.resolveBarcode` | Billing depends on an Inventory-named repository and domain response types | A shared scan-resolution gateway belongs above Inventory and Billing |
| `decideSale(Product)` receives the complete Product | The decision only needs availability and active option summaries | Accept a small `SellableProduct`/`SaleCandidate` read model |
| Scan resolution immediately drives Billing UI branches | Lookup, availability, selection and mutation are one orchestration block | Use explicit stages: resolve → load candidate → choose → add |
| `products.barcode` mirrors the assignment table | Two representations can drift and confuse ownership | Treat assignment table as sole authority; remove mirror after compatibility migration |
| Generic and exact-package scan meanings live inside one large response branch | Adding another identifier type grows billing switch statements | Return a typed target kind with optional preselected option |

## Target responsibility boundaries

```mermaid
flowchart TB
    subgraph Entry_Points[Entry points]
        SCAN[Barcode scanner]
        SEARCH[Product search]
        RECENT[Recent or favourite items]
        FUTURE[Future image or voice lookup]
    end

    subgraph Identifier[Identifier service]
        NORMALIZE[Normalize code]
        LOOKUP[Find store assignment]
        SUGGEST[Find approved catalogue suggestion]
    end

    subgraph Catalog[Store sales catalogue]
        PRODUCT[Product identity and availability]
        OPTIONS[Active selling options]
        CANDIDATE[Build SaleCandidate read model]
    end

    subgraph Sale_Selection[Sale selection]
        DECIDE[Direct add or ask]
        QUANTITY[Choose option and exact quantity]
        INTENT[SaleIntent]
    end

    subgraph Billing[Billing]
        DRAFT[Add or update BillLine snapshot]
        CHECKOUT[Atomic checkout]
    end

    subgraph Inventory[Inventory]
        STOCK[One Product stock pool]
        LEDGER[Inventory ledger]
    end

    SCAN --> NORMALIZE --> LOOKUP
    LOOKUP -->|store target| CANDIDATE
    LOOKUP -->|no store target| SUGGEST
    SEARCH --> CANDIDATE
    RECENT --> CANDIDATE
    FUTURE --> CANDIDATE
    PRODUCT --> CANDIDATE
    OPTIONS --> CANDIDATE
    CANDIDATE --> DECIDE --> QUANTITY --> INTENT
    INTENT --> DRAFT --> CHECKOUT
    CHECKOUT --> STOCK --> LEDGER
```

### Proposed boundary contracts

#### 1. Identifier result

Identifier lookup should describe what the code points to, without deciding
what Billing should do:

```text
StoreTarget
  code
  product_id
  target_kind = generic_product | exact_fixed_option
  selling_option_id?
  availability = active | product_inactive | option_inactive
```

Catalogue suggestion and unknown remain separate result variants. The result
may include compact display information for latency, but Product is not the
identifier service's domain object.

#### 2. Sale candidate

All sale entry points should load the same read model:

```text
SaleCandidate
  product_id
  product_name
  product_base_unit
  product_is_active
  active_options[]
    option_id
    label
    kind
    base_units_per_input_unit
    price_paise
    priced_base_quantity
  preselected_option_id?  // only an entry-point hint
```

This is deliberately a read model. Product and SellingOption remain the
authoritative write models.

#### 3. Sale intent

After the cashier chooses, every entry path produces the same minimal command:

```text
SaleIntent
  product_id
  selling_option_id
  base_quantity
```

Billing sends these values with the bill version and idempotency key. The
backend still revalidates ownership, availability, fixed-pack divisibility and
current pricing. The client result is never trusted as authority.

## Target workflows

### Generic barcode

```mermaid
sequenceDiagram
    actor Cashier
    participant Scanner
    participant Identifiers
    participant Catalogue as Store sales catalogue
    participant Selector as Sale selector
    participant Billing

    Cashier->>Scanner: Scan code
    Scanner->>Identifiers: Resolve code in active store
    Identifiers-->>Scanner: Generic product target
    Scanner->>Catalogue: Load SaleCandidate(product_id)
    Catalogue-->>Selector: Active options
    alt one active fixed option
        Selector->>Billing: SaleIntent for one selling unit
    else one measured or multiple options
        Selector-->>Cashier: Show option/quantity bottom sheet
        Cashier->>Selector: Choose option and quantity
        Selector->>Billing: SaleIntent
    end
```

### Exact package barcode

```mermaid
sequenceDiagram
    actor Cashier
    participant Scanner
    participant Identifiers
    participant Catalogue as Store sales catalogue
    participant Billing

    Cashier->>Scanner: Scan package barcode
    Scanner->>Identifiers: Resolve code
    Identifiers-->>Scanner: Exact fixed-option target
    Scanner->>Catalogue: Load and validate SaleCandidate
    Catalogue-->>Scanner: Product and option active
    Scanner->>Billing: SaleIntent(option, one package base quantity)
```

The catalogue validation step is retained. A barcode never bypasses current
product/option availability.

### Search or future visual recognition

```mermaid
flowchart LR
    A[Search, favourite, image match or voice] --> B[product_id]
    B --> C[Load SaleCandidate]
    C --> D[Same sale selector]
    D --> E[SaleIntent]
    E --> F[Same bill-line API]
```

This is the flexibility gained by treating scanning as only one entry point.

## Example behavior

| Product | Barcode behavior | Sale selection | Stock effect |
|---|---|---|---:|
| Rice, stored in grams | Sack may have exact barcode; generic code is optional | Loose ₹/kg asks quantity; sack is fixed | Loose 2.5 kg = −2,500 g; sack = −25,000 g |
| Cigarettes, stored in pieces | Pack may have barcode; single stick usually has none | Generic scan/search asks stick or pack when both active | Stick = −1; pack of 10 = −10 |
| Choco Pie, stored in pieces | Single retail unit and outer box may have different codes | Exact box code adds box; generic code applies active-option rule | Single = −1; box of 12 = −12 |
| Unbarcoded local product | No assignment required | Search/favourite/image lookup reaches same options | Determined only by selected option |

## Invariants that must not be weakened

1. A Product has one stock pool in one immutable base unit after ledger use.
2. A SellingOption never has independent stock.
3. Only fixed options may have exact option barcodes.
4. A store code has at most one current owner, including inactive owners.
5. A generic barcode never silently chooses among multiple active options.
6. An exact option code never falls back to another option.
7. Inactive products or options cannot be added to a new bill.
8. The backend—not Flutter—authoritatively validates the sale intent.
9. A BillLine stores the exact base quantity checkout will deduct.
10. Completed bill history is independent of later product, option or barcode changes.
11. Checkout never depends on barcode or shared-catalogue availability.
12. Shared catalogue data never creates or bills a store product without explicit operator confirmation.

## Recommended refactoring sequence

The current schema can support the cleaner design. A large database rewrite is
not the first step.

| Step | Change | Schema impact |
|---:|---|---|
| 1 | Introduce shared `IdentifierResolution` and `SaleCandidate` domain contracts in Flutter | None |
| 2 | Move barcode resolution out of `ProductRepository` into a shared identifier gateway | None |
| 3 | Change the sale decision function to accept `SaleCandidate`, not full Product | None |
| 4 | Make scan, search and manual selection converge on one sale-selection coordinator | None |
| 5 | Split backend identifier lookup from sale-candidate assembly behind the API facade | None initially |
| 6 | Keep `AddBillLine(product_id, selling_option_id, base_quantity)` as the write boundary | None |
| 7 | Remove the legacy `products.barcode` mirror after all API clients read assignments | Migration later |
| 8 | Add future identifiers—shop label, QR, image match—as separate entry adapters | Optional new identifier rows/types |

## What not to build

- Do not create a Product row for every pack size.
- Do not give SellingOption its own stock balance.
- Do not make BillLine store or require a barcode.
- Do not move sale pricing into BarcodeAssignment.
- Do not let a shared catalogue suggestion enter Billing directly.
- Do not create separate billing logic for scan, search and image recognition.
- Do not remove backend validation in the name of decoupling.

## Current implementation references

| Area | Current source |
|---|---|
| Product and SellingOption persistence | `store/backend/src/catalog/models.py` |
| Barcode ownership and history | `store/backend/src/barcodes/models.py` |
| Barcode assignment and resolution | `store/backend/src/barcodes/service.py` |
| Bill-line validation and snapshots | `store/backend/src/billing/service.py` |
| Checkout stock deduction | `store/backend/src/billing/checkout_service.py` |
| Flutter barcode resolution types | `store/app/lib/features/inventory/domain/barcode_resolution.dart` |
| Flutter scan-to-sale decision | `store/app/lib/features/billing/domain/sale_decision.dart` |
| Flutter billing orchestration | `store/app/lib/features/billing/application/billing_workspace_controller.dart` |

## Final decision

The existing **one Product + many SellingOptions + one stock pool** model is
correct and should remain. The barcode assignment table is also the right way
to represent generic and exact-package codes.

The main correction is at the application boundary: Barcode should stop
returning and driving the whole Product/Billing workflow directly. It should
resolve an identifier target. A separate store-sales catalogue should turn
that target—or any other entry point—into a SaleCandidate. Billing should only
receive the final SaleIntent and persist a bill-line snapshot.
