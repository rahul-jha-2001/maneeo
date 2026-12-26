from dataclasses import asdict, dataclass


@dataclass(frozen=True)
class Text:
    body: str


@dataclass(frozen=True)
class Button:
    id: str
    title: str  # WhatsApp limit: 20 characters


@dataclass(frozen=True)
class Buttons:
    body: str
    buttons: tuple[Button, ...]  # WhatsApp limit: 3


@dataclass(frozen=True)
class Row:
    id: str
    title: str  # WhatsApp limit: 24 characters
    description: str | None = None  # WhatsApp limit: 72 characters


@dataclass(frozen=True)
class ListMessage:
    body: str
    button_label: str
    rows: tuple[Row, ...]  # WhatsApp limit: 10


Outgoing = Text | Buttons | ListMessage


def encode(msg: Outgoing) -> dict[str, object]:
    """JSON form of a reply; interrupt payloads must be serialisable."""
    return {"type": type(msg).__name__, **asdict(msg)}


def decode(raw: dict[str, object]) -> Outgoing:
    data = dict(raw)
    kind = data.pop("type")
    if kind == "Text":
        return Text(**data)  # type: ignore[arg-type]
    if kind == "Buttons":
        return Buttons(data["body"], tuple(Button(**b) for b in data["buttons"]))  # type: ignore[arg-type,attr-defined]
    if kind == "ListMessage":
        return ListMessage(
            data["body"],  # type: ignore[arg-type]
            data["button_label"],  # type: ignore[arg-type]
            tuple(Row(**r) for r in data["rows"]),  # type: ignore[attr-defined]
        )
    raise ValueError(f"unknown message type {kind!r}")
