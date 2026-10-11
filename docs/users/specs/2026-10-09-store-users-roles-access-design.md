# Store Users, Multiple Roles, and Join-Code Access Design

**Date:** 2026-10-09

**Status:** Awaiting written-spec approval

**Repositories:** `backend` (FastAPI/PostgreSQL), `unknown` (Flutter)
**Related designs:**
- `docs/backend/specs/2026-10-07-backend-foundation-firebase-design.md`
- `docs/mobile/specs/2026-10-09-flutter-online-backend-integration-design.md`

## 1. Purpose

Allow a store's single owner to onboard and manage staff who authenticate with their own Firebase phone accounts. Staff request access with a permanent six-character store code, the owner approves or rejects the request, and approved staff receive one or both of the predefined `inventory` and `cashier` roles.

The backend remains the authorization authority. Flutter uses returned permissions to shape navigation and controls, but hiding a control never replaces a backend permission check.

## 2. Approved Product Decisions

- A user may belong to multiple stores, but no additional multi-store workflow is added beyond the existing store selector.
- Each store has exactly one owner for this milestone.
- Ownership transfer, a second owner, and owner suspension are not supported.
- Staff may hold multiple roles in the same store.
- Initial staff roles are `inventory` and `cashier` only.
- Roles grant additive permissions. There are no deny rules or per-user permission overrides.
- Custom roles, manager and delivery roles, and role editing are deferred.
- Each store receives one permanent six-character uppercase alphanumeric join code.
- The join code cannot be rotated, revoked, or disabled in this milestone.
- Entering a join code creates a pending request; it never grants store access directly.
- The owner approves a request and selects at least one staff role.
- Invitation links are deferred. A later link will submit the same join-code/access-request workflow rather than introduce a second authorization path.

## 3. Non-Goals

This design does not include:

- public cloud deployment or production infrastructure;
- invitation links, email invitations, SMS invitations, or push notifications;
- join-code rotation, expiration, revocation, or usage limits;
- multiple owners or ownership transfer;
- custom roles or individual permission toggles;
- manager or delivery workflows;
- staff deletion that erases history;
- per-device remote logout;
- time schedules, attendance, payroll, or employee HR records;
- offline authorization or offline mutations; or
- rate limiting suitable for a public internet deployment.

Before exposing the API publicly, join-code attempt throttling and code rotation/revocation require a separate hardening design.

## 4. Terminology

**User:** A person authenticated by an immutable Firebase `uid`. The verified phone number is identity contact data; `display_name` is the person's application profile name.

**Owner membership:** The single immutable owner relationship created with the store. It grants every store permission.

**Staff membership:** An approved user-to-store relationship with one or more assigned roles.

**Role:** A predefined bundle of permissions. A membership may have multiple roles.

**Permission:** A stable backend capability code such as `inventory.adjust`.

**Join code:** A permanent six-character store discovery code. It creates a request but is not proof of authorization.

**Access request:** A pending, approved, or rejected request by a user to join a store.

## 5. User Journeys

### 5.1 New owner

```text
Firebase phone sign-in
  -> bootstrap user profile
  -> enter display name
  -> choose Create store
  -> enter store name
  -> backend atomically creates store + owner membership + join code
  -> app opens the store
```

### 5.2 New or existing staff member

```text
Firebase phone sign-in
  -> bootstrap user profile
  -> enter display name when missing
  -> no active membership: choose Join store
  -> enter six-character code
  -> backend creates pending access request
  -> app shows Pending approval
  -> owner approves and selects Inventory, Cashier, or both
  -> staff refreshes session
  -> approved store becomes selectable
```

### 5.3 Owner manages staff

```text
Users screen
  -> view permanent store code
  -> view pending requests
  -> approve with one or more roles, or reject
  -> view active/suspended staff
  -> replace the complete role set
  -> suspend or reactivate staff
```

Role replacement is intentional. The API accepts the desired complete role set rather than incremental add/remove operations, making the resulting authorization state explicit.

