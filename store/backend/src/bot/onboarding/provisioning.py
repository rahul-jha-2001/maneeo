"""Durable reservation, subscription, Coexistence sync and expiry."""

import asyncio
import logging
import uuid
from datetime import timedelta
from typing import Any

from sqlalchemy import delete, func, select, text, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.models import BotChatMessage
from src.devices.push import get_push_sender, notify_whatsapp_connected
from src.shared.database import async_session_factory
from src.shared.models import utc_now

from . import credentials, sessions
from . import meta_client as meta
from .models import StoreWhatsAppConnection as Connection
from .models import WhatsAppCredential
from .models import WhatsAppSignupSession as Signup


async def lock_waba(db: AsyncSession, waba: str) -> None:
    await db.execute(
        text("SELECT pg_advisory_xact_lock(hashtextextended(:waba, 0))"), {"waba": waba}
    )


async def token(db: AsyncSession, ref: uuid.UUID | None, store: uuid.UUID) -> str:
    c = await db.get(WhatsAppCredential, ref) if ref else None
    if not c or c.store_id != store:
        raise ValueError("Invalid credential")
    return credentials.open_token(c)


async def fail_pending(db: AsyncSession, c: Connection) -> None:
    await db.execute(
        update(BotChatMessage)
        .where(
            BotChatMessage.whatsapp_connection_id == c.id, BotChatMessage.send_status == "pending"
        )
        .values(send_status="failed", failure_reason="connection_" + c.status)
    )


async def retire(db: AsyncSession, c: Connection, reason: str) -> None:
    ref = c.credential_ref
    c.status = "retired"
    c.credential_ref = None
    c.retired_reason = reason
    c.disconnected_at = utc_now()
    await db.flush()
    await fail_pending(db, c)
    if ref:
        await db.execute(delete(WhatsAppCredential).where(WhatsAppCredential.id == ref))


async def provision(db: AsyncSession, cid: uuid.UUID) -> None:
    # Each commit releases the lock. Re-read the route before the next external call.
    checked = False
    while True:
        c = await db.get(Connection, cid, with_for_update=True, populate_existing=True)
        if not c or c.status != "provisioning":
            return
        try:
            if (
                c.provisioning_step not in ("synced", "ready")
                and c.provisioning_deadline <= utc_now()
            ):
                await retire(db, c, "sync_deadline_missed")
            elif not checked:
                await lock_waba(db, c.meta_waba_id)
                await meta.subscribe(c.meta_waba_id, await token(db, c.credential_ref, c.store_id))
                checked = True
                if c.provisioning_step == "verified":
                    c.provisioning_step = "subscribed"
            elif c.provisioning_step == "subscribed":
                await meta.sync(
                    c.meta_phone_number_id, await token(db, c.credential_ref, c.store_id)
                )
                c.provisioning_step = "synced"
            else:
                c.provisioning_step = "ready"
                c.status = "active"
                c.activated_at = utc_now()
                c.last_error_code = None
            c.last_progress_at = utc_now()
        except (meta.MetaError, ValueError) as exc:
            if isinstance(exc, meta.MetaError) and exc.code == 2593108:
                await retire(db, c, "sync_deadline_missed")
            else:
                c.status = "needs_attention"
                c.last_error_code = (
                    exc.reason if isinstance(exc, meta.MetaError) else "credential_error"
                )
        await db.commit()
        if c.status == "active" and c.connected_by_user_id:
            await notify_whatsapp_connected(
                c.store_id, c.connected_by_user_id, c.display_phone_number, get_push_sender()
            )
        if c.status != "provisioning":
            return


async def reserve(db: AsyncSession, s: Signup, item: dict[str, Any]) -> uuid.UUID:
    c = await db.scalar(
        select(Connection)
        .where(Connection.store_id == s.store_id, Connection.status != "retired")
        .with_for_update()
    )
    old = None
    if c:
        if c.meta_phone_number_id != item["phone_number_id"]:
            raise sessions.fail("disconnect_first")
        old = c.credential_ref
    else:
        c = Connection(
            store_id=s.store_id,
            meta_phone_number_id=item["phone_number_id"],
            provisioning_step="verified",
            provisioning_deadline=utc_now() + timedelta(days=1),
        )
        db.add(c)
    c.status = "provisioning"
    c.meta_waba_id = str(s.meta_waba_id)
    c.display_phone_number = item["display_phone_number"]
    c.verified_name = item["verified_name"]
    c.connected_by_user_id = s.initiated_by_user_id
    c.last_progress_at = utc_now()
    c.last_error_code = None
    c.credential_ref = s.credential_id
    await db.flush()
    if old:
        await fail_pending(db, c)
    s.credential_id = None
    s.connection_id = c.id
    s.status = "completed"
    s.completed_at = utc_now()
    if old:
        await db.execute(delete(WhatsAppCredential).where(WhatsAppCredential.id == old))
    return c.id


