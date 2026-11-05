"""HTTP client for the backend bot API, one per store key."""

import asyncio
import logging
import uuid
from typing import Any, Literal

import httpx

from maneeo_bot.api_types import (
    BotCatalogue,
    BotCustomer,
    BotOrder,
    BotStore,
    OutboxEvent,
    PlaceOrder,
)

logger = logging.getLogger(__name__)


class BotApiError(Exception):
    def __init__(self, *, code: str, status: int, details: dict[str, Any] | None = None) -> None:
        super().__init__(code)
        self.code = code
        self.status = status
        self.details = details or {}


class OrderTotalChanged(BotApiError):
    def __init__(self, *, total_paise: int, lines: list[dict[str, Any]], status: int = 409) -> None:
        super().__init__(
            code="order_total_changed",
            status=status,
            details={"total_paise": total_paise, "lines": lines},
        )
        self.total_paise = total_paise
        self.lines = lines


class BackendUnavailable(Exception):
    pass


_TIMEOUT = httpx.Timeout(5.0)
_RETRYABLE = (httpx.ConnectError, httpx.ConnectTimeout, httpx.ReadTimeout, httpx.PoolTimeout)


class ManeeoClient:
    def __init__(
        self,
        base_url: str,
        key: str,
        *,
        transport: httpx.AsyncBaseTransport | None = None,
    ) -> None:
        self._base_url = base_url
        self._key = key
        self._client = httpx.AsyncClient(
            base_url=base_url,
            timeout=_TIMEOUT,
            transport=transport,
            headers={"X-Bot-Key": key},
        )
        self._catalogue_cache: BotCatalogue | None = None

    # -- plumbing -------------------------------------------------------------

    async def _request(
        self,
        method: str,
        path: str,
        *,
        json: Any = None,
        headers: dict[str, str] | None = None,
    ) -> httpx.Response:
        """One request, retrying connection errors (no body handling here)."""
        kwargs: dict[str, Any] = {"json": json} if json is not None else {}
        if headers:
            kwargs["headers"] = headers
        last_exc: Exception | None = None
        for attempt in range(3):
            try:
                response = await self._client.request(method, path, **kwargs)
            except _RETRYABLE as exc:
                last_exc = exc
                if attempt < 2:
                    await asyncio.sleep(0.2 if attempt == 0 else 0.5)
                    continue
                break
            if response.is_error and response.status_code >= 500 and attempt < 2:
                last_exc = RuntimeError(f"HTTP {response.status_code}")
                await asyncio.sleep(0.2 if attempt == 0 else 0.5)
                continue
            return response
        raise BackendUnavailable(f"backend unavailable for {path}") from last_exc

    def _raise_for(self, response: httpx.Response) -> dict[str, Any]:
        try:
            body = response.json()
        except ValueError:
            raise BackendUnavailable("backend returned a non-JSON response") from None
        error = (body or {}).get("error") or {}
        code = str(error.get("code", "backend_error"))
        details = error.get("details") or {}
        details = details if isinstance(details, dict) else {"raw": details}
        if code == "order_total_changed":
            raise OrderTotalChanged(
                total_paise=int(details.get("total_paise", 0)),
                lines=details.get("lines", []),
                status=response.status_code,
            )
        raise BotApiError(code=code, status=response.status_code, details=details)

    async def _get_json(self, path: str) -> dict[str, Any]:
        response = await self._request("GET", path)
        if response.is_error:
            self._raise_for(response)
        assert isinstance(response.json(), dict)
        data: dict[str, Any] = response.json()
        return data

    # -- API ------------------------------------------------------------------

    async def store(self) -> BotStore:
        return BotStore.model_validate(await self._get_json("/api/v1/bot/store"))

    async def catalogue(self) -> BotCatalogue:
        cached = self._catalogue_cache
        headers = (
            {"If-None-Match": f"c{cached.catalog_revision}-s{cached.stock_revision}"}
            if cached is not None
            else {}
        )
        response = await self._request("GET", "/api/v1/bot/catalogue", headers=headers)
        if response.status_code == 304 and cached is not None:
            return cached
        if response.is_error:
            self._raise_for(response)
        catalogue = BotCatalogue.model_validate(response.json())
        self._catalogue_cache = catalogue
        return catalogue

    async def customer(self, phone: str) -> BotCustomer:
        return BotCustomer.model_validate(await self._get_json(f"/api/v1/bot/customers/{phone}"))

    async def customer_orders(self, phone: str, state: Literal["open", "past"]) -> list[BotOrder]:
        body = await self._get_json(f"/api/v1/bot/customers/{phone}/orders?state={state}")
        return [BotOrder.model_validate(item) for item in body.get("orders", [])]

    async def order(self, order_id: uuid.UUID) -> BotOrder:
        return BotOrder.model_validate(await self._get_json(f"/api/v1/bot/orders/{order_id}"))

    async def place_order(self, order: PlaceOrder, idempotency_key: uuid.UUID) -> BotOrder:
        """Place the order, retrying on 5xx with the same Idempotency-Key.

        A 409 order_total_changed is not retried: the graph shows the new total.
        The claim was not created because the place failed, so the Key is reusable.
        """
        last_exc: Exception | None = None
        for attempt in range(3):
            try:
                response = await self._client.post(
                    "/api/v1/bot/orders",
                    json=order.model_dump(mode="json"),
                    headers={"Idempotency-Key": str(idempotency_key)},
                )
            except _RETRYABLE as exc:
                last_exc = exc
                if attempt < 2:
                    await asyncio.sleep(0.2 if attempt == 0 else 0.5)
                    continue
                break
            if response.is_error:
                if response.status_code >= 500 and attempt < 2:
                    last_exc = RuntimeError(f"HTTP {response.status_code}")
                    await asyncio.sleep(0.2 if attempt == 0 else 0.5)
                    continue
                self._raise_for(response)
            return BotOrder.model_validate(response.json())
        raise BackendUnavailable("backend unavailable while placing the order") from last_exc

    async def outbox(self, limit: int = 50) -> list[OutboxEvent]:
        body = await self._get_json(f"/api/v1/bot/outbox?limit={limit}")
        return [OutboxEvent.model_validate(item) for item in body.get("events", [])]

    async def ack(self, ids: list[int]) -> int:
        """Mark events delivered. Never retried: the next poll re-reads them."""
        try:
            response = await self._client.post("/api/v1/bot/outbox/ack", json={"ids": ids})
        except httpx.HTTPError as exc:
            raise BackendUnavailable("backend unavailable while acking") from exc
        if response.is_error:
            self._raise_for(response)
        return int(response.json().get("acked", 0))

    async def aclose(self) -> None:
        await self._client.aclose()
