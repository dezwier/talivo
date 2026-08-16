"""
Image service for concept image generation and processing.
"""
import logging
import base64
import io
import requests
from pathlib import Path
from typing import Any, Optional, Set

from PIL import Image as PILImage, ImageOps
from sqlmodel import Session, select
from datetime import datetime, timezone
import time

# EXIF tag IDs for date/time
_EXIF_DATETIME_ORIGINAL = 36867
_EXIF_DATETIME = 306

from app.core.config import settings
from app.core.database import engine
from app.services.object_storage import (
    asset_path_from_url,
    delete_object,
    object_exists,
    object_storage_enabled,
    public_asset_url,
    put_public_bytes,
)
from app.services.platform_config import get_gemini_image_model
from app.utils.assets_utils import ensure_assets_directory, ensure_concept_assets_directory
from app.models.models import Concept, Topic
from app.schemas.concept import GenerateImageRequest
from app.core.exceptions import InfrastructureError, ValidationError
from app.services.image_service_prompting import (
    build_image_prompt,
    crop_to_square_and_resize,
    crop_to_square_resize_cap,
)

logger = logging.getLogger(__name__)

IMAGEN_ULTRA_MODEL_NAME = "imagen-4.0-ultra-generate-001"
# Published Imagen 4 Ultra standard rate (per output image); see Google Cloud / Gemini pricing.
IMAGEN_ULTRA_COST_USD_PER_IMAGE = 0.06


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


