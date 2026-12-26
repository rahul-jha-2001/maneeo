# WhatsApp Cart Actions and Cart-Aware Parser Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Customers build and edit a cart in free text (add, set, increase, decrease, remove) with exact amounts, a cart view after every change, and a Place order button.

**Architecture:** Amount arithmetic moves into two pure modules (`amounts.py` for sizes and unit fitting, `cart.py` for cart lines and changes), reusing the billing pricing rule. The Sarvam parser gains an `action` and a cart `line` per item and receives the current cart. The LangGraph flow applies parsed actions through those modules and asks deterministic questions (size, amount, which line, duplicate add) without model calls inside question loops.

**Tech Stack:** Python 3.13, LangGraph, langchain-sarvam (`sarvam-105b-conversations`), Pydantic, pytest + pytest-asyncio, ruff, mypy strict.

**Spec:** `docs/superpowers/specs/2026-11-03-whatsapp-cart-routing-design.md`. The routing gate (Laya, ONNX, veto, router data) is a separate plan that builds on this one. The "Hi" chat starter is set up on the WhatsApp business number, so it is outside this backend plan; it belongs with the WhatsApp integration, which is not built yet.

## Global Constraints

- Run backend commands from `backend/` with `unset PYTHONPATH` (a system ROS path breaks pytest). Tests: `DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test .venv/bin/pytest <path> -q`. If the database is down: `docker compose up -d --wait postgres`.
- Lint and types must stay clean: `.venv/bin/ruff check src/agent tests/test_agent_*.py tests/agent_eval scripts` and `.venv/bin/mypy src/agent` (strict).
- LangGraph re-runs a node from the top on every resume: model calls (`ctx.understand`) only in nodes without `interrupt()` (the `start` and `read_items` pattern). Question loops stay deterministic.
- Graph state stays JSON-only (dicts, lists, str, int, None).
- The model decides meaning; code does arithmetic. Quantities come only from grounded numbers the customer wrote; never an assumed 1.
- Prices use `src.shared.money.price_for_base_quantity` (integer paise, half-up), the same rule as billing.
- Fixed (pack) options take whole packs only, as `src.billing.draft_commands._require_whole_packs` enforces.
- Prompt examples must not copy or closely resemble any message in `tests/agent_eval/cases.py`, `gold_cases.py` or the new `cart_cases.py`; the overlap test enforces exact copies.
- Bot replies are short and bot-like; the opening wording is the user's: "Hello, this is {store name}. Aap kya order karna chahenge?".
- After code changes run `graphify update .` from the repo root.

## Review Focus

1. A customer types a new item ("1 kg aloo bhi") while the bot waits on a size question: the new item is added after, and the size question is asked again (test in Task 7).
2. An amount in a unit that does not fit the product ("2 litre atta", "500 g maggi" on a pieces product): the bot asks; it never converts silently (test in Task 1).
3. A decrease larger than the line ("chawal 2 kg kam" on a 1 kg line): the line is removed, never negative (test in Task 2).
4. Sarvam fails on "maggi hata do": the cart is unchanged and the bot replies "Samajh nahi aaya, phir se bhejiye" (tests in Tasks 3 and 6).
5. A Devanagari amount typed in answer to "Kitna?" ("आधा किलो", "२ पैकेट"): it is read correctly (test in Task 1).

---

### Task 1: Sizes on the catalogue view and amount fitting

**Files:**
- Modify: `store/backend/src/agent/catalog_view.py`
- Create: `store/backend/src/agent/amounts.py`
- Modify: `store/backend/scripts/agent_playground/catalogue.json`, `store/backend/scripts/agent_playground/__main__.py` (load the new fields)
- Test: `store/backend/tests/test_agent_amounts.py`

