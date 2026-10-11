# Billing Workspace, Checkout, and Settlement Design

> **Status:** Billing workspace and checkout UX approved; ready for implementation planning  
> **Date:** 2026-10-10  
> **Scope:** Backend and Flutter mobile app  
> **Mode:** Operate — fast, interruption-tolerant counter work

## 1. Purpose

Define the complete counter workflow from scanning products into one of several active draft bills through recording how the selected sale was settled. The experience supports fast barcode entry, loose quantities, unknown-product recovery, interruption-safe bill switching, and checkout by Cash, UPI, or Credit (udhaar), while preserving the existing concurrency and atomic inventory guarantees.

The primary user is a shopkeeper or cashier working one-handed on an affordable Android phone while customers are waiting. A normal Cash or UPI sale must take only the minimum necessary input. Customer information is optional for Cash and UPI and required for Credit.

## 2. Approved Experience

The research-backed Billing workspace mockups supersede the earlier Billing Mode concepts and are the visual and interaction authority for scanning and multiple-bill navigation:

1. [Ready to scan](../assets/research-backed/workspace/01-ready-to-scan-v1.png)
2. [Confirmed item added](../assets/research-backed/workspace/02-item-added-v1.png)
3. [Loose-product quantity](../assets/research-backed/workspace/03-loose-quantity-v1.png)
4. [Unknown-barcode recovery](../assets/research-backed/workspace/04-unknown-barcode-v1.png)
5. [All open bills](../assets/research-backed/workspace/05-open-bills-v1.png)
6. [Safe bill-switch transition](../assets/research-backed/workspace/06-switching-bills-v1.png)
7. [Camera permission denied](../assets/research-backed/workspace/07-camera-denied-v1.png)

The research-backed checkout mockups supersede the earlier checkout concepts:

1. [Payment selection](../assets/research-backed/01-payment-selection-v1.png)
2. [Cash tender](../assets/research-backed/02-cash-tender-v1.png)
3. [Cash change result](../assets/research-backed/03-cash-change-v1.png)
4. [UPI waiting](../assets/research-backed/04-upi-waiting-v1.png)
5. [Credit form](../assets/research-backed/05-credit-form-v1.png)
6. [Credit recorded](../assets/research-backed/06-credit-recorded-v1.png)

The evidence and rationale are recorded in [Mobile POS Checkout UX Research](../research/2026-10-10-mobile-pos-checkout-ux-research.md).

The everyday counter workflow evidence and rationale are recorded in [Billing Workspace, Scanning, and Multiple-Bill UX Research](../research/2026-10-10-billing-workspace-scanning-and-multiple-bills-ux-research.md).

The mockups define hierarchy and interaction intent, not literal device chrome or generated QR data. The implemented UI must use real app data, real Material components, and a functional QR encoder.

## 3. Product Decisions

- Billing Mode is a focused full-screen workspace without the normal bottom navigation.
- One active bill is always visually unambiguous before the scanner accepts input.
- Known whole products add directly; loose or configurable products open a focused quantity sheet.
- Detection feedback and successful-add feedback are different states. The app shows success only after the backend confirms the bill mutation.
- The cart line and updated total are the durable confirmation of an added product; transient sound, haptic, and scan-frame feedback supplement them.
- Three recent bills remain directly accessible; `All` opens the complete draft list and `+` creates or reuses an empty draft.
- Switching bills pauses scanning and creates a hard scan-session boundary so an in-flight scan cannot be retargeted.
- Unknown barcodes preserve the scanned value and offer product creation, assignment, search, or rescan according to permissions.
- Camera denial disables only scanning; search, cart editing, bill switching, and checkout remain usable.
- An optional bill display name helps distinguish customers, but the stable bill number is always shown.
- `Cancel bill` lives in overflow, away from the primary payment action, and requires specific confirmation.
- Rename the bill action from `Complete bill` to `Pay ₹<total>`.
- Opening checkout does not mutate the bill.
- Payment selection appears in a tall modal bottom sheet over the active bill.
- No payment method is preselected; tapping Cash, UPI, or Credit advances directly without an additional Continue action.
- Cash and UPI may be completed without a customer.
- Credit requires a customer name and E.164 phone number.
- A bill is completed only by the atomic backend checkout operation.
- Cash and confirmed UPI finish with settlement status `paid`.
- Credit finishes with settlement status `outstanding`; it must never be presented as paid.
- The MVP UPI flow uses a dynamic amount-bound QR and explicit manual confirmation by the cashier.
- Displaying a QR is not evidence of payment and performs no server mutation.
- Cash opens with exact tender prefilled, offers computed suggested amounts, and calculates change live.
- Cash change remains visible until the cashier explicitly dismisses it.
- Optional customer and receipt capture for Cash and UPI happens after payment, not before it.
- After a successful paid checkout, the cashier may create a new bill, return to another active bill, or inspect the completed bill.
- After a Credit checkout, the confirmation copy must say that credit was recorded and remains outstanding.

