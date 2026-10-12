# Entity Relationship Diagrams

This document separates the authoritative backend PostgreSQL schema from the
Flutter application's local Drift schema. The diagrams reflect the foreign keys
declared in the source models; they do not infer unenforced database relations.

## Backend PostgreSQL schema

```mermaid
erDiagram
    USERS {
        uuid id PK
        text firebase_uid UK
        text phone_number UK
        text display_name
        boolean is_active
        datetime created_at
        datetime updated_at
    }

    STORES {
        uuid id PK
        string name
        string currency_code
        string join_code UK
        datetime created_at
        datetime updated_at
    }

    ROLES {
        uuid id PK
        string code UK
        string name
        text description
    }

    PERMISSIONS {
        string code PK
        text description
    }

    ROLE_PERMISSIONS {
        uuid role_id PK,FK
        string permission_code PK,FK
    }

    STORE_MEMBERSHIPS {
        uuid id PK
        uuid store_id FK
        uuid user_id FK
        string membership_type
        string status
        int version
        uuid approved_by_user_id FK
        datetime approved_at
        datetime created_at
        datetime updated_at
    }

    MEMBERSHIP_ROLES {
        uuid membership_id PK,FK
        uuid role_id PK,FK
        uuid assigned_by_user_id FK
        datetime assigned_at
    }

    STORE_ACCESS_REQUESTS {
        uuid id PK
        uuid store_id FK
        uuid user_id FK
        string status
        int version
        datetime requested_at
        datetime decided_at
        uuid decided_by_user_id FK
        datetime created_at
        datetime updated_at
    }

    STORE_ACCESS_AUDIT_EVENTS {
        uuid id PK
        uuid store_id FK
        uuid actor_user_id FK
        uuid target_user_id FK
        uuid membership_id FK
        uuid access_request_id FK
        string action
        json before_state
        json after_state
        string request_id
        datetime created_at
    }

    PRODUCTS {
        uuid id PK
        uuid store_id FK
        string barcode
        string name
        string image_key
        string category
        int cost_price_paise
        int cost_basis_base_quantity
        int default_selling_price_paise
        string base_unit
        int stock_base_quantity
        int low_stock_threshold
        int version
        datetime created_at
        datetime updated_at
    }

    SELLING_OPTIONS {
        uuid id PK
        uuid store_id FK
        uuid product_id FK
        string label
        int base_units_per_input_unit
        int price_paise
        int priced_base_quantity
        int sort_order
        string kind
        boolean is_active
        int version
        datetime created_at
        datetime updated_at
    }

    INVENTORY_LEDGER_ENTRIES {
        uuid id PK
        uuid store_id FK
        uuid product_id FK
        int delta_base_quantity
        string type
        string reason
        uuid bill_id FK
        uuid actor_user_id FK
        uuid idempotency_key
        string receipt_kind
        uuid receipt_selling_option_id FK
        numeric receipt_input_quantity
        string receipt_input_unit
        string receipt_unit_label
        int receipt_unit_base_quantity
        int receipt_total_cost_paise
        datetime created_at
    }

    CUSTOMERS {
        uuid id PK
        uuid store_id FK
        string phone_number
        string display_name
        datetime created_at
        datetime updated_at
    }

    BILLS {
        uuid id PK
        uuid store_id FK
        int number
        string status
        string display_name
        int total_paise
        uuid creator_user_id FK
        datetime completed_at
        int version
        datetime created_at
        datetime updated_at
    }

    BILL_LINES {
        uuid id PK
        uuid store_id FK
        uuid bill_id FK
        uuid product_id FK
        string product_name
        uuid selling_option_id FK
        string selling_option_label
        string selling_option_kind
        string product_base_unit
        int base_units_per_input_unit
        int base_quantity
        int unit_price_paise
        int priced_base_quantity
        int line_total_paise
        datetime created_at
    }

    STORE_BARCODE_ASSIGNMENTS {
        uuid id PK
        uuid store_id FK
        string code
        uuid product_id FK
        uuid selling_option_id FK
        uuid catalog_entry_id FK
        boolean is_active
        string origin
        uuid created_by_user_id FK
        datetime deactivated_at
        datetime created_at
    }

    SHARED_BARCODE_CATALOG_SOURCES {
        string key PK
        string display_name
        string licence_name
        string licence_url
        text attribution_text
        string permitted_use
        datetime created_at
        datetime updated_at
    }

    SHARED_BARCODE_CATALOG_ENTRIES {
        uuid id PK
        string code
        string suggested_name
        string brand
        string suggested_category
        int net_content_value
        string net_content_unit
        string source_key FK
        string source_record_ref
        string confidence
        datetime last_verified_at
        datetime first_ingested_at
        datetime updated_at
        string status
    }

    BILL_SETTLEMENTS {
        uuid id PK
        uuid store_id FK
        uuid bill_id FK,UK
        string method
        string status
        int amount_due_paise
        int amount_tendered_paise
        int change_due_paise
        uuid customer_id FK
        string upi_confirmation
        string upi_reference
        date credit_due_date
        string note
        uuid recorded_by_user_id FK
        datetime created_at
    }

    STORE_PAYMENT_PROFILES {
        uuid store_id PK,FK
        string upi_vpa
        string upi_payee_name
        int version
        datetime created_at
        datetime updated_at
    }

    IDEMPOTENCY_RECORDS {
        uuid id PK
        string scope_type
        string scope_id
        uuid user_id FK
        uuid store_id FK
        string http_method
        string route_template
        uuid idempotency_key
        string request_hash
        string status
        int response_code
        text response_body
        datetime created_at
    }

    ROLES ||--o{ ROLE_PERMISSIONS : grants
    PERMISSIONS ||--o{ ROLE_PERMISSIONS : includes

    STORES ||--o{ STORE_MEMBERSHIPS : has
    USERS ||--o{ STORE_MEMBERSHIPS : joins
    USERS o|--o{ STORE_MEMBERSHIPS : approves
    STORE_MEMBERSHIPS ||--o{ MEMBERSHIP_ROLES : receives
    ROLES ||--o{ MEMBERSHIP_ROLES : assigned_as
    USERS ||--o{ MEMBERSHIP_ROLES : assigns

    STORES ||--o{ STORE_ACCESS_REQUESTS : receives
    USERS ||--o{ STORE_ACCESS_REQUESTS : submits
    USERS o|--o{ STORE_ACCESS_REQUESTS : decides
    STORES ||--o{ STORE_ACCESS_AUDIT_EVENTS : records
    USERS ||--o{ STORE_ACCESS_AUDIT_EVENTS : acts_in
    USERS ||--o{ STORE_ACCESS_AUDIT_EVENTS : targets
    STORE_MEMBERSHIPS o|--o{ STORE_ACCESS_AUDIT_EVENTS : referenced_by
    STORE_ACCESS_REQUESTS o|--o{ STORE_ACCESS_AUDIT_EVENTS : referenced_by

    STORES ||--o{ PRODUCTS : owns
    STORES ||--o{ SELLING_OPTIONS : owns
    PRODUCTS ||--o{ SELLING_OPTIONS : offers
    STORES ||--o{ INVENTORY_LEDGER_ENTRIES : records
    PRODUCTS ||--o{ INVENTORY_LEDGER_ENTRIES : changes
    SELLING_OPTIONS o|--o{ INVENTORY_LEDGER_ENTRIES : receives_pack
    BILLS o|--o{ INVENTORY_LEDGER_ENTRIES : causes
    USERS ||--o{ INVENTORY_LEDGER_ENTRIES : performs

    STORES ||--o{ STORE_BARCODE_ASSIGNMENTS : owns
    PRODUCTS ||--o{ STORE_BARCODE_ASSIGNMENTS : assigns
    SELLING_OPTIONS o|--o{ STORE_BARCODE_ASSIGNMENTS : assigns
    USERS ||--o{ STORE_BARCODE_ASSIGNMENTS : assigns
    SHARED_BARCODE_CATALOG_SOURCES ||--o{ SHARED_BARCODE_CATALOG_ENTRIES : provides
    SHARED_BARCODE_CATALOG_ENTRIES o|--o{ STORE_BARCODE_ASSIGNMENTS : informs

    STORES ||--o{ CUSTOMERS : serves
    STORES ||--o{ BILLS : issues
    USERS ||--o{ BILLS : creates
    BILLS ||--o{ BILL_LINES : contains
    STORES ||--o{ BILL_LINES : owns
    PRODUCTS ||--o{ BILL_LINES : snapshots
    SELLING_OPTIONS ||--o{ BILL_LINES : prices_with
    BILLS ||--o| BILL_SETTLEMENTS : settles_with
    STORES ||--o{ BILL_SETTLEMENTS : owns
    CUSTOMERS o|--o{ BILL_SETTLEMENTS : owes
    USERS ||--o{ BILL_SETTLEMENTS : records
    STORES ||--o| STORE_PAYMENT_PROFILES : configures

    USERS o|--o{ IDEMPOTENCY_RECORDS : scopes
    STORES o|--o{ IDEMPOTENCY_RECORDS : scopes
```

