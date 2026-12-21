import logging
import os
from contextlib import asynccontextmanager

import lfd_errors
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from lfd_api import RateLimit
from lfd_api.client_key import ClientKey
from lfd_api.errors import add_error_handlers
from lfd_api.requests import RequestLog, configure_logging
from lfd_api.server import add_health_routes, is_development
from lfd_app_check import AppCheck

from app.api.v1 import api_router
from app.core.app_check import app_check_options
from app.core.config import settings
from app.core.database import check_connection
from app.core.rate_limit import rate_limit_options

# Import models to register them with SQLModel
from app.models import models  # noqa: F401
from app.services.ops_status_service import request_metrics
from app.utils.assets_utils import get_assets_directory

# Apply logging config early (text by default; JSON when LOG_FORMAT=json).
configure_logging()
logger = logging.getLogger(__name__)

# Single source of truth for the API version.
API_VERSION = os.getenv("API_VERSION", "1.0.0")

IS_DEVELOPMENT = is_development(os.getenv("ENVIRONMENT"))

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
    {"name": "grammar-breakdown", "description": "Grammar breakdowns of lemmas."},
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


def create_app() -> FastAPI:
    app = FastAPI(
        title="Talivo API",
        version=API_VERSION,
        openapi_tags=OPENAPI_TAGS,
        lifespan=lifespan,
    )

    add_error_handlers(
        app,
        development=IS_DEVELOPMENT,
        internal_detail="An internal server error occurred. Please try again later.",
        # Bodies can carry Firebase tokens and emails: log and echo them only in development.
        echo_validation_body=IS_DEVELOPMENT,
        report=lfd_errors.capture,
    )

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
    # Only Talivo's clients (X-API-Key = API_CLIENT_SECRET), except health, the feedback form, the
    # card shop (learnfromdata.ai/talivo and Stripe's webhook) and
    # the platform's usage charts (LFD_USAGE_KEY). AVPlayer streams lemma audio with ?api_key=.
    app.add_middleware(
        ClientKey,
        secret=lambda: settings.api_client_secret,
        development=lambda: is_development(os.getenv("ENVIRONMENT")),
        exempt=("/", "/health", "/ready", "/api/v1/internal/llm-usage"),
        exempt_prefixes=("/assets", "/api/v1/feedback", "/api/v1/shop"),
        query_key_paths=(r"^/api/v1/lemma-audio/\d+$",),
    )
    app.add_middleware(RequestLog, metrics=request_metrics, tag=lfd_errors.tag)

    add_health_routes(
        app,
        "Talivo API",
        check_connection=check_connection,
        health=lambda: {"queue_mode": "database", **request_metrics.snapshot()},
    )

    app.include_router(api_router, prefix=settings.api_v1_prefix)

    from lfd_llm.router import add_limit_handler, usage_router

    from app.core.llm import get_llm

    # LLM usage per day for the learnfromdata platform (X-Usage-Key = LFD_USAGE_KEY).
    app.include_router(usage_router(get_llm().store, app="talivo"), prefix=settings.api_v1_prefix)
    # A reached spend cap answers 429 (ai_user_limit / ai_spend_limit), not a 500.
    add_limit_handler(app)

    from app.services.object_storage import legacy_image_router, media_store, object_storage_enabled

    if object_storage_enabled():
        # /assets/... from the bucket: a redirect to its public origin when it has one, else the bytes.
        from lfd_media import Cache
        from lfd_media.fastapi import media_router

        # Old /assets/<id>.jpg links redirect to the WebP the backfill made from them.
        app.include_router(legacy_image_router(media_store()))
        app.include_router(media_router(media_store(), "/assets", "assets/", cache=Cache.DAY))
    else:
        assets_dir = get_assets_directory()
        assets_dir.mkdir(parents=True, exist_ok=True)
        logger.info(f"Mounting static files from: {assets_dir.resolve()}")
        app.mount("/assets", StaticFiles(directory=str(assets_dir)), name="assets")
    return app
