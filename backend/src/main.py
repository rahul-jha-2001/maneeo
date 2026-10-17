import logging
import re
import uuid
from collections.abc import AsyncGenerator
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request, Response, status
from fastapi.encoders import jsonable_encoder
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy import text
from starlette.middleware.base import BaseHTTPMiddleware, RequestResponseEndpoint
from starlette.middleware.gzip import GZipMiddleware

import src.catalog.image_models  # noqa: F401
from src.barcodes.router import barcodes_router
from src.billing.router import billing_router
from src.catalog.image_router import image_router
from src.catalog.router import catalog_router
from src.customers.router import customers_router
from src.identity.router import auth_router
from src.imports.router import imports_router
from src.inventory.router import inventory_router
from src.payments.router import payments_router
from src.shared.config import get_settings
from src.shared.database import async_session_factory
from src.shared.errors import AppException
from src.stores.router import store_access_requests_router, stores_router
from src.sync.router import sync_router
from src.visual.router import visual_router

settings = get_settings()
logger = logging.getLogger(__name__)
REQUEST_ID_PATTERN = re.compile(r"^[A-Za-z0-9._:-]{1,128}$")


class RequestIDMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next: RequestResponseEndpoint) -> Response:
        supplied_request_id = request.headers.get("X-Request-ID", "").strip()
        req_id = (
            supplied_request_id
            if REQUEST_ID_PATTERN.fullmatch(supplied_request_id)
            else str(uuid.uuid4())
        )
        request.state.request_id = req_id
        response = await call_next(request)
        response.headers["X-Request-ID"] = req_id
        return response


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncGenerator[None]:
    yield


app = FastAPI(
    title="Retail Backend API",
    version="0.1.0",
    lifespan=lifespan,
)

app.add_middleware(RequestIDMiddleware)

# Compress large JSON payloads. Catalogue and embedding snapshots routinely
# exceed 1 KiB and compress ~10x, so a device still receives small responses.
# Starlette skips compression when the client does not accept gzip or the body
# is below ``minimum_size``.
app.add_middleware(GZipMiddleware, minimum_size=1024)

if settings.CORS_ORIGINS:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.CORS_ORIGINS,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )


@app.exception_handler(AppException)
async def app_exception_handler(request: Request, exc: AppException) -> JSONResponse:
    req_id = getattr(request.state, "request_id", str(uuid.uuid4()))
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
    logger.error(
        "Unhandled request failure request_id=%s path=%s",
        req_id,
        request.url.path,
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
app.include_router(stores_router)
app.include_router(store_access_requests_router)
app.include_router(catalog_router)
app.include_router(image_router)
app.include_router(visual_router)
app.include_router(barcodes_router)
app.include_router(inventory_router)
app.include_router(billing_router)
app.include_router(customers_router)
app.include_router(payments_router)
app.include_router(imports_router)
app.include_router(sync_router)
