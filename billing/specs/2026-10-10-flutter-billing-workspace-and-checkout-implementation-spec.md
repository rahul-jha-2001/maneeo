# Flutter Billing Workspace and Checkout Implementation Specification

> **Status:** Ready for review and implementation planning  
> **Date:** 2026-10-10  
> **Repository:** `unknown` (Flutter mobile app)  
> **Platform:** Android-first Flutter application  
> **Mode:** Operate — repeated, interruption-tolerant counter work

## 1. Authority and Purpose

This specification defines the Flutter implementation required to deliver the approved everyday Billing workspace and settlement flow against the completed backend.

Read these documents as normative inputs:

1. [Billing Workspace, Checkout, and Settlement Design](2026-10-10-billing-checkout-and-settlement-design.md)
2. [Billing Workspace, Scanning, and Multiple-Bill UX Research](../research/2026-10-10-billing-workspace-scanning-and-multiple-bills-ux-research.md)
3. [Mobile POS Checkout UX Research](../research/2026-10-10-mobile-pos-checkout-ux-research.md)
4. [Billing Backend Implementation Specification](2026-10-10-billing-backend-implementation-spec.md)

The linked research-backed mockups are the visual and interaction authority. They establish hierarchy, task sequence, copy, and state emphasis. Material 3 components, real device insets, real app data, and real camera/QR behavior replace illustrative chrome.

The result must let a shopkeeper scan or search products into several server-backed draft bills, switch safely between them, and settle one bill by Cash, manually confirmed UPI, or Credit without losing another customer's bill.

## 2. Product Boundary

### Included

- A focused, full-screen Billing mode with its own compact header.
- Continuous barcode scanning with backend-confirmed success feedback.
- Direct whole-item addition and a retained loose/configurable quantity flow.
- Unknown-barcode recovery that respects catalog permissions.
- Three recent draft shortcuts, an all-bills sheet, draft naming, empty-draft reuse, and safe bill switching.
- Cash checkout with exact tender, useful suggestions, manual input, live change, and an acknowledgement screen.
- UPI checkout with a store payment profile, amount-bound QR, stable reference, explicit manual confirmation, and paid acknowledgement.
- Credit checkout with exact customer lookup, required customer identity, optional due date/note, and outstanding acknowledgement.
- Idempotent uncertain retries, version-conflict recovery, insufficient-stock recovery, and authoritative reloads.
- Drift parity for local tests and cache-shaped development behavior; the backend remains authoritative.
- Widget, controller, repository, accessibility, and physical-device verification.

### Deferred

- Offline billing, queued mutations, conflict merging, or local-first checkout.
- Automatic UPI provider verification or webhook status.
- Split or partial payments, refunds, returns, voids, and credit repayments.
- Discounts, tax calculation, receipt generation/sharing, and WhatsApp ordering.
- Remote product-image upload and download.
- Tablet-specific split-pane optimization; the UI must remain safe on expanded widths but is phone-first.
- Production deployment and cloud configuration.

## 3. Non-Negotiable Product Rules

- The device is expected to be online. Cached data may accelerate rendering but never authorizes an offline mutation.
- PostgreSQL is authoritative for bills, customers, payment profiles, settlements, stock, and ledger entries.
- Every mutation uses the active store and Firebase bearer token supplied by the existing `ApiClient`.
- Money is integer paise. Quantity is integer base units. No floating-point arithmetic enters domain or request objects.
- A scan always targets the bill captured when the scan session accepted it; changing the visible bill cannot redirect an in-flight add.
- Detection feedback is not sale feedback. Success haptic/audio and the green added state happen only after the backend returns the updated bill.
- A bill can be completed only through `POST /api/v1/bills/{bill_id}/checkout`. The removed `/complete` route must not be referenced.
- Checkout never retries a stale version automatically. The cashier must review an authoritative reloaded total.
- One idempotency key represents one unchanged mutation payload and is retained across network-uncertain retries.
- Cash and UPI may omit a customer. Credit requires a customer and is visibly `outstanding`, never `paid`.
- Camera denial affects scanning only. Search, cart editing, draft switching, cancellation, and checkout remain usable.
- Touch targets are at least 48 logical pixels. State is never communicated through color alone.

## 4. Existing Baseline and Required Migration

The current Flutter app already has Firebase-backed sessions, store permissions, remote product and billing repositories, barcode scanning, loose quantities, bill line editing, idempotency-key retention, and version-conflict invalidation.

The current Billing implementation must be migrated because it:

