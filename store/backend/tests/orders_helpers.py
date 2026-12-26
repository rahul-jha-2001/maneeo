import uuid
from typing import Any, Literal

from src.orders.schemas import PlaceOrderLine, PlaceOrderRequest
from src.orders.service import OrderService
from src.shared.database import async_session_factory


async def place_test_order(
    store_id: str | uuid.UUID,
    lines: list[tuple[uuid.UUID, uuid.UUID, int]],
    *,
    fulfilment: Literal["pickup", "delivery"] = "pickup",
    address: str | None = None,
    phone: str = "+919811100001",
    name: str = "Asha",
) -> uuid.UUID:
    async with async_session_factory() as db:
        req = PlaceOrderRequest(
            customer_phone=phone,
            customer_name=name,
            fulfilment=fulfilment,
            delivery_address=address,
            lines=[
                PlaceOrderLine(product_id=line[0], selling_option_id=line[1], base_quantity=line[2])
                for line in lines
            ],
        )
        order = await OrderService.place(db, store_id=uuid.UUID(str(store_id)), request=req)
        await db.commit()
        return order.id


async def register_member(
    client: Any, *, owner_headers: dict[str, str], uid: str, phone: str, role: str
) -> dict[str, str]:
    token = f"fake-token:{uid}:{phone}"
    auth = {"Authorization": f"Bearer {token}"}
    await client.post(
        "/api/v1/auth/bootstrap",
        headers={**auth, "Idempotency-Key": str(uuid.uuid4())},
        json={"display_name": f"{role} User"},
    )
    join_code = (
        await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
    ).json()["join_code"]
    request = await client.post(
        "/api/v1/store-access-requests",
        headers={**auth, "Idempotency-Key": str(uuid.uuid4())},
        json={"join_code": join_code},
    )
    await client.post(
        f"/api/v1/stores/current/access-requests/{request.json()['id']}/approve",
        headers={**owner_headers, "If-Match": '"1"', "Idempotency-Key": str(uuid.uuid4())},
        json={"role_codes": [role]},
    )
    return {**auth, "X-Store-ID": owner_headers["X-Store-ID"]}


async def action(
    client: Any,
    headers: dict[str, str],
    order_id: uuid.UUID | str,
    name: str,
    body: dict[str, Any] | None = None,
    version: int | str | None = None,
) -> Any:

    if version is None:
        r0 = await client.get(f"/api/v1/orders/{order_id}", headers=headers)
        version = r0.headers.get("ETag", "").strip('"')
    h = dict(headers)
    h["If-Match"] = f'"{version}"'
    h["Idempotency-Key"] = str(uuid.uuid4())
    return await client.post(f"/api/v1/orders/{order_id}/{name}", headers=h, json=body or {})
