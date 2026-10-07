import uuid

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.catalog.models import Product
from src.inventory.models import InventoryLedgerEntry
from src.inventory.schemas import (
    LedgerEntryResponse,
    StockAdjustmentRequest,
    StockAdjustmentResponse,
)
from src.shared.errors import (
    NotFoundException,
    ValidationException,
)
from src.shared.idempotency import ScopedIdempotency, canonical_hash
from src.stores.dependencies import TenantContext


class InventoryService:
    @staticmethod
    async def adjust_stock(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        request: StockAdjustmentRequest,
        idempotency_key: uuid.UUID,
    ) -> StockAdjustmentResponse:
        request_hash = canonical_hash(
            {"delta": request.delta_base_quantity, "type": request.type, "reason": request.reason}
        )

        # Check scoped idempotency
        cached_body = await ScopedIdempotency.check(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template="/api/v1/products/{id}/stock-adjustments",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
        )
        if cached_body is not None:
            return StockAdjustmentResponse.model_validate_json(cached_body)

        # Lock product row
        product = await db.scalar(
            select(Product)
            .where(Product.id == product_id, Product.store_id == tenant.store_id)
            .with_for_update()
        )
        if not product:
            raise NotFoundException("Product not found")

        previous_stock = product.stock_base_quantity
        new_stock = previous_stock + request.delta_base_quantity
        if new_stock < 0:
            raise ValidationException(
                f"Adjustment of {request.delta_base_quantity} would result in negative stock "
                f"({new_stock} < 0). Current available: {previous_stock}."
            )

        ledger_entry = InventoryLedgerEntry(
            store_id=tenant.store_id,
            product_id=product.id,
            delta_base_quantity=request.delta_base_quantity,
            type=request.type,
            reason=request.reason,
            actor_user_id=tenant.user_id,
            idempotency_key=idempotency_key,
        )
        db.add(ledger_entry)

        product.stock_base_quantity = new_stock
        product.version += 1
        await db.flush()

        response = StockAdjustmentResponse(
            product_id=product.id,
            previous_stock_base_quantity=previous_stock,
            new_stock_base_quantity=new_stock,
            ledger_entry=LedgerEntryResponse(
                id=ledger_entry.id,
                product_id=ledger_entry.product_id,
                delta_base_quantity=ledger_entry.delta_base_quantity,
                type=ledger_entry.type,
                reason=ledger_entry.reason,
                bill_id=ledger_entry.bill_id,
                created_at=ledger_entry.created_at,
            ),
        )

        ScopedIdempotency.record(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template="/api/v1/products/{id}/stock-adjustments",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            response_code=200,
            response_body=response.model_dump_json(),
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )

        await db.commit()
        return response

    @staticmethod
    async def get_ledger(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
    ) -> list[LedgerEntryResponse]:
        product = await db.scalar(
            select(Product.id).where(Product.id == product_id, Product.store_id == tenant.store_id)
        )
        if not product:
            raise NotFoundException("Product not found")

        stmt = (
            select(InventoryLedgerEntry)
            .where(
                InventoryLedgerEntry.store_id == tenant.store_id,
                InventoryLedgerEntry.product_id == product_id,
            )
            .order_by(InventoryLedgerEntry.created_at.desc())
        )
        entries = (await db.scalars(stmt)).all()
        return [
            LedgerEntryResponse(
                id=e.id,
                product_id=e.product_id,
                delta_base_quantity=e.delta_base_quantity,
                type=e.type,
                reason=e.reason,
                bill_id=e.bill_id,
                created_at=e.created_at,
            )
            for e in entries
        ]
