import uuid

import pytest
from httpx import ASGITransport, AsyncClient, Response
from sqlalchemy import select

from src.devices.models import DevicePushToken
from src.identity.dependencies import AuthenticatedUser
from src.identity.firebase import FakeFirebaseUserAdmin
from src.identity.models import User
from src.identity.service import IdentityService
from src.main import app
from src.shared.database import async_session_factory
from src.stores.models import Store, StoreAccessRequest, StoreMembership
from tests.conftest import bootstrap_test_store

DELETION_URL = "/api/v1/auth/me"


async def _bootstrap(
    client: AsyncClient,
    uid: str,
    phone: str,
    display_name: str = "Test User",
) -> str:
    res = await client.post(
        "/api/v1/auth/bootstrap",
        headers={
            "Authorization": f"Bearer fake-token:{uid}:{phone}",
            "Idempotency-Key": str(uuid.uuid4()),
        },
        json={"display_name": display_name},
    )
    assert res.status_code == 200, res.text
    return f"fake-token:{uid}:{phone}"


async def _delete(
    client: AsyncClient,
    token: str,
    idempotency_key: str | None = None,
) -> Response:
    headers = {"Authorization": f"Bearer {token}"}
    if idempotency_key is not None:
        headers["Idempotency-Key"] = idempotency_key
    return await client.delete(DELETION_URL, headers=headers)


async def _join_store(
    client: AsyncClient,
    staff_token: str,
    owner_headers: dict[str, str],
) -> None:
    """Put `staff_token`'s user into the owner's store as an approved member."""
    join_res = await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
    assert join_res.status_code == 200, join_res.text
    join_code = join_res.json()["join_code"]

    request_res = await client.post(
        "/api/v1/store-access-requests",
        headers={
            "Authorization": f"Bearer {staff_token}",
            "Idempotency-Key": str(uuid.uuid4()),
        },
        json={"join_code": join_code},
    )
    assert request_res.status_code in (200, 201), request_res.text
    request_id = request_res.json()["id"]

    approve_res = await client.post(
        f"/api/v1/stores/current/access-requests/{request_id}/approve",
        headers={
            **owner_headers,
            "If-Match": '"1"',
            "Idempotency-Key": str(uuid.uuid4()),
        },
        json={"role_codes": ["inventory"]},
    )
    assert approve_res.status_code == 200, approve_res.text


async def _user_by_firebase_uid(uid: str) -> User | None:
    async with async_session_factory() as session:
        return await session.scalar(select(User).where(User.firebase_uid == uid))


@pytest.mark.asyncio
async def test_delete_account_erases_the_user_and_the_firebase_account(
    fake_firebase_user_admin: FakeFirebaseUserAdmin,
) -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token = await _bootstrap(client, "solo-uid", "+919800000100", "Solo Owner")
        res = await _delete(client, token, str(uuid.uuid4()))

        assert res.status_code == 200, res.text
        body = res.json()
        assert body["deleted"] is True
        assert body["retained_store_ids"] == []

        # The Firebase account carried the phone number, so it must be gone.
        assert fake_firebase_user_admin.deleted_uids == ["solo-uid"]

        # The row survives for referential integrity, but nothing identifying it does.
        async with async_session_factory() as session:
            users = (await session.scalars(select(User))).all()
        assert len(users) == 1
        erased_user = users[0]
        assert erased_user.is_active is False
        assert erased_user.display_name == "Deleted user"
        assert erased_user.firebase_uid.startswith("deleted:")
        assert erased_user.phone_number.startswith("+deleted:")
        assert "9800000100" not in erased_user.phone_number

        # The old token no longer resolves to an account.
        me = await client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {token}"})
        assert me.status_code == 401
        assert me.json()["error"]["code"] == "invalid_auth_token"


@pytest.mark.asyncio
async def test_delete_account_requires_an_idempotency_key() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token = await _bootstrap(client, "no-key-uid", "+919800000101")
        res = await _delete(client, token)

        assert res.status_code == 400
        assert res.json()["error"]["code"] == "idempotency_key_required"


