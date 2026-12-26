# Store-owned WhatsApp connections — implementation specification

Proposed design for Cloud API **Coexistence** through Embedded Signup v4. A store owner connects the number they already use in the WhatsApp Business app. They keep chatting from the app, and Maneeo's bot answers on the same number through the Cloud API. The first release supports one number per Maneeo store, connected from store settings by the signed-in owner. The route starts working while the backend is running, with no restart.

**Status:** Approved architecture, revised 2026-12-15 after review. [Implementation plan](../plans/2026-12-15-store-whatsapp-onboarding.md) · [Architecture overview](../../architecture/store-whatsapp-onboarding.md)

## Decisions

| Topic | Decision |
|---|---|
| Number type | Coexistence only: the shop's existing WhatsApp Business app number (app 2.24.17 or later). Dedicated new numbers, hosted signup and Solution Partner billing are out of scope. |
| Billing | Meta's direct Cloud API. The shop's own Meta account is billed; Maneeo adds no reseller layer. Messages the owner sends from the app stay free. |
| Two-step verification PIN | Not used. A Coexistence number is already registered, so Maneeo never calls `/register` and stores no PIN. |
| Owner replies from the app | The bot pauses in that chat. Each owner message (a `smb_message_echoes` webhook) sets the conversation's `bot_paused_until` to now plus `WHATSAPP_OWNER_PAUSE_MINUTES` (default 30). Customer messages during the pause are recorded but get no bot reply. When the pause ends, the bot answers only new messages. |
| Chat history and contacts | Maneeo makes the two one-time sync calls Meta requires within 24 hours, then acknowledges and discards the `history` and `smb_app_state_sync` webhooks. Nothing from them is stored. |
| Lost connection | Any WhatsApp message pinned to a connection that is not `active` is marked `failed` with a reason. There is no held state and nothing waits for reconciliation. |
| Existing data | No live shops exist. The test store is deleted and recreated with the admin commands. No import, backfill or shadow routing. `WHATSAPP_NUMBERS` and the global token are removed in the same release. |
| Out of scope for now | Meta app readiness (business verification, Tech Provider access, App Review), monitoring dashboards, and Hindi/Odia translations. New strings are added in English only; `gen-l10n` falls back to English for `hi` and `or`. |

## Outcome

A shop owner can connect their WhatsApp Business app number, see its verified display number and status, retry an interrupted setup, and disconnect it from store settings. The owner keeps using the app, and the bot steps back when they reply. Two shops can serve the same shopper independently.

## Ownership and storage

The connection belongs to the store. The owner authorizes it and is recorded for audit. Keep three identifiers distinct:
- **Meta's phone-number ID** routes traffic.
- **The display number** identifies the shop to a person.
- **The shopper's phone** identifies the customer.

### PostgreSQL contract

Target schema for the additive Alembic revision. Identifiers from Meta are opaque text, Maneeo identifiers are UUIDs, and timestamps are timezone-aware. The credential table is private to the backend and never serialized by the API.

