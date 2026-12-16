"""Voice notes and other media from WhatsApp customers."""

import hashlib
import hmac
import json
import uuid
from collections.abc import AsyncIterator
from datetime import timedelta

import httpx
import pytest
from langgraph.checkpoint.memory import InMemorySaver
from pydantic import SecretStr
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.bot.agent.messages import Button, Buttons, Text
from src.bot.agent.types import Incoming
from src.bot.models import BotChatMessage, BotConversation
from src.bot.onboarding import meta_client
from src.bot.service import MAX_BODY, UNSUPPORTED, VOICE_FAILED, with_heard
from src.bot.whatsapp.gateway import parse_webhook
from src.bot.whatsapp.voice import VoiceNoteFailed, VoiceNotes
from src.shared.config import Settings
from src.shared.models import utc_now
from tests.bot.app_helpers import create_bot_test_app
from tests.bot.conftest import connect
from tests.bot.fake_retail import FakeRetail

pytestmark = pytest.mark.usefixtures("wrapping_key", "signup_config")
PHONE_ID = "123456789"
APP_SECRET = "test-app-secret"
TOKEN = "test-access-token"
CUSTOMER = "919800000001"
MEDIA_ID = "1908647269898587"
AUDIO = b"OggS-fake-opus"


class FakeMeta:
    """Meta's media lookup and download, recording what was asked."""

    def __init__(
        self, *, size: int | None = None, lookup_status: int = 200, typing_status: int = 200
    ) -> None:
        self.size = size if size is not None else len(AUDIO)
        self.lookup_status = lookup_status
        self.typing_status = typing_status
        self.requests: list[httpx.Request] = []
        self.typing: list[dict[str, object]] = []

    def __call__(self, request: httpx.Request) -> httpx.Response:
        if request.method == "POST" and request.url.path.endswith(f"/{PHONE_ID}/messages"):
            self.typing.append(json.loads(request.content))
            return httpx.Response(self.typing_status, json={"success": True})
        self.requests.append(request)
        if request.url.host == "graph.facebook.com":
            if self.lookup_status != 200:
                return httpx.Response(
                    self.lookup_status, json={"error": {"code": 100, "message": "bad id"}}
                )
            return httpx.Response(
                200,
                json={
                    "messaging_product": "whatsapp",
                    "url": "https://lookaside.fbsbx.com/whatsapp_business/attachments/?mid=1",
                    "mime_type": "audio/ogg; codecs=opus",
                    "file_size": str(self.size),
                    "id": MEDIA_ID,
                },
            )
        return httpx.Response(200, content=AUDIO, headers={"content-type": "audio/ogg"})


class FakeTranscriber:
    def __init__(self, text: str = "hi", error: str | None = None) -> None:
        self.text = text
        self.error = error
        self.calls: list[tuple[bytes, str]] = []

    async def __call__(self, audio: bytes, mime: str) -> str:
        self.calls.append((audio, mime))
        if self.error:
            raise VoiceNoteFailed(self.error)
        return self.text


async def start(
    store_id: uuid.UUID, db: AsyncSession, meta: FakeMeta, transcriber: FakeTranscriber | None
) -> AsyncIterator[httpx.AsyncClient]:
    settings = Settings(
        BOT_ENABLED=True,
        BOT_POLL_SECONDS=3600,
        WHATSAPP_APP_SECRET=SecretStr(APP_SECRET),
        WHATSAPP_VERIFY_TOKEN=SecretStr("verify"),
        WHATSAPP_SEND_SECONDS=3600,
        SARVAM_API_KEY=None,
    )
    voice = (
        VoiceNotes(transcriber, "v21.0", transport=httpx.MockTransport(meta))
        if transcriber is not None
        else None
    )
    app = create_bot_test_app(
        settings, FakeRetail(store_id), checkpointer=InMemorySaver(), voice=voice
    )
    async with app.router.lifespan_context(app):
        async with httpx.AsyncClient(
            transport=httpx.ASGITransport(app=app), base_url="http://bot"
        ) as http:
            await connect(db, store_id, PHONE_ID, token=TOKEN)
            yield http


