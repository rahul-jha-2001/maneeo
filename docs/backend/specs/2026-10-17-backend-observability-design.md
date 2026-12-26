# Backend Observability Design

**Status:** Approved
**Date:** 2026-10-17
**Scope:** FastAPI backend (`store/backend/src`) plus a one-line Android change. Local Jaeger now; production destination deferred.

## 1. Intent

The owner wants to pick one request from the Android app and follow it through the backend:

1. **What came in** — route, caller, store, the data sent.
2. **Which functions touched it** — in order, with timings.
3. **What data changed** — which rows, which columns, before and after.
4. **Why it failed** — the exact reason and where it happened, including rejections that roll back and today leave no trace (insufficient stock, version conflict, idempotency conflict).

Today the backend has none of this. Logging is a few plain-text `logging` calls (`main.py`, `identity/`, `barcodes/`, `visual/`). The `X-Request-ID` that `RequestIDMiddleware` creates only goes onto the response, never into a log line. The Flutter app does not send `X-Request-ID`. A failed checkout rolls back and leaves nothing to inspect.

Success means: run `docker compose up`, open Jaeger in a browser, find any request by `request_id`, and see a timed tree of everything it did, with failures marked and database changes attached. The same `request_id` finds the matching JSON log lines in the terminal.

## 2. Goals, non-goals, anti-goals

**Goals**
- One `request_id` and one `trace_id` on every log line and every trace for a request.
- Per-request trace tree: HTTP span → service-method spans → SQL spans.
- Every committed (and every rolled-back) database change recorded as table, row id, and changed columns with old → new values.
- Failure reason captured with a stable error code on the span and in a log line.
- Local Jaeger in `backend/docker-compose.yml`.
- Production sends the same data to any OTLP-compatible vendor by configuration only.

**Non-goals (this project)**
- Metrics, dashboards, alerting, and runbooks (RED metrics are a follow-up).
- Choosing or integrating a production vendor.
- Logging in the Flutter app beyond sending `X-Request-ID`.
- Healthcheck changes.
- A user-facing audit feature or database audit table. Change records go to traces and logs only.

**Anti-goals (a failure even if it technically works)**
- Customer phone numbers, UPI ids/VPAs, tokens, join codes, or Firebase credentials appearing in logs or traces outside local development.
- A log line per loop iteration or per helper function.
- Slowing the checkout path measurably or changing any request's behavior or response.
- Logging code that can itself fail a request.

## 3. Decisions (made with the owner)

- **Jaeger locally** for the visual trace tree.
- **Production vendor is open.** Use OpenTelemetry with OTLP so the vendor is configuration.
- **Request bodies are recorded only in development.** In production, record a masked summary (field names and sizes, no values).

## 4. Constraints

- Python 3.13, FastAPI, SQLAlchemy 2 async with psycopg, existing `ruff` + `mypy --strict` gates and the full backend test suite must keep passing.
- `BaseHTTPMiddleware` is known to interfere with context variables, so the request middleware becomes a plain ASGI middleware.
- The test suite runs against a real Postgres; observability must be inert (no exporter, no network) under `ENVIRONMENT=test`.
- The web research found no official example combining structlog, FastAPI tracing, and SQLAlchemy async; the builder must verify the SQLAlchemy async instrumentation actually emits SQL spans before relying on it (see §10).

## 5. Design

### 5.1 Configuration (`shared/config.py`)
New settings: `LOG_LEVEL` (default `INFO`), `LOG_FORMAT` (`console` in development, `json` otherwise), `OTEL_ENABLED` (default true in development, false in test), `OTEL_EXPORTER_OTLP_ENDPOINT` (default `http://localhost:4317` in development), `OTEL_TRACES_SAMPLER_RATIO` (default 1.0), `LOG_REQUEST_BODIES` (true only when `ENVIRONMENT=development`; setting it true in production is rejected by the existing production validator).

### 5.2 Structured logging (new `shared/observability/logging.py`)
- `structlog` configured once at import of the app, JSON renderer in non-development, colored console renderer in development.
- Processor chain: merge context variables, add level, ISO-8601 UTC timestamp, `service`, `version`, `environment`, trace/span ids from the current OpenTelemetry span, mask sensitive keys, render.
- The standard `logging` module is routed through the same processors, so the existing `logger.*` calls and library logs (uvicorn, sqlalchemy warnings) become structured without edits.
- Every business event uses a short past-tense `event` name, e.g. `request.completed`, `request.rejected`, `request.failed`, `db.changes.committed`, `db.changes.rolled_back`.

### 5.3 Request middleware (new `shared/observability/middleware.py`)
Replaces `RequestIDMiddleware` as a pure ASGI middleware:
1. Accept a valid `X-Request-ID` (same regex as today) or generate one; echo it on the response.
2. Clear and bind context variables: `request_id`, `method`, `route`.
3. Time the request and emit exactly one `request.completed` log line at the end with status code and duration. Level: `info` for 2xx/3xx, `warning` for 4xx, `error` for 5xx.
4. Stash `request_id` on `request.state` (existing exception handlers read it).
`user_id`, `store_id`, and `role` are bound into the context by `TenantContext` resolution (`stores/dependencies.py`) once auth succeeds, and `user_id` alone by the auth dependency for non-store routes.

