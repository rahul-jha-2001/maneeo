# Connected MVP Local-Device Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:subagent-driven-development` (recommended) or `superpowers:executing-plans` to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Finish the remaining app/backend retry-safety work and prove the connected inventory and billing MVP on a physical Android phone using the locally running FastAPI/PostgreSQL backend.

**Architecture:** Flutter runs on the physical phone and connects over the shop/development LAN to FastAPI on the development computer. FastAPI verifies real Firebase phone-authentication tokens and stores authoritative business data in the local PostgreSQL Docker container. Cloud hosting, production HTTPS, release signing, and mandatory Firebase emulator automation are explicitly deferred.

**Tech Stack:** Flutter/Dart, Riverpod, Firebase Phone Authentication, FastAPI, Python 3.13, SQLAlchemy 2, Alembic, PostgreSQL 17 through Docker Compose, Android wireless/USB ADB.

**Specs:**
- `docs/mobile/specs/2026-10-09-flutter-online-backend-integration-design.md`
- `docs/backend/specs/2026-10-07-backend-foundation-firebase-design.md`

## Current Verified Baseline

Verified on 2026-10-09 before this plan was written:

- Backend `./scripts/run_tests.sh`: 49 passed, 1 optional Firebase emulator smoke test skipped.
- Alembic check, Ruff format/lint, and strict Mypy pass.
- Flutter formatting and analysis pass.
- Flutter `flutter test`: 104 passed.
- Firebase authentication, backend bootstrap, store selection, remote inventory, stock ledger, billing, pagination, optimistic concurrency, and retry-key retention are implemented.
- The app has previously run on a Motorola moto g31, but the complete live Firebase-to-backend business flow has not yet been recorded end to end.

## Explicitly Deferred

The executor must not perform or add these items in this plan:

- Cloud Run, Cloud SQL, AWS, Azure, VPS, or any other cloud deployment;
- paid infrastructure or billing-account setup;
- production domain names, public HTTPS, load balancers, or production monitoring;
- production Android signing or Play Store release;
- mandatory Firebase Emulator Suite installation or execution;
- CI/CD deployment pipelines;
- offline writes, synchronization, vector embeddings, CV, UPI, WhatsApp, or staff-management work.

The existing Firebase emulator smoke test may remain skipped in the normal backend suite. Real Firebase authentication on the physical phone is the authentication acceptance test for this MVP phase.

## Global Constraints

- PostgreSQL accessed through FastAPI is the sole business-data authority.
- Do not restore Drift as a runtime fallback and do not silently queue mutations.
- Money remains integer paise; stock remains integer base units.
- The app may use debug-only cleartext HTTP to reach the development computer over the trusted LAN.
- Production Android manifest settings must not be weakened; cleartext permission stays confined to `android/app/src/debug/AndroidManifest.xml`.
- A logical mutation retains the same UUID after an uncertain network result.
- A new UUID is generated only when the normalized HTTP request changes.
- Firebase Admin credentials, Firebase ID tokens, OTP values, and phone numbers must not be committed or copied into verification documents.
- Do not commit `.env`, service-account JSON files, APKs, or database dumps.
- Commit separately in the `app`, `backend`, and `docs` repositories.

## Review Focus

- Changing `50` to `50.00` after a lost response must not create a second product.
- Changing a loose-sale input from `1` to `1.0` must not add the same quantity twice.
- A second tap while a mutation is unresolved must not send another request.
- A genuine Firebase phone token must pass FastAPI verification without the pytest fake verifier.
- Completing a bill must deduct stock exactly once and leave another active draft unchanged.

---

## File Map

### Flutter repository: `app`

- Modify `lib/features/inventory/application/inventory_controller.dart` — calculate product retry identities from normalized API values.
- Modify `lib/features/inventory/presentation/product_form_page.dart` — select retained keys from normalized identities.
- Modify `lib/features/billing/presentation/billing_page.dart` — key loose additions by parsed base quantity.
- Modify `test/features/inventory/presentation/inventory_page_test.dart` — cover equivalent and changed normalized product requests.
- Modify `test/features/billing/presentation/billing_page_test.dart` — cover uncertain retries and truly in-flight duplicate blocking.

