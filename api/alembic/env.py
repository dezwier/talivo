"""Alembic environment: the shared lfd-api migrations helper on the app's engine and models."""
from pathlib import Path

from lfd_api.migrations import load_env, run_migrations

# Before the settings are read, so `cd api && alembic upgrade head` uses api/.env.
load_env(Path(__file__).resolve().parent.parent / ".env")

import app.models.models  # noqa: E402,F401  (registers every table for autogenerate)
from alembic import context  # noqa: E402
from app.core.database import engine  # noqa: E402

run_migrations(context, engine)
