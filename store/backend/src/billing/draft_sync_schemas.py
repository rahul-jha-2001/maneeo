import uuid
from datetime import datetime
from typing import Annotated, Any, Literal

from pydantic import BaseModel, ConfigDict, Field

ResultStatus = Literal["applied", "duplicate", "rejected", "conflict"]


class _DisplayNameMixin(BaseModel):
    display_name: str | None = Field(default=None, max_length=80)

    def model_post_init(self, __context: object) -> None:
        if self.display_name is not None:
            trimmed = self.display_name.strip()
            self.display_name = trimmed if trimmed else None


class CreatePayload(_DisplayNameMixin):
    model_config = ConfigDict(extra="forbid")


class RenamePayload(_DisplayNameMixin):
    model_config = ConfigDict(extra="forbid")


class AddLinePayload(BaseModel):
    model_config = ConfigDict(extra="forbid")

    line_id: uuid.UUID
    product_id: uuid.UUID
    selling_option_id: uuid.UUID
    base_quantity: int = Field(gt=0)


class ChangeQuantityPayload(BaseModel):
    model_config = ConfigDict(extra="forbid")

    line_id: uuid.UUID
    base_quantity: int = Field(gt=0)


class RemoveLinePayload(BaseModel):
    model_config = ConfigDict(extra="forbid")

    line_id: uuid.UUID


class CancelPayload(BaseModel):
    model_config = ConfigDict(extra="forbid")


class _OperationBase(BaseModel):
    model_config = ConfigDict(extra="forbid")

    operation_id: uuid.UUID
    bill_id: uuid.UUID
    device_id: uuid.UUID
    device_sequence: int = Field(ge=1)
    occurred_at: datetime


class CreateOperation(_OperationBase):
    type: Literal["create"] = "create"
    base_version: None = None
    payload: CreatePayload


class RenameOperation(_OperationBase):
    type: Literal["rename"] = "rename"
    base_version: int = Field(ge=1)
    payload: RenamePayload


class AddLineOperation(_OperationBase):
    type: Literal["add_line"] = "add_line"
    base_version: int = Field(ge=1)
    payload: AddLinePayload


class ChangeQuantityOperation(_OperationBase):
    type: Literal["change_quantity"] = "change_quantity"
    base_version: int = Field(ge=1)
    payload: ChangeQuantityPayload


class RemoveLineOperation(_OperationBase):
    type: Literal["remove_line"] = "remove_line"
    base_version: int = Field(ge=1)
    payload: RemoveLinePayload


class CancelOperation(_OperationBase):
    type: Literal["cancel"] = "cancel"
    base_version: int = Field(ge=1)
    payload: CancelPayload


DraftOperationRequest = Annotated[
    CreateOperation
    | RenameOperation
    | AddLineOperation
    | ChangeQuantityOperation
    | RemoveLineOperation
    | CancelOperation,
    Field(discriminator="type"),
]


class DraftSyncRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    operations: list[DraftOperationRequest] = Field(min_length=1, max_length=100)


class OperationResultBill(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    number: int
    version: int


class DraftOperationResult(BaseModel):
    operation_id: uuid.UUID
    status: ResultStatus
    bill_id: uuid.UUID
    server_version: int | None = None
    bill: OperationResultBill | None = None
    error: dict[str, Any] | None = None


class DraftSyncResponse(BaseModel):
    server_time: str
    results: list[DraftOperationResult]
