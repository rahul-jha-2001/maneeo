"""Send bot replies with Meta's WhatsApp Cloud API."""

import re
from typing import Any

import httpx

from maneeo_bot.agent.messages import Buttons, ListMessage, Outgoing, Text


def _cut(value: str, limit: int) -> str:
    return value if len(value) <= limit else value[: limit - 1] + "…"


def to_cloud_payload(phone: str, message: Outgoing) -> dict[str, Any]:
    base: dict[str, Any] = {"messaging_product": "whatsapp", "to": phone.lstrip("+")}
    if isinstance(message, Text):
        return {**base, "type": "text", "text": {"body": _cut(message.body, 1024)}}
    if isinstance(message, Buttons):
        return {
            **base,
            "type": "interactive",
            "interactive": {
                "type": "button",
                "body": {"text": _cut(message.body, 1024)},
                "action": {
                    "buttons": [
                        {"type": "reply", "reply": {"id": b.id, "title": _cut(b.title, 20)}}
                        for b in message.buttons[:3]
                    ]
                },
            },
        }
    assert isinstance(message, ListMessage)
    label = _cut(message.button_label, 20)
    return {
        **base,
        "type": "interactive",
        "interactive": {
            "type": "list",
            "body": {"text": _cut(message.body, 1024)},
            "action": {
                "button": label,
                "sections": [
                    {
                        "title": label,
                        "rows": [
                            {
                                "id": row.id,
                                "title": _cut(row.title, 24),
                                **(
                                    {"description": _cut(row.description, 72)}
                                    if row.description
                                    else {}
                                ),
                            }
                            for row in message.rows[:10]
                        ],
                    }
                ],
            },
        },
    }


class CloudApiError(Exception):
    def __init__(
        self,
        status: int,
        retryable: bool,
        *,
        code: int | None = None,
        subcode: int | None = None,
        kind: str = "",
        message: str = "",
        details: str = "",
    ) -> None:
        self.status = status
        self.retryable = retryable
        self.code = code
        self.subcode = subcode
        self.kind = kind
        self.message = message
        self.details = details
        super().__init__(
            f"WhatsApp Cloud API failed (HTTP {status}, code={code}, subcode={subcode}, "
            f"type={kind}, message={message}, details={details})"
        )


def _safe_error_text(value: Any, token: str, recipient: str) -> str:
    if not isinstance(value, str):
        return ""
    text = value.replace(token, "[access token]") if token else value
    digits = recipient.lstrip("+")
    if digits:
        text = text.replace(digits, "[recipient]")
    text = re.sub(r"\+?\d{8,}", "[number]", text)
    return " ".join(text.split())[:300]


class CloudApiClient:
    def __init__(
        self, token: str, version: str, *, transport: httpx.AsyncBaseTransport | None = None
    ) -> None:
        self._token = token
        self._version = version
        self._http = httpx.AsyncClient(
            base_url="https://graph.facebook.com", transport=transport, timeout=10.0
        )

    async def send(self, phone_number_id: str, payload: dict[str, Any]) -> str:
        try:
            response = await self._http.post(
                f"/{self._version}/{phone_number_id}/messages",
                headers={"Authorization": f"Bearer {self._token}"},
                json=payload,
            )
        except httpx.RequestError:
            raise CloudApiError(0, True) from None
        if not response.is_success:
            try:
                data = response.json()
                meta = data.get("error", {}) if isinstance(data, dict) else {}
                if not isinstance(meta, dict):
                    meta = {}
            except ValueError:
                meta = {}
            error_data = meta.get("error_data")
            details = error_data.get("details") if isinstance(error_data, dict) else None
            recipient = payload.get("to", "")
            recipient = recipient if isinstance(recipient, str) else ""
            code = meta.get("code")
            subcode = meta.get("error_subcode")
            raise CloudApiError(
                response.status_code,
                response.status_code == 429 or response.status_code >= 500,
                code=code if type(code) is int else None,
                subcode=subcode if type(subcode) is int else None,
                kind=_safe_error_text(meta.get("type"), self._token, recipient),
                message=_safe_error_text(meta.get("message"), self._token, recipient),
                details=_safe_error_text(details, self._token, recipient),
            )
        try:
            wamid = response.json()["messages"][0]["id"]
        except (ValueError, KeyError, IndexError, TypeError):
            raise CloudApiError(response.status_code, True) from None
        if not isinstance(wamid, str):
            raise CloudApiError(response.status_code, True)
        return wamid

    async def aclose(self) -> None:
        await self._http.aclose()
