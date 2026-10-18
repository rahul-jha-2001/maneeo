import uuid
from typing import Annotated, Literal, Union

from pydantic import BaseModel, ConfigDict, Field


class CreateOperation(BaseModel):
    model_config = ConfigDict(extra="forbid")
    type: Literal["create"] = "create"
    operation_id: uuid.UUID
    bill_id: uuid.UUID
    device_id: uuid.UUID
    device_sequence: int = Field(ge=1)
    base_version: None = None
    occurred_at: str
    payload: dict


class RenameOperation(BaseModel):
    model_config = ConfigDict(extra="forbid")
    type: Literal["rename"] = "rename"
    operation_id: uuid.UUID
    bill_id: uuid.UUID
    device_id: uuid.UUID
    device_sequence: int = Field(ge=1)
    base_version: int
    occurred_at: str
    payload: dict


class AddLineOperation(BaseModel):
    model_config = ConfigDict(extra="forbid")
    type: Literal["add_line"] = "add_line"
    operation_id: uuid.UUID
    bill_id: uuid.UUID
    device_id: uuid.UUID
    device_sequence: int = Field(ge=1)
    base_version: int
    occurred_at: str
    payload: dict


class ChangeQuantityOperation(BaseModel):
    model_config = ConfigDict(extra="forbid")
    type: Literal["change_quantity"] = "change_quantity"
    operation_id: uuid.UUID
    bill_id: uuid.UUID
    device_id: uuid.UUID
    device_sequence: int = Field(ge=1)
    base_version: int
    occurred_at: str
    payload: dict


class RemoveLineOperation(BaseModel):
    model_config = ConfigDict(extra="forbid")
    type: Literal["remove_line"] = "remove_line"
    operation_id: uuid.UUID
    bill_id: uuid.UUID
    device_id: uuid.UUID
    device_sequence: int = Field(ge=1)
    base_version: int
    occurred_at: str
    payload: dict


class CancelOperation(BaseModel):
    model_config = ConfigDict(extra="forbid")
    type: Literal["cancel"] = "cancel"
    operation_id: uuid.UUID
    bill_id: uuid.UUID
    device_id: uuid.UUID
    device_sequence: int = Field(ge=1)
    base_version: int
    occurred_at: str
    payload: dict


DraftOperationRequest = Annotated[
    Union[
        CreateOperation,
        RenameOperation,
        AddLineOperation,
        ChangeQuantityOperation,
        RemoveLineOperation,
        CancelOperation,
    ],
    Field(discriminator="type"),
]


class DraftSyncRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    operations: list[DraftOperationRequest] = Field(min_length=1, max_length=100)


class OperationResultBill(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    number: int | None = None
    version: int


class DraftOperationResult(BaseModel):
    operation_id: uuid.UUID
    status: Literal["applied", "duplicate", "rejected", "conflict"]
    bill_id: uuid.UUID
    server_version: int | None = None
    bill: OperationResultBill | None = None
    error: dict | None = None


class DraftSyncResponse(BaseModel):
    server_time: str
    results: list[DraftOperationResult]
