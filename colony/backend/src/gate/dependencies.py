import hashlib
from dataclasses import dataclass

from fastapi import Depends, Header
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.gate.models import GateDevice
from src.properties.models import Society
from src.shared.database import get_db_session
from src.shared.errors import Unauthorized


@dataclass(frozen=True)
class GatePhone:
    device: GateDevice
    society: Society


def hash_token(token: str) -> str:
    """Tokens are long and random, so a plain SHA-256 is enough."""
    return hashlib.sha256(token.encode()).hexdigest()


async def get_gate_phone(
    x_gate_token: str | None = Header(default=None),
    db: AsyncSession = Depends(get_db_session),
) -> GatePhone:
    row = None
    if x_gate_token:
        row = (
            await db.execute(
                select(GateDevice, Society)
                .join(Society, Society.id == GateDevice.society_id)
                .where(
                    GateDevice.token_hash == hash_token(x_gate_token),
                    GateDevice.revoked_at.is_(None),
                )
            )
        ).first()
    if row is None:
        raise Unauthorized("gate_phone_not_registered", "This phone is not registered for a gate")
    return GatePhone(device=row[0], society=row[1])
