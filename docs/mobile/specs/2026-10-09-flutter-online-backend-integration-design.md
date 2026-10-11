# Flutter Online Backend Integration Design

**Date:** 2026-10-09  
**Status:** Awaiting written-spec approval  
**Repositories:** `unknown` (Flutter client), `backend` (FastAPI service)  
**Firebase project:** `some-shit-69380`

## 1. Purpose

Connect the existing Flutter inventory and billing application to the existing FastAPI/PostgreSQL backend. The resulting mobile application must support Firebase phone-number sign-in, backend account bootstrap, store selection, and online inventory and billing operations against the backend as the sole source of operational truth.

This phase deliberately favors a small, reliable online MVP over premature synchronization. It does not preserve or upload data from the current Drift database. The current local records are disposable development data.

## 2. Success Criteria

This phase succeeds when a shopkeeper can, on a physical Android device:

1. Sign in with a mobile number and Firebase SMS OTP.
2. Bootstrap a backend account and create an initial store when required.
3. Select a store when the account has access to more than one store.
4. Browse, search, create, edit, and barcode-lookup products from PostgreSQL-backed APIs.
5. Add or correct stock and inspect the inventory ledger.
6. Create and switch between backend draft bills.
7. Add, change, and remove bill lines, then cancel or complete a bill.
8. See understandable authentication, network, validation, stock, and concurrency errors.
9. Retry an interrupted mutation without accidentally applying it twice.

Automated tests must cover the client-side mapping, authentication/session behavior, request headers, repository behavior, and critical UI state transitions. A real-device smoke test must exercise the happy path against a locally reachable backend.

## 3. Decisions and Scope Boundaries

### 3.1 Authoritative data

PostgreSQL, accessed through the FastAPI service, is the only authority for users, stores, products, stock, bills, and bill lines. The Flutter application must not make business decisions from a local operational database.

The active Drift providers and repositories will be replaced by remote implementations. The old local inventory and bill records will not be migrated. Drift-based operational code may be removed after the remote cutover is verified; it must not remain wired into runtime providers as a fallback.

### 3.2 Online-only behavior

The MVP does not provide offline business operations. When the backend is unavailable:

- reads display an offline/error state with an explicit retry action;
- writes fail visibly and remain retryable by the user;
- mutations are not silently queued;
- the UI must never imply that a server write succeeded before the server confirms it.

Firebase may retain its own authentication session. A small preferences store may retain non-authoritative UI choices such as the last selected store ID.

### 3.3 Deferred local intelligence

A later phase may add purpose-built local storage for high-value caches such as barcode lookup data, vector embeddings, or lightweight computer-vision assets. That cache will have explicit freshness, size, eviction, and device-capability policies. It will not reuse the present Drift operational schema or become the inventory authority.

### 3.4 Deferred features

This phase excludes:

- migration/import of existing Drift data;
- offline write queues and bidirectional synchronization;
- product photo upload and object storage;
- vector search, embeddings, and on-device CV;
- UPI payment requests;
- WhatsApp ordering or messaging agents;
- staff invitation and role-management screens;
- production deployment, monitoring, and release-store distribution.

The backend currently exposes `image_key` but no upload contract. Product photography must therefore be hidden or clearly unavailable in the remote create/edit flow rather than stored only on one device.

## 4. Selected Architecture

### 4.1 Chosen approach

Use HTTP repositories behind domain-oriented interfaces and convert Riverpod presentation state to request-oriented asynchronous state. This is preferred over making HTTP calls imitate Drift streams: network data changes after requests and explicit refreshes, not through a reliable local database watcher.

The major dependency direction is:

```text
Flutter screens
    -> Riverpod feature controllers/providers
        -> domain repository interfaces
            -> HTTP repository implementations
                -> authenticated API client
                    -> FastAPI
                        -> PostgreSQL

Firebase Auth -> token provider -> authenticated API client
Store session ------------------> X-Store-ID header
```

Screens remain unaware of HTTP, Firebase tokens, headers, JSON, and transport errors. Repositories remain unaware of widgets. The API client remains unaware of inventory and billing business workflows.

### 4.2 Rejected alternatives

**HTTP disguised as local streams:** This would minimize immediate UI changes but introduces unclear refresh semantics, stale stream values, and awkward error handling. It is rejected.

**Drift/PostgreSQL synchronization:** This would require queueing, conflict resolution, retry persistence, deletion semantics, and cross-device consistency before the MVP needs them. It is explicitly deferred.

## 5. Mobile Components

### 5.1 Runtime configuration

The client obtains its backend origin from a compile-time configuration value such as `API_BASE_URL`. Debug builds used on a physical phone point to the development computer's LAN address; they never assume that `localhost` refers to the development machine. Missing or malformed configuration must fail early with a clear development error.