### Backend relationship notes

- `store_memberships` is unique per `(store_id, user_id)`, and each store may
  have only one owner membership.
- `role_permissions` and `membership_roles` implement the two many-to-many
  authorization relationships.
- A bill has many lines and at most one settlement. The settlement's optional
  customer is used for credit sales.
- `bill_lines` snapshot `selling_option_kind` and `product_base_unit` at line creation
  to preserve exact billing history regardless of subsequent option updates.
- Inventory ledger entries can optionally reference the bill that caused the
  stock movement. On stock additions from receipts, `inventory_ledger_entries` record
  the input unit, pack count / quantity, unit label, base conversion, and purchase cost.
  `receipt_selling_option_id` uses `ON DELETE SET NULL`.
- `products.cost_basis_base_quantity` provides explicit denominator base units for
  `cost_price_paise` (e.g. 1000g for 1 kg basis).
- `selling_options` lifecycle: Selling options declare `kind` (`measured` or `fixed`)
  and `is_active`. Deactivating a fixed option preserves past bill lines while preventing
  new sales and deactivating any active barcode assignment.
- Store barcode assignments (`store_barcode_assignments`): Barcodes are authoritative per store.
  Active codes are unique per store. Generic codes link to `product_id`; pack codes link to
  `(product_id, selling_option_id)`.
