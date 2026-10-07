import uuid

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.dependencies import AuthenticatedUser
from src.identity.firebase import DecodedFirebaseToken
from src.identity.models import User
from src.identity.schemas import (
    BootstrapRequest,
    BootstrapResponse,
    MeResponse,
    StoreMembershipSummary,
    UserProfileResponse,
)
from src.shared.errors import (
    NotFoundException,
    PhoneNumberConflictException,
    ValidationException,
)
from src.shared.idempotency import ScopedIdempotency, canonical_hash
from src.stores.models import Store, StoreMembership


class IdentityService:
    @staticmethod
    async def bootstrap(
        db: AsyncSession,
        token_data: DecodedFirebaseToken,
        request: BootstrapRequest,
        idempotency_key: uuid.UUID,
    ) -> BootstrapResponse:
        normalized_name = request.store_name.strip() if request.store_name else None
        request_hash = canonical_hash({"store_name": normalized_name})

        # Check scoped idempotency
        cached_body = await ScopedIdempotency.check(
            db=db,
            scope_type="firebase_user",
            scope_id=token_data.uid,
            http_method="POST",
            route_template="/api/v1/auth/bootstrap",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
        )
        if cached_body is not None:
            return BootstrapResponse.model_validate_json(cached_body)

        # Check if user already exists
        user = await db.scalar(
            select(User).where(User.firebase_uid == token_data.uid).with_for_update()
        )

        if user:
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

            # Load existing memberships
            memberships = (
                await db.scalars(
                    select(StoreMembership)
                    .where(StoreMembership.user_id == user.id)
                    .order_by(StoreMembership.created_at.asc())
                )
            ).all()

            stores_summary: list[StoreMembershipSummary] = []
            for m in memberships:
                store = await db.get(Store, m.store_id)
                if store:
                    stores_summary.append(
                        StoreMembershipSummary(
                            store_id=store.id,
                            store_name=store.name,
                            role=m.role,
                            created_at=m.created_at,
                        )
                    )

            resp = BootstrapResponse(
                user=UserProfileResponse.model_validate(user),
                stores=stores_summary,
                is_new_user=False,
            )

            ScopedIdempotency.record(
                db=db,
                scope_type="firebase_user",
                scope_id=token_data.uid,
                http_method="POST",
                route_template="/api/v1/auth/bootstrap",
                idempotency_key=idempotency_key,
                request_hash=request_hash,
                response_code=200,
                response_body=resp.model_dump_json(),
                user_id=user.id,
            )
            await db.commit()
            return resp

        # New user flow
        if not normalized_name:
            raise ValidationException("store_name is required for initial store creation")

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
            is_active=True,
        )
        db.add(new_user)
        await db.flush()

        new_store = Store(
            id=uuid.uuid4(),
            name=normalized_name,
            currency_code="INR",
        )
        db.add(new_store)
        await db.flush()

        membership = StoreMembership(
            store_id=new_store.id,
            user_id=new_user.id,
            role="owner",
        )
        db.add(membership)
        await db.flush()

        resp = BootstrapResponse(
            user=UserProfileResponse.model_validate(new_user),
            stores=[
                StoreMembershipSummary(
                    store_id=new_store.id,
                    store_name=new_store.name,
                    role="owner",
                    created_at=membership.created_at,
                )
            ],
            is_new_user=True,
        )

        ScopedIdempotency.record(
            db=db,
            scope_type="firebase_user",
            scope_id=token_data.uid,
            http_method="POST",
            route_template="/api/v1/auth/bootstrap",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            response_code=200,
            response_body=resp.model_dump_json(),
            user_id=new_user.id,
            store_id=new_store.id,
        )
        await db.commit()
        return resp

    @staticmethod
    async def get_me(
        db: AsyncSession,
        auth_user: AuthenticatedUser,
    ) -> MeResponse:
        user = await db.get(User, auth_user.id)
        if not user:
            raise NotFoundException("User not found")

        memberships = (
            await db.scalars(
                select(StoreMembership)
                .where(StoreMembership.user_id == user.id)
                .order_by(StoreMembership.created_at.asc())
            )
        ).all()

        stores_summary: list[StoreMembershipSummary] = []
        for m in memberships:
            store = await db.get(Store, m.store_id)
            if store:
                stores_summary.append(
                    StoreMembershipSummary(
                        store_id=store.id,
                        store_name=store.name,
                        role=m.role,
                        created_at=m.created_at,
                    )
                )

        return MeResponse(
            user=UserProfileResponse.model_validate(user),
            stores=stores_summary,
        )