## 4. Scope

### Included

- Continuous camera scanning and manual product search.
- Whole-item direct add and loose/configurable quantity capture.
- Unknown-barcode recovery and permission-aware product actions.
- Multiple server-backed drafts, optional bill naming, recent ordering, and safe switching.
- Scanner permission, network, concurrency, and cross-device recovery states.
- Backend customer and settlement records.
- Store-level UPI payment configuration.
- Atomic checkout for Cash, manually confirmed UPI, and Credit.
- Customer lookup or creation by phone during checkout.
- Payment-specific Flutter checkout states.
- Network retry, idempotency, optimistic concurrency, and error recovery.
- Paid and outstanding settlement information in bill responses.
- Existing multiple-draft behavior after checkout.
- Automated backend, repository, controller, and widget tests.
- Physical Android smoke verification against the local backend.

### Explicitly deferred

- Payment-service-provider integration and webhook verification.
- Automatic UPI success detection.
- Split payments or partial payments.
- Multiple payments against one bill.
- Credit repayment collection, reminders, statements, or aging reports.
- Refunds, returns, voiding a completed bill, or reversing inventory.
- Discounts, taxes, tips, cash-drawer reconciliation, or end-of-day reports.
- WhatsApp, SMS, printed, or PDF receipts.
- Marketing consent and customer profiles beyond name and phone.
- Production deployment.

## 5. Domain Model

### 5.1 Customer

`Customer` is store-owned contact information for a shopper, distinct from an authenticated app `User`.

| Field | Type | Rules |
|---|---|---|
| `id` | UUID | Server generated |
| `store_id` | UUID | Required; tenant owner |
| `phone_number` | string | Normalized E.164; unique within the store |
| `display_name` | string | Trimmed, 1–120 characters |
| `created_at` | timestamp | UTC |
| `updated_at` | timestamp | UTC |

Customer phone uniqueness is `(store_id, phone_number)`, not global. The existing backend `normalize_phone_number()` function is authoritative for normalization. The mobile UI defaults to the `+91` country code but sends a complete E.164 number.

If the entered phone already exists in the active store, checkout attaches that customer and uses the stored name. The cashier may edit the name before checkout; the atomic checkout operation updates the stored name to the submitted non-blank value.

### 5.2 Bill settlement

`BillSettlement` is an immutable one-to-one record describing how a completed bill was financially disposed. It intentionally supports exactly one method per bill in this milestone.

