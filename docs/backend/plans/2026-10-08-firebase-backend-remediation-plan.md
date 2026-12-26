# Firebase Backend Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

> **Status:** Implemented; standard verification passed on October 8, 2026
> **Baseline backend commit:** `fb97cb9`  
> **Baseline documentation commit:** `b20bef2`  
> **Final backend commit:** `0bf8113`
> **Documentation record commit:** `7b6b7bd`
> **Remaining verification:** Firebase Auth Emulator smoke test is deferred until local Firebase tooling is configured. It does not require a production Firebase project.

## Execution Record

The backend remediation described by this plan has been implemented. The historical task checkboxes below are retained as the original implementation procedure rather than as the current project status.

Verified by `./scripts/run_tests.sh` on October 8, 2026:

- 42 backend tests passed and the opt-in Firebase Emulator smoke test was skipped;
- Ruff formatting and lint checks passed across 58 files;
- strict Mypy checks passed across 58 files;
- `alembic check` reported no model/schema drift;
- populated legacy database migration refusal is covered by an isolated migration test;
- concurrent idempotency, resource-specific hashing, billing, and bootstrap behavior are covered by the backend test suite.

The implementation phase is complete for current development purposes. Before production Firebase use or Flutter authentication integration is declared complete, configure Firebase and run `./scripts/run_firebase_emulator_smoke.sh` or the equivalent approved real-project smoke test.

**Goal:** Remove the Firebase authentication, idempotency, migration, verification, and documentation defects identified after commit `fb97cb9`, leaving the backend safe for a separate Flutter Firebase integration phase.

**Architecture:** Firebase Admin token verification remains the authentication boundary, but fake verification becomes a test dependency rather than an environment default. PostgreSQL idempotency changes to an insert-first claim finalized in the same ACID transaction as the business mutation; concurrent losers wait on the unique constraint and replay the committed response. The unreleased Firebase migration refuses populated legacy databases instead of truncating them, and verification runs against a dedicated PostgreSQL test database.

**Tech Stack:** Python 3.13, FastAPI, Firebase Admin SDK, SQLAlchemy 2 async, PostgreSQL 17, Alembic, Pydantic 2, pytest, pytest-asyncio, HTTPX, Ruff, mypy, Docker Compose.

**Spec:** `docs/backend/specs/2026-10-07-backend-foundation-firebase-design.md`  
**Audit:** `docs/audits/backend/2026-10-08-firebase-implementation-review.md`

## Global Constraints

- PostgreSQL remains authoritative for users, stores, memberships, products, inventory, bills, and idempotency records.
- Firebase proves phone identity; FastAPI must not store passwords, OTP codes, Firebase ID tokens, or Firebase refresh tokens.
- Fake Firebase tokens are permitted only through a pytest dependency override. The running development and production applications use `AdminSdkTokenVerifier`.
- Every mutation requires a UUID `Idempotency-Key`.
- Product edits and all draft-bill mutations require `If-Match`.
- An idempotency claim and its business mutation commit or roll back in the same PostgreSQL transaction.
- Canonical request hashes include every path identifier, the complete body, and semantic preconditions such as `If-Match`.
- The pre-production Firebase migration never silently deletes business data.
- Money stays integer paise; stock stays integer base units.
- Checkout continues to lock bills first and product rows in ascending UUID order.
- Cross-store identifiers continue to behave as not found.
- No Flutter code, WhatsApp functionality, UPI integration, AI matching, or deployment infrastructure is part of this plan.

## Review Focus

1. Two simultaneous requests with one idempotency key must cause one mutation and return the same response to both callers; Tasks 3, 4, and 5 add these tests.
2. One key reused for different product, bill, line, or import inputs must return `409 idempotency_conflict`; Tasks 4 and 5 add these tests.
3. A normally started development server must reject forged `fake-token:*` credentials; Task 1 pins this behavior.
4. Applying the Firebase migration to a populated legacy database must stop without deleting data; Task 2 tests this on an isolated database.
5. The quality command must work from a prepared checkout without relying on globally installed Pytest plugins or a manually started database; Task 7 owns this behavior.

---

## Reading Order for the Implementing Agent

1. `docs/backend/specs/2026-10-07-backend-foundation-firebase-design.md`
2. `docs/audits/backend/2026-10-08-firebase-implementation-review.md`
3. This plan
4. `store/backend/src/identity/firebase.py`
5. `store/backend/src/shared/idempotency.py`
6. `store/backend/src/shared/idempotency_models.py`
7. `store/backend/alembic/versions/917d80b304a7_firebase_identity_and_scoped_idempotency.py`
8. Domain services under `store/backend/src/{identity,catalog,inventory,billing,imports}/`
9. `store/backend/scripts/run_tests.sh` and existing tests

## Locked Decisions

- Use the Firebase Authentication Emulator for an opt-in Admin SDK smoke test; setting `FIREBASE_AUTH_EMULATOR_HOST` makes the Admin SDK accept emulator-issued unsigned ID tokens. Never set it in production.
- Use pytest dependency overrides for ordinary automated authentication tests. Do not select fake verification from `ENVIRONMENT`.
- Use a PostgreSQL insert into `idempotency_records` with `ON CONFLICT DO NOTHING` and `RETURNING id` for the idempotency claim.
- Keep the claim uncommitted until the business mutation and response are ready. This means another request blocks on the unique key; no polling loop or separately committed lease is needed.
- If the winning transaction rolls back, the blocked request may acquire the claim and perform the operation.
- Include `expected_version` in hashes for operations governed by `If-Match`.
- Treat migration `917d80b304a7` as unreleased and edit it directly.
- The migration is intentionally irreversible after Firebase identities exist. `downgrade()` must raise a clear error rather than contain invalid generated SQL.
- Legacy populated prototype databases must be reset explicitly. The migration refuses them and does not run `TRUNCATE` with `CASCADE`.
- Canonical documentation lives under the workspace-level `docs/` hierarchy. Do not create competing copies inside `backend/` or `app/`.

