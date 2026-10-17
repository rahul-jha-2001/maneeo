from src.shared.observability.redaction import redact, redaction_processor


def test_redact_masks_nested_and_case_insensitive_keys() -> None:
    value = {
        "User": {"Phone_Number": "+919876543210", "name": "Asha"},
        "items": [{"token": "abc"}, {"qty": 2}],
        "Authorization": "Bearer secret",
    }

    result = redact(value)

    assert result == {
        "User": {"Phone_Number": "***", "name": "Asha"},
        "items": [{"token": "***"}, {"qty": 2}],
        "Authorization": "***",
    }


def test_redact_masks_every_listed_key() -> None:
    keys = [
        "authorization",
        "token",
        "id_token",
        "password",
        "phone_number",
        "upi_vpa",
        "upi_reference",
        "join_code",
        "firebase_uid",
    ]
    assert redact(dict.fromkeys(keys, "x")) == dict.fromkeys(keys, "***")


def test_redact_shortens_idempotency_key_to_last_six() -> None:
    assert redact({"idempotency_key": "123e4567-e89b-12d3-a456-426614174000"}) == {
        "idempotency_key": "…174000"
    }


def test_redact_does_not_mutate_input() -> None:
    original = {"phone_number": "+91", "nested": {"token": "t"}}

    redact(original)

    assert original == {"phone_number": "+91", "nested": {"token": "t"}}


def test_redaction_processor_masks_event_dict() -> None:
    event = redaction_processor(None, "info", {"event": "x", "upi_vpa": "a@upi"})

    assert event == {"event": "x", "upi_vpa": "***"}


def test_redact_shortens_idempotency_key_inside_change_pairs() -> None:
    key = "123e4567-e89b-12d3-a456-426614174000"

    assert redact({"idempotency_key": [None, key]}) == {"idempotency_key": [None, "…174000"]}
    assert redact({"idempotency_key": "***"}) == {"idempotency_key": "***"}
