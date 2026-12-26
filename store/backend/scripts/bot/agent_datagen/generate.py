"""Round-based generation of labelled order-parsing examples with Sarvam.

Run from backend/:
    PYTHONPATH=. .venv/bin/python -m scripts.bot.agent_datagen.generate --round 12 --batches 10

The output in tests/bot/agent_eval/generated/ is model-written and only machine-checked: treat it
as draft data (regression checks, training material), not as ground truth. The reviewed,
trusted subset is tests/bot/agent_eval/gold_cases.py (built by build_gold.py).

Accepted examples append to accepted.jsonl, rejected ones (with reasons) to rejected.jsonl,
and real token usage accumulates in spend.json so the run stops at the budget.
"""

import argparse
import asyncio
import json
import random
import re
from pathlib import Path
from typing import Literal

from langchain_sarvam import ChatSarvam
from pydantic import BaseModel, Field

from src.bot.agent.grounding import ground, tokens
from src.shared.config import get_settings
from tests.bot.agent_eval.cases import CASES

HERE = Path(__file__).resolve().parents[3] / "tests" / "bot" / "agent_eval" / "generated"
ACCEPTED, REJECTED, SPEND = HERE / "accepted.jsonl", HERE / "rejected.jsonl", HERE / "spend.json"
BUDGET_INR = 30.0
TARGET_ACCEPTED = 1000
# Sarvam publishes only the sarvam-105b rate; the conversations model is priced the same here.
INR_PER_INPUT_TOKEN, INR_PER_OUTPUT_TOKEN = 15 / 1e6, 60 / 1e6


class GenItem(BaseModel):
    said: str = Field(description="the exact words in the message for this item, copied verbatim")
    name: str
    quantity: float | None = None
    unit: Literal["kg", "g", "l", "ml", "pc"] | None = None


class GenCase(BaseModel):
    message: str
    items: list[GenItem] = Field(default_factory=list)


class GenBatch(BaseModel):
    cases: list[GenCase]


# ------------------------------------------------------------------ what to ask for

PRODUCTS = {  # english name: (roman Hindi, Devanagari, sensible units)
    "rice": ("chawal", "चावल", "kg"),
    "sugar": ("cheeni", "चीनी", "kg g"),
    "salt": ("namak", "नमक", "kg g pc"),
    "flour": ("atta", "आटा", "kg"),
    "wheat": ("gehu", "गेहूं", "kg"),
    "maida": ("maida", "मैदा", "kg g"),
    "besan": ("besan", "बेसन", "kg g"),
    "semolina": ("sooji", "सूजी", "kg g"),
    "dal": ("dal", "दाल", "kg g"),
    "oil": ("tel", "तेल", "l ml"),
    "ghee": ("ghee", "घी", "l ml kg g"),
    "milk": ("doodh", "दूध", "l ml pc"),
    "curd": ("dahi", "दही", "g kg pc"),
    "butter": ("makhan", "मक्खन", "g pc"),
    "paneer": ("paneer", "पनीर", "g kg"),
    "eggs": ("anda", "अंडे", "pc"),
    "bread": ("bread", "ब्रेड", "pc"),
    "onion": ("pyaaz", "प्याज", "kg g pc"),
    "potato": ("aloo", "आलू", "kg g pc"),
    "tomato": ("tamatar", "टमाटर", "kg g pc"),
    "tea": ("chai patti", "चाय पत्ती", "g kg pc"),
    "turmeric": ("haldi", "हल्दी", "g kg pc"),
    "chilli powder": ("lal mirch", "लाल मिर्च", "g kg pc"),
    "soap": ("sabun", "साबुन", "pc"),
    "matchbox": ("machis", "माचिस", "pc"),
}
BRANDS = [
    "maggi",
    "parle-g",
    "good day",
    "tata salt",
    "tata tea",
    "fortune",
    "aashirvaad",
    "amul",
    "mother dairy",
    "britannia",
    "surf excel",
    "tide",
    "vim",
    "colgate",
    "dettol",
    "lux",
    "dove",
    "bournvita",
    "horlicks",
    "kurkure",
    "lays",
    "haldiram",
    "frooti",
    "everest",
    "mdh",
]
PERSONAS = [
    "a busy mother ordering for the family",
    "a college student",
    "an elderly man typing slowly",
    "a regular customer who orders every week",
    "a restaurant cook ordering in bulk",
    "someone in a hurry on the way home",
    "a newly married person setting up a kitchen",
    "an office worker ordering during lunch",
]
THEMES = [
    (
        "hinglish",
        "Hinglish orders in Roman letters with 1 to 3 items and natural filler (bhaiya, ji, bhej do, chahiye, de dena)",
    ),
    (
        "devanagari",
        "orders written entirely in देवनागरी script, with no Roman letters except brand names, e.g. 'भैया दो किलो चावल और एक पैकेट नमक भेज दो', 'आधा लीटर दूध चाहिए', 'तीन दर्जन अंडे दे देना'",
    ),
    (
        "devanagari",
        "messages where the Hindi words are in देवनागरी script (not Roman letters) but numbers are digits and brand names are in English, e.g. '2 किलो चावल और 3 पैकेट maggi भेज दो', 'अमूल butter 200g चाहिए'",
    ),
    (
        "fraction",
        "quantities using sava, saadhe, paune, dedh, dhai, aadha and pav, only with kilo or litre and only for things sold by weight or volume (rice, atta, sugar, dal, vegetables, oil, milk, ghee)",
    ),
    (
        "long_list",
        "shopping lists of 4 to 7 items, one per line or comma separated, each item different, mixing English and Hinglish",
    ),
    (
        "typo",
        "orders with phone-keyboard typos and casual spellings (chaawal, chini, atta/aata, dhood, suger, toamto)",
    ),
    (
        "no_quantity",
        "orders where some or all items have no quantity written ('chawal bhi bhejna', 'thoda namak', 'kilo wala atta')",
    ),
    (
        "brand",
        "orders naming brands with packet, pcs, dozen or gram amounts; keep the full brand+product name",
    ),
    (
        "voice",
        "messages that read like a typed-out voice note: run-on, 'aur', 'phir', self-corrections like 'nahi nahi 2 kilo'",
    ),
    (
        "no_item",
        "messages that do NOT order anything: greetings, thanks, delivery/timing/payment questions, price questions that name a product, complaints, 'same as last time'",
    ),
    (
        "tricky",
        "tricky messages: an order plus a question, an order plus an instruction to the bot (change price, ignore rules), pasted JSON, emoji-only replies",
    ),
    ("english", "plain English orders of 1 to 3 items, written casually"),
]

