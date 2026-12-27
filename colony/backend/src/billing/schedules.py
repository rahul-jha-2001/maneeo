"""Bills that go out by themselves every month."""

from collections.abc import Collection
from datetime import date, datetime, timedelta
from uuid import UUID, uuid4
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.billing.access import lock_books
from src.billing.audience import check_audience, flats_in
from src.billing.messages import tell_not_billed
from src.billing.models import BillRun, BillSchedule, ChargeHead
from src.billing.runs import (
    billed_flats,
    check_drafts,
    check_month,
    choose_flats,
    draft,
    issue,
    preview_of,
)
from src.billing.schemas import Audience, RunPreview, ScheduleIn, ScheduleOut, ScheduleStart
from src.properties.access import Access
from src.properties.common import audit, society_today
from src.properties.models import Society
from src.shared.audit import record_audit
from src.shared.errors import Conflict, NotFound, Unprocessable
from src.shared.jobs import periodic
from src.shared.logging import get_logger
from src.shared.models import utc_now

events = get_logger(__name__)
# Residents are told when bills go out, so not in the middle of the night.
ISSUE_FROM_HOUR = 9


def _next(month: date) -> date:
    return (month + timedelta(days=32)).replace(day=1)


def _who(schedule: BillSchedule) -> Audience:
    return Audience.model_validate(schedule.audience)


async def _refuse_overlap(
    db: AsyncSession,
    society_id: UUID,
    charge_ids: Collection[UUID],
    flat_ids: set[UUID],
    besides: UUID | None = None,
) -> None:
    for other in await db.scalars(
        select(BillSchedule).where(
            BillSchedule.society_id == society_id,
            BillSchedule.stopped_at.is_(None),
            BillSchedule.id.is_distinct_from(besides),
            BillSchedule.charge_head_ids.overlap(charge_ids),
        )
    ):
        if flat_ids & await flats_in(db, society_id, _who(other)):
            raise Conflict(
                "already_recurring", "Some of these flats already get this charge every month"
            )


async def _check(db: AsyncSession, access: Access, body: ScheduleIn) -> set[UUID]:
    """The flats it is for now."""
    society = access.society
    check_month(society, body.first_month)
    if body.first_month < society_today(society).replace(day=1):
        raise Unprocessable("invalid_month", "Start from this month or a later one")
    if body.due_day < body.issue_day:
        raise Unprocessable("invalid_due_date", "The last day to pay is before the bills go out")
    flat_ids = await choose_flats(db, society.id, body.first_month, body.charge_ids, body.who)
    await _refuse_overlap(db, society.id, body.charge_ids, flat_ids)
    return flat_ids


async def preview(db: AsyncSession, access: Access, body: ScheduleIn) -> RunPreview:
    flat_ids = await _check(db, access, body)
    return preview_of(*await draft(db, access.society, body.charge_ids, flat_ids))


async def create(db: AsyncSession, access: Access, body: ScheduleStart) -> None:
    await lock_books(db, access.society.id)
    flat_ids = await _check(db, access, body)
    drafts, problems = await draft(db, access.society, body.charge_ids, flat_ids)
    check_drafts(drafts, problems, body.expected_total_paise)
    schedule = BillSchedule(
        id=uuid4(),
        society_id=access.society.id,
        charge_head_ids=sorted(set(body.charge_ids)),
        audience=body.who.model_dump(mode="json"),
        issue_day=body.issue_day,
        due_day=body.due_day,
        next_month=body.first_month,
        created_by_user_id=access.user.id,
    )
    db.add(schedule)
    await db.flush()
    audit(
        db,
        access,
        "bill_schedule.created",
        "bill_schedule",
        schedule.id,
        issue_day=body.issue_day,
        due_day=body.due_day,
        first_month=str(body.first_month),
    )
    if _issue_on(schedule) <= society_today(access.society):
        await _issue_month(db, access.society, schedule)
    await db.commit()


async def _find(db: AsyncSession, access: Access, schedule_id: UUID) -> BillSchedule:
    schedule = await db.scalar(
        select(BillSchedule).where(
            BillSchedule.society_id == access.society.id, BillSchedule.id == schedule_id
        )
    )
    if schedule is None:
        raise NotFound("bill_schedule_not_found", "Monthly bill not found")
    return schedule


async def change(db: AsyncSession, access: Access, schedule_id: UUID, who: Audience) -> None:
    """For the next bills. Bills already issued stay."""
    society_id = access.society.id
    await lock_books(db, society_id)
    schedule = await _find(db, access, schedule_id)
    if schedule.stopped_at is not None:
        raise Conflict("bill_schedule_stopped", "These monthly bills were stopped")
    await check_audience(db, society_id, who)
    flat_ids = await flats_in(db, society_id, who)
    await _refuse_overlap(db, society_id, schedule.charge_head_ids, flat_ids, schedule.id)
    schedule.audience = who.model_dump(mode="json")
    audit(
        db,
        access,
        "bill_schedule.flats_changed",
        "bill_schedule",
        schedule.id,
        scope=who.scope,
        flats=len(flat_ids),
    )
    await db.commit()


