import pytest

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


def test_bot_settings_defaults() -> None:
    settings = Settings()
    assert settings.BOT_ENABLED is False
    assert settings.BOT_POLL_SECONDS == 5.0
    assert settings.WHATSAPP_GRAPH_VERSION == "v23.0"
