# Long-Term Retail Platform Roadmap

> This roadmap sequences the independent systems that follow the mobile MVP. Each milestone must receive its own reviewed design specification and detailed implementation plan before coding begins.

**Goal:** Evolve the local Flutter inventory and billing MVP into a secure, multi-user retail platform with cloud data, payments, product intelligence, reporting, and WhatsApp customer ordering.

**Starting point:** `docs/superpowers/plans/2026-10-06-mobile-inventory-billing-mvp.md`

**Design:** `docs/superpowers/specs/2026-10-06-retail-inventory-billing-design.md`

## Product Principles

- Keep daily billing fast enough for a shop counter; network features must not make scanning feel slow.
- Require shopkeeper confirmation for uncertain product matches, payments, stock corrections, and agent-created orders.
- Preserve an auditable stock and sales ledger rather than silently overwriting quantities.
- Treat each store as an isolated tenant from the first backend schema.
- Keep barcode printing optional; products without barcodes remain searchable by name, image, favorites, and later visual matching.
- Introduce complexity only when a milestone needs it; full offline synchronization is not an early priority.

## Milestone 0: Mobile Inventory and Billing MVP

**Outcome:** A shopkeeper can maintain a local catalog, sell whole or loose quantities, keep multiple draft bills, and complete sales on one phone.

**Execution plan:** `docs/superpowers/plans/2026-10-06-mobile-inventory-billing-mvp.md`

**Exit gate:** Automated tests pass, real barcodes scan reliably on the physical phone, app restarts preserve data and drafts, and completing a bill deducts stock exactly once.

## Milestone 1: Backend Foundation and Account Ownership

**Outcome:** FastAPI and PostgreSQL become the durable source of truth for stores, users, products, stock transactions, bills, and bill lines.

**Scope:**

- FastAPI service with versioned JSON APIs and generated OpenAPI documentation.
- PostgreSQL schema retaining the mobile model's stable IDs, integer paise, base quantities, UTC timestamps, and immutable bill snapshots.
- Store tenant boundaries on every business record.
- Owner authentication, secure token refresh, device/session revocation, and account recovery.
- Idempotency keys for product mutation, stock mutation, and bill completion endpoints.
- Server transactions that prevent overselling and partial bill completion.
- One-time migration of existing local products, transactions, drafts, and completed bills.
- A Flutter remote repository implementation with a small read cache; no general-purpose conflict engine yet.

**Explicitly excluded:** staff roles, payments, AI, WhatsApp, and multi-store switching.

**Exit gate:** An owner can sign in on a new phone and see the same inventory and completed sales; retrying a timed-out bill completion never deducts stock twice; cross-store access tests fail closed.

## Milestone 2: Staff Roles and Store Operations

**Outcome:** Owners can invite workers and control which store operations they can perform.

**Scope:**

- Store roles: owner, manager, inventory, billing, and delivery.
- Permission matrix defined as backend capabilities rather than Flutter-only hidden buttons.
- Owner-managed invitations, activation, suspension, and session revocation.
- Audit entries for price changes, stock corrections, bill cancellation/reversal, and permission changes.
- Fast role-aware app start and guarded screens/actions.
- Optional PIN-based quick account switching on a trusted shop device, backed by a normal authenticated session.

**Exit gate:** API authorization tests cover every protected mutation; suspended staff lose access promptly; the owner can trace sensitive changes to a user and device.

## Milestone 3: Product Enrichment and Visual Identification

**Outcome:** Unknown products are easier to add and products without barcodes can be recognized from their appearance.

**Scope:**

- Online barcode lookup through one or more licensed product-data sources, shown only as editable suggestions.
- Multi-angle photo or short guided video capture with image-quality checks.
- Object/background cleanup followed by embedding generation; no custom model fine-tuning in the first version.
- Store-catalog vector search with top candidates, confidence information, and mandatory shopkeeper confirmation.
- Product-image storage with retention, deletion, and access rules.
- Feedback capture for accepted and rejected matches to measure quality before changing models or thresholds.
- Search by image, name, category, favorites, and frequently sold items.

**Exit gate:** A measured test catalog demonstrates an agreed top-k retrieval target; visually similar packages never auto-add without confirmation; rejected matches are recorded and removable product images are actually deleted.

## Milestone 4: UPI Payment Requests

**Outcome:** A completed or ready-to-pay bill can present and share a correctly formed UPI payment request.

**Scope:**