- calls the removed `POST /api/v1/bills/{bill_id}/complete` route;
- models no customer, settlement, payment profile, or bill display name;
- loads drafts without authoritative recency sorting or pagination metadata;
- presents bills in a number-only dropdown;
- passes a build-captured `Bill` into scan handling instead of an immutable scan-session target;
- emits camera haptic/audio on detection before an add succeeds;
- reduces an unknown barcode to a snackbar;
- combines workspace orchestration, cart UI, scanner handling, mutations, and checkout in one large page; and
- exposes cancellation beside the primary completion action.

This milestone replaces those behaviors without changing authentication or store onboarding.

## 5. Architecture

Use the existing feature-first structure and Riverpod without code generation. Split the feature into focused units:

| Unit | Responsibility |
|---|---|
| `domain/bill.dart` | Bill, line, customer, settlement, checkout request/result models |
| `domain/upi_payment.dart` | Deterministic UPI reference and `upi://pay` payload creation |
| `data/billing_repository.dart` | Draft, rename, line mutation, cancellation, and checkout contract |
| `data/customer_repository.dart` | Exact store-scoped customer lookup contract |
| `data/payment_profile_repository.dart` | Payment-profile read/update contract |
| `data/remote_*` | Exact backend mapping and request construction |
| `application/billing_workspace_controller.dart` | Draft collection, active bill, scan session, switching, and mutation coordination |
| `application/checkout_controller.dart` | Checkout state machine, payload identity, retries, and recovery |
| `presentation/billing_page.dart` | Route/surface composition only |
| `presentation/workspace/*` | Header, scanner panel, bill chips, cart, all-bills, unknown-barcode recovery |
| `presentation/checkout/*` | Selection, Cash, UPI, Credit, success, and payment-profile setup states |

The page renders controller state and forwards user intents. Repositories know HTTP/Drift. Controllers know domain state and recovery policy. Widgets do not create HTTP payloads or own retry identity.

## 6. Domain Contract

### 6.1 Bills and pagination

Extend `Bill` with:

```dart
final String? displayName;
final Customer? customer;
final BillSettlement? settlement;
```

Retain server `total_paise` as `serverTotalPaise` when mapping a completed bill. Draft display totals may be derived from immutable line snapshots, but response validation must assert that the completed settlement amount equals the server total.

Draft listing returns:

```dart
final class BillPage {
  const BillPage({required this.items, this.nextCursor});
  final List<Bill> items;
  final String? nextCursor;
}
```

The first page uses `status=draft`, `sort=updated_at_desc`, `limit=50`. Additional pages pass the opaque cursor unchanged. Client code never decodes or manufactures it.

### 6.2 Customer

```dart
final class Customer {
  const Customer({
    required this.id,
    required this.phoneNumber,
    required this.displayName,
  });

  final String id;
  final String phoneNumber;
  final String displayName;
}
```

The UI accepts an Indian ten-digit mobile number or a complete `+91` E.164 number. A domain helper removes spaces/hyphens, converts ten digits to `+91<digits>`, and rejects every other shape before lookup or checkout. The backend remains authoritative for final normalization.

### 6.3 Settlement

```dart
enum SettlementMethod { cash, upi, credit }
enum SettlementStatus { paid, outstanding }

final class BillSettlement {
  const BillSettlement({
    required this.id,
    required this.method,
    required this.status,
    required this.amountDuePaise,
    required this.amountTenderedPaise,
    required this.changeDuePaise,
    required this.recordedByUserId,
    required this.createdAt,
    this.customerId,
    this.upiConfirmation,
    this.upiReference,
    this.creditDueDate,
    this.note,
  });
}
```

Unknown method or status strings are mapping failures, not defaults. Historical completed bills may have `settlement == null`; new checkout responses may not.

### 6.4 Checkout requests

Use a sealed request hierarchy whose canonical fields define retry identity:

```dart
sealed class CheckoutRequest {
  const CheckoutRequest();
  Map<String, Object?> toJson();
  String get canonicalIdentity;
}

final class CashCheckoutRequest extends CheckoutRequest {
  final int amountTenderedPaise;
  final CustomerInput? customer;
}

final class UpiCheckoutRequest extends CheckoutRequest {
  final String upiReference;
  final CustomerInput? customer;
}

final class CreditCheckoutRequest extends CheckoutRequest {
  final CustomerInput customer;
  final DateTime? creditDueDate;
  final String? note;
}
```

`canonicalIdentity` is stable for semantically identical input. It includes bill ID and version at the controller boundary. Trimmed strings, normalized phone, ISO date, and integer paise are used before identity generation.

### 6.5 Payment profile

