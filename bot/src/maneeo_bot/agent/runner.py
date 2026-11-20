from typing import Any

from langgraph.types import Command

from maneeo_bot.agent.graph import AgentContext, build_graph
from maneeo_bot.agent.messages import Outgoing, decode
from maneeo_bot.agent.types import Incoming

_FRESH: dict[str, Any] = {
    "cart": [],
    "last_line": None,
    "queue": [],
    "out": [],
    "prompt": "",
    "fulfilment": "",
    "address": None,
    "order_name": None,
    "place_key": "",
    "changed": {},
    "pending_reply": "",
}


class AgentRunner:
    def __init__(self, checkpointer: Any) -> None:
        self._graph = build_graph(checkpointer)

    async def handle(
        self,
        thread_id: str,
        msg: Incoming,
        context: AgentContext,
        seed_cart: list[dict[str, Any]] | None = None,
    ) -> list[Outgoing]:
        config = {"configurable": {"thread_id": thread_id}}
        snapshot = await self._graph.aget_state(config)
        if snapshot.next:
            graph_input: Any = Command(resume={"kind": msg.kind, "text": msg.text, "id": msg.id})
        else:
            # No open conversation (or the last one finished): start again at the greeting.
            opening = {"kind": msg.kind, "text": msg.text, "id": msg.id}
            graph_input = {**_FRESH, "opening": opening}
            if seed_cart:  # a returned order: the thread starts with its lines in the cart
                graph_input["cart"] = seed_cart
        result = await self._graph.ainvoke(graph_input, config, context=context)
        if "__interrupt__" in result:
            payload = result["__interrupt__"][0].value
        else:
            payload = result.get("out", [])
        return [decode(raw) for raw in payload]
