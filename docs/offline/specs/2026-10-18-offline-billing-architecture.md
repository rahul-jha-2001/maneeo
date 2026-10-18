# Offline Billing Architecture

**Status:** Approved for implementation

**Date:** 2026-10-18

**Scope:** One selected store, cached reference data, offline billing drafts, online checkout

**Extends:** `docs/sync/specs/2026-10-17-device-data-sync-design.md`

## 1. Intent

The billing counter must remain useful through a temporary loss of internet. A previously authenticated worker may open Billing, identify cached products, and build or edit several drafts for up to 24 hours after the last successful backend bootstrap. The work survives process death and is uploaded when connectivity returns.

This is not offline settlement. Cash, UPI, credit, customer creation, stock deduction, product management, inventory adjustments, authentication, and permission changes remain online-only. PostgreSQL remains the business authority; Drift is a durable device working store.

## 2. Decisions

1. The existing catalogue, stock, and embedding snapshots remain the server-to-device read model.
2. Drift becomes the source read by the Billing workspace for drafts as well as products.
3. Every local draft mutation atomically updates the local projection and appends one immutable outbox operation.
4. Every app installation has a persistent random UUID `device_id`. It is an ownership/co-ordination identifier, not an authentication credential.
5. A draft has one editing device. Another device may read it but must take ownership online before editing.
6. Existing `Bill.version` remains the backend/server revision; no second backend revision counter is introduced.
7. Unsynced drafts and lines use client-generated UUIDs. PostgreSQL allocates the human bill number when the create operation is accepted.
8. An unsynced bill number is nullable. Flutter uses a device-local ordinal only for labels such as `New bill 3`; the ordinal is never sent as the store's human bill number.
9. Offline operations carry a projected `base_version`: create has no base version; each subsequent local operation uses the version expected after the preceding local operation.
10. The backend processes at most 100 operations per request, in ascending device-sequence order, and returns a result for every operation.
11. Server time and server versions decide synchronization. Device timestamps are diagnostic only.
12. A checkout is allowed only after the active draft has no pending operations, has a server number, is owned by this device, and cached authorization has been refreshed online.
13. A normal version or ownership conflict never overwrites either copy. The server copy is retained and the local projection is copied into a new `Recovered …` draft.
14. Cached authorization expires exactly 24 hours after the backend's successful bootstrap time. After expiry, cached store data is read-only until bootstrap succeeds again.
15. Store change and sign-out erase store-owned working data, outbox operations, and cached authorization in one Drift transaction. Firebase sign-out must still complete if local erasure fails; the store stamp prevents exposure afterward.

## 3. Scope

### 3.1 Available offline

- Open Billing from a warm cache.
- Search products and resolve product/pack barcodes from Drift.
- Read cached selling options, prices, and stock.
- Create, rename, cancel, and switch between local drafts.
- Add, change, and remove bill lines.
- Restart the app without losing those drafts or pending operations.
- Browse Inventory product and stock data in read-only mode.

### 3.2 Online-only

- First sign-in, OTP, bootstrap, store creation/joining, and permission changes.
- Checkout and all payment methods.
- Customer lookup or creation and credit changes.
- Product, barcode, selling-option, price, image, or lifecycle mutations.
- Stock receipts, corrections, and ledger mutations.
- Ownership transfer between devices.

### 3.3 Explicit non-goals

- Offline completed sales or provisional stock deduction.
- Multi-device collaborative editing or CRDT/Git-style line merging.
- Last-write-wins conflict resolution.
- A generic bidirectional replication engine for every domain.
- Caching multiple stores simultaneously.
- Background execution guarantees when Android has killed the application.

## 4. Authority and Boundaries

```mermaid
flowchart LR
    UI[Billing workspace] --> LR[Local-first billing repository]
    LR --> DB[(Drift working store)]
    LR --> OUT[(Draft outbox)]

    COORD[Draft sync coordinator] --> OUT
    COORD --> API[FastAPI draft-sync API]
    API --> PG[(PostgreSQL authority)]
    API --> COORD
    COORD --> DB

    SNAP[Existing snapshot sync] --> DB
    PG --> SNAP

    UI --> CHECKOUT[Online checkout API]
    CHECKOUT --> PG
```

The Billing domain owns draft commands and validation. Drift and HTTP are adapters. UI code must not decide retry, deduplication, sequence, or conflict rules.