### 5.4 Tracing (new `shared/observability/tracing.py`)
- OpenTelemetry SDK with an OTLP gRPC exporter; resource attributes `service.name=maneeo-backend`, version, environment.
- FastAPI instrumentation for the request span; SQLAlchemy instrumentation on the async engine's `sync_engine` for SQL spans; each span tagged with `request_id`.
- A small `@traced("name")` decorator (sync and async) for service methods. Applied initially to: `CheckoutService.checkout`, `BillingService` public methods, `InventoryService` stock mutations, `CatalogService` create/update, `BarcodeService` resolution, `StoreService` bootstrap/join, `ScopedIdempotency.claim/complete`. Not applied to private helpers.
- Span attributes carry ids and codes (`bill_id`, `product_id`, `error.code`), never personal data.
- When `OTEL_ENABLED` is false the decorator is a no-op passthrough.

### 5.5 Data-change recording (new `shared/observability/db_changes.py`)
- A SQLAlchemy session-level `before_flush` listener inspects `session.new`, `session.dirty`, and `session.deleted` and builds a list of changes: `{table, op, pk, columns: {name: [old, new]}}`. Old values come from attribute history; inserts list new values; deletes list the primary key only.
- Changes are accumulated on the session and emitted on `after_commit` as one `db.changes.committed` log event and as a span event on the current span; on `after_rollback` as `db.changes.rolled_back` with the same payload, so a rejected checkout still shows what it attempted.
- Sensitive columns (phone numbers, UPI VPA/payee, `firebase_uid`, join codes, image blobs/embeddings) are masked or omitted by a column allow/deny list in one place. Embedding and image byte columns are omitted entirely; large values are truncated.
- A hard cap on changes per event (default 200 rows) with an `truncated: true` flag, so a bulk import cannot flood a log line.
- The listener must never raise: any exception inside it is caught, logged once at `warning` as `observability.db_changes.error`, and swallowed.

### 5.6 Failure capture
- `AppException` (expected rejections): `request.rejected` at `warning`, span marked error with `error.code`, `error.message`, and `details` (masked).
- Unhandled exceptions: the existing generic handler logs `request.failed` at `error` with the traceback and records the exception on the span.
- Rolled-back-by-exception requests get the `db.changes.rolled_back` event from §5.5 automatically.

### 5.7 Redaction (`shared/observability/redaction.py`)
One module owns the policy. Keys masked at the logger regardless of call site: `authorization`, `token`, `id_token`, `password`, `phone_number`, `upi_vpa`, `upi_reference`, `join_code`, `firebase_uid`, `idempotency_key` (shown as last 6 chars). Applies to log fields, span attributes, and change payloads.

### 5.8 Request body recording
In development only (`LOG_REQUEST_BODIES`), mutating requests (POST/PUT/PATCH/DELETE) with JSON bodies up to 8 KiB record the body, run through §5.7, as a span attribute and in `request.completed`. Larger or non-JSON bodies (multipart image uploads) record only content type and size. In every other environment all requests record route, content type, and size only.

### 5.9 Local Jaeger
Add a `jaeger` service (all-in-one image, OTLP gRPC on 4317, UI on 16686) to `backend/docker-compose.yml`. The README gets a short "trace a request" section.

### 5.10 Android
The Flutter API client adds an `X-Request-ID` header (a fresh UUID per request) so the phone and backend share the id. Reuse the existing network client in `store/app/lib/core/network/api_client.dart`; log the id in the client's existing error path if one exists.

## 6. What this changes in existing code
- `main.py`: swap `RequestIDMiddleware` for the new middleware; call observability setup at startup; keep the three exception handlers, with `request.rejected`/`request.failed` logging added.
- `stores/dependencies.py` and the auth dependency: bind `user_id` / `store_id` / `role` into the log context.
- `shared/database.py`: attach the change listener and SQL instrumentation to the engine/session factory.
- `pyproject.toml`: add `structlog` and the OpenTelemetry SDK, OTLP exporter, FastAPI and SQLAlchemy instrumentation packages.
- Service methods listed in §5.4 get a decorator; no logic changes.

## 7. Testing
- Unit: redaction masks every listed key at any nesting depth; change recorder produces correct old/new for insert, update, delete, and a multi-row checkout; truncation flag at the cap; listener failure does not fail the request.
- Integration (existing Postgres test setup): a checkout request produces one `request.completed` line with matching `request_id`; a rejected checkout (insufficient stock) emits `request.rejected` plus `db.changes.rolled_back`; the response still carries `X-Request-ID`; a supplied valid `X-Request-ID` is honored and an invalid one replaced.
- Tracing: with an in-memory span exporter, a checkout yields one trace whose spans include the HTTP span, `CheckoutService.checkout`, and at least one SQL span.
- Existing 328-test backend suite stays green; `OTEL_ENABLED=false` in test means no network.

## 8. Phasing
1. Logging foundation: config, structlog, redaction, middleware, context binding, failure logs.
2. Tracing: OpenTelemetry setup, Jaeger in compose, `@traced` on service methods.
3. Data-change recording and its tests.
4. Android `X-Request-ID` header and README section.

## 9. Left to the builder
Exact module layout under `shared/observability/`; exact list of columns on the deny/mask list beyond §5.7 (derive from the models); sampling defaults; naming of span attributes; whether to keep `Request-ID` generation separate from the trace id.

## 10. Risks and open verification
- **SQLAlchemy async tracing:** confirm SQL spans appear for `AsyncSession` queries through the `sync_engine`; if not, fall back to a `before_cursor_execute`/`after_cursor_execute` listener that creates spans manually.
- **Listener cost:** the `before_flush` inspection runs on every write; measure the checkout path before and after and keep the overhead small.
- **Idempotent replays:** a replayed request runs no writes; it should log `request.completed` with an `idempotent_replay` flag if cheaply detectable, otherwise leave as a follow-up.