```sql
CREATE TABLE whatsapp_credentials (
    id uuid PRIMARY KEY,
    store_id uuid NOT NULL REFERENCES stores(id),
    key_version text NOT NULL,
    wrapped_data_key bytea NOT NULL,
    encrypted_payload bytea NOT NULL,          -- business token only
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE store_whatsapp_connections (
    id uuid PRIMARY KEY,
    store_id uuid NOT NULL REFERENCES stores(id),
    connected_by_user_id uuid REFERENCES users(id) ON DELETE SET NULL,
    meta_phone_number_id text NOT NULL,
    meta_waba_id text NOT NULL,
    display_phone_number text NOT NULL,
    verified_name text,
    credential_ref uuid UNIQUE REFERENCES whatsapp_credentials(id),
    status text NOT NULL CHECK (status IN
        ('provisioning','active','needs_attention','retired')),
    provisioning_step text NOT NULL CHECK (provisioning_step IN
        ('verified','subscribed','synced','ready')),
    provisioning_deadline timestamptz NOT NULL,   -- onboarding time + 24h (Meta sync window)
    last_progress_at timestamptz NOT NULL DEFAULT now(),
    last_error_code text,
    retired_reason text,
    created_at timestamptz NOT NULL DEFAULT now(),
    activated_at timestamptz,
    disconnected_at timestamptz,
    first_reply_verified_at timestamptz,
    UNIQUE (id, store_id),
    CHECK (status <> 'active' OR
           (credential_ref IS NOT NULL AND provisioning_step = 'ready'
            AND activated_at IS NOT NULL))
);
CREATE UNIQUE INDEX uq_whatsapp_current_store ON store_whatsapp_connections(store_id)
    WHERE status <> 'retired';
CREATE UNIQUE INDEX uq_whatsapp_current_number ON store_whatsapp_connections(meta_phone_number_id)
    WHERE status <> 'retired';
CREATE INDEX ix_whatsapp_waba ON store_whatsapp_connections(meta_waba_id);

CREATE TABLE whatsapp_signup_sessions (
    id uuid PRIMARY KEY,
    store_id uuid NOT NULL REFERENCES stores(id),
    initiated_by_user_id uuid NOT NULL REFERENCES users(id),
    connection_id uuid,
    handoff_digest bytea NOT NULL UNIQUE,
    handoff_used_at timestamptz,
    browser_session_digest bytea UNIQUE,
    credential_id uuid UNIQUE REFERENCES whatsapp_credentials(id),  -- token from /code, before a connection exists
    meta_waba_id text,                            -- from the FINISH event
    candidate_phone_number_ids text[],            -- set when status = 'choosing_number'
    status text NOT NULL DEFAULT 'open' CHECK (status IN
        ('open','choosing_number','processing','completed','cancelled','expired','failed')),
    expires_at timestamptz NOT NULL,              -- 45 minutes after creation
    processing_started_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    completed_at timestamptz,
    last_error_code text,
    FOREIGN KEY (connection_id, store_id)
        REFERENCES store_whatsapp_connections(id, store_id),
    CHECK (expires_at > created_at)
);
CREATE INDEX ix_whatsapp_signup_store ON whatsapp_signup_sessions(store_id, created_at);
```

The token from `/code` is encrypted into `whatsapp_credentials` straight away and linked from the session's `credential_id`. At reservation, the connection takes over that credential. If the session ends without a connection (`cancelled`, `expired` or `failed`), the credential is deleted. The expiry sweep handles sessions that are simply abandoned.

The application generates UUIDs before inserting. The encrypted payload holds only the business token, with the envelope format's nonces and authentication tags. Keep the wrapping key outside PostgreSQL. On retirement, clear the credential reference and delete the encrypted secret. Keep the connection ID so historical messages still point at it. Users are de-identified rather than deleted and stores are never deleted, so no deletion cascade is needed. A connection stays with its store if the owner deletes their account.

| Existing table | Additive change | Writer and lifetime |
|---|---|---|
| `bot_conversations` | Nullable UUID `whatsapp_connection_id`; nullable `bot_paused_until timestamptz` | Only the inbound WhatsApp path may bind or rebind the thread, under the existing conversation lock. If an inbound message arrives on a different connection, increment `thread_seq`, clear `seed_cart` and bind the new connection. The poller and the playground never rebind. The echo handler sets `bot_paused_until`. |
| `bot_chat_messages` | Nullable UUID `whatsapp_connection_id`; `send_status` CHECK unchanged (`pending/sent/failed`); new nullable `failure_reason text`; new `author text NOT NULL DEFAULT 'bot' CHECK (author IN ('customer','bot','owner'))` (existing inbound rows backfilled to `customer`), with `owner` marking echoed app messages | Stamped on every inbound and outbound WhatsApp row. A row with a connection is WhatsApp traffic and only the sender sends it. A row without one is playground traffic and only `/bot/pending` collects it. |
| `orders` | Nullable UUID `whatsapp_connection_id` | Copied from the trusted bot context at placement. Playground orders have NULL. |
| `bot_outbox` | Nullable UUID `whatsapp_connection_id` | Copied from the order when an event is published. Rendered and sent with this value even if the conversation has since moved to another connection. |

