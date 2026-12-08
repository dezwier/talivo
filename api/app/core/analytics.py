"""Analytics on the shared lfd-analytics: events in `lfd_events`, in Talivo's Postgres.

The phone sends its events to POST /api/v1/analytics/events; the admin's Analytics page reads the
figures. See learnfromdata shared/analytics/SPEC.md.
"""
from __future__ import annotations

from lfd_analytics import Analytics, analytics_tables
from sqlmodel import SQLModel

from app.core.database import engine

# Registered on the app metadata so tests (init_db) create it; production: migration 182.
analytics_tables(SQLModel.metadata)

analytics = Analytics(engine)