| Field | Type | Rules |
|---|---|---|
| `id` | UUID | Server generated |
| `store_id` | UUID | Required; same tenant as bill |
| `bill_id` | UUID | Required; unique |
| `method` | enum | `cash`, `upi`, or `credit` |
| `status` | enum | `paid` or `outstanding` |
| `amount_due_paise` | integer | Required; equals completed bill total |
| `amount_tendered_paise` | integer | Cash received, UPI total, or zero for Credit |
| `change_due_paise` | integer | Cash change or zero |
| `customer_id` | UUID nullable | Required for Credit; optional otherwise |
| `upi_confirmation` | enum nullable | `manual` for this milestone |
| `upi_reference` | string nullable | Generated bill-specific reference |
| `credit_due_date` | date nullable | Credit only; optional |
| `note` | string nullable | Credit only; trimmed, maximum 500 characters |
| `recorded_by_user_id` | UUID | Authenticated cashier |
| `created_at` | timestamp | UTC |

Database checks enforce these method-specific invariants:

- Cash: `status = paid`, `amount_tendered_paise >= amount_due_paise`, and `change_due_paise = amount_tendered_paise - amount_due_paise`.
- UPI: `status = paid`, `amount_tendered_paise = amount_due_paise`, `change_due_paise = 0`, `upi_confirmation = manual`, and `upi_reference` is present.
- Credit: `status = outstanding`, `amount_tendered_paise = 0`, `change_due_paise = 0`, and `customer_id` is present.
- All amounts are non-negative integer paise.

### 5.3 Bill

The existing `Bill.status` values remain `draft`, `completed`, and `cancelled`.

Add `display_name`, a nullable trimmed string of at most 80 characters. It is an optional human aid such as `Ramesh` or `Counter 2`; it is not unique and never replaces the store-scoped bill number. Draft creation leaves it null unless supplied. Renaming a bill is versioned, idempotent, store-scoped, and allowed only while the bill is a draft.

`updated_at` is the authoritative recency value. Successful line mutations and bill renames update it. Merely opening or switching to a bill does not mutate recency.

A completed bill has exactly one settlement. `completed` means the sale and inventory movement were recorded; it does not by itself mean money was received. Consumers use `settlement.status` to distinguish `paid` from `outstanding`.

Bill responses add:

```json
{
  "customer": {
    "id": "uuid",
    "phone_number": "+919876543210",
    "display_name": "Ramesh Kumar"
  },
  "settlement": {
    "id": "uuid",
    "method": "credit",
    "status": "outstanding",
    "amount_due_paise": 124000,
    "amount_tendered_paise": 0,
    "change_due_paise": 0,
    "upi_confirmation": null,
    "upi_reference": null,
    "credit_due_date": null,
    "note": null,
    "created_at": "2026-10-10T00:00:00Z"
  }
}
```

Both fields are `null` on drafts and historical records created before the migration. New completed bills must always have a settlement.

### 5.4 Store UPI payment profile

A real UPI QR requires store-owned payee data. Add a one-to-one `StorePaymentProfile`:

| Field | Type | Rules |
|---|---|---|
| `store_id` | UUID | Primary key and tenant owner |
| `upi_vpa` | string nullable | Trimmed and validated before use |
| `upi_payee_name` | string nullable | 1–80 characters when VPA is configured |
| `version` | integer | Optimistic concurrency |
| `created_at` | timestamp | UTC |
| `updated_at` | timestamp | UTC |

Only an owner may update payment settings. Any member with `billing.complete` may read the safe payment profile required to render checkout. If UPI is not configured, the UPI method remains visible but disabled with `UPI setup required`; an owner gets a `Set up UPI` action and other staff are directed to ask the owner.

## 6. API Contract

### 6.1 Billing workspace APIs

The existing draft, barcode lookup, product search, and line-mutation endpoints remain authoritative. The workspace uses:

```http
GET  /api/v1/bills?status=draft&sort=updated_at_desc&limit=50&cursor=<opaque>
POST /api/v1/bills
GET  /api/v1/bills/{bill_id}
PATCH /api/v1/bills/{bill_id}
POST /api/v1/bills/{bill_id}/lines
PATCH /api/v1/bills/{bill_id}/lines/{line_id}
DELETE /api/v1/bills/{bill_id}/lines/{line_id}
POST /api/v1/bills/{bill_id}/cancel
GET  /api/v1/products/by-barcode/{barcode}
GET  /api/v1/products?query=<name-or-barcode>
```

