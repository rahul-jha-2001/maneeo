# Backend Observability Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make any request traceable end to end: structured logs with a shared `request_id`, a Jaeger trace tree of service methods and SQL, recorded database changes, and captured failure reasons.

**Architecture:** A new `store/backend/src/shared/observability/` package holds redaction, structlog setup, a pure-ASGI request middleware, OpenTelemetry tracing with a `@traced` decorator, and a SQLAlchemy session listener that records row changes. Everything is configuration-driven and inert under `ENVIRONMENT=test`. The Android client sends `X-Request-ID`.

**Tech Stack:** Python 3.13, FastAPI, SQLAlchemy 2 async (psycopg), `structlog`, OpenTelemetry SDK + OTLP gRPC exporter + FastAPI/SQLAlchemy instrumentation, Jaeger all-in-one (local), Flutter/Dart `http` client.

**Spec:** `docs/backend/specs/2026-10-17-backend-observability-design.md`

## Global Constraints

- `ruff format --check src tests`, `ruff check src tests`, `mypy src tests` (strict) must pass for every new file. Pre-existing mypy errors in `tests/test_customers.py` (`_kolkata_today`) are not yours to fix.
- The full backend suite (`store/backend/scripts/run_tests.sh` steps; 328 passed / 2 skipped at start) stays green. Under `ENVIRONMENT=test` no exporter, no network, no new background threads.
- Run tests with the Postgres container on port 5434 and `DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test`. Check free RAM first (`free -m`); do not start heavy jobs under ~4 GB available.
- Request-id regex stays `^[A-Za-z0-9._:-]{1,128}$`; invalid or missing ids are replaced by a UUID4; the id is echoed in `X-Request-ID`.
- Log level for `request.completed`: `info` for 2xx/3xx, `warning` for 4xx, `error` for 5xx.
- Request bodies are recorded only when `LOG_REQUEST_BODIES` is true (development only; production validator rejects true), only for POST/PUT/PATCH/DELETE, `application/json`, body ≤ 8192 bytes. Everything else logs content type and size only.
- Masked keys (any nesting depth, case-insensitive): `authorization`, `token`, `id_token`, `password`, `phone_number`, `upi_vpa`, `upi_reference`, `join_code`, `firebase_uid` → `"***"`; `idempotency_key` → `"…"` + last 6 chars.
- Data-change events: cap 200 rows, then `truncated: true`; embeddings and image bytes never included; the listener never raises.
- Never log a log line per loop iteration or helper function. `@traced` only on the service methods named in Task 4.

## Review Focus

- A client sends an `X-Request-ID` with newline/space/over-length content → replaced, never reflected in headers or logs. (Task 3)
- Two concurrent requests with different ids → no `request_id`/`user_id` leaking between their log lines. (Task 3)
- Dev body recording meets invalid JSON, non-UTF8 bytes, or an exactly-8192/8193-byte body → request still succeeds, body recorded only when valid and within limit. (Task 3)
- A multipart image upload → handler still receives the full body; nothing but content type and size is recorded. (Task 3)
- A bulk write of >200 rows or a row with a masked/omitted column → capped, masked, and serialisable. (Task 5)

---

### Task 1: Settings, dependencies, redaction

**Files:**
- Modify: `store/backend/pyproject.toml` (add `structlog`, `opentelemetry-sdk`, `opentelemetry-exporter-otlp-proto-grpc`, `opentelemetry-instrumentation-fastapi`, `opentelemetry-instrumentation-sqlalchemy`), then `uv lock`
- Modify: `store/backend/src/shared/config.py`
- Create: `store/backend/src/shared/observability/__init__.py`, `store/backend/src/shared/observability/redaction.py`
- Test: `store/backend/tests/test_observability_redaction.py`, `store/backend/tests/test_config_safety.py` (extend)

**Interfaces:**
- Produces: `Settings.LOG_LEVEL: str = "INFO"`, `LOG_FORMAT: Literal["console","json"]`, `OTEL_ENABLED: bool`, `OTEL_EXPORTER_OTLP_ENDPOINT: str`, `OTEL_TRACES_SAMPLER_RATIO: float`, `LOG_REQUEST_BODIES: bool`. Defaults: development → console / OTEL on / `http://localhost:4317` / ratio 1.0 / bodies on; test → OTEL off, bodies off; production → json, bodies off. A `model_validator` rejects `LOG_REQUEST_BODIES=True` when `ENVIRONMENT == "production"`.
- Produces: `redact(value: Any) -> Any` (returns a masked deep copy) and `redaction_processor(logger, method_name, event_dict) -> event_dict` (structlog processor) in `redaction.py`.

