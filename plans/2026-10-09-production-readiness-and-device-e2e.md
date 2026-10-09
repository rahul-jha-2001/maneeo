# Production Readiness and Physical-Device E2E Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:subagent-driven-development` (recommended) or `superpowers:executing-plans` to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the remaining retry-safety edge case, prove Firebase verification locally, deploy the API and PostgreSQL through a production HTTPS path, and verify the complete shopkeeper workflow on a physical Android phone.

**Architecture:** PostgreSQL remains the sole business-data authority behind FastAPI. Firebase Authentication proves phone identity, Flutter sends Firebase ID tokens to the API, and the production API runs as a container on Google Cloud Run with Cloud SQL PostgreSQL, Application Default Credentials, Secret Manager, and Google-managed HTTPS. Mobile data remains online-first; local state is only presentation/cache state and never confirms a mutation before the server does.

**Tech Stack:** Flutter/Dart, Riverpod, Firebase Auth, FastAPI, Python 3.13, SQLAlchemy 2, Alembic, PostgreSQL 17, Docker, Firebase Local Emulator Suite, Google Cloud Run, Cloud SQL, Artifact Registry, Secret Manager.

**Specs:**
- `docs/mobile/specs/2026-10-09-flutter-online-backend-integration-design.md`
- `docs/backend/specs/2026-10-07-backend-foundation-firebase-design.md`

## Current Verified Baseline

Verified on 2026-10-09 before this plan was written:

- Backend `./scripts/run_tests.sh`: 49 passed, 1 Firebase emulator smoke test skipped.
- Backend Alembic check, Ruff format/lint, and strict Mypy: passing.
- Flutter `dart format --output=none --set-exit-if-changed .`: 46 files, 0 changed.
- Flutter `flutter analyze`: no issues.
- Flutter `flutter test`: 104 passed.
- App-to-backend repositories, Firebase bearer tokens, bootstrap, store selection, inventory, ledger, billing, pagination, and optimistic-concurrency recovery are implemented.

## Global Constraints

- Do not restore Drift as an operational fallback. PostgreSQL remains authoritative.
- Do not add offline writes, silent queues, or optimistic success messages.
- Money is integer paise; stock is integer base units.
- One logical mutation must retain one UUID idempotency key across uncertain retries.
- Generate a new idempotency key only when the normalized HTTP request changes, not when equivalent text formatting changes.
- Production mobile builds must reject missing or non-HTTPS `API_BASE_URL` values.
- Production Firebase Admin authentication must use Cloud Run Application Default Credentials. Do not create or upload a service-account JSON key.
- Never commit database passwords, bearer tokens, OTPs, service-account keys, or `.env` files.
- Cloud resources may incur cost. Task 4 must not begin until the user explicitly approves the named project, region, and expected Cloud SQL/Cloud Run cost.
- Use the existing Firebase/Google Cloud project `some-shit-69380` unless the user changes it before Task 4.
- Default Google Cloud region: `asia-south1`.
- Commit independently in each repository: `unknown`, `backend`, and `docs`. Never combine their paths in one Git command.

## Review Focus

- A lost response followed by changing `50` to `50.00` must replay the original mutation rather than create a duplicate product.
- A lost loose-sale response followed by changing `1` to `1.0` must retain the original idempotency key because both serialize to the same base quantity.
- A second tap while a mutation Future is unresolved must not make a second repository call.
- A revoked Firebase token in production must be rejected when the backend uses Cloud Run ADC rather than a JSON credential file.
- A completed bill must deduct stock exactly once even when the device loses connectivity around the response boundary.

---

## File Map

### Flutter repository: `unknown`

- Modify `lib/features/inventory/application/inventory_controller.dart` — produce normalized product mutation identities using the same parsers as outgoing product data.
- Modify `lib/features/inventory/presentation/product_form_page.dart` — retain or replace idempotency keys using normalized identities.
- Modify `lib/features/billing/presentation/billing_page.dart` — key loose-sale retries by parsed base quantity.
- Modify `test/features/inventory/presentation/inventory_page_test.dart` — prove equivalent formatting retains a key and actual payload changes replace it.
- Modify `test/features/billing/presentation/billing_page_test.dart` — prove uncertain retries, operation changes, and in-flight duplicate blocking.

### Backend repository: `backend`

- Create `package.json` and `package-lock.json` — pin Firebase CLI tooling for the emulator release gate.
- Modify `scripts/run_firebase_emulator_smoke.sh` — use the repository-local Firebase CLI and a deterministic test database.
- Create `scripts/run_release_checks.sh` — require normal checks plus the non-skipped Firebase emulator test.
- Create `Dockerfile` and `.dockerignore` — reproducible Cloud Run image.
- Modify `src/shared/config.py` — validate production configuration and database connection limits.
- Modify `src/shared/database.py` — consume bounded pool settings.
- Modify `src/main.py` — prevent readiness failures from exposing provider/database details.
- Modify `tests/test_config_safety.py` and `tests/test_health.py` — pin production configuration and redaction behavior.
- Create `scripts/production_preflight.sh` — validate image build, environment contract, migrations, and health endpoints before deployment.

### Documentation repository: `docs`

