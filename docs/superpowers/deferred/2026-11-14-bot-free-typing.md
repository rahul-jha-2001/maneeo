# Bot Free Typing (DEFERRED, do not implement)

> **DEFERRED on 2026-11-14. Do not implement, execute or follow this document.** It is
> kept only as a reference. Decision: the model reads what the customer wants to buy;
> every action with consequences (pickup or delivery, address reuse, confirm, track
> order) stays a button tap, because buttons are safe. Picking this up again needs a new
> decision from the owner and a rewrite: the word-list approach in Task 1 was judged
> unreliable (spelling variety, negation, context), so the model would read typed answers
> instead.

**Goal:** A customer can type at any step of the ordering bot, in any order, and the bot
understands it as an answer to the pending question, a cart change, or a menu request,
instead of misreading it or asking the same question again.

**Architecture:**
- The agent reads a whole **turn**, not only items. A `Turn` holds the items plus a
  `choice` (one of the options just offered), an `address`, and an `intent`.
- One graph node, `read_turn`, handles typed text from every question node. A question
  node that gets text records what it asked (`asked`) and goes to `read_turn`, which
  routes: choice → back to the asking node, items → `resolve`, intent → run it and ask
  again, nothing → ask again with a shorter prompt.
- A word list in code answers short replies ("haan", "delivery kar do") with no model
  call. The LLM is asked only when the word list has no answer, in the same single call
  that already reads items.
- The model never writes replies. Every reply is still a template from `presenters.py`.

**Tech Stack:** Python 3.13, LangGraph, pydantic, pytest. No new dependencies.

**Spec:** There is no separate spec. The design is the section below. It extends
`docs/superpowers/specs/2026-11-03-whatsapp-cart-routing-design.md`, whose rule stands:
the bot "is a bot, not a stand-in for the shopkeeper", with short fixed messages.

**Base branch:** `feat/bot-grounded-parse` (not merged to main when this was written).
Create `feat/bot-free-typing` from it.

## Design

| Customer types | Where | Today | After |
|---|---|---|---|
| "delivery kar do" | Pickup/Delivery question | read as an order message | delivery is chosen |
| "haan" / "ok" | order summary | read as an order message | order is placed |
| "nahi" | order summary | read as an order message | back to the cart |
| "kitna time lagega?" | address question | stored as the address | asked for the address again |
| "wahi" / "same" | address question | stored as the address | last address is used |
| "mera order kahan hai" | anywhere | read as an order message | open orders listed, then the pending question again |
| "2 maggi, ghar bhej do" | cart | maggi added, then Pickup/Delivery asked | maggi added, delivery already chosen |
| anything unreadable, twice | any question | same message repeated | shorter second ask, then help text |

Decisions:
- **Confirm is special.** A typed confirm places a real order, so it is accepted only
  from the word list and only when the whole message is confirm words. The model's
  `choice` is ignored at the summary.
- **Address fallback.** At the address step, text that is not a word-list hit, a question,
  an intent or (with the model) a cart change is the address. The step always completes.
- **Shop questions** (hours, delivery area) are not answered: the backend's store endpoint
  returns only id and name. Out of scope.
- **Reply language** stays Hinglish. English leftovers are changed to Hinglish. Replying
  in the customer's own language (three template sets) is out of scope.

## Global Constraints

- Work only in `bot/`. Never import `src.` (the backend). Never read or print `bot/.env`.
- Tests never call Sarvam or Anthropic. Use scripted `understand` functions as
  `tests/test_agent_typed_anytime.py` does.
- Run: `cd bot && unset PYTHONPATH VIRTUAL_ENV && BOT_DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/maneeo_bot_test uv run pytest -q`.
  Check `free -h` first.
- `uv run ruff check . && uv run ruff format --check . && uv run mypy src` clean in `bot/`.
- Existing tests keep passing unchanged, except the ones a task names.
- `AgentContext.understand` keeps its signature `(text, cart) -> list[ParsedItem]`. New
  fields on `AgentContext` are appended after the existing ones (tests pass positionally).
- A model call happens only in a node with no `interrupt` (a node re-runs from the top on
  resume, which would repeat the call).
