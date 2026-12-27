"""What is charged, and to which flats."""

from collections import defaultdict
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.models import BillingSettings, ChargeHead, FlatCharge
from src.billing.schemas import (
    BillingSettingsIO,
    ChargeHeadIn,
    ChargeHeadOut,
    ChargeHeadPatch,
    FlatAmount,
)
from src.gate.common import flat_labels, require_flats
from src.properties.access import Access
from src.properties.common import audit, flush_unique
from src.shared.errors import NotFound


async def get_settings(db: AsyncSession, society_id: UUID) -> BillingSettingsIO:
    saved = await db.get(BillingSettings, society_id)
    if saved is None:
        return BillingSettingsIO()
    return BillingSettingsIO(late_fee_paise=saved.late_fee_paise, how_to_pay=saved.how_to_pay)


async def save_settings(
    db: AsyncSession, access: Access, body: BillingSettingsIO
) -> BillingSettingsIO:
    values = body.model_dump()
    await db.execute(
        insert(BillingSettings)
        .values(society_id=access.society.id, **values)
        .on_conflict_do_update(index_elements=[BillingSettings.society_id], set_=values)
    )
    audit(
        db,
        access,
        "billing.settings_changed",
        "society",
        access.society.id,
        late_fee_paise=body.late_fee_paise,
    )
    await db.commit()
    return body


async def list_heads(db: AsyncSession, society_id: UUID) -> list[ChargeHeadOut]:
    heads = await db.scalars(
        select(ChargeHead).where(ChargeHead.society_id == society_id).order_by(ChargeHead.name)
    )
    own = (await db.scalars(select(FlatCharge).where(FlatCharge.society_id == society_id))).all()
    labels = await flat_labels(db, society_id, {c.flat_id for c in own})
    order = {flat_id: place for place, flat_id in enumerate(labels)}
    by_head: defaultdict[UUID, list[FlatAmount]] = defaultdict(list)
    for c in sorted(own, key=lambda c: order[c.flat_id]):
        by_head[c.charge_head_id].append(
            FlatAmount(flat_id=c.flat_id, flat=labels[c.flat_id], amount_paise=c.amount_paise)
        )
    return [
        ChargeHeadOut.model_validate(
            {
                "id": h.id,
                "name": h.name,
                "basis": h.basis,
                "rate_paise": h.rate_paise,
                "is_active": h.is_active,
                "flats": by_head[h.id],
            }
        )
        for h in heads
    ]


async def _one(db: AsyncSession, access: Access, head_id: UUID) -> ChargeHeadOut:
    return next(h for h in await list_heads(db, access.society.id) if h.id == head_id)


async def _find(db: AsyncSession, access: Access, head_id: UUID) -> ChargeHead:
    head = await db.scalar(
        select(ChargeHead)
        .where(ChargeHead.society_id == access.society.id, ChargeHead.id == head_id)
        .with_for_update()
    )
    if head is None:
        raise NotFound("charge_not_found", "Charge not found")
    return head


async def create_head(db: AsyncSession, access: Access, body: ChargeHeadIn) -> ChargeHeadOut:
    head = ChargeHead(society_id=access.society.id, **body.model_dump())
    db.add(head)
    await flush_unique(db, "charge_exists", "A charge with this name already exists")
    audit(db, access, "charge.created", "charge_head", head.id, **body.model_dump())
    await db.commit()
    return await _one(db, access, head.id)


async def change_head(
    db: AsyncSession, access: Access, head_id: UUID, body: ChargeHeadPatch
) -> ChargeHeadOut:
    """Bills already issued keep the old rate."""
    head = await _find(db, access, head_id)
    changes = body.model_dump(exclude_none=True)
    for field, value in changes.items():
        setattr(head, field, value)
    await flush_unique(db, "charge_exists", "A charge with this name already exists")
    audit(db, access, "charge.changed", "charge_head", head.id, **changes)
    await db.commit()
    return await _one(db, access, head.id)


async def set_flat_amount(
    db: AsyncSession, access: Access, head_id: UUID, flat_id: UUID, amount: int | None
) -> ChargeHeadOut:
    head = await _find(db, access, head_id)
    await require_flats(db, access.society.id, [flat_id])
    saved = await db.get(FlatCharge, (flat_id, head.id))
    if amount is None:
        if saved is not None:
            await db.delete(saved)
    elif saved is not None:
        saved.amount_paise = amount
    else:
        db.add(
            FlatCharge(
                society_id=access.society.id,
                flat_id=flat_id,
                charge_head_id=head.id,
                amount_paise=amount,
            )
        )
    audit(
        db,
        access,
        "charge.flat_amount_set",
        "charge_head",
        head.id,
        flat_id=str(flat_id),
        amount_paise=amount,
    )
    await db.commit()
    return await _one(db, access, head.id)