async def verify(db: AsyncSession, s: Signup, number: str | None) -> dict[str, Any] | None:
    from src.shared.errors import AppException

    try:
        rows = await meta.numbers(str(s.meta_waba_id), await token(db, s.credential_id, s.store_id))
        eligible = [
            r
            for r in rows
            # Incomplete rows must not prevent selecting a valid sibling number.
            if isinstance(r, dict)
            and r.get("is_on_biz_app") is True
            and r.get("platform_type") == "CLOUD_API"
            and all(
                isinstance(r.get(k), str) and r[k].strip() for k in ("id", "display_phone_number")
            )
            and (r.get("verified_name") is None or isinstance(r["verified_name"], str))
        ]
        held = set(
            await db.scalars(
                select(Connection.meta_phone_number_id).where(
                    Connection.meta_phone_number_id.in_([r["id"] for r in eligible]),
                    Connection.store_id != s.store_id,
                    Connection.status != "retired",
                )
            )
        )
        choices = [
            {
                "phone_number_id": r["id"],
                "display_phone_number": r["display_phone_number"],
                "verified_name": r.get("verified_name"),
            }
            for r in eligible
            if r["id"] not in held
            and (not number or r["id"] == number)
            and (s.candidate_phone_number_ids is None or r["id"] in s.candidate_phone_number_ids)
        ]
        if not choices:
            raise sessions.fail(
                "number_unavailable" if held else "no_business_app_number", 409 if held else 422
            )
        if len(choices) > 1 or (s.candidate_phone_number_ids and not number):
            s.candidate_phone_number_ids = [item["phone_number_id"] for item in choices]
            s.status = "choosing_number"
            await db.commit()
            return {"status": "choose_number", "numbers": choices}
        async with db.begin_nested():
            cid = await reserve(db, s, choices[0])
    except (AppException, IntegrityError, meta.MetaError, ValueError) as exc:
        if isinstance(exc, IntegrityError):
            await db.refresh(s)
        error = (
            exc
            if isinstance(exc, AppException)
            else sessions.fail("number_unavailable")
            if isinstance(exc, IntegrityError)
            else sessions.fail("verification_failed", 422)
        )
        await sessions.finish(db, s, "failed", error.code)
        await db.commit()
        raise error from None
    await db.commit()
    await provision(db, cid)
    return None


async def sweep() -> None:
    async with async_session_factory() as db, db.begin():
        expired = await db.scalars(
            select(Signup)
            .where(
                Signup.status.in_(["open", "choosing_number", "processing"]),
                Signup.expires_at <= func.now(),
            )
            .with_for_update(skip_locked=True)
        )
        for s in expired:
            await sessions.finish(db, s, "expired")
        deadline = (Connection.provisioning_step.notin_(["synced", "ready"])) & (
            Connection.provisioning_deadline <= func.now()
        )
        stalled = (Connection.status == "provisioning") & (
            Connection.last_progress_at < func.now() - text("interval '15 minutes'")
        )
        # Select candidates only. Disconnect commits the retirement before
        # contacting Meta, so each route needs its own lock and transaction.
        due = (Connection.status != "retired") & (deadline | stalled)
        candidates = list(await db.scalars(select(Connection.id).where(due)))

    for cid in candidates:
        async with async_session_factory() as db:
            # A retry may have advanced this route since the initial scan.
            c = await db.scalar(
                select(Connection)
                .where(Connection.id == cid, due)
                .with_for_update(skip_locked=True)
            )
            if not c:
                continue
            if (
                c.provisioning_step not in ("synced", "ready")
                and c.provisioning_deadline <= utc_now()
            ):
                await disconnect(db, c, "sync_deadline_missed")
            else:
                c.status = "needs_attention"
                c.last_error_code = "stalled"
                await db.commit()


async def run_forever() -> None:
    while True:
        try:
            await sweep()
        except Exception:
            logging.getLogger(__name__).warning("WhatsApp expiry sweep failed")
        await asyncio.sleep(60)


async def disconnect(db: AsyncSession, c: Connection, reason: str) -> None:
    waba = c.meta_waba_id
    try:
        secret = await token(db, c.credential_ref, c.store_id)
    except ValueError:
        secret = None
    await retire(db, c, reason)
    await db.commit()
    if not secret:
        return
    # The local decision is final even if Meta has already revoked the token.
    async with db.begin():
        await lock_waba(db, waba)
        other = await db.scalar(
            select(Connection.id)
            .where(
                Connection.meta_waba_id == waba, Connection.status.in_(["active", "provisioning"])
            )
            .limit(1)
        )
        if not other:
            try:
                await meta.request("DELETE", f"{waba}/subscribed_apps", secret)
            except meta.MetaError:
                logging.getLogger(__name__).warning(
                    "WhatsApp unsubscribe failed for route %s", c.id
                )
