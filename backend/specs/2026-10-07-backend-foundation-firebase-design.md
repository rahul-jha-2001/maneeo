# Backend Foundation with Firebase Phone Authentication

> **Status:** Approved and implemented through backend commit `0bf8113`
> **Supersedes:** `docs/backend/specs/2026-10-07-backend-foundation-design.md`
> **Remaining boundary check:** Firebase Auth Emulator smoke test pending local Firebase tooling setup
> **Next separately planned phase:** Flutter Firebase phone-authentication integration
> **Related audit:** `docs/audits/backend/2026-10-07-backend-changes-audit.md`

## Purpose

Revise the backend foundation so a shopkeeper registers and signs in with a mobile number and SMS OTP through Firebase Authentication. PostgreSQL remains authoritative for stores, memberships, products, inventory, bills, and audit history. Firebase proves the user's phone identity; it does not become the business database.

This revision also closes the mutation-safety and verification gaps found in the backend audit: mandatory idempotency, mandatory optimistic concurrency, reproducible PostgreSQL tests, and production-safe configuration.

## Product Outcome

For the first connected release, an owner must be able to:

1. enter a mobile number in the Flutter application;
2. receive and confirm an SMS OTP through Firebase;
3. create a new store on first sign-in or reopen existing store memberships on later sign-ins;
4. use the same account on multiple phones;
5. scan products, maintain inventory, and create bills against PostgreSQL-backed APIs; and
6. retry interrupted mobile requests without creating duplicate products, stock movements, or bill mutations.

The flow must not require the backend to generate, store, send, or validate OTP codes.

## Approved Direction and Assumptions

- Authentication provider: Firebase Authentication with the phone provider enabled.
- Mobile client: Flutter on Android first; iOS remains compatible but is not required for this milestone.
- Backend identity proof: Firebase ID token sent as `Authorization: Bearer <token>`.
- Internal identity key: immutable Firebase `uid`, not the phone number.
- Business source of truth: PostgreSQL.
- Connectivity model: online-first; cached reads may remain visible, but mutations require server confirmation.
- Deployment remains out of scope; this design defines deploy-safe configuration boundaries.
- The existing Python backend is a prototype that may be changed before any production data exists.
- Existing prototype password users and device sessions do not require a production data migration. Development databases may be recreated during this revision.

## Non-Goals

This revision does not include:

- custom OTP generation, SMS delivery, OTP storage, or OTP retry logic in FastAPI;
- passwords, password recovery, backend-issued access tokens, or backend refresh tokens;
- per-device remote logout;
- staff invitation and granular staff permissions;
- general offline mutation queues or conflict merging;
- UPI payment collection;
- WhatsApp ordering;
- AI image matching;
- third-party barcode catalog lookup;
- production infrastructure provisioning; or
- migration of real production users, because none exist yet.

## Architecture

### Responsibility split

Flutter and Firebase own authentication UX and credential lifecycle:

- Flutter invokes Firebase phone verification.
- Firebase sends and validates the OTP.
- Firebase persists the signed-in session on the device and refreshes short-lived ID tokens.
- Flutter retrieves an ID token before calling the API.
- Flutter signs out locally through the Firebase SDK.

FastAPI and PostgreSQL own application identity and business authorization:

- FastAPI verifies every bearer token with the Firebase Admin SDK.
- FastAPI uses the verified Firebase `uid` to load the internal user.
- FastAPI derives the verified phone number from token claims; it never trusts a phone number supplied in a normal request body.
- PostgreSQL owns users, stores, memberships, roles, tenant boundaries, and all retail data.
- `X-Store-ID` selects one of the authenticated user's memberships for a request.

Firebase's official Flutter SDK supports native phone-number verification. Its Admin SDK supports verifying client ID tokens in Python. Firebase ID tokens are short-lived, while the client SDK uses its Firebase refresh token to obtain replacements. See [Flutter phone authentication](https://firebase.google.com/docs/auth/flutter/phone-auth), [ID-token verification](https://firebase.google.com/docs/auth/admin/verify-id-tokens), and [session management](https://firebase.google.com/docs/auth/admin/manage-sessions).

### Request flow

```text
Shopkeeper
  -> Flutter: enter phone number and OTP
  -> Firebase Authentication: verify phone and establish Firebase session
  -> Flutter: retrieve Firebase ID token
  -> FastAPI: Authorization: Bearer <Firebase ID token>
  -> Firebase Admin SDK: verify signature, issuer, audience, expiry, revocation
  -> PostgreSQL: load internal user by firebase_uid
  -> PostgreSQL: authorize X-Store-ID membership
  -> Domain service: execute tenant-scoped business operation
```

The backend must use the Firebase Admin SDK rather than hand-written JWT verification.

## Authentication and Account Bootstrap

