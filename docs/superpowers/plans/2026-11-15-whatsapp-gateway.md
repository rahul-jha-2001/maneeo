# WhatsApp Gateway Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Real customers order on WhatsApp: the bot service receives WhatsApp Cloud API webhooks, answers through the existing agent, and sends replies and order status messages back; plus two small fixes inside the button model.

**Architecture:** A new package `bot/src/maneeo_bot/whatsapp/` holds the Cloud API client, payload mapping, webhook routes and a sender. Inbound messages go through the existing `BotService.handle`, now storing replies as `pending`. One `Sender` drains pending chat messages per conversation, in order, for every store mapped to a WhatsApp number, covering both replies and the poller's status messages. Outside the 24-hour window a status message goes as an approved template.

**Tech Stack:** Python 3.13, FastAPI, httpx, SQLAlchemy 2 async + psycopg, Alembic, LangGraph (unchanged), pytest.

**Spec:** `docs/superpowers/specs/2026-11-15-whatsapp-orders-remaining-spec.md`, Part C (C1, C2). Bot background: `docs/superpowers/specs/2026-11-03-whatsapp-orders-technical-spec.md` §7.

## Global Constraints

- **Implementers:** before reading raw source, run `graphify query "<question>"`, `graphify explain "<symbol>"` or `graphify path "<A>" "<B>"` from the repo root (see `AGENTS.md`). Load `superpowers:test-driven-development` before the first task and `superpowers:verification-before-completion` before claiming a task done.
- Work only in `bot/`. The bot never imports `src.` (backend code). Never read or print `bot/.env` or `store/backend/.env`.
- The bot's buttons stay the only way to take actions (decision recorded in `docs/superpowers/deferred/2026-11-14-bot-free-typing.md`). Do not add free typing at button steps.
- Never push, never stash, never switch to `main`. Branch: `feat/whatsapp-gateway` from `main`.
- Run (check `free -h` first; `docker start maneeo-backend-db` if Postgres is down):
  `cd bot && unset PYTHONPATH VIRTUAL_ENV && BOT_DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/maneeo_bot_test uv run pytest -q`
  plus `uv run ruff check . && uv run ruff format --check . && uv run mypy src`: clean.
- Tests never call Meta, Sarvam or Anthropic. The Cloud API is faked with `httpx.MockTransport`.
- `WHATSAPP_ACCESS_TOKEN`, `WHATSAPP_APP_SECRET` and `WHATSAPP_VERIFY_TOKEN` are `SecretStr` and never appear in logs or error messages (a test checks).
- Customer copy is short Hinglish. WhatsApp limits: button title ≤ 20 characters, ≤ 3 buttons; list row title ≤ 24, ≤ 10 rows; list button label ≤ 20; body ≤ 1024.
- Every commit message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- After the last task: `graphify update .` from the repo root.

## Cloud API facts

- Verify: `GET` with `hub.mode`, `hub.verify_token`, `hub.challenge`.
- Events: `POST` with header `X-Hub-Signature-256: sha256=<hex>`, HMAC-SHA256 of the raw body with the app secret. Body: `entry[].changes[].value` with `metadata.phone_number_id`, optional `contacts[]`, `messages[]` (`from`, `id`, `timestamp`, `type`, and `text.body` or `interactive.button_reply.{id,title}` or `interactive.list_reply.{id,title}`), and `statuses[]`.
- Send: `POST https://graph.facebook.com/{version}/{phone_number_id}/messages`, `Authorization: Bearer <token>`, JSON `{"messaging_product": "whatsapp", "to": "<digits without +>", "type": ...}`:
  - text: `"type": "text", "text": {"body": ...}`
  - buttons: `"type": "interactive", "interactive": {"type": "button", "body": {"text": ...}, "action": {"buttons": [{"type": "reply", "reply": {"id": ..., "title": ...}}]}}`
  - list: `"interactive": {"type": "list", "body": {"text": ...}, "action": {"button": <label>, "sections": [{"title": <label>, "rows": [{"id", "title", "description"?}]}]}}`
  - template: `"type": "template", "template": {"name": ..., "language": {"code": ...}, "components": [{"type": "body", "parameters": [{"type": "text", "text": ...}]}]}`
