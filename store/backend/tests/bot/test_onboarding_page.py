from httpx import AsyncClient

from tests.bot.test_signup_sessions import PAGE
from tests.bot.test_signup_sessions import browser as browser


async def test_signup_assets_are_private(browser: AsyncClient) -> None:
    for suffix, kind in [
        ("", "text/html"),
        ("/page.mjs", "javascript"),
    ]:
        response = await browser.get(PAGE + suffix)
        assert response.status_code == 200
        assert kind in response.headers["content-type"]
        assert response.headers["cache-control"] == "no-store"
        assert "test-only" not in response.text
    assert (await browser.get(PAGE + "/events.mjs")).status_code == 404