**Interfaces:**
- Produces:
  - `OptionView` gains `kind: Literal["fixed", "measured"] = "fixed"`, `base_units_per_input_unit: int = 1`, `priced_base_quantity: int = 1` (defaults keep existing tests valid).
  - `ProductView` gains `base_unit: Literal["piece", "gram", "millilitre"] = "piece"`.
  - `Amount(value: Decimal, unit: Literal["kg", "g", "l", "ml", "pc"] | None)` (frozen dataclass).
  - `Fit(option: OptionView, base_quantity: int)` and `FitChoice(reason: str, choices: tuple[Fit, ...])` (frozen dataclasses).
  - `fit_amount(product: ProductView, amount: Amount, option: OptionView | None = None) -> Fit | FitChoice | None`
  - `describe(option: OptionView, base_unit: str, base_quantity: int) -> str`
  - `read_amount(text: str) -> Amount | None`

- [ ] **Step 1: Write the failing tests**

```python
RICE = ProductView(uuid4(), "Basmati Rice", True, (
    OptionView(uuid4(), "1 kg", 9000, "fixed", 1000, 1000),
    OptionView(uuid4(), "5 kg", 42000, "fixed", 5000, 5000)), base_unit="gram")
LOOSE_SUGAR = ProductView(uuid4(), "Sugar", True, (
    OptionView(uuid4(), "per kg", 4500, "measured", 1000, 1000),), base_unit="gram")
MAGGI = ProductView(uuid4(), "Maggi", True, (
    OptionView(uuid4(), "1 packet", 1400, "fixed", 1, 1),), base_unit="piece")

def test_measured_takes_the_exact_amount():
    assert fit_amount(LOOSE_SUGAR, Amount(Decimal(700), "g")) == Fit(LOOSE_SUGAR.options[0], 700)

def test_weight_that_is_whole_packs_picks_that_many():
    assert fit_amount(RICE, Amount(Decimal(2), "kg")) == Fit(RICE.options[0], 2000)

def test_exact_single_pack_is_preferred():
    assert fit_amount(RICE, Amount(Decimal(5), "kg")) == Fit(RICE.options[1], 5000)

def test_weight_that_does_not_fit_offers_floor_and_ceil_of_smallest_pack():
    choice = fit_amount(RICE, Amount(Decimal(700), "g"))
    assert isinstance(choice, FitChoice)
    assert [c.base_quantity for c in choice.choices] == [1000]  # floor is 0 packs, so only ceil

def test_unit_that_does_not_fit_the_product_asks():
    assert isinstance(fit_amount(RICE, Amount(Decimal(2), "l")), FitChoice)
    assert isinstance(fit_amount(MAGGI, Amount(Decimal(500), "g")), FitChoice)

def test_count_with_several_pack_sizes_needs_the_size_question():
    assert fit_amount(RICE, Amount(Decimal(2), None)) is None
    assert fit_amount(RICE, Amount(Decimal(2), "pc"), RICE.options[0]) == Fit(RICE.options[0], 2000)

def test_count_with_one_pack_size_is_that_many_packs():
    assert fit_amount(MAGGI, Amount(Decimal(3), None)) == Fit(MAGGI.options[0], 3)

def test_describe():
    assert describe(RICE.options[0], "gram", 2000) == "2 × 1 kg"
    assert describe(LOOSE_SUGAR.options[0], "gram", 1500) == "1.5 kg"
    assert describe(LOOSE_SUGAR.options[0], "gram", 700) == "700 g"

@pytest.mark.parametrize(("text", "expected"), [
    ("2 kg", Amount(Decimal(2), "kg")), ("aadha kilo", Amount(Decimal("0.5"), "kg")),
    ("आधा किलो", Amount(Decimal("0.5"), "kg")), ("२ पैकेट", Amount(Decimal(2), "pc")),
    ("3", Amount(Decimal(3), None)), ("paune do kilo", Amount(Decimal("1.75"), "kg")),
])
def test_read_amount(text, expected):
    assert read_amount(text) == expected

def test_read_amount_rejects_text_without_one_clear_amount():
    assert read_amount("pata nahi") is None
    assert read_amount("2 ya 3 kilo") is None
```

- [ ] **Step 2: Run to verify failure**

Run: `.venv/bin/pytest tests/test_agent_amounts.py -q`
Expected: FAIL, `ModuleNotFoundError: src.agent.amounts`

- [ ] **Step 3: Add the fields and implement `src/agent/amounts.py`**

