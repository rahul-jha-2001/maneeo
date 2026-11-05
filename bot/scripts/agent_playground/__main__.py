"""Local playground for the WhatsApp ordering agent. Dev only: not mounted in the API.

    cd backend && uv run python -m scripts.agent_playground     # http://127.0.0.1:8077

Uses the real agent graph and, when a key is configured, the real LLM parser. The
catalogue is read from catalogue.json on every message, so edits apply immediately.
Conversations live in memory and are lost when the server stops.
"""

import json
import uuid
from pathlib import Path
from typing import Any, Literal

import uvicorn
from fastapi import FastAPI
from fastapi.responses import HTMLResponse
from langgraph.checkpoint.memory import InMemorySaver
from pydantic import BaseModel

from maneeo_bot.agent.catalog_view import OptionView, ProductView
from maneeo_bot.agent.graph import AgentContext
from maneeo_bot.agent.llm_understand import LlmUnderstander, build_understander, llm_configured
from maneeo_bot.agent.matcher import match_product
from maneeo_bot.agent.messages import encode
from maneeo_bot.agent.parser import ParsedItem, parse_order_text
from maneeo_bot.agent.runner import AgentRunner
from maneeo_bot.agent.types import Incoming

HERE = Path(__file__).parent
app = FastAPI(title="Agent playground")
runner = AgentRunner(InMemorySaver())
llm: LlmUnderstander | None = build_understander(fallback=False) if llm_configured() else None


def load_catalogue() -> list[ProductView]:
    raw = json.loads((HERE / "catalogue.json").read_text(encoding="utf-8"))
    return [
        ProductView(
            uuid.uuid5(uuid.NAMESPACE_URL, p["name"]),
            p["name"],
            p.get("in_stock", True),
            tuple(
                OptionView(
                    uuid.uuid5(uuid.NAMESPACE_URL, f"{p['name']}/{o['label']}"),
                    o["label"],
                    round(o["price"] * 100),
                    # a pack is priced per pack; a loose option per `size` base units
                    o.get("kind", "fixed"),
                    o.get("size", 1),
                    o.get("size", 1),
                )
                for o in p["options"]
            ),
            p.get("base_unit", "piece"),
        )
        for p in raw
    ]


async def understand_and_record(
    text: str,
    cart: list[dict[str, Any]],
    catalogue: list[ProductView],
    log: list[dict[str, Any]],
) -> list[ParsedItem]:
    """Parse like production does, but keep a record for the debug panel."""
    if llm is None:
        items, source = parse_order_text(text), "plain parser (no LLM key configured)"
    else:
        try:
            items, source = await llm(text, cart), "LLM"
        except Exception as exc:
            items, source = (
                parse_order_text(text),
                f"plain parser (LLM failed: {type(exc).__name__})",
            )
    entry: dict[str, Any] = {"text": text, "source": source, "items": []}
    for item in items:
        match = match_product(item.text, catalogue)
        entry["items"].append(
            {
                "name": item.text,
                "quantity": str(item.quantity) if item.quantity is not None else None,
                "unit": item.unit,
                "match": match.kind,
                "candidates": [p.name for p in match.candidates],
            }
        )
    log.append(entry)
    return items


class ChatIn(BaseModel):
    thread: str
    kind: Literal["text", "reply"]
    text: str = ""
    id: str = ""
    store_name: str = "Sharma Kirana"
    customer_name: str | None = None


@app.post("/api/chat")
async def chat(body: ChatIn) -> dict[str, Any]:
    catalogue = load_catalogue()
    log: list[dict[str, Any]] = []

    async def understand(text: str, cart: list[dict[str, Any]]) -> list[ParsedItem]:
        return await understand_and_record(text, cart, catalogue, log)

    context = AgentContext(body.store_name, body.customer_name or None, catalogue, understand)
    replies = await runner.handle(body.thread, Incoming(body.kind, body.text, body.id), context)
    return {"replies": [encode(m) for m in replies], "parse": log}


@app.get("/api/catalogue")
async def catalogue() -> list[dict[str, Any]]:
    return [
        {
            "name": p.name,
            "in_stock": p.in_stock,
            "options": [f"{o.label} ₹{o.price_paise / 100:g}" for o in p.options],
        }
        for p in load_catalogue()
    ]


@app.get("/", response_class=HTMLResponse)
async def page() -> str:
    return (HERE / "index.html").read_text(encoding="utf-8")


if __name__ == "__main__":
    uvicorn.run(app, host="127.0.0.1", port=8077)