## Target File Map

| File | Responsibility after remediation |
|---|---|
| `store/backend/src/identity/firebase.py` | Production Firebase Admin verifier only; stable public error mapping |
| `store/backend/tests/conftest.py` | Explicit fake-verifier dependency override and database cleanup |
| `store/backend/src/shared/idempotency_models.py` | Claim status and nullable response fields until finalization |
| `store/backend/src/shared/idempotency.py` | Insert-first claim, conflict/replay resolution, and finalization |
| `store/backend/src/shared/request_hash.py` | One canonical function for path/body/precondition hashing |
| `store/backend/src/shared/transaction_locks.py` | Deterministic PostgreSQL advisory locks for first bootstrap and phone synchronization |
| `store/backend/alembic/versions/917d80b304a7_firebase_identity_and_scoped_idempotency.py` | Empty-database-only Firebase transition and idempotency schema |
| Domain services | Claim before mutation, complete before commit, exact path-aware hashes |
| `store/backend/tests/test_idempotency_concurrency.py` | Same-key concurrency and cross-resource collision coverage |
| `store/backend/tests/test_migrations.py` | Empty upgrade, populated legacy refusal, irreversible downgrade policy |
| `store/backend/tests/smoke/test_firebase_emulator.py` | Opt-in real Admin SDK/emulator verification boundary |
| `store/backend/scripts/run_tests.sh` | Database readiness, migrations, formatting, lint, typing, and tests |
| `docs/backend/` | Canonical backend specifications, plans, status, and supersession notices |

---

## Task 1: Make Firebase Verification Production-Real and Errors Publicly Safe

**Purpose:** Ensure development and production use the real Firebase Admin verifier, while tests explicitly inject the fake verifier and API responses never expose provider diagnostics.

**Prerequisites:** Baseline commit `fb97cb9` checked out in an isolated backend worktree.

**Files:**
- Modify: `store/backend/src/identity/firebase.py`
- Modify: `store/backend/src/identity/dependencies.py`
- Modify: `store/backend/tests/conftest.py`
- Modify: `store/backend/tests/test_firebase_auth.py`
- Modify: `store/backend/tests/test_identity.py`

**Interfaces:**
- Consumes: `FirebaseTokenVerifier.verify_token(token: str) -> DecodedFirebaseToken`
- Produces: FastAPI dependency injection through `Depends(get_token_verifier)`
- Preserves: public codes `invalid_auth_token` and `identity_provider_unavailable`

- [ ] **Step 1: Write failing verifier-selection and error-sanitization tests**

Add tests equivalent to:

```python
def test_default_verifier_is_admin_sdk(monkeypatch: pytest.MonkeyPatch) -> None:
    set_token_verifier(None)
    monkeypatch.setenv("ENVIRONMENT", "development")
    get_settings.cache_clear()
    assert isinstance(get_token_verifier(), AdminSdkTokenVerifier)


def test_certificate_fetch_failure_is_sanitized_as_503(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    verifier = AdminSdkTokenVerifier()
    verifier._initialized = True
    monkeypatch.setattr(
        firebase_admin.auth,
        "verify_id_token",
        lambda *_args, **_kwargs: (_ for _ in ()).throw(
            firebase_admin.auth.CertificateFetchError("private diagnostic", RuntimeError())
        ),
    )
    with pytest.raises(IdentityProviderUnavailableException) as exc:
        verifier.verify_token("opaque-token")
    assert exc.value.message == "Identity provider is temporarily unavailable"
    assert "private diagnostic" not in exc.value.message
```

Add an HTTP test proving `Authorization: Bearer fake-token:any:+919999999999` receives `401 invalid_auth_token` when no pytest override is installed.

- [ ] **Step 2: Run the focused tests and confirm current behavior fails**

Run:

```bash
cd /home/rahul/some-shit/backend
.venv/bin/pytest tests/test_firebase_auth.py tests/test_identity.py -v
```

Expected: failure because development currently selects `FakeFirebaseTokenVerifier` and provider exception text is exposed.

- [ ] **Step 3: Refactor verifier injection and error mapping**

Use the production verifier by default:

```python
def get_token_verifier() -> FirebaseTokenVerifier:
    return AdminSdkTokenVerifier()
```

Inject it into the dependency:

```python
def get_verified_firebase_token(
    token: str = Depends(get_bearer_token),
    verifier: FirebaseTokenVerifier = Depends(get_token_verifier),
) -> DecodedFirebaseToken:
    return verifier.verify_token(token)
```

In `tests/conftest.py`, install and remove the fake explicitly:

```python
@pytest.fixture(autouse=True)
def fake_firebase_verifier() -> Iterator[None]:
    fake = FakeFirebaseTokenVerifier()
    app.dependency_overrides[get_token_verifier] = lambda: fake
    yield
    app.dependency_overrides.pop(get_token_verifier, None)
```

Map invalid/expired/revoked tokens to the fixed `InvalidAuthTokenException()` message. Map `CertificateFetchError` and provider/network failures to the fixed `IdentityProviderUnavailableException()` message. Log exception class and request correlation data server-side without logging the token or phone number.

- [ ] **Step 4: Run focused and regression checks**

Run:

```bash
.venv/bin/pytest tests/test_firebase_auth.py tests/test_identity.py tests/test_stores.py -v
.venv/bin/ruff check src/identity tests/test_firebase_auth.py tests/test_identity.py
.venv/bin/mypy src/identity
```

Expected: all commands pass; ordinary development no longer accepts fake tokens.

- [ ] **Step 5: Commit**

```bash
git add src/identity/firebase.py src/identity/dependencies.py tests/conftest.py tests/test_firebase_auth.py tests/test_identity.py
git commit -m "fix(auth): make Firebase verification real by default"
```