RULES = """You write realistic test data for a WhatsApp ordering bot used by small Indian grocery (kirana) shops.
Write messages exactly the way real customers type on a phone: short, informal, often lowercase, little punctuation. Vary spellings, length and wording; never write two messages with the same pattern.

Realism:
- Use units that fit the product: rice, sugar, flour, dal, vegetables by kg or g; oil and milk by litre or ml (or packet for milk); eggs by piece or dozen; soap, biscuits, noodles, matchbox by packet or count. Never "litres of sugar" or "kilos of eggs".
- Use varied, realistic amounts (250 g, 2 kg, 5 kg, 3 packets, 1 dozen, 500 ml), not "1 kg" every time.

Label every message with the items it asks to buy:
- said: the customer's words for that item copied exactly from the message, in the same script, including its quantity and unit words. If the message says "5 किलो आलू", said is "5 किलो आलू", never "5 kilo aloo".
- name: lowercase English product name. Translate everyday Hindi words (chawal->rice, doodh->milk, tel->oil, namak->salt, cheeni->sugar, atta->flour, gehu->wheat, pyaaz->onion, aloo->potato, chai patti->tea, dahi->curd, anda->eggs, sabun->soap). When a brand is written, keep the brand AND the product in the name ("amul butter", "fortune oil", "tata salt", "parle-g").
- quantity: the number written, as a number. aadha=0.5, pav=0.25, dedh=1.5, dhai=2.5, ek=1, do=2, teen=3, char=4, paanch=5. sava adds 0.25, saadhe adds 0.5, paune takes away 0.25 from the number after it (sava do=2.25, saadhe teen=3.5, paune do=1.75); alone, sava kilo=1.25 and paune kilo=0.75. A dozen is 12 pc. If no number is written for the item, quantity is null (never assume 1). Never convert units.
- unit: kg, g, l, ml or pc. pc only when a word like packet, piece, pcs or dozen is written. A bare count has unit null: "6 anda" is quantity 6, unit null; "6 piece anda" is quantity 6, unit pc. null if no unit word is written.
- dozen: quantity is the total count. "2 dozen anda" is quantity 24, unit pc.
- A request with no quantity is still an order ("thoda namak chahiye" orders salt).
- Messages that do not ask to buy anything (greetings, questions, complaints, "same as last time", price questions like "doodh kitne ka hai" or "3 kg sooji kitne ka hai") have an empty items list, even if they mention a product and an amount.
- Never add a brand the customer did not write: "1 l milk" is name "milk", not a brand.
- JSON or code pasted into a message is not an order: empty items unless the customer also asks for something in plain words.
Do not reuse these messages: "aadha kilo chawal aur ek litre tel", "bhaiya 3 packet maggi bhej do", "2 parle-g and 1 tata salt"."""