| Concern | Authority | Device responsibility |
|---|---|---|
| Product identity and selling options | PostgreSQL catalogue | Cache and present last confirmed snapshot |
| Stock available for checkout | PostgreSQL | Show cached quantity as potentially stale |
| Unsynced draft work | Drift until acknowledged | Persist projection and outbox atomically |
| Synced draft and bill number | PostgreSQL | Replace local server fields from acknowledgement/pull |
| Permissions | Backend bootstrap | Enforce cached permissions only within 24-hour window |
| Payment and stock deduction | PostgreSQL checkout transaction | Never simulate completion offline |

## 5. Domain Model

### 5.1 Draft lifecycle

```mermaid
stateDiagram-v2
    [*] --> local: Create offline
    local --> pending: Outbox contains work
    pending --> synced: All operations acknowledged
    pending --> conflicted: Revision or ownership conflict
    conflicted --> pending: Build recovered draft
    synced --> pending: New local edit
    synced --> completed: Online checkout
    local --> cancelled: Local cancel
    pending --> cancelled: Cancel acknowledged
```

`local` and `pending` are both editable when authorization is valid and this device owns the draft. `conflicted` is preserved but not editable; its recovered copy is editable. Completed bills remain server history rather than offline working state.

### 5.2 Operation types

| Type | Payload | Rules |
|---|---|---|
| `create` | `display_name` | `base_version = null`; bill ID is supplied by client |
| `rename` | nullable `display_name` | Trim; blank becomes null; maximum 80 characters |
| `add_line` | `line_id`, `product_id`, `selling_option_id`, `base_quantity` | Positive quantity; line ID supplied by client |
| `change_quantity` | `line_id`, `base_quantity` | Positive quantity; removal uses `remove_line` |
| `remove_line` | `line_id` | Missing/already removed line is rejected, not silently invented |
| `cancel` | empty object | Draft only; no later operation for that draft in the same batch is applied |

Local preview uses the last confirmed catalogue price. When the backend applies `add_line`, it uses current authoritative product/option data and returns the resulting bill. A changed price may therefore alter the local total at synchronization; the UI must show `Price updated after sync`. Inactive/missing products or options reject the operation and put the draft into `Needs attention` without deleting it.

## 6. Backend Persistence

### 6.1 Changes to `bills`

| Column | Type | Rule |
|---|---|---|
| `owner_device_id` | UUID nullable | Null for legacy drafts; populated by create/claim/transfer |
| `last_device_sequence` | BIGINT nullable | Latest accepted sequence from the owning device |

The existing `id`, `number`, `version`, status, totals, line snapshots, and timestamps keep their meanings. `version` increments once per successfully applied draft operation.

### 6.2 New `bill_draft_operations`

| Column | Type | Rule |
|---|---|---|
| `operation_id` | UUID PK | Stable idempotency identity |
| `store_id` | UUID FK | Derived from authenticated tenant |
| `bill_id` | UUID | Target draft; intentionally not an FK so a rejected create can be recorded |
| `device_id` | UUID | Must match draft owner after create |
| `device_sequence` | BIGINT | Positive, monotonically increasing per installation |
| `operation_type` | text | One of the six operation types |
| `base_version` | integer nullable | Null only for create |
| `request_hash` | text | Canonical operation type + payload + IDs + base version |
| `status` | text | `applied`, `rejected`, or `conflict` |
| `result_version` | integer nullable | Authoritative bill version after apply |
| `result_body` | jsonb nullable | Redacted authoritative result required to reproduce duplicate responses |
| `error_code` | text nullable | Stable domain error code |
| `error_details` | jsonb nullable | Redacted machine-readable details |
| `occurred_at` | timestamptz | Device diagnostic timestamp; never ordering authority |
| `processed_at` | timestamptz | Server timestamp |

Indexes/constraints:

- Unique `(device_id, device_sequence)`.
- Unique `operation_id`; reuse with a different request hash returns `rejected / operation_id_reused`.
- Index `(store_id, bill_id, processed_at)` for audit/recovery.
- Check constraints for positive sequence and allowed operation/status values.

The table is an idempotency/audit boundary, not an event-sourced replacement for `bills` and `bill_lines`.

## 7. Backend API Contract

### 7.1 Push draft operations