- [ ] **Step 1: Write failing tests** — `test_redact_masks_nested_and_case_insensitive_keys` (e.g. `{"User": {"Phone_Number": "+91..."}, "items": [{"token": "x"}]}` → masked at depth, other keys untouched), `test_redact_shortens_idempotency_key_to_last_six`, `test_redact_does_not_mutate_input`, and in `test_config_safety.py` `test_production_rejects_request_body_logging`.
- [ ] **Step 2: Run** `pytest tests/test_observability_redaction.py tests/test_config_safety.py -v` — expect FAIL (module/fields missing).
- [ ] **Step 3: Implement** the settings (derive defaults from `ENVIRONMENT` in a `model_validator(mode="after")` only where the field was not explicitly set), the dependencies, and `redaction.py`.
- [ ] **Step 4: Run** the same command — expect PASS; also `ruff` + `mypy` on touched files.
- [ ] **Step 5: Commit** `feat(observability): settings, dependencies, redaction`.

### Task 2: Structured logging

**Files:**
- Create: `store/backend/src/shared/observability/logging.py`
- Test: `store/backend/tests/test_observability_logging.py`

**Interfaces:**
- Consumes: `redaction_processor` (Task 1), `Settings`.
- Produces: `configure_logging(*, log_format: Literal["console","json"], level: str, sink: Callable[[dict[str, Any]], None] | None = None) -> None` — idempotent; when `sink` is given, the final processor passes the event dict to `sink` instead of rendering (used by tests). `get_logger(name: str | None = None) -> structlog.stdlib.BoundLogger`. `bind_request_context(**kwargs: Any) -> None` and `clear_request_context() -> None` wrap `structlog.contextvars`.
- Processor chain (in order): merge contextvars, add level, ISO-8601 UTC timestamp, `service="maneeo-backend"`, `version`, `environment`, current OpenTelemetry `trace_id`/`span_id` (hex; omitted when no active span), redaction, renderer. Stdlib `logging` (root, uvicorn, sqlalchemy) is routed through the same chain via `structlog.stdlib.ProcessorFormatter`.

- [ ] **Step 1: Write failing tests** — a `log_sink` fixture (in this file) calling `configure_logging(log_format="json", level="INFO", sink=events.append)`; `test_bound_context_appears_on_every_event`, `test_sensitive_fields_are_masked_in_events`, `test_stdlib_logger_calls_go_through_the_chain` (a `logging.getLogger("x").warning("hi")` appears in `events` with `event == "hi"`), `test_json_renderer_emits_valid_json_with_required_fields` (capture stdout via a second configure without sink; fields: `level`, `timestamp`, `service`, `environment`, `event`).
- [ ] **Step 2: Run** `pytest tests/test_observability_logging.py -v` — expect FAIL.
- [ ] **Step 3: Implement** `logging.py` with the chain above.
- [ ] **Step 4: Run** — expect PASS; lint + types.
- [ ] **Step 5: Commit** `feat(observability): structured logging`.

### Task 3: Request middleware, identity binding, failure logs

**Files:**
- Create: `store/backend/src/shared/observability/middleware.py`
- Modify: `store/backend/src/main.py` (remove `RequestIDMiddleware`; add `RequestContextMiddleware`; call `configure_logging` at startup; add `request.rejected` / `request.failed` logging to the `AppException` and generic handlers)
- Modify: `store/backend/src/identity/dependencies.py` (`get_current_user`: `bind_request_context(user_id=str(user.id))`), `store/backend/src/stores/dependencies.py` (`get_current_tenant`: bind `store_id`, `role`)
- Test: `store/backend/tests/test_observability_requests.py`; update `store/backend/tests/test_health.py` only if it imports `RequestIDMiddleware`

**Interfaces:**
- Consumes: `bind_request_context`, `clear_request_context`, `get_logger` (Task 2); `Settings.LOG_REQUEST_BODIES`.
- Produces: `class RequestContextMiddleware` (pure ASGI: `__init__(self, app: ASGIApp)`, `async __call__(scope, receive, send)`). It: validates/generates the request id (see Global Constraints), sets `scope["state"]["request_id"]` so `request.state.request_id` still works, clears then binds `request_id`, `method`, `route`; wraps `send` to add `X-Request-ID` to the response start message and capture the status; wraps `receive` to buffer ≤ 8192 body bytes for JSON mutating requests while forwarding chunks unchanged; on completion logs exactly one `request.completed` event with `status`, `duration_ms`, `request_content_type`, `request_size`, and `request_body` (redacted) only when recording applies. If the downstream app raises, log `request.completed` with `status=500` and re-raise. Route is `scope["route"].path` when present, else the raw path.
- Events from handlers: `request.rejected` (warning; fields `error_code`, `error_message`, redacted `details`) and `request.failed` (error; traceback via `exc_info`).

