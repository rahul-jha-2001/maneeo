# Store Users, Multiple Roles, and Join-Code Access Implementation Plan

**Spec Reference:** [docs/users/specs/2026-10-09-store-users-roles-access-design.md](file:///home/rahul/some-shit/docs/users/specs/2026-10-09-store-users-roles-access-design.md)  
**Date:** 2026-10-09  
**Status:** In Progress

---

## 1. Scope & Objective

Implement end-to-end staff onboarding, RBAC, and store join-code management across:
1. **`backend` (FastAPI + SQLAlchemy + PostgreSQL + Alembic)**:
   - Database schema migrations, model definitions, constraints, indexes.
   - RBAC seed data (`roles`, `permissions`, `role_permissions`).
   - `TenantContext` & `require_permission` dependency enforcement across all routes.
   - Profile onboarding & decoupled store creation (`POST /api/v1/auth/bootstrap`, `POST /api/v1/stores`).
   - Store access request lifecycle (`POST /api/v1/store-access-requests`, `GET /mine`).
   - Owner staff management API (join-code, pending requests, approval, rejection, role replacement, suspension).
   - Audit event logging (`store_access_audit_events`).
2. **`unknown` (Flutter mobile app)**:
   - Session states (`SessionNeedsProfile`, `SessionNeedsStoreAction`, `SessionPendingApproval`, `SessionNeedsStoreSelection`, `SessionReady`).
   - Profile name onboarding, create store, join store by 6-char code.
   - Role & permission-aware navigation (`can(permission)`), role badges (`OWNER`, `INVENTORY`, `CASHIER`, `INVENTORY + CASHIER`).
   - Owner-only Users screen (join code copy, pending requests, approval dialog, active/suspended staff management).
   - Action guards & handling of `permission_denied` errors.
3. **Automated Verification**:
   - Backend unit and integration tests (migrations, concurrency, idempotency, permission matrices).
   - Flutter unit and widget tests (session states, join code, onboarding, RBAC navigation and actions).

---

## 2. Phase Breakdown

### Phase 1: Database Migration & Schema Models (`backend`)
- [ ] Add Alembic migration:
  - Add & backfill `users.display_name`.
  - Add `stores.join_code` (6-char alphanumeric).
  - Update `store_memberships`: replace `role` with `membership_type`, `status`, `version`, `approved_by_user_id`, `approved_at`, single-owner unique index.
  - Create `roles`, `permissions`, `role_permissions`, `membership_roles`.
  - Create `store_access_requests`.
  - Create `store_access_audit_events`.
  - Seed roles and role-permission matrix.
- [ ] Update SQLAlchemy models:
  - `src/identity/models.py`: `User.display_name`.
  - `src/stores/models.py`: `Store.join_code`, updated `StoreMembership`, `Role`, `Permission`, `RolePermission`, `MembershipRole`, `StoreAccessRequest`, `StoreAccessAuditEvent`.

### Phase 2: Core Permissions, TenantContext & Route Enforcement (`backend`)
- [ ] Update `src/stores/dependencies.py`:
  - `TenantContext`: `is_owner`, `role_codes`, `permissions`.
  - `get_current_tenant`: enforce `status == 'active'`, resolve permissions.
  - `require_permission(permission: str)` dependency factory.
- [ ] Apply `require_permission` across:
  - `src/stores/router.py`: `store.read`.
  - `src/catalog/router.py`: `catalog.read`, `catalog.write`.
  - `src/inventory/router.py`: `inventory.read`, `inventory.adjust`.
  - `src/billing/router.py`: `billing.read`, `billing.create`, `billing.update`, `billing.complete`, `billing.cancel`.
  - `src/imports/router.py`: `imports.execute`.

### Phase 3: Bootstrap, Store Creation & Store Access Request APIs (`backend`)
- [ ] Update `POST /api/v1/auth/bootstrap`:
  - Require `display_name` for new user (`422 display_name_required`).
  - Return updated store summaries (`is_owner`, `roles`, `permissions`, `membership_status`) and `pending_access_requests`.
- [ ] Add `POST /api/v1/stores`:
  - Name validation, cryptographically secure 6-char join-code generation (`ABCDEFGHJKLMNPQRSTUVWXYZ23456789`), owner membership creation.
- [ ] Add `POST /api/v1/store-access-requests` and `GET /api/v1/store-access-requests/mine`.
- [ ] Add owner staff-management endpoints under `src/stores/router.py`:
  - `GET /api/v1/stores/current/join-code`
  - `GET /api/v1/stores/current/access-requests`
  - `POST /api/v1/stores/current/access-requests/{id}/approve`
  - `POST /api/v1/stores/current/access-requests/{id}/reject`
  - `GET /api/v1/stores/current/memberships`
  - `PATCH /api/v1/stores/current/memberships/{id}`
- [ ] Ensure idempotency, version locking (`If-Match`), audit logging on all mutations.

### Phase 4: Backend Test Suite
- [ ] Add tests for new schemas, migrations, permissions matrix, access requests, approvals/rejections, and concurrency.
- [ ] Verify `./scripts/run_tests.sh` passes 100%.

### Phase 5: Flutter Domain & Session Management (`unknown`)
- [ ] Update models: `UserProfile`, `StoreMembershipSummary`, `PendingAccessRequestSummary`, `StaffMembership`.
- [ ] Update `SessionController` & states:
  - `SessionNeedsProfile`
  - `SessionNeedsStoreAction`
  - `SessionPendingApproval`
  - `SessionNeedsStoreSelection`
  - `SessionReady`
- [ ] Implement `can(permission)` capability helper.

### Phase 6: Flutter Presentation & RBAC UI (`unknown`)
- [ ] Build Profile Name entry screen/dialog.
- [ ] Build Create Store and Join Store dialogs/screens.
- [ ] Build Pending Approval screen (refresh, sign out, create store).
- [ ] Build Owner Users Screen:
  - Store join code display + copy.
  - Pending access requests list + Approve (role checkboxes) / Reject actions.
  - Active staff list + role chips + Edit Roles / Suspend.
  - Suspended staff list + Reactivate.
- [ ] Update Navigation & Screens to obey permissions:
  - Navigation bar adapts destinations based on roles (`OWNER`, `INVENTORY`, `CASHIER`, `INVENTORY + CASHIER`).
  - Catalog write, inventory adjust, and billing actions respect permissions.
  - Handle `403 permission_denied` with session refresh.

### Phase 7: Flutter Test Suite & Verification
- [ ] Write widget & unit tests for new session states, join store, users screen, and permission-based navigation.
- [ ] Verify `dart format`, `flutter analyze`, and `flutter test` pass 100%.
- [ ] Document verification evidence and commit.