```dart
final class StorePaymentProfile {
  const StorePaymentProfile({
    required this.version,
    this.upiVpa,
    this.upiPayeeName,
  });

  bool get isConfigured =>
      upiVpa?.isNotEmpty == true && upiPayeeName?.isNotEmpty == true;
}
```

Both UPI values are present or absent. Only the owner may update them. A cashier with `billing.complete` may read them.

## 7. Repository Contract

The public repository signatures are:

```dart
abstract interface class BillingRepository {
  Future<BillPage> listDrafts({int limit = 50, String? cursor});
  Future<Bill?> getById(String billId);
  Future<Bill> createDraft({required String idempotencyKey});
  Future<Bill> renameDraft({
    required String billId,
    required int billVersion,
    required String? displayName,
    required String idempotencyKey,
  });
  Future<Bill> addLine(AddBillLine input, {
    required int billVersion,
    required String idempotencyKey,
  });
  Future<Bill> updateLineQuantity({
    required String billId,
    required int billVersion,
    required String lineId,
    required int baseQuantity,
    required String idempotencyKey,
  });
  Future<Bill> removeLine({
    required String billId,
    required int billVersion,
    required String lineId,
    required String idempotencyKey,
  });
  Future<Bill> cancelDraft({
    required String billId,
    required int billVersion,
    required String idempotencyKey,
  });
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  });
}
```

`CustomerRepository.lookupByPhone(String e164Phone)` returns `Customer?`; backend `404 customer_not_found` maps to `null`, while other 404s remain errors.

`PaymentProfileRepository.getProfile()` returns the unconfigured version-zero model when the backend does. `updateProfile(...)` requires explicit version and idempotency key.

Remote implementations must send `If-Match` and `Idempotency-Key` exactly once and must not retry version conflicts. The existing token-refresh retry remains inside `ApiClient` and reuses the original mutation headers/body.

## 8. Workspace State and Scan Safety

### 8.1 Workspace state

`BillingWorkspaceState` owns:

- ordered drafts and `nextCursor`;
- `activeBillId`;
- loading, refreshing, and pagination flags;
- one mutation-in-flight descriptor;
- `ScannerStatus` and current scan session;
- last confirmed added line/product for bounded highlight;
- camera availability; and
- a recoverable workspace message.

The active draft is selected in this order:

1. previously selected bill if it still exists;
2. most recent remaining draft;
3. an existing empty draft when the user requests `+`;
4. a newly created server draft when no reusable empty draft exists.

### 8.2 Scan session

```dart
final class ScanSession {
  const ScanSession({
    required this.id,
    required this.billId,
    required this.billVersion,
    required this.barcode,
    required this.detectedAt,
    required this.generation,
  });
}
```

The controller increments `generation` whenever the active bill changes, Billing loses foreground, a modal/sheet opens, or the scanner is reset. A detection is accepted only in `ready`. Lookup and add use the captured bill ID/version.

If switching occurs before mutation submission, the old session is discarded. If submission already began, it completes against its captured bill and updates that draft only. Scanning resumes only after the new bill is loaded and its header, chip, cart, and total represent one consistent bill.

Scanner states are `ready`, `lookingUp`, `adding`, `added`, `needsQuantity`, `notFound`, `rejected`, `switchingBill`, `cameraUnavailable`, and `paused`.

### 8.3 Detection and confirmation feedback

- Detection: visible scan-frame response only; no success sound/haptic.
- Confirmed add: one light haptic, optional system click, green text/icon state, affected line highlight, updated quantity, and updated total.
- Rejection: error/warning icon and readable action; no success cues.
- The same continuously visible normalized barcode remains locked until it leaves the frame for the gate's release interval.

## 9. Billing Workspace UI

### 9.1 Focused shell

When Billing is active, the ordinary app bar and bottom navigation are hidden. Billing renders its own compact Material header containing store context, active bill identity, connectivity status, and overflow. A labeled workspace/menu affordance provides Inventory, Users, store switching, and sign-out according to permission. Android Back dismisses the topmost sheet/dialog first; from the root Billing surface it returns to the previous permitted workspace when one exists.

### 9.2 Stable hierarchy

From top to bottom:

1. compact Billing header and active bill identity;
2. camera panel, approximately one-third of a typical phone viewport;
3. up to three recent bill chips plus `All` and `+`;
4. cart list with direct quantity controls;
5. sticky item count, total, `Search item`, and `Pay <total>`.

The camera may be explicitly collapsed with a labeled `Review bill`/`Resume scanning` control. It never collapses automatically.

### 9.3 Draft controls

