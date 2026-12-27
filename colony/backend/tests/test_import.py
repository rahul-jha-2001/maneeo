from io import BytesIO
from typing import Any

from httpx import AsyncClient, Response
from openpyxl import Workbook, load_workbook
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from src.properties.models import Block, Flat, Occupancy
from src.properties.spreadsheet import safe_cell
from tests.world import World, make_world

HEADINGS = [
    "Block",
    "Flat",
    "Floor",
    "Area (sq ft)",
    "Owner name",
    "Owner phone",
    "Tenant name",
    "Tenant phone",
]


def _xlsx(*rows: list[Any], headings: list[str] = HEADINGS) -> bytes:
    workbook = Workbook()
    sheet = workbook.active
    assert sheet is not None
    sheet.append(headings)
    for row in rows:
        sheet.append(row)
    buffer = BytesIO()
    workbook.save(buffer)
    return buffer.getvalue()


async def _send(client: AsyncClient, world: World, step: str, content: bytes) -> Response:
    return await client.post(
        f"{world.url}/imports/{step}",
        headers=world.admin.headers,
        files={"file": ("flats.xlsx", content)},
    )


async def _count(db: AsyncSession, model: type[Block] | type[Flat] | type[Occupancy]) -> int:
    return await db.scalar(select(func.count()).select_from(model)) or 0


async def test_preview_saves_nothing_and_confirm_loads_the_flats(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    content = _xlsx(
        [" c ", 101.0, 1.0, 950.0, "  Ravi   Kumar ", 9811111111.0, None, None],
        [],
        ["C", "102", "1", "1,050", "Sita", "+91 98222-22222", "Gopal", "098333 33333"],
        ["a", 101, None, 700, "Omkar Owner", world.owner.phone, None, None],
    )
    preview = await _send(client, world, "preview", content)
    assert preview.status_code == 200, preview.text
    data = preview.json()
    assert data["problems"] == []
    assert (data["new_blocks"], data["new_flats"], data["new_people"]) == (1, 2, 3)
    assert data["rows"][0] == {
        "row": 2,
        "block": "c",
        "flat": "101",
        "floor": 1,
        "area_sqft": 950,
        "owner_name": "Ravi Kumar",
        "owner_phone": "+919811111111",
        "tenant_name": None,
        "tenant_phone": None,
    }
    assert [r["row"] for r in data["rows"]] == [2, 4, 5]
    assert (await _count(db, Block), await _count(db, Flat)) == (2, 3)

    confirmed = await _send(client, world, "confirm", content)
    assert confirmed.status_code == 200, confirmed.text
    assert confirmed.json() == {"blocks_created": 1, "flats_created": 2, "people_invited": 3}
    existing = await db.get_one(Flat, world.a101)
    assert existing.area_sqft == 700

    flats = await client.get(f"{world.url}/flats", headers=world.admin.headers)
    assert [f["label"] for f in flats.json()][-2:] == ["c-101", "c-102"]
    detail = await client.get(
        f"{world.url}/flats/{flats.json()[-1]['id']}", headers=world.admin.headers
    )
    people = {
        p["name"]: (p["relation"], p["lives_here"], p["approves_visitors"], p["status"])
        for p in detail.json()["people"]
    }
    assert people == {
        "Sita": ("owner", False, False, "invited"),
        "Gopal": ("tenant", True, True, "invited"),
    }

    again = await _send(client, world, "confirm", content)
    assert again.json() == {"blocks_created": 0, "flats_created": 0, "people_invited": 0}


async def test_every_problem_is_listed_and_nothing_is_saved(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    content = _xlsx(
        ["C", "1", None, None, None, None, None, None],
        [None, "2", None, None, None, None, None, None],
        ["C", None, None, None, None, None, None, None],
        ["c", 1, None, None, None, None, None, None],
        ["C", "3", "ground", -5, "A", "12345", None, None],
        ["C", "4", 500, 10.5, "A", None, None, "9811111111"],
        ["C", "5", None, None, "A", "9811111111", "B", "+919811111111"],
    )
    preview = await _send(client, world, "preview", content)
    problems = {(p["row"], p["column"]) for p in preview.json()["problems"]}
    assert problems == {
        (3, "Block"),
        (4, "Flat"),
        (5, "Flat"),
        (6, "Floor"),
        (6, "Area (sq ft)"),
        (6, "Owner phone"),
        (7, "Floor"),
        (7, "Area (sq ft)"),
        (7, "Owner phone"),
        (7, "Tenant name"),
        (8, "Tenant phone"),
    }
    assert [r["row"] for r in preview.json()["rows"]] == [2]

    confirmed = await _send(client, world, "confirm", content)
    assert confirmed.status_code == 422
    assert confirmed.json()["error"]["code"] == "import_has_problems"
    assert await _count(db, Flat) == 3


async def test_wrong_files_are_reported(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    for content, words in (
        (b"Block,Flat\nA,1\n", "Excel"),
        (_xlsx(["A", "1"], headings=["Flat", "Block"]), "headings"),
        (_xlsx(*[["C", n] for n in range(5001)]), "5,000"),
    ):
        response = await _send(client, world, "preview", content)
        assert response.status_code == 200, response.text
        (problem,) = response.json()["problems"]
        assert words in problem["message"]
        assert (await _send(client, world, "confirm", content)).status_code == 422
    huge = await _send(client, world, "preview", b"0" * (2 * 1024 * 1024 + 1))
    assert huge.status_code == 413


async def test_template_can_be_filled_in_and_its_example_is_ignored(
    client: AsyncClient, db: AsyncSession
) -> None:
    world = await make_world(db)
    response = await client.get(f"{world.url}/imports/template", headers=world.manager.headers)
    assert response.status_code == 200
    assert "attachment" in response.headers["content-disposition"]
    sheet = load_workbook(BytesIO(response.content)).active
    assert sheet is not None
    rows = list(sheet.iter_rows(values_only=True))
    assert list(rows[0]) == HEADINGS and len(rows) == 2
    assert not any(str(cell).startswith(("=", "+", "-", "@")) for row in rows for cell in row)

    preview = await _send(client, world, "preview", response.content)
    assert preview.json()["rows"] == preview.json()["problems"] == []


async def test_import_is_for_the_office(client: AsyncClient, db: AsyncSession) -> None:
    world = await make_world(db)
    other = await make_world(db, "80000000")
    content = _xlsx(["C", "1"])
    for person, code in ((world.owner, 403), (other.admin, 404)):
        for step in ("preview", "confirm"):
            response = await client.post(
                f"{world.url}/imports/{step}",
                headers=person.headers,
                files={"file": ("f.xlsx", content)},
            )
            assert response.status_code == code
    response = await client.get(f"{world.url}/imports/template", headers=world.owner.headers)
    assert response.status_code == 403


def test_cells_never_start_a_formula() -> None:
    assert [safe_cell(v) for v in ("=1+1", "+91", "-x", "@a", "Ravi")] == [
        "'=1+1",
        "'+91",
        "'-x",
        "'@a",
        "Ravi",
    ]
