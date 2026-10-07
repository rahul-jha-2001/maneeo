from typing import Any


class AppException(Exception):
    def __init__(
        self,
        code: str,
        message: str,
        status_code: int = 400,
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.status_code = status_code
        self.details = details or {}


class NotFoundException(AppException):
    def __init__(
        self, message: str = "Resource not found", details: dict[str, Any] | None = None
    ) -> None:
        super().__init__(code="not_found", message=message, status_code=404, details=details)


class UnauthorizedException(AppException):
    def __init__(
        self, message: str = "Unauthorized", details: dict[str, Any] | None = None
    ) -> None:
        super().__init__(code="unauthorized", message=message, status_code=401, details=details)


class ForbiddenException(AppException):
    def __init__(self, message: str = "Forbidden", details: dict[str, Any] | None = None) -> None:
        super().__init__(code="forbidden", message=message, status_code=403, details=details)


class ConflictException(AppException):
    def __init__(
        self,
        code: str = "conflict",
        message: str = "Conflict",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code=code, message=message, status_code=409, details=details)


class VersionConflictException(ConflictException):
    def __init__(
        self, message: str = "Resource version conflict", details: dict[str, Any] | None = None
    ) -> None:
        super().__init__(code="version_conflict", message=message, details=details)


class IdempotencyConflictException(ConflictException):
    def __init__(
        self,
        message: str = "Idempotency key reused with different payload",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="idempotency_conflict", message=message, details=details)


class InsufficientStockException(ConflictException):
    def __init__(
        self, message: str = "Insufficient stock", details: dict[str, Any] | None = None
    ) -> None:
        super().__init__(code="insufficient_stock", message=message, details=details)


class ValidationException(AppException):
    def __init__(
        self, message: str = "Validation failed", details: dict[str, Any] | None = None
    ) -> None:
        super().__init__(code="validation_error", message=message, status_code=422, details=details)
