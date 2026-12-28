"""Draws the trophy art in assets/images/trophies/ (see README.md): python3 tool/trophies/generate.py

A trophy is three layers the app stacks (TrophyArt): the cup of its category and period
({learn,graduate}_{week,month,year}.png), the emblem of its subject on the cup's medallion
(emblem_{symbols,words,phrases,rules}_{learn,graduate}.png) and the language's flag in the plinth's
window. WHERE the medallion and the window are is in LAYOUT below and in trophy_art.dart: keep
the two the same.
"""
import base64
import json
import math
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
APP = HERE.parent.parent
OUT = APP / "assets/images/trophies"
FONTS = APP / "assets/fonts"
W, H, CX = 1000, 1200, 500

PAL = {
    "learn": dict(
        m=dict(hi="#f2f9ff", light="#bfdcff", mid="#629fe8", dark="#2b61a8", deep="#153460", shadow="#0a1c3a"),
        t=dict(hi="#ffffff", light="#e9f1fa", mid="#b3c4d8", dark="#6f8299", deep="#38465a", shadow="#1c2532"),
        enamel=("#1b4a9a", "#0a1f4d", "#040d26"), gem=("#d5fbff", "#35c3e6", "#075a80"), glow="#6fb4ff",
    ),
    "graduate": dict(
        m=dict(hi="#fffbe0", light="#ffe07a", mid="#eeb02c", dark="#b06c10", deep="#693d07", shadow="#3a2003"),
        t=dict(hi="#fffff2", light="#fff2bf", mid="#f8d46c", dark="#c48f22", deep="#7c500c", shadow="#452a05"),
        enamel=("#b01b2e", "#5e0915", "#2a0309"), gem=("#ffd0d6", "#e62a45", "#7a091b"), glow="#ffc94a",
    ),
}

# Per period: the cup's measures. med = (centre y, radius) of the medallion's enamel.
TIER = {
    "week": dict(top=372, bot=722, hw=212, med=(496, 96), band=630, stem=878,
                 base=[(150, 878, 36, "t"), (192, 914, 116, "m"), (220, 1030, 44, "t")], lid=None, flag=(923, 98)),
    "month": dict(top=440, bot=748, hw=204, med=(556, 92), band=678, stem=880,
                  base=[(138, 880, 30, "t"), (178, 910, 118, "m"), (204, 1028, 28, "t"), (232, 1056, 44, "m")],
                  lid=(374, 334), flag=(920, 98)),
    "year": dict(top=452, bot=800, hw=206, med=(600, 88), band=748, stem=892,
                 base=[(128, 892, 24, "t"), (164, 916, 26, "m"), (212, 942, 132, "m"), (236, 1074, 28, "t"), (262, 1102, 30, "m"), (286, 1132, 26, "t")],
                 lid=(384, 322), flag=(956, 100)),
}
EMBLEM_FILL = 0.84
# Each cup is drawn at one scale and then fitted to the image, standing on one line: (zoom, the
# drawing's y of its foot). A week's cup is the small one; a year's fills the image.
FIT = {"week": (0.9, 1078), "month": (1.06, 1104), "year": (1.0, 1172)}
FOOT = 1162  # where every cup's foot stands in the image


def fit_x(period, x):
    return CX + (x - CX) * FIT[period][0]


def fit_y(period, y):
    return FOOT + (y - FIT[period][1]) * FIT[period][0]  # the emblem's square, as a part of the medallion's diameter


def layout():
    """Where the app puts the emblem and the flag, as parts of the image's width and height."""
    out = {}
    for period, t in TIER.items():
        cy, r = t["med"]
        side = 2 * r * EMBLEM_FILL
        fy, fh = t["flag"]
        fw = fh * 1.5
        z = FIT[period][0]
        out[period] = dict(
            emblem=[round(fit_x(period, CX - side / 2) / W, 4), round(fit_y(period, cy - side / 2) / H, 4), round(side * z / W, 4), round(side * z / H, 4)],
            flag=[round(fit_x(period, CX - fw / 2) / W, 4), round(fit_y(period, fy) / H, 4), round(fw * z / W, 4), round(fh * z / H, 4)],
        )
    return out


def b64(path):
    return base64.b64encode(path.read_bytes()).decode()


def font_css():
    return (
        f"@font-face{{font-family:Charis;src:url(data:font/ttf;base64,{b64(FONTS / 'charis_sil/CharisSIL-Regular.ttf')})}}"
        f"@font-face{{font-family:Garamond;font-weight:600;src:url(data:font/ttf;base64,{b64(FONTS / 'eb_garamond/EBGaramond-SemiBold.ttf')})}}"
    )


def grad(i, stops, attrs=""):
    return f'<linearGradient id="{i}" {attrs}>' + "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops) + "</linearGradient>"


def cyl(i, p):
    """A polished cylinder seen from the front: a bright band left of the middle, dark edges."""
    return grad(i, [(0, p["shadow"]), (0.07, p["deep"]), (0.2, p["mid"]), (0.33, p["light"]), (0.4, p["hi"]), (0.5, p["light"]),
                    (0.66, p["mid"]), (0.84, p["dark"]), (0.94, p["deep"]), (1, p["dark"])])