- Check the payload shapes and the current version against Meta's docs once while building Task 2; the version is a setting.

## Review Focus

1. **Meta redelivers the same message** (no 200 in time, or a retry): one reply, the graph runs once (Task 4 test `test_redelivery_runs_the_graph_once`; the wamid dedupe already exists).
2. **Two messages from one customer arrive together:** replies go out in the order of the messages (Task 3 test `test_one_conversation_is_sent_in_order`).
3. **The Cloud API is down or returns 5xx:** messages stay `pending`, are retried, and become `failed` after 3 tries; nothing crashes (Task 3 test).
4. **A forged webhook** (bad or missing signature): 401, nothing stored (Task 4 test).
5. **A status message 30 hours after the customer's last message:** sent as the template, or `failed` and logged when no template is set (Task 5 tests).

---

## File structure

| File | Responsibility |
|---|---|
| `bot/src/maneeo_bot/config.py` | WhatsApp settings |
| `bot/src/maneeo_bot/whatsapp/__init__.py` | package |
| `bot/src/maneeo_bot/whatsapp/client.py` | `CloudApiClient`, `CloudApiError` |
| `bot/src/maneeo_bot/whatsapp/payloads.py` | `Outgoing` → Cloud API JSON; webhook JSON → `InboundMessage` |
| `bot/src/maneeo_bot/whatsapp/numbers.py` | `phone_number_id` ↔ store mapping |
| `bot/src/maneeo_bot/whatsapp/sender.py` | `Sender` |
| `bot/src/maneeo_bot/whatsapp/routes.py` | webhook routes |
| `bot/src/maneeo_bot/conversations.py` | claim and mark pending messages; last inbound time |
| `bot/src/maneeo_bot/service.py` | `handle(..., queue=False)` |
| `bot/src/maneeo_bot/app.py` | mount routes, start the sender |
| `bot/alembic/versions/<rev>_send_attempts.py` | `chat_messages.send_attempts` |
| `bot/src/maneeo_bot/agent/graph.py`, `presenters.py` | the two fixes |

---

### Task 1: Two small fixes

**Files:**
- Modify: `bot/src/maneeo_bot/agent/graph.py` (`address` node; `_NOT_READ`)
- Test: `bot/tests/test_agent_order_step.py`, `bot/tests/test_agent_typed_anytime.py` (new cases; update any test asserting the old `_NOT_READ` text)

**Interfaces:**
- Consumes: `is_question(message: str) -> bool` from `maneeo_bot.agent.llm_understand`.
- In `address`: a typed reply whose stripped text ends with `?` or for which `is_question` is true is not stored. The node sends `Text("Pehle delivery address bhejiye.")` before asking again.
- `_NOT_READ` becomes `"Neeche diye button dabaiye, ya item ka naam aur amount bhejiye."`.

- [ ] **Step 1: Write the failing tests**

```python
async def test_a_question_at_the_address_step_is_not_the_address() -> None:
    # delivery → say "kitna time lagega?" → "Pehle delivery address bhejiye." and the address question again
    # then say "B-12, Sector 5" → summary contains "Delivery: B-12, Sector 5"

async def test_unread_text_with_a_cart_points_to_the_buttons() -> None:
    # cart with salt; at Pickup/Delivery say "haan" (scripted understand returns []) →
    # reply contains "Neeche diye button dabaiye" and the cart view
```

- [ ] **Step 2:** Run both files. Expected: the new tests FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the whole bot suite, ruff, mypy. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `fix(bot): a question is not an address, and unread text points to the buttons`.

---

### Task 2: Settings, number mapping and the Cloud API client

**Files:**
- Modify: `bot/src/maneeo_bot/config.py`
- Create: `bot/src/maneeo_bot/whatsapp/__init__.py`, `client.py`, `payloads.py` (outgoing half), `numbers.py`
- Test: `bot/tests/test_whatsapp_client.py`, `bot/tests/test_whatsapp_payloads.py`

