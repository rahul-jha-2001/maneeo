"""Framework-neutral draft command rules shared by the REST routes and draft sync.

Every method applies exactly one draft mutation to an already-open session and
flushes it, but never commits. The caller owns the transaction and the
idempotency boundary so the batch synchronizer can wrap each command in a
savepoint while the online routes keep their existing claim/complete/commit
sequence.
"""

import uuid
from dataclasses import dataclass

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.billing.models import Bill, BillLine
from src.catalog.models import Product, SellingOption
from src.shared.errors import (
    ConflictException,
    DraftOwnedByAnotherDeviceException,
    InvalidFixedQuantityException,
    NotFoundException,
    ProductInactiveException,
    SellingOptionInactiveException,
    ValidationException,
    VersionConflictException,
)
from src.shared.models import utc_now
from src.shared.money import price_for_base_quantity
from src.stores.models import Store


@dataclass(frozen=True)
class DraftCommandContext:
    """Tenant identity plus the optional co-ordinating device for one command."""

    store_id: uuid.UUID
    user_id: uuid.UUID
    device_id: uuid.UUID | None = None


def _require_whole_packs(kind: str, base_quantity: int, pack_base_quantity: int) -> None:
    if kind == "fixed" and base_quantity % pack_base_quantity != 0:
        raise InvalidFixedQuantityException(
            message="This option is sold in whole packs",
            details={"pack_base_quantity": pack_base_quantity},
        )