- Create `deployment/gcp-cloud-run.md` — exact production provisioning, migration, deploy, rollback, and secret-rotation runbook.
- Create `verification/2026-10-09-production-device-e2e.md` — redacted evidence checklist for the real-phone journey.
- Modify `PROJECT_PROGRESS.md` — record only verified results and deployed revision identifiers.
- Modify `README.md` — link this plan, deployment runbook, and device verification record.
- Modify `mobile/specs/2026-10-09-flutter-online-backend-integration-design.md` — update status only after the complete E2E gate passes.

---

### Task 1: Make Idempotency Identity Match the Normalized HTTP Mutation

**Purpose:** Ensure formatting-only edits reuse the same mutation identity while real payload changes generate a new key.

**Prerequisites:** Existing Flutter suite passes; no backend change is required.

**Files:**
- Modify: `unknown/lib/features/inventory/application/inventory_controller.dart`
- Modify: `unknown/lib/features/inventory/presentation/product_form_page.dart`
- Modify: `unknown/lib/features/billing/presentation/billing_page.dart`
- Test: `unknown/test/features/inventory/presentation/inventory_page_test.dart`
- Test: `unknown/test/features/billing/presentation/billing_page_test.dart`

**Interfaces and invariants:**
- Produces: `InventoryController.productMutationIdentity({required ProductFormInput input, Product? existing}) -> String`.
- Produces: billing add-line identity based on `billId`, `productId`, `sellingOptionId`, and parsed integer `baseQuantity`.
- Preserves: the same UUID for the same normalized request after a network-uncertain failure.
- Preserves: a new UUID for a changed normalized request.

- [ ] **Step 1: Add failing product identity tests**

Add tests that submit a create request, force `NetworkUnavailableException`, and retry after each edit:

```dart
expect(keyFor('50', openingStock: '01'), equals(keyFor('50.00', openingStock: '1')));
expect(keyFor('50.00', openingStock: '1'), isNot(equals(keyFor('51.00', openingStock: '1'))));
```

The widget-level assertion must check repository calls: formatting-only changes reuse the first UUID, while changing the normalized paise or base quantity produces a different UUID.

- [ ] **Step 2: Add failing billing retry tests**

Use a repository fake that records the key and throws `NetworkUnavailableException` for the first call. Prove:

```dart
// These inputs both parse to the same base quantity.
await submitLooseQuantity('1');
await submitLooseQuantity('1.0');
expect(tracking.addLineKeys[1], tracking.addLineKeys[0]);
```

Also fail an increment request, then request decrement for the same line and assert the two operations receive different UUIDs.

- [ ] **Step 3: Run the focused tests and confirm the old raw-text identity fails**

Run:

```bash
cd /home/rahul/some-shit/unknown
/home/rahul/some-shit/.tooling/flutter/bin/flutter test test/features/inventory/presentation/inventory_page_test.dart test/features/billing/presentation/billing_page_test.dart
```

Expected: the equivalent-format tests fail because the current identities contain raw text.

- [ ] **Step 4: Normalize the product mutation identity**

Build the identity in `InventoryController` with the same `_parsePaise`, `_parsePositiveInteger`, `_parseNonNegativeInteger`, `_optional`, trimming, option ordering, and existing selling-option IDs used by `createProduct` and `updateProduct`.

The identity must be deterministic JSON data, for example:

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

Construct `ProductFormInput` before choosing the idempotency key in `ProductFormPage._save()`. Compare the controller-produced identity with `_submittedPayloadSignature`; do not compute a second raw-field signature in the widget.

- [ ] **Step 5: Normalize loose-sale identity**

Parse the quantity before selecting the key:

```dart
final baseQuantity = controller.parseBaseQuantity(
  selection.sellingOption,
  selection.quantityInput,
);
final payloadKey =
    'add-${bill.id}-${product.id}-${selection.sellingOption.id}-$baseQuantity';
```

Continue passing the original `quantityInput` to `addProduct`; the identity is based on the integer sent to the repository.

- [ ] **Step 6: Make the in-flight-button test genuinely asynchronous**

Add a `Completer<Bill>` to `_TrackingBillingRepository`. Start a line update, call `tester.pump()`, assert every mutation control has `onPressed == null`, tap again and assert one repository call, then complete the Future and assert controls re-enable.

- [ ] **Step 7: Run Flutter verification**

Run:

```bash
cd /home/rahul/some-shit/unknown
/home/rahul/some-shit/.tooling/flutter/bin/dart format --output=none --set-exit-if-changed .
/home/rahul/some-shit/.tooling/flutter/bin/flutter analyze
/home/rahul/some-shit/.tooling/flutter/bin/flutter test
```

Expected: formatting reports 0 changed, analysis reports no issues, and all tests pass with the new retry cases included.

- [ ] **Step 8: Commit the Flutter change**

```bash
cd /home/rahul/some-shit/unknown
git add lib/features/inventory/application/inventory_controller.dart lib/features/inventory/presentation/product_form_page.dart lib/features/billing/presentation/billing_page.dart test/features/inventory/presentation/inventory_page_test.dart test/features/billing/presentation/billing_page_test.dart
git commit -m "fix: canonicalize mobile mutation identities"
```

**Acceptance criteria:**
- Equivalent numeric formatting retains the original UUID.
- A changed normalized request receives a new UUID.
- Different line operations never share a retained key.
- Rapid duplicate taps cannot create a second repository call.

---

### Task 2: Turn the Firebase Emulator Smoke Test into a Release Gate

