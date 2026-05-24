"""
Pytest fixtures for API tests.

Environment must be set before importing app (database reads DATABASE_URL at import).
"""
import os
import tempfile
import uuid

# Set test environment before any app imports (Postgres CI sets USE_POSTGRES_FOR_TESTS=1 + DATABASE_URL).
if os.environ.get("USE_POSTGRES_FOR_TESTS", "") != "1":
    os.environ.setdefault("DATABASE_URL", "sqlite:///:memory:")
os.environ.setdefault("SECRET_KEY", "test-secret-key-for-pytest")
os.environ.setdefault("ENVIRONMENT", "development")  # Skip production CORS/SECRET checks
# Disable API key middleware so tests don't need X-API-Key
os.environ["API_CLIENT_SECRET"] = ""

# Load config first so .env is applied; then force test values (in case .env overrides)
import app.core.config as _config  # noqa: E402
_test_assets = os.path.join(tempfile.gettempdir(), "talivo_test_assets")
os.makedirs(_test_assets, exist_ok=True)
_config.settings.assets_path = _test_assets
if os.environ.get("USE_POSTGRES_FOR_TESTS", "") == "1":
    pg_url = os.environ.get("DATABASE_URL", "")
    if not pg_url:
        raise RuntimeError("USE_POSTGRES_FOR_TESTS requires DATABASE_URL")
    _config.settings.database_url = pg_url.replace("postgres://", "postgresql://", 1)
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
_USE_POSTGRES_FOR_TESTS = os.environ.get("USE_POSTGRES_FOR_TESTS", "") == "1"

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import text
from sqlmodel import Session, SQLModel, select

from app.main import app
from app.core.database import engine, init_db
from app.core.rate_limit import reset_rate_limiter_for_tests
from app.services.admin_cron_run_service import wait_for_background_admin_cron_threads_for_tests

from app.models.models import User, Language, UserAuthIdentity
from app.core.security import create_access_token


@pytest.fixture(scope="session")
def _ensure_env():
    """Ensure test env is set (already done at module load)."""
    yield


@pytest.fixture(autouse=True)
def _reset_db_between_tests():
    """Clear schema between tests (SQLite file or PostgreSQL when USE_POSTGRES_FOR_TESTS=1)."""
    import app.models.models  # noqa: F401 — register tables on SQLModel.metadata
    import app.models.admin_cron_run  # noqa: F401
    import app.models.app_setting  # noqa: F401

    from app.services.platform_config import reset_cache_for_tests

    # Prevent background admin-cron fallback threads from writing into dropped tables.
    wait_for_background_admin_cron_threads_for_tests()
    SQLModel.metadata.drop_all(engine)
    init_db()
    if _USE_POSTGRES_FOR_TESTS:
        with Session(engine) as session:
            for code, name in (
                ("en", "English (British)"),
                ("fr", "French"),
                ("nl", "Dutch"),
                ("lt", "Lithuanian"),
            ):
                if session.exec(select(Language).where(Language.code == code)).first() is None:
                    session.add(Language(code=code, name=name))
            if session.get(User, 1) is None:
                session.add(
                    User(
                        id=1,
                        username="seed_user_1",
                        email="seed_user_1@example.com",
                        password=User.hash_password("password123"),
                        lang_native="en",
                        lang_learning="",
                        full_name=None,
                        image_url=None,
                        leitner_interval_start=5,
                        daily_goal=10,
                        is_admin=False,
                    )
                )
            if session.get(User, 2) is None:
                session.add(
                    User(
                        id=2,
                        username="seed_user_2",
                        email="seed_user_2@example.com",
                        password=User.hash_password("password123"),
                        lang_native="en",
                        lang_learning="",
                        full_name=None,
                        image_url=None,
                        leitner_interval_start=5,
                        daily_goal=10,
                        is_admin=False,
                    )
                )
            session.commit()
            # Explicit id inserts do not always advance the Postgres sequence.
            # Keep autoincrement inserts (e.g. test_user fixture) collision-free.
            session.exec(
                text(
                    'SELECT setval(pg_get_serial_sequence(\'"user"\', \'id\'), '
                    '(SELECT COALESCE(MAX(id), 1) FROM "user"), true)'
                )
            )
            session.commit()
    reset_cache_for_tests()
    reset_rate_limiter_for_tests()
    yield
    wait_for_background_admin_cron_threads_for_tests()
    reset_cache_for_tests()
    reset_rate_limiter_for_tests()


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


def _create_user(session: Session, username: str, email: str, password: str = "password123") -> User:
    """Create a user and password identity. Caller must commit."""
    hashed = User.hash_password(password)
    user = User(
        username=username,
        email=email,
        password=hashed,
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
    session.add(
        UserAuthIdentity(
            user_id=user.id,
            provider="password",
            provider_user_id=str(user.id),
        )
    )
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
            password="password123",
        )
        token = create_access_token(data={"sub": str(user.id)})
        headers = {"Authorization": f"Bearer {token}"}
        return user, headers


@pytest.fixture
def auth_headers(test_user):
    """Return headers dict with valid Bearer token (from test_user)."""
    _, headers = test_user
    return headers
