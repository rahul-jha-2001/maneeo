"""store_barcode_assignments

Revision ID: 0b3b78c33ecc
Revises: 73c1987d2eb0
Create Date: 2026-10-12 15:56:18.618918

"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "0b3b78c33ecc"
down_revision: str | Sequence[str] | None = "73c1987d2eb0"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_unique_constraint("uq_products_id_store", "products", ["id", "store_id"])
    op.create_unique_constraint(
        "uq_selling_options_id_product_store",
        "selling_options",
        ["id", "product_id", "store_id"],
    )

    op.create_table(
        "store_barcode_assignments",
        sa.Column("id", sa.UUID(), nullable=False),
        sa.Column("store_id", sa.UUID(), nullable=False),
        sa.Column("code", sa.String(length=64), nullable=False),
        sa.Column("product_id", sa.UUID(), nullable=False),
        sa.Column("selling_option_id", sa.UUID(), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.text("true")),
        sa.Column("origin", sa.String(length=20), nullable=False, server_default="manual"),
        sa.Column("catalog_entry_id", sa.UUID(), nullable=True),
        sa.Column("created_by_user_id", sa.UUID(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("deactivated_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("deactivated_by_user_id", sa.UUID(), nullable=True),
        sa.CheckConstraint(
            "origin IN ('manual', 'catalog_import')",
            name="chk_store_barcode_assignments_origin",
        ),
        sa.ForeignKeyConstraint(["store_id"], ["stores.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(
            ["product_id", "store_id"],
            ["products.id", "products.store_id"],
            name="fk_barcode_assignments_product_store",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["selling_option_id", "product_id", "store_id"],
            ["selling_options.id", "selling_options.product_id", "selling_options.store_id"],
            name="fk_barcode_assignments_option_product_store",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(["created_by_user_id"], ["users.id"], ondelete="RESTRICT"),
        sa.ForeignKeyConstraint(["deactivated_by_user_id"], ["users.id"], ondelete="SET NULL"),
        sa.PrimaryKeyConstraint("id"),
    )

    op.create_index(
        "ix_store_barcode_assignments_store_id",
        "store_barcode_assignments",
        ["store_id"],
    )
    op.create_index(
        "ix_store_barcode_assignments_code",
        "store_barcode_assignments",
        ["code"],
    )
    op.create_index(
        "ix_store_barcode_assignments_product_id",
        "store_barcode_assignments",
        ["product_id"],
    )
    op.create_index(
        "ix_store_barcode_assignments_selling_option_id",
        "store_barcode_assignments",
        ["selling_option_id"],
    )
    op.create_index(
        "uq_barcode_assignments_store_code",
        "store_barcode_assignments",
        ["store_id", "code"],
        unique=True,
        postgresql_where=sa.text("is_active = true"),
    )
    op.create_index(
        "uq_barcode_assignments_store_product",
        "store_barcode_assignments",
        ["store_id", "product_id"],
        unique=True,
        postgresql_where=sa.text("is_active = true AND selling_option_id IS NULL"),
    )
    op.create_index(
        "uq_barcode_assignments_store_option",
        "store_barcode_assignments",
        ["store_id", "selling_option_id"],
        unique=True,
        postgresql_where=sa.text("is_active = true AND selling_option_id IS NOT NULL"),
    )

    op.execute("""
        INSERT INTO store_barcode_assignments
          (id, store_id, code, product_id, selling_option_id, is_active, origin, created_by_user_id, created_at)
        SELECT gen_random_uuid(), p.store_id, p.barcode, p.id, NULL, true, 'manual',
               COALESCE(
                 (SELECT m.user_id FROM store_memberships m
                   WHERE m.store_id = p.store_id AND m.membership_type = 'owner' LIMIT 1),
                 (SELECT m.user_id FROM store_memberships m
                   WHERE m.store_id = p.store_id LIMIT 1),
                 (SELECT u.id FROM users u LIMIT 1)
               ),
               now()
        FROM products p WHERE p.barcode IS NOT NULL;
    """)


def downgrade() -> None:
    op.drop_table("store_barcode_assignments")
    op.drop_constraint(
        "uq_selling_options_id_product_store",
        "selling_options",
        type_="unique",
    )
    op.drop_constraint("uq_products_id_store", "products", type_="unique")
