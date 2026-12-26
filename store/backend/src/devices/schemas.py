import uuid
from typing import Literal

from pydantic import BaseModel, Field

# Languages the app ships. Push text exists for each; Odia uses English until translated.
PushLanguage = Literal["en", "hi", "or"]


class PushTokenRequest(BaseModel):
    device_id: uuid.UUID
    fcm_token: str = Field(min_length=1, max_length=4096)
    # Optional so older app builds keep working; they get English.
    language: PushLanguage = "en"