**Purpose:** Prove that a token issued by Firebase—not a mock verifier—is accepted by FastAPI and can bootstrap an account.

**Prerequisites:** Node.js 16+ and Java 11+ are installed, as required by the Firebase Emulator Suite.

**Files:**
- Create: `backend/package.json`
- Create: `backend/package-lock.json`
- Modify: `backend/scripts/run_firebase_emulator_smoke.sh`
- Create: `backend/scripts/run_release_checks.sh`
- Test: `backend/tests/smoke/test_firebase_emulator.py`

**Interfaces and invariants:**
- Produces: `./scripts/run_release_checks.sh`, a release gate that cannot succeed with the emulator test skipped.
- Preserves: normal `./scripts/run_tests.sh` remains suitable for fast local checks.
- Preserves: emulator data and test database data are not production data.

- [ ] **Step 1: Pin the Firebase CLI locally**

Run:

```bash
cd /home/rahul/some-shit/backend
npm install --save-dev firebase-tools
```

Commit both `package.json` and `package-lock.json`; do not require a global Firebase CLI installation.

- [ ] **Step 2: Make the emulator launcher deterministic**

Change the launcher to call `npx --no-install firebase`. Export the test database URL before pytest:

```bash
export DATABASE_URL="${DATABASE_URL:-postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test}"
npx --no-install firebase emulators:exec --only auth --project "${FIREBASE_PROJECT_ID}" \
  "env PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 FIREBASE_AUTH_EMULATOR_HOST=${FIREBASE_AUTH_EMULATOR_HOST} FIREBASE_PROJECT_ID=${FIREBASE_PROJECT_ID} DATABASE_URL=${DATABASE_URL} ${VENV_DIR}/bin/pytest tests/smoke/test_firebase_emulator.py -v"
```

- [ ] **Step 3: Add the release-check wrapper**

Create `scripts/run_release_checks.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
"${SCRIPT_DIR}/run_tests.sh"
"${SCRIPT_DIR}/run_firebase_emulator_smoke.sh"
```

Mark both scripts executable.

- [ ] **Step 4: Run the Firebase release gate**

Run:

```bash
cd /home/rahul/some-shit/backend
./scripts/run_release_checks.sh
```

Expected: the normal suite passes and `test_firebase_emulator_live_token_flow` reports `PASSED`, not `SKIPPED`.

- [ ] **Step 5: Commit the emulator gate**

```bash
cd /home/rahul/some-shit/backend
git add package.json package-lock.json scripts/run_firebase_emulator_smoke.sh scripts/run_release_checks.sh tests/smoke/test_firebase_emulator.py
git commit -m "test: require Firebase emulator release smoke flow"
```

**Acceptance criteria:**
- A fresh checkout installs the exact CLI from `package-lock.json`.
- The real `AdminSdkTokenVerifier` accepts the emulator-issued token.
- Bootstrap and `/auth/me` pass through the live token path.
- The release command fails if the emulator cannot start or the smoke test skips.

---

### Task 3: Package and Harden the Backend for Cloud Run

**Purpose:** Produce a deterministic, non-root container with validated production configuration and safe health responses.

**Prerequisites:** Tasks 1 and 2 pass.

**Files:**
- Create: `backend/Dockerfile`
- Create: `backend/.dockerignore`
- Modify: `backend/src/shared/config.py`
- Modify: `backend/src/shared/database.py`
- Modify: `backend/src/main.py`
- Modify: `backend/tests/test_config_safety.py`
- Modify: `backend/tests/test_health.py`
- Create: `backend/scripts/production_preflight.sh`

**Interfaces and invariants:**
- Consumes: `PORT`, `DATABASE_URL`, `ENVIRONMENT`, `FIREBASE_PROJECT_ID`, and `CORS_ORIGINS`.
- Produces: an OCI image listening on `0.0.0.0:$PORT` as a non-root user.
- Produces: bounded SQLAlchemy pool settings with defaults suitable for Cloud Run.
- Preserves: `/health/live` exposes process status; `/health/ready` checks PostgreSQL without leaking exception text.

- [ ] **Step 1: Add failing production configuration tests**

Test that production rejects:

```python
with pytest.raises(ValueError):
    Settings(ENVIRONMENT="production", DATABASE_URL="sqlite:///local.db", FIREBASE_PROJECT_ID="some-shit-69380")

with pytest.raises(ValueError):
    Settings(ENVIRONMENT="production", DATABASE_URL="postgresql+psycopg://postgres:postgres@localhost/db", FIREBASE_PROJECT_ID="some-shit-69380")
```

Also assert positive `DB_POOL_SIZE` and `DB_MAX_OVERFLOW`, with an upper bound that keeps one Cloud Run instance below 20 connections.

- [ ] **Step 2: Add a failing readiness-redaction test**

Force the readiness database call to raise an exception containing a fake password and hostname. Assert the response is exactly:

```json
{"status":"unhealthy"}
```

and does not contain the fake values.

- [ ] **Step 3: Run focused tests and confirm failure**

```bash
cd /home/rahul/some-shit/backend
.venv/bin/pytest tests/test_config_safety.py tests/test_health.py -v
```

- [ ] **Step 4: Implement production configuration validation**

Add integer settings with conservative defaults:

