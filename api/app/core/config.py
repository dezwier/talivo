from pydantic import Field
from pydantic_settings import BaseSettings
import os
from pathlib import Path

# Try to load .env file explicitly before creating Settings
try:
    from dotenv import load_dotenv
    import logging
    _logger = logging.getLogger(__name__)
    
    # Look for .env in api directory (parent of app directory)
    api_dir = Path(__file__).parent.parent.parent
    env_path = api_dir / ".env"
    
    if env_path.exists():
        load_dotenv(env_path, override=True)
        _logger.info(f"Loaded .env file from: {env_path}")
    else:
        # Fallback to current directory
        current_env = Path(".env")
        if current_env.exists():
            load_dotenv(current_env, override=True)
            _logger.info(f"Loaded .env file from: {current_env.absolute()}")
        else:
            # In production (e.g. Railway) env vars are injected; no .env file. Log at DEBUG only.
            _logger.debug("No .env file at %s or %s; using environment variables.", env_path, current_env.absolute())
except ImportError:
    # dotenv not installed, will rely on environment variables
    import logging
    _logger = logging.getLogger(__name__)
    _logger.warning("python-dotenv not installed. Install it with: pip install python-dotenv")
except Exception as e:
    import logging
    _logger = logging.getLogger(__name__)
    _logger.warning(f"Error loading .env file: {e}")


