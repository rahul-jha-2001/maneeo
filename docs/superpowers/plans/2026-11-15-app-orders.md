# App Orders Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The shop sees WhatsApp orders in the Android app and takes each one from placed to paid: accept or decline, pack, hand over, take payment, and gets a push for every new order.

**Architecture:** A new feature folder `store/app/lib/features/orders/` in the existing layers (domain, data, application, presentation). `RemoteOrdersRepository` talks to the existing `/api/v1/orders` API through `ApiClient`. Riverpod `Notifier`s hold list and detail state. Packing reuses the barcode scanner and `ProductMatchRepository`. The counter warning reads `committed_base_quantity`, which sync already sends, from a new drift column. Push uses `firebase_messaging` and the backend token endpoints from the orders-push plan.

**Tech Stack:** Flutter 3.47 (`.tooling/flutter/bin/flutter`), Dart, Riverpod 3, Drift, http, firebase_messaging (new), flutter_test.

**Spec:** `docs/superpowers/specs/2026-11-15-whatsapp-orders-remaining-spec.md`, Part B (B1–B6).

**Depends on:** `docs/superpowers/plans/2026-11-15-orders-push-backend.md` merged (Task 7 calls its endpoints; Task 2 relies on `orders.read`).

## Global Constraints

- **Implementers:** before reading raw source, run `graphify query "<question>"`, `graphify explain "<symbol>"` or `graphify path "<A>" "<B>"` from the repo root (see `AGENTS.md`). Copy an existing feature's patterns (`features/customers`, `features/billing`) rather than inventing new ones. Load `superpowers:test-driven-development` before the first task and `superpowers:verification-before-completion` before claiming a task done.
- Android only. Ignore iOS (Podfile, deployment target, parity).
- Never push, never stash, never switch to `main`. Branch: `feat/app-orders` from `main`.
- Commands, from the repo root (check `free -h` first):
  - tests: `.tooling/flutter/bin/flutter test store/app/test/<path>` (whole suite: `cd app && ../.tooling/flutter/bin/flutter test`)
  - `cd app && ../.tooling/flutter/bin/flutter analyze` and `../.tooling/flutter/bin/dart format --set-exit-if-changed lib test`: clean
  - after ARB or drift table changes: `cd app && ../.tooling/flutter/bin/flutter gen-l10n` and `../.tooling/flutter/bin/dart run build_runner build --delete-conflicting-outputs`
