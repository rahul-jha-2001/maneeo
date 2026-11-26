# Demo Shop operator runbook

> Companion to [TODO-COMPLIANCE.md](TODO-COMPLIANCE.md) §2.3. The Demo Shop is
> **not protected** against deletion; it can be recreated whenever needed. This
> page describes how.

There are two ways to seed. Both run the same code (`DemoStoreService.seed`) and
create the same shop:

- **Admin command (use this one).** Run it on the API server:
  `python -m src.admin seed-demo <uid>`. It needs no token and no allow-list,
  because shell access to the server is the authorization.
- **HTTP endpoint.** `POST /api/v1/demo-store/seed`, called with the user's own
  Firebase ID token. See [the HTTP endpoint](#http-endpoint) below.

What gets created: `Maneeo Demo Shop` with 38 products, 27 product images, 54
stock entries and 5 bills (16 bill lines). The store id is `uuid5` of the
Firebase UID, so seeding the same user again reports `existing` and changes
nothing.

## Why deletion is not a problem

Deleting the account deletes the Firebase user. Signing in again with the same
phone number creates a **new Firebase UID**, which maps to a **new store id**.
The reviewer then lands in an empty shop, and seeding the new UID gives a
populated one. No protection or cleanup is needed.

## Before the review

1. **Add the reviewer's test number** in Firebase Console → Authentication →
   Sign-in method → Phone numbers for testing. Use a fictional `+91` number with
   a 6-digit code; no SMS is sent.
2. **Sign in once** with that number on a build that points at the production
   API. This creates the Firebase user, and the app's bootstrap call creates the
   matching user in the database.
3. **Read the UID** in Firebase Console → Authentication → Users → the `+91…`
   entry.
4. **Seed it on the server:**
   ```bash
   cd /opt/maneeo/backend/deploy/vm
   docker compose exec api python -m src.admin seed-demo <uid>
   ```
   Locally, from `backend/` with `DATABASE_URL` set, run
   `python -m src.admin seed-demo <uid>`.
5. **Check the counts** the command prints: `products_count: 38`,
   `images_count: 27`, `bills_count: 5`. Then open the app as the reviewer, and
   check that the shop is populated and that a bill can be rung up.
6. **Enter the number and code in Play Console** → App content → Sign-in
   details. Note the one-time-password login in "Any other instructions".

If the command prints `error: No user with Firebase UID …`, step 2 hasn't
happened against this database.

## HTTP endpoint

`POST /api/v1/demo-store/seed`:
- needs an `Authorization: Bearer <Firebase ID token>` header for the user
  being seeded. The shop belongs to the caller;
- needs an `Idempotency-Key` header (any UUID);
- refuses with `403 demo_store_unavailable` unless both
  `DEMO_STORE_SEEDING_ENABLED=true` and the caller's UID is in
  `DEMO_STORE_ALLOWED_FIREBASE_UIDS` (restart after changing them);
- returns `201` on the first seed, and `200` with `action: "existing"` when the
  shop is already intact.

**Getting the token is the hard part.** The app doesn't call this endpoint and
doesn't show the user's token. Creating a token from outside means signing a
Firebase custom token for that UID with the admin service account, then
exchanging it with `accounts:signInWithCustomToken`. That acts as the user, so
prefer the admin command.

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
