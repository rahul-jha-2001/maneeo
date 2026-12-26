from datetime import datetime

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    Integer,
    String,
    Text,
    UniqueConstraint,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from src.shared.models import Base, UUIDPrimaryKeyMixin, utc_now


class SharedBarcodeCatalogSource(Base):
    __tablename__ = "shared_barcode_catalog_sources"
    __table_args__ = (
        CheckConstraint(
            "permitted_use IN ('pending', 'approved', 'blocked')",
            name="chk_shared_barcode_sources_permitted_use",
        ),
    )

    key: Mapped[str] = mapped_column(String(64), primary_key=True)
    display_name: Mapped[str] = mapped_column(String(255), nullable=False)
    licence_name: Mapped[str] = mapped_column(String(255), nullable=False)
    licence_url: Mapped[str | None] = mapped_column(String(512), nullable=True)
    attribution_text: Mapped[str | None] = mapped_column(Text, nullable=True)
    permitted_use: Mapped[str] = mapped_column(
        String(20),
        nullable=False,
        default="pending",
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now,
        nullable=False,
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now,
        onupdate=utc_now,
        nullable=False,
    )


class SharedBarcodeCatalogEntry(Base, UUIDPrimaryKeyMixin):
    __tablename__ = "shared_barcode_catalog_entries"
    __table_args__ = (
        UniqueConstraint("code", "source_key", name="uq_shared_catalog_entries_code_source"),
        CheckConstraint(
            "confidence IN ('high', 'medium', 'low')",
            name="chk_shared_catalog_entries_confidence",
        ),
        CheckConstraint(
            "status IN ('active', 'withdrawn')",
            name="chk_shared_catalog_entries_status",
        ),
        CheckConstraint(
            "net_content_unit IS NULL OR net_content_unit IN ('gram', 'millilitre', 'piece')",
            name="chk_shared_catalog_entries_net_content_unit",
        ),
    )

    code: Mapped[str] = mapped_column(String(64), nullable=False, index=True)
    suggested_name: Mapped[str] = mapped_column(String(255), nullable=False)
    brand: Mapped[str | None] = mapped_column(String(255), nullable=True)
    suggested_category: Mapped[str | None] = mapped_column(String(100), nullable=True)
    net_content_value: Mapped[int | None] = mapped_column(Integer, nullable=True)
    net_content_unit: Mapped[str | None] = mapped_column(String(20), nullable=True)
    source_key: Mapped[str] = mapped_column(
        String(64),
        ForeignKey("shared_barcode_catalog_sources.key", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    source_record_ref: Mapped[str | None] = mapped_column(String(512), nullable=True)
    confidence: Mapped[str] = mapped_column(String(20), nullable=False)
    last_verified_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    first_ingested_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now,
        nullable=False,
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now,
        onupdate=utc_now,
        nullable=False,
    )
    status: Mapped[str] = mapped_column(
        String(20),
        default="active",
        nullable=False,
    )

    source: Mapped[SharedBarcodeCatalogSource] = relationship("SharedBarcodeCatalogSource")