Draft-list ordering is `updated_at DESC, id DESC`. The cursor is opaque and contains both ordering values so equal timestamps cannot skip or duplicate records. The response continues to include `updated_at`, item lines, total, and version. A summary-only response is deferred until measured payload size justifies it.

Rename request:

```http
PATCH /api/v1/bills/{bill_id}
If-Match: "<version>"
Idempotency-Key: <uuid>
Content-Type: application/json

{
  "display_name": "Ramesh"
}
```

Sending `null` removes the name. The endpoint requires `billing.update`, rejects non-draft bills with `409 bill_not_draft`, and returns the updated `BillResponse` plus `ETag`.

Barcode lookup returning the existing `404 not_found` response from the exact `/by-barcode/` route is a recoverable Billing state, not a generic fatal error. Product creation and assignment continue through the existing catalog endpoints and permissions. A user without `catalog.write` must not be offered those mutations.

### 6.2 Customer lookup

```http
GET /api/v1/customers/lookup?phone_number=%2B919876543210
Authorization: Bearer <Firebase ID token>
```

- Permission: `billing.complete`.
- Returns `200` with a store-scoped customer or `404 customer_not_found`.
- Never reveals customers belonging to another store.
- Search is exact after E.164 normalization; no partial phone-directory endpoint is introduced.

### 6.3 Store payment profile

```http
GET /api/v1/store-payment-profile
PUT /api/v1/store-payment-profile
If-Match: "<version>"
Idempotency-Key: <uuid>
```

The update body is:

```json
{
  "upi_vpa": "rahulstore@bank",
  "upi_payee_name": "Rahul General Store"
}
```

Read permission is `billing.complete`; update permission is owner-only. The response carries an `ETag` version.

### 6.4 Dynamic UPI payload

The mobile app constructs the QR payload from the versioned payment profile and immutable bill data:

```text
upi://pay?pa=<encoded-vpa>&pn=<encoded-payee-name>&am=<rupees-with-two-decimals>&cu=INR&tr=<bill-specific-reference>&tn=<encoded-bill-label>
```

The bill-specific reference is stable for the open checkout attempt. It is generated locally as `BILL-<bill-number>-<short-random-suffix>` and is included unchanged in the checkout request. The QR is regenerated whenever the active bill total or payment profile changes. QR creation does not call a mutation endpoint.

### 6.5 Atomic checkout

Replace the mobile use of `POST /api/v1/bills/{bill_id}/complete` with:

```http
POST /api/v1/bills/{bill_id}/checkout
Authorization: Bearer <Firebase ID token>
If-Match: "<bill-version>"
Idempotency-Key: <uuid>
Content-Type: application/json
```

Cash request:

```json
{
  "method": "cash",
  "amount_tendered_paise": 150000,
  "customer": null
}
```

UPI request:

```json
{
  "method": "upi",
  "upi_confirmation": "manual",
  "upi_reference": "BILL-24-A7K3",
  "customer": null
}
```

Credit request:

```json
{
  "method": "credit",
  "customer": {
    "phone_number": "+919876543210",
    "display_name": "Ramesh Kumar"
  },
  "credit_due_date": null,
  "note": null
}
```

For Cash or UPI, `customer` may instead contain the same two required customer fields. Supplying only one customer field is invalid.

Successful checkout returns the expanded `BillResponse`, including customer and settlement, with a new `ETag`.

### 6.6 Errors

