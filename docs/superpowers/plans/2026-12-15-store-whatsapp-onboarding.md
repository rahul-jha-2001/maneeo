# Store-owned WhatsApp connections implementation plan

> For agentic workers: use superpowers:executing-plans or superpowers:subagent-driven-development to implement the tasks in order.

**Goal:** Let a Maneeo store owner connect their existing WhatsApp Business app number through Meta Embedded Signup v4 Coexistence, and have the bot use it immediately. The bot pauses whenever the owner replies from the app.

**Architecture:** PostgreSQL owns store-to-number routing. A first-party browser session handles Meta authorization. The shared bot resolves the store and credential for each connection. Queued work keeps its original sender, and work for a lost connection fails instead of waiting.

**Tech stack:** Flutter, FastAPI, SQLAlchemy, Alembic, PostgreSQL, JavaScript SDK for Facebook Login for Business, WhatsApp Cloud API.

**Spec:** [Store-owned WhatsApp connections](../specs/2026-12-15-store-whatsapp-onboarding-design.md). Read its Decisions table first.

## Constraints

- **Invariants:** one current number per store, one store per current number. Customer phone, display number and Meta IDs stay separate.
- **Base branch:** work on `store-whatsapp-coexistence`, cut from `main`. The Alembic parent is `a4b5c6d7e8f9`. If `negative-stock` merges first, re-point this feature's revision to `9c4f1d2e8a3b` before merging, so Alembic keeps a single head.
- **Each code task:**
  1. Write its regression test and see it fail.
  2. Implement.
  3. See the test pass.
  4. Commit that slice.
- **Tests:** use the dedicated test database. Check memory and disk before running full suites, and run suites one at a time.
- **Out of scope:** Meta app readiness, monitoring, Hindi/Odia translations, dedicated numbers, chat-history storage, data migration from `WHATSAPP_NUMBERS`.

**Review focus:**
- Simultaneous number claims (task 1).
- A store change during signup, and the code arriving before or after the WABA ID (task 2).
- A restart between Meta steps, and the 24-hour sync deadline (task 3).
- Held-free failing, so lost-connection rows never block the sender (task 6).
- Owner echo pausing the bot (task 7).

### 1. Schema and models

- [ ] Add `store/backend/src/bot/onboarding/models.py` with the three tables from the spec, and register them in `alembic/env.py`.
- [ ] Write one additive revision on `a4b5c6d7e8f9`:
  - the new tables and their partial unique indexes;
  - nullable `whatsapp_connection_id` on `bot_conversations`, `bot_chat_messages`, `orders` and `bot_outbox`, with composite FKs added `NOT VALID` and then validated;
  - `bot_paused_until` on conversations;
  - `failure_reason` and `author` on chat messages, with inbound rows backfilled to `customer`;
  - every existing `pending` outbound row marked `failed` with reason `legacy_route_removed`.
- [ ] Add `whatsapp_credentials` to the truncate list in `store/backend/tests/conftest.py`.
- [ ] Tests in `store/backend/tests/bot/test_connection_schema.py`:
  - two stores claiming one number concurrently produce one winner;
  - a retired number can be claimed again;
  - a cross-store FK reference fails;
  - the `active` CHECK holds;
  - migrating a populated pre-feature database works, and a fresh database migrates to head.

### 2. Signup sessions and the browser handoff

- [ ] Add `onboarding/{router,sessions,schemas}.py`. The mobile start and status endpoints use `require_store_owner`, and start also requires an `Idempotency-Key`. Owners and staff may read status. Mount the routes in `store/backend/src/main.py`.
- [ ] Handoff:
  - the one-use secret goes in the URL fragment and only its digest is stored;
  - the session columns `credential_id`, `meta_waba_id` and `candidate_phone_number_ids`, and the `choosing_number` status, are as in the spec;
  - redemption by POST sets the cookie (`Secure; HttpOnly; SameSite=Strict; Path=/whatsapp/onboarding`, host-only) and returns a CSRF token;
  - the `Origin` header is checked against `PUBLIC_BASE_URL`;
  - sessions expire 45 minutes after creation.
- [ ] Add `/whatsapp/onboarding/{code,complete,select,cancel,error}`. These record their inputs and join them on the browser session. The actual code exchange is wired in task 3.
- [ ] Tests in `store/backend/tests/bot/test_signup_sessions.py`:
  - staff cannot start a signup;
  - the owner switching their selected store in Flutter does not change the session's store;
  - an expired or reused handoff is rejected;
  - a wrong origin or a missing CSRF token is rejected;
  - code-first and assets-first orders both work;
  - concurrent completion lets only one request claim `processing`.

### 3. Meta client, token vault and provisioning