### Backend repository: `backend`

- Verify `.env` locally without committing it.
- Verify `src/identity/firebase.py` against real local Application Default Credentials.
- Use existing `docker-compose.yml`, Alembic migrations, health endpoints, and `scripts/run_tests.sh`.
- No production container or deployment files are added.

### Documentation repository: `docs`

- Create `verification/2026-10-09-local-connected-mvp.md` — redacted real-device evidence.
- Modify `PROJECT_PROGRESS.md` — record verified connected-MVP status and remaining product scope.
- Modify `README.md` — link this plan and its verification record.
- Modify `mobile/specs/2026-10-09-flutter-online-backend-integration-design.md` only after the device journey passes.

---

### Task 1: Make Retry Identity Match the Normalized Mutation

**Purpose:** Prevent duplicate writes when the user changes only numeric formatting after an uncertain response.

**Prerequisites:** Existing Flutter tests pass.

**Files:**
- Modify: `store/app/lib/features/inventory/application/inventory_controller.dart`
- Modify: `store/app/lib/features/inventory/presentation/product_form_page.dart`
- Modify: `store/app/lib/features/billing/presentation/billing_page.dart`
- Test: `store/app/test/features/inventory/presentation/inventory_page_test.dart`
- Test: `store/app/test/features/billing/presentation/billing_page_test.dart`

**Interfaces and invariants:**
- Produces: `InventoryController.productMutationIdentity({required ProductFormInput input, Product? existing}) -> String`.
- Produces: a bill add-line identity based on bill ID, product ID, selling-option ID, and parsed integer base quantity.
- Preserves: identical normalized payload plus retained UUID for an uncertain retry.
- Preserves: a new UUID for a materially changed normalized payload.

- [ ] **Step 1: Add failing product retry tests**

Use a fake repository that records `idempotencyKey` and throws `NetworkUnavailableException`. Submit a product, then test:

```dart
// Same serialized paise/base quantities: retain the key.
await submit(costPrice: '40', sellingPrice: '50', openingStock: '01');
await submit(costPrice: '40.00', sellingPrice: '50.00', openingStock: '1');
expect(repository.createKeys[1], repository.createKeys[0]);

// Different serialized price: generate a new key.
await submit(costPrice: '40.00', sellingPrice: '51.00', openingStock: '1');
expect(repository.createKeys[2], isNot(repository.createKeys[0]));
```

- [ ] **Step 2: Add failing loose-sale and in-flight tests**

Prove `1` and `1.0` parse to the same base quantity and reuse the retained add-line UUID after a network-uncertain result. Fail an increment, then request a decrement and prove the operation receives a different UUID.

Use `Completer<Bill>` in the tracking repository. While its Future is unresolved:

```dart
expect(tester.widget<IconButton>(incrementButton).onPressed, isNull);
await tester.tap(incrementButton, warnIfMissed: false);
expect(tracking.updateLineKeys, hasLength(1));
```

Complete the Future and assert the controls become enabled again.

- [ ] **Step 3: Run focused tests and confirm they initially fail**

```bash
cd /home/rahul/some-shit/app
/home/rahul/some-shit/.tooling/flutter/bin/flutter test test/features/inventory/presentation/inventory_page_test.dart test/features/billing/presentation/billing_page_test.dart
```

Expected before implementation: formatting-only retry identity or in-flight-state assertions fail.

- [ ] **Step 4: Normalize product mutation identity**

Construct `ProductFormInput` before selecting its key. Add `productMutationIdentity` to `InventoryController`, using the same parsers as `createProduct` and `updateProduct`:

```dart
String productMutationIdentity({
  required ProductFormInput input,
  Product? existing,
}) {
  return jsonEncode(<String, Object?>{
    'operation': existing == null ? 'create' : 'update',
    'product_id': existing?.id,
    'name': input.name.trim(),
    'barcode': _optional(input.barcode),
    'category': _optional(input.category),
    'cost_price_paise': _parsePaise(input.costPrice, 'Cost price'),
    'default_selling_price_paise':
        _parsePaise(input.defaultSellingPrice, 'Selling price'),
    'base_unit': input.baseUnit.name,
    'opening_stock_base_quantity': existing == null
        ? _parseNonNegativeInteger(input.openingStock, 'Opening stock')
        : null,
    'low_stock_threshold_base_quantity': input.lowStockThreshold.trim().isEmpty
        ? null
        : _parseNonNegativeInteger(input.lowStockThreshold, 'Low-stock threshold'),
    'selling_options': <Object?>[
      for (var index = 0; index < input.sellingOptions.length; index++)
        <String, Object?>{
          'id': existing != null && index < existing.sellingOptions.length
              ? existing.sellingOptions[index].id
              : null,
          'label': input.sellingOptions[index].label.trim(),
          'base_units_per_input_unit': _parsePositiveInteger(
            input.sellingOptions[index].baseUnitsPerInputUnit,
            'Selling-unit conversion',
          ),
          'price_paise': _parsePaise(
            index == 0
                ? input.defaultSellingPrice
                : input.sellingOptions[index].price,
            'Selling price',
          ),
          'priced_base_quantity': _parsePositiveInteger(
            input.sellingOptions[index].pricedBaseQuantity,
            'Priced quantity',
          ),
          'sort_order': index,
        },
    ],
  });
}
```

`ProductFormPage` compares this normalized identity with the last submitted identity. Remove the widget's raw text signature.

- [ ] **Step 5: Normalize loose-sale identity**

```dart
final baseQuantity = controller.parseBaseQuantity(
  selection.sellingOption,
  selection.quantityInput,
);
final payloadKey =
    'add-${bill.id}-${product.id}-${selection.sellingOption.id}-$baseQuantity';
```

Continue passing `quantityInput` to the controller; the retry identity is based on the exact integer sent to the repository.

- [ ] **Step 6: Run the complete Flutter gate**

```bash
cd /home/rahul/some-shit/app
/home/rahul/some-shit/.tooling/flutter/bin/dart format --output=none --set-exit-if-changed .
/home/rahul/some-shit/.tooling/flutter/bin/flutter analyze
/home/rahul/some-shit/.tooling/flutter/bin/flutter test
```

Expected: formatting reports 0 changed, analysis reports no issues, and all tests pass.

- [ ] **Step 7: Commit the Flutter correction**

```bash
cd /home/rahul/some-shit/app
git add lib/features/inventory/application/inventory_controller.dart lib/features/inventory/presentation/product_form_page.dart lib/features/billing/presentation/billing_page.dart test/features/inventory/presentation/inventory_page_test.dart test/features/billing/presentation/billing_page_test.dart
git commit -m "fix: canonicalize mobile retry identities"
```

**Acceptance criteria:**
- Equivalent numeric formatting reuses the original UUID.
- A changed normalized request receives a new UUID.
- Different bill-line operations do not reuse retained keys.
- Duplicate taps during a pending request produce one repository call.

---

### Task 2: Prepare and Verify the Local Backend

**Purpose:** Run FastAPI and PostgreSQL on the development computer in a configuration reachable from the physical phone and capable of verifying real Firebase tokens.

**Prerequisites:** Docker, the backend virtual environment, Firebase project access, and either local ADC or an ignored local credential file are available.

**Files:**
- Verify: `store/backend/.env.example`
- Local only: `store/backend/.env` — never commit.
- Verify: `store/backend/src/identity/firebase.py`
- Verify: `backend/docker-compose.yml`
- Verify: `store/backend/scripts/run_tests.sh`

**Interfaces and invariants:**
- Produces: FastAPI on `0.0.0.0:8000` and PostgreSQL on local port `5434`.
- Consumes: Firebase project `some-shit-69380` and real Firebase ID tokens from the phone.
- Preserves: no pytest dependency override is active in the running development server.

- [ ] **Step 1: Run the complete backend verification**

