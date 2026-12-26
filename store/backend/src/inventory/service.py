import uuid
from decimal import Decimal, InvalidOperation

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.catalog.models import Product, SellingOption
from src.inventory.models import InventoryLedgerEntry
from src.inventory.schemas import (
    LedgerEntryResponse,
    StockAdjustmentRequest,
    StockAdjustmentResponse,
)
from src.shared.errors import (
    NotFoundException,
    ProductInactiveException,
    ValidationException,
)
from src.shared.idempotency import ScopedIdempotency
from src.shared.observability.tracing import traced
from src.shared.request_hash import canonical_request_hash
from src.stores.dependencies import TenantContext
from src.sync.revisions import flush_sync_changes, mark_sync_changed


def _format_decimal(val: Decimal | None) -> str | None:
    if val is None:
        return None
    normalized = val.normalize()
    return f"{normalized:f}"


class InventoryService:
    @staticmethod
    @traced("InventoryService.adjust_stock")
    async def adjust_stock(
        db: AsyncSession,
        tenant: TenantContext,
        product_id: uuid.UUID,
        request: StockAdjustmentRequest,
        idempotency_key: uuid.UUID,
    ) -> StockAdjustmentResponse:
        request_hash = canonical_request_hash(
            path_params={"product_id": product_id},
            body=request.model_dump(mode="json"),
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="POST",
            route_template="/api/v1/products/{id}/stock-adjustments",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return StockAdjustmentResponse.model_validate_json(claim.response_body)

        # Lock product row
        product = await db.scalar(
            select(Product)
            .where(Product.id == product_id, Product.store_id == tenant.store_id)
            .with_for_update()
        )
        if not product:
            raise NotFoundException("Product not found")
        if not product.is_active and request.type == "addition":
            raise ProductInactiveException()

        receipt_kind: str | None = None
        receipt_selling_option_id: uuid.UUID | None = None
        receipt_input_quantity: Decimal | None = None
        receipt_input_unit: str | None = None
        receipt_unit_label: str | None = None
        receipt_unit_base_quantity: int | None = None
        receipt_total_cost_paise: int | None = None
        receipt_selling_price_paise: int | None = None
        receipt_selling_price_basis_base_quantity: int | None = None
        receipt_primary_selling_option_id: uuid.UUID | None = None
        primary_option: SellingOption | None = None

        if request.receipt is not None:
            if request.receipt.kind == "pack":
                option = await db.scalar(
                    select(SellingOption)
                    .where(
                        SellingOption.id == request.receipt.selling_option_id,
                        SellingOption.product_id == product.id,
                        SellingOption.store_id == tenant.store_id,
                    )
                    .with_for_update()
                )
                if option is None or not option.is_active or option.kind != "fixed":
                    raise ValidationException(
                        message="Invalid or inactive pack selling option for this product",
                        code="invalid_stock_receipt",
                    )
                delta_base_quantity = request.receipt.pack_count * option.base_units_per_input_unit
                receipt_kind = "pack"
                receipt_selling_option_id = option.id
                receipt_input_quantity = Decimal(request.receipt.pack_count)
                receipt_input_unit = None
                receipt_unit_label = option.label
                receipt_unit_base_quantity = option.base_units_per_input_unit
                receipt_total_cost_paise = request.receipt.total_cost_paise

            elif request.receipt.kind == "custom":
                try:
                    qty = Decimal(request.receipt.input_quantity)
                except (InvalidOperation, TypeError):
                    raise ValidationException(
                        message="Invalid numeric quantity in stock receipt",
                        code="invalid_stock_receipt",
                    ) from None
                if qty <= 0:
                    raise ValidationException(
                        message="Stock receipt quantity must be greater than zero",
                        code="invalid_stock_receipt",
                    )

                unit_conversion: dict[str, dict[str, int]] = {
                    "piece": {"piece": 1},
                    "gram": {"gram": 1, "kilogram": 1000},
                    "millilitre": {"millilitre": 1, "litre": 1000},
                }
                allowed_units = unit_conversion.get(product.base_unit, {})
                if request.receipt.input_unit not in allowed_units:
                    raise ValidationException(
                        message=(
                            f"Unit {request.receipt.input_unit} incompatible with "
                            f"product base unit {product.base_unit}"
                        ),
                        code="invalid_stock_receipt",
                    )

                conversion_factor = allowed_units[request.receipt.input_unit]
                delta_dec = qty * Decimal(conversion_factor)
                if delta_dec != delta_dec.to_integral_value() or delta_dec <= 0:
                    raise ValidationException(
                        message="Receipt quantity does not yield positive integer base quantity",
                        code="invalid_stock_receipt",
                    )

                delta_base_quantity = int(delta_dec)
                receipt_kind = "custom"
                receipt_selling_option_id = None
                receipt_input_quantity = qty
                receipt_input_unit = request.receipt.input_unit
                receipt_unit_label = None
                receipt_unit_base_quantity = conversion_factor
                receipt_total_cost_paise = request.receipt.total_cost_paise
            else:
                raise ValidationException(
                    message="Unsupported receipt kind",
                    code="invalid_stock_receipt",
                )

            primary_option = await db.scalar(
                select(SellingOption)
                .where(
                    SellingOption.product_id == product.id,
                    SellingOption.store_id == tenant.store_id,
                    SellingOption.is_active.is_(True),
                )
                .order_by(SellingOption.sort_order, SellingOption.id)
                .limit(1)
                .with_for_update()
            )
            if primary_option is None:
                raise ValidationException(
                    message="Product has no active primary selling option",
                    code="invalid_stock_receipt",
                )
            receipt_selling_price_paise = request.receipt.selling_price_paise
            receipt_selling_price_basis_base_quantity = primary_option.priced_base_quantity
            receipt_primary_selling_option_id = primary_option.id
        else:
            assert request.delta_base_quantity is not None
            delta_base_quantity = request.delta_base_quantity

        previous_stock = product.stock_base_quantity
        new_stock = previous_stock + delta_base_quantity
        if delta_base_quantity < 0 and new_stock < 0:
            raise ValidationException(
                f"Adjustment of {delta_base_quantity} would result in negative stock "
                f"({new_stock} < 0). Current available: {previous_stock}."
            )

        ledger_entry = InventoryLedgerEntry(
            store_id=tenant.store_id,
            product_id=product.id,
            delta_base_quantity=delta_base_quantity,
            type=request.type,
            reason=request.reason,
            actor_user_id=tenant.user_id,
            idempotency_key=idempotency_key,
            receipt_kind=receipt_kind,
            receipt_selling_option_id=receipt_selling_option_id,
            receipt_input_quantity=receipt_input_quantity,
            receipt_input_unit=receipt_input_unit,
            receipt_unit_label=receipt_unit_label,
            receipt_unit_base_quantity=receipt_unit_base_quantity,
            receipt_total_cost_paise=receipt_total_cost_paise,
            receipt_selling_price_paise=receipt_selling_price_paise,
            receipt_selling_price_basis_base_quantity=(receipt_selling_price_basis_base_quantity),
            receipt_primary_selling_option_id=receipt_primary_selling_option_id,
        )
        db.add(ledger_entry)

        product.stock_base_quantity = new_stock
        if request.receipt is not None:
            assert primary_option is not None
            product.cost_price_paise = request.receipt.total_cost_paise
            product.cost_basis_base_quantity = delta_base_quantity
            product.default_selling_price_paise = request.receipt.selling_price_paise
            primary_option.price_paise = request.receipt.selling_price_paise
            primary_option.version += 1
        product.version += 1
        await db.flush()

        mark_sync_changed(db, tenant.store_id, "stock")
        if request.receipt is not None:
            mark_sync_changed(db, tenant.store_id, "catalog")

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
                receipt_kind=ledger_entry.receipt_kind,  # type: ignore[arg-type]
                receipt_selling_option_id=ledger_entry.receipt_selling_option_id,
                receipt_input_quantity=_format_decimal(ledger_entry.receipt_input_quantity),
                receipt_input_unit=ledger_entry.receipt_input_unit,
                receipt_unit_label=ledger_entry.receipt_unit_label,
                receipt_unit_base_quantity=ledger_entry.receipt_unit_base_quantity,
                receipt_total_cost_paise=ledger_entry.receipt_total_cost_paise,
                receipt_selling_price_paise=ledger_entry.receipt_selling_price_paise,
                receipt_selling_price_basis_base_quantity=(
                    ledger_entry.receipt_selling_price_basis_base_quantity
                ),
                receipt_primary_selling_option_id=(ledger_entry.receipt_primary_selling_option_id),
            ),
        )

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=response.model_dump_json(),
        )
        await flush_sync_changes(db)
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
                receipt_kind=e.receipt_kind,  # type: ignore[arg-type]
                receipt_selling_option_id=e.receipt_selling_option_id,
                receipt_input_quantity=_format_decimal(e.receipt_input_quantity),
                receipt_input_unit=e.receipt_input_unit,
                receipt_unit_label=e.receipt_unit_label,
                receipt_unit_base_quantity=e.receipt_unit_base_quantity,
                receipt_total_cost_paise=e.receipt_total_cost_paise,
                receipt_selling_price_paise=e.receipt_selling_price_paise,
                receipt_selling_price_basis_base_quantity=(
                    e.receipt_selling_price_basis_base_quantity
                ),
                receipt_primary_selling_option_id=e.receipt_primary_selling_option_id,
            )
            for e in entries
        ]