Rules for `fit_amount`:
- Units: kg→×1000 and g→×1 need `base_unit == "gram"`; l→×1000 and ml→×1 need `"millilitre"`. A weight or volume on a different base unit returns `FitChoice(reason="unit", choices=())`.
- A weight or volume amount `B` (base units): use the first `measured` option if there is one: `Fit(opt, B)`. Otherwise, over the `fixed` options, prefer one whose size (`base_units_per_input_unit`) equals `B`, then the largest size that divides `B`. If none divides, return `FitChoice(reason="no_pack", choices=...)` with floor and ceil counts of the smallest pack (drop a floor of 0).
- A count (unit `pc` or `None`): with `option` given, `Fit(option, count × size)`. Otherwise, with exactly one fixed option, use it. With several, return `None` (the size question). A fractional count returns `FitChoice(reason="no_pack", ...)`.
- `read_amount` reuses `grounding.tokens`, `grounding._quantities` and `grounding._UNIT_WORDS`. It needs exactly one candidate quantity and at most one unit; anything else is `None`.
- Playground: add `kind`, `size` (base units) and `base_unit` to every `catalogue.json` entry (loose sugar, onion, potato and tomato as `measured` per kg; the rest `fixed`), and pass them through in `load_catalogue`.

- [ ] **Step 4: Run to verify pass**

Run: `.venv/bin/pytest tests/test_agent_amounts.py tests/test_agent_*.py -q -k "not real_model"`
Expected: all PASS, with existing tests unchanged.

- [ ] **Step 5: Commit**

```bash
git add src/agent/catalog_view.py src/agent/amounts.py tests/test_agent_amounts.py scripts/agent_playground
git commit -m "feat(agent): catalogue sizes and exact amount fitting"
```

### Task 2: Cart lines and cart changes

**Files:**
- Create: `store/backend/src/agent/cart.py`
- Modify: `store/backend/src/agent/presenters.py` (add `cart_view`, remove `basket_review` in Task 4)
- Test: `store/backend/tests/test_agent_cart.py`

**Interfaces:**
- Consumes: `OptionView`, `ProductView`, `Fit`, `describe` (Task 1).
- Produces:
  - `CartLine` (frozen dataclass): `line: int, product_id: str, option_id: str, name: str, option_label: str, kind: str, base_unit: str, size: int, price_paise: int, priced_base_quantity: int, base_quantity: int`, plus `to_dict()` and `CartLine.from_dict(d)`.
  - `add_line(cart: list[CartLine], product: ProductView, fit: Fit) -> tuple[list[CartLine], int]` (the new line number is max+1, starting at 1)
  - `set_quantity(cart, line: int, base_quantity: int) -> list[CartLine]`
  - `change_quantity(cart, line: int, delta: int) -> list[CartLine]` (0 or less removes the line)
  - `remove_line(cart, line: int) -> list[CartLine]`
  - `lines_for(cart, product_id: str) -> list[CartLine]`
  - `line_total(line: CartLine) -> int` (paise)
  - `for_parser(cart, last: int | None) -> list[dict[str, object]]` → `[{"line", "name", "option", "amount", "last"}]`, where `amount` is `describe(...)` text
  - presenter `cart_view(cart: list[CartLine], last: int | None) -> Buttons`, with buttons `place_order` "Place order" and `add_more` "Kuch aur"

- [ ] **Step 1: Write the failing tests**

```python
def test_add_numbers_lines_from_one(): ...  # two adds -> lines 1, 2
def test_increase_and_decrease_keep_base_units():
    cart, n = add_line([], RICE_LOOSE, Fit(loose_opt, 1000))
    cart = change_quantity(cart, n, 500)
    assert cart[0].base_quantity == 1500
def test_decrease_to_zero_or_below_removes_the_line():
    cart, n = add_line([], RICE_LOOSE, Fit(loose_opt, 1000))
    assert change_quantity(cart, n, -2000) == []
def test_set_replaces_the_amount(): ...  # set_quantity(cart, n, 2000) -> 2000
def test_line_total_uses_billing_rounding():
    line = CartLine(1, "p", "o", "Sugar", "per kg", "measured", "gram", 1000, 4500, 1000, 333)
    assert line_total(line) == price_for_base_quantity(base_quantity=333, price_paise=4500, priced_base_quantity=1000)
def test_dict_round_trip(): ...  # CartLine.from_dict(l.to_dict()) == l
def test_for_parser_marks_the_last_line():
    assert [d["last"] for d in for_parser(cart, last=2)] == [False, True]
def test_cart_view_shows_numbered_lines_total_and_place_order():
    view = cart_view(cart, last=None)
    assert "1." in view.body and "Total" in view.body
    assert [b.id for b in view.buttons] == ["place_order", "add_more"]
def test_empty_cart_view_has_no_place_order():
    assert all(b.id != "place_order" for b in cart_view([], None).buttons)
```