```bash
cd /home/rahul/some-shit/backend
./scripts/run_tests.sh
```

Expected: Alembic, Ruff, Mypy, and all non-optional tests pass. The Firebase emulator smoke test may report one skip.

- [ ] **Step 2: Configure the local development database**

Create `store/backend/.env` from `.env.example` with:

```dotenv
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db
ENVIRONMENT=development
FIREBASE_PROJECT_ID=some-shit-69380
FIREBASE_CREDENTIALS_PATH=
CORS_ORIGINS=[]
```

Use Application Default Credentials obtained through the already configured Google account. If ADC is unavailable, use an ignored local service-account file and set only its local path in `.env`; never copy it into Flutter or Git.

- [ ] **Step 3: Start PostgreSQL and apply migrations**

```bash
cd /home/rahul/some-shit/backend
docker compose up -d --wait postgres
.venv/bin/alembic upgrade head
.venv/bin/alembic check
```

Expected: the `retail_db` database is at Alembic head with no generated migration difference.

- [ ] **Step 4: Start FastAPI on the LAN interface**

```bash
cd /home/rahul/some-shit/backend
.venv/bin/uvicorn src.main:app --host 0.0.0.0 --port 8000
```

Keep this process running in its own terminal. Do not use `--reload` during the recorded device test because a restart can create misleading network failures.

- [ ] **Step 5: Verify local and LAN health**

From the development computer:

```bash
curl --fail http://127.0.0.1:8000/health/live
curl --fail http://127.0.0.1:8000/health/ready
export LAN_IP="$(ip route get 1.1.1.1 | awk '{print $7; exit}')"
printf 'LAN API: http://%s:8000\n' "$LAN_IP"
```

From the phone browser, open the printed LAN URL followed by `/health/live` and require a successful response. Record the resolved address only in the local test session; do not commit it as a permanent router assumption.

- [ ] **Step 6: Confirm unauthenticated protection**

```bash
curl --silent --output /dev/null --write-out '%{http_code}\n' http://127.0.0.1:8000/api/v1/auth/me
```

Expected: HTTP 401.

**Acceptance criteria:**
- Backend checks pass with only the optional emulator test skipped.
- The phone reaches both health endpoints through the computer's LAN address.
- Protected endpoints reject missing tokens.
- The running server uses the real `AdminSdkTokenVerifier`.

---

### Task 3: Run the Flutter App Against the LAN Backend

**Purpose:** Install the debug app with the correct LAN origin and prove real Firebase sign-in reaches FastAPI.

**Prerequisites:** Task 2 server remains running; phone and development computer are on the same Wi-Fi network.

**Files:**
- Verify: `store/app/android/app/google-services.json`
- Verify: `store/app/lib/firebase_options.dart`
- Verify: `store/app/android/app/src/debug/AndroidManifest.xml`
- Verify: `store/app/android/app/src/main/AndroidManifest.xml`
- Verify: `store/app/lib/core/config/app_config.dart`

**Interfaces and invariants:**
- Consumes: the resolved `API_BASE_URL=http://$LAN_IP:8000` through `--dart-define`.
- Produces: an installed debug app connected to the local API.
- Preserves: cleartext HTTP remains debug-only.

- [ ] **Step 1: Verify Firebase Android configuration**

Confirm Firebase project `some-shit-69380` contains Android package `com.maneeo.app`, Phone sign-in is enabled, and the debug certificate SHA-1/SHA-256 fingerprints are registered. Configure a Firebase test phone number and code for repeatable testing without recording them in Git.

- [ ] **Step 2: Confirm the device connection**

```bash
adb devices -l
```

Expected: the Motorola moto g31 appears as `device`, not `offline` or `unauthorized`.

- [ ] **Step 3: Run the app with the resolved LAN origin**

```bash
cd /home/rahul/some-shit/app
export LAN_IP="$(ip route get 1.1.1.1 | awk '{print $7; exit}')"
export LOCAL_API_BASE_URL="http://${LAN_IP}:8000"
/home/rahul/some-shit/.tooling/flutter/bin/flutter run --debug --dart-define=API_BASE_URL="$LOCAL_API_BASE_URL"
```

