"""Shared steps for the bot API tests: create a bot key, build bot headers."""

from httpx import AsyncClient


async def create_bot_key(client: AsyncClient, headers: dict[str, str], label: str = "bot") -> str:
    """Create a bot key as the store owner and return the plaintext key."""
    res = await client.post("/api/v1/bot-keys", json={"label": label}, headers=headers)
    assert res.status_code == 201, res.text
    key: str = res.json()["key"]
    return key


def bot_headers(key: str) -> dict[str, str]:
    return {"X-Bot-Key": key}