- Store payment-profile setup with verified UPI identifier and display name.
- Dynamic UPI URI and QR generation using the exact bill total and stable bill reference.
- Share action for the payment request or QR image.
- Clear separation between `payment requested`, `shopkeeper marked paid`, and provider-verified payment.
- Manual cash, UPI, mixed, and unpaid payment records.
- Optional provider/webhook integration only after a supported provider is selected and its reconciliation behavior is understood.
- Refund and payment-adjustment audit trail when provider capabilities allow it.

**Exit gate:** QR amounts and references round-trip correctly through supported payment apps; the product never claims a payment succeeded solely because a QR was displayed; duplicate callbacks are idempotent.

## Milestone 5: Reports and Business Controls

**Outcome:** Owners can understand sales and stock without slowing transactional APIs.

**Scope:**

- Daily and date-range sales summaries.
- Sales by product, category, staff member, selling option, and payment method.
- Current stock, low-stock list, stock movement ledger, and correction history.
- Gross margin estimates using recorded cost-price snapshots and explicit warnings when cost is missing.
- Completed/cancelled bill history with role-gated correction or reversal flows.
- CSV/PDF export only for reports shopkeepers actually request during pilot feedback.
- Server-side aggregation jobs or read models when live queries cease to meet latency targets.

**Exit gate:** Report totals reconcile against the immutable bill and stock ledgers for fixed test periods; missing costs do not produce misleading profit figures; exports preserve amounts and local dates correctly.

## Milestone 6: WhatsApp Customer Ordering Agent

**Outcome:** Customers can discover available products and create shop-confirmed orders through WhatsApp.

**Dependencies:** Backend catalog and stock, store ownership, staff roles, reliable pricing, and an approved WhatsApp Business integration.

**Scope:**

- Store-specific WhatsApp entry point and customer consent messaging.
- Catalog search grounded only in the selected store's available products, prices, selling options, and business rules.
- Conversational cart with quantity clarification for loose products.
- Order summary and explicit customer confirmation before submission.
- Pending order queue in the Flutter app for shop acceptance, substitution, rejection, preparation, and delivery assignment.
- Stock availability revalidation at shop acceptance; conversational carts do not reserve stock.
- Human handoff when intent, quantity, product match, or policy is uncertain.
- Message and tool-call audit logs with retention and redaction controls.
- Prompt-injection defenses: customer text cannot alter store boundaries, prices, permissions, or tool policies.

**Exit gate:** The agent cannot expose another store's data, invent products/prices, or place an order without confirmation; unavailable stock is caught at acceptance; staff can take over any conversation.

## Milestone 7: Multi-Store, Reliability, and Commercial Readiness

**Outcome:** The product can support owners with multiple shops and survive production operating conditions.

**Scope:**

- Owner-level multi-store switching with per-store staff, catalog, stock, pricing, and reports.
- Product templates or controlled catalog copying without merging stock ledgers.
- Backups, restore drills, observability, rate limiting, security review, and incident procedures.
- Data export and account/store deletion workflows.
- Network degradation handling and a narrowly scoped outbox for critical mobile mutations if field evidence shows it is necessary.
- Localization and accessibility driven by pilot-shop languages and devices.
- Tax, invoice, privacy, retention, and payment compliance reviewed for the actual launch market before public release.

**Exit gate:** Restore drills meet documented recovery targets; tenant-isolation and authorization tests pass; production alerts cover failed payments/orders and transactional errors; legal launch requirements are signed off for the target region.

## Recommended Delivery Order

1. Complete and pilot the local mobile MVP with a small number of shopkeepers.
2. Use observed workflows to refine selling units, product entry, and draft billing before freezing server contracts.
3. Build backend foundation and owner accounts.
4. Add staff roles and auditability.
5. Choose between product enrichment and UPI based on pilot pain; they can be separately specified and developed after the backend.
6. Add trustworthy reporting from stable transactional data.
7. Launch WhatsApp ordering only after inventory accuracy and shop order operations are proven.
8. Add multi-store and commercial hardening when real customers require them.

## Pilot Feedback to Capture

- Time to add a new product and replenish an existing one.
- Scan success and accidental duplicate rate across common packages.
- Which loose-unit configurations shopkeepers actually need.
- Frequency and cause of manual stock corrections.
- Number of simultaneous draft bills used during busy periods.
- Products that lack barcodes and how staff find them during billing.
- Billing completion time and failures caused by insufficient recorded stock.
- Whether shops need receipts, taxes, UPI confirmation, or reports earlier than this ordering assumes.
- Languages, device performance, and camera quality present in target shops.

The feedback determines each future milestone's detailed scope. It does not expand the local MVP automatically.
