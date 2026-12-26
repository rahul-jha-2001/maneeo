# Maneeo Pharmacy MVP: backend and hosting design (2026-12-18)

Status: approved 2026-12-18, not built.
Source requirements: `Maneeo_Pharmacy_SRS_v0.2 (1).docx` (repo root), referred to below as "the SRS".

## Why

The reported UP FSDA directive is expected to require pharmacies to publish disclosures online: identity, licence, pharmacist and stock. Maneeo Pharmacy gives them a free website and basic stock management in its place, as a way to bring pharmacies into the Maneeo ecosystem. This is an MVP. Build the smallest thing that lets a pharmacy go from sign-up to a published public page with a QR code, and keep it simple.

**Success for the MVP:** a pharmacy can do all of the following without payment and without a Maneeo POS account:

1. registers
2. adds its premises, licences and pharmacists
3. uploads its stock
4. previews the public page
5. publishes it
6. prints a QR code that opens the public page on a phone

## Goals

- Every SRS P0 flow above works, minus the cuts listed below.
- Private data (purchase costs, licence scans, unpublished fields) never appears on a public page.
- Cross-tenant isolation: staff of pharmacy A cannot read or change anything of pharmacy B.
- A failed publish leaves the previous public page untouched.
- Disclosure rules live in one place in the code and can change without touching anything else.

## Non-goals

- Everything the SRS marks P1 or P2: POS integration (FR-21/22), reminders (FR-23), shared price-list library (FR-12), and combining several procurement prices for hospitals.
- Everything the SRS puts out of scope: billing, prescriptions, patient records, ordering, payments, etc.
- Performance and availability engineering beyond the basics. There is no CDN, no separate worker and no separate database project.

## Anti-goals (failure even if it works)

- The public site is presented as "government-certified compliant". Label it **readiness**, never certification (FR-19). Don't market it as compliant until the signed FSDA circular has been reviewed (SRS §12).
- The pharmacy code reaches into the POS backend's code or tables, or the reverse.
- Re-publishing unchanged data makes stale stock look fresh (FR-16).

## Cuts agreed for the MVP (2026-12-18)

These SRS items are deliberately left out or reduced:

| SRS item | MVP instead |
|---|---|
| FR-07 shared catalogue and reviewed matching | Each premises keeps its own medicine list. |
| FR-06 admin screens | Admin tasks are CLI scripts run on the server: suspend or unsuspend a page, look up a tenant. Each script writes an audit event. |
| NFR-11 rules changeable without a redeploy | Rules are versioned Python code. A rule change ships through the normal push-to-main deploy (user decision 2026-12-18). |
| NFR-01 malware scanning | Uploads are checked for type (by content, not just extension) and size only. Images are re-encoded. |
| FR-02 organization above premises | No organization table. An owner with two shops has two premises and two memberships. |
| Pharmacist as a separate login | The owner (or staff) maintains pharmacist records. |
| FR-18 server-made PDF | A printable page with the QR code, generated in the browser. |
| Separate import worker | Imports run synchronously in the request, capped at 10,000 rows. |
| Object storage | Files are stored in Postgres, as the POS backend already does for product images. |
| NFR load, restore and accessibility tests | Not part of the build. They remain release gates before public launch (SRS §11). |
| FR-01 email login | Phone (Firebase) only. |

## Approaches considered

1. **Add pharmacy modules to the existing `backend/`.** This would reuse login, stores and inventory directly. Rejected for four reasons:
   - The public pages would go down with every POS deploy or bot memory spike.
   - Medicine fields would get mixed into the kirana `Product` model.
   - It contradicts SRS §2.
   - The reusable parts are infrastructure, not pharmacy logic.
2. **A fully separate project** (own repo, server, CI and login). Rejected: too much upkeep for one developer at MVP stage.
3. **Chosen: a separate backend app in this repo, on the same VPS, deployed by the same pipeline.** It uses a `pharma` schema in the existing Supabase database and is served by the existing frontend container at `pharma.maneeo.shop`. The user decided this on 2026-12-18, and chose the same-database schema over a separate Supabase project to keep the MVP simple. The schema can later move to its own database with one `pg_dump`.

