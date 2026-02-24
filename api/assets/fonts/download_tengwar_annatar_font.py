#!/usr/bin/env python3
"""
Download Tengwar Annatar (italic) font for Elvish Ring-style script display.
Uses Dan Smith key-binding encoding (same as the One Ring inscription).
Source: https://github.com/luxcem/ttf-tengwar-annatar
Run from api/assets/fonts: python3 download_tengwar_annatar_font.py
"""
import urllib.request
from pathlib import Path

SCRIPT_DIR = Path(__file__).parent
# Tengwar Annatar Italic (Ring inscription style)
FONT_URL = "https://raw.githubusercontent.com/luxcem/ttf-tengwar-annatar/main/tngani.ttf"
TENGWAR_DIR = SCRIPT_DIR / "tengwar"
TARGET_TTF = TENGWAR_DIR / "TengwarAnnatar.ttf"
APP_FONTS_DIR = SCRIPT_DIR.parent.parent.parent / "app" / "assets" / "fonts"


def download_font():
    """Download tngani.ttf and save as TengwarAnnatar.ttf in api and app."""
    TENGWAR_DIR.mkdir(exist_ok=True)
    if TARGET_TTF.exists():
        print(f"✓ Font already exists: {TARGET_TTF}")
        _copy_to_app_if_needed()
        return True

    print("Downloading Tengwar Annatar (tngani.ttf) from GitHub...")
    try:
        req = urllib.request.Request(FONT_URL)
        req.add_header("User-Agent", "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)")
        with urllib.request.urlopen(req, timeout=30) as response:
            data = response.read()
    except Exception as e:
        print(f"✗ Error downloading: {e}")
        print("  Manual: download tngani.ttf from https://github.com/luxcem/ttf-tengwar-annatar")
        print("  Save as api/assets/fonts/tengwar/TengwarAnnatar.ttf")
        return False

    if len(data) < 1000:
        print("✗ Download too small, not a valid TTF")
        return False

    TARGET_TTF.write_bytes(data)
    print(f"✓ Installed Tengwar Annatar to {TARGET_TTF}")
    _copy_to_app_if_needed()
    return True


def _copy_to_app_if_needed():
    if not APP_FONTS_DIR.is_dir() or not TARGET_TTF.exists():
        return
    app_ttf = APP_FONTS_DIR / "TengwarAnnatar.ttf"
    if app_ttf.exists() and app_ttf.stat().st_size == TARGET_TTF.stat().st_size:
        return
    import shutil
    APP_FONTS_DIR.mkdir(parents=True, exist_ok=True)
    shutil.copy2(TARGET_TTF, app_ttf)
    print(f"✓ Copied to app: {app_ttf}")


if __name__ == "__main__":
    download_font()