**Acceptance criteria:**
- Development and production select `AdminSdkTokenVerifier`.
- Only pytest dependency overrides can select `FakeFirebaseTokenVerifier`.
- Provider diagnostics never appear in HTTP error messages.
- Certificate-fetch failures return `503 identity_provider_unavailable`.

**Verification:**
Run: `.venv/bin/pytest tests/test_firebase_auth.py tests/test_identity.py -v`  
Expected: all focused tests pass.

---

## Task 2: Replace the Destructive Migration with an Explicit Empty-Database Transition

**Purpose:** Make the unreleased Firebase migration safe and deterministic without silently deleting part of the retail data graph.

**Prerequisites:** Task 1 complete.

**Files:**
- Modify: `store/backend/alembic/versions/917d80b304a7_firebase_identity_and_scoped_idempotency.py`
- Modify: `store/backend/src/shared/idempotency_models.py`
- Create: `store/backend/tests/test_migrations.py`
- Modify: `store/backend/scripts/run_tests.sh`

**Interfaces:**
- Consumes: legacy revision `a8a719c4c423`
- Produces: Firebase identity and idempotency claim schema at revision `917d80b304a7`
- Preserves: populated legacy databases unchanged when transition is refused

- [ ] **Step 1: Write isolated migration tests**

Create a `migration_db` fixture that generates a database name such as `retail_migration_<uuid hex>`, creates it through the PostgreSQL maintenance database, exposes `run_alembic(*args) -> subprocess.CompletedProcess[str]`, `execute(sql, params=()) -> None`, and `scalar(sql) -> object`, and drops the database in `finally`.

Cover these cases:

```python
def test_empty_database_upgrades_to_head(migration_db: MigrationDatabase) -> None:
    upgrade = migration_db.run_alembic("upgrade", "head")
    check = migration_db.run_alembic("check")
    assert upgrade.returncode == 0, upgrade.stderr
    assert check.returncode == 0, check.stderr
    assert "No new upgrade operations detected" in check.stdout + check.stderr


def test_populated_legacy_database_refuses_firebase_upgrade_without_deleting_data(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", "a8a719c4c423").returncode == 0
    user_id = uuid.uuid4()
    migration_db.execute(
        "INSERT INTO users (id, phone_number, password_hash, is_active, created_at, updated_at) "
        "VALUES (%s, %s, %s, TRUE, now(), now())",
        (user_id, "+919876543210", "legacy-hash"),
    )
    upgrade = migration_db.run_alembic("upgrade", "head")
    assert upgrade.returncode != 0
    assert "requires an empty pre-production database" in upgrade.stdout + upgrade.stderr
    assert migration_db.scalar("SELECT count(*) FROM users") == 1


def test_firebase_migration_is_explicitly_irreversible(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", "head").returncode == 0
    downgrade = migration_db.run_alembic("downgrade", "-1")
    assert downgrade.returncode != 0
    assert "intentionally irreversible" in downgrade.stdout + downgrade.stderr
```

- [ ] **Step 2: Run the migration tests and confirm failure**

Run:

```bash
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test \
  .venv/bin/pytest tests/test_migrations.py -v
```

Expected: failures expose `TRUNCATE TABLE users CASCADE`, non-null columns added before cleanup, and invalid unnamed-constraint downgrade calls.

- [ ] **Step 3: Rewrite migration `917d80b304a7`**

At the start of `upgrade()`, use a PostgreSQL block that refuses populated domain tables:

```python
op.execute(
    """
    DO $$
    BEGIN
      IF EXISTS (SELECT 1 FROM users LIMIT 1)
         OR EXISTS (SELECT 1 FROM stores LIMIT 1)
         OR EXISTS (SELECT 1 FROM products LIMIT 1)
         OR EXISTS (SELECT 1 FROM bills LIMIT 1)
         OR EXISTS (SELECT 1 FROM inventory_ledger_entries LIMIT 1) THEN
        RAISE EXCEPTION
          'Firebase identity migration requires an empty pre-production database; run the documented explicit reset command';
      END IF;
    END $$;
    """
)
```

Remove every `TRUNCATE` statement. After the empty check, drop `device_sessions`, replace identity columns, and replace idempotency columns safely.

Add these idempotency fields for Task 3:

```python
sa.Column("status", sa.String(length=16), nullable=False, server_default="in_progress")
sa.Column("response_code", sa.Integer(), nullable=True)
sa.Column("response_body", sa.Text(), nullable=True)
sa.CheckConstraint("status IN ('in_progress', 'completed')", name="ck_idempotency_status")
```

Remove redundant duplicate uniqueness declarations so each Firebase UID and phone number has one named unique constraint.

Replace generated downgrade SQL with:

```python
def downgrade() -> None:
    raise RuntimeError(
        "Revision 917d80b304a7 is intentionally irreversible after Firebase identity creation; "
        "reset the pre-production database and migrate to the required revision instead"
    )
```

- [ ] **Step 4: Run migration tests and schema checks**

Run:

```bash
.venv/bin/pytest tests/test_migrations.py -v
.venv/bin/alembic check
.venv/bin/ruff format --check alembic tests/test_migrations.py
```

Expected: empty upgrade passes, populated upgrade refuses without data loss, irreversible downgrade returns the exact intentional message, and no model drift is detected.

- [ ] **Step 5: Commit**

```bash
git add alembic/versions/917d80b304a7_firebase_identity_and_scoped_idempotency.py src/shared/idempotency_models.py tests/test_migrations.py scripts/run_tests.sh
git commit -m "fix(db): make Firebase transition explicit and non-destructive"
```

**Acceptance criteria:**
- No migration contains a cascading `TRUNCATE`.
- A populated legacy database remains unchanged after refused upgrade.
- An empty database reaches head successfully.
- Downgrade policy is explicit and tested rather than accidentally broken.

**Verification:**
Run: `.venv/bin/pytest tests/test_migrations.py -v`  
Expected: all migration-policy tests pass.

---

## Task 3: Implement Single-Transaction Idempotency Claim and Replay