**Interfaces:**
- `BotSettings` gains:
  ```python
  WHATSAPP_NUMBERS: str = ""                     # "phone_number_id:store_uuid,..."
  WHATSAPP_ACCESS_TOKEN: SecretStr | None = None
  WHATSAPP_APP_SECRET: SecretStr | None = None
  WHATSAPP_VERIFY_TOKEN: SecretStr | None = None
  WHATSAPP_GRAPH_VERSION: str = "v23.0"          # confirm against Meta's changelog when building
  WHATSAPP_STATUS_TEMPLATE: str | None = None    # approved utility template, one body parameter
  WHATSAPP_TEMPLATE_LANGUAGE: str = "en"
  WHATSAPP_SEND_SECONDS: float = Field(default=2.0, gt=0)
  ```
- Produces:
  ```python
  @dataclass(frozen=True)
  class WhatsAppNumbers:
      by_number: dict[str, uuid.UUID]
      @classmethod
      def parse(cls, raw: str) -> "WhatsAppNumbers"   # ValueError on a malformed entry or a store mapped twice
      def store_for(self, phone_number_id: str) -> uuid.UUID | None
      def number_for(self, store_id: uuid.UUID) -> str | None

  class CloudApiError(Exception):
      status: int; code: int | None; retryable: bool   # retryable for 5xx, 429 and network errors

  class CloudApiClient:
      def __init__(self, token: str, version: str, *, transport: httpx.AsyncBaseTransport | None = None) -> None
      async def send(self, phone_number_id: str, payload: dict[str, Any]) -> str   # returns the wamid; raises CloudApiError
      async def aclose(self) -> None

  def to_cloud_payload(to_phone: str, msg: Outgoing) -> dict[str, Any]   # to_phone "+9198..." → "9198..."
  def template_payload(to_phone: str, name: str, language: str, text: str) -> dict[str, Any]
  ```
- `to_cloud_payload` maps `Text`, `Buttons` and `ListMessage` (`maneeo_bot.agent.messages`) to the shapes in "Cloud API facts". It truncates a body to 1024, a button title to 20, a row title to 24 and a list button label to 20 characters, with `…` as the last character when cut. A list has one section titled with the list button label.
- `CloudApiError.__str__` never contains the token.

- [ ] **Step 1: Write the failing tests**

