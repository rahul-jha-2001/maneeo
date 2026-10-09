import os
import subprocess
import uuid
from collections.abc import Iterator
from dataclasses import dataclass
from typing import Any

import psycopg
import pytest


@dataclass
class MigrationDatabase:
    name: str
    url: str

    def run_alembic(self, *args: str) -> subprocess.CompletedProcess[str]:
        env = os.environ.copy()
        env["DATABASE_URL"] = self.url
        env.pop("PYTHONPATH", None)
        return subprocess.run(
            [".venv/bin/alembic", *args],
            cwd="/home/rahul/some-shit/backend",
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
    assert migration_db.run_alembic("upgrade", "head").returncode == 0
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
    assert perm_count == 12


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
