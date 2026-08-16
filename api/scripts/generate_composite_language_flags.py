#!/usr/bin/env python3
"""Generate language flag PNGs preserving each flag's aspect ratio.

Single flags: scaled to fit within 128×85 (contain), then trimmed to content.
Diagonal composites: fixed 128×85 canvas; each layer cover-fills the canvas
(no letterboxing inside the split). Single flags keep contain + trim.

Usage:
    python scripts/generate_composite_language_flags.py
"""
from __future__ import annotations

import subprocess
from io import BytesIO
from math import cos, pi, sin
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
APP_FLAGS = ROOT / "app" / "assets" / "languages"
API_FLAGS = ROOT / "api" / "assets" / "images" / "languages"
MAX_W, MAX_H = 128, 85

DIAGONAL_COMPOSITES: dict[str, tuple[str, str]] = {
    "ti": ("er", "et"),
    "pa": ("in", "pk"),
    "sw": ("tz", "ke"),
    "bn": ("bd", "in"),
    "ur": ("pk", "in"),
    "ta": ("in", "lk"),
    "ha": ("ng", "ne"),
    "om": ("et", "ke"),
    "ms": ("my", "id"),
    "nl": ("nl", "be"),
    "fa": ("ir", "tj"),
    "xl": ("mx", "ar"),  # Spanish (Latin America): Mexico + Argentina
    "ku": ("tr", "iq"),  # Kurdish: Kurmanji (Turkey) + Sorani (Iraq)
    "sh": ("lb", "sy"),  # Arabic (Levantine): Lebanon + Syria
    "ma": ("ma", "dz"),  # Arabic (Maghrebi): Morocco + Algeria
}

SINGLE_FLAGS: dict[str, str] = {
    "en": "gb",
    "es": "es",  # Spanish (Spain)
    "it": "it",
    "fr": "fr",
    "de": "de",
    "jp": "jp",
    "lt": "lt",
    "pt": "pt",  # Portuguese (Portugal)
    "br": "br",
    "lv": "lv",
    "ee": "ee",
    "tr": "tr",
    "hi": "in",
    "no": "no",
    "sv": "se",
    "fi": "fi",
    "is": "is",
    "zh": "cn",
    "th": "th",
    "da": "dk",
    "el": "gr",
    "pl": "pl",
    "uk": "ua",
    "ro": "ro",
    "ko": "kr",
    "id": "id",
    "vi": "vn",
    "te": "in",
    "mr": "in",
    "tl": "ph",
    "gu": "in",
    "cs": "cz",
    "hu": "hu",
    "hk": "hk",
    "wu": "cn",
    "my": "mm",
    "km": "kh",
    "ne": "np",
    "af": "za",
    "si": "lk",
    "hr": "hr",
    "bg": "bg",
    "sk": "sk",
    "sl": "si",
    "sq": "al",
    "am": "et",
    "yo": "ng",
    "ig": "ng",
    "so": "so",
    "mg": "mg",
    "zu": "za",
    "xh": "za",
    "us": "us",
    "nd": "nl",
    "jv": "id",
    "mn": "mn",
    "sr": "rs",
    "bs": "ba",
    "ga": "ie",
    "ru": "ru",
    "he": "il",
    "kn": "in",
    "ml": "in",
    "or": "in",
    "lo": "la",
    "ps": "af",
    "sd": "pk",
    "kk": "kz",
    "uz": "uz",
    "az": "az",
    "mk": "mk",
    "be": "by",
    "mt": "mt",
    "gd": "gb-sct",
    "cy": "gb-wls",
    "hy": "am",
    "ka": "ge",
    "tg": "tj",
    "ky": "kg",
    "tk": "tm",
    "eg": "eg",
    "pd": "ps",  # Palestinian flag (language code pd; ISO country ps)
    "ae": "ae",
}


def fetch_flag(iso: str) -> Image.Image:
    url = f"https://flagcdn.com/w320/{iso.lower()}.png"
    data = subprocess.check_output(["curl", "-fsSL", url], timeout=30)
    return Image.open(BytesIO(data)).convert("RGBA")