`POST /api/v1/bills/draft-sync`

Requirements:

- Firebase authentication and selected-store context.
- Maximum 100 operations.
- Operations must have one `device_id` and strictly ascending unique `device_sequence` values.
- The service processes operations sequentially inside one database transaction, using a savepoint per operation so expected domain rejections can be recorded without losing results for unrelated drafts.
- After the first `conflict` or `rejected` result for a draft, later operations for that draft in the batch receive the same status with `draft_sync_blocked`; operations for other drafts continue.
- Unexpected infrastructure errors roll back the whole request; the client retries the same IDs.

Request shape:

```json
{
  "operations": [
    {
      "operation_id": "5eb8...",
      "bill_id": "4ca1...",
      "device_id": "0baa...",
      "device_sequence": 81,
      "type": "add_line",
      "base_version": 2,
      "occurred_at": "2026-10-18T08:30:00Z",
      "payload": {
        "line_id": "da39...",
        "product_id": "68c4...",
        "selling_option_id": "e927...",
        "base_quantity": 25000
      }
    }
  ]
}
```

Response shape:

```json
{
  "server_time": "2026-10-18T08:31:00Z",
  "results": [
    {
      "operation_id": "5eb8...",
      "status": "applied",
      "bill_id": "4ca1...",
      "server_version": 3,
      "bill": { "id": "4ca1...", "number": 104, "version": 3 }
    }
  ]
}
```

Result meanings:

| Result | Meaning | Client action |
|---|---|---|
| `applied` | Command committed now | Mark operation acknowledged and apply returned bill |
| `duplicate` | Same operation/hash was committed earlier | Treat exactly like applied using stored result version/bill |
| `rejected` | Invalid business input or permission | Stop this draft; show actionable error |
| `conflict` | Base version or device ownership differs | Preserve local projection and run recovery |

The server validates the permission required by each operation (`billing.create`, `billing.update`, or `billing.cancel`), store membership, active user, draft status, ownership, exact base version, product/option ownership and activity, fixed/measured quantity rules, and line ownership.

### 7.2 Transfer ownership

`PUT /api/v1/bills/{bill_id}/owner-device`

- Requires internet, `billing.update`, `If-Match`, and `Idempotency-Key`.
- Body: `{ "device_id": "<current installation UUID>" }`.
- Allowed only for a draft.
- Increments `Bill.version`, changes `owner_device_id`, and returns the full bill.
- The Flutter UI requires explicit confirmation that another device's unsynced changes, if any, cannot be seen.

### 7.3 Existing endpoints

Existing create/rename/line/cancel endpoints remain during migration and call the same command service as draft sync. Updated clients send `X-Device-ID`. A null-owned legacy draft is claimed by the first successful online mutation carrying this header. A draft owned by another device returns `draft_owned_by_another_device`.

### 7.4 Checkout guard

Updated checkout sends:

- `X-Device-ID: <installation UUID>`
- `X-Draft-Sequence: <latest local sequence for this draft>`
- existing `If-Match` and `Idempotency-Key`

Checkout returns `409 draft_not_synchronized` unless:

- the device owns the draft;
- `If-Match` equals the server bill version;
- `X-Draft-Sequence` equals `bills.last_device_sequence` (both may be absent only for an untouched legacy draft).

The Flutter app independently blocks checkout while its outbox contains any unacknowledged operation for the bill.

### 7.5 Bootstrap authorization window

Bootstrap adds:

```json
{
  "validated_at": "2026-10-18T08:00:00Z",
  "offline_valid_until": "2026-10-19T08:00:00Z"
}
```

The server sets the second value to exactly 24 hours after `validated_at`. Flutter stores the selected membership and permission set with these timestamps. Local authorization is allowed only when Firebase still has the same signed-in UID, the cached store matches, and server `offline_valid_until` has not passed.

## 8. Flutter Persistence

Schema version advances from v6. All new and migrated billing data is explicitly store-scoped.

### 8.1 Existing table changes

| Table | Required changes |
|---|---|
| `Bills` | `store_id`, nullable `number`, `local_ordinal`, `owner_device_id`, `server_version`, `projected_server_version`, `last_device_sequence`, `sync_state`, `sync_error_code`, `last_local_at`, `last_server_at` |
| `BillLines` | `store_id`; retain client UUID and all existing product/price/unit snapshots |
| `Customers` | `store_id`; uniqueness becomes `(store_id, phone_number)` |
| `BillSettlements` | `store_id` |
| `StorePaymentProfiles` | `store_id` key rather than the `default` sentinel |

