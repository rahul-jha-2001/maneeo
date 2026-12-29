import asyncio
import logging
import uuid
from collections.abc import AsyncGenerator
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request, status
from fastapi.encoders import jsonable_encoder
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy import text
from starlette.middleware.gzip import GZipMiddleware

import src.catalog.image_models  # noqa: F401
from src.barcodes.router import barcodes_router
from src.billing.router import billing_router
from src.bot.onboarding.router import router as onboarding_router
from src.bot.routes import bot_router
from src.catalog.image_router import image_router
from src.catalog.router import catalog_router
from src.customers.router import customers_router
from src.demo_store.router import demo_store_router
from src.devices.router import devices_router
from src.identity.router import auth_router
from src.imports.router import imports_router
from src.inventory.router import inventory_router
from src.orders.router import orders_router
from src.payments.router import payments_router
from src.shared.config import get_settings
from src.shared.database import async_session_factory
from src.shared.errors import AppException
from src.shared.observability.logging import configure_logging, get_logger
from src.shared.observability.middleware import RequestContextMiddleware
from src.shared.observability.tracing import configure_tracing, mark_current_span_error
from src.stores.public_router import router as shop_page_router
from src.stores.router import store_access_requests_router, stores_router
from src.sync.router import sync_router
from src.visual.router import visual_router

settings = get_settings()
configure_logging(log_format=settings.LOG_FORMAT, level=settings.LOG_LEVEL)
logger = logging.getLogger(__name__)
events = get_logger(__name__)


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncGenerator[None]:
    if settings.BOT_ENABLED:
        # Imported here: the bot loads LangGraph and LangChain, which a backend running
        # without the bot (and the migration job) should not load.
        from src.bot.lifespan import start_bot

        async with start_bot(app, settings):
            yield
    else:
        # Expire existing grants even when chat handling is switched off.
        from src.bot.onboarding.provisioning import run_forever

        cleanup = asyncio.create_task(run_forever())
        try:
            yield
        finally:
            cleanup.cancel()
            await asyncio.gather(cleanup, return_exceptions=True)


app = FastAPI(
    title="Retail Backend API",
    version="0.1.0",
    lifespan=lifespan,
)

app.add_middleware(RequestContextMiddleware)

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
    mark_current_span_error(exc)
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
app.include_router(stores_router)
app.include_router(onboarding_router)
app.include_router(shop_page_router)
app.include_router(bot_router(settings))
app.include_router(store_access_requests_router)
app.include_router(catalog_router)
app.include_router(image_router)
app.include_router(visual_router)
app.include_router(barcodes_router)
app.include_router(inventory_router)
app.include_router(billing_router)
app.include_router(orders_router)
app.include_router(devices_router)
app.include_router(customers_router)
app.include_router(demo_store_router)
app.include_router(payments_router)
app.include_router(imports_router)
app.include_router(sync_router)

# Last, so the app is fully assembled before tracing wraps it.
configure_tracing(settings, app=app)
