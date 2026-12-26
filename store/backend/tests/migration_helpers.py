"""Reusable temp-database fixture for migration tests."""

import os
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
