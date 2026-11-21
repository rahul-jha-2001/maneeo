from dataclasses import dataclass
from typing import Literal


@dataclass(frozen=True)
class Incoming:
    """A customer message, already decoded from the WhatsApp webhook."""

    kind: Literal["text", "reply"]
    text: str = ""
    id: str = ""  # the tapped button's id (reply messages only)
    # The WhatsApp message id (wamid), used to drop redeliveries. Not the button id.
    message_id: str | None = None