```python
def test_numbers_parse_and_lookup(): ...           # "111:<uuid1>,222:<uuid2>" both ways
def test_numbers_reject_malformed_and_duplicates(): ...
def test_text_payload(): ...                        # to "919800000001", type text, body
def test_buttons_payload(): ...                     # 3 reply buttons, ids and titles kept
def test_list_payload_has_one_section(): ...
def test_long_titles_are_cut_to_whatsapp_limits(): ...
def test_template_payload(): ...
async def test_send_posts_to_the_number_with_the_token(): ...   # URL /v23.0/111/messages, Bearer header; returns messages[0].id
async def test_5xx_and_429_are_retryable_4xx_is_not(): ...
async def test_errors_never_contain_the_token(): ...
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run, ruff, mypy. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `feat(bot): WhatsApp Cloud API client and message payloads`.

---

### Task 3: Pending messages and the sender

**Files:**
- Create: `bot/src/maneeo_bot/whatsapp/sender.py`, `bot/alembic/versions/<rev>_send_attempts.py` (`down_revision = "7d1e5a9c3b20"`)
- Modify: `bot/src/maneeo_bot/models.py` (`send_attempts: Mapped[int]`, default 0, server default `0`), `bot/src/maneeo_bot/conversations.py`, `bot/src/maneeo_bot/service.py`
- Test: `bot/tests/test_whatsapp_sender.py`, `bot/tests/test_service.py` (new case)

**Interfaces:**
- Consumes: `CloudApiClient`, `to_cloud_payload`, `WhatsAppNumbers` (Task 2).
- `conversations.py` gains:
  ```python
  @dataclass(frozen=True)
  class PendingSend:
      message_id: uuid.UUID
      conversation_id: uuid.UUID
      store_id: uuid.UUID
      customer_phone: str
      message: Outgoing
      outbox_event_id: int | None
      attempts: int

  async def claim_pending(db, store_ids: list[uuid.UUID], limit: int = 50) -> list[PendingSend]
      # pending outgoing rows of those stores, oldest first (created_at, id),
      # SELECT ... FOR UPDATE SKIP LOCKED so two senders never send the same row
  async def mark_sent(db, message_id: uuid.UUID, whatsapp_message_id: str) -> None
  async def mark_attempt_failed(db, message_id: uuid.UUID, *, max_attempts: int = 3) -> None
      # send_attempts += 1; send_status "failed" when it reaches max_attempts
  async def last_inbound_at(db, conversation_id: uuid.UUID) -> datetime | None
  ```
  `take_pending` stays for the playground.
- `BotService.handle(store_id, phone, msg, *, queue: bool = False)`: with `queue=True` replies are stored with `status="pending"` (both the normal and the backend-down paths); the return value is unchanged.
- Produces:
  ```python
  class Sender:
      def __init__(self, sessionmaker, client: CloudApiClient, numbers: WhatsAppNumbers,
                   settings: BotSettings, clock: Callable[[], datetime] = utc_now) -> None
      async def run_once(self) -> int        # messages sent this round
      async def run_forever(self) -> None    # every WHATSAPP_SEND_SECONDS; logs and continues on any error
      def wake(self) -> None                 # an asyncio.Event so a new reply goes out without waiting
  ```
- `run_once` claims rows, groups them by conversation, and per conversation sends in order. On the first failure in a conversation it records the failed attempt and skips the rest of that conversation this round, so order is kept. A non-retryable `CloudApiError` marks the row failed at once. Task 5 adds the 24-hour rule inside `run_once`; until then every row is sent free-form.

- [ ] **Step 1: Write the failing tests** (fake Cloud API with `httpx.MockTransport`, real test database)

```python
async def test_pending_replies_are_sent_and_marked_sent(db): ...       # whatsapp_message_id stored
async def test_one_conversation_is_sent_in_order(db): ...               # 3 pending rows → posted in created order
async def test_a_failure_holds_back_the_rest_of_that_conversation(db): ...
async def test_retryable_failures_become_failed_after_three_tries(db): ...
async def test_a_4xx_fails_at_once(db): ...
async def test_stores_without_a_number_are_left_alone(db): ...          # playground stores keep their pending rows
async def test_status_messages_from_the_poller_are_sent_too(db): ...    # row with outbox_event_id
async def test_two_senders_never_send_the_same_row(db): ...             # two run_once concurrently → each row posted once
async def test_handle_with_queue_stores_pending(db): ...                # in test_service.py
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement; `uv run alembic upgrade head` against `maneeo_bot_test` (the test fixture also migrates).
- [ ] **Step 4:** Run the whole bot suite, ruff, mypy. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `feat(bot): send pending messages to WhatsApp in order`.

---

### Task 4: Webhook routes

**Files:**
- Modify: `bot/src/maneeo_bot/whatsapp/payloads.py` (inbound half), `bot/src/maneeo_bot/app.py`
- Create: `bot/src/maneeo_bot/whatsapp/routes.py`
- Test: `bot/tests/test_whatsapp_webhook.py`

**Interfaces:**
- Consumes: `BotService.handle(..., queue=True)`, `Sender.wake` (Task 3), `WhatsAppNumbers` (Task 2).
- Produces:
  ```python
  @dataclass(frozen=True)
  class InboundMessage:
      phone_number_id: str
      from_phone: str          # "+" + the "from" digits
      wamid: str
      incoming: Incoming | None   # None for a type the bot cannot read

  def parse_webhook(body: dict[str, Any]) -> list[InboundMessage]   # ignores statuses; text, button_reply, list_reply
  def signature_ok(raw: bytes, header: str | None, secret: str) -> bool   # hmac.compare_digest on "sha256=<hex>"
  def whatsapp_router(...) -> APIRouter    # GET and POST /whatsapp/webhook
  ```