```python
DB_POOL_SIZE: int = Field(default=5, ge=1, le=10)
DB_MAX_OVERFLOW: int = Field(default=0, ge=0, le=10)
```

Reject non-PostgreSQL and known-local/default credential URLs in production. Pass these values to `create_async_engine`.

- [ ] **Step 5: Redact readiness failures**

Log the exception server-side with the request ID, but return only `{"status": "unhealthy"}` with HTTP 503.

- [ ] **Step 6: Add the production container**

The Dockerfile must use the lockfile, install only runtime dependencies, run as a numeric non-root user, and accept Cloud Run's port:

```dockerfile
FROM ghcr.io/astral-sh/uv:python3.13-bookworm-slim
WORKDIR /app
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy PATH="/app/.venv/bin:$PATH"
COPY pyproject.toml uv.lock ./
RUN uv sync --frozen --no-dev --no-install-project
COPY alembic.ini ./
COPY alembic ./alembic
COPY src ./src
RUN useradd --uid 10001 --create-home appuser && chown -R appuser:appuser /app
USER 10001
CMD ["sh", "-c", "uvicorn src.main:app --host 0.0.0.0 --port ${PORT:-8080}"]
```

Exclude `.env`, `.venv`, `.git`, caches, tests, service-account JSON files, and local database files in `.dockerignore`.

- [ ] **Step 7: Add and run the production preflight**

The script must:

1. run `./scripts/run_release_checks.sh`;
2. run `git diff --check`;
3. build `retail-api:preflight`;
4. inspect the image user and fail if it is root;
5. start the image against a disposable PostgreSQL test database with production-shaped environment variables;
6. run `alembic upgrade head`; and
7. assert `/health/live` and `/health/ready` return 200 without sensitive text.

Run:

```bash
cd /home/rahul/some-shit/backend
./scripts/production_preflight.sh
```

- [ ] **Step 8: Commit packaging and hardening**

```bash
cd /home/rahul/some-shit/backend
git add Dockerfile .dockerignore src/shared/config.py src/shared/database.py src/main.py tests/test_config_safety.py tests/test_health.py scripts/production_preflight.sh
git commit -m "build: prepare backend for Cloud Run"
```

**Acceptance criteria:**
- The image contains no credential file and runs as UID 10001.
- Invalid production configuration fails before serving traffic.
- Readiness errors reveal no database URL or exception body.
- The image passes migrations and both health probes against PostgreSQL.

---

### Task 4: Provision the Approved Google Cloud Production Path

**Purpose:** Create the managed PostgreSQL, runtime identity, secrets, migration job, and HTTPS API endpoint.

**Prerequisites:** Task 3 passes. The user has explicitly approved billing/resource creation in project `some-shit-69380`, region `asia-south1`, Cloud SQL instance `retail-postgres`, and Cloud Run service `retail-api`.

**Files:**
- Create: `docs/deployment/gcp-cloud-run.md`
- Modify: `docs/PROJECT_PROGRESS.md` only after successful deployment.

**Interfaces and invariants:**
- Produces: a stable `https://*.run.app` API origin.
- Produces: a dedicated runtime service account with only Cloud SQL Client, Secret Manager Secret Accessor, and Firebase Authentication Viewer roles.
- Preserves: the backend is publicly reachable at the network layer because the mobile app calls it directly; protected routes still require Firebase bearer authentication.
- Preserves: schema migration succeeds before new application traffic is shifted.

- [ ] **Step 1: Record and obtain the cost/target approval**

Write the selected Cloud SQL machine/edition, storage, backup policy, deletion protection, estimated monthly cost, region, and billing account status into `docs/deployment/gcp-cloud-run.md`. Stop and obtain explicit approval before running any resource-creation command.

- [ ] **Step 2: Set exact deployment variables**

```bash
export GCP_PROJECT_ID=some-shit-69380
export GCP_REGION=asia-south1
export AR_REPOSITORY=retail-containers
export API_SERVICE=retail-api
export MIGRATION_JOB=retail-api-migrate
export SQL_INSTANCE=retail-postgres
export SQL_DATABASE=retail
export SQL_USER=retail_app
export RUNTIME_SERVICE_ACCOUNT=retail-api-runtime
gcloud config set project "$GCP_PROJECT_ID"
```

- [ ] **Step 3: Enable APIs and create the least-privilege runtime identity**

Enable Cloud Run, Cloud Build, Artifact Registry, Cloud SQL Admin, Secret Manager, and Identity Toolkit APIs. Create `${RUNTIME_SERVICE_ACCOUNT}@${GCP_PROJECT_ID}.iam.gserviceaccount.com` and grant:

- `roles/cloudsql.client`
- `roles/secretmanager.secretAccessor`
- `roles/firebaseauth.viewer`

Do not grant Owner, Editor, or Firebase Authentication Admin.

```bash
gcloud services enable run.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com sqladmin.googleapis.com secretmanager.googleapis.com identitytoolkit.googleapis.com
gcloud iam service-accounts create "$RUNTIME_SERVICE_ACCOUNT" --display-name="Retail API runtime"
export RUNTIME_SERVICE_ACCOUNT_EMAIL="${RUNTIME_SERVICE_ACCOUNT}@${GCP_PROJECT_ID}.iam.gserviceaccount.com"
for ROLE in roles/cloudsql.client roles/secretmanager.secretAccessor roles/firebaseauth.viewer; do
  gcloud projects add-iam-policy-binding "$GCP_PROJECT_ID" --member="serviceAccount:${RUNTIME_SERVICE_ACCOUNT_EMAIL}" --role="$ROLE"
done
```