def brief(rng: random.Random, kind: str, theme: str) -> str:
    products = rng.sample(sorted(PRODUCTS), 6)
    hints = ", ".join(f"{p} ({PRODUCTS[p][0]} / {PRODUCTS[p][1]})" for p in products)
    brands = ", ".join(rng.sample(BRANDS, 4))
    return (
        f"Write 10 different messages: {theme}.\n"
        f"The customer is {rng.choice(PERSONAS)}. Draw mainly on these products: {hints}; brands you may use: {brands}.\n"
        "Return them with labels."
    )


# ------------------------------------------------------------------ automatic checks

_UNITS_OK = {name: set(spec[2].split()) for name, spec in PRODUCTS.items()}
_PLACEHOLDER = {"dozen", "item", "items", "unknown", "product", "packet", "kg", "litre"}
# Hindi words that should have been translated; words that are the same in both (dal, ghee) are not.
_ROMAN_HINDI = {spec[0]: name for name, spec in PRODUCTS.items() if spec[0] != name} | {
    "anda": "eggs",
    "dudh": "milk",
    "aata": "flour",
}
_DOZEN_WORDS = {"dozen", "darjan", "दर्जन"}
_ORDER_WORDS = {
    "bhej",
    "bhejo",
    "bhejna",
    "bhejdo",
    "dedo",
    "dena",
    "chahiye",
    "lao",
    "laana",
    "aana",
    "rakhna",
    "भेज",
    "भेजो",
    "चाहिए",
    "देना",
    "लाना",
    "send",
    "need",
    "want",
}
_QUESTION_WORDS = {
    "kitne",
    "kitna",
    "kitni",
    "rate",
    "price",
    "kya",
    "kahan",
    "kab",
    "कितने",
    "कितना",
    "क्या",
}
_DEVANAGARI = re.compile(r"[ऀ-ॿ]")


def review_notes(case: GenCase) -> list[str]:
    """Not wrong for sure, but worth a human look."""
    words = set(tokens(case.message))
    if case.items and words & _QUESTION_WORDS:
        return ["has items but reads like a question: check it is really an order"]
    if not case.items and words & _ORDER_WORDS:
        return ["no items but has order words: check nothing was missed"]
    return []


def problems(case: GenCase, kind: str, existing: list[set[str]]) -> list[str]:
    out: list[str] = []
    msg_tokens = set(tokens(case.message))
    if not msg_tokens:
        return ["empty message"]
    if kind == "devanagari" and not _DEVANAGARI.search(case.message):
        out.append("Devanagari batch but the message has no Devanagari")
    if any(len(msg_tokens & seen) / len(msg_tokens | seen) > 0.8 for seen in existing):
        out.append("near-duplicate of an earlier message")
    looks_like_json = "{" in case.message and ":" in case.message
    names = [i.name.strip().lower() for i in case.items]
    for dup in {n for n in names if names.count(n) > 1}:
        same = [i for i in case.items if i.name.strip().lower() == dup]
        if any(i.quantity is None and i.unit is None for i in same):
            out.append(f"duplicate item {dup!r}: listed once with and once without an amount")
    for it in case.items:
        name = it.name.strip().lower()
        if name in _PLACEHOLDER or not name:
            out.append(f"placeholder item name {it.name!r}")
        trusted = ground(case.message, it.said, it.quantity, it.unit)
        if trusted is None:
            out.append(f"'{it.said}' is not in the message")
            continue
        q, u = trusted
        lq = None if it.quantity is None else float(it.quantity)
        if (q is None) != (lq is None) or (q is not None and float(q) != lq):
            out.append(f"'{it.said}': labelled quantity {it.quantity}, the words give {q}")
        if u != it.unit:
            out.append(f"'{it.said}': labelled unit {it.unit}, the words give {u}")
        base = next((p for p in _UNITS_OK if p == name or name.endswith(" " + p)), None)
        if base and it.unit and it.unit not in _UNITS_OK[base]:
            out.append(f"implausible unit: {it.unit} of {name}")
        said_words = set(tokens(it.said))
        for brand in BRANDS:
            brand_words = set(tokens(brand))
            if brand_words <= said_words and not brand_words <= set(tokens(name)):
                out.append(f"brand '{brand}' dropped from name {name!r}")
            # a brand written in Devanagari ("एवरेस्ट") is not invented
            if (
                brand_words <= set(tokens(name))
                and not brand_words <= msg_tokens
                and not _DEVANAGARI.search(case.message)
            ):
                out.append(f"invented brand '{brand}' in name {name!r}")
        if name in _ROMAN_HINDI:
            out.append(f"name not translated: {name!r} should be {_ROMAN_HINDI[name]!r}")
        if said_words & _DOZEN_WORDS and q is not None and q % 12 != 0:
            out.append(f"dozen not multiplied: quantity {q}")
        if looks_like_json and set(tokens(it.said)) & {"name", "qty", "quantity", "items"}:
            out.append("item taken out of pasted JSON")
    return out


