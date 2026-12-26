# WhatsApp Ordering Bot: Cart Flow, Routing and Cart-Aware Parsing Design

## Intent

Customers order from a kirana store by chatting with a WhatsApp bot. The bot understands natural language (Hinglish, Hindi in Devanagari, English, typos) but it is a bot, not a stand-in for the shopkeeper: it has one job, building a cart, and it answers with short fixed messages and buttons. It does not hold human-style conversations, answer chit-chat, or pretend to be a person.

Routing exists so that messages unrelated to the cart never reach the order parser, and so that the parser can stay focused on turning cart-related messages into exact cart changes.

## Goals

- A customer can build a cart in free text, as a whole list or item by item, and change it the same way: add, set an amount, increase, decrease, remove.
- Every typed message is routed to one of three outcomes: change the cart, show the opening, or steer back to ordering.
- Quantities and cart arithmetic are exact: the model decides what the customer means; code does the numbers.
- No real order is ever lost because the router misjudged it.

## Non-goals

- Answering price, availability, delivery or complaint messages. They all get the same steer-back reply for now.
- Typed checkout ("bas itna hi", "order kar do"). Finishing is the **Place order** button only, because a button asks less of the customer.
- Repeat-last-order and order-status flows (the existing Past orders / Track order buttons stay stubs).
- Self-corrections inside one message ("2 kilo nahi nahi 3 kilo"). Customers rarely do this; it is not tuned for.

## Anti-goals (failure even if it technically works)

- The bot behaving like a human: small talk, opinions, apologies for things it cannot act on, long replies.
- An order message routed away from the parser and silently dropped.
- A quantity in the cart that the customer never wrote, or arithmetic done by the model.
- A cart change applied to the wrong line.

## Conversation flow