Confirm the resolved address matches the one proven reachable in Task 2. Do not change the source-code default merely to match the current router address.

- [ ] **Step 4: Verify real phone authentication and bootstrap**

Use the Firebase test phone/code in the app. Confirm FastAPI receives `POST /api/v1/auth/bootstrap`, returns the user and memberships or requests an initial store, and does not return `invalid_auth_token` or `identity_provider_unavailable`.

- [ ] **Step 5: Verify session restoration**

Close and reopen the app. Confirm Firebase restores authentication and the previously selected valid store is restored without creating another user or store.

**Acceptance criteria:**
- The app signs in through real Firebase on the phone.
- FastAPI verifies the bearer token and bootstraps one internal user.
- Reopening the app restores the same account/store.
- No Firebase token, OTP, or phone number appears in terminal output or committed files.

---

### Task 4: Verify the Complete Inventory and Billing Journey on the Phone

**Purpose:** Prove the current connected MVP works through the phone camera, FastAPI, and PostgreSQL.

**Prerequisites:** Tasks 1–3 pass; one physical product barcode is available.

**Files:**
- Create: `docs/verification/2026-10-09-local-connected-mvp.md`

**Interfaces and invariants:**
- Produces: redacted evidence tied to Flutter/backend commit SHAs and the device model.
- Preserves: every mutation is confirmed by the server before the UI claims success.
- Preserves: bill completion deducts authoritative stock exactly once.

- [ ] **Step 1: Record the test identity without secrets**

Record date/time, device model, Android version, Flutter commit, backend commit, Alembic head, Firebase project ID, and test store UUID. Do not record the phone number, OTP, bearer token, Firebase verification ID, or database password.

- [ ] **Step 2: Verify piece-product inventory flow**

Create `E2E Piece Product` using a real barcode, cost ₹40.00, price ₹50.00, opening stock 10, and low-stock threshold 2. Confirm it appears without pull-to-refresh. Scan the same barcode and confirm the existing product is found rather than opening another create form.

- [ ] **Step 3: Verify loose-product and ledger flow**

Create `E2E Rice Sack` with gram base units and a kilogram selling option. Add stock with reason `Local E2E restock`. Open Stock History and verify the opening and restock movements plus current stock.

- [ ] **Step 4: Verify multiple draft bills**

Create two drafts. Add the piece product to the first. Add a loose quantity to the second, then exercise increment, decrement, direct quantity edit, and line removal. Switch between drafts and confirm their lines and totals remain isolated.

- [ ] **Step 5: Verify an uncertain retry**

Use a mutation that is safe to inspect, interrupt network access before its response is confirmed, restore the network, and retry the same action. Also retry an equivalent loose input (`1` followed by `1.0`). Confirm through the API/database that the mutation occurred exactly once.

Wireless ADB can disconnect when Wi-Fi changes. Operate the phone's network control manually and reconnect ADB afterward; do not treat ADB disconnection itself as an application failure.

- [ ] **Step 6: Complete one bill and verify authoritative state**

Record stock before completion. Complete the bill and verify:

- bill status is `completed`;
- stock decreased by the exact integer quantity once;
- one sale ledger movement exists for each affected product;
- the other draft remains unchanged;
- refresh and app restart show the same values.

Inspect locally with scoped read-only queries:

```bash
cd /home/rahul/some-shit/backend
docker compose exec -T postgres psql -U postgres -d retail_db -c "SELECT id, number, status, version FROM bills ORDER BY created_at DESC LIMIT 10;"
docker compose exec -T postgres psql -U postgres -d retail_db -c "SELECT product_id, delta_base_quantity, type, reason FROM stock_transactions ORDER BY created_at DESC LIMIT 20;"
```

- [ ] **Step 7: Verify sign-out and sign-in**

Sign out and confirm inventory/billing screens are inaccessible. Sign in again and confirm the same backend user and store return without creating duplicates.

- [ ] **Step 8: Commit the redacted evidence**

