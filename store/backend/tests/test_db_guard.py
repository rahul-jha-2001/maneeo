import pytest

from tests.db_guard import UnsafeTestDatabaseError, assert_test_database


@pytest.mark.parametrize(
    "url",
    [
        "postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test",
        "postgresql+psycopg://postgres:postgres@localhost:5434/retail_db_test_embeddings",
        "postgresql://u:p@db.internal:5432/ci_test_run_7",
        "postgresql+psycopg://postgres:postgres@localhost/TEST_retail",
    ],
)
def test_test_databases_are_allowed(url: str) -> None:
    assert_test_database(url)


@pytest.mark.parametrize(
    "url",
    [
        "postgresql+psycopg://postgres:postgres@localhost:5434/retail_db",
        "postgresql+psycopg://postgres:postgres@localhost:5434/postgres",
        "postgresql://u:p@prod-host:5432/retail",
        "postgresql+psycopg://postgres:postgres@localhost:5434/",
        "postgresql+psycopg://postgres:contest@localhost:5434/retail_db",
        "not a url",
    ],
)
def test_real_or_unknown_databases_are_refused(url: str) -> None:
    with pytest.raises(UnsafeTestDatabaseError):
        assert_test_database(url)


def test_refusal_message_tells_the_developer_what_to_do() -> None:
    with pytest.raises(UnsafeTestDatabaseError) as info:
        assert_test_database("postgresql+psycopg://postgres:postgres@localhost:5434/retail_db")
    message = str(info.value)
    assert "retail_db" in message
    assert "DATABASE_URL" in message
    assert "truncate" in message.lower()
