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
        self.details: dict[str, Any] = details if details is not None else {}


class NotFound(AppException):
    def __init__(
        self,
        code: str = "not_found",
        message: str = "Resource not found",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code=code, message=message, status_code=404, details=details)


class Unauthorized(AppException):
    def __init__(
        self,
        code: str = "unauthorized",
        message: str = "Unauthorized",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code=code, message=message, status_code=401, details=details)


class Forbidden(AppException):
    def __init__(
        self,
        code: str = "forbidden",
        message: str = "Forbidden",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code=code, message=message, status_code=403, details=details)


class Conflict(AppException):
    def __init__(
        self,
        code: str = "conflict",
        message: str = "Conflict",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code=code, message=message, status_code=409, details=details)


class Unprocessable(AppException):
    def __init__(
        self,
        code: str = "unprocessable_entity",
        message: str = "Unprocessable entity",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code=code, message=message, status_code=422, details=details)


class Gone(AppException):
    def __init__(
        self,
        code: str = "gone",
        message: str = "Resource is no longer available",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code=code, message=message, status_code=410, details=details)


class PayloadTooLarge(AppException):
    def __init__(
        self,
        code: str = "payload_too_large",
        message: str = "Payload too large",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code=code, message=message, status_code=413, details=details)


class UnsupportedMediaType(AppException):
    def __init__(
        self,
        code: str = "unsupported_media_type",
        message: str = "Unsupported media type",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code=code, message=message, status_code=415, details=details)


class ServiceUnavailable(AppException):
    def __init__(
        self,
        code: str = "service_unavailable",
        message: str = "Service temporarily unavailable",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code=code, message=message, status_code=503, details=details)


class TooManyRequests(AppException):
    def __init__(
        self,
        code: str = "too_many_requests",
        message: str = "Too many requests",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code=code, message=message, status_code=429, details=details)
