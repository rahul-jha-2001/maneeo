import base64
import json
import re
import uuid
from datetime import date, datetime
from typing import Any
from zoneinfo import ZoneInfo

from sqlalchemy import and_, case, func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.models import Bill, BillSettlement
from src.customers.models import Customer
from src.customers.schemas import CustomerListResponse, CustomerResponse, CustomerSummaryResponse
from src.shared.errors import (
    CustomerNotFoundException,
    CustomerPhoneConflictException,
    ValidationException,
)
from src.shared.models import utc_now
from src.shared.security import normalize_phone_number
from src.shared.sql_filters import escape_like
from src.shared.transaction_locks import acquire_text_advisory_locks
from src.stores.dependencies import TenantContext

_KOLKATA = ZoneInfo("Asia/Kolkata")
_CUSTOMER_SORTS = frozenset(
    {"outstanding_desc", "recent_purchase_desc", "created_at_desc", "name_asc"}
)


def kolkata_today() -> date:
    return datetime.now(_KOLKATA).date()


def _encode_customer_cursor(sort: str, value: Any, customer_id: uuid.UUID) -> str:
    payload = {"sort": sort, "value": value, "id": str(customer_id)}
    raw_json = json.dumps(payload, separators=(",", ":"))
    return base64.urlsafe_b64encode(raw_json.encode("utf-8")).decode("utf-8").rstrip("=")


def _decode_customer_cursor(cursor: str, expected_sort: str) -> tuple[Any, uuid.UUID]:
    try:
        padded = cursor + "=" * (-len(cursor) % 4)
        raw_json = base64.urlsafe_b64decode(padded.encode("utf-8")).decode("utf-8")
        data = json.loads(raw_json)
        if not isinstance(data, dict):
            raise ValueError("Cursor must be a JSON object")
        if data.get("sort") != expected_sort:
            raise ValueError("Incompatible sort in cursor")
        return data["value"], uuid.UUID(data["id"])
    except Exception as err:
        raise ValidationException("Invalid customers cursor", code="invalid_cursor") from err


def _decode_int_cursor(cursor: str, expected_sort: str) -> tuple[int, uuid.UUID]:
    value, customer_id = _decode_customer_cursor(cursor, expected_sort)
    try:
        return int(value), customer_id
    except (TypeError, ValueError) as err:
        raise ValidationException("Invalid customers cursor", code="invalid_cursor") from err


def _decode_datetime_cursor(
    cursor: str, expected_sort: str, *, allow_none: bool
) -> tuple[datetime | None, uuid.UUID]:
    value, customer_id = _decode_customer_cursor(cursor, expected_sort)
    if value is None:
        if allow_none:
            return None, customer_id
        raise ValidationException("Invalid customers cursor", code="invalid_cursor")
    try:
        return datetime.fromisoformat(value), customer_id
    except (TypeError, ValueError) as err:
        raise ValidationException("Invalid customers cursor", code="invalid_cursor") from err


def _summary_query(tenant: TenantContext) -> tuple[Any, Any, Any, Any]:
    """Base select over store customers with credit aggregates and last purchase.

    Returns ``(stmt, outstanding_expr, overdue_count_expr, last_purchase_expr)`` so
    callers can order and paginate on the same expressions they project.
    """
    today = kolkata_today()
    overdue_condition = and_(
        BillSettlement.credit_due_date.is_not(None),
        BillSettlement.credit_due_date < today,
    )

    credit_agg = (
        select(
            BillSettlement.customer_id.label("customer_id"),
            func.sum(BillSettlement.amount_due_paise).label("outstanding_credit_paise"),
            func.count().label("outstanding_bill_count"),
            func.coalesce(
                func.sum(case((overdue_condition, BillSettlement.amount_due_paise), else_=0)),
                0,
            ).label("overdue_credit_paise"),
            func.coalesce(func.sum(case((overdue_condition, 1), else_=0)), 0).label(
                "overdue_bill_count"
            ),
        )
        .where(
            BillSettlement.store_id == tenant.store_id,
            BillSettlement.method == "credit",
            BillSettlement.status == "outstanding",
            BillSettlement.customer_id.is_not(None),
        )
        .group_by(BillSettlement.customer_id)
        .subquery()
    )
    purchase_agg = (
        select(
            BillSettlement.customer_id.label("customer_id"),
            func.max(Bill.created_at).label("last_purchase_at"),
        )
        .join(Bill, Bill.id == BillSettlement.bill_id)
        .where(
            BillSettlement.store_id == tenant.store_id,
            BillSettlement.customer_id.is_not(None),
        )
        .group_by(BillSettlement.customer_id)
        .subquery()
    )

    outstanding_expr = func.coalesce(credit_agg.c.outstanding_credit_paise, 0)
    overdue_count_expr = func.coalesce(credit_agg.c.overdue_bill_count, 0)
    last_purchase_expr = purchase_agg.c.last_purchase_at

    stmt = (
        select(
            Customer.id,
            Customer.phone_number,
            Customer.display_name,
            Customer.created_at,
            outstanding_expr.label("outstanding_credit_paise"),
            func.coalesce(credit_agg.c.outstanding_bill_count, 0).label("outstanding_bill_count"),
            func.coalesce(credit_agg.c.overdue_credit_paise, 0).label("overdue_credit_paise"),
            overdue_count_expr.label("overdue_bill_count"),
            last_purchase_expr.label("last_purchase_at"),
        )
        .outerjoin(credit_agg, credit_agg.c.customer_id == Customer.id)
        .outerjoin(purchase_agg, purchase_agg.c.customer_id == Customer.id)
        .where(Customer.store_id == tenant.store_id)
    )
    return stmt, outstanding_expr, overdue_count_expr, last_purchase_expr