- [ ] **Step 2: Run to verify failure**

Run: `.venv/bin/pytest tests/test_agent_cart.py -q`
Expected: FAIL, `ModuleNotFoundError: src.agent.cart`

- [ ] **Step 3: Implement `src/agent/cart.py` and `presenters.cart_view`**

Functions return new lists, never mutating their input. A change to a line number that doesn't exist raises `KeyError`, since callers validate first. A fixed line's `base_quantity` always stays a multiple of `size`; callers fit amounts through Task 1 before calling.

- [ ] **Step 4: Run to verify pass**

Run: `.venv/bin/pytest tests/test_agent_cart.py -q`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add src/agent/cart.py src/agent/presenters.py tests/test_agent_cart.py
git commit -m "feat(agent): cart lines with exact base-unit changes"
```

### Task 3: Parser actions, cart input and the safe fallback

**Files:**
- Modify: `store/backend/src/agent/parser.py` (`ParsedItem`), `store/backend/src/agent/llm_understand.py`, `store/backend/src/agent/prompts.py`, `store/backend/src/agent/graph.py` (`AgentContext.understand` type, `_plain_understand`)
- Modify: `store/backend/scripts/agent_playground/__main__.py`, `store/backend/scripts/eval_agent_parse.py` (new call signature)
- Test: `store/backend/tests/test_agent_llm_understand.py`

**Interfaces:**
- Consumes: `cart.for_parser` output shape (Task 2).
- Produces:
  - `ParsedItem(text, quantity, unit, action: Literal["add", "set", "increase", "decrease", "remove"] = "add", line: int | None = None)`
  - `LlmItem` gains `action` (the same Literal, default `"add"`) and `line: int | None = None`.
  - `LlmUnderstander.__call__(self, text: str, cart: list[dict[str, object]] | None = None) -> list[ParsedItem]`
  - `class NotUnderstood(Exception)` in `llm_understand.py`
  - `AgentContext.understand: Callable[[str, list[dict[str, Any]]], Awaitable[list[ParsedItem]]]`

- [ ] **Step 1: Write the failing tests** (FakeModel style, as in the existing file)

```python
async def test_actions_and_lines_pass_through():
    model = FakeModel(LlmOrder(items=[
        LlmItem(said="maggi hata do", action="remove", line=2, name="maggi"),
        LlmItem(said="chawal 2 kg", action="set", line=1, name="rice", quantity=2, unit="kg")]))
    items = await LlmUnderstander(model)("maggi hata do aur chawal 2 kg kar do", CART)
    assert [(i.action, i.line, i.quantity) for i in items] == [("remove", 2, None), ("set", 1, Decimal(2))]

async def test_remove_never_carries_an_amount():
    model = FakeModel(LlmOrder(items=[LlmItem(said="2 kg chawal hata do", action="remove", line=1, name="rice", quantity=2, unit="kg")]))
    [item] = await LlmUnderstander(model)("2 kg chawal hata do", CART)
    assert (item.quantity, item.unit) == (None, None)

async def test_cart_is_sent_but_only_the_message_is_grounded():
    model = FakeModel(LlmOrder(items=[LlmItem(said="basmati rice", name="basmati rice")]))
    assert await LlmUnderstander(model)("ek maggi aur", CART) == []  # cart words are not in the message
    assert "Basmati Rice" in str(model.calls[0][1])

