import uuid

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.customers.models import Customer
from src.customers.schemas import CustomerResponse
from src.shared.errors import (
    CustomerNotFoundException,
    CustomerPhoneConflictException,
    ValidationException,
)
from src.shared.models import utc_now
from src.shared.security import normalize_phone_number
from src.shared.transaction_locks import acquire_text_advisory_locks
from src.stores.dependencies import TenantContext


class CustomerService:
    @staticmethod
    async def lookup_by_phone(
        db: AsyncSession,
        tenant: TenantContext,
        phone_number: str,
    ) -> CustomerResponse:
        normalized_phone = normalize_phone_number(phone_number)
        customer = await db.scalar(
            select(Customer).where(
                Customer.store_id == tenant.store_id,
                Customer.phone_number == normalized_phone,
            )
        )
        if not customer:
            raise CustomerNotFoundException()
        return CustomerResponse.model_validate(customer)

    @staticmethod
    async def upsert_for_checkout(
        db: AsyncSession,
        *,
        store_id: uuid.UUID,
        phone_number: str,
        display_name: str,
    ) -> Customer:
        normalized_phone = normalize_phone_number(phone_number)
        trimmed_name = display_name.strip()
        if not trimmed_name or len(trimmed_name) > 120:
            raise ValidationException("display_name must be between 1 and 120 characters")

        await acquire_text_advisory_locks(db, [f"customer:{store_id}:{normalized_phone}"])

        customer = await db.scalar(
            select(Customer).where(
                Customer.store_id == store_id,
                Customer.phone_number == normalized_phone,
            )
        )
        if not customer:
            customer = Customer(
                store_id=store_id,
                phone_number=normalized_phone,
                display_name=trimmed_name,
            )
            db.add(customer)
            try:
                await db.flush()
            except IntegrityError as err:
                if "uq_customers_store_phone" in str(err) or "unique" in str(err).lower():
                    raise CustomerPhoneConflictException() from err
                raise
        elif customer.display_name != trimmed_name:
            customer.display_name = trimmed_name
            customer.updated_at = utc_now()
            try:
                await db.flush()
            except IntegrityError as err:
                if "uq_customers_store_phone" in str(err) or "unique" in str(err).lower():
                    raise CustomerPhoneConflictException() from err
                raise

        return customer
