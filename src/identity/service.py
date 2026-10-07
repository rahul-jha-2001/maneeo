import uuid
from datetime import timedelta

from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from src.identity.models import DeviceSession, User
from src.identity.schemas import (
    LoginRequest,
    RefreshTokenResponse,
    RegisterRequest,
    SessionResponse,
    StoreResponse,
    TokenResponse,
    UserResponse,
)
from src.shared.config import get_settings
from src.shared.errors import ConflictException, NotFoundException, UnauthorizedException
from src.shared.models import utc_now
from src.shared.security import (
    create_access_token,
    generate_refresh_token,
    hash_password,
    hash_refresh_token,
    normalize_phone_number,
    verify_password,
)
from src.stores.models import Store, StoreMembership

settings = get_settings()


class IdentityService:
    @staticmethod
    async def register(db: AsyncSession, request: RegisterRequest) -> TokenResponse:
        normalized_phone = normalize_phone_number(request.phone_number)
        existing = await db.scalar(select(User).where(User.phone_number == normalized_phone))
        if existing:
            raise ConflictException(
                code="phone_already_registered",
                message="A user with this phone number is already registered",
            )

        user = User(
            phone_number=normalized_phone,
            password_hash=hash_password(request.password),
            is_active=True,
        )
        db.add(user)
        await db.flush()

        store = Store(
            name=request.store_name.strip(),
            currency_code="INR",
        )
        db.add(store)
        await db.flush()

        membership = StoreMembership(
            store_id=store.id,
            user_id=user.id,
            role="owner",
        )
        db.add(membership)

        raw_refresh = generate_refresh_token()
        session = DeviceSession(
            user_id=user.id,
            refresh_token_hash=hash_refresh_token(raw_refresh),
            expires_at=utc_now() + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS),
        )
        db.add(session)
        await db.commit()
        await db.refresh(user)
        await db.refresh(store)
        await db.refresh(session)

        access_token = create_access_token(str(user.id), str(session.id))
        return TokenResponse(
            access_token=access_token,
            refresh_token=raw_refresh,
            user=UserResponse(
                id=user.id,
                phone_number=user.phone_number,
                is_active=user.is_active,
                created_at=user.created_at,
            ),
            store=StoreResponse(
                id=store.id,
                name=store.name,
                currency_code=store.currency_code,
            ),
        )

    @staticmethod
    async def login(db: AsyncSession, request: LoginRequest) -> TokenResponse:
        normalized_phone = normalize_phone_number(request.phone_number)
        user = await db.scalar(select(User).where(User.phone_number == normalized_phone))
        if (
            not user
            or not user.is_active
            or not verify_password(request.password, user.password_hash)
        ):
            raise UnauthorizedException("Invalid phone number or password")

        membership = await db.scalar(
            select(StoreMembership).where(
                StoreMembership.user_id == user.id,
                StoreMembership.role == "owner",
            )
        )
        if not membership:
            raise UnauthorizedException("No active store found for user")

        store = await db.get(Store, membership.store_id)
        if not store:
            raise NotFoundException("Store not found")

        raw_refresh = generate_refresh_token()
        session = DeviceSession(
            user_id=user.id,
            refresh_token_hash=hash_refresh_token(raw_refresh),
            expires_at=utc_now() + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS),
        )
        db.add(session)
        await db.commit()
        await db.refresh(session)

        access_token = create_access_token(str(user.id), str(session.id))
        return TokenResponse(
            access_token=access_token,
            refresh_token=raw_refresh,
            user=UserResponse(
                id=user.id,
                phone_number=user.phone_number,
                is_active=user.is_active,
                created_at=user.created_at,
            ),
            store=StoreResponse(
                id=store.id,
                name=store.name,
                currency_code=store.currency_code,
            ),
        )

    @staticmethod
    async def refresh_token(db: AsyncSession, raw_refresh_token: str) -> RefreshTokenResponse:
        token_hash = hash_refresh_token(raw_refresh_token)
        session = await db.scalar(
            select(DeviceSession).where(DeviceSession.refresh_token_hash == token_hash)
        )
        if not session:
            raise UnauthorizedException("Invalid refresh token")

        now = utc_now()
        if session.revoked_at is not None:
            # Replay attack detected on rotated token:
            # revoke all sessions for this user
            await db.execute(
                update(DeviceSession)
                .where(DeviceSession.user_id == session.user_id)
                .values(revoked_at=now)
            )
            await db.commit()
            raise UnauthorizedException(
                "Refresh token was already used or revoked. All sessions revoked."
            )

        if session.expires_at < now:
            session.revoked_at = now
            await db.commit()
            raise UnauthorizedException("Refresh token has expired")

        # Mark current session as rotated
        session.revoked_at = now

        new_raw_refresh = generate_refresh_token()
        new_session = DeviceSession(
            user_id=session.user_id,
            refresh_token_hash=hash_refresh_token(new_raw_refresh),
            expires_at=now + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS),
            rotated_from_id=session.id,
        )
        db.add(new_session)
        await db.commit()
        await db.refresh(new_session)

        access_token = create_access_token(str(session.user_id), str(new_session.id))
        return RefreshTokenResponse(
            access_token=access_token,
            refresh_token=new_raw_refresh,
        )

    @staticmethod
    async def logout(db: AsyncSession, session_id: uuid.UUID) -> None:
        session = await db.get(DeviceSession, session_id)
        if session and session.revoked_at is None:
            session.revoked_at = utc_now()
            await db.commit()

    @staticmethod
    async def list_sessions(
        db: AsyncSession, user_id: uuid.UUID, current_session_id: uuid.UUID
    ) -> list[SessionResponse]:
        now = utc_now()
        stmt = (
            select(DeviceSession)
            .where(
                DeviceSession.user_id == user_id,
                DeviceSession.revoked_at.is_(None),
                DeviceSession.expires_at > now,
            )
            .order_by(DeviceSession.created_at.desc())
        )
        results = (await db.scalars(stmt)).all()
        return [
            SessionResponse(
                id=s.id,
                created_at=s.created_at,
                expires_at=s.expires_at,
                is_current=(s.id == current_session_id),
            )
            for s in results
        ]

    @staticmethod
    async def revoke_session(
        db: AsyncSession, user_id: uuid.UUID, session_id_to_revoke: uuid.UUID
    ) -> None:
        session = await db.get(DeviceSession, session_id_to_revoke)
        if not session or session.user_id != user_id:
            raise NotFoundException("Session not found")
        if session.revoked_at is None:
            session.revoked_at = utc_now()
            await db.commit()

    @staticmethod
    async def revoke_all_other_sessions(
        db: AsyncSession, user_id: uuid.UUID, current_session_id: uuid.UUID
    ) -> None:
        now = utc_now()
        await db.execute(
            update(DeviceSession)
            .where(
                DeviceSession.user_id == user_id,
                DeviceSession.id != current_session_id,
                DeviceSession.revoked_at.is_(None),
            )
            .values(revoked_at=now)
        )
        await db.commit()