async def test_failure_on_a_change_message_raises_not_understood():
    with pytest.raises(NotUnderstood):
        await LlmUnderstander(FakeModel(TimeoutError()))("maggi hata do", CART)

async def test_failure_on_a_plain_add_still_falls_back():
    items = await LlmUnderstander(FakeModel(TimeoutError()))("2 kg rice", CART)
    assert [(i.text, i.action) for i in items] == [("rice", "add")]
```

- [ ] **Step 2: Run to verify failure**

Run: `.venv/bin/pytest tests/test_agent_llm_understand.py -q -k "not real_model"`
Expected: FAIL on the new tests (unexpected keyword `action`, missing `NotUnderstood`).

- [ ] **Step 3: Implement**

- The human message becomes `json.dumps({"cart": cart or [], "message": text}, ensure_ascii=False)`. Pasted-data removal and grounding still use `text` only.
- Remove items: force `quantity` and `unit` to `None` after grounding.
- `_CHANGE_WORDS` = `{"hata", "hatao", "hatado", "kam", "remove", "delete", "cancel", "set", "karo", "kardo", "nahi", "mat"}` plus Devanagari `{"हटा", "हटाओ", "कम", "नहीं"}`. On model failure, if `tokens(text)` meets `_CHANGE_WORDS`, raise `NotUnderstood`; otherwise use the existing plain fallback.
- Prompt (`prompts.py`): add a CART section describing the input (`cart` lines with `line`, `name`, `option`, `amount`, `last`) and an ACTIONS section with the five actions, "line is required for set / increase / decrease / remove and null for add", "isko / iska / ye wala / ek aur mean the line marked last", and "aur means more only when that product is already in the cart". Add examples for every action, a mixed message, and both senses of "aur", all with a cart input. Reword "says not to send it" so that it emits `remove`, not omission.
- Update `_plain_understand(text, cart)`, the playground's `understand_and_record` and `eval_agent_parse` to the new call (pass `[]` where there is no cart).

- [ ] **Step 4: Run to verify pass**

Run: `.venv/bin/pytest tests/test_agent_*.py -q -k "not real_model"`
Expected: PASS (the prompt-example overlap test included).

- [ ] **Step 5: Commit**

```bash
git add src/agent/parser.py src/agent/llm_understand.py src/agent/prompts.py src/agent/graph.py scripts tests/test_agent_llm_understand.py
git commit -m "feat(agent): cart-aware parser with actions and safe fallback"
```

### Task 4: Adding with exact amounts and the cart view

**Files:**
- Modify: `store/backend/src/agent/graph.py`, `store/backend/src/agent/presenters.py` (opening wording; `amount_question`, `fit_choice` presenters; delete `basket_review`)
- Test: `store/backend/tests/test_agent_conversation.py` (update the catalogue fixtures with sizes; rewrite basket assertions for the cart view)

**Interfaces:**
- Consumes: `fit_amount`, `read_amount`, `Amount`, `FitChoice` (Task 1); `CartLine`, `add_line`, `cart_view` (Task 2); `ParsedItem.action` (Task 3).
- Produces:
  - State keys `cart: list[dict]` (`CartLine.to_dict()`), `last_line: int | None`. `basket` is removed.
  - Queue entries become `{"text", "quantity", "unit", "action", "line"}`.
  - Node `cart_view` replaces `review`: reply `place_order` goes to `fulfilment`, `add_more` goes to `ask_items`, typed text goes to `pending_text` then `read_items`.
  - Presenters: `amount_question(product: ProductView) -> Text` ("Kitna {name}?", or "Kitne packet {name}?" for a single fixed option); `fit_choice(product: ProductView, choice: FitChoice) -> Buttons | Text`.

- [ ] **Step 1: Write the failing tests**

```python
async def test_opening_uses_the_store_wording_with_menu():
    out = await Chat().say("hi")
    assert "Aap kya order karna chahenge" in out[0].body and [b.id for b in out[0].buttons][0] == "order"

async def test_item_without_amount_asks_how_much_then_adds():
    chat = Chat(); await chat.start_order()
    out = await chat.say("sugar")            # loose sugar in the fixture
    assert "Kitna" in bodies(out)
    out = await chat.say("aadha kilo")
    assert "500 g" in bodies(out) and any(b.id == "place_order" for b in out[-1].buttons)