- WhatsApp limits: button title ≤ 20 characters, ≤ 3 buttons.
- Prompt examples must differ from every message in `tests/agent_eval/`.
- Commit after each task. After the last task run `graphify update .` from the repo root.

## Review Focus

1. **"haan aur 2 maggi" at the summary:** must not place the order. It is a cart change
   (Task 1 test `test_confirm_needs_the_whole_message`, Task 2 test).
2. **"2 maggi bhej do" at Pickup/Delivery:** "bhej do" is an order word here, not a
   delivery choice. Maggi is added (Task 1 and Task 2 tests).
3. **A real address that looks like an item** ("B-12, Sector 5", "gali 3 makan 14"):
   stored as the address, never parsed into the cart (Task 2 test).
4. **The model returns a choice that was not offered, or an address not in the message:**
   dropped (Task 3 tests).
5. **The model is down:** word-list answers still work; other text behaves as it does
   today (Task 3 test `test_turn_falls_back_when_the_model_fails`).

---

## File structure

| File | Responsibility |
|---|---|
| `bot/src/maneeo_bot/agent/turn.py` (new) | `Pending`, `Turn`, the word list `read_words` |
| `bot/src/maneeo_bot/agent/graph.py` | `read_turn` node, `asked` / `attempts` / `prefill` state, question nodes use it |
| `bot/src/maneeo_bot/agent/presenters.py` | reprompt variants, Hinglish copy |
| `bot/src/maneeo_bot/agent/llm_understand.py`, `prompts.py` | the model reads the pending question; `LlmUnderstander.turn` |
| `bot/src/maneeo_bot/service.py` | passes `understand_turn`, records the turn in the parse trace |
| `bot/tests/test_agent_turn.py` (new) | word list |
| `bot/tests/test_agent_free_typing.py` (new) | graph behaviour |
| `bot/tests/agent_eval/turn_cases.py` (new) | eval cases for the model |

---

### Task 1: `Turn`, `Pending` and the word list

**Files:**
- Create: `bot/src/maneeo_bot/agent/turn.py`
- Test: `bot/tests/test_agent_turn.py`

**Interfaces:**
- Produces:
  ```python
  PendingKind = Literal["menu", "cart", "fulfilment", "address", "confirm"]
  Intent = Literal["track_order", "past_orders", "start_over"]

  @dataclass(frozen=True)
  class Pending:
      kind: PendingKind
      options: tuple[str, ...]  # the button ids offered, e.g. ("pickup", "delivery")

  @dataclass(frozen=True)
  class Turn:
      items: tuple[ParsedItem, ...] = ()
      choice: str | None = None    # always one of Pending.options
      address: str | None = None
      intent: Intent | None = None

  def read_words(text: str, pending: Pending | None) -> Turn
  ```
- `read_words` uses `grounding.tokens(text)`. A word-list answer needs **every** token to
  be in that answer's words or in the fillers, at least one token to be an answer word
  (fillers alone answer nothing), and at most 5 tokens. Otherwise it returns an empty
  `Turn()`.
- Words (multi-word entries match as consecutive tokens):

  | Answer | Words |
  |---|---|
  | `pickup` | pickup, pick up, khud, le jaunga, le lunga, dukaan se, shop se |
  | `delivery` | delivery, deliver, ghar, home, bhej do, bhijwa do |
  | `confirm` | haan, han, ha, yes, ok, okay, theek, thik, theek hai, confirm, done, sahi, हाँ, हां, ठीक, ठीक है |
  | `change` | nahi, nahin, no, change, badlo, badalna, ruko, नहीं |
  | `same_address` | same, wahi, wohi, pichla, purana, same address |
  | `place_order` | place order, order kar do, order karo, bas, bas itna |
  | `add_more` | aur, kuch aur, aur chahiye |
  | intent `track_order` | track, track order, status, order kahan hai, mera order kahan hai, kab aayega |
  | intent `past_orders` | past orders, purane order, pichle order |
  | intent `start_over` | start over, naya order, shuru se, cancel karo |

  Fillers: kar, do, de, dena, dijiye, please, pe, par, hi, ji, bhaiya, wala, wali, hai.
