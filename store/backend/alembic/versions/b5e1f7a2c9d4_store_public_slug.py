"""Give every store the address of its public page

Revision ID: b5e1f7a2c9d4
Revises: 9c4f1d2e8a3b
Create Date: 2026-12-29 00:00:00.000000

"""

import re
import secrets
from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "b5e1f7a2c9d4"
down_revision: str | Sequence[str] | None = "9c4f1d2e8a3b"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def _slug(name: str) -> str:
    # A frozen copy of src.stores.public_page.new_public_slug.
    base = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")[:40].strip("-") or "shop"
    return base + "-" + "".join(secrets.choice("abcdefghjkmnpqrstuvwxyz23456789") for _ in range(4))


def upgrade() -> None:
    """Upgrade schema."""
    op.add_column("stores", sa.Column("public_slug", sa.String(length=64), nullable=True))
    connection = op.get_bind()
    used: set[str] = set()
    for store_id, name in connection.execute(sa.text("SELECT id, name FROM stores")).all():
        slug = _slug(name)
        while slug in used:
            slug = _slug(name)
        used.add(slug)
        connection.execute(
            sa.text("UPDATE stores SET public_slug = :slug WHERE id = :id"),
            {"slug": slug, "id": store_id},
        )
    op.alter_column(
        "stores",
        "public_slug",
        nullable=False,
        # An API image older than this column can still create stores.
        server_default=sa.text("'shop-' || substr(md5(random()::text || clock_timestamp()::text), 1, 8)"),
    )
    op.create_unique_constraint("stores_public_slug_key", "stores", ["public_slug"])


def downgrade() -> None:
    """Downgrade schema."""
    op.drop_constraint("stores_public_slug_key", "stores", type_="unique")
    op.drop_column("stores", "public_slug")
