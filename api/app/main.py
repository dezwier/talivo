from contextlib import asynccontextmanager
from fastapi import FastAPI, Request, status, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
import logging
import os
import traceback
from app.core.config import settings
from app.core.database import init_db
from app.core.firebase_bootstrap import configure_firebase_credentials_from_env
from app.utils.assets_utils import get_assets_directory
import sentry_sdk
from sentry_sdk.integrations.fastapi import FastApiIntegration
from app.core.exceptions import (
    TalivoException,
    ValidationError,
    NotFoundError,
    ConflictError,
    AuthenticationError,
    AuthorizationError
)
from app.core.rate_limit import RateLimitMiddleware
from app.core.api_key_middleware import APIKeyMiddleware
from app.core.request_id_middleware import RequestIDMiddleware
from app.core.logging_config import configure_logging

# Import models to register them with SQLModel
from app.models import models  # noqa: F401

# Import API router
from app.api.v1 import api_router

# Apply logging config early (text by default; JSON when LOG_FORMAT=json).
configure_logging()
logger = logging.getLogger(__name__)

# Single source of truth for the API version (also used for Sentry release tag).
API_VERSION = os.getenv("API_VERSION", "1.0.0")

# Check if we're in development mode
IS_DEVELOPMENT = os.getenv("ENVIRONMENT", "production").lower() in ("development", "dev", "local")

if settings.sentry_dsn:
    sentry_sdk.init(
        dsn=settings.sentry_dsn,
        environment=os.getenv("ENVIRONMENT", "production"),
        release=f"talivo-api@{API_VERSION}",
        traces_sample_rate=0,
        integrations=[FastApiIntegration()],
    )


# OpenAPI tag groups so /docs and /redoc render the API by feature area.
# Per-route tags on each router are kept; this only adds metadata/order.
OPENAPI_TAGS = [
    {"name": "auth", "description": "Authentication, OAuth linking, profile, subscriptions."},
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
    """Startup and shutdown hooks for the FastAPI app."""
    # Ensure Firebase Admin credentials are available (API process).
    configure_firebase_credentials_from_env()

    init_db()
    # When REDIS_URL is set, use Redis/ARQ (worker runs in separate process). Otherwise use in-process lemma queue.
    if settings.redis_url:
        from arq.connections import create_pool, RedisSettings
        redis_settings = RedisSettings.from_dsn(settings.redis_url)
        app.state.arq_redis = await create_pool(redis_settings)
        logger.info("Connected to Redis for job queue (worker runs separately)")
        print("[Talivo] Queue: Redis (worker runs separately)", flush=True)
        # Separate Redis client for rate limiting (shared across replicas when scaling)
        from redis.asyncio import Redis
        app.state.redis_rate_limit = Redis.from_url(settings.redis_url, decode_responses=True)
        logger.info("Redis rate limiting enabled")
    else:
        app.state.arq_redis = None
        app.state.redis_rate_limit = None
        from app.services.lemma_generation_queue import get_lemma_queue
        get_lemma_queue()  # In-process workers for local dev
        logger.info("Using in-process lemma queue (no REDIS_URL)")
        print("[Talivo] Queue: in-process (no REDIS_URL)", flush=True)

    # Rate limit debug: when True, middleware logs every rate-limited request (key, path, remaining). Set RATE_LIMIT_DEBUG=1.
    app.state.rate_limit_debug = getattr(settings, "rate_limit_debug", False)

    yield

    if getattr(app.state, "arq_redis", None) is not None:
        await app.state.arq_redis.close()
        logger.info("Closed Redis pool")
    if getattr(app.state, "redis_rate_limit", None) is not None:
        await app.state.redis_rate_limit.aclose()
        logger.info("Closed Redis rate limit client")
    if getattr(app.state, "arq_redis", None) is None:
        from app.services.lemma_generation_queue import stop_lemma_queue
        stop_lemma_queue()


app = FastAPI(
    title="Talivo API",
    version=API_VERSION,
    openapi_tags=OPENAPI_TAGS,
    lifespan=lifespan,
)

# Add exception handler for validation errors to log details
@app.exception_handler(RequestValidationError)
async def validation_exception_handler(request: Request, exc: RequestValidationError):
    """Log validation errors with full details for debugging."""
    # Don't try to read body for multipart/form-data requests (file uploads)
    # as it will cause issues
    body_content = None
    content_type = request.headers.get("content-type", "")
    if "multipart/form-data" not in content_type:
        try:
            body = await request.body()
            body_content = body.decode('utf-8') if body else None
        except Exception:
            body_content = None
    
    logger.error(f"Validation error on {request.method} {request.url.path}")
    logger.error(f"Request body: {body_content if body_content else 'empty or multipart'}")
    logger.error(f"Validation errors: {exc.errors()}")
    return JSONResponse(
        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        content={"detail": exc.errors(), "body": body_content},
    )

# Add exception handler for custom application exceptions
@app.exception_handler(TalivoException)
async def talivo_exception_handler(request: Request, exc: TalivoException):
    """Handle custom application exceptions."""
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
    
    logger.warning(f"Application exception on {request.method} {request.url.path}: {type(exc).__name__}: {str(exc)}")
    return JSONResponse(
        status_code=status_code,
        content={"detail": str(exc), "type": type(exc).__name__},
    )

# Add global exception handler for unhandled errors
@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception):
    """Catch all unhandled exceptions to prevent 502 errors."""
    # Log full traceback
    logger.error(f"Unhandled exception on {request.method} {request.url.path}", exc_info=exc)
    # Send to Sentry (our handler runs before Sentry's; capture explicitly so the event is reported)
    if settings.sentry_dsn:
        sentry_sdk.capture_exception(exc)
    # In development, show full error details
    if IS_DEVELOPMENT:
        return JSONResponse(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            content={
                "detail": str(exc),
                "type": type(exc).__name__,
                "traceback": traceback.format_exc()
            },
        )
    else:
        # In production, return generic message
        return JSONResponse(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            content={
                "detail": "An internal server error occurred. Please try again later.",
                "type": "InternalServerError"
            },
        )