- Each recent chip shows `#number`, optional name when space allows, and total or `Empty`.
- The active chip has selected shape, label semantics, and camera indicator; not color alone.
- `All` opens a tall sheet ordered by server recency with name, number, items, total, updated time, and active marker.
- Bill rename is available from the active bill overflow and the all-bills sheet.
- `Cancel bill` is overflow-only and confirms bill number and item count.
- The `+` action reuses the most recent empty draft before creating another.

### 9.4 Product entry

- Known whole product: submit immediately to the captured bill.
- Loose/configurable product: open the existing quantity interaction, extended with bill identity, stock, computed price, and retained input on recoverable failure.
- Unknown barcode: preserve the scanned value and open a recovery sheet.
- With `catalog.write`: offer `Create product`, `Assign to existing product`, `Search item`, and `Scan again`.
- Without `catalog.write`: offer `Ask owner to add product`, `Search item`, and `Scan again`.
- Search remains visible and uses the same add path as scanning.

## 10. Checkout State Machine

`CheckoutState` is one of:

- `closed`;
- `selectingMethod`;
- `cashEditing`;
- `upiWaiting`;
- `creditEditing`;
- `submitting` with the prior editable state retained;
- `paidSuccess`;
- `creditSuccess`; or
- `recoverableFailure` with prior input retained.

Opening checkout snapshots bill ID, bill number, version, total, and item count. It performs no mutation. Any line mutation or authoritative bill replacement closes checkout and requires reopening.

### 10.1 Selection

- Show bill number, item count, and dominant total.
- Stable order: Cash, UPI, Credit.
- No method is preselected and there is no redundant Continue button.
- UPI profile loads when checkout opens. UPI remains visible but disabled as `UPI setup required` when unconfigured.
- Owners may open a compact setup sheet; staff see `Ask the owner to set up UPI`.

### 10.2 Cash

- Exact total is prefilled.
- Suggested tender amounts are calculated from Indian denominations/round amounts above the total and deduplicated.
- Manual entry is interpreted as rupees and converted exactly to paise.
- Live change cannot be negative; submission stays disabled below total.
- Successful backend response supplies authoritative change.
- Success remains until acknowledgement and reads `Return <amount>` or `Exact cash received`.

### 10.3 UPI

Create a stable reference such as `BILL-<bill-number>-<six-uppercase-alphanumeric>` when entering UPI. Keep it unchanged while bill ID, version, total, and payment profile remain unchanged.

Build the QR with `Uri` query encoding:

```text
upi://pay?pa=<vpa>&pn=<payee>&am=<rupees.2dp>&cu=INR&tr=<reference>&tn=Bill%20<number>
```

Render using `qr_flutter: ^4.1.0`. QR generation is local and performs no mutation. Display total, merchant, reference, `Waiting for payment`, and the warning to verify the merchant UPI app or soundbox. Only `I have received <total>` calls checkout with `upi_confirmation: manual`.

### 10.4 Credit

- Phone appears first; ten Indian digits normalize to E.164.
- Debounce exact customer lookup by 300 ms after valid input.
- A found customer fills the name but remains editable.
- A missing customer is not an error; checkout creates it atomically.
- Due date and note are optional; due date cannot precede today in `Asia/Kolkata` as represented by the device date selector, with backend validation authoritative.
- Primary action is `Save <total> as credit`.
- Success reads `Credit recorded` and `<amount> outstanding for <name>`.

### 10.5 Retry identity and recovery

The controller maps `billId + billVersion + canonical request` to one UUID key.

- Preserve the key after timeout, socket failure, or 503.
- Clear it after success or a definitive validation/business response.
- Changing tender, customer, reference, due date, or note creates a new identity/key.
- Disable all controls while submission is in flight.
- `version_conflict`: close checkout, reload the affected bill and drafts, select it if still a draft, and show `Bill changed. Review the new total.`
- `bill_not_draft`: close checkout and reload drafts.
- `insufficient_stock`: close checkout, retain the draft, reload it, and show the backend detail.
- `cash_received_too_low`, `invalid_checkout`, validation errors: retain the method state and show inline feedback.
- uncertain network/503: retain input and present `Retry` using the same key.

## 11. Success Continuation

After paid Cash/UPI checkout, show method, amount, bill number, and item count. After Credit, show the outstanding amount and customer.

Actions:

- `Done — next bill`: select the most recent remaining draft; create and select a new draft only if none remains.
- `Other bills`: open the all-bills sheet.
- `View sale`: show the returned immutable completed-bill summary; detailed sales history remains deferred.
- `Add customer / receipt` may be displayed for paid sales as a disabled/deferred affordance only if explicitly labeled unavailable; otherwise omit it until receipt work begins.

