from pathlib import Path

import pytest
from pydantic import SecretStr, ValidationError

from src.shared.config import Settings


def test_production_config_rejects_wildcard_cors() -> None:
    with pytest.raises(ValueError, match="Wildcard CORS origin '\\*' is forbidden in production"):
        Settings(
            ENVIRONMENT="production",
            FIREBASE_PROJECT_ID="my-firebase-prod",
            CORS_ORIGINS=["*"],
            DATABASE_URL="postgresql+asyncpg://user:pass@remote:5432/db",
        )


def test_production_config_requires_firebase_project_id() -> None:
    with pytest.raises(ValueError, match="FIREBASE_PROJECT_ID must be provided in production"):
        Settings(
            ENVIRONMENT="production",
            FIREBASE_PROJECT_ID="",
            CORS_ORIGINS=["https://app.example.com"],
            DATABASE_URL="postgresql+asyncpg://user:pass@remote:5432/db",
        )


def test_development_config_allows_local_defaults() -> None:
    settings = Settings(
        ENVIRONMENT="development",
        CORS_ORIGINS=["*"],
    )
    assert settings.ENVIRONMENT == "development"
    assert "*" in settings.CORS_ORIGINS
    assert settings.DEMO_STORE_SEEDING_ENABLED is False
    assert settings.DEMO_STORE_ALLOWED_FIREBASE_UIDS == []


def test_production_rejects_demo_seeding_without_an_allowlist() -> None:
    with pytest.raises(
        ValueError,
        match="DEMO_STORE_ALLOWED_FIREBASE_UIDS must not be empty",
    ):
        Settings(
            ENVIRONMENT="production",
            FIREBASE_PROJECT_ID="my-firebase-prod",
            CORS_ORIGINS=["https://app.example.com"],
            DATABASE_URL="postgresql+asyncpg://user:pass@remote:5432/db",
            DEMO_STORE_SEEDING_ENABLED=True,
            DEMO_STORE_ALLOWED_FIREBASE_UIDS=[],
        )


def test_production_config_rejects_request_body_logging() -> None:
    with pytest.raises(ValueError, match="LOG_REQUEST_BODIES"):
        Settings(
            ENVIRONMENT="production",
            FIREBASE_PROJECT_ID="my-firebase-prod",
            CORS_ORIGINS=["https://app.example.com"],
            DATABASE_URL="postgresql+asyncpg://user:pass@remote:5432/db",
            LOG_REQUEST_BODIES=True,
        )


@pytest.mark.parametrize(
    ("environment", "log_format", "otel", "bodies"),
    [
        ("development", "console", True, True),
        ("test", "json", False, False),
        ("production", "json", False, False),
    ],
)
def test_observability_defaults_follow_environment(
    environment: str, log_format: str, otel: bool, bodies: bool
) -> None:
    settings = Settings(
        ENVIRONMENT=environment,  # type: ignore[arg-type]
        FIREBASE_PROJECT_ID="my-firebase-prod",
        CORS_ORIGINS=["https://app.example.com"],
        DATABASE_URL="postgresql+asyncpg://user:pass@remote:5432/db",
    )

    assert settings.LOG_FORMAT == log_format
    assert settings.OTEL_ENABLED is otel
    assert settings.LOG_REQUEST_BODIES is bodies
    assert settings.OTEL_TRACES_SAMPLER_RATIO == 1.0


def test_production_enables_tracing_only_with_an_explicit_endpoint() -> None:
    settings = Settings(
        ENVIRONMENT="production",
        FIREBASE_PROJECT_ID="my-firebase-prod",
        CORS_ORIGINS=["https://app.example.com"],
        DATABASE_URL="postgresql+asyncpg://user:pass@remote:5432/db",
        OTEL_EXPORTER_OTLP_ENDPOINT="http://collector:4317",
    )

    assert settings.OTEL_ENABLED is True


DEFAULTED = (
    "BOT_ENABLED",
    "BOT_POLL_SECONDS",
    "WHATSAPP_GRAPH_VERSION",
    "DB_POOL_SIZE",
    "DB_MAX_OVERFLOW",
    "BOT_MAX_CONCURRENT_TURNS",
)


