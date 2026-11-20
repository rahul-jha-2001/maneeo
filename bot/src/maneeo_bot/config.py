from functools import lru_cache
from typing import Literal

from pydantic import Field, SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class BotSettings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    BOT_DATABASE_URL: str = Field(
        default="postgresql+psycopg://postgres:postgres@localhost:5434/maneeo_bot"
    )
    MANEEO_API_URL: str = Field(default="http://127.0.0.1:8000")
    MANEEO_BOT_KEYS: SecretStr | None = Field(default=None)
    BOT_INBOUND_TOKEN: SecretStr | None = Field(default=None)
    BOT_POLL_SECONDS: float = Field(default=5.0, gt=0)
    AGENT_LLM_PROVIDER: Literal["sarvam", "anthropic"] = Field(default="sarvam")
    AGENT_PARSE_MODEL: str | None = Field(default=None)  # None: the provider's default
    AGENT_LLM_TIMEOUT_SECONDS: float = Field(default=10.0, gt=0)
    # Sarvam's real quota is not documented where we looked; tune these to the plan.
    AGENT_LLM_REQUESTS_PER_MINUTE: int = Field(default=30, gt=0)
    AGENT_LLM_MAX_CONCURRENT: int = Field(default=2, gt=0)
    AGENT_LLM_MAX_QUEUE_WAIT_SECONDS: float = Field(default=5.0, gt=0)
    SARVAM_API_KEY: SecretStr | None = Field(default=None)
    ANTHROPIC_API_KEY: SecretStr | None = Field(default=None)
    WHATSAPP_NUMBERS: str = Field(default="")  # phone_number_id:store_uuid,...
    WHATSAPP_ACCESS_TOKEN: SecretStr | None = Field(default=None)
    WHATSAPP_APP_SECRET: SecretStr | None = Field(default=None)
    WHATSAPP_VERIFY_TOKEN: SecretStr | None = Field(default=None)
    WHATSAPP_GRAPH_VERSION: str = Field(default="v23.0")
    WHATSAPP_SEND_SECONDS: float = Field(default=2.0, gt=0)


@lru_cache
def get_settings() -> BotSettings:
    return BotSettings()
