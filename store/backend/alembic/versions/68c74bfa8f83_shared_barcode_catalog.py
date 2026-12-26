"""shared_barcode_catalog

Revision ID: 68c74bfa8f83
Revises: 0b3b78c33ecc
Create Date: 2026-10-12 16:43:47.610926

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "68c74bfa8f83"
down_revision: str | Sequence[str] | None = "0b3b78c33ecc"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "shared_barcode_catalog_sources",
        sa.Column("key", sa.String(length=64), nullable=False),
        sa.Column("display_name", sa.String(length=255), nullable=False),
        sa.Column("licence_name", sa.String(length=255), nullable=False),
        sa.Column("licence_url", sa.String(length=512), nullable=True),
        sa.Column("attribution_text", sa.Text(), nullable=True),
        sa.Column("permitted_use", sa.String(length=20), nullable=False, server_default="pending"),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.PrimaryKeyConstraint("key"),
        sa.CheckConstraint(
            "permitted_use IN ('pending', 'approved', 'blocked')",
            name="chk_shared_barcode_sources_permitted_use",
        ),
    )

    op.create_table(
        "shared_barcode_catalog_entries",
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("code", sa.String(length=64), nullable=False),
        sa.Column("suggested_name", sa.String(length=255), nullable=False),
        sa.Column("brand", sa.String(length=255), nullable=True),
        sa.Column("suggested_category", sa.String(length=100), nullable=True),
        sa.Column("net_content_value", sa.Integer(), nullable=True),
        sa.Column("net_content_unit", sa.String(length=20), nullable=True),
        sa.Column("source_key", sa.String(length=64), nullable=False),
        sa.Column("source_record_ref", sa.String(length=512), nullable=True),
        sa.Column("confidence", sa.String(length=20), nullable=False),
        sa.Column("last_verified_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("first_ingested_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("status", sa.String(length=20), nullable=False, server_default="active"),
        sa.PrimaryKeyConstraint("id"),
        sa.ForeignKeyConstraint(
            ["source_key"],
            ["shared_barcode_catalog_sources.key"],
            name="fk_shared_catalog_entries_source_key",
            ondelete="RESTRICT",
        ),
        sa.UniqueConstraint("code", "source_key", name="uq_shared_catalog_entries_code_source"),
        sa.CheckConstraint(
            "confidence IN ('high', 'medium', 'low')",
            name="chk_shared_catalog_entries_confidence",
        ),
        sa.CheckConstraint(
            "status IN ('active', 'withdrawn')",
            name="chk_shared_catalog_entries_status",
        ),
        sa.CheckConstraint(
            "net_content_unit IS NULL OR net_content_unit IN ('gram', 'millilitre', 'piece')",
            name="chk_shared_catalog_entries_net_content_unit",
        ),
    )
    op.create_index(
        "ix_shared_barcode_catalog_entries_code",
        "shared_barcode_catalog_entries",
        ["code"],
    )
    op.create_index(
        "ix_shared_barcode_catalog_entries_source_key",
        "shared_barcode_catalog_entries",
        ["source_key"],
    )

    op.create_foreign_key(
        "fk_barcode_assignments_catalog_entry",
        "store_barcode_assignments",
        "shared_barcode_catalog_entries",
        ["catalog_entry_id"],
        ["id"],
        ondelete="SET NULL",
    )


def downgrade() -> None:
    op.drop_constraint(
        "fk_barcode_assignments_catalog_entry",
        "store_barcode_assignments",
        type_="foreignkey",
    )
    op.drop_index(
        "ix_shared_barcode_catalog_entries_source_key",
        table_name="shared_barcode_catalog_entries",
    )
    op.drop_index(
        "ix_shared_barcode_catalog_entries_code",
        table_name="shared_barcode_catalog_entries",
    )
    op.drop_table("shared_barcode_catalog_entries")
    op.drop_table("shared_barcode_catalog_sources")