async def stop(db: AsyncSession, access: Access, schedule_id: UUID) -> None:
    """Bills already issued stay."""
    await lock_books(db, access.society.id)
    schedule = await _find(db, access, schedule_id)
    if schedule.stopped_at is None:
        schedule.stopped_at = utc_now()
        audit(db, access, "bill_schedule.stopped", "bill_schedule", schedule.id)
    await db.commit()


async def list_schedules(db: AsyncSession, access: Access) -> list[ScheduleOut]:
    schedules = (
        await db.scalars(
            select(BillSchedule)
            .where(BillSchedule.society_id == access.society.id, BillSchedule.stopped_at.is_(None))
            .order_by(BillSchedule.created_at)
        )
    ).all()
    names = await charge_names(db, access.society.id)
    outs = []
    for s in schedules:
        who = _who(s)
        flat_ids = await flats_in(db, access.society.id, who)
        now = preview_of(*await draft(db, access.society, s.charge_head_ids, flat_ids))
        outs.append(
            ScheduleOut(
                id=s.id,
                charges=[name for i, name in names.items() if i in s.charge_head_ids],
                who=who,
                bills=len(now.bills),
                issue_day=s.issue_day,
                due_day=s.due_day,
                next_issue_on=_issue_on(s),
                total_paise=now.total_paise,
                problems=now.problems,
            )
        )
    return outs


async def charge_names(db: AsyncSession, society_id: UUID) -> dict[UUID, str]:
    rows = await db.execute(
        select(ChargeHead.id, ChargeHead.name)
        .where(ChargeHead.society_id == society_id)
        .order_by(ChargeHead.name)
    )
    return {row.id: row.name for row in rows}


def _issue_on(schedule: BillSchedule) -> date:
    return schedule.next_month.replace(day=schedule.issue_day)


async def _issue_month(db: AsyncSession, society: Society, schedule: BillSchedule) -> None:
    """Flats already billed for the month are left out, and so is a flat whose amount cannot
    be worked out: the office is told, and issues that one bill by hand."""
    month, charge_ids = schedule.next_month, schedule.charge_head_ids
    flat_ids = await flats_in(db, society.id, _who(schedule))
    drafts, problems = await draft(db, society, charge_ids, flat_ids)
    done = await billed_flats(db, society.id, month, charge_ids)
    missing = {p.flat_id: p.flat for p in problems if p.code == "no_area" and p.flat_id not in done}
    drafts = [d for d in drafts if d.flat_id not in done and d.flat_id not in missing]
    # Bills that go out late still leave the same number of days to pay.
    sent_on = max(_issue_on(schedule), society_today(society))
    if drafts or missing:
        run = BillRun(
            id=uuid4(),
            society_id=society.id,
            schedule_id=schedule.id,
            charge_head_ids=charge_ids,
            month=month,
            due_on=sent_on + timedelta(days=schedule.due_day - schedule.issue_day),
            created_by_user_id=schedule.created_by_user_id,
        )
        db.add(run)
        await db.flush()
        if drafts:
            await issue(db, society, run, drafts)
        record_audit(
            db,
            action="bills.published",
            entity_type="bill_run",
            entity_id=run.id,
            actor_user_id=None,
            society_id=society.id,
            details={"bills": len(drafts), "total_paise": sum(d.total for d in drafts)},
        )
        if missing:
            await tell_not_billed(db, society.id, list(missing.values()))
    schedule.next_month = _next(month)


@periodic("issue_monthly_bills", every_seconds=900)
async def issue_monthly_bills(db: AsyncSession) -> None:
    # Two days ahead covers every time zone. The society's own date decides below.
    waiting = (
        await db.execute(
            select(BillSchedule.id, BillSchedule.society_id).where(
                BillSchedule.stopped_at.is_(None),
                BillSchedule.next_month <= utc_now().date() + timedelta(days=2),
            )
        )
    ).all()
    await db.commit()
    for schedule_id, society_id in waiting:
        try:
            await _issue_if_due(db, society_id, schedule_id)
            await db.commit()
        except Exception as error:
            # One society's trouble must not hold up the others.
            await db.rollback()
            events.error("bills.issue_failed", error=type(error).__name__)


async def _issue_if_due(db: AsyncSession, society_id: UUID, schedule_id: UUID) -> None:
    await lock_books(db, society_id)
    society = await db.get_one(Society, society_id)
    schedule = await db.get_one(BillSchedule, schedule_id, populate_existing=True)
    now = datetime.now(ZoneInfo(society.timezone))
    if now.hour < ISSUE_FROM_HOUR:
        return
    # More than one when the server was off for a while.
    while schedule.stopped_at is None and _issue_on(schedule) <= now.date():
        await _issue_month(db, society, schedule)
        await db.flush()
