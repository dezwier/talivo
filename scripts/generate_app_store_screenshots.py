#!/usr/bin/env python3
"""Compose Talivo App Store Connect screenshots (RGB, no alpha).

iPhone: 6.5\" 1284 x 2778 (also accepted for the 1242 x 2688 well) and
6.9\" 1320 x 2868. iPad 12.9\"/13\": 2064 x 2752, which App Store Connect
accepts for that display class (also 2048 x 2732 / landscape variants).
"""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SOURCE_DIR = ROOT / "marketing" / "app-store" / "source"
LOGO_PATH = ROOT / "app" / "assets" / "images" / "app_logo_mark_transparant.png"
RAMILLAS_DIR = ROOT / "app" / "assets" / "fonts" / "tt_ramillas"

IPHONE_CANVAS = (1320, 2868)
IPHONE_OUTPUTS = (
    ((1284, 2778), ROOT / "marketing" / "app-store" / "iphone-6.5"),
    ((1320, 2868), ROOT / "marketing" / "app-store" / "iphone-6.9"),
)
IPAD_CANVAS = (2064, 2752)
IPAD_OUTPUTS = (
    ((2064, 2752), ROOT / "marketing" / "app-store" / "ipad-13"),
)
NAVY = (11, 18, 32)
TEAL = (94, 196, 160)
LIME = (197, 226, 122)
WHITE = (255, 255, 255)

HEADLINE_FONT = RAMILLAS_DIR / "TT Ramillas Trial Bold.ttf"


@dataclass(frozen=True)
class Slide:
    source: str
    output: str
    headline: str
    accent: tuple[int, int, int]


SLIDES = (
    Slide(
        source="01-cards-vocabulary.jpg",
        output="01-cards-vocabulary.png",
        headline="Master vocabulary\nthat sticks",
        accent=(230, 168, 23),
    ),
    Slide(
        source="02-card-napoleon.jpg",
        output="02-card-napoleon.png",
        headline="Culture on\nevery card",
        accent=TEAL,
    ),
    Slide(
        source="03-course-linguistics.jpg",
        output="03-course-linguistics.png",
        headline="Grammar from\nA1 to C2",
        accent=(77, 125, 80),
    ),
    Slide(
        source="04-talks-agent.jpg",
        output="04-talks-agent.png",
        headline="Speak and write\nwith an agent",
        accent=(143, 201, 168),
    ),
    Slide(
        source="05-progress-community.jpg",
        output="05-progress-community.png",
        headline="Track progress.\nJoin the club.",
        accent=(212, 175, 55),
    ),
)


def _font(path: Path, size: int, index: int = 0) -> ImageFont.FreeTypeFont:
    if path.suffix.lower() == ".ttc":
        return ImageFont.truetype(str(path), size=size, index=index)
    return ImageFont.truetype(str(path), size=size)


def _radial_glow(
    size: tuple[int, int],
    color: tuple[int, int, int],
    center: tuple[int, int],
    radius: int,
    max_alpha: int,
) -> Image.Image:
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    blob = Image.new("L", (radius * 2, radius * 2), 0)
    ImageDraw.Draw(blob).ellipse((0, 0, radius * 2 - 1, radius * 2 - 1), fill=max_alpha)
    blob = blob.filter(ImageFilter.GaussianBlur(radius * 0.42))
    colored = Image.new("RGBA", blob.size, (*color, 0))
    colored.putalpha(blob)
    layer.alpha_composite(
        colored, (center[0] - radius, center[1] - radius)
    )
    return layer