| HTTP | Code | Meaning and client behavior |
|---|---|---|
| 400 | `invalid_checkout` | Method-specific fields are invalid; retain sheet input and show inline errors |
| 400 | `empty_bill` | Checkout cannot start for an empty bill |
| 400 | `cash_received_too_low` | Cash received is lower than total |
| 400 | `customer_required_for_credit` | Credit lacks valid customer details |
| 409 | `bill_not_draft` | Bill was already completed or cancelled; reload drafts |
| 409 | `idempotency_key_reused` | Same key was used with a different payload; do not retry with that key |
| 409 | `version_conflict` | Bill changed; close checkout, reload it, and require the cashier to review the new total |
| 409 | `insufficient_stock` | Keep the draft and return to the bill with affected product details |
| 422 | standard validation | Highlight the invalid field |
| 503 | `identity_provider_unavailable` | Preserve checkout input and offer retry |

## 7. Transaction and Concurrency Rules

Checkout is one PostgreSQL transaction and preserves the existing lock order:

1. Claim scoped idempotency using method, path, request body, and `If-Match` in the canonical hash.
2. Lock the bill row and load its lines.
3. Confirm the bill is a non-empty draft and its version matches.
4. Normalize and upsert the optional customer within the active store. Serialize same-store phone creation with a transactional advisory lock on `customer:{store_id}:{phone_number}`.
5. Lock product rows in ascending UUID order.
6. Validate all required stock.
7. Deduct stock and append inventory sale ledger entries.
8. Insert exactly one `BillSettlement` satisfying the method invariants.
9. Mark the bill completed and increment its version.
10. Complete the idempotency record and commit.

Any failure rolls back customer changes, settlement insertion, bill completion, and every stock mutation. Concurrent checkout attempts for the same bill can create only one settlement and deduct stock once.

The existing `/complete` operation must not remain as an unguarded path that can bypass settlement creation. Because this is a pre-production coordinated client/backend change, its route is removed after the Flutter client migrates within the same implementation branch.

## 8. Billing Workspace Interaction Contract

### 8.1 Stable layout and active identity

- The workspace hierarchy is active-bill identity, camera, recent-bill switcher, cart, and sticky total/actions.
- The header always shows bill number, optional display name, item count, and connectivity.
- The camera occupies approximately one-third of a typical phone viewport in Scan mode. This ratio is a prototype starting point and must be verified on the target phone.
- If small phones need more cart space, an explicit `Review bill` control may collapse the camera to a status strip. The app must not collapse it unexpectedly or rely on an unlabeled gesture.
- The lower action area keeps item count, total, labeled `Search item`, and `Pay ₹<total>` visible.
- `Cancel bill` is available from overflow and uses specific confirmation naming the bill and number of items.

### 8.2 Scanner state machine

The scanner has explicit states:

| State | Required presentation | Detection behavior |
|---|---|---|
| `ready` | `Scanning into Bill #<number>` | Accept one barcode |
| `looking_up` | Immediate progress treatment | Pause new detections |
| `adding` | Product identified; mutation pending | Pause new detections |
| `added` | Green pulse, product name, resulting quantity, highlighted cart line | Resume after bounded feedback |
| `needs_quantity` | Quantity sheet and active bill identity | Paused |
| `not_found` | Unknown-barcode recovery sheet | Paused |
| `rejected` | Specific recoverable reason and reject feedback | Paused until retry or dismissal |
| `switching_bill` | `Opening Bill #<number>…` and `Scanner paused` | Paused |
| `camera_unavailable` | Bounded recovery panel plus search fallback | Stopped |

Detection produces an immediate visual response but not the final confirmation haptic or sound. Confirmation occurs only after the backend returns the mutated bill. The updated cart row and total are the durable source of truth.

The same normalized barcode remains locked while it is continuously visible. It becomes eligible again only after leaving the frame for the release interval. The visible `+` control is the deterministic alternative for increasing quantity.

### 8.3 Scan-session safety

Every accepted detection captures an immutable `scanSessionId`, `billId`, normalized `barcode`, and `detectedAt`.

