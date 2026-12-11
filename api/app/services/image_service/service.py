"""
Image service for concept image generation and processing.

Concept images keep one version per AI image model (``versions.py`` has the rules).
"""
import io
import logging
import re
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Optional, Sequence, Set

import requests
from lfd_media.optimize import thumbnail_webp
from PIL import Image as PILImage
from sqlmodel import Session, select

# EXIF tag IDs for date/time
_EXIF_DATETIME_ORIGINAL = 36867
_EXIF_DATETIME = 306

from lfd_llm import LLMError

from app.core.config import settings
from app.core.database import engine
from app.core.exceptions import InfrastructureError, ValidationError
from app.core.llm import get_llm
from app.models.models import Concept, ConceptImage, Topic
from app.schemas.concept import GenerateImageRequest
from app.services.ai_model_service import current_model
from app.services.image_service.prompting import build_image_prompt
from app.services.image_service.versions import (
    IMAGE_CONTENT_TYPE,
    IMAGE_SUFFIX,
    concept_ids_with_any_version,
    concept_image_url,
    delete_versions,
    expected_asset_path,
    get_version,
    legacy_asset_path,
    local_asset_file,
    store_version,
)
from app.services.llm_service import usage_dict
from app.services.object_storage import asset_path_from_url, object_storage_enabled
from app.utils.assets_utils import ensure_concept_assets_directory

logger = logging.getLogger(__name__)

# Concept images and avatars are the shared standard WebP (learnfromdata shared/media/SPEC.md,
# "Formats"). Images stored before were <id>.jpg; the backfill converts them
# (scripts/convert_images_to_webp.py) and LEGACY_IMAGE_SUFFIXES' links redirect to the WebP.
LEGACY_IMAGE_SUFFIXES = (".jpg", ".jpeg", ".png")
# /assets/{id}.webp (or .jpg/.png from before the backfill) and /assets/{id}/{model}.webp.
_CONCEPT_IMAGE_PATH = re.compile(r"^/assets/(\d+)(?:\.(?:webp|jpe?g|png)|/[^/]+\.webp)$")


def concept_image_asset_path(concept_id: int) -> str:
    """The pre-versioning path /assets/{id}.webp (gpt-5-mini's version)."""
    return legacy_asset_path(concept_id)




def build_topic_description_for_concept(session: Session, concept_id: int) -> Optional[str]:
    """
    Topic context for image prompts (matches concept drawer: all linked topics, description preferred).
    """
    from app.models.concept_topic import ConceptTopic

    rows = session.exec(
        select(Topic.description, Topic.name)
        .join(ConceptTopic, ConceptTopic.topic_id == Topic.id)
        .where(ConceptTopic.concept_id == concept_id)
        .order_by(ConceptTopic.topic_id.asc())
    ).all()
    parts: list[str] = []
    for description_raw, name_raw in rows:
        description = (description_raw or "").strip()
        name = (name_raw or "").strip()
        if description:
            parts.append(description)
        elif name:
            parts.append(name)
    return "; ".join(parts) if parts else None


def resolve_concept_image_prompt_inputs(
    session: Session,
    concept: Concept,
    *,
    term: Optional[str] = None,
    description: Optional[str] = None,
    topic_description: Optional[str] = None,
) -> tuple[str, Optional[str], Optional[str]]:
    """Resolve term/description/topic text the same way as drawer + generate-preview."""
    resolved_term = (term or concept.term or "").strip()
    resolved_description = description if description is not None else concept.description
    if topic_description is not None:
        resolved_topic = topic_description
    else:
        resolved_topic = build_topic_description_for_concept(session, concept.id)
    return resolved_term, resolved_description, resolved_topic


def generate_concept_image(prompt: str, *, user_id: Any = None) -> tuple[bytes, dict[str, Any]]:
    """Generate a concept image with OpenAI (lfd-llm); a square WebP and its usage.

    Raises:
        InfrastructureError: If image generation fails
    """
    try:
        result = get_llm().image(prompt, feature="concept_image", size="1024x1024", user_id=user_id)
    except LLMError as e:
        logger.error("Image generation failed: %s", e)
        raise InfrastructureError(f"Failed to generate image: {e}") from e
    try:
        image_bytes = concept_image_webp(result.value)
    except Exception as e:
        raise InfrastructureError(f"Failed to process generated image: {e}") from e
    usage = usage_dict(result.usage)
    usage["images_generated"] = 1
    return image_bytes, usage


def extract_exif_photo_date(file_content: bytes) -> Optional[datetime]:
    """
    Extract the photo taken date/time from EXIF metadata in image bytes.
    Tries DateTimeOriginal first, then DateTime. Returns timezone-aware UTC.

    Args:
        file_content: Raw image file bytes

    Returns:
        Parsed datetime in UTC, or None if no valid EXIF date found
    """
    try:
        img = PILImage.open(io.BytesIO(file_content))
        exif = img.getexif()
        if exif is None:
            return None
        # Prefer DateTimeOriginal (when photo was taken), fallback to DateTime
        date_str = exif.get(_EXIF_DATETIME_ORIGINAL) or exif.get(_EXIF_DATETIME)
        if not date_str or not isinstance(date_str, str):
            return None
        # EXIF format: "YYYY:MM:DD HH:MM:SS"
        parsed = datetime.strptime(date_str.strip(), "%Y:%m:%d %H:%M:%S")
        # EXIF typically has no timezone; treat as UTC for consistent storage
        return parsed.replace(tzinfo=timezone.utc)
    except Exception as e:
        logger.debug("Could not extract EXIF date from image: %s", e)
        return None


