import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import DateTime, ForeignKey, Index, Integer, String
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, TimestampMixin, UUIDPrimaryKeyMixin


class ImportJob(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "import_jobs"
    __table_args__ = (
        Index("ix_import_jobs_premises_created", "premises_id", "created_at"),
        Index("ix_import_jobs_premises_sha_status", "premises_id", "file_sha256", "status"),
    )

    premises_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("pharma.premises.id", ondelete="CASCADE"),
        nullable=False,
    )
    file_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("pharma.files.id", ondelete="RESTRICT"),
        nullable=False,
    )
    file_sha256: Mapped[str] = mapped_column(String(64), nullable=False)
    mode: Mapped[str] = mapped_column(String(24), nullable=False)
    column_mapping: Mapped[dict[str, int]] = mapped_column(JSONB, nullable=False)
    status: Mapped[str] = mapped_column(String(24), default="previewed", nullable=False)
    row_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    error_rows: Mapped[list[dict[str, Any]]] = mapped_column(JSONB, default=list, nullable=False)
    parsed_rows: Mapped[list[dict[str, Any]]] = mapped_column(JSONB, default=list, nullable=False)
    duplicate_of_job_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("pharma.import_jobs.id", ondelete="SET NULL"),
        nullable=True,
    )
    result: Mapped[dict[str, int] | None] = mapped_column(JSONB, nullable=True)
    applied_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    actor: Mapped[str] = mapped_column(String(128), nullable=False)
