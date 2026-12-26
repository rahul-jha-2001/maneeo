import uuid

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from src.payments.models import StorePaymentProfile
from src.payments.schemas import PaymentProfileResponse, UpdatePaymentProfileRequest
from src.shared.errors import VersionConflictException
from src.shared.idempotency import ScopedIdempotency
from src.shared.models import utc_now
from src.shared.request_hash import canonical_request_hash
from src.stores.dependencies import TenantContext
from src.stores.models import Store


class PaymentProfileService:
    @staticmethod
    async def get_profile(
        db: AsyncSession,
        tenant: TenantContext,
    ) -> PaymentProfileResponse:
        profile = await db.scalar(
            select(StorePaymentProfile).where(
                StorePaymentProfile.store_id == tenant.store_id,
            )
        )
        if not profile:
            return PaymentProfileResponse(upi_vpa=None, upi_payee_name=None, version=0)
        return PaymentProfileResponse(
            upi_vpa=profile.upi_vpa,
            upi_payee_name=profile.upi_payee_name,
            version=profile.version,
        )

    @staticmethod
    async def update_profile(
        db: AsyncSession,
        tenant: TenantContext,
        request: UpdatePaymentProfileRequest,
        expected_version: int,
        idempotency_key: uuid.UUID,
    ) -> PaymentProfileResponse:
        request_hash = canonical_request_hash(
            path_params={},
            body=request.model_dump(mode="json"),
            preconditions={"if_match": expected_version},
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="PUT",
            route_template="/api/v1/store-payment-profile",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return PaymentProfileResponse.model_validate_json(claim.response_body)

        # When creating the first profile (version 0), lock the store row so two
        # version-0 writes cannot create competing rows. NO KEY UPDATE: plain FOR UPDATE
        # conflicts with the key-share lock the idempotency insert above took, and two
        # first saves deadlocked.
        if expected_version == 0:
            await db.scalar(
                select(Store).where(Store.id == tenant.store_id).with_for_update(key_share=True)
            )

        profile = await db.scalar(
            select(StorePaymentProfile)
            .where(StorePaymentProfile.store_id == tenant.store_id)
            .with_for_update()
        )

        if not profile:
            if expected_version != 0:
                raise VersionConflictException(
                    message="Resource version conflict",
                    details={"current_version": 0},
                )
            profile = StorePaymentProfile(
                store_id=tenant.store_id,
                upi_vpa=request.upi_vpa,
                upi_payee_name=request.upi_payee_name,
                version=1,
            )
            db.add(profile)
        else:
            if profile.version != expected_version:
                raise VersionConflictException(
                    message="Resource version conflict",
                    details={"current_version": profile.version},
                )
            profile.upi_vpa = request.upi_vpa
            profile.upi_payee_name = request.upi_payee_name
            profile.version += 1
            profile.updated_at = utc_now()

        await db.flush()

        response = PaymentProfileResponse(
            upi_vpa=profile.upi_vpa,
            upi_payee_name=profile.upi_payee_name,
            version=profile.version,
        )

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=response.model_dump_json(),
        )
        await db.commit()
        return response
