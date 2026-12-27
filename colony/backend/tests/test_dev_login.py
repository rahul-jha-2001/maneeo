import pytest
from pydantic import ValidationError

from src.shared.config import Settings


@pytest.mark.parametrize("environment", ["test", "production"])
def test_dev_login_is_refused_outside_development(environment: str) -> None:
    with pytest.raises(ValidationError, match="DEV_LOGIN"):
        Settings.model_validate({"ENVIRONMENT": environment, "DEV_LOGIN": True})


def test_dev_login_is_off_unless_asked_for() -> None:
    assert Settings.model_validate({"ENVIRONMENT": "development"}).DEV_LOGIN is False