### 5.4 Multi-store user

An approved membership is added to the same list already returned during bootstrap. If the user has more than one active membership, the existing store-selection experience is used. No new cross-store dashboard is introduced.

## 6. Architecture

```text
Firebase Auth
    |
    v
User profile
    |
    +-----------------------+
    |                       |
    v                       v
Create store          Enter join code
    |                       |
    v                       v
Owner membership      Access request (pending)
                            |
                            v
                      Owner decision
                            |
                            v
                      Staff membership
                            |
                            v
                MembershipRole -> RolePermission
                            |
                            v
                  TenantContext.permissions
                            |
                            v
                     Endpoint authorization
```

Firebase tokens identify the user only. Store roles and permissions must never be copied into Firebase custom claims because membership changes need to affect the next backend request without waiting for token refresh.

## 7. Data Model

### 7.1 `users`

Add:

- `display_name TEXT NOT NULL` after development-data backfill;

Existing fields remain:

- `id UUID PRIMARY KEY`;
- `firebase_uid TEXT NOT NULL UNIQUE`;
- `phone_number TEXT NOT NULL UNIQUE`;
- `is_active BOOLEAN NOT NULL`;
- timestamps.

Names are trimmed, 1–100 Unicode characters, and must contain at least one non-whitespace character. Names are not unique and are not used for authentication.

### 7.2 `stores`

Add:

- `join_code CHAR(6) NOT NULL UNIQUE`.

The alphabet is `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`, excluding visually confusing `0`, `O`, `1`, and `I`. Codes are normalized to uppercase before lookup.

The code is stored as plaintext for this local MVP because the owner must retrieve and share the permanent value, it cannot be rotated, and it grants no access without approval. This is an explicit local-MVP trade-off and must be revisited before public deployment.

Code generation uses a cryptographically secure random generator and retries on the unique constraint. Store creation and owner membership creation remain one database transaction.

### 7.3 `store_memberships`

Replace the current single `role` string with:

- `membership_type TEXT NOT NULL CHECK membership_type IN ('owner', 'staff')`;
- `status TEXT NOT NULL CHECK status IN ('active', 'suspended')`;
- `version INTEGER NOT NULL DEFAULT 1`;
- `approved_by_user_id UUID NULL REFERENCES users(id)`;
- `approved_at TIMESTAMPTZ NULL`.

Retain unique `(store_id, user_id)`.

Add a partial unique index allowing only one owner membership per store:

```sql
CREATE UNIQUE INDEX uq_store_single_owner
ON store_memberships (store_id)
WHERE membership_type = 'owner';
```

Add a check constraint requiring owner memberships to remain active. Service logic forbids changing or deleting an owner membership. Store creation is the only operation that creates one.

### 7.4 `roles`

- `id UUID PRIMARY KEY`;
- `code TEXT NOT NULL UNIQUE`;
- `name TEXT NOT NULL`;
- `description TEXT NOT NULL`.

Seed exactly:

- `inventory`;
- `cashier`.

Roles are system-defined rather than store-defined in this milestone.

### 7.5 `permissions`

- `code TEXT PRIMARY KEY`;
- `description TEXT NOT NULL`.

Seed the permission codes from the matrix in Section 8. Codes are application contracts and cannot be invented through an API.

### 7.6 `role_permissions`

- `role_id UUID NOT NULL REFERENCES roles(id)`;
- `permission_code TEXT NOT NULL REFERENCES permissions(code)`;
- primary key `(role_id, permission_code)`.

### 7.7 `membership_roles`

- `membership_id UUID NOT NULL REFERENCES store_memberships(id) ON DELETE CASCADE`;
- `role_id UUID NOT NULL REFERENCES roles(id)`;
- `assigned_by_user_id UUID NOT NULL REFERENCES users(id)`;
- `assigned_at TIMESTAMPTZ NOT NULL`;
- primary key `(membership_id, role_id)`.