**Purpose:** Guarantee that simultaneous requests with the same scoped key produce one business mutation and one replayable response without a unique-constraint 500.

**Prerequisites:** Task 2 schema complete.

**Files:**
- Modify: `store/backend/src/shared/idempotency.py`
- Modify: `store/backend/src/shared/idempotency_models.py`
- Modify: `store/backend/src/shared/errors.py`
- Create: `store/backend/src/shared/request_hash.py`
- Create: `store/backend/tests/test_idempotency_engine.py`

**Interfaces:**
- Produces: `ScopedIdempotency.claim(db, scope_type, scope_id, http_method, route_template, idempotency_key, request_hash, user_id, store_id) -> IdempotencyClaim`
- Produces: `ScopedIdempotency.complete(record, response_code, response_body) -> None`
- Produces: `canonical_request_hash(path_params, body, preconditions) -> str`
- Preserves: the caller owns transaction commit/rollback

- [ ] **Step 1: Write failing engine tests using two independent sessions**

Create an `idempotency_harness` fixture backed by two independent `AsyncSession` instances. It exposes `claim_and_complete(session_name, key, request_hash, response_body, release_event)`, `claim_then_rollback(session_name, key, request_hash, claimed_event)`, and `count_records(key)` so the concurrency order is deterministic rather than timing-based.

```python
@pytest.mark.asyncio
async def test_simultaneous_same_key_has_one_owner_and_one_replay(
    idempotency_harness: IdempotencyHarness,
) -> None:
    key = uuid.uuid4()
    release = asyncio.Event()
    first, second = await idempotency_harness.run_same_key_pair(
        key=key,
        request_hash="same-hash",
        response_body='{"result":"winner"}',
        release_event=release,
    )
    assert sorted([first.is_owner, second.is_owner]) == [False, True]
    replay = first if not first.is_owner else second
    assert replay.response_body == '{"result":"winner"}'
    assert await idempotency_harness.count_records(key) == 1


@pytest.mark.asyncio
async def test_winner_rollback_allows_waiter_to_own_claim(
    idempotency_harness: IdempotencyHarness,
) -> None:
    result = await idempotency_harness.run_rollback_then_waiter(uuid.uuid4(), "same-hash")
    assert result.waiter.is_owner is True
    assert result.waiter.response_body is None
    assert await idempotency_harness.count_records(result.key) == 1


@pytest.mark.asyncio
async def test_same_key_different_hash_is_conflict(
    idempotency_harness: IdempotencyHarness,
) -> None:
    key = uuid.uuid4()
    await idempotency_harness.commit_response(key, "hash-a", '{"ok":true}')
    with pytest.raises(IdempotencyConflictException):
        await idempotency_harness.claim(key, "hash-b")
```

- [ ] **Step 2: Run the tests and confirm check-then-record fails concurrency**

Run: `.venv/bin/pytest tests/test_idempotency_engine.py -v`  
Expected: failure because the current engine has no claim ownership or atomic conflict path.

- [ ] **Step 3: Implement the claim object and insert-first engine**

Use these types:

```python
@dataclass(frozen=True)
class IdempotencyClaim:
    record_id: uuid.UUID
    is_owner: bool
    response_code: int | None = None
    response_body: str | None = None
```

Use PostgreSQL insert semantics:

```python
stmt = (
    insert(IdempotencyRecord)
    .values(
        scope_type=scope_type,
        scope_id=scope_id,
        http_method=http_method,
        route_template=route_template,
        idempotency_key=idempotency_key,
        request_hash=request_hash,
        status="in_progress",
    )
    .on_conflict_do_nothing(
        constraint="uq_idempotency_scoped_key",
    )
    .returning(IdempotencyRecord.id)
)
inserted_id = await db.scalar(stmt)
```

If inserted, return owner status without committing. If not inserted, select the now-committed conflicting row, compare the hash, require `status == "completed"`, and return its response. PostgreSQL's unique-index conflict waits for the uncommitted winner, so do not add polling or a separately committed claim.

Finalization updates the owned record before the domain service commits:

```python
await db.execute(
    update(IdempotencyRecord)
    .where(IdempotencyRecord.id == claim.record_id)
    .values(
        status="completed",
        response_code=response_code,
        response_body=response_body,
    )
)
```

If a committed row is somehow still `in_progress`, return a fixed `503 idempotency_incomplete` error and log it as data corruption; do not spin indefinitely.

- [ ] **Step 4: Implement canonical request hashing**

```python
def canonical_request_hash(
    *,
    path_params: Mapping[str, str | int | uuid.UUID],
    body: Any,
    preconditions: Mapping[str, str | int] | None = None,
) -> str:
    canonical = {
        "path": {key: str(value) for key, value in sorted(path_params.items())},
        "body": body,
        "preconditions": dict(sorted((preconditions or {}).items())),
    }
    raw = json.dumps(canonical, sort_keys=True, separators=(",", ":"), default=str)
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()
```

- [ ] **Step 5: Run focused tests, lint, and typing**

```bash
.venv/bin/pytest tests/test_idempotency_engine.py -v
.venv/bin/ruff check src/shared tests/test_idempotency_engine.py
.venv/bin/mypy src/shared
```

Expected: all commands pass, including winner rollback behavior.

- [ ] **Step 6: Commit**

```bash
git add src/shared/idempotency.py src/shared/idempotency_models.py src/shared/request_hash.py src/shared/errors.py tests/test_idempotency_engine.py
git commit -m "fix(idempotency): claim mutations atomically"
```

**Acceptance criteria:**
- One concurrent caller owns a same-key mutation.
- The other caller receives the committed response rather than a 500.
- Winner rollback permits one waiting request to become owner.
- No claim is committed separately from its business mutation.

**Verification:**
Run: `.venv/bin/pytest tests/test_idempotency_engine.py -v`  
Expected: all idempotency engine tests pass.

---

## Task 4: Apply Exact Idempotency to Catalog, Inventory, and Import