### Firebase project setup

The Firebase project must:

- enable Phone as a sign-in provider;
- register the Android application ID;
- contain the Android SHA-1 and SHA-256 certificate fingerprints for each supported build environment;
- use Firebase test phone numbers during automated/manual development testing to avoid real SMS delivery and throttling; and
- provide the Flutter Firebase configuration through the normal FlutterFire configuration files, never through values copied into business-domain source files.

Phone numbers submitted to Firebase are sent to and stored by Google for abuse prevention. The onboarding UI must disclose this and link to the application's privacy notice before requesting an OTP.

### First sign-in and store creation

Firebase authentication occurs before backend bootstrap.

`POST /api/v1/auth/bootstrap` requires:

- a valid Firebase bearer token;
- an `Idempotency-Key` UUID header; and
- body `{ "store_name": "Rahul General Store" }` for a new user.

The service extracts `uid` and `phone_number` from the verified token.

For an existing internal user, the endpoint returns the user and their store memberships. A supplied `store_name` is ignored only when its normalized value matches the original idempotent request; a different payload with the same key returns `409 idempotency_conflict`.

For a new internal user, one PostgreSQL transaction:

1. creates the user keyed by Firebase `uid`;
2. stores the current verified E.164 phone number as contact/display data;
3. creates the store;
4. creates the owner membership; and
5. stores the idempotent response.

Concurrent bootstrap requests for the same Firebase `uid` must produce one user, one initial store, and one owner membership.

### Normal authenticated requests

Every protected request uses `Authorization: Bearer <Firebase ID token>`.

The authentication dependency:

1. rejects a missing or malformed bearer header with `401 authentication_required`;
2. verifies the token with `firebase_admin.auth.verify_id_token(..., check_revoked=True)`;
3. rejects expired, revoked, malformed, wrong-project, or otherwise invalid tokens with `401 invalid_auth_token`;
4. requires a non-empty Firebase `uid` and verified `phone_number` claim;
5. loads the internal user by `firebase_uid`;
6. rejects a disabled internal user with `403 user_disabled`; and
7. returns an immutable `AuthenticatedUser` context.

Token verification failures must not expose Firebase exception details to clients.

### Phone-number changes

Firebase `uid` is the durable identity. A phone-number change must not create a second internal user.

When a valid token contains a phone number different from the internal user's stored number, the backend updates the stored number after confirming no other internal user already owns it. A uniqueness conflict returns `409 phone_number_conflict` and records a security event. The backend never changes the Firebase identity itself.

### Logout and lost-device behavior

Normal logout is local: Flutter calls Firebase `signOut()` and clears cached store-selection/authenticated state. No backend logout endpoint is required.

Firebase's Admin API revokes refresh tokens for a user, not one individual mobile installation. Per-device remote logout is therefore deferred. For a lost device, an authenticated recovery/admin operation may revoke all Firebase refresh tokens for that `uid`, forcing reauthentication on every device. This limitation must be visible in product documentation.

## Data Model Changes

### Users

`users` contains:

- `id UUID PRIMARY KEY`;
- `firebase_uid TEXT NOT NULL UNIQUE`;
- `phone_number TEXT NOT NULL UNIQUE` in E.164 form;
- `is_active BOOLEAN NOT NULL DEFAULT TRUE`;
- `created_at TIMESTAMPTZ NOT NULL`; and
- `updated_at TIMESTAMPTZ NOT NULL`.

Remove `password_hash`. The backend must never store OTP codes, Firebase ID tokens, or Firebase refresh tokens.

### Device sessions

Remove the prototype `device_sessions` table and the custom refresh-token model. Firebase owns mobile credential persistence and refresh.

### Stores and memberships

The existing store and membership model remains:

- `stores`: store identity, name, currency, timestamps;
- `store_memberships`: `store_id`, `user_id`, role, timestamps, unique per pair.

Only `owner` is accepted in this milestone, while the schema remains ready for later staff roles.

### Idempotency records

Replace store-only key uniqueness with an explicit non-null scope:

- `id UUID PRIMARY KEY`;
- `scope_type TEXT NOT NULL` with allowed values `firebase_user` or `store_user`;
- `scope_id TEXT NOT NULL`;
- `user_id UUID NULL`;
- `store_id UUID NULL`;
- `http_method TEXT NOT NULL`;
- `route_template TEXT NOT NULL`;
- `idempotency_key UUID NOT NULL`;
- `request_hash TEXT NOT NULL`;
- `response_code INTEGER NOT NULL`;
- `response_body JSONB NOT NULL`;
- `created_at TIMESTAMPTZ NOT NULL`; and
- unique constraint on `(scope_type, scope_id, http_method, route_template, idempotency_key)`.

