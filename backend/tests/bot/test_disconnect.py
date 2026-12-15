import asyncio
import uuid

import httpx
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.models import BotChatMessage, BotConversation
from src.bot.onboarding.models import StoreWhatsAppConnection as Connection
from src.bot.onboarding.models import WhatsAppCredential
from src.bot.whatsapp.client import CloudApiClient
from src.bot.whatsapp.sender import WhatsAppSender
from src.shared.database import async_session_factory
from tests.bot.test_signup_provisioning import Meta, signup
from tests.bot.test_signup_provisioning import meta as meta
from tests.bot.test_signup_sessions import ROOT
from tests.bot.test_signup_sessions import browser as browser
from tests.orders_flow import store


async def disconnect(client: httpx.AsyncClient, h: dict[str, str], cid: uuid.UUID) -> int:
    return (
        await client.delete(
            f"{ROOT}/connections/{cid}", headers={**h, "Idempotency-Key": str(uuid.uuid4())}
        )
    ).status_code


async def pending(db: AsyncSession, c: Connection) -> BotChatMessage:
    chat = BotConversation(
        store_id=c.store_id, customer_phone="+919800000001", whatsapp_connection_id=c.id
    )
    db.add(chat)
    await db.flush()

    def row(direction: str) -> BotChatMessage:
        return BotChatMessage(
            store_id=c.store_id,
            conversation_id=chat.id,
            whatsapp_connection_id=c.id,
            direction=direction,
            body="hi",
            kind="text",
            send_status="pending" if direction == "out" else None,
        )

    out = row("out")
    db.add_all([row("in"), out])
    await db.commit()
    return out


async def test_repeat_and_stale_disconnect(
    browser: httpx.AsyncClient, db: AsyncSession, meta: Meta
) -> None:
    _, h = await store(browser)
    await signup(browser, h)
    c = await db.scalar(select(Connection))
    assert c
    msg = await pending(db, c)
    for _ in range(2):
        assert await disconnect(browser, h, c.id) == 204
    await db.refresh(msg)
    assert msg.send_status == "failed" and not meta.subscribed
    assert not await db.scalar(select(WhatsAppCredential))
    await signup(browser, h)
    assert await disconnect(browser, h, c.id) == 204
    assert meta.subscribed


async def test_shared_waba(browser: httpx.AsyncClient, db: AsyncSession, meta: Meta) -> None:
    _, h = await store(browser)
    await signup(browser, h)
    c = await db.scalar(select(Connection))
    assert c
    _, other = await store(browser)
    meta.ids = ["102"]
    await signup(browser, other)
    assert await disconnect(browser, other, c.id) == 404
    assert await disconnect(browser, h, c.id) == 204
    assert meta.subscribed


async def test_inflight_send_finishes_first(
    browser: httpx.AsyncClient, db: AsyncSession, meta: Meta
) -> None:
    _, h = await store(browser)
    await signup(browser, h)
    c = await db.scalar(select(Connection))
    assert c
    msg = await pending(db, c)
    entered = asyncio.Event()
    release = asyncio.Event()

    async def send(req: httpx.Request) -> httpx.Response:
        entered.set()
        await asyncio.wait_for(release.wait(), 5)
        return httpx.Response(200, json={"messages": [{"id": "sent"}]})

    cloud = CloudApiClient("v23.0", transport=httpx.MockTransport(send))
    sending = asyncio.create_task(WhatsAppSender(async_session_factory, cloud).run_once())
    await asyncio.wait_for(entered.wait(), 5)
    deleting = asyncio.create_task(disconnect(browser, h, c.id))
    await asyncio.sleep(0.1)
    waiting = not deleting.done()
    release.set()
    assert await sending == 1
    assert await deleting == 204 and waiting
    await db.refresh(msg)
    assert msg.send_status == "sent"
    await cloud.aclose()


async def test_admin_retirement(browser: httpx.AsyncClient, db: AsyncSession, meta: Meta) -> None:
    from src.admin import commands

    _, h = await store(browser)
    await signup(browser, h)
    c = await db.scalar(select(Connection))
    assert c
    assert str(c.id) in (await commands.whatsapp_list(db))[0]
    await commands.whatsapp_retire(db, c.id, "support")
    await db.refresh(c)
    assert c.status == "retired" and c.retired_reason == "support"
    assert (await signup(browser, h)).status_code == 202