**Purpose:** Use the new claim engine and path-aware hashes for every non-billing domain mutation.

**Prerequisites:** Task 3 complete.

**Files:**
- Modify: `store/backend/src/catalog/service.py`
- Modify: `store/backend/src/inventory/service.py`
- Modify: `store/backend/src/imports/service.py`
- Modify: `store/backend/tests/test_catalog.py`
- Modify: `store/backend/tests/test_inventory.py`
- Modify: `store/backend/tests/test_imports.py`
- Create: `store/backend/tests/test_idempotency_concurrency.py`

**Interfaces:**
- Consumes: `ScopedIdempotency.claim`, `ScopedIdempotency.complete`, `canonical_request_hash`
- Produces: exact replay or conflict for product, stock, and import mutations
- Preserves: one service-level commit per successful mutation

- [ ] **Step 1: Add failing cross-resource and concurrent tests**

Add local helpers `create_product(client, headers, name) -> dict[str, Any]`, `adjust_stock(client, headers, product_id, key, delta) -> Response`, and `build_snapshot(import_id, product_name) -> dict[str, Any]`, then cover:

```python
@pytest.mark.asyncio
async def test_same_key_on_two_products_returns_idempotency_conflict(
    api_harness: ApiHarness,
) -> None:
    product_a = await api_harness.create_product("A")
    product_b = await api_harness.create_product("B")
    key = uuid.uuid4()
    first = await api_harness.adjust_stock(product_a["id"], key, 5)
    second = await api_harness.adjust_stock(product_b["id"], key, 5)
    assert first.status_code == 200
    assert second.status_code == 409
    assert second.json()["error"]["code"] == "idempotency_conflict"
    assert await api_harness.stock(product_b["id"]) == 0


@pytest.mark.asyncio
async def test_concurrent_same_key_product_creation_returns_same_product(
    api_harness: ApiHarness,
) -> None:
    key = uuid.uuid4()
    first, second = await asyncio.gather(
        api_harness.create_product_response("Concurrent", key),
        api_harness.create_product_response("Concurrent", key),
    )
    assert first.status_code == second.status_code == 201
    assert first.json()["id"] == second.json()["id"]
    assert await api_harness.product_count(name="Concurrent") == 1


@pytest.mark.asyncio
async def test_same_import_id_and_key_with_changed_snapshot_conflicts(
    api_harness: ApiHarness,
) -> None:
    import_id = uuid.uuid4()
    key = uuid.uuid4()
    first = await api_harness.import_snapshot(import_id, key, product_name="Rice")
    second = await api_harness.import_snapshot(import_id, key, product_name="Changed Rice")
    assert first.status_code == 200
    assert second.status_code == 409
    assert second.json()["error"]["code"] == "idempotency_conflict"
```

- [ ] **Step 2: Run focused tests and confirm failures**

Run:

```bash
.venv/bin/pytest tests/test_catalog.py tests/test_inventory.py tests/test_imports.py tests/test_idempotency_concurrency.py -v
```

Expected: failures demonstrate missing resource IDs, incomplete import hashing, or same-key unique violations.

- [ ] **Step 3: Convert each service to claim → mutate → complete → commit**

Use exact canonical inputs:

```python
# Product creation
canonical_request_hash(path_params={}, body=request.model_dump(mode="json"))

# Product update
canonical_request_hash(
    path_params={"product_id": product_id},
    body=request.model_dump(mode="json"),
    preconditions={"if_match": expected_version},
)

# Stock adjustment
canonical_request_hash(
    path_params={"product_id": product_id},
    body=request.model_dump(mode="json"),
)

# Mobile snapshot import
canonical_request_hash(
    path_params={},
    body=request.model_dump(mode="json"),
)
```

If `claim.is_owner` is false, deserialize and return `claim.response_body`. The owner performs the current transaction, calls `complete`, then commits once. Remove all calls to the old `check()` and `record()` methods.

- [ ] **Step 4: Run domain and concurrency tests**

```bash
.venv/bin/pytest tests/test_catalog.py tests/test_inventory.py tests/test_imports.py tests/test_idempotency_concurrency.py -v
```

Expected: all tests pass; resource B never receives resource A's cached representation.

- [ ] **Step 5: Commit**

```bash
git add src/catalog/service.py src/inventory/service.py src/imports/service.py tests/test_catalog.py tests/test_inventory.py tests/test_imports.py tests/test_idempotency_concurrency.py
git commit -m "fix(api): scope catalog inventory and import retries exactly"
```

**Acceptance criteria:**
- Simultaneous product creation with one key produces one product.
- A key reused across product IDs returns `409`.
- Snapshot hashing covers the complete import body.
- Existing stock and import atomicity tests remain green.

**Verification:**
Run: `.venv/bin/pytest tests/test_catalog.py tests/test_inventory.py tests/test_imports.py tests/test_idempotency_concurrency.py -v`  
Expected: all selected tests pass.

---

## Task 5: Apply Exact Idempotency to Billing and Separate DELETE Semantics

**Purpose:** Prevent bill response leakage across resources and guarantee same-key concurrent billing requests execute once.

**Prerequisites:** Task 4 complete.

**Files:**
- Modify: `store/backend/src/billing/service.py`
- Modify: `store/backend/src/billing/router.py`
- Modify: `store/backend/tests/test_billing.py`
- Modify: `store/backend/tests/test_concurrency.py`
- Modify: `store/backend/tests/test_idempotency_concurrency.py`

**Interfaces:**
- Consumes: atomic idempotency engine and canonical request hash
- Produces: distinct POST/PATCH/DELETE records with bill and line path identifiers
- Preserves: bill-first and sorted-product checkout lock order

- [ ] **Step 1: Add failing billing idempotency tests**

Add a `billing_harness` fixture that creates products, draft bills, bill lines, and returns API responses and direct database status. Then add:

```python
@pytest.mark.asyncio
async def test_same_key_cannot_complete_two_different_bills(
    billing_harness: BillingHarness,
) -> None:
    bill_a = await billing_harness.ready_bill()
    bill_b = await billing_harness.ready_bill()
    key = uuid.uuid4()
    first = await billing_harness.complete(bill_a, key)
    second = await billing_harness.complete(bill_b, key)
    assert first.status_code == 200
    assert second.status_code == 409
    assert second.json()["error"]["code"] == "idempotency_conflict"
    assert await billing_harness.status(bill_b["id"]) == "draft"


@pytest.mark.asyncio
async def test_concurrent_same_key_line_addition_executes_once(
    billing_harness: BillingHarness,
) -> None:
    bill, option_id = await billing_harness.empty_bill_and_option()
    key = uuid.uuid4()
    first, second = await asyncio.gather(
        billing_harness.add_line(bill, option_id, key, quantity=2),
        billing_harness.add_line(bill, option_id, key, quantity=2),
    )
    assert first.status_code == second.status_code == 200
    assert first.json() == second.json()
    assert first.json()["lines"][0]["base_quantity"] == 2


@pytest.mark.asyncio
async def test_delete_line_records_delete_route_not_patch(
    billing_harness: BillingHarness,
) -> None:
    bill, line = await billing_harness.bill_with_line()
    key = uuid.uuid4()
    deleted = await billing_harness.delete_line(bill, line, key)
    patched = await billing_harness.patch_line(bill, line, key, quantity=0)
    assert deleted.status_code == 200
    assert patched.status_code == 409
    assert patched.json()["error"]["code"] == "idempotency_conflict"
```

- [ ] **Step 2: Run focused tests and confirm failures**

Run: `.venv/bin/pytest tests/test_billing.py tests/test_concurrency.py tests/test_idempotency_concurrency.py -v`  
Expected: wrong cached bill responses or idempotency constraint failures expose the current defects.

- [ ] **Step 3: Convert each billing mutation**

Use these canonical inputs:

```python
# Draft creation
canonical_request_hash(path_params={}, body={})

# Add line
canonical_request_hash(
    path_params={"bill_id": bill_id},
    body=request.model_dump(mode="json"),
    preconditions={"if_match": expected_version},
)

# Update or delete line
canonical_request_hash(
    path_params={"bill_id": bill_id, "line_id": line_id},
    body=request.model_dump(mode="json") if request is not None else {},
    preconditions={"if_match": expected_version},
)

# Cancel or complete
canonical_request_hash(
    path_params={"bill_id": bill_id},
    body={},
    preconditions={"if_match": expected_version},
)
```

Give deletion its own service implementation or a private shared quantity-update function whose caller supplies method and route. The DELETE public operation must claim with:

```python
http_method="DELETE"
route_template="/api/v1/bills/{bill_id}/lines/{line_id}"
```

Do not change checkout's bill/product locking sequence.

- [ ] **Step 4: Run billing, concurrency, and ledger regression tests**

```bash
.venv/bin/pytest tests/test_billing.py tests/test_concurrency.py tests/test_inventory.py tests/test_idempotency_concurrency.py -v
```

Expected: all tests pass; checkout safety remains intact.

- [ ] **Step 5: Commit**

```bash
git add src/billing/service.py src/billing/router.py tests/test_billing.py tests/test_concurrency.py tests/test_idempotency_concurrency.py
git commit -m "fix(billing): make retries resource exact and concurrent safe"
```

**Acceptance criteria:**
- One key cannot replay a different bill or line.
- DELETE and PATCH occupy distinct idempotency scopes.
- Simultaneous same-key billing requests return the same response.
- Concurrent checkout tests still prevent overselling and deadlocks.

**Verification:**
Run: `.venv/bin/pytest tests/test_billing.py tests/test_concurrency.py tests/test_idempotency_concurrency.py -v`  
Expected: all selected tests pass.

---

## Task 6: Serialize First Bootstrap Across Different Keys

**Purpose:** Prevent two simultaneous first-time bootstrap requests for one Firebase identity from producing a 500 or competing user/store rows even when the requests use different idempotency keys.

**Prerequisites:** Task 5 complete.

**Files:**
- Create: `store/backend/src/shared/transaction_locks.py`
- Modify: `store/backend/src/identity/service.py`
- Modify: `store/backend/src/identity/dependencies.py`
- Modify: `store/backend/tests/test_identity.py`
- Modify: `store/backend/tests/test_concurrency.py`

**Interfaces:**
- Produces: `acquire_text_advisory_locks(db, values: Sequence[str]) -> None`
- Consumes: Firebase UID and verified phone number
- Preserves: one user, one first store, and one owner membership

- [ ] **Step 1: Write failing bootstrap concurrency tests**

Create an `identity_harness` fixture with `bootstrap(uid, phone, key, store_name) -> Response` and `counts(uid) -> IdentityCounts`, then add:

```python
@pytest.mark.asyncio
async def test_concurrent_bootstrap_different_keys_creates_one_identity_and_store(
    identity_harness: IdentityHarness,
) -> None:
    first, second = await asyncio.gather(
        identity_harness.bootstrap("same-uid", "+919876543210", uuid.uuid4(), "Store"),
        identity_harness.bootstrap("same-uid", "+919876543210", uuid.uuid4(), "Store"),
    )
    assert first.status_code == second.status_code == 200
    assert sorted([first.json()["is_new_user"], second.json()["is_new_user"]]) == [False, True]
    assert await identity_harness.counts("same-uid") == IdentityCounts(1, 1, 1)


@pytest.mark.asyncio
async def test_concurrent_different_uids_same_phone_returns_phone_conflict(
    identity_harness: IdentityHarness,
) -> None:
    first, second = await asyncio.gather(
        identity_harness.bootstrap("uid-a", "+919111111111", uuid.uuid4(), "A"),
        identity_harness.bootstrap("uid-b", "+919111111111", uuid.uuid4(), "B"),
    )
    assert sorted([first.status_code, second.status_code]) == [200, 409]
    loser = first if first.status_code == 409 else second
    assert loser.json()["error"]["code"] == "phone_number_conflict"
```

