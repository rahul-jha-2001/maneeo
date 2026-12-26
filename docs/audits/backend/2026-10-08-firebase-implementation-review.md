# Firebase Backend Implementation Review

Date: 2026-10-08  
Reviewed backend commit: `fb97cb9 feat(backend): implement Firebase authentication and mandatory mutation safety contracts`  
Reviewed documentation commit: `b20bef2 docs: record backend Firebase foundation and mutation safety verification`  
Review mode: read-only; no backend or application code changed

## Verdict

The implementation is a meaningful improvement and the reported 25-test run is reproducible against the healthy local PostgreSQL container. It is not complete against the Firebase design, however, and should not yet be treated as ready for Flutter integration.

No P0 defect was confirmed. Four P1 correctness/security issues should be resolved before mobile integration:

1. forgeable fake authentication is enabled automatically in the default development environment;
2. idempotency is not safe under concurrent same-key requests;
3. resource identifiers are missing from several idempotency request hashes, allowing a key to replay the wrong resource's response;
4. the Firebase migration can fail on a populated prototype database, destroys data incompletely, and has a downgrade that is explicitly generated as invalid.

## Verification Performed

### Passed

With access to the healthy `maneeo-backend-db` PostgreSQL container:

```text
./scripts/run_tests.sh
Ruff check: passed
Mypy: passed, 38 source files
Pytest: 25 passed in 3.40s
```

Alembic model/history consistency also passed:

```text
.venv/bin/alembic check
No new upgrade operations detected.
```

Both `backend` and `app` repositories were clean at review start.

### Failed or incomplete

```text
.venv/bin/ruff format --check src tests alembic
2 files would be reformatted
```

The unformatted files are:

- `store/backend/alembic/versions/917d80b304a7_firebase_identity_and_scoped_idempotency.py`
- `store/backend/src/billing/service.py`

The committed runner checks Ruff lint and mypy but does not run `ruff format --check`, start PostgreSQL, or wait for database readiness. See `store/backend/scripts/run_tests.sh:18-25`.

## P0 — Critical

None confirmed.

## P1 — Resolve Before Flutter Integration

### 1. Development mode accepts arbitrary forged identities

`get_token_verifier()` selects `FakeFirebaseTokenVerifier` automatically for both `test` and `development` environments:

- `store/backend/src/identity/firebase.py:122-130`

The default environment is `development`:

- `store/backend/src/shared/config.py:15`

The fake verifier accepts any token shaped like `fake-token:<uid>:<phone_number>`:

- `store/backend/src/identity/firebase.py:102-114`

Therefore a normally started development API—including one exposed on a shopkeeper's Wi-Fi for phone testing—does not verify Firebase at all. Any caller can choose a Firebase UID and phone number. Fake verification should be enabled only through an explicit test dependency override or an unmistakable opt-in flag that production and ordinary development cannot select accidentally.

### 2. Same-key concurrent requests are not idempotent

`ScopedIdempotency.check()` performs a normal read and `record()` only stages an insert after the business mutation:

- `store/backend/src/shared/idempotency.py:25-47`
- `store/backend/src/shared/idempotency.py:49-75`

Two concurrent requests can both observe no record and both execute. The composite unique constraint prevents two idempotency rows from committing, but the losing request receives a database integrity failure instead of the original stored response. For bootstrap, `SELECT ... FOR UPDATE` cannot lock a user row that does not exist, so two first-time requests can race before the Firebase UID uniqueness constraint is reached:

- `store/backend/src/identity/service.py:36-52`
- `store/backend/src/identity/service.py:110-172`

This violates the design requirement that concurrent bootstrap creates exactly one account/store and that identical in-flight retries return the original response. The engine needs an atomic claim/wait/replay mechanism, such as inserting an in-progress key before business work and resolving unique conflicts by waiting for and reading the winning record.

### 3. Idempotency hashes omit resource-path inputs

Several operations scope records by a route template but hash only the JSON body or a constant. Reusing one key on a different resource can therefore return the first resource's cached response instead of reporting `409 idempotency_conflict`.

Examples:

- Stock adjustment hashes delta/type/reason but not `product_id`: `store/backend/src/inventory/service.py:30-42`.
- Product update hashes the body but not `product_id`: `store/backend/src/catalog/service.py:217-234`.
- Bill line creation hashes the body but not `bill_id`: `store/backend/src/billing/service.py:184-202`.
- Bill line update hashes quantity but not `bill_id` or `line_id`: `store/backend/src/billing/service.py:318-337`.
- Bill cancellation hashes only the constant `cancel`, not `bill_id`: `store/backend/src/billing/service.py:418-436`.
- Bill completion hashes only the constant `complete`, not `bill_id`: `store/backend/src/billing/service.py:487-504`.

Deletion has an additional method/route error: the DELETE handler delegates to the PATCH update method, which records the operation as `PATCH /api/v1/bills/{id}/lines/{line_id}` rather than DELETE:

- `store/backend/src/billing/service.py:399-416`

The canonical request input must include every path parameter plus the body and any semantic precondition. The recorded HTTP method and route template must match the actual endpoint.

### 4. The migration is unsafe and its downgrade is invalid

The upgrade adds several non-null idempotency columns before truncating existing idempotency rows:

- `store/backend/alembic/versions/917d80b304a7_firebase_identity_and_scoped_idempotency.py:27-36`
- `store/backend/alembic/versions/917d80b304a7_firebase_identity_and_scoped_idempotency.py:53-55`