- [ ] Add `onboarding/credentials.py`: authenticated envelope encryption with `WHATSAPP_KEK_KEYS` and `WHATSAPP_KEK_CURRENT`. Test encrypting and decrypting, reading a credential under an old key version, re-wrapping it under the new one, and that no failure path prints a secret.
- [ ] Add `onboarding/meta_client.py`, a thin layer over an injectable HTTP transport:
  - exchange the code with `GET /oauth/access_token`;
  - list `GET /{waba_id}/phone_numbers` with `display_phone_number`, `verified_name`, `is_on_biz_app` and `platform_type` (a successful call also proves the token can reach the WABA);
  - subscribe, check and unsubscribe with `POST`/`GET`/`DELETE /{waba_id}/subscribed_apps`;
  - make the two `smb_app_data` sync calls;
  - keep the spec's Meta error-code table as the single mapping.
- [ ] Add `onboarding/provisioning.py`:
  - exchange the code synchronously in the `/code` request;
  - when the WABA ID arrives, pick the candidate Business app number, or return `choose_number` and accept `/select`;
  - encrypt the token into `whatsapp_credentials` at `/code` and link it to the session; at reservation, move it onto the connection in one transaction;
  - reject a different number while the store has a non-retired connection; for a reauthorization of the same number, swap the credential and keep the provisioning step;
  - run `subscribed` (under an advisory lock on the WABA), then `synced`, then `ready`, checking Meta's state before repeating any call;
  - add the retry endpoint;
  - add a one-minute sweep loop, started and stopped in `bot/lifespan.py`:
    - no progress for 15 minutes moves the connection to `needs_attention`;
    - a missed 24-hour deadline before `synced` retires it with reason `sync_deadline_missed`;
    - expired open sessions become `expired` and their unlinked credentials are deleted.
- [ ] Tests in `store/backend/tests/bot/test_signup_provisioning.py`, using a fake Meta transport:
  - interrupt the flow after each step and resume via retry;
  - a replayed completion returns the recorded result;
  - a WABA the token can't reach, or a number outside the WABA, is rejected;
  - `is_on_biz_app = false` is rejected;
  - zero, one and several candidate numbers are each handled, and a `/select` outside the list is refused;
  - a sync error 2593107 on retry counts as success, and 2593108 retires the connection;
  - a revoked grant is handled;
  - a missed deadline retires the connection;
  - when reservation fails, or a session is cancelled or expires, no credential row is left behind;
  - a reauthorization of the same number becomes `active` without new sync calls;
  - a different number while one is connected returns 409;
  - the result is exactly one active connection.

### 4. Webhook intake and DB routing

- [ ] Change `whatsapp/gateway.py` to:
  - route `messages` by `metadata.phone_number_id` against active connections in the DB;
  - parse `smb_message_echoes`, `statuses` (only `delivered`) and `account_update` (keyed by `entry.id`);
  - acknowledge and discard `history` and `smb_app_state_sync`;
  - keep signature checking and redelivery dedup;
  - remove the 503 that is returned when the env mapping is missing.

  Use the new `store_display_phone` field from the working-tree diff, or drop it.
- [ ] Replace the startup registry in `bot/{lifespan,routes,service}.py` with a lazy per-store adapter map, drained on shutdown. Remove `WHATSAPP_NUMBERS` and `WHATSAPP_ACCESS_TOKEN` from `shared/config.py`, and add the new settings.
- [ ] Add `bind_thread()` in `conversations.py` and call it only from the inbound WhatsApp path. A message on a different connection starts a new thread. `touch()` in the poller and the playground never rebinds.
- [ ] Tests in `test_whatsapp_webhook.py`:
  - a store connected after startup routes immediately;
  - one customer messaging two stores gets separate threads and catalogues;
  - an unknown or inactive number is dropped;
  - `account_update PARTNER_REMOVED` retires the connection;
  - `delivered` sets `first_reply_verified_at` once.

### 5. Connection provenance through orders

- [ ] Pass the connection ID through `AgentContext` and the confirm node (`bot/agent/graph.py`), `retail/port.py`, `retail/{local,placement}.py`, `orders/{service,notifications}.py`, `retail/outbox.py` and `tests/bot/fake_retail.py`. Keep it out of the request hashed for bot idempotency.
- [ ] Tests:
  - a WhatsApp order carries the connection onto the order, the outbox event and the rendered chat message;
  - a playground order carries NULL;
  - retrying with the same `place_key` still works.

### 6. Sender, poller and failing rows

- [ ] In `whatsapp/sender.py`:
  - claim only rows with a connection whose connection is `active` (a SQL join), using `SKIP LOCKED` on the messages;
  - send each message in a short transaction that takes `FOR SHARE` on the connection and re-checks it;
  - pass the token per request on the one `CloudApiClient`;
  - measure the 24-hour window per `(conversation, connection)`;
  - on each tick, mark pending rows whose connection is not active as `failed` with a reason;
  - apply the error-code table to the connection's status.