@pytest.mark.asyncio
async def test_delete_account_rejects_an_invalid_token() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        res = await client.delete(
            DELETION_URL,
            headers={
                "Authorization": "Bearer not-a-valid-token",
                "Idempotency-Key": str(uuid.uuid4()),
            },
        )
        assert res.status_code == 401
        assert res.json()["error"]["code"] == "invalid_auth_token"

        unauthenticated = await client.delete(DELETION_URL)
        assert unauthenticated.status_code == 401
        assert unauthenticated.json()["error"]["code"] == "authentication_required"


@pytest.mark.asyncio
async def test_a_replayed_idempotency_key_returns_the_stored_result(
    fake_firebase_user_admin: FakeFirebaseUserAdmin,
) -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        await _bootstrap(client, "dupe-uid", "+919800000111")

    async with async_session_factory() as session:
        user = await session.scalar(select(User).where(User.firebase_uid == "dupe-uid"))
        assert user is not None
        auth_user = AuthenticatedUser(
            id=user.id,
            firebase_uid=user.firebase_uid,
            phone_number=user.phone_number,
        )

    key = uuid.uuid4()
    async with async_session_factory() as session:
        first = await IdentityService.delete_account(
            db=session,
            auth_user=auth_user,
            idempotency_key=key,
            user_admin=fake_firebase_user_admin,
        )
    assert first.deleted is True

    # A duplicate submit that authenticated before the first one committed gets
    # the stored response instead of erasing the account a second time.
    async with async_session_factory() as session:
        replay = await IdentityService.delete_account(
            db=session,
            auth_user=auth_user,
            idempotency_key=key,
            user_admin=fake_firebase_user_admin,
        )

    assert replay.deleted_at == first.deleted_at
    assert replay.retained_store_ids == first.retained_store_ids
    assert fake_firebase_user_admin.deleted_uids == ["dupe-uid"]


@pytest.mark.asyncio
async def test_sole_owner_with_other_members_is_refused_and_nothing_changes(
    fake_firebase_user_admin: FakeFirebaseUserAdmin,
) -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        owner_token, store_id, owner_headers = await bootstrap_test_store(
            client=client,
            uid="blocked-owner-uid",
            phone="+919800000103",
            store_name="Two Person Store",
            display_name="Blocked Owner",
        )
        staff_token = await _bootstrap(client, "blocked-staff-uid", "+919800000104", "Staff")
        await _join_store(client, staff_token, owner_headers)

        res = await _delete(client, owner_token, str(uuid.uuid4()))

        assert res.status_code == 409
        error = res.json()["error"]
        assert error["code"] == "sole_store_owner_cannot_delete_account"
        assert error["details"]["stores"] == [
            {"store_id": store_id, "store_name": "Two Person Store"}
        ]

        # Refusing must leave the account untouched.
        assert fake_firebase_user_admin.deleted_uids == []
        owner = await _user_by_firebase_uid("blocked-owner-uid")
        assert owner is not None
        assert owner.is_active is True
        me = await client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {owner_token}"})
        assert me.status_code == 200


@pytest.mark.asyncio
async def test_sole_member_owner_can_delete_and_the_store_survives(
    fake_firebase_user_admin: FakeFirebaseUserAdmin,
) -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        owner_token, store_id, _ = await bootstrap_test_store(
            client=client,
            uid="solo-owner-uid",
            phone="+919800000105",
            store_name="One Person Store",
            display_name="Solo Shop Owner",
        )

        res = await _delete(client, owner_token, str(uuid.uuid4()))
        assert res.status_code == 200, res.text
        assert res.json()["retained_store_ids"] == [store_id]

        # The shop's records outlive the account: a store must keep exactly one
        # owner, and that owner membership cannot be suspended.
        async with async_session_factory() as session:
            store = await session.scalar(select(Store).where(Store.id == uuid.UUID(store_id)))
            assert store is not None
            membership = await session.scalar(
                select(StoreMembership).where(StoreMembership.store_id == uuid.UUID(store_id))
            )
            assert membership is not None
            assert membership.membership_type == "owner"
            owner = await session.scalar(select(User).where(User.id == membership.user_id))
            assert owner is not None
            assert owner.display_name == "Deleted user"