- [ ] **Step 4: Create Cloud SQL PostgreSQL 17**

Create a regional PostgreSQL 17 instance in `asia-south1` using the approved machine class. Enable automated backups, point-in-time recovery, deletion protection, and encrypted connections. Create only the `retail` database and `retail_app` application user.

Generate the password with a cryptographically secure generator and place the complete SQLAlchemy `DATABASE_URL` in Secret Manager as `retail-database-url`. Do not print it into the runbook or shell history.

Use the machine tier approved in Step 1:

```bash
gcloud sql instances create "$SQL_INSTANCE" --database-version=POSTGRES_17 --region="$GCP_REGION" --tier="$APPROVED_SQL_TIER" --availability-type=zonal --storage-auto-increase --backup-start-time=20:00 --enable-point-in-time-recovery --deletion-protection
gcloud sql databases create "$SQL_DATABASE" --instance="$SQL_INSTANCE"
export DB_PASSWORD="$(openssl rand -hex 24)"
gcloud sql users create "$SQL_USER" --instance="$SQL_INSTANCE" --password="$DB_PASSWORD"
export INSTANCE_CONNECTION_NAME="$(gcloud sql instances describe "$SQL_INSTANCE" --format='value(connectionName)')"
export DATABASE_URL="postgresql+psycopg://${SQL_USER}:${DB_PASSWORD}@/${SQL_DATABASE}?host=/cloudsql/${INSTANCE_CONNECTION_NAME}"
printf '%s' "$DATABASE_URL" | gcloud secrets create retail-database-url --data-file=-
unset DB_PASSWORD DATABASE_URL
```

`APPROVED_SQL_TIER` is not guessed by the implementer: it is the exact tier approved and recorded in Step 1 before these commands run.

- [ ] **Step 5: Build and publish an immutable backend image**

Create the Artifact Registry repository and publish an image tagged with the backend Git commit SHA:

```bash
gcloud artifacts repositories create "$AR_REPOSITORY" --repository-format=docker --location="$GCP_REGION" --description="Retail API images"
export BACKEND_REVISION="$(git -C /home/rahul/some-shit/backend rev-parse HEAD)"
export IMAGE_URI="${GCP_REGION}-docker.pkg.dev/${GCP_PROJECT_ID}/${AR_REPOSITORY}/${API_SERVICE}:${BACKEND_REVISION}"
gcloud builds submit /home/rahul/some-shit/backend --tag "$IMAGE_URI"
export IMAGE_DIGEST="$(gcloud artifacts docker images describe "$IMAGE_URI" --format='value(image_summary.digest)')"
export IMMUTABLE_IMAGE="${GCP_REGION}-docker.pkg.dev/${GCP_PROJECT_ID}/${AR_REPOSITORY}/${API_SERVICE}@${IMAGE_DIGEST}"
```

Record the resolved image digest in the runbook.

- [ ] **Step 6: Create and execute the migration job**

Create/update a Cloud Run Job using the same image, runtime service account, Cloud SQL attachment, `DATABASE_URL` secret, `ENVIRONMENT=production`, and `FIREBASE_PROJECT_ID=some-shit-69380`. Override its command to:

```text
/app/.venv/bin/alembic upgrade head
```

Execute the job and require a successful completion before deploying the service.

```bash
gcloud run jobs deploy "$MIGRATION_JOB" --region="$GCP_REGION" --image="$IMMUTABLE_IMAGE" --service-account="$RUNTIME_SERVICE_ACCOUNT_EMAIL" --set-cloudsql-instances="$INSTANCE_CONNECTION_NAME" --set-secrets=DATABASE_URL=retail-database-url:latest --set-env-vars=ENVIRONMENT=production,FIREBASE_PROJECT_ID="$GCP_PROJECT_ID",CORS_ORIGINS='[]' --command=/app/.venv/bin/alembic --args=upgrade,head --max-retries=0 --task-timeout=10m
gcloud run jobs execute "$MIGRATION_JOB" --region="$GCP_REGION" --wait
```

- [ ] **Step 7: Deploy the API revision**

Deploy with:

- the immutable image digest;
- the runtime service account;
- Cloud SQL attachment;
- `DATABASE_URL` from Secret Manager;
- `ENVIRONMENT=production`;
- `FIREBASE_PROJECT_ID=some-shit-69380`;
- `CORS_ORIGINS=[]` for the native-only client;
- `DB_POOL_SIZE=5` and `DB_MAX_OVERFLOW=0`;
- minimum instances `0`, maximum instances `5`;
- public invocation at the Cloud Run layer.

Do not set `FIREBASE_CREDENTIALS_PATH` or `GOOGLE_APPLICATION_CREDENTIALS`; Cloud Run ADC must be used.

```bash
gcloud run deploy "$API_SERVICE" --region="$GCP_REGION" --image="$IMMUTABLE_IMAGE" --service-account="$RUNTIME_SERVICE_ACCOUNT_EMAIL" --add-cloudsql-instances="$INSTANCE_CONNECTION_NAME" --set-secrets=DATABASE_URL=retail-database-url:latest --set-env-vars=ENVIRONMENT=production,FIREBASE_PROJECT_ID="$GCP_PROJECT_ID",CORS_ORIGINS='[]',DB_POOL_SIZE=5,DB_MAX_OVERFLOW=0 --min=0 --max=5 --allow-unauthenticated
```

