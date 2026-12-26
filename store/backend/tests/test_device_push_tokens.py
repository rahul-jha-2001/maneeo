"""Device push tokens: a phone registers its FCM token for the store it is working in."""

import uuid

import pytest
from sqlalchemy import select

from src.devices.models import DevicePushToken
from src.shared.database import async_session_factory
from tests.conftest import bootstrap_test_store
from tests.orders_flow import api, store
from tests.orders_helpers import register_member

pytestmark = pytest.mark.asyncio

URL = "/api/v1/devices/push-token"


async def _rows() -> list[DevicePushToken]:

    async with async_session_factory() as s:
        return list((await s.execute(select(DevicePushToken))).scalars())


def _body(device_id: uuid.UUID, token: str = "tok-1") -> dict[str, str]:
    return {"device_id": str(device_id), "fcm_token": token}


async def test_member_registers_a_token() -> None:
    async with api() as c:
        sid, owner = await store(c)
        d = uuid.uuid4()
        res = await c.put(URL, headers=owner, json=_body(d))
        assert res.status_code == 204, res.text
        rows = await _rows()
        assert len(rows) == 1
        assert rows[0].fcm_token == "tok-1"
        assert str(rows[0].store_id) == sid
        assert rows[0].device_id == d


async def test_registering_again_replaces_the_token() -> None:
    async with api() as c:
        _, owner = await store(c)
        d = uuid.uuid4()
        await c.put(URL, headers=owner, json=_body(d, "tok-1"))
        res = await c.put(URL, headers=owner, json=_body(d, "tok-2"))
        assert res.status_code == 204, res.text
        rows = await _rows()
        assert len(rows) == 1
        assert rows[0].fcm_token == "tok-2"


async def test_registering_again_moves_the_device_to_the_new_store() -> None:
    async with api() as c:
        token, store_a, owner_a = await bootstrap_test_store(c)
        res = await c.post(
            "/api/v1/stores",
            headers={"Authorization": f"Bearer {token}", "Idempotency-Key": str(uuid.uuid4())},
            json={"name": "Second", "store_type": "general_retail"},
        )
        assert res.status_code in (200, 201), res.text
        store_b = str(res.json()["id"])
        owner_b = {**owner_a, "X-Store-ID": store_b}
        d = uuid.uuid4()
        assert (await c.put(URL, headers=owner_a, json=_body(d))).status_code == 204
        assert (await c.put(URL, headers=owner_b, json=_body(d))).status_code == 204
        rows = await _rows()
        assert len(rows) == 1
        assert str(rows[0].store_id) == store_b


async def test_two_devices_are_two_rows() -> None:
    async with api() as c:
        _, owner = await store(c)
        await c.put(URL, headers=owner, json=_body(uuid.uuid4(), "a"))
        await c.put(URL, headers=owner, json=_body(uuid.uuid4(), "b"))
        assert len(await _rows()) == 2


async def test_delete_removes_only_the_callers_device() -> None:
    async with api() as c:
        _, owner = await store(c)
        cashier = await register_member(
            c, owner_headers=owner, uid="cashier-1", phone="+919800000201", role="cashier"
        )
        d = uuid.uuid4()
        await c.put(URL, headers=owner, json=_body(d, "owner-tok"))
        await c.put(URL, headers=cashier, json=_body(d, "cashier-tok"))
        assert len(await _rows()) == 2
        res = await c.delete(f"{URL}/{d}", headers={"Authorization": owner["Authorization"]})
        assert res.status_code == 204, res.text
        rows = await _rows()
        assert [r.fcm_token for r in rows] == ["cashier-tok"]


async def test_delete_of_an_unknown_device_is_204() -> None:
    async with api() as c:
        _, owner = await store(c)
        res = await c.delete(f"{URL}/{uuid.uuid4()}", headers=owner)
        assert res.status_code == 204, res.text


async def test_token_length_is_checked() -> None:
    async with api() as c:
        _, owner = await store(c)
        for bad in ("", "x" * 4097):
            res = await c.put(URL, headers=owner, json=_body(uuid.uuid4(), bad))
            assert res.status_code == 422, res.text
        ok = await c.put(URL, headers=owner, json=_body(uuid.uuid4(), "x" * 4096))
        assert ok.status_code == 204, ok.text


async def test_missing_auth_is_401() -> None:
    async with api() as c:
        d = uuid.uuid4()
        assert (await c.put(URL, json=_body(d))).status_code == 401
        assert (await c.delete(f"{URL}/{d}")).status_code == 401


async def test_a_token_registered_by_a_second_user_moves_to_them() -> None:
    async with api() as c:
        _, owner = await store(c)
        cashier = await register_member(
            c, owner_headers=owner, uid="cashier-1", phone="+919800000011", role="cashier"
        )
        assert (
            await c.put(URL, headers=owner, json=_body(uuid.uuid4(), "tok-shared"))
        ).status_code == 204
        d2 = uuid.uuid4()
        res = await c.put(URL, headers=cashier, json=_body(d2, "tok-shared"))
        assert res.status_code == 204, res.text
        rows = [r for r in await _rows() if r.fcm_token == "tok-shared"]
        assert len(rows) == 1
        assert rows[0].device_id == d2


async def test_language_defaults_to_english_and_is_updated() -> None:
    async with api() as c:
        _, owner = await store(c)
        d = uuid.uuid4()
        assert (await c.put(URL, headers=owner, json=_body(d))).status_code == 204
        assert (await _rows())[0].language == "en"
        res = await c.put(URL, headers=owner, json={**_body(d), "language": "hi"})
        assert res.status_code == 204, res.text
        assert (await _rows())[0].language == "hi"


async def test_unknown_language_is_422() -> None:
    async with api() as c:
        _, owner = await store(c)
        res = await c.put(URL, headers=owner, json={**_body(uuid.uuid4()), "language": "xx"})
        assert res.status_code == 422, res.text
