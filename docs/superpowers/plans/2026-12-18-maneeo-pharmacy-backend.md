# Maneeo Pharmacy Backend (MVP) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A standalone FastAPI backend, `pharma/backend/`. With it, a UP pharmacy signs in by phone, records premises, licences, pharmacists and medicines, imports stock from CSV or XLSX, and publishes a public disclosure snapshot at `/api/public/p/<slug>`. It is deployed beside the POS backend on the same VPS.

**Architecture:** A modular FastAPI monolith that shares no code imports or tables with `backend/`. All tables live in the Postgres schema `pharma`, inside the existing Supabase database, with their own Alembic history. Disclosure rules are Python code. Publishing turns live data into a stored snapshot, built only from allowlisted fields, and the public API serves only that snapshot. Outer nginx routes `pharma.maneeo.shop/api/` to the new `pharma-api` container and caches public reads for 5 minutes.

**Tech Stack:** Python 3.13, FastAPI, SQLAlchemy 2 async with psycopg 3, Alembic, Pydantic v2 and pydantic-settings, firebase-admin, Pillow, openpyxl, structlog, pytest and pytest-asyncio with httpx, uv, ruff, mypy (strict).

**Spec:** `docs/superpowers/specs/2026-12-18-maneeo-pharmacy-mvp-design.md`. Read it first. This plan argues from it.

**Out of this plan:** the pharmacy frontend (landing page, owner dashboard, public page shell, QR signage). It gets its own design pass and plan once this API exists. Until then, `pharma.maneeo.shop/` serves a plain "coming soon" line. Also left out: pruning audit and publication history after 12 months (NFR-12). For now everything is kept, and a pruning script is due before November 2027.

## Global Constraints

- Work on branch `pharma-mvp`, never on `main`. Every commit message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- `pharma/backend` never imports from `backend/`, and `backend/` never imports from it. Shared code is **copied**. Imports inside pharma use the `src.` prefix, as in `backend/`, with `[tool.uv] package = false`.
- Every ORM table is in schema `pharma`. `Base.metadata = MetaData(schema="pharma", naming_convention=...)`. Never rely on `search_path`.
- Money is integer **paise** in the database and API. Quantities are integers. Timestamps are timezone-aware UTC, using `datetime.now(UTC)`.
- Tenant routes are `/api/premises/{premises_id}/...`. A missing, revoked or closed membership returns **404** `premises_not_found`, never 403. A staff member attempting an owner action gets **403** `owner_only`.
- Owner-only actions: invite or revoke members, change the slug, publish, unpublish, close the premises, and export.
- Error body (copied from POS): `{"error": {"code", "message", "details"}}`.
- Upload limit: `MAX_UPLOAD_BYTES = 5_242_880`. Import limit: `IMPORT_MAX_ROWS = 10_000`.
- Pool: `DB_POOL_SIZE = 5`, `DB_MAX_OVERFLOW = 5`, because pharma shares the Supabase pooler with POS.
- Both UP rules use `stock_display = "quantity"` and `stale_after_days = 7`.
- The public snapshot must never contain `purchase_cost`, licence documents, or `ptr`/`ptc` for retail premises.
- Test database: `pharma_db_test` on the local test Postgres (port 5434). The guard refuses any DB without `test` as a whole word in its name.
- **Quick test command ("PT"):** run from `pharma/backend`:
  `PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/pharma_db_test uv run --no-sync pytest -p asyncio -p anyio -q <path>`
- **Full check:** `pharma/backend/scripts/run_tests.sh` (migrate, `alembic check`, ruff format and lint, mypy strict, pytest). Run it before every commit.
- **Tasks that add tables** generate a migration with `uv run --no-sync alembic revision --autogenerate -m "<what>"`, review it, and run `alembic upgrade head` on the test DB.
- After code changes, run `graphify update .` from the repo root, as AGENTS.md asks.
- Check free RAM before running the full suite (memory note: check headroom first).

## Review Focus

1. **Real stock exports are messy.** Marg, Vyapar and Excel files can have title rows above the header, blank rows, a "Total" row at the bottom, one row per batch, `₹1,250.00` prices and `03/27` expiries. The expected behaviour is header detection, aggregation per medicine, and correct parsing. Tests are in Task 7.
2. **Phone numbers in many forms.** `98765 43210`, `+91-98765-43210` and `098765 43210` must all match the same invite. Normalise to `+919876543210`. Tests are in Task 2.
3. **The same medicine typed differently.** `" Dolo 650 "` and `"DOLO  650"` are one medicine, with no duplicate created. Tests are in Tasks 5 and 7.
4. **Pharmacy names in Hindi or with symbols.** Slug generation must still give a valid, unique, non-reserved slug. Tests are in Task 2.
5. **Double-clicked Publish or Confirm import.** The same idempotency key or job must produce exactly one publication or one set of movements. Tests are in Tasks 7 and 10.

---

### Task 1: Scaffold the pharma backend

**Files:**
- Create: `pharma/backend/pyproject.toml`, `uv.lock`, `README.md`, `alembic.ini`, `alembic/env.py`, `alembic/script.py.mako`, `alembic/versions/0001_pharma_schema.py`
- Create: `pharma/backend/src/main.py`, `src/shared/{__init__,config,database,errors,models,logging,middleware}.py`
- Create: `pharma/backend/scripts/run_tests.sh`, `tests/{__init__,conftest,db_guard,test_health}.py`

**Interfaces:**
- Produces:
  - `src.shared.config.get_settings() -> Settings`, with fields `ENVIRONMENT`, `DATABASE_URL` (default `postgresql+psycopg://postgres:postgres@localhost:5434/pharma_db`), `FIREBASE_PROJECT_ID`, `FIREBASE_CREDENTIALS_PATH`, `DB_POOL_SIZE=5`, `DB_MAX_OVERFLOW=5`, `DB_TIMEOUT_SECONDS=10.0`, `LOG_LEVEL`, `LOG_FORMAT`, `MAX_UPLOAD_BYTES`, `IMPORT_MAX_ROWS`
  - `src.shared.database.async_session_factory` and `get_db_session() -> AsyncGenerator[AsyncSession]`
  - `src.shared.models`: `Base`, `UUIDPrimaryKeyMixin`, `TimestampMixin`, `utc_now() -> datetime`
  - `src.shared.errors`: `AppException(code, message, status_code=400, details=None)` and subclasses `NotFound(code="not_found")` 404, `Unauthorized` 401, `Forbidden` 403, `Conflict` 409, `Unprocessable` 422, `Gone` 410, `PayloadTooLarge` 413, `UnsupportedMediaType` 415. Each takes `(code: str, message: str, details: dict | None = None)`.
  - `src.main.app`. Routers mount under `/api`. Health is at `/health/live` and `/health/ready` (`SELECT 1`).
  - Test fixtures `client: AsyncClient` (ASGITransport) and the autouse `clean_database` (TRUNCATE every table in schema `pharma` except `alembic_version`, CASCADE).