Each of the four tables gets a composite FK from `(whatsapp_connection_id, store_id)` to `store_whatsapp_connections(id, store_id)`. Add the FKs as `NOT VALID` and then `VALIDATE` them. The same revision marks every existing `pending` outbound row `failed` with reason `legacy_route_removed`, because those rows have no connection to send through. An event from a non-current connection must never reset a newer conversation thread.

## Owner onboarding

1. **Start.** Flutter calls the owner-only start endpoint for the selected store, using `require_store_owner` and an `Idempotency-Key`. The backend creates a signup session that lasts 45 minutes. Flutter opens the launch URL with `url_launcher` in external-browser mode (Custom Tab or the default browser, never a WebView).
2. **Handoff.** The page reads the one-use secret from the URL fragment, clears the fragment, and redeems the secret by POST. That sets a host-only `Secure; HttpOnly; SameSite=Strict; Path=/whatsapp/onboarding` cookie and returns a CSRF token. The page shows the store name. An already-used handoff shows "Start again from the Maneeo app".
3. **Meta signup.** On a tap, the page calls `FB.login` with:
   - `config_id = META_ES_CONFIG_ID`;
   - `response_type: "code"`;
   - `override_default_response_type: true`;
   - `extras: {setup: {}, featureType: "whatsapp_business_app_onboarding", sessionInfoVersion: "3"}`, as in Meta's Coexistence sample.

   Meta retired versions 2 and 3 of Embedded Signup on 2026-10-15, so every session runs on v4. The `sessionInfoVersion` value only sets the format of the event payload. On v5, Coexistence is on by default and `featureType` is not needed. Moving to v5 is a later change. The owner logs in, picks or creates the business portfolio, enters their Business app number, and confirms on their phone in the app.
4. **Code first.** Meta's exchangeable code lives 5 minutes and is returned only when the owner clicks Finish. The page posts it to `/whatsapp/onboarding/code` as soon as `FB.login` returns it, and the backend exchanges it in that request: `GET /oauth/access_token` with `client_id`, `client_secret` and `code`, which returns the business token. Send GET directly through the HTTP transport with URL logging suppressed. Never include the exchange URL, query string or Meta response text in logs or exceptions.

   The `message` events from Meta's popup are handled separately. The page accepts them only from a `facebook.com` origin (exact host or a subdomain, parsed with `URL`) with `type = WA_EMBEDDED_SIGNUP`:

   | Event | What the page does |
   |---|---|
   | `FINISH_WHATSAPP_BUSINESS_APP_ONBOARDING` | Posts its `waba_id` to `/whatsapp/onboarding/complete`. For Coexistence the event carries only `waba_id`, no phone-number ID. |
   | `CANCEL` (`data.current_step`) | Marks the session `cancelled`. |
   | `ERROR` (`data.error_code`, `error_message`) | Marks the session `failed` and shows a mapped message (see Errors). |

   The code and the WABA ID can arrive in either order; the backend joins them on the browser session.
5. **Verify.** With both parts in hand, the backend atomically claims the session (`open` → `processing`). It then calls `GET /{waba_id}/phone_numbers?fields=id,display_phone_number,verified_name,is_on_biz_app,platform_type` with the business token. A successful call proves the token can reach the WABA; Meta's docs describe no `debug_token` step for this.
   - The **candidates** are numbers with `is_on_biz_app = true` and `platform_type = CLOUD_API`, minus any number another store currently holds.
   - **Exactly one candidate:** the backend uses it.
   - **Several:** `/complete` returns **200** `{"status":"choose_number","numbers":[{"phone_number_id","display_phone_number","verified_name"}]}`. The owner picks one and the page posts `/whatsapp/onboarding/select` with `phone_number_id`. The backend checks the choice against the same list again.
   - **None:** the session fails with `no_business_app_number`.

   The store ID always comes from the session.
6. **Reserve.** In one transaction, insert the connection (`provisioning`, step `verified`, deadline 24 hours from now) and move the session's credential onto it.
   - **Number held by another store:** 409, without naming that store.
   - **This store already has a non-retired connection on a different number:** 409. The owner must disconnect first.
   - **Reauthorization** (this store and the same number, typically after `needs_attention` / `reauthorize`): swap in the new credential and delete the old one. The provisioning step stays as it is, so a number that was already `synced` does not repeat the one-time sync calls. Then re-check the subscription and set the connection `active`.
