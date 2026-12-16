"""Voice notes: fetch the audio from Meta and turn it into text with Sarvam."""

from collections.abc import Awaitable, Callable

import httpx

from src.bot.onboarding import meta_client

# A WhatsApp voice note is Opus at roughly 16 kbit/s, about 2 KB a second, so this is
# minutes of audio. Sarvam's REST endpoint stops at 30 s anyway; the cap only keeps a
# large forwarded file out of memory.
MAX_AUDIO_BYTES = 1_000_000

# Sarvam's model and output style, checked against a spoken Hindi order on 2026-12-16:
# codemix kept digits ("2 Parle G 1 kg") and brand names in Latin script, closest to
# the catalogue; translit spelled numbers out and transcribe wrote brands in Devanagari.
SARVAM_MODEL = "saaras:v3"
SARVAM_MODE = "codemix"

Transcribe = Callable[[bytes, str], Awaitable[str]]


class VoiceNoteFailed(Exception):
    """The note could not be turned into text. ``reason`` is safe to log."""

    def __init__(self, reason: str) -> None:
        self.reason = reason
        super().__init__(reason)


class VoiceNotes:
    """Downloads a voice note with the store's token and transcribes it."""

    def __init__(
        self,
        transcribe: Transcribe,
        version: str,
        *,
        transport: httpx.AsyncBaseTransport | None = None,
    ) -> None:
        self._transcribe = transcribe
        self._version = version
        self._http = transport or meta_client.transport()

    async def text(self, media_id: str, token: str) -> str:
        try:
            audio, mime = await meta_client.download_media(
                self._http, self._version, media_id, token, MAX_AUDIO_BYTES
            )
        except meta_client.MediaTooLarge:
            raise VoiceNoteFailed("too_large") from None
        except meta_client.MetaError as exc:
            raise VoiceNoteFailed(f"download_{exc.reason}") from None
        text = " ".join((await self._transcribe(audio, mime)).split())
        if not text:
            raise VoiceNoteFailed("empty_transcript")
        return text

    async def aclose(self) -> None:
        await self._http.aclose()


def sarvam_transcriber(api_key: str) -> Transcribe:
    """Sarvam speech-to-text over its REST API (notes up to 30 s)."""
    from sarvamai import AsyncSarvamAI

    client = AsyncSarvamAI(api_subscription_key=api_key, timeout=30)

    async def transcribe(audio: bytes, mime: str) -> str:
        content_type = mime.split(";")[0].strip() or "audio/ogg"
        try:
            result = await client.speech_to_text.transcribe(
                file=("voice-note.ogg", audio, content_type),
                model=SARVAM_MODEL,
                mode=SARVAM_MODE,
                language_code="unknown",
            )
        except Exception as exc:
            # Sarvam's error text can echo request details; keep only the type.
            raise VoiceNoteFailed(f"transcribe_{type(exc).__name__}") from None
        return result.transcript or ""

    return transcribe
