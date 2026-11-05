"""A fake backend (httpx.MockTransport) for service, app and poller tests."""

import uuid
from collections.abc import Callable
from typing import Any

import httpx


class FakeBackend:
    def __init__(self, store_id: uuid.UUID, name: str = "Sharma Store") -> None:
        self.store_id = store_id
        self.name = name
        self.products: list[dict[str, Any]] = []
        self.events: list[dict[str, Any]] = []
        self.acked: list[int] = []
        self.down = False
        self.outbox_status = 200
        self.orders: list[dict[str, Any]] = []
        self.customer: dict[str, Any] = {"phone": "", "name": None, "last_delivery_address": None}

    def add_product(self, name: str, price_paise: int, available: int = 100000) -> dict[str, Any]:
        product = {
            "id": str(uuid.uuid4()),
            "name": name,
            "base_unit": "gram",
            "available_base_quantity": available,
            "options": [
                {
                    "id": str(uuid.uuid4()),
                    "label": "1 kg",
                    "kind": "fixed",
                    "price_paise": price_paise,
                    "base_units_per_input_unit": 1000,
                    "priced_base_quantity": 1000,
                }
            ],
        }
        self.products.append(product)
        return product

    def handler(self) -> Callable[[httpx.Request], httpx.Response]:
        def handle(request: httpx.Request) -> httpx.Response:
            if self.down:
                raise httpx.ConnectError("down", request=request)
            path = request.url.path
            if path == "/api/v1/bot/store":
                return httpx.Response(200, json={"store_id": str(self.store_id), "name": self.name})
            if path == "/api/v1/bot/catalogue":
                return httpx.Response(
                    200,
                    json={"catalog_revision": 1, "stock_revision": 1, "products": self.products},
                )
            if path.startswith("/api/v1/bot/customers/") and path.endswith("/orders"):
                return httpx.Response(200, json={"orders": self.orders})
            if path.startswith("/api/v1/bot/customers/"):
                return httpx.Response(200, json=self.customer)
            if path == "/api/v1/bot/outbox":
                if self.outbox_status != 200:
                    return httpx.Response(
                        self.outbox_status, json={"error": {"code": "x", "message": "x"}}
                    )
                return httpx.Response(200, json={"events": self.events})
            if path == "/api/v1/bot/outbox/ack":
                import json

                ids = json.loads(request.content)["ids"]
                self.acked.extend(ids)
                self.events = [e for e in self.events if e["id"] not in ids]
                return httpx.Response(200, json={"acked": len(ids)})
            return httpx.Response(404, json={"error": {"code": "not_found", "message": path}})

        return handle

    def transport(self) -> httpx.MockTransport:
        return httpx.MockTransport(self.handler())