- [ ] **Step 2: Run tests and confirm uniqueness races currently fail**

Run: `.venv/bin/pytest tests/test_identity.py tests/test_concurrency.py -v`  
Expected: at least one concurrent request returns an unhandled integrity error.

- [ ] **Step 3: Add deterministic transaction advisory locks**

Derive signed PostgreSQL bigint keys from SHA-256 and acquire them in sorted order:

```python
def advisory_key(value: str) -> int:
    raw = hashlib.sha256(value.encode("utf-8")).digest()[:8]
    return int.from_bytes(raw, byteorder="big", signed=True)


async def acquire_text_advisory_locks(
    db: AsyncSession,
    values: Sequence[str],
) -> None:
    for key in sorted({advisory_key(value) for value in values}):
        await db.execute(select(func.pg_advisory_xact_lock(key)))
```

Before loading/creating the user, bootstrap locks:

```python
await acquire_text_advisory_locks(
    db,
    [f"firebase_uid:{token_data.uid}", f"phone:{token_data.phone_number}"],
)
```

Use the same phone lock during authenticated phone synchronization. Catch any residual phone uniqueness `IntegrityError`, roll back, and map it to `409 phone_number_conflict`.

- [ ] **Step 4: Run identity and concurrency tests**

```bash
.venv/bin/pytest tests/test_identity.py tests/test_concurrency.py -v
```

Expected: no 500 responses; row counts prove one identity/store/membership.

- [ ] **Step 5: Commit**

```bash
git add src/shared/transaction_locks.py src/identity/service.py src/identity/dependencies.py tests/test_identity.py tests/test_concurrency.py
git commit -m "fix(identity): serialize Firebase account bootstrap"
```

**Acceptance criteria:**
- Same UID with different keys creates one account and initial store.
- Same phone claimed by different UIDs produces one winner and one `409`.
- No uniqueness race escapes as `500`.

**Verification:**
Run: `.venv/bin/pytest tests/test_identity.py tests/test_concurrency.py -v`  
Expected: all identity concurrency tests pass.

---

## Task 7: Make Verification Self-Contained and Add the Firebase Emulator Boundary

**Purpose:** Replace the environment-dependent quality claim with one command that prepares PostgreSQL, applies migrations, checks formatting/lint/types, and runs tests, plus an opt-in real Admin SDK emulator smoke test.

**Prerequisites:** Tasks 1–6 complete.

**Files:**
- Modify: `store/backend/scripts/run_tests.sh`
- Create: `store/backend/scripts/run_firebase_emulator_smoke.sh`
- Create: `store/backend/tests/smoke/test_firebase_emulator.py`
- Create: `store/backend/firebase.json`
- Modify: `store/backend/pyproject.toml`
- Modify: `store/backend/README.md`

**Interfaces:**
- Produces: `./scripts/run_tests.sh` as the complete local quality command
- Produces: `./scripts/run_firebase_emulator_smoke.sh` as the opt-in Admin SDK boundary check
- Preserves: no real SMS and no real Firebase credentials in automated tests

- [ ] **Step 1: Add a failing runner-contract smoke check**

Document and test that the runner must execute, in this order:

```text
docker compose up -d --wait
create retail_db_test when absent
alembic upgrade head against retail_db_test
ruff format --check src tests alembic
ruff check src tests alembic
mypy src
pytest with third-party plugin auto-loading disabled and pytest_asyncio explicitly loaded
alembic check
```

Add a shell test or a small Python test that reads `scripts/run_tests.sh` and asserts each command is present so the pipeline cannot silently drop a verification stage.

- [ ] **Step 2: Rewrite `scripts/run_tests.sh`**

Use an explicit test database and controlled plugin loading:

```bash
docker compose up -d --wait
docker compose exec -T postgres sh -c \
  "psql -U postgres -tAc \"SELECT 1 FROM pg_database WHERE datname='retail_db_test'\" | grep -q 1 || createdb -U postgres retail_db_test"

export DATABASE_URL="postgresql+psycopg://postgres:postgres@127.0.0.1:5434/retail_db_test"
export ENVIRONMENT="test"
unset PYTHONPATH

"${VENV_DIR}/bin/alembic" upgrade head
"${VENV_DIR}/bin/ruff" format --check src tests alembic
"${VENV_DIR}/bin/ruff" check src tests alembic
"${VENV_DIR}/bin/mypy" src
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 \
  "${VENV_DIR}/bin/pytest" -p pytest_asyncio.plugin -v "$@"
"${VENV_DIR}/bin/alembic" check
```

Do not delete Docker volumes or the developer's normal `retail_db`.

- [ ] **Step 3: Add the Firebase Auth Emulator smoke boundary**

Configure Auth Emulator on `127.0.0.1:9099`. The smoke script sets:

```bash
export FIREBASE_AUTH_EMULATOR_HOST="127.0.0.1:9099"
export FIREBASE_PROJECT_ID="maneeo-backend-local"
export GCLOUD_PROJECT="maneeo-backend-local"
```

The smoke test must obtain an emulator-issued ID token through this exact flow:

1. Initialize the Python Admin SDK while `FIREBASE_AUTH_EMULATOR_HOST` is set.
2. Create an emulator user with a fixed UID and an E.164 `phone_number` by calling `firebase_admin.auth.create_user`.
3. Create a custom token for that UID with `firebase_admin.auth.create_custom_token`.
4. Exchange the custom token for an emulator ID token by posting JSON to `http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=fake-api-key` with `returnSecureToken: true`.
5. Pass the returned `idToken` to `AdminSdkTokenVerifier.verify_token` and assert the decoded UID and E.164 phone.

