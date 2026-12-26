import uuid
from datetime import UTC, datetime
from typing import Any

import pytest

from src.bot.agent.messages import Text
from src.bot.retail.schemas import BotOutboxItem
from src.bot.status_messages import render


def make_event(
    status: str,
    number: int = 3,
    remark: str | None = None,
    total: int = 18000,
    lines: list[dict[str, Any]] | None = None,
    bill: int | None = None,
) -> BotOutboxItem:
    order = {
        "id": str(uuid.uuid4()),
        "number": number,
        "status": status,
        "fulfilment": "pickup",
        "delivery_address": None,
        "status_reason": remark,
        "placed_total_paise": total,
        "bill_total_paise": bill,
        "created_at": datetime.now(UTC).isoformat(),
        "lines": lines or [],
    }
    return BotOutboxItem(
        id=1,
        order_id=uuid.UUID(order["id"]),  # type: ignore[arg-type]
        customer_phone="+919800000001",
        kind="order_status",
        payload={
            "event": {"from_status": "placed", "to_status": status, "remark": remark},
            "order": order,
        },
        created_at=datetime.now(UTC),
    )


def text_of(event: BotOutboxItem, units: dict[str, str] | None = None) -> str:
    (msg,) = render(event, units)
    assert isinstance(msg, Text)
    return msg.body


def test_packed_message_lists_short_lines() -> None:
    pid = uuid.uuid4()
    line = {
        "product_id": str(pid),
        "selling_option_id": str(uuid.uuid4()),
        "product_name": "Sugar",
        "selling_option_label": "per kg",
        "base_quantity": 1500,
        "packed_base_quantity": 1200,
        "line_total_paise": 5400,
    }
    body = text_of(make_event("packed", lines=[line], bill=18000), {str(pid): "gram"})
    assert "Order #3 pack ho gaya. Total ₹180." in body
    assert "Sugar: 1.5 kg → 1.2 kg" in body


def test_packed_without_short_lines_is_one_line() -> None:
    assert text_of(make_event("packed")) == "Order #3 pack ho gaya. Total ₹180."


@pytest.mark.parametrize(
    ("status", "remark", "expected"),
    [
        ("accepted", None, "Order #3 confirm ho gaya."),
        ("declined", "stock nahi hai", "Order #3 shop nahi le payegi: stock nahi hai"),
        ("cancelled", "ghar pe nahi the", "Order #3 cancel ho gaya: ghar pe nahi the"),
        ("out_for_delivery", None, "Order #3 raste mein hai. ₹180 cash/UPI ready rakhein."),
        ("ready_for_pickup", None, "Order #3 ready hai, shop se le lijiye. ₹180."),
        ("completed", None, "Order #3 ke liye shukriya!"),
    ],
)
def test_status_texts(status: str, remark: str | None, expected: str) -> None:
    assert text_of(make_event(status, remark=remark)) == expected


def test_declined_without_a_remark_has_no_dangling_colon() -> None:
    assert text_of(make_event("declined")) == "Order #3 shop nahi le payegi"
