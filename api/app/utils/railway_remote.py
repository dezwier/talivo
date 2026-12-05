"""
Railway runtime helpers for API cron/CLI commands: detect Railway, explain an unwritable
assets path, strip ``--railway-*`` flags.

``railway run`` only injects env vars locally; it does not mount volumes.
Concept images must be written where ``ASSETS_PATH`` is mounted (e.g. ``/data/assets``).
"""
from __future__ import annotations

import os
from typing import Sequence

from app.core.config import settings

ARCHIPELAGO_RAILWAY_REMOTE_ENV = "ARCHIPELAGO_RAILWAY_REMOTE"


def is_railway_runtime() -> bool:
    """True when this process is running on Railway (worker, web, or remote SSH)."""
    if os.environ.get(ARCHIPELAGO_RAILWAY_REMOTE_ENV) == "1":
        return True
    if os.environ.get("RAILWAY_ENVIRONMENT") or os.environ.get("RAILWAY_SERVICE_NAME"):
        return True
    db = (settings.database_url or "").lower()
    return "railway.internal" in db or "railway.app" in db


def strip_railway_cli_flags(argv: Sequence[str]) -> list[str]:
    """Remove flags that only apply to the local launcher, not the remote process."""
    skip = frozenset({"--on-railway", "--local-only"})
    out: list[str] = []
    i = 0
    n = len(argv)
    while i < n:
        arg = argv[i]
        if arg in skip:
            i += 1
            continue
        if arg == "--railway-service":
            i += 2
            continue
        if arg.startswith("--railway-service="):
            i += 1
            continue
        out.append(arg)
        i += 1
    return out


def assets_path_not_writable_hint(*, module: str) -> str:
    return (
        f" When ASSETS_PATH is set (e.g. /data/assets on Railway), volumes are only "
        f"available inside a deployed service — not via `railway run`. "
        f"Concept images use Cloudflare R2 (`python -m {module}` with R2 keys); "
        f"do not write them to a local volume."
    )
