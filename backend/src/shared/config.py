from functools import lru_cache
from typing import Literal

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
        default="postgresql+psycopg://postgres:postgres@localhost:5434/retail_db"
    )
    FIREBASE_PROJECT_ID: str | None = Field(default=None)
    FIREBASE_CREDENTIALS_PATH: str | None = Field(default=None)
    CORS_ORIGINS: list[str] = Field(default=["*"])
    DB_TIMEOUT_SECONDS: float = Field(default=10.0)
    EMBEDDING_MODEL_PATH: str | None = Field(default=None)
    MATCH_MIN_SCORE: float = Field(default=0.5, ge=-1.0, le=1.0)

    @model_validator(mode="after")
    def validate_production_safety(self) -> "Settings":
        if self.ENVIRONMENT == "production":
            if not self.FIREBASE_PROJECT_ID:
                raise ValueError("FIREBASE_PROJECT_ID must be provided in production")
            if any(origin.strip() == "*" for origin in self.CORS_ORIGINS):
                raise ValueError("Wildcard CORS origin '*' is forbidden in production")
            if "postgres:postgres@localhost" in self.DATABASE_URL:
                raise ValueError("Default development database credentials forbidden in production")
        return self


@lru_cache
def get_settings() -> Settings:
    return Settings()