def contain_flag(
    img: Image.Image,
    max_width: int = MAX_W,
    max_height: int = MAX_H,
) -> Image.Image:
    """Scale down to fit inside max_width × max_height; preserve aspect ratio."""
    img = img.copy()
    scale = min(max_width / img.width, max_height / img.height, 1.0)
    new_w = max(1, int(round(img.width * scale)))
    new_h = max(1, int(round(img.height * scale)))
    return img.resize((new_w, new_h), Image.Resampling.LANCZOS)


def trim_transparent(img: Image.Image) -> Image.Image:
    """Crop to opaque content so UI borders hug the flag."""
    bbox = img.getbbox()
    if bbox is None:
        return img
    return img.crop(bbox)


def cover_flag(
    img: Image.Image,
    width: int = MAX_W,
    height: int = MAX_H,
) -> Image.Image:
    """Center-crop to fill width × height (for diagonal composites only)."""
    img = img.copy()
    scale = max(width / img.width, height / img.height)
    new_w = max(1, int(round(img.width * scale)))
    new_h = max(1, int(round(img.height * scale)))
    img = img.resize((new_w, new_h), Image.Resampling.LANCZOS)
    left = (new_w - width) // 2
    top = (new_h - height) // 2
    return img.crop((left, top, left + width, top + height))


def diagonal_composite(top_left_iso: str, bottom_right_iso: str) -> Image.Image:
    """Diagonal split: TL country full underlay, BR country on lower-right triangle."""
    base = cover_flag(fetch_flag(top_left_iso))
    overlay = cover_flag(fetch_flag(bottom_right_iso))

    mask_br = Image.new("L", (MAX_W, MAX_H), 0)
    ImageDraw.Draw(mask_br).polygon(
        [(MAX_W, 0), (MAX_W, MAX_H), (0, MAX_H)],
        fill=255,
    )

    out = base.copy()
    out.paste(overlay, (0, 0), mask_br)

    seam = ImageDraw.Draw(out)
    seam.line([(0, MAX_H), (MAX_W, 0)], fill=(0, 0, 0, 64), width=1)
    return out


def neutral_arabic_flag() -> Image.Image:
    out = Image.new("RGBA", (MAX_W, MAX_H), (0, 122, 61, 255))
    draw = ImageDraw.Draw(out)
    cx, cy = int(MAX_W * 0.42), int(MAX_H * 0.52)
    r_outer = int(min(MAX_W, MAX_H) * 0.22)
    r_inner = int(r_outer * 0.82)
    bbox_outer = (cx - r_outer, cy - r_outer, cx + r_outer, cy + r_outer)
    bbox_inner = (cx - r_inner + 6, cy - r_inner, cx + r_inner + 6, cy + r_inner)
    draw.ellipse(bbox_outer, fill=(255, 255, 255, 255))
    draw.ellipse(bbox_inner, fill=(0, 122, 61, 255))
    return out


def catalan_senyera() -> Image.Image:
    out = Image.new("RGBA", (MAX_W, MAX_H))
    draw = ImageDraw.Draw(out)
    stripe_h = MAX_H / 9
    colors = ["#FCDD09", "#DA121A"]
    for i in range(9):
        y0 = int(i * stripe_h)
        y1 = int((i + 1) * stripe_h) if i < 8 else MAX_H
        draw.rectangle([0, y0, MAX_W, y1], fill=colors[i % 2])
    return out


def esperanto_flag() -> Image.Image:
    out = Image.new("RGBA", (MAX_W, MAX_H), (0, 153, 0, 255))
    draw = ImageDraw.Draw(out)
    canton = int(round(MAX_H * 5 / 8))
    draw.rectangle([0, 0, canton - 1, canton - 1], fill=(255, 255, 255, 255))
    cx, cy = canton / 2, canton / 2
    outer_r = canton * 0.32
    inner_r = outer_r * 0.382
    points = []
    for i in range(10):
        angle = -pi / 2 + i * pi / 5
        r = outer_r if i % 2 == 0 else inner_r
        points.append((cx + r * cos(angle), cy + r * sin(angle)))
    draw.polygon(points, fill=(0, 153, 0, 255))
    return out