- A line mutation always targets the captured `billId`, never whichever bill is active when the response arrives.
- Tapping a different bill immediately pauses detection and invalidates any old session that has not begun mutation.
- If the old mutation was already submitted, it finishes against the old bill and its response updates only that bill in the local store.
- The new bill must load and its chip, header, cart, and total must change together before scanning resumes.
- After switching, announce `Now scanning into Bill #<number>` with a brief haptic.
- A version conflict reloads the affected bill and never silently repeats the scan with a new version.

### 8.4 Known whole product

- A known product with one whole-item selling option adds immediately without a modal.
- The successful response scrolls or reveals the affected cart line, briefly highlights it, and shows the resulting quantity.
- Repeated intentional units may be added by moving the barcode out of frame and rescanning or by tapping `+`.
- A failed add retains the bill and shows the specific stock, version, permission, or network recovery action.

### 8.5 Loose or configurable product

- Identifying a product with multiple selling options or a non-whole quantity pauses the camera and opens the quantity sheet.
- The sheet shows active bill number, product image/name, available stock, selling options, unit price, quantity, precision guidance, and computed line total.
- The default selling option may be preselected; quantity is not invented.
- The primary action reads `Add ₹<line total> to Bill #<number>`.
- Recoverable failures keep the entered option and quantity.
- Success closes the sheet, highlights the added cart line, and resumes scanning.

### 8.6 Unknown barcode and permissions

- Preserve and display the scanned value.
- Users with `catalog.write` receive `Create product`, `Assign to existing product`, `Search item`, and `Scan again`.
- Users without `catalog.write` receive `Ask owner to add product`, `Search item`, and `Scan again`; forbidden actions are not shown as enabled controls.
- Product creation opens with the barcode prefilled. After successful creation, return to the originating bill and offer to add the product.
- Assignment uses the versioned product-update endpoint and must surface duplicate-barcode conflicts inline.

### 8.7 Search fallback

- `Search item` remains labeled and available whenever Billing itself is usable, including camera denial.
- Search supports the backend's current partial name and exact barcode behavior. SKU and out-of-order token matching are deferred until the catalog supports them.
- Results show product name, a locally resolvable image when present or a stable placeholder otherwise, relevant selling price or option, and stock availability. Remote image upload and delivery remain deferred.
- Selecting a simple whole product adds it directly; selecting a loose or configurable product opens the same quantity sheet used by scanning.

### 8.8 Multiple active bills

- Show up to three recent bill chips, followed by `All` and `+`.
- A chip shows bill number and total or `Empty`. The active chip also uses a camera indicator and selected shape; color is not the only signal.
- `All` opens drafts ordered by authoritative backend recency and shows optional display name, bill number, item count, total, last activity, and active state.
- Tapping `+` activates an existing empty draft if one exists; otherwise it creates a server-backed draft and waits for its confirmed number before enabling scanning.
- Optional duplicate display names are allowed because bill number remains visible.
- Completed and cancelled bills leave the active list only after backend success.
- Do not add swipe-to-switch in this milestone.

### 8.9 Camera permission and failure

- Request camera permission in Billing context and explain that it is used to add products.
- After denial, replace the viewfinder with `Allow camera`, `Open settings` when permanently denied, and `Search item`.
- Cart editing, bill switching, search, and checkout remain usable.
- Recheck permission when Billing resumes.
- Torch, tap-to-focus, supported retail barcode formats, and bounded auto-zoom are enabled where the scanner package and device support them.

## 9. Checkout Interaction Contract

### 9.1 Entry

- Replace `Complete bill` with `Pay <formatted total>`.
- Disable checkout while the bill is empty or another mutation is running.
- The active bill remains visible underneath the modal sheet.
- Dismissing checkout returns to the same bill with no changes.

### 9.2 Payment selection

- Show total, bill number, item count, Cash, UPI, and Credit.
- Do not preselect a method.
- Tapping a method immediately opens its method-specific state; do not add a separate Continue button.
- Do not show customer fields or `Add customer` in this state.
- Credit opens its dedicated form and requires customer fields.
- UPI is disabled when the payment profile is missing.