def bevel(i, blur, scale, shadow=6):
    """Light from the upper left on the shape's own edges, and a soft shadow under it."""
    return (
        f'<filter id="{i}" x="-30%" y="-30%" width="160%" height="160%" color-interpolation-filters="sRGB">'
        f'<feGaussianBlur in="SourceAlpha" stdDeviation="{blur}" result="b"/>'
        f'<feDiffuseLighting in="b" surfaceScale="{scale}" diffuseConstant="1.28" lighting-color="#fff" result="d"><feDistantLight azimuth="235" elevation="52"/></feDiffuseLighting>'
        '<feComposite in="SourceGraphic" in2="d" operator="arithmetic" k1="1" k2="0" k3="0" k4="0" result="lit"/>'
        f'<feSpecularLighting in="b" surfaceScale="{scale}" specularConstant="0.9" specularExponent="22" lighting-color="#fff" result="s"><feDistantLight azimuth="235" elevation="52"/></feSpecularLighting>'
        '<feComposite in="s" in2="SourceAlpha" operator="in" result="s2"/>'
        '<feComposite in="lit" in2="SourceAlpha" operator="in" result="lit2"/>'
        f'<feGaussianBlur in="SourceAlpha" stdDeviation="{shadow}" result="sh0"/><feOffset in="sh0" dx="3" dy="5" result="sh1"/>'
        '<feComponentTransfer in="sh1" result="sh"><feFuncA type="linear" slope="0.45"/></feComponentTransfer>'
        '<feMerge><feMergeNode in="sh"/><feMergeNode in="lit2"/><feMergeNode in="s2"/></feMerge></filter>'
    )


def defs(cat):
    P = PAL[cat]
    m, t = P["m"], P["t"]
    e, g = P["enamel"], P["gem"]
    return (
        "<defs>" + cyl("M", m) + cyl("T", t)
        + grad("MV", [(0, m["light"]), (0.5, m["mid"]), (1, m["deep"])], 'x2="0" y2="1"')
        + grad("TV", [(0, t["hi"]), (0.5, t["mid"]), (1, t["deep"])], 'x2="0" y2="1"')
        + grad("IN", [(0, m["shadow"]), (1, m["dark"])], 'x2="0" y2="1"')
        + grad("FL", [(0, m["deep"]), (0.3, m["mid"]), (0.5, m["hi"]), (0.72, m["mid"]), (1, m["shadow"])])
        + grad("LEAF", [(0, m["hi"]), (0.5, m["light"]), (1, m["dark"])], 'x1="0" y1="0" x2="1" y2="1"')
        + f'<radialGradient id="EN" cx="0.38" cy="0.3" r="0.9"><stop offset="0" stop-color="{e[0]}"/><stop offset="0.6" stop-color="{e[1]}"/><stop offset="1" stop-color="{e[2]}"/></radialGradient>'
        + f'<radialGradient id="GEM" cx="0.35" cy="0.3" r="0.8"><stop offset="0" stop-color="{g[0]}"/><stop offset="0.45" stop-color="{g[1]}"/><stop offset="1" stop-color="{g[2]}"/></radialGradient>'
        + f'<radialGradient id="GLOW"><stop offset="0" stop-color="{P["glow"]}" stop-opacity="0.42"/><stop offset="0.55" stop-color="{P["glow"]}" stop-opacity="0.12"/><stop offset="1" stop-color="{P["glow"]}" stop-opacity="0"/></radialGradient>'
        + bevel("bev", 2.2, 5) + bevel("bevS", 1.2, 3, 3) + bevel("bevB", 5, 7, 9)
        + '<filter id="soft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="9"/></filter>'
        + '<filter id="soft2" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>'
        + "</defs>"
    )


def bowl_path(t):
    top, bot, hw = t["top"], t["bot"], t["hw"]
    h = bot - top
    return (f"M{CX - hw},{top} C{CX - hw},{top + 0.62 * h} {CX - 0.5 * hw},{bot} {CX - 36},{bot} L{CX + 36},{bot} "
            f"C{CX + 0.5 * hw},{bot} {CX + hw},{top + 0.62 * h} {CX + hw},{top} Z")


def gem(x, y, r, P):
    t = P["t"]
    return (f'<circle cx="{x}" cy="{y}" r="{r + 4}" fill="{t["mid"]}" stroke="{t["deep"]}" stroke-width="1.5" filter="url(#bevS)"/>'
            f'<circle cx="{x}" cy="{y}" r="{r}" fill="url(#GEM)"/>'
            f'<ellipse cx="{x - r * 0.3}" cy="{y - r * 0.38}" rx="{r * 0.34}" ry="{r * 0.2}" fill="#fff" opacity="0.85"/>')


def beads(points, r, P):
    t = P["t"]
    return f'<g fill="{t["light"]}" stroke="{t["deep"]}" stroke-width="0.8" filter="url(#bevS)">' + "".join(
        f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}"/>' for x, y in points) + "</g>"


