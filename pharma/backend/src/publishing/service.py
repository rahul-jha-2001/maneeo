import uuid
from uuid import UUID

from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.service import record_audit
from src.files.service import get_private_file, make_public_copy
from src.premises.dependencies import PremisesContext
from src.premises.links import follow_published_name
from src.premises.models import Premises
from src.publishing import snapshot as snapshot_mod
from src.publishing.data import load_premises_data
from src.publishing.models import Publication
from src.publishing.readiness import evaluate
from src.publishing.rules.registry import NoRuleError, rule_by_id, rule_for
from src.shared.errors import Unprocessable
from src.shared.models import utc_now
from src.stock.medicines import IST, today_ist


async def publish(
    db: AsyncSession,
    ctx: PremisesContext,
    idempotency_key: UUID,
) -> Publication:
    premises_id = ctx.premises.id
    existing = (
        await db.execute(
            select(Publication).where(
                Publication.premises_id == premises_id,
                Publication.idempotency_key == idempotency_key,
            )
        )
    ).scalar_one_or_none()
    if existing is not None:
        return existing

    data = await load_premises_data(db, premises_id)
    today = today_ist()
    try:
        rule = rule_for(data.premises.jurisdiction, data.premises.pharmacy_type, today)
    except NoRuleError as err:
        raise Unprocessable("no_disclosure_rule", str(err)) from None

    findings = evaluate(rule, data, today)
    blocking = [f for f in findings if f.blocking]
    if blocking:
        error_summary = ",".join(f.code for f in blocking)
        await db.execute(
            update(Premises)
            .where(Premises.id == premises_id)
            .values(last_publish_error=error_summary)
        )
        await db.commit()
        raise Unprocessable(
            "publish_blocked",
            "Premises does not meet publishing readiness checks",
            details={"findings": [f.to_dict() for f in blocking]},
        )

    try:
        locked_premises = (
            await db.execute(select(Premises).where(Premises.id == premises_id).with_for_update())
        ).scalar_one()

        existing_locked = (
            await db.execute(
                select(Publication).where(
                    Publication.premises_id == locked_premises.id,
                    Publication.idempotency_key == idempotency_key,
                )
            )
        ).scalar_one_or_none()
        if existing_locked is not None:
            return existing_locked

        max_seq = (
            await db.execute(
                select(func.coalesce(func.max(Publication.sequence), 0)).where(
                    Publication.premises_id == locked_premises.id
                )
            )
        ).scalar_one()
        next_seq = int(max_seq) + 1

        # A rename moves the page link only now, when the new name goes live.
        await follow_published_name(db, locked_premises)

        now = utc_now()
        pub_id = uuid.uuid4()
        today_now = now.astimezone(IST).date()

        referenced_file_ids: list[UUID] = []
        for ph in data.pharmacists:
            if (
                ph.status == "active"
                and (ph.assigned_until is None or ph.assigned_until >= today_now)
                and ph.publish_consent_at is not None
                and ph.photo_file_id is not None
            ):
                if ph.photo_file_id not in referenced_file_ids:
                    referenced_file_ids.append(ph.photo_file_id)
        for pl in data.price_lists:
            if pl.is_public and pl.file_id not in referenced_file_ids:
                referenced_file_ids.append(pl.file_id)

        public_file_map: dict[UUID, UUID] = {}
        for fid in referenced_file_ids:
            priv = await get_private_file(db, locked_premises.id, fid)
            pub_copy = await make_public_copy(db, priv, pub_id)
            public_file_map[fid] = pub_copy.id

        snap = snapshot_mod.build(
            rule,
            data,
            file_url=lambda fid: f"/api/public/files/{public_file_map[fid]}",
            now=now,
        )

        pub = Publication(
            id=pub_id,
            premises_id=locked_premises.id,
            sequence=next_seq,
            rule_id=rule.id,
            idempotency_key=idempotency_key,
            snapshot=snap,
            stock_verified_at=data.stock_verified_at,
            published_by=ctx.actor,
            published_at=now,
        )
        db.add(pub)
        locked_premises.current_publication_id = pub_id
        locked_premises.published_name = locked_premises.name
        locked_premises.last_publish_error = None
        await db.flush()

        record_audit(
            db,
            premises_id=locked_premises.id,
            actor=ctx.actor,
            action="publication.published",
            entity_type="publication",
            entity_id=pub.id,
            after={"sequence": next_seq, "rule_id": rule.id},
        )
        await db.commit()
        await db.refresh(pub)
        return pub
    except Exception:
        await db.rollback()
        await db.execute(
            update(Premises)
            .where(Premises.id == premises_id)
            .values(last_publish_error="internal_error")
        )
        await db.commit()
        raise


async def refresh_live_stock(db: AsyncSession, ctx: PremisesContext) -> None:
    """Put the current stock list and stock date on the live page.

    Confirming stock ("Stock is correct", or applying a stock file) is the
    owner's sign-off on the stock, so customers see it without a new publish.
    Only the stock part changes: name, licences and pharmacists stay as they
    were published, so a pending rename does not go live or move the link.
    The caller commits.
    """
    pub_id = ctx.premises.current_publication_id
    if pub_id is None:
        return
    pub = (
        await db.execute(
            select(Publication)
            .where(Publication.id == pub_id, Publication.premises_id == ctx.premises.id)
            .with_for_update()
        )
    ).scalar_one_or_none()
    if pub is None:
        return
    try:
        rule = rule_by_id(pub.rule_id)
    except NoRuleError:
        return

    await db.flush()
    data = await load_premises_data(db, ctx.premises.id)
    old_stock = pub.snapshot.get("stock") or []
    new_stock = snapshot_mod.build_stock(rule, data.medicines)
    # Reassign so SQLAlchemy sees the JSONB change.
    pub.snapshot = {**pub.snapshot, "stock": new_stock}
    pub.stock_verified_at = ctx.premises.stock_verified_at

    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="publication.stock_refreshed",
        entity_type="publication",
        entity_id=pub.id,
        before={"medicines": len(old_stock)},
        after={
            "medicines": len(new_stock),
            "stock_verified_at": (
                pub.stock_verified_at.isoformat() if pub.stock_verified_at else None
            ),
        },
    )


async def unpublish(db: AsyncSession, ctx: PremisesContext) -> None:
    prev_id = ctx.premises.current_publication_id
    ctx.premises.current_publication_id = None
    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="publication.unpublished",
        entity_type="premises",
        entity_id=ctx.premises.id,
        before={"current_publication_id": str(prev_id) if prev_id else None},
        after={"current_publication_id": None},
    )
    await db.commit()
