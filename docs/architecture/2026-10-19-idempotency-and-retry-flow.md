# Idempotency and Retry Flow

**Status:** Implemented-system map  
**Verified:** 2026-10-19

Idempotency means that retrying the same intended mutation does not perform it
twice. This system uses two related but separate mechanisms:

1. **HTTP mutation idempotency** through the `Idempotency-Key` header and the
   PostgreSQL `idempotency_records` table.
2. **Offline draft-operation idempotency** through stable operation UUIDs,
   device sequences, the Drift outbox, and PostgreSQL
   `bill_draft_operations` receipts.

Neither mechanism replaces optimistic concurrency. `If-Match` and draft
`base_version` still decide whether the intended change is based on the current
resource version.

## 1. Whole idempotency architecture

```mermaid
flowchart TB
    subgraph Flutter[Flutter device]
        Intent[User mutation]
        PayloadKey[Stable logical payload key]
        HTTPKey[UUID Idempotency-Key]
        LocalTx[Atomic local draft transaction]
        Projection[(Drift bill projection)]
        Outbox[(Drift draft outbox)]
        Retry[Retry controller]
    end

    subgraph FastAPI[FastAPI backend]
        HTTPHash[Canonical HTTP request hash]
        Claim[ScopedIdempotency.claim]
        Domain[Domain mutation or checkout]
        Complete[ScopedIdempotency.complete]
        DraftHash[Canonical draft-operation hash]
        DraftProcessor[DraftSyncService]
    end

    subgraph PostgreSQL[PostgreSQL]
        Idem[(idempotency_records)]
        Receipts[(bill_draft_operations)]
        Business[(Products, stock, bills, lines and settlements)]
    end

    Intent --> PayloadKey --> HTTPKey
    HTTPKey -->|Idempotency-Key header| HTTPHash --> Claim --> Idem
    Claim -->|new owner| Domain --> Business
    Domain --> Complete --> Idem
    Claim -->|duplicate| Idem

    Intent --> LocalTx
    LocalTx --> Projection
    LocalTx --> Outbox
    Outbox --> Retry --> DraftHash --> DraftProcessor --> Receipts
    DraftProcessor --> Business
    Receipts -->|acknowledgement| Retry
```

## 2. HTTP idempotency table

```mermaid
erDiagram
    USERS o|--o{ IDEMPOTENCY_RECORDS : optionally_scopes
    STORES o|--o{ IDEMPOTENCY_RECORDS : optionally_scopes

    IDEMPOTENCY_RECORDS {
        uuid id PK
        string scope_type
        string scope_id
        uuid user_id FK
        uuid store_id FK
        string http_method
        string route_template
        uuid idempotency_key
        string request_hash
        string status
        int response_code
        text response_body
        datetime created_at
    }
```

The database uniqueness rule is:

```text
(scope_type, scope_id, http_method, route_template, idempotency_key)
```

This means the same UUID can safely exist in a different store/user scope or on
a different route. Within the same scope and route, only one row can win.

### What is hashed

```mermaid
flowchart LR
    Path[Sorted path parameters]
    Body[Request body]
    Preconditions[Sorted preconditions such as If-Match]
    Canonical[Canonical compact JSON]
    SHA[SHA-256 request hash]

    Path --> Canonical
    Body --> Canonical
    Preconditions --> Canonical
    Canonical --> SHA
```

For checkout, for example, the hash includes:

- `bill_id` from the URL;
- cash, UPI, or credit request data;
- the expected bill version from `If-Match`.

Therefore, reusing a key to checkout another bill, change the tendered amount,
or use a different bill version is rejected rather than replayed.

## 3. Normal HTTP mutation flow

```mermaid
sequenceDiagram
    actor User
    participant App as Flutter
    participant API as FastAPI service
    participant Idem as idempotency_records
    participant Domain as Domain tables

    User->>App: Submit mutation
    App->>App: Generate UUID key for this payload
    App->>API: Request + Idempotency-Key + If-Match
    API->>API: Compute canonical request hash
    API->>Idem: INSERT in_progress ON CONFLICT DO NOTHING

    alt insert wins
        Idem-->>API: Claim owner
        API->>Domain: Execute business mutation
        API->>Idem: Store completed status and exact response
        API->>Domain: Commit mutation and idempotency row together
        API-->>App: Success response
    else existing completed row with same hash
        Idem-->>API: Stored response
        API-->>App: Replay success without running mutation
    else same key but different hash
        API-->>App: 409 idempotency_conflict
    else committed in_progress row
        API-->>App: 503 idempotency_incomplete
    end
```

