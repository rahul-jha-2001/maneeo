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
