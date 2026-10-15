import uuid

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.identity.dependencies import AuthenticatedUser
from src.identity.firebase import DecodedFirebaseToken
from src.identity.models import User
from src.identity.schemas import (
    BootstrapRequest,
    BootstrapResponse,
    MeResponse,
    PendingAccessRequestSummary,
    StoreMembershipSummary,
    UserProfileResponse,
)
from src.shared.errors import (
    DisplayNameRequiredException,
    NotFoundException,
    PhoneNumberConflictException,
    ValidationException,
)
from src.shared.idempotency import ScopedIdempotency
from src.shared.request_hash import canonical_request_hash
from src.shared.transaction_locks import acquire_text_advisory_locks
from src.stores.dependencies import ALL_PERMISSIONS
from src.stores.models import Role, Store, StoreAccessRequest, StoreMembership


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

            stores_summary = await IdentityService._get_stores_summary(db, user.id)
            pending_requests = await IdentityService._get_pending_requests(db, user.id)

            resp = BootstrapResponse(
                user=UserProfileResponse.model_validate(user),
                stores=stores_summary,
                pending_access_requests=pending_requests,
                is_new_user=False,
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

        # No store created on bootstrap for new user
        resp = BootstrapResponse(
            user=UserProfileResponse.model_validate(new_user),
            stores=[],
            pending_access_requests=[],
            is_new_user=True,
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
