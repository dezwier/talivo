"""
Shared utilities for asset directory management.
"""
import logging
from pathlib import Path
from typing import Optional, List

from app.core.config import settings

logger = logging.getLogger(__name__)
_resolved_assets_dir: Path | None = None
_warned_assets_fallback = False
_logged_assets_dir_once = False


def reset_assets_directory_cache() -> None:
    """Clear cached assets root (e.g. after changing ASSETS_PATH or fallback mode)."""
    global _resolved_assets_dir, _warned_assets_fallback, _logged_assets_dir_once
    _resolved_assets_dir = None
    _warned_assets_fallback = False
    _logged_assets_dir_once = False


def ensure_concept_assets_directory() -> Path:
    """
    Assets root for concept images/audio on disk.

    Does not fall back to repo ``assets/`` when ``ASSETS_PATH`` is set but not writable
    (e.g. ``/data/assets`` on Railway). Use ``railway ssh`` or ``--on-railway`` on prefill jobs.
    """
    return ensure_assets_directory(allow_local_fallback=False)


def get_assets_directory() -> Path:
    """
    Get the assets directory path.
    
    Uses ASSETS_PATH environment variable if set (for Railway volumes),
    otherwise falls back to api/assets directory.
    
    Returns:
        Path to the assets directory
    """
    # Check if ASSETS_PATH is configured (for Railway volumes)
    if settings.assets_path:
        assets_dir = Path(settings.assets_path)
    else:
        # Repo root /assets (matches Docker: WORKDIR /app + COPY assets -> /app/assets).
        # Must stay aligned with app.main static mount (uses this same function).
        api_root = Path(__file__).parent.parent.parent.parent
        assets_dir = api_root / "assets"
    
    return assets_dir


def ensure_assets_directory(
    subdirectories: Optional[List[str]] = None,
    *,
    allow_local_fallback: bool = True,
) -> Path:
    """
    Ensure the assets root exists (and optional subdirs) and return the **assets root** path.

    Callers that write into a subfolder (e.g. ``report-screenshots``, ``audio``) must append
    that segment: ``ensure_assets_directory(["report-screenshots"]) / "report-screenshots" / file``.
    
    Args:
        subdirectories: Optional list of subdirectory names to create (e.g., ["audio", "images"])
        allow_local_fallback: If True and ASSETS_PATH is configured but not writable, fall back to
            repo-local assets directory. If False, raise the original filesystem error.
    
    Returns:
        Path to the top-level assets directory (not the subdirectory)
    """
    global _resolved_assets_dir, _warned_assets_fallback, _logged_assets_dir_once

    assets_dir = _resolved_assets_dir or get_assets_directory()

    try:
        # Ensure main directory exists
        assets_dir.mkdir(parents=True, exist_ok=True)
    except OSError as exc:
        # Local fallback: when ASSETS_PATH points to a production mount (e.g. /data/assets)
        # that is not writable in local/dev, fall back to repository assets directory.
        if settings.assets_path and allow_local_fallback:
            api_root = Path(__file__).parent.parent.parent.parent
            fallback_assets_dir = api_root / "assets"
            if not _warned_assets_fallback:
                logger.warning(
                    "ASSETS_PATH %s is not writable (%s). Falling back to local assets dir %s",
                    assets_dir,
                    exc,
                    fallback_assets_dir,
                )
                _warned_assets_fallback = True
            assets_dir = fallback_assets_dir
            assets_dir.mkdir(parents=True, exist_ok=True)
        else:
            hint = ""
            if settings.assets_path:
                from app.utils.railway_remote import assets_path_not_writable_hint

                hint = assets_path_not_writable_hint(
                    module="app.crons.jobs.image_prefill"
                )
            raise OSError(
                f"Assets directory is not writable: {assets_dir} ({exc}).{hint}"
            ) from exc
    _resolved_assets_dir = assets_dir
    
    # Ensure subdirectories exist if specified
    if subdirectories:
        for subdir in subdirectories:
            subdir_path = assets_dir / subdir
            subdir_path.mkdir(parents=True, exist_ok=True)

    if not _logged_assets_dir_once:
        logger.info("Using assets directory: %s", assets_dir)
        _logged_assets_dir_once = True
    return assets_dir


def resolve_local_asset_path(asset_url: str) -> Optional[Path]:
    """
    Map a stored URL like /assets/report-screenshots/foo.jpg to an absolute filesystem path.
    Returns None if the URL is not under /assets or escapes the assets root.
    """
    if not asset_url or not asset_url.startswith("/assets/"):
        return None
    rel = asset_url[len("/assets/") :]
    if not rel or ".." in rel or rel.startswith("/"):
        return None
    root = get_assets_directory().resolve()
    full = (root / rel).resolve()
    try:
        full.relative_to(root)
    except ValueError:
        return None
    return full

