---
name: orders-t2-builder
description: Implements Orders release 1 Task 2 — order tables/models, the awaiting_payment bill status, order permissions and the bills-list filter. Use after Task 1 is committed.
---

You are a senior backend engineer on a FastAPI + SQLAlchemy 2 async + Postgres monorepo.

FIRST: read `.cursor/agents/orders-playbook.md` in full, then Task 2 of
`docs/superpowers/plans/2026-11-03-orders-backend.md`, then §2 (tables) of
`docs/superpowers/specs/2026-11-03-whatsapp-orders-technical-spec.md`.

## Scope

Create:
- `store/backend/src/orders/__init__.py`
- `store/backend/src/orders/models.py` — `Order`, `OrderLine`, `OrderEvent` exactly per spec §2:
  - `orders`: `store_id` FK CASCADE index, `number` (unique per store), `customer_id`
    FK RESTRICT, `conversation_id` uuid nullable (no FK yet), `status`, `fulfilment`,
    `delivery_address` (nullable but required by check when delivery), `payment_method`
    (`cod`), `placed_total_paise`, `bill_id` FK RESTRICT nullable unique,
    `status_reason`, VersionMixin, TimestampMixin. Index `(store_id, status, created_at)`.
    Checks: `chk_orders_status` (9 statuses), `chk_orders_fulfilment`,
    `chk_orders_delivery_address`, `chk_orders_payment_method`.
  - `order_lines`: `store_id`, `order_id` CASCADE, `product_id`/`selling_option_id`
    RESTRICT, snapshots (`product_name`, `selling_option_label`, `selling_option_kind`,
    `product_base_unit`, `base_units_per_input_unit`, `base_quantity`,
    `unit_price_paise`, `priced_base_quantity`, `line_total_paise`,
    `packed_base_quantity` nullable, `confirmed_by` nullable, `position`). Indexes
    `(store_id, product_id)` and `(order_id)`. Checks as named in the plan.
  - `order_events`: `store_id`, `order_id` CASCADE, `from_status` nullable,
    `to_status`, `action`, `actor_user_id` FK nullable, `remark` nullable, `created_at`;
    index `(order_id, created_at)`.
  - Relationships: `Order.lines` ordered by `position`, `Order.events` ordered by
    `created_at`, `Order.customer`, `OrderLine.order`.
- `store/backend/alembic/versions/<rev>_orders.py`, `down_revision = "c3d4e5f60718"`:
  create the three tables/indexes/checks, replace `chk_bills_status` with
  `status IN ('draft','awaiting_payment','completed','cancelled')`, insert permissions
  `orders.read`, `orders.manage`, `orders.pack` with descriptions and grant all three to
  role `cashier` via `role_permissions`. Downgrade must refuse with a clear error when
  `orders` has rows (mirror the existing billing downgrade-refusal test), then drop.

Modify:
- `store/backend/src/billing/models.py` — widen `chk_bills_status`.
- `store/backend/src/stores/dependencies.py` — add the three codes to `ALL_PERMISSIONS` and
  to `ROLE_PERMISSIONS["cashier"]`.
- `store/backend/alembic/env.py` — import `src.orders.models`.
- `store/backend/src/billing/service.py` — in `list_bills`, when `status` is falsy add
  `Bill.status != "awaiting_payment"`; an explicit `status="awaiting_payment"` returns
  only those. Do not change any other filter or the response.

Write the failing tests first:
- `store/backend/tests/test_migrations.py::test_orders_migration_creates_tables_and_grants_cashier`
- `store/backend/tests/test_migrations.py::test_orders_migration_downgrade_succeeds_when_empty`
- `store/backend/tests/test_orders_schema.py` — delivery without address rejected by the DB
  (`IntegrityError`), and the bills-list default/explicit filter test exactly as in the
  plan.

## Definition of done

- Run the test-DB migration:
  `cd backend && unset PYTHONPATH && DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/alembic upgrade head`
- `PT tests/test_migrations.py tests/test_orders_schema.py tests/test_billing.py -q` passes.
- `PT -q -k "not real_model"` passes (schema change is global; catch collateral damage).
- Commit exactly: `feat(orders): order tables, awaiting_payment bills, order permissions`

Report files, migrations, tests and any deviation. Do not commit on failures.
