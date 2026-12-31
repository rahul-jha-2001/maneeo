import os
import re
import subprocess
import sys
import uuid
from collections.abc import Iterator
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import psycopg
import pytest

BACKEND_DIR = Path(__file__).resolve().parents[1]


@dataclass
class MigrationDatabase:
    name: str
    url: str

    def run_alembic(self, *args: str) -> subprocess.CompletedProcess[str]:
        env = os.environ.copy()
        env["DATABASE_URL"] = self.url
        env.pop("PYTHONPATH", None)
        return subprocess.run(
            [sys.executable, "-m", "alembic", *args],
            cwd=str(BACKEND_DIR),
            env=env,
            capture_output=True,
            text=True,
        )

    def execute(self, sql: str, params: tuple[Any, ...] = ()) -> None:
        with psycopg.connect(self.url, autocommit=True) as conn:
            with conn.cursor() as cur:
                cur.execute(sql, params)

    def scalar(self, sql: str, params: tuple[Any, ...] = ()) -> object:
        with psycopg.connect(self.url) as conn:
            with conn.cursor() as cur:
                cur.execute(sql, params)
                row = cur.fetchone()
                return row[0] if row else None


@pytest.fixture
def migration_db() -> Iterator[MigrationDatabase]:
    db_name = f"retail_mig_{uuid.uuid4().hex[:12]}"
    admin_url = "postgresql://postgres:postgres@localhost:5434/postgres"
    with psycopg.connect(admin_url, autocommit=True) as conn:
        with conn.cursor() as cur:
            cur.execute(f"CREATE DATABASE {db_name}")

    target_url = f"postgresql://postgres:postgres@localhost:5434/{db_name}"
    mig_db = MigrationDatabase(name=db_name, url=target_url)
    try:
        yield mig_db
    finally:
        with psycopg.connect(admin_url, autocommit=True) as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "SELECT pg_terminate_backend(pid) "
                    f"FROM pg_stat_activity WHERE datname = '{db_name}'"
                )
                cur.execute(f"DROP DATABASE IF EXISTS {db_name}")


def test_empty_database_upgrades_to_head(migration_db: MigrationDatabase) -> None:
    upgrade = migration_db.run_alembic("upgrade", "head")
    assert upgrade.returncode == 0, upgrade.stderr
    check = migration_db.run_alembic("check")
    assert check.returncode == 0, check.stderr
    assert "No new upgrade operations detected" in check.stdout + check.stderr

    downgrade = migration_db.run_alembic("downgrade", "f4c8a21d9b70")
    assert downgrade.returncode == 0, downgrade.stderr