def generate_image_with_gemini(prompt: str) -> tuple[bytes, dict[str, Any]]:
    """
    Generate an image using Google's Gemini Imagen API.
    
    Uses the OpenAI-compatible endpoint for image generation.
    
    Args:
        prompt: The image generation prompt
        
    Returns:
        Tuple of (image bytes, usage dict with cost_usd and model_name).

    Raises:
        InfrastructureError: If image generation fails
    """
    api_key = settings.google_gemini_api_key
    if not api_key:
        raise InfrastructureError(
            "Google Gemini API key not configured. Please set GOOGLE_GEMINI_API_KEY environment variable."
        )
    
    # Use Gemini's native API endpoint for image generation (OpenAI-compatible format)
    # Note: Imagen currently only available via OpenAI-compatible endpoint
    base_url = "https://generativelanguage.googleapis.com/v1beta/openai/images/generations"
    model_name = get_gemini_image_model()
    
    # Use both query parameter (like other Gemini endpoints) and Authorization header (required by endpoint)
    headers = {
        "Authorization": f"Bearer {api_key}",
        "Content-Type": "application/json"
    }
    
    # 1024 = Imagen 1K square: matches CONCEPT_IMAGE_MAX_EDGE (tuned for ~3x iPhone card sizes; no wasteful 2K pipeline).
    payload = {
        "model": model_name,
        "prompt": prompt,
        "n": 1,
        "response_format": "b64_json",
        "size": "1024x1024",
    }

    try:
        logger.info(f"Generating image with Gemini Imagen model: {model_name}")
        logger.info(f"Request URL: {base_url}?key=***")
        logger.info("Request payload: %s", {**payload, "prompt": f"{prompt[:120]}..."})
        response = requests.post(
            f"{base_url}?key={api_key}",
            json=payload,
            headers=headers,
            timeout=60,
        )
        logger.info(f"Gemini API response status: {response.status_code}")
        logger.info(f"Gemini API response headers: {dict(response.headers)}")

        if not response.ok:
            try:
                error_data = response.json()
                logger.error(f"Gemini API HTTP error response: {error_data}")
                error_info = error_data.get("error", {})
                if isinstance(error_info, dict):
                    error_msg = error_info.get("message", f"HTTP {response.status_code}: {response.text[:200]}")
                else:
                    error_msg = str(error_info) if error_info else f"HTTP {response.status_code}: {response.text[:200]}"
                raise Exception(f"Gemini API error: {error_msg}")
            except ValueError:
                raise Exception(f"Gemini API HTTP error {response.status_code}: {response.text[:500]}") from None

        response.raise_for_status()
        data = response.json()
        
        # Log the full response structure for debugging
        logger.info(f"Gemini API response structure: {list(data.keys())}")
        logger.info(f"Gemini API full response: {data}")
        
        # Check for error in response first
        if "error" in data:
            error_info = data.get("error", {})
            error_msg = error_info.get("message", "Unknown error") if isinstance(error_info, dict) else str(error_info)
            logger.error(f"Gemini API returned error: {error_info}")
            raise Exception(f"Gemini API error: {error_msg}")
        
        # Check if response only contains model name (indicates an error or incomplete response)
        # This can happen if the API key doesn't have image generation access, quota exceeded, or model not available
        if len(data) == 1 and "model" in data and "data" not in data:
            error_detail = (
                f"Gemini API returned incomplete response (only model name). "
                f"Full response: {data}. "
                f"This may indicate: (1) API key doesn't have image generation access, "
                f"(2) Quota exceeded, (3) Model not available, or (4) Authentication issue. "
                f"Response status was {response.status_code}."
            )
            logger.error(error_detail)
            raise Exception(error_detail)
        
        # Log the response structure for debugging
        if "data" in data:
            logger.debug(f"Gemini API data array length: {len(data.get('data', []))}")
        else:
            logger.warning(f"Gemini API response missing 'data' field. Full response: {data}")
        
        # Extract base64 encoded image
        if "data" not in data or len(data["data"]) == 0:
            error_detail = f"No image data in response. Response keys: {list(data.keys())}. Full response: {data}"
            logger.error(error_detail)
            raise Exception(error_detail)
        
        # Check if b64_json is present
        if "b64_json" not in data["data"][0]:
            error_detail = f"Response data missing 'b64_json' field. Available keys: {list(data['data'][0].keys())}"
            logger.error(error_detail)
            raise Exception(error_detail)
        
        image_b64 = data["data"][0]["b64_json"]
        image_bytes = base64.b64decode(image_b64)

        img = PILImage.open(io.BytesIO(image_bytes))
        img = ImageOps.exif_transpose(img)
        if img.mode != "RGB":
            img = img.convert("RGB")
        img = crop_to_square_resize_cap(img, CONCEPT_IMAGE_MAX_EDGE)
        image_bytes = encode_concept_jpeg(img)
        usage: dict[str, Any] = {
            "model_name": model_name,
            "images_generated": 1,
            "cost_usd": IMAGEN_ULTRA_COST_USD_PER_IMAGE,
            "cost_breakdown_usd": {
                "imagen_output_usd": IMAGEN_ULTRA_COST_USD_PER_IMAGE,
                "total_usd": IMAGEN_ULTRA_COST_USD_PER_IMAGE,
            },
            "prompt_tokens": 0,
            "output_tokens": 0,
            "total_tokens": 0,
            "cached_content_token_count": 0,
            "thoughts_token_count": 0,
            "pricing_reference": "https://cloud.google.com/vertex-ai/generative-ai/pricing",
        }
        return image_bytes, usage

    except requests.exceptions.RequestException as e:
        error_msg = f"Gemini API request failed: {str(e)}"
        if hasattr(e, 'response') and e.response is not None:
            try:
                error_data = e.response.json()
                error_msg += f" - Response: {error_data}"
                logger.error(f"Gemini API error response: {error_data}")
            except:
                error_msg += f" - Status: {e.response.status_code}, Body: {e.response.text[:500]}"
                logger.error(f"Gemini API error (non-JSON): Status {e.response.status_code}, Body: {e.response.text[:500]}")
        logger.error(error_msg)
        raise InfrastructureError(f"Failed to generate image with Gemini: {error_msg}")
    except Exception as e:
        logger.error(f"Failed to process Gemini image response: {str(e)}")
        # Include more context in the error message
        error_detail = str(e)
        if "No image data in response" in error_detail:
            error_detail += ". The Gemini API may have returned an error or unexpected response format."
        raise InfrastructureError(f"Failed to generate image: {error_detail}")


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


# Size for images sent to Gemini caption API only (in-memory, not saved)
CAPTION_IMAGE_SIZE = 200