def basque_ikurriña() -> Image.Image:
    """Basque ikurriña (simplified): green diagonal cross on white over red field."""
    out = Image.new("RGBA", (MAX_W, MAX_H), (213, 43, 30, 255))
    draw = ImageDraw.Draw(out)
    draw.rectangle([0, 0, MAX_W, MAX_H], fill=(213, 43, 30, 255))
    cx, cy = MAX_W / 2, MAX_H / 2
    arm = min(MAX_W, MAX_H) * 0.14
    draw.rectangle([0, cy - arm / 2, MAX_W, cy + arm / 2], fill=(255, 255, 255, 255))
    draw.rectangle([cx - arm / 2, 0, cx + arm / 2, MAX_H], fill=(255, 255, 255, 255))
    inset = arm * 0.55
    points = [
        (cx, cy - MAX_H * 0.48),
        (cx + inset, cy),
        (cx, cy + MAX_H * 0.48),
        (cx - inset, cy),
    ]
    draw.polygon(points, fill=(0, 102, 51, 255))
    points2 = [
        (cx - MAX_W * 0.48, cy),
        (cx, cy - inset),
        (cx + MAX_W * 0.48, cy),
        (cx, cy + inset),
    ]
    draw.polygon(points2, fill=(0, 102, 51, 255))
    return out


def _try_load_serif_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = (
        "/System/Library/Fonts/Supplemental/Times New Roman Bold.ttf",
        "/System/Library/Fonts/Supplemental/Georgia Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf",
        "/usr/share/fonts/TTF/DejaVuSerif-Bold.ttf",
    )
    for path in candidates:
        try:
            return ImageFont.truetype(path, size=size)
        except OSError:
            continue
    return ImageFont.load_default()


def latin_spqr_flag() -> Image.Image:
    """Roman vexillum style: crimson field, gold wreath, SPQR."""
    crimson = (122, 0, 25, 255)
    gold = (212, 175, 55, 255)
    out = Image.new("RGBA", (MAX_W, MAX_H), crimson)
    draw = ImageDraw.Draw(out)
    inset = max(2, int(min(MAX_W, MAX_H) * 0.06))
    draw.rectangle(
        [inset, inset, MAX_W - inset - 1, MAX_H - inset - 1],
        outline=gold,
        width=max(1, int(min(MAX_W, MAX_H) * 0.025)),
    )
    cx, cy = MAX_W / 2, MAX_H / 2
    wreath_w = MAX_W * 0.62
    wreath_h = MAX_H * 0.52
    draw.ellipse(
        [
            cx - wreath_w / 2,
            cy - wreath_h / 2,
            cx + wreath_w / 2,
            cy + wreath_h / 2,
        ],
        outline=gold,
        width=max(1, int(min(MAX_W, MAX_H) * 0.03)),
    )
    font = _try_load_serif_font(size=max(10, int(MAX_H * 0.24)))
    text = "SPQR"
    bbox = draw.textbbox((0, 0), text, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    draw.text(
        (cx - tw / 2, cy - th / 2 - bbox[1]),
        text,
        fill=gold,
        font=font,
    )
    return out


def interlingua_flag() -> Image.Image:
    out = Image.new("RGBA", (MAX_W, MAX_H), (255, 255, 255, 255))
    draw = ImageDraw.Draw(out)
    cx, cy = MAX_W / 2, MAX_H / 2
    r = min(MAX_W, MAX_H) * 0.28
    draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(255, 204, 0, 255))
    return out


def tibetan_flag() -> Image.Image:
    """Maroon and gold bands (cultural palette; not a national flag)."""
    out = Image.new("RGBA", (MAX_W, MAX_H))
    draw = ImageDraw.Draw(out)
    maroon = (123, 31, 58, 255)
    gold = (252, 209, 22, 255)
    band_h = MAX_H / 5
    for i in range(5):
        y0 = int(i * band_h)
        y1 = int((i + 1) * band_h) if i < 4 else MAX_H
        draw.rectangle([0, y0, MAX_W, y1], fill=maroon if i % 2 == 0 else gold)
    return out