1. **Start.** A customer who does not know what to do can start the chat with a single tap: a "Hi" prompt offered by WhatsApp on the business number (ice-breakers / conversation starters, or whatever WhatsApp offers for starting a chat; verify the exact mechanism and its setup during the build). Tapping it, or typing a greeting, gets the opening: "Hello, this is {store name}. Aap kya order karna chahenge?" (the user's example wording), shown **together with the existing menu buttons** (Order; and, for returning customers, Past orders and Track order). A customer whose first message already lists products skips the opening and goes straight to step 2 (this exists today in the `start` node).
2. **Building the cart.** Each typed message is routed. Cart messages are parsed into actions and applied to the cart. When the bot is unsure (which product, which size, how much, which cart line) it asks one question at a time, as the current resolve flow already does.
3. **Cart view.** After every change the bot shows the cart with a **Place order** button.
4. **Place order.** Tapping it continues to pickup / delivery and submission (not part of this design; the existing `fulfilment` stub stays).

### Cart actions

| Action | Examples | What the cart code does |
|---|---|---|
| add | "2 kg chawal", "doodh aur bread" | New line; product resolved against the catalogue with the existing clarify / retype / suggest flow |
| set | "chawal 2 kg kar do", "maggi 3 packet karo" | Sets that line's amount |
| increase | "1 kg aur chawal", "ek packet aur maggi" | Adds to that line's amount |
| decrease | "chawal 1 kg kam karo", "ek maggi kam" | Subtracts; at 0 or below the line is removed |
| remove | "maggi hata do", "dal nahi chahiye" | Removes the line |

- One message may mix actions: "1 kg aloo add karo, maggi hata do aur chawal 2 kg kar do".
- set / increase / decrease / remove apply to a line already in the cart. If the product is not in the cart, the bot says so. If the parser cannot point to one line, the bot asks which.
- **Duplicate add (decided):** if the cart already has 1 kg chawal and the customer types "2 kg chawal", the parser reports `add`; the cart code notices the existing line and asks with two buttons: "Cart mein 1 kg chawal hai." **[2 kg kar do]** **[Aur 2 kg, total 3 kg]**.
- Units convert in code: "500 g aur chawal" on a 1 kg line gives 1.5 kg.
- **No amount given (decided):** "doodh aur bread" adds both and the bot asks for each amount, one question at a time ("Kitna doodh?"). Nothing is assumed.
- **Amounts against what the shop sells** (Claude's proposal, not objected to): a loose (`measured`) option holds the exact amount, priced per base quantity ("700 g chawal" is 700 g). A pack (`fixed`) option holds a count of packs; an amount that is a whole number of packs picks that many ("2 kg atta" with 1 kg packs is 2 packs; a 2 kg pack is used if one exists). An amount that does not fit, or a unit that does not fit the product ("700 g maggi" with 500 g packs, "2 litre atta"), makes the bot ask with buttons, e.g. "700 g ka pack nahi hai. 1 pack (500 g) ya 2 pack (1 kg)?".
- "aur" means "and" ("doodh aur bread") or "more" ("1 kg aur chawal"); the cart context and prompt examples disambiguate.

## Routing

Three labels, only what this bot can act on:

| Label | Examples | Goes to |
|---|---|---|
| cart | anything that adds to or changes the cart | the parser |
| greeting | "hi", "namaste", "hello" | the opening; if a cart exists, the cart view |
| other | everything else (questions, complaints, chit-chat, junk) | one fixed steer-back reply plus the cart buttons, e.g. "Main abhi sirf order le sakta hoon. Kya chahiye?" |

Order of checks for each incoming message:

1. **Button taps** go straight to their step; no routing.
2. **Code shortcuts:** empty, emoji-only, and pasted-data-only messages (the existing `src/agent/pasted.py` guard) are `other` without any model call.
3. **Veto:** a message containing an amount with a unit ("2 kg", "3 packet", "आधा किलो") or an order/cart word ("bhejo", "chahiye", "hata do", "kam karo", "add") always goes to the parser.
4. **Laya gate:** a fine-tuned Laya (multilingual) classifier, served as ONNX int8 through `onnxruntime` (already a backend dependency; no PyTorch in production), returns `{"route": label, "confidence": p}`. Only a `greeting` or `other` at or above the threshold skips the parser.
5. **Fallback:** everything else goes to the parser. If the parser returns no items, the message is treated as `other`. A wrong router guess therefore costs one Sarvam call, never a lost order.

The gate is optional at runtime: with no model file configured, every non-shortcut message goes to the parser and the bot behaves correctly, only less cheaply.

## Parser (Sarvam)

Model: `sarvam-105b-conversations` (the only small Sarvam model the API serves; `sarvam-m` and `sarvam-30b` are deprecated there). Existing pieces stay: structured output, the shared rate limiter, timeout and plain-parser fallback, grounding, pasted-data removal.

**Input** includes the current cart so that "isko 2 kar do", "ek aur" and "aur" can be resolved and actions can name an exact line. Cart names come from the catalogue, so they are trusted text.

```json
{"cart": [
  {"line": 1, "name": "Basmati Rice", "option": "1 kg", "quantity": 1},
  {"line": 2, "name": "Maggi Noodles", "option": "1 packet", "quantity": 2}
 ],
 "message": "maggi ek kam karo aur 1 kg aur chawal"}
```

**Output:**

```json
{"items": [
  {"said": "maggi ek kam", "action": "decrease", "line": 2, "name": "maggi", "quantity": 1, "unit": null},
  {"said": "1 kg aur chawal", "action": "increase", "line": 1, "name": "rice", "quantity": 1, "unit": "kg"}
]}
```

- `said`: the customer's exact words for the item. Grounding still rejects any item whose `said` words are not in the message, which also stops the model from echoing cart contents back as new items.
- `action`: one of add, set, increase, decrease, remove.
- `line`: the cart line for set / increase / decrease / remove; null for add. Code checks the line exists.
- `quantity` / `unit`: grounded exactly as today (written numbers only, Hindi number words, sava / saadhe / paune, dozens, never an assumed 1). Always null for remove.
- An empty `items` list means nothing for the cart.

The existing labelling rules in `tests/agent_eval/gold_cases.py` (translation, brands kept as written, units, price questions are not orders, vague words are not items) carry over unchanged.

## Data and evaluation

The earlier routing data (`tests/agent_eval/generated/routing.jsonl`) is set aside: it was written as if customers were texting the shopkeeper, and it used eight human-style intents.

**Router data:** messages written to a bot (shorter, command-like, few pleasantries) for the three labels, in Hinglish, Devanagari and English, including mixed "cart + other" messages labelled `cart`. Generated by Sarvam with a blind second labelling call; only agreeing rows are kept. Script checks enforce Devanagari where requested. Messages from the eval sets are excluded.

**Parser data:** cart-plus-message cases covering each action, mixed actions, "aur" as and / more, pronouns ("isko", "wo wala"), not-in-cart targets, and duplicate adds.

**Evaluation:**

- Router: on held-out real-style messages, report orders wrongly skipped (must be zero at the chosen threshold) and the share of non-cart messages skipped. Report the int8 ONNX model, not only the training checkpoint.
- Parser: extend the gold set with hand-checked cart-context cases. The gold set's current negation cases ("1 kg chawal, dal nahi chahiye") are relabelled as remove actions. Scoring keeps the existing rules (order-insensitive, same-product names equal, quantities exact) and also checks `action` and `line`.

## Constraints

- LangGraph re-runs a node from the top on every resume: model calls must stay in nodes without `interrupt()` (the existing `read_items` pattern), never inside a question loop.
- Sarvam rate-limits bursts (HTTP 429); generation and eval scripts run sequentially with retries.
- Local GPU is an RTX 3050 with 4 GB: Laya fine-tuning only fits with the embedding table frozen (the existing `scripts/agent_datagen/train_router.py` approach).
- The Laya training environment is separate from the backend venv; production uses only the exported ONNX model.

## Current state this builds on

`store/backend/src/agent/`: LangGraph flow (`start`, `greet`, `ask_items`, `read_items`, `resolve`, `review`, `fulfilment`), cart lines with locked prices, the LLM parser with grounding, pasted-data removal, the matcher with suggestions, the rate limiter, and the local playground (`store/backend/scripts/agent_playground/`). Known open bug: the basket ignores parsed units and fractional quantities ("aadha kilo chawal" becomes 1 of whatever size is picked); the cart actions above depend on fixing it.

## Decisions from the design review (Claude's calls; check these)

- **Sizes come from the catalogue, not labels.** Selling options already carry `kind` (`measured` = loose, priced per base quantity; `fixed` = a pack), `base_units_per_input_unit` and `priced_base_quantity`. The agent's `OptionView` gains these fields so cart arithmetic and unit conversion use real sizes.
- **Typed text while a question is pending.** It is first tried as an answer to that question (a size label, a product name, an amount), as today, deterministically. If it is not an answer, it is treated as a new message: routed and handled, then the pending question is asked again. Model calls stay out of the question loops.
- **Pronouns.** The parser input marks the line most recently added or changed (`"last": true`), so "isko 2 kar do" and a bare "ek aur" can point at it. Anything still unclear comes back as a "which line?" question.
- **Sarvam failure on a cart message.** The plain-parser fallback is used only when the message has no change words (hata, kam, kar do, remove, set). Otherwise the bot replies with a short "Samajh nahi aaya, phir se bhejiye" and changes nothing.
- **Duplicate add and line matching.** Product resolution runs first (the existing clarify flow, with any candidate already in the cart listed first). "Same line" means the same product; the duplicate-add buttons then appear. When the parser's `line` and `name` disagree, the bot asks which line.
- **Remove for something not in the cart.** Ignored silently when the same message also adds items ("atta 5 kg bhejo, besan mat bhejna" on an empty cart); answered with "X cart mein nahi hai" when the message only removes.

## Left to the builder

- Exact wording of bot replies (beyond the user's opening example) and of the button titles, within WhatsApp limits.
- The confidence threshold value, chosen on validation data to meet the zero-lost-orders rule.
- How cart lines are numbered and shown, and how the cart view is laid out.
- Whether the veto word list lives in code or config.
- The quantization method for the ONNX export, provided the evaluation above is met.