### 9.3 Cash

- Default `Cash received` to the exact total.
- Provide `Exact` and sensible rounded quick amounts calculated from the bill total; never hard-code the mockup values.
- Accept manual integer-rupee input while storing paise exactly.
- Show change live and prevent submission when received is below the total.
- Submit `amount_tendered_paise`; the backend computes and returns authoritative change.
- After success, show `Return <change>` or `Exact cash received` as the dominant content and keep it visible until the cashier taps `Done — next bill`.

### 9.4 UPI

- Show the exact total, dynamic QR, store payee name, stable checkout reference, and `Waiting for payment`.
- Manual confirmation is deliberately explicit: `I have received <total>`.
- Show the warning that confirmation should happen only after the payment appears in the merchant's UPI app or soundbox.
- No success animation occurs before the checkout endpoint succeeds.

### 9.5 Credit

- Phone input comes before name.
- After a valid E.164 phone is entered, perform debounced exact lookup and fill the existing customer name if found.
- Name and phone remain editable before submission.
- Due date and note are optional.
- The primary action reads `Save <total> as credit`.
- The warning and confirmation state use `outstanding`, not `paid`.

### 9.6 Submission and recovery

- Generate one idempotency key per unchanged checkout payload.
- Retain that key across timeouts and network-unavailable retries.
- Generate a new key only after the cashier changes a payload field or receives a definitive non-retryable response.
- Disable all checkout actions while a request is in flight.
- On version conflict, invalidate drafts, close the sheet, reload the bill, and require the cashier to review the new amount.
- On insufficient stock, close checkout and keep the draft selected.
- On other recoverable failures, retain all entered values in the open sheet.

### 9.7 Success and bill continuation

For a paid sale, show amount, method, bill number, item count, optional customer/receipt affordance, `Done — next bill`, `Return to other bills`, and `View completed bill`.

`Done — next bill` creates and selects a fresh draft when no other draft exists; otherwise it selects the most recently active remaining draft. `Return to other bills` opens the draft selector. The completed bill disappears from the draft switcher only after the server response succeeds.

For Credit, use a parallel confirmation state headed `Credit recorded`, display `₹<amount> outstanding`, and offer the same bill-continuation actions.

## 10. Layout and Accessibility

- Use Material 3 modal bottom sheets with safe-area handling and a maximum height that leaves bill context visible when possible.
- When the keyboard opens, fields and the primary action remain reachable through scrolling and inset padding.
- Minimum interactive target is 48 logical pixels.
- Support Android text scaling without clipping the amount, payment choices, warnings, or primary action.
- Provide TalkBack labels for payment methods, selected state, QR purpose, waiting state, amount, change, and submission actions.
- Never communicate paid/outstanding state through color alone; pair color with icon and text.
- Respect reduced-motion settings; status transitions may fade but must not require animation to be understood.
- Format all money from integer paise using the existing Indian currency formatter.

## 11. Authorization, Privacy, and Auditability

- All customer, payment profile, bill, and settlement queries are store-scoped.
- `billing.complete` authorizes checkout, customer exact lookup for checkout, and safe payment-profile reads.
- Owner-only authorization protects UPI payment-profile updates.
- Customer phone numbers must not be written to logs, exception messages, idempotency diagnostics, or analytics.
- Settlement records retain the authenticated `recorded_by_user_id`.
- Inventory ledger entries remain the authoritative stock audit trail and continue to reference the bill.
- Customer deletion is outside scope; foreign keys use `RESTRICT` where deletion would erase sale attribution.

## 12. Compatibility and Migration