- [ ] **Step 1: Create branch `pharma-mvp`** with `git switch -c pharma-mvp`.
- [ ] **Step 2: Write the failing tests** in `tests/test_health.py`:

```python
async def test_live(client): r = await client.get("/health/live"); assert r.status_code == 200
async def test_ready_touches_db(client): r = await client.get("/health/ready"); assert r.json() == {"status": "ready"}
async def test_unknown_route_uses_error_shape(client):
    r = await client.get("/api/nope"); assert r.status_code == 404
def test_metadata_schema_is_pharma():
    from src.shared.models import Base; assert Base.metadata.schema == "pharma"
```

- [ ] **Step 3: Create the test database and run the tests to verify they fail.**
  - Create the database: `docker compose -f store/backend/compose-testing.yml exec -T postgres psql -U postgres -c "CREATE DATABASE pharma_db_test"`
  - Run PT `tests/test_health.py`. Expected: import errors.
- [ ] **Step 4: Implement the scaffold.**
  - **`pyproject.toml`:** mirror `store/backend/pyproject.toml` (ruff and mypy settings). Dependencies: fastapi, uvicorn[standard], sqlalchemy[asyncio], psycopg[binary], alembic, pydantic, pydantic-settings, firebase-admin, pillow, openpyxl, python-multipart, structlog, httpx. Dev: pytest, pytest-asyncio, ruff, mypy, types-openpyxl.
  - **Copied files:** copy `database.py`, `models.py` (with `Base.metadata` changed), the logging setup and `RequestContextMiddleware` from `store/backend/src/shared`. Leave out OpenTelemetry.
  - **`alembic/env.py`:** `include_schemas=True`, `version_table_schema="pharma"`, and an `include_object` filter that keeps only objects whose schema is `pharma`.
  - **`0001`:** `CREATE SCHEMA IF NOT EXISTS pharma`. Downgrade is a no-op.
  - **`run_tests.sh`:** mirror `store/backend/scripts/run_tests.sh`, but create `pharma_db_test` instead of `retail_db_test`.
  - **`conftest.py`:** copy the DB guard pattern from `store/backend/tests`.
- [ ] **Step 5: Run the full check.** Run `pharma/backend/scripts/run_tests.sh`. Expected: everything passes.
- [ ] **Step 6: Commit** with `git add pharma/backend` and `git commit -m "Scaffold the pharmacy backend in its own schema"`.

### Task 2: Identity, premises, members and audit

**Files:**
- Create: `src/identity/{models,firebase,dependencies,phone,router,schemas}.py`
- Create: `src/premises/{models,dependencies,slugs,router,schemas,members_router}.py`
- Create: `src/audit/{models,service}.py`
- Test: `tests/test_identity.py`, `tests/test_premises.py`, `tests/test_members.py`, `tests/test_isolation.py`
- Modify: `tests/conftest.py`, adding `auth_headers` and `create_premises` helpers

**Interfaces:**
- Produces:
  - `identity.phone.normalize_in_phone(raw: str) -> str` returns `+91XXXXXXXXXX` or raises `Unprocessable("invalid_phone")`
  - `identity.firebase`: `DecodedFirebaseToken`, `FirebaseTokenVerifier`, `FakeFirebaseTokenVerifier`, `get_token_verifier`, copied from `store/backend/src/identity/firebase.py`, verifier parts only
  - `identity.dependencies.get_current_user() -> AuthenticatedUser(id: UUID, phone_number: str)`. It only looks the user up and never creates one. Only `/auth/session` creates the `pharma.users` row, so other routes return 401 `account_not_found` when the row is missing. A user with `is_active=false` gets 403 `user_disabled`.
  - `premises.dependencies.PremisesContext(premises: Premises, user: AuthenticatedUser, role: Literal["owner","staff"])`, with property `actor -> str` returning `f"user:{user.id}"`
  - `premises.dependencies.get_premises_context(premises_id: UUID, ...) -> PremisesContext` and `require_owner(ctx) -> PremisesContext`
  - `premises.slugs.make_slug(name: str) -> str`, `RESERVED_SLUGS = {"app","api","p","admin","www","static","assets","health"}`, `SLUG_RE = r"^[a-z0-9](?:[a-z0-9-]{1,58}[a-z0-9])$"`
  - `audit.service.record_audit(db, *, premises_id: UUID, actor: str, action: str, entity_type: str, entity_id: UUID | None, before: dict | None = None, after: dict | None = None) -> None`. It adds the row to the session and does not commit.
  - Tables:
    - `users(firebase_uid unique, phone_number unique, is_active)`
    - `premises`, with every column in the spec's table
    - `memberships(premises_id, user_id null, invited_phone, role, status)`, unique on `(premises_id, user_id)`, plus a partial unique on `(premises_id, invited_phone) WHERE status='invited'`
    - `audit_events`
  - Routes:
    - `POST /api/auth/session` returns `{user_id, phone_number, premises: [{id, name, slug, role}]}` and accepts pending invites that match the phone
    - `POST /api/premises` returns 201 with a premises body and creates the owner membership
    - `GET /api/premises/{id}`, and `PATCH /api/premises/{id}` (slug change: owner only, 409 `slug_locked` once any publication exists, 409 `slug_taken`)
    - `GET`, `POST {phone, role:"staff"}` and `DELETE /{membership_id}` under `/api/premises/{id}/members`, all owner only. The owner can't revoke themself (409 `cannot_remove_owner`).
  - Allowed values: `jurisdiction` in `{"IN-UP"}`, `pharmacy_type` in `{"retail","hospital"}`.
  - Test helpers: `auth_headers(phone: str) -> dict[str,str]` registers a fake token and calls `/api/auth/session`; `create_premises(client, headers, **overrides) -> dict`.

