# Backend Changes Audit

Date: 2026-10-07  
Scope: backend design, implementation plan, Python backend, tests, and progress claims  
Excluded: agent-skill compliance, skill formatting, token usage, session cost, and whether a particular workflow skill was invoked

## Executive Summary

There is no confirmed P0 issue in the reviewed backend.

The current implementation is a useful prototype, but it should not yet be treated as the approved backend foundation. The highest-priority problems are ordinary product and correctness mismatches:

1. Authentication implements phone number plus password, while the intended direction is managed mobile OTP.
2. Required idempotency behavior is incomplete and inconsistently enforced.
3. Required optimistic-concurrency headers are optional in the implementation.
4. Refresh-token rotation is vulnerable to concurrent reuse.
5. The recorded passing-test result was not reproducible in the current environment.

The plan's status and the earlier implementation-before-approval issue are documentation/process cleanup items, not P0 defects.

## Priority Definitions

- **P0:** Active data loss, severe security compromise, or a release-blocking outage requiring immediate intervention.
- **P1:** Correctness, security, or architecture issue that should be resolved before connecting the mobile application or deploying the backend.
- **P2:** Important test, operational, or documentation problem that should be resolved during backend stabilization.
- **P3:** Cleanup or maintainability improvement.

## P0 — Critical

None confirmed.

The audit did not run the complete integration suite against a healthy PostgreSQL instance, so this means “none confirmed from the available evidence,” not a production-readiness guarantee.

## P1 — Resolve Before Mobile Integration

### 1. Authentication does not match the intended product flow

The design and plan specify phone number plus password:

- `app/docs/backend/specs/2026-10-07-backend-foundation-design.md:116`
- `app/docs/backend/plans/2026-10-07-backend-foundation-plan.md:237`

The implementation hashes and verifies passwords:

- `store/backend/src/identity/service.py:35`
- `store/backend/src/identity/service.py:46`
- `store/backend/src/identity/service.py:96`
- `store/backend/src/identity/service.py:102`

The intended direction discussed afterward is phone-number OTP through a managed provider, with the backend verifying the provider's identity token. Before changing code, the specification must decide the provider and define account creation, token verification, session behavior, logout, recovery, and phone-number changes.

### 2. Idempotency does not satisfy the written API contract

The specification requires an `Idempotency-Key` UUID for every mutation except login, refresh, and logout, scoped by store, user, HTTP method, and route:

- `app/docs/backend/specs/2026-10-07-backend-foundation-design.md:235`

Current mismatches:

- Product creation accepts a missing key: `store/backend/src/catalog/router.py:28`.
- An invalid product key is silently ignored: `store/backend/src/catalog/router.py:32-37`.
- Product creation does not persist and replay the response: `store/backend/src/catalog/service.py:58-130`.
- Billing mutation headers are optional: `store/backend/src/billing/router.py:19-30` and `store/backend/src/billing/router.py:68-170`.
- Stored idempotency uniqueness covers only store and key: `store/backend/src/shared/idempotency_models.py:11-19`.

This can allow duplicate products or bill mutations during mobile retries and prevents safe reuse of the same UUID across different routes.

### 3. Required optimistic concurrency is optional

The specification requires `If-Match` for product edits and draft-bill mutations:

- `app/docs/backend/specs/2026-10-07-backend-foundation-design.md:233`

The implementation permits the header to be absent:

- Product route: `store/backend/src/catalog/router.py:78-89`.
- Product service checks it only when provided: `store/backend/src/catalog/service.py:203-216`.
- Bill mutation routes: `store/backend/src/billing/router.py:68-170`.
- Bill service returns without checking when it is absent: `store/backend/src/billing/service.py:74-87`.

Without mandatory version checks, two phones can overwrite or mutate stale state without receiving the intended conflict response.

### 4. Refresh-token rotation has a concurrency race

The refresh service reads the device session without locking it, checks whether it is revoked, then marks it revoked and creates the replacement:

- `store/backend/src/identity/service.py:147-185`

Two concurrent refresh requests can both observe the original token as active. If the custom refresh-session system remains after the OTP redesign, the lookup and rotation need database-level serialization or an atomic conditional update. If managed authentication replaces this system, the obsolete flow should be removed instead.

## P2 — Stabilization Work

### 5. Passing tests were not reproducible

`app/PROJECT_PROGRESS.md:187` records 18 passing tests. During the review:

- The default Pytest command crashed while auto-loading an unrelated system ROS plugin.
- Disabling all plugin auto-loading also disabled the required async plugin.
- Loading the intended async plugin allowed collection, but database-dependent tests waited because PostgreSQL was not responding on port 5434.

Ruff checking, Ruff formatting verification, and mypy succeeded. The Pytest claim is therefore unverified in the current environment rather than proven false.

Required cleanup:

- Isolate Pytest from unrelated globally installed plugins.
- Document and automate PostgreSQL startup and readiness.
- Add a bounded database connection timeout.
- Separate pure unit tests from PostgreSQL integration tests.
- Record the exact successful command and environment with future test claims.

### 6. Tests currently accept weaker behavior than the specification

The catalog tests create products without an idempotency key and expect success:

- `store/backend/tests/test_catalog.py:63-68`

The tests cover stale `If-Match` values but do not reject a missing header. Contract tests should first define the required failure responses for missing/invalid idempotency keys and missing concurrency headers.

### 7. Configuration has unsafe fallbacks

The configuration provides development database credentials, a known default JWT secret, and wildcard CORS:

- `store/backend/src/shared/config.py:14-24`

Development defaults are acceptable locally, but production startup should fail when secrets and allowed origins have not been configured explicitly.

### 8. Status documentation overstates readiness

The plan says `Approved for Implementation`:

- `app/docs/backend/plans/2026-10-07-backend-foundation-plan.md:4`

The progress record presents the backend and tests as complete:

- `app/PROJECT_PROGRESS.md:185-189`

These should be changed to something like `Prototype — revision required` until the authentication decision, contract fixes, and reproducible tests are complete. This is a P2 documentation issue, not a critical runtime defect.

## What Is Already Sound

### Atomic checkout structure

The checkout implementation follows the intended transaction shape:

- Locks the bill row: `store/backend/src/billing/service.py:535-541`.
- Sorts and locks product rows deterministically: `store/backend/src/billing/service.py:566-575`.
- Validates all stock before deduction: `store/backend/src/billing/service.py:581-593`.
- Writes sale-ledger entries and deducts balances: `store/backend/src/billing/service.py:595-611`.
- Completes and commits the bill in the same transaction: `store/backend/src/billing/service.py:613-633`.

This is a good basis for the billing backend, subject to successful concurrency tests against PostgreSQL.

### Inventory adjustment safeguards

Inventory adjustments reject missing and invalid idempotency keys and lock the product row before mutation:

- `store/backend/src/inventory/service.py:33-39`
- `store/backend/src/inventory/service.py:64-69`

### Static code health

The reviewed workspace passed Ruff linting, Ruff formatting verification, and mypy across the backend source. Both the application documentation repository and standalone backend repository were clean when this audit was written.

## Recommended Order of Work

1. Decide and document the managed phone-OTP provider and complete authentication flow.
2. Update the backend specification and mark the plan as a prototype/draft.
3. Add failing API contract tests for required idempotency and `If-Match` behavior.
4. Define whether managed authentication removes the custom refresh-token system; otherwise make rotation atomic.
5. Update the implementation plan for the agreed fixes and obtain approval.
6. Implement fixes in separate commits.
7. Run the full suite against a healthy PostgreSQL instance and update the progress record with reproducible evidence.

## Final Assessment

The backend should be preserved as a prototype rather than discarded. Its database and checkout foundations are useful, but authentication and mutation-safety contracts need revision before the Flutter application relies on it. No issue found here currently warrants P0 classification.