- [ ] **Step 8: Verify the deployed service and ADC token behavior**

```bash
export API_URL="$(gcloud run services describe "$API_SERVICE" --region "$GCP_REGION" --format='value(status.url)')"
curl --fail --silent --show-error "$API_URL/health/live"
curl --fail --silent --show-error "$API_URL/health/ready"
curl --silent --show-error -o /dev/null -w '%{http_code}\n' "$API_URL/api/v1/auth/me"
```

Expected: both health endpoints return 200 over HTTPS; unauthenticated `/auth/me` returns 401. Use a Firebase test-user token to confirm `/auth/me` succeeds and Cloud Run logs contain no token or phone number.

- [ ] **Step 9: Document rollback before mobile release**

Record commands to route traffic back to the preceding Cloud Run revision. Database migrations in this project are explicitly irreversible; rollback means restoring a tested Cloud SQL backup into a new instance and deploying the matching application revision, not running `alembic downgrade`.

- [ ] **Step 10: Commit the deployment runbook**

```bash
cd /home/rahul/some-shit/docs
git add deployment/gcp-cloud-run.md PROJECT_PROGRESS.md
git commit -m "docs: record production backend deployment"
```

**Acceptance criteria:**
- HTTPS health checks pass from outside Google Cloud.
- Protected endpoints reject missing tokens.
- A valid Firebase token is verified through ADC with revocation checking enabled.
- Migrations are executed as a separate successful job.
- The service can be rolled back to a recorded prior revision.

---

### Task 5: Build and Install the Production-Configured Android App

**Purpose:** Produce an Android build that uses the deployed HTTPS API and the correct Firebase Android application.

**Prerequisites:** Task 4 provides `API_URL`. Firebase Phone sign-in is enabled, and the Android application ID plus release/debug SHA-1 and SHA-256 fingerprints are registered in Firebase.

**Files:**
- Verify: `unknown/android/app/google-services.json`
- Verify: `unknown/lib/firebase_options.dart`
- Verify: `unknown/android/app/src/main/AndroidManifest.xml`
- Verify: `unknown/android/app/src/debug/AndroidManifest.xml`
- Verify: `unknown/lib/core/config/app_config.dart`
- Modify: `unknown/android/app/build.gradle.kts`
- Modify: `unknown/.gitignore`
- Create: `unknown/test/core/config/app_config_test.dart`
- Create during execution: release APK under `unknown/build/app/outputs/flutter-apk/` (build artifact, not committed).

**Interfaces and invariants:**
- Consumes: deployed HTTPS `API_URL` through `--dart-define=API_BASE_URL=...`.
- Produces: a release-mode APK signed by the project's private release/upload key, with no cleartext HTTP permission.
- Preserves: debug-only LAN HTTP support remains confined to the debug manifest.

- [ ] **Step 1: Validate Firebase Android registration**

Confirm the package name is `com.rahul.unknown`, Phone authentication is enabled, and Firebase contains SHA-1/SHA-256 fingerprints for the certificate used by the installed build. Configure a Firebase test phone number and OTP for repeatable verification; do not store the phone number or OTP in Git.

- [ ] **Step 2: Make production URL validation directly testable**

Refactor `AppConfig.fromEnvironment()` to delegate to a pure constructor such as:

```dart
factory AppConfig.forValues({
  required bool releaseMode,
  required String configuredUrl,
}) {
  if (releaseMode && configuredUrl.isEmpty) {
    throw StateError('API_BASE_URL must be provided in release builds.');
  }
  if (releaseMode && !configuredUrl.startsWith('https://')) {
    throw StateError('API_BASE_URL must use HTTPS in release builds.');
  }
  return AppConfig(
    apiBaseUrl: configuredUrl.isEmpty
        ? 'http://192.168.29.254:8000'
        : configuredUrl,
  );
}
```

Test empty release URL, HTTP release URL, HTTPS release URL, and the debug LAN default in `test/core/config/app_config_test.dart`. Confirm the production Android manifest has no `usesCleartextTraffic="true"`.

- [ ] **Step 3: Configure non-debug release signing**

Generate or select the project upload key outside Git. Supply its path and credentials through `UNKNOWN_KEYSTORE_PATH`, `UNKNOWN_KEYSTORE_PASSWORD`, `UNKNOWN_KEY_ALIAS`, and `UNKNOWN_KEY_PASSWORD`. Update `build.gradle.kts` so release builds fail when these values are absent and never fall back to `signingConfigs.debug`.

Add `*.jks`, `*.keystore`, `key.properties`, and signing-property files to `.gitignore`. Record only the SHA-1 and SHA-256 certificate fingerprints in the Firebase console; never record the passwords or private-key path in documentation.

- [ ] **Step 4: Build the release APK against HTTPS**

```bash
cd /home/rahul/some-shit/unknown
export API_URL="$(gcloud run services describe retail-api --project some-shit-69380 --region asia-south1 --format='value(status.url)')"
/home/rahul/some-shit/.tooling/flutter/bin/flutter build apk --release --dart-define=API_BASE_URL="$API_URL"
```

