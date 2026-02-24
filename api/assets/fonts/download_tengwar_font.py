#!/usr/bin/env python3
"""
Download FreeMonoTengwar font for Elvish (Tengwar) script display.
Uses Unicode PUA (U+E000–U+E07D) per Everson mapping.
Run from api/assets/fonts: python3 download_tengwar_font.py
"""
import urllib.request
import zipfile
from pathlib import Path

SCRIPT_DIR = Path(__file__).parent
# SourceForge project: Free Tengwar Font Project
FONT_ZIP_URL = "https://sourceforge.net/projects/freetengwar/files/TengwarFont/FreeMonoTengwar.2013-07-21.zip/download"
TENGWAR_DIR = SCRIPT_DIR / "tengwar"
TARGET_TTF = TENGWAR_DIR / "FreeMonoTengwar.ttf"
# Flutter app fonts (relative to api/assets/fonts)
APP_FONTS_DIR = SCRIPT_DIR.parent.parent.parent / "app" / "assets" / "fonts"


def download_font():
    """Download FreeMonoTengwar zip and extract TTF to api/assets/fonts/tengwar/."""
    TENGWAR_DIR.mkdir(exist_ok=True)
    if TARGET_TTF.exists():
        print(f"✓ Font already exists: {TARGET_TTF}")
        print(f"  Size: {TARGET_TTF.stat().st_size / 1024:.1f} KB")
        _copy_to_app_if_needed()
        return True

    zip_path = SCRIPT_DIR / "FreeMonoTengwar.2013-07-21.zip"
    print("Downloading FreeMonoTengwar font (SourceForge)...")
    try:
        req = urllib.request.Request(FONT_ZIP_URL)
        req.add_header("User-Agent", "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)")
        with urllib.request.urlopen(req, timeout=60) as response:
            with open(zip_path, "wb") as f:
                f.write(response.read())
    except Exception as e:
        print(f"✗ Error downloading: {e}")
        print("  Manual: get FreeMonoTengwar.2013-07-21.zip from https://sourceforge.net/projects/freetengwar/")
        print("  Extract and put FreeMonoTengwar.ttf into api/assets/fonts/tengwar/")
        return False

    # SourceForge may return HTML; check magic
    if zip_path.read_bytes()[:4] != b"PK\x03\x04":
        print("✗ Download did not return a zip file (SourceForge may require browser).")
        print("  Manual: download FreeMonoTengwar.2013-07-21.zip from")
        print("  https://sourceforge.net/projects/freetengwar/files/TengwarFont/")
        print("  Extract and put FreeMonoTengwar.ttf into api/assets/fonts/tengwar/")
        zip_path.unlink(missing_ok=True)
        return False

    try:
        with zipfile.ZipFile(zip_path, "r") as zf:
            ttf_names = [n for n in zf.namelist() if n.endswith(".ttf")]
            if not ttf_names:
                print("✗ No TTF found in zip")
                zip_path.unlink(missing_ok=True)
                return False
            name = ttf_names[0]
            zf.extract(name, TENGWAR_DIR)
            extracted = TENGWAR_DIR / name
            if extracted.resolve() != TARGET_TTF.resolve():
                extracted.rename(TARGET_TTF)
    except Exception as e:
        print(f"✗ Error extracting: {e}")
        if zip_path.exists():
            zip_path.unlink(missing_ok=True)
        return False
    if zip_path.exists():
        zip_path.unlink(missing_ok=True)

    print(f"✓ Successfully installed Tengwar font to {TARGET_TTF}")
    _copy_to_app_if_needed()
    return True


def _copy_to_app_if_needed():
    """Copy TTF to app/assets/fonts if the app directory exists."""
    if not APP_FONTS_DIR.is_dir() or not TARGET_TTF.exists():
        return
    app_ttf = APP_FONTS_DIR / "FreeMonoTengwar.ttf"
    if app_ttf.exists() and app_ttf.stat().st_size == TARGET_TTF.stat().st_size:
        return
    import shutil
    APP_FONTS_DIR.mkdir(parents=True, exist_ok=True)
    shutil.copy2(TARGET_TTF, app_ttf)
    print(f"✓ Copied to app: {app_ttf}")


if __name__ == "__main__":
    download_font()