def _row_to_summary(row: Any) -> CustomerSummaryResponse:
    return CustomerSummaryResponse(
        id=row["id"],
        phone_number=row["phone_number"],
        display_name=row["display_name"],
        outstanding_credit_paise=int(row["outstanding_credit_paise"]),
        outstanding_bill_count=int(row["outstanding_bill_count"]),
        overdue_credit_paise=int(row["overdue_credit_paise"]),
        overdue_bill_count=int(row["overdue_bill_count"]),
        last_purchase_at=row["last_purchase_at"],
    )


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
    async def list_customers(
        db: AsyncSession,
        tenant: TenantContext,
        q: str | None = None,
        credit_state: str = "all",
        sort: str = "outstanding_desc",
        limit: int = 50,
        cursor: str | None = None,
    ) -> CustomerListResponse:
        if sort not in _CUSTOMER_SORTS:
            raise ValidationException(f"Unsupported sort: {sort}", code="invalid_sort")

        limit = min(max(1, limit), 100)
        stmt, outstanding_expr, overdue_count_expr, last_purchase_expr = _summary_query(tenant)

        if credit_state == "has_credit":
            stmt = stmt.where(outstanding_expr > 0)
        elif credit_state == "overdue":
            stmt = stmt.where(overdue_count_expr > 0)

        if q and q.strip():
            term = q.strip()
            conditions = [Customer.display_name.ilike(f"%{escape_like(term)}%", escape="\\")]
            digits = re.sub(r"\D", "", term)
            if digits:
                conditions.append(Customer.phone_number.ilike(f"%{digits}%"))
            stmt = stmt.where(or_(*conditions))

        if sort == "outstanding_desc":
            if cursor:
                value, cursor_id = _decode_int_cursor(cursor, sort)
                stmt = stmt.where(
                    or_(
                        outstanding_expr < value,
                        and_(outstanding_expr == value, Customer.id < cursor_id),
                    )
                )
            stmt = stmt.order_by(outstanding_expr.desc(), Customer.id.desc())
        elif sort == "recent_purchase_desc":
            if cursor:
                cursor_time, cursor_id = _decode_datetime_cursor(cursor, sort, allow_none=True)
                if cursor_time is None:
                    stmt = stmt.where(and_(last_purchase_expr.is_(None), Customer.id < cursor_id))
                else:
                    stmt = stmt.where(
                        or_(
                            last_purchase_expr < cursor_time,
                            last_purchase_expr.is_(None),
                            and_(last_purchase_expr == cursor_time, Customer.id < cursor_id),
                        )
                    )
            stmt = stmt.order_by(last_purchase_expr.desc().nulls_last(), Customer.id.desc())
        elif sort == "created_at_desc":
            if cursor:
                cursor_time, cursor_id = _decode_datetime_cursor(cursor, sort, allow_none=False)
                assert cursor_time is not None
                stmt = stmt.where(
                    or_(
                        Customer.created_at < cursor_time,
                        and_(Customer.created_at == cursor_time, Customer.id < cursor_id),
                    )
                )
            stmt = stmt.order_by(Customer.created_at.desc(), Customer.id.desc())
        else:  # name_asc
            if cursor:
                cursor_value, cursor_id = _decode_customer_cursor(cursor, sort)
                cursor_name = str(cursor_value)
                stmt = stmt.where(
                    or_(
                        Customer.display_name > cursor_name,
                        and_(Customer.display_name == cursor_name, Customer.id > cursor_id),
                    )
                )
            stmt = stmt.order_by(Customer.display_name.asc(), Customer.id.asc())

        rows = (await db.execute(stmt.limit(limit + 1))).mappings().all()
        has_next = len(rows) > limit
        page = rows[:limit]

        next_cursor: str | None = None
        if has_next and page:
            last = page[-1]
            if sort == "outstanding_desc":
                raw_value: Any = int(last["outstanding_credit_paise"])
            elif sort == "recent_purchase_desc":
                raw_value = (
                    last["last_purchase_at"].isoformat()
                    if last["last_purchase_at"] is not None
                    else None
                )
            elif sort == "created_at_desc":
                raw_value = last["created_at"].isoformat()
            else:
                raw_value = last["display_name"]
            next_cursor = _encode_customer_cursor(sort, raw_value, last["id"])

        return CustomerListResponse(
            items=[_row_to_summary(row) for row in page],
            next_cursor=next_cursor,
        )

    @staticmethod
    async def get_customer_summary(
        db: AsyncSession,
        tenant: TenantContext,
        customer_id: uuid.UUID,
    ) -> CustomerSummaryResponse:
        stmt, _, _, _ = _summary_query(tenant)
        stmt = stmt.where(Customer.id == customer_id)
        row = (await db.execute(stmt)).mappings().first()
        if row is None:
            raise CustomerNotFoundException()
        return _row_to_summary(row)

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
