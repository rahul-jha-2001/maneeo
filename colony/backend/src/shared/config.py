from functools import lru_cache
from typing import Any, Literal

from pydantic import Field, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    ENVIRONMENT: Literal["development", "test", "production"] = Field(default="development")
    DATABASE_URL: str = Field(
        default="postgresql+psycopg://postgres:postgres@localhost:5436/colony_db"
    )
    FIREBASE_PROJECT_ID: str | None = Field(default=None)
    FIREBASE_CREDENTIALS_PATH: str | None = Field(default=None)
    DB_POOL_SIZE: int = Field(default=5, gt=0)
    DB_MAX_OVERFLOW: int = Field(default=5, ge=0)
    DB_TIMEOUT_SECONDS: float = Field(default=10.0, gt=0)
    LOG_LEVEL: str = Field(default="INFO")
    LOG_FORMAT: Literal["console", "json"] = Field(default="console")
    LOG_REQUEST_BODIES: bool = Field(default=False)
    MAX_UPLOAD_BYTES: int = Field(default=5_242_880, gt=0)
    IMPORT_MAX_ROWS: int = Field(default=10_000, gt=0)
    # Empty bucket = files on local disk (development and tests).
    FILES_BUCKET: str = Field(default="")
    FILES_LOCAL_DIR: str = Field(default="/tmp/maneeo-colony-files")
    PUBLIC_BASE_URL: str = Field(default="http://localhost:8082")
    # Signs local file links; must be set outside development and tests.
    LINK_SIGNING_KEY: str = Field(default="dev-only-key")
    RUN_BACKGROUND_JOBS: bool = Field(default=True)
    # Lets anyone log in as any phone number. Refused outside development.
    DEV_LOGIN: bool = Field(default=False)

    @model_validator(mode="after")
    def refuse_dev_login_elsewhere(self) -> "Settings":
        if self.DEV_LOGIN and self.ENVIRONMENT != "development":
            raise ValueError("DEV_LOGIN is only allowed when ENVIRONMENT=development")
        return self

    @model_validator(mode="before")
    @classmethod
    def apply_environment_defaults(cls, data: Any) -> Any:
        if not isinstance(data, dict):
            return data
        keys = {str(key).lower(): key for key in data}
        environment = data.get(keys.get("environment", ""), "development")
        defaults: dict[str, Any] = {
            "log_format": "console" if environment == "development" else "json",
            "log_request_bodies": environment == "development",
        }
        updated = dict(data)
        for lower_name, value in defaults.items():
            if lower_name not in keys:
                updated[lower_name.upper()] = value
        return updated

    @model_validator(mode="after")
    def require_a_real_signing_key(self) -> "Settings":
        if self.ENVIRONMENT == "production" and self.LINK_SIGNING_KEY in ("", "dev-only-key"):
            raise ValueError("LINK_SIGNING_KEY must be set in production")
        return self


@lru_cache
def get_settings() -> Settings:
    return Settings()