- `GET /whatsapp/webhook`: `hub.mode == "subscribe"` and `hub.verify_token` equal (compare_digest) to the setting → 200 `text/plain` with `hub.challenge`; otherwise 403. 403 also when no verify token is configured.
- `POST /whatsapp/webhook`: read the raw body; a bad or missing signature, or no app secret configured → 401. Otherwise parse, answer `{"ok": true}` at once, and for each message schedule a background task that:
  - maps `phone_number_id` to a store (unknown number: log and drop);
  - for `incoming is None`: store the inbound message and queue `Text("Abhi sirf likha hua message aur buttons samajh aate hain.")`;
  - else calls `handle(store_id, from_phone, incoming with message_id=wamid, queue=True)`;
  - then calls `sender.wake()`.
  Background tasks run one at a time per customer phone (an `asyncio.Lock` per (store, phone)), so two quick messages are handled in order.
- `app.py` lifespan builds `CloudApiClient`, `WhatsAppNumbers` and `Sender` when `WHATSAPP_NUMBERS` is set, starts `sender.run_forever()` beside the poller, and closes the client on shutdown. With no numbers configured the routes still answer verify and return 503 on POST.

- [ ] **Step 1: Write the failing tests** (the app built as in `tests/test_app.py`, fake backend and fake Cloud API)

```python
async def test_verify_echoes_the_challenge(client): ...
async def test_verify_with_a_wrong_token_is_403(client): ...
async def test_a_bad_signature_is_401_and_stores_nothing(client, db): ...
async def test_a_text_message_gets_the_greeting_on_whatsapp(client, db): ...   # Cloud API received an interactive button message
async def test_a_button_reply_is_read_as_that_button(client, db): ...          # interactive.button_reply.id "order" → order prompt sent
async def test_redelivery_runs_the_graph_once(client, db): ...                 # same wamid twice → one inbound row, one reply sent
async def test_an_image_gets_the_text_only_reply(client, db): ...
async def test_status_events_are_ignored(client, db): ...
async def test_an_unknown_number_is_dropped(client, db): ...
async def test_secrets_never_reach_the_logs(client, caplog): ...
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the whole bot suite, ruff, mypy. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `feat(bot): receive WhatsApp messages through the Cloud API webhook`.

---

### Task 5: The 24-hour window

**Files:**
- Modify: `bot/src/maneeo_bot/whatsapp/sender.py`
- Test: `bot/tests/test_whatsapp_sender.py` (new cases)

**Interfaces:**
- Consumes: `last_inbound_at` (Task 3), `template_payload` (Task 2).
- In `run_once`, before a row is sent: if `last_inbound_at` is None or older than 24 hours (by the injected clock):
  - a row with `outbox_event_id` (a status message) is sent as `template_payload(phone, WHATSAPP_STATUS_TEMPLATE, WHATSAPP_TEMPLATE_LANGUAGE, <the message's text body>)` when the template is set;
  - otherwise (no template, or a non-status row) it is marked `failed` and logged `whatsapp.outside_window message_id=<id>`.
- Inside the window nothing changes.

- [ ] **Step 1: Write the failing tests**

```python
async def test_status_inside_24h_is_free_form(db): ...
async def test_status_after_30h_uses_the_template(db): ...       # payload type "template", parameter text == status text
async def test_status_after_30h_without_a_template_fails(db): ...
async def test_a_reply_outside_the_window_fails(db): ...
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the whole bot suite, ruff, mypy. Expected: PASS and clean.
- [ ] **Step 5:** Update `bot/README.md`: the WhatsApp settings, how to point a Meta app webhook at `/whatsapp/webhook` (with a tunnel when local), and that the status template must be created and approved in Meta Business Manager by the owner. Commit: `feat(bot): status messages outside 24 hours go as a template`. Then `graphify update .` from the repo root.

---

## Manual check (owner-assisted, after Task 5)

Needs: a Meta app with a WhatsApp test number, its token, app secret and verify token in `bot/.env` (never printed), a bot key for the store (`POST /api/v1/bot-keys` as the owner), the backend and bot running, and a public URL for the webhook. From a real phone: say "hi", order two items, Pickup, Confirm; accept and pack in the app; the phone receives "Order #N confirm ho gaya." and the packed message. Record each result in the PR. This also covers the end-to-end check left open by the 2026-11-04 bot plan (Task 9).
