from httpx import AsyncClient

from tests.conftest import auth_headers, create_premises


async def test_invite_then_login_by_other_phone_format(client: AsyncClient) -> None:
    owner_headers = await auth_headers(client, "+919876500001")
    premises = await create_premises(client, owner_headers)
    pid = premises["id"]

    inv = await client.post(
        f"/api/premises/{pid}/members",
        headers=owner_headers,
        json={"phone": "98765 43210", "role": "staff"},
    )
    assert inv.status_code == 201

    staff_headers = {"Authorization": "Bearer fake-token:staff-1:+919876543210"}
    sess = await client.post("/api/auth/session", headers=staff_headers)
    assert sess.status_code == 200
    listed = sess.json()["premises"]
    assert len(listed) == 1
    assert listed[0]["id"] == pid
    assert listed[0]["role"] == "staff"


async def test_revoked_staff_gets_404_next_request(client: AsyncClient) -> None:
    owner_headers = await auth_headers(client, "+919876500002")
    premises = await create_premises(client, owner_headers)
    pid = premises["id"]

    inv = await client.post(
        f"/api/premises/{pid}/members",
        headers=owner_headers,
        json={"phone": "+919876500003", "role": "staff"},
    )
    assert inv.status_code == 201
    membership_id = inv.json()["id"]

    staff_headers = await auth_headers(client, "+919876500003")
    ok = await client.get(f"/api/premises/{pid}", headers=staff_headers)
    assert ok.status_code == 200

    rev = await client.delete(
        f"/api/premises/{pid}/members/{membership_id}",
        headers=owner_headers,
    )
    assert rev.status_code == 204

    denied = await client.get(f"/api/premises/{pid}", headers=staff_headers)
    assert denied.status_code == 404
    assert denied.json()["error"]["code"] == "premises_not_found"


async def test_staff_cannot_invite(client: AsyncClient) -> None:
    owner_headers = await auth_headers(client, "+919876500004")
    premises = await create_premises(client, owner_headers)
    pid = premises["id"]

    await client.post(
        f"/api/premises/{pid}/members",
        headers=owner_headers,
        json={"phone": "+919876500005", "role": "staff"},
    )
    staff_headers = await auth_headers(client, "+919876500005")

    r = await client.post(
        f"/api/premises/{pid}/members",
        headers=staff_headers,
        json={"phone": "+919876500006", "role": "staff"},
    )
    assert r.status_code == 403
    assert r.json()["error"]["code"] == "owner_only"


async def test_owner_cannot_remove_self(client: AsyncClient) -> None:
    owner_headers = await auth_headers(client, "+919876500007")
    premises = await create_premises(client, owner_headers)
    pid = premises["id"]

    members = (await client.get(f"/api/premises/{pid}/members", headers=owner_headers)).json()
    owner_membership_id = members["items"][0]["id"]

    r = await client.delete(
        f"/api/premises/{pid}/members/{owner_membership_id}",
        headers=owner_headers,
    )
    assert r.status_code == 409
    assert r.json()["error"]["code"] == "cannot_remove_owner"
