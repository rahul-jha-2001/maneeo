from functools import lru_cache
from typing import Any, Literal

from pydantic import Field, SecretStr, field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    ENVIRONMENT: Literal["development", "test", "production"] = Field(default="development")
    DATABASE_URL: str = Field(
        default="postgresql+psycopg://postgres:postgres@localhost:5434/retail_db"
    )
    FIREBASE_PROJECT_ID: str | None = Field(default=None)
    FIREBASE_CREDENTIALS_PATH: str | None = Field(default=None)
    CORS_ORIGINS: list[str] = Field(default=["*"])
    DB_TIMEOUT_SECONDS: float = Field(default=10.0)
    # Each bot turn holds one connection (the conversation lock) for the whole turn,
    # including the LLM call, and opens another per retail call; HTTP requests share
    # the same pool. SQLAlchemy's default (5 + 10) is below Cloud Run's concurrency=16.
    DB_POOL_SIZE: int = Field(default=10, gt=0)
    DB_MAX_OVERFLOW: int = Field(default=10, ge=0)
    EMBEDDING_MODEL_PATH: str | None = Field(default=None)
    ANTHROPIC_API_KEY: SecretStr | None = Field(default=None)
    # How long a verified Firebase ID token is accepted again without asking Google
    # (each check is a network call when revocation is checked). 0 turns caching off.
    BOT_ENABLED: bool = Field(default=False)
    BOT_INBOUND_TOKEN: SecretStr | None = Field(default=None)
    # Bot turns handled at once. A turn holds two pooled connections (the conversation
    # lock plus one retail call), so 2 x this must stay well under the pool size.
    BOT_MAX_CONCURRENT_TURNS: int = Field(default=4, gt=0)
    BOT_POLL_SECONDS: float = Field(default=5.0, gt=0)
    AGENT_LLM_PROVIDER: Literal["sarvam", "anthropic"] = Field(default="sarvam")
    AGENT_PARSE_MODEL: str | None = Field(default=None)  # None: the provider's default
    AGENT_LLM_TIMEOUT_SECONDS: float = Field(default=10.0, gt=0)
    # Sarvam's real quota is not documented where we looked; tune these to the plan.
    AGENT_LLM_REQUESTS_PER_MINUTE: int = Field(default=30, gt=0)
    AGENT_LLM_MAX_CONCURRENT: int = Field(default=2, gt=0)
    AGENT_LLM_MAX_QUEUE_WAIT_SECONDS: float = Field(default=5.0, gt=0)
    SARVAM_API_KEY: SecretStr | None = Field(default=None)
    WHATSAPP_NUMBERS: str = Field(default="")  # phone_number_id:store_uuid,...
    WHATSAPP_ACCESS_TOKEN: SecretStr | None = Field(default=None)
    PUBLIC_BASE_URL: str = ""
    META_APP_ID: str = ""
    META_ES_CONFIG_ID: str = ""
    WHATSAPP_KEK_KEYS: dict[str, SecretStr] = Field(default_factory=dict)
    WHATSAPP_KEK_CURRENT: str = ""
    WHATSAPP_APP_SECRET: SecretStr | None = Field(default=None)
    WHATSAPP_VERIFY_TOKEN: SecretStr | None = Field(default=None)
    WHATSAPP_GRAPH_VERSION: str = Field(default="v23.0")
    WHATSAPP_SEND_SECONDS: float = Field(default=2.0, gt=0)
    MATCH_MIN_SCORE: float = Field(default=0.5, ge=-1.0, le=1.0)
    LOG_LEVEL: str = Field(default="INFO")
    LOG_FORMAT: Literal["console", "json"] = Field(default="console")
    LOG_REQUEST_BODIES: bool = Field(default=False)
    OTEL_ENABLED: bool = Field(default=True)
    OTEL_EXPORTER_OTLP_ENDPOINT: str = Field(default="http://localhost:4317")
    OTEL_TRACES_SAMPLER_RATIO: float = Field(default=1.0, ge=0.0, le=1.0)
    DEMO_STORE_SEEDING_ENABLED: bool = Field(default=False)
    DEMO_STORE_ALLOWED_FIREBASE_UIDS: list[str] = Field(default_factory=list)

    @field_validator(
        "ANTHROPIC_API_KEY",
        "BOT_INBOUND_TOKEN",
        "SARVAM_API_KEY",
        "WHATSAPP_ACCESS_TOKEN",
        "WHATSAPP_APP_SECRET",
        "WHATSAPP_VERIFY_TOKEN",
        mode="before",
    )
    @classmethod
    def blank_secret_is_unset(cls, value: Any) -> Any:
        """A blank or whitespace-only secret counts as unset, and padding is dropped.

        An empty `KEY=` line in .env or a secret with a trailing newline must not
        become a usable credential (an HMAC key of spaces) or a half-configured feature.
        """
        if isinstance(value, SecretStr):
            value = value.get_secret_value()
        if isinstance(value, str):
            return value.strip() or None
        return value

    @model_validator(mode="before")
    @classmethod
    def apply_environment_defaults(cls, data: Any) -> Any:
        """Observability defaults depend on the environment unless set explicitly."""
        if not isinstance(data, dict):
            return data
        keys = {str(key).lower(): key for key in data}
        environment = data.get(keys.get("environment", ""), "development")
        defaults: dict[str, Any] = {
            "log_format": "console" if environment == "development" else "json",
            "log_request_bodies": environment == "development",
            # Production exports traces only when a collector is configured explicitly.
            "otel_enabled": environment == "development"
            or (environment == "production" and "otel_exporter_otlp_endpoint" in keys),
        }
        for name, value in defaults.items():
            if name not in keys:
                data[name.upper()] = value
        return data

    @model_validator(mode="after")
    def bot_turns_fit_the_pool(self) -> "Settings":
        if self.BOT_ENABLED and 2 * self.BOT_MAX_CONCURRENT_TURNS >= (
            self.DB_POOL_SIZE + self.DB_MAX_OVERFLOW
        ):
            raise ValueError(
                "BOT_MAX_CONCURRENT_TURNS must leave pool room: each turn holds two "
                "connections, so 2 x turns must be below DB_POOL_SIZE + DB_MAX_OVERFLOW"
            )
        return self

    @model_validator(mode="after")
    def validate_production_safety(self) -> "Settings":
        if self.ENVIRONMENT == "production":
            if not self.FIREBASE_PROJECT_ID:
                raise ValueError("FIREBASE_PROJECT_ID must be provided in production")
            if any(origin.strip() == "*" for origin in self.CORS_ORIGINS):
                raise ValueError("Wildcard CORS origin '*' is forbidden in production")
            if "postgres:postgres@localhost" in self.DATABASE_URL:
                raise ValueError("Default development database credentials forbidden in production")
            if self.LOG_REQUEST_BODIES:
                raise ValueError("LOG_REQUEST_BODIES must be false in production")
            if self.DEMO_STORE_SEEDING_ENABLED and not self.DEMO_STORE_ALLOWED_FIREBASE_UIDS:
                raise ValueError(
                    "DEMO_STORE_ALLOWED_FIREBASE_UIDS must not be empty when demo store "
                    "seeding is enabled in production"
                )
        return self


@lru_cache
def get_settings() -> Settings:
    return Settings()