def _neutral_dynamic_island(image: Image.Image) -> Image.Image:
    """Replace a compact Now Playing island with the idle black pill."""
    rgb = image.convert("RGB")
    width, height = rgb.size
    pixels = rgb.load()
    xs: list[int] = []
    ys: list[int] = []
    search_bottom = max(24, int(height * 0.08))
    for y in range(search_bottom):
        for x in range(width):
            red, green, blue = pixels[x, y]
            if red < 25 and green < 25 and blue < 25:
                xs.append(x)
                ys.append(y)
    if not xs:
        return rgb

    left, right = min(xs), max(xs)
    top, bottom = min(ys), max(ys)
    island_w = right - left + 1
    island_h = bottom - top + 1
    if island_w < width * 0.28 or island_h < 18:
        return rgb

    pad = max(4, island_h // 8)
    fill_left = max(0, left - pad)
    fill_right = min(width - 1, right + pad)
    fill_top = max(0, top - pad)
    fill_bottom = min(height - 1, bottom + pad)
    sample_left = max(0, fill_left - 10)
    sample_right = min(width - 1, fill_right + 10)

    patched = rgb.copy()
    patched_px = patched.load()
    span = max(1, fill_right - fill_left)
    for y in range(fill_top, fill_bottom + 1):
        left_color = patched_px[sample_left, y]
        right_color = patched_px[sample_right, y]
        for x in range(fill_left, fill_right + 1):
            t = (x - fill_left) / span
            patched_px[x, y] = tuple(
                int(left_color[i] * (1 - t) + right_color[i] * t) for i in range(3)
            )

    # Idle Dynamic Island is a short centered capsule, not a Live Activity.
    pill_h = island_h
    pill_w = max(pill_h, round(width * 0.318))
    pill_x = (width - pill_w) // 2
    pill_y = top + (island_h - pill_h) // 2
    overlay = Image.new("RGBA", patched.size, (0, 0, 0, 0))
    ImageDraw.Draw(overlay).rounded_rectangle(
        (pill_x, pill_y, pill_x + pill_w - 1, pill_y + pill_h - 1),
        radius=pill_h // 2,
        fill=(42, 44, 42, 255),
    )
    return Image.alpha_composite(patched.convert("RGBA"), overlay).convert("RGB")


def _round_corners(image: Image.Image, radius: int) -> Image.Image:
    rounded = image.convert("RGBA")
    mask = Image.new("L", rounded.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, rounded.width - 1, rounded.height - 1),
        radius=radius,
        fill=255,
    )
    rounded.putalpha(mask)
    return rounded


def _drop_shadow(
    size: tuple[int, int],
    box: tuple[int, int, int, int],
    radius: int,
) -> Image.Image:
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    shadow = Image.new("L", size, 0)
    draw = ImageDraw.Draw(shadow)
    left, top, right, bottom = box
    draw.rounded_rectangle(
        (left + 12, top + 28, right + 12, bottom + 36),
        radius=radius,
        fill=160,
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(28))
    colored = Image.new("RGBA", size, (0, 0, 0, 0))
    colored.putalpha(shadow)
    layer.alpha_composite(colored)
    return layer


def _text_size(draw: ImageDraw.ImageDraw, text: str, font: ImageFont.FreeTypeFont) -> tuple[int, int]:
    box = draw.multiline_textbbox((0, 0), text, font=font, align="center", spacing=8)
    return box[2] - box[0], box[3] - box[1]


def _fit_headline(
    draw: ImageDraw.ImageDraw,
    text: str,
    max_width: int,
    max_size: int,
    min_size: int,
) -> ImageFont.FreeTypeFont:
    for size in range(max_size, min_size - 1, -2):
        font = _font(HEADLINE_FONT, size)
        width, _ = _text_size(draw, text, font)
        if width <= max_width:
            return font
    return _font(HEADLINE_FONT, min_size)