HANDLE = {
    "week": ("M6,34 C-150,6 -160,236 80,238", 24, ""),
    "month": ("M6,30 C-120,-26 -196,60 -150,132 C-120,178 -70,150 -92,112 M-150,132 C-176,214 -80,250 100,252", 22,
              "M-120,214 C-160,236 -150,280 -118,276 C-100,272 -100,252 -114,250"),
    "year": ("M6,30 C-96,-50 -214,6 -176,104 C-150,166 -86,140 -108,96 M-176,104 C-206,190 -120,262 100,292", 22,
             "M-150,216 C-196,236 -190,292 -150,290 C-128,288 -126,262 -142,258 M6,30 C-20,-10 -60,-22 -74,2 C-82,20 -58,30 -52,14"),
}


def handles(period, t, P):
    m = P["m"]
    d, w, extra = HANDLE[period]
    out = ""
    for sx in (1, -1):
        tr = f"translate({CX - t['hw']},{t['top']})" if sx == 1 else f"translate({CX + t['hw']},{t['top']}) scale(-1,1)"
        # The filter sits outside the mirrored group, so both handles are lit from the same side.
        out += (f'<g filter="url(#bevB)"><g transform="{tr}" fill="none" stroke-linecap="round" stroke-linejoin="round">'
                f'<path d="{d}" stroke="{m["deep"]}" stroke-width="{w + 6}"/><path d="{d}" stroke="{m["mid"]}" stroke-width="{w}"/>'
                + (f'<path d="{extra}" stroke="{m["deep"]}" stroke-width="{w * 0.62 + 5}"/><path d="{extra}" stroke="{m["mid"]}" stroke-width="{w * 0.62}"/>' if extra else "")
                + "</g></g>")
    return out


def stem_and_base(period, t, P):
    m, tr = P["m"], P["t"]
    bot, stem = t["bot"], t["stem"]
    mid = (bot + stem) / 2
    first_hw = t["base"][0][0]
    o = [f'<path d="M{CX - 40},{bot - 6} C{CX - 22},{mid - 30} {CX - 22},{mid + 4} {CX - 28},{mid + 26} C{CX - 36},{stem - 28} {CX - first_hw + 26},{stem - 12} {CX - first_hw + 8},{stem + 4} '
         f'L{CX + first_hw - 8},{stem + 4} C{CX + first_hw - 26},{stem - 12} {CX + 36},{stem - 28} {CX + 28},{mid + 26} C{CX + 22},{mid + 4} {CX + 22},{mid - 30} {CX + 40},{bot - 6} Z" '
         f'fill="url(#M)" stroke="{m["shadow"]}" stroke-width="2" filter="url(#bevB)"/>']
    ky = mid - 14
    o.append(f'<ellipse cx="{CX}" cy="{ky}" rx="46" ry="19" fill="url(#T)" stroke="{tr["deep"]}" stroke-width="1.5" filter="url(#bev)"/>')
    if period != "week":
        o.append(gem(CX, ky, 9, P))
        o.append(f'<ellipse cx="{CX}" cy="{ky + 30}" rx="33" ry="10" fill="url(#T)" stroke="{tr["deep"]}" stroke-width="1.2" filter="url(#bevS)"/>')
    big = max(t["base"], key=lambda b: b[2])
    for hw, y, h, kind in t["base"]:
        pal = m if kind == "m" else tr
        g = "M" if kind == "m" else "T"
        o.append(f'<rect x="{CX - hw}" y="{y}" width="{2 * hw}" height="{h}" rx="{min(10, h / 3):.0f}" fill="url(#{g})" stroke="{pal["shadow"]}" stroke-width="2" filter="url(#bev)"/>')
        o.append(f'<rect x="{CX - hw + 8}" y="{y + 4}" width="{2 * hw - 16}" height="3.5" rx="1.7" fill="{pal["hi"]}" opacity="0.7"/>')
        o.append(f'<rect x="{CX - hw + 8}" y="{y + h - 7}" width="{2 * hw - 16}" height="3.5" rx="1.7" fill="{pal["shadow"]}" opacity="0.35"/>')
        if kind == "t" and period != "week" and h >= 28:
            n = int(2 * hw / 22)
            o.append(beads([(CX - hw + 16 + i * (2 * hw - 32) / (n - 1), y + h / 2) for i in range(n)], 5, P))
    hw, y, h, _ = big
    fy, fh = t["flag"]
    fw = fh * 1.5
    # The flag's window: a frame and a dark recess the app lays the flag in.
    o.append(f'<rect x="{CX - fw / 2 - 9}" y="{fy - 9}" width="{fw + 18}" height="{fh + 18}" rx="12" fill="url(#TV)" stroke="{tr["shadow"]}" stroke-width="1.5" filter="url(#bev)"/>')
    o.append(f'<rect x="{CX - fw / 2}" y="{fy}" width="{fw}" height="{fh}" rx="6" fill="{m["shadow"]}"/>')
    o.append(f'<rect x="{CX - fw / 2}" y="{fy}" width="{fw}" height="{fh}" rx="6" fill="none" stroke="#000" stroke-opacity="0.5" stroke-width="3"/>')
    if period != "week":  # studs beside the window
        for sx in (-1, 1):
            x = CX + sx * (fw / 2 + (hw - fw / 2) / 2 + 4)
            if period == "year":
                o.append(gem(x, fy + fh / 2, 11, P))
            else:
                o.append(f'<path d="M{x},{fy + fh / 2 - 20} L{x + 14},{fy + fh / 2} L{x},{fy + fh / 2 + 20} L{x - 14},{fy + fh / 2} Z" fill="url(#TV)" stroke="{tr["deep"]}" stroke-width="1.2" filter="url(#bevS)"/>')
    if period == "year":
        for sx in (-1, 1):  # fluted pilasters at the ends of the window's tier
            x = CX + sx * (hw - 22)
            o.append(f'<rect x="{x - 15}" y="{y + 8}" width="30" height="{h - 16}" rx="5" fill="url(#TV)" stroke="{tr["shadow"]}" stroke-width="1.4" filter="url(#bevS)"/>')
            o.append("".join(f'<path d="M{x + k},{y + 18} V{y + h - 18}" stroke="{tr["deep"]}" stroke-width="2" opacity="0.5"/>' for k in (-6, 0, 6)))
        swag = f"M{CX - fw / 2 - 12},{fy + fh + 2} Q{CX},{fy + fh + 30} {CX + fw / 2 + 12},{fy + fh + 2}"
        o.append(f'<path d="{swag}" fill="none" stroke="{tr["mid"]}" stroke-width="5" stroke-linecap="round" filter="url(#bevS)"/>')
        last = t["base"][-1]
        for sx in (-1, 1):
            o.append(f'<ellipse cx="{CX + sx * (last[0] - 34)}" cy="{last[1] + last[2] + 6}" rx="30" ry="15" fill="url(#T)" stroke="{tr["shadow"]}" stroke-width="1.5" filter="url(#bev)"/>')
    return "".join(o)


