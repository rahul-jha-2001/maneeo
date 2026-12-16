from dataclasses import dataclass
from typing import Literal


@dataclass(frozen=True)
class Incoming:
    """A customer message, already decoded from the WhatsApp webhook."""

    # "audio" (a voice note) and "unsupported" (photo, sticker, ...) never reach the
    # agent: the service transcribes audio into a voice-marked text message first.
    kind: Literal["text", "reply", "audio", "unsupported"]
    text: str = ""
    id: str = ""  # the tapped button's id (reply messages only)
    # The WhatsApp message id (wamid), used to drop redeliveries. Not the button id.
    message_id: str | None = None
    media_id: str = ""  # audio: Meta's media id, to download the note
    media_type: str = ""  # unsupported: WhatsApp's type, e.g. "image"
    voice: bool = False  # text transcribed from a voice note