- Additive migration creates customers, settlements, and payment profiles, adds nullable `bills.display_name`, and adds the compound draft-recency index required by `store_id`, `status`, `updated_at`, and `id` ordering.
- Existing draft, completed, and cancelled bills remain readable.
- Existing completed bills return `settlement: null` and are labeled `Legacy completion` if displayed.
- No fabricated payment method is assigned to historical bills.
- The Flutter Drift implementation is retained for tests and development parity, but the online backend remains authoritative. Drift schema changes mirror the new domain so repository contract tests continue to work.
- The old mobile `completeBill()` contract is replaced with `checkoutBill(CheckoutRequest)` across remote and Drift repositories.

## 13. Verification Requirements

Backend verification must cover:

- optional draft naming, clearing a name, length validation, version conflict, and rejection for non-drafts;
- draft ordering by `updated_at DESC, id DESC` with stable cursor pagination at equal timestamps;
- line mutation updating recency while bill reads and client-side switching do not;
- store isolation for bill listing, naming, barcode lookup, and product assignment;
- method-specific request validation and database constraints;
- tenant-isolated customer lookup and same-store uniqueness;
- concurrent customer creation with the same phone;
- Cash change calculation;
- UPI reference persistence and manual confirmation;
- Credit customer requirement and outstanding state;
- atomic rollback on insufficient stock or settlement failure;
- concurrent checkout of the same bill;
- idempotent retry returning the original response;
- migration upgrade and model synchronization; and
- removal of the settlement-bypassing completion path.

Flutter verification must cover:

- scanner-state transitions from detection through confirmed add or rejection;
- continuous-frame duplicate suppression and intentional rescan after frame exit;
- immutable scan target when switching bills before and after mutation submission;
- direct whole-product add and retained loose-product quantity input;
- unknown-barcode recovery with and without `catalog.write`;
- recent chips, all-bills ordering, empty-draft reuse, optional naming, and removal after confirmed completion or cancellation;
- camera denial with search, cart editing, bill switching, and checkout still usable;
- checkout entry and dismissal preserving the active bill;
- payment-method switching;
- Cash exact/rounded/manual input and live change;
- UPI configured and unconfigured states;
- customer lookup, creation, validation, and retained input;
- Credit copy and outstanding confirmation;
- retry-key retention after uncertain failure;
- version-conflict and insufficient-stock recovery;
- success continuation with zero, one, and multiple remaining drafts;
- narrow phone, keyboard-open, large-text, and TalkBack semantics; and
- one physical-device flow against the local backend.

## 14. Success Criteria

- A known whole product is added without a modal and confirmed by the updated cart line and total.
- Holding one barcode continuously in frame adds it once; an intentional rescan after frame exit adds it again.
- A loose product cannot be added without a valid selling option and quantity.
- An unknown barcode can be recovered without abandoning or losing the active bill.
- Switching among at least three drafts never redirects an accepted scan into the wrong bill.
- A recent draft is reachable in one tap and any listed draft in no more than two taps.
- Billing remains usable through product search when camera permission is denied.
- A cashier can check out a Cash sale and see correct change without entering customer details.
- Payment selection requires one direct method tap and no redundant Continue action.
- A cashier can display an amount-bound UPI QR and must explicitly confirm receipt before completion.
- A cashier can record Credit only for an identified customer, and the result is visibly outstanding.
- Every newly completed bill has exactly one valid settlement.
- Bill completion, settlement recording, customer association, inventory deduction, and ledger creation either all commit or all roll back.
- Network retries cannot duplicate settlement records or stock deductions.
- Multiple active drafts remain intact and quickly accessible after checkout.
- The implemented screens materially match the approved hierarchy, copy, and states in the linked mockups.

## 15. Recorded Scope Decisions

The following decisions are accepted for this milestone:

1. `Credit` is the user-facing English label for udhaar; localization is deferred.
2. Manual UPI confirmation is acceptable for the MVP despite the possibility of cashier error.
3. Credit collection and repayment are a later milestone; this milestone only records the outstanding sale.
4. Split payments are not required now.
5. Owner-only UPI setup is a necessary supporting surface even though the main scope is Billing.

This approved specification authorizes creation of the implementation plan, not implementation itself.