`Bills.version` is migrated to `server_version`; domain compatibility may expose it as `version` until callers migrate. `projected_server_version` equals the version expected after replaying every pending local operation.

### 8.2 New tables

`DeviceIdentity` is a singleton row containing `device_id`, `next_sequence`, and `created_at`. Incrementing `next_sequence` occurs in the same transaction that appends an operation.

`OfflineSessions` is a singleton selected-store row containing `firebase_uid`, `user_id`, `store_id`, serialized membership/permission data, `validated_at`, and `offline_valid_until`.

`DraftOutboxOperations` mirrors the wire operation plus:

- `retry_state`: `pending`, `sending`, `acknowledged`, `blocked`, `superseded`;
- `attempt_count`;
- `last_attempt_at`;
- `last_error_code` and redacted `last_error_message`.

Acknowledged operations may be retained for seven days for diagnosis, then removed. Pending/blocked operations are never age-deleted.

### 8.3 Atomic local mutation

For every supported command, one Drift transaction must:

1. verify selected store, cached permission, 24-hour authorization, draft ownership, and local draft status;
2. allocate the next device sequence and operation UUID;
3. validate and apply the command to the materialized bill/line rows;
4. increment `projected_server_version`;
5. append the outbox operation;
6. set the bill to `pending` and update `last_local_at`.

Failure rolls back all six effects. The UI observes Drift and never constructs a second in-memory authoritative draft.

## 9. Synchronization Workflow

```mermaid
sequenceDiagram
    participant UI
    participant Drift
    participant Sync as Draft coordinator
    participant API
    participant PG

    UI->>Drift: Local command transaction
    Drift-->>UI: Updated draft immediately
    Sync->>API: Bootstrap / validate session
    API-->>Sync: Permissions + valid-until
    Sync->>Drift: Read pending ops by sequence
    Sync->>API: POST draft-sync (same stable IDs on retry)
    API->>PG: Apply/dedupe transaction
    PG-->>API: Results + authoritative bills
    API-->>Sync: Per-operation acknowledgements
    Sync->>Drift: Ack + replace server fields atomically
    Sync->>API: Page all server drafts
    API-->>Sync: Current drafts
    Sync->>Drift: Merge non-pending server drafts
    Sync->>API: Existing sync manifest/snapshots
```

Trigger synchronization on:

- successful online bootstrap;
- application launch and foreground resume;
- entry into Billing;
- a connectivity-restored hint;
- a new local operation while the previous request is idle;
- explicit `Retry sync`.

Triggers coalesce into one in-flight run. Connectivity status may start a run but never marks an operation successful; only an API acknowledgement does.

Push precedes pull so a stale server draft cannot overwrite local pending work. The server-draft pull pages `GET /api/v1/bills?status=draft&sort=updated_at_desc` until exhaustion. It updates only drafts with no pending/blocked outbox rows. Catalogue, stock, and embeddings then use the existing manifest/snapshot coordinator.

## 10. Conflict and Recovery

On `conflict`:

1. Mark the original local draft `conflicted` and its remaining operations `blocked`.
2. Store the returned/current server bill as the original bill's authoritative projection.
3. Create a new local draft UUID owned by this device with display name `Recovered <previous label>`.
4. Generate one create operation followed by add-line operations representing the final local projection; preserve line quantities and selected option IDs, not stale server IDs or bill numbers.
5. Mark old operations `superseded` only after the recovered operations commit locally.
6. Show both drafts and a `Review recovered bill` message.

Rejection caused by inactive/missing products or options does not auto-recover repeatedly. It leaves the draft `conflicted/Needs attention`, identifies affected lines, and lets the cashier remove or replace them while online before retrying.

No timestamp-based, last-write-wins, or automatic line-by-line merge is permitted.

## 11. User Experience Rules