# Max edge for stored concept images. 1024 covers ~340 logical px @ 3x (iPhone-class cards); larger uploads downscale.
CONCEPT_IMAGE_MAX_EDGE = 1024


def encode_concept_jpeg(img: PILImage.Image) -> bytes:
    """Encode as JPEG tuned for sharpness on phone screens (4:4:4 chroma, moderate file size)."""
    if img.mode != "RGB":
        img = img.convert("RGB")
    output = io.BytesIO()
    img.save(output, format="JPEG", quality=92, subsampling=0, optimize=True)
    return output.getvalue()


def resize_image_for_caption(image_bytes: bytes) -> bytes:
    """
    Resize image to CAPTION_IMAGE_SIZE x CAPTION_IMAGE_SIZE JPEG in memory only.
    Used on-the-fly for caption generation (smaller payload to Gemini). Not saved.
    """
    try:
        img = PILImage.open(io.BytesIO(image_bytes))
        img = ImageOps.exif_transpose(img)
        if img.mode != "RGB":
            img = img.convert("RGB")
        img = crop_to_square_and_resize(img, target_size=CAPTION_IMAGE_SIZE)
        output = io.BytesIO()
        img.save(output, format="JPEG", quality=80)
        return output.getvalue()
    except Exception as e:
        raise ValidationError(f"Invalid image file: {str(e)}") from e


def process_uploaded_image(file_content: bytes) -> bytes:
    """
    Process an uploaded image file: validate, apply EXIF correction, and resize.
    Result is saved as a square JPEG with edge length at most CONCEPT_IMAGE_MAX_EDGE.

    Args:
        file_content: Raw image file bytes

    Returns:
        Processed image bytes (square JPEG)

    Raises:
        ValidationError: If image processing fails
    """
    try:
        img = PILImage.open(io.BytesIO(file_content))
        # Apply EXIF orientation correction to preserve original orientation
        img = ImageOps.exif_transpose(img)
        # Convert to RGB if necessary (handles RGBA, P, etc.)
        if img.mode != 'RGB':
            img = img.convert('RGB')
    except Exception as e:
        raise ValidationError(f"Invalid image file: {str(e)}")
    
    img = crop_to_square_resize_cap(img, CONCEPT_IMAGE_MAX_EDGE)
    return encode_concept_jpeg(img)


# Report screenshots: preserve aspect ratio (no square crop). Only downscale if a side
# exceeds this cap to bound memory and storage (LANCZOS, proportional).
MAX_REPORT_SCREENSHOT_DIM = 8192


def _resize_report_image_if_too_large(img: PILImage.Image, max_dim: int) -> PILImage.Image:
    w, h = img.size
    if max(w, h) <= max_dim:
        return img
    scale = max_dim / max(w, h)
    new_w = max(1, int(round(w * scale)))
    new_h = max(1, int(round(h * scale)))
    return img.resize((new_w, new_h), PILImage.Resampling.LANCZOS)


def process_report_screenshot_image(file_content: bytes) -> bytes:
    """
    Prepare a content-report screenshot for storage: EXIF orientation, preserve aspect
    ratio and full resolution (no square crop). Saved as PNG for lossless quality.

    Only if width or height exceeds MAX_REPORT_SCREENSHOT_DIM is the image scaled down
    proportionally (LANCZOS); otherwise dimensions are unchanged.

    Args:
        file_content: Raw image bytes (JPEG, PNG, WebP, etc. supported by Pillow)

    Returns:
        PNG image bytes

    Raises:
        ValidationError: If the file is not a valid image
    """
    try:
        img = PILImage.open(io.BytesIO(file_content))
        img = ImageOps.exif_transpose(img)
        if img.mode == "P":
            img = img.convert("RGBA")
        elif img.mode == "CMYK":
            img = img.convert("RGB")
        elif img.mode not in ("RGB", "RGBA", "LA"):
            img = img.convert("RGB")
        img = _resize_report_image_if_too_large(img, MAX_REPORT_SCREENSHOT_DIM)
    except Exception as e:
        raise ValidationError(f"Invalid image file: {str(e)}") from e

    output = io.BytesIO()
    # Lossless PNG; compress_level 6 balances size vs. speed (still lossless).
    img.save(output, format="PNG", compress_level=6)
    return output.getvalue()


