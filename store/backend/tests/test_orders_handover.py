"""Hand over, pay and return (orders plan Task 6, fixes plan Task 5)."""

import uuid

import pytest
from httpx import AsyncClient

from tests.orders_flow import (
    accepted,
    act,
    api,
    error_code,
    get_bill,
    get_order,
    ledger,
    pack_body,
    packed,
    place,
    stock_of,
    stock_revision,
    store,
    sugar,
)

pytestmark = pytest.mark.asyncio

ADDRESS = "12 MG Road, Indiranagar"


async def _ready(
    c: AsyncClient, h: dict[str, str], sid: str, *, fulfilment: str = "pickup"
) -> tuple[uuid.UUID, uuid.UUID]:
    """A packed (1520 g, bill 22800) and handed-over order; returns (order_id, product_id)."""
    pid, oid = await sugar(c, h)
    address = ADDRESS if fulfilment == "delivery" else None
    order_id = await place(sid, [(pid, oid, 1500)], fulfilment=fulfilment, address=address)
    await packed(c, h, order_id, [1520])
    r = await act(c, h, order_id, "hand-over")
    assert r.status_code == 200, r.text
    assert r.json()["bill_total_paise"] == 22800  # the amount to collect
    return order_id, pid


@pytest.mark.parametrize(
    ("fulfilment", "status"),
    [("pickup", "ready_for_pickup"), ("delivery", "out_for_delivery")],
)
async def test_hand_over_follows_fulfilment(fulfilment: str, status: str) -> None:
    async with api() as c:
        sid, h = await store(c)
        order_id, _ = await _ready(c, h, sid, fulfilment=fulfilment)

        assert (await get_order(c, h, order_id)).json()["status"] == status


async def test_cash_payment_completes_order_and_bill_with_change() -> None:
    async with api() as c:
        sid, h = await store(c)
        order_id, _ = await _ready(c, h, sid)

        r = await act(c, h, order_id, "pay", {"method": "cash", "amount_tendered_paise": 25000})

        assert r.status_code == 200, r.text
        body = r.json()
        assert body["status"] == "completed"
        assert body["settlement_method"] == "cash"
        assert body["settlement_status"] == "paid"
        bill = await get_bill(c, h, body["bill_id"])
        assert bill["status"] == "completed"
        assert bill["settlement"]["method"] == "cash"
        assert bill["settlement"]["change_due_paise"] == 2200
        assert bill["settlement"]["customer_id"] == body["customer"]["id"]


async def test_credit_records_full_order_total_as_customer_debt() -> None:
    async with api() as c:
        sid, h = await store(c)
        order_id, _ = await _ready(c, h, sid)

        r = await act(
            c,
            h,
            order_id,
            "pay",
            {"method": "credit", "credit_due_date": "2030-01-01", "note": "Next week"},
        )

        assert r.status_code == 200, r.text
        body = r.json()
        assert body["status"] == "completed"
        assert body["settlement_method"] == "credit"
        assert body["settlement_status"] == "outstanding"
        bill = await get_bill(c, h, body["bill_id"])
        settlement = bill["settlement"]
        assert settlement["method"] == "credit"
        assert settlement["status"] == "outstanding"
        assert settlement["amount_due_paise"] == 22800
        assert settlement["amount_tendered_paise"] == 0
        assert settlement["customer_id"] == body["customer"]["id"]
        assert settlement["credit_due_date"] == "2030-01-01"
        assert settlement["note"] == "Next week"
        listed = await c.get("/api/v1/orders", headers=h, params={"status": "completed"})
        assert listed.status_code == 200, listed.text
        summary = next(item for item in listed.json()["items"] if item["id"] == str(order_id))
        assert summary["settlement_status"] == "outstanding"


async def test_cash_below_total_is_refused() -> None:
    async with api() as c:
        sid, h = await store(c)
        order_id, _ = await _ready(c, h, sid)

        r = await act(c, h, order_id, "pay", {"method": "cash", "amount_tendered_paise": 20000})

        assert r.status_code == 400 and error_code(r) == "cash_received_too_low"
        after = (await get_order(c, h, order_id)).json()
        assert after["status"] == "ready_for_pickup"
        assert (await get_bill(c, h, after["bill_id"]))["status"] == "awaiting_payment"


async def test_upi_payment_needs_a_configured_profile() -> None:
    async with api() as c:
        sid, h = await store(c)
        order_id, _ = await _ready(c, h, sid)
        upi = {"method": "upi", "upi_reference": "  UPI-778899  "}

        missing = await act(c, h, order_id, "pay", upi)
        assert missing.status_code == 400 and error_code(missing) == "upi_not_configured"

        profile = await c.put(
            "/api/v1/store-payment-profile",
            headers={**h, "If-Match": '"0"', "Idempotency-Key": str(uuid.uuid4())},
            json={"upi_vpa": "store@bank", "upi_payee_name": "Store"},
        )
        assert profile.status_code == 200, profile.text

        r = await act(c, h, order_id, "pay", upi)

        assert r.status_code == 200, r.text
        settlement = (await get_bill(c, h, r.json()["bill_id"]))["settlement"]
        assert settlement["method"] == "upi" and settlement["upi_reference"] == "UPI-778899"