- `Offline` is a persistent compact status, not a transient snackbar.
- `Saving locally` appears only during the Drift transaction.
- `Waiting to sync` means at least one pending operation.
- `Synced` means no pending/blocked operation and server fields are current.
- `Needs attention` means rejected/conflicted; it always provides a review action.
- Checkout is disabled with `Connect to sync this bill before payment`.
- After the authorization window expires, show `Reconnect to continue editing`; catalogue and drafts remain readable.
- Inventory mutation controls are disabled offline with `Internet is required to change inventory`.
- Cached stock is labelled `Last checked <time>` while offline; it is never presented as guaranteed checkout availability.

## 12. Failure Behaviour

| Failure | Required behaviour |
|---|---|
| No network before request | Keep pending operations and local projection |
| Timeout after server commit | Retry identical operation IDs; server returns `duplicate` |
| Partial expected rejection | Commit results for unrelated drafts; block later operations for rejected draft |
| Unexpected backend/database error | Roll back entire batch and retry unchanged IDs |
| Permission revoked | Reject push, expire local write authorization, retain read-only drafts |
| 24-hour window expires offline | Read-only mode; no new outbox writes |
| App killed during local command | Drift transaction contains both projection and operation or neither |
| App killed during upload | `sending` rows return to retryable `pending` on next launch |
| Store mismatch | Refuse reads/writes and clear through store-transition transaction |
| Price changed | Apply authoritative bill, highlight changed total before checkout |
| Stock changed | Draft stays valid; checkout performs final stock validation |

## 13. Security and Privacy

- `device_id` is not proof of identity; Firebase and tenant permissions remain mandatory server-side.
- Cached authorization contains only identifiers, display data, roles, and permission codes required by the UI.
- Error persistence and logs must not contain Firebase tokens, raw HTTP bodies, customer phone numbers, or payment references.
- Sign-out makes the cache unreachable immediately by clearing selected-store/session state before presenting signed-out UI.
- Android SQLite encryption is deferred for MVP; revisit before storing offline customer/payment data, which this phase explicitly does not add.

## 14. Observability

Record structured, redacted events for:

- sync run start/end and trigger;
- pending/applied/duplicate/rejected/conflict counts;
- oldest pending operation age;
- recovery draft creation;
- authorization expiry;
- batch latency and retry count.

Do not log operation payloads. A debug-only diagnostics view may show IDs, states, sequences, revisions, and error codes.

## 15. Rollout and Compatibility

1. Deploy additive backend migration and draft-sync endpoints first.
2. Verify old online endpoints and checkout still pass.
3. Release Flutter storage migration with local-first drafts behind `offline_drafts_enabled`, default off.
4. Enable for development/test stores, execute the device checklist, then default on.
5. Keep rollback safe: disabling the flag returns Billing writes to remote-first, but does not delete outbox data.
6. Remove compatibility paths only in a later separately approved migration after no supported client depends on them.

## 16. Decision Log

| Date | Decision | Why | Alternatives rejected |
|---|---|---|---|
| 2026-10-18 | Offline drafts only | Preserves counter work without creating provisional financial truth | Offline cash/UPI/credit settlement |
| 2026-10-18 | PostgreSQL authority, Drift working store | Reuses current ACID checkout and snapshot architecture | Peer/device authority or full replication |
| 2026-10-18 | 24-hour cached authorization | Balances short outages with revoked-access risk | 7 days; valid until sign-out |
| 2026-10-18 | One owning device per draft | Avoids a collaborative merge engine in the MVP | CRDT/event merge; last-write-wins |
| 2026-10-18 | Preserve conflicts as recovered drafts | Never silently destroys cashier work | Overwrite server; block on line merge |
| 2026-10-18 | Reuse `Bill.version` | One concurrency concept is easier to reason about | Add a second backend draft revision |
| 2026-10-18 | Full draft pull after push | Draft counts are small and correctness is clearer | Draft change feed/cursor infrastructure |

## 17. Acceptance Criteria

- A warm-cache user with valid cached authorization can create and edit several drafts in airplane mode.
- Every local edit survives process death and has exactly one outbox operation.
- Retrying after a lost response cannot duplicate a bill, line, or quantity change.
- Checkout cannot run against unsynchronized local work.
- A stale/foreign-device draft cannot be silently overwritten.
- Authorization expiry changes the app to read-only without hiding cached data.
- Inventory remains readable but cannot mutate offline.
- Store transition/sign-out cannot expose the previous store's cached drafts or catalogue.
- Existing online billing, checkout, stock, catalogue, and embedding behaviour remains passing.