On a database containing old idempotency rows, adding these columns can fail before the later truncate executes.

The migration also runs `TRUNCATE TABLE users CASCADE`. Because bills and inventory ledger entries reference users with restrictive foreign keys, PostgreSQL's truncate cascade removes dependent audit/business tables while leaving unrelated stores and products behind. That can produce a partially reset, ownerless database rather than a clean pre-production reset:

- `store/backend/alembic/versions/917d80b304a7_firebase_identity_and_scoped_idempotency.py:53-54`
- `store/backend/src/billing/models.py:40-43`
- `store/backend/src/inventory/models.py:53-56`

Finally, the generated downgrade contains multiple `op.drop_constraint(None, ...)` calls accompanied by comments that they will fail:

- `store/backend/alembic/versions/917d80b304a7_firebase_identity_and_scoped_idempotency.py:73-95`

Choose one explicit strategy:

- require a clean pre-production database and make the migration fail with a clear instruction when legacy data exists; or
- implement a complete, tested migration that preserves or deliberately resets all related domain data consistently.

Do not silently truncate only part of the business graph.

## P2 — Important Stabilization Work

### 5. Firebase exception details are returned to API clients

The Admin SDK verifier places the original Firebase exception text into application exception messages:

- `store/backend/src/identity/firebase.py:50-69`

The global application exception handler returns those messages directly:

- `store/backend/src/main.py:58-70`

This contradicts the design's generic authentication-error contract and can expose provider/internal diagnostic information. Log a sanitized diagnostic server-side and return fixed public messages such as `Authentication is invalid or expired` or `Identity provider is temporarily unavailable`.

`CertificateFetchError` is also classified as an invalid client token at `store/backend/src/identity/firebase.py:56`; a certificate-fetch/network failure is provider availability, not bad credentials, and should map to `503 identity_provider_unavailable`.

### 6. Import idempotency ignores the imported snapshot

Snapshot import hashes only `import_id`:

- `store/backend/src/imports/service.py:28-44`

If the same import ID and idempotency key are sent with different products, ledger entries, or bills, the server returns the original response instead of detecting different input. The hash should cover the canonical complete snapshot, including `import_id`.

### 7. Required concurrency and Firebase-boundary tests are absent

The suite verifies sequential replay but does not exercise:

- simultaneous bootstrap requests for one Firebase UID/key;
- simultaneous same-key product, stock, or bill mutations;
- reuse of one key across different product/bill/line identifiers;
- the real `AdminSdkTokenVerifier` boundary through the Firebase Auth Emulator or Firebase test phone numbers;
- upgrade behavior from a populated pre-Firebase schema; or
- migration downgrade behavior.

The current identity test is one long sequential scenario at `store/backend/tests/test_identity.py:12-164`, and the mutation-safety test checks missing headers rather than concurrent idempotency at `store/backend/tests/test_mutation_safety.py:10-157`.

### 8. The “reproducible runner” claim is too broad

`app/PROJECT_PROGRESS.md:193-198` records clean formatting and calls the runner reproducible. The runner:

- assumes `.venv` already exists;
- assumes PostgreSQL is already running and ready;
- does not run migrations;
- does not disable arbitrary Pytest plugin auto-loading explicitly;
- does not run `ruff format --check`; and
- does not set a test-specific database URL.

The test command is reproducible once its environment is already prepared, but it is not yet the single setup-and-verification command required by the specification.

### 9. Documentation remains split and contradictory

The new Firebase design exists at:

- `docs/backend/specs/2026-10-07-backend-foundation-firebase-design.md`

The version-controlled design and implementation plan under `app/docs/backend/` still describe phone/password authentication, and the old plan still says `Approved for Implementation`:

- `app/docs/backend/specs/2026-10-07-backend-foundation-design.md:116`
- `app/docs/backend/plans/2026-10-07-backend-foundation-plan.md:4`
- `app/docs/backend/plans/2026-10-07-backend-foundation-plan.md:237`

A fresh agent can therefore select the wrong source of truth. The handoff needs one canonical documentation location and an explicit supersession notice.

## What Is Correctly Implemented

- Password and custom refresh-session runtime code was removed from the current identity model and routes.
- Protected endpoints now use Firebase bearer-token dependencies.
- `POST /api/v1/auth/bootstrap` and `GET /api/v1/auth/me` exist.
- Missing/invalid idempotency headers and missing/malformed `If-Match` headers receive the documented error codes.
- Tenant store lookup returns `404 store_not_found` for inaccessible stores.
- Production configuration rejects wildcard CORS, missing Firebase project identity, and the default local database credentials.
- The original deterministic checkout locking order remains intact.
- The committed test suite passes all 25 collected tests against PostgreSQL 17.
- Ruff lint, mypy, and `alembic check` pass.

## Recommended Next Plan

The next implementation plan should be a focused remediation plan, not another full backend rewrite:

1. make fake Firebase verification test-only and sanitize provider errors;
2. redesign idempotency as an atomic claim/replay state machine;
3. include path parameters and complete payloads in canonical request hashes;
4. repair or replace the destructive migration and verify upgrade/downgrade policy;
5. add concurrent same-key, cross-resource, migration, and Firebase-emulator tests;
6. make the verification runner provision/wait for PostgreSQL, run migrations, and check formatting; and
7. consolidate the documentation source of truth and correct progress claims.

After those tasks pass, the backend will be in a reasonable state for a separate Flutter Firebase integration plan.
