import uuid

from pydantic import BaseModel, Field


class PushTokenRequest(BaseModel):
    device_id: uuid.UUID
    fcm_token: str = Field(min_length=1, max_length=4096)
