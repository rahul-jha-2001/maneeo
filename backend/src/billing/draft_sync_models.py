import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    UniqueConstraint,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, TimestampMixin


class BillDraftOperation(Base, TimestampMixin):
    __tablename__ = "bill_draft_operations"
    __table_args__ = (
        UniqueConstraint(
            "device_id", "device_sequence", name="uq_bill_draft_operations_device_sequence"
        ),
        Index(
            "ix_bill_draft_operations_store_bill_processed", "store_id", "bill_id", "processed_at"
        ),
        CheckConstraint(
            "device_sequence > 0", name="chk_bill_draft_operations_device_sequence_positive"
        ),
        CheckConstraint(
            "operation_type IN "
            "('create','rename','add_line','change_quantity','remove_line','cancel')",
            name="chk_bill_draft_operations_operation_type",
        ),
        CheckConstraint(
            "status IN ('applied','rejected','conflict')",
            name="chk_bill_draft_operations_status",
        ),
    )

    operation_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), primary_key=True, nullable=False
    )
    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("stores.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    bill_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    device_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    device_sequence: Mapped[int] = mapped_column(BigInteger, nullable=False)
    operation_type: Mapped[str] = mapped_column(String(32), nullable=False)
    base_version: Mapped[int | None] = mapped_column(Integer, nullable=True)
    request_hash: Mapped[str] = mapped_column(String(128), nullable=False)
    status: Mapped[str] = mapped_column(String(16), nullable=False)
    result_version: Mapped[int | None] = mapped_column(Integer, nullable=True)
    result_body: Mapped[dict[str, Any] | None] = mapped_column(JSONB, nullable=True)
    error_code: Mapped[str | None] = mapped_column(String(64), nullable=True)
    error_details: Mapped[dict[str, Any] | None] = mapped_column(JSONB, nullable=True)
    occurred_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    processed_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=text("now()")
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=text("now()")
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=text("now()"),
        onupdate=text("now()"),
    )
