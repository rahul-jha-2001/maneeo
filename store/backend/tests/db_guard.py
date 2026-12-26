"""Refuse to run the suite against a database that is not clearly a test database.

The fixtures TRUNCATE users, stores, memberships and related tables before every
test. Pointing them at a development or production database destroys its data.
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
    """Allow only databases that have `test` as a whole word in their name.

    `retail_db_test`, `ci_test_run_7` and `TEST_retail` pass; `retail_db`,
    `postgres`, `latest_data` and `contest` do not.
    """
    name = _database_name(url)
    words = re.split(r"[_\-.]", name.lower()) if name else []
    if "test" in words:
        return
    shown = name if name else "(unparseable DATABASE_URL)"
    raise UnsafeTestDatabaseError(
        f"Refusing to run the test suite against database {shown!r}: the fixtures "
        "TRUNCATE users, stores and memberships before every test, which would "
        "destroy its data.\n"
        "Point DATABASE_URL at a database whose name contains 'test', migrated to "
        "head, for example:\n"
        "  DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test "
        ".venv/bin/pytest -q\n"
        "(store/backend/scripts/run_tests.sh does this for you.)"
    )