class Settings(BaseSettings):
    """Application settings loaded from environment variables."""
    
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
    # Gemini model name for text generation (e.g. gemini-3-flash-preview, gemini-2.5-pro). Override with GEMINI_MODEL.
    gemini_model: str = "gemini-3-flash-preview"
    # Gemini generation temperature (0.0–2.0). Lower = more predictable/accurate (e.g. for translations). Default 0.0 for deterministic output.
    gemini_temperature: float = 0.0
    
    # Google Custom Search API (for image retrieval)
    google_custom_search_api_key: str = ""
    google_custom_search_engine_id: str = ""
    
    # Assets storage path (for Railway volumes, set ASSETS_PATH env var)
    assets_path: str = ""
    
    # Redis URL for job queue (set REDIS_URL on Railway; leave empty for local in-process queue)
    redis_url: str = ""
    
    # JWT Authentication
    secret_key: str = ""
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
    google_oauth_client_ids: str = ""
    # Apple: comma-separated audiences for JWT verification — native iOS uses bundle ID; web uses Services ID.
    apple_client_id: str = ""
    # App Store receipt verification (subscriptions). Set APPLE_SHARED_SECRET and APPLE_BUNDLE_ID.
    apple_shared_secret: str = ""
    apple_bundle_id: str = ""

    # App-level API key: if set, only requests with X-API-Key header matching this value are allowed (except excluded paths).
    # Empty = check disabled (e.g. local dev). Set API_CLIENT_SECRET on Railway for production.
    api_client_secret: str = ""

    # Rate limit debug: when true, log every rate-limited request (key, path, remaining) to diagnose 429s. Set RATE_LIMIT_DEBUG=1.
    rate_limit_debug: bool = False

    # Crash logging: Sentry DSN. Empty = disabled (e.g. local dev). Set SENTRY_DSN in production.
    sentry_dsn: str = ""

    # Daily concept/card creation limits (concepts per day). Override with DAILY_LIMIT_FREE, DAILY_LIMIT_SUBSCRIBER env vars.
    daily_limit_free: int = 5
    daily_limit_subscriber: int = 100

    # Weekly flashcard export limit for free users (exports per week). Subscribers have no limit. Override with WEEKLY_EXPORT_LIMIT_FREE.
    weekly_export_limit_free: int = 1

    # Topic islands limit for free users (owned topics). Subscribers have no limit. Override with TOPIC_ISLANDS_LIMIT_FREE.
    topic_islands_limit_free: int = 5

    # Daily grammar breakdown limits (breakdowns per day). Override with GRAMMAR_BREAKDOWN_LIMIT_FREE, GRAMMAR_BREAKDOWN_LIMIT_SUBSCRIBER.
    grammar_breakdown_limit_free: int = 1
    grammar_breakdown_limit_subscriber: int = 50

    class Config:
        env_file = ".env"
        case_sensitive = False
        extra = "ignore"  # Ignore extra environment variables
    
    def __init__(self, **kwargs):
        # Ensure we read DATABASE_URL from environment (Railway provides it uppercase)
        if not kwargs.get("database_url"):
            kwargs["database_url"] = os.getenv("DATABASE_URL", "")
        # Read Google API keys from environment (check both env var and .env file)
        if not kwargs.get("google_translate_api_key"):
            kwargs["google_translate_api_key"] = os.getenv("GOOGLE_TRANSLATE_API_KEY", "")
        if not kwargs.get("google_gemini_api_key"):
            kwargs["google_gemini_api_key"] = os.getenv("GOOGLE_GEMINI_API_KEY", "")
        gemini_model_env = os.getenv("GEMINI_MODEL", "").strip()
        if gemini_model_env and "gemini_model" not in kwargs:
            kwargs["gemini_model"] = gemini_model_env
        gemini_temp = os.getenv("GEMINI_TEMPERATURE")
        if gemini_temp is not None and gemini_temp != "" and "gemini_temperature" not in kwargs:
            try:
                kwargs["gemini_temperature"] = float(gemini_temp)
            except ValueError:
                pass  # keep default if invalid
        if not kwargs.get("google_custom_search_api_key"):
            kwargs["google_custom_search_api_key"] = os.getenv("GOOGLE_CUSTOM_SEARCH_API_KEY", "")
        if not kwargs.get("google_custom_search_engine_id"):
            kwargs["google_custom_search_engine_id"] = os.getenv("GOOGLE_CUSTOM_SEARCH_ENGINE_ID", "")
        if not kwargs.get("assets_path"):
            kwargs["assets_path"] = os.getenv("ASSETS_PATH", "")
        if not kwargs.get("redis_url"):
            kwargs["redis_url"] = os.getenv("REDIS_URL", "")
        if not kwargs.get("secret_key"):
            kwargs["secret_key"] = os.getenv("SECRET_KEY", os.urandom(32).hex())
        if not kwargs.get("google_oauth_client_ids"):
            kwargs["google_oauth_client_ids"] = os.getenv("GOOGLE_OAUTH_CLIENT_IDS", "") or os.getenv("GOOGLE_OAUTH_CLIENT_ID", "")
        if not kwargs.get("google_play_package_name"):
            kwargs["google_play_package_name"] = (os.getenv("GOOGLE_PLAY_PACKAGE_NAME", "") or "").strip()
        if not kwargs.get("google_play_credentials_json"):
            kwargs["google_play_credentials_json"] = (os.getenv("GOOGLE_PLAY_CREDENTIALS_JSON", "") or "").strip()
        if not kwargs.get("apple_client_id"):
            kwargs["apple_client_id"] = os.getenv("APPLE_CLIENT_ID", "")
        if not kwargs.get("apple_shared_secret"):
            kwargs["apple_shared_secret"] = (os.getenv("APPLE_SHARED_SECRET", "") or "").strip()
        if not kwargs.get("apple_bundle_id"):
            kwargs["apple_bundle_id"] = (os.getenv("APPLE_BUNDLE_ID", "") or "").strip()
        if not kwargs.get("api_client_secret"):
            kwargs["api_client_secret"] = (os.getenv("API_CLIENT_SECRET", "") or "").strip()
        if "sentry_dsn" not in kwargs or not kwargs.get("sentry_dsn"):
            kwargs["sentry_dsn"] = (os.getenv("SENTRY_DSN", "") or "").strip()
        cors_env = os.getenv("CORS_ORIGINS", "").strip()
        if cors_env:
            kwargs["cors_origins_str"] = cors_env
        super().__init__(**kwargs)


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
        import logging
        _logger = logging.getLogger(__name__)
        _logger.warning(
            "SECRET_KEY environment variable is not set. "
            "A random key will be generated; tokens will be invalidated on server restart. "
            "Set SECRET_KEY for production use."
        )
