"""Human-readable DATABASE_URL summary for cron console output.

Jobs print this on startup so an operator can see which database a run is about
to touch. Credentials are never included.
"""

from urllib.parse import urlparse

__all__ = ["db_target_line"]


def db_target_line(database_url: str) -> str:
    if not database_url.strip():
        return "DATABASE_URL is empty — set it to your Railway Postgres URL (e.g. in api/.env)."
    if database_url.strip().lower().startswith("sqlite"):
        return f"SQLite: {database_url[:60]}{'…' if len(database_url) > 60 else ''}"
    try:
        normalized = database_url.replace("postgresql+asyncpg://", "postgresql://")
        parsed = urlparse(normalized)
        host = parsed.hostname or "?"
        name = (parsed.path or "").lstrip("/") or "?"
        return f"Postgres host={host!r} database={name!r}"
    except Exception:
        return "DATABASE_URL set (could not parse for display)."
