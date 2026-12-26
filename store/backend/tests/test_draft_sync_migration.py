"""Migration, constraint, and bootstrap-window tests for offline draft sync."""

import uuid
from datetime import datetime, timedelta

import psycopg
import pytest
from httpx import ASGITransport, AsyncClient

from src.main import app
from tests.migration_helpers import MigrationDatabase

PARENT_REVISION = "d467a8483780"
DRAFT_SYNC_REVISION = "205f678f7021"


def _insert_legacy_bill(mig_db: MigrationDatabase) -> tuple[uuid.UUID, uuid.UUID, uuid.UUID]:
    user_id = uuid.uuid4()
    store_id = uuid.uuid4()
    bill_id = uuid.uuid4()

    mig_db.execute(
        "INSERT INTO users (id, firebase_uid, phone_number, display_name, "
        "is_active, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, TRUE, now(), now())",
        (user_id, "fb-draft-sync-user", "+919700000001", "Draft Sync User"),
    )
    mig_db.execute(
        "INSERT INTO stores (id, name, currency_code, join_code, store_type, "
        "created_at, updated_at) VALUES (%s, %s, %s, %s, %s, now(), now())",
        (store_id, "Draft Sync Store", "INR", "DS9XQ2", "kirana_grocery"),
    )
    mig_db.execute(
        "INSERT INTO bills (id, store_id, number, status, total_paise, "
        "creator_user_id, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, %s, %s, 1, now(), now())",
        (bill_id, store_id, 1, "completed", 1000, user_id),
    )
    return user_id, store_id, bill_id


def _insert_operation(
    mig_db: MigrationDatabase,
    *,
    operation_id: uuid.UUID | None = None,
    store_id: uuid.UUID | None = None,
    bill_id: uuid.UUID | None = None,
    device_id: uuid.UUID | None = None,
    device_sequence: int = 1,
    operation_type: str = "create",
    status: str = "applied",
    occurred_at: str = "now()",
) -> None:
    mig_db.execute(
        "INSERT INTO bill_draft_operations (operation_id, store_id, bill_id, device_id, "
        "device_sequence, operation_type, request_hash, status, occurred_at) "
        f"VALUES (%s, %s, %s, %s, %s, %s, %s, %s, {occurred_at})",
        (
            operation_id or uuid.uuid4(),
            store_id or uuid.uuid4(),
            bill_id or uuid.uuid4(),
            device_id or uuid.uuid4(),
            device_sequence,
            operation_type,
            "hash-" + uuid.uuid4().hex,
            status,
        ),
    )