Bootstrap uses `scope_type=firebase_user` and `scope_id=<firebase_uid>`. Store mutations use `scope_type=store_user` and `scope_id=<store_id>:<user_id>`.

## Tenant Authorization

Tenant-owned routes require `X-Store-ID` containing a UUID.

The tenant dependency uses only the authenticated internal user plus `X-Store-ID`; it never trusts user/store identifiers in request bodies. Missing or malformed store headers return `400 invalid_store_context`. A store without an active membership behaves as `404 store_not_found` so callers cannot probe another store's existence.

Every tenant-owned repository query includes `store_id`. Cross-store product, ledger, bill, and line identifiers behave as not found.

## Mutation Safety Contract

### Mandatory idempotency

Every HTTP mutation requires `Idempotency-Key: <UUID>` except operations whose only effect is local Firebase logout. There are no backend login or refresh mutations in this design.

A shared FastAPI dependency parses the header before the route handler. Missing headers return `400 idempotency_key_required`; invalid UUIDs return `400 invalid_idempotency_key`.

Each idempotent service operation:

1. canonicalizes the request payload;
2. hashes method, route template, and canonical payload;
3. locks or creates the scoped idempotency record inside the business transaction;
4. returns the stored response when key and request hash match;
5. returns `409 idempotency_conflict` when the key exists with another request hash; and
6. commits the business mutation and replayable response atomically.

Product creation, store bootstrap, stock adjustment, draft creation, draft-line changes, bill cancellation/completion, and snapshot import all use this contract.

### Mandatory optimistic concurrency

Product edits and every draft-bill mutation require `If-Match: "<integer-version>"`.

A shared dependency rejects a missing header with `428 precondition_required` and a malformed value with `400 invalid_if_match`. A stale version returns `409 version_conflict` with the latest server representation. Successful mutable-resource responses include the new `ETag`.

Row locking still protects database writes; `If-Match` protects users from silently applying changes based on stale mobile state.

### Inventory and checkout

The existing inventory-ledger and atomic-checkout invariants remain normative:

- all money values are integer paise;
- stock is integer base units;
- every stock change has an immutable ledger entry;
- product balance and ledger entry update in one transaction;
- draft bills do not reserve stock;
- bill lines snapshot product and selling-option data;
- checkout locks the bill, then product rows in ascending UUID order;
- all stock is validated before any deduction;
- completion is all-or-nothing and idempotent; and
- completed and cancelled bills are immutable.

## API Changes

Remove these prototype endpoints:

- `POST /api/v1/auth/register`
- `POST /api/v1/auth/login`
- `POST /api/v1/auth/refresh`
- `POST /api/v1/auth/logout`
- `GET /api/v1/sessions`
- `DELETE /api/v1/sessions/{session_id}`

Add:

- `POST /api/v1/auth/bootstrap`
- `GET /api/v1/auth/me`
- `POST /api/v1/auth/revoke-all-sessions` only if the recovery UI is included in the same milestone; otherwise defer both endpoint and UI.

All store, catalog, inventory, billing, and import endpoints remain versioned under `/api/v1`, but must use the Firebase authentication dependency and the mandatory mutation-safety dependencies.

## Error Contract

Errors retain the stable JSON envelope:

```json
{
  "error": {
    "code": "invalid_auth_token",
    "message": "Authentication is invalid or expired",
    "details": {}
  }
}
```

Required authentication and concurrency codes:

| HTTP | Code | Meaning |
|---:|---|---|
| 400 | `invalid_store_context` | Missing or malformed `X-Store-ID` |
| 400 | `idempotency_key_required` | Mutation lacks `Idempotency-Key` |
| 400 | `invalid_idempotency_key` | Header is not a UUID |
| 400 | `invalid_if_match` | Header cannot be parsed as an integer version |
| 401 | `authentication_required` | Bearer token missing |
| 401 | `invalid_auth_token` | Firebase token invalid, expired, or revoked |
| 403 | `user_disabled` | Internal user disabled |
| 404 | `store_not_found` | No accessible membership or cross-store resource |
| 409 | `phone_number_conflict` | Verified number already belongs to another internal user |
| 409 | `idempotency_conflict` | Key reused with different request |
| 409 | `version_conflict` | `If-Match` is stale |
| 428 | `precondition_required` | Required `If-Match` missing |
| 503 | `identity_provider_unavailable` | Firebase verification temporarily unavailable |

Unexpected errors return a generic `500` with `X-Request-ID`; no token, credential, phone number, or stack trace appears in client responses or normal logs.

## Configuration and Secrets

Required backend configuration:

- `ENVIRONMENT` with explicit `development`, `test`, or `production` value;
- `DATABASE_URL`;
- `FIREBASE_PROJECT_ID`;
- Google application credentials supplied through the deployment secret mechanism or workload identity;
- explicit `CORS_ORIGINS`; and
- bounded database connection timeouts.

