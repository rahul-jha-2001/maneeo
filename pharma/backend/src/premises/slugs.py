import re
import secrets
import unicodedata

from src.shared.errors import Unprocessable

RESERVED_SLUGS: frozenset[str] = frozenset(
    {"app", "api", "p", "admin", "www", "static", "assets", "health"}
)
SLUG_RE = r"^[a-z0-9](?:[a-z0-9-]{1,58}[a-z0-9])$"
_SLUG_PATTERN = re.compile(SLUG_RE)
_NON_ALNUM = re.compile(r"[^a-z0-9]+")
# No 0/o or 1/l/i, so a code can be read out over the phone.
CODE_ALPHABET = "abcdefghjkmnpqrstuvwxyz23456789"
CODE_LENGTH = 6
_NAME_PART_MAX = 60 - CODE_LENGTH - 1
NAME_PART_FALLBACK = "pharmacy"


def make_slug(name: str) -> str:
    """The readable part of a shop's link, from its name.

    Mirrored by slugFor in frontend/pharma/src/js/preview.js.
    """
    ascii_name = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode("ascii")
    slug = _NON_ALNUM.sub("-", ascii_name.lower()).strip("-")
    slug = slug[:_NAME_PART_MAX].rstrip("-")
    if len(slug) < 3 or slug in RESERVED_SLUGS or not _SLUG_PATTERN.fullmatch(slug):
        return NAME_PART_FALLBACK
    return slug


def new_slug(name: str) -> str:
    """A new shop's link: its name plus a random code, so two shops with
    the same name never share one, and nobody lands on the other by
    guessing a number."""
    code = "".join(secrets.choice(CODE_ALPHABET) for _ in range(CODE_LENGTH))
    return f"{make_slug(name)}-{code}"


def validate_slug(slug: str) -> str:
    if slug in RESERVED_SLUGS or not _SLUG_PATTERN.fullmatch(slug):
        raise Unprocessable(
            "invalid_slug",
            "Slug must be 3-60 lowercase letters, digits or hyphens and cannot be reserved",
        )
    return slug