class DraftCommandService:
    @staticmethod
    def _enforce_ownership_mismatch(bill: Bill, device_id: uuid.UUID | None) -> None:
        """Reject a device that does not own an already-owned draft."""
        if bill.owner_device_id is not None and bill.owner_device_id != device_id:
            raise DraftOwnedByAnotherDeviceException()

    @staticmethod
    def _claim_if_unowned(bill: Bill, device_id: uuid.UUID | None) -> None:
        """A null-owned legacy draft is claimed by the first device-aware mutation."""
        if bill.owner_device_id is None and device_id is not None:
            bill.owner_device_id = device_id

    @staticmethod
    def _check_version(bill: Bill, expected_version: int | None) -> None:
        if expected_version is not None and bill.version != expected_version:
            raise VersionConflictException(
                message="Resource version conflict",
                details={"current_version": bill.version},
            )

    @staticmethod
    async def _lock_bill(
        db: AsyncSession, ctx: DraftCommandContext, bill_id: uuid.UUID
    ) -> Bill | None:
        return await db.scalar(
            select(Bill)
            .options(selectinload(Bill.lines))
            .where(Bill.id == bill_id, Bill.store_id == ctx.store_id)
            .with_for_update()
        )

    @staticmethod
    async def _load_draft(
        db: AsyncSession,
        ctx: DraftCommandContext,
        bill_id: uuid.UUID,
        expected_version: int | None,
    ) -> Bill:
        bill = await DraftCommandService._lock_bill(db, ctx, bill_id)
        if not bill:
            raise NotFoundException("Bill not found")
        if bill.status != "draft":
            raise ConflictException(
                code="bill_not_draft",
                message=f"Cannot modify bill in status '{bill.status}'",
            )
        DraftCommandService._enforce_ownership_mismatch(bill, ctx.device_id)
        DraftCommandService._check_version(bill, expected_version)
        DraftCommandService._claim_if_unowned(bill, ctx.device_id)
        return bill

    @staticmethod
    async def _finish(
        db: AsyncSession,
        bill: Bill,
        device_sequence: int | None,
    ) -> None:
        bill.version += 1
        bill.updated_at = utc_now()
        if device_sequence is not None:
            bill.last_device_sequence = device_sequence
        await db.flush()

    @staticmethod
    def _recompute_total(bill: Bill) -> None:
        bill.total_paise = sum(item.line_total_paise for item in bill.lines)

    @staticmethod
    async def _get_line(bill: Bill, line_id: uuid.UUID) -> BillLine:
        line = next((item for item in bill.lines if item.id == line_id), None)
        if not line:
            raise NotFoundException("Bill line not found")
        return line

    @staticmethod
    async def _drop_line(db: AsyncSession, bill: Bill, line: BillLine) -> None:
        bill.lines.remove(line)
        await db.delete(line)

    @staticmethod
    async def create(
        db: AsyncSession,
        ctx: DraftCommandContext,
        bill_id: uuid.UUID | None = None,
        display_name: str | None = None,
        device_sequence: int | None = None,
    ) -> Bill:
        resolved_id = bill_id if bill_id is not None else uuid.uuid4()
        if await db.get(Bill, resolved_id) is not None:
            raise ConflictException(
                code="bill_already_exists",
                message="A bill with this id already exists",
            )

        # Lock the store to serialize human bill-number allocation within it.
        store = await db.scalar(select(Store).where(Store.id == ctx.store_id).with_for_update())
        if not store:
            raise NotFoundException("Store not found")

        max_num = await db.scalar(
            select(func.coalesce(func.max(Bill.number), 0)).where(Bill.store_id == ctx.store_id)
        )
        next_number = (max_num or 0) + 1

        bill = Bill(
            id=resolved_id,
            store_id=ctx.store_id,
            number=next_number,
            status="draft",
            display_name=display_name,
            total_paise=0,
            version=1,
            creator_user_id=ctx.user_id,
            owner_device_id=ctx.device_id,
            last_device_sequence=device_sequence,
            lines=[],
        )
        db.add(bill)
        await db.flush()
        return bill

    @staticmethod
    async def rename(
        db: AsyncSession,
        ctx: DraftCommandContext,
        bill_id: uuid.UUID,
        display_name: str | None,
        expected_version: int | None,
        device_sequence: int | None = None,
    ) -> Bill:
        bill = await DraftCommandService._load_draft(db, ctx, bill_id, expected_version)
        bill.display_name = display_name
        await DraftCommandService._finish(db, bill, device_sequence)
        return bill

    @staticmethod
    async def add_line(
        db: AsyncSession,
        ctx: DraftCommandContext,
        bill_id: uuid.UUID,
        selling_option_id: uuid.UUID,
        base_quantity: int,
        expected_version: int | None,
        product_id: uuid.UUID | None = None,
        line_id: uuid.UUID | None = None,
        device_sequence: int | None = None,
    ) -> Bill:
        bill = await DraftCommandService._load_draft(db, ctx, bill_id, expected_version)

        selling_opt = await db.scalar(
            select(SellingOption).where(
                SellingOption.id == selling_option_id,
                SellingOption.store_id == ctx.store_id,
            )
        )
        if not selling_opt:
            raise NotFoundException("Selling option not found")
        if not selling_opt.is_active:
            raise SellingOptionInactiveException("Selling option is inactive")

        _require_whole_packs(
            selling_opt.kind,
            base_quantity,
            selling_opt.base_units_per_input_unit,
        )

        if product_id and selling_opt.product_id != product_id:
            raise ValidationException("Selling option does not belong to the specified product")

        product = await db.scalar(
            select(Product).where(
                Product.id == selling_opt.product_id,
                Product.store_id == ctx.store_id,
            )
        )
        if not product:
            raise NotFoundException("Product not found")
        if not product.is_active:
            raise ProductInactiveException()

        existing_line = next(
            (
                item
                for item in bill.lines
                if item.product_id == product.id
                and item.selling_option_id == selling_opt.id
                and item.unit_price_paise == selling_opt.price_paise
                and item.priced_base_quantity == selling_opt.priced_base_quantity
            ),
            None,
        )

        if existing_line:
            combined_qty = existing_line.base_quantity + base_quantity
            existing_line.base_quantity = combined_qty
            existing_line.line_total_paise = price_for_base_quantity(
                base_quantity=combined_qty,
                price_paise=existing_line.unit_price_paise,
                priced_base_quantity=existing_line.priced_base_quantity,
            )
        else:
            line_total = price_for_base_quantity(
                base_quantity=base_quantity,
                price_paise=selling_opt.price_paise,
                priced_base_quantity=selling_opt.priced_base_quantity,
            )
            new_line = BillLine(
                id=line_id if line_id is not None else uuid.uuid4(),
                store_id=ctx.store_id,
                bill_id=bill.id,
                product_id=product.id,
                product_name=product.name,
                selling_option_id=selling_opt.id,
                selling_option_label=selling_opt.label,
                selling_option_kind=selling_opt.kind,
                product_base_unit=product.base_unit,
                base_units_per_input_unit=selling_opt.base_units_per_input_unit,
                base_quantity=base_quantity,
                unit_price_paise=selling_opt.price_paise,
                priced_base_quantity=selling_opt.priced_base_quantity,
                line_total_paise=line_total,
            )
            bill.lines.append(new_line)
            db.add(new_line)

        DraftCommandService._recompute_total(bill)
        await DraftCommandService._finish(db, bill, device_sequence)
        return bill

    @staticmethod
    async def change_quantity(
        db: AsyncSession,
        ctx: DraftCommandContext,
        bill_id: uuid.UUID,
        line_id: uuid.UUID,
        base_quantity: int,
        expected_version: int | None,
        selling_option_id: uuid.UUID | None = None,
        device_sequence: int | None = None,
    ) -> Bill:
        bill = await DraftCommandService._load_draft(db, ctx, bill_id, expected_version)
        line = await DraftCommandService._get_line(bill, line_id)

        target_option_id = selling_option_id
        if base_quantity == 0:
            if target_option_id is not None:
                raise ValidationException(
                    "A line cannot be deleted and re-optioned in one update",
                    code="invalid_bill_line_update",
                )
            await DraftCommandService._drop_line(db, bill, line)
        elif target_option_id is None or target_option_id == line.selling_option_id:
            _require_whole_packs(
                line.selling_option_kind,
                base_quantity,
                line.base_units_per_input_unit,
            )
            line.base_quantity = base_quantity
            line.line_total_paise = price_for_base_quantity(
                base_quantity=base_quantity,
                price_paise=line.unit_price_paise,
                priced_base_quantity=line.priced_base_quantity,
            )
        else:
            target = await db.scalar(
                select(SellingOption).where(
                    SellingOption.id == target_option_id,
                    SellingOption.store_id == ctx.store_id,
                )
            )
            if not target:
                raise NotFoundException("Selling option not found")
            if target.product_id != line.product_id:
                raise ValidationException(
                    "Selling option does not belong to this line's product",
                    code="invalid_selling_option",
                )
            if not target.is_active:
                raise SellingOptionInactiveException("Selling option is inactive")
            target_product = await db.scalar(
                select(Product).where(
                    Product.id == target.product_id,
                    Product.store_id == ctx.store_id,
                )
            )
            if target_product is None or not target_product.is_active:
                raise ProductInactiveException()
            _require_whole_packs(
                target.kind,
                base_quantity,
                target.base_units_per_input_unit,
            )

            # Same semantic line already on the bill: merge into it, as add_line does.
            merge_into = next(
                (
                    item
                    for item in bill.lines
                    if item.id != line.id
                    and item.product_id == line.product_id
                    and item.selling_option_id == target.id
                    and item.unit_price_paise == target.price_paise
                    and item.priced_base_quantity == target.priced_base_quantity
                ),
                None,
            )
            if merge_into is not None:
                merge_into.base_quantity += base_quantity
                merge_into.line_total_paise = price_for_base_quantity(
                    base_quantity=merge_into.base_quantity,
                    price_paise=merge_into.unit_price_paise,
                    priced_base_quantity=merge_into.priced_base_quantity,
                )
                await DraftCommandService._drop_line(db, bill, line)
            else:
                line.selling_option_id = target.id
                line.selling_option_label = target.label
                line.selling_option_kind = target.kind
                line.base_units_per_input_unit = target.base_units_per_input_unit
                line.unit_price_paise = target.price_paise
                line.priced_base_quantity = target.priced_base_quantity
                line.base_quantity = base_quantity
                line.line_total_paise = price_for_base_quantity(
                    base_quantity=base_quantity,
                    price_paise=target.price_paise,
                    priced_base_quantity=target.priced_base_quantity,
                )

        DraftCommandService._recompute_total(bill)
        await DraftCommandService._finish(db, bill, device_sequence)
        return bill

    @staticmethod
    async def remove_line(
        db: AsyncSession,
        ctx: DraftCommandContext,
        bill_id: uuid.UUID,
        line_id: uuid.UUID,
        expected_version: int | None,
        device_sequence: int | None = None,
    ) -> Bill:
        bill = await DraftCommandService._load_draft(db, ctx, bill_id, expected_version)
        line = await DraftCommandService._get_line(bill, line_id)
        await DraftCommandService._drop_line(db, bill, line)
        DraftCommandService._recompute_total(bill)
        await DraftCommandService._finish(db, bill, device_sequence)
        return bill

    @staticmethod
    async def cancel(
        db: AsyncSession,
        ctx: DraftCommandContext,
        bill_id: uuid.UUID,
        expected_version: int | None,
        device_sequence: int | None = None,
    ) -> Bill:
        bill = await DraftCommandService._lock_bill(db, ctx, bill_id)
        if not bill:
            raise NotFoundException("Bill not found")
        if bill.status == "cancelled":
            return bill
        if bill.status != "draft":
            raise ConflictException(
                code="bill_not_draft",
                message=f"Cannot cancel bill in status '{bill.status}'",
            )
        DraftCommandService._enforce_ownership_mismatch(bill, ctx.device_id)
        DraftCommandService._check_version(bill, expected_version)
        DraftCommandService._claim_if_unowned(bill, ctx.device_id)

        bill.status = "cancelled"
        await DraftCommandService._finish(db, bill, device_sequence)
        return bill