def bowl(period, t, P):
    m, tr = P["m"], P["t"]
    top, bot, hw, band = t["top"], t["bot"], t["hw"], t["band"]
    path = bowl_path(t)
    o = [f'<clipPath id="bowl"><path d="{path}"/></clipPath>',
         f'<clipPath id="low"><rect x="0" y="{band}" width="{W}" height="{H}"/></clipPath>',
         f'<path d="{path}" fill="url(#M)" stroke="{m["shadow"]}" stroke-width="2.5" filter="url(#bevB)"/>']
    # Gadroons: lobes around the lower cup, narrower toward the sides as they turn away.
    n = 9 if period == "week" else 11
    lobes = ""
    for i in range(n):
        th = math.radians((i - (n - 1) / 2) * (164 / n))
        x = CX + (hw - 6) * math.sin(th)
        rx = (hw - 6) * math.sin(math.radians(164 / n / 2)) * math.cos(th) * 1.08 + 3
        lobes += f'<ellipse cx="{x:.1f}" cy="{band - 6}" rx="{rx:.1f}" ry="{bot - band + 2}" fill="url(#FL)" stroke="{m["shadow"]}" stroke-width="1.4" stroke-opacity="0.7"/>'
    o.append(f'<g clip-path="url(#bowl)"><g clip-path="url(#low)"><rect x="0" y="{band}" width="{W}" height="{bot - band}" fill="{m["deep"]}"/>{lobes}</g>'
             f'<ellipse cx="{CX}" cy="{bot + 40}" rx="{hw}" ry="110" fill="{m["shadow"]}" opacity="0.42" filter="url(#soft)"/></g>')
    # The band over the gadroons, bowed like the cup.
    x0, x1 = CX - hw, CX + hw
    o.append(f'<g clip-path="url(#bowl)"><path d="M{x0},{band - 16} Q{CX},{band + 8} {x1},{band - 16} L{x1},{band + 4} Q{CX},{band + 28} {x0},{band + 4} Z" fill="url(#T)" stroke="{tr["deep"]}" stroke-width="1.5" filter="url(#bevS)"/>')
    pts = []
    k = 15 if period == "week" else 19
    for i in range(k):
        u = (i + 0.5) / k
        x = x0 + u * (x1 - x0)
        y = (1 - u) ** 2 * (band - 6) + 2 * u * (1 - u) * (band + 18) + u * u * (band - 6)
        pts.append((x, y))
    o.append(beads(pts, 5.2 if period == "week" else 4.6, P) + "</g>")
    # Reflections on the smooth upper cup.
    o.append(f'<g clip-path="url(#bowl)"><rect x="{CX - hw * 0.66:.0f}" y="{top + 30}" width="26" height="{band - top - 62}" rx="13" fill="#fff" opacity="0.55" filter="url(#soft2)"/>'
             f'<rect x="{CX - hw * 0.5:.0f}" y="{top + 44}" width="9" height="{(band - top) * 0.5:.0f}" rx="4.5" fill="#fff" opacity="0.5" filter="url(#soft2)"/>'
             f'<rect x="{CX + hw * 0.7:.0f}" y="{top + 36}" width="16" height="{band - top - 80}" rx="8" fill="{m["hi"]}" opacity="0.28" filter="url(#soft2)"/></g>')
    if period == "year":  # a year's cup: lozenges under the rim and a jewelled band
        loz = "".join(f'<path d="M{x},{top + 24} l9,13 l-9,13 l-9,-13 z"/>' for x in range(CX - hw + 22, CX + hw - 10, 26))
        o.append(f'<g clip-path="url(#bowl)"><g fill="url(#TV)" stroke="{tr["deep"]}" stroke-width="1" filter="url(#bevS)">{loz}</g></g>')
        for dx in (-150, -100, 100, 150):
            o.append(gem(CX + dx, band + 4 - abs(dx) * 0.035, 8, P))
    # The medallion: a beaded ring around enamel; the app lays the subject's emblem on it.
    cy, r = t["med"]
    if period == "year":
        o.append(wreath(CX, cy, r + 34, P))
    o.append(f'<circle cx="{CX}" cy="{cy}" r="{r + 15}" fill="url(#TV)" stroke="{tr["shadow"]}" stroke-width="1.5" filter="url(#bev)"/>')
    if period != "week":
        o.append(beads([(CX + (r + 8.5) * math.cos(a * math.pi / 18), cy + (r + 8.5) * math.sin(a * math.pi / 18)) for a in range(36)], 3.6, P))
    o.append(f'<circle cx="{CX}" cy="{cy}" r="{r}" fill="url(#EN)" stroke="{P["enamel"][2]}" stroke-width="3"/>')
    o.append(f'<path d="M{CX - r * 0.8:.1f},{cy - r * 0.34:.1f} A{r * 0.88:.1f},{r * 0.88:.1f} 0 0 1 {CX + r * 0.3:.1f},{cy - r * 0.83:.1f}" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round" opacity="0.28" filter="url(#soft2)"/>')
    return "".join(o)