The business mutation and completed idempotency record are committed in the
same PostgreSQL transaction. The system cannot commit the sale but forget its
retry receipt, or store a successful receipt while rolling the sale back.

## 4. Two simultaneous requests

```mermaid
sequenceDiagram
    participant A as Request A
    participant PG as PostgreSQL unique constraint
    participant B as Request B

    A->>PG: Insert scoped key
    PG-->>A: Owner
    B->>PG: Insert same scoped key
    Note over B,PG: Waits on the concurrent unique-key transaction
    A->>PG: Complete response and commit
    PG-->>B: Conflict-do-nothing
    B->>PG: Read completed row
    PG-->>B: Stored response
```

Only the owner performs the mutation. The waiter receives the owner's response.

If Request A rolls back instead, its inserted row disappears. Request B can
then insert the key and become the owner. This is why a crashed or rejected
attempt does not permanently poison the key.

## 5. Flutter HTTP retry policy

```mermaid
flowchart TD
    Submit[User submits payload] --> Logical[Build logical payload key]
    Logical --> Existing{Key already retained for this payload?}
    Existing -->|no| Generate[Generate UUID]
    Existing -->|yes| Reuse[Reuse UUID]
    Generate --> Send[Send request]
    Reuse --> Send
    Send --> Result{Result}
    Result -->|success| Clear[Clear retained key]
    Result -->|network outcome unknown| Keep[Keep same key for Retry]
    Keep --> Reuse
    Result -->|definitive editable error| Clear
    Result -->|payload changes| NewPayload[Build a different logical key]
    NewPayload --> Generate
```

The key must survive an uncertain network failure because the server may have
committed even though the response never reached the phone. A new key in that
situation could perform the action twice.

Examples:

| Operation | Logical payload identity contains |
|---|---|
| Checkout | bill ID, bill version, method, tender/customer/payment fields |
| Add bill line | bill, product, selling option, base quantity |
| Product save | submitted form payload |
| Stock adjustment | product, version, quantity and reason |

## 6. Offline draft operation tables

### Device outbox

```mermaid
erDiagram
    DEVICE_IDENTITIES ||--o{ DRAFT_OUTBOX_OPERATIONS : allocates_sequence
    BILLS ||--o{ DRAFT_OUTBOX_OPERATIONS : logical_target

    DEVICE_IDENTITIES {
        int id PK
        text device_id
        int next_sequence
        datetime created_at
    }
    DRAFT_OUTBOX_OPERATIONS {
        text operation_id PK
        text store_id
        text bill_id
        text device_id
        int device_sequence
        text operation_type
        int base_version
        text payload_json
        text request_hash
        text retry_state
        int attempt_count
        datetime last_attempt_at
        text last_error_code
        text last_error_message
        datetime occurred_at
    }
```

The outbox row, device sequence allocation, and materialized draft change are
written in one Drift transaction. The composite `(device_id, device_sequence)`
is unique.

### Server receipt log

```mermaid
erDiagram
    STORES ||--o{ BILL_DRAFT_OPERATIONS : scopes

    BILL_DRAFT_OPERATIONS {
        uuid operation_id PK
        uuid store_id FK
        uuid bill_id
        uuid device_id
        bigint device_sequence
        string operation_type
        int base_version
        string request_hash
        string status
        int result_version
        json result_body
        string error_code
        json error_details
        datetime occurred_at
        datetime processed_at
    }
```

`bill_id` is intentionally not a foreign key because rejected or conflicted
create attempts may need a receipt even when no bill row exists. The server
also enforces uniqueness on `(device_id, device_sequence)`.

## 7. Offline operation lifecycle

```mermaid
stateDiagram-v2
    [*] --> Pending: local transaction commits
    Pending --> Sending: selected for upload
    Sending --> Acknowledged: applied or duplicate
    Sending --> Blocked: rejected or conflict
    Sending --> Pending: transport outcome unknown
    Sending --> Pending: app restarts and recovers interrupted send
    Blocked --> Superseded: recovered bill replaces conflicted work
    Acknowledged --> [*]: cleanup after retention period
```

Pending and blocked operations are never removed by age cleanup. Only old
acknowledged receipts are eligible for device cleanup.

## 8. Draft batch processing

