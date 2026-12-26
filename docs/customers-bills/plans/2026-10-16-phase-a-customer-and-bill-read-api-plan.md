# Phase A: Customer and Bill Read API Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add tenant-safe, paginated customer summaries and composable bill-history filters.

**Architecture:** Keep customer aggregates in `CustomerService` and extend the existing `BillingService.list_bills` query rather than introducing duplicate history endpoints. Use deterministic keyset cursors with the row UUID as the final tie-breaker. No mutation or repayment model is introduced.

**Tech Stack:** FastAPI, SQLAlchemy async, PostgreSQL, Pydantic, pytest/httpx

**Spec:** `docs/customers-bills/specs/2026-10-16-customers-and-bill-history-design.md`

## Global Constraints

- Every base query and joined aggregate must include `store_id == tenant.store_id`.
- Overdue uses the calendar date in `Asia/Kolkata`.
- Outstanding totals include only `credit` plus `outstanding` settlements.
- Preserve all existing bill-list parameters and response fields.
- Do not add write endpoints or repayment state.

## Review Focus

- A customer or bill ID from another store must return no data.
- Equal totals/timestamps must paginate without duplicates or omissions.
- Null due dates are outstanding but not overdue.
- Search must not treat `%` or `_` as SQL wildcards supplied by the user.
- Inclusive date filters must use Asia/Kolkata boundaries correctly.

---

### Task 1: Customer summary contracts and list query

**Files:**
- Modify: `store/backend/src/customers/schemas.py`
- Modify: `store/backend/src/customers/service.py`
- Modify: `store/backend/src/customers/router.py`
- Test: `store/backend/tests/test_customers.py`

**Interfaces:**
- Produces: `CustomerSummaryResponse`, `CustomerListResponse`
- Produces: `CustomerService.list_customers(...) -> CustomerListResponse`
- Produces: `CustomerService.get_customer_summary(...) -> CustomerSummaryResponse`

- [ ] **Step 1: Write failing API tests**

Add tests for the default outstanding-desc order, name/phone search, all three
credit filters, all four sorts, stable tied-value pagination, null due dates,
Asia/Kolkata overdue boundaries and cross-store isolation.

- [ ] **Step 2: Run the customer tests and confirm the new routes fail**

Run: `pytest tests/test_customers.py -q`

- [ ] **Step 3: Define the response and cursor contracts**

Add the exact fields from the design spec. Keep cursors opaque URL-safe base64
payloads containing the chosen sort, its last value and customer UUID.

- [ ] **Step 4: Implement list and detail queries**

Aggregate `BillSettlement` by customer under the active store. Escape literal
search text before using `ILIKE`; normalize phone searches to digits where
possible. Clamp limit to 1–100.

- [ ] **Step 5: Expose the routes under `billing.read`**

Add `GET /api/v1/customers` and `GET /api/v1/customers/{customer_id}` without
changing `/lookup`.

- [ ] **Step 6: Verify and commit**

Run: `ruff format --check src tests && ruff check src tests && mypy src && pytest tests/test_customers.py -q`

Commit: `feat(customers): add credit summary and directory reads`

---

### Task 2: Composable bill-history filters

**Files:**
- Modify: `store/backend/src/billing/router.py`
- Modify: `store/backend/src/billing/service.py`
- Test: `store/backend/tests/test_billing_workspace.py`

**Interfaces:**
- Extends: `BillingService.list_bills(..., customer_id, method, settlement_status, q, date_from, date_to)`
- Preserves: `BillListResponse` and `GET /api/v1/bills/{bill_id}`

- [ ] **Step 1: Write failing bill-filter tests**

Cover every individual filter, composed filters, exact bill-number search,
customer text/phone search, inclusive date bounds, invalid ranges, pagination
under filters and cross-store customer IDs.

- [ ] **Step 2: Run focused tests and confirm failure**

Run: `pytest tests/test_billing_workspace.py -q`

- [ ] **Step 3: Add typed router parameters and validation**

Use literals/enums for settlement method/status. Reject invalid date ranges with
`validation_error` details naming `date_from` and `date_to`.

- [ ] **Step 4: Extend the existing SQL query**

Join settlement/customer only when needed, retain eager loading for response
serialization, apply store scope before all optional filters, and keep
`number_desc` pagination stable.

- [ ] **Step 5: Verify and commit**

Run: `ruff format --check src tests && ruff check src tests && mypy src && pytest tests/test_billing_workspace.py tests/test_customers.py -q`

Commit: `feat(billing): add customer and settlement history filters`

---

### Task 3: Migration/index check and backend gate

**Files:**
- Create only if query plans require it: `store/backend/alembic/versions/<revision>_customer_bill_history_indexes.py`
- Modify: `store/backend/tests/test_migrations.py` only when a migration is added
- Modify: `store/backend/README.md`

**Interfaces:**
- Consumes: Tasks 1–2 query shapes
- Produces: documented read contracts and verified supporting indexes

- [ ] **Step 1: Inspect PostgreSQL query plans with representative data**

Confirm the existing `bill_settlements.customer_id`, `store_id`, bill number and
status indexes cover the expected paths. Add a narrow composite index only when
the plan demonstrates a missing high-frequency path.

- [ ] **Step 2: If required, test and add the migration**

The migration must be non-destructive and its downgrade must remove only the new
index.

- [ ] **Step 3: Document query parameters and examples**

- [ ] **Step 4: Run the complete backend gate**

Run: `./scripts/run_tests.sh`

Expected: Alembic check clean, Ruff clean, Mypy strict clean, all backend tests
pass with only the existing opt-in emulator smoke test skipped.

- [ ] **Step 5: Commit**

Commit: `docs(api): document customer and bill history reads`