- A choice is returned only when it is in `pending.options`. Intents are returned for any
  `pending`, including `None`.

- [ ] **Step 1: Write the failing tests**

```python
FULFIL = Pending("fulfilment", ("pickup", "delivery"))
CONFIRM = Pending("confirm", ("confirm", "change"))
ADDRESS = Pending("address", ("same_address",))

@pytest.mark.parametrize(("text", "pending", "choice"), [
    ("delivery kar do", FULFIL, "delivery"),
    ("ghar pe", FULFIL, "delivery"),
    ("khud le jaunga", FULFIL, "pickup"),
    ("haan", CONFIRM, "confirm"),
    ("theek hai ji", CONFIRM, "confirm"),
    ("हाँ", CONFIRM, "confirm"),
    ("nahi", CONFIRM, "change"),
    ("wahi", ADDRESS, "same_address"),
])
def test_short_answers_are_read(text, pending, choice):
    assert read_words(text, pending).choice == choice

def test_confirm_needs_the_whole_message():
    assert read_words("haan aur 2 maggi", CONFIRM) == Turn()

def test_order_words_are_not_a_delivery_choice():
    assert read_words("2 maggi bhej do", FULFIL) == Turn()

def test_a_choice_that_was_not_offered_is_not_returned():
    assert read_words("haan", FULFIL) == Turn()
    assert read_words("delivery", None) == Turn()

def test_menu_requests_are_read_anywhere():
    assert read_words("mera order kahan hai", FULFIL).intent == "track_order"
    assert read_words("purane order", None).intent == "past_orders"

def test_fillers_alone_answer_nothing():
    assert read_words("ji hai", CONFIRM) == Turn()

def test_long_messages_are_left_to_the_parser():
    assert read_words("haan ji theek hai kar do please bhaiya", CONFIRM) == Turn()
```

- [ ] **Step 2:** Run `uv run pytest -q tests/test_agent_turn.py`. Expected: FAIL (no module `maneeo_bot.agent.turn`).
- [ ] **Step 3:** Implement `turn.py`.
- [ ] **Step 4:** Run the whole bot suite, ruff and mypy. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `feat(bot): read short typed answers with a word list`.

---

### Task 2: `read_turn` node and question nodes that use it

**Files:**
- Modify: `bot/src/maneeo_bot/agent/graph.py` (`greet`, `show_cart`, `fulfilment`, `address`, `confirm`, `read_items`, `build_graph`; remove `_typed_cart_change`), `bot/src/maneeo_bot/agent/runner.py` (`_FRESH`)
- Test: `bot/tests/test_agent_free_typing.py`

**Interfaces:**
- Consumes: `Pending`, `Turn`, `read_words` (Task 1).
- `AgentContext` gains, after `conversation_id`:
  ```python
  understand_turn: Callable[[str, list[dict[str, Any]], Pending | None], Awaitable[Turn]] | None = None
  ```
- `AgentState` gains:
  - `asked: dict[str, Any] | None`: `{"node": str, "kind": str, "options": list[str]}`, the question that was open when text was typed.
  - `attempts: int`: unreadable replies in a row at the current question.
- `_FRESH` resets `asked` to `None` and `attempts` to `0`.
- New helper: `_to_read_turn(text: str, node: str, pending: Pending) -> Command[Any]`
  sets `pending_text` and `asked`, goes to `read_turn`.
- New helper: `_first_reply(state) -> Incoming | None` returns
  `Incoming("reply", id=state["pending_reply"])` when `pending_reply` is set. Every
  question node (`greet`, `show_cart`, `fulfilment`, `address`, `confirm`) starts with
  `reply = _first_reply(state) or _ask(...)` and clears `pending_reply` in every
  `Command` it returns.
