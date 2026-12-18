import csv
import io
import uuid

from httpx import AsyncClient

from tests.conftest import auth_headers, create_premises
from tests.test_publish import _setup_publishable_premises


async def test_export_excludes_other_premises(client: AsyncClient) -> None:
    owner_a, prem_a, _ = await _setup_publishable_premises(
        client, "+919876600001", slug="exp-shop-a"
    )
    pa = prem_a["id"]
    await client.post(
        f"/api/premises/{pa}/publication",
        headers={**owner_a, "Idempotency-Key": str(uuid.uuid4())},
    )

    owner_b = await auth_headers(client, "+919876600002")
    prem_b = await create_premises(client, owner_b, name="Shop B", slug="exp-shop-b")
    pb = prem_b["id"]
    await client.post(
        f"/api/premises/{pb}/medicines",
        headers=owner_b,
        json={"brand_name": "Secret B Medicine", "purchase_cost_paise": 9999},
    )

    meds_csv = await client.get(f"/api/premises/{pa}/export/medicines.csv", headers=owner_a)
    assert meds_csv.status_code == 200
    assert "Dolo 650" in meds_csv.text
    assert "purchase_cost_paise" in meds_csv.text
    assert "1800" in meds_csv.text
    assert "Secret B Medicine" not in meds_csv.text

    pubs_json = await client.get(f"/api/premises/{pa}/export/publications.json", headers=owner_a)
    assert pubs_json.status_code == 200
    assert len(pubs_json.json()) == 1
    assert "snapshot" in pubs_json.json()[0]

    audit_json = await client.get(f"/api/premises/{pa}/export/audit.json", headers=owner_a)
    assert audit_json.status_code == 200
    assert all(ev["premises_id"] == pa for ev in audit_json.json())

    # Cross-tenant gets 404
    assert (
        await client.get(f"/api/premises/{pb}/export/medicines.csv", headers=owner_a)
    ).status_code == 404


async def test_staff_cannot_export_403(client: AsyncClient) -> None:
    owner = await auth_headers(client, "+919876600003")
    premises = await create_premises(client, owner)
    pid = premises["id"]

    await client.post(
        f"/api/premises/{pid}/members",
        headers=owner,
        json={"phone": "+919876600004", "role": "staff"},
    )
    staff = await auth_headers(client, "+919876600004")

    for path in ("medicines.csv", "movements.csv", "publications.json", "audit.json"):
        r = await client.get(f"/api/premises/{pid}/export/{path}", headers=staff)
        assert r.status_code == 403
        assert r.json()["error"]["code"] == "owner_only"


async def test_movements_csv_has_header_and_rows(client: AsyncClient) -> None:
    owner = await auth_headers(client, "+919876600005")
    premises = await create_premises(client, owner)
    pid = premises["id"]

    med = (
        await client.post(
            f"/api/premises/{pid}/medicines",
            headers=owner,
            json={"brand_name": "Calpol 500"},
        )
    ).json()
    await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=owner,
        json={"medicine_id": med["id"], "kind": "opening", "quantity": 30},
    )
    await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=owner,
        json={"medicine_id": med["id"], "kind": "issue", "quantity": 5},
    )

    r = await client.get(f"/api/premises/{pid}/export/movements.csv", headers=owner)
    assert r.status_code == 200
    rows = list(csv.reader(io.StringIO(r.text)))
    assert rows[0][:5] == ["id", "medicine_id", "kind", "delta", "resulting_on_hand"]
    assert len(rows) == 3
    assert rows[1][2] == "opening"
    assert rows[2][2] == "issue"
    assert rows[2][3] == "-5"
