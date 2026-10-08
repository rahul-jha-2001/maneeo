# Retail Inventory and Billing App Design

## Purpose

Build an Android and iOS Flutter application for small shopkeepers. The first usable release covers inventory entry and billing. It establishes clean boundaries for a future Python backend without implementing backend, authentication, payments, AI recognition, or WhatsApp ordering now.

The app is online-first in the long term, but its initial local database makes the frontend usable before a backend exists. Full offline synchronization is not an MVP requirement.

## Product Direction

The broader product will eventually support:

- store inventory and stock movements;
- barcode, manual, and visual product identification;
- whole-package and loose-quantity selling;
- multiple simultaneous bills;
- store users with role-based permissions;
- UPI payment requests and QR codes;
- sales and inventory reporting;
- customer ordering through a WhatsApp agent; and
- a Python API backed by PostgreSQL.

These capabilities will be delivered in phases. The first phase is deliberately limited to the mobile inventory and billing workflows.

## MVP Scope

### Inventory

- List and search products.
- Display stock, selling price, and low-stock status.
- Add a product by scanning a barcode or entering it manually.
- Add stock to an existing product.
- Edit product details and record stock corrections.
- Support products sold only as whole items and products sold in loose quantities.
- Support products that do not have a manufacturer barcode through name and image-based browsing.

### Billing

- Scan barcodes from a compact camera area on the billing screen.
- Search for products that do not have barcodes.
- Add whole products or loose quantities to a bill.
- Prompt for quantity or weight when the selected selling option requires it.
- Show line totals and the running bill total.
- Maintain multiple independent draft bills and switch between them quickly.
- Complete a bill and deduct its quantities from inventory.
- Cancel a draft bill without changing stock.

### Explicit Exclusions

The MVP does not include:

- a Python backend or cloud synchronization;
- authentication, staff accounts, or role-based access;
- online catalog lookup;
- AI image embeddings or visual product matching;
- UPI collection or payment-status confirmation;
- WhatsApp ordering;
- tax-compliant invoicing or receipt printing;
- barcode or QR label printing; or
- advanced analytics and reports.

Products without barcodes receive an internal identifier. Label printing can be added later but will never be required for MVP onboarding or billing.

## Architecture

The Flutter project uses a feature-first structure:

- `inventory`: product list, product entry, pricing, stock, images, and selling rules;
- `billing`: scanning, product lookup, draft bills, totals, and completion;
- `scanner`: reusable camera-scanning behavior shared by inventory and billing; and
- `core`: database, repository contracts, shared models, navigation, errors, and common UI.

Widgets and state controllers depend on repository contracts rather than SQLite. The MVP supplies local Drift/SQLite implementations. A future remote implementation can call a Python API without forcing screen-level rewrites. Synchronization will be introduced only when backend and offline requirements justify it.

Riverpod manages feature and application state. Navigation remains minimal until additional top-level areas require a dedicated routing package. `mobile_scanner` supplies barcode and QR capture.

## Core Data Model

### Product

A product contains:

- an internally generated stable ID;
- an optional manufacturer barcode;
- name, image reference, and optional category;
- cost price and default selling price in paise;
- a base stock unit such as piece, gram, or millilitre;
- current stock expressed in that base unit;
- an optional low-stock threshold; and
- one or more allowed selling options.

Internal IDs are synchronization-safe so records can later move to a server without being re-keyed.

### Selling option

A selling option defines a label, conversion to the product's base unit, and price behavior. Examples:

- a 25 kg rice sack adds 25,000 grams and can be sold as a sack, kilogram, or gram;
- a packet of 20 cigarettes adds 20 pieces and can be sold as a packet or an individual piece; and
- a normal packaged item uses a single whole-item option.

Money is stored as integer paise. Stock is stored as integer base units wherever practical, avoiding floating-point rounding in prices and quantities.

### Inventory transaction

Stock changes are recorded as transactions rather than unexplained overwrites. Transaction types initially include stock addition, correction, sale, and sale cancellation if completed-sale reversal is later enabled. The product's displayed stock is derived or updated atomically with these records.

### Bill and bill line

A bill has a stable ID, draft or completed status, timestamps, and bill lines. A bill line records the product and selling-option snapshot, base-unit quantity, unit price, and line total. Snapshots preserve the historical bill if product names or prices later change.

Draft bills do not reserve or deduct inventory. Completion validates available stock, records sale transactions, deducts stock, and marks the bill completed in one database transaction.

## User Flows

### Add inventory by barcode

1. The shopkeeper starts product scanning from Inventory.
2. The scanner reads a barcode and pauses to prevent duplicate events.
3. If the barcode exists locally, the app opens the add-stock flow.
4. If it is unknown, the app opens a new-product form with the barcode filled in.
5. The shopkeeper supplies product, price, unit, and starting-stock information.
6. The repository stores the product and its initial stock transaction.

### Add a product without a barcode

1. The shopkeeper chooses manual product entry.
2. They enter the name, optional photo, prices, base unit, selling options, and starting stock.
3. The app assigns an internal ID.
4. The product becomes available through search and product browsing during billing.

### Create and complete a bill

1. The shopkeeper creates or selects a draft bill.
2. They scan a barcode or search for a product.
3. A whole-item product is added directly. A loose product prompts for its selling option and quantity.
4. Repeated scans are debounced and intentionally merged or added according to the selected line behavior.
5. The shopkeeper reviews totals and completes the bill.
6. The repository validates stock, saves the completed bill, and deducts inventory atomically.

## Error Handling

- Camera permission denial shows an explanation, retry action, and link to system settings where supported.
- An unknown barcode offers product creation rather than failing silently.
- Duplicate camera detections are debounced.
- Invalid or zero loose quantities are rejected inline.
- Insufficient stock blocks completion and identifies affected lines.
- Database operations surface recoverable messages while retaining the current form or draft bill.
- Failed bill completion cannot partially deduct inventory.

## Verification

Automated tests cover:

- package-to-base-unit and loose-unit conversions;
- currency and bill-total calculations;
- quantity and stock validation;
- stock addition, correction, and sale deduction;
- atomic bill completion;
- isolation between simultaneous draft bills;
- unknown and duplicate barcode behavior;
- repository persistence; and
- widget flows for product entry and billing.

Formatting and static analysis run for every implementation milestone. Camera permission, real barcode detection, focus, and duplicate-scan behavior require smoke testing on the shopkeeper's physical phone.

## Future Evolution

The future Python/FastAPI backend will become the source of truth for stores, users, catalogs, stock, bills, and reports. PostgreSQL will store durable server data. Role-based access, multi-store operation, UPI workflows, online product suggestions, image-embedding search, WhatsApp ordering, and reporting will be introduced as separate milestones.

Visual recognition will generate embeddings from product photos or short multi-angle capture, then suggest likely store-catalog matches for shopkeeper confirmation. It will not silently choose a product, and it does not require model fine-tuning for the initial version.
