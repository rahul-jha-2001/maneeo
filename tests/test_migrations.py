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