# CORS middleware
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Rate limiting middleware (add before CORS to catch rate limit errors)
app.add_middleware(RateLimitMiddleware, default_limit=300, default_window=60)

# API key middleware: when API_CLIENT_SECRET is set, only requests with X-API-Key are allowed (except /, /health, /assets).
# Added last so it runs first (before rate limit).
app.add_middleware(APIKeyMiddleware)

# Request-ID middleware (added last so it runs first): mints/echoes X-Request-ID
# and binds it to log records and Sentry scope for the whole request.
app.add_middleware(RequestIDMiddleware)


@app.get("/")
async def root():
    return {
        "message": "Talivo API",
        "status": "running",
        "docs": {
            "swagger": "/docs",
            "redoc": "/redoc"
        }
    }


@app.get("/sentry-debug")
async def sentry_debug():
    """Trigger an error to verify Sentry is capturing. Hit GET /sentry-debug once after setting SENTRY_DSN."""
    division_by_zero = 1 / 0  # noqa: F841
    return {}  # unreachable


@app.get("/health")
async def health():
    """Liveness check. queue_mode is 'redis' when REDIS_URL is set, else 'in_process'."""
    queue_mode = "redis" if getattr(app.state, "arq_redis", None) is not None else "in_process"
    return {"status": "healthy", "queue_mode": queue_mode}


@app.get("/ready")
async def ready():
    """
    Readiness check: verifies DB connectivity. Use this as Railway (or other orchestrator)
    readiness probe so replicas that cannot reach the DB are not sent traffic.
    """
    from app.core.database import check_connection
    ok, msg = await check_connection()
    if not ok:
        raise HTTPException(status_code=503, detail=msg)
    return {"status": "ready"}


# Include API router
app.include_router(api_router, prefix=settings.api_v1_prefix)

# Mount static files for assets — same directory as get_assets_directory() / uploads
assets_dir = get_assets_directory()
assets_dir.mkdir(parents=True, exist_ok=True)
logger.info(f"Mounting static files from: {assets_dir.resolve()}")
app.mount("/assets", StaticFiles(directory=str(assets_dir)), name="assets")