def sanskrit_flag() -> Image.Image:
    """Saffron field with a simple dharma-wheel mark (not the Indian flag)."""
    saffron = (230, 145, 56, 255)
    navy = (15, 55, 105, 255)
    out = Image.new("RGBA", (MAX_W, MAX_H), saffron)
    draw = ImageDraw.Draw(out)
    cx, cy = MAX_W / 2, MAX_H / 2
    r = min(MAX_W, MAX_H) * 0.28
    draw.ellipse((cx - r, cy - r, cx + r, cy + r), outline=navy, width=3)
    hub = r * 0.18
    draw.ellipse((cx - hub, cy - hub, cx + hub, cy + hub), fill=navy)
    for i in range(8):
        angle = i * pi / 4
        x1 = cx + hub * 1.4 * cos(angle)
        y1 = cy + hub * 1.4 * sin(angle)
        x2 = cx + r * 0.92 * cos(angle)
        y2 = cy + r * 0.92 * sin(angle)
        draw.line([(x1, y1), (x2, y2)], fill=navy, width=2)
    return out


def ancient_greek_flag() -> Image.Image:
    """Navy field, gold meander borders (not the Greek national flag)."""
    navy = (16, 36, 86, 255)
    gold = (212, 175, 55, 255)
    out = Image.new("RGBA", (MAX_W, MAX_H), navy)
    draw = ImageDraw.Draw(out)
    step = 8
    band = 10
    for y0 in (0, MAX_H - band):
        x = 0
        up = True
        while x < MAX_W:
            x2 = min(MAX_W, x + step)
            y1 = y0 if up else y0 + band - 2
            y2 = y0 + band - 2 if up else y0
            draw.line([(x, y1), (x2, y2), (x2, y0 if not up else y0 + band - 2)], fill=gold, width=2)
            x = x2
            up = not up
    font = _try_load_serif_font(size=max(18, int(MAX_H * 0.42)))
    text = "Α"
    bbox = draw.textbbox((0, 0), text, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    draw.text(
        ((MAX_W - tw) / 2, (MAX_H - th) / 2 - bbox[1]),
        text,
        fill=gold,
        font=font,
    )
    return out


def old_norse_flag() -> Image.Image:
    """Dark field with a geometric raven."""
    out = Image.new("RGBA", (MAX_W, MAX_H), (18, 24, 32, 255))
    draw = ImageDraw.Draw(out)
    silver = (196, 202, 210, 255)
    cx, cy = MAX_W * 0.48, MAX_H * 0.52
    body = [
        (cx - 18, cy),
        (cx - 4, cy - 10),
        (cx + 22, cy - 4),
        (cx + 10, cy + 6),
        (cx - 6, cy + 12),
    ]
    draw.polygon(body, fill=silver)
    wing = [
        (cx - 2, cy - 6),
        (cx + 8, cy - 26),
        (cx + 28, cy - 18),
        (cx + 12, cy - 2),
    ]
    draw.polygon(wing, fill=silver)
    draw.ellipse((cx + 18, cy - 8, cx + 26, cy), fill=(18, 24, 32, 255))
    draw.polygon([(cx + 22, cy - 6), (cx + 34, cy - 4), (cx + 22, cy - 1)], fill=silver)
    return out


def maori_flag() -> Image.Image:
    """Tino Rangatiratanga: black, white koru, red."""
    out = Image.new("RGBA", (MAX_W, MAX_H), (199, 12, 12, 255))
    draw = ImageDraw.Draw(out)
    draw.rectangle([0, 0, MAX_W, int(MAX_H * 0.48)], fill=(16, 16, 16, 255))
    # White koru: spiral from the hoist, separating black and red.
    cx, cy = MAX_W * 0.38, MAX_H * 0.52
    r_outer = min(MAX_W, MAX_H) * 0.36
    r_mid = r_outer * 0.62
    r_inner = r_outer * 0.28
    draw.ellipse(
        (cx - r_outer, cy - r_outer, cx + r_outer, cy + r_outer),
        fill=(255, 255, 255, 255),
    )
    draw.ellipse(
        (cx - r_mid + 6, cy - r_mid, cx + r_mid + 6, cy + r_mid),
        fill=(16, 16, 16, 255),
    )
    draw.ellipse(
        (cx - r_inner + 8, cy - r_inner + 2, cx + r_inner + 8, cy + r_inner + 2),
        fill=(255, 255, 255, 255),
    )
    return out


def dothraki_flag() -> Image.Image:
    """Burnt red field with a simple horse silhouette."""
    out = Image.new("RGBA", (MAX_W, MAX_H), (138, 36, 22, 255))
    draw = ImageDraw.Draw(out)
    horse = (36, 22, 16, 255)
    # Body
    draw.ellipse((38, 38, 92, 62), fill=horse)
    # Neck and head
    draw.polygon([(84, 42), (102, 28), (110, 34), (96, 46)], fill=horse)
    draw.ellipse((104, 28, 114, 38), fill=horse)
    # Legs
    draw.rectangle((46, 56, 52, 76), fill=horse)
    draw.rectangle((58, 56, 64, 78), fill=horse)
    draw.rectangle((74, 54, 80, 76), fill=horse)
    draw.rectangle((84, 54, 90, 78), fill=horse)
    # Mane / tail
    draw.polygon([(86, 32), (78, 18), (92, 26)], fill=horse)
    draw.polygon([(40, 46), (18, 50), (40, 54)], fill=horse)
    return out


def high_valyrian_flag() -> Image.Image:
    """Burgundy field with a gold geometric star (not a franchise mark)."""
    burgundy = (88, 18, 32, 255)
    gold = (212, 175, 55, 255)
    out = Image.new("RGBA", (MAX_W, MAX_H), burgundy)
    draw = ImageDraw.Draw(out)
    cx, cy = MAX_W / 2, MAX_H / 2
    outer_r = min(MAX_W, MAX_H) * 0.32
    inner_r = outer_r * 0.42
    points = []
    for i in range(16):
        angle = -pi / 2 + i * pi / 8
        r = outer_r if i % 2 == 0 else inner_r
        points.append((cx + r * cos(angle), cy + r * sin(angle)))
    draw.polygon(points, fill=gold)
    hub = outer_r * 0.16
    draw.ellipse((cx - hub, cy - hub, cx + hub, cy + hub), fill=burgundy)
    return out


def save_both(code: str, img: Image.Image) -> None:
    for directory in (APP_FLAGS, API_FLAGS):
        directory.mkdir(parents=True, exist_ok=True)
        path = directory / f"{code}.png"
        img.save(path, format="PNG")
        print(f"wrote {path} ({img.width}x{img.height})")


def main() -> None:
    for code, (tl, br) in DIAGONAL_COMPOSITES.items():
        save_both(code, diagonal_composite(tl, br))

    for code, img_fn in (
        ("ar", neutral_arabic_flag),
        ("ca", catalan_senyera),
        ("eo", esperanto_flag),
        ("eu", basque_ikurriña),
        ("ia", interlingua_flag),
        ("bo", tibetan_flag),
        ("la", latin_spqr_flag),
        ("sa", sanskrit_flag),
        ("ag", ancient_greek_flag),
        ("on", old_norse_flag),
        ("mi", maori_flag),
        ("dt", dothraki_flag),
        ("hv", high_valyrian_flag),
    ):
        save_both(code, trim_transparent(img_fn()))

    skip_iso = {
        "ar", "ca", "eo", "ev", "ia", "bo", "eu", "la",
        "sa", "ag", "on", "mi", "dt", "hv",
    }
    for code, iso in SINGLE_FLAGS.items():
        if code in DIAGONAL_COMPOSITES or code in skip_iso:
            continue
        save_both(code, trim_transparent(contain_flag(fetch_flag(iso))))

    ev_source = APP_FLAGS / "ev.png"
    if ev_source.exists():
        ev = Image.open(ev_source).convert("RGBA")
        flat = Image.new("RGBA", ev.size, (28, 32, 24, 255))
        flat.paste(ev, (0, 0), ev)
        save_both("ev", trim_transparent(contain_flag(flat)))

    print("done")


if __name__ == "__main__":
    main()