def message(kind: str, wamid: str = "wamid.v1", **extra: object) -> dict[str, object]:
    return {"from": CUSTOMER, "id": wamid, "type": kind, **extra}


def voice_note(wamid: str = "wamid.v1") -> dict[str, object]:
    return message(
        "audio",
        wamid,
        audio={"id": MEDIA_ID, "mime_type": "audio/ogg; codecs=opus", "voice": True},
    )


async def post(http: httpx.AsyncClient, msg: dict[str, object]) -> None:
    body = {
        "object": "whatsapp_business_account",
        "entry": [
            {"changes": [{"value": {"metadata": {"phone_number_id": PHONE_ID}, "messages": [msg]}}]}
        ],
    }
    raw = json.dumps(body).encode()
    sig = hmac.new(APP_SECRET.encode(), raw, hashlib.sha256).hexdigest()
    response = await http.post(
        "/whatsapp/webhook", content=raw, headers={"X-Hub-Signature-256": f"sha256={sig}"}
    )
    assert response.status_code == 200


async def chat(db: AsyncSession) -> list[BotChatMessage]:
    db.expire_all()
    return list(
        (
            await db.scalars(
                select(BotChatMessage).order_by(BotChatMessage.created_at, BotChatMessage.id)
            )
        ).all()
    )


def test_gateway_reads_voice_notes_and_flags_other_media() -> None:
    def parsed(msg: dict[str, object]) -> list[Incoming]:
        value = {"metadata": {"phone_number_id": PHONE_ID}, "messages": [msg]}
        body = {"object": "whatsapp_business_account", "entry": [{"changes": [{"value": value}]}]}
        return [m.incoming for m in parse_webhook(body)]

    [audio] = parsed(voice_note())
    assert (audio.kind, audio.media_id, audio.message_id) == ("audio", MEDIA_ID, "wamid.v1")
    [image] = parsed(message("image", image={"id": "9"}))
    assert (image.kind, image.media_type) == ("unsupported", "image")
    assert parsed(message("reaction", reaction={"emoji": "👍"})) == []
    assert parsed(message("audio", audio={})) == []  # no media id: nothing to fetch


async def test_voice_note_is_transcribed_and_answered(
    store_id: uuid.UUID, db: AsyncSession
) -> None:
    meta, transcriber = FakeMeta(), FakeTranscriber("hi")
    async for http in start(store_id, db, meta, transcriber):
        await post(http, voice_note())
        await post(http, voice_note())  # Meta redelivers: transcribed (and paid for) once

    assert transcriber.calls == [(AUDIO, "audio/ogg; codecs=opus")]
    assert meta.typing == [  # "typing..." while it is transcribed; once, like the transcript
        {
            "messaging_product": "whatsapp",
            "status": "read",
            "message_id": "wamid.v1",
            "typing_indicator": {"type": "text"},
        }
    ]
    lookup, download = meta.requests
    assert lookup.url.path.endswith(f"/{MEDIA_ID}")
    assert download.url.host == "lookaside.fbsbx.com"
    assert {r.headers["Authorization"] for r in meta.requests} == {f"Bearer {TOKEN}"}

    rows = await chat(db)
    incoming = [r for r in rows if r.direction == "in"]
    assert [(r.kind, r.body) for r in incoming] == [("voice", "hi")]
    assert incoming[0].payload == {"kind": "voice", "media_id": MEDIA_ID}
    replies = [r for r in rows if r.direction == "out"]
    # What it heard heads the bot's own answer: one message, not two.
    assert replies[0].body.startswith('🎤 Aapne kaha: "hi"\n\n')
    assert len(replies[0].body) > len('🎤 Aapne kaha: "hi"\n\n')
    assert all(r.send_status == "pending" for r in replies)


