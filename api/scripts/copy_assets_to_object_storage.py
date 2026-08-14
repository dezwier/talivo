#!/usr/bin/env python3
"""Copy local ASSETS_PATH files to S3/R2. Idempotent (skips keys that already exist).

Run on the API box (or via railway ssh), not as a cron:

  cd api && python scripts/copy_assets_to_object_storage.py
  python scripts/copy_assets_to_object_storage.py --dry-run
"""
from __future__ import annotations

import argparse
import os
import sys
from pathlib import Path

API_ROOT = Path(__file__).resolve().parents[1]
if str(API_ROOT) not in sys.path:
    sys.path.insert(0, str(API_ROOT))

os.environ.setdefault("DATABASE_URL", "sqlite:///./copy_assets.db")
os.environ.setdefault("SECRET_KEY", "copy-assets-script")
os.environ.setdefault("ENVIRONMENT", "development")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="List files that would be uploaded without writing.",
    )
    args = parser.parse_args(argv)

    from app.utils.assets_utils import get_assets_directory, reset_assets_directory_cache
    from app.services.object_storage import (
        content_type_for_path,
        object_exists,
        object_storage_enabled,
        put_public_bytes,
    )

    reset_assets_directory_cache()
    if not object_storage_enabled():
        print(
            "Object storage is not configured. Set AWS_S3_BUCKET, AWS_ACCESS_KEY_ID, "
            "AWS_SECRET_ACCESS_KEY, and AWS_ENDPOINT_URL.",
            file=sys.stderr,
        )
        return 1

    root = get_assets_directory()
    if not root.is_dir():
        print(f"Assets directory does not exist: {root}", file=sys.stderr)
        return 1

    uploaded = 0
    skipped = 0
    failed = 0
    for path in sorted(root.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(root).as_posix()
        asset_path = f"/assets/{rel}"
        if object_exists(asset_path):
            skipped += 1
            continue
        if args.dry_run:
            print(f"would upload {asset_path}")
            uploaded += 1
            continue
        try:
            put_public_bytes(asset_path, path.read_bytes(), content_type_for_path(rel))
            print(f"uploaded {asset_path}")
            uploaded += 1
        except Exception as exc:
            print(f"failed {asset_path}: {exc}", file=sys.stderr)
            failed += 1

    print(f"done uploaded={uploaded} skipped_existing={skipped} failed={failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