def wreath(cx, cy, r, P):
    m = P["m"]
    leaves = ""
    for side in (1, -1):
        for a in range(18, 168, 15):
            ang = math.radians(a)
            x = cx + side * r * math.sin(ang)
            y = cy + r * math.cos(ang)
            rot = -side * (a - 34)
            leaves += f'<ellipse cx="{x:.1f}" cy="{y:.1f}" rx="8.5" ry="21" transform="rotate({rot:.1f} {x:.1f} {y:.1f})"/>'
    return (f'<g fill="url(#LEAF)" stroke="{m["deep"]}" stroke-width="1.2" filter="url(#bev)">{leaves}</g>'
            + f'<g filter="url(#bevS)"><path d="M{cx - 20},{cy + r + 2} q20,16 40,0 l8,16 q-28,14 -56,0 z" fill="url(#TV)" stroke="{P["t"]["deep"]}" stroke-width="1.2"/></g>')


def rim_or_lid(period, t, P):
    """The cup's mouth (week) or its lid and the knob the topper stands on; returns (svg, topper y)."""
    m, tr = P["m"], P["t"]
    top, hw = t["top"], t["hw"]
    if t["lid"] is None:
        return (f'<ellipse cx="{CX}" cy="{top}" rx="{hw + 12}" ry="30" fill="url(#T)" stroke="{tr["shadow"]}" stroke-width="2" filter="url(#bev)"/>'
                f'<ellipse cx="{CX}" cy="{top + 2}" rx="{hw - 8}" ry="19" fill="url(#IN)" stroke="{m["shadow"]}" stroke-width="1.5"/>'
                f'<ellipse cx="{CX}" cy="{top + 12}" rx="{hw - 40}" ry="9" fill="{m["mid"]}" opacity="0.35" filter="url(#soft2)"/>', top + 6)
    dome, fin = t["lid"]
    o = [f'<path d="M{CX - hw - 2},{top} C{CX - hw + 6},{dome + 18} {CX - 90},{dome} {CX - 40},{dome - 6} L{CX + 40},{dome - 6} C{CX + 90},{dome} {CX + hw - 6},{dome + 18} {CX + hw + 2},{top} Z" '
         f'fill="url(#M)" stroke="{m["shadow"]}" stroke-width="2.5" filter="url(#bevB)"/>']
    o.append(f'<clipPath id="lid"><path d="M{CX - hw - 2},{top} C{CX - hw + 6},{dome + 18} {CX - 90},{dome} {CX - 40},{dome - 6} L{CX + 40},{dome - 6} C{CX + 90},{dome} {CX + hw - 6},{dome + 18} {CX + hw + 2},{top} Z"/></clipPath>')
    ribs = "".join(f'<path d="M{CX + dx * 0.2:.0f},{dome - 6} Q{CX + dx * 0.75:.0f},{dome + 16} {CX + dx:.0f},{top}" />' for dx in (-170, -120, -66, 0, 66, 120, 170))
    o.append(f'<g clip-path="url(#lid)" fill="none" stroke="{m["shadow"]}" stroke-width="2" opacity="0.5">{ribs}</g>')
    o.append(f'<g clip-path="url(#lid)"><rect x="{CX - hw * 0.62:.0f}" y="{dome + 4}" width="22" height="{top - dome}" rx="11" fill="#fff" opacity="0.5" filter="url(#soft2)" transform="rotate(14 {CX - hw * 0.6:.0f} {top})"/></g>')
    o.append(f'<rect x="{CX - hw - 14}" y="{top - 13}" width="{2 * hw + 28}" height="27" rx="13" fill="url(#T)" stroke="{tr["shadow"]}" stroke-width="2" filter="url(#bev)"/>')
    n = 21
    o.append(beads([(CX - hw + i * 2 * hw / (n - 1), top + 0.5) for i in range(n)], 5, P))
    if period == "year":
        for dx in (-118, 0, 118):
            o.append(gem(CX + dx, (top + dome) / 2 + 6 + abs(dx) * 0.06, 10, P))
    o.append(f'<ellipse cx="{CX}" cy="{dome - 8}" rx="50" ry="13" fill="url(#T)" stroke="{tr["deep"]}" stroke-width="1.5" filter="url(#bev)"/>')
    o.append(f'<path d="M{CX - 22},{dome - 10} C{CX - 14},{dome - 26} {CX - 14},{fin + 8} {CX - 26},{fin} L{CX + 26},{fin} C{CX + 14},{fin + 8} {CX + 14},{dome - 26} {CX + 22},{dome - 10} Z" fill="url(#M)" stroke="{m["shadow"]}" stroke-width="1.5" filter="url(#bev)"/>')
    o.append(f'<ellipse cx="{CX}" cy="{fin}" rx="32" ry="9" fill="url(#T)" stroke="{tr["deep"]}" stroke-width="1.5" filter="url(#bevS)"/>')
    if period == "year":
        o.append(crown(t, P))
    return "".join(o), fin - 2