def test_migration_preserves_existing_bills_with_null_device_ownership(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", PARENT_REVISION).returncode == 0
    _, _, bill_id = _insert_legacy_bill(migration_db)

    upgrade = migration_db.run_alembic("upgrade", DRAFT_SYNC_REVISION)
    assert upgrade.returncode == 0, upgrade.stderr

    # The pre-existing bill survives and starts unowned / unsynchronized.
    assert migration_db.scalar("SELECT count(*) FROM bills") == 1
    assert (
        migration_db.scalar("SELECT owner_device_id FROM bills WHERE id = %s", (bill_id,)) is None
    )
    assert (
        migration_db.scalar("SELECT last_device_sequence FROM bills WHERE id = %s", (bill_id,))
        is None
    )

    # Device ownership columns are nullable UUID / integer.
    assert (
        migration_db.scalar(
            "SELECT data_type FROM information_schema.columns "
            "WHERE table_name = 'bills' AND column_name = 'owner_device_id'"
        )
        == "uuid"
    )
    assert (
        migration_db.scalar(
            "SELECT is_nullable FROM information_schema.columns "
            "WHERE table_name = 'bills' AND column_name = 'owner_device_id'"
        )
        == "YES"
    )

    # Receipt table and its lookup index exist.
    assert (
        migration_db.scalar(
            "SELECT count(*) FROM information_schema.tables "
            "WHERE table_name = 'bill_draft_operations'"
        )
        == 1
    )
    assert (
        migration_db.scalar(
            "SELECT count(*) FROM pg_indexes WHERE indexname = "
            "'ix_bill_draft_operations_store_bill_processed'"
        )
        == 1
    )

    # Timestamp columns are timezone-aware.
    assert (
        migration_db.scalar(
            "SELECT data_type FROM information_schema.columns "
            "WHERE table_name = 'bill_draft_operations' AND column_name = 'occurred_at'"
        )
        == "timestamp with time zone"
    )

    # The additive migration is reversible and keeps the legacy bill intact.
    downgrade = migration_db.run_alembic("downgrade", PARENT_REVISION)
    assert downgrade.returncode == 0, downgrade.stderr
    assert migration_db.scalar("SELECT count(*) FROM bills") == 1
    assert (
        migration_db.scalar(
            "SELECT count(*) FROM information_schema.columns "
            "WHERE table_name = 'bills' AND column_name = 'owner_device_id'"
        )
        == 0
    )


def test_operation_identity_and_device_sequence_are_unique(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", DRAFT_SYNC_REVISION).returncode == 0
    _, store_id, bill_id = _insert_legacy_bill(migration_db)

    device_id = uuid.uuid4()
    _insert_operation(
        migration_db,
        store_id=store_id,
        bill_id=bill_id,
        device_id=device_id,
        device_sequence=1,
    )

    with pytest.raises(psycopg.errors.UniqueViolation) as reuse_sequence:
        _insert_operation(
            migration_db,
            store_id=store_id,
            bill_id=bill_id,
            device_id=device_id,
            device_sequence=1,
        )
    assert reuse_sequence.value.diag.constraint_name == "uq_bill_draft_operations_device_sequence"

    operation_id = uuid.uuid4()
    _insert_operation(
        migration_db,
        operation_id=operation_id,
        store_id=store_id,
        bill_id=bill_id,
        device_sequence=2,
    )
    with pytest.raises(psycopg.errors.UniqueViolation) as reuse_identity:
        _insert_operation(
            migration_db,
            operation_id=operation_id,
            store_id=store_id,
            bill_id=bill_id,
            device_sequence=3,
        )
    assert reuse_identity.value.diag.constraint_name == "bill_draft_operations_pkey"

    # A persisted receipt round-trips a timezone-aware occurrence timestamp.
    occurred_at = migration_db.scalar(
        "SELECT occurred_at FROM bill_draft_operations WHERE operation_id = %s",
        (operation_id,),
    )
    assert isinstance(occurred_at, datetime)
    assert occurred_at.tzinfo is not None


def test_operation_constraints_reject_invalid_status_type_and_sequence(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", DRAFT_SYNC_REVISION).returncode == 0

    with pytest.raises(psycopg.errors.CheckViolation) as bad_sequence:
        _insert_operation(migration_db, device_sequence=0)
    assert (
        bad_sequence.value.diag.constraint_name
        == "chk_bill_draft_operations_device_sequence_positive"
    )

    with pytest.raises(psycopg.errors.CheckViolation) as bad_status:
        _insert_operation(migration_db, status="pending")
    assert bad_status.value.diag.constraint_name == "chk_bill_draft_operations_status"

    with pytest.raises(psycopg.errors.CheckViolation) as bad_type:
        _insert_operation(migration_db, operation_type="teleport")
    assert bad_type.value.diag.constraint_name == "chk_bill_draft_operations_operation_type"


@pytest.mark.asyncio
async def test_bootstrap_returns_exact_24_hour_offline_window() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.post(
            "/api/v1/auth/bootstrap",
            headers={
                "Authorization": "Bearer fake-token:fb-window-uid:+919700000002",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"display_name": "Window Owner"},
        )
        assert res.status_code == 200, res.text
        body = res.json()

        validated_at = datetime.fromisoformat(body["validated_at"])
        offline_valid_until = datetime.fromisoformat(body["offline_valid_until"])

        assert validated_at.tzinfo is not None
        assert offline_valid_until.tzinfo is not None
        assert offline_valid_until - validated_at == timedelta(hours=24)
