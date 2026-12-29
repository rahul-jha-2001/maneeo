"""Each shop's public page: no sign-in, no JavaScript."""

import re
from html import escape
from typing import Annotated

from fastapi import APIRouter, Depends
from fastapi.responses import HTMLResponse
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.onboarding.models import StoreWhatsAppConnection
from src.shared.database import get_db_session
from src.stores.models import Store

router = APIRouter()

HEADERS = {
    "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; "
    "base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
    "Cache-Control": "public, max-age=300",
    "Referrer-Policy": "strict-origin-when-cross-origin",
}

PAGE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title} · Maneeo</title>
<style>
body{{margin:0;background:#f7f8f5;color:#182d29;font:1rem/1.55 system-ui,sans-serif}}
main{{max-width:27rem;margin:9vh auto;padding:1.5rem;text-align:center}}
h1{{font-size:2rem;line-height:1.15;letter-spacing:-.04em;overflow-wrap:anywhere}}
a{{color:#115741}}
.chat{{display:block;padding:1rem;border-radius:.8rem;background:#115741;color:white;font-weight:600;text-decoration:none}}
footer{{margin-top:3rem;font-size:.875rem}}
</style>
</head>
<body><main>
<h1>{heading}</h1>
{button}<footer><a href="https://maneeo.shop">Made with Maneeo</a></footer>
</main></body>
</html>
"""


@router.get("/s/{slug}", response_class=HTMLResponse)
async def shop_page(
    slug: str, db: Annotated[AsyncSession, Depends(get_db_session)]
) -> HTMLResponse:
    store = await db.scalar(select(Store).where(Store.public_slug == slug))
    if not store:
        missing = PAGE.format(title="Page not found", heading="Page not found", button="")
        return HTMLResponse(missing, 404, HEADERS)
    number = await db.scalar(
        select(StoreWhatsAppConnection.display_phone_number).where(
            StoreWhatsAppConnection.store_id == store.id,
            StoreWhatsAppConnection.status == "active",
        )
    )
    digits = re.sub(r"[^0-9]", "", number or "")
    button = f'<a class="chat" href="https://wa.me/{digits}">Chat on WhatsApp</a>\n'
    name = escape(store.name)
    page = PAGE.format(title=name, heading=name, button=button if digits else "")
    return HTMLResponse(page, headers=HEADERS)