def test_populated_legacy_database_refuses_firebase_upgrade_without_deleting_data(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", "a8a719c4c423").returncode == 0
    user_id = uuid.uuid4()
    migration_db.execute(
        "INSERT INTO users (id, phone_number, password_hash, is_active, created_at, updated_at) "
        "VALUES (%s, %s, %s, TRUE, now(), now())",
        (user_id, "+919876543210", "legacy-hash"),
    )
    upgrade = migration_db.run_alembic("upgrade", "head")
    assert upgrade.returncode != 0
    assert "requires an empty pre-production database" in upgrade.stdout + upgrade.stderr
    assert migration_db.scalar("SELECT count(*) FROM users") == 1


def test_firebase_migration_is_explicitly_irreversible(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", "d1e4c82b09a1").returncode == 0
    downgrade = migration_db.run_alembic("downgrade", "-1")
    assert downgrade.returncode != 0
    assert "intentionally irreversible" in downgrade.stdout + downgrade.stderr


def test_migration_succeeds_with_single_owner(migration_db: MigrationDatabase) -> None:
    assert migration_db.run_alembic("upgrade", "917d80b304a7").returncode == 0

    user_id = uuid.uuid4()
    store_id = uuid.uuid4()
    membership_id = uuid.uuid4()

    migration_db.execute(
        "INSERT INTO users (id, firebase_uid, phone_number, is_active, created_at, updated_at) "
        "VALUES (%s, %s, %s, TRUE, now(), now())",
        (user_id, "fb-test-owner", "+919988776655"),
    )
    migration_db.execute(
        "INSERT INTO stores (id, name, currency_code, created_at, updated_at) "
        "VALUES (%s, %s, %s, now(), now())",
        (store_id, "Test Retail Store", "INR"),
    )
    migration_db.execute(
        "INSERT INTO store_memberships (id, store_id, user_id, role, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, now(), now())",
        (membership_id, store_id, user_id, "owner"),
    )

    upgrade = migration_db.run_alembic("upgrade", "head")
    assert upgrade.returncode == 0, upgrade.stderr

    # Verify backfilled display_name
    display_name = migration_db.scalar("SELECT display_name FROM users WHERE id = %s", (user_id,))
    assert display_name is not None
    assert str(display_name).startswith("User ")

    # Verify join_code generated
    join_code = migration_db.scalar("SELECT join_code FROM stores WHERE id = %s", (store_id,))
    assert join_code is not None
    assert len(str(join_code)) == 6

    # Verify membership converted
    m_type = migration_db.scalar(
        "SELECT membership_type FROM store_memberships WHERE id = %s", (membership_id,)
    )
    assert m_type == "owner"

    # Verify roles seeded
    role_count = migration_db.scalar("SELECT count(*) FROM roles")
    assert role_count == 2
    perm_count = migration_db.scalar("SELECT count(*) FROM permissions")
    assert perm_count == 15


def test_migration_refuses_store_without_owner(migration_db: MigrationDatabase) -> None:
    assert migration_db.run_alembic("upgrade", "917d80b304a7").returncode == 0

    store_id = uuid.uuid4()
    migration_db.execute(
        "INSERT INTO stores (id, name, currency_code, created_at, updated_at) "
        "VALUES (%s, %s, %s, now(), now())",
        (store_id, "Ownerless Store", "INR"),
    )

    upgrade = migration_db.run_alembic("upgrade", "head")
    assert upgrade.returncode != 0
    assert (
        "Every existing store must have exactly one owner membership"
        in upgrade.stdout + upgrade.stderr
    )


def test_migration_refuses_store_with_multiple_owners(migration_db: MigrationDatabase) -> None:
    assert migration_db.run_alembic("upgrade", "917d80b304a7").returncode == 0

    user1_id = uuid.uuid4()
    user2_id = uuid.uuid4()
    store_id = uuid.uuid4()

    migration_db.execute(
        "INSERT INTO users (id, firebase_uid, phone_number, is_active, created_at, updated_at) "
        "VALUES (%s, %s, %s, TRUE, now(), now())",
        (user1_id, "fb-u1", "+919988776651"),
    )
    migration_db.execute(
        "INSERT INTO users (id, firebase_uid, phone_number, is_active, created_at, updated_at) "
        "VALUES (%s, %s, %s, TRUE, now(), now())",
        (user2_id, "fb-u2", "+919988776652"),
    )
    migration_db.execute(
        "INSERT INTO stores (id, name, currency_code, created_at, updated_at) "
        "VALUES (%s, %s, %s, now(), now())",
        (store_id, "Multi Owner Store", "INR"),
    )
    migration_db.execute(
        "INSERT INTO store_memberships (id, store_id, user_id, role, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, now(), now())",
        (uuid.uuid4(), store_id, user1_id, "owner"),
    )
    migration_db.execute(
        "INSERT INTO store_memberships (id, store_id, user_id, role, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, now(), now())",
        (uuid.uuid4(), store_id, user2_id, "owner"),
    )

    upgrade = migration_db.run_alembic("upgrade", "head")
    assert upgrade.returncode != 0
    assert (
        "Every existing store must have exactly one owner membership"
        in upgrade.stdout + upgrade.stderr
    )


def test_join_code_generation_format() -> None:
    from src.stores.join_code import (
        JOIN_CODE_ALPHABET,
        generate_join_code,
        is_valid_join_code,
        normalize_join_code,
    )

    for _ in range(50):
        code = generate_join_code()
        assert len(code) == 6
        assert all(c in JOIN_CODE_ALPHABET for c in code)
        # Ensure no ambiguous characters
        for forbidden in ("0", "O", "1", "I"):
            assert forbidden not in code
        assert is_valid_join_code(code)

    assert normalize_join_code(" 7k3m9q ") == "7K3M9Q"
    assert is_valid_join_code("7K3M9Q")
    assert not is_valid_join_code("7K3M9")
    assert not is_valid_join_code("7K3M9QZ1")
    assert not is_valid_join_code("7K3M90")  # contains 0


def test_billing_settlement_metadata_is_registered() -> None:
    from sqlalchemy import Table

    from src.billing.models import Bill, BillSettlement
    from src.customers.models import Customer
    from src.payments.models import StorePaymentProfile

    assert "display_name" in Bill.__table__.columns
    assert Customer.__tablename__ == "customers"
    assert StorePaymentProfile.__tablename__ == "store_payment_profiles"
    assert BillSettlement.__tablename__ == "bill_settlements"
    assert BillSettlement.__table__.columns["bill_id"].unique is True
    assert isinstance(Bill.__table__, Table)
    assert "ix_bills_store_status_updated_id" in {index.name for index in Bill.__table__.indexes}


def test_billing_migration_downgrade_refuses_when_data_exists(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", "head").returncode == 0

    user_id = uuid.uuid4()
    store_id = uuid.uuid4()
    bill_id = uuid.uuid4()
    settlement_id = uuid.uuid4()

    migration_db.execute(
        "INSERT INTO users (id, firebase_uid, phone_number, display_name, "
        "is_active, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, TRUE, now(), now())",
        (user_id, "fb-test-user", "+919988776600", "Test User"),
    )
    migration_db.execute(
        "INSERT INTO stores (id, name, currency_code, join_code, store_type, public_slug, "
        "created_at, updated_at) VALUES (%s, %s, %s, %s, %s, 'shop-test', now(), now())",
        (store_id, "Settlement Store", "INR", "7K3M9Q", "kirana_grocery"),
    )
    migration_db.execute(
        "INSERT INTO bills (id, store_id, number, status, total_paise, "
        "creator_user_id, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, %s, %s, 1, now(), now())",
        (bill_id, store_id, 1, "completed", 1000, user_id),
    )
    migration_db.execute(
        "INSERT INTO bill_settlements (id, store_id, bill_id, method, status, "
        "amount_due_paise, amount_tendered_paise, change_due_paise, "
        "recorded_by_user_id, created_at) "
        "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, now())",
        (settlement_id, store_id, bill_id, "cash", "paid", 1000, 1000, 0, user_id),
    )

    downgrade = migration_db.run_alembic("downgrade", "d1e4c82b09a1")
    assert downgrade.returncode != 0
    assert (
        "contains data" in downgrade.stdout + downgrade.stderr
        or "Cannot downgrade" in downgrade.stdout + downgrade.stderr
    )


def test_billing_migration_downgrade_succeeds_when_empty(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", "head").returncode == 0
    downgrade = migration_db.run_alembic("downgrade", "d1e4c82b09a1")
    assert downgrade.returncode == 0, downgrade.stderr


def test_selling_option_kind_backfill(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", "f4c8a21d9b70").returncode == 0

    store_id = uuid.uuid4()
    p_gram_id = uuid.uuid4()
    p_piece_id = uuid.uuid4()
    opt_gram_1 = uuid.uuid4()
    opt_gram_2 = uuid.uuid4()
    opt_piece_1 = uuid.uuid4()

    migration_db.execute(
        "INSERT INTO stores (id, name, currency_code, join_code, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, now(), now())",
        (store_id, "Backfill Store", "INR", "8K4M1Q"),
    )
    migration_db.execute(
        "INSERT INTO products (id, store_id, name, base_unit, cost_price_paise, "
        "default_selling_price_paise, stock_base_quantity, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, 0, 0, 0, 1, now(), now())",
        (p_gram_id, store_id, "Gram Product", "gram"),
    )
    migration_db.execute(
        "INSERT INTO products (id, store_id, name, base_unit, cost_price_paise, "
        "default_selling_price_paise, stock_base_quantity, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, 0, 0, 0, 1, now(), now())",
        (p_piece_id, store_id, "Piece Product", "piece"),
    )
    migration_db.execute(
        "INSERT INTO selling_options (id, store_id, product_id, label, "
        "base_units_per_input_unit, price_paise, priced_base_quantity, "
        "sort_order, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, 1000, 5000, 1000, 0, 1, now(), now())",
        (opt_gram_1, store_id, p_gram_id, "1 kg"),
    )
    migration_db.execute(
        "INSERT INTO selling_options (id, store_id, product_id, label, "
        "base_units_per_input_unit, price_paise, priced_base_quantity, "
        "sort_order, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, 25000, 120000, 25000, 1, 1, now(), now())",
        (opt_gram_2, store_id, p_gram_id, "25 kg sack"),
    )
    migration_db.execute(
        "INSERT INTO selling_options (id, store_id, product_id, label, "
        "base_units_per_input_unit, price_paise, priced_base_quantity, "
        "sort_order, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, 1, 1000, 1, 0, 1, now(), now())",
        (opt_piece_1, store_id, p_piece_id, "1 piece"),
    )

    upgrade = migration_db.run_alembic("upgrade", "head")
    assert upgrade.returncode == 0, upgrade.stderr

    with psycopg.connect(migration_db.url) as conn:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT id, kind, is_active FROM selling_options WHERE id IN (%s, %s, %s)",
                (opt_gram_1, opt_gram_2, opt_piece_1),
            )
            rows = {row[0]: (row[1], row[2]) for row in cur.fetchall()}

    assert rows[opt_gram_1] == ("measured", True)
    assert rows[opt_gram_2] == ("fixed", True)
    assert rows[opt_piece_1] == ("fixed", True)


def test_bill_line_kind_and_base_unit_backfill(migration_db: MigrationDatabase) -> None:
    # 1. Upgrade to revision immediately before 65952068ce7b (i.e. f9b908434e1e)
    assert migration_db.run_alembic("upgrade", "f9b908434e1e").returncode == 0

    user_id = uuid.uuid4()
    store_id = uuid.uuid4()
    prod_id = uuid.uuid4()
    opt_id = uuid.uuid4()
    bill_id = uuid.uuid4()
    line_id = uuid.uuid4()

    migration_db.execute(
        "INSERT INTO users (id, firebase_uid, phone_number, display_name, "
        "is_active, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, TRUE, now(), now())",
        (user_id, "fb-backfill-user", "+919988776601", "Backfill User"),
    )
    migration_db.execute(
        "INSERT INTO stores (id, name, currency_code, join_code, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, now(), now())",
        (store_id, "Backfill Bill Store", "INR", "8K4M1R"),
    )
    migration_db.execute(
        "INSERT INTO products (id, store_id, name, base_unit, cost_price_paise, "
        "default_selling_price_paise, stock_base_quantity, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, 0, 0, 0, 1, now(), now())",
        (prod_id, store_id, "Sugar", "gram"),
    )
    migration_db.execute(
        "INSERT INTO selling_options (id, store_id, product_id, label, "
        "base_units_per_input_unit, price_paise, priced_base_quantity, "
        "sort_order, kind, is_active, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, 1000, 5000, 1000, 0, 'measured', TRUE, 1, now(), now())",
        (opt_id, store_id, prod_id, "1 kg"),
    )
    migration_db.execute(
        "INSERT INTO bills (id, store_id, number, status, total_paise, "
        "creator_user_id, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, %s, %s, 1, now(), now())",
        (bill_id, store_id, 1, "draft", 12500, user_id),
    )
    # Notice: at f9b908434e1e, bill_lines does not have selling_option_kind or product_base_unit
    migration_db.execute(
        "INSERT INTO bill_lines (id, store_id, bill_id, product_id, product_name, "
        "selling_option_id, selling_option_label, base_units_per_input_unit, "
        "base_quantity, unit_price_paise, priced_base_quantity, line_total_paise, created_at) "
        "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, now())",
        (
            line_id,
            store_id,
            bill_id,
            prod_id,
            "Sugar",
            opt_id,
            "1 kg",
            1000,
            2500,
            5000,
            1000,
            12500,
        ),
    )

    # 2. Upgrade to head
    upgrade = migration_db.run_alembic("upgrade", "head")
    assert upgrade.returncode == 0, upgrade.stderr

    with psycopg.connect(migration_db.url) as conn:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT selling_option_kind, product_base_unit FROM bill_lines WHERE id = %s",
                (line_id,),
            )
            row = cur.fetchone()

    assert row is not None
    assert row[0] == "measured"
    assert row[1] == "gram"

    # 3. Downgrade back to f9b908434e1e
    downgrade = migration_db.run_alembic("downgrade", "f9b908434e1e")
    assert downgrade.returncode == 0, downgrade.stderr

    with psycopg.connect(migration_db.url) as conn:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT column_name FROM information_schema.columns "
                "WHERE table_name = 'bill_lines' "
                "AND column_name IN ('selling_option_kind', 'product_base_unit')"
            )
            assert len(cur.fetchall()) == 0

    # 4. Upgrade back to head
    re_upgrade = migration_db.run_alembic("upgrade", "head")
    assert re_upgrade.returncode == 0, re_upgrade.stderr


def test_database_restricts_product_delete_with_ledger_history(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", "head").returncode == 0

    user_id = uuid.uuid4()
    store_id = uuid.uuid4()
    prod_id = uuid.uuid4()
    ledger_id = uuid.uuid4()

    migration_db.execute(
        "INSERT INTO users (id, firebase_uid, phone_number, display_name, "
        "is_active, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, TRUE, now(), now())",
        (user_id, "fb-restrict-user", "+919988776602", "Restrict User"),
    )
    migration_db.execute(
        "INSERT INTO stores (id, name, currency_code, join_code, store_type, public_slug, "
        "created_at, updated_at) VALUES (%s, %s, %s, %s, %s, 'shop-test', now(), now())",
        (store_id, "Restrict Store", "INR", "8K4M1S", "kirana_grocery"),
    )
    migration_db.execute(
        "INSERT INTO products (id, store_id, name, base_unit, cost_price_paise, "
        "default_selling_price_paise, stock_base_quantity, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, 0, 0, 10, 1, now(), now())",
        (prod_id, store_id, "Restricted Product", "piece"),
    )
    migration_db.execute(
        "INSERT INTO inventory_ledger_entries (id, store_id, product_id, delta_base_quantity, "
        "type, actor_user_id, created_at) "
        "VALUES (%s, %s, %s, %s, %s, %s, now())",
        (ledger_id, store_id, prod_id, 10, "opening_stock", user_id),
    )

    with pytest.raises(psycopg.errors.ForeignKeyViolation):
        migration_db.execute("DELETE FROM products WHERE id = %s", (prod_id,))

    # Ledger entry still exists
    with psycopg.connect(migration_db.url) as conn:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT COUNT(*) FROM inventory_ledger_entries WHERE id = %s",
                (ledger_id,),
            )
            row = cur.fetchone()
            assert row is not None
            assert row[0] == 1


def test_store_type_migration_backfills_and_constrains_existing_stores(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", "e4a1c7d90b26").returncode == 0
    store_id = uuid.uuid4()
    migration_db.execute(
        "INSERT INTO stores (id, name, currency_code, join_code, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, now(), now())",
        (store_id, "Existing General Store", "INR", "8K4M2T"),
    )

    upgrade = migration_db.run_alembic("upgrade", "head")
    assert upgrade.returncode == 0, upgrade.stderr
    assert (
        migration_db.scalar(
            "SELECT store_type FROM stores WHERE id = %s",
            (store_id,),
        )
        == "general_retail"
    )

    with pytest.raises(psycopg.errors.CheckViolation):
        migration_db.execute(
            "UPDATE stores SET store_type = 'unknown' WHERE id = %s",
            (store_id,),
        )


def test_barcode_assignment_backfill(migration_db: MigrationDatabase) -> None:
    # 1. Upgrade to revision before 0b3b78c33ecc (i.e. 73c1987d2eb0)
    assert migration_db.run_alembic("upgrade", "73c1987d2eb0").returncode == 0

    user_id = uuid.uuid4()
    store_id = uuid.uuid4()
    prod_with_barcode = uuid.uuid4()
    prod_without_barcode = uuid.uuid4()

    migration_db.execute(
        "INSERT INTO users (id, firebase_uid, phone_number, display_name, "
        "is_active, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, TRUE, now(), now())",
        (user_id, "fb-bc-user", "+919988776603", "Barcode User"),
    )
    migration_db.execute(
        "INSERT INTO stores (id, name, currency_code, join_code, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, now(), now())",
        (store_id, "Barcode Mig Store", "INR", "8K4M1T"),
    )
    migration_db.execute(
        "INSERT INTO store_memberships (id, store_id, user_id, membership_type, status, "
        "created_at, updated_at) "
        "VALUES (%s, %s, %s, 'owner', 'active', now(), now())",
        (uuid.uuid4(), store_id, user_id),
    )
    migration_db.execute(
        "INSERT INTO products (id, store_id, name, barcode, base_unit, cost_price_paise, "
        "default_selling_price_paise, stock_base_quantity, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, %s, 0, 0, 0, 1, now(), now())",
        (prod_with_barcode, store_id, "Barcoded Product", "8901234567890", "piece"),
    )
    migration_db.execute(
        "INSERT INTO products (id, store_id, name, barcode, base_unit, cost_price_paise, "
        "default_selling_price_paise, stock_base_quantity, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, NULL, %s, 0, 0, 0, 1, now(), now())",
        (prod_without_barcode, store_id, "Unbarcoded Product", "piece"),
    )

    # 2. Upgrade to head
    upgrade = migration_db.run_alembic("upgrade", "head")
    assert upgrade.returncode == 0, upgrade.stderr

    with psycopg.connect(migration_db.url) as conn:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT code, product_id, selling_option_id, is_active, origin, created_by_user_id "
                "FROM store_barcode_assignments WHERE store_id = %s",
                (store_id,),
            )
            rows = cur.fetchall()

    assert len(rows) == 1
    assert rows[0][0] == "8901234567890"
    assert rows[0][1] == prod_with_barcode
    assert rows[0][2] is None
    assert rows[0][3] is True
    assert rows[0][4] == "manual"
    assert rows[0][5] == user_id

    # 3. Downgrade to 73c1987d2eb0
    downgrade = migration_db.run_alembic("downgrade", "73c1987d2eb0")
    assert downgrade.returncode == 0, downgrade.stderr

    with psycopg.connect(migration_db.url) as conn:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT EXISTS (SELECT FROM information_schema.tables "
                "WHERE table_name = 'store_barcode_assignments')"
            )
            row = cur.fetchone()
            assert row is not None
            table_exists = row[0]
            assert table_exists is False

    # 4. Re-upgrade to head
    re_upgrade = migration_db.run_alembic("upgrade", "head")
    assert re_upgrade.returncode == 0, re_upgrade.stderr


def test_bill_line_cost_snapshot_metadata_is_registered() -> None:
    from sqlalchemy import Table

    from src.billing.models import BillLine

    table = BillLine.__table__
    assert isinstance(table, Table)
    cols = table.columns
    assert "cost_price_paise" in cols
    assert cols["cost_price_paise"].nullable is True
    assert "cost_basis_base_quantity" in cols
    assert cols["cost_basis_base_quantity"].nullable is True
    assert "line_cost_total_paise" in cols
    assert cols["line_cost_total_paise"].nullable is True

    check_names = {c.name for c in table.constraints if hasattr(c, "name")}
    assert "chk_bill_lines_cost_price_non_negative" in check_names
    assert "chk_bill_lines_cost_basis_positive" in check_names
    assert "chk_bill_lines_line_cost_total_non_negative" in check_names
    assert "chk_bill_lines_cost_fields_all_or_none" in check_names


def test_receipt_pricing_and_hsn_migration_round_trip(
    migration_db: MigrationDatabase,
) -> None:
    upgrade = migration_db.run_alembic("upgrade", "head")
    assert upgrade.returncode == 0, upgrade.stderr

    assert (
        migration_db.scalar(
            "SELECT count(*) FROM information_schema.columns "
            "WHERE table_name = 'products' AND column_name = 'hsn_code'"
        )
        == 1
    )
    for column_name in (
        "receipt_selling_price_paise",
        "receipt_selling_price_basis_base_quantity",
        "receipt_primary_selling_option_id",
    ):
        assert (
            migration_db.scalar(
                "SELECT count(*) FROM information_schema.columns "
                "WHERE table_name = 'inventory_ledger_entries' AND column_name = %s",
                (column_name,),
            )
            == 1
        )

    downgrade = migration_db.run_alembic("downgrade", "09a00934323c")
    assert downgrade.returncode == 0, downgrade.stderr
    assert (
        migration_db.scalar(
            "SELECT count(*) FROM information_schema.columns "
            "WHERE table_name = 'products' AND column_name = 'hsn_code'"
        )
        == 0
    )
    assert (
        migration_db.scalar(
            "SELECT count(*) FROM information_schema.columns "
            "WHERE table_name = 'inventory_ledger_entries' "
            "AND column_name LIKE %s",
            ("receipt_selling_price%",),
        )
        == 0
    )


def test_orders_migration_creates_tables_and_grants_cashier(
    migration_db: MigrationDatabase,
) -> None:
    migration_db.run_alembic("upgrade", "head")
    assert migration_db.scalar("SELECT to_regclass('public.orders') IS NOT NULL") is True
    assert migration_db.scalar("SELECT to_regclass('public.order_lines') IS NOT NULL") is True
    assert migration_db.scalar("SELECT to_regclass('public.order_events') IS NOT NULL") is True
    assert (
        migration_db.scalar(
            "SELECT count(*) FROM role_permissions rp "
            "JOIN roles r ON r.id = rp.role_id "
            "WHERE r.code = 'cashier' AND rp.permission_code LIKE 'orders.%%'"
        )
        == 3
    )


def test_orders_migration_downgrade_succeeds_when_empty(
    migration_db: MigrationDatabase,
) -> None:
    migration_db.run_alembic("upgrade", "head")
    migration_db.run_alembic("downgrade", "c3d4e5f60718")
    assert migration_db.scalar("SELECT to_regclass('public.orders')") is None


def test_orders_migration_downgrade_refuses_when_data_exists(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", "head").returncode == 0

    user_id = uuid.uuid4()
    store_id = uuid.uuid4()
    customer_id = uuid.uuid4()
    order_id = uuid.uuid4()

    migration_db.execute(
        "INSERT INTO users (id, firebase_uid, phone_number, display_name, "
        "is_active, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, TRUE, now(), now())",
        (user_id, "fb-orders-user", "+919988776604", "Orders User"),
    )
    migration_db.execute(
        "INSERT INTO stores (id, name, currency_code, join_code, store_type, public_slug, "
        "created_at, updated_at) VALUES (%s, %s, %s, %s, %s, 'shop-test', now(), now())",
        (store_id, "Orders Store", "INR", "8K4M1U", "kirana_grocery"),
    )
    migration_db.execute(
        "INSERT INTO customers (id, store_id, phone_number, display_name, "
        "created_at, updated_at) VALUES (%s, %s, %s, %s, now(), now())",
        (customer_id, store_id, "+919811100001", "Asha"),
    )
    migration_db.execute(
        "INSERT INTO orders (id, store_id, number, customer_id, status, fulfilment, "
        "payment_method, placed_total_paise, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, %s, %s, %s, %s, 1, now(), now())",
        (order_id, store_id, 1, customer_id, "placed", "pickup", "cod", 0),
    )

    downgrade = migration_db.run_alembic("downgrade", "c3d4e5f60718")
    assert downgrade.returncode != 0
    assert "orders contains data" in downgrade.stdout + downgrade.stderr
    assert migration_db.scalar("SELECT to_regclass('public.orders')") == "orders"


def test_store_stock_policy_migration_defaults_existing_stores_and_enforces_check(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", "a4b5c6d7e8f9").returncode == 0

    store_id = uuid.uuid4()
    migration_db.execute(
        "INSERT INTO stores (id, name, currency_code, join_code, store_type, "
        "created_at, updated_at) VALUES (%s, %s, %s, %s, %s, now(), now())",
        (store_id, "Existing Store", "INR", "7P3M2K", "kirana_grocery"),
    )

    assert migration_db.run_alembic("upgrade", "head").returncode == 0
    assert (
        migration_db.scalar("SELECT stock_policy FROM stores WHERE id = %s", (store_id,)) == "warn"
    )

    with pytest.raises(psycopg.errors.CheckViolation):
        migration_db.execute(
            "UPDATE stores SET stock_policy = %s WHERE id = %s",
            ("invalid", store_id),
        )

    assert migration_db.run_alembic("downgrade", "a4b5c6d7e8f9").returncode == 0
    assert (
        migration_db.scalar(
            "SELECT count(*) FROM information_schema.columns "
            "WHERE table_name = 'stores' AND column_name = 'stock_policy'"
        )
        == 0
    )
    assert (
        migration_db.scalar(
            "SELECT count(*) FROM pg_constraint WHERE conname = 'chk_stores_stock_policy'"
        )
        == 0
    )


def test_stock_policy_migration_puts_every_store_on_warn(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", "b5e1f7a2c9d4").returncode == 0

    stores = {}
    for index, policy in enumerate(("allow", "warn", "block")):
        store_id = uuid.uuid4()
        stores[store_id] = policy
        migration_db.execute(
            "INSERT INTO stores (id, name, currency_code, join_code, store_type, "
            "stock_policy, public_slug, created_at, updated_at) "
            "VALUES (%s, %s, %s, %s, %s, %s, %s, now(), now())",
            (
                store_id,
                f"{policy} store",
                "INR",
                f"7P3M2{index}",
                "kirana_grocery",
                policy,
                f"{policy}-store-{index}",
            ),
        )

    assert migration_db.run_alembic("upgrade", "c6d2a8f4e1b7").returncode == 0
    for store_id in stores:
        assert (
            migration_db.scalar("SELECT stock_policy FROM stores WHERE id = %s", (store_id,))
            == "warn"
        )

    assert migration_db.run_alembic("downgrade", "b5e1f7a2c9d4").returncode == 0


def test_drop_product_non_negative_stock_constraint_migration(
    migration_db: MigrationDatabase,
) -> None:
    assert migration_db.run_alembic("upgrade", "7b3e9a1c4d2f").returncode == 0

    store_id = uuid.uuid4()
    product_id = uuid.uuid4()
    migration_db.execute(
        "INSERT INTO stores (id, name, currency_code, join_code, store_type, "
        "created_at, updated_at) VALUES (%s, %s, %s, %s, %s, now(), now())",
        (store_id, "Negative Stock Mig Store", "INR", "7P3M2N", "kirana_grocery"),
    )

    with pytest.raises(psycopg.errors.CheckViolation):
        migration_db.execute(
            "INSERT INTO products (id, store_id, name, base_unit, cost_price_paise, "
            "default_selling_price_paise, stock_base_quantity, version, created_at, updated_at) "
            "VALUES (%s, %s, %s, %s, 0, 0, -1, 1, now(), now())",
            (product_id, store_id, "Negative Item", "piece"),
        )

    upgrade = migration_db.run_alembic("upgrade", "head")
    assert upgrade.returncode == 0, upgrade.stderr
    assert (
        migration_db.scalar(
            "SELECT count(*) FROM pg_constraint WHERE conname = 'chk_products_stock_non_negative'"
        )
        == 0
    )

    migration_db.execute(
        "INSERT INTO products (id, store_id, name, base_unit, cost_price_paise, "
        "default_selling_price_paise, stock_base_quantity, version, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, 0, 0, -1, 1, now(), now())",
        (product_id, store_id, "Negative Item", "piece"),
    )
    assert (
        migration_db.scalar("SELECT stock_base_quantity FROM products WHERE id = %s", (product_id,))
        == -1
    )

    # Downgrade must fail while any product has negative stock.
    failed_downgrade = migration_db.run_alembic("downgrade", "7b3e9a1c4d2f")
    assert failed_downgrade.returncode != 0

    # Once stock is brought back to >= 0, downgrade restores the constraint.
    migration_db.execute(
        "UPDATE products SET stock_base_quantity = 0 WHERE id = %s",
        (product_id,),
    )
    ok_downgrade = migration_db.run_alembic("downgrade", "7b3e9a1c4d2f")
    assert ok_downgrade.returncode == 0, ok_downgrade.stderr
    assert (
        migration_db.scalar(
            "SELECT count(*) FROM pg_constraint WHERE conname = 'chk_products_stock_non_negative'"
        )
        == 1
    )


def test_public_slug_migration_backfills_existing_stores(migration_db: MigrationDatabase) -> None:
    assert migration_db.run_alembic("upgrade", "9c4f1d2e8a3b").returncode == 0

    store_ids = [uuid.uuid4(), uuid.uuid4()]
    for store_id, join_code in zip(store_ids, ["7P3M2P", "7P3M2Q"], strict=True):
        migration_db.execute(
            "INSERT INTO stores (id, name, currency_code, join_code, store_type, "
            "created_at, updated_at) VALUES (%s, %s, %s, %s, %s, now(), now())",
            (store_id, "Rahul Store", "INR", join_code, "kirana_grocery"),
        )

    upgrade = migration_db.run_alembic("upgrade", "head")
    assert upgrade.returncode == 0, upgrade.stderr
    slugs = [
        migration_db.scalar("SELECT public_slug FROM stores WHERE id = %s", (store_id,))
        for store_id in store_ids
    ]
    assert all(re.fullmatch("rahul-store-[a-z2-9]{4}", str(slug)) for slug in slugs)
    assert slugs[0] != slugs[1]

    assert migration_db.run_alembic("downgrade", "9c4f1d2e8a3b").returncode == 0
