"""Parity tests for the shared DraftCommandService.

Every command is exercised directly against an open session and, where a REST
equivalent exists, compared with the resulting bill state. The command service
must never commit: rollback alone has to undo its work.
"""

import uuid

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select, update

from src.billing.draft_commands import DraftCommandContext, DraftCommandService
from src.billing.models import Bill
from src.catalog.models import Product
from src.main import app
from src.shared.database import async_session_factory
from src.shared.errors import (
    DraftOwnedByAnotherUserException,
    InvalidFixedQuantityException,
    NotFoundException,
    ProductInactiveException,
)
from tests.conftest import bootstrap_test_store


async def _user_id(client: AsyncClient, token: str) -> uuid.UUID:
    res = await client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {token}"})
    assert res.status_code == 200, res.text
    return uuid.UUID(res.json()["user"]["id"])


async def _create_product(
    client: AsyncClient,
    headers: dict[str, str],
    *,
    name: str = "Test Product",
    base_unit: str = "gram",
    option_label: str = "1 kg",
    units_per_input: int = 1000,
    price_paise: int = 15000,
    kind: str = "measured",
) -> tuple[uuid.UUID, uuid.UUID]:
    res = await client.post(
        "/api/v1/products",
        headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        json={
            "name": name,
            "base_unit": base_unit,
            "cost_price_paise": 10000,
            "default_selling_price_paise": price_paise,
            "opening_stock_base_quantity": 100000,
            "selling_options": [
                {
                    "label": option_label,
                    "base_units_per_input_unit": units_per_input,
                    "price_paise": price_paise,
                    "priced_base_quantity": units_per_input,
                    "kind": kind,
                }
            ],
        },
    )
    assert res.status_code == 201, res.text
    data = res.json()
    return uuid.UUID(data["id"]), uuid.UUID(data["selling_options"][0]["id"])


async def _store_context(
    client: AsyncClient, token: str, store_id: str, device_id: uuid.UUID | None = None
) -> DraftCommandContext:
    return DraftCommandContext(
        store_id=uuid.UUID(store_id),
        user_id=await _user_id(client, token),
        device_id=device_id,
    )


@pytest.mark.asyncio
async def test_create_command_honours_client_id_and_never_commits() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token, store_id, _ = await bootstrap_test_store(client=client, uid="cmd-create")

        device_id = uuid.uuid4()
        client_bill_id = uuid.uuid4()

        async with async_session_factory() as session:
            ctx = await _store_context(client, token, store_id, device_id)
            bill = await DraftCommandService.create(session, ctx, bill_id=client_bill_id)
            assert bill.id == client_bill_id
            assert bill.number == 1
            assert bill.version == 1
            assert bill.status == "draft"
            assert bill.owner_device_id == device_id
            assert bill.lines == []
            # Deliberately no commit: the caller owns the transaction boundary.
            await session.rollback()

        async with async_session_factory() as session:
            assert await session.get(Bill, client_bill_id) is None


@pytest.mark.asyncio
async def test_command_chain_matches_rest_endpoint_state() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token, store_id, headers = await bootstrap_test_store(client=client, uid="cmd-chain")
        _, opt_id = await _create_product(client, headers)

        draft_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        assert draft_res.status_code == 201
        bill_id = uuid.UUID(draft_res.json()["id"])

        line_id = uuid.uuid4()
        async with async_session_factory() as session:
            ctx = await _store_context(client, token, store_id)

            bill = await DraftCommandService.rename(session, ctx, bill_id, "Counter order", 1)
            assert bill.version == 2
            assert bill.display_name == "Counter order"
            await session.commit()

            bill = await DraftCommandService.add_line(
                session,
                ctx,
                bill_id,
                selling_option_id=opt_id,
                base_quantity=1500,
                expected_version=2,
                line_id=line_id,
            )
            assert bill.version == 3
            assert bill.total_paise == 22500
            assert bill.lines[0].id == line_id
            assert bill.lines[0].product_name == "Test Product"
            await session.commit()

            bill = await DraftCommandService.change_quantity(
                session, ctx, bill_id, line_id, 2000, 3
            )
            assert bill.version == 4
            assert bill.total_paise == 30000
            await session.commit()

            bill = await DraftCommandService.remove_line(session, ctx, bill_id, line_id, 4)
            assert bill.version == 5
            assert bill.total_paise == 0
            assert bill.lines == []
            await session.commit()

            bill = await DraftCommandService.cancel(session, ctx, bill_id, 5)
            assert bill.status == "cancelled"
            assert bill.version == 6
            await session.commit()

        fetched = await client.get(f"/api/v1/bills/{bill_id}", headers=headers)
        assert fetched.status_code == 200
        body = fetched.json()
        assert body["status"] == "cancelled"
        assert body["version"] == 6
        assert body["display_name"] == "Counter order"
        assert body["total_paise"] == 0
        assert body["lines"] == []


@pytest.mark.asyncio
async def test_mutation_command_rolls_back_without_commit() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token, store_id, headers = await bootstrap_test_store(client=client, uid="cmd-rollback")
        draft_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = uuid.UUID(draft_res.json()["id"])

        async with async_session_factory() as session:
            ctx = await _store_context(client, token, store_id)
            await DraftCommandService.rename(session, ctx, bill_id, "Discarded", 1)
            await session.rollback()

        fetched = await client.get(f"/api/v1/bills/{bill_id}", headers=headers)
        assert fetched.json()["display_name"] is None
        assert fetched.json()["version"] == 1


