import uuid

from pydantic import BaseModel, ConfigDict, Field, SecretStr


class Empty(BaseModel):
    model_config = ConfigDict(extra="forbid")


class Handoff(Empty):
    session_id: uuid.UUID
    handoff_secret: SecretStr


class Code(Empty):
    code: SecretStr = Field(min_length=1)


class Return(Code):
    state: SecretStr = Field(min_length=1)


class Complete(Empty):
    waba_id: str = Field(pattern=r"^[a-zA-Z0-9_-]{1,128}$")


class Selection(Empty):
    phone_number_id: str = Field(pattern=r"^[a-zA-Z0-9_-]{1,128}$")


class SignupError(Empty):
    error_code: int
    error_message: SecretStr | None = None