## Hosting and request flow

```
browser ──► pharma.maneeo.shop  (outer nginx in store/backend/compose.yml, new server block + cert)
              ├─ /api/public/*  ──► pharma-api  (nginx proxy_cache 5 min, serve stale on error)
              ├─ /api/*         ──► pharma-api  (no cache)
              └─ everything else ─► frontend container (Host: pharma.maneeo.shop)
                                     ├─ /            pharmacy landing page
                                     ├─ /app/...     owner dashboard
                                     └─ /p/<slug>    public page shell; reads /api/public/p/<slug>
pharma-api ──► Supabase Postgres (same DATABASE_URL), tables in schema `pharma` only
```

- **One origin for the site and the API**, so no CORS and only one new certificate (`pharma.maneeo.shop`). DNS: add an A record to the VPS. The first certificate is issued with certbot by hand, the way the existing ones were. Renewal is already automatic.
- **Public reads are cached by the outer nginx** (`proxy_cache_valid 200 5m; proxy_cache_use_stale error timeout updating`). A short API restart then doesn't break public pages, and each publish shows up within 5 minutes (NFR-06).
- **Rate limits and upload size.** Add `limit_req` on `/api/` (e.g. 10 r/s per IP, burst 20). Set `client_max_body_size 6m`.
- **Frontend container.** It keeps one image. Its `nginx.conf` gains a `server_name pharma.maneeo.shop` block with its own document root (`/usr/share/nginx/pharma`), built from a new `frontend/pharma/` source folder by the existing build script. That block's CSP must allow Firebase Auth and reCAPTCHA (Google domains) for phone login. It is a separate block, so the main site keeps its strict CSP.
- **Dashboard tech (builder's call within this constraint).** Plain HTML and vanilla JS modules, matching the current site, with no framework. The Firebase JS SDK and a small QR library are vendored, not loaded from a CDN. Page and visual design get their own design pass. This doc fixes only hosting and the API.

## Code layout

```
pharma/backend/
  Dockerfile  pyproject.toml  uv.lock  alembic.ini
  alembic/            # own history; version table pharma.alembic_version
  scripts/            # admin CLI: suspend, unsuspend, find_tenant
  src/                # imports are `src.<module>`, like backend/, so copied files keep their imports
    main.py
    shared/           # copied from store/backend/src/shared: database, errors, observability, money
    identity/         # Firebase token check (copied), users, memberships, invites
    premises/         # premises, licences, pharmacists, files
    stock/            # medicines, movements, imports, export
    pricing/          # price fields, price lists
    publishing/       # readiness, snapshot builder, publish, public read API
      rules/          # disclosure rules as Python: fields.py (PUBLISHABLE_FIELDS), in_up_retail_v1.py, in_up_hospital_v1.py, registry.py
    audit/
  tests/
```

- Code is **copied, not imported** from `backend/`. Neither app imports the other.
- **Every model sets the schema explicitly** with `MetaData(schema="pharma")`. Don't rely on `search_path`, which the Supabase transaction pooler doesn't keep. The first migration runs `CREATE SCHEMA IF NOT EXISTS pharma`.
- **The two Alembic setups can't see each other's tables.** The POS `store/backend/alembic/env.py` doesn't use `include_schemas`, so it already ignores the `pharma` schema. The pharma `env.py` sets `version_table_schema="pharma"` and `include_schemas=True` with a filter that keeps only `pharma`.
- **The image is lighter than the POS one:** no LangGraph or onnxruntime. Extra dependencies are `openpyxl` (XLSX) and Pillow (image re-encoding).

## Data model (all in schema `pharma`)

The following conventions apply to every table:

- **IDs:** UUID primary keys.
- **Timestamps:** `created_at`/`updated_at` in UTC, shown in Asia/Kolkata.
- **Money:** integer paise (NFR-10).
- **Tenant key:** every tenant table carries `premises_id`, and every query filters on it.

| Table | Key columns | Notes |
|---|---|---|
| `users` | `firebase_uid` (unique), `phone_number` | Created on first login. The same Firebase project as POS, so uids match across products later. |
| `memberships` | `premises_id`, `user_id` (nullable until accepted), `invited_phone`, `role` (`owner`/`staff`), `status` (`invited`/`active`/`revoked`) | An invite is matched by phone on that person's first login. Status is checked on every request, so a revoked user is refused immediately (FR-01). |
| `premises` | `slug` (unique, immutable once published), `name`, address fields, `district`, `jurisdiction` (e.g. `IN-UP`), `pharmacy_type` (`retail`/`hospital`), contact phone/email, `current_publication_id`, `stock_verified_at`, `last_publish_error`, `suspended_at`, `suspended_reason`, `closed_at` | The tenant. |
| `licences` | `premises_id`, `licence_type`, `number`, `holder_name`, `issued_on`, `valid_until` (nullable), `status`, `document_file_id` | The document is always private. |
| `pharmacists` | `premises_id`, `name`, `registration_number`, `council`, `photo_file_id`, `assigned_from`, `assigned_until`, `status`, `publish_consent_at` | Published only while active and only with consent recorded (FR-04). |
| `medicines` | `premises_id`, `brand_name`, `generic_name`, `strength`, `dosage_form`, `manufacturer`, `pack_size` (text, e.g. "10 tablets"), `unit` (e.g. strip, bottle), `barcode` (optional), `on_hand` (integer, **nullable = unknown**), `mrp_paise`, `sale_price_paise`, `ptr_paise`, `ptc_paise`, `price_effective_from`, `price_source`, `purchase_cost_paise` (always private) | `on_hand` is a cache of the ledger, updated in the same transaction. A unique key on (`premises_id`, lower(brand), strength, dosage_form, pack_size) catches obvious duplicates. |
| `stock_movements` | `premises_id`, `medicine_id`, `kind` (`opening`/`receipt`/`issue`/`adjustment`/`count`), `delta` (integer), `resulting_on_hand`, `batch_no`, `expiry_date`, `import_job_id`, `actor_user_id`, `reason`, `occurred_at` | Rows are only ever added, never changed. |
| `price_lists` | `premises_id`, `manufacturer`, `title`, `version_label`, `effective_from`, `file_id`, `is_public` | The original file is kept as uploaded. It is a manufacturer document, separate from the pharmacy's own prices (FR-11). |
| `import_jobs` | `premises_id`, `file_id`, `file_sha256`, `mode` (`incremental`/`full_replace`), `column_mapping` JSONB, `status` (`previewed`/`applied`/`rejected`), `row_count`, `error_rows` JSONB, `applied_at`, `actor_user_id` | |
| `publications` | `premises_id`, `sequence`, `rule_id` (text, e.g. `in-up-retail-v1`), `snapshot` JSONB, `stock_verified_at` (copied at publish), `published_by`, `published_at` | Rows are never edited. |
| `files` | `premises_id`, `purpose`, `content_type`, `size_bytes`, `sha256`, `content` (bytea, deferred), `is_public` | Public copies are made only at publish. |
| `audit_events` | `premises_id`, `actor_user_id` (or `system`/`admin:<name>`), `action`, `entity_type`, `entity_id`, `before` JSONB, `after` JSONB, `at` | Written in the same transaction as the change. Private, owner-readable, kept 12 months (NFR-12). |

## The rules that matter

### 1. Tenant scoping

Every private route is `/api/premises/{premises_id}/...`. A dependency loads the caller's **active** membership for that premises, or returns **404** (not 403) so callers can't probe whether a premises exists. This is the same pattern as `get_current_tenant` in the POS backend. Owners can do everything. Staff can do everything except:

- inviting or revoking members
- closing the premises
- changing the slug
- publishing or unpublishing

Writes to the public page are owner-only, which keeps the regulatory surface with the accountable person. This is my call, and the owner can still delegate by sharing the task in person.

### 2. Stock ledger

Every stock change is a `stock_movements` row written in one transaction with the `medicines.on_hand` update, under `SELECT ... FOR UPDATE` on the medicine row.

- **Counts:** `count` sets an absolute value. Its delta is computed from the current figure.
- **No negative stock:** a movement that would leave `on_hand < 0` is refused. A `count` is the only way to correct the figure, which is the SRS's authorized reconciliation path.
- **Unknown versus zero:** `on_hand` stays NULL until the first `opening` or `count`.
- **Batch and expiry:** stored on movements for internal use. They aren't enforced per batch in the MVP.
- **Freshness:** `premises.stock_verified_at` moves only on an applied `full_replace` import, or the owner or staff pressing **Confirm stock is correct**, which records an audit event. Publishing never moves it (FR-16).

### 3. Imports (FR-09)

1. **Upload.** The client uploads CSV or XLSX (≤5 MB, ≤10,000 rows). The server stores the file, guesses the column mapping from headers (English and common Hindi or transliterated names), and accepts a mapping override.
2. **Validate.** The server checks every row and returns the preview: counts of new medicines, updates and errors, plus downloadable error rows as CSV.
3. **Confirm.** The client confirms a job id. Confirmation is allowed only if the job has **zero error rows**. It is all-or-nothing, in one transaction, so partial data is never applied.
4. **Modes:**
   - `incremental` creates or updates medicines and writes `receipt`/`adjustment` movements.
   - `full_replace` writes `count` movements for every listed medicine. Unlisted medicines are set to zero only if the owner ticks a second explicit confirmation. Without it, they are left as they are.
5. **Idempotency:**
   - Confirming an already `applied` job returns the earlier result and writes nothing.
   - Uploading a file whose `sha256` matches an earlier applied job for the same premises returns a warning naming the earlier job. The owner must choose **Import again** to proceed.

### 4. Disclosure rules and publishing

**Rules are Python code** (user decision 2026-12-18). Each rule is a frozen dataclass instance in its own module under `publishing/rules/`. A rule declares:

- `id` (e.g. `in-up-retail-v1`), `jurisdiction`, `pharmacy_type`, `effective_from`, and `source_note` (the order reference, marked "as reported; signed order not seen")
- the required checks for readiness, each with a `blocking` flag. Examples: an active licence of an allowed form, at least one active pharmacist with consent and photo, stock verified within N days, and (hospital only) PTR and PTC on every medicine.
- the public field allowlist per section: premises, licences, pharmacists, stock, price lists
- `stock_display`: `quantity` or `availability`. Both UP rules use **`quantity`** (user decision 2026-12-18).
- `stale_after_days` (7)

`registry.py` lists all rules. A unit test fails if two rules share an id, or if any rule names a field outside `PUBLISHABLE_FIELDS` (`fields.py`). That fixed list is the only set of fields the snapshot builder knows how to emit. `purchase_cost_paise` and licence documents are not on it at all. `ptr_paise` and `ptc_paise` are on it, but the test also fails if a retail rule allows them (FR-14). A rule, once a publication uses it, is never edited. A change is a new module (`..._v2`) with a later `effective_from`, so old publications still name the rule they were built with.

**Readiness** (`GET .../readiness`) runs the rule's required-field checks against live data, plus:

- expired licences
- stale stock
- invalid prices (sale price above MRP is flagged, but never described as a legal finding)
- `last_publish_error`

**Preview** (`GET .../publication/preview`) builds the snapshot without saving it, and returns it with the readiness warnings.

**Publish** (`POST .../publication`, owner only, with an idempotency key) runs these steps:

1. From the registry, pick the rule for the premises' jurisdiction and type with the latest `effective_from <= now`.
2. If any blocking check fails, refuse with the list of failures and record `last_publish_error`.
3. Build the snapshot from allowlisted fields only. Re-encode pharmacist photos as public `files` with metadata stripped. Mark included price-list files public.
4. In one transaction: insert the `publications` row, set `premises.current_publication_id`, clear `last_publish_error`, and write an audit event.
5. If anything fails, roll back. The previous publication stays current.

Required versus warning-only checks are defined in the rule.

**Unpublish** sets `current_publication_id = NULL`. **Suspend** (admin CLI) sets `suspended_at` and the reason. Old publications are kept as history (FR-19).

### 5. Public read API (no login)

- `GET /api/public/p/{slug}` returns the current snapshot, plus:
  - `published_at`
  - `stock_verified_at`
  - `is_stale`: computed at read time, now minus `stock_verified_at` compared with the rule's `stale_after_days`
  
  It returns `404` if unknown or unpublished, and `410` with a short message if suspended or closed.
- `GET /api/public/files/{id}` serves only files with `is_public = true` that are referenced by a current publication.
- **Search is client-side** over the snapshot's stock list. At ~5,000 items the gzipped JSON stays small, so no search endpoint is needed.
- No background job is needed for staleness, because it is computed when the page is read.

### 6. Files

- **Accepted types:** JPEG, PNG and WebP for photos; PDF, JPEG and PNG for documents and price lists. Types are checked by magic bytes.
- **Size:** at most 5 MB.
- **Images** are re-encoded with Pillow, which also strips EXIF.
- **Access:** private files are served only through tenant-scoped routes.

## API surface (MVP)

All under `/api`, JSON, ISO 8601 UTC timestamps, documented by FastAPI's OpenAPI.

- `POST /auth/session`: verify the Firebase token, create or match the user, accept pending invites. It returns the user's premises.
- `POST /premises`, `GET/PATCH /premises/{id}`, `POST /premises/{id}/close`
- `GET/POST/DELETE /premises/{id}/members` (owner only)
- CRUD for `/premises/{id}/licences`, `/premises/{id}/pharmacists`, `/premises/{id}/medicines`, `/premises/{id}/price-lists`, plus `POST /premises/{id}/files`
- `POST /premises/{id}/stock-movements`, `GET /premises/{id}/stock-movements`, `POST /premises/{id}/stock/confirm`
- `POST /premises/{id}/imports` (upload and preview), `GET /premises/{id}/imports/{job}`, `GET .../errors.csv`, `POST .../confirm`
- `GET /premises/{id}/readiness`, `GET /premises/{id}/publication/preview`, `POST /premises/{id}/publication`, `DELETE /premises/{id}/publication`, `GET /premises/{id}/publications`
- `GET /premises/{id}/export/{medicines|movements|publications|audit}`: CSV or JSON download (FR-20, FR-19)
- `GET /api/public/p/{slug}`, `GET /api/public/files/{id}`
- `GET /health/live`, `GET /health/ready`

List endpoints are paginated (NFR-03). Lists are paginated with cursors or limit/offset, as the builder decides.

## Deploy and CI

- **`store/backend/compose.yml`:**
  - Add `pharma-migrate`, a one-shot job with the same retry loop as `migrate`.
  - Add `pharma-api`, which depends on `pharma-migrate` and has a healthcheck.
  - Both use the same env file approach. `DATABASE_URL` and `FIREBASE_PROJECT_ID` are reused, and the Firebase admin credential is mounted the same way.
  - Outer nginx gets the `pharma.maneeo.shop` server blocks, the proxy cache and the rate limit.
- **`deploy.yml`:**
  - Add `pharma/**` to the trigger paths.
  - Add a pharma test job (ruff, mypy, pytest against the same Postgres service, `alembic upgrade head` + `alembic check`).
  - Build and push `ghcr.io/rahul-jha-2001/maneeo-pharma-api`, and pass its tag to `rollout.sh`.
  - Add `pharma.maneeo.shop` to the Firebase web app's authorized domains.
- **Memory:** check free RAM on the VPS before adding the container. The pharma API runs a single uvicorn worker.

## Tests that must exist

Testing focuses on what breaks trust. These run against real Postgres, as in the POS backend:

- **Tenant isolation:** for every private route, a member of A requesting B's resources gets 404. A revoked member is refused on the next request.
- **Stock:** no negative stock, `count` arithmetic, unknown versus zero, and `on_hand` always equal to the ledger sum.
- **Imports:** row errors block confirmation, confirming twice writes nothing the second time, a duplicate file warns, and `full_replace` doesn't zero unlisted medicines without the second confirmation.
- **Publishing:**
  - The snapshot contains no keys outside `PUBLISHABLE_FIELDS` and the rule allowlist, and never contains `purchase_cost_paise`, or `ptr_paise` for retail.
  - Inactive or non-consenting pharmacists are excluded.
  - A forced failure mid-publish leaves the previous publication current.
  - Re-publishing doesn't move `stock_verified_at`.
- **Public API:** unknown, suspended and stale cases, and private files are not reachable through public routes.

## Left to the builder

- Exact column names and sizes, index choices, and pagination style.
- How the CLI scripts are invoked (a `python -m` module inside the container is fine).
- The import header-matching list.
- Dashboard page structure and styling, which gets a separate design pass. Bilingual (Hindi and English) labels are required for onboarding and public pages (NFR-07).
- Which QR library to vendor.

## What the UP order says, as reported (researched 2026-12-18)

The signed order was not obtained. The official site is **fsdaup.gov.in**, not the `fsda.up.gov.in` named in the SRS, and its TLS certificate had expired when it was checked. Everything below comes from news reports and one live pharmacy disclosure page. The points the sources agree on:

- **Issuer and references:** FSDA UP Commissioner Dr. Roshan Jacob, directions dated 1 Oct 2026, in force from 1 Nov 2026. Two references are cited: `FSDA/26-27/838` dated 01.10.2026, and circular `FSDA/OC/2026-27/3208` dated 06.10.2026.
- **Who it covers:** all retail pharmacies in UP, including hospital-premises pharmacies.
- **Every pharmacy must publish:**
  - firm name, drug licence number, licence-holder name and licensed premises address
  - the appointed pharmacist's name, registration number and photo
  - stock details, **weekly**
- **Hospital pharmacies must also publish:** manufacturer, brand, generic name, **PTR** (the hospital's purchase rate) and **PTC** (the price charged to the patient).
- **Retail pharmacy prices:** not required by any of the reports, and the purchase and selling price requirement appears only for hospitals. DPCO 2013 separately requires the manufacturer's price list to be displayed prominently.
- **Access:** the website URL displayed prominently at the counter, and the information also reachable by app or QR code.
- **Not a price control:** FSDA says the order sets no price caps.
- **Enforcement so far:** inspections ran 23 Nov to 4 Dec 2026, and 9 Lucknow hospital pharmacies had their licences suspended. No reported action yet against ordinary chemists. The chemists' association (UPCDA) has asked for withdrawal or relief, and none has been reported.
- **Licence types seen in practice:** UP retail licences Form 20 and Form 21 (e.g. `RLF20UP…`, `RLF21UP…`), with validity dates. Pharmacist registrations are with the UP Pharmacy Council (UPPC) and carry validity dates. Pharmacies often list several pharmacists.

- **Legal basis, per The Statesman:** issued under DPCO 2013, with the information demanded under the Drugs and Cosmetics Act 1940.
- **District enforcement notices** give 3 days (Sonbhadra) to 7 days (Amroha, Jaunpur) to comply. Amroha issued 34 notices for missing counter QR codes.
- **QR on bills:** reported by one source only (Bharat Samachar). A QR image that owners can print on bills is a cheap extra.
- **Price list display:** manufacturer price lists must be displayed where customers can see them (DPCO 2013). This is a physical checklist item, not a website field.

Still unknown: whether stock means quantities or available/not-available, whether a page on a shared platform qualifies as "own website", and whether there is a prescribed format.

**First rules, from the above** (Python modules `in_up_retail_v1.py` and `in_up_hospital_v1.py`):

- `in-up-retail-v1`
  - **Required:** at least one active Form 20 or Form 21 licence; at least one active pharmacist with consent; stock verified within 7 days.
  - **Public:** premises name and address; licence type, number, holder and validity; pharmacist name, registration number and photo; stock (brand, generic, strength, form, manufacturer, plus quantity on hand, since `stock_display` is `quantity`); price lists if uploaded.
  - **Not public in v1:** the pharmacy's own prices. No report requires them for retail.
- `in-up-hospital-v1`
  - Everything in the retail rule, plus manufacturer, brand and generic name, and required public PTR and PTC per medicine.

## Open regulatory items (do not block building)

These come from SRS §12: the signed FSDA circular, whether a shared-platform address qualifies, which stock fields are required (quantity or availability), pharmacist photo requirements, and hospital price presentation. Every one of these is a new rule module plus a normal deploy, with no change to the rest of the code, provided the field already exists in `PUBLISHABLE_FIELDS`.