- [ ] **Step 1: Write the failing tests.**

```python
# test_identity.py
@pytest.mark.parametrize("raw", ["9876543210", "+91 98765 43210", "+91-98765-43210", "098765 43210", "919876543210"])
def test_normalize_in_phone(raw): assert normalize_in_phone(raw) == "+919876543210"
def test_normalize_rejects_short(): with pytest.raises(Unprocessable): normalize_in_phone("12345")
async def test_session_creates_user_once(client): two calls with same token -> same user_id
async def test_route_without_session_is_401(client): fresh token, GET /api/premises/<uuid> -> 401 account_not_found

# test_premises.py
async def test_create_premises_makes_owner(client): POST -> 201, session lists it with role "owner"
def test_make_slug_hindi_name(): s = make_slug("श्री राम मेडिकल"); assert re.fullmatch(SLUG_RE, s) and s.startswith("pharmacy-")
def test_make_slug_ascii(): assert make_slug("Sharma Medical Store!") == "sharma-medical-store"
async def test_reserved_slug_rejected(client): slug="admin" -> 422 invalid_slug
async def test_duplicate_slug_is_409(client)
async def test_unknown_jurisdiction_422(client): jurisdiction="IN-MH" -> 422

# test_members.py
async def test_invite_then_login_by_other_phone_format(client): owner invites "98765 43210"; user with token phone "+919876543210" calls /auth/session -> premises listed, role "staff"
async def test_revoked_staff_gets_404_next_request(client)
async def test_staff_cannot_invite(client): -> 403 owner_only
async def test_owner_cannot_remove_self(client): -> 409

# test_isolation.py  (extend in later tasks)
async def test_member_of_a_cannot_read_b(client): GET /api/premises/{b} with A's staff -> 404 premises_not_found
async def test_audit_written_for_premises_create(db): one audit_events row action="premises.created"
```

- [ ] **Step 2: Run the tests to verify they fail.** Run PT `tests/test_identity.py tests/test_premises.py tests/test_members.py tests/test_isolation.py`. Expected: FAIL.
- [ ] **Step 3: Implement.**
  - **`make_slug`:** NFKD to ASCII, lowercase, non-alphanumeric runs to `-`, trim to 60 characters. If the result is shorter than 3 characters or reserved, use `pharmacy-` plus 6 random lowercase/digit characters. Uniqueness is handled by the router: on a collision with a generated slug, append `-2`, `-3`, and so on. An explicitly requested slug that collides gets 409 instead.
  - **Writes:** every mutating route calls `record_audit` in the same transaction.
  - **Migration:** generate it.
- [ ] **Step 4: Run the tests to verify they pass.** Run PT on the same files. Expected: PASS.
- [ ] **Step 5: Run the full check and commit** with the message "Add pharmacy sign-in, premises, members and audit".

### Task 3: File uploads

**Files:**
- Create: `src/files/{models,service,router}.py`
- Test: `tests/test_files.py`, plus `tests/fixtures/` with a small JPEG that has EXIF, a PNG, a PDF, a CSV and an XLSX

**Interfaces:**
- Consumes: `PremisesContext`, `record_audit`.
- Produces:
  - The `files` table: `id, premises_id, purpose, content_type, size_bytes, sha256, content (deferred bytea), is_public, publication_id null, created_at`
  - `files.service.Purpose = Literal["pharmacist_photo","licence_document","price_list","stock_import"]`
  - `files.service.store_upload(db, *, premises_id: UUID, purpose: Purpose, data: bytes) -> StoredFile`. It checks the type by magic bytes:
    - **pharmacist photos:** JPEG, PNG or WebP, re-encoded to JPEG (quality 85, longest side at most 1600 px, EXIF stripped)
    - **licence documents and price lists:** PDF, JPEG or PNG; images are re-encoded the same way
    - **stock imports:** XLSX (starts `PK\x03\x04`), or CSV (decodes as UTF-8 or UTF-8-SIG and contains no NUL)
    
    Too large gives 413 `file_too_large`. A wrong type gives 415 `unsupported_file_type`.
  - `files.service.make_public_copy(db, file: StoredFile, publication_id: UUID) -> StoredFile`
  - `files.service.get_private_file(db, premises_id, file_id) -> StoredFile` (404 if it belongs to another premises)
  - Routes: `POST /api/premises/{id}/files` (multipart `purpose`, `file`) returns `{id, purpose, content_type, size_bytes}`, and `GET /api/premises/{id}/files/{file_id}` returns the bytes with the stored content type.

- [ ] **Step 1: Write the failing tests:**
  - `test_photo_exif_stripped` (the re-encoded JPEG has no EXIF according to Pillow `getexif()`)
  - `test_photo_resized_to_1600`
  - `test_pdf_kept_as_is` (same sha256)
  - `test_exe_renamed_png_rejected_415`
  - `test_6mb_rejected_413`
  - `test_other_premises_file_404`
  - `test_csv_with_nul_rejected`
- [ ] **Step 2: Run them to verify they fail.** Run PT `tests/test_files.py`. Expected: FAIL.
- [ ] **Step 3: Implement** the functions above and generate the migration.
- [ ] **Step 4: Run the tests to verify they pass.** Run PT. Expected: PASS.
- [ ] **Step 5: Run the full check and commit** with the message "Store pharmacy uploads with type checks and clean images".

### Task 4: Licences and pharmacists

**Files:**
- Create: `src/credentials/{models,schemas,router}.py`
- Test: `tests/test_credentials.py`, and extend `tests/test_isolation.py`

**Interfaces:**
- Consumes: `PremisesContext`, `get_private_file` (the referenced file must belong to the same premises and have the right purpose), `record_audit`.
- Produces:
  - **The `licences` table:** `licence_type` (one of `form_20`, `form_21`, `other`), `number`, `holder_name`, `issued_on` (nullable), `valid_until` (nullable), `status` (`active` or `inactive`), `document_file_id` (nullable).
  - **The `pharmacists` table:** `name`, `registration_number`, `council` (default `"UP Pharmacy Council"`), `photo_file_id`, `assigned_from`, `assigned_until` (nullable), `status`, `publish_consent_at`. The API takes `publish_consent: bool`, and the server sets or clears `publish_consent_at`.
  - `credentials.models.is_active_pharmacist(p: Pharmacist, today: date) -> bool`: active means status is active and `assigned_until` is null or on or after today.
  - **Routes:** full CRUD under `/api/premises/{id}/licences` and `/api/premises/{id}/pharmacists`. Delete is real. Audit rows are written for every change.

