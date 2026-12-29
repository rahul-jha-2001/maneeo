import hmac
import uuid
from html import escape
from pathlib import Path
from typing import Annotated, Any

from fastapi import APIRouter, Depends, Request, Response
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import User
from src.shared.config import get_settings
from src.shared.database import get_db_session
from src.shared.dependencies import require_idempotency_key
from src.shared.idempotency import ScopedIdempotency
from src.shared.models import utc_now
from src.stores.dependencies import TenantContext, get_current_tenant, require_store_owner
from src.stores.models import Store
from src.stores.public_page import shop_page_url

from . import schemas, sessions
from .meta_client import ACTIONS
from .models import WhatsAppSignupSession

ROOT = "/api/v1/stores/current/whatsapp"
PAGE = "/whatsapp/onboarding"
COOKIE = "maneeo_wa"
router = APIRouter()
DB = Annotated[AsyncSession, Depends(get_db_session)]
Owner = Annotated[TenantContext, Depends(require_store_owner)]
Key = Annotated[uuid.UUID, Depends(require_idempotency_key)]


def require_bot() -> None:
    if not get_settings().BOT_ENABLED:
        raise sessions.fail("bot_disabled", 503)


@router.post(ROOT + "/signup-sessions", status_code=201, dependencies=[Depends(require_bot)])
async def start(body: schemas.Empty, db: DB, owner: Owner, key: Key) -> dict[str, Any]:
    return await sessions.start(db, owner, key)


@router.get(ROOT)
async def status(db: DB, tenant: TenantContext = Depends(get_current_tenant)) -> dict[str, Any]:
    return await sessions.status(db, tenant.store_id)


def origin(request: Request) -> None:
    expected = get_settings().PUBLIC_BASE_URL.rstrip("/")
    if not expected or request.headers.get("origin") != expected:
        raise sessions.fail("origin", 403)


@router.post(PAGE + "/handoff", dependencies=[Depends(origin), Depends(require_bot)])
async def handoff(body: schemas.Handoff, db: DB, response: Response) -> dict[str, Any]:
    s, cookie = await sessions.handoff(db, body.session_id, body.handoff_secret.get_secret_value())
    response.set_cookie(COOKIE, cookie, path=PAGE, secure=True, httponly=True, samesite="strict")
    store = await db.get(Store, s.store_id)
    assert store
    owner = await db.get(User, s.initiated_by_user_id)
    return {
        "store_name": store.name,
        "csrf_token": sessions.sign("csrf:" + cookie),
        "state": sessions.state(cookie),
        "redirect_uri": sessions.redirect_uri(),
        "setup": {"business": business(store, owner.phone_number if owner else "")},
    }


def business(store: Store, phone: str) -> dict[str, Any]:
    """Prefill for Meta's new-business form; the owner can still edit it."""
    data: dict[str, Any] = {
        "name": store.name[:75],
        "website": shop_page_url(store.public_slug),
        "address": {"country": "IN"},
        "timezone": "UTC+05:30",
    }
    if phone.startswith("+91"):
        data["phone"] = {"code": 91, "number": phone.removeprefix("+91")}
    return data


async def browser(request: Request, db: DB, _: None = Depends(origin)) -> WhatsAppSignupSession:
    return await sessions.browser(
        db, request.cookies.get(COOKIE, ""), request.headers.get("X-CSRF-Token", "")
    )


Session = Annotated[WhatsAppSignupSession, Depends(browser)]


@router.post(PAGE + "/code", dependencies=[Depends(require_bot)])
async def code(body: schemas.Code, db: DB, s: Session) -> Response:
    status, data = await sessions.join(db, s, code=body.code.get_secret_value())
    return JSONResponse(data, status)


@router.post(PAGE + "/return", dependencies=[Depends(require_bot)])
async def returned(body: schemas.Return, request: Request, db: DB, s: Session) -> Response:
    # The state proves this browser started the signup the code belongs to.
    expected = sessions.state(request.cookies.get(COOKIE, ""))
    if not hmac.compare_digest(expected.encode(), body.state.get_secret_value().encode()):
        raise sessions.fail("state", 403)
    status, data = await sessions.returned(db, s, body.code.get_secret_value())
    return JSONResponse(data, status)


