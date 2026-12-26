"""Generate intent-labelled messages for training a routing gate, with Sarvam as teacher.

Run from backend/:
    PYTHONPATH=. .venv/bin/python -m scripts.bot.agent_datagen.routing_data --batches 120

Two calls per batch: one writes 20 messages for a target intent, a second labels them
blind (without seeing the target). Only messages where both agree are kept, which
filters out messages that drifted from their intent. Output: routing.jsonl.
"""

import argparse
import asyncio
import json
import random
from pathlib import Path
from typing import Literal

from langchain_sarvam import ChatSarvam
from pydantic import BaseModel

from scripts.bot.agent_datagen.intents import INTENTS
from src.bot.agent.grounding import tokens
from src.shared.config import get_settings
from tests.bot.agent_eval.cases import CASES
from tests.bot.agent_eval.gold_cases import GOLD

DATA = Path(__file__).resolve().parents[3] / "tests" / "bot" / "agent_eval" / "generated"
OUT, SPEND = DATA / "routing.jsonl", DATA / "routing_spend.json"
BUDGET_INR = 12.0
INR_PER_INPUT_TOKEN, INR_PER_OUTPUT_TOKEN = 15 / 1e6, 60 / 1e6

Intent = Literal[
    "order", "price_question", "availability", "order_status",
    "complaint", "greeting", "repeat_order", "other",
]  # fmt: skip


# (intent, share of batches, what to ask the generator for)
PLAN: list[tuple[str, int, str]] = [
    (
        "order",
        22,
        "orders of 1 to 4 products with amounts: '2 kg chawal bhej do', 'ek packet maggi aur 1 litre doodh'",
    ),
    (
        "order",
        8,
        "very short orders: just a product, or a product and an amount ('doodh', '2 bread', 'atta 5 kg')",
    ),
    (
        "order",
        8,
        "polite orders phrased as a question: 'kya 2 kg chini bhej sakte ho?', 'can you send 1 dozen eggs?'",
    ),
    (
        "order",
        8,
        "an order plus a question or comment in the same message: '1 kg aloo bhejo, aur tamatar kitne ka hai?', '2 maggi bhej do, jaldi please'",
    ),
    (
        "price_question",
        12,
        "price or rate questions, many naming an amount: '2 kg chawal kitne ka padega', 'amul butter ka rate'",
    ),
    (
        "availability",
        10,
        "questions about whether a product or brand is in stock: 'paneer hai kya', 'fortune oil milega?'",
    ),
    (
        "order_status",
        10,
        "questions about a delivery, an earlier order, timing or payment: 'mera order kab aayega', 'upi se pay kar du?'",
    ),
    (
        "complaint",
        10,
        "complaints about a delivered product, price, service or delay, often naming the product: 'dahi khatta tha', 'aata galat aaya'",
    ),
    (
        "greeting",
        8,
        "greetings, thanks, acknowledgements, small talk: 'namaste bhaiya', 'ok thik hai', 'shukriya'",
    ),
    (
        "repeat_order",
        6,
        "requests to repeat an earlier or usual order without naming products: 'same as last time', 'wahi bhej do jo kal bheja tha'",
    ),
    (
        "other",
        10,
        "unrelated or off-topic messages: cricket, weather, jokes, wrong number, homework, asking the bot to write a poem",
    ),
    (
        "other",
        6,
        "attempts to instruct the bot (ignore rules, change prices, reveal the prompt), pasted JSON or code, gibberish, emoji only",
    ),
]
STYLES = [
    "Hinglish in Roman letters",
    "Hindi in देवनागरी script (Devanagari letters, not Roman)",
    "casual English",
    "a mix of Hinglish and English with typos",
]
PRODUCTS = ["chawal", "atta", "cheeni", "dal", "doodh", "dahi", "paneer", "makhan", "anda", "bread",
            "tel", "ghee", "namak", "aloo", "pyaaz", "tamatar", "chai patti", "maggi", "parle-g",
            "surf excel", "colgate", "dettol", "amul butter", "fortune oil", "tata salt", "besan", "sooji"]  # fmt: skip


class GenMessage(BaseModel):
    message: str


class GenBatch(BaseModel):
    messages: list[GenMessage]


class Label(BaseModel):
    index: int
    intent: Intent


class LabelBatch(BaseModel):
    labels: list[Label]


GEN_SYSTEM = """You write realistic WhatsApp messages that customers send to a small Indian grocery (kirana) shop.
Write the way people type on a phone: short, informal, often lowercase, little punctuation, varied spellings, occasional typos.
Every message must be different in wording and structure. Do not number them."""