- New node `read_turn` (async, no interrupt), registered in `build_graph`:
  1. `turn = read_words(text, pending)`.
  2. If that is empty and `ctx.understand_turn` is set: `turn = await ctx.understand_turn(text, cart, pending)`. `NotUnderstood` is handled as in `read_items`.
  3. If still empty and `pending.kind != "address"`: `turn = Turn(items=tuple(await ctx.understand(text, cart)))`.
  4. Route, first match wins:

     | Turn | Goes to |
     |---|---|
     | `intent == "track_order"` / `"past_orders"` | order list in `out` (same code as `greet`; `_BACKEND_DOWN` on failure), then `asked["node"]` |
     | `intent == "start_over"` | cart, queue and `last_line` cleared, `greet` |
     | `choice` set, and (`pending.kind != "confirm"` or it came from `read_words`) | `asked["node"]` with `pending_reply = choice`, `attempts = 0` |
     | `pending.kind == "address"` and `turn.address` | `summary` with `address = turn.address` |
     | `items` non-empty | `resolve` with the queue, as `read_items` does today |
     | `pending.kind == "address"` and `is_question(text)` | `out = ["Pehle delivery address bhejiye."]`, `address` |
     | `pending.kind == "address"` | `summary` with `address = text.strip()` when 1–500 characters, else `address` |
     | nothing | `attempts + 1`, `asked["node"]` |
- The `address` node offers `same_address` in `Pending.options` only when
  `last_delivery_address` is set, so "wahi" with no earlier address is not a choice.
- `read_items` keeps its current job for `ask_items` and the interrupted-question path.
  `show_cart`, `fulfilment`, `confirm`, `address` and `greet` send typed text through
  `_to_read_turn` instead. `greet` keeps today's result for small talk (the greeting
  again) and for an order typed at the menu (the order starts).

- [ ] **Step 1: Write the failing tests** (the `Chat` helper and `SCRIPT` pattern from
  `tests/test_agent_typed_anytime.py`; `SCRIPT` returns `[]` for the short answers so the
  word list is what answers them)

```python
async def test_typed_delivery_chooses_delivery():
    # cart with parle-g → place_order → say "delivery kar do" → the address question

async def test_typed_haan_at_the_summary_places_the_order():
    # ... pickup → say "haan" → "Order #1 placed. Shop confirm karegi."; one call to the api

async def test_haan_with_an_item_does_not_place_the_order():
    # at the summary say "haan aur 2 maggi" (SCRIPT: maggi x2) → cart view with Maggi; api.calls == []

async def test_typed_nahi_at_the_summary_goes_back_to_the_cart():

async def test_an_order_typed_at_pickup_or_delivery_is_still_a_cart_change():
    # "2 maggi bhej do" (SCRIPT: maggi x2) → cart view with Maggi, not the address question

async def test_a_question_at_the_address_step_is_not_stored_as_the_address():
    # delivery → say "kitna time lagega?" → "Pehle delivery address bhejiye." and the address question

async def test_an_address_that_looks_like_an_item_is_the_address():
    # delivery → say "B-12, Sector 5" → summary contains "Delivery: B-12, Sector 5"

async def test_wahi_uses_the_last_address():
    # last_delivery_address "Flat 2" → say "wahi" → summary contains "Flat 2"

async def test_wahi_without_a_last_address_is_not_a_choice():
    # no last address → say "wahi" → stored as the address text (the fallback), no crash

async def test_track_order_typed_mid_checkout_lists_orders_then_asks_again():
    # api.open_orders = [#3 placed]; at Pickup/Delivery say "mera order kahan hai"
    # → reply has "#3 · Shop confirm karegi" and ends with the Pickup/Delivery buttons

async def test_naya_order_empties_the_cart_and_shows_the_menu():
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the whole bot suite, ruff and mypy. `tests/test_agent_typed_anytime.py` and `tests/test_agent_order_step.py` must pass unchanged. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `feat(bot): typed answers work at every question`.

---

### Task 3: The model reads the pending question

**Files:**
- Modify: `bot/src/maneeo_bot/agent/llm_understand.py`, `bot/src/maneeo_bot/agent/prompts.py`, `bot/src/maneeo_bot/service.py`
- Create: `bot/tests/agent_eval/turn_cases.py`
- Test: `bot/tests/test_agent_llm_understand.py` (new cases), `bot/tests/test_agent_eval_cases.py` (new cases), `bot/tests/test_service.py` (new case)

**Interfaces:**
- Consumes: `Pending`, `Turn` (Task 1); `AgentContext.understand_turn` (Task 2).
- `LlmOrder` gains three flat, optional fields: `choice: str | None = None`,
  `address: str | None = None`, `intent: Intent | None = None`.
- The model's input JSON gains `"pending": {"kind": ..., "options": [...]}` when a
  question is open. `ORDER_PARSE_SYSTEM` gains a `PENDING QUESTION` section: `choice` is
  one of `options` copied exactly, or null; `address` is the customer's address copied
  exactly from the message, only when `kind` is `address`; `intent` is one of
  `track_order`, `past_orders`, `start_over`, or null; a message can answer the question
  and change the cart at once.
- Produces:
  ```python
  async def turn(self, text, cart=None, pending: Pending | None = None,
                 catalogue=None, trace=None) -> Turn   # on LlmUnderstander
  ```
  `__call__` keeps its signature and returns `list(turn.items)`.
- Checks in code, after the model answers:
  - `choice` kept only when it is in `pending.options` and `pending.kind != "confirm"`.
  - `address` kept only when `pending.kind == "address"` and its tokens appear, in order, in the message's tokens.
  - `intent` kept only when the message has no items.
- On a model failure `turn` returns `Turn(items=...)` from today's fallback path
  (`NotUnderstood` rules unchanged).
- `BotService` passes `understand_turn` in `AgentContext` when its understander is an
  `LlmUnderstander`. The parse trace records `pending`, `choice`, `address` and `intent`.
- `tests/agent_eval/turn_cases.py`: `TURN_CASES: list[tuple[str, tuple[str, ...], str, dict[str, object]]]`
  as `(pending kind, options, message, expected)`, at least 8 cases per pending kind
  across Hinglish, Devanagari and English. `scripts/eval_agent_parse.py` gains `--turns`
  to run them against the real model (manual, never in pytest).

- [ ] **Step 1: Write the failing tests** (a fake `StructuredModel` returning a fixed dict, as the existing tests in `test_agent_llm_understand.py` do)

```python
async def test_choice_must_be_one_that_was_offered():
    # model says choice "express"; pending options (pickup, delivery) → turn.choice is None

