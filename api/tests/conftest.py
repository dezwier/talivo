"""
Pytest fixtures for API tests.

Environment must be set before importing app (database reads DATABASE_URL at import).
"""
import os
import tempfile
import uuid

# Set test environment before any app imports.
# Postgres when TEST_DATABASE_URL is set (CI, learnfromdata shared/ci); SQLite otherwise.
_POSTGRES_URL = os.environ.get("TEST_DATABASE_URL", "").replace("postgres://", "postgresql://", 1)
os.environ.setdefault("DATABASE_URL", _POSTGRES_URL or "sqlite:///:memory:")
os.environ.setdefault("SECRET_KEY", "test-secret-key-for-pytest")
os.environ.setdefault("ENVIRONMENT", "development")  # Skip production CORS/SECRET checks
# Disable API key middleware so tests don't need X-API-Key
os.environ["API_CLIENT_SECRET"] = ""

# Load config first so .env is applied; then force test values (in case .env overrides)
import app.core.config as _config  # noqa: E402

_test_assets = os.path.join(tempfile.gettempdir(), "talivo_test_assets")
os.makedirs(_test_assets, exist_ok=True)
_config.settings.assets_path = _test_assets
if _POSTGRES_URL:
    _config.settings.database_url = _POSTGRES_URL
else:
    # Use a file-based SQLite DB so all connections (app + fixtures) share the same DB.
    # (:memory: gives a separate DB per connection.)
    _test_db = os.path.join(tempfile.gettempdir(), "talivo_test.db")
    if os.path.exists(_test_db):
        try:
            os.remove(_test_db)
        except OSError:
            pass
    _config.settings.database_url = f"sqlite:///{_test_db}"
_config.settings.api_client_secret = ""  # So API key middleware skips in tests
# Keep disk /assets behavior in pytest even if api/.env has R2 credentials.
_config.settings.aws_s3_bucket = ""
_config.settings.aws_access_key_id = ""
_config.settings.aws_secret_access_key = ""

import pytest
from fastapi.testclient import TestClient
from lfd_api import RateLimit
from sqlmodel import Session, SQLModel, select

from app.core.database import engine, init_db
from app.core.security import create_access_token
from app.main import app
from app.models.models import Language, User
from app.services.admin_cron_run_service.service import (
    reset_admin_cron_run_store_for_tests,
    wait_for_background_admin_cron_threads_for_tests,
)


def _reset_rate_limiter() -> None:
    """Clear the in-memory rate limiter between tests."""
    RateLimit.reset_all()

@pytest.fixture(scope="session")
def _ensure_env():
    """Ensure test env is set (already done at module load)."""
    yield


@pytest.fixture(autouse=True)
def _reset_db_between_tests():
    """Clear schema between tests (SQLite file, or Postgres when TEST_DATABASE_URL is set)."""
    import app.models.models  # noqa: F401 — register tables on SQLModel.metadata
    import app.models.scheduled_cron_run  # noqa: F401
    from app.services.platform_config import reset_cache_for_tests

    # Prevent background admin-cron fallback threads from racing the next test.
    wait_for_background_admin_cron_threads_for_tests()
    reset_admin_cron_run_store_for_tests()
    SQLModel.metadata.drop_all(engine)
    init_db()
    # File SQLite uses QueuePool; recycle so PRAGMA/inspect see the new schema.
    engine.dispose()
    reset_cache_for_tests()
    _reset_rate_limiter()
    yield
    wait_for_background_admin_cron_threads_for_tests()
    reset_admin_cron_run_store_for_tests()
    reset_cache_for_tests()
    _reset_rate_limiter()


@pytest.fixture
def client(_ensure_env):
    """Test client. Triggers app startup and seeds Language if needed."""
    with TestClient(app) as c:
        # Trigger startup (init_db creates tables)
        c.get("/health")
        # Seed default language for register flow
        with Session(engine) as session:
            if session.exec(select(Language).where(Language.code == "en")).first() is None:
                session.add(Language(code="en", name="English (British)"))
                session.commit()
        yield c


def _create_user(session: Session, username: str, email: str) -> User:
    """Create a user. Firebase holds credentials."""
    user = User(
        username=username,
        email=email,
        lang_native="en",
        lang_learning="",
        full_name=None,
        image_url=None,
        leitner_interval_start=5,
        daily_goal=10,
    )
    session.add(user)
    session.commit()
    session.refresh(user)
    return user


@pytest.fixture
def test_user(client):
    """Create a unique test user per test and return (user, auth_headers). Avoids shared state and order-dependence."""
    suffix = uuid.uuid4().hex[:8]
    username = f"testuser_{suffix}"
    email = f"testuser_{suffix}@example.com"
    with Session(engine) as session:
        user = _create_user(
            session,
            username=username,
            email=email,
        )
        token = create_access_token(data={"sub": str(user.id)})
        headers = {"Authorization": f"Bearer {token}"}
        return user, headers


@pytest.fixture
def auth_headers(test_user):
    """Return headers dict with valid Bearer token (from test_user)."""
    _, headers = test_user
    return headers


@pytest.fixture
def admin_client(client: TestClient, monkeypatch) -> TestClient:
    """The client as the admin gateway (private.learnfromdata.ai) acting as an admin, for the
    shared admin pages at /api/v1/admin/lfd (lfd-admin)."""
    import uuid

    from app.core.config import settings

    tag = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        admin = User(username=f"gw_{tag}", email=f"gw_{tag}@example.com", lang_native="en",
                     lang_learning="", is_admin=True)
        session.add(admin)
        session.commit()
        email = admin.email
    key = "gateway-test-key-0123456789"
    monkeypatch.setattr(settings, "admin_gateway_key", key)
    monkeypatch.setattr(settings, "admin_gateway_user_email", email)
    client.headers["X-Admin-Gateway-Key"] = key
    client.admin_email = email
    return client
