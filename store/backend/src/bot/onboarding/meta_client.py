"""Meta transport. Never propagate upstream text, URLs, headers or request exceptions."""

from typing import Any

import httpx

from src.shared.config import get_settings

ACTIONS = {
    190: "reauthorize",
    0: "reauthorize",
    131042: "add_payment_method",
    133010: "open_business_app",
    131047: "outside_24h_window",
    131060: "ignore",
    2593107: "already_requested",
    2593108: "sync_deadline_missed",
    3441072: "setup_incomplete",
    3441077: "ineligible",
    3441049: "linked",
    2655094: "linked",
    3441079: "linked",
    3441093: "disconnecting",
}


class MetaError(Exception):
    def __init__(self, code: int | None = None, status: int = 502) -> None:
        self.code = code
        self.status = status
        self.reason = str(code) if code in ACTIONS else "meta_error"
        super().__init__(self.reason)


def transport() -> httpx.AsyncBaseTransport:
    return httpx.AsyncHTTPTransport()


async def request(
    method: str,
    path: str,
    token: str | None = None,
    *,
    params: dict[str, str] | None = None,
    body: dict[str, Any] | None = None,
    client: httpx.AsyncBaseTransport | None = None,
    version: str | None = None,
) -> dict[str, Any]:
    # Bypass AsyncClient._send_single_request, which logs the complete URL at INFO.
    http = client or transport()
    result: Any = None
    status = 502
    try:
        version = version or get_settings().WHATSAPP_GRAPH_VERSION
        req = httpx.Request(
            method,
            f"https://graph.facebook.com/{version}/{path}",
            headers={"Authorization": "Bearer " + token} if token else {},
            params=params,
            json=body,
            extensions={"timeout": httpx.Timeout(10).as_dict()},
        )
        response = await http.handle_async_request(req)
        try:
            await response.aread()
            status = response.status_code
            result = response.json()
        finally:
            await response.aclose()
    except (httpx.HTTPError, ValueError, OSError):
        pass
    finally:
        if client is None:
            await http.aclose()
    if isinstance(result, dict):
        if 200 <= status < 300 and "error" not in result and result.get("success") is not False:
            return result
        error = result.get("error")
        if isinstance(error, dict) and type(error.get("code")) is int:
            raise MetaError(error["code"], status)
    raise MetaError(status=status)


async def exchange(code: str, redirect_uri: str | None = None) -> str:
    settings = get_settings()
    if not settings.META_APP_ID or not settings.WHATSAPP_APP_SECRET:
        raise MetaError()
    params = {
        "client_id": settings.META_APP_ID,
        "client_secret": settings.WHATSAPP_APP_SECRET.get_secret_value(),
        "code": code,
    }
    # A code from a redirect must be exchanged with the same redirect_uri.
    if redirect_uri:
        params["redirect_uri"] = redirect_uri
    data = await request("GET", "oauth/access_token", params=params)
    token = data.get("access_token")
    if not token or not isinstance(token, str):
        raise MetaError()
    return token


async def granted_waba(token: str) -> str:
    """The one WhatsApp Business account this signup's token was granted."""
    settings = get_settings()
    if not settings.META_APP_ID or not settings.WHATSAPP_APP_SECRET:
        raise MetaError()
    app_token = f"{settings.META_APP_ID}|{settings.WHATSAPP_APP_SECRET.get_secret_value()}"
    data = await request(
        "GET", "debug_token", params={"input_token": token, "access_token": app_token}
    )
    info = data.get("data")
    scopes = info.get("granular_scopes") if isinstance(info, dict) else None
    ids = {
        str(target)
        for scope in scopes or []
        if isinstance(scope, dict) and scope.get("scope") == "whatsapp_business_management"
        for target in scope.get("target_ids") or []
        if isinstance(target, str | int)
    }
    if len(ids) != 1:
        raise MetaError()
    return ids.pop()


async def listing(path: str, token: str, **params: str) -> list[dict[str, Any]]:
    rows = []
    seen = set()
    while True:
        data = await request("GET", path, token, params=params)
        if not isinstance(data.get("data"), list):
            raise MetaError()
        rows.extend(data["data"])
        paging = data.get("paging") or {}
        if not paging.get("next"):
            return rows
        # Only reuse the cursor, never a remote URL containing a token.
        cursor = paging.get("cursors", {}).get("after")
        if not cursor or cursor in seen:
            raise MetaError()
        seen.add(cursor)
        params["after"] = cursor


async def numbers(waba: str, token: str) -> list[dict[str, Any]]:
    return await listing(
        f"{waba}/phone_numbers",
        token,
        fields="id,display_phone_number,verified_name,is_on_biz_app,platform_type",
    )


async def subscribe(waba: str, token: str) -> None:
    path = f"{waba}/subscribed_apps"
    apps = await listing(path, token)
    if not any(
        a.get("whatsapp_business_api_data", a).get("id") == get_settings().META_APP_ID for a in apps
    ):
        await request("POST", path, token)


async def sync(phone: str, token: str) -> None:
    for kind in ("smb_app_state_sync", "history"):
        try:
            await request(
                "POST",
                f"{phone}/smb_app_data",
                token,
                body={"messaging_product": "whatsapp", "sync_type": kind},
            )
        except MetaError as exc:
            if exc.code != 2593107:
                raise


async def send_message(
    http: httpx.AsyncBaseTransport, version: str, number: str, token: str, payload: dict[str, Any]
) -> httpx.Response:
    req = httpx.Request(
        "POST",
        f"https://graph.facebook.com/{version}/{number}/messages",
        headers={"Authorization": "Bearer " + token},
        json=payload,
        extensions={"timeout": httpx.Timeout(10).as_dict()},
    )
    response = await http.handle_async_request(req)
    try:
        await response.aread()
        return response
    finally:
        await response.aclose()


class MediaTooLarge(Exception):
    """The media is bigger than the caller will accept."""


async def download_media(
    http: httpx.AsyncBaseTransport, version: str, media_id: str, token: str, max_bytes: int
) -> tuple[bytes, str]:
    """Fetch an inbound media file: look up its short-lived URL, then download it.

    Returns ``(bytes, mime_type)``. Raises ``MetaError`` when Meta refuses or the download
    fails, and ``MediaTooLarge`` past ``max_bytes``. The URL expires after 5 minutes, so it
    is used at once and never stored or logged.
    """
    info = await request("GET", media_id, token, client=http, version=version)
    url = info.get("url")
    if not isinstance(url, str) or not url.startswith("https://"):
        raise MetaError()
    size = info.get("file_size")
    if size is not None and str(size).isdigit() and int(size) > max_bytes:
        raise MediaTooLarge()
    mime = info.get("mime_type") if isinstance(info.get("mime_type"), str) else ""
    try:
        req = httpx.Request(
            "GET",
            url,
            headers={"Authorization": "Bearer " + token},
            extensions={"timeout": httpx.Timeout(15).as_dict()},
        )
        response = await http.handle_async_request(req)
        try:
            body = bytearray()
            async for chunk in response.stream:  # type: ignore[union-attr]
                body.extend(chunk)
                if len(body) > max_bytes:
                    raise MediaTooLarge()
            status = response.status_code
        finally:
            await response.aclose()
    except (httpx.HTTPError, OSError):
        raise MetaError() from None
    if not 200 <= status < 300 or not body:
        raise MetaError(status=status)
    return bytes(body), str(mime) or response.headers.get("content-type", "")