async def test_pay_before_hand_over_is_rejected() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        await packed(c, h, order_id, [1500])

        r = await act(c, h, order_id, "pay", {"method": "cash", "amount_tendered_paise": 25000})

        assert r.status_code == 409 and error_code(r) == "order_invalid_transition"


async def test_pay_on_an_unpacked_order_is_an_invalid_transition() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        placed = await place(sid, [(pid, oid, 1500)])
        accepted_id = await place(sid, [(pid, oid, 1000)])
        await accepted(c, h, accepted_id)
        cash = {
            "method": "cash",
            "amount_tendered_paise": 100,
        }  # too low: state must be checked first

        for order_id in (placed, accepted_id):
            r = await act(c, h, order_id, "pay", cash)
            assert r.status_code == 409, r.text
            assert error_code(r) == "order_invalid_transition"


async def test_return_puts_stock_back_and_cancels_the_bill() -> None:
    async with api() as c:
        sid, h = await store(c)
        order_id, pid = await _ready(c, h, sid, fulfilment="delivery")
        before = await stock_revision(c, h)

        r = await act(c, h, order_id, "return", {"remark": "Customer ne mana kiya"})

        assert r.status_code == 200, r.text
        body = r.json()
        assert body["status"] == "returned" and body["status_reason"] == "Customer ne mana kiya"
        assert body["bill_total_paise"] == 22800
        assert await stock_of(pid) == 100000
        assert (await get_bill(c, h, body["bill_id"]))["status"] == "cancelled"
        assert await ledger(pid, "return") == [("return", 1520)]
        assert await stock_revision(c, h) == before + 1


async def test_return_straight_from_packed_is_allowed() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        await packed(c, h, order_id, [1500])

        r = await act(c, h, order_id, "return", {"remark": "Galat order"})

        assert r.status_code == 200, r.text
        assert await stock_of(pid) == 100000


async def test_completed_order_cannot_be_returned() -> None:
    async with api() as c:
        sid, h = await store(c)
        order_id, pid = await _ready(c, h, sid)
        paid = await act(c, h, order_id, "pay", {"method": "cash", "amount_tendered_paise": 22800})
        assert paid.status_code == 200, paid.text

        r = await act(c, h, order_id, "return", {"remark": "late"})

        assert r.status_code == 409 and error_code(r) == "order_invalid_transition"
        assert await stock_of(pid) == 100000 - 1520


async def test_bill_total_shows_on_detail_and_list_after_packing() -> None:
    async with api() as c:
        sid, h = await store(c)
        pid, oid = await sugar(c, h)
        order_id = await place(sid, [(pid, oid, 1500)])
        order = await accepted(c, h, order_id)
        assert (await act(c, h, order_id, "pack", pack_body(order, [1520]))).status_code == 200

        detail = (await get_order(c, h, order_id)).json()
        listing = (await c.get("/api/v1/orders", headers=h)).json()

        assert detail["bill_total_paise"] == 22800
        item = next(i for i in listing["items"] if i["id"] == str(order_id))
        assert item["bill_total_paise"] == 22800


async def test_order_bills_stay_out_of_the_default_bill_list_until_paid() -> None:
    async with api() as c:
        sid, h = await store(c)
        order_id, _ = await _ready(c, h, sid)
        bill_id = (await get_order(c, h, order_id)).json()["bill_id"]

        before = (await c.get("/api/v1/bills", headers=h)).json()["items"]
        await act(c, h, order_id, "pay", {"method": "cash", "amount_tendered_paise": 22800})
        after = (await c.get("/api/v1/bills", headers=h)).json()["items"]

        assert bill_id not in [b["id"] for b in before]
        assert bill_id in [b["id"] for b in after]


async def test_pay_retry_with_the_same_key_after_cash_too_low_is_refused_again() -> None:
    async with api() as c:
        sid, h = await store(c)
        order_id, _ = await _ready(c, h, sid)
        version = (await get_order(c, h, order_id)).headers["ETag"].strip('"')
        key = str(uuid.uuid4())
        low = {"method": "cash", "amount_tendered_paise": 20000}

        first = await act(c, h, order_id, "pay", low, key=key, version=version)
        again = await act(c, h, order_id, "pay", low, key=key, version=version)

        assert first.status_code == again.status_code == 400  # not 503 idempotency_incomplete
        assert error_code(again) == "cash_received_too_low"
        enough = {"method": "cash", "amount_tendered_paise": 22800}
        paid = await act(c, h, order_id, "pay", enough, version=version)
        assert paid.status_code == 200, paid.text
