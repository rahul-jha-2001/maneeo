import uuid

from fastapi import Header

from src.shared.errors import (
    IdempotencyKeyRequiredException,
    InvalidIdempotencyKeyException,
    InvalidIfMatchException,
    PreconditionRequiredException,
)


def require_idempotency_key(
    idempotency_key: str | None = Header(None, alias="Idempotency-Key"),
) -> uuid.UUID:
    if idempotency_key is None or not idempotency_key.strip():
        raise IdempotencyKeyRequiredException()
    try:
        return uuid.UUID(idempotency_key.strip())
    except ValueError:
        raise InvalidIdempotencyKeyException() from None


def require_if_match(
    if_match: str | None = Header(None, alias="If-Match"),
) -> int:
    if if_match is None or not if_match.strip():
        raise PreconditionRequiredException()

    clean = if_match.strip().strip('"')
    try:
        return int(clean)
    except ValueError:
        raise InvalidIfMatchException() from None