@pytest.mark.parametrize(
    ("meta", "transcriber"),
    [
        (FakeMeta(), FakeTranscriber(error="transcribe_ApiError")),
        (FakeMeta(), FakeTranscriber(text="   ")),  # silence
        (FakeMeta(lookup_status=404), FakeTranscriber()),  # media id expired
        (FakeMeta(size=5_000_000), FakeTranscriber()),  # too big to fetch
        (FakeMeta(), None),  # no speech-to-text configured
    ],
    ids=["sarvam-error", "empty", "meta-404", "too-large", "voice-off"],
)
async def test_voice_note_that_cannot_be_understood_gets_a_reply(
    store_id: uuid.UUID, db: AsyncSession, meta: FakeMeta, transcriber: FakeTranscriber | None
) -> None:
    async for http in start(store_id, db, meta, transcriber):
        await post(http, voice_note())

    rows = await chat(db)
    assert [(r.direction, r.kind) for r in rows] == [("in", "audio"), ("out", "Text")]
    assert rows[1].body == VOICE_FAILED
    if meta.size > 1_000_000:
        assert transcriber is not None and transcriber.calls == []


async def test_photo_gets_a_reply_instead_of_silence(store_id: uuid.UUID, db: AsyncSession) -> None:
    async for http in start(store_id, db, FakeMeta(), FakeTranscriber()):
        await post(http, message("image", image={"id": "55"}))

    rows = await chat(db)
    assert [(r.direction, r.kind, r.body) for r in rows] == [
        ("in", "unsupported", ""),
        ("out", "Text", UNSUPPORTED),
    ]
    assert rows[0].payload == {"kind": "unsupported", "media_type": "image"}


async def test_paused_chat_is_not_transcribed(store_id: uuid.UUID, db: AsyncSession) -> None:
    meta, transcriber = FakeMeta(), FakeTranscriber("hi")
    async for http in start(store_id, db, meta, transcriber):
        await post(http, message("text", "wamid.t1", text={"body": "hi"}))
        conv = await db.scalar(select(BotConversation))
        assert conv is not None
        conv.bot_paused_until = utc_now() + timedelta(minutes=30)
        await db.commit()
        await post(http, voice_note("wamid.v2"))

    assert transcriber.calls == [] and meta.requests == [] and meta.typing == []


async def test_a_failed_typing_indicator_does_not_stop_the_reply(
    store_id: uuid.UUID, db: AsyncSession
) -> None:
    meta, transcriber = FakeMeta(typing_status=500), FakeTranscriber("hi")
    async for http in start(store_id, db, meta, transcriber):
        await post(http, voice_note())

    assert len(meta.typing) == 1
    replies = [r for r in await chat(db) if r.direction == "out"]
    assert replies[0].body.startswith('🎤 Aapne kaha: "hi"')


async def test_media_download_errors_never_carry_the_token() -> None:
    def refuse(request: httpx.Request) -> httpx.Response:
        return httpx.Response(401, json={"error": {"code": 190, "message": f"bad {TOKEN}"}})

    with pytest.raises(meta_client.MetaError) as caught:
        await meta_client.download_media(
            httpx.MockTransport(refuse), "v21.0", MEDIA_ID, TOKEN, 1000
        )
    assert TOKEN not in str(caught.value) and TOKEN not in repr(caught.value)


def test_what_was_heard_heads_the_first_reply() -> None:
    menu = Buttons("Kya chahiye?", (Button("a", "A"),))
    assert with_heard("2 Parle G", [menu, Text("next")]) == [
        Buttons('🎤 Aapne kaha: "2 Parle G"\n\nKya chahiye?', menu.buttons),
        Text("next"),
    ]
    assert with_heard("hi", []) == [Text('🎤 Aapne kaha: "hi"')]
    long = Text("x" * (MAX_BODY - 10))  # together they would be cut by WhatsApp
    assert with_heard("hi", [long]) == [Text('🎤 Aapne kaha: "hi"'), long]
