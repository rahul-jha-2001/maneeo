from httpx import AsyncClient

from tests.conftest import auth_headers, create_premises


async def test_same_medicine_different_spacing_is_409(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876540001")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    r1 = await client.post(
        f"/api/premises/{pid}/medicines",
        headers=headers,
        json={
            "brand_name": " Dolo 650 ",
            "strength": "650 mg",
            "dosage_form": "tablet",
            "pack_size": "15 tablets",
        },
    )
    assert r1.status_code == 201

    r2 = await client.post(
        f"/api/premises/{pid}/medicines",
        headers=headers,
        json={
            "brand_name": "DOLO  650",
            "strength": "650  MG",
            "dosage_form": "Tablet",
            "pack_size": "15 tablets",
        },
    )
    assert r2.status_code == 409
    assert r2.json()["error"]["code"] == "medicine_exists"


async def test_on_hand_null_on_create(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876540002")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    r = await client.post(
        f"/api/premises/{pid}/medicines",
        headers=headers,
        json={"brand_name": "Crocin 500"},
    )
    assert r.status_code == 201
    assert r.json()["on_hand"] is None
    assert r.json()["is_active"] is True


async def test_sale_above_mrp_warns_not_rejects(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876540003")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    r = await client.post(
        f"/api/premises/{pid}/medicines",
        headers=headers,
        json={
            "brand_name": "Paracetamol 500",
            "mrp_paise": 2500,
            "sale_price_paise": 3000,
        },
    )
    assert r.status_code == 201
    body = r.json()
    assert "sale_price_above_mrp" in body["warnings"]
    assert body["price_source"] == "manual"
    assert body["price_effective_from"] is not None


async def test_negative_price_422(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876540004")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    r = await client.post(
        f"/api/premises/{pid}/medicines",
        headers=headers,
        json={"brand_name": "Bad Price Med", "mrp_paise": -100},
    )
    assert r.status_code == 422


async def test_list_paginates_and_searches_generic(client: AsyncClient) -> None:
    headers = await auth_headers(client, "+919876540005")
    premises = await create_premises(client, headers)
    pid = premises["id"]

    for idx, (brand, generic) in enumerate(
        [
            ("Dolo 650", "Paracetamol"),
            ("Calpol 500", "Paracetamol"),
            ("Augmentin 625", "Amoxicillin + Clavulanic Acid"),
        ]
    ):
        res = await client.post(
            f"/api/premises/{pid}/medicines",
            headers=headers,
            json={"brand_name": brand, "generic_name": generic, "pack_size": f"{idx + 10} tabs"},
        )
        assert res.status_code == 201

    page = await client.get(f"/api/premises/{pid}/medicines?limit=2&offset=0", headers=headers)
    assert page.status_code == 200
    assert page.json()["total"] == 3
    assert len(page.json()["items"]) == 2

    search = await client.get(
        f"/api/premises/{pid}/medicines?q=paracetamol",
        headers=headers,
    )
    assert search.status_code == 200
    assert search.json()["total"] == 2
    brands = {item["brand_name"] for item in search.json()["items"]}
    assert brands == {"Dolo 650", "Calpol 500"}
