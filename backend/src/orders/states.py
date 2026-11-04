from src.shared.errors import OrderInvalidTransitionException


def next_status(status: str, fulfilment: str, action: str) -> str:
    table = {
        ("placed", "accept"): "accepted",
        ("placed", "decline"): "declined",
        ("placed", "cancel"): "cancelled",
        ("accepted", "cancel"): "cancelled",
        ("accepted", "pack"): "packed",
        ("packed", "hand_over"): "out_for_delivery"
        if fulfilment == "delivery"
        else "ready_for_pickup",
        ("ready_for_pickup", "pay"): "completed",
        ("out_for_delivery", "pay"): "completed",
        ("out_for_delivery", "return"): "returned",
        ("ready_for_pickup", "return"): "returned",
        ("packed", "return"): "returned",
    }
    key = (status, action)
    if key not in table:
        raise OrderInvalidTransitionException(details={"status": status, "action": action})
    return table[key]