Only staff memberships have rows in this table. Owner permissions are implicit and are not duplicated as role assignments.

### 7.8 `store_access_requests`

- `id UUID PRIMARY KEY`;
- `store_id UUID NOT NULL REFERENCES stores(id)`;
- `user_id UUID NOT NULL REFERENCES users(id)`;
- `status TEXT NOT NULL CHECK status IN ('pending', 'approved', 'rejected')`;
- `version INTEGER NOT NULL DEFAULT 1`;
- `requested_at TIMESTAMPTZ NOT NULL`;
- `decided_at TIMESTAMPTZ NULL`;
- `decided_by_user_id UUID NULL REFERENCES users(id)`;
- `created_at` and `updated_at`.

Add a partial unique index on `(store_id, user_id)` where `status='pending'`. Approved or rejected history remains immutable; a rejected user may submit a later request.

### 7.9 `store_access_audit_events`

- `id UUID PRIMARY KEY`;
- `store_id UUID NOT NULL`;
- `actor_user_id UUID NOT NULL`;
- `target_user_id UUID NOT NULL`;
- `membership_id UUID NULL`;
- `access_request_id UUID NULL`;
- `action TEXT NOT NULL`;
- `before_state JSONB NULL`;
- `after_state JSONB NULL`;
- `request_id TEXT NOT NULL`;
- `created_at TIMESTAMPTZ NOT NULL`.

Allowed actions:

- `access_requested`;
- `access_approved`;
- `access_rejected`;
- `roles_replaced`;
- `membership_suspended`;
- `membership_reactivated`.

Audit rows are append-only through application code.

## 8. Permission Model

### 8.1 Permission bundles

| Permission | Owner | Inventory | Cashier |
|---|---:|---:|---:|
| `store.read` | Yes | Yes | Yes |
| `store.users.manage` | Yes | No | No |
| `catalog.read` | Yes | Yes | Yes |
| `catalog.write` | Yes | Yes | No |
| `inventory.read` | Yes | Yes | Yes |
| `inventory.adjust` | Yes | Yes | No |
| `billing.read` | Yes | No | Yes |
| `billing.create` | Yes | No | Yes |
| `billing.update` | Yes | No | Yes |
| `billing.complete` | Yes | No | Yes |
| `billing.cancel` | Yes | No | Yes |
| `imports.execute` | Yes | No | No |

Multiple roles produce the union of their permissions. There are no deny permissions.

### 8.2 Backend enforcement

`TenantContext` changes from a single `role` string to:

```python
class TenantContext:
    store: Store
    membership: StoreMembership
    user: AuthenticatedUser
    store_id: uuid.UUID
    user_id: uuid.UUID
    is_owner: bool
    role_codes: frozenset[str]
    permissions: frozenset[str]
```

Add a dependency factory:

```python
def require_permission(permission: str) -> Callable[..., Awaitable[TenantContext]]:
    ...
```

It depends on `get_current_tenant`, returns the same context when allowed, and raises `PermissionDeniedException` otherwise.

`get_current_tenant` must reject suspended memberships as `404 store_not_found`, preserving the existing anti-enumeration behavior. A disabled global user remains `403 user_disabled` before tenant resolution.

### 8.3 Route mapping

- Store detail: `store.read`.
- Product list, product detail, barcode lookup: `catalog.read`.
- Product create/update: `catalog.write`.
- Stock ledger: `inventory.read`.
- Stock adjustment: `inventory.adjust`.
- Bill list/detail: `billing.read`.
- Draft creation: `billing.create`.
- Add/update/delete bill line: `billing.update`.
- Complete bill: `billing.complete`.
- Cancel bill: `billing.cancel`.
- Snapshot import: `imports.execute`.
- Join-code display, pending requests, approval/rejection, membership role/status changes: `store.users.manage`.

Every route retains existing tenant filtering, idempotency, row locking, request hashing, and `If-Match` behavior where already required.

## 9. Authentication and Onboarding Contract

### 9.1 Bootstrap

