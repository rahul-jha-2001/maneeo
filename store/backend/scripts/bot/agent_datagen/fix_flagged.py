"""Send review-flagged examples back to Sarvam with their review notes for correction.

Run from backend/:  PYTHONPATH=. .venv/bin/python -m scripts.bot.agent_datagen.fix_flagged

Corrected labels go through the generator's checks again. Passing rows stay in
accepted.jsonl with a "fix" record; failing rows move to rejected.jsonl.
"""

import asyncio
import json

from langchain_sarvam import ChatSarvam
from pydantic import BaseModel, Field

from scripts.bot.agent_datagen import generate as gen
from src.shared.config import get_settings


class Fix(BaseModel):
    index: int
    changed: bool = Field(description="true if the label was wrong and you corrected it")
    reason: str = Field(
        description="one short sentence: what was wrong, or why the label is already right"
    )
    items: list[gen.GenItem] = Field(default_factory=list)


class FixBatch(BaseModel):
    fixes: list[Fix]


FIX_TASK = """You are checking labels another annotator wrote. For each example you get the customer's message, the current label and a reviewer's note saying what might be wrong.
Decide whether the label is correct under the labelling rules. The note is only a hint: it is often a false alarm.
- If the label is correct, return changed=false and the same items.
- If it is wrong (a missed item, an item that is not really ordered, a wrong quantity or unit, a price question labelled as an order), return changed=true with the corrected full list of items.
Return one entry per example, using its index."""


def payload(rows: list[dict]) -> str:
    lines = []
    for i, r in enumerate(rows):
        lines.append(
            json.dumps(
                {
                    "index": i,
                    "message": r["message"],
                    "current_items": r["items"],
                    "reviewer_note": "; ".join(r["review"]),
                },
                ensure_ascii=False,
            )
        )
    return "Examples:\n" + "\n".join(lines)


async def main() -> None:
    chat = ChatSarvam(
        model="sarvam-105b-conversations",
        api_key=get_settings().SARVAM_API_KEY,
        max_tokens=4000,
        temperature=0,
        max_retries=2,
    )
    fixer = chat.with_structured_output(FixBatch, include_raw=True)
    spend = gen.load_spend()

    rows = [json.loads(line) for line in gen.ACCEPTED.open()]
    flagged = [r for r in rows if r["review"] and "fix" not in r]
    print(f"{len(flagged)} flagged examples to send", flush=True)

    for start in range(0, len(flagged), 8):
        chunk = flagged[start : start + 8]
        result = None
        for attempt in range(3):
            try:
                result = await fixer.ainvoke(
                    [("system", gen.RULES + "\n\n" + FIX_TASK), ("human", payload(chunk))]
                )
                usage = result["raw"].usage_metadata or {}
                spend["input_tokens"] += usage.get("input_tokens", 0)
                spend["output_tokens"] += usage.get("output_tokens", 0)
                spend["inr"] = (
                    spend["input_tokens"] * gen.INR_PER_INPUT_TOKEN
                    + spend["output_tokens"] * gen.INR_PER_OUTPUT_TOKEN
                )
                if result["parsed"] is not None:
                    break
            except Exception as exc:
                print(
                    f"  chunk {start // 8 + 1} attempt {attempt + 1}: {type(exc).__name__} {str(exc)[-150:]}",
                    flush=True,
                )
            await asyncio.sleep(4 * (attempt + 1))
        if not result or result["parsed"] is None:
            print(f"chunk {start // 8 + 1}: no result; left unchanged", flush=True)
            continue
        by_index = {f.index: f for f in result["parsed"].fixes}
        for i, row in enumerate(chunk):
            fix = by_index.get(i)
            if fix is None:
                continue
            row["fix"] = {"changed": fix.changed, "reason": fix.reason, "before": row["items"]}
            if fix.changed:
                row["items"] = [it.model_dump() for it in fix.items]
        print(
            f"chunk {start // 8 + 1:2}: {sum(1 for i in range(len(chunk)) if i in by_index)}/{len(chunk)} answered, "
            f"{sum(1 for f in by_index.values() if f.changed)} changed   spent ₹{spend['inr']:.3f}",
            flush=True,
        )
        gen.SPEND.write_text(json.dumps(spend))
        await asyncio.sleep(2)

    # re-check every fixed row with the same deterministic checks
    keep, moved = [], []
    for r in rows:
        if "fix" in r and r["fix"]["changed"]:
            case = gen.GenCase(message=r["message"], items=[gen.GenItem(**i) for i in r["items"]])
            r["problems"] = gen.problems(case, r["kind"], [])
            if r["problems"]:
                moved.append(r)
                continue
        keep.append(r)
    with gen.ACCEPTED.open("w", encoding="utf-8") as f:
        for r in keep:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")
    with gen.REJECTED.open("a", encoding="utf-8") as f:
        for r in moved:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")
    answered = [r for r in rows if "fix" in r]
    changed = [r for r in answered if r["fix"]["changed"]]
    print(
        f"\nanswered {len(answered)} of {len(flagged)}; changed {len(changed)}, kept as correct {len(answered) - len(changed)}; "
        f"{len(moved)} corrected labels failed the checks and moved to rejected; total spent ₹{spend['inr']:.2f}"
    )


if __name__ == "__main__":
    asyncio.run(main())