async def test_amount_that_does_not_fit_asks_with_buttons():
    chat = Chat(); await chat.start_order()
    out = await chat.say("700 g basmati rice")
    assert isinstance(out[-1], Buttons) and len(out[-1].buttons) >= 1

async def test_whole_packs_are_added_without_questions():
    chat = Chat(); await chat.start_order()
    out = await chat.say("2 kg basmati rice")
    assert "2 × 1 kg" in bodies(out)

async def test_place_order_goes_to_fulfilment():
    chat = Chat(); await chat.start_order(); await chat.say("2 tata salt")
    out = await chat.tap("place_order")
    assert "pickup or delivery" in bodies(out)
```

- [ ] **Step 2: Run to verify failure**

Run: `.venv/bin/pytest tests/test_agent_conversation.py -q`
Expected: FAIL on the new tests.

- [ ] **Step 3: Implement the add path in `resolve`**

For each queued `add`, in this order:
1. `_pick_product`, unchanged.
2. If no quantity, ask `amount_question` until `read_amount` succeeds (a tap of "skip" drops the item).
3. `fit_amount`: on `None`, run `_pick_option`, then fit again with that option. On `FitChoice`, ask `fit_choice` (button ids `fit:{option_id}:{base_quantity}`; the "unit" reason re-asks the amount).
4. `add_line`, then set `last_line`.

After the queue, go to `cart_view`. An empty cart after the queue goes to `ask_items`, as today.

- [ ] **Step 4: Run to verify pass**

Run: `.venv/bin/pytest tests/test_agent_*.py -q -k "not real_model"`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add src/agent/graph.py src/agent/presenters.py tests/test_agent_conversation.py
git commit -m "feat(agent): exact-amount adds, amount questions and cart view"
```

### Task 5: Set, increase, decrease, remove and duplicate adds

**Files:**
- Modify: `store/backend/src/agent/graph.py`, `store/backend/src/agent/presenters.py` (`which_line`, `duplicate_add`)
- Test: `store/backend/tests/test_agent_conversation.py`

**Interfaces:**
- Consumes: Tasks 1 to 4.
- Produces:
  - Presenters: `which_line(lines: list[CartLine]) -> ListMessage` (row ids `l:{line}`); `duplicate_add(existing: CartLine, fit: Fit) -> Buttons` with ids `dup:set` and `dup:add`, body `"Cart mein {amount} {name} hai."` where `amount` is `describe(fit.option, existing.base_unit, existing.base_quantity)`, and titles **"{new amount} kar do"** and **"Aur {new amount}, total {sum}"** (within the 20-character limit; shorten the amount text if needed).

- [ ] **Step 1: Write the failing tests** (the parser is faked with a stub `understand` returning fixed `ParsedItem`s, so these test the graph alone)

```python
async def test_set_changes_the_line_amount(): ...           # add 1 kg rice; ParsedItem("rice", 2, "kg", "set", 1) -> "2 × 1 kg"
async def test_increase_converts_units(): ...               # loose sugar 1 kg; increase 500 g -> "1.5 kg"
async def test_decrease_below_zero_removes(): ...           # decrease 2 kg on 1 kg -> line gone
async def test_remove_drops_the_line(): ...
async def test_change_without_a_line_asks_which(): ...      # two rice lines, set with line=None -> ListMessage of l:1, l:2
async def test_change_to_a_missing_product_says_not_in_cart(): ...  # remove "dal", nothing else -> "dal cart mein nahi hai"
async def test_remove_of_missing_item_is_silent_when_the_message_also_adds(): ...
async def test_duplicate_add_offers_set_or_add():
    # cart has Basmati 1 kg; ParsedItem("basmati rice", 2, "kg") add
    # -> Buttons with ids ["dup:set", "dup:add"]; tap dup:add -> "3 × 1 kg"
```

- [ ] **Step 2: Run to verify failure**

Run: `.venv/bin/pytest tests/test_agent_conversation.py -q`
Expected: FAIL on the new tests.

