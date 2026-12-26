import datetime
import uuid

from sqlalchemy import delete, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.identity.dependencies import AuthenticatedUser
from src.shared.errors import (
    AccessRequestDecidedException,
    AccessRequestPendingException,
    AlreadyStoreMemberException,
    InvalidJoinCodeException,
    InvalidRoleException,
    NotFoundException,
    OwnerMembershipImmutableException,
    RoleRequiredException,
    StoreNotFoundException,
    ValidationException,
    VersionConflictException,
)
from src.shared.idempotency import ScopedIdempotency
from src.shared.models import utc_now
from src.shared.observability.tracing import traced
from src.shared.request_hash import canonical_request_hash
from src.stores.dependencies import ALL_PERMISSIONS, TenantContext
from src.stores.join_code import generate_join_code, is_valid_join_code, normalize_join_code
from src.stores.models import (
    MembershipRole,
    Role,
    Store,
    StoreAccessAuditEvent,
    StoreAccessRequest,
    StoreMembership,
)
from src.stores.schemas import (
    ApproveAccessRequest,
    JoinCodeResponse,
    MembershipDetailResponse,
    MembershipUpdateRequest,
    StoreAccessRequestAdminResponse,
    StoreAccessRequestCreate,
    StoreAccessRequestMineResponse,
    StoreAccessRequestResponse,
    StoreCreateRequest,
    StoreCreateResponse,
    StoreDetailResponse,
    UpdateStockPolicyRequest,
)

PREDEFINED_STAFF_ROLES = frozenset({"inventory", "cashier"})


