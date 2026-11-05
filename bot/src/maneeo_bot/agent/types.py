from dataclasses import dataclass
from typing import Literal


@dataclass(frozen=True)
class Incoming:
    """A customer message, already decoded from the WhatsApp webhook."""

    kind: Literal["text", "reply"]
    text: str = ""
    id: str = ""
