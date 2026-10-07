import pytest

from src.identity.firebase import DecodedFirebaseToken, FakeFirebaseTokenVerifier
from src.shared.errors import (
    InvalidAuthTokenException,
)


def test_fake_firebase_token_verifier_valid_token() -> None:
    verifier = FakeFirebaseTokenVerifier()
    decoded = verifier.verify_token("fake-token:my-uid:+919876543210")
    assert isinstance(decoded, DecodedFirebaseToken)
    assert decoded.uid == "my-uid"
    assert decoded.phone_number == "+919876543210"


def test_fake_firebase_token_verifier_invalid_token() -> None:
    verifier = FakeFirebaseTokenVerifier()
    with pytest.raises(InvalidAuthTokenException) as exc_info:
        verifier.verify_token("invalid-token-string")
    assert exc_info.value.code == "invalid_auth_token"


def test_fake_firebase_token_verifier_empty_token() -> None:
    verifier = FakeFirebaseTokenVerifier()
    with pytest.raises(InvalidAuthTokenException):
        verifier.verify_token("")
