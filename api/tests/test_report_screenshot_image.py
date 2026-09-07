"""Report screenshot processing preserves aspect ratio (no square crop)."""
import io
from io import BytesIO

from PIL import Image as PILImage

from app.services.image_service.service import process_report_screenshot_image


def test_process_report_screenshot_preserves_non_square_dimensions():
    """Unlike concept uploads, report screenshots are not cropped to a square."""
    buf = BytesIO()
    PILImage.new("RGB", (72, 200), color=(10, 120, 200)).save(buf, format="PNG")
    raw = buf.getvalue()

    out_bytes = process_report_screenshot_image(raw)
    out = PILImage.open(io.BytesIO(out_bytes))

    assert out.format == "PNG"
    assert out.size == (72, 200)


def test_process_report_screenshot_not_concept_square_size():
    """Output is not forced to concept flashcard square size."""
    buf = BytesIO()
    PILImage.new("RGB", (600, 800), color=(0, 0, 0)).save(buf, format="JPEG", quality=90)
    raw = buf.getvalue()

    out_bytes = process_report_screenshot_image(raw)
    out = PILImage.open(io.BytesIO(out_bytes))

    assert out.size == (600, 800)
    assert max(out.size) != min(out.size)