Production configuration must use HTTPS. Cleartext HTTP, if required for LAN development, must be restricted to debug Android configuration.

### 5.2 Authentication gateway

An authentication gateway wraps Firebase Auth and exposes:

- current authentication state;
- phone-number verification initiation;
- OTP confirmation;
- Firebase ID-token retrieval;
- one forced token refresh;
- sign-out.

Firebase-specific exceptions are mapped into app-level failures such as invalid phone number, invalid OTP, expired OTP, SMS quota/rate limiting, network failure, and unknown authentication failure.

### 5.3 API client

A single API client owns transport-level behavior:

- JSON encoding and decoding;
- request timeouts;
- `Authorization: Bearer <Firebase ID token>`;
- `X-Store-ID` for store-scoped endpoints;
- `Idempotency-Key` for mutations that require it;
- `If-Match` for versioned mutations;
- parsing the backend's structured error envelope;
- mapping HTTP/transport failures into typed app failures.

On a 401 response, the client may force-refresh the Firebase token and replay the request once. A second 401 ends the authenticated application session and returns the user to sign-in. Other requests must not be retried automatically unless they are safe reads or the same logical mutation retains the same idempotency key.

### 5.4 Session and store selection

The application session combines the Firebase user, backend user profile, available store memberships, and selected store.

The app shell has explicit states:

```text
initializing
  -> signed out
  -> authenticated but not bootstrapped
  -> new user needs store name
  -> existing user needs store selection
  -> ready
  -> recoverable error
```

After OTP confirmation, the client calls `POST /api/v1/auth/bootstrap` without a store name and with a new idempotency key. For an existing user, bootstrap returns the profile and memberships without creating another store. For a new user, the backend returns the dedicated error code `initial_store_required`. The app then collects a store name and repeats bootstrap as a new logical request with a new idempotency key and the supplied name. This requires the backend to replace its current generic validation error for this condition with the dedicated code; no new endpoint is needed.

If exactly one store exists after bootstrap, it is selected automatically. With multiple stores, the user selects one. A previously selected store may be restored only if it is still present in the authenticated memberships.

All feature providers that depend on store data are invalidated when the selected store changes or the user signs out.

## 6. Inventory Design

### 6.1 Product reads

Inventory list/search uses `GET /api/v1/products`, with explicit loading, data, empty, and error states. Search requests should be debounced to avoid sending one request per keystroke. Pull-to-refresh or an equivalent visible refresh action invalidates the product query.

A scan uses `GET /api/v1/products/by-barcode/{barcode}`:

- a match opens or returns the remote product;
- a product-not-found response opens the product form with the scanned barcode prefilled;
- a network/server error does not masquerade as a missing product.

### 6.2 Product writes

Product creation uses `POST /api/v1/products`. Product updates use `PATCH /api/v1/products/{product_id}` with the model's `version` in `If-Match`. Domain models must therefore retain backend IDs and versions, including selling-option IDs and versions where supplied.

Each logical create/update action gets one UUID idempotency key. If the user explicitly retries the same uncertain request, the same key and same payload are reused. A new edit or changed payload receives a new key.

After a successful mutation, affected product-list and product-detail providers are refreshed from the server. A `version_conflict` response informs the user that the record changed elsewhere and reloads the current server record instead of overwriting it.

### 6.3 Stock

Manual stock changes use `POST /api/v1/products/{product_id}/stock-adjustments`. Negative corrections require a reason. The repository maps the returned previous/new quantities and ledger entry, then refreshes the product because the endpoint does not return a complete product representation.

Ledger history uses `GET /api/v1/products/{product_id}/ledger`. The app must display server ordering and values without reconstructing an authoritative ledger locally.

## 7. Billing Design

Draft bills are loaded with `GET /api/v1/bills?status=draft`. The existing multiple-draft switcher remains, but its data comes from the server and refreshes after every successful bill mutation.

The remote billing repository maps the existing interactions to these routes:

- create draft: `POST /api/v1/bills`;
- load bill: `GET /api/v1/bills/{bill_id}`;
- add line: `POST /api/v1/bills/{bill_id}/lines`;
- update line: `PATCH /api/v1/bills/{bill_id}/lines/{line_id}`;
- remove line: `DELETE /api/v1/bills/{bill_id}/lines/{line_id}`;
- cancel: `POST /api/v1/bills/{bill_id}/cancel`;
- complete: `POST /api/v1/bills/{bill_id}/complete`.

Every bill mutation uses a fresh idempotency key for the logical action and sends the current bill `version` through `If-Match` where required. The returned complete bill replaces the current UI state. The client never calculates a new authoritative bill version or stock balance.

