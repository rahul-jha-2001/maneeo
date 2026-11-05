"""Outbox event -> the messages the customer gets."""

from maneeo_bot.agent.amounts import format_base
from maneeo_bot.agent.messages import Outgoing, Text
from maneeo_bot.agent.presenters import money
from maneeo_bot.api_types import BotOrder, OutboxEvent


def _total(order: BotOrder) -> int:
    return (
        order.bill_total_paise if order.bill_total_paise is not None else order.placed_total_paise
    )


def _remark(text: str | None) -> str:
    return f": {text}" if text else ""


def _short_lines(order: BotOrder, units: dict[str, str]) -> list[str]:
    out = []
    for line in order.lines:
        packed = line.packed_base_quantity
        if packed is None or packed == line.base_quantity:
            continue
        unit = units.get(str(line.product_id), "piece")
        ordered_text = format_base(line.base_quantity, unit)
        out.append(f"{line.product_name}: {ordered_text} → {format_base(packed, unit)}")
    return out


def render(event: OutboxEvent, units: dict[str, str] | None = None) -> list[Outgoing]:
    """`units` maps product id -> base unit (order lines do not carry one); without it
    amounts read as pieces. `returned` is not rendered here: the poller reloads the cart."""
    status = event.payload["event"]["to_status"]
    remark = event.payload["event"].get("remark")
    order = BotOrder.model_validate(event.payload["order"])
    n = order.number
    total = money(_total(order))
    if status == "accepted":
        return [Text(f"Order #{n} confirm ho gaya.")]
    if status == "declined":
        return [Text(f"Order #{n} shop nahi le payegi{_remark(remark)}")]
    if status == "cancelled":
        return [Text(f"Order #{n} cancel ho gaya{_remark(remark)}")]
    if status == "packed":
        body = f"Order #{n} pack ho gaya. Total {total}."
        short = _short_lines(order, units or {})
        if short:
            body += "\n" + "\n".join(short)
        return [Text(body)]
    if status == "out_for_delivery":
        return [Text(f"Order #{n} raste mein hai. {total} cash/UPI ready rakhein.")]
    if status == "ready_for_pickup":
        return [Text(f"Order #{n} ready hai, shop se le lijiye. {total}.")]
    if status == "completed":
        return [Text(f"Order #{n} ke liye shukriya!")]
    return []
