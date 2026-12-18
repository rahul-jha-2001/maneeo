from pathlib import Path

from httpx import AsyncClient

from tests.conftest import auth_headers, create_premises

FIXTURES = Path(__file__).parent / "fixtures"


async def _upload(
    client: AsyncClient,
    headers: dict[str, str],
    pid: str,
    purpose: str,
) -> str:
    pdf_bytes = (FIXTURES / "sample.pdf").read_bytes()
    r = await client.post(
        f"/api/premises/{pid}/files",
        headers=headers,
        data={"purpose": purpose},
        files={"file": ("list.pdf", pdf_bytes, "application/pdf")},
    )
    assert r.status_code == 201, r.text
    file_id: str = r.json()["id"]
    return file_id


async def test_create_requires_price_list_file(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876570001")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    wrong_file = await _upload(client, headers, pid, "licence_document")
    r_bad = await client.post(
        f"/api/premises/{pid}/price-lists",
        headers=headers,
        json={
            "manufacturer": "Cipla",
            "title": "Cipla 2026 Price List",
            "version_label": "v1",
            "effective_from": "2026-10-01",
            "file_id": wrong_file,
        },
    )
    assert r_bad.status_code == 422
    assert r_bad.json()["error"]["code"] == "wrong_file_purpose"

    good_file = await _upload(client, headers, pid, "price_list")
    r_ok = await client.post(
        f"/api/premises/{pid}/price-lists",
        headers=headers,
        json={
            "manufacturer": "Cipla",
            "title": "Cipla 2026 Price List",
            "version_label": "v1",
            "effective_from": "2026-10-01",
            "file_id": good_file,
        },
    )
    assert r_ok.status_code == 201
    pl_id = r_ok.json()["id"]
    assert r_ok.json()["is_public"] is True

    # Deleting price list keeps the underlying file intact
    del_r = await client.delete(f"/api/premises/{pid}/price-lists/{pl_id}", headers=headers)
    assert del_r.status_code == 204
    file_still = await client.get(f"/api/premises/{pid}/files/{good_file}", headers=headers)
    assert file_still.status_code == 200


async def test_list_sorted_by_effective_from_desc(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876570002")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    file_id = await _upload(client, headers, pid, "price_list")
    for title, eff in [
        ("Old", "2025-01-01"),
        ("Newest", "2026-11-01"),
        ("Middle", "2026-05-15"),
    ]:
        r = await client.post(
            f"/api/premises/{pid}/price-lists",
            headers=headers,
            json={
                "manufacturer": "Sun Pharma",
                "title": title,
                "effective_from": eff,
                "file_id": file_id,
            },
        )
        assert r.status_code == 201

    lst = await client.get(f"/api/premises/{pid}/price-lists", headers=headers)
    assert lst.status_code == 200
    titles = [item["title"] for item in lst.json()["items"]]
    assert titles == ["Newest", "Middle", "Old"]


async def test_price_list_isolation_other_premises_404(client: AsyncClient) -> None:
    owner_a = await auth_headers(client, "+919876570003")
    await create_premises(client, owner_a, name="PL A")

    owner_b = await auth_headers(client, "+919876570004")
    premises_b = await create_premises(client, owner_b, name="PL B")
    pb = premises_b["id"]

    file_b = await _upload(client, owner_b, pb, "price_list")
    created = await client.post(
        f"/api/premises/{pb}/price-lists",
        headers=owner_b,
        json={
            "manufacturer": "Dr Reddy",
            "title": "DRL List",
            "effective_from": "2026-10-01",
            "file_id": file_b,
        },
    )
    assert created.status_code == 201
    pl_id = created.json()["id"]

    assert (await client.get(f"/api/premises/{pb}/price-lists", headers=owner_a)).status_code == 404
    assert (
        await client.get(f"/api/premises/{pb}/price-lists/{pl_id}", headers=owner_a)
    ).status_code == 404
    assert (
        await client.delete(f"/api/premises/{pb}/price-lists/{pl_id}", headers=owner_a)
    ).status_code == 404