@router.post(PAGE + "/complete", dependencies=[Depends(require_bot)])
async def complete(body: schemas.Complete, db: DB, s: Session) -> Response:
    status, data = await sessions.join(db, s, waba=body.waba_id)
    return JSONResponse(data, status)


@router.post(PAGE + "/select", dependencies=[Depends(require_bot)])
async def choose(body: schemas.Selection, db: DB, s: Session) -> Response:
    status, data = await sessions.join(db, s, number=body.phone_number_id)
    return JSONResponse(data, status)


@router.post(PAGE + "/cancel")
async def cancel(body: schemas.Empty, db: DB, s: Session) -> dict[str, str]:
    if s.status not in ("open", "choosing_number"):
        raise sessions.fail()
    await sessions.finish(db, s, "cancelled")
    await db.commit()
    return {"status": s.status}


@router.post(PAGE + "/error")
async def error(body: schemas.SignupError, db: DB, s: Session) -> dict[str, str]:
    if s.status not in ("open", "choosing_number"):
        raise sessions.fail()
    await sessions.finish(db, s, "failed", str(body.error_code))
    await db.commit()
    return {"status": s.status, "reason": ACTIONS.get(body.error_code, "unknown")}


@router.post(
    ROOT + "/connections/{cid}/retry", status_code=202, dependencies=[Depends(require_bot)]
)
async def retry(cid: uuid.UUID, db: DB, owner: Owner, key: Key) -> dict[str, str]:
    from . import provisioning
    from .models import StoreWhatsAppConnection

    record = await sessions.claim(db, owner, key, f"{ROOT}/connections/{cid}/retry")
    if record.is_owner:
        c = await db.get(StoreWhatsAppConnection, cid, with_for_update=True)
        if not c or c.store_id != owner.store_id:
            raise sessions.fail("not_found", 404)
        if c.status not in ("provisioning", "needs_attention"):
            raise sessions.fail()
        c.status = "provisioning"
        c.last_progress_at = utc_now()
        await ScopedIdempotency.complete(db, record, 202, "processing")
        await db.commit()
        await provisioning.provision(db, cid)
    return {"status": "processing"}


@router.delete(ROOT + "/connections/{cid}", status_code=204)
async def disconnect(cid: uuid.UUID, db: DB, owner: Owner, key: Key) -> Response:
    from sqlalchemy import select

    from . import provisioning
    from .models import StoreWhatsAppConnection as Connection

    record = await sessions.claim(db, owner, key, f"{ROOT}/connections/{cid}", "DELETE")
    if not record.is_owner:
        return Response(status_code=204)
    c = await db.scalar(
        select(Connection)
        .where(Connection.id == cid, Connection.store_id == owner.store_id)
        .with_for_update()
    )
    if not c:
        raise sessions.fail("not_found", 404)
    await ScopedIdempotency.complete(db, record, 204, "")
    if c.status == "retired":
        # The store-scoped lookup already proved ownership. Leave any replacement alone.
        await db.commit()
    else:
        await provisioning.disconnect(db, c, "owner_disconnect")
    return Response(status_code=204)


STATIC = Path(__file__).with_name("static")


@router.get(PAGE, response_class=HTMLResponse)
async def page() -> str:
    settings = get_settings()
    return (
        (STATIC / "index.html")
        .read_text()
        .replace("APP_ID", escape(settings.META_APP_ID))
        .replace("CONFIG_ID", escape(settings.META_ES_CONFIG_ID))
        .replace("GRAPH_VERSION", escape(settings.WHATSAPP_GRAPH_VERSION))
    )


@router.get(PAGE + "/page.mjs")
async def page_js() -> FileResponse:
    return FileResponse(STATIC / "page.mjs", media_type="text/javascript")