`POST /api/v1/auth/bootstrap` remains the authenticated identity synchronization operation but no longer requires immediate store creation.

Request:

```json
{
  "display_name": "Rahul"
}
```

`display_name` is optional for an existing complete profile. A new user without it receives `422 display_name_required`. Retrying with a name creates exactly one internal user and no store.

Response:

```json
{
  "user": {
    "id": "uuid",
    "firebase_uid": "firebase-uid",
    "phone_number": "+919999999999",
    "display_name": "Rahul",
    "is_active": true,
    "created_at": "timestamp",
    "updated_at": "timestamp"
  },
  "stores": [],
  "pending_access_requests": [],
  "is_new_user": true
}
```

Store summaries replace the single `role` string with:

```json
{
  "store_id": "uuid",
  "store_name": "Rahul General Store",
  "is_owner": false,
  "roles": ["inventory", "cashier"],
  "permissions": ["store.read", "catalog.read", "catalog.write", "inventory.read", "inventory.adjust", "billing.read", "billing.create", "billing.update", "billing.complete", "billing.cancel"],
  "membership_status": "active",
  "membership_version": 3,
  "created_at": "timestamp"
}
```

Only active memberships appear in `stores`. Pending requests are separate and do not supply a usable store ID to feature repositories.

### 9.2 Store creation

Add `POST /api/v1/stores` without `X-Store-ID`.

Headers:

- Firebase bearer token;
- UUID `Idempotency-Key`.

Body:

```json
{"name":"Rahul General Store"}
```

One transaction creates the store, permanent join code, and owner membership. A user may create more than one store later; this design does not add a special multi-store management UI.

## 10. Store Access API

All mutations require a UUID `Idempotency-Key`. Store-scoped owner operations require `X-Store-ID`. Versioned request and membership changes require `If-Match` with the current integer version.

### 10.1 Submit access request

`POST /api/v1/store-access-requests`

No `X-Store-ID` is required.

```json
{"join_code":"7K3M9Q"}
```

The response exposes enough information for the requester to recognize the pending request:

```json
{
  "id":"uuid",
  "store_name":"Rahul General Store",
  "status":"pending",
  "version":1,
  "requested_at":"timestamp"
}
```

An invalid code returns `404 invalid_join_code` without revealing another store identifier. Existing members receive `409 already_store_member`. An existing pending request returns the original pending representation for an identical idempotent replay or `409 access_request_pending` for a new logical request.

### 10.2 List own requests

`GET /api/v1/store-access-requests/mine`

Returns the authenticated user's pending, approved, and rejected requests ordered newest first. This endpoint does not grant tenant access.

### 10.3 Owner reads join code

`GET /api/v1/stores/current/join-code`

Requires `store.users.manage`. Returns the permanent six-character code. Staff receive `403 permission_denied`.

### 10.4 Owner lists pending requests

`GET /api/v1/stores/current/access-requests?status=pending`

Requires `store.users.manage`. Each row contains request ID/version, display name, verified phone number, and request time. The Firebase UID is not exposed.

### 10.5 Approve request

`POST /api/v1/stores/current/access-requests/{request_id}/approve`

Headers include `If-Match: "<request-version>"` and `Idempotency-Key`.

```json
{"role_codes":["inventory","cashier"]}
```

In one transaction the service:

1. locks the request;
2. verifies it belongs to the current store and remains pending;
3. validates a non-empty unique set containing only predefined staff roles;
4. ensures the requester is not already a member;
5. creates one active staff membership;
6. creates the membership-role rows;
7. marks the request approved and increments its version;
8. writes the audit event; and
9. stores the idempotent response.

Concurrent approval attempts create one membership. The winner is replayed for the same key; a competing different action receives a version or immutable-state conflict.

### 10.6 Reject request

`POST /api/v1/stores/current/access-requests/{request_id}/reject`

Requires matching `If-Match` and idempotency headers. It marks the locked pending request rejected and writes an audit event. It does not create a membership.

