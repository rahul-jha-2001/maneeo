"""The address of a shop's public page, which is also prefilled into Meta's signup."""

import re
import secrets

from src.shared.config import get_settings

# No 0/o, 1/i/l: the address may be read out or typed by hand.
ALPHABET = "abcdefghjkmnpqrstuvwxyz23456789"


# The database's own default, used only by an API image older than this column.
PUBLIC_SLUG_FALLBACK = "'shop-' || substr(md5(random()::text || clock_timestamp()::text), 1, 8)"


def new_public_slug(name: str) -> str:
    base = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")[:40].strip("-") or "shop"
    return base + "-" + "".join(secrets.choice(ALPHABET) for _ in range(4))


def shop_page_url(slug: str) -> str:
    return get_settings().SHOP_PAGE_BASE_URL.rstrip("/") + "/s/" + slug
