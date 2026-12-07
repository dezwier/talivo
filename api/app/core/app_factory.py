import logging
import os
import traceback
from contextlib import asynccontextmanager

import lfd_errors
from fastapi import FastAPI, HTTPException, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
from lfd_api import RateLimit
from lfd_app_check import AppCheck

from app.api.v1 import api_router
from app.core.api_key_middleware import APIKeyMiddleware
from app.core.app_check import app_check_options
from app.core.config import settings
from app.core.exceptions import (
    AuthenticationError,
    AuthorizationError,
    ConflictError,
    NotFoundError,
    TalivoException,
    ValidationError,
)
from app.core.logging_config import configure_logging
from app.core.rate_limit import rate_limit_options
from app.core.request_id_middleware import RequestIDMiddleware

# Import models to register them with SQLModel
from app.models import models  # noqa: F401
from app.utils.assets_utils import get_assets_directory

# Apply logging config early (text by default; JSON when LOG_FORMAT=json).
configure_logging()
logger = logging.getLogger(__name__)

# Single source of truth for the API version.
API_VERSION = os.getenv("API_VERSION", "1.0.0")

# Check if we're in development mode
IS_DEVELOPMENT = os.getenv("ENVIRONMENT", "production").lower() in ("development", "dev", "local")

# Crash reporting (shared lfd-errors): errors only, off without SENTRY_DSN.
lfd_errors.init(settings.sentry_dsn, app="talivo-api")


OPENAPI_TAGS = [
    {"name": "auth", "description": "Authentication, OAuth linking, profile, subscriptions."},
    {"name": "feedback", "description": "Public website feedback submission."},
    {"name": "users", "description": "User profiles and community features."},
    {"name": "user-relationships", "description": "Friend/follow relationships."},
    {"name": "topics", "description": "Topics CRUD, social, and sharing."},
    {"name": "concepts", "description": "Concept CRUD and image generation."},
    {"name": "lemmas", "description": "Lemmas, generation, and audio."},
    {"name": "dictionary", "description": "Dictionary lookup and pairing."},
    {"name": "languages", "description": "Languages and scripts."},
    {"name": "lessons", "description": "Lesson completion and SRS updates."},
    {"name": "grammar", "description": "Grammar catalog and breakdowns."},
    {"name": "flashcards", "description": "Flashcard exports."},
    {"name": "stats", "description": "User lemma-script statistics."},
    {"name": "notifications", "description": "Push and in-app notifications."},
    {"name": "content-reports", "description": "User-generated content reports."},
    {"name": "admin", "description": "Admin-only endpoints."},
]


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Schema is owned by Alembic (`alembic upgrade head` on deploy). Tests call init_db().

    # Heavy jobs go on the lfd_jobs queue (app/core/jobs.py); the worker services run them.
    stop_jobs = None
    if settings.run_jobs_in_api:
        import threading

        from lfd_jobs.queue import run_queue_worker

        from app.core.jobs import USER_QUEUE, jobs
        from app.worker import USER_HANDLERS

        stop_jobs = threading.Event()
        threading.Thread(
            target=run_queue_worker,
            args=(jobs, USER_HANDLERS),
            kwargs=dict(queues=[USER_QUEUE], threads=2, stop=stop_jobs, max_loops=None, name="api-jobs"),
            daemon=True,
        ).start()
        print("[Talivo] Queue: lfd_jobs, worker inside the API (RUN_JOBS_IN_API)", flush=True)
    else:
        print("[Talivo] Queue: lfd_jobs in Postgres (worker runs separately)", flush=True)


    yield

    if stop_jobs is not None:
        stop_jobs.set()


