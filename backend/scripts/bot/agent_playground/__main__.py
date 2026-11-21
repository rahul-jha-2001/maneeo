"""Local playground for the WhatsApp ordering agent. Dev only: not mounted in the API.

    cd backend && env -u PYTHONPATH .venv/bin/python -m scripts.bot.agent_playground
    # http://127.0.0.1:8077

Offline (default): the real agent graph and, when a key is configured, the real LLM
parser. The catalogue is read from catalogue.json on every message, so edits apply
immediately. Conversations live in memory; orders go to an in-memory fake.

    ... -m scripts.bot.agent_playground --live --store-id <uuid>

Live: every message is proxied to the backend's bot dev routes (BOT_URL, default
http://127.0.0.1:8000, with BOT_INBOUND_TOKEN; the backend needs BOT_ENABLED=true and
the store in WHATSAPP_NUMBERS), so orders really reach the store, and /bot/pending is
polled every 3 s to show status messages.
"""

import argparse
import hashlib
import json
import os
import uuid
from pathlib import Path
from typing import Any, Literal

import httpx
import uvicorn
from fastapi import FastAPI, HTTPException
from fastapi.responses import HTMLResponse
from langgraph.checkpoint.memory import InMemorySaver
from pydantic import BaseModel

from src.bot.agent.catalog_view import OptionView, ProductView
from src.bot.agent.graph import AgentContext
from src.bot.agent.llm_understand import LlmUnderstander, build_understander, llm_configured
from src.bot.agent.matcher import match_product
from src.bot.agent.messages import encode
from src.bot.agent.parser import ParsedItem, parse_order_text
from src.bot.agent.runner import AgentRunner
from src.bot.agent.types import Incoming

from .fake_orders import OfflineOrders

HERE = Path(__file__).parent
app = FastAPI(title="Agent playground")
runner = AgentRunner(InMemorySaver())
orders = OfflineOrders()
live: dict[str, str] = {}  # set by --live: bot_url, token, store_id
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
            items, source = await llm(text, cart, catalogue=catalogue), "LLM"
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


def _phone(thread: str) -> str:
    """A stable fake customer phone per playground thread."""
    digits = int(hashlib.sha256(thread.encode()).hexdigest(), 16) % 10**9
    return f"+919{digits:09d}"


def _auth() -> dict[str, str]:
    return {"Authorization": f"Bearer {live['token']}"}


async def _live_chat(body: ChatIn) -> dict[str, Any]:
    payload = {
        "store_id": live["store_id"],
        "phone": _phone(body.thread),
        "kind": body.kind,
        "text": body.text,
        "id": body.id,
    }
    async with httpx.AsyncClient(base_url=live["bot_url"], timeout=30) as client:
        response = await client.post("/bot/messages", json=payload, headers=_auth())
    if response.is_error:
        raise HTTPException(response.status_code, response.text[:200])
    return {"replies": response.json()["replies"], "parse": []}


@app.get("/api/mode")
async def mode() -> dict[str, bool]:
    return {"live": bool(live)}


@app.get("/api/pending")
async def pending(thread: str) -> dict[str, Any]:
    if not live:
        return {"messages": []}
    params = {"store_id": live["store_id"], "phone": _phone(thread)}
    async with httpx.AsyncClient(base_url=live["bot_url"], timeout=10) as client:
        response = await client.get("/bot/pending", params=params, headers=_auth())
    if response.is_error:
        raise HTTPException(response.status_code, response.text[:200])
    return response.json()


@app.post("/api/chat")
async def chat(body: ChatIn) -> dict[str, Any]:
    if live:
        return await _live_chat(body)
    catalogue = load_catalogue()
    log: list[dict[str, Any]] = []

    async def understand(text: str, cart: list[dict[str, Any]]) -> list[ParsedItem]:
        return await understand_and_record(text, cart, catalogue, log)

    context = AgentContext(
        body.store_name,
        body.customer_name or None,
        catalogue,
        understand,
        phone=_phone(body.thread),
        orders=orders,
    )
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
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--live", action="store_true", help="talk to the running backend's bot routes"
    )
    parser.add_argument("--store-id", help="a store listed in WHATSAPP_NUMBERS (with --live)")
    args = parser.parse_args()
    if args.live:
        token = os.environ.get("BOT_INBOUND_TOKEN", "")
        if not args.store_id or not token:
            parser.error("--live needs --store-id and BOT_INBOUND_TOKEN in the environment")
        live.update(
            bot_url=os.environ.get("BOT_URL", "http://127.0.0.1:8000"),
            token=token,
            store_id=args.store_id,
        )
    uvicorn.run(app, host="127.0.0.1", port=8077)
