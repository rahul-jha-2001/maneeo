import hashlib
import hmac
import secrets
import uuid
from datetime import timedelta
from typing import Any

from sqlalchemy import delete, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.shared.config import get_settings
from src.shared.errors import AppException
from src.shared.idempotency import IdempotencyClaim, ScopedIdempotency, canonical_hash
from src.shared.models import utc_now
from src.stores.dependencies import TenantContext

from . import credentials, meta_client
from .models import StoreWhatsAppConnection as Connection
from .models import WhatsAppCredential
from .models import WhatsAppSignupSession as Signup


def fail(code: str = "wrong_state", status: int = 409) -> AppException:
    return AppException(code, "WhatsApp setup could not continue.", status)


def digest(value: str) -> bytes:
    return hashlib.sha256(value.encode()).digest()


def sign(value: str) -> str:
    key = get_settings().WHATSAPP_APP_SECRET
    if not key or not key.get_secret_value():
        raise fail("not_configured", 503)
    return hmac.digest(key.get_secret_value().encode(), value.encode(), "sha256").hex()


async def claim(
    db: AsyncSession, tenant: TenantContext, key: uuid.UUID, route: str, method: str = "POST"
) -> IdempotencyClaim:
    return await ScopedIdempotency.claim(
        db,
        "store",
        str(tenant.store_id),
        method,
        route,
        key,
        canonical_hash({"user": str(tenant.user_id)}),
        user_id=tenant.user_id,
        store_id=tenant.store_id,
    )


async def start(db: AsyncSession, tenant: TenantContext, key: uuid.UUID) -> dict[str, Any]:
    # Reject incomplete configuration before claiming a key or issuing a handoff.
    settings = get_settings()
    try:
        credentials.validate_signup_config(settings)
    except ValueError:
        raise fail("not_configured", 503) from None
    base = settings.PUBLIC_BASE_URL.rstrip("/")
    if not base.startswith("https://"):
        raise fail("not_configured", 503)
    record = await claim(db, tenant, key, "/api/v1/stores/current/whatsapp/signup-sessions")
    session_id = uuid.uuid4() if record.is_owner else uuid.UUID(str(record.response_body))
    # Deterministic replay without storing a redeemable URL in idempotency_records.
    secret = sign(f"whatsapp-handoff:{session_id}:{key}")
    if record.is_owner:
        now = utc_now()
        signup = Signup(
            id=session_id,
            store_id=tenant.store_id,
            initiated_by_user_id=tenant.user_id,
            handoff_digest=digest(secret),
            created_at=now,
            expires_at=now + timedelta(minutes=45),
        )
        db.add(signup)
        await ScopedIdempotency.complete(db, record, 201, str(session_id))
        await db.commit()
    else:
        existing = await db.get(Signup, session_id)
        if not existing or existing.handoff_digest != digest(secret):
            raise fail()
        signup = existing
    return {
        "session_id": session_id,
        "expires_at": signup.expires_at,
        "launch_url": f"{base}/whatsapp/onboarding#session={session_id}&handoff={secret}",
    }


async def finish(db: AsyncSession, s: Signup, status: str, reason: str | None = None) -> None:
    credential = s.credential_id
    s.credential_id = None
    s.status = status
    s.last_error_code = reason
    s.completed_at = utc_now()
    await db.flush()
    if credential:
        await db.execute(delete(WhatsAppCredential).where(WhatsAppCredential.id == credential))


async def check_expiry(db: AsyncSession, s: Signup) -> None:
    if s.expires_at <= utc_now():
        if s.status in ("open", "choosing_number"):
            await finish(db, s, "expired")
            await db.commit()
        raise fail("expired", 410)


async def handoff(db: AsyncSession, sid: uuid.UUID, secret: str) -> tuple[Signup, str]:
    s = await db.get(Signup, sid, with_for_update=True)
    if not s or not hmac.compare_digest(s.handoff_digest, digest(secret)):
        raise fail("invalid_handoff", 403)
    await check_expiry(db, s)
    if s.handoff_used_at or s.status != "open":
        raise fail("handoff_used")
    cookie = secrets.token_urlsafe(32)
    s.browser_session_digest = digest(cookie)
    s.handoff_used_at = utc_now()
    await db.commit()
    return s, cookie


