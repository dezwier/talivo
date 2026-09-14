#!/usr/bin/env python3
"""Compose Talivo App Store Connect iPhone screenshots (RGB, no alpha).

Default upload size is 6.5\" 1284 x 2778, which App Store Connect accepts for
the iPhone screenshot well that lists 1242 x 2688 / 1284 x 2778. The 6.9\"
1320 x 2868 set is also written if that display class is available.
"""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SOURCE_DIR = ROOT / "marketing" / "app-store" / "source"
LOGO_PATH = ROOT / "app" / "assets" / "images" / "app_logo_mark_transparant.png"
RAMILLAS_DIR = ROOT / "app" / "assets" / "fonts" / "tt_ramillas"

CANVAS = (1320, 2868)
OUTPUTS = (
    ((1284, 2778), ROOT / "marketing" / "app-store" / "iphone-6.5"),
    ((1320, 2868), ROOT / "marketing" / "app-store" / "iphone-6.9"),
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


def _fit_headline(draw: ImageDraw.ImageDraw, text: str, max_width: int) -> ImageFont.FreeTypeFont:
    for size in range(92, 59, -2):
        font = _font(HEADLINE_FONT, size)
        width, _ = _text_size(draw, text, font)
        if width <= max_width:
            return font
    return _font(HEADLINE_FONT, 60)


def compose(slide: Slide) -> Image.Image:
    width, height = CANVAS
    canvas = Image.new("RGBA", CANVAS, (*NAVY, 255))

    canvas.alpha_composite(_radial_glow(CANVAS, TEAL, (660, 180), 1100, 72))
    canvas.alpha_composite(_radial_glow(CANVAS, slide.accent, (1180, 520), 920, 64))
    canvas.alpha_composite(_radial_glow(CANVAS, LIME, (160, 2720), 780, 42))

    logo = Image.open(LOGO_PATH).convert("RGBA")
    logo_h = 86
    logo_w = round(logo.width * logo_h / logo.height)
    logo = logo.resize((logo_w, logo_h), Image.Resampling.LANCZOS)
    canvas.alpha_composite(logo, ((width - logo_w) // 2, 92))

    draw = ImageDraw.Draw(canvas)
    text_max_width = width - 120
    headline_font = _fit_headline(draw, slide.headline, text_max_width)
    _, headline_h = _text_size(draw, slide.headline, headline_font)
    headline_y = 214
    draw.multiline_text(
        (width / 2, headline_y),
        slide.headline,
        font=headline_font,
        fill=WHITE,
        anchor="ma",
        align="center",
        spacing=6,
    )

    source = Image.open(SOURCE_DIR / slide.source).convert("RGB")
    top_band = headline_y + headline_h + 96
    bottom_pad = 72
    side_pad = 78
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

    canvas.alpha_composite(_drop_shadow(CANVAS, box, radius))
    canvas.alpha_composite(_round_corners(device, radius), (device_x, device_y))

    return canvas.convert("RGB")


def main() -> None:
    if not HEADLINE_FONT.exists():
        raise SystemExit(f"Missing headline font: {HEADLINE_FONT}")
    for _, folder in OUTPUTS:
        folder.mkdir(parents=True, exist_ok=True)
    for slide in SLIDES:
        source_path = SOURCE_DIR / slide.source
        if not source_path.exists():
            raise SystemExit(f"Missing source capture: {source_path}")
        master = compose(slide)
        if master.size != CANVAS:
            raise SystemExit(f"{slide.output} is {master.size}, expected {CANVAS}")
        if master.mode != "RGB":
            raise SystemExit(f"{slide.output} must be RGB, got {master.mode}")
        for size, folder in OUTPUTS:
            image = master if master.size == size else master.resize(
                size, Image.Resampling.LANCZOS
            )
            if image.size != size or image.mode != "RGB":
                raise SystemExit(f"{folder / slide.output} is {image.size} {image.mode}")
            out = folder / slide.output
            image.save(out, "PNG", optimize=True)
            print(f"wrote {out} {image.size} {image.mode}")


if __name__ == "__main__":
    main()