def cap(y, s, P):
    """The mortarboard of a graduate trophy, standing on y."""
    m, tr = P["m"], P["t"]
    return (f'<g transform="translate({CX},{y}) scale({s})">'
            f'<g filter="url(#bevB)"><path d="M-62,-62 V-18 C-62,6 62,6 62,-18 V-62 Z" fill="url(#M)" stroke="{m["shadow"]}" stroke-width="2.5"/>'
            f'<path d="M0,-128 L150,-76 L0,-24 L-150,-76 Z" fill="url(#MV)" stroke="{m["shadow"]}" stroke-width="2.5" stroke-linejoin="round"/></g>'
            f'<path d="M0,-116 L118,-76" stroke="{m["hi"]}" stroke-width="4" opacity="0.75" stroke-linecap="round"/>'
            f'<path d="M-132,-73 L0,-30 L132,-73" fill="none" stroke="{m["shadow"]}" stroke-width="3" opacity="0.35"/>'
            f'<g filter="url(#bevS)"><path d="M0,-78 Q70,-70 122,-58 V2" fill="none" stroke="{tr["mid"]}" stroke-width="6" stroke-linecap="round"/>'
            f'<circle cx="0" cy="-78" r="12" fill="url(#TV)" stroke="{tr["deep"]}" stroke-width="1.5"/>'
            f'<path d="M112,0 h20 l8,54 h-36 z" fill="url(#TV)" stroke="{tr["deep"]}" stroke-width="1.5"/><rect x="110" y="-6" width="24" height="12" rx="4" fill="{tr["light"]}" stroke="{tr["deep"]}" stroke-width="1.2"/></g>'
            f'<path d="M116,14 v34 M124,14 v36 M131,14 v34" stroke="{tr["deep"]}" stroke-width="1.5" opacity="0.6"/></g>')


def sprout(y, s, leaves, P):
    """The seedling of a learn trophy, growing from y; more leaves with a longer period."""
    m = P["m"]
    leaf = "M0,0 C26,-34 84,-56 128,-34 C104,10 46,26 0,0 Z"
    vein = "M6,-2 C44,-18 84,-30 118,-32"
    spots = [(8, -96, -8, 1.0, 1), (-6, -58, 16, 0.86, -1), (4, -138, -58, 0.7, 1), (-2, -126, 40, 0.74, -1), (0, -168, -84, 0.52, 1)][:leaves]
    top = -176 if leaves == 5 else (-150 if leaves >= 3 else -104)
    o = f'<g transform="translate({CX},{y}) scale({s})"><g filter="url(#bev)"><path d="M-7,6 C-9,-50 -5,-100 -2,{top} L5,{top} C6,-100 8,-50 8,6 Z" fill="url(#M)" stroke="{m["shadow"]}" stroke-width="2"/>'
    for x, ly, rot, sc, side in spots:
        o += f'<g transform="translate({x},{ly}) scale({side * sc},{sc}) rotate({rot})"><path d="{leaf}" fill="url(#LEAF)" stroke="{m["shadow"]}" stroke-width="{2 / sc:.1f}"/></g>'
    o += "</g>"
    for x, ly, rot, sc, side in spots:
        o += f'<g transform="translate({x},{ly}) scale({side * sc},{sc}) rotate({rot})"><path d="{vein}" fill="none" stroke="{m["deep"]}" stroke-width="{2.4 / sc:.1f}" opacity="0.55" stroke-linecap="round"/></g>'
    return o + "</g>"


def sunburst(t, P):
    """Rays behind a year's cup."""
    cx, cy, r = CX, t["med"][0] - 40, 600
    rays = ""
    n = 28
    for i in range(n):
        a0 = 2 * math.pi * i / n
        a1 = a0 + 2 * math.pi / n * (0.34 if i % 2 else 0.5)
        rays += f'<path d="M{cx},{cy} L{cx + r * math.cos(a0):.0f},{cy + r * math.sin(a0):.0f} L{cx + r * math.cos(a1):.0f},{cy + r * math.sin(a1):.0f} Z"/>'
    return (f'<radialGradient id="RAY" gradientUnits="userSpaceOnUse" cx="{cx}" cy="{cy}" r="{r}"><stop offset="0.15" stop-color="{P["t"]["hi"]}" stop-opacity="0.75"/>'
            f'<stop offset="0.55" stop-color="{P["glow"]}" stop-opacity="0.3"/><stop offset="0.86" stop-color="{P["glow"]}" stop-opacity="0"/></radialGradient>'
            f'<g fill="url(#RAY)">{rays}</g>')


