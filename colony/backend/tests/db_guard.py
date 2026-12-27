"""Refuse to run the suite against a database that is not clearly a test database.

The fixtures empty every table in schema `colony` before every test. Pointing
them at a development or production database destroys its data.
"""

import re

from sqlalchemy.engine import make_url
from sqlalchemy.exc import ArgumentError


class UnsafeTestDatabaseError(Exception):
    pass


def _database_name(url: str) -> str | None:
    try:
        return make_url(url).database
    except ArgumentError:
        return None


def assert_test_database(url: str) -> None:
    """Allow only databases that have `test` as a whole word in their name."""
    name = _database_name(url)
    words = re.split(r"[_\-.]", name.lower()) if name else []
    if "test" in words:
        return
    shown = name if name else "(unparseable DATABASE_URL)"
    raise UnsafeTestDatabaseError(
        f"Refusing to run the test suite against database {shown!r}: the fixtures "
        "empty every table in schema 'colony' before every test, which would "
        "destroy its data.\n"
        "Point DATABASE_URL at a database whose name contains 'test', migrated to "
        "head, for example:\n"
        "  DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5436/colony_db_test "
        ".venv/bin/pytest -q\n"
        "(colony/backend/scripts/run_tests.sh does this for you.)"
    )
