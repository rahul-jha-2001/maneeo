"""Pinned OpenAPI contract for the offline draft-sync surface (Task 5).

These assertions fail loudly if a refactor silently changes the wire shape a
Flutter client depends on: operation discriminators, batch bounds, coordination
headers, the ownership-transfer route, the bootstrap offline window, and result
enums.
"""

import json
from typing import Any

from src.main import app

_DRAFT_SYNC_PATH = "/api/v1/bills/draft-sync"
_OWNER_DEVICE_PATH = "/api/v1/bills/{bill_id}/owner-device"
_CHECKOUT_PATH = "/api/v1/bills/{bill_id}/checkout"

_OPERATION_SCHEMAS = {
    "CreateOperation": "create",
    "RenameOperation": "rename",
    "AddLineOperation": "add_line",
    "ChangeQuantityOperation": "change_quantity",
    "RemoveLineOperation": "remove_line",
    "CancelOperation": "cancel",
}


def _spec() -> dict[str, Any]:
    return app.openapi()


def _schemas() -> dict[str, Any]:
    schemas: dict[str, Any] = _spec()["components"]["schemas"]
    return schemas


def _parameters(operation: dict[str, Any]) -> dict[str, dict[str, Any]]:
    return {param["name"]: param for param in operation["parameters"]}


def test_draft_sync_request_bounds_and_discriminator() -> None:
    operation = _spec()["paths"][_DRAFT_SYNC_PATH]["post"]
    parameters = _parameters(operation)
    assert parameters["X-Device-ID"]["required"] is True

    ref = operation["requestBody"]["content"]["application/json"]["schema"]["$ref"]
    assert ref.endswith("/DraftSyncRequest")
    assert set(operation["responses"]) == {"200", "422"}

    operations = _schemas()["DraftSyncRequest"]["properties"]["operations"]
    assert operations["minItems"] == 1
    assert operations["maxItems"] == 100

    discriminator = operations["items"]["discriminator"]
    assert discriminator["propertyName"] == "type"
    assert set(discriminator["mapping"]) == set(_OPERATION_SCHEMAS.values())


def test_operation_discriminators_and_base_version_rules() -> None:
    schemas = _schemas()
    common_required = {"operation_id", "bill_id", "device_id", "device_sequence", "occurred_at"}

    for schema_name, operation_type in _OPERATION_SCHEMAS.items():
        schema = schemas[schema_name]
        assert schema["properties"]["type"]["const"] == operation_type
        assert schema["additionalProperties"] is False
        assert common_required | {"payload"} <= set(schema["required"])
        assert schema["properties"]["device_sequence"]["minimum"] == 1
        # Mutating operations require an exact base version; create starts a bill.
        if operation_type == "create":
            assert schema["properties"]["base_version"]["type"] == "null"
            assert "base_version" not in schema["required"]
        else:
            assert "base_version" in schema["required"]
            assert schema["properties"]["base_version"]["minimum"] == 1

    assert schemas["AddLinePayload"]["required"] == [
        "line_id",
        "product_id",
        "selling_option_id",
        "base_quantity",
    ]
    assert schemas["ChangeQuantityPayload"]["required"] == ["line_id", "base_quantity"]
    assert schemas["RemoveLinePayload"]["required"] == ["line_id"]


def test_result_status_enum_and_response_shape() -> None:
    schemas = _schemas()
    result = schemas["DraftOperationResult"]
    assert result["properties"]["status"]["enum"] == [
        "applied",
        "duplicate",
        "rejected",
        "conflict",
    ]
    assert set(result["required"]) == {"operation_id", "status", "bill_id"}
    assert set(schemas["OperationResultBill"]["required"]) == {"id", "number", "version"}

    response = _spec()["paths"][_DRAFT_SYNC_PATH]["post"]["responses"]["200"]
    ref = response["content"]["application/json"]["schema"]["$ref"]
    assert ref.endswith("/DraftSyncResponse")


def test_owner_device_transfer_route_contract() -> None:
    operation = _spec()["paths"][_OWNER_DEVICE_PATH]["put"]
    parameters = _parameters(operation)
    assert {"If-Match", "Idempotency-Key"} <= set(parameters)
    assert set(operation["responses"]) == {"200", "422"}

    ref = operation["requestBody"]["content"]["application/json"]["schema"]["$ref"]
    assert ref.endswith("/TransferOwnerDeviceRequest")
    transfer = _schemas()["TransferOwnerDeviceRequest"]
    assert transfer["required"] == ["device_id"]
    assert transfer["properties"]["device_id"]["format"] == "uuid"

    ok_ref = operation["responses"]["200"]["content"]["application/json"]["schema"]["$ref"]
    assert ok_ref.endswith("/BillResponse")


def test_checkout_synchronization_headers_are_optional() -> None:
    parameters = _parameters(_spec()["paths"][_CHECKOUT_PATH]["post"])
    assert {"If-Match", "Idempotency-Key"} <= set(parameters)
    assert parameters["X-Device-ID"]["required"] is False
    assert parameters["X-Draft-Sequence"]["required"] is False
    assert "integer" in json.dumps(parameters["X-Draft-Sequence"]["schema"])


def test_bootstrap_exposes_aware_offline_window_fields() -> None:
    bootstrap = _schemas()["BootstrapResponse"]["properties"]
    for field in ("validated_at", "offline_valid_until"):
        assert field in bootstrap
        assert "date-time" in json.dumps(bootstrap[field])


def test_inventory_receipt_pricing_contract_is_pinned() -> None:
    schemas = _schemas()

    for schema_name in ("PackStockReceiptInput", "CustomStockReceiptInput"):
        receipt = schemas[schema_name]
        assert {"total_cost_paise", "selling_price_paise"} <= set(receipt["required"])
        assert receipt["properties"]["total_cost_paise"]["minimum"] == 0
        assert receipt["properties"]["selling_price_paise"]["minimum"] == 0

    product = schemas["ProductResponse"]["properties"]
    assert "hsn_code" in product
    assert "null" in json.dumps(product["hsn_code"])

    ledger = schemas["LedgerEntryResponse"]["properties"]
    for field in (
        "receipt_selling_price_paise",
        "receipt_selling_price_basis_base_quantity",
        "receipt_primary_selling_option_id",
    ):
        assert field in ledger
        assert "null" in json.dumps(ledger[field])
