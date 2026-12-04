from __future__ import annotations

import logging
import os
from pathlib import Path
from typing import Any

from pydantic import AliasChoices, Field, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

_logger = logging.getLogger(__name__)

# Try to load the .env file explicitly before constructing Settings so that
# values present in `.env` override anything previously set in the process
# environment (e.g. shell exports). Pydantic-settings would otherwise prefer
# os.environ values.
try:
    from dotenv import load_dotenv

    _api_dir = Path(__file__).parent.parent.parent
    _env_path = _api_dir / ".env"
    if _env_path.exists():
        load_dotenv(_env_path, override=True)
        _logger.info("Loaded .env file from: %s", _env_path)
    else:
        _current_env = Path(".env")
        if _current_env.exists():
            load_dotenv(_current_env, override=True)
            _logger.info("Loaded .env file from: %s", _current_env.absolute())
        else:
            # In production (e.g. Railway) env vars are injected; no .env file. Log at DEBUG only.
            _logger.debug(
                "No .env file at %s or %s; using environment variables.",
                _env_path,
                _current_env.absolute(),
            )
except ImportError:
    _logger.warning(
        "python-dotenv not installed. Install it with: pip install python-dotenv"
    )
except Exception as e:  # pragma: no cover - defensive
    _logger.warning("Error loading .env file: %s", e)


def _strip_str(value: Any) -> Any:
    """Strip whitespace from string values (used as a `before` validator)."""
    if isinstance(value, str):
        return value.strip()
    return value


def _coerce_temperature(value: Any) -> Any:
    """Coerce GEMINI_TEMPERATURE to float; fall back to 0.0 on bad input."""
    if value is None or value == "":
        return 0.0
    if isinstance(value, (int, float)):
        return float(value)
    try:
        return float(value)
    except (TypeError, ValueError):
        return 0.0


def _generate_secret_key() -> str:
    return os.urandom(32).hex()


