from functools import lru_cache

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    DATABASE_URL: str = Field(
        default="postgresql+psycopg://postgres:postgres@localhost:5434/retail_db"
    )
    JWT_SECRET_KEY: str = Field(
        default="dev_secret_key_change_in_production_super_secure_key_1234567890"
    )
    JWT_ALGORITHM: str = Field(default="HS256")
    ACCESS_TOKEN_EXPIRE_MINUTES: int = Field(default=15)
    REFRESH_TOKEN_EXPIRE_DAYS: int = Field(default=30)
    ENVIRONMENT: str = Field(default="development")
    CORS_ORIGINS: list[str] = Field(default=["*"])


@lru_cache
def get_settings() -> Settings:
    return Settings()
