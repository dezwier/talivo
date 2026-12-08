"""Stored concept images and avatars to the shared standard WebP (learnfromdata shared/media/SPEC.md,
"Formats"), once, after the API writes WebP itself.

    python -m app.services.image_webp_backfill [--dry-run] [--objects-only] [--delete-old] [--workers N]

- ``assets/<concept_id>.jpg|jpeg|png`` -> ``assets/<concept_id>.webp``
- ``assets/users/<username>.jpg|jpeg|png`` -> ``assets/users/<username>.webp``, and ``users.image_url``
  pointing at the old file points at the WebP.

Converted with ``lfd_media.optimize.image_webp`` (same size, quality 85). Safe to re-run: a WebP newer
than its original is kept, so only what was added since (or failed) is converted. Report screenshots
(lfd-moderation keeps them lossless) and audio are left alone. ``--objects-only`` writes the WebP
copies without touching the database, e.g. before the code that reads them is deployed.

The originals stay unless ``--delete-old``: shipped app builds replay cached API responses with
``https://media.talivo.org/assets/<id>.jpg`` links, which the CDN answers straight from the bucket
(the API's /assets route redirects old links to the WebP, the CDN does not).
"""
from __future__ import annotations

import argparse
import logging
import re
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from datetime import datetime
from typing import Any, Optional

from lfd_media.optimize import image_webp, webp_name

logger = logging.getLogger(__name__)

# What the API stored as JPEG/PNG: concept images and avatars.
_CONVERTED = re.compile(r"^assets/(?:\d+|users/[^/]+)\.(?:jpg|jpeg|png)$", re.IGNORECASE)


@dataclass
class Plan:
    convert: list[str] = field(default_factory=list)  # originals without an up-to-date WebP
    done: list[str] = field(default_factory=list)  # originals whose WebP is already there
    skipped: list[str] = field(default_factory=list)  # other images under assets/ (left alone)


def plan(listing: list[tuple[str, Optional[datetime]]]) -> Plan:
    modified = dict(listing)
    result = Plan()
    for key, when in listing:
        if not key.lower().endswith((".jpg", ".jpeg", ".png")):
            continue
        if key.startswith("assets/report-screenshots/") or not _CONVERTED.match(key):
            result.skipped.append(key)
            continue
        webp = webp_name(key)
        if webp in modified and (when is None or modified[webp] is None or modified[webp] >= when):
            result.done.append(key)
        else:
            result.convert.append(key)
    return result


def _convert(store: Any, key: str) -> tuple[str, int, int]:
    data = store.get(key)
    if data is None:
        raise RuntimeError(f"{key} is gone")
    webp = image_webp(data)
    store.put(webp_name(key), webp, content_type="image/webp")
    return key, len(data), len(webp)


def _legacy_suffix(url: str) -> Optional[str]:
    path = url.split("?", 1)[0]
    for suffix in (".jpg", ".jpeg", ".png", ".JPG", ".JPEG", ".PNG"):
        if path.endswith(suffix):
            return suffix
    return None


def update_user_image_urls(webp_keys: set[str], *, dry_run: bool) -> int:
    """Point users.image_url at the WebP where it names an original that has one."""
    from sqlmodel import Session, select

    from app.core.database import engine
    from app.models.models import User
    from app.services.object_storage import asset_path_from_url, object_key_from_asset_path

    changed = 0
    with Session(engine) as session:
        for user in session.exec(select(User).where(User.image_url.is_not(None))).all():
            url = user.image_url or ""
            path = asset_path_from_url(url)
            suffix = _legacy_suffix(url)
            if not path or not suffix or webp_name(object_key_from_asset_path(path)) not in webp_keys:
                continue
            base, _, query = url.partition("?")
            user.image_url = base[: -len(suffix)] + ".webp" + (f"?{query}" if query else "")
            logger.info("users.image_url %s -> %s", url, user.image_url)
            session.add(user)
            changed += 1
        if dry_run:
            session.rollback()
        else:
            session.commit()
    return changed


def run(*, dry_run: bool, objects_only: bool, delete_old: bool, workers: int) -> dict[str, Any]:
    from app.services.object_storage import media_store, object_storage_enabled

    if not object_storage_enabled():
        raise SystemExit("No media bucket configured (MEDIA_BUCKET, MEDIA_ACCESS_KEY_ID, ...)")
    store = media_store()
    listing = [(key, when) for key, when in store.list("assets/")
               if not key.startswith(("assets/audio/", "assets/chat/"))]
    todo = plan(listing)
    stats: dict[str, Any] = {
        "dry_run": dry_run,
        "to_convert": len(todo.convert),
        "already_converted": len(todo.done),
        "left_alone": len(todo.skipped),
    }
    logger.info("Plan %s; left alone: %s", stats, todo.skipped[:20])

    converted: list[str] = []
    failed: list[str] = []
    before = after = 0
    if not dry_run and todo.convert:
        with ThreadPoolExecutor(max_workers=max(1, workers)) as pool:
            futures = {key: pool.submit(_convert, store, key) for key in todo.convert}
            for n, (key, future) in enumerate(futures.items(), 1):
                try:
                    _, old_size, new_size = future.result()
                except Exception:  # noqa: BLE001 - report it, keep the original, carry on
                    logger.exception("Could not convert %s", key)
                    failed.append(key)
                    continue
                converted.append(key)
                before += old_size
                after += new_size
                if n % 100 == 0:
                    logger.info("%d/%d converted", n, len(todo.convert))
    stats.update(converted=len(converted), failed=failed, bytes_before=before, bytes_after=after)

    have_webp = {webp_name(key) for key in todo.done + converted}
    if dry_run:
        have_webp |= {webp_name(key) for key in todo.convert}
    if not objects_only:
        stats["user_image_urls_updated"] = update_user_image_urls(have_webp, dry_run=dry_run)

    originals = todo.done + converted
    if delete_old:
        stats["originals_deleted"] = 0
        for key in originals:
            if dry_run:
                stats["originals_deleted"] += 1
            elif store.exists(webp_name(key)) and store.delete(key):
                stats["originals_deleted"] += 1
    else:
        stats["originals_kept"] = len(originals)
    logger.info("Image WebP backfill %s", stats)
    return stats


def main(argv: Optional[list[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--dry-run", action="store_true", help="count, change nothing")
    parser.add_argument("--objects-only", action="store_true", help="write the WebP files, not the database")
    parser.add_argument("--delete-old", action="store_true",
                        help="delete the JPEG/PNG originals once their WebP is there (breaks old CDN links)")
    parser.add_argument("--workers", type=int, default=4)
    args = parser.parse_args(argv)
    if args.delete_old and args.objects_only:
        parser.error("--delete-old needs the database step: drop --objects-only")
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    stats = run(dry_run=args.dry_run, objects_only=args.objects_only, delete_old=args.delete_old,
                workers=args.workers)
    return 1 if stats["failed"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