- [ ] **Step 5: Inspect and install the exact artifact**

Verify the signing certificate with `apksigner verify --print-certs`, record the APK SHA-256, install it on the connected Motorola moto g31 with `adb install -r`, and capture `adb shell dumpsys package com.rahul.unknown` showing the installed version. The certificate digest must match the release fingerprint registered in Firebase. Do not claim success merely because the APK built.

- [ ] **Step 6: Run the mobile quality gate again**

```bash
cd /home/rahul/some-shit/unknown
/home/rahul/some-shit/.tooling/flutter/bin/dart format --output=none --set-exit-if-changed .
/home/rahul/some-shit/.tooling/flutter/bin/flutter analyze
/home/rahul/some-shit/.tooling/flutter/bin/flutter test
```

- [ ] **Step 7: Commit only source/test changes, never the APK or signing material**

If Task 5 required source changes:

```bash
cd /home/rahul/some-shit/unknown
git add .gitignore android/app/build.gradle.kts android/app/src/main/AndroidManifest.xml android/app/src/debug/AndroidManifest.xml lib/core/config/app_config.dart test/core/config/app_config_test.dart
git commit -m "build: validate production mobile configuration"
```

**Acceptance criteria:**
- Release startup rejects a missing or non-HTTPS API URL before any network request.
- Release build is not signed with the Android debug certificate.
- Installed package uses the expected Firebase project/application ID.
- No Firebase Admin credential or database credential exists in the APK or Flutter source.
- The physical phone opens the sign-in screen without configuration errors.

---

### Task 6: Verify the Complete Physical-Device Shopkeeper Journey

**Purpose:** Prove the integrated system works through Firebase, Cloud Run, PostgreSQL, and the phone camera—not only through mocks.

**Prerequisites:** Task 5 APK is installed; the tester has the Firebase test phone/OTP, one physical barcode, and permission to inspect the production-test database/store.

**Files:**
- Create: `docs/verification/2026-10-09-production-device-e2e.md`

**Interfaces and invariants:**
- Produces: redacted evidence tied to mobile commit, backend commit, APK SHA-256, Cloud Run revision, and migration revision.
- Preserves: no phone number, OTP, ID token, database URL, or password appears in screenshots/logs/docs.
- Preserves: each mutation is confirmed by both UI state and authoritative backend/database state.

- [ ] **Step 1: Start a clean evidence record**

Record:

```text
Date/time and timezone
Device model and Android version
Flutter commit SHA
Backend commit SHA and image digest
Cloud Run revision
Alembic head
APK SHA-256
Firebase project ID
Test store ID (UUID only)
```

- [ ] **Step 2: Verify authentication and bootstrap**

On the phone:

1. enter the configured Firebase test number;
2. confirm the test OTP;
3. create `Production E2E Store 2026-10-09` if the user is new;
4. otherwise select the dedicated test store;
5. close and reopen the app and confirm the authenticated/store session restores correctly.

Verify `/auth/me` and store membership server-side without recording the phone number or token.

- [ ] **Step 3: Verify inventory creation and barcode lookup**

Create one piece product using a real physical barcode, with cost ₹40.00, selling price ₹50.00, opening stock 10, and low-stock threshold 2. Confirm it appears after returning to inventory without pull-to-refresh. Scan the same barcode and confirm the existing product is found rather than a duplicate form opening.

- [ ] **Step 4: Verify loose product and ledger**

Create `E2E Rice Sack` with gram base units and a kilogram selling option. Add stock with reason `Production E2E restock`. Open Stock History and verify opening plus restock movements and the current stock shown by the API.

- [ ] **Step 5: Verify multiple draft bills and mutations**

Create two drafts. In the first, scan the piece product. In the second, add a loose quantity and exercise increment, decrement, direct quantity edit, and removal. Switch between drafts and verify each retains its own lines and total.

- [ ] **Step 6: Exercise an uncertain retry**

Start a non-destructive test mutation, interrupt connectivity before the response is confirmed, restore connectivity, and retry the identical action. Verify exactly one authoritative mutation exists. Repeat a loose add using equivalent text formatting (`1` then `1.0`) and verify stock/bill quantity is not doubled.

Because the device uses wireless ADB, do not disable Wi-Fi through ADB. Use the phone's network control manually and reconnect ADB afterward if needed.

- [ ] **Step 7: Complete one bill and verify ACID effects**

Record pre-completion stock. Complete the bill, then verify:

- bill status is `completed`;
- exactly one sale ledger entry exists per affected product;
- stock decreased by the exact integer base quantity once;
- the other draft remains unchanged;
- refreshing/reopening the app shows the same authoritative result.

- [ ] **Step 8: Verify sign-out and access rejection**

Sign out, confirm store-scoped screens are inaccessible, and confirm a request without a bearer token receives 401. Sign in again and confirm the existing user/store opens without creating another user or initial store.

- [ ] **Step 9: Inspect logs for privacy and failure quality**

Search Cloud Run logs for the test interval. Confirm request IDs and useful status information exist while bearer tokens, OTPs, raw phone numbers, database URLs, and raw response bodies do not.

- [ ] **Step 10: Commit the evidence record**

```bash
cd /home/rahul/some-shit/docs
git add verification/2026-10-09-production-device-e2e.md
git commit -m "docs: verify production flow on physical Android device"
```

