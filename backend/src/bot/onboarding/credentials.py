"""AES-GCM envelopes bound to both the store and the credential UUID."""

import base64
import os
import uuid

from cryptography.exceptions import InvalidTag
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from src.shared.config import Settings, get_settings

from .models import WhatsAppCredential


def _key(version: str, settings: Settings) -> bytes:
    try:
        key = base64.b64decode(
            settings.WHATSAPP_KEK_KEYS[version].get_secret_value(), validate=True
        )
        if len(key) == 32:
            return key
    except (KeyError, ValueError):
        pass
    raise ValueError("Invalid WhatsApp credential wrapping key")


def validate_signup_config(settings: Settings) -> None:
    """Check the same key used by seal before accepting a single-use code."""
    if not settings.META_APP_ID.strip() or not settings.META_ES_CONFIG_ID.strip():
        raise ValueError("WhatsApp requires META_APP_ID and META_ES_CONFIG_ID")
    if not settings.WHATSAPP_KEK_CURRENT.strip():
        raise ValueError("WhatsApp requires WHATSAPP_KEK_CURRENT")
    _key(settings.WHATSAPP_KEK_CURRENT, settings)


def _encrypt(key: bytes, data: bytes, aad: bytes) -> bytes:
    nonce = os.urandom(12)
    return nonce + AESGCM(key).encrypt(nonce, data, aad)


def _decrypt(key: bytes, data: bytes, aad: bytes) -> bytes:
    try:
        return AESGCM(key).decrypt(data[:12], data[12:], aad)
    except (ValueError, InvalidTag):
        pass
    raise ValueError("Invalid credential envelope")


def _aad(c: WhatsAppCredential) -> bytes:
    return c.store_id.bytes + c.id.bytes


def seal(store_id: uuid.UUID, token: str) -> WhatsAppCredential:
    c = WhatsAppCredential(
        id=uuid.uuid4(), store_id=store_id, key_version=get_settings().WHATSAPP_KEK_CURRENT
    )
    key = AESGCM.generate_key(bit_length=256)
    c.wrapped_data_key = _encrypt(_key(c.key_version, get_settings()), key, _aad(c))
    c.encrypted_payload = _encrypt(key, token.encode(), _aad(c))
    return c


def _unwrap(c: WhatsAppCredential) -> bytes:
    return _decrypt(_key(c.key_version, get_settings()), c.wrapped_data_key, _aad(c))


def open_token(c: WhatsAppCredential) -> str:
    return _decrypt(_unwrap(c), c.encrypted_payload, _aad(c)).decode()


def rewrap(c: WhatsAppCredential) -> None:
    version = get_settings().WHATSAPP_KEK_CURRENT
    c.wrapped_data_key = _encrypt(_key(version, get_settings()), _unwrap(c), _aad(c))
    c.key_version = version