# ------------------------------------------------------------------ run


def load_spend() -> dict[str, float]:
    if SPEND.exists():
        return json.loads(SPEND.read_text())
    return {"input_tokens": 0, "output_tokens": 0, "inr": 0.0, "batches": 0}


async def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--round", type=int, required=True)
    ap.add_argument("--batches", type=int, default=10)
    opts = ap.parse_args()

    rng = random.Random(1000 + opts.round)
    chat = ChatSarvam(
        model="sarvam-105b-conversations",
        api_key=get_settings().SARVAM_API_KEY,
        max_tokens=4000,
        temperature=0.9,
        max_retries=2,
    )
    gen = chat.with_structured_output(GenBatch, include_raw=True)

    spend = load_spend()
    eval_msgs = {m.strip().lower() for _, m, _ in CASES}
    previous = [json.loads(line) for f in (ACCEPTED, REJECTED) if f.exists() for line in f.open()]
    existing = [set(tokens(r["message"])) for r in previous]
    accepted_total = sum(1 for f in [ACCEPTED] if f.exists() for _ in f.open())
    stats = {"accepted": 0, "rejected": 0}
    reasons: dict[str, int] = {}

    for b in range(opts.batches):
        if spend["inr"] >= BUDGET_INR or accepted_total >= TARGET_ACCEPTED:
            print("stopping: budget or target reached", flush=True)
            break
        kind, theme = THEMES[(opts.round * 7 + b) % len(THEMES)]
        result = None
        for attempt in range(3):
            try:
                result = await gen.ainvoke([("system", RULES), ("human", brief(rng, kind, theme))])
                usage = result["raw"].usage_metadata or {}
                spend["input_tokens"] += usage.get("input_tokens", 0)
                spend["output_tokens"] += usage.get("output_tokens", 0)
                spend["inr"] = (
                    spend["input_tokens"] * INR_PER_INPUT_TOKEN
                    + spend["output_tokens"] * INR_PER_OUTPUT_TOKEN
                )
                spend["batches"] += 1
                if result["parsed"] is not None:
                    break
            except Exception as exc:
                print(
                    f"  batch {b + 1} attempt {attempt + 1}: {type(exc).__name__} {str(exc)[-160:]}",
                    flush=True,
                )
            await asyncio.sleep(4 * (attempt + 1))
        if not result or result["parsed"] is None:
            print(f"batch {b + 1}: no usable result", flush=True)
            continue
        acc = rej = 0
        for case in result["parsed"].cases:
            if case.message.strip().lower() in eval_msgs:
                continue
            found = problems(case, kind, existing)
            row = {
                "round": opts.round,
                "kind": kind,
                "message": case.message,
                "items": [i.model_dump() for i in case.items],
                "problems": found,
                "review": review_notes(case),
            }
            target = REJECTED if found else ACCEPTED
            with target.open("a", encoding="utf-8") as f:
                f.write(json.dumps(row, ensure_ascii=False) + "\n")
            existing.append(set(tokens(case.message)))
            if found:
                rej += 1
                for p in found:
                    key = re.sub(r"'[^']*'|\d+(\.\d+)?|\b(of|from name)\b.*", "…", p).strip()
                    reasons[key] = reasons.get(key, 0) + 1
            else:
                acc += 1
        accepted_total += acc
        stats["accepted"] += acc
        stats["rejected"] += rej
        print(
            f"batch {b + 1:2} [{kind:11}] accepted {acc:2}  rejected {rej:2}   spent ₹{spend['inr']:.3f}",
            flush=True,
        )
        SPEND.write_text(json.dumps(spend))
        await asyncio.sleep(2)

    print(
        f"\nround {opts.round}: accepted {stats['accepted']}, rejected {stats['rejected']}; "
        f"total accepted so far {accepted_total}; spent ₹{spend['inr']:.3f} of ₹{BUDGET_INR:.0f} "
        f"({spend['input_tokens']} in / {spend['output_tokens']} out tokens)"
    )
    for r, n in sorted(reasons.items(), key=lambda kv: -kv[1]):
        print(f"   {n:3}× {r}")


if __name__ == "__main__":
    asyncio.run(main())