- Governed shared catalogue: `shared_barcode_catalog_entries` are sourced from approved
  `shared_barcode_catalog_sources`. Confirmed catalogue imports link
  `store_barcode_assignments.catalog_entry_id` with `ON DELETE SET NULL`.
- Composite ownership FKs and delete restrictions:
  - `selling_options` enforces composite FK `(product_id, store_id)` referencing `products(id, store_id)` ON DELETE CASCADE.
  - `store_barcode_assignments` enforces composite FK `(product_id, store_id)` referencing `products(id, store_id)` and composite FK `(selling_option_id, product_id, store_id)` referencing `selling_options(id, product_id, store_id)`.
  - Delete restrictions: `inventory_ledger_entries.product_id` and `bill_lines.product_id` enforce `ON DELETE RESTRICT`, preventing deletion of products that possess stock history or bill lines.
- `store_payment_profiles.store_id` is both its primary key and a foreign key,
  creating a one-to-zero-or-one relationship with a store.
- `idempotency_records.user_id` and `store_id` are nullable because the scope
  may be global, user-specific, or store-specific.
- `idempotency_records.scope_id` is an opaque logical scope identifier, not a
  foreign key. Likewise, `inventory_ledger_entries.idempotency_key` is a retry
  key and does not reference `idempotency_records`.

