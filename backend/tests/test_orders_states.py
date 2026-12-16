import pytest

from src.orders.states import next_status
from src.shared.errors import OrderInvalidTransitionException


@pytest.mark.parametrize(
    ("status", "fulfilment", "action", "to"),
    [
        ("placed", "pickup", "accept", "accepted"),
        ("placed", "pickup", "decline", "declined"),
        ("accepted", "pickup", "cancel", "cancelled"),
        ("accepted", "pickup", "pack", "packed"),
        ("packed", "delivery", "hand_over", "out_for_delivery"),
        ("packed", "pickup", "hand_over", "ready_for_pickup"),
        ("ready_for_pickup", "pickup", "pay", "completed"),
        ("out_for_delivery", "delivery", "return", "returned"),
    ],
)
def test_allowed_transitions(status: str, fulfilment: str, action: str, to: str) -> None:
    assert next_status(status, fulfilment, action) == to


@pytest.mark.parametrize(
    ("status", "action"),
    [
        ("placed", "pack"),
        ("accepted", "decline"),
        ("packed", "cancel"),
        ("packed", "pay"),
        ("completed", "return"),
        ("declined", "accept"),
    ],
)
def test_other_transitions_are_rejected(status: str, action: str) -> None:
    with pytest.raises(OrderInvalidTransitionException) as err:
        next_status(status, "pickup", action)
    assert err.value.details == {"status": status, "action": action}
