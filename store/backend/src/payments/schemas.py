import re

from pydantic import BaseModel, ConfigDict, model_validator

VPA_REGEX = re.compile(r"^[a-zA-Z0-9._-]+@[a-zA-Z0-9._-]+$")


class PaymentProfileResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    upi_vpa: str | None
    upi_payee_name: str | None
    version: int


class UpdatePaymentProfileRequest(BaseModel):
    upi_vpa: str | None = None
    upi_payee_name: str | None = None

    @model_validator(mode="after")
    def validate_profile_fields(self) -> "UpdatePaymentProfileRequest":
        vpa = self.upi_vpa.strip() if isinstance(self.upi_vpa, str) else None
        name = self.upi_payee_name.strip() if isinstance(self.upi_payee_name, str) else None

        # Both must be null or both must be provided
        if (vpa is None and name is not None) or (vpa is not None and name is None):
            raise ValueError(
                "Both upi_vpa and upi_payee_name must be provided together or both set to null"
            )

        if vpa is not None and name is not None:
            if not vpa or len(vpa) > 255 or not VPA_REGEX.match(vpa):
                raise ValueError("Invalid UPI VPA format")
            if not name or len(name) > 80:
                raise ValueError("upi_payee_name must be between 1 and 80 characters")
            self.upi_vpa = vpa
            self.upi_payee_name = name
        else:
            self.upi_vpa = None
            self.upi_payee_name = None

        return self
