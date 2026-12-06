import asyncio
import logging

from sqlalchemy import text
from sqlmodel import Session, SQLModel, create_engine

from app.core.config import settings

logger = logging.getLogger(__name__)

# Create database engine
# Railway provides DATABASE_URL automatically when you connect the database service
# Ensure the URL uses postgresql:// (not postgres://) for SQLAlchemy
db_url = settings.database_url
if db_url.startswith("postgres://"):
    # SQLAlchemy prefers postgresql:// over postgres://
    db_url = db_url.replace("postgres://", "postgresql://", 1)

logger.info("Connecting to database: %s...", db_url[:20])  # Log partial URL for debugging

# SQLite (e.g. tests) does not support pool_size, max_overflow, pool_recycle
if db_url.startswith("sqlite"):
    engine = create_engine(db_url, echo=False, connect_args={"check_same_thread": False})
else:
    engine = create_engine(
        db_url,
        echo=False,  # Set to False in production to reduce logs
        pool_pre_ping=True,  # Verify connections before using
        pool_size=10,  # Increased from 5 to handle more concurrent requests
        max_overflow=20,  # Increased from 10 to handle bursts
        pool_recycle=3600,  # Recycle connections after 1 hour
    )


def get_session():
    """Dependency for getting database sessions."""
    with Session(engine) as session:
        yield session


def init_db():
    """Create tables from SQLModel metadata. Used by tests; production uses Alembic."""
    SQLModel.metadata.create_all(engine)


async def check_connection() -> tuple[bool, str]:
    """
    Verify database connectivity (for readiness probes). Returns (ok, message).
    Runs the blocking DB call in a thread pool to avoid blocking the event loop.
    """
    if db_url.startswith("sqlite"):
        return True, ""
    try:
        await asyncio.wait_for(
            asyncio.get_event_loop().run_in_executor(None, _ping_db),
            timeout=3.0,
        )
        return True, ""
    except asyncio.TimeoutError:
        return False, "database timeout"
    except Exception as e:
        return False, str(e)


def _ping_db() -> None:
    """Run SELECT 1; raise on failure."""
    with engine.connect() as conn:
        conn.execute(text("SELECT 1"))