```mermaid
flowchart TD
    Batch[Operations sorted by device sequence]
    Envelope[Validate one device and increasing sequences]
    Existing{operation_id already stored?}
    Hash{Stored hash equals submitted operation?}
    Replay[Return duplicate or stored failure]
    Reuse[Reject operation_id_reused]
    Sequence{device sequence already spent?}
    SequenceReject[Reject device_sequence_reused]
    Permission{Permission still allowed?}
    PermissionReject[Record rejection]
    Savepoint[Run shared draft command in savepoint]
    Outcome{Command result}
    Applied[Record applied receipt and server version]
    Failed[Record rejected or conflict receipt]
    Block[Block later operations for that draft in this batch]
    Commit[Commit entire batch transaction]

    Batch --> Envelope --> Existing
    Existing -->|yes| Hash
    Hash -->|same| Replay --> Commit
    Hash -->|different| Reuse --> Commit
    Existing -->|no| Sequence
    Sequence -->|yes| SequenceReject --> Commit
    Sequence -->|no| Permission
    Permission -->|no| PermissionReject --> Block
    Permission -->|yes| Savepoint --> Outcome
    Outcome -->|success| Applied --> Commit
    Outcome -->|business rejection or divergence| Failed --> Block
    Block --> Commit
```

Each expected business failure runs inside a savepoint so it can become a
durable per-operation result without losing unrelated drafts in the same batch.
An unexpected infrastructure failure rolls back the entire batch.

## 9. Offline lost-response example

```mermaid
sequenceDiagram
    participant Device
    participant API
    participant Receipts as bill_draft_operations
    participant Bill

    Device->>API: Send operation O-17, sequence 42
    API->>Bill: Apply line mutation
    API->>Receipts: Store O-17 result
    API->>API: Commit batch
    Note over API,Device: Response is lost
    Device->>Device: sending returns to pending
    Device->>API: Retry O-17, sequence 42
    API->>Receipts: Find operation O-17 and matching hash
    Receipts-->>API: Stored applied result
    API-->>Device: duplicate plus server version
    Device->>Device: Mark outbox row acknowledged
```

The bill is changed once even though the operation crosses the network twice.

## 10. How idempotency and versioning differ

| Mechanism | Question answered | Example failure prevented |
|---|---|---|
| Idempotency key | “Have I already executed this same intent?” | Double checkout after lost response |
| Request hash | “Does this key still mean the same exact request?” | Reusing checkout key with a different amount |
| `If-Match` / base version | “Was this edit based on the latest resource?” | Two cashiers overwriting each other's bill edit |
| Device sequence | “Is this device replaying operations in its original order?” | Reordering offline line edits |
| Operation UUID | “Has this exact offline operation already been processed?” | Duplicate offline operation delivery |
| Database transaction | “Did the business change and receipt commit together?” | Sale committed without retry evidence |

All are required. ACID alone does not identify a repeated network request, and
idempotency alone does not make a stale edit valid.

## 11. Outcome matrix

| Retry scenario | Result |
|---|---|
| Same HTTP key, scope, route, hash; original completed | Stored response replayed |
| Same HTTP key but changed path/body/version | `409 idempotency_conflict` |
| Same HTTP key while a committed incomplete record exists | `503 idempotency_incomplete` |
| Original HTTP transaction rolled back | Retry may become the new owner |
| Same draft operation ID and same operation hash | `duplicate` or stored rejection/conflict replayed |
| Same draft operation ID with different content | `operation_id_reused` |
| Different operation ID reuses a device sequence | `device_sequence_reused` |
| Draft operation has stale base version | Conflict receipt; local draft needs recovery |
| Upload transport fails | Same operation ID and sequence return to pending |

## 12. Source map

| Concern | Source |
|---|---|
| HTTP record model | `store/backend/src/shared/idempotency_models.py` |
| Atomic claim and replay | `store/backend/src/shared/idempotency.py` |
| Canonical SHA-256 hash | `store/backend/src/shared/request_hash.py` |
| Checkout integration | `store/backend/src/billing/checkout_service.py` |
| Server draft receipt | `store/backend/src/billing/draft_sync_models.py` |
| Draft batch processor | `store/backend/src/billing/draft_sync_service.py` |
| Device outbox schema | `store/app/lib/core/database/app_database.dart` |
| Atomic local operation write | `store/app/lib/features/offline/data/draft_outbox_store.dart` |
| Retry/reconciliation coordinator | `store/app/lib/features/offline/application/draft_sync_controller.dart` |
| Flutter checkout key retention | `store/app/lib/features/billing/application/checkout_controller.dart` |

