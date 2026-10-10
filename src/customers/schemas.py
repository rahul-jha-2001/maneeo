import uuid

from pydantic import BaseModel, ConfigDict, Field


class CustomerInput(BaseModel):
    phone_number: str
    display_name: str = Field(min_length=1, max_length=120)


class CustomerResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    phone_number: str
    display_name: str
