import uuid

from sqlalchemy import CheckConstraint, ForeignKey, String
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, TimestampMixin, VersionMixin


class StorePaymentProfile(Base, TimestampMixin, VersionMixin):
    __tablename__ = "store_payment_profiles"
    __table_args__ = (
        CheckConstraint(
            "(upi_vpa IS NULL AND upi_payee_name IS NULL) "
            "OR (upi_vpa IS NOT NULL AND upi_payee_name IS NOT NULL)",
            name="chk_store_payment_profiles_both_or_none",
        ),
    )

    store_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("stores.id", ondelete="CASCADE"), primary_key=True
    )
    upi_vpa: Mapped[str | None] = mapped_column(String(255), nullable=True)
    upi_payee_name: Mapped[str | None] = mapped_column(String(80), nullable=True)