def compose(slide: Slide, canvas_size: tuple[int, int]) -> Image.Image:
    width, height = canvas_size
    sx = width / 1320
    sy = height / 2868
    canvas = Image.new("RGBA", canvas_size, (*NAVY, 255))

    canvas.alpha_composite(
        _radial_glow(canvas_size, TEAL, (round(660 * sx), round(180 * sy)), round(1100 * sx), 72)
    )
    canvas.alpha_composite(
        _radial_glow(
            canvas_size, slide.accent, (round(1180 * sx), round(520 * sy)), round(920 * sx), 64
        )
    )
    canvas.alpha_composite(
        _radial_glow(canvas_size, LIME, (round(160 * sx), round(2720 * sy)), round(780 * sx), 42)
    )

    logo = Image.open(LOGO_PATH).convert("RGBA")
    logo_h = max(72, round(86 * sx))
    logo_w = round(logo.width * logo_h / logo.height)
    logo = logo.resize((logo_w, logo_h), Image.Resampling.LANCZOS)
    logo_y = max(72, round(92 * sy))
    canvas.alpha_composite(logo, ((width - logo_w) // 2, logo_y))

    draw = ImageDraw.Draw(canvas)
    text_max_width = width - max(120, round(120 * sx))
    headline_font = _fit_headline(
        draw,
        slide.headline,
        text_max_width,
        max_size=max(72, round(92 * sx)),
        min_size=max(48, round(60 * sx)),
    )
    _, headline_h = _text_size(draw, slide.headline, headline_font)
    headline_y = logo_y + logo_h + max(28, round(36 * sy))
    draw.multiline_text(
        (width / 2, headline_y),
        slide.headline,
        font=headline_font,
        fill=WHITE,
        anchor="ma",
        align="center",
        spacing=max(4, round(6 * sx)),
    )

    source = _neutral_dynamic_island(Image.open(SOURCE_DIR / slide.source))
    top_band = headline_y + headline_h + max(56, round(96 * sy))
    bottom_pad = max(56, round(72 * sy))
    side_pad = max(72, round(78 * sx))
    avail_w = width - side_pad * 2
    avail_h = height - top_band - bottom_pad
    scale = min(avail_w / source.width, avail_h / source.height)
    device_w = round(source.width * scale)
    device_h = round(source.height * scale)
    device = source.resize((device_w, device_h), Image.Resampling.LANCZOS)

    radius = max(48, round(device_w * 0.11))
    device_x = (width - device_w) // 2
    device_y = top_band + (avail_h - device_h) // 2
    box = (device_x, device_y, device_x + device_w, device_y + device_h)

    canvas.alpha_composite(_drop_shadow(canvas_size, box, radius))
    canvas.alpha_composite(_round_corners(device, radius), (device_x, device_y))

    return canvas.convert("RGB")


def _write_outputs(
    master: Image.Image,
    master_size: tuple[int, int],
    outputs: tuple[tuple[tuple[int, int], Path], ...],
    name: str,
) -> None:
    if master.size != master_size:
        raise SystemExit(f"{name} is {master.size}, expected {master_size}")
    if master.mode != "RGB":
        raise SystemExit(f"{name} must be RGB, got {master.mode}")
    for size, folder in outputs:
        image = master if master.size == size else master.resize(
            size, Image.Resampling.LANCZOS
        )
        if image.size != size or image.mode != "RGB":
            raise SystemExit(f"{folder / name} is {image.size} {image.mode}")
        out = folder / name
        image.save(out, "PNG", optimize=True)
        print(f"wrote {out} {image.size} {image.mode}")


def main() -> None:
    if not HEADLINE_FONT.exists():
        raise SystemExit(f"Missing headline font: {HEADLINE_FONT}")
    for _, folder in (*IPHONE_OUTPUTS, *IPAD_OUTPUTS):
        folder.mkdir(parents=True, exist_ok=True)
    for slide in SLIDES:
        source_path = SOURCE_DIR / slide.source
        if not source_path.exists():
            raise SystemExit(f"Missing source capture: {source_path}")
        _write_outputs(compose(slide, IPHONE_CANVAS), IPHONE_CANVAS, IPHONE_OUTPUTS, slide.output)
        _write_outputs(compose(slide, IPAD_CANVAS), IPAD_CANVAS, IPAD_OUTPUTS, slide.output)


if __name__ == "__main__":
    main()
