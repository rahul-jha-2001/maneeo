import hashlib
import re
import secrets
from datetime import UTC, datetime, timedelta
from typing import Any

import jwt
from pwdlib import PasswordHash

from src.shared.config import get_settings
from src.shared.errors import UnauthorizedException, ValidationException

settings = get_settings()
pwd_hash = PasswordHash.recommended()


def normalize_phone_number(phone: str) -> str:
    cleaned = re.sub(r"[\s\-\(\)]", "", phone.strip())
    if not cleaned:
        raise ValidationException("Phone number cannot be blank")
    if not cleaned.startswith("+"):
        if len(cleaned) == 10 and cleaned.isdigit():
            cleaned = "+91" + cleaned
        else:
            raise ValidationException(
                "Phone number must include country code in E.164 format (e.g. +91...)"
            )
    if not re.match(r"^\+[1-9]\d{7,14}$", cleaned):
        raise ValidationException("Invalid phone number format. Must be valid E.164 format")
    return cleaned


def hash_password(password: str) -> str:
    if len(password) < 10:
        raise ValidationException("Password must be at least 10 characters long")
    return pwd_hash.hash(password)


def verify_password(plain_password: str, hashed_password: str) -> bool:
    return pwd_hash.verify(plain_password, hashed_password)


def create_access_token(user_id: str, session_id: str) -> str:
    now = datetime.now(UTC)
    expire = now + timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)
    payload: dict[str, Any] = {
        "sub": user_id,
        "sid": session_id,
        "iat": int(now.timestamp()),
        "exp": int(expire.timestamp()),
    }
    return jwt.encode(payload, settings.JWT_SECRET_KEY, algorithm=settings.JWT_ALGORITHM)


def decode_access_token(token: str) -> dict[str, Any]:
    try:
        payload = jwt.decode(
            token,
            settings.JWT_SECRET_KEY,
            algorithms=[settings.JWT_ALGORITHM],
        )
        return payload
    except jwt.ExpiredSignatureError:
        raise UnauthorizedException("Access token has expired") from None
    except jwt.InvalidTokenError:
        raise UnauthorizedException("Invalid access token") from None


def generate_refresh_token() -> str:
    return secrets.token_urlsafe(48)


def hash_refresh_token(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()
