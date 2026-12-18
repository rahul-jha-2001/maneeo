from pathlib import Path

from httpx import AsyncClient

from tests.conftest import auth_headers, create_premises

FIXTURES = Path(__file__).parent / "fixtures"


async def test_confirm_with_errors_422(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876560001")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    up = await client.post(
        f"/api/premises/{pid}/imports",
        headers=headers,
        data={"mode": "incremental"},
        files={"file": ("errors.csv", (FIXTURES / "errors.csv").read_bytes(), "text/csv")},
    )
    assert up.status_code == 201
    preview = up.json()
    assert preview["error_count"] == 1
    job_id = preview["job_id"]

    err_csv = await client.get(f"/api/premises/{pid}/imports/{job_id}/errors.csv", headers=headers)
    assert err_csv.status_code == 200
    assert "row,column,message" in err_csv.text

    conf = await client.post(
        f"/api/premises/{pid}/imports/{job_id}/confirm",
        headers=headers,
        json={},
    )
    assert conf.status_code == 422
    assert conf.json()["error"]["code"] == "import_has_errors"


async def test_confirm_twice_writes_once(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876560002")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    up = await client.post(
        f"/api/premises/{pid}/imports",
        headers=headers,
        data={"mode": "incremental"},
        files={"file": ("simple.csv", (FIXTURES / "simple.csv").read_bytes(), "text/csv")},
    )
    assert up.status_code == 201
    job_id = up.json()["job_id"]

    c1 = await client.post(
        f"/api/premises/{pid}/imports/{job_id}/confirm",
        headers=headers,
        json={},
    )
    assert c1.status_code == 200
    assert c1.json()["created"] == 2
    assert c1.json()["movements"] == 2

    moves_after_1 = (
        await client.get(f"/api/premises/{pid}/stock-movements", headers=headers)
    ).json()["total"]
    assert moves_after_1 == 2

    c2 = await client.post(
        f"/api/premises/{pid}/imports/{job_id}/confirm",
        headers=headers,
        json={},
    )
    assert c2.status_code == 200
    assert c2.json() == c1.json()

    moves_after_2 = (
        await client.get(f"/api/premises/{pid}/stock-movements", headers=headers)
    ).json()["total"]
    assert moves_after_2 == 2


async def test_same_file_again_needs_allow_duplicate(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876560003")
    premises = await create_premises(client, headers)
    pid = premises["id"]
    csv_bytes = (FIXTURES / "simple.csv").read_bytes()

    up1 = await client.post(
        f"/api/premises/{pid}/imports",
        headers=headers,
        data={"mode": "incremental"},
        files={"file": ("simple.csv", csv_bytes, "text/csv")},
    )
    assert up1.status_code == 201
    job1 = up1.json()["job_id"]
    assert up1.json()["duplicate_of_job_id"] is None
    assert (
        await client.post(f"/api/premises/{pid}/imports/{job1}/confirm", headers=headers, json={})
    ).status_code == 200

    up2 = await client.post(
        f"/api/premises/{pid}/imports",
        headers=headers,
        data={"mode": "incremental"},
        files={"file": ("simple.csv", csv_bytes, "text/csv")},
    )
    assert up2.status_code == 201
    assert up2.json()["duplicate_of_job_id"] == job1
    job2 = up2.json()["job_id"]

    blocked = await client.post(
        f"/api/premises/{pid}/imports/{job2}/confirm",
        headers=headers,
        json={},
    )
    assert blocked.status_code == 409
    assert blocked.json()["error"]["code"] == "duplicate_import"

    allowed = await client.post(
        f"/api/premises/{pid}/imports/{job2}/confirm",
        headers=headers,
        json={"allow_duplicate": True},
    )
    assert allowed.status_code == 200


async def test_full_replace_leaves_unlisted_without_flag(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876560004")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    # Create an existing unlisted medicine with stock 15
    m = await client.post(
        f"/api/premises/{pid}/medicines",
        headers=headers,
        json={"brand_name": "Unlisted Syrup"},
    )
    mid = m.json()["id"]
    await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": mid, "kind": "opening", "quantity": 15},
    )

    up = await client.post(
        f"/api/premises/{pid}/imports",
        headers=headers,
        data={"mode": "full_replace"},
        files={"file": ("simple.csv", (FIXTURES / "simple.csv").read_bytes(), "text/csv")},
    )
    assert up.status_code == 201
    assert up.json()["unlisted_count"] == 1
    job_id = up.json()["job_id"]

    conf = await client.post(
        f"/api/premises/{pid}/imports/{job_id}/confirm",
        headers=headers,
        json={"zero_unlisted": False},
    )
    assert conf.status_code == 200
    assert conf.json()["zeroed"] == 0

    unlisted = (await client.get(f"/api/premises/{pid}/medicines/{mid}", headers=headers)).json()
    assert unlisted["on_hand"] == 15


async def test_full_replace_zeroes_unlisted_with_flag(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876560005")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    m = await client.post(
        f"/api/premises/{pid}/medicines",
        headers=headers,
        json={"brand_name": "Unlisted Syrup"},
    )
    mid = m.json()["id"]
    await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": mid, "kind": "opening", "quantity": 15},
    )

    up = await client.post(
        f"/api/premises/{pid}/imports",
        headers=headers,
        data={"mode": "full_replace"},
        files={"file": ("simple.csv", (FIXTURES / "simple.csv").read_bytes(), "text/csv")},
    )
    assert up.status_code == 201
    job_id = up.json()["job_id"]

    conf = await client.post(
        f"/api/premises/{pid}/imports/{job_id}/confirm",
        headers=headers,
        json={"zero_unlisted": True},
    )
    assert conf.status_code == 200
    assert conf.json()["zeroed"] == 1

    unlisted = (await client.get(f"/api/premises/{pid}/medicines/{mid}", headers=headers)).json()
    assert unlisted["on_hand"] == 0


