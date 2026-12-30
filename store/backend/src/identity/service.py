import datetime
import logging
import uuid

from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.devices.models import DevicePushToken
from src.identity.dependencies import AuthenticatedUser
from src.identity.firebase import DecodedFirebaseToken, FirebaseUserAdmin
from src.identity.models import User
from src.identity.schemas import (
    AccountDeletionResponse,
    BootstrapRequest,
    BootstrapResponse,
    MeResponse,
    PendingAccessRequestSummary,
    StoreMembershipSummary,
    UserProfileResponse,
)
from src.shared.errors import (
    AppException,
    DisplayNameRequiredException,
    NotFoundException,
    PhoneNumberConflictException,
    SoleStoreOwnerCannotDeleteAccountException,
    ValidationException,
)
from src.shared.idempotency import ScopedIdempotency
from src.shared.models import utc_now
from src.shared.request_hash import canonical_request_hash
from src.shared.transaction_locks import acquire_text_advisory_locks
from src.stores.dependencies import ALL_PERMISSIONS
from src.stores.models import Role, Store, StoreAccessRequest, StoreMembership

logger = logging.getLogger(__name__)

# display_name written over an erased account. Kept short and non-identifying.
DELETED_DISPLAY_NAME = "Deleted user"


class IdentityService:
    @staticmethod
    async def bootstrap(
        db: AsyncSession,
        token_data: DecodedFirebaseToken,
        request: BootstrapRequest,
        idempotency_key: uuid.UUID,
    ) -> BootstrapResponse:
        request_hash = canonical_request_hash(
            path_params={},
            body=request.model_dump(mode="json"),
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="firebase_user",
            scope_id=token_data.uid,
            http_method="POST",
            route_template="/api/v1/auth/bootstrap",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return BootstrapResponse.model_validate_json(claim.response_body)

        # Acquire transactional advisory locks to serialize bootstrap by UID and phone
        lock_keys = [f"user:firebase_uid:{token_data.uid}"]
        if token_data.phone_number:
            lock_keys.append(f"user:phone:{token_data.phone_number}")
        await acquire_text_advisory_locks(db, lock_keys)

        # Check if user already exists
        user = await db.scalar(
            select(User).where(User.firebase_uid == token_data.uid).with_for_update()
        )

        if user:
            # Update display name if supplied
            if request.display_name and request.display_name.strip():
                clean_name = request.display_name.strip()
                if len(clean_name) > 100:
                    raise ValidationException("display_name must not exceed 100 characters")
                user.display_name = clean_name

            # Sync phone number if changed in Firebase
            if user.phone_number != token_data.phone_number:
                conflict = await db.scalar(
                    select(User.id).where(
                        User.phone_number == token_data.phone_number,
                        User.id != user.id,
                    )
                )
                if conflict:
                    raise PhoneNumberConflictException()
                user.phone_number = token_data.phone_number

            validated_at = utc_now()
            offline_valid_until = validated_at + datetime.timedelta(hours=24)

            stores_summary = await IdentityService._get_stores_summary(db, user.id)
            pending_requests = await IdentityService._get_pending_requests(db, user.id)

            resp = BootstrapResponse(
                user=UserProfileResponse.model_validate(user),
                stores=stores_summary,
                pending_access_requests=pending_requests,
                is_new_user=False,
                validated_at=validated_at,
                offline_valid_until=offline_valid_until,
            )

            await ScopedIdempotency.complete(
                db=db,
                claim=claim,
                response_code=200,
                response_body=resp.model_dump_json(),
                user_id=user.id,
            )
            try:
                await db.commit()
            except IntegrityError:
                await db.rollback()
                raise PhoneNumberConflictException() from None
            return resp

        # New user flow requires display_name
        if not request.display_name or not request.display_name.strip():
            raise DisplayNameRequiredException()

        clean_name = request.display_name.strip()
        if len(clean_name) > 100:
            raise ValidationException("display_name must not exceed 100 characters")

        # Check phone number uniqueness
        conflict = await db.scalar(
            select(User.id).where(User.phone_number == token_data.phone_number)
        )
        if conflict:
            raise PhoneNumberConflictException()

        new_user = User(
            id=uuid.uuid4(),
            firebase_uid=token_data.uid,
            phone_number=token_data.phone_number,
            display_name=clean_name,
            is_active=True,
        )
        db.add(new_user)
        await db.flush()

        validated_at = utc_now()
        offline_valid_until = validated_at + datetime.timedelta(hours=24)

        # No store created on bootstrap for new user
        resp = BootstrapResponse(
            user=UserProfileResponse.model_validate(new_user),
            stores=[],
            pending_access_requests=[],
            is_new_user=True,
            validated_at=validated_at,
            offline_valid_until=offline_valid_until,
        )

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=resp.model_dump_json(),
            user_id=new_user.id,
        )
        try:
            await db.commit()
        except IntegrityError:
            await db.rollback()
            raise PhoneNumberConflictException() from None
        return resp

    @staticmethod
    async def get_me(
        db: AsyncSession,
        auth_user: AuthenticatedUser,
    ) -> MeResponse:
        user = await db.get(User, auth_user.id)
        if not user:
            raise NotFoundException("User not found")

        stores_summary = await IdentityService._get_stores_summary(db, user.id)
        return MeResponse(
            user=UserProfileResponse.model_validate(user),
            stores=stores_summary,
        )

    @staticmethod
    async def delete_account(
        db: AsyncSession,
        auth_user: AuthenticatedUser,
        idempotency_key: uuid.UUID,
        user_admin: FirebaseUserAdmin,
    ) -> AccountDeletionResponse:
        """Erase the signed-in user's personal data.

        The `users` row is de-identified in place rather than deleted: billing,
        inventory, barcode and audit rows reference it with ON DELETE RESTRICT,
        and that shop history has to survive the account.

        Refuses when the caller is the only owner of a store that still has
        other members, because deleting them would leave those staff with a
        store nobody can administer.
        """
        request_hash = canonical_request_hash(path_params={}, body={})

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="firebase_user",
            scope_id=auth_user.firebase_uid,
            http_method="DELETE",
            route_template="/api/v1/auth/me",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return AccountDeletionResponse.model_validate_json(claim.response_body)

        await acquire_text_advisory_locks(db, [f"user:firebase_uid:{auth_user.firebase_uid}"])

        user = await db.scalar(select(User).where(User.id == auth_user.id).with_for_update())
        if not user:
            raise NotFoundException("User not found")

        firebase_uid = user.firebase_uid

        # Every membership the user holds, active or suspended. A suspended one
        # left behind would resurface in the store's member list as a
        # de-identified ghost.
        memberships = (
            await db.scalars(
                select(StoreMembership).where(StoreMembership.user_id == user.id).with_for_update()
            )
        ).all()

        owned_store_ids = [m.store_id for m in memberships if m.membership_type == "owner"]
        blocking_stores = await IdentityService._stores_with_other_members(
            db, owned_store_ids, user.id
        )
        if blocking_stores:
            raise SoleStoreOwnerCannotDeleteAccountException(stores=blocking_stores)

        # Owner memberships cannot be deleted (a store must keep exactly one
        # owner) or suspended, so those stores stay on the books with a
        # de-identified owner. Staff access is removed outright.
        retained_store_ids = sorted(owned_store_ids, key=str)
        for membership in memberships:
            if membership.membership_type != "owner":
                await db.delete(membership)

        # Access requests are the user's own and mean nothing without them.
        # Decided ones go too; the decision itself survives in
        # store_access_audit_events, which nulls its request reference.
        await db.execute(delete(StoreAccessRequest).where(StoreAccessRequest.user_id == user.id))

        # Push tokens identify the user's phones. The de-identified row keeps a
        # sole owner's membership, so a token left here would keep receiving the
        # store's order notifications after the account is gone.
        await db.execute(delete(DevicePushToken).where(DevicePushToken.user_id == user.id))

        deleted_at = datetime.datetime.now(datetime.UTC)
        user.firebase_uid = f"deleted:{user.id}"
        user.phone_number = f"+deleted:{user.id}"
        user.display_name = DELETED_DISPLAY_NAME
        user.is_active = False

        resp = AccountDeletionResponse(
            deleted=True,
            deleted_at=deleted_at,
            retained_store_ids=retained_store_ids,
        )

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=resp.model_dump_json(),
            user_id=user.id,
        )
        await db.commit()

        # Only now, with the local records erased and no locks held: the Firebase
        # account still carries the phone number, so erasing the user is not
        # complete until it is gone. A failure here is logged for operators; the
        # caller cannot retry because their records no longer resolve to a token.
        try:
            user_admin.delete_user(firebase_uid)
        except AppException:
            logger.error(
                "Account %s was erased but Firebase account %s was not deleted",
                user.id,
                firebase_uid,
            )

        return resp

    @staticmethod
    async def _stores_with_other_members(
        db: AsyncSession,
        store_ids: list[uuid.UUID],
        user_id: uuid.UUID,
    ) -> list[dict[str, str]]:
        """Stores from `store_ids` that hold memberships other than `user_id`'s."""
        if not store_ids:
            return []

        stores_with_others = (
            await db.scalars(
                select(StoreMembership.store_id)
                .where(
                    StoreMembership.store_id.in_(store_ids),
                    StoreMembership.user_id != user_id,
                )
                .distinct()
            )
        ).all()
        if not stores_with_others:
            return []

        stores = (await db.scalars(select(Store).where(Store.id.in_(stores_with_others)))).all()
        return sorted(
            ({"store_id": str(store.id), "store_name": store.name} for store in stores),
            key=lambda entry: entry["store_name"],
        )

    @staticmethod
    async def _get_stores_summary(
        db: AsyncSession, user_id: uuid.UUID
    ) -> list[StoreMembershipSummary]:
        memberships = (
            await db.scalars(
                select(StoreMembership)
                .options(selectinload(StoreMembership.roles).selectinload(Role.permissions))
                .where(
                    StoreMembership.user_id == user_id,
                    StoreMembership.status == "active",
                )
                .order_by(StoreMembership.created_at.asc())
            )
        ).all()

        stores_summary: list[StoreMembershipSummary] = []
        for m in memberships:
            store = await db.get(Store, m.store_id)
            if not store:
                continue
            is_owner = m.membership_type == "owner"
            if is_owner:
                roles: list[str] = []
                permissions = sorted(ALL_PERMISSIONS)
            else:
                roles = sorted([r.code for r in m.roles])
                permissions = sorted({p.code for r in m.roles for p in r.permissions})

            stores_summary.append(
                StoreMembershipSummary(
                    store_id=store.id,
                    store_name=store.name,
                    store_type=store.store_type,
                    stock_policy=store.stock_policy,
                    is_owner=is_owner,
                    roles=roles,
                    permissions=permissions,
                    membership_status=m.status,
                    membership_version=m.version,
                    created_at=m.created_at,
                )
            )
        return stores_summary

    @staticmethod
    async def _get_pending_requests(
        db: AsyncSession, user_id: uuid.UUID
    ) -> list[PendingAccessRequestSummary]:
        requests = (
            await db.scalars(
                select(StoreAccessRequest)
                .options(selectinload(StoreAccessRequest.store))
                .where(
                    StoreAccessRequest.user_id == user_id,
                    StoreAccessRequest.status == "pending",
                )
                .order_by(StoreAccessRequest.requested_at.desc())
            )
        ).all()

        return [
            PendingAccessRequestSummary(
                id=r.id,
                store_name=r.store.name,
                status=r.status,
                version=r.version,
                requested_at=r.requested_at,
            )
            for r in requests
        ]
