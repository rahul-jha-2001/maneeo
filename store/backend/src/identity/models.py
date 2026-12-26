from sqlalchemy import Boolean, Index, Text
from sqlalchemy.orm import Mapped, mapped_column

from src.shared.models import Base, TimestampMixin, UUIDPrimaryKeyMixin


class User(Base, UUIDPrimaryKeyMixin, TimestampMixin):
    __tablename__ = "users"
    __table_args__ = (
        Index("ix_users_firebase_uid", "firebase_uid", unique=True),
        Index("ix_users_phone_number", "phone_number", unique=True),
    )

    firebase_uid: Mapped[str] = mapped_column(
        Text,
        unique=True,
        nullable=False,
    )
    phone_number: Mapped[str] = mapped_column(
        Text,
        unique=True,
        nullable=False,
    )
    display_name: Mapped[str] = mapped_column(
        Text,
        nullable=False,
    )
    is_active: Mapped[bool] = mapped_column(
        Boolean,
        default=True,
        nullable=False,
    )