### 10.7 List staff memberships

`GET /api/v1/stores/current/memberships`

Requires `store.users.manage`. Returns owner and staff records, but the owner record is read-only. Staff records include display name, verified phone number, roles, status, version, approval metadata, and timestamps.

### 10.8 Replace roles or status

`PATCH /api/v1/stores/current/memberships/{membership_id}`

Requires matching `If-Match` and idempotency headers.

```json
{
  "role_codes":["cashier"],
  "status":"active"
}
```

The complete role set is replaced atomically. Active staff require at least one role. `suspended` preserves roles so reactivation restores the prior assignment unless the owner explicitly changes it. Targeting the owner returns `409 owner_membership_immutable`.

## 11. Error Contract

| HTTP | Code | Meaning |
|---:|---|---|
| 401 | `authentication_required` / `invalid_auth_token` | Firebase authentication failed |
| 403 | `permission_denied` | Active member lacks the required capability |
| 404 | `store_not_found` | No active membership or cross-store target |
| 404 | `invalid_join_code` | No store matches the normalized code |
| 409 | `already_store_member` | User already belongs to the store |
| 409 | `access_request_pending` | A pending request already exists |
| 409 | `access_request_decided` | Request is no longer pending |
| 409 | `owner_membership_immutable` | Staff-management endpoint targeted the owner |
| 409 | `version_conflict` | `If-Match` is stale |
| 422 | `display_name_required` | New profile needs a name |
| 422 | `role_required` | Approval/active staff has no roles |
| 422 | `invalid_role` | Role code is not one of the predefined staff roles |

Errors retain the existing structured envelope and request ID. Cross-store request and membership identifiers must behave as not found.

## 12. Flutter Design

### 12.1 Session states

Replace `SessionNeedsInitialStore` with explicit setup states:

```text
SessionNeedsProfile
SessionNeedsStoreAction
SessionPendingApproval
SessionNeedsStoreSelection
SessionReady
```

`SessionNeedsStoreAction` offers Create store and Join store. When the user has pending requests but no active membership, the pending screen lists store name, status, request date, refresh, create-store option, and sign-out.

### 12.2 Session and domain models

`UserProfile` gains `displayName`.

`StoreMembershipSummary` replaces `role` with:

- `isOwner`;
- `roles: Set<String>`;
- `permissions: Set<String>`;
- `membershipStatus`;
- `membershipVersion`.

Add `bool can(String permission)` and use it consistently for navigation and actions.

### 12.3 Navigation

- Owner: Inventory, Billing, Users.
- Inventory-only staff: Inventory.
- Cashier-only staff: Billing.
- Inventory + Cashier staff: Inventory and Billing.

Cashier product lookup remains available inside Billing through `catalog.read`; it does not require the Inventory destination.

The role badge displays `OWNER`, `INVENTORY`, `CASHIER`, or `INVENTORY + CASHIER`.

### 12.4 Users screen

Owner-only screen sections:

- store code with copy/share action;
- pending requests with approve/reject;
- approval dialog with Inventory and Cashier checkboxes;
- active staff with role chips;
- suspended staff;
- edit roles, suspend, and reactivate actions.

At least one role checkbox is required for approval or active staff updates. All mutation buttons disable while submitting and follow the refresh-before-retry policy: a fresh idempotency key is generated per operation and discarded upon completion or failure. If a network-uncertain failure occurs, the owner is instructed to refresh before trying again, with any later attempt generating a new key.

### 12.5 Permission-aware existing screens

Flutter must not construct forbidden mutations:

- staff lacking `catalog.write` do not see create/edit product actions;
- staff lacking `inventory.adjust` do not see stock adjustment actions;
- staff lacking `billing.complete` or `billing.cancel` do not see those controls;
- staff lacking `store.users.manage` do not see Users or join code.

If permissions change while a screen is open, the next backend request remains authoritative. A `permission_denied` response refreshes bootstrap/session state and returns the user to an allowed destination.