@pytest.mark.asyncio
async def test_staff_membership_is_removed_but_the_store_is_untouched(
    fake_firebase_user_admin: FakeFirebaseUserAdmin,
) -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        owner_token, store_id, owner_headers = await bootstrap_test_store(
            client=client,
            uid="keep-owner-uid",
            phone="+919800000106",
            store_name="Surviving Store",
            display_name="Keeping Owner",
        )
        staff_token = await _bootstrap(
            client, "leaving-staff-uid", "+919800000107", "Leaving Staff"
        )
        await _join_store(client, staff_token, owner_headers)

        res = await _delete(client, staff_token, str(uuid.uuid4()))
        assert res.status_code == 200, res.text
        assert res.json()["retained_store_ids"] == []

        async with async_session_factory() as session:
            memberships = (
                await session.scalars(
                    select(StoreMembership).where(StoreMembership.store_id == uuid.UUID(store_id))
                )
            ).all()
        assert [m.membership_type for m in memberships] == ["owner"]

        # The owner is untouched and still signed in.
        me = await client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {owner_token}"})
        assert me.status_code == 200
        assert me.json()["stores"][0]["store_id"] == store_id


@pytest.mark.asyncio
async def test_pending_access_requests_do_not_outlive_the_account() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, owner_headers = await bootstrap_test_store(
            client=client,
            uid="pending-owner-uid",
            phone="+919800000108",
            store_name="Pending Store",
            display_name="Pending Owner",
        )
        join_res = await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
        join_code = join_res.json()["join_code"]

        applicant_token = await _bootstrap(client, "applicant-uid", "+919800000109", "Applicant")
        request_res = await client.post(
            "/api/v1/store-access-requests",
            headers={
                "Authorization": f"Bearer {applicant_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"join_code": join_code},
        )
        assert request_res.status_code in (200, 201), request_res.text

        async with async_session_factory() as session:
            applicant = await session.scalar(
                select(User).where(User.firebase_uid == "applicant-uid")
            )
            assert applicant is not None
            applicant_id = applicant.id
            pending = (
                await session.scalars(
                    select(StoreAccessRequest).where(StoreAccessRequest.user_id == applicant_id)
                )
            ).all()
            assert len(pending) == 1

        res = await _delete(client, applicant_token, str(uuid.uuid4()))
        assert res.status_code == 200, res.text

        async with async_session_factory() as session:
            remaining = (
                await session.scalars(
                    select(StoreAccessRequest).where(StoreAccessRequest.user_id == applicant_id)
                )
            ).all()
        assert remaining == []


@pytest.mark.asyncio
async def test_a_firebase_failure_does_not_fail_the_deletion(
    fake_firebase_user_admin: FakeFirebaseUserAdmin,
) -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        token = await _bootstrap(client, "flaky-uid", "+919800000110")
        fake_firebase_user_admin.unavailable_attempts = 1

        res = await _delete(client, token, str(uuid.uuid4()))

        # The account is already erased here, so reporting a failure would be a
        # lie the caller could not act on: their token no longer resolves.
        assert res.status_code == 200, res.text
        assert res.json()["deleted"] is True
        assert await _user_by_firebase_uid("flaky-uid") is None


@pytest.mark.asyncio
async def test_a_suspended_staff_membership_is_removed_too() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, owner_headers = await bootstrap_test_store(
            client=client,
            uid="suspend-owner-uid",
            phone="+919800000112",
            store_name="Suspension Store",
            display_name="Suspension Owner",
        )
        staff_token = await _bootstrap(
            client, "suspended-staff-uid", "+919800000113", "Suspended Staff"
        )
        await _join_store(client, staff_token, owner_headers)

        mems_res = await client.get("/api/v1/stores/current/memberships", headers=owner_headers)
        assert mems_res.status_code == 200, mems_res.text
        staff_membership = next(m for m in mems_res.json() if m["membership_type"] != "owner")
        suspend_res = await client.patch(
            f"/api/v1/stores/current/memberships/{staff_membership['id']}",
            headers={
                **owner_headers,
                "If-Match": f'"{staff_membership["version"]}"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"status": "suspended"},
        )
        assert suspend_res.status_code == 200, suspend_res.text
        assert suspend_res.json()["status"] == "suspended"

        # A suspended account still exists, so it can still sign in and ask to
        # be deleted.
        res = await _delete(client, staff_token, str(uuid.uuid4()))
        assert res.status_code == 200, res.text

        # A suspended row left behind would resurface in the owner's member list
        # as a de-identified ghost.
        async with async_session_factory() as session:
            memberships = (
                await session.scalars(
                    select(StoreMembership).where(StoreMembership.store_id == uuid.UUID(store_id))
                )
            ).all()
        assert [m.membership_type for m in memberships] == ["owner"]


@pytest.mark.asyncio
async def test_a_decided_access_request_does_not_outlive_the_account() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, _, owner_headers = await bootstrap_test_store(
            client=client,
            uid="reject-owner-uid",
            phone="+919800000114",
            store_name="Rejection Store",
            display_name="Rejection Owner",
        )
        join_res = await client.get("/api/v1/stores/current/join-code", headers=owner_headers)
        join_code = join_res.json()["join_code"]

        applicant_token = await _bootstrap(client, "rejected-uid", "+919800000115", "Rejected")
        request_res = await client.post(
            "/api/v1/store-access-requests",
            headers={
                "Authorization": f"Bearer {applicant_token}",
                "Idempotency-Key": str(uuid.uuid4()),
            },
            json={"join_code": join_code},
        )
        assert request_res.status_code in (200, 201), request_res.text
        request_id = request_res.json()["id"]

        reject_res = await client.post(
            f"/api/v1/stores/current/access-requests/{request_id}/reject",
            headers={
                **owner_headers,
                "If-Match": '"1"',
                "Idempotency-Key": str(uuid.uuid4()),
            },
        )
        assert reject_res.status_code == 200, reject_res.text

        async with async_session_factory() as session:
            applicant = await session.scalar(
                select(User).where(User.firebase_uid == "rejected-uid")
            )
            assert applicant is not None
            applicant_id = applicant.id

        res = await _delete(client, applicant_token, str(uuid.uuid4()))
        assert res.status_code == 200, res.text

        # The decision survives in store_access_audit_events; the request row
        # itself does not, so no rejected "Deleted user" request lingers.
        async with async_session_factory() as session:
            remaining = (
                await session.scalars(
                    select(StoreAccessRequest).where(StoreAccessRequest.user_id == applicant_id)
                )
            ).all()
        assert remaining == []


@pytest.mark.asyncio
async def test_push_tokens_do_not_outlive_the_account(
    fake_firebase_user_admin: FakeFirebaseUserAdmin,
) -> None:
    """A sole owner keeps the owner membership, so a leftover push token would
    still receive the store's order notifications after the account is gone."""
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        owner_token, store_id, _ = await bootstrap_test_store(
            client=client,
            uid="push-owner-uid",
            phone="+919800000140",
            store_name="Push Store",
            display_name="Push Owner",
        )
        owner = await _user_by_firebase_uid("push-owner-uid")
        assert owner is not None
        async with async_session_factory() as session:
            session.add(
                DevicePushToken(
                    store_id=uuid.UUID(store_id),
                    user_id=owner.id,
                    device_id=uuid.uuid4(),
                    fcm_token="fcm-token-of-the-owner",
                )
            )
            await session.commit()

        res = await _delete(client, owner_token, str(uuid.uuid4()))
        assert res.status_code == 200, res.text

        async with async_session_factory() as session:
            tokens = (
                await session.scalars(
                    select(DevicePushToken).where(DevicePushToken.user_id == owner.id)
                )
            ).all()
        assert tokens == []