7. **Provision.** These steps are durable and safe to retry:
   - Subscribe Maneeo's app with `POST /{waba_id}/subscribed_apps` and the business token (step `subscribed`), under an advisory lock on `meta_waba_id`. Before repeating, check with `GET /{waba_id}/subscribed_apps`. Webhooks go to the app's default callback, with no override.
   - Call `POST /{phone_number_id}/smb_app_data` with `{"messaging_product":"whatsapp","sync_type":"smb_app_state_sync"}`, then again with `"sync_type":"history"` (step `synced`). Each call is allowed once:
     - Meta error 2593107 (already requested) on a retry counts as success.
     - Error 2593108 (more than 24 hours after onboarding) retires the connection.
   - Set step `ready` and status `active`. Contacts and history webhooks are acknowledged and discarded. If the deadline passes before `synced`, the connection is retired with reason `sync_deadline_missed` and the next action becomes `connect`, because Meta requires a full new signup.
8. **Status in the app.** On resume, Flutter reads the status and shows the display number, status, next action and first-message test. The test passes when a real inbound message gets a bot reply that Meta later reports `delivered` (from a `statuses` webhook). A 200 from `/messages` alone is not enough.

**Stuck setups.** The owner can call the retry endpoint, which resumes from the last durable step using the stored token.

A background sweep runs every minute in the API process (started and stopped in `bot/lifespan.py`, like the sender and poller loops):
- a connection with `status = 'provisioning' AND last_progress_at < now() - interval '15 minutes'` (reset on each step advance and retry) moves to `needs_attention` with next action `retry`;
- a connection past its deadline before `synced` is retired with reason `sync_deadline_missed`;
- open sessions past `expires_at` become `expired`, and their unlinked credentials are deleted.

Because of the unique index, a stuck connection blocks its number for every store until it is retried or retired.

## Proposed interface

Mobile endpoints need a Firebase bearer token, `X-Store-ID` and owner authorization. Mutations also need an `Idempotency-Key`, as the existing store mutations do. The status read is open to owners and staff. Browser endpoints run on the API origin, use the session cookie and a CSRF header, and check the `Origin` header against `PUBLIC_BASE_URL`. Signup pages and responses use `Cache-Control: no-store`.

| Method and path | Input | Success response |
|---|---|---|
| POST `/api/v1/stores/current/whatsapp/signup-sessions` | `{}` | **201** with `session_id`, `launch_url`, `expires_at`. Allowed whether or not the store has a connection. The same-number rule is enforced at reservation (step 6), once the number is known. |
| GET `/whatsapp/onboarding` | Fragment read by the page | **200** HTML page with the handoff and the SDK launch button. |
| POST `/whatsapp/onboarding/handoff` | `{"session_id","handoff_secret"}` | **200** `{"store_name","csrf_token"}` plus the cookie. The secret is consumed atomically. |
| POST `/whatsapp/onboarding/code` | `{"code"}` | **200** `{"status":"code_received"}`. Exchanges the code at once. Only the first valid code per session is accepted. |
| POST `/whatsapp/onboarding/complete` | `{"waba_id"}` | **202** `{"status":"processing"}`; **200** `{"status":"choose_number","numbers":[…]}` when several Business app numbers qualify; **200** with the recorded outcome on a replay. |
| POST `/whatsapp/onboarding/select` | `{"phone_number_id"}` | **202** `{"status":"processing"}`. Allowed only after `choose_number`, and only with a listed ID. |
| POST `/whatsapp/onboarding/error` | `{"error_code","error_message"}` from Meta's `ERROR` event | **200**; the session becomes `failed` with the sanitized code. |
| POST `/whatsapp/onboarding/cancel` | `{}` | **200**; the session becomes `cancelled`. |
| GET `/api/v1/stores/current/whatsapp` | — | **200** status document (below). |
| POST `/api/v1/stores/current/whatsapp/connections/{id}/retry` | `{}` | **202**; resumes provisioning from the last durable step. 409 if the connection is not `provisioning` or `needs_attention`. |
| DELETE `/api/v1/stores/current/whatsapp/connections/{id}` | — | **204** once `retired` is committed. A repeat on an already retired connection returns 204; a foreign or unknown ID returns 404. |

