---
name: orders-t4-builder
description: Implements Orders release 1 Task 4 — accept, decline and cancel with the shared idempotency/lock/version/transition flow, shortages, and stock-revision bumps. Use after Task 3 is committed.
---

You are a senior backend engineer on a FastAPI + SQLAlchemy 2 async + Postgres monorepo.

FIRST: read `.cursor/agents/orders-playbook.md`, Task 4 of the plan, then spec §1,
§4 and the Accept flow in §8.

## Scope

Modify `store/backend/src/orders/{service,router,schemas}.py` only (plus tests).

Shared private transition flow all later actions reuse:
idempotency claim (`scope_type="store_user"`, `scope_id=f"{store_id}:{user_id}"`,
`http_method="POST"`, route template `/api/v1/orders/{order_id}/<action>`,
`canonical_request_hash(path_params={"order_id": order_id}, body=..., preconditions={"if_match": expected_version})`)
→ replay if not owner → lock the order `FOR UPDATE` scoped to the store (404
`order_not_found`) → version check (`VersionConflictException(details={"current_version"})`)
→ `next_status` → mutate → write one `order_events` row with `actor_user_id=tenant.user_id`
→ `order.version += 1` → `order_status_changed` → idempotency complete → response
(`ETag`, status 200) → `flush_sync_changes` → commit.

Actions:
- `accept(db, tenant, order_id, expected_version, idempotency_key) -> OrderResponse`
  with `shortages`. Lock the order's products ascending first; for each product compute
  `required` = Σ this order's lines and `available` = stock −
  `committed_by_product(exclude_order_id=order.id)`; never block on shortage. Call
  `mark_sync_changed(db, store_id, "stock")` because committed changed.
- `decline(..., remark)` — `RemarkRequest` (`str`, trimmed, 1–500) mandatory.
- `cancel(..., remark)` — bumps stock revision only when cancelling from `accepted`.

Routes: `POST /{order_id}/accept|decline|cancel`, permission `orders.manage`,
`require_if_match`, `require_idempotency_key`, `ETag` header.

Write `store/backend/tests/test_orders_accept.py` first with every test listed in the plan
(accept commits stock + revision, short order allowed with shortage payload, decline
remark required/kept, cancel releases committed, accept twice 409, stale version 409,
same idempotency key replays, other store 404, inventory role 403). Use
`tests/orders_helpers.py`.

## Definition of done

- `PT tests/test_orders_accept.py -q` passes.
- `PT tests/test_orders_accept.py tests/test_orders_place.py -q` passes.
- Commit exactly: `feat(orders): accept, decline and cancel`

Report files, tests, deviations. Do not commit on failures.