Do not handcraft a JWT. The token used for the positive assertion must be returned by the Auth Emulator. For the negative boundary, launch a fresh Python subprocess with `FIREBASE_AUTH_EMULATOR_HOST` removed and assert that verification of that unsigned emulator token fails; using a subprocess avoids reusing Firebase Admin's initialized global app.

The script starts the emulator with Firebase CLI's single-command execution mode, runs only `tests/smoke/test_firebase_emulator.py`, then stops the emulator. Reference the official emulator contract in `README.md`: `https://firebase.google.com/docs/emulator-suite/connect_auth`.

- [ ] **Step 4: Run the complete pipeline**

Run:

```bash
./scripts/run_tests.sh
./scripts/run_firebase_emulator_smoke.sh
```

Expected: format, lint, typing, migrations, all unit/integration tests, and the Admin SDK emulator smoke test pass.

- [ ] **Step 5: Commit**

```bash
git add scripts/run_tests.sh scripts/run_firebase_emulator_smoke.sh tests/smoke/test_firebase_emulator.py firebase.json pyproject.toml README.md
git commit -m "test(backend): make Firebase and PostgreSQL verification reproducible"
```

**Acceptance criteria:**
- One command starts/waits for PostgreSQL and executes every local quality gate.
- The normal retail development database and Docker volume are not deleted.
- Pytest does not load unrelated global plugins.
- A real Admin SDK verifier path is tested against the Auth Emulator.
- No smoke test sends SMS or requires production credentials.

**Verification:**
Run: `./scripts/run_tests.sh && ./scripts/run_firebase_emulator_smoke.sh`  
Expected: both scripts exit zero.

---

## Task 8: Consolidate Canonical Documentation and Record Verified Status

**Purpose:** Ensure a fresh agent sees one Firebase design, one remediation plan, accurate verification evidence, and an explicit next action.

**Prerequisites:** Standard Task 7 verification complete; Firebase Emulator boundary explicitly recorded as pending.

**Files:**
- Modify: `docs/README.md`
- Modify: `docs/PROJECT_PROGRESS.md`
- Modify: `docs/backend/specs/2026-10-07-backend-foundation-design.md`
- Modify: `docs/backend/plans/2026-10-07-backend-foundation-plan.md`
- Modify: `docs/backend/specs/2026-10-07-backend-foundation-firebase-design.md`
- Modify: `docs/backend/plans/2026-10-08-firebase-backend-remediation-plan.md`

**Interfaces:**
- Produces: one canonical documentation tree under `/home/rahul/some-shit/docs/`
- Removes: duplicate documentation trees from the `unknown` application repository

- [x] **Step 1: Keep the approved Firebase design and completed remediation plan in root `docs/`**

The canonical files under `docs/backend/` contain the full text and use workspace-relative links:

```text
Firebase design: Approved and implemented through backend commit <final-commit>
Remediation plan: Complete, verified on 2026-10-08
```

- [x] **Step 2: Mark old password documents as superseded**

Add this banner immediately below each old title:

```markdown
> **Superseded:** This phone/password design is historical. Use
> `docs/backend/specs/2026-10-07-backend-foundation-firebase-design.md`
> and `docs/backend/plans/2026-10-08-firebase-backend-remediation-plan.md`.
```

Do not delete historical documents; remove any `Approved for Implementation` wording that can mislead a fresh agent.

- [x] **Step 3: Remove duplicate documentation copies**

Remove the duplicate `app/docs/` tree after confirming its documents are identical to, or merged into, root `docs/`. Git history in the `unknown` repository remains the recovery path for deleted historical copies.

- [x] **Step 4: Update `docs/PROJECT_PROGRESS.md` with exact evidence**

Record:

- backend start and final commit IDs;
- exact commands `./scripts/run_tests.sh` and `./scripts/run_firebase_emulator_smoke.sh`;
- test count and date;
- migration policy: empty pre-production transition, populated legacy refusal, irreversible downgrade;
- resolved P1/P2 findings;
- next action: create and review the Flutter Firebase integration plan;
- coding authorization: stopped pending user approval of the Flutter plan.

- [x] **Step 5: Verify documentation links and prohibited stale claims**

Run:

```bash
rg -n "Approved for Implementation|phone/password|18 passing tests|25 passing tests" docs
```

Expected: matches appear only in clearly labelled historical discussion or current evidence; no active document instructs an agent to implement passwords.

- [x] **Step 6: Record the consolidation location**

Root `docs/` is currently in a workspace that is not itself a Git repository. Do not claim these consolidated copies are committed. The former `app/docs/` copies remain recoverable from `unknown` repository history.

**Acceptance criteria:**
- A fresh agent finds every current project document under root `docs/`.
- No second documentation tree exists inside `backend/` or `app/`.
- Old password documents are unmistakably historical.
- Progress claims cite commands, date, and commit.
- Documentation says Flutter integration is the next separately approved phase.

**Verification:**
Run: `find /home/rahul/some-shit/docs -type f | sort && find /home/rahul/some-shit/app -path '*/docs/*' -type f`
Expected: the first command lists all canonical documents and the second produces no output.

---

## Final Verification Gate

The implementing agent must run and paste the complete output of:

```bash
cd /home/rahul/some-shit/backend
./scripts/run_tests.sh
./scripts/run_firebase_emulator_smoke.sh
git diff --check
git status --short

cd /home/rahul/some-shit/app
git diff --check
git status --short
```

Expected:

- formatting, lint, typing, migration checks, unit tests, integration tests, concurrency tests, and Firebase emulator smoke test pass;
- no test uses a production Firebase project or sends SMS;
- no uncommitted backend or documentation changes remain;
- the implementing agent reports final backend and documentation commit IDs;
- no Flutter implementation begins.

## Required Handoff

After the final verification gate, report:

1. tasks completed and commit IDs;
2. exact test counts and commands;
3. migration reset/refusal behavior verified;
4. Firebase emulator smoke result;
5. any deviation from this plan with justification;
6. remaining risks; and
7. the single next action: review the Flutter Firebase integration design and plan.