async def browser(db: AsyncSession, cookie: str, csrf: str) -> Signup:
    if not cookie or not hmac.compare_digest(sign("csrf:" + cookie).encode(), csrf.encode()):
        raise fail("csrf", 403)
    s = await db.scalar(
        select(Signup).where(Signup.browser_session_digest == digest(cookie)).with_for_update()
    )
    if not s:
        raise fail("invalid_session", 403)
    await check_expiry(db, s)
    return s


async def exchange(
    store_id: uuid.UUID, code: str, redirect_uri: str | None = None
) -> WhatsAppCredential:
    return credentials.seal(store_id, await meta_client.exchange(code, redirect_uri))


def redirect_uri() -> str:
    return get_settings().PUBLIC_BASE_URL.rstrip("/") + "/whatsapp/onboarding"


def state(cookie: str) -> str:
    return sign("oauth-state:" + cookie)


async def join(
    db: AsyncSession,
    s: Signup,
    *,
    code: str | None = None,
    waba: str | None = None,
    number: str | None = None,
    redirect: str | None = None,
) -> tuple[int, dict[str, Any]]:
    from . import provisioning

    if waba and s.meta_waba_id and waba != s.meta_waba_id:
        raise fail()
    if number:
        if s.status != "choosing_number" or number not in (s.candidate_phone_number_ids or []):
            raise fail()
    elif s.status == "choosing_number" and waba:
        return 200, await provisioning.verify(db, s, None) or {"status": "processing"}
    elif s.status != "open":
        return 200, {"status": s.status, "error_code": s.last_error_code}
    if code and not s.credential_id:
        try:
            credential = await exchange(s.store_id, code, redirect)
        except (ValueError, meta_client.MetaError):
            await finish(db, s, "failed", "exchange_failed")
            await db.commit()
            raise fail("exchange_failed", 502) from None
        db.add(credential)
        await db.flush()
        s.credential_id = credential.id
        # The code is single-use. Persist its grant before any network lookup.
        await db.commit()
        await db.refresh(s, with_for_update=True)
        await check_expiry(db, s)
        if s.status != "open":
            return 200, {"status": s.status, "error_code": s.last_error_code}
    if waba:
        s.meta_waba_id = waba
    if s.credential_id and s.meta_waba_id:
        s.status = "processing"
        s.processing_started_at = utc_now()
        await db.flush()
        picker = await provisioning.verify(db, s, number)
        if picker and not code:
            return 200, picker
    await db.commit()
    return (200, {"status": "code_received"}) if code else (202, {"status": "processing"})


async def returned(db: AsyncSession, s: Signup, code: str) -> tuple[int, dict[str, Any]]:
    """Finish a same-tab signup: Meta sent the browser back with only a code."""
    from . import provisioning

    status, data = await join(db, s, code=code, redirect=redirect_uri())
    if data.get("status") != "code_received":
        return status, data
    # No popup message carries the WABA here. The token's granted assets name it.
    try:
        waba = await meta_client.granted_waba(
            await provisioning.token(db, s.credential_id, s.store_id)
        )
    except (ValueError, meta_client.MetaError):
        await finish(db, s, "failed", "verification_failed")
        await db.commit()
        raise fail("verification_failed", 422) from None
    # The lookup ran unlocked. A concurrent replay must find this session already moved on.
    await db.refresh(s, with_for_update=True)
    return await join(db, s, waba=waba)


async def status(db: AsyncSession, store_id: uuid.UUID) -> dict[str, Any]:
    c = await db.scalar(
        select(Connection).where(Connection.store_id == store_id, Connection.status != "retired")
    )
    return {
        "status": ("connecting" if c.status == "provisioning" else c.status)
        if c
        else "disconnected",
        "connection_id": c.id if c else None,
        "display_phone_number": c.display_phone_number if c else None,
        "verified_name": c.verified_name if c else None,
        "first_reply_verified_at": c.first_reply_verified_at if c else None,
        "error_code": c.last_error_code if c else None,
        "next_action": "connect"
        if not c
        else next_action(c.last_error_code)
        if c.status == "needs_attention"
        else None,
    }


def next_action(code: str | None) -> str:
    action = meta_client.ACTIONS.get(int(code)) if code and code.isdecimal() else None
    return (
        action if action in ("reauthorize", "add_payment_method", "open_business_app") else "retry"
    )