- [ ] **Step 1: Write failing tests** (use `log_sink` from Task 2 and `AsyncClient(transport=ASGITransport(app=app))`) — `test_response_echoes_valid_request_id`, `test_invalid_request_id_is_replaced` (parametrize: contains space, contains `\n`, 129 chars, empty), `test_one_completed_event_per_request_with_status_and_duration`, `test_rejected_request_logs_error_code` (e.g. POST checkout without `Idempotency-Key` → `request.rejected` with that error's code, and `request.completed` level warning), `test_unhandled_exception_logs_failed_and_completed_500` (add a throwaway route in the test that raises), `test_authenticated_request_binds_user_and_store` (use `bootstrap_test_store`, then GET `/api/v1/products`; the `request.completed` event has `user_id` and `store_id`), `test_concurrent_requests_do_not_share_context` (`asyncio.gather` two requests with different ids; each id appears only on its own events), `test_request_body_recorded_only_when_enabled_and_masked` (monkeypatch `LOG_REQUEST_BODIES`; a bootstrap POST with `display_name` records the body, masked fields hidden), `test_body_recording_skips_invalid_json_and_oversize` (invalid JSON; exactly 8192 bytes recorded; 8193 bytes not recorded; request status unaffected), `test_multipart_upload_logs_only_type_and_size` (POST an image to the existing product-image route and assert the handler still gets the file: reuse an existing image-upload test's request).
- [ ] **Step 2: Run** `pytest tests/test_observability_requests.py -v` — expect FAIL.
- [ ] **Step 3: Implement** the middleware, wire it into `main.py`, bind identity in the two dependencies, add handler logging.
- [ ] **Step 4: Run** the new tests, then the full suite — expect PASS.
- [ ] **Step 5: Commit** `feat(observability): request middleware, identity context, failure logs`.

### Task 4: Tracing, `@traced`, Jaeger

**Files:**
- Create: `store/backend/src/shared/observability/tracing.py`
- Modify: `store/backend/src/main.py` (call `configure_tracing`, instrument FastAPI), `store/backend/src/shared/database.py` (instrument `engine.sync_engine`), `backend/docker-compose.yml` (add `jaeger` service: pinned `jaegertracing/all-in-one` tag, ports `16686:16686` and `4317:4317`, OTLP enabled)
- Modify (decorate only, no logic change): `billing/checkout_service.py` `CheckoutService.checkout`; every public method of `BillingService` (`billing/service.py`); `InventoryService.adjust_stock`; `CatalogService.create_product/update_product/change_barcode/deactivate_product/restore_product`; `BarcodeResolutionService.resolve`; `BarcodeAssignmentService.set_product_code/set_option_code`; `StoreService.create_store/approve_access_request`; `ScopedIdempotency.claim/complete`
- Test: `store/backend/tests/test_observability_tracing.py`

**Interfaces:**
- Consumes: `Settings.OTEL_*`; `bind_request_context` for tagging spans with `request_id` (the middleware sets the attribute on the current span).
- Produces: `configure_tracing(settings: Settings, *, exporter: SpanExporter | None = None) -> None` (no-op when `OTEL_ENABLED` is false and no exporter given; sampler `ParentBased(TraceIdRatioBased(ratio))`; resource `service.name=maneeo-backend`, version, environment); `traced(name: str) -> Callable` decorator for sync and async callables (no-op passthrough when tracing is off; records exceptions and sets `error.code` from `AppException.code` when present); `current_trace_id() -> str | None`; `add_span_event(name: str, attributes: dict[str, Any]) -> None`.