## 13. Concurrency and Transaction Boundaries

- Store creation, join-code generation, and owner membership creation are one transaction.
- Access request creation uses a unique pending-request constraint and idempotency.
- Approval locks the access request and creates membership, roles, request transition, audit event, and idempotency result in one transaction.
- Rejection locks and transitions the request with its audit event in one transaction.
- Membership updates lock the staff membership, compare version, replace role rows, update status/version, append audit, and finalize idempotency in one transaction.
- Permission checks read current database membership state on every API request; permission changes do not depend on Firebase token refresh.

## 14. Migration and Compatibility

There is no production data migration requirement.

The Alembic migration must:

1. add and backfill `users.display_name` for development users, then make it non-null;
2. add unique store join codes for existing stores;
3. convert each existing `store_memberships.role='owner'` row into `membership_type='owner'`, `status='active'`;
4. refuse migration if an existing store has zero or more than one owner membership;
5. create roles, permissions, mappings, access requests, membership roles, and audit tables;
6. seed the exact role-permission matrix transactionally; and
7. remove the obsolete membership `role` column only after the conversion checks pass.

The backend and Flutter response contract changes are coordinated and intentionally not backward compatible with the uncommitted development client. No compatibility shim retains the old single `role` field.

## 15. Verification Strategy

### 15.1 Backend tests

- migration succeeds for the current one-owner development schema;
- migration refuses a store with multiple or missing owners;
- join-code generation uses six allowed unique characters;
- bootstrap creates a profile without a store;
- store creation creates exactly one owner under concurrency;
- invalid code reveals no store data;
- duplicate pending request is rejected or replayed deterministically;
- requester cannot use tenant routes before approval;
- owner can approve with one or both roles;
- concurrent approvals create one membership;
- non-owner cannot list, approve, reject, or manage staff;
- inventory-only, cashier-only, combined, suspended, and owner permission matrices are tested against every protected route class;
- cross-store request/membership identifiers return not found;
- role replacement and suspension require current `If-Match`;
- owner membership cannot be mutated;
- audit records contain correct before/after state and actor;
- suspended access fails on the next request.

### 15.2 Flutter tests

- profile-name onboarding;
- create-store versus join-store choice;
- join-code normalization and validation;
- pending approval refresh;
- owner Users destination and staff absence of that destination;
- approval with Inventory, Cashier, and both roles;
- rejection, role replacement, suspension, and reactivation UI;
- navigation for every permission combination;
- forbidden controls are absent;
- permission-denied refresh moves the user to an allowed destination;
- staff-management operations generate a fresh idempotency key per attempt, discard it on finish, and follow the refresh-before-retry policy on network failure;
- multiple memberships continue through existing store selection.

### 15.3 Physical-device acceptance

Using two Firebase test phone accounts on one or two devices:

1. owner signs in and shares the six-character code;
2. staff signs in, supplies a name, and submits the code;
3. staff cannot access the store while pending;
4. owner approves Inventory + Cashier;
5. staff refreshes and can use both permitted workflows;
6. owner removes Inventory, leaving Cashier;
7. staff loses inventory-write controls on refresh and backend rejects a direct inventory mutation;
8. owner suspends staff;
9. the next staff store-scoped request fails and the store disappears from active selection;
10. owner reactivates staff and access returns with the preserved Cashier role.

## 16. Acceptance Criteria

- Every user has a verified Firebase identity and a display name.
- A new user can choose to create a store or request access to an existing store.
- A six-character permanent code creates only a pending request.
- Exactly one owner controls each store.
- The owner can approve/reject requests and manage staff roles/status.
- Staff can hold Inventory, Cashier, or both roles.
- Backend endpoints enforce the permission matrix independently of Flutter.
- Suspensions and role changes affect the next backend request.
- Access changes are auditable.
- Existing multi-store selection continues to work without a new multi-store feature set.
- No cloud deployment, invitation-link, custom-role, or production-hardening work is included.
