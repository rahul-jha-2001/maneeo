import uuid
from datetime import datetime

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    Integer,
    LargeBinary,
    String,
    UniqueConstraint,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, UUIDPrimaryKeyMixin, utc_now

MAX_IMAGES_PER_PRODUCT = 5
MAX_STORED_BYTES = 524288


class ProductImage(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "product_images"
    __table_args__ = (
        ForeignKeyConstraint(
            ["product_id", "store_id"],
            ["products.id", "products.store_id"],
            ondelete="CASCADE",
            name="fk_product_images_product_store",
        ),
        UniqueConstraint("product_id", "content_sha256", name="uq_product_images_product_sha"),
        UniqueConstraint(
            "product_id",
            "position",
            name="uq_product_images_product_position",
            deferrable=True,
            initially="DEFERRED",
        ),
        CheckConstraint(
            f"position >= 0 AND position < {MAX_IMAGES_PER_PRODUCT}",
            name="chk_product_images_position_range",
        ),
        CheckConstraint(
            f"byte_size > 0 AND byte_size <= {MAX_STORED_BYTES}",
            name="chk_product_images_byte_size",
        ),
        Index("ix_product_images_product_id", "product_id"),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    product_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    # Blobs are deferred so metadata queries (list/reorder/delete/dedupe) never pull them.
    content: Mapped[bytes] = mapped_column(LargeBinary, nullable=False, deferred=True)
    thumbnail: Mapped[bytes] = mapped_column(LargeBinary, nullable=False, deferred=True)
    embedding: Mapped[bytes | None] = mapped_column(LargeBinary, nullable=True, deferred=True)
    embedding_model: Mapped[str | None] = mapped_column(String(64), nullable=True)
    content_type: Mapped[str] = mapped_column(String(32), nullable=False)
    width: Mapped[int] = mapped_column(Integer, nullable=False)
    height: Mapped[int] = mapped_column(Integer, nullable=False)
    byte_size: Mapped[int] = mapped_column(Integer, nullable=False)
    content_sha256: Mapped[str] = mapped_column(String(64), nullable=False)
    position: Mapped[int] = mapped_column(Integer, nullable=False)
    created_by_user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now, nullable=False
    )
