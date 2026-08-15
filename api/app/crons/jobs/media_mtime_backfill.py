"""One-shot R2 → Postgres mtime backfill. Disabled by default after migration 154."""

from app.services.media_backfill import backfill_media_mtimes


def run(**_):
    backfill_media_mtimes()
    return 0