@pytest.mark.asyncio
async def test_command_rejects_inactive_product() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token, store_id, headers = await bootstrap_test_store(client=client, uid="cmd-inactive")
        prod_id, opt_id = await _create_product(client, headers)

        draft_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = uuid.UUID(draft_res.json()["id"])

        async with async_session_factory() as session:
            await session.execute(
                update(Product).where(Product.id == prod_id).values(is_active=False)
            )
            await session.commit()

        async with async_session_factory() as session:
            ctx = await _store_context(client, token, store_id)
            with pytest.raises(ProductInactiveException):
                await DraftCommandService.add_line(
                    session,
                    ctx,
                    bill_id,
                    selling_option_id=opt_id,
                    base_quantity=1000,
                    expected_version=1,
                )
            await session.rollback()


@pytest.mark.asyncio
async def test_command_enforces_fixed_pack_quantity() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token, store_id, headers = await bootstrap_test_store(client=client, uid="cmd-fixed")
        _, opt_id = await _create_product(
            client,
            headers,
            option_label="25 kg sack",
            units_per_input=25000,
            price_paise=135000,
            kind="fixed",
        )
        draft_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = uuid.UUID(draft_res.json()["id"])

        async with async_session_factory() as session:
            ctx = await _store_context(client, token, store_id)
            with pytest.raises(InvalidFixedQuantityException):
                await DraftCommandService.add_line(
                    session,
                    ctx,
                    bill_id,
                    selling_option_id=opt_id,
                    base_quantity=12500,
                    expected_version=1,
                )
            await session.rollback()


@pytest.mark.asyncio
async def test_command_is_tenant_scoped() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token_a, _store_a, headers_a = await bootstrap_test_store(
            client=client, uid="cmd-tenant-a", phone="+919811220001"
        )
        _token_b, store_b, _headers_b = await bootstrap_test_store(
            client=client, uid="cmd-tenant-b", phone="+919811220002"
        )
        draft_res = await client.post(
            "/api/v1/bills",
            headers={**headers_a, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = uuid.UUID(draft_res.json()["id"])

        async with async_session_factory() as session:
            ctx_b = await _store_context(client, token_a, store_b)
            with pytest.raises(NotFoundException):
                await DraftCommandService.rename(session, ctx_b, bill_id, "Hijacked", 1)
            await session.rollback()


@pytest.mark.asyncio
async def test_same_user_can_mutate_draft_from_multiple_devices() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, headers = await bootstrap_test_store(client=client, uid="cmd-owner")
        draft_res = await client.post(
            "/api/v1/bills",
            headers={**headers, "Idempotency-Key": str(uuid.uuid4())},
        )
        bill_id = uuid.UUID(draft_res.json()["id"])

        device_a = uuid.uuid4()
        device_b = uuid.uuid4()

        # A null-owned legacy draft is claimed by the first device-aware mutation.
        rename_a = await client.patch(
            f"/api/v1/bills/{bill_id}",
            headers={
                **headers,
                "X-Device-ID": str(device_a),
                "If-Match": '"1"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"display_name": "Owned by A"},
        )
        assert rename_a.status_code == 200, rename_a.text
        assert rename_a.json()["version"] == 2

        async with async_session_factory() as session:
            owner = await session.scalar(select(Bill.owner_device_id).where(Bill.id == bill_id))
            assert owner == device_a

        # The same authenticated user can continue from a different device.
        rename_b = await client.patch(
            f"/api/v1/bills/{bill_id}",
            headers={
                **headers,
                "X-Device-ID": str(device_b),
                "If-Match": '"2"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"display_name": "Owned by B"},
        )
        assert rename_b.status_code == 200, rename_b.text
        assert rename_b.json()["version"] == 3

        async with async_session_factory() as session:
            bill = await session.get(Bill, bill_id)
            assert bill is not None
            assert bill.display_name == "Owned by B"
            assert bill.version == 3

        # The owning device still succeeds.
        rename_a2 = await client.patch(
            f"/api/v1/bills/{bill_id}",
            headers={
                **headers,
                "X-Device-ID": str(device_a),
                "If-Match": '"3"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"display_name": "Still A"},
        )
        assert rename_a2.status_code == 200
        assert rename_a2.json()["version"] == 4


@pytest.mark.asyncio
async def test_command_rejects_a_different_user_in_the_same_store() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token, store_id, headers = await bootstrap_test_store(client=client, uid="cmd-owner-cmd")
        device_a = uuid.uuid4()
        draft_res = await client.post(
            "/api/v1/bills",
            headers={
                **headers,
                "X-Device-ID": str(device_a),
                "Idempotency-Key": str(uuid.uuid4()),
            },
        )
        bill_id = uuid.UUID(draft_res.json()["id"])

        async with async_session_factory() as session:
            ctx_b = DraftCommandContext(
                store_id=uuid.UUID(store_id),
                user_id=uuid.uuid4(),
                device_id=uuid.uuid4(),
            )
            with pytest.raises(DraftOwnedByAnotherUserException):
                await DraftCommandService.rename(session, ctx_b, bill_id, "Nope", 1)
            await session.rollback()