- [ ] **Step 3: Implement the change actions in `resolve`**

- **Target:** with a `line` that exists in the cart, check that the parsed name matches that line's product (`match_product` over the cart's products). If it matches, use it. If it disagrees, ask `which_line` over the cart lines. Without a `line`, use `lines_for` the matched product: exactly one line is used, several ask `which_line`, none is "not in cart".
- **Amount:** fit to the target line's option (`fit_amount(product, amount, option)`). For a decrease, apply a negative delta.
- **Duplicate:** an `add` whose product already has a line asks `duplicate_add`. `dup:set` calls `set_quantity`, and `dup:add` calls `change_quantity`.
- **Silent removes:** a `remove` that misses the cart is silent when the same queue contains an `add`.

- [ ] **Step 4: Run to verify pass**

Run: `.venv/bin/pytest tests/test_agent_*.py -q -k "not real_model"`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add src/agent/graph.py src/agent/presenters.py tests/test_agent_conversation.py
git commit -m "feat(agent): set, increase, decrease, remove and duplicate adds"
```

### Task 6: Not-understood reply

**Files:**
- Modify: `store/backend/src/agent/graph.py` (`start`, `read_items`)
- Test: `store/backend/tests/test_agent_conversation.py`

**Interfaces:**
- Consumes: `NotUnderstood` (Task 3).

- [ ] **Step 1: Write the failing test**

```python
async def test_not_understood_leaves_the_cart_and_says_so():
    # understand stub raises NotUnderstood on the second message
    out = await chat.say("maggi hata do")
    assert "Samajh nahi aaya, phir se bhejiye" in bodies(out)
    # cart view, if shown, is unchanged
```

- [ ] **Step 2: Run to verify failure**

Run: `.venv/bin/pytest tests/test_agent_conversation.py -q -k not_understood`
Expected: FAIL (the exception escapes)

- [ ] **Step 3: Catch `NotUnderstood` in `start` and `read_items`**

Reply "Samajh nahi aaya, phir se bhejiye" and return to the cart view when the cart has lines, or to `ask_items` otherwise.

- [ ] **Step 4: Run to verify pass**

Run: `.venv/bin/pytest tests/test_agent_conversation.py -q`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add src/agent/graph.py tests/test_agent_conversation.py
git commit -m "feat(agent): say so when a cart change cannot be understood"
```

### Task 7: New messages while a question is pending

**Files:**
- Modify: `store/backend/src/agent/graph.py` (`_pick_product`, `_pick_option`, the amount and fit questions, `read_items`)
- Test: `store/backend/tests/test_agent_conversation.py`

**Interfaces:**
- Consumes: Tasks 1 to 5.
- Produces: `read_items` **appends** parsed items to any existing `queue` instead of replacing it.

- [ ] **Step 1: Write the failing tests**

```python
async def test_new_item_typed_during_size_question_is_added_and_question_returns():
    chat = Chat(); await chat.start_order()
    out = await chat.say("rice")                 # ambiguous -> product list
    out = await chat.say("1 kg aloo bhi")        # not an answer to "which rice"
    assert "Which" in out[-1].body or isinstance(out[-1], ListMessage)  # rice question asked again
    # after answering rice, the cart has both rice and potato

async def test_retyped_product_name_is_still_an_answer():
    # existing retype behaviour: "basmati" during the rice question picks Basmati
```

- [ ] **Step 2: Run to verify failure**

Run: `.venv/bin/pytest tests/test_agent_conversation.py -q -k "pending or retyped"`
Expected: the first test FAILS (today "1 kg aloo bhi" is treated as a retype)

- [ ] **Step 3: Implement**

**What counts as an answer:**
- **Product question:** the text's `match_product` candidates overlap the offered candidates. For the not-found prompt, the text has no amount (`read_amount` is `None` and there are no unit words) and no change words.
- **Size question:** the label match, as today.
- **Amount question:** `read_amount` is not `None`.

**Anything else** ends `resolve` with `queue = [current item, *rest]`, `pending_text = text` and `goto="read_items"`. `read_items` appends, so the pending item is asked again first.