class StoreService:
    @staticmethod
    @traced("StoreService.create_store")
    async def create_store(
        db: AsyncSession,
        auth_user: AuthenticatedUser,
        request: StoreCreateRequest,
        idempotency_key: uuid.UUID,
    ) -> StoreCreateResponse:
        name = request.name.strip()
        if not name or len(name) > 255:
            raise ValidationException("Store name must be between 1 and 255 characters")

        request_hash = canonical_request_hash(
            path_params={},
            body=request.model_dump(mode="json"),
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="user",
            scope_id=str(auth_user.id),
            http_method="POST",
            route_template="/api/v1/stores",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return StoreCreateResponse.model_validate_json(claim.response_body)

        # Generate unique join code with atomic insert retry on collision
        now = datetime.datetime.now(datetime.UTC)
        created_store_id: uuid.UUID | None = None
        join_code = ""
        for _ in range(10):
            candidate = generate_join_code()
            candidate_id = uuid.uuid4()
            stmt = (
                insert(Store)
                .values(
                    id=candidate_id,
                    name=name,
                    currency_code="INR",
                    store_type=request.store_type,
                    join_code=candidate,
                    created_at=now,
                    updated_at=now,
                )
                .on_conflict_do_nothing(index_elements=[Store.join_code])
                .returning(Store.id)
            )
            inserted_id = await db.scalar(stmt)
            if inserted_id is not None:
                created_store_id = inserted_id
                join_code = candidate
                break

        if created_store_id is None:
            raise ValidationException("Could not generate a unique join code, please retry")

        membership = StoreMembership(
            id=uuid.uuid4(),
            store_id=created_store_id,
            user_id=auth_user.id,
            membership_type="owner",
            status="active",
            version=1,
        )
        db.add(membership)
        await db.flush()

        resp = StoreCreateResponse(
            id=created_store_id,
            name=name,
            currency_code="INR",
            store_type=request.store_type,
            join_code=join_code,
            created_at=now,
        )

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=201,
            response_body=resp.model_dump_json(),
            user_id=auth_user.id,
            store_id=created_store_id,
        )
        await db.commit()
        return resp

    @staticmethod
    async def create_access_request(
        db: AsyncSession,
        auth_user: AuthenticatedUser,
        request: StoreAccessRequestCreate,
        idempotency_key: uuid.UUID,
        request_id: str,
    ) -> StoreAccessRequestResponse:
        raw_code = request.join_code
        if not is_valid_join_code(raw_code):
            raise InvalidJoinCodeException()

        normalized = normalize_join_code(raw_code)
        store = await db.scalar(select(Store).where(Store.join_code == normalized))
        if not store:
            raise InvalidJoinCodeException()

        request_hash = canonical_request_hash(
            path_params={},
            body={"join_code": normalized},
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_join",
            scope_id=f"{auth_user.id}:{store.id}",
            http_method="POST",
            route_template="/api/v1/store-access-requests",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return StoreAccessRequestResponse.model_validate_json(claim.response_body)

        # Check if user is already a member
        existing_membership = await db.scalar(
            select(StoreMembership).where(
                StoreMembership.store_id == store.id,
                StoreMembership.user_id == auth_user.id,
            )
        )
        if existing_membership:
            raise AlreadyStoreMemberException()

        # Check if pending request exists
        existing_pending = await db.scalar(
            select(StoreAccessRequest).where(
                StoreAccessRequest.store_id == store.id,
                StoreAccessRequest.user_id == auth_user.id,
                StoreAccessRequest.status == "pending",
            )
        )
        if existing_pending:
            raise AccessRequestPendingException()

        now = datetime.datetime.now(datetime.UTC)
        req = StoreAccessRequest(
            id=uuid.uuid4(),
            store_id=store.id,
            user_id=auth_user.id,
            status="pending",
            version=1,
            requested_at=now,
        )
        db.add(req)
        await db.flush()

        audit = StoreAccessAuditEvent(
            id=uuid.uuid4(),
            store_id=store.id,
            actor_user_id=auth_user.id,
            target_user_id=auth_user.id,
            access_request_id=req.id,
            action="access_requested",
            before_state=None,
            after_state={"status": "pending", "request_id": str(req.id)},
            request_id=request_id,
            created_at=now,
        )
        db.add(audit)
        await db.flush()

        resp = StoreAccessRequestResponse(
            id=req.id,
            store_name=store.name,
            status=req.status,
            version=req.version,
            requested_at=req.requested_at,
        )

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=201,
            response_body=resp.model_dump_json(),
            user_id=auth_user.id,
            store_id=store.id,
        )
        await db.commit()
        return resp

    @staticmethod
    async def list_my_access_requests(
        db: AsyncSession,
        auth_user: AuthenticatedUser,
    ) -> list[StoreAccessRequestMineResponse]:
        requests = (
            await db.scalars(
                select(StoreAccessRequest)
                .options(selectinload(StoreAccessRequest.store))
                .where(StoreAccessRequest.user_id == auth_user.id)
                .order_by(StoreAccessRequest.requested_at.desc())
            )
        ).all()

        return [
            StoreAccessRequestMineResponse(
                id=r.id,
                store_name=r.store.name,
                status=r.status,
                version=r.version,
                requested_at=r.requested_at,
                decided_at=r.decided_at,
            )
            for r in requests
        ]

    @staticmethod
    async def get_join_code(
        tenant: TenantContext,
    ) -> JoinCodeResponse:
        return JoinCodeResponse(join_code=tenant.store.join_code)

    @staticmethod
    async def list_access_requests(
        db: AsyncSession,
        tenant: TenantContext,
        status_filter: str | None,
    ) -> list[StoreAccessRequestAdminResponse]:
        stmt = (
            select(StoreAccessRequest)
            .options(selectinload(StoreAccessRequest.user))
            .where(StoreAccessRequest.store_id == tenant.store_id)
        )
        if status_filter:
            stmt = stmt.where(StoreAccessRequest.status == status_filter)
        stmt = stmt.order_by(StoreAccessRequest.requested_at.desc())

        requests = (await db.scalars(stmt)).all()
        return [
            StoreAccessRequestAdminResponse(
                id=r.id,
                user_id=r.user_id,
                display_name=r.user.display_name,
                phone_number=r.user.phone_number,
                status=r.status,
                version=r.version,
                requested_at=r.requested_at,
                decided_at=r.decided_at,
            )
            for r in requests
        ]

    @staticmethod
    @traced("StoreService.approve_access_request")
    async def approve_access_request(
        db: AsyncSession,
        tenant: TenantContext,
        request_id: uuid.UUID,
        payload: ApproveAccessRequest,
        expected_version: int,
        idempotency_key: uuid.UUID,
        request_id_header: str,
    ) -> StoreAccessRequestAdminResponse:
        role_codes = set(payload.role_codes)
        if not role_codes:
            raise RoleRequiredException()
        if not role_codes.issubset(PREDEFINED_STAFF_ROLES):
            raise InvalidRoleException()

        request_hash = canonical_request_hash(
            path_params={"request_id": str(request_id)},
            body=payload.model_dump(mode="json"),
            preconditions={"if_match": expected_version},
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store",
            scope_id=str(tenant.store_id),
            http_method="POST",
            route_template="/api/v1/stores/current/access-requests/{request_id}/approve",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return StoreAccessRequestAdminResponse.model_validate_json(claim.response_body)

        req = await db.scalar(
            select(StoreAccessRequest)
            .options(selectinload(StoreAccessRequest.user))
            .where(
                StoreAccessRequest.id == request_id,
                StoreAccessRequest.store_id == tenant.store_id,
            )
            .with_for_update()
        )
        if not req:
            raise NotFoundException("Access request not found")

        if req.status != "pending":
            raise AccessRequestDecidedException()

        if req.version != expected_version:
            raise VersionConflictException()

        # Check existing membership
        existing_mem = await db.scalar(
            select(StoreMembership).where(
                StoreMembership.store_id == tenant.store_id,
                StoreMembership.user_id == req.user_id,
            )
        )
        if existing_mem:
            raise AlreadyStoreMemberException()

        now = datetime.datetime.now(datetime.UTC)
        membership = StoreMembership(
            id=uuid.uuid4(),
            store_id=tenant.store_id,
            user_id=req.user_id,
            membership_type="staff",
            status="active",
            version=1,
            approved_by_user_id=tenant.user_id,
            approved_at=now,
        )
        db.add(membership)
        await db.flush()

        # Assign roles
        roles = (await db.scalars(select(Role).where(Role.code.in_(role_codes)))).all()
        for r in roles:
            db.add(
                MembershipRole(
                    membership_id=membership.id,
                    role_id=r.id,
                    assigned_by_user_id=tenant.user_id,
                    assigned_at=now,
                )
            )
        await db.flush()

        req.status = "approved"
        req.decided_at = now
        req.decided_by_user_id = tenant.user_id
        req.version += 1

        audit = StoreAccessAuditEvent(
            id=uuid.uuid4(),
            store_id=tenant.store_id,
            actor_user_id=tenant.user_id,
            target_user_id=req.user_id,
            membership_id=membership.id,
            access_request_id=req.id,
            action="access_approved",
            before_state={"status": "pending"},
            after_state={
                "status": "approved",
                "roles": sorted(role_codes),
                "membership_id": str(membership.id),
            },
            request_id=request_id_header,
            created_at=now,
        )
        db.add(audit)
        await db.flush()

        resp = StoreAccessRequestAdminResponse(
            id=req.id,
            user_id=req.user_id,
            display_name=req.user.display_name,
            phone_number=req.user.phone_number,
            status=req.status,
            version=req.version,
            requested_at=req.requested_at,
            decided_at=req.decided_at,
        )

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=resp.model_dump_json(),
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        await db.commit()
        return resp

    @staticmethod
    async def reject_access_request(
        db: AsyncSession,
        tenant: TenantContext,
        request_id: uuid.UUID,
        expected_version: int,
        idempotency_key: uuid.UUID,
        request_id_header: str,
    ) -> StoreAccessRequestAdminResponse:
        request_hash = canonical_request_hash(
            path_params={"request_id": str(request_id)},
            body={},
            preconditions={"if_match": expected_version},
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store",
            scope_id=str(tenant.store_id),
            http_method="POST",
            route_template="/api/v1/stores/current/access-requests/{request_id}/reject",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return StoreAccessRequestAdminResponse.model_validate_json(claim.response_body)

        req = await db.scalar(
            select(StoreAccessRequest)
            .options(selectinload(StoreAccessRequest.user))
            .where(
                StoreAccessRequest.id == request_id,
                StoreAccessRequest.store_id == tenant.store_id,
            )
            .with_for_update()
        )
        if not req:
            raise NotFoundException("Access request not found")

        if req.status != "pending":
            raise AccessRequestDecidedException()

        if req.version != expected_version:
            raise VersionConflictException()

        now = datetime.datetime.now(datetime.UTC)
        req.status = "rejected"
        req.decided_at = now
        req.decided_by_user_id = tenant.user_id
        req.version += 1

        audit = StoreAccessAuditEvent(
            id=uuid.uuid4(),
            store_id=tenant.store_id,
            actor_user_id=tenant.user_id,
            target_user_id=req.user_id,
            access_request_id=req.id,
            action="access_rejected",
            before_state={"status": "pending"},
            after_state={"status": "rejected"},
            request_id=request_id_header,
            created_at=now,
        )
        db.add(audit)
        await db.flush()

        resp = StoreAccessRequestAdminResponse(
            id=req.id,
            user_id=req.user_id,
            display_name=req.user.display_name,
            phone_number=req.user.phone_number,
            status=req.status,
            version=req.version,
            requested_at=req.requested_at,
            decided_at=req.decided_at,
        )

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=resp.model_dump_json(),
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        await db.commit()
        return resp

    @staticmethod
    async def list_memberships(
        db: AsyncSession,
        tenant: TenantContext,
    ) -> list[MembershipDetailResponse]:
        memberships = (
            await db.scalars(
                select(StoreMembership)
                .options(
                    selectinload(StoreMembership.user),
                    selectinload(StoreMembership.roles).selectinload(Role.permissions),
                )
                .where(StoreMembership.store_id == tenant.store_id)
                .order_by(StoreMembership.created_at.asc())
            )
        ).all()

        results: list[MembershipDetailResponse] = []
        for m in memberships:
            is_owner = m.membership_type == "owner"
            if is_owner:
                roles = []
                permissions = sorted(ALL_PERMISSIONS)
            else:
                roles = sorted([r.code for r in m.roles])
                permissions = sorted({p.code for r in m.roles for p in r.permissions})

            results.append(
                MembershipDetailResponse(
                    id=m.id,
                    user_id=m.user_id,
                    display_name=m.user.display_name,
                    phone_number=m.user.phone_number,
                    membership_type=m.membership_type,
                    status=m.status,
                    version=m.version,
                    roles=roles,
                    permissions=permissions,
                    approved_by_user_id=m.approved_by_user_id,
                    approved_at=m.approved_at,
                    created_at=m.created_at,
                    updated_at=m.updated_at,
                )
            )
        return results

    @staticmethod
    async def update_membership(
        db: AsyncSession,
        tenant: TenantContext,
        membership_id: uuid.UUID,
        payload: MembershipUpdateRequest,
        expected_version: int,
        idempotency_key: uuid.UUID,
        request_id_header: str,
    ) -> MembershipDetailResponse:
        request_hash = canonical_request_hash(
            path_params={"membership_id": str(membership_id)},
            body=payload.model_dump(mode="json"),
            preconditions={"if_match": expected_version},
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store",
            scope_id=str(tenant.store_id),
            http_method="PATCH",
            route_template="/api/v1/stores/current/memberships/{membership_id}",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return MembershipDetailResponse.model_validate_json(claim.response_body)

        m = await db.scalar(
            select(StoreMembership)
            .options(
                selectinload(StoreMembership.user),
                selectinload(StoreMembership.roles).selectinload(Role.permissions),
            )
            .where(
                StoreMembership.id == membership_id,
                StoreMembership.store_id == tenant.store_id,
            )
            .with_for_update()
        )
        if not m:
            raise NotFoundException("Membership not found")

        if m.membership_type == "owner":
            raise OwnerMembershipImmutableException()

        if m.version != expected_version:
            raise VersionConflictException()

        now = datetime.datetime.now(datetime.UTC)
        before_state = {
            "status": m.status,
            "roles": sorted([r.code for r in m.roles]),
            "version": m.version,
        }

        # Status update
        status_action = None
        if payload.status is not None and payload.status != m.status:
            m.status = payload.status
            status_action = (
                "membership_suspended" if m.status == "suspended" else "membership_reactivated"
            )

        # Role replacement
        roles_action = None
        if payload.role_codes is not None:
            new_role_codes = set(payload.role_codes)
            if not new_role_codes and m.status == "active":
                raise RoleRequiredException()
            if not new_role_codes.issubset(PREDEFINED_STAFF_ROLES):
                raise InvalidRoleException()

            await db.execute(delete(MembershipRole).where(MembershipRole.membership_id == m.id))
            if new_role_codes:
                roles = (await db.scalars(select(Role).where(Role.code.in_(new_role_codes)))).all()
                for r in roles:
                    db.add(
                        MembershipRole(
                            membership_id=m.id,
                            role_id=r.id,
                            assigned_by_user_id=tenant.user_id,
                            assigned_at=now,
                        )
                    )
            roles_action = "roles_replaced"
            await db.flush()
        else:
            # If changing to active without specifying role_codes, verify it already has roles
            if m.status == "active" and not m.roles:
                raise RoleRequiredException()

        m.version += 1
        await db.flush()

        # Reload roles for updated representation
        await db.refresh(m, ["roles"])
        m_roles = (
            await db.scalars(
                select(Role)
                .join(MembershipRole, Role.id == MembershipRole.role_id)
                .where(MembershipRole.membership_id == m.id)
                .options(selectinload(Role.permissions))
            )
        ).all()

        current_role_codes = sorted([r.code for r in m_roles])
        current_permissions = sorted({p.code for r in m_roles for p in r.permissions})

        after_state = {
            "status": m.status,
            "roles": current_role_codes,
            "version": m.version,
        }

        action = status_action or roles_action or "roles_replaced"
        audit = StoreAccessAuditEvent(
            id=uuid.uuid4(),
            store_id=tenant.store_id,
            actor_user_id=tenant.user_id,
            target_user_id=m.user_id,
            membership_id=m.id,
            action=action,
            before_state=before_state,
            after_state=after_state,
            request_id=request_id_header,
            created_at=now,
        )
        db.add(audit)
        await db.flush()

        resp = MembershipDetailResponse(
            id=m.id,
            user_id=m.user_id,
            display_name=m.user.display_name,
            phone_number=m.user.phone_number,
            membership_type=m.membership_type,
            status=m.status,
            version=m.version,
            roles=current_role_codes,
            permissions=current_permissions,
            approved_by_user_id=m.approved_by_user_id,
            approved_at=m.approved_at,
            created_at=m.created_at,
            updated_at=m.updated_at,
        )

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=resp.model_dump_json(),
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        await db.commit()
        return resp

    @staticmethod
    @traced("StoreService.update_stock_policy")
    async def update_stock_policy(
        db: AsyncSession,
        tenant: TenantContext,
        request: UpdateStockPolicyRequest,
        idempotency_key: uuid.UUID,
    ) -> StoreDetailResponse:
        request_hash = canonical_request_hash(
            path_params={},
            body=request.model_dump(mode="json"),
        )

        claim = await ScopedIdempotency.claim(
            db=db,
            scope_type="store_user",
            scope_id=f"{tenant.store_id}:{tenant.user_id}",
            http_method="PUT",
            route_template="/api/v1/stores/current/stock-policy",
            idempotency_key=idempotency_key,
            request_hash=request_hash,
            user_id=tenant.user_id,
            store_id=tenant.store_id,
        )
        if not claim.is_owner:
            assert claim.response_body is not None
            return StoreDetailResponse.model_validate_json(claim.response_body)

        store = await db.scalar(
            select(Store)
            .where(Store.id == tenant.store_id)
            .with_for_update(key_share=True)
            .execution_options(populate_existing=True)
        )
        if store is None:
            raise StoreNotFoundException("Store not found")

        store.stock_policy = request.stock_policy
        store.updated_at = utc_now()
        await db.flush()

        resp = StoreDetailResponse(
            id=store.id,
            name=store.name,
            currency_code=store.currency_code,
            store_type=store.store_type,
            stock_policy=store.stock_policy,
            created_at=store.created_at,
        )

        await ScopedIdempotency.complete(
            db=db,
            claim=claim,
            response_code=200,
            response_body=resp.model_dump_json(),
        )
        await db.commit()
        return resp