**Acceptance criteria:**
- The full sign-in → store → inventory → scan → stock → drafts → complete-bill path succeeds on the phone.
- PostgreSQL state matches the UI after every critical mutation.
- The uncertain retry executes once.
- Sign-out removes access and sign-in restores the existing account.
- Evidence is reproducible and contains no secrets or personal authentication data.

---

### Task 7: Run the Final Release Gate and Consolidate Project Status

**Purpose:** Replace stale progress claims with one accurate handoff for the next agent.

**Prerequisites:** Tasks 1–6 pass and the physical-device evidence record is complete.

**Files:**
- Modify: `docs/README.md`
- Modify: `docs/PROJECT_PROGRESS.md`
- Modify: `docs/mobile/specs/2026-10-09-flutter-online-backend-integration-design.md`
- Verify: `docs/deployment/gcp-cloud-run.md`
- Verify: `docs/verification/2026-10-09-production-device-e2e.md`

**Interfaces and invariants:**
- Produces: a single reading order and exact next action for a fresh agent.
- Preserves: historical documents remain available but are clearly marked superseded or completed.
- Preserves: status claims include date, commit/revision, and verification evidence.

- [ ] **Step 1: Run every automated gate from clean working trees**

```bash
cd /home/rahul/some-shit/backend
./scripts/run_release_checks.sh
./scripts/production_preflight.sh

cd /home/rahul/some-shit/unknown
/home/rahul/some-shit/.tooling/flutter/bin/dart format --output=none --set-exit-if-changed .
/home/rahul/some-shit/.tooling/flutter/bin/flutter analyze
/home/rahul/some-shit/.tooling/flutter/bin/flutter test
/home/rahul/some-shit/.tooling/flutter/bin/flutter build apk --release --dart-define=API_BASE_URL="$API_URL"
```

Expected: no skipped Firebase emulator smoke, no formatter/analyzer/type failures, all automated tests pass, and the release APK builds.

- [ ] **Step 2: Update the canonical reading order**

Make `docs/README.md` link, in order:

1. `PROJECT_PROGRESS.md`
2. approved backend Firebase design
3. approved Flutter online integration design
4. this implementation plan
5. Cloud Run deployment runbook
6. production physical-device verification record

- [ ] **Step 3: Update status using evidence, not intended work**

Change the mobile integration specification status from `Awaiting written-spec approval` to `Implemented and production-device verified` only if Task 6 passed. Record current test totals rather than retaining the old 42/82/97-test totals.

- [ ] **Step 4: Record the next exact product action**

Set the next action in `PROJECT_PROGRESS.md` to product work after connected inventory/billing—not more integration foundation. Keep deferred caching, embeddings/CV, UPI, WhatsApp ordering, staff management, and receipt printing explicitly deferred until separately designed.

- [ ] **Step 5: Check documentation links and placeholders**

```bash
cd /home/rahul/some-shit/docs
rg -n "TBD|TODO|Awaiting written-spec approval|42 passing|82 passing|97 passing" .
git diff --check
```

Expected: no stale active-status claim remains. Historical numbers may remain only when clearly labeled as historical.

- [ ] **Step 6: Commit the final handoff**

```bash
cd /home/rahul/some-shit/docs
git add README.md PROJECT_PROGRESS.md mobile/specs/2026-10-09-flutter-online-backend-integration-design.md deployment/gcp-cloud-run.md verification/2026-10-09-production-device-e2e.md plans/2026-10-09-production-readiness-and-device-e2e.md
git commit -m "docs: complete connected production readiness handoff"
```

**Acceptance criteria:**
- A fresh agent can identify the authoritative specs, deployment revision, verification evidence, known deferred scope, and next action without chat history.
- No document claims emulator/device/production verification without linked evidence.
- Backend, mobile, and docs repositories are individually clean after their commits.

---

## Execution Order and Stop Conditions

```text
Task 1: canonical retry identity
    ↓
Task 2: Firebase emulator release gate
    ↓
Task 3: production container and configuration
    ↓
USER COST APPROVAL REQUIRED
    ↓
Task 4: Google Cloud production path
    ↓
Task 5: release Android build
    ↓
Task 6: physical-device E2E
    ↓
Task 7: final handoff
```

Stop execution and report the exact evidence if:

- the Firebase emulator test skips or uses the fake verifier;
- production would require a service-account JSON key;
- Cloud SQL cost/resource details have not been approved;
- migration fails;
- health readiness fails;
- Firebase phone authentication fails on the actual device;
- the uncertain retry creates more than one mutation;
- bill completion changes stock more than once; or
- any evidence would require committing a secret or personal authentication value.

## Source References

- Firebase Local Emulator Suite installation and configuration: `https://firebase.google.com/docs/emulator-suite/install_and_configure`
- Firebase Admin SDK setup and ADC guidance: `https://firebase.google.com/docs/admin/setup`
- Cloud Run container deployment: `https://cloud.google.com/run/docs/deploying`
- Cloud Run to Cloud SQL PostgreSQL: `https://cloud.google.com/sql/docs/postgres/connect-run`
- Cloud Run secrets: `https://cloud.google.com/run/docs/configuring/services/secrets`
- Firebase Authentication IAM roles: `https://cloud.google.com/iam/docs/roles-permissions/firebaseauth`
