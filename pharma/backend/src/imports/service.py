from dataclasses import dataclass

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.audit.service import record_audit
from src.imports.models import ImportJob
from src.imports.validate import ImportItem
from src.premises.dependencies import PremisesContext
from src.publishing.service import refresh_live_stock
from src.shared.errors import Conflict, Unprocessable
from src.shared.models import utc_now
from src.stock.ledger import apply_movement
from src.stock.medicines import today_ist
from src.stock.models import Medicine


@dataclass(frozen=True)
class ImportResult:
    created: int
    updated: int
    movements: int
    zeroed: int

    def to_dict(self) -> dict[str, int]:
        return {
            "created": self.created,
            "updated": self.updated,
            "movements": self.movements,
            "zeroed": self.zeroed,
        }


async def apply_import(
    db: AsyncSession,
    ctx: PremisesContext,
    job: ImportJob,
    *,
    zero_unlisted: bool = False,
    allow_duplicate: bool = False,
) -> ImportResult:
    locked_job = (
        await db.execute(
            select(ImportJob)
            .where(
                ImportJob.id == job.id,
                ImportJob.premises_id == ctx.premises.id,
            )
            .with_for_update()
        )
    ).scalar_one()

    if locked_job.status == "applied" and locked_job.result is not None:
        return ImportResult(
            created=int(locked_job.result["created"]),
            updated=int(locked_job.result["updated"]),
            movements=int(locked_job.result["movements"]),
            zeroed=int(locked_job.result["zeroed"]),
        )

    if locked_job.error_rows:
        raise Unprocessable(
            "import_has_errors",
            "Cannot confirm an import job that contains row errors",
        )

    if locked_job.duplicate_of_job_id is not None and not allow_duplicate:
        raise Conflict(
            "duplicate_import",
            "This file matches a previously applied import; pass allow_duplicate=true to proceed",
            details={"duplicate_of_job_id": str(locked_job.duplicate_of_job_id)},
        )

    items = [ImportItem.from_dict(raw) for raw in locked_job.parsed_rows]
    existing_meds = (
        (await db.execute(select(Medicine).where(Medicine.premises_id == ctx.premises.id)))
        .scalars()
        .all()
    )
    by_key: dict[str, Medicine] = {m.name_key: m for m in existing_meds}
    imported_keys: set[str] = set()

    created = 0
    updated = 0
    movements = 0
    zeroed = 0
    price_date = today_ist()
    price_source = f"import:{locked_job.id}"

    for item in items:
        imported_keys.add(item.name_key)
        med = by_key.get(item.name_key)
        has_price = any(
            v is not None
            for v in (
                item.mrp_paise,
                item.sale_price_paise,
                item.ptr_paise,
                item.ptc_paise,
                item.purchase_cost_paise,
            )
        )
        if med is None:
            med = Medicine(
                premises_id=ctx.premises.id,
                brand_name=item.brand_name,
                generic_name=item.generic_name,
                strength=item.strength,
                dosage_form=item.dosage_form,
                manufacturer=item.manufacturer,
                pack_size=item.pack_size,
                unit=item.unit,
                barcode=item.barcode,
                name_key=item.name_key,
                on_hand=None,
                mrp_paise=item.mrp_paise,
                sale_price_paise=item.sale_price_paise,
                ptr_paise=item.ptr_paise,
                ptc_paise=item.ptc_paise,
                purchase_cost_paise=item.purchase_cost_paise,
                price_effective_from=price_date if has_price else None,
                price_source=price_source if has_price else None,
                is_active=True,
            )
            db.add(med)
            await db.flush()
            by_key[item.name_key] = med
            created += 1
        else:
            med.is_active = True
            if item.generic_name is not None:
                med.generic_name = item.generic_name
            if item.manufacturer is not None:
                med.manufacturer = item.manufacturer
            if item.unit is not None:
                med.unit = item.unit
            if item.barcode is not None:
                med.barcode = item.barcode
            if has_price:
                if item.mrp_paise is not None:
                    med.mrp_paise = item.mrp_paise
                if item.sale_price_paise is not None:
                    med.sale_price_paise = item.sale_price_paise
                if item.ptr_paise is not None:
                    med.ptr_paise = item.ptr_paise
                if item.ptc_paise is not None:
                    med.ptc_paise = item.ptc_paise
                if item.purchase_cost_paise is not None:
                    med.purchase_cost_paise = item.purchase_cost_paise
                med.price_effective_from = price_date
                med.price_source = price_source
            await db.flush()
            updated += 1

        if locked_job.mode == "incremental":
            if med.on_hand is None:
                await apply_movement(
                    db,
                    premises_id=ctx.premises.id,
                    medicine_id=med.id,
                    kind="opening",
                    quantity=item.quantity,
                    actor=ctx.actor,
                    batch_no=item.batch_no,
                    expiry_date=item.expiry_date,
                    import_job_id=locked_job.id,
                )
                movements += 1
            elif item.quantity > 0:
                await apply_movement(
                    db,
                    premises_id=ctx.premises.id,
                    medicine_id=med.id,
                    kind="receipt",
                    quantity=item.quantity,
                    actor=ctx.actor,
                    batch_no=item.batch_no,
                    expiry_date=item.expiry_date,
                    import_job_id=locked_job.id,
                )
                movements += 1
        else:
            await apply_movement(
                db,
                premises_id=ctx.premises.id,
                medicine_id=med.id,
                kind="count",
                quantity=item.quantity,
                actor=ctx.actor,
                batch_no=item.batch_no,
                expiry_date=item.expiry_date,
                import_job_id=locked_job.id,
            )
            movements += 1

    if locked_job.mode == "full_replace":
        if zero_unlisted:
            for key, med in by_key.items():
                if (
                    key not in imported_keys
                    and med.is_active
                    and med.on_hand is not None
                    and med.on_hand != 0
                ):
                    await apply_movement(
                        db,
                        premises_id=ctx.premises.id,
                        medicine_id=med.id,
                        kind="count",
                        quantity=0,
                        actor=ctx.actor,
                        reason="Unlisted in full_replace import",
                        import_job_id=locked_job.id,
                    )
                    movements += 1
                    zeroed += 1
        ctx.premises.stock_verified_at = utc_now()
        await refresh_live_stock(db, ctx)

    result = ImportResult(
        created=created,
        updated=updated,
        movements=movements,
        zeroed=zeroed,
    )
    locked_job.status = "applied"
    locked_job.applied_at = utc_now()
    locked_job.result = result.to_dict()

    record_audit(
        db,
        premises_id=ctx.premises.id,
        actor=ctx.actor,
        action="import.applied",
        entity_type="import_job",
        entity_id=locked_job.id,
        after={
            "mode": locked_job.mode,
            **result.to_dict(),
        },
    )
    await db.commit()
    return result