async def test_the_model_cannot_confirm_an_order():
    # pending confirm; model says choice "confirm" → turn.choice is None

async def test_address_must_be_in_the_message():
    # message "flat 2 green park"; model says address "Flat 2, Green Park, Delhi 110016" → None
    # model says address "flat 2 green park" → kept

async def test_an_answer_and_a_cart_change_in_one_message():
    # model: items [maggi x2], choice "delivery" → both in the Turn

async def test_turn_falls_back_when_the_model_fails():
    # model raises TimeoutError; text "2 maggi" → Turn(items=(maggi x2,)), choice None

def test_turn_cases_are_well_formed():           # in test_agent_eval_cases.py
def test_prompt_examples_are_not_turn_cases():   # in test_agent_eval_cases.py

async def test_the_parse_trace_records_the_pending_question(db):   # in test_service.py
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the whole bot suite, ruff and mypy. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `feat(bot): the model reads answers to the pending question`.

---

### Task 4: Answers given early are not asked again

**Files:**
- Modify: `bot/src/maneeo_bot/agent/graph.py` (`read_turn`, `read_items`, `fulfilment`, `address`), `bot/src/maneeo_bot/agent/runner.py` (`_FRESH`)
- Test: `bot/tests/test_agent_free_typing.py` (new cases)

**Interfaces:**
- Consumes: `Turn`, `read_turn` (Tasks 1–3).
- `AgentState` gains `prefill: dict[str, str]` with optional keys `fulfilment` and
  `address`. `_FRESH` resets it to `{}`.
- When a turn has items **and** a `choice` of `pickup` / `delivery` (or an `address`),
  `read_turn` stores them in `prefill` and goes to `resolve`.
- `fulfilment` uses `prefill["fulfilment"]` instead of asking, and `address` uses
  `prefill["address"]` instead of asking. Each removes the key it used.
- `show_cart` still shows the cart and waits for Place order: prefill skips questions, it
  never places an order.
- `read_items` (the `ask_items` path) calls `understand_turn` with `pending=None` when it
  is set, so "2 maggi, ghar bhej do" as an opening order message also prefills.

- [ ] **Step 1: Write the failing tests** (scripted `understand_turn` on the `Chat` helper)

