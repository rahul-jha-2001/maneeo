from datetime import date, timedelta
from pathlib import Path

from httpx import AsyncClient

from src.credentials.models import Pharmacist, is_active_pharmacist
from tests.conftest import auth_headers, create_premises

FIXTURES = Path(__file__).parent / "fixtures"


async def _upload(
    client: AsyncClient,
    headers: dict[str, str],
    pid: str,
    purpose: str,
    fixture_name: str,
    content_type: str,
) -> str:
    data = (FIXTURES / fixture_name).read_bytes()
    r = await client.post(
        f"/api/premises/{pid}/files",
        headers=headers,
        data={"purpose": purpose},
        files={"file": (fixture_name, data, content_type)},
    )
    assert r.status_code == 201, r.text
    file_id: str = r.json()["id"]
    return file_id


async def test_create_and_list_licence(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876530001")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    doc_id = await _upload(
        client, headers, pid, "licence_document", "sample.pdf", "application/pdf"
    )

    c = await client.post(
        f"/api/premises/{pid}/licences",
        headers=headers,
        json={
            "licence_type": "form_20",
            "number": "RLF20UP20260001",
            "holder_name": "Ramesh Sharma",
            "issued_on": "2025-01-01",
            "valid_until": "2028-01-01",
            "document_file_id": doc_id,
        },
    )
    assert c.status_code == 201
    created = c.json()
    assert created["number"] == "RLF20UP20260001"
    assert created["status"] == "active"

    lst = await client.get(f"/api/premises/{pid}/licences", headers=headers)
    assert lst.status_code == 200
    assert lst.json()["total"] == 1
    assert lst.json()["items"][0]["id"] == created["id"]


async def test_photo_must_be_pharmacist_photo_purpose(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876530002")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    pdf_id = await _upload(
        client, headers, pid, "licence_document", "sample.pdf", "application/pdf"
    )

    r = await client.post(
        f"/api/premises/{pid}/pharmacists",
        headers=headers,
        json={
            "name": "Asha Verma",
            "registration_number": "UPPC-12345",
            "photo_file_id": pdf_id,
            "publish_consent": True,
        },
    )
    assert r.status_code == 422
    assert r.json()["error"]["code"] == "wrong_file_purpose"


async def test_photo_from_other_premises_404(client: AsyncClient) -> None:
    owner_a = await auth_headers(client, "+919876530003")
    premises_a = await create_premises(client, owner_a, name="Premises A")
    owner_b = await auth_headers(client, "+919876530004")
    premises_b = await create_premises(client, owner_b, name="Premises B")

    photo_a = await _upload(
        client, owner_a, premises_a["id"], "pharmacist_photo", "sample.png", "image/png"
    )

    r = await client.post(
        f"/api/premises/{premises_b['id']}/pharmacists",
        headers=owner_b,
        json={
            "name": "Sunil Kumar",
            "registration_number": "UPPC-99999",
            "photo_file_id": photo_a,
            "publish_consent": True,
        },
    )
    assert r.status_code == 404


async def test_consent_sets_timestamp_and_clears(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876530005")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    photo_id = await _upload(client, headers, pid, "pharmacist_photo", "sample.png", "image/png")

    c = await client.post(
        f"/api/premises/{pid}/pharmacists",
        headers=headers,
        json={
            "name": "Meera Tiwari",
            "registration_number": "UPPC-54321",
            "photo_file_id": photo_id,
            "publish_consent": True,
        },
    )
    assert c.status_code == 201
    created = c.json()
    assert created["publish_consent_at"] is not None
    assert created["council"] == "UP Pharmacy Council"

    upd = await client.patch(
        f"/api/premises/{pid}/pharmacists/{created['id']}",
        headers=headers,
        json={"publish_consent": False},
    )
    assert upd.status_code == 200
    assert upd.json()["publish_consent_at"] is None


def test_is_active_pharmacist_past_assignment_false() -> None:
    today = date(2026, 12, 18)
    past = Pharmacist(
        name="Old",
        registration_number="UPPC-1",
        status="active",
        assigned_until=today - timedelta(days=1),
    )
    current = Pharmacist(
        name="Current",
        registration_number="UPPC-2",
        status="active",
        assigned_until=today,
    )
    indefinite = Pharmacist(
        name="Indef",
        registration_number="UPPC-3",
        status="active",
        assigned_until=None,
    )
    inactive = Pharmacist(
        name="Inactive",
        registration_number="UPPC-4",
        status="inactive",
        assigned_until=None,
    )
    assert is_active_pharmacist(past, today) is False
    assert is_active_pharmacist(current, today) is True
    assert is_active_pharmacist(indefinite, today) is True
    assert is_active_pharmacist(inactive, today) is False