def defaults_only(monkeypatch: pytest.MonkeyPatch) -> Settings:
    """Settings as the code defines them: no backend/.env, no shell overrides.

    A developer's .env (e.g. BOT_ENABLED=true for the local bot smoke test) must not
    change what these tests see.
    """
    for name in DEFAULTED:
        monkeypatch.delenv(name, raising=False)
    return Settings(_env_file=None)  # type: ignore[call-arg]


def test_bot_settings_defaults(monkeypatch: pytest.MonkeyPatch) -> None:
    settings = defaults_only(monkeypatch)
    assert settings.BOT_ENABLED is False
    assert settings.BOT_POLL_SECONDS == 5.0
    assert settings.WHATSAPP_GRAPH_VERSION == "v23.0"


def test_bot_settings_ignore_the_developer_env_file(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    env_file = tmp_path / ".env"
    env_file.write_text("BOT_ENABLED=true\n")
    for name in DEFAULTED:
        monkeypatch.delenv(name, raising=False)
    assert Settings(_env_file=env_file).BOT_ENABLED is True  # type: ignore[call-arg]
    assert defaults_only(monkeypatch).BOT_ENABLED is False


@pytest.mark.parametrize("field", ["BOT_POLL_SECONDS", "WHATSAPP_SEND_SECONDS"])
def test_bot_intervals_must_be_positive(field: str) -> None:
    with pytest.raises(ValidationError, match=field):
        Settings(_env_file=None, **{field: 0})  # type: ignore[call-arg, arg-type]


def test_pool_settings_defaults(monkeypatch: pytest.MonkeyPatch) -> None:
    settings = defaults_only(monkeypatch)
    assert settings.DB_POOL_SIZE == 10
    assert settings.DB_MAX_OVERFLOW == 10


def test_engine_uses_the_pool_settings() -> None:
    from src.shared.config import get_settings
    from src.shared.database import engine

    assert engine.pool.size() == get_settings().DB_POOL_SIZE  # type: ignore[attr-defined]
    assert engine.pool._max_overflow == get_settings().DB_MAX_OVERFLOW  # type: ignore[attr-defined]


def test_bot_turn_limit_defaults_to_four(monkeypatch: pytest.MonkeyPatch) -> None:
    assert defaults_only(monkeypatch).BOT_MAX_CONCURRENT_TURNS == 4


def test_bot_turns_must_leave_room_in_the_pool() -> None:
    sizes = {"DB_POOL_SIZE": 5, "DB_MAX_OVERFLOW": 3}
    with pytest.raises(ValidationError, match="BOT_MAX_CONCURRENT_TURNS"):
        Settings(_env_file=None, BOT_ENABLED=True, BOT_MAX_CONCURRENT_TURNS=4, **sizes)  # type: ignore[call-arg, arg-type]
    Settings(_env_file=None, BOT_ENABLED=True, BOT_MAX_CONCURRENT_TURNS=3, **sizes)  # type: ignore[call-arg, arg-type]
    Settings(_env_file=None, BOT_ENABLED=False, BOT_MAX_CONCURRENT_TURNS=4, **sizes)  # type: ignore[call-arg, arg-type]


SECRETS = (
    "ANTHROPIC_API_KEY",
    "BOT_INBOUND_TOKEN",
    "SARVAM_API_KEY",
    "WHATSAPP_ACCESS_TOKEN",
    "WHATSAPP_APP_SECRET",
    "WHATSAPP_VERIFY_TOKEN",
)


@pytest.mark.parametrize("field", SECRETS)
@pytest.mark.parametrize("blank", ["", "   ", "\n"])
def test_blank_secrets_are_unset(field: str, blank: str) -> None:
    assert getattr(Settings(_env_file=None, **{field: blank}), field) is None  # type: ignore[call-arg, arg-type]


@pytest.mark.parametrize("field", SECRETS)
def test_secret_padding_is_dropped(field: str) -> None:
    for given in (" s3cret\n", SecretStr(" s3cret\n")):
        value = getattr(Settings(_env_file=None, **{field: given}), field)  # type: ignore[call-arg, arg-type]
        assert value.get_secret_value() == "s3cret"