Production startup fails when database credentials, Firebase project identity, or allowed origins are missing. Production must not accept wildcard CORS. Service-account JSON, private keys, `.env`, Firebase ID tokens, and refresh tokens must never be committed or logged.

## Verification Strategy

### Unit tests

Unit tests mock the Firebase gateway interface rather than the global Admin SDK. They cover:

- valid decoded claims;
- missing `uid` or `phone_number`;
- expired, revoked, malformed, and wrong-project tokens;
- Firebase unavailability mapped to `503`;
- bootstrap request hashing and scope construction;
- missing/invalid idempotency keys;
- missing/malformed/stale `If-Match`; and
- integer pricing and other pure domain behavior without PostgreSQL.

### PostgreSQL integration tests

Integration tests use PostgreSQL 17 and cover:

- atomic first bootstrap;
- concurrent bootstrap for one Firebase `uid`;
- existing-user bootstrap replay;
- phone-number synchronization and uniqueness conflict;
- tenant isolation and cross-store not-found behavior;
- idempotency replay and conflict for every mutation family;
- mandatory `If-Match` for products and draft bills;
- ledger/balance consistency;
- concurrent checkout without overselling or deadlock;
- import atomicity; and
- forward migration from the prototype schema or a documented pre-production database reset.

### Reproducible command

The repository must provide one documented command that:

1. starts PostgreSQL 17 and waits for readiness;
2. runs migrations from an empty database;
3. disables unrelated globally installed Pytest plugins;
4. explicitly loads the project's async plugin;
5. runs unit and integration tests with a bounded connection timeout; and
6. exits non-zero on any failure.

The progress record may claim passing tests only by recording this exact command, date, commit, and result.

### Firebase testing boundary

Backend automated tests use a fake `FirebaseTokenVerifier` at the application boundary. A separate smoke test uses the Firebase Authentication Emulator or configured Firebase test phone numbers. Automated tests must not send real SMS messages.

## Rollout and Compatibility

This is a pre-production revision. The default rollout is:

1. preserve the prototype Git commits for reference;
2. update dependencies and schema through a new migration or recreate the development database;
3. replace the password/session API with Firebase bootstrap and bearer-token verification;
4. enforce idempotency and optimistic-concurrency contracts;
5. make the test environment reproducible;
6. integrate Flutter authentication and API token attachment in a later mobile-specific plan; and
7. update the progress record only after verification succeeds.

The old phone/password endpoints must not coexist as an undocumented fallback.

## Delivery Decomposition

After this specification is approved, implementation should be divided into separate plans:

1. **Backend Firebase identity migration:** configuration, Firebase gateway, schema migration/reset, bearer authentication, bootstrap, `/auth/me`, tenant context, and identity tests.
2. **Backend mutation-safety remediation:** general idempotency scope, mandatory headers, optimistic concurrency, contract tests, and production-safe configuration.
3. **Backend verification remediation:** isolated test runner, PostgreSQL readiness, unit/integration separation, migration/concurrency suite, and truthful progress reporting.
4. **Flutter Firebase integration:** Firebase setup, phone/OTP screens, auth state, bearer-token API client, bootstrap/store selection, logout, and device smoke tests.

Each plan must be independently reviewable and must stop for execution approval.

## Acceptance Criteria

This design is satisfied when:

- a new shopkeeper authenticates through Firebase phone OTP and creates exactly one internal user, store, and owner membership;
- an existing Firebase user can sign in on another phone without creating duplicate business identity;
- FastAPI accepts only valid Firebase ID tokens for protected routes;
- no backend password, OTP, ID-token, Firebase refresh-token, or custom refresh-session data is stored;
- every mutation rejects a missing or invalid idempotency key and replays an identical request safely;
- product and draft-bill mutations reject missing and stale `If-Match` values;
- cross-store identifiers do not reveal another store's resources;
- concurrent checkout cannot oversell stock;
- production configuration cannot start with known secrets or wildcard CORS; and
- one documented command reproduces all static and automated checks against PostgreSQL 17.

## Decisions Deferred Deliberately

- Per-device remote revocation; Firebase's supported administrative revocation applies to all refresh tokens for a user.
- Staff accounts and role-specific permissions.
- App Check enforcement.
- Linking additional identity providers.
- Production hosting and secret-management provider.
- Flutter implementation details, which belong in the mobile integration specification and plan.

## Review Questions

Before approval, confirm:

1. normal logout being local to one phone is acceptable;
2. “revoke all sessions” is sufficient for lost-device recovery in the MVP;
3. existing prototype users/data may be reset rather than migrated; and
4. Flutter Firebase integration should be planned separately after the three backend remediation plans.