def laurels(t, P):
    """Two laurel branches rising from a year's plinth around the cup."""
    m = P["m"]
    out = ""
    for side in (1, -1):
        p0 = (CX - side * 228, 1092)
        p1 = (CX - side * 520, 860)
        p2 = (CX - side * 372, 372)
        leaves = ""
        n = 15
        for i in range(n):
            u = 0.1 + 0.9 * i / (n - 1)
            x = (1 - u) ** 2 * p0[0] + 2 * u * (1 - u) * p1[0] + u * u * p2[0]
            y = (1 - u) ** 2 * p0[1] + 2 * u * (1 - u) * p1[1] + u * u * p2[1]
            dx = 2 * (1 - u) * (p1[0] - p0[0]) + 2 * u * (p2[0] - p1[0])
            dy = 2 * (1 - u) * (p1[1] - p0[1]) + 2 * u * (p2[1] - p1[1])
            ang = math.degrees(math.atan2(dy, dx)) + 90
            size = 1.0 - 0.35 * u
            for k in (-1, 1):
                if i == n - 1 and k == 1:
                    continue
                rot = ang + k * 34
                ox, oy = x + k * 20 * size * math.cos(math.radians(ang)), y + k * 20 * size * math.sin(math.radians(ang))
                leaves += f'<ellipse cx="{ox:.1f}" cy="{oy:.1f}" rx="{15 * size:.1f}" ry="{43 * size:.1f}" transform="rotate({rot:.1f} {ox:.1f} {oy:.1f})"/>'
        tip_rot = math.degrees(math.atan2(p2[1] - p1[1], p2[0] - p1[0])) + 90
        leaves += f'<ellipse cx="{p2[0]}" cy="{p2[1] - 24}" rx="11" ry="34" transform="rotate({tip_rot:.1f} {p2[0]} {p2[1]})"/>'
        out += (f'<g filter="url(#bev)"><path d="M{p0[0]},{p0[1]} Q{p1[0]},{p1[1]} {p2[0]},{p2[1]}" fill="none" stroke="{m["dark"]}" stroke-width="9" stroke-linecap="round"/>'
                f'<g fill="url(#LEAF)" stroke="{m["deep"]}" stroke-width="1.4">{leaves}</g></g>')
    return out


def crown(t, P):
    """A coronet around the foot of a year's finial."""
    tr = P["t"]
    y = t["lid"][0] - 12
    pts = [(-74, 0), (-84, -44), (-58, -24), (-42, -62), (-22, -28), (0, -74), (22, -28), (42, -62), (58, -24), (84, -44), (74, 0)]
    d = "M" + " L".join(f"{CX + x},{y + dy}" for x, dy in pts) + f" Q{CX},{y + 16} {CX - 74},{y} Z"
    o = f'<path d="{d}" fill="url(#TV)" stroke="{tr["shadow"]}" stroke-width="1.8" stroke-linejoin="round" filter="url(#bev)"/>'
    for x, dy in ((-84, -44), (-42, -62), (0, -74), (42, -62), (84, -44)):
        o += gem(CX + x, y + dy - 4, 6.5, P)
    o += f'<path d="M{CX - 74},{y} Q{CX},{y + 16} {CX + 74},{y} L{CX + 72},{y + 12} Q{CX},{y + 28} {CX - 72},{y + 12} Z" fill="url(#T)" stroke="{tr["deep"]}" stroke-width="1.4" filter="url(#bevS)"/>'
    return o


def sparkles(period, P):
    if period == "week":
        return ""
    pts = [(150, 330, 1.0), (850, 250, 0.8)] if period == "month" else [(96, 250, 1.2), (900, 190, 1.0), (930, 640, 0.75), (70, 700, 0.85), (800, 70, 0.6), (210, 110, 0.7), (950, 420, 0.5), (60, 470, 0.55)]
    c = P["t"]["hi"]
    return "".join(
        f'<g transform="translate({x},{y}) scale({s})"><circle r="26" fill="{P["glow"]}" opacity="0.5" filter="url(#soft)"/>'
        f'<path d="M0,-34 Q3,-3 34,0 Q3,3 0,34 Q-3,3 -34,0 Q-3,-3 0,-34Z" fill="{c}"/></g>' for x, y, s in pts)


