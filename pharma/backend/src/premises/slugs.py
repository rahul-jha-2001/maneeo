import re
import secrets
import string
import unicodedata

from src.shared.errors import Unprocessable

RESERVED_SLUGS: frozenset[str] = frozenset(
    {"app", "api", "p", "admin", "www", "static", "assets", "health"}
)
SLUG_RE = r"^[a-z0-9](?:[a-z0-9-]{1,58}[a-z0-9])$"
_SLUG_PATTERN = re.compile(SLUG_RE)
_NON_ALNUM = re.compile(r"[^a-z0-9]+")
_RANDOM_ALPHABET = string.ascii_lowercase + string.digits


def _random_fallback_slug() -> str:
    suffix = "".join(secrets.choice(_RANDOM_ALPHABET) for _ in range(6))
    return f"pharmacy-{suffix}"


def make_slug(name: str) -> str:
    ascii_name = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode("ascii")
    slug = _NON_ALNUM.sub("-", ascii_name.lower()).strip("-")
    slug = slug[:60].rstrip("-")
    if len(slug) < 3 or slug in RESERVED_SLUGS or not _SLUG_PATTERN.fullmatch(slug):
        return _random_fallback_slug()
    return slug


def validate_slug(slug: str) -> str:
    if slug in RESERVED_SLUGS or not _SLUG_PATTERN.fullmatch(slug):
        raise Unprocessable(
            "invalid_slug",
            "Slug must be 3-60 lowercase letters, digits or hyphens and cannot be reserved",
        )
    return slug


def suffixed_slug(base: str, index: int) -> str:
    suffix = f"-{index}"
    prefix = base[: 60 - len(suffix)].rstrip("-")
    return f"{prefix}{suffix}"