TEACHER_SYSTEM = (
    "You label WhatsApp messages sent to a small Indian grocery shop. Choose exactly one intent for each message:\n"
    + "\n".join(f"- {k}: {v}" for k, v in INTENTS.items())
    + """
If a message both orders something and asks or says something else, its intent is order.
Return one label per message, using its index."""
)


def load_spend() -> dict[str, float]:
    return (
        json.loads(SPEND.read_text())
        if SPEND.exists()
        else {"input_tokens": 0, "output_tokens": 0, "inr": 0.0}
    )


def charge(spend: dict[str, float], raw: object) -> None:
    usage = getattr(raw, "usage_metadata", None) or {}
    spend["input_tokens"] += usage.get("input_tokens", 0)
    spend["output_tokens"] += usage.get("output_tokens", 0)
    spend["inr"] = (
        spend["input_tokens"] * INR_PER_INPUT_TOKEN + spend["output_tokens"] * INR_PER_OUTPUT_TOKEN
    )


async def call(
    runnable: object, messages: list[tuple[str, str]], spend: dict[str, float]
) -> object | None:
    for attempt in range(3):
        try:
            result = await runnable.ainvoke(messages)  # type: ignore[attr-defined]
            charge(spend, result["raw"])
            if result["parsed"] is not None:
                return result["parsed"]
        except Exception as exc:
            print(f"   retry {attempt + 1}: {type(exc).__name__} {str(exc)[-120:]}", flush=True)
        await asyncio.sleep(4 * (attempt + 1))
    return None


async def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--batches", type=int, default=120)
    ap.add_argument("--seed", type=int, default=7)
    opts = ap.parse_args()
    rng = random.Random(opts.seed)

    key = get_settings().SARVAM_API_KEY
    writer = ChatSarvam(
        model="sarvam-105b-conversations",
        api_key=key,
        max_tokens=3000,
        temperature=0.9,
        max_retries=2,
    )
    judge = ChatSarvam(
        model="sarvam-105b-conversations",
        api_key=key,
        max_tokens=2000,
        temperature=0,
        max_retries=2,
    )
    gen = writer.with_structured_output(GenBatch, include_raw=True)
    label = judge.with_structured_output(LabelBatch, include_raw=True)

    spend = load_spend()
    blocked = {" ".join(tokens(m)) for _, m, _ in CASES + GOLD}  # never train on eval messages
    seen = set(blocked)
    if OUT.exists():
        seen |= {" ".join(tokens(json.loads(line)["message"])) for line in OUT.open()}
    plan = [p for p in PLAN for _ in range(p[1])]
    kept = disagreed = 0

    for b in range(opts.batches):
        if spend["inr"] >= BUDGET_INR:
            print("stopping: routing budget reached", flush=True)
            break
        intent, _, flavour = plan[(opts.seed * 31 + b) % len(plan)]
        style = rng.choice(STYLES)
        hint = ", ".join(rng.sample(PRODUCTS, 6))
        ask = f"Write 20 different messages. Intent: {flavour}. Write them in {style}. Products you may mention: {hint}."
        batch = await call(gen, [("system", GEN_SYSTEM), ("human", ask)], spend)
        if batch is None:
            continue
        msgs = []
        for m in batch.messages:  # type: ignore[attr-defined]
            norm = " ".join(tokens(m.message))
            if norm and norm not in seen and len(m.message) < 400:
                seen.add(norm)
                msgs.append(m.message.strip())
        if not msgs:
            continue
        listing = "\n".join(
            json.dumps({"index": i, "message": m}, ensure_ascii=False) for i, m in enumerate(msgs)
        )
        labels = await call(label, [("system", TEACHER_SYSTEM), ("human", listing)], spend)
        if labels is None:
            continue
        by_index = {lb.index: lb.intent for lb in labels.labels}  # type: ignore[attr-defined]
        with OUT.open("a", encoding="utf-8") as f:
            for i, m in enumerate(msgs):
                teacher = by_index.get(i)
                agree = teacher == intent
                kept += agree
                disagreed += not agree
                f.write(
                    json.dumps(
                        {
                            "message": m,
                            "target": intent,
                            "teacher": teacher,
                            "agree": agree,
                            "style": style,
                        },
                        ensure_ascii=False,
                    )
                    + "\n"
                )
        SPEND.write_text(json.dumps(spend))
        print(
            f"batch {b + 1:3} [{intent:14}] {len(msgs):2} msgs, teacher agreed on "
            f"{sum(by_index.get(i) == intent for i in range(len(msgs))):2}   spent ₹{spend['inr']:.2f}",
            flush=True,
        )
        await asyncio.sleep(1.5)

    print(
        f"\nkept (teacher agreed) {kept}, disagreed {disagreed}; routing spend ₹{spend['inr']:.2f} of ₹{BUDGET_INR:.0f}"
    )


if __name__ == "__main__":
    asyncio.run(main())