def get_concept_image_path(concept_id: int) -> Path:
    """
    Get the file path for a concept's image file.
    
    Args:
        concept_id: The concept ID
        
    Returns:
        Path to the image file
    """
    assets_dir = ensure_concept_assets_directory()
    return assets_dir / f"{concept_id}.jpg"


def get_concept_image_url(concept_id: int, *, version: Optional[int] = None) -> Optional[str]:
    """
    Public image URL for a concept, or None if there is no image.

    When R2 is configured, `version` is concept.image_mtime (looked up if omitted).
    Otherwise existence and cache-bust come from the local JPEG.
    """
    if object_storage_enabled():
        mtime = version if version is not None else _read_concept_image_mtime(concept_id)
        if not mtime:
            return None
        return public_asset_url(f"/assets/{concept_id}.jpg", version=mtime)
    path = get_concept_image_path(concept_id)
    if not path.exists():
        return None
    mtime = int(path.stat().st_mtime)
    return public_asset_url(f"/assets/{concept_id}.jpg", version=mtime)


def _read_concept_image_mtime(concept_id: int) -> Optional[int]:
    with Session(engine) as session:
        concept = session.get(Concept, concept_id)
        return None if concept is None else concept.image_mtime


def _stamp_concept_image_mtime(
    concept_id: int, mtime: int, session: Optional[Session] = None
) -> None:
    owns = session is None
    sess = Session(engine) if owns else session
    try:
        concept = sess.get(Concept, concept_id)
        if concept is None:
            return
        concept.image_mtime = mtime
        sess.add(concept)
        # Always commit. FastAPI's get_session() rolls back on exit, so a
        # flush-only stamp is lost and JSON keeps serving the old ?v= URL.
        sess.commit()
    finally:
        if owns:
            sess.close()


def _clear_concept_image_mtime(concept_id: int, session: Optional[Session] = None) -> None:
    owns = session is None
    sess = Session(engine) if owns else session
    try:
        concept = sess.get(Concept, concept_id)
        if concept is None:
            return
        concept.image_mtime = None
        sess.add(concept)
        sess.commit()
    finally:
        if owns:
            sess.close()


def concept_has_on_disk_image(concept_id: int) -> bool:
    """True when the concept has an image (R2 index or local file)."""
    if object_storage_enabled():
        return _read_concept_image_mtime(concept_id) is not None
    return get_concept_image_path(concept_id).exists()


def get_concept_ids_with_images() -> Set[int]:
    """Concept IDs that have an image (Postgres mtime when R2 is on, else disk glob)."""
    if object_storage_enabled():
        with Session(engine) as session:
            rows = session.exec(select(Concept.id).where(Concept.image_mtime.isnot(None))).all()
            return {int(row) for row in rows if row is not None}
    assets_dir = ensure_concept_assets_directory()
    result: Set[int] = set()
    for p in assets_dir.glob("*.jpg"):
        try:
            result.add(int(p.stem))
        except ValueError:
            continue
    return result


