import logging
import uuid

from fastapi import FastAPI, Request, status
from fastapi.encoders import jsonable_encoder
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from sqlalchemy import text
from starlette.exceptions import HTTPException as StarletteHTTPException
from starlette.middleware.gzip import GZipMiddleware

from src.credentials.router import licences_router, pharmacists_router
from src.exports.router import exports_router
from src.files.router import files_router
from src.identity.router import auth_router, client_errors_router
from src.imports.router import imports_router
from src.premises.members_router import members_router
from src.premises.router import premises_router
from src.pricing.router import price_lists_router
from src.publishing.public_router import public_router
from src.publishing.router import publishing_router
from src.shared.config import get_settings
from src.shared.database import async_session_factory
from src.shared.errors import AppException
from src.shared.logging import configure_logging, get_logger
from src.shared.middleware import RequestContextMiddleware
from src.stock.movements_router import movements_router
from src.stock.router import medicines_router

settings = get_settings()
configure_logging(log_format=settings.LOG_FORMAT, level=settings.LOG_LEVEL)
logger = logging.getLogger(__name__)
events = get_logger(__name__)

_HTTP_STATUS_CODES: dict[int, str] = {
    400: "bad_request",
    401: "unauthorized",
    403: "forbidden",
    404: "not_found",
    405: "method_not_allowed",
    409: "conflict",
    410: "gone",
    413: "payload_too_large",
    415: "unsupported_media_type",
    422: "unprocessable_entity",
}

app = FastAPI(
    title="Maneeo Pharmacy API",
    version="0.1.0",
)

app.add_middleware(RequestContextMiddleware)
app.add_middleware(GZipMiddleware, minimum_size=1024)


@app.exception_handler(AppException)
async def app_exception_handler(request: Request, exc: AppException) -> JSONResponse:
    req_id = getattr(request.state, "request_id", str(uuid.uuid4()))
    events.warning(
        "request.rejected",
        request_id=req_id,
        status=exc.status_code,
        error_code=exc.code,
        error_message=exc.message,
        details=exc.details,
    )
    return JSONResponse(
        status_code=exc.status_code,
        content={
            "error": {
                "code": exc.code,
                "message": exc.message,
                "details": exc.details,
            }
        },
        headers={"X-Request-ID": req_id},
    )


@app.exception_handler(StarletteHTTPException)
async def http_exception_handler(request: Request, exc: StarletteHTTPException) -> JSONResponse:
    req_id = getattr(request.state, "request_id", str(uuid.uuid4()))
    code = _HTTP_STATUS_CODES.get(exc.status_code, f"http_{exc.status_code}")
    message = exc.detail if isinstance(exc.detail, str) else "HTTP error"
    return JSONResponse(
        status_code=exc.status_code,
        content={
            "error": {
                "code": code,
                "message": message,
                "details": {},
            }
        },
        headers={"X-Request-ID": req_id},
    )


@app.exception_handler(RequestValidationError)
async def validation_exception_handler(
    request: Request, exc: RequestValidationError
) -> JSONResponse:
    req_id = getattr(request.state, "request_id", str(uuid.uuid4()))
    sanitized_errors = [
        {key: value for key, value in error.items() if key not in {"input", "ctx", "url"}}
        for error in exc.errors()
    ]
    return JSONResponse(
        status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        content={
            "error": {
                "code": "validation_error",
                "message": "Validation failed",
                "details": {"errors": jsonable_encoder(sanitized_errors)},
            }
        },
        headers={"X-Request-ID": req_id},
    )


@app.exception_handler(Exception)
async def generic_exception_handler(request: Request, exc: Exception) -> JSONResponse:
    req_id = getattr(request.state, "request_id", str(uuid.uuid4()))
    events.error(
        "request.failed",
        request_id=req_id,
        path=request.url.path,
        exc_info=(type(exc), exc, exc.__traceback__),
    )
    return JSONResponse(
        status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
        content={
            "error": {
                "code": "internal_error",
                "message": "An unexpected error occurred",
                "details": {"request_id": req_id},
            }
        },
        headers={"X-Request-ID": req_id},
    )


@app.get("/health/live")
async def health_live() -> dict[str, str]:
    return {"status": "live"}


@app.get("/health/ready")
async def health_ready() -> JSONResponse:
    try:
        async with async_session_factory() as session:
            await session.execute(text("SELECT 1"))
        return JSONResponse(content={"status": "ready"})
    except Exception as err:
        logger.warning(
            "Database readiness check failed",
            exc_info=(type(err), err, err.__traceback__),
        )
        return JSONResponse(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            content={
                "status": "unhealthy",
                "reason": "Database readiness check failed",
            },
        )


app.include_router(auth_router)
app.include_router(client_errors_router)
app.include_router(premises_router)
app.include_router(members_router)
app.include_router(files_router)
app.include_router(licences_router)
app.include_router(pharmacists_router)
app.include_router(medicines_router)
app.include_router(movements_router)
app.include_router(imports_router)
app.include_router(price_lists_router)
app.include_router(publishing_router)
app.include_router(public_router)
app.include_router(exports_router)