async def test_full_replace_sets_stock_verified_at(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876560006")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    up = await client.post(
        f"/api/premises/{pid}/imports",
        headers=headers,
        data={"mode": "full_replace"},
        files={"file": ("simple.csv", (FIXTURES / "simple.csv").read_bytes(), "text/csv")},
    )
    job_id = up.json()["job_id"]
    conf = await client.post(
        f"/api/premises/{pid}/imports/{job_id}/confirm",
        headers=headers,
        json={},
    )
    assert conf.status_code == 200

    p = (await client.get(f"/api/premises/{pid}", headers=headers)).json()
    assert p["stock_verified_at"] is not None


async def test_incremental_does_not_set_stock_verified_at(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876560007")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    up = await client.post(
        f"/api/premises/{pid}/imports",
        headers=headers,
        data={"mode": "incremental"},
        files={"file": ("simple.csv", (FIXTURES / "simple.csv").read_bytes(), "text/csv")},
    )
    job_id = up.json()["job_id"]
    conf = await client.post(
        f"/api/premises/{pid}/imports/{job_id}/confirm",
        headers=headers,
        json={},
    )
    assert conf.status_code == 200

    p = (await client.get(f"/api/premises/{pid}", headers=headers)).json()
    assert p["stock_verified_at"] is None


async def test_existing_medicine_matched_case_insensitively(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876560008")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    m = await client.post(
        f"/api/premises/{pid}/medicines",
        headers=headers,
        json={"brand_name": "  dolo   650 ", "pack_size": "15 TABS"},
    )
    assert m.status_code == 201
    mid = m.json()["id"]

    up = await client.post(
        f"/api/premises/{pid}/imports",
        headers=headers,
        data={"mode": "incremental"},
        files={"file": ("simple.csv", (FIXTURES / "simple.csv").read_bytes(), "text/csv")},
    )
    assert up.status_code == 201
    assert up.json()["updated_medicines"] == 1
    assert up.json()["new_medicines"] == 1

    conf = await client.post(
        f"/api/premises/{pid}/imports/{up.json()['job_id']}/confirm",
        headers=headers,
        json={},
    )
    assert conf.status_code == 200
    assert conf.json()["updated"] == 1
    assert conf.json()["created"] == 1

    med = (await client.get(f"/api/premises/{pid}/medicines/{mid}", headers=headers)).json()
    assert med["on_hand"] == 20
    assert med["price_source"] == f"import:{up.json()['job_id']}"


async def test_10001_rows_rejected(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876560009")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    lines = ["Item Name,Qty"] + [f"Med {i},1" for i in range(10_001)]
    csv_bytes = ("\n".join(lines) + "\n").encode("utf-8")

    up = await client.post(
        f"/api/premises/{pid}/imports",
        headers=headers,
        data={"mode": "incremental"},
        files={"file": ("huge.csv", csv_bytes, "text/csv")},
    )
    assert up.status_code == 422
    assert up.json()["error"]["code"] == "too_many_rows"


async def test_get_job_returns_the_preview_until_applied(client: AsyncClient) -> None:
    # Reloading the review screen must show the same preview the upload did,
    # including how many items a full replace would zero.
    headers = await auth_headers(client, "+919876560099")
    premises = await create_premises(client, headers)
    pid = premises["id"]
    m = await client.post(
        f"/api/premises/{pid}/medicines", headers=headers, json={"brand_name": "Unlisted Syrup"}
    )
    await client.post(
        f"/api/premises/{pid}/stock-movements",
        headers=headers,
        json={"medicine_id": m.json()["id"], "kind": "opening", "quantity": 15},
    )

    up = await client.post(
        f"/api/premises/{pid}/imports",
        headers=headers,
        data={"mode": "full_replace"},
        files={"file": ("simple.csv", (FIXTURES / "simple.csv").read_bytes(), "text/csv")},
    )
    assert up.status_code == 201
    preview = up.json()
    assert len(preview["sample_rows"]) == 2
    assert preview["sample_rows"][0]["brand_name"]
    assert "name_key" not in preview["sample_rows"][0]

    job = (
        await client.get(f"/api/premises/{pid}/imports/{preview['job_id']}", headers=headers)
    ).json()
    assert job["status"] == "previewed"
    assert job["new_medicines"] == preview["new_medicines"] == 2
    assert job["updated_medicines"] == preview["updated_medicines"] == 0
    assert job["unlisted_count"] == preview["unlisted_count"] == 1
    assert job["sample_rows"] == preview["sample_rows"]

    conf = await client.post(
        f"/api/premises/{pid}/imports/{preview['job_id']}/confirm",
        headers=headers,
        json={"zero_unlisted": False},
    )
    assert conf.status_code == 200

    applied = (
        await client.get(f"/api/premises/{pid}/imports/{preview['job_id']}", headers=headers)
    ).json()
    assert applied["status"] == "applied"
    # Once applied, counts against today's stock would mislead; result is the record.
    assert applied["new_medicines"] is None
    assert applied["unlisted_count"] is None
    assert applied["result"]["created"] == 2
