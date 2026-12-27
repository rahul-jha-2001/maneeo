import logging
import uuid
from collections.abc import AsyncGenerator
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request, status
from fastapi.encoders import jsonable_encoder
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from sqlalchemy import text
from starlette.exceptions import HTTPException as StarletteHTTPException
from starlette.middleware.gzip import GZipMiddleware

import src.model_registry  # noqa: F401
from src.attendance.router import router as attendance_router
from src.billing.router import router as billing_router
from src.chat.router import router as chat_router
from src.files.router import router as files_router
from src.gate.router import router as gate_router
from src.identity.router import router as identity_router
from src.notices.router import router as notices_router
from src.notifications.router import router as notifications_router
from src.people.router import router as people_router
from src.properties.router import router as properties_router
from src.requests.router import router as requests_router
from src.shared.config import get_settings
from src.shared.database import async_session_factory, engine
from src.shared.errors import AppException
from src.shared.logging import configure_logging, get_logger
from src.shared.middleware import RequestContextMiddleware
from src.shared.runner import JobRunner, load_handlers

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
    429: "too_many_requests",
}


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncGenerator[None]:
    runner = None
    if settings.RUN_BACKGROUND_JOBS:
        load_handlers()
        runner = JobRunner(engine, async_session_factory)
        runner.start()
    try:
        yield
    finally:
        if runner is not None:
            await runner.stop()


app = FastAPI(
    title="Maneeo Colony API",
    version="0.1.0",
    lifespan=lifespan,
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


for router in (
    identity_router,
    properties_router,
    people_router,
    gate_router,
    requests_router,
    files_router,
    notices_router,
    chat_router,
    billing_router,
    notifications_router,
    attendance_router,
):
    app.include_router(router)