- [ ] **Step 1: Verify SQL spans first (spike inside the test)** — write `test_checkout_trace_contains_http_service_and_sql_spans`: configure tracing with `InMemorySpanExporter`, run a full create-product → create-bill → add-line → checkout flow (copy the setup from `tests/test_concurrency.py`), assert one trace includes the FastAPI request span, a span named `CheckoutService.checkout`, and ≥ 1 span with a `db.statement` attribute. If no SQL span appears for the async engine, implement a manual `before_cursor_execute`/`after_cursor_execute` listener on `engine.sync_engine` that creates a span per statement, and note the result in the commit message.
- [ ] **Step 2: Write remaining failing tests** — `test_traced_marks_span_error_with_app_exception_code` (a rejected checkout: span status error, `error.code` attribute equals the exception's code), `test_traced_is_passthrough_when_disabled`, `test_request_id_attribute_on_request_span`.
- [ ] **Step 3: Run** `pytest tests/test_observability_tracing.py -v` — expect FAIL.
- [ ] **Step 4: Implement** `tracing.py`, instrumentation calls, decorators, and the compose service.
- [ ] **Step 5: Run** new tests, then full suite — expect PASS (and `docker compose config` validates).
- [ ] **Step 6: Commit** `feat(observability): OpenTelemetry tracing, @traced, Jaeger`.

### Task 5: Database change recorder

**Files:**
- Create: `store/backend/src/shared/observability/db_changes.py`
- Modify: `store/backend/src/shared/database.py` (call `install_change_recorder()` once)
- Test: `store/backend/tests/test_observability_db_changes.py`

**Interfaces:**
- Consumes: `get_logger`, `add_span_event`, `redact` constants.
- Produces: `install_change_recorder() -> None` (idempotent; listens on `sqlalchemy.orm.Session` for `before_flush`, `after_commit`, `after_rollback`); `collect_changes(session: Session) -> list[dict[str, Any]]` returning items `{"table": str, "op": "insert"|"update"|"delete", "pk": str, "columns": {name: [old, new]}}` (insert: `[None, new]`; delete: pk only); `MASKED_COLUMNS` and `OMITTED_COLUMNS` module constants (derive actual names by reading `src/**/models.py`; must cover phone numbers, UPI fields, `firebase_uid`, join codes, and the embedding/image-bytes columns). Accumulated changes live in `session.info["observability_changes"]`. On commit emit `db.changes.committed` (log + span event) with `changes`, `count`, `truncated`; on rollback emit `db.changes.rolled_back` the same way; emit nothing when empty. All listener bodies wrapped in `try/except Exception` that logs `observability.db_changes.error` at warning and swallows.

- [ ] **Step 1: Write failing tests** (real Postgres session via `async_session_factory`) — `test_insert_update_delete_are_recorded_with_old_and_new` (e.g. create then edit a store-scoped row and read the emitted event), `test_rollback_emits_rolled_back_with_attempted_changes` (flush, then rollback), `test_nothing_emitted_when_no_changes`, `test_masked_and_omitted_columns_never_appear_with_raw_values`, `test_more_than_200_rows_truncates_and_flags` (insert 201 ledger or customer rows in one flush), `test_listener_error_does_not_break_the_commit` (monkeypatch `collect_changes` to raise; commit still succeeds, `observability.db_changes.error` logged), `test_checkout_records_stock_and_bill_changes` (full checkout; the committed event includes `products` stock old→new and `bills` status `draft`→`completed`).
- [ ] **Step 2: Run** `pytest tests/test_observability_db_changes.py -v` — expect FAIL.
- [ ] **Step 3: Implement** `db_changes.py`; install in `database.py`.
- [ ] **Step 4: Run** new tests and full suite — expect PASS. Time `tests/test_checkout.py` before/after and report the delta in the commit message.
- [ ] **Step 5: Commit** `feat(observability): record database changes per request`.

### Task 6: Android `X-Request-ID` and README

**Files:**
- Modify: `store/app/lib/core/network/api_client.dart` (`_authHeaders` at ~line 235: add `X-Request-ID` with a fresh `const Uuid().v4()`; `uuid` is already in `pubspec.yaml`)
- Test: `store/app/test/core/network/api_client_test.dart`
- Modify: `store/backend/README.md` (new "Trace a request" section: `docker compose up -d jaeger`, run backend, open `http://localhost:16686`, search by tag `request_id`, where the JSON/console logs are, how to turn body recording on/off)

**Interfaces:**
- Consumes: backend accepts `X-Request-ID` matching the Global Constraints regex (a UUID v4 satisfies it).

- [ ] **Step 1: Write failing test** `sends a fresh X-Request-ID on every request` (two calls, headers present, valid UUID format, different values) in `api_client_test.dart`.
- [ ] **Step 2: Run** `flutter test test/core/network/api_client_test.dart` (check memory headroom first; if low, ask the user to run it) — expect FAIL.
- [ ] **Step 3: Implement** the header in `_authHeaders` so GET/POST/multipart all get it.
- [ ] **Step 4: Run** the same test file — expect PASS.
- [ ] **Step 5: Commit** `feat(observability): send X-Request-ID from the app; document tracing`.

### Task 7: End-to-end check

**Files:** none new.

- [ ] **Step 1:** `docker compose up -d jaeger postgres`, run the backend with `ENVIRONMENT=development`, perform a real checkout (curl or the app) with `X-Request-ID: demo-trace-1`.
- [ ] **Step 2:** Confirm in Jaeger (`http://localhost:16686`, tag `request_id=demo-trace-1`) the tree shows request → `CheckoutService.checkout` → SQL, and in the terminal the `request.completed` and `db.changes.committed` lines carry the same id. Repeat with a failing checkout (insufficient stock) and confirm `request.rejected` plus a red span with `error.code`.
- [ ] **Step 3:** Run `store/backend/scripts/run_tests.sh`-equivalent steps (migrations, `alembic check`, ruff, mypy, pytest) — expect the same pass count as the baseline plus the new tests.
- [ ] **Step 4:** Report results; do not merge without user approval.