def trophy_svg(cat, period):
    P, t = PAL[cat], TIER[period]
    lid, topper_y = rim_or_lid(period, t, P)
    last = t["base"][-1]
    ground = last[1] + last[2] + (14 if period == "year" else 4)
    scale = {"week": 1.0, "month": 0.94, "year": 1.0}[period]
    topper = (cap(topper_y + (10 if period == "week" else 0), scale * (1.12 if period == "week" else 1), P) if cat == "graduate"
              else sprout(topper_y, scale * (1.18 if period == "week" else 1.0), {"week": 2, "month": 3, "year": 5}[period], P))
    body = (
        f'<ellipse cx="{CX}" cy="{(t["top"] + ground) / 2 - 40}" rx="{440 / FIT[period][0]:.0f}" ry="{(ground - 150) / 2 + 30}" fill="url(#GLOW)"/>'
        f'<ellipse cx="{CX}" cy="{ground}" rx="{last[0] + 26}" ry="17" fill="#000" opacity="0.4" filter="url(#soft)"/>'
        + (sunburst(t, P) + laurels(t, P) if period == "year" else "")
        + sparkles(period, P) + handles(period, t, P) + stem_and_base(period, t, P) + bowl(period, t, P) + lid + topper
    )
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}">{defs(cat)}<g transform="translate({CX},{FOOT}) scale({FIT[period][0]}) translate({-CX},{-FIT[period][1]})">{body}</g></svg>'


def emblem_svg(subject, cat):
    """A subject's emblem in the cup's trim metal, on a 600 square."""
    t = PAL[cat]["t"]
    if subject == "symbols":
        art = ('<text x="-250" y="96" font-family="IPAGothic" font-size="330">あ</text>'
               '<text x="38" y="-28" font-family="Charis" font-size="250">Ω</text>'
               '<text x="60" y="214" font-family="Charis" font-size="230">Ж</text>')
        mask = ""
    elif subject == "words":
        art = ('<path d="M-20,-250 h210 a44,44 0 0 1 44,44 v130 a44,44 0 0 1 -44,44 h-20 v-60 a70,70 0 0 0 -70,-70 h-164 v-44 a44,44 0 0 1 44,-44 z" opacity="0.8"/>'
               '<path d="M-200,-120 h300 a50,50 0 0 1 50,50 v170 a50,50 0 0 1 -50,50 h-170 l-96,96 v-96 h-34 a50,50 0 0 1 -50,-50 v-170 a50,50 0 0 1 50,-50 z" mask="url(#cut)"/>')
        mask = ('<mask id="cut"><rect x="-300" y="-300" width="600" height="600" fill="#fff"/>'
                '<text x="-50" y="76" text-anchor="middle" font-family="Garamond" font-weight="600" font-size="176" fill="#000">Abc</text></mask>')
    elif subject == "phrases":  # one wide speech bubble holding lines of a sentence, and its full stop
        art = ('<path d="M-200,-206 h400 a60,60 0 0 1 60,60 v216 a60,60 0 0 1 -60,60 h-210 l-112,104 v-104 h-78 a60,60 0 0 1 -60,-60 v-216 a60,60 0 0 1 60,-60 z" mask="url(#cut)"/>')
        mask = ('<mask id="cut"><rect x="-300" y="-300" width="600" height="600" fill="#fff"/><g fill="#000">'
                '<rect x="-184" y="-138" width="368" height="46" rx="23"/><rect x="-184" y="-58" width="368" height="46" rx="23"/>'
                '<rect x="-184" y="22" width="210" height="46" rx="23"/><circle cx="80" cy="45" r="27"/></g></mask>')
    else:
        art = ('<g mask="url(#cut)"><g stroke-width="26" fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="M0,-120 V-10 M-176,96 V-10 H176 V96 M0,-10 V96"/></g>'
               '<circle cx="0" cy="-176" r="74"/>'
               '<rect x="-246" y="92" width="140" height="140" rx="26"/><rect x="-70" y="92" width="140" height="140" rx="26"/><rect x="106" y="92" width="140" height="140" rx="26"/></g>')
        mask = ('<mask id="cut"><rect x="-300" y="-300" width="600" height="600" fill="#fff"/><g fill="#000">'
                '<circle cx="0" cy="-176" r="30"/><rect x="-204" y="134" width="56" height="56" rx="10"/><rect x="-28" y="134" width="56" height="56" rx="10"/><rect x="148" y="134" width="56" height="56" rx="10"/></g></mask>')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="-300 -300 600 600" width="600" height="600"><style>{font_css()}</style>'
            f'<defs>{grad("TV", [(0, t["hi"]), (0.45, t["light"]), (1, t["dark"])], "x2=\'0.3\' y2=\'1\'")}{bevel("bev", 4, 7, 7)}{mask}</defs>'
            f'<g fill="url(#TV)" stroke="url(#TV)" stroke-width="0" filter="url(#bev)">{art}</g></svg>')


def main():
    build = HERE / "build"
    build.mkdir(exist_ok=True)
    jobs = []
    for cat in PAL:
        for period in TIER:
            (build / f"{cat}_{period}.svg").write_text(trophy_svg(cat, period))
            jobs.append([f"{cat}_{period}", W, H, 1])
        for subject in ("symbols", "words", "phrases", "rules"):
            (build / f"emblem_{subject}_{cat}.svg").write_text(emblem_svg(subject, cat))
            jobs.append([f"emblem_{subject}_{cat}", 600, 600, 0.5])
    (build / "jobs.json").write_text(json.dumps(jobs))
    (build / "layout.json").write_text(json.dumps(layout(), indent=1))
    subprocess.run(["node", str(HERE / "render.js"), str(build), str(OUT)], check=True)
    print(json.dumps(layout()))


if __name__ == "__main__":
    sys.exit(main())
