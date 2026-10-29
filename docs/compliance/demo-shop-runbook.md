# Demo Shop operator runbook

> Companion to [TODO-COMPLIANCE.md](TODO-COMPLIANCE.md) §2.3. The Demo Shop is
> **not protected** against deletion: it is recreated on demand with the seed
> API. This is the procedure.

## What the endpoint does

`POST /api/v1/demo-store/seed`

- Authenticates the caller with a Firebase ID token; the shop is keyed to that
  user's Firebase UID, so seeding is only meaningful for the reviewer's account.
- Requires an `Idempotency-Key` header (any UUID).
- Refuses with `403 demo_store_unavailable` unless seeding is enabled **and** the
  caller's UID is allowlisted.
- `201` on first seed, `200 action: "existing"` when the shop is already intact.
- Creates `Maneeo Demo Shop` with 32 products, 27 product images, stock states and
  4 bills, and returns exact counts.

## Why deletion is not a problem

Deleting the account deletes the Firebase user. Signing in again with the same
phone number mints a **new Firebase UID**, which maps to a **new deterministic
store id** — so the reviewer lands in an empty shop and a normal seed produces a
populated one. No protection or cleanup is needed; only the allowlist has to be
updated to the new UID.

## Before the review

1. **Sign in once** with the reviewer's test number (operator or reviewer,
   internal-testing build), then read the UID from Firebase Console →
   Authentication → Users → the `+91…` entry. This works because the test number
   bypasses SMS with the fixed code.
2. **Enable and allowlist** on the API deployment:
   ```env
   DEMO_STORE_SEEDING_ENABLED=true
   DEMO_STORE_ALLOWED_FIREBASE_UIDS=["<uid>"]
   ```
   Restart the API. The config refuses to boot if seeding is enabled with an
   empty list.
3. **Mint an ID token for that UID.** The endpoint authorizes the *caller*, so the
   request has to be made as the reviewer's user. From `backend/`, with the
   service-account JSON and the project's Web API key:
   ```python
   import firebase_admin
   from firebase_admin import auth, credentials
   import httpx

   firebase_admin.initialize_app(
       credentials.Certificate("service-account.json"),
       {"projectId": "maneeo-848b2"},
   )
   custom = auth.create_custom_token("<uid>").decode()
   token = httpx.post(
       "https://identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken",
       params={"key": "<web-api-key>"},
       json={"token": custom, "returnSecureToken": True},
   ).json()["idToken"]
   ```
4. **Seed:**
   ```bash
   curl -sS -X POST "$API_BASE_URL/api/v1/demo-store/seed" \
     -H "Authorization: Bearer $token" \
     -H "Idempotency-Key: $(uuidgen)" \
     -H "Content-Type: application/json"
   ```
5. **Verify the counts** in the response — `products_count: 32`, `images_count: 27`,
   `bills_count: 4` — then open the app as the reviewer and confirm the shop is
   populated and a bill can be rung up.
6. **Disable seeding again** (`DEMO_STORE_SEEDING_ENABLED=false`, restart). Leave
   the allowlist in place so the next reseed is one env change away.

## Responses and what to do

| Response | Meaning | Action |
|---|---|---|
| `201 created` | Shop created | Proceed to verify counts |
| `200 existing` | Shop intact, nothing changed | Nothing; it is already reviewer-ready |
| `403 demo_store_unavailable` | Seeding disabled, or the caller's UID is not allowlisted | Fix the env values and restart |
| `409 demo_store_identity_conflict` | The deterministic store id exists but the caller is not its owner | Use the UID that originally seeded it |
| `409 demo_store_not_empty` | The store exists with a different catalogue (reviewer added or removed products) | Either accept it — still populated — or reset it (below) |
| `422` | Missing `Idempotency-Key` | Re-send with a UUID header |

## Resetting a modified shop

Only needed when a pristine catalogue matters, which first submission does not
require. The store id is `uuid5` of the Firebase UID, so the options are:

- Change the reviewer's test number (new UID → new store → clean seed), or
- Delete the shop's rows in production and re-seed as the same user.

Deleting rows is a manual production operation with no endpoint; treat it as a
last resort and take a database backup first.

## Cost note

The fixture includes 27 product images, so a reseed re-uploads image bytes. That
is acceptable at review scale, but do not loop it.
