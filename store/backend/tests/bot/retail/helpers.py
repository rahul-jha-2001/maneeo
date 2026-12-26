import uuid
from typing import Any

from src.bot.retail.local import LocalRetailAdapter
from src.devices.push import PushSender
from src.shared.database import async_session_factory
from tests.conftest import FakePushSender


def place_body(
    product_id: uuid.UUID,
    selling_option_id: uuid.UUID,
    *,
    quantity: int = 1500,
    expected_total_paise: int = 22500,
    phone: str = "+919811100001",
    name: str | None = "Asha",
    fulfilment: str = "pickup",
    address: str | None = None,
    lines: list[dict[str, Any]] | None = None,
) -> dict[str, Any]:
    return {
        "customer_phone": phone,
        "customer_name": name,
        "fulfilment": fulfilment,
        "delivery_address": address,
        "conversation_id": None,
        "expected_total_paise": expected_total_paise,
        "lines": lines
        if lines is not None
        else [
            {
                "product_id": str(product_id),
                "selling_option_id": str(selling_option_id),
                "base_quantity": quantity,
            }
        ],
    }


def local_retail(store_id: str, sender: PushSender | None = None) -> LocalRetailAdapter:
    return LocalRetailAdapter(
        uuid.UUID(store_id),
        async_session_factory,
        sender if sender is not None else FakePushSender(),
    )
