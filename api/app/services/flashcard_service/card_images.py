"""Card photos for print: read from the bucket or volume, downscaled, fetched in parallel."""
import base64
import logging
from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
from typing import Any, Dict, List, Optional, Tuple

from PIL import Image
from sqlmodel import Session, select

from app.models.models import Concept, Lemma
from app.services.flashcard_service.service import download_image
from app.services.image_service.service import get_image_path_from_url
from app.services.image_service.versions import concept_image_asset_paths
from app.services.object_storage import (
    get_object_bytes,
    object_storage_enabled,
    public_asset_url,
)

logger = logging.getLogger(__name__)


# A card photo is at most 80 mm wide (A7 plus bleed): 1000 px is over 300 dpi.
_PRINT_IMAGE_MAX_PX = 1000
_IMAGE_FETCH_WORKERS = 8


def _concept_image_bytes(asset_path: str) -> Optional[bytes]:
    """Photo bytes straight from the bucket or the volume; over HTTP only from a public origin.

    Never ask this API for its own /assets: the export would wait on itself.
    """
    if object_storage_enabled():
        try:
            data = get_object_bytes(asset_path)
            if data:
                return data
        except Exception as e:
            logger.warning("Bucket read failed for %s: %s", asset_path, e)
    else:
        local = get_image_path_from_url(asset_path)
        if local is not None and local.is_file():
            return local.read_bytes()
    url = public_asset_url(asset_path)
    if url and url.startswith(("http://", "https://")):
        img = download_image(url)
        if img is not None:
            return img.getvalue()
    return None


def _print_image_base64(data: bytes) -> Optional[str]:
    """Downscale to print size and re-encode as JPEG, so the PDF stays small and renders fast."""
    try:
        with Image.open(BytesIO(data)) as im:
            im = im.convert("RGB")
            im.thumbnail((_PRINT_IMAGE_MAX_PX, _PRINT_IMAGE_MAX_PX), Image.LANCZOS)
            out = BytesIO()
            im.save(out, format="JPEG", quality=85, optimize=True)
            return base64.b64encode(out.getvalue()).decode("ascii")
    except Exception as e:
        logger.warning("Could not prepare card image: %s", e)
        return None


def load_concept_images(
    concepts: List[Tuple[Concept, List[Lemma]]],
    asset_paths: Dict[int, str],
) -> Dict[int, str]:
    """Concept id -> base64 JPEG for every concept with a photo, fetched in parallel.

    ``asset_paths``: concept id -> the /assets path of the image version to print.
    """

    def one(concept: Concept) -> Tuple[int, Optional[str]]:
        path = asset_paths.get(concept.id)
        data = _concept_image_bytes(path) if path else None
        return concept.id, _print_image_base64(data) if data else None

    with ThreadPoolExecutor(max_workers=_IMAGE_FETCH_WORKERS) as pool:
        results = pool.map(one, [c for c, _ in concepts])
    return {cid: b64 for cid, b64 in results if b64}


def attach_images(session: Session, sides: List[Dict[str, Any]]) -> None:
    """Fill ``image_base64`` of sides that have none yet (both sides of a card share it)."""
    want = sorted({s["concept_id"] for s in sides if s.get("concept_id") and not s.get("image_base64")})
    if not want:
        return
    concepts = [c for c in session.exec(select(Concept).where(Concept.id.in_(want))).all()]
    images = load_concept_images(
        [(c, []) for c in concepts], concept_image_asset_paths(session, want)
    )
    for side in sides:
        if side.get("concept_id") in images and not side.get("image_base64"):
            side["image_base64"] = images[side["concept_id"]]


def drop_images(sides: List[Dict[str, Any]]) -> None:
    """Free the photos of sides already printed (a large export holds one part at a time)."""
    for side in sides:
        if side:
            side.pop("image_base64", None)