- [ ] **Step 1: Write the failing tests:**
  - `test_create_and_list_licence`
  - `test_photo_must_be_pharmacist_photo_purpose` (422 `wrong_file_purpose`)
  - `test_photo_from_other_premises_404`
  - `test_consent_sets_timestamp_and_clears`
  - `test_is_active_pharmacist_past_assignment_false`
  - The isolation test, extended: A's member gets 404 on B's licences and pharmacists.
- [ ] **Step 2: Run them to verify they fail.**
- [ ] **Step 3: Implement** and generate the migration.
- [ ] **Step 4: Run them to verify they pass.**
- [ ] **Step 5: Run the full check and commit** with the message "Add licences and pharmacists".

### Task 5: Medicines and prices

**Files:**
- Create: `src/stock/{models,medicines,schemas,router}.py`, `src/shared/money.py`
- Test: `tests/test_medicines.py`, `tests/test_money.py`

**Interfaces:**
- Produces:
  - **The `medicines` table:** the spec's columns, plus `is_active` (default true) and `name_key` (text). There is a unique constraint on `(premises_id, name_key)` and a partial unique on `(premises_id, barcode) WHERE barcode IS NOT NULL`.
  - `stock.medicines.medicine_key(brand_name, strength, dosage_form, pack_size) -> str`: casefold, strip and collapse whitespace in each part, then join with `|`.
  - `shared.money.parse_rupees_to_paise(raw: str) -> int`: strips `₹`, `Rs`, `Rs.`, commas and spaces; uses `Decimal` with ROUND_HALF_UP to 2 places; raises `ValueError` on negative or non-numeric input.
  - **Routes:**
    - `POST/GET/PATCH /api/premises/{id}/medicines[/{mid}]`. GET is paginated with `?limit=50&offset=0&q=` (searching brand or generic, case-insensitive) and `&include_inactive=false`.
    - The response includes `on_hand` (nullable) and `warnings: list[str]`. `"sale_price_above_mrp"` is added when both prices are set and sale is above MRP.
    - There is no DELETE. Use `PATCH is_active=false`.
    - Setting any price stamps `price_effective_from` with today's Asia/Kolkata date and sets `price_source="manual"`.
  - `on_hand` is read-only through this API. Only Task 6 changes it.

- [ ] **Step 1: Write the failing tests:**
  - `test_same_medicine_different_spacing_is_409` (`" Dolo 650 "` and then `"DOLO  650"`, with the same strength, form and pack, gives 409 `medicine_exists`)
  - `test_on_hand_null_on_create`
  - `test_sale_above_mrp_warns_not_rejects`
  - `test_negative_price_422`
  - `test_list_paginates_and_searches_generic`
  - `test_parse_rupees`, parametrised: `"₹1,250.00"` gives 125000, `"Rs. 12.5"` gives 1250, `"0.005"` gives 1, and `"-3"` and `"abc"` raise `ValueError`
- [ ] **Step 2: Run them to verify they fail.**
- [ ] **Step 3: Implement** and generate the migration.
- [ ] **Step 4: Run them to verify they pass.**
- [ ] **Step 5: Run the full check and commit** with the message "Add medicines and prices".

### Task 6: Stock ledger

**Files:**
- Create: `src/stock/ledger.py`, `src/stock/movements_router.py`
- Test: `tests/test_ledger.py`

**Interfaces:**
- Consumes: `Medicine`, `PremisesContext`, `record_audit`.
- Produces:
  - **The `stock_movements` table**, with the spec's columns.
  - **`stock.ledger.apply_movement(...) -> StockMovement`.** Parameters: `db, *, premises_id: UUID, medicine_id: UUID, kind: Literal["opening","receipt","issue","adjustment","count"], quantity: int, actor: str, batch_no: str | None = None, expiry_date: date | None = None, reason: str | None = None, import_job_id: UUID | None = None`. Behaviour:
    - Lock the medicine row with `SELECT ... FOR UPDATE`.
    - **Opening and count:** `quantity` is the new absolute value and must be at least 0, and the delta is new minus old (old counts as 0 when unknown). An opening when `on_hand` is not null gives 409 `opening_exists`.
    - **Receipt and issue:** `quantity` must be above 0. Receipt adds it, issue subtracts it.
    - **Adjustment:** the delta is `quantity`, which must not be 0.
    - **Unknown stock:** a receipt, issue or adjustment while `on_hand` is null gives 409 `stock_unknown`.
    - **Negative stock:** a result below 0 gives 409 `insufficient_stock`.
    - **Write:** set `medicines.on_hand`, write the movement with `resulting_on_hand`, and add an audit row. The function does not commit.
  - **Routes:**
    - `POST /api/premises/{id}/stock-movements` applies a movement and commits
    - `GET` on the same path is paginated and filterable by `medicine_id`
    - `POST /api/premises/{id}/stock/confirm` sets `premises.stock_verified_at = now`, adds audit action `stock.confirmed`, and returns `{stock_verified_at}`

- [ ] **Step 1: Write the failing tests:**
  - `test_receipt_on_unknown_is_409`
  - `test_opening_then_issue`
  - `test_issue_below_zero_409_and_on_hand_unchanged`
  - `test_count_sets_absolute_and_records_delta`
  - `test_on_hand_equals_ledger_sum_after_mixed_movements` (after six movements, `on_hand` equals the sum of the deltas)
  - `test_count_does_not_touch_stock_verified_at`
  - `test_confirm_sets_stock_verified_at`
  - `test_concurrent_issues_never_go_negative`: two `asyncio.gather` issues of 6 on a stock of 10 give exactly one 409.
- [ ] **Step 2: Run them to verify they fail.**
- [ ] **Step 3: Implement** and generate the migration.
- [ ] **Step 4: Run them to verify they pass.**
- [ ] **Step 5: Run the full check and commit** with the message "Add the stock ledger".

### Task 7: Spreadsheet import