## Flutter local Drift schema

```mermaid
erDiagram
    PRODUCTS {
        text id PK
        text barcode UK
        text name
        text image_path
        text category
        int cost_price_paise
        int default_selling_price_paise
        text base_unit
        int stock_base_quantity
        int low_stock_threshold_base_quantity
        datetime created_at
        datetime updated_at
    }

    SELLING_OPTIONS {
        text id PK
        text product_id FK
        text label
        int base_units_per_input_unit
        int price_paise
        int priced_base_quantity
        int sort_order
    }

    STOCK_TRANSACTIONS {
        text id PK
        text product_id FK
        int delta_base_quantity
        text type
        text reason
        datetime created_at
    }

    BILLS {
        text id PK
        int number UK
        text status
        text display_name
        int version
        datetime created_at
        datetime updated_at
        datetime completed_at
    }

    BILL_LINES {
        text id PK
        text bill_id FK
        text product_id FK
        text product_name
        text selling_option_id
        text selling_option_label
        int base_units_per_input_unit
        int base_quantity
        int unit_price_paise
        int priced_base_quantity
        int line_total_paise
        datetime created_at
    }

    CUSTOMERS {
        text id PK
        text phone_number UK
        text display_name
        datetime created_at
        datetime updated_at
    }

    BILL_SETTLEMENTS {
        text id PK
        text bill_id FK,UK
        text customer_id FK
        text method
        text status
        int amount_due_paise
        int amount_tendered_paise
        int change_due_paise
        text recorded_by_user_id
        text upi_confirmation
        text upi_reference
        datetime credit_due_date
        text note
        datetime created_at
    }

    STORE_PAYMENT_PROFILES {
        text id PK
        int version
        text upi_vpa
        text upi_payee_name
        datetime updated_at
    }

    PRODUCTS ||--o{ SELLING_OPTIONS : offers
    PRODUCTS ||--o{ STOCK_TRANSACTIONS : changes
    BILLS ||--o{ BILL_LINES : contains
    PRODUCTS ||--o{ BILL_LINES : snapshots
    BILLS ||--o| BILL_SETTLEMENTS : settles_with
    CUSTOMERS o|--o{ BILL_SETTLEMENTS : owes
```

### Local relationship notes

- SQLite foreign-key enforcement is enabled with `PRAGMA foreign_keys = ON`.
- Deleting a product cascades to its selling options. Deleting a bill cascades
  to its bill lines and settlement.
- `bill_lines.selling_option_id` is a logical identifier but is not declared as
  a Drift foreign key, so the diagram intentionally does not draw that edge.
- `bill_settlements.recorded_by_user_id` has no local `users` table and is not a
  local foreign key.
- `store_payment_profiles.id` identifies the locally cached profile but is not
  linked to a local `stores` table.

## Sources

- Backend identity: [`backend/src/identity/models.py`](../../backend/src/identity/models.py)
- Backend stores and access control: [`backend/src/stores/models.py`](../../backend/src/stores/models.py)
- Backend catalog: [`backend/src/catalog/models.py`](../../backend/src/catalog/models.py)
- Backend inventory: [`backend/src/inventory/models.py`](../../backend/src/inventory/models.py)
- Backend customers: [`backend/src/customers/models.py`](../../backend/src/customers/models.py)
- Backend billing: [`backend/src/billing/models.py`](../../backend/src/billing/models.py)
- Backend payment profile: [`backend/src/payments/models.py`](../../backend/src/payments/models.py)
- Backend idempotency: [`backend/src/shared/idempotency_models.py`](../../backend/src/shared/idempotency_models.py)
- Shared backend primary-key, timestamp, and version fields:
  [`backend/src/shared/models.py`](../../backend/src/shared/models.py)
- Flutter local Drift schema:
  [`unknown/lib/core/database/app_database.dart`](../../unknown/lib/core/database/app_database.dart)