- Every user-visible string is in `app_en.arb`, `app_hi.arb` and `app_or.arb` (keys prefixed `orders`). Hindi and Odia text may start as the English text when unsure, with a `@key` description saying so; never leave a key missing in one file.
- Money is shown with the existing helper in `lib/core/models/money.dart`; amounts with the existing quantity formatting in `lib/core/models/quantity.dart`.
- Every action request sends `If-Match` (the order's `version`) and an `Idempotency-Key` (`Uuid().v4()`), generated once per user action and reused if that same action is retried.
- Repository tests use `MockClient` with a real `ApiClient`, as `test/features/billing/data/remote_checkout_support_test.dart` does. Widget tests override providers with fakes.
- Every commit message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- After the last task: `graphify update .` from the repo root.

## API facts (backend, already built)

- `GET /api/v1/orders?status=…&status=…&limit=50&cursor=…` → `{items: [OrderSummary], next_cursor}`, oldest first.
- `GET /api/v1/orders/{id}` → `OrderResponse` (fields in `store/backend/src/orders/schemas.py`): id, number, status, fulfilment, delivery_address, payment_method, customer {id, phone_number, display_name}, placed_total_paise, bill_id, bill_total_paise, status_reason, version, created_at, updated_at, lines [id, product_id, product_name, selling_option_id, selling_option_label, selling_option_kind, product_base_unit, base_units_per_input_unit, base_quantity, unit_price_paise, priced_base_quantity, line_total_paise, packed_base_quantity, confirmed_by, available_base_quantity], events [from_status, to_status, action, actor_user_id, remark, created_at], shortages [product_id, product_name, required, available].
- `POST /api/v1/orders/{id}/accept` · `/decline` `{remark}` · `/cancel` `{remark}` · `/pack` `{lines: [{order_line_id, packed_base_quantity, confirmed_by}]}` · `/hand-over` · `/pay` `{method: "cash", amount_tendered_paise}` or `{method: "upi", upi_reference}` · `/return` `{remark}`. Each returns `OrderResponse`.
- Transitions (`store/backend/src/orders/states.py`): placed → accept/decline/cancel; accepted → pack/cancel; packed → hand_over/return; out_for_delivery and ready_for_pickup → pay/return. Pack needs `orders.pack`; every other action `orders.manage`; reads `orders.read`.
- `version_conflict` already maps to `VersionConflictException` in `ApiClient`.

## Review Focus

1. **Double tap on Accept** (or a retry after a timeout): one request key, so the backend applies it once (Task 3 test `test_retry_reuses_the_idempotency_key`).
2. **Someone else changed the order** (version conflict): the detail reloads and says "Order badal gaya, dobara dekhiye"; no stale buttons remain (Task 3 test).
3. **A loose item packed heavier than ordered:** allowed; a pack line packed above the ordered count: refused in the UI (Task 4 tests).
4. **Cash tendered below the bill total:** Paid stays disabled (Task 5 test).
5. **Permission-limited staff:** a cashier without `orders.manage` sees no Accept; an inventory user sees no Orders card (Task 2 and Task 3 tests).

---

## File structure

| File | Responsibility |
|---|---|
| `store/app/lib/features/orders/domain/order.dart` | `OrderStatus`, `OrderSummary`, `Order`, `OrderLine`, `OrderEvent`, `Shortage`, JSON parsing |
| `store/app/lib/features/orders/domain/order_actions.dart` | which actions a status and permission set allow |
| `store/app/lib/features/orders/data/orders_repository.dart` | `OrdersRepository` interface |
| `store/app/lib/features/orders/data/remote_orders_repository.dart` | HTTP implementation |
| `store/app/lib/features/orders/application/order_list_controller.dart` | list state, tabs, paging, refresh |
| `store/app/lib/features/orders/application/order_detail_controller.dart` | detail state, actions, conflict reload |
| `store/app/lib/features/orders/application/packing_controller.dart` | per-line confirmation state |
| `store/app/lib/features/orders/presentation/orders_page.dart` | workspace with Waiting / Done tabs |
| `store/app/lib/features/orders/presentation/order_detail_page.dart` | detail and action buttons |
| `store/app/lib/features/orders/presentation/packing_page.dart` | packing screen |
| `store/app/lib/features/orders/presentation/payment_sheet.dart` | cash / UPI |
| `store/app/lib/features/orders/presentation/order_labels.dart` | status and fulfilment labels |
| `store/app/lib/features/push/` | token registration and opening an order from a push |
| `store/app/lib/core/providers/repository_providers.dart` | `ordersRepositoryProvider` |
| `store/app/lib/features/home/presentation/home_page.dart`, `store/app/lib/app.dart` | Orders card and wiring |
| `store/app/lib/core/database/app_database.dart`, sync and billing files | committed stock and the counter warning |

---

### Task 1: Order models and repository

**Files:**
- Create: `store/app/lib/features/orders/domain/order.dart`, `store/app/lib/features/orders/data/orders_repository.dart`, `store/app/lib/features/orders/data/remote_orders_repository.dart`
- Modify: `store/app/lib/core/providers/repository_providers.dart`
- Test: `store/app/test/features/orders/domain/order_test.dart`, `store/app/test/features/orders/data/remote_orders_repository_test.dart`

**Interfaces:**
- Produces:
  ```dart
  enum OrderStatus { placed, accepted, declined, cancelled, packed, outForDelivery, readyForPickup, completed, returned }
  // fromWire("out_for_delivery") etc.; an unknown wire value throws FormatException

  class OrderSummary { String id; int number; OrderStatus status; String fulfilment; String customerName; String customerPhone;
                       int placedTotalPaise; int? billTotalPaise; int version; DateTime createdAt; int lineCount;
                       int get shownTotalPaise; /* bill total when set, else placed */ factory OrderSummary.fromJson(Map<String, dynamic>); }
  class Order { /* every OrderResponse field above, camelCase */ factory Order.fromJson(Map<String, dynamic>); }
  class OrderLine { /* every line field */ bool get isMeasured; /* selling_option_kind == "measured" */ }
  class OrderEvent { ... }  class Shortage { ... }
  class OrderPage { List<OrderSummary> items; String? nextCursor; }
  class PackLineInput { String orderLineId; int packedBaseQuantity; String? confirmedBy; } // "scan" | "photo" | "manual" | null
  sealed class Payment {}  class CashPayment extends Payment { int amountTenderedPaise; }  class UpiPayment extends Payment { String reference; }

  abstract interface class OrdersRepository {
    Future<OrderPage> list({required List<OrderStatus> statuses, String? cursor});
    Future<Order> get(String id);
    Future<Order> accept(Order order, {required String idempotencyKey});
    Future<Order> decline(Order order, String remark, {required String idempotencyKey});
    Future<Order> cancel(Order order, String remark, {required String idempotencyKey});
    Future<Order> pack(Order order, List<PackLineInput> lines, {required String idempotencyKey});
    Future<Order> handOver(Order order, {required String idempotencyKey});
    Future<Order> pay(Order order, Payment payment, {required String idempotencyKey});
    Future<Order> returnOrder(Order order, String remark, {required String idempotencyKey});
  }
  final ordersRepositoryProvider = Provider<OrdersRepository>(...);  // RemoteOrdersRepository(apiClient: ref.watch(apiClientProvider))
  ```
- Customer name: `customer.display_name` when not empty, else the phone.
- Action methods send `ifMatch: order.version` and the given key through `ApiClient.post`.

- [ ] **Step 1: Write the failing tests**

```dart
test('parses an order with lines, events and shortages', ...);       // fixture JSON copied from OrderResponse fields
test('status wire values map both ways', ...);                       // all 9; "out_for_delivery" ↔ outForDelivery
test('shown total is the bill total when there is one', ...);
test('list sends every status and the cursor', ...);                 // query status=placed&status=accepted&cursor=c1
test('accept posts with If-Match and Idempotency-Key', ...);         // headers If-Match "3", Idempotency-Key "k1"
test('pack sends one entry per line', ...);                          // body lines[0] == {order_line_id, packed_base_quantity, confirmed_by}
test('pay sends cash and upi bodies', ...);
test('version_conflict surfaces as VersionConflictException', ...);
```

- [ ] **Step 2:** Run both test files. Expected: FAIL (files do not exist).
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run them, `flutter analyze`, `dart format --set-exit-if-changed`. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `feat(app): order models and repository`.

---

### Task 2: Orders workspace (list)

**Files:**
- Create: `store/app/lib/features/orders/application/order_list_controller.dart`, `store/app/lib/features/orders/presentation/orders_page.dart`, `store/app/lib/features/orders/presentation/order_labels.dart`
- Modify: `store/app/lib/features/home/presentation/home_page.dart` (card `homeOrdersCardKey`, `onOpenOrders`, shown with `selectedStore.can('orders.read')`, placed first after Billing), `store/app/lib/app.dart` (`onOpenOrders: () => _openWorkspace(..., workspace: const OrdersPage(), permission: 'orders.read', ...)`), the three ARB files; a home illustration (reuse `assets/illustrations/home/home_bills.png` if no new asset is provided)
- Test: `store/app/test/features/orders/application/order_list_controller_test.dart`, `store/app/test/features/orders/presentation/orders_page_test.dart`, `store/app/test/features/home/...` (the existing home test file: card visibility)

**Interfaces:**
- Consumes: `OrdersRepository`, `OrderSummary`, `OrderStatus` (Task 1).
- Produces:
  ```dart
  enum OrdersTab { waiting, done }
  const waitingStatuses = [placed, accepted, packed, outForDelivery, readyForPickup];
  const doneStatuses = [completed, declined, cancelled, returned];
  class OrderListState { OrdersTab tab; List<OrderSummary> items; String? nextCursor; bool loading; Object? error; }
  class OrderListController extends Notifier<OrderListState> {
    Future<void> load(); Future<void> refresh(); Future<void> loadMore(); void selectTab(OrdersTab tab);
  }
  final orderListControllerProvider = NotifierProvider<OrderListController, OrderListState>(...); // rebuilds on selectedStoreIdProvider
  String orderStatusLabel(BuildContext, OrderStatus); String fulfilmentLabel(BuildContext, String);
  String orderAge(DateTime createdAt, DateTime now); // "Abhi", "12 min", "3 ghante", "2 din" (ARB plurals)
  ```
- Row: `#number`, customer name, fulfilment label, shown total, status label, age. Tap opens `OrderDetailPage(orderId:)` (Task 3; until then a placeholder route is fine only inside this task's branch history, not at the end of Task 3).
- Empty Waiting tab: `ordersEmptyWaiting` ("Abhi koi order nahi").

- [ ] **Step 1: Write the failing tests**

```dart
test('waiting tab asks for the five open statuses', ...);
test('done tab asks for the four closed statuses', ...);
test('loadMore appends the next page and stops when there is no cursor', ...);
test('a failed load keeps the old items and sets error', ...);
testWidgets('rows show number, customer, fulfilment, total and status', ...);
testWidgets('pull to refresh reloads', ...);
testWidgets('home shows the Orders card only with orders.read', ...);   // inventory member: no card
test('orderAge buckets', ...);   // 30 s → Abhi; 12 min; 3 h; 2 days
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement, add ARB keys in all three files, run `gen-l10n`.
- [ ] **Step 4:** Run the new tests and the existing home tests, analyze, format. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `feat(app): orders workspace`.

---

### Task 3: Order detail and actions

**Files:**
- Create: `store/app/lib/features/orders/domain/order_actions.dart`, `store/app/lib/features/orders/application/order_detail_controller.dart`, `store/app/lib/features/orders/presentation/order_detail_page.dart`
- Modify: `orders_page.dart` (open detail), ARB files
- Test: `store/app/test/features/orders/domain/order_actions_test.dart`, `store/app/test/features/orders/application/order_detail_controller_test.dart`, `store/app/test/features/orders/presentation/order_detail_page_test.dart`

**Interfaces:**
- Consumes: Task 1 repository; `StoreMembershipSummary.can` (`lib/features/auth/domain/auth_models.dart`).
- Produces:
  ```dart
  enum OrderAction { accept, decline, cancel, pack, handOver, pay, returnOrder }
  List<OrderAction> allowedActions(Order order, bool Function(String permission) can);
  // exactly the transition table in "API facts"; pack needs can('orders.pack'), others can('orders.manage')

  class OrderDetailState { Order? order; bool busy; Object? error; String? notice; }
  class OrderDetailController extends Notifier<OrderDetailState> // one per order: NotifierProvider.family<OrderDetailController, OrderDetailState, String>(OrderDetailController.new), orderId passed to the constructor
    Future<void> load();
    Future<void> run(OrderAction action, {String? remark, List<PackLineInput>? lines, Payment? payment});
  ```
- `run` keeps one idempotency key per (action, order version) in memory and reuses it when the same action is retried after a failure. On `VersionConflictException` it reloads and sets `notice` to `ordersChangedReload` ("Order badal gaya, dobara dekhiye"). On success it replaces the order and tells `OrderListController` to refresh.
- Decline, Cancel and Returned open a reason dialog: text field, 1–500 characters after trim, Save disabled otherwise.
- Accept with non-empty `shortages` first asks `ordersAcceptShortConfirm` ("Kuch saman kam hai. Phir bhi accept karein?").
- Hand over button label: `ordersOutForDelivery` for delivery, `ordersReadyForPickup` for pickup.
- Pack opens `PackingPage` (Task 4) and Paid opens `PaymentSheet` (Task 5); until those tasks land, the buttons are hidden.
- Detail shows: header (#number, status, age), customer name and phone (tap to call is out of scope), fulfilment and address, lines (name, option label, amount, line total; packed amount when set), totals, shortages ("{product}: {available} of {required} available"), events newest first with remark.

- [ ] **Step 1: Write the failing tests**

```dart
test('allowed actions per status and permission', ...);          // every row of the transition table; cashier without orders.pack has no pack
test('accept replaces the order and refreshes the list', ...);
test('test_retry_reuses_the_idempotency_key', ...);               // first accept throws a network error, second call sends the same key
test('version conflict reloads and sets the notice', ...);
testWidgets('placed order shows Accept, Decline and Cancel for a manager', ...);
testWidgets('no action buttons without orders.manage', ...);
testWidgets('decline needs a reason', ...);                       // Save disabled for "   "
testWidgets('accept with shortages asks first', ...);
testWidgets('hand over label depends on fulfilment', ...);
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run, analyze, format. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `feat(app): order detail with accept, decline, cancel, hand over and return`.

---

### Task 4: Packing

**Files:**
- Create: `store/app/lib/features/orders/application/packing_controller.dart`, `store/app/lib/features/orders/presentation/packing_page.dart`
- Modify: `order_detail_page.dart` (Pack button opens it), ARB files
- Test: `store/app/test/features/orders/application/packing_controller_test.dart`, `store/app/test/features/orders/presentation/packing_page_test.dart`

**Interfaces:**
- Consumes: `Order`, `OrderLine`, `PackLineInput` (Task 1); `OrderDetailController.run(OrderAction.pack, lines: ...)` (Task 3); `BarcodeScannerView` (`lib/features/scanner/presentation/barcode_scanner_view.dart`); `ProductMatchRepository.match(Uint8List jpegBytes)` and its provider (`lib/features/suggestions/`); the local catalogue's barcode-to-product lookup (find with `graphify query "look up a product by barcode in the local catalogue"`).
- Produces:
  ```dart
  enum LineCheck { pending, confirmed, unavailable }
  class PackLineState { OrderLine line; LineCheck check; int packedBaseQuantity; String? confirmedBy; }
  class PackingController extends Notifier<List<PackLineState>> // NotifierProvider.family keyed by orderId, seeded from the Order
    void confirmManual(String lineId);
    Future<bool> confirmByBarcode(String barcode);   // true when the barcode's product is a pending line's product; that line becomes confirmed, "scan"
    Future<bool> confirmByPhoto(Uint8List jpeg);     // true when a pending line's product is in the top 3 suggestions; "photo"
    void setPackedQuantity(String lineId, int baseQuantity);  // measured: any value ≥ 0; fixed: 0..line.baseQuantity in whole packs
    void markUnavailable(String lineId);             // packed 0, confirmedBy null
    bool get canSubmit;                              // no line pending
    List<PackLineInput> toInputs();
  ```
- A measured line, once confirmed, asks the weight in a sheet prefilled with the ordered amount (the billing `quantity_sheet.dart` pattern). A fixed line defaults to the ordered count; a stepper lowers it, never above ordered.
- A barcode or photo that matches no pending line shows `ordersPackNoMatch` ("Ye saman is order mein nahi hai").
- **Packed** is enabled when `canSubmit`; it calls the detail controller and pops on success.

- [ ] **Step 1: Write the failing tests**

```dart
test('manual confirm uses the ordered amount', ...);
test('a matching barcode confirms that line by scan', ...);
test('a barcode of another product confirms nothing', ...);
test('photo confirms when the product is in the top three', ...);
test('a measured line may be packed heavier than ordered', ...);   // ordered 1500 g, packed 1600 g → allowed
test('a fixed line cannot exceed the ordered count', ...);         // setPackedQuantity above ordered → clamped to ordered
test('unavailable packs zero and allows submit', ...);
test('canSubmit is false while any line is pending', ...);
testWidgets('Packed button enables only when every line is done', ...);
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run, analyze, format. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `feat(app): pack an order by scan, photo or hand`.

---

### Task 5: Payment

**Files:**
- Create: `store/app/lib/features/orders/presentation/payment_sheet.dart`
- Modify: `order_detail_page.dart` (Paid opens it), ARB files
- Test: `store/app/test/features/orders/presentation/payment_sheet_test.dart`

**Interfaces:**
- Consumes: `CashPayment`, `UpiPayment` (Task 1); `OrderDetailController.run(OrderAction.pay, payment: ...)` (Task 3).
- The sheet shows the bill total (`billTotalPaise`, falling back to `placedTotalPaise`). Cash: amount tendered in rupees; change = tendered − total shown; Paid enabled when tendered ≥ total. UPI: reference text, 1–100 characters after trim. Reuse the billing domain's `upi_payment.dart` validation if it fits.

- [ ] **Step 1: Write the failing tests**

```dart
testWidgets('cash below the total keeps Paid disabled', ...);
testWidgets('cash shows the change', ...);                 // total ₹180, tendered ₹200 → change ₹20
testWidgets('upi needs a reference', ...);
testWidgets('paid sends the chosen payment', ...);         // fake controller records CashPayment(20000)
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run, analyze, format. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `feat(app): take cash or UPI for an order`.

---

### Task 6: Committed stock and the counter warning

**Files:**
- Modify: `store/app/lib/core/database/app_database.dart` (Products gains `IntColumn get committedBaseQuantity => integer().withDefault(const Constant(0))();`, `schemaVersion` 10 → 11 with a migration step adding the column), `store/app/lib/features/sync/domain/sync_models.dart` (parse `committed_base_quantity`, default 0 when absent), the sync code that writes stock rows (find with `graphify query "where are synced stock rows written to the products table"`), `store/app/lib/features/billing/data/billing_catalog_reader.dart` (expose committed), billing line presentation (find with `graphify query "billing line warnings shown to the cashier"`), ARB files
- Test: `store/app/test/core/database/sync_schema_migration_test.dart` (new case), `store/app/test/features/sync/...` (the existing sync models test), a billing test next to the existing line-presentation tests

**Interfaces:**
- Produces: `int committedBaseQuantity` on the catalogue product the billing workspace reads; `bool reservedForOrders(int stock, int committed, int billQuantity)` returns `stock - committed - billQuantity < 0 && committed > 0`.
- Billing shows `ordersReservedWarning` ("Is saman ka kuch hissa order ke liye rakha hai") on that line. It never blocks adding or checking out.

- [ ] **Step 1: Write the failing tests**

```dart
test('schema 10 database migrates to 11 with committed 0', ...);
test('sync stock row parses committed_base_quantity, 0 when absent', ...);
test('reservedForOrders', ...);   // stock 1000, committed 800, bill 300 → true; committed 0 → false; bill 200 → false
testWidgets('a bill line over free stock shows the reserved warning and checkout still works', ...);
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement; run `build_runner`.
- [ ] **Step 4:** Run the new tests and the whole billing and sync test folders, analyze, format. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `feat(app): warn when the counter bills stock kept for orders`.

---

### Task 7: Push notifications

**Files:**
- Create: `store/app/lib/features/push/push_token_registrar.dart`, `store/app/lib/features/push/push_messages.dart`
- Modify: `store/app/pubspec.yaml` (`firebase_messaging`, a version compatible with `firebase_core: ^4.15.0`; check with `flutter pub add firebase_messaging`), `store/app/android/app/src/main/AndroidManifest.xml` (`android.permission.POST_NOTIFICATIONS`), the session code that runs after login, store switch and sign-out (find with `graphify explain "SessionController"`), `store/app/lib/app.dart` (open an order from a push), ARB files
- Test: `store/app/test/features/push/push_token_registrar_test.dart`, `store/app/test/features/push/push_messages_test.dart`

**Interfaces:**
- Consumes: backend `PUT /api/v1/devices/push-token` `{device_id, fcm_token}` and `DELETE /api/v1/devices/push-token/{device_id}`; `DeviceIdentityStore` (`lib/features/offline/data/device_identity_store.dart`) for the device id; `OrderDetailPage(orderId:)` (Task 3).
- Produces:
  ```dart
  abstract interface class PushTokenSource { Future<String?> token(); Stream<String> get onTokenRefresh; Future<bool> requestPermission(); }
  class FirebasePushTokenSource implements PushTokenSource { ... }   // FirebaseMessaging.instance
  class PushTokenRegistrar {
    Future<void> register();     // after login and store switch: requestPermission (asked once), token, PUT
    Future<void> unregister();   // before sign-out: DELETE; errors are swallowed and logged
    void listenForRefresh();     // PUT again on each refresh
  }
  String? orderIdFromPush(Map<String, dynamic> data);  // data["type"] == "order_placed" → data["order_id"], else null
  ```
- A tap on a notification (app in background or killed: `getInitialMessage`, `onMessageOpenedApp`) opens `OrderDetailPage` for that order once the session is ready. A message while the app is open (`onMessage`) shows a snackbar `ordersNewOrderSnack` ("Naya order #{number}") with an Open action and refreshes the orders list.
- Registration failures never block login; they are retried at the next app start.

- [ ] **Step 1: Write the failing tests**

```dart
test('register puts the device id and token', ...);        // fake source token "t1", device id "d1" → PUT body {device_id: d1, fcm_token: t1}
test('no token means no request', ...);
test('a token refresh registers again', ...);
test('unregister deletes and swallows errors', ...);
test('orderIdFromPush reads order_placed only', ...);
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement and wire into the session lifecycle and `app.dart`.
- [ ] **Step 4:** Run the whole app suite (`cd app && ../.tooling/flutter/bin/flutter test`), analyze, format. Expected: PASS and clean. Build once: `cd app && ../.tooling/flutter/bin/flutter build apk --debug`. Expected: build succeeds.
- [ ] **Step 5:** Commit: `feat(app): push for new orders`. Then `graphify update .` from the repo root.

---

## Manual check (after Task 7, on a phone)

With the backend running and a bot placing an order: the owner's phone gets "Naya order #N"; tapping it opens the order; accept, pack (one scan, one manual), hand over and take cash; the bill appears in Bills; the customer's bot conversation shows each status message. Record the result in the last commit message or the PR.