# Size for images sent to the caption LLM only (in-memory, not saved)
CAPTION_IMAGE_SIZE = 200

# Edge of stored concept images (square cards). 1024 covers ~340 logical px @ 3x; larger uploads downscale.
CONCEPT_IMAGE_MAX_EDGE = 1024


def concept_image_webp(data: bytes) -> bytes:
    """A concept image as stored: the standard WebP, centre square, at most CONCEPT_IMAGE_MAX_EDGE."""
    return thumbnail_webp(data, side=CONCEPT_IMAGE_MAX_EDGE, square=True)


def resize_image_for_caption(image_bytes: bytes) -> bytes:
    """A CAPTION_IMAGE_SIZE square WebP for the caption LLM (smaller payload). Not saved."""
    try:
        return thumbnail_webp(image_bytes, side=CAPTION_IMAGE_SIZE, square=True)
    except Exception as e:
        raise ValidationError(f"Invalid image file: {str(e)}") from e


def process_uploaded_image(file_content: bytes) -> bytes:
    """An uploaded concept image as stored (concept_image_webp). Raises ValidationError if unreadable."""
    try:
        return concept_image_webp(file_content)
    except Exception as e:
        raise ValidationError(f"Invalid image file: {str(e)}") from e


def get_concept_image_path(concept_id: int) -> Path:
    """The local file of a concept's pre-versioning image (/assets/{id}.webp)."""
    return local_asset_file(concept_image_asset_path(concept_id))


def get_concept_image_url(
    concept_id: int, *, order: Optional[Sequence[str]] = None
) -> Optional[str]:
    """Public URL of the concept image a model ``order`` shows (default: the admin's newest
    first), or None when it has none. For many concepts use ``concept_image_urls`` (one query)."""
    return concept_image_url(concept_id, order=order)


def concept_has_on_disk_image(concept_id: int) -> bool:
    """True when the concept has an image (any model's version)."""
    with Session(engine) as session:
        return session.exec(
            select(ConceptImage.concept_id).where(ConceptImage.concept_id == concept_id).limit(1)
        ).first() is not None


def get_concept_ids_with_images() -> Set[int]:
    """Concept IDs that have an image (any model's version)."""
    return concept_ids_with_any_version()


def get_image_path_from_url(image_url: str) -> Optional[Path]:
    """
    Get the file path from an image URL.

    Args:
        image_url: The image URL (e.g., "/assets/123.webp" or "/assets/123/gpt-image-1.webp?v=…")

    Returns:
        Path to the image file, or None if URL format is not supported
    """
    path_part = asset_path_from_url(image_url)
    if not path_part:
        return None

    image_filename = path_part.replace("/assets/", "")
    root = ensure_concept_assets_directory()
    return root / image_filename


def _assets_publish_base() -> str:
    return (settings.assets_publish_base_url or "").strip().rstrip("/")


def concept_image_available_on_web_api(concept_id: int, asset_path: Optional[str] = None) -> bool:
    """True when GET/HEAD of the image (default /assets/{id}.webp) on the web API returns 200."""
    base = _assets_publish_base()
    if not base:
        return False
    url = f"{base}{asset_path or concept_image_asset_path(concept_id)}"
    try:
        resp = requests.head(url, timeout=30, allow_redirects=True)
        return resp.status_code == 200
    except requests.RequestException:
        return False


def concept_image_served_to_apps(concept_id: int, model: Optional[str] = None) -> bool:
    """True when admin/Flutter can load ``model``'s version (default: the current image model)."""
    model = model or current_model("image")
    with Session(engine) as session:
        version = get_version(session, concept_id, model)
        asset_path = expected_asset_path(session, concept_id, model)
    if object_storage_enabled():
        return version is not None
    if _assets_publish_base():
        return concept_image_available_on_web_api(concept_id, asset_path)
    return version is not None and local_asset_file(asset_path).is_file()


def publish_concept_image_to_web_api(concept_id: int, image_bytes: bytes) -> None:
    """POST generated image bytes to the web API so they land on the web ASSETS_PATH volume.
    The web API stores them as its current image model's version (an upload)."""
    base = _assets_publish_base()
    if not base:
        return
    url = f"{base}/api/v1/concept-image/upload/{concept_id}"
    headers: dict[str, str] = {}
    secret = (settings.api_client_secret or "").strip()
    if secret:
        headers["X-API-Key"] = secret
    files = {"file": (f"{concept_id}{IMAGE_SUFFIX}", image_bytes, IMAGE_CONTENT_TYPE)}
    try:
        resp = requests.post(url, headers=headers, files=files, timeout=120)
        resp.raise_for_status()
    except requests.RequestException as exc:
        raise InfrastructureError(
            f"Failed to publish concept image to web API ({url}): {exc}"
        ) from exc
    logger.info("Published concept %s image to web API (%s)", concept_id, base)


