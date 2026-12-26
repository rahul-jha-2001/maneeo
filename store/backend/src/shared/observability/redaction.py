from collections.abc import MutableMapping
from typing import Any

MASK = "***"
SENSITIVE_KEYS: frozenset[str] = frozenset(
    {
        "authorization",
        "token",
        "id_token",
        "verify_token",
        "password",
        "phone_number",
        "upi_vpa",
        "upi_reference",
        "join_code",
        "firebase_uid",
    }
)
_TAIL_KEYS: frozenset[str] = frozenset({"idempotency_key"})


def redact(value: Any) -> Any:
    """Return a deep copy of ``value`` with sensitive mapping keys masked."""
    if isinstance(value, dict):
        return {key: _redact_entry(key, item) for key, item in value.items()}
    if isinstance(value, list | tuple):
        return [redact(item) for item in value]
    return value


def _redact_entry(key: Any, item: Any) -> Any:
    lowered = key.lower() if isinstance(key, str) else key
    if lowered in SENSITIVE_KEYS:
        return MASK
    if lowered in _TAIL_KEYS:
        if isinstance(item, list | tuple):
            return [_tail(part) for part in item]
        return _tail(item)
    return redact(item)


def _tail(value: Any) -> Any:
    if isinstance(value, str) and value != MASK:
        return f"…{value[-6:]}"
    return value


def redaction_processor(
    logger: Any, method_name: str, event_dict: MutableMapping[str, Any]
) -> MutableMapping[str, Any]:
    """structlog processor: mask sensitive fields in every event."""
    return redact(dict(event_dict))  # type: ignore[no-any-return]