def get_image_path_from_url(image_url: str) -> Optional[Path]:
    """
    Get the file path from an image URL.
    
    Args:
        image_url: The image URL (e.g., "/assets/123.jpg" or "/assets/123.jpg?v=…")
        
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


def concept_image_available_on_web_api(concept_id: int) -> bool:
    """True when GET/HEAD /assets/{id}.jpg on the web API returns 200."""
    base = _assets_publish_base()
    if not base:
        return False
    url = f"{base}/assets/{concept_id}.jpg"
    try:
        resp = requests.head(url, timeout=30, allow_redirects=True)
        return resp.status_code == 200
    except requests.RequestException:
        return False


def sync_local_concept_image_to_web_api(concept_id: int) -> None:
    """Upload an existing worker-local JPEG to the web API volume."""
    path = get_concept_image_path(concept_id)
    if not path.is_file():
        raise InfrastructureError(f"No local image to sync for concept {concept_id}")
    publish_concept_image_to_web_api(concept_id, path.read_bytes())


def concept_image_served_to_apps(concept_id: int) -> bool:
    """True when admin/Flutter can load the concept image."""
    if object_storage_enabled():
        return object_exists(f"/assets/{concept_id}.jpg") or (
            _read_concept_image_mtime(concept_id) is not None
        )
    if _assets_publish_base():
        return concept_image_available_on_web_api(concept_id)
    return concept_has_on_disk_image(concept_id)


def publish_concept_image_to_web_api(concept_id: int, image_bytes: bytes) -> None:
    """POST generated JPEG bytes to the web API so they land on the web ASSETS_PATH volume."""
    base = _assets_publish_base()
    if not base:
        return
    url = f"{base}/api/v1/concept-image/upload/{concept_id}"
    headers: dict[str, str] = {}
    secret = (settings.api_client_secret or "").strip()
    if secret:
        headers["X-API-Key"] = secret
    files = {"file": (f"{concept_id}.jpg", image_bytes, "image/jpeg")}
    try:
        resp = requests.post(url, headers=headers, files=files, timeout=120)
        resp.raise_for_status()
    except requests.RequestException as exc:
        raise InfrastructureError(
            f"Failed to publish concept image to web API ({url}): {exc}"
        ) from exc
    logger.info("Published concept %s image to web API (%s)", concept_id, base)


def persist_concept_image(
    concept_id: int, image_bytes: bytes, session: Optional[Session] = None
) -> Path:
    """Save a concept image to R2 (when configured) or local disk / web publish."""
    if object_storage_enabled():
        return save_concept_image(concept_id, image_bytes, session=session)

    publish_base = _assets_publish_base()
    image_path: Path | None = None
    local_error: InfrastructureError | None = None
    try:
        image_path = save_concept_image(concept_id, image_bytes, session=session)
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
        if not concept_image_available_on_web_api(concept_id):
            raise InfrastructureError(
                f"Published concept {concept_id} image but web API /assets/{concept_id}.jpg "
                "is still missing"
            )
    if image_path is None and publish_base:
        return get_concept_image_path(concept_id)
    if image_path is None:
        if local_error is not None:
            raise local_error
        raise InfrastructureError(f"Failed to persist concept image {concept_id}")
    return image_path


def concept_image_write_confirmed(concept_id: int) -> bool:
    """True when a concept image is reachable by admin/Flutter after generation."""
    return concept_image_served_to_apps(concept_id)


def save_concept_image(
    concept_id: int, image_bytes: bytes, session: Optional[Session] = None
) -> Path:
    """Persist concept JPEG to R2 (required when configured) or local disk."""
    mtime = int(time.time())
    if object_storage_enabled():
        put_public_bytes(f"/assets/{concept_id}.jpg", image_bytes, "image/jpeg")
        _stamp_concept_image_mtime(concept_id, mtime, session=session)
        return Path(f"{concept_id}.jpg")

    image_path = get_concept_image_path(concept_id)

    if image_path.exists():
        try:
            image_path.unlink()
            logger.info(f"Removed existing file {image_path} before overwriting")
        except Exception as e:
            logger.warning(f"Failed to remove existing file {image_path}: {str(e)}, will attempt to overwrite anyway")

    try:
        with open(image_path, "wb") as f:
            f.write(image_bytes)
        logger.info(f"Saved image to {image_path}")
    except Exception as e:
        logger.error(f"Failed to save image to {image_path}: {str(e)}")
        raise InfrastructureError(f"Failed to save image: {str(e)}")

    _stamp_concept_image_mtime(concept_id, mtime, session=session)
    return image_path


def delete_concept_image_file(image_url: Optional[str]) -> bool:
    """Delete a concept image from R2 and/or local disk."""
    if not image_url:
        return False

    path_part = asset_path_from_url(image_url)
    deleted = False
    if path_part and path_part.startswith("/assets/") and path_part.endswith(".jpg"):
        stem = path_part.rsplit("/", 1)[-1].removesuffix(".jpg")
        if stem.isdigit():
            _clear_concept_image_mtime(int(stem))
            if object_storage_enabled():
                deleted = delete_object(path_part) or deleted

    if object_storage_enabled():
        return deleted

    image_path = get_image_path_from_url(image_url)
    if image_path and image_path.exists():
        try:
            image_path.unlink()
            logger.info(f"Deleted image file: {image_path}")
            deleted = True
        except Exception as e:
            logger.warning(f"Failed to delete image file {image_path}: {str(e)}")
    return deleted


def process_user_profile_image(file_content: bytes) -> bytes:
    """
    Process an uploaded user profile image file: validate, apply EXIF correction, and resize to small format.
    
    Args:
        file_content: Raw image file bytes
        
    Returns:
        Processed image bytes (150x150 JPEG)
        
    Raises:
        ValidationError: If image processing fails
    """
    try:
        img = PILImage.open(io.BytesIO(file_content))
        # Apply EXIF orientation correction to preserve original orientation
        img = ImageOps.exif_transpose(img)
        # Convert to RGB if necessary (handles RGBA, P, etc.)
        if img.mode != 'RGB':
            img = img.convert('RGB')
    except Exception as e:
        raise ValidationError(f"Invalid image file: {str(e)}")
    
    # Crop to square and resize to 150x150 (small format for profile avatars)
    img = crop_to_square_and_resize(img, target_size=150)
    
    # Convert to JPEG bytes
    output = io.BytesIO()
    img.save(output, format="JPEG", quality=95)
    return output.getvalue()


def get_user_image_path(username: str) -> Path:
    """
    Get the file path for a user's profile image file.
    
    Args:
        username: The username
        
    Returns:
        Path to the image file
    """
    assets_dir = ensure_assets_directory(subdirectories=["users"])
    return assets_dir / "users" / f"{username}.jpg"


def save_user_image(username: str, image_bytes: bytes) -> Path:
    """Save a profile JPEG to R2 (required when configured) or local disk."""
    if object_storage_enabled():
        put_public_bytes(f"/assets/users/{username}.jpg", image_bytes, "image/jpeg")
        return Path(f"{username}.jpg")

    image_path = get_user_image_path(username)

    if image_path.exists():
        try:
            image_path.unlink()
            logger.info(f"Removed existing file {image_path} before overwriting")
        except Exception as e:
            logger.warning(f"Failed to remove existing file {image_path}: {str(e)}, will attempt to overwrite anyway")

    try:
        with open(image_path, "wb") as f:
            f.write(image_bytes)
        logger.info(f"Saved user image to {image_path}")
    except Exception as e:
        logger.error(f"Failed to save user image to {image_path}: {str(e)}")
        raise InfrastructureError(f"Failed to save image: {str(e)}")
    return image_path


def delete_user_image_file(image_url: Optional[str]) -> bool:
    """Delete a profile image from R2 and/or local disk."""
    if not image_url:
        return False
    path_part = asset_path_from_url(image_url)
    deleted = False
    if object_storage_enabled() and path_part:
        deleted = delete_object(path_part) or deleted
        return deleted
    image_path = get_image_path_from_url(image_url)
    if image_path and image_path.exists():
        try:
            image_path.unlink()
            logger.info(f"Deleted user image file: {image_path}")
            deleted = True
        except Exception as e:
            logger.warning(f"Failed to delete user image file {image_path}: {str(e)}")
    return deleted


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
    4. Generates image using generate_image_with_gemini()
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
        if settings.google_gemini_api_key:
            image_bytes, token_usage = generate_image_with_gemini(prompt)
            if captured_usage is not None:
                captured_usage.clear()
                captured_usage.update(token_usage)
        else:
            raise InfrastructureError(
                "No image generation API key configured. Please set GOOGLE_GEMINI_API_KEY environment variable."
            )
    except (InfrastructureError, ValidationError):
        raise
    except Exception as e:
        logger.error(f"Failed to generate image: {str(e)}")
        raise InfrastructureError(f"Failed to generate image: {str(e)}")
    
    if not image_bytes:
        raise InfrastructureError("Image generation returned no data")
    
    # Save image to assets folder (path is concept_id.jpg; no DB URL stored)
    image_path = persist_concept_image(request.concept_id, image_bytes, session=session)
    return image_path

