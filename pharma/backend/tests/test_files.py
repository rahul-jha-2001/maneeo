import hashlib
import io
from pathlib import Path

from httpx import AsyncClient
from PIL import Image

from tests.conftest import auth_headers, create_premises

FIXTURES = Path(__file__).parent / "fixtures"


async def test_photo_exif_stripped(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876520001")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    raw_bytes = (FIXTURES / "sample_exif.jpg").read_bytes()
    assert len(Image.open(io.BytesIO(raw_bytes)).getexif()) > 0

    up = await client.post(
        f"/api/premises/{pid}/files",
        headers=headers,
        data={"purpose": "pharmacist_photo"},
        files={"file": ("photo.jpg", raw_bytes, "image/jpeg")},
    )
    assert up.status_code == 201
    meta = up.json()
    assert meta["purpose"] == "pharmacist_photo"
    assert meta["content_type"] == "image/jpeg"

    dl = await client.get(f"/api/premises/{pid}/files/{meta['id']}", headers=headers)
    assert dl.status_code == 200
    assert dl.headers["content-type"] == "image/jpeg"
    stored_img = Image.open(io.BytesIO(dl.content))
    assert len(stored_img.getexif()) == 0


async def test_photo_resized_to_1600(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876520002")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    buf = io.BytesIO()
    Image.new("RGB", (2400, 1200), color=(50, 150, 50)).save(buf, format="PNG")

    up = await client.post(
        f"/api/premises/{pid}/files",
        headers=headers,
        data={"purpose": "pharmacist_photo"},
        files={"file": ("big.png", buf.getvalue(), "image/png")},
    )
    assert up.status_code == 201
    file_id = up.json()["id"]

    dl = await client.get(f"/api/premises/{pid}/files/{file_id}", headers=headers)
    assert dl.status_code == 200
    stored_img = Image.open(io.BytesIO(dl.content))
    assert max(stored_img.size) == 1600
    assert stored_img.size == (1600, 800)


async def test_pdf_kept_as_is(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876520003")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    pdf_bytes = (FIXTURES / "sample.pdf").read_bytes()
    expected_sha = hashlib.sha256(pdf_bytes).hexdigest()

    up = await client.post(
        f"/api/premises/{pid}/files",
        headers=headers,
        data={"purpose": "licence_document"},
        files={"file": ("licence.pdf", pdf_bytes, "application/pdf")},
    )
    assert up.status_code == 201
    meta = up.json()
    assert meta["content_type"] == "application/pdf"
    assert meta["size_bytes"] == len(pdf_bytes)

    dl = await client.get(f"/api/premises/{pid}/files/{meta['id']}", headers=headers)
    assert dl.status_code == 200
    assert hashlib.sha256(dl.content).hexdigest() == expected_sha


async def test_exe_renamed_png_rejected_415(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876520004")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    fake_png = b"MZ\x90\x00\x03\x00\x00\x00this is an executable"
    up = await client.post(
        f"/api/premises/{pid}/files",
        headers=headers,
        data={"purpose": "pharmacist_photo"},
        files={"file": ("malware.png", fake_png, "image/png")},
    )
    assert up.status_code == 415
    assert up.json()["error"]["code"] == "unsupported_file_type"


async def test_6mb_rejected_413(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876520005")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    big_pdf = b"%PDF-1.4\n" + (b"0" * (6 * 1024 * 1024))
    up = await client.post(
        f"/api/premises/{pid}/files",
        headers=headers,
        data={"purpose": "licence_document"},
        files={"file": ("huge.pdf", big_pdf, "application/pdf")},
    )
    assert up.status_code == 413
    assert up.json()["error"]["code"] == "file_too_large"


async def test_other_premises_file_404(client: AsyncClient) -> None:
    owner_a = await auth_headers(client, "+919876520006")
    premises_a = await create_premises(client, owner_a, name="Premises A")
    owner_b = await auth_headers(client, "+919876520007")
    premises_b = await create_premises(client, owner_b, name="Premises B")

    pdf_bytes = (FIXTURES / "sample.pdf").read_bytes()
    up = await client.post(
        f"/api/premises/{premises_a['id']}/files",
        headers=owner_a,
        data={"purpose": "licence_document"},
        files={"file": ("a.pdf", pdf_bytes, "application/pdf")},
    )
    assert up.status_code == 201
    file_id = up.json()["id"]

    r = await client.get(f"/api/premises/{premises_b['id']}/files/{file_id}", headers=owner_b)
    assert r.status_code == 404


async def test_csv_with_nul_rejected(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876520008")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    bad_csv = b"Item Name,Qty\nDolo\x00650,10\n"
    up = await client.post(
        f"/api/premises/{pid}/files",
        headers=headers,
        data={"purpose": "stock_import"},
        files={"file": ("bad.csv", bad_csv, "text/csv")},
    )
    assert up.status_code == 415
    assert up.json()["error"]["code"] == "unsupported_file_type"