- [ ] In `poller.py` and `retail/outbox.py`:
  - render events for orders with a connection into WhatsApp rows, written already `failed` if the connection isn't active;
  - render events for orders without one into playground rows;
  - never reset a thread that is bound to another connection.

  In `conversations.py`, `take_pending` collects only rows with no connection.
- [ ] Tests in `test_poller.py` and the sender tests:
  - 60 rows for a retired connection do not block an active store's row;
  - after a number replacement, old rows fail and nothing goes out from the new number;
  - error 190 leads to `needs_attention` / `reauthorize`;
  - a playground poll never takes WhatsApp rows.

### 7. Owner echo pauses the bot

- [ ] On an echo:
  - route on `metadata.phone_number_id`, take the customer from the echo's `to`, and find or create and bind the conversation;
  - record an `author = owner`, `sent` row, deduplicated on the wamid;
  - set `bot_paused_until = now + WHATSAPP_OWNER_PAUSE_MINUTES`;
  - for an edit or revoke, only refresh the pause.
- [ ] In `BotService`, record a customer message but skip the agent run while the conversation is paused. Do not catch up on messages that arrived during the pause.
- [ ] Tests:
  - an echo, then a customer message, gives no bot reply;
  - after the pause ends, the next customer message gets a reply;
  - a second echo extends the pause;
  - an echo for an unknown number is dropped;
  - an echo to a customer with no conversation yet creates one and pauses it;
  - a redelivered echo is recorded once.

### 8. Disconnect and the admin CLI

- [ ] Add the owner-only DELETE, which requires an `Idempotency-Key`. In one transaction it takes `FOR UPDATE` on the connection, retires it, deletes the credential and fails its pending rows. It then unsubscribes from the WABA under the advisory lock, only if no `provisioning` or `active` connection still uses that WABA, and returns 204.
- [ ] Add `whatsapp-list` and `whatsapp-retire <connection_id> --reason` to `python -m src.admin`.
- [ ] Tests:
  - a repeated disconnect returns 204;
  - a stale disconnect after a replacement returns 404 and doesn't touch the new connection;
  - a concurrent send and disconnect ends with that send either sent or failed, never sent after the 204;
  - two stores on one WABA: the other keeps its subscription;
  - the admin retire command frees the number.

### 9. Onboarding page and Flutter

- [ ] Build the page under `store/backend/src/bot/onboarding/static/`:
  - it reads and then clears the fragment, then redeems the handoff;
  - it shows the store name;
  - its button launches v4 with `featureType: "whatsapp_business_app_onboarding"`;
  - it posts the code as soon as it arrives;
  - it validates the `message` origin (`facebook.com` or a subdomain) and `type = WA_EMBEDDED_SIGNUP`;
  - it posts `waba_id` on `FINISH_WHATSAPP_BUSINESS_APP_ONBOARDING`;
  - it shows a number picker on `choose_number`;
  - it handles `CANCEL`, and on `ERROR` posts the code and shows the spec's mapped message;
  - it ends with a "Return to Maneeo" button (an app link).

  Keep the event-correlation logic in one small pure JS module and test it with Node's built-in test runner. No new framework.
- [ ] In Flutter:
  - add `url_launcher` and the Android `<queries>` entry for https;
  - add a WhatsApp section in `store_detail_page.dart`, with repository calls in `store_settings_repository.dart`;
  - the section has Connect, a status display (number, verified name, next action, first-message test), Retry, and Disconnect with the hint "also disconnect in the WhatsApp Business app";
  - it refreshes on resume;
  - strings go in `app_en.arb` only.
- [ ] Flutter tests:
  - the connect flow launches the URL;
  - each status and next action renders;
  - staff see the status but not the buttons;
  - disconnect is confirmed and refreshes the section.

### 10. Release

- [ ] Remove `WHATSAPP_NUMBERS` and `WHATSAPP_ACCESS_TOKEN` from `.github/workflows/deploy.yml`. Add the new variables and secrets. Update the playground's help text.
- [ ] Update `store/backend/README.md`:
  - the Meta webhook fields to subscribe: `messages`, `smb_message_echoes`, `history`, `smb_app_state_sync`, `account_update`;
  - the required config;
  - how to recreate the test store (`seed-demo`, then signup);
  - the admin commands;
  - the owner-disconnect steps.
- [ ] Run the backend bot and orders suites, the migration tests, and the Flutter store-settings tests against the test database, one at a time.
- [ ] Live check: recreate the test store and connect a real Business app number. Then confirm:
  - an order is placed;
  - the merchant gets the notification;
  - the customer gets the update;
  - an owner reply from the app pauses the bot;
  - disconnecting from the app retires the connection.

  Record the live results separately from the mocked tests.
- [ ] Run `graphify update .`.
