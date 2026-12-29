"""Migration 0013_gate_from_own_login up and down with existing data."""

import asyncio
from datetime import UTC, date, datetime, timedelta
from pathlib import Path
from uuid import uuid4

from alembic.config import Config
from sqlalchemy import text
from sqlalchemy.ext.asyncio import create_async_engine

from alembic import command
from src.shared.config import get_settings
from src.shared.database import engine

ALEMBIC_INI = Path(__file__).resolve().parents[1] / "alembic.ini"


def _alembic_config() -> Config:
    cfg = Config(str(ALEMBIC_INI))
    cfg.set_main_option("sqlalchemy.url", get_settings().DATABASE_URL.replace("%", "%%"))
    return cfg


async def test_migration_0013_upgrades_and_downgrades_with_rows() -> None:
    cfg = _alembic_config()
    url = get_settings().DATABASE_URL
    await engine.dispose()
    local_engine = create_async_engine(url)
    try:
        # 1. Start at 0012 and seed rows in gate_devices, guard_shifts, gate_visits, gate_events,
        #    gate_corrections, and society_roles (with PINs).
        await asyncio.to_thread(command.downgrade, cfg, "0012_gate_online_only")

        society_id = uuid4()
        admin_id, guard_id, manager_id = uuid4(), uuid4(), uuid4()
        guard_role_id, mgr_role_id = uuid4(), uuid4()
        gate_id, device_id = uuid4(), uuid4()
        open_shift_id, closed_shift_id = uuid4(), uuid4()
        photo_id, visit_id = uuid4(), uuid4()
        now = datetime.now(UTC)
        yesterday = now - timedelta(days=1)

        async with local_engine.begin() as conn:
            await conn.execute(
                text(
                    "INSERT INTO colony.societies "
                    "(id, name, timezone, visitor_response_seconds, gate_retention_days, "
                    "request_auto_close_days, created_at, updated_at) "
                    "VALUES (:id, 'Test Soc', 'Asia/Kolkata', 60, 90, 3, :now, :now)"
                ),
                {"id": society_id, "now": now},
            )
            for uid, name in (
                (admin_id, "Admin"),
                (guard_id, "Guard"),
                (manager_id, "Manager"),
            ):
                await conn.execute(
                    text(
                        "INSERT INTO colony.users "
                        "(id, display_name, language, is_active, created_at, updated_at) "
                        "VALUES (:id, :name, 'en', true, :now, :now)"
                    ),
                    {"id": uid, "name": name, "now": now},
                )
            await conn.execute(
                text(
                    "INSERT INTO colony.society_roles "
                    "(id, society_id, user_id, role, pin_hash, pin_failures, status, "
                    "starts_on, created_at, updated_at) "
                    "VALUES (:id, :soc, :uid, 'guard', 'hash', 2, 'active', :d, :now, :now)"
                ),
                {
                    "id": guard_role_id,
                    "soc": society_id,
                    "uid": guard_id,
                    "d": date(2026, 1, 1),
                    "now": now,
                },
            )
            await conn.execute(
                text(
                    "INSERT INTO colony.society_roles "
                    "(id, society_id, user_id, role, pin_failures, status, "
                    "starts_on, created_at, updated_at) "
                    "VALUES (:id, :soc, :uid, 'manager', 0, 'active', :d, :now, :now)"
                ),
                {
                    "id": mgr_role_id,
                    "soc": society_id,
                    "uid": manager_id,
                    "d": date(2026, 1, 1),
                    "now": now,
                },
            )
            await conn.execute(
                text(
                    "INSERT INTO colony.gates (id, society_id, name, is_active) "
                    "VALUES (:id, :soc, 'Main', true)"
                ),
                {"id": gate_id, "soc": society_id},
            )
            await conn.execute(
                text(
                    "INSERT INTO colony.gate_devices "
                    "(id, society_id, gate_id, label, enrolled_by_user_id, created_at) "
                    "VALUES (:id, :soc, :gate, 'Phone', :admin, :now)"
                ),
                {
                    "id": device_id,
                    "soc": society_id,
                    "gate": gate_id,
                    "admin": admin_id,
                    "now": now,
                },
            )
            await conn.execute(
                text(
                    "INSERT INTO colony.guard_shifts "
                    "(id, society_id, gate_device_id, role_id, started_at, ended_at) "
                    "VALUES (:id, :soc, :dev, :role, :start, :end)"
                ),
                {
                    "id": closed_shift_id,
                    "soc": society_id,
                    "dev": device_id,
                    "role": guard_role_id,
                    "start": yesterday,
                    "end": yesterday + timedelta(hours=8),
                },
            )
            await conn.execute(
                text(
                    "INSERT INTO colony.guard_shifts "
                    "(id, society_id, gate_device_id, role_id, started_at, ended_at) "
                    "VALUES (:id, :soc, :dev, :role, :start, NULL)"
                ),
                {
                    "id": open_shift_id,
                    "soc": society_id,
                    "dev": device_id,
                    "role": guard_role_id,
                    "start": now - timedelta(hours=1),
                },
            )
            await conn.execute(
                text(
                    "INSERT INTO colony.files "
                    "(id, society_id, purpose, storage_key, content_type, size_bytes, created_at) "
                    "VALUES (:id, :soc, 'visitor', :key, 'image/jpeg', 123, :now)"
                ),
                {
                    "id": photo_id,
                    "soc": society_id,
                    "key": f"{society_id}/visitor/1.jpg",
                    "now": now,
                },
            )
            await conn.execute(
                text(
                    "INSERT INTO colony.gate_visits "
                    "(id, society_id, gate_id, kind, visitor_name, party_size, photo_file_id, "
                    "status, arrived_at) "
                    "VALUES (:id, :soc, :gate, 'guest', 'Amit', 1, :photo, 'waiting', :arr)"
                ),
                {
                    "id": visit_id,
                    "soc": society_id,
                    "gate": gate_id,
                    "photo": photo_id,
                    "arr": yesterday,
                },
            )
            await conn.execute(
                text(
                    "INSERT INTO colony.gate_events "
                    "(id, society_id, visit_id, kind, guard_shift_id, gate_device_id, occurred_at) "
                    "VALUES (:id, :soc, :visit, 'arrived', :shift, :dev, :occ)"
                ),
                {
                    "id": uuid4(),
                    "soc": society_id,
                    "visit": visit_id,
                    "shift": open_shift_id,
                    "dev": device_id,
                    "occ": yesterday,
                },
            )
            await conn.execute(
                text(
                    "INSERT INTO colony.gate_corrections "
                    "(id, society_id, visit_id, field, new_value, reason, "
                    "guard_shift_id, created_at) "
                    "VALUES (:id, :soc, :visit, 'visitor_name', 'Sumit', 'Typo', :shift, :now)"
                ),
                {
                    "id": uuid4(),
                    "soc": society_id,
                    "visit": visit_id,
                    "shift": open_shift_id,
                    "now": now,
                },
            )

        # 2. Upgrade to 0013 and verify backfill and kept rows.
        await asyncio.to_thread(command.upgrade, cfg, "head")
        async with local_engine.connect() as conn:
            shifts = (
                await conn.execute(
                    text(
                        "SELECT id, user_id, gate_id, ended_at FROM colony.guard_shifts "
                        "ORDER BY started_at"
                    )
                )
            ).all()
            assert len(shifts) == 2
            assert all(
                s.user_id == guard_id and s.gate_id == gate_id and s.ended_at is not None
                for s in shifts
            )

            visit = (
                await conn.execute(
                    text(
                        "SELECT arrived_at, asked_at, photo_file_id "
                        "FROM colony.gate_visits WHERE id = :id"
                    ),
                    {"id": visit_id},
                )
            ).one()
            assert visit.asked_at == visit.arrived_at and visit.photo_file_id == photo_id

            events = (
                await conn.execute(text("SELECT kind, guard_shift_id FROM colony.gate_events"))
            ).all()
            assert len(events) == 1 and events[0].kind == "arrived"
            corr_count = await conn.scalar(text("SELECT count(*) FROM colony.gate_corrections"))
            assert corr_count == 1

        # 3. Insert 0013-specific rows: two open shifts at the same gate (one by a manager),
        #    a turned_away visit, and asked_again + turned_away events.
        mgr_shift_id, guard_shift2_id = uuid4(), uuid4()
        turned_visit_id = uuid4()
        async with local_engine.begin() as conn:
            await conn.execute(
                text(
                    "INSERT INTO colony.guard_shifts "
                    "(id, society_id, user_id, gate_id, started_at) "
                    "VALUES (:id, :soc, :uid, :gate, :start)"
                ),
                {
                    "id": mgr_shift_id,
                    "soc": society_id,
                    "uid": manager_id,
                    "gate": gate_id,
                    "start": now,
                },
            )
            await conn.execute(
                text(
                    "INSERT INTO colony.guard_shifts "
                    "(id, society_id, user_id, gate_id, started_at) "
                    "VALUES (:id, :soc, :uid, :gate, :start)"
                ),
                {
                    "id": guard_shift2_id,
                    "soc": society_id,
                    "uid": guard_id,
                    "gate": gate_id,
                    "start": now - timedelta(minutes=5),
                },
            )
            await conn.execute(
                text(
                    "INSERT INTO colony.gate_visits "
                    "(id, society_id, gate_id, kind, party_size, status, arrived_at, asked_at) "
                    "VALUES (:id, :soc, :gate, 'guest', 1, 'turned_away', :now, :now)"
                ),
                {"id": turned_visit_id, "soc": society_id, "gate": gate_id, "now": now},
            )
            for kind in ("asked_again", "turned_away"):
                await conn.execute(
                    text(
                        "INSERT INTO colony.gate_events "
                        "(id, society_id, visit_id, kind, guard_shift_id, occurred_at) "
                        "VALUES (:id, :soc, :visit, :kind, :shift, :now)"
                    ),
                    {
                        "id": uuid4(),
                        "soc": society_id,
                        "visit": turned_visit_id,
                        "kind": kind,
                        "shift": mgr_shift_id,
                        "now": now,
                    },
                )

        # 4. Downgrade to 0012 and verify it succeeds cleanly with those rows.
        await asyncio.to_thread(command.downgrade, cfg, "0012_gate_online_only")
        async with local_engine.connect() as conn:
            turned_status = await conn.scalar(
                text("SELECT status FROM colony.gate_visits WHERE id = :id"),
                {"id": turned_visit_id},
            )
            assert turned_status == "refused"
            kinds = set(
                await conn.scalars(
                    text("SELECT kind FROM colony.gate_events WHERE visit_id = :id"),
                    {"id": turned_visit_id},
                )
            )
            assert kinds == {"no_response", "refused"}
            open_shifts = await conn.scalar(
                text("SELECT count(*) FROM colony.guard_shifts WHERE ended_at IS NULL")
            )
            assert open_shifts == 1
            mgr_role = await conn.scalar(
                text("SELECT role_id FROM colony.guard_shifts WHERE id = :id"),
                {"id": mgr_shift_id},
            )
            assert mgr_role == mgr_role_id
    finally:
        await asyncio.to_thread(command.upgrade, cfg, "head")
        await local_engine.dispose()
