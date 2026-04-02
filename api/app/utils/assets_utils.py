"""
Shared utilities for asset directory management.
"""
import logging
from pathlib import Path
from typing import Optional, List

from app.core.config import settings

logger = logging.getLogger(__name__)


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


def ensure_assets_directory(subdirectories: Optional[List[str]] = None) -> Path:
    """
    Ensure the assets root exists (and optional subdirs) and return the **assets root** path.

    Callers that write into a subfolder (e.g. ``report-screenshots``, ``audio``) must append
    that segment: ``ensure_assets_directory(["report-screenshots"]) / "report-screenshots" / file``.
    
    Args:
        subdirectories: Optional list of subdirectory names to create (e.g., ["audio", "images"])
    
    Returns:
        Path to the top-level assets directory (not the subdirectory)
    """
    assets_dir = get_assets_directory()
    
    # Ensure main directory exists
    assets_dir.mkdir(parents=True, exist_ok=True)
    
    # Ensure subdirectories exist if specified
    if subdirectories:
        for subdir in subdirectories:
            subdir_path = assets_dir / subdir
            subdir_path.mkdir(parents=True, exist_ok=True)
    
    logger.info(f"Using assets directory: {assets_dir}")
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