**Files:**
- Create: `src/imports/{models,parse,mapping,validate,service,router}.py`
- Test: `tests/test_import_parse.py`, `tests/test_import_flow.py`, plus fixtures: `marg_like.xlsx` (two title rows, one batch per row, a Total row), `simple.csv`, `errors.csv`

**Interfaces:**
- Consumes: `store_upload` (purpose `stock_import`), `medicine_key`, `parse_rupees_to_paise`, `apply_movement`, `record_audit`.
- Produces:
  - **The `import_jobs` table**, with the spec's columns plus `parsed_rows JSONB`, `duplicate_of_job_id`, `result JSONB`, and `idempotency` handled by job status.
  - **`imports.parse.read_table(data: bytes, content_type: str) -> list[list[str]]`.** CSV uses `utf-8-sig`. XLSX uses openpyxl `read_only=True, data_only=True` on the first sheet. Cells become stripped strings, and dates become ISO strings.
  - **`imports.mapping.TARGETS`**, in this order: brand_name\*, generic_name, strength, dosage_form, manufacturer, pack_size, unit, barcode, quantity\*, batch_no, expiry_date, mrp, sale_price, ptr, ptc, purchase_cost. The starred fields are required.
  - **`imports.mapping.HEADER_ALIASES: dict[str, tuple[str, ...]]`.** Each header is matched case-insensitively after stripping punctuation:

    | Target | Aliases |
    |---|---|
    | brand_name | item name, product, product name, medicine, item, name, दवा |
    | generic_name | generic, salt, composition |
    | manufacturer | company, mfr, mfg, manufacturer |
    | pack_size | pack, packing, pack size |
    | quantity | qty, quantity, stock, closing stock, cl stock, balance, मात्रा |
    | batch_no | batch, batch no |
    | expiry_date | expiry, exp, exp date |
    | mrp | mrp, m r p |
    | sale_price | rate, sale rate, selling price |
    | ptr | ptr |
    | ptc | ptc |
    | purchase_cost | purchase rate, p rate, cost, purchase price |

    The remaining targets match their own name.
  - **`imports.mapping.find_header(rows) -> tuple[int, dict[str, int]]`.** It scans the first 10 rows and picks the first row that matches at least 2 targets, including brand_name or quantity. If none matches, it raises `Unprocessable("header_not_found")`.
  - **`imports.validate.parse_expiry(raw: str) -> date`.** It accepts `MM/YY`, `MM/YYYY`, `MMM-YY`, `YYYY-MM-DD` and `DD/MM/YYYY`. Month-only formats resolve to the last day of the month.
  - **`imports.validate.validate_rows(rows, header_idx, mapping) -> ValidationResult(items: list[ImportItem], errors: list[RowError])`.**
    - Blank rows are skipped.
    - A row whose brand cell, or first cell, starts with "total" (case-insensitive) is skipped.
    - Rows with the same `medicine_key` are **aggregated**: quantities are summed, and the batch number and expiry are kept only when the medicine has a single row.
    - `RowError(row: int, column: str, message: str)`, where `row` is the 1-based row number in the file.
  - **Routes:**
    - **`POST /api/premises/{id}/imports`** takes multipart `file`, `mode`, and an optional `mapping` JSON. It returns the `ImportPreview`:

      ```
      {job_id, mode, row_count, new_medicines, updated_medicines,
       error_count, errors (first 50), mapping, duplicate_of_job_id,
       unlisted_count}
      ```

      `unlisted_count` applies to `full_replace` only. It counts active medicines with known stock that are missing from the file.
    - **`GET .../imports/{job}`** returns the job.
    - **`GET .../imports/{job}/errors.csv`** returns the error rows as CSV.
    - **`POST .../imports/{job}/confirm`** takes `{zero_unlisted: bool = false, allow_duplicate: bool = false}`:
      - `error_count > 0` gives 422 `import_has_errors`.
      - A job that is already applied returns the stored `result` with 200 and writes nothing.
      - A duplicate without `allow_duplicate` gives 409 `duplicate_import`.
      - A file with more than `IMPORT_MAX_ROWS` rows gives 422 `too_many_rows`, at upload time.
  - **`imports.service.apply_import(db, ctx, job) -> ImportResult(created: int, updated: int, movements: int, zeroed: int)`**, in a single transaction:
    1. Lock the job row.
    2. Create or match medicines by key.
    3. Write prices from the file with `price_source=f"import:{job.id}"`.
    4. **Incremental mode:** write an `opening` movement when stock is unknown, otherwise a `receipt`.
    5. **`full_replace` mode:** write a `count` movement for each listed medicine, plus `count` movements to 0 for unlisted medicines only when `zero_unlisted` is set. Then set `premises.stock_verified_at = now`.
    6. Set `status="applied"` and store the result.

- [ ] **Step 1: Write the failing tests:**
  - `test_marg_like_header_found_on_row_3`
  - `test_total_row_skipped`
  - `test_batches_aggregated_quantity_summed`
  - `test_parse_expiry`, parametrised: `"03/27"` gives 2027-03-31, `"Mar-27"` gives 2027-03-31, `"2027-03-15"` gives itself, `"15/03/2027"` gives 2027-03-15
  - `test_hindi_headers_map`
  - `test_bad_quantity_row_error_reports_file_row_number`
  - `test_confirm_with_errors_422`
  - `test_confirm_twice_writes_once` (the movement count is unchanged after the second confirm)
  - `test_same_file_again_needs_allow_duplicate`
  - `test_full_replace_leaves_unlisted_without_flag`
  - `test_full_replace_zeroes_unlisted_with_flag`
  - `test_full_replace_sets_stock_verified_at`
  - `test_incremental_does_not_set_stock_verified_at`
  - `test_existing_medicine_matched_case_insensitively`
  - `test_10001_rows_rejected`
- [ ] **Step 2: Run them to verify they fail.**
- [ ] **Step 3: Implement** and generate the migration.
- [ ] **Step 4: Run them to verify they pass.**
- [ ] **Step 5: Run the full check and commit** with the message "Import stock from CSV and XLSX with preview and confirm".

### Task 8: Manufacturer price lists

**Files:**
- Create: `src/pricing/{models,router,schemas}.py`
- Test: `tests/test_price_lists.py`