class Settings(BaseSettings):
    """Application settings loaded from environment variables and `.env`."""

    model_config = SettingsConfigDict(
        env_file=".env",
        case_sensitive=False,
        extra="ignore",
    )

    # Database - Railway provides DATABASE_URL (uppercase)
    database_url: str = ""

    # API
    api_v1_prefix: str = "/api/v1"

    # CORS - set via CORS_ORIGINS env var as comma-separated (e.g. "https://a.com,https://b.com")
    # Stored as str to avoid pydantic JSON parse; parsed to list via property
    cors_origins_str: str = Field(default="*", validation_alias="CORS_ORIGINS")

    @property
    def cors_origins(self) -> list[str]:
        return [o.strip() for o in self.cors_origins_str.split(",") if o.strip()]

    # Google Cloud Translation API
    google_translate_api_key: str = ""

    # Google Generative AI (Gemini) API
    google_gemini_api_key: str = ""
    # Lemma model (text generation; e.g. gemini-3-flash-preview). Override with GEMINI_MODEL or platform config.
    gemini_model: str = "gemini-3-flash-preview"
    # Gemini generation temperature (0.0–2.0). Lower = more predictable/accurate (e.g. for translations). Default 0.0 for deterministic output.
    gemini_temperature: float = 0.0

    # Google Custom Search API (for image retrieval)
    google_custom_search_api_key: str = ""
    google_custom_search_engine_id: str = ""

    # Assets storage path (for Railway volumes, set ASSETS_PATH env var)
    assets_path: str = ""
    # When set on worker services, generated concept images are POSTed to the web API
    # (same upload endpoint the app uses) so they land on the web service ASSETS_PATH volume.
    assets_publish_base_url: str = Field(
        default="",
        validation_alias=AliasChoices(
            "ASSETS_PUBLISH_BASE_URL",
            "PUBLIC_API_BASE_URL",
            "assets_publish_base_url",
        ),
    )
    # Public CDN origin for media URLs (no trailing slash), e.g. https://media.talivo.org
    assets_base_url: str = ""
    # S3-compatible object storage (Cloudflare R2). Empty = volume-only.
    aws_access_key_id: str = ""
    aws_secret_access_key: str = ""
    aws_endpoint_url: str = ""
    aws_s3_bucket: str = ""
    aws_region: str = "auto"

    # Redis URL for job queue (set REDIS_URL on Railway; leave empty for local in-process queue)
    redis_url: str = ""

    # JWT Authentication. SECRET_KEY falls back to a random hex string when unset
    # so local dev still works; production enforcement happens below.
    secret_key: str = Field(default_factory=_generate_secret_key)
    algorithm: str = "HS256"
    access_token_expire_minutes: int = 60 * 24 * 7  # 7 days

    # Google Play server-side subscription verification (service account)
    # Package name of the Android app (e.g. ai.learnfromdata.talivo). Set GOOGLE_PLAY_PACKAGE_NAME.
    google_play_package_name: str = ""
    # Service account JSON (full JSON string) or path to JSON file. Set GOOGLE_PLAY_CREDENTIALS_JSON.
    # When set, POST /auth/subscription for store=google_play verifies the token with Play API and stores real expiry.
    google_play_credentials_json: str = ""

    # OAuth (Google & Apple)
    # Google: comma-separated client IDs (iOS + Android) e.g. "ios-id.apps.googleusercontent.com,android-id.apps.googleusercontent.com"
    # Accept both GOOGLE_OAUTH_CLIENT_IDS and the singular GOOGLE_OAUTH_CLIENT_ID for backward compatibility.
    google_oauth_client_ids: str = Field(
        default="",
        validation_alias=AliasChoices(
            "GOOGLE_OAUTH_CLIENT_IDS",
            "GOOGLE_OAUTH_CLIENT_ID",
        ),
    )
    # Apple: comma-separated audiences for JWT verification — native iOS uses bundle ID; web uses Services ID.
    apple_client_id: str = ""
    # App Store receipt verification (subscriptions). Set APPLE_SHARED_SECRET and APPLE_BUNDLE_ID.
    apple_shared_secret: str = ""
    apple_bundle_id: str = ""

    # App-level API key: if set, only requests with X-API-Key header matching this value are allowed (except excluded paths).
    # Empty = check disabled (e.g. local dev). Set API_CLIENT_SECRET on Railway for production.
    api_client_secret: str = ""

    # Admin gateway (private.learnfromdata.ai/admin/talivo/): after its own Google sign-in, that
    # proxy sends X-Admin-Gateway-Key and acts as ADMIN_GATEWAY_USER_EMAIL (must be an admin).
    # Empty = disabled. Only in Railway variables (same value as on learnfromdata-web).
    admin_gateway_key: str = ""
    admin_gateway_user_email: str = ""

    # Rate limit debug: when true, log every rate-limited request (key, path, remaining) to diagnose 429s. Set RATE_LIMIT_DEBUG=1.
    rate_limit_debug: bool = False

    # Crash logging: Sentry DSN. Empty = disabled (e.g. local dev). Set SENTRY_DSN in production.
    sentry_dsn: str = ""

    # Feedback email (studio contact forms)
    feedback_to_email: str = ""
    feedback_from_email: str = ""
    feedback_resend_api_key: str = ""
    feedback_smtp_host: str = ""
    feedback_smtp_port: int = 587
    feedback_smtp_username: str = ""
    feedback_smtp_password: str = ""
    feedback_smtp_use_tls: bool = True

    # Debug mode: enables developer-only endpoints (e.g. /sentry-debug). Set DEBUG=1 in .env for local dev.
    debug: bool = False

    # Daily AI generation limit (card setup, lemma regen, grammar breakdown each cost 1).
    # Override with DAILY_LIMIT_FREE, DAILY_LIMIT_SUBSCRIBER env vars.
    daily_limit_free: int = 5
    daily_limit_subscriber: int = 100

    # Weekly flashcard export limit for free users (exports per week). Subscribers have no limit. Override with WEEKLY_EXPORT_LIMIT_FREE.
    weekly_export_limit_free: int = 1

    # Topic islands limit for free users (owned topics). Subscribers have no limit. Override with TOPIC_ISLANDS_LIMIT_FREE.
    topic_islands_limit_free: int = 5

    # Daily AI image/caption limits (generations per day). Override with AI_IMAGE_CAPTION_LIMIT_FREE, AI_IMAGE_CAPTION_LIMIT_SUBSCRIBER.
    ai_image_caption_limit_free: int = 0
    ai_image_caption_limit_subscriber: int = 10

    # Strip whitespace from string-typed fields where the previous manual loader did so.
    _strip_strings = field_validator(
        "gemini_model",
        "google_play_package_name",
        "google_play_credentials_json",
        "apple_shared_secret",
        "apple_bundle_id",
        "api_client_secret",
        "sentry_dsn",
        "feedback_to_email",
        "feedback_from_email",
        "feedback_resend_api_key",
        "feedback_smtp_host",
        "feedback_smtp_username",
        "feedback_smtp_password",
        mode="before",
    )(_strip_str)

    # GEMINI_TEMPERATURE: silently fall back to 0.0 on parse failure (preserves
    # previous behavior of `try: float(env) except ValueError: pass`).
    _coerce_temp = field_validator("gemini_temperature", mode="before")(
        _coerce_temperature
    )


# Sentinel for admin "unlimited" daily quota API responses (JSON-safe).
ADMIN_EFFECTIVE_DAILY_QUOTA = 1_000_000

# Create settings instance
settings = Settings()

# Validate required DATABASE_URL
if not settings.database_url:
    raise ValueError("DATABASE_URL environment variable is required")

# Production: enforce SECRET_KEY and explicit CORS (no "*")
_env = os.getenv("ENVIRONMENT", "production").strip().lower()
_is_production = _env not in ("development", "dev", "local")

if _is_production:
    if not (os.getenv("SECRET_KEY") or "").strip():
        raise ValueError(
            "SECRET_KEY environment variable is required in production. "
            "Set SECRET_KEY in your environment (e.g. on Railway) so JWT tokens are not invalidated on restart."
        )
    _cors = (os.getenv("CORS_ORIGINS") or "").strip()
    if not _cors or _cors == "*":
        raise ValueError(
            "CORS_ORIGINS must be set to explicit origins in production (e.g. https://your-app.com). "
            "Cannot use '*' when credentials are allowed. Set CORS_ORIGINS in your environment."
        )
else:
    if not os.getenv("SECRET_KEY"):
        _logger.warning(
            "SECRET_KEY environment variable is not set. "
            "A random key will be generated; tokens will be invalidated on server restart. "
            "Set SECRET_KEY for production use."
        )