- [ ] **Step 4: Run to verify pass**

Run: `.venv/bin/pytest tests/test_agent_*.py -q -k "not real_model"`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add src/agent/graph.py tests/test_agent_conversation.py
git commit -m "feat(agent): handle a new message typed while a question is pending"
```

### Task 8: Cart-context eval set and scoring of actions

**Files:**
- Create: `store/backend/tests/agent_eval/cart_cases.py`
- Modify: `store/backend/tests/agent_eval/cases.py` (`Item` may carry `action`, `line`), `store/backend/scripts/agent_datagen/build_gold.py` (relabel negations as remove; regenerate `gold_cases.py`), `store/backend/scripts/eval_agent_parse.py` (`--set cart`; score `action` and `line`), `store/backend/tests/test_agent_eval_cases.py`
- Test: `store/backend/tests/test_agent_eval_cases.py`

**Interfaces:**
- Produces:
  - `Item = tuple[str, float | None, str | None] | tuple[str, float | None, str | None, str, int | None]` (name, quantity, unit[, action, line]). A 3-tuple means `add` with line `None`.
  - `CART_CASES: list[tuple[str, list[dict[str, object]], str, list[Item]]]`, as (category, cart from `for_parser`, message, expected).

- [ ] **Step 1: Write the failing tests**

```python
def test_cart_cases_cover_every_action_and_aur_both_ways():
    actions = {it[3] for _, _, _, items in CART_CASES for it in items if len(it) == 5}
    assert {"add", "set", "increase", "decrease", "remove"} <= actions
    assert sum(1 for c, *_ in CART_CASES if c == "aur_and") >= 5 and sum(1 for c, *_ in CART_CASES if c == "aur_more") >= 5
    assert len(CART_CASES) >= 80

def test_change_actions_name_an_existing_line():
    for _, cart, msg, items in CART_CASES:
        lines = {l["line"] for l in cart}
        for it in items:
            if len(it) == 5 and it[3] != "add":
                assert it[4] in lines, msg

def test_negation_gold_cases_are_removes(): ...   # "1 kg chawal, dal nahi chahiye" -> includes ("dal", None, None, "remove", None)
def test_prompt_examples_are_not_cart_cases(): ... # same exact-copy check as for GOLD
```

- [ ] **Step 2: Run to verify failure**

Run: `.venv/bin/pytest tests/test_agent_eval_cases.py -q`
Expected: FAIL (`cart_cases` missing)

- [ ] **Step 3: Write the cases and update the scoring**

Hand-write at least 80 cases across these categories:
- set, increase, decrease and remove, each in Hinglish, Devanagari and English
- mixed actions in one message
- `aur_and` / `aur_more`
- pronouns: "isko", "iska", "ye wala", "ek aur", pointing at the line marked `last`
- not in cart: a remove against an empty cart
- duplicate add: parser output `add`

Follow the labelling rules in the `gold_cases.py` header. Then make three code changes:
- **Relabel negations:** in `build_gold.py`, emit `(name, None, None, "remove", None)` for the negation and `"mat bhejna"` items, and rebuild.
- **Score actions and lines:** in `eval_agent_parse._key`, add `action` and `line` (defaults `add` / `None`).
- **Pass the cart:** `--set cart` sends each case's cart to the understander.

- [ ] **Step 4: Run to verify pass, then score the real model once**

Run: `.venv/bin/pytest tests/test_agent_eval_cases.py -q`
Expected: PASS

Run: `PYTHONPATH=. .venv/bin/python -m scripts.eval_agent_parse --set cart`
Expected: completes, with zero errored calls. Record the score in the commit message; there is no pass threshold yet.

- [ ] **Step 5: Commit**

```bash
git add tests/agent_eval scripts tests/test_agent_eval_cases.py
git commit -m "test(agent): cart-context eval set and action scoring"
```

---

**After all tasks:** run `graphify update .` from the repo root, restart the playground (`PYTHONPATH=. .venv/bin/python -m scripts.agent_playground`) and try a full conversation: add without amounts, a pack that doesn't fit, set, increase, remove, a duplicate add, and Place order.