**Interfaces:**
- Produces:
  - **The `price_lists` table:** `manufacturer`, `title`, `version_label`, `effective_from`, `file_id` (a file with purpose `price_list`), and `is_public` (default true).
  - **Routes:** CRUD under `/api/premises/{id}/price-lists`. Deleting a list doesn't delete its file.
- [ ] **Step 1: Write the failing tests:** `test_create_requires_price_list_file`, `test_list_sorted_by_effective_from_desc`, and an isolation case.
- [ ] **Steps 2 to 5:** run the tests to see them fail, implement and migrate, run them to see them pass, then run the full check and commit with the message "Add manufacturer price lists".

### Task 9: Disclosure rules as code

**Files:**
- Create: `src/publishing/rules/{__init__,fields,base,in_up_retail_v1,in_up_hospital_v1,registry}.py`
- Test: `tests/test_rules.py`

**Interfaces:**
- Produces:
  - **`fields.PUBLISHABLE_FIELDS: Mapping[Section, frozenset[str]]`**, where `Section = Literal["premises","licences","pharmacists","stock","price_lists"]`:

    | Section | Fields |
    |---|---|
    | premises | name, address, district, pharmacy_type, contact_phone |
    | licences | licence_type, number, holder_name, valid_until |
    | pharmacists | name, registration_number, council, photo |
    | stock | brand_name, generic_name, strength, dosage_form, manufacturer, pack_size, unit, quantity, availability, mrp, sale_price, ptr, ptc |
    | price_lists | manufacturer, title, version_label, effective_from, file |

    `fields.HOSPITAL_ONLY = frozenset({"ptr","ptc"})`.
  - **`base.CheckCode`** is a Literal of: `"licence_present"`, `"licence_expiring"`, `"pharmacist_present"`, `"pharmacist_photo"`, `"has_stock_items"`, `"stock_fresh"`, `"medicine_prices"`.
  - **`base.Check`** is a frozen dataclass: `code: CheckCode`, `blocking: bool`, `licence_forms: frozenset[str] = frozenset()`, `price_fields: frozenset[str] = frozenset()`.
  - **`base.Rule`** is a frozen dataclass: `id`, `jurisdiction`, `pharmacy_type`, `effective_from: date`, `source_note: str`, `public: Mapping[Section, frozenset[str]]`, `checks: tuple[Check, ...]`, `stock_display: Literal["quantity","availability"]`, `stale_after_days: int`.
  - **`in_up_retail_v1.RULE`:**
    - id `in-up-retail-v1`, effective 2026-11-01
    - `source_note = "UP FSDA circular FSDA/OC/2026-27/3208 (06.10.2026), as reported; signed order not seen"`
    - Checks:
      - `licence_present` (blocking, forms `form_20` and `form_21`; needs an active licence that isn't expired)
      - `licence_expiring` (warning, within 30 days)
      - `pharmacist_present` (blocking: at least one active pharmacist with consent)
      - `pharmacist_photo` (blocking: every publishable pharmacist has a photo)
      - `has_stock_items` (blocking: at least one active medicine with known stock)
      - `stock_fresh` (warning)
    - Public fields:
      - premises: name, address, district, contact_phone
      - licences: all four fields
      - pharmacists: name, registration_number, council, photo
      - stock: brand_name, generic_name, strength, dosage_form, manufacturer, pack_size, unit, quantity
      - price_lists: all fields
    - `stock_display="quantity"`, `stale_after_days=7`
  - **`in_up_hospital_v1.RULE`:** the same as retail, plus `ptr` and `ptc` in the public stock fields, and a blocking `medicine_prices` check with `price_fields={"ptr","ptc"}`. Build it with `dataclasses.replace` on the retail rule.
  - **`registry.RULES: tuple[Rule, ...]`.**
  - **`registry.rule_for(jurisdiction: str, pharmacy_type: str, on: date) -> Rule`** picks the latest `effective_from` that is on or before `on`, and raises `NoRuleError` if there is none.
  - **`registry.rule_by_id(rule_id: str) -> Rule`.**

- [ ] **Step 1: Write the failing tests:**
  - `test_rule_ids_unique`
  - `test_rules_only_use_publishable_fields`
  - `test_retail_rules_never_publish_hospital_only_fields`
  - `test_no_rule_publishes_purchase_cost` (it's absent from `PUBLISHABLE_FIELDS` entirely)
  - `test_rule_for_picks_latest_effective` (register a temporary v2 dated in the future: today gives v1, and the future date gives v2)
  - `test_rule_for_before_effective_raises`
  - `test_up_rules_show_quantity`
- [ ] **Steps 2 to 5:** run the tests to see them fail, implement, run them to see them pass, then run the full check and commit with the message "Define the UP disclosure rules in code".

### Task 10: Readiness, preview, publish and public API

**Files:**
- Create: `src/publishing/{data,readiness,snapshot,service,router,public_router}.py`, and a `publications` model in `src/publishing/models.py`
- Test: `tests/test_readiness.py`, `tests/test_snapshot.py`, `tests/test_publish.py`, `tests/test_public.py`, and extend `tests/test_isolation.py`

**Interfaces:**
- Consumes: the rules registry, `make_public_copy`, the credentials, stock and pricing models, and `record_audit`.
- Produces:
  - **The `publications` table:** the spec's columns, with `rule_id` stored as text, plus `idempotency_key` (UUID, unique per premises) and `stock_verified_at`.
  - **`data.PremisesData`:** frozen dataclasses for the premises, licences, pharmacists, active medicines, price lists and `stock_verified_at`, loaded by `data.load_premises_data(db, premises_id) -> PremisesData`.
  - **`readiness.Finding`:** `code: str`, `blocking: bool`, `message: str`, `details: dict`.
  - **`readiness.evaluate(rule: Rule, data: PremisesData, today: date) -> list[Finding]`** is a pure function. It runs the rule's checks, and also adds:
    - a non-blocking `unknown_stock_items` finding, with the count of medicines whose stock is unknown
    - a non-blocking `sale_price_above_mrp` finding, with the count
    
    `stock_fresh` fails when `stock_verified_at` is null or older than `stale_after_days`.
  - **`snapshot.build(rule: Rule, data: PremisesData, file_url: Callable[[UUID], str], now: datetime) -> dict`** is a pure function:
    - The output is `{"schema": 1, "rule_id", "stock_display", "premises": {...}, "licences": [...], "pharmacists": [...], "stock": [...], "price_lists": [...]}`.
    - Each section contains **only** the keys in `rule.public[section]`. The `address` field joins the address lines, city and pincode.
    - Only licences and pharmacists that are active (pharmacists also need consent) are included. Stock covers active medicines with known `on_hand`, sorted by brand_name casefolded.
    - `quantity` is `on_hand`, and `availability` is `"available"` when on_hand is above 0, otherwise `"out_of_stock"`. Money stays in paise.
    - Photo and price-list file fields become `file_url(file_id)`.
  - **`service.publish(db, ctx, idempotency_key: UUID) -> Publication`:**
    1. A repeated key returns the existing publication.
    2. Pick the rule with `rule_for(..., today_ist)`.
    3. If any blocking finding exists, set `last_publish_error` to the finding codes in its own transaction, then raise `Unprocessable("publish_blocked", details={"findings": [...]})`.
    4. Otherwise, in a single transaction: insert the publication (sequence is the maximum plus 1), make public copies of the referenced files linked to it, build the snapshot with `file_url = lambda fid: f"/api/public/files/{public_id}"`, set `current_publication_id`, clear `last_publish_error`, and add audit action `publication.published`.
    5. On any exception, roll back and record `last_publish_error = "internal_error"`. The previous publication stays current.
  - **`service.unpublish(db, ctx) -> None`.**
  - **Routes:**
    - `GET /api/premises/{id}/readiness` returns `{rule_id, findings, can_publish}`
    - `GET .../publication/preview` returns `{rule_id, snapshot, findings}`, with private file URLs
    - `POST .../publication` (owner only, `Idempotency-Key` header required, otherwise 422 `idempotency_key_required`) returns 201 with `{id, sequence, published_at}`
    - `DELETE .../publication` (owner only)
    - `GET .../publications` returns a paginated list without snapshots
    - `GET .../publications/{pid}` returns one publication with its snapshot
  - **Public routes (no auth):**
    - `GET /api/public/p/{slug}` returns `{slug, published_at, stock_verified_at, is_stale, snapshot}` with `Cache-Control: public, max-age=300`. It returns 404 `page_not_found` for an unknown or unpublished slug, and 410 `page_unavailable` for a suspended or closed premises.
    - `GET /api/public/files/{id}` serves a file only when it is public **and** its `publication_id` is the premises' current publication **and** the premises isn't suspended or closed. Otherwise it returns 404.

- [ ] **Step 1: Write the failing tests:**
  - **Snapshot (unit, no DB):**
    - `test_snapshot_keys_subset_of_rule_public` (for each section, the item keys are a subset of the rule's fields)
    - `test_retail_snapshot_has_no_ptr_ptc_or_cost`
    - `test_hospital_snapshot_has_ptr_ptc`
    - `test_inactive_or_unconsented_pharmacist_excluded`
    - `test_unknown_stock_medicine_excluded`
    - `test_quantity_display`
  - **Readiness (unit):**
    - `test_missing_form20_or_21_blocks`
    - `test_expired_licence_blocks`
    - `test_pharmacist_without_photo_blocks`
    - `test_stale_stock_warns_not_blocks`
    - `test_hospital_missing_ptc_blocks`
  - **Publish (DB):**
    - `test_publish_blocked_records_last_publish_error`
    - `test_publish_then_public_page`
    - `test_same_idempotency_key_one_publication`
    - `test_failure_mid_publish_keeps_previous` (monkeypatch `snapshot.build` to raise on the second publish; the public page still serves sequence 1)
    - `test_republish_does_not_move_stock_verified_at`
    - `test_staff_cannot_publish_403`
    - `test_slug_locked_after_publish`
  - **Public:**
    - `test_stale_flag_after_8_days` (freeze `stock_verified_at` 8 days back)
    - `test_suspended_is_410`
    - `test_unpublished_is_404`
    - `test_old_publication_photo_not_served_after_republish`
    - `test_private_file_not_served_publicly`
    - `test_cache_control_header`
- [ ] **Steps 2 to 5:** run the tests to see them fail, implement and migrate, run them to see them pass, then run the full check and commit with the message "Publish disclosure snapshots and serve public pages".

### Task 11: Export, close premises and admin scripts

**Files:**
- Create: `src/exports/router.py`, `src/admin/cli.py` (run as `python -m src.admin.cli`)
- Modify: `src/premises/router.py`, adding close
- Test: `tests/test_exports.py`, `tests/test_admin_cli.py`, `tests/test_close.py`

**Interfaces:**
- Produces:
  - **Export routes** (all owner only):
    - `GET /api/premises/{id}/export/medicines.csv` (every medicine column, including `purchase_cost`, because the owner owns this data)
    - `.../export/movements.csv`
    - `.../export/publications.json` (with snapshots)
    - `.../export/audit.json`
  - **`POST /api/premises/{id}/close`** (owner only, body `{confirm_slug}` matching the slug, otherwise 422) sets `closed_at`, clears `current_publication_id`, and writes an audit row. The premises then returns 404 on private routes and 410 publicly.
  - **CLI commands:**
    - `suspend --slug S --reason R --admin NAME`
    - `unsuspend --slug S --admin NAME`
    - `find --slug S | --phone P`, which prints the premises id, name, owner phone and status
    
    Each command writes an audit row with actor `f"admin:{NAME}"`.
- [ ] **Step 1: Write the failing tests:**
  - `test_export_excludes_other_premises`
  - `test_staff_cannot_export_403`
  - `test_movements_csv_has_header_and_rows`
  - `test_close_requires_matching_slug`
  - `test_closed_is_404_private_410_public`
  - `test_cli_suspend_then_public_410_and_audit_row`
  - `test_cli_find_by_phone_normalises`
- [ ] **Steps 2 to 5:** run the tests to see them fail, implement, run them to see them pass, then run the full check and commit with the message "Add exports, closing a premises and admin commands".

### Task 12: Container, compose, nginx and CI

**Files:**
- Create: `pharma/backend/Dockerfile`
- Modify: `store/backend/compose.yml`, `.github/workflows/deploy.yml`, `pharma/backend/README.md` (adding run, test and deploy notes and the manual steps below)

**Interfaces:**
- Consumes: `src.main:app` and the Alembic setup.
- Produces:
  - The image `ghcr.io/rahul-jha-2001/maneeo-pharma-api:<sha>`.
  - The compose services `pharma-migrate` and `pharma-api`.

- [ ] **Step 1: Write the Dockerfile.** Mirror `store/backend/Dockerfile`, without `libgomp1`. Use uv sync `--no-dev`, run as user 10001, set `CMD uvicorn src.main:app --host 0.0.0.0 --port 8080 --workers 1`, and copy `alembic`, `alembic.ini` and `src`.
- [ ] **Step 2: Check the image builds and runs locally.**
  - Build: `docker build -t pharma-api:dev pharma/backend`
  - Run: `docker run --rm -e DATABASE_URL=postgresql+psycopg://postgres:postgres@host.docker.internal:5434/pharma_db_test --add-host=host.docker.internal:host-gateway -p 8090:8080 pharma-api:dev`, then `curl -s localhost:8090/health/ready`
  - Expected: `{"status":"ready"}`
- [ ] **Step 3: Add the services to `compose.yml`.**
  - **`pharma-migrate`:** a copy of `migrate` with `image: ${MANEEO_PHARMA_IMAGE:?...}` and the same retry loop.
  - **`pharma-api`:** depends on `pharma-migrate` (completed successfully) and `resolver`. Use the same dns, logging and healthcheck as `api`, with `restart: unless-stopped` and `OTEL_ENABLED` unset.
  - Do **not** add `pharma-api` to nginx's `depends_on`. A broken pharmacy service must never stop nginx, which would take `maneeo.shop` and the shop API down with it.
- [ ] **Step 4: Phase 1 of nginx (safe without a certificate).**
  - Add `PHARMA_HOST: ${PHARMA_HOST:-pharma.maneeo.shop}` to nginx's environment.
  - Add `$${PHARMA_HOST}` to the `server_name` of the port-80 redirect block, so certbot's webroot challenge works for it.
  - Don't add the 443 block yet. nginx won't start while the certificate file is missing.
- [ ] **Step 5: Update `deploy.yml`.**
  - Add `pharma/**` to the trigger paths.
  - Add a `test-pharma` job, a copy of `test` with `working-directory: pharma/backend`, `POSTGRES_DB: pharma_db_test`, a matching `DATABASE_URL` and `cache-dependency-glob: pharma/backend/uv.lock`.
  - Make `build-and-push` depend on `[test, test-pharma]`, and build and push `PHARMA_IMAGE` from context `./pharma/backend`.
  - In the deploy script:
    - add `pharma-api` and `pharma-migrate` to the override's services
    - mount the Firebase credential into `pharma-api` as well
    - write `PHARMA_HOST` to `compose.env`
  - In `rollout.sh`:
    - take the pharma image as the 4th argument, export it as `MANEEO_PHARMA_IMAGE`, and pass it from the ssh call
    - after the API check, run the same health check against `pharma-api`
- [ ] **Step 6: Validate locally.**
  - Run `docker compose -f store/backend/compose.yml config -q` with dummy env values set. Expected: no output, exit 0.
  - Run `python -c "import yaml,sys; yaml.safe_load(open('.github/workflows/deploy.yml'))"`. Expected: exit 0.
- [ ] **Step 7: Commit** with the message "Deploy the pharmacy API beside the shop backend".
- [ ] **Step 8: Manual steps for the user.** These are not automated; write them into `pharma/backend/README.md` and report them at the end:
  1. Check free RAM on the VPS (`free -h`). There should be at least 300 MB free for `pharma-api`.
  2. Add a DNS A record for `pharma.maneeo.shop` pointing at the VPS.
  3. Merge and deploy (phase 1).
  4. On the VPS, issue the certificate: `docker compose -p maneeo run --rm certbot certonly --webroot -w /var/www/certbot -d pharma.maneeo.shop`.
  5. In the Firebase console, register a web app, and add `pharma.maneeo.shop` to the authorized domains.
- [ ] **Step 9: Phase 2 of nginx (after the certificate exists).**
  - At the top of the nginx template, add:
    - `proxy_cache_path /var/cache/nginx/pharma levels=1:2 keys_zone=pharma_public:10m max_size=200m inactive=7d use_temp_path=off;`
    - `limit_req_zone $binary_remote_addr zone=pharma_api:10m rate=10r/s;`
  - In that server block, resolve the upstream at request time, so nginx still starts while `pharma-api` is down. Use Docker's resolver, `resolver 127.0.0.11 valid=10s;`, and `set $$pharma_upstream http://pharma-api:8080;`, then use `proxy_pass $$pharma_upstream;` everywhere below in place of a literal host.
  - Add a 443 `server` block for `$${PHARMA_HOST}` with the certificate at `/etc/letsencrypt/live/$${PHARMA_HOST}/` and `client_max_body_size 6m`.
  - In that block, compress the API's JSON: the public page downloads the shop's whole published stock in one response (about 480 KB raw for 2,000 medicines). Add `gzip on; gzip_vary on; gzip_proxied any; gzip_min_length 1024; gzip_comp_level 5; gzip_types application/json;`. The static files are already compressed by the frontend container's nginx.
  - Its locations:
    - **`location /api/public/`:** `proxy_pass http://pharma-api:8080`, `proxy_cache pharma_public`, `proxy_cache_valid 404 410 1m`, `proxy_cache_use_stale error timeout updating http_500 http_502 http_503 http_504`, `proxy_cache_lock on`, `add_header X-Cache-Status $$upstream_cache_status`, and `limit_req zone=pharma_api burst=20 nodelay`
    - **`location /api/`:** the same `proxy_pass` with `limit_req`, and no cache
    - **`location = /health/ready`:** `proxy_pass` to pharma-api
    - **`location /`:** `proxy_pass http://frontend:80; proxy_http_version 1.1; proxy_set_header Host $$host; proxy_set_header X-Forwarded-Proto $$scheme;`. No cache is needed, since the frontend sets its own `Cache-Control`.
  - Commit with the message "Serve the pharmacy API at pharma.maneeo.shop", deploy, then check:
    - `curl -sI https://pharma.maneeo.shop/api/public/p/nope` shows `404` and `X-Cache-Status`
    - `curl -s https://pharma.maneeo.shop/health/ready` shows `{"status":"ready"}`