def _register_exception_handlers(app: FastAPI) -> None:
    @app.exception_handler(RequestValidationError)
    async def validation_exception_handler(request: Request, exc: RequestValidationError):
        body_content = None
        content_type = request.headers.get("content-type", "")
        if "multipart/form-data" not in content_type:
            try:
                body = await request.body()
                body_content = body.decode("utf-8") if body else None
            except Exception:
                body_content = None

        logger.error(f"Validation error on {request.method} {request.url.path}")
        logger.error(f"Request body: {body_content if body_content else 'empty or multipart'}")
        logger.error(f"Validation errors: {exc.errors()}")
        return JSONResponse(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            content={"detail": exc.errors(), "body": body_content},
        )

    @app.exception_handler(TalivoException)
    async def talivo_exception_handler(request: Request, exc: TalivoException):
        if isinstance(exc, ValidationError):
            status_code = status.HTTP_400_BAD_REQUEST
        elif isinstance(exc, NotFoundError):
            status_code = status.HTTP_404_NOT_FOUND
        elif isinstance(exc, ConflictError):
            status_code = status.HTTP_409_CONFLICT
        elif isinstance(exc, AuthenticationError):
            status_code = status.HTTP_401_UNAUTHORIZED
        elif isinstance(exc, AuthorizationError):
            status_code = status.HTTP_403_FORBIDDEN
        else:
            status_code = status.HTTP_500_INTERNAL_SERVER_ERROR

        logger.warning(
            f"Application exception on {request.method} {request.url.path}: {type(exc).__name__}: {str(exc)}"
        )
        return JSONResponse(
            status_code=status_code,
            content={"detail": str(exc), "type": type(exc).__name__},
        )

    @app.exception_handler(Exception)
    async def global_exception_handler(request: Request, exc: Exception):
        logger.error(f"Unhandled exception on {request.method} {request.url.path}", exc_info=exc)
        lfd_errors.capture(exc)
        if IS_DEVELOPMENT:
            return JSONResponse(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                content={
                    "detail": str(exc),
                    "type": type(exc).__name__,
                    "traceback": traceback.format_exc(),
                },
            )
        return JSONResponse(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            content={
                "detail": "An internal server error occurred. Please try again later.",
                "type": "InternalServerError",
            },
        )


def create_app() -> FastAPI:
    app = FastAPI(
        title="Talivo API",
        version=API_VERSION,
        openapi_tags=OPENAPI_TAGS,
        lifespan=lifespan,
    )

    _register_exception_handlers(app)

    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origins,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
        expose_headers=["X-Image-Url"],
    )
    app.add_middleware(RateLimit, **rate_limit_options())
    app.add_middleware(AppCheck, **app_check_options())  # report only until APP_CHECK_ENFORCE=1
    app.add_middleware(APIKeyMiddleware)
    app.add_middleware(RequestIDMiddleware)

    @app.get("/")
    async def root():
        return {
            "message": "Talivo API",
            "status": "running",
            "docs": {"swagger": "/docs", "redoc": "/redoc"},
        }

    @app.get("/health")
    async def health():
        from app.core.request_metrics import snapshot as request_snapshot

        queue_mode = "database"
        counts = request_snapshot()
        return {
            "status": "healthy",
            "queue_mode": queue_mode,
            "json_n": counts["json_n"],
            "assets_n": counts["assets_n"],
        }

    @app.get("/ready")
    async def ready():
        from app.core.database import check_connection
        ok, msg = await check_connection()
        if not ok:
            raise HTTPException(status_code=503, detail=msg)
        return {"status": "ready"}

    app.include_router(api_router, prefix=settings.api_v1_prefix)

    from lfd_llm.router import usage_router

    from app.core.llm import get_llm

    # LLM usage per day for the learnfromdata platform (X-Usage-Key = LFD_USAGE_KEY).
    app.include_router(usage_router(get_llm().store, app="talivo"), prefix=settings.api_v1_prefix)

    from app.services.object_storage import object_storage_enabled

    if object_storage_enabled():
        logger.info("R2 media enabled; not mounting /assets StaticFiles")
    else:
        assets_dir = get_assets_directory()
        assets_dir.mkdir(parents=True, exist_ok=True)
        logger.info(f"Mounting static files from: {assets_dir.resolve()}")
        app.mount("/assets", StaticFiles(directory=str(assets_dir)), name="assets")
    return app