```python
async def test_delivery_said_with_the_order_skips_the_question():
    # understand_turn: "2 maggi, ghar bhej do" → Turn(items=(maggi x2,), choice="delivery")
    # → cart view; tap place_order → the address question, not Pickup/Delivery

async def test_an_address_said_with_the_order_skips_both_questions():
    # Turn(items, choice="delivery", address="Flat 2") → place_order → summary with "Delivery: Flat 2"

async def test_prefill_does_not_survive_a_new_conversation():
    # prefill set, order placed; next "hi" → order → place_order → Pickup/Delivery is asked
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the whole bot suite, ruff and mypy. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `feat(bot): do not ask what the customer already said`.

---

### Task 5: Reprompts that do not repeat, and one language

**Files:**
- Modify: `bot/src/maneeo_bot/agent/presenters.py`, `bot/src/maneeo_bot/agent/graph.py`
- Test: `bot/tests/test_agent_free_typing.py` (new cases); update the tests that assert the English strings below

**Interfaces:**
- Consumes: `AgentState.attempts` (Task 2).
- `presenters.reprompt(msg: Outgoing, attempts: int, hint: str) -> Outgoing`:
  - `attempts == 0`: `msg` unchanged.
  - `attempts == 1`: same buttons, body `f"Samajh nahi aaya. {hint}"`.
  - `attempts >= 2`: same buttons, body `f"{hint}\nNeeche ke button dabaiye, ya shop ko call kijiye."`.
- Hints: fulfilment `"Pickup ya delivery?"`, confirm `"Order confirm karein?"`, cart
  `"Order place karein ya kuch aur chahiye?"`, address `"Delivery address bhejiye."`.
- `attempts` is reset to `0` whenever a question gets a usable answer or the customer
  moves to another node.
- English copy becomes Hinglish (exact strings):

  | Now | After |
  |---|---|
  | `What would you like to order? Send items one by one or all at once.` | `Kya order karna hai? Ek ek karke ya ek saath bhejiye.` |
  | `Please tell me what you'd like, for example “2 kg rice, 1 litre oil”.` | `Kya chahiye bataiye, jaise “2 kg chawal, 1 litre tel”.` |
  | `Please type the items you'd like.` | `Jo chahiye woh type kijiye.` |
  | `That's coming soon. For now you can place a new order.` | `Ye abhi available nahi hai. Aap naya order kar sakte hain.` |
  | `Hello {name}! Let me check your list.` | `Hello {name}! Aapki list dekh raha hoon.` |

  Change other English customer copy found in `graph.py` and `presenters.py` the same way,
  and list each one in the commit message. The greeting ("Hello, this is {store}. Aap kya
  order karna chahenge?") stays.

- [ ] **Step 1: Write the failing tests**

```python
async def test_second_ask_is_shorter_and_third_points_to_the_buttons():
    # at Pickup/Delivery say "kaise ho" twice (SCRIPT: [])
    # 1st reply body == "Samajh nahi aaya. Pickup ya delivery?"
    # 2nd reply body contains "Neeche ke button dabaiye"; both still have pickup/delivery buttons

async def test_attempts_reset_after_a_good_answer():
    # one bad reply, then "delivery", then one bad reply at the address step → address hint without "Neeche ke button"

def test_no_english_prompts_are_left():
    # the five "Now" strings above are not in graph.py or presenters.py source
```

- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement, and update the existing tests that assert the old strings.
- [ ] **Step 4:** Run the whole bot suite, ruff and mypy. Expected: PASS and clean.
- [ ] **Step 5:** Commit: `feat(bot): shorter reprompts and Hinglish everywhere`. Then run `graphify update .` from the repo root.

---

## After the plan

- Run `uv run python scripts/eval_agent_parse.py --turns` once against the real model
  (needs a key; costs money) and record the score in `bot/README.md`.
- Use the stored parse traces to find real messages typed at button steps, and add the
  ones the bot misreads to `tests/agent_eval/turn_cases.py`.
- Not built here: answering shop questions (needs store hours and delivery area from the
  backend), replying in the customer's own language, reorder ("same as last time"), voice
  notes and photos of lists.