The completed bill leaves draft navigation only after checkout succeeds.

## 12. Drift Parity and Cache Semantics

Upgrade the Drift schema from version 2 to version 3:

- add nullable `Bills.displayName` and integer `Bills.version`;
- add `Customers`;
- add `BillSettlements` with one row per bill;
- add `StorePaymentProfiles`;
- retain historical completed bills with no settlement;
- implement Drift checkout atomically for repository contract tests; and
- remove `completeBill()` from the repository interface.

Drift is not an offline authority. Production providers continue to use remote repositories. No code may silently fall back to Drift when the network is unavailable.

## 13. Permissions, Privacy, and Logging

- `billing.read`: view drafts and the Billing workspace.
- `billing.create`/`billing.update`: create/rename drafts and mutate lines as provided by current membership permissions.
- `billing.cancel`: expose cancellation.
- `billing.complete`: expose checkout, exact customer lookup, and safe payment-profile read.
- `catalog.write`: expose unknown-barcode create/assignment actions.
- owner/store-manage: expose UPI payment-profile update.

Phone numbers, checkout bodies, UPI references, and customer names must not be placed in logs, snackbar diagnostics, analytics, or raw exception text. User-facing errors use mapped domain copy.

## 14. Accessibility, Layout, and Motion

- Material 3 components and Android navigation behavior are mandatory.
- All actionable controls have a minimum 48×48 dp target; primary payment actions are at least 56 dp high where space permits.
- Apply system, status, navigation, cutout, and IME insets.
- Checkout sheets are scroll-controlled; the focused field and primary action remain reachable above the keyboard.
- Support font scale 1.3 without clipped totals, method labels, status text, or actions.
- Provide TalkBack labels for active bill, scanner state, selected bill, totals, tender, change, QR purpose, waiting/manual confirmation, paid, and outstanding.
- Use tabular numerals for money values when the theme supports it.
- Use restrained Material color roles: green only for confirmed paid/success, amber for outstanding/pending, red for destructive/error. Pair each with text and icon.
- Motion communicates state in 150–250 ms and respects Android reduced-motion settings. No decorative entrance sequence is permitted.

## 15. Verification Contract

### Automated

Repository tests must cover JSON mapping, recency cursor pass-through, rename, all checkout payloads, ETags/versions, customer-not-found mapping, payment profile, and removal of `/complete`.

Controller tests must cover scan-session targeting, bill-switch invalidation, submitted-old-bill completion, empty-draft reuse, state transitions, mutation locking, retry-key retention/reset, and checkout recovery.

Widget tests must cover the approved workspace and checkout states, permission-aware unknown barcode actions, camera denial fallback, Cash/UPI/Credit flows, large text, keyboard insets, and semantics.

The final automated gate is:

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

### Physical Android device

Run the release-representative debug build against the local backend and configured Firebase project on the available Motorola moto g31. Verify:

1. sign in and select the store;
2. start or reuse three bills and name one;
3. scan a known whole item;
4. scan a loose item and enter quantity;
5. recover an unknown barcode;
6. switch bills while the scanner is active and confirm no cross-target add;
7. deny camera and complete a search-based add;
8. complete Cash with change;
9. display an amount-bound UPI QR and manually confirm;
10. create or find a customer and save Credit;
11. simulate a network-uncertain retry without duplicate completion; and
12. confirm completed bills disappear while untouched drafts remain.

Capture screenshots for ready-to-scan, added confirmation, all bills, payment selection, Cash result, UPI waiting, and Credit result at normal font scale, plus one checkout screen at 1.3 font scale.

## 16. Acceptance Criteria

- The client contains no call to `/api/v1/bills/{id}/complete`.
- A known whole product reaches the intended bill without a modal and receives success feedback only after backend confirmation.
- Switching bills cannot redirect a scan or mutation to another draft.
- Three recent bills are one tap away; any loaded draft is at most two taps away.
- Unknown barcodes and camera denial have usable recovery paths.
- Checkout selection requires one method tap and does not mutate on open/dismiss.
- Cash produces exact authoritative change and keeps it visible until acknowledged.
- UPI QR contains the configured VPA, exact amount, merchant name, currency, and stable transaction reference; displaying it never completes the bill.
- Credit cannot submit without a valid customer and always displays outstanding status.
- Network-uncertain retries reuse the same request identity and cannot duplicate stock or settlement.
- Version conflicts force authoritative reload and review rather than automatic resubmission.
- Remaining drafts survive checkout and the next working bill is selected predictably.
- Automated gates pass and the complete flow is demonstrated on the physical Android device.

