"""AES-GCM envelopes bound to both the store and the credential UUID."""

import base64
import os
import uuid

from cryptography.exceptions import InvalidTag
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from src.shared.config import get_settings

from .models import WhatsAppCredential


def _key(version: str) -> bytes:
    try:
        key = base64.b64decode(
            get_settings().WHATSAPP_KEK_KEYS[version].get_secret_value(), validate=True
        )
        if len(key) == 32:
            return key
    except (KeyError, ValueError):
        pass
    raise ValueError("Invalid credential wrapping key")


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
    c.wrapped_data_key = _encrypt(_key(c.key_version), key, _aad(c))
    c.encrypted_payload = _encrypt(key, token.encode(), _aad(c))
    return c


def _unwrap(c: WhatsAppCredential) -> bytes:
    return _decrypt(_key(c.key_version), c.wrapped_data_key, _aad(c))


def open_token(c: WhatsAppCredential) -> str:
    return _decrypt(_unwrap(c), c.encrypted_payload, _aad(c)).decode()


def rewrap(c: WhatsAppCredential) -> None:
    version = get_settings().WHATSAPP_KEK_CURRENT
    c.wrapped_data_key = _encrypt(_key(version), _unwrap(c), _aad(c))
    c.key_version = version
