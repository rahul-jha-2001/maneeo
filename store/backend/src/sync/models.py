import uuid
from datetime import datetime

from sqlalchemy import BigInteger, CheckConstraint, DateTime, ForeignKey, func, text
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, utc_now


class StoreSyncState(Base):
    """Per-store dataset revision counters.

    Exactly one row exists per store. Revisions are opaque positive ``BIGINT``
    counters that start at ``1`` and only ever increase.
    """

    __tablename__ = "store_sync_states"
    __table_args__ = (
        CheckConstraint(
            "catalog_revision > 0",
            name="chk_store_sync_states_catalog_revision_positive",
        ),
        CheckConstraint(
            "stock_revision > 0",
            name="chk_store_sync_states_stock_revision_positive",
        ),
        CheckConstraint(
            "embedding_revision > 0",
            name="chk_store_sync_states_embedding_revision_positive",
        ),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="CASCADE"),
        primary_key=True,
    )
    catalog_revision: Mapped[int] = mapped_column(
        BigInteger,
        default=1,
        server_default=text("1"),
        nullable=False,
    )
    stock_revision: Mapped[int] = mapped_column(
        BigInteger,
        default=1,
        server_default=text("1"),
        nullable=False,
    )
    embedding_revision: Mapped[int] = mapped_column(
        BigInteger,
        default=1,
        server_default=text("1"),
        nullable=False,
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now,
        onupdate=utc_now,
        server_default=func.now(),
        nullable=False,
    )