```bash
cd /home/rahul/some-shit/docs
git add verification/2026-10-09-local-connected-mvp.md
git commit -m "docs: verify connected MVP on physical Android device"
```

**Acceptance criteria:**
- Sign-in → store → inventory → scan → stock → drafts → completed bill succeeds on the phone.
- PostgreSQL matches the displayed product, ledger, bill, and stock state.
- The uncertain retry executes once.
- Sign-out removes access and sign-in restores the existing account.
- The evidence document contains no authentication secrets or personal phone data.

---

### Task 5: Consolidate the Connected-MVP Handoff

**Purpose:** Give the next agent one accurate status and next action without claiming production deployment.

**Prerequisites:** Tasks 1–4 pass.

**Files:**
- Modify: `docs/README.md`
- Modify: `docs/PROJECT_PROGRESS.md`
- Modify: `docs/mobile/specs/2026-10-09-flutter-online-backend-integration-design.md`
- Verify: `docs/verification/2026-10-09-local-connected-mvp.md`

**Interfaces and invariants:**
- Produces: one canonical reading order and verified local-connected status.
- Preserves: cloud deployment and production release remain explicitly deferred.
- Preserves: test totals and status claims include their verification date and commit.

- [ ] **Step 1: Run final automated checks**

```bash
cd /home/rahul/some-shit/backend
./scripts/run_tests.sh

cd /home/rahul/some-shit/app
/home/rahul/some-shit/.tooling/flutter/bin/dart format --output=none --set-exit-if-changed .
/home/rahul/some-shit/.tooling/flutter/bin/flutter analyze
/home/rahul/some-shit/.tooling/flutter/bin/flutter test
```

Expected: all required checks pass. The optional Firebase emulator test may remain skipped.

- [ ] **Step 2: Update the documentation entry point**

Link, in order:

1. `PROJECT_PROGRESS.md`;
2. backend Firebase design;
3. Flutter online integration design;
4. this implementation plan; and
5. the physical-device verification record.

- [ ] **Step 3: Record accurate completion scope**

Mark the Flutter integration design `Implemented and locally device-verified` only after Task 4 passes. Do not call the system production-deployed, production-ready, or release-ready.

- [ ] **Step 4: Record the next product milestone**

Set the next action to remaining MVP product work selected by the user. Keep cloud hosting, production signing, caching, embeddings/CV, UPI, WhatsApp ordering, staff management, and receipt printing deferred until separately planned.

- [ ] **Step 5: Check documentation consistency**

```bash
cd /home/rahul/some-shit/docs
rg -n "production-deployed|production-ready|release-ready|Awaiting written-spec approval|42 passing|82 passing|97 passing" .
git diff --check
```

Expected: active status documents make no false production claim and contain no stale test totals.

- [ ] **Step 6: Commit the handoff**

```bash
cd /home/rahul/some-shit/docs
git add README.md PROJECT_PROGRESS.md mobile/specs/2026-10-09-flutter-online-backend-integration-design.md verification/2026-10-09-local-connected-mvp.md plans/2026-10-09-connected-mvp-local-device-plan.md
git commit -m "docs: record locally verified connected MVP"
```

**Acceptance criteria:**
- A fresh agent can reproduce the local backend and phone connection without chat history.
- Documentation distinguishes connected/local verification from production deployment.
- Deferred infrastructure work is not mixed into the remaining MVP implementation.

---

## Execution Order

```text
Task 1: canonical retry identity
    ↓
Task 2: local PostgreSQL and FastAPI
    ↓
Task 3: phone connects through LAN and real Firebase
    ↓
Task 4: complete inventory/billing journey
    ↓
Task 5: verified handoff
```

Stop and report evidence if:

- the phone cannot reach the LAN health endpoint;
- Firebase returns an invalid-token/provider-unavailable error with a genuine phone token;
- the same retry produces two mutations;
- bill completion deducts stock more than once;
- another draft is modified during completion; or
- proceeding would require cloud infrastructure, payment, production credentials, or committing a secret.