If another device changes the same draft, the backend returns `version_conflict`. The app reloads the bill, explains that it changed elsewhere, and lets the cashier repeat the intended action against the latest state. An `insufficient_stock` failure keeps the draft intact, displays the affected failure, and refreshes relevant product/bill data.

Successful completion keeps the completed bill result available long enough to confirm success, then refreshes drafts. If the current experience requires a fresh draft, the client creates it as a separate server mutation rather than assuming one exists locally.

## 8. Error and Retry Semantics

The client uses typed failures rather than showing raw provider or HTTP exceptions. At minimum it distinguishes:

- authentication required or invalid token;
- identity provider unavailable;
- offline, timeout, or backend unavailable;
- validation failure;
- resource not found;
- store access failure;
- phone-number conflict;
- idempotency conflict/incomplete request;
- version conflict;
- insufficient stock;
- unexpected server response.

Validation errors are shown near the relevant form where possible. Recoverable page-load errors retain a retry action. Mutation errors retain user-entered form state. No error message exposes Firebase internals, stack traces, response bodies, or credentials.

Idempotency-key retention is scoped to an in-flight logical action. The repository/controller retains the key while the result is uncertain and discards it after a confirmed success, a definitive rejection, cancellation, or payload change.

## 9. Security and Tenant Isolation

- Firebase ID tokens are obtained at request time and are not written to the app database or logs.
- Service-account credentials never ship in the Flutter application.
- Store IDs are selected only from memberships returned for the authenticated backend user.
- The backend remains responsible for authorization and tenant isolation; hiding a UI control is not authorization.
- Logs and user-facing errors must redact bearer tokens, OTP values, phone verification IDs, and sensitive response data.
- Sign-out clears the selected store and invalidates all store-scoped state.

## 10. Testing Strategy

### 10.1 Unit tests

- JSON/domain mapping for identity, stores, products, selling options, ledgers, bills, and bill lines.
- Structured backend-error mapping.
- Header construction for bearer token, store context, idempotency, and `If-Match`.
- One-time 401 token refresh behavior.
- Idempotency-key reuse for uncertain retries and regeneration for changed actions.
- Repository route, method, payload, and response behavior using a fake transport.

### 10.2 Provider and widget tests

- app-shell transitions for signed out, OTP, new-store onboarding, store selection, ready, and failure states;
- provider invalidation on store switch and sign-out;
- inventory loading/search/empty/error/refresh behavior;
- barcode match versus genuine not-found versus network failure;
- mutation progress that prevents accidental duplicate taps;
- version-conflict reload behavior;
- draft switching and bill mutation refreshes;
- insufficient-stock handling without loss of draft UI state.

Existing scanner and money/quantity tests remain applicable. Drift repository tests cease to define production behavior once the remote cutover is complete.

### 10.3 Integration and device verification

A development backend runs on the LAN and binds to an address reachable from the Android phone. Verification covers:

1. real Firebase phone authentication with an approved test number or controlled SMS flow;
2. account bootstrap and store creation/selection;
3. product creation and lookup by scanning its barcode;
4. stock adjustment and ledger visibility;
5. draft creation, line mutation, bill switching, and completion;
6. confirmation in PostgreSQL that the expected records and stock changes occurred;
7. an offline/reconnect error and retry;
8. sign-out and sign-in session restoration.

The normal verification gate includes formatting, static analysis, and the full Flutter test suite.

## 11. Migration and Rollout

The cutover is intentionally one-way for development data:

1. Preserve the domain models and working UI behavior where they match backend semantics.
2. Introduce authentication, session, transport, DTO mapping, and remote repositories behind clear interfaces.
3. Adapt providers/controllers from database-watch semantics to explicit asynchronous fetch/invalidate semantics.
4. Switch runtime providers to the remote repositories.
5. Verify the complete remote flow in automated tests and on a physical device.
6. Remove dormant Drift operational wiring and product-photo local persistence after the remote path passes verification.

No production user data currently depends on Drift. There is therefore no import, dual-write, rollback synchronization, or merge requirement. Source control remains the rollback mechanism for code while PostgreSQL test data may be recreated during development.

## 12. Known Backend Contract Constraints

The implementation plan must respect these current contracts rather than assume missing behavior:

- list endpoints default to bounded result sets; product pagination currently exposes `next_cursor` but the catalog route does not yet accept a cursor;
- stock adjustment returns a stock delta result rather than a complete product;
- product photo upload is absent;
- initial bootstrap without a store name currently returns generic `validation_error`; this phase must add the stable `initial_store_required` error code used by the onboarding flow;
- mutations require UUID-formatted idempotency keys;
- bill line mutations, cancel, complete, and product update require integer-version `If-Match` values;
- all store-scoped calls require `X-Store-ID`.

Any backend contract gap discovered during implementation must be handled as a separately documented backend change, not silently worked around with local authoritative state.