def persist_concept_image(
    concept_id: int,
    image_bytes: bytes,
    session: Optional[Session] = None,
    *,
    model: Optional[str] = None,
) -> Path:
    """Save ``model``'s version (default: the current image model) to R2 (when configured)
    or local disk / web publish."""
    model = model or current_model("image")
    if object_storage_enabled():
        return save_concept_image(concept_id, image_bytes, session=session, model=model)

    publish_base = _assets_publish_base()
    image_path: Path | None = None
    local_error: InfrastructureError | None = None
    try:
        image_path = save_concept_image(concept_id, image_bytes, session=session, model=model)
    except InfrastructureError as exc:
        local_error = exc
        if not publish_base:
            raise
        logger.warning(
            "Local concept image save failed for concept_id=%s (%s); using web publish",
            concept_id,
            exc,
        )
    if publish_base:
        publish_concept_image_to_web_api(concept_id, image_bytes)
        if not concept_image_served_to_apps(concept_id, model):
            raise InfrastructureError(
                f"Published concept {concept_id} image but the web API does not serve it"
            )
    if image_path is None and publish_base:
        with Session(engine) as lookup:
            return local_asset_file(expected_asset_path(lookup, concept_id, model))
    if image_path is None:
        if local_error is not None:
            raise local_error
        raise InfrastructureError(f"Failed to persist concept image {concept_id}")
    return image_path


def concept_image_write_confirmed(concept_id: int, model: Optional[str] = None) -> bool:
    """True when ``model``'s version (default: current) is reachable after generation."""
    return concept_image_served_to_apps(concept_id, model)


def save_concept_image(
    concept_id: int,
    image_bytes: bytes,
    session: Optional[Session] = None,
    *,
    model: Optional[str] = None,
) -> Path:
    """Persist ``model``'s version (default: the current image model) of a concept image (WebP)
    to R2 (required when configured) or local disk. Other models' versions stay."""
    return store_version(concept_id, model or current_model("image"), image_bytes, session=session)


def delete_concept_image_file(image_url: Optional[str]) -> bool:
    """Delete a concept's image, every model's version, given any of its /assets URLs.

    Other /assets files (not a concept image) are deleted as a single file.
    """
    if not image_url:
        return False
    path_part = asset_path_from_url(image_url) or ""
    match = _CONCEPT_IMAGE_PATH.match(path_part)
    if match:
        return delete_versions(int(match.group(1)))
    if object_storage_enabled() or not path_part:
        return False
    image_path = get_image_path_from_url(image_url)
    if image_path and image_path.exists():
        try:
            image_path.unlink()
            logger.info(f"Deleted image file: {image_path}")
            return True
        except Exception as e:
            logger.warning(f"Failed to delete image file {image_path}: {str(e)}")
    return False


def generate_concept_image_logic(
    session: Session,
    request: GenerateImageRequest,
    *,
    captured_usage: dict[str, Any] | None = None,
) -> Path:
    """
    Generate an image for a concept.

    This function:
    1. Validates concept exists
    2. Resolves term, description, topic_id, topic_description (with fallbacks)
    3. Builds prompt using build_image_prompt()
    4. Generates image using generate_concept_image()
    5. Saves image using save_concept_image()
    6. Updates concept in database
    7. Returns image path

    Args:
        session: Database session
        request: GenerateImageRequest with concept_id, term, description, topic_id, topic_description

    Returns:
        Path to the generated image file

    Raises:
        ValueError: For validation errors (concept not found, term missing, etc.)
        InfrastructureError: For image generation failures
    """
    # Verify concept exists and get concept data
    concept = session.get(Concept, request.concept_id)
    if not concept:
        raise ValueError(f"Concept with ID {request.concept_id} not found")

    term, description, topic_description = resolve_concept_image_prompt_inputs(
        session,
        concept,
        term=request.term,
        description=request.description,
        topic_description=request.topic_description,
    )
    if not term:
        raise ValueError("Term is required (either in request or concept)")

    prompt = build_image_prompt(
        term=term,
        description=description,
        topic_description=topic_description,
    )

    logger.info(f"Generating image for concept {request.concept_id} with prompt: {prompt[:200]}...")

    image_bytes = None
    try:
        image_bytes, token_usage = generate_concept_image(prompt)
        if captured_usage is not None:
            captured_usage.clear()
            captured_usage.update(token_usage)
    except (InfrastructureError, ValidationError):
        raise
    except Exception as e:
        logger.error(f"Failed to generate image: {str(e)}")
        raise InfrastructureError(f"Failed to generate image: {str(e)}")

    if not image_bytes:
        raise InfrastructureError("Image generation returned no data")

    # Stored as the version of the model that made it; other models' versions stay.
    made_by = str(token_usage.get("model_name") or current_model("image"))
    image_path = persist_concept_image(request.concept_id, image_bytes, session=session, model=made_by)
    return image_path