```json
{"session_id":"…","launch_url":"https://<PUBLIC_BASE_URL>/whatsapp/onboarding#session=…&handoff=…","expires_at":"2026-12-15T10:45:00Z"}
```
```json
{"status":"active","connection_id":"…","display_phone_number":"+91 90000 00000","verified_name":"Gupta Kirana","next_action":null,"first_reply_verified_at":null,"error_code":null}
```

**Statuses.** Public statuses are `disconnected`, `connecting`, `active` and `needs_attention`. `provisioning` maps to `connecting`; `retired` maps to `disconnected`.

**Next actions** are `connect`, `retry`, `reauthorize`, `add_payment_method`, `open_business_app` or null:
- `open_business_app`: the number went inactive on the phone.
- `connect`: after a retirement.

**Errors** use the existing error envelope:

| Code | Meaning |
|---|---|
| 401 | Not signed in |
| 403 | Not the owner, or a failed origin or CSRF check |
| 410 | Expired session |
| 409 | Handoff already used, number already held, or wrong state |
| 422 | Malformed request |

Only sanitized codes are returned.

**Meta error codes** (from Meta's error-code and Embedded Signup error pages). `meta_client.py` keeps this as one table:

| Meta code | Meaning | Maneeo outcome |
|---|---|---|
| 190, 0 | Access token expired or invalidated | Connection `needs_attention`, next action `reauthorize`; the message fails |
| 131042 | Payment method problem (including credit over limit or a suspended account) | `needs_attention`, `add_payment_method`; the message fails |
| 133010 | Number not registered on the platform | `needs_attention`, `open_business_app`; the message fails |
| 131047 | More than 24 hours since the customer's last message | Only that message fails (`outside_24h_window`); the connection is unchanged |
| 131060 | Unsupported-message webhook, expected for Business app numbers | Ignored |
| 2593107 / 2593108 | Sync already requested / sync after 24 hours | Counts as success / retires the connection |
| 3441072 | Partner can't connect Business app numbers yet | Signup `failed`; the page explains that Maneeo's Meta setup is incomplete |
| 3441077 | Number not yet eligible for Coexistence | Signup `failed`; the page says to keep using the app and try later |
| 3441049, 2655094, 3441079 | Number still linked to another platform | Signup `failed`; the page says to disconnect it in the Business app, wait 15 minutes and retry |
| 3441093 | Disconnect from another platform still in progress | Signup `failed`; the page says to try again later (it can take over a day) |

## Runtime routing and lifecycle

| Path | Behavior |
|---|---|
| Webhook intake | Verify the signature. Subscribed fields: `messages`, `smb_message_echoes`, `history`, `smb_app_state_sync`, `account_update`. Route on `metadata.phone_number_id` for message fields and on `entry.id` (the WABA ID) for `account_update`. Unknown or inactive numbers are acknowledged and dropped, never routed to another shop. |
| Customer message | Find the active connection, take its store and connection ID, and take the customer from `messages[].from`. Record the message. If `bot_paused_until > now`, stop there. Otherwise run the bot. |
| Owner echo (`smb_message_echoes`) | Route on `metadata.phone_number_id`; the customer is the echo's `to`. Find or create the conversation and bind its thread, as an inbound message does. Record an `author = owner` row with `send_status = sent`, deduplicated on its `id` (the wamid) like inbound messages. Set `bot_paused_until = now + WHATSAPP_OWNER_PAUSE_MINUTES`. Edits and revokes only refresh the pause. |
| `history`, `smb_app_state_sync` | Acknowledge and discard. |
| `statuses` (inside the `messages` field) | Only `delivered` for a bot reply matters: it sets `first_reply_verified_at` on the first one. Other statuses are ignored for now. |
| `account_update` | `PARTNER_REMOVED` and `ACCOUNT_OFFBOARDED` retire the matching connection with Meta's reason (for example `ACCOUNT_DISCONNECTED`, `PRIMARY_INACTIVITY`, `CHANGE_NUMBER`), and its pending messages fail. `ACCOUNT_RECONNECTED` changes nothing; the owner signs up again. |
| Agent and retail | Keep a lazy in-process map of store-scoped `LocalRetailAdapter`s; it already revalidates its catalogue by revision. Drain it on shutdown as the registry does now. Read connection status and credentials fresh from the DB for each send and for each inbound message. |
| Outgoing reply | The sender picks pending rows that have a connection and whose connection is `active`, by joining in SQL, so rows for inactive connections never fill the batch. Each send runs in a short transaction that takes `FOR SHARE` on the connection row and re-checks it is `active`. The 24-hour window is measured from the latest inbound message on the same `(conversation, connection)`. |
| Failing rows | On every tick, the sender marks pending rows whose connection is not `active` as `failed` with reason `connection_<status>`. It never sends them through another connection. |
| Send errors | Apply the Meta error-code table above. A connection-level code changes the connection; a message-level code (131047) fails only that message. |
| Merchant order update | The connection travels from order to event to chat message. The poller renders events for orders with a connection into WhatsApp rows and events for orders without one into playground rows. Rows for a non-active connection are written already `failed`. A poller event never rebinds or resets the thread of a conversation now bound to another connection. |
| Disconnect from Maneeo | Owner only. In one transaction, take `FOR UPDATE` on the connection, set it `retired`, clear the credential and fail its pending rows. Then, under the WABA advisory lock, unsubscribe Maneeo's app (`DELETE /{waba_id}/subscribed_apps`) only if no other `provisioning` or `active` connection uses that WABA. Return 204. Sends in flight finish or fail on their own re-check. Meta offers no API to unlink a Coexistence number, so the app tells the owner to also tap Settings > Account > Business Platform > Disconnect in the Business app. |
| Disconnect from the app | Handled by `account_update`, as above. |

**Lock order.** Take the connection row first, then message rows. Disconnect uses `FOR UPDATE`, the sender uses `FOR SHARE`, and the sender's batch claim uses `SKIP LOCKED` on messages only.

**Playground.** `/bot/messages` and `/bot/pending` work with no connection. `take_pending` only collects rows with no connection. The `--live` playground stops depending on `WHATSAPP_NUMBERS`.

## Operations

- **Config.** Add `PUBLIC_BASE_URL`, `META_APP_ID`, `META_ES_CONFIG_ID`, `WHATSAPP_KEK_KEYS` (version → key) with `WHATSAPP_KEK_CURRENT`, and `WHATSAPP_OWNER_PAUSE_MINUTES`. Keep `WHATSAPP_APP_SECRET`, `WHATSAPP_VERIFY_TOKEN` and `WHATSAPP_GRAPH_VERSION`. Remove `WHATSAPP_NUMBERS` and `WHATSAPP_ACCESS_TOKEN`.
- **Admin CLI** (`python -m src.admin`):
  - `whatsapp-list` shows connections with status and step.
  - `whatsapp-retire <connection_id> --reason …` frees a stuck or wrongly claimed number.
  - The test store is recreated with `seed-demo` and then goes through the normal signup.
- **CORS.** The new browser endpoints check `Origin` themselves and do not rely on the CORS defaults that apply outside production.

## Acceptance

- Two stores message the same shopper and keep separate threads, catalogues, tokens and phone IDs.
- A forged WABA ID, or a `/select` with a number outside the candidate list, is rejected.
- A WABA with several Business app numbers shows the picker; one with none fails clearly.
- Reauthorizing the same number restores `active` without repeating the sync calls.
- An abandoned signup expires and leaves no credential behind.
- Two owners claim one number at the same time and only one wins.
- A replayed code or completion returns the recorded outcome.
- A restart after the subscribe step or after the sync step resumes correctly.
- A missed 24-hour sync deadline retires the connection.
- A new store routes immediately, with no restart.
- A revoked token moves the connection to `needs_attention`.
- **Owner echo pauses the bot:** customer messages during the pause get no reply, and the bot answers again after it ends.
- **Disconnect from Maneeo:** pending messages fail.
- **Disconnect from the app (`PARTNER_REMOVED`):** pending messages fail.
- Two stores on one WABA keep their subscription when one disconnects.
- The playground still works with no connection.
- **Live check:** before release, run an end-to-end order on a real Business app test number:
  - order placement;
  - merchant notification;
  - customer update;
  - an owner reply that pauses the bot.

## Implementation boundaries

Paths are relative to the repository root.

| Change area | Files | Responsibility |
|---|---|---|
| Onboarding backend | New `store/backend/src/bot/onboarding/{models,schemas,router,sessions,provisioning,credentials,meta_client}.py` plus the page and JS under `store/backend/src/bot/onboarding/static/` (inside `src`, so it ships in the image). Routes registered in `store/backend/src/main.py`. | Sessions, connections, the browser handoff, Meta verification, the token vault, provisioning and retry. |
| Persistence | `store/backend/alembic/env.py`, a new revision on top of the `main` head `a4b5c6d7e8f9` (the work happens on branch `store-whatsapp-coexistence`, cut from `main`; whichever of this and `negative-stock` merges second must re-point its first revision's `down_revision` to the other's head so Alembic keeps a single head), `store/backend/src/bot/models.py`, `store/backend/src/bot/retail/models.py`, `store/backend/src/orders/models.py` | The schema above. |
| Runtime routing | `store/backend/src/bot/{routes,lifespan,service,conversations,poller}.py`, `store/backend/src/bot/whatsapp/{gateway,client,sender}.py` | DB routing, echo pause, account events, per-connection sending (the token passed per request on one shared client), failing rows. |
| Order provenance | `store/backend/src/bot/agent/graph.py` (AgentContext, confirm), `store/backend/src/bot/retail/{port,local,placement,outbox}.py`, `store/backend/src/orders/{service,notifications}.py`, `store/backend/tests/bot/fake_retail.py` | Carry the trusted connection ID. Keep it out of the bot idempotency hash. |
| Owner settings | `store/app/pubspec.yaml` (`url_launcher` and the Android `<queries>` entry for https), `store/app/lib/features/stores/presentation/store_detail_page.dart`, `store/app/lib/features/stores/data/store_settings_repository.dart`, `store/app/lib/l10n/app_en.arb` | Connect, status, retry, disconnect and the "also disconnect in the Business app" hint. English strings only. |
| Operations | `store/backend/src/shared/config.py`, `store/backend/src/admin/`, `.github/workflows/deploy.yml`, `store/backend/README.md`, `store/backend/scripts/bot/agent_playground/__main__.py`, `store/backend/tests/conftest.py` (add `whatsapp_credentials` to the truncate list) | Config, admin commands, removing the env routing. |

**Outside the change boundary**
- Identity, membership and role semantics.
- Billing, settlement, inventory, pricing and order state transitions.
- LangGraph cart behavior and prompts.
- The `frontend/` marketing site.
- The bot reads orders only and its actions stay as buttons.
- Templates, marketing messages, storing chat history or contacts, dedicated numbers, Meta app readiness, monitoring and translations.

## Still unconfirmed in Meta's docs

- **Whether India supports Coexistence.** Vendor sources say it has since May 2025, but no Meta page read so far lists countries. The live check settles it.
- **Whether the business token expires.** No expiry is stated, so the design handles 190 whenever it occurs.

## References

Maneeo entry points: [owner authorization](../../../backend/src/stores/dependencies.py), [startup](../../../backend/src/bot/lifespan.py), [inbound routing](../../../backend/src/bot/whatsapp/gateway.py), [outbound sender](../../../backend/src/bot/whatsapp/sender.py), [order-event poller](../../../backend/src/bot/poller.py), [admin CLI](../../../backend/src/admin/__main__.py).

Meta: [Onboarding WhatsApp Business app users (Coexistence)](https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/onboarding-business-app-users/), [history webhook](https://developers.facebook.com/documentation/business-messaging/whatsapp/webhooks/reference/history), [smb_message_echoes webhook](https://developers.facebook.com/documentation/business-messaging/whatsapp/webhooks/reference/smb_message_echoes), [smb_app_state_sync webhook](https://developers.facebook.com/documentation/business-messaging/whatsapp/webhooks/reference/smb_app_state_sync), [Embedded Signup v4](https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/version-4/).
