"""
Run API cron/CLI commands on a Railway service via ``railway ssh``.

``railway run`` only injects env vars locally; it does not mount volumes.
Concept images must be written where ``ASSETS_PATH`` is mounted (e.g. ``/data/assets``).
"""
from __future__ import annotations

import os
import shlex
import shutil
import subprocess
import sys
from typing import Sequence

from app.core.config import settings
from app.utils.assets_utils import get_assets_directory

ARCHIPELAGO_RAILWAY_REMOTE_ENV = "ARCHIPELAGO_RAILWAY_REMOTE"
RAILWAY_ASSETS_SERVICE_ENV = "RAILWAY_ASSETS_SERVICE"


def is_railway_runtime() -> bool:
    """True when this process is running on Railway (worker, web, or remote SSH)."""
    if os.environ.get(ARCHIPELAGO_RAILWAY_REMOTE_ENV) == "1":
        return True
    if os.environ.get("RAILWAY_ENVIRONMENT") or os.environ.get("RAILWAY_SERVICE_NAME"):
        return True
    db = (settings.database_url or "").lower()
    return "railway.internal" in db or "railway.app" in db


def is_assets_path_writable() -> bool:
    """True if the configured assets root can be created and written."""
    if not settings.assets_path:
        return True
    root = get_assets_directory()
    try:
        root.mkdir(parents=True, exist_ok=True)
        probe = root / ".write_probe"
        probe.write_text("ok", encoding="utf-8")
        probe.unlink(missing_ok=True)
        return True
    except OSError:
        return False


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


def should_delegate_to_railway_ssh(
    *,
    local_only: bool,
    force_on_railway: bool,
) -> bool:
    if os.environ.get(ARCHIPELAGO_RAILWAY_REMOTE_ENV) == "1":
        return False
    if local_only:
        return False
    if force_on_railway:
        return True
    if not settings.assets_path:
        return False
    return not is_assets_path_writable()


def run_via_railway_ssh(
    module: str,
    argv: Sequence[str],
    *,
    service: str | None = None,
) -> int:
    """
    Execute ``python -m <module>`` inside the linked Railway service (``railway ssh``).
    """
    railway_bin = shutil.which("railway")
    if railway_bin is None:
        print(
            "ERROR: railway CLI not found. Install: https://docs.railway.com/guides/cli",
            file=sys.stderr,
        )
        return 1

    resolved_service = service or os.environ.get(RAILWAY_ASSETS_SERVICE_ENV)
    cmd: list[str] = [railway_bin, "ssh"]
    if resolved_service:
        cmd.extend(["-s", resolved_service])
    # Container WORKDIR is /app (see api/Dockerfile); ssh may not start there.
    # Unbuffered so per-concept lines show up over SSH instead of sitting in a pipe.
    remote = " ".join(
        ["cd /app && PYTHONUNBUFFERED=1 exec python -m", module, *[repr(a) for a in argv]]
    )
    cmd.extend(["--", "sh", "-c", remote])

    env = os.environ.copy()
    env[ARCHIPELAGO_RAILWAY_REMOTE_ENV] = "1"

    assets_path = settings.assets_path or "(repo assets/)"
    remote_argv = " ".join(shlex.quote(a) for a in argv)
    print(f"→ Railway  (local {assets_path} is not writable)", flush=True)
    if resolved_service:
        print(f"  service: {resolved_service}", flush=True)
    print(f"  python -m {module} {remote_argv}", flush=True)
    if not resolved_service:
        print(
            "  tip: railway link, or set RAILWAY_ASSETS_SERVICE / --railway-service",
            flush=True,
        )
    print("  connecting (SSH can sit here for a minute)…", flush=True)
    print(flush=True)
    return subprocess.call(cmd, env=env)


def assets_path_not_writable_hint(*, module: str) -> str:
    return (
        f" When ASSETS_PATH is set (e.g. /data/assets on Railway), volumes are only "
        f"available inside a deployed service — not via `railway run`. "
        f"Concept images use Cloudflare R2 (`python -m {module}` with R2 keys); "
        f"do not write them to a local volume."
    )
