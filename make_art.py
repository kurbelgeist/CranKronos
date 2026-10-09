#!/usr/bin/env python3
"""CranKronos art: every sprite, cloud and plate is drawn here once, used twice.

    python3 make_art.py mockups   # mockups/<palette>_<screen>.png + mockups/sheet_<palette>.png
    python3 make_art.py export    # source/images/*.png imagetables for art.lua (M3)

The mockups ARE the game art (same functions, same pixels), so what the loop-0
review scores is what art.lua will blit. Text uses the Playdate SDK bitmap
fonts through tools/pdfont.py, and the big lettering parses
source/ui/strokefont.lua, so widths and strokes match the device.

Composition (SKILL.md 9a/9c): the player's plane is the focal actor, 36 px,
always at the centre; enemies 24-28 px; bosses 84-96 px; three cloud layers
for depth and speed; gameplay carries at most 4 text items (score, year, a
popup) and says everything else with icons, pips and arrows.
"""
import math
import os
import random
import re
import sys

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "tools"))
from pdfont import load  # noqa: E402

W, H = 400, 240
CX, CY = 200, 124                                                  # the player's plane, always
F_SMALL = load("Roobert/Roobert-10-Bold.fnt")                      # captions (Kai: legibility)
F_MED = load("Roobert/Roobert-11-Bold.fnt")                        # plates, menus
F_BIG = load("Nontendo/Nontendo-Bold-2x.fnt")                      # 26 px: wordmark

ERAS = [1910, 1940, 1970, 1982, 2001]
ENEMY = {1910: "biplane", 1940: "mono", 1970: "heli", 1982: "jet", 2001: "ufo"}
BOSS = {1910: "blimp", 1940: "bomber", 1970: "twinrotor", 1982: "bigjet", 2001: "mother"}

# sky tone per era: w white, l light (dots), d dusk (dark with light dots), k black, s stars
PALETTES = {
    "A": {1910: "w", 1940: "l", 1970: "d", 1982: "k", 2001: "s"},   # the day wears on into space
    "D": {1910: "k", 1940: "k", 1970: "k", 1982: "k", 2001: "s"},   # always night
}


def dark(tone):
    return tone in ("d", "k", "s")


# ---------------------------------------------------------------- stroke font (parsed from the Lua)


def _parse_strokefont():
    src = open(os.path.join(HERE, "source", "ui", "strokefont.lua")).read()
    glyphs = {}
    for m in re.finditer(r'^\s*(?:(\w)|\["(.)"\])\s*=\s*\{(.*)\},\s*$', src, re.M):
        ch = m.group(1) or m.group(2)
        polys = [list(map(int, p.split(","))) for p in re.findall(r"\{\s*([-\d,\s]+?)\s*\}", m.group(3))]
        glyphs[ch] = polys
    return glyphs


STROKE = _parse_strokefont()


def stroke_width(s, scale):
    return len(s) * 5 * scale - scale


def stroke_text(d, s, x, y, scale, fill, width, anchor="l"):
    if anchor == "c":
        x -= stroke_width(s, scale) // 2
    elif anchor == "r":
        x -= stroke_width(s, scale)
    for ch in s:
        for poly in STROKE.get(ch.upper(), STROKE["?"]):
            pts = [(x + poly[i] * scale, y + poly[i + 1] * scale) for i in range(0, len(poly), 2)]
            if len(pts) == 1:
                pts = pts * 2
            d.line(pts, fill=fill, width=width, joint="curve")
            r = width // 2
            for px_, py_ in (pts[0], pts[-1]):
                d.ellipse((px_ - r, py_ - r, px_ + r, py_ + r), fill=fill)
        x += 5 * scale


def stroke_text_rimmed(d, s, x, y, scale, width, fg, rim, anchor="l"):
    stroke_text(d, s, x + 3, y + 3, scale, rim, width + 4, anchor)       # hard shadow
    stroke_text(d, s, x, y, scale, rim, width + 4, anchor)               # rim
    stroke_text(d, s, x, y, scale, fg, width, anchor)


# ---------------------------------------------------------------- canvas


def new(tone="w"):
    img = Image.new("1", (W, H), 0 if dark(tone) else 1)
    d = ImageDraw.Draw(img)
    sky(img, tone)
    return img, d


def sky(img, tone, box=(0, 0, W, H)):
    p = img.load()
    x0, y0, x1, y1 = box
    rng = random.Random(7)
    for y in range(y0, y1):
        for x in range(x0, x1):
            if tone == "w":
                v = 1
            elif tone == "l":
                v = 0 if (x % 8 == 0 and y % 4 == 0) or (x % 8 == 4 and y % 4 == 2) else 1
            elif tone == "d":
                v = 1 if (x % 4 == 0 and y % 4 == 2) else 0
            else:
                v = 0
            p[x, y] = v
    if tone == "s":
        for _ in range(140):
            x, y = rng.randrange(x0, x1), rng.randrange(y0, y1)
            p[x, y] = 1
            if rng.random() < 0.15 and x + 1 < x1 and y + 1 < y1:
                p[x + 1, y] = p[x - 1, y] = p[x, y + 1] = p[x, y - 1] = 1


# ---------------------------------------------------------------- shapes (local coords, nose up)


def rot(pts, cx, cy, ang, s=1.0):
    a = math.radians(ang)
    c, si = math.cos(a), math.sin(a)
    return [(cx + (x * c - y * si) * s, cy + (x * si + y * c) * s) for x, y in pts]


def ell(rx, ry, ox=0, oy=0, n=20):
    return [(ox + rx * math.cos(2 * math.pi * k / n), oy + ry * math.sin(2 * math.pi * k / n)) for k in range(n)]


def rectp(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


SHAPES = {
    # the player's ship: a swept chrono-fighter, 36 wide, 38 long
    "player": dict(
        body=[[(0, -19), (3, -13), (3, 9), (9, 15), (9, 18), (-9, 18), (-9, 15), (-3, 9), (-3, -13)],
              [(-18, 3), (-3, -7), (3, -7), (18, 3), (18, 8), (3, 4), (-3, 4), (-18, 8)]],
        detail=[("poly", ell(1.6, 4, 0, -8, 10)), ("line", [(-12, 4), (-3, -1)]), ("line", [(12, 4), (3, -1)])]),
    "biplane": dict(
        body=[rectp(-13, -6, 13, 1), [(0, -11), (2, -9), (2, 9), (0, 11), (-2, 9), (-2, -9)], rectp(-6, 7, 6, 10)],
        detail=[("line", [(-8, -6), (-8, 1)]), ("line", [(8, -6), (8, 1)]), ("line", [(-4, -12), (4, -12)])]),
    "mono": dict(
        body=[[(0, -12), (2, -10), (2, 10), (0, 12), (-2, 10), (-2, -10)], [(-13, -2), (13, -2), (11, 4), (-11, 4)],
              [(-5, 8), (5, 8), (4, 11), (-4, 11)]],
        detail=[("poly", ell(1.2, 2.4, 0, -4, 8)), ("dot", (-8, 1)), ("dot", (8, 1))]),
    "heli": dict(
        body=[ell(7, 10, 0, -3, 16), rectp(-2, 5, 2, 16), rectp(-5, 14, 5, 17)],
        detail=[("poly", ell(2.5, 3, 0, -5, 8))],
        blades=14),
    "jet": dict(
        body=[[(0, -14), (4, -4), (13, 7), (13, 10), (3, 8), (4, 13), (-4, 13), (-3, 8), (-13, 10), (-13, 7), (-4, -4)]],
        detail=[("line", [(0, -9), (0, -3)]), ("line", [(-9, 8), (-4, 5)]), ("line", [(9, 8), (4, 5)])]),
    "ufo": dict(
        body=[ell(13, 13, n=24)],
        detail=[("ring", (0, 0, 8)), ("poly", ell(4, 4, n=12)), ("dot", (0, -11)), ("dot", (11, 0)), ("dot", (0, 11)),
                ("dot", (-11, 0))]),
    # bosses (nose up; drawn heading left or right)
    "blimp": dict(
        body=[ell(15, 44, n=36), [(-6, 34), (-18, 46), (-18, 50), (-4, 42)], [(6, 34), (18, 46), (18, 50), (4, 42)],
              rectp(-4, -8, 4, 14)],
        detail=[("line", [(-15, -20), (15, -20)]), ("line", [(-15, 0), (15, 0)]), ("line", [(-14, 20), (14, 20)]),
                ("line", [(0, -42), (0, 40)])]),
    "bomber": dict(
        body=[[(0, -32), (5, -26), (5, 26), (0, 30), (-5, 26), (-5, -26)], [(-44, -5), (44, -5), (42, 6), (-42, 6)],
              [(-16, 22), (16, 22), (14, 29), (-14, 29)], ell(4, 8, -15, -6, 10), ell(4, 8, 15, -6, 10),
              ell(4, 8, -30, -6, 10), ell(4, 8, 30, -6, 10)],
        detail=[("poly", ell(2, 4, 0, -22, 8)), ("line", [(-40, 1), (40, 1)])]),
    "twinrotor": dict(
        body=[[(-8, -36), (8, -36), (10, -28), (10, 32), (6, 40), (-6, 40), (-10, 32), (-10, -28)]],
        detail=[("poly", ell(4, 4, 0, -30, 8)), ("line", [(-10, 0), (10, 0)]), ("line", [(-10, 12), (10, 12)])],
        rotors=[(0, -28, 30), (0, 30, 30)]),
    "bigjet": dict(
        body=[[(0, -44), (5, -34), (5, -10), (48, 16), (48, 21), (5, 10), (5, 32), (16, 42), (16, 45), (-16, 45),
               (-16, 42), (-5, 32), (-5, 10), (-48, 21), (-48, 16), (-5, -10), (-5, -34)]],
        detail=[("poly", ell(3, 5, 18, 8, 8)), ("poly", ell(3, 5, 32, 14, 8)), ("poly", ell(3, 5, -18, 8, 8)),
                ("poly", ell(3, 5, -32, 14, 8)), ("line", [(0, -38), (0, 28)])]),
    "mother": dict(
        body=[ell(46, 46, n=48)],
        detail=[("ring", (0, 0, 34)), ("ring", (0, 0, 20)), ("poly", ell(10, 10, n=16))]
        + [("dot", (int(40 * math.cos(k * math.pi / 6)), int(40 * math.sin(k * math.pi / 6)))) for k in range(12)]),
}


def rings(img, polys, layers, holes=()):
    """Paint a body as a mask, then rings around it by dilation: layers is a
    list of (radius, colour) from the outside in, then the body is filled by
    the caller. Lines drawn with a width leave gaps at the vertices once the
    fill eats their inner half; a dilated mask never does."""
    xs = [px_ for p in polys for px_, _ in p]
    ys = [py_ for p in polys for _, py_ in p]
    pad = max([r for r, _ in layers] + [0]) + 2
    ox, oy = int(min(xs)) - pad, int(min(ys)) - pad
    mw, mh = int(max(xs)) - ox + pad + 1, int(max(ys)) - oy + pad + 1
    m = Image.new("L", (mw, mh), 0)
    md = ImageDraw.Draw(m)
    for p in polys:
        md.polygon([(a - ox, b - oy) for a, b in p], fill=255)
    for p in holes:
        md.polygon([(a - ox, b - oy) for a, b in p], fill=0)
    ip = img.load()
    for r, colour in layers:
        g = m.filter(ImageFilter.MaxFilter(2 * r + 1)) if r else m
        gp = g.load()
        for j in range(mh):
            for i in range(mw):
                if gp[i, j] > 127 and 0 <= ox + i < img.size[0] and 0 <= oy + j < img.size[1]:
                    ip[ox + i, oy + j] = colour


def draw_shape(d, kind, x, y, ang, body, detail, halo=None, halo_w=2, s=1.0, frame=0, dents=0):
    sh = SHAPES[kind]
    polys = [rot(p, x, y, ang, s) for p in sh["body"]]
    if halo is not None:
        rings(d._image, polys, [(halo_w, halo)])
    for p in polys:
        d.polygon(p, fill=body)
    for typ, data in sh.get("detail", []):
        if typ == "poly":
            d.polygon(rot(data, x, y, ang, s), fill=detail)
        elif typ == "line":
            d.line(rot(data, x, y, ang, s), fill=detail, width=1)
        elif typ == "dot":
            (px_, py_), = rot([data], x, y, ang, s)
            d.rectangle((px_ - 1, py_ - 1, px_ + 1, py_ + 1), fill=detail)
        elif typ == "ring":
            ox, oy, r = data
            (px_, py_), = rot([(ox, oy)], x, y, ang, s)
            d.ellipse((px_ - r * s, py_ - r * s, px_ + r * s, py_ + r * s), outline=detail, width=1)
    if "blades" in sh:                                   # main rotor: two long blades, spun by frame
        L = sh["blades"]
        for k in range(2):
            a = frame * 37 + k * 90
            p = rot([(-L, 0), (L, 0)], 0, 0, a)
            p = rot(p, x, y + 0, ang, s) if False else [(x + (px_) * s, y + (py_) * s) for px_, py_ in
                                                      rot(p, 0, -2, 0)]
            p = rot([(-L, 0), (L, 0)], 0, 0, a)
            cxr, cyr = rot([(0, -2)], x, y, ang, s)[0]
            q = [(cxr + px_ * s, cyr + py_ * s) for px_, py_ in p]
            if halo is not None:
                d.line(q, fill=halo, width=4)
            d.line(q, fill=body, width=2)
        for p in polys:                                   # the cabin sits over its own rotor
            d.polygon(p, fill=body)
        for typ, data in sh.get("detail", []):
            if typ == "poly":
                d.polygon(rot(data, x, y, ang, s), fill=detail)
    for ox, oy, L in sh.get("rotors", []):
        cxr, cyr = rot([(ox, oy)], x, y, ang, s)[0]
        for k in range(3):
            a = frame * 23 + k * 60
            p = rot([(-L, 0), (L, 0)], 0, 0, a)
            q = [(cxr + px_ * s, cyr + py_ * s) for px_, py_ in p]
            if halo is not None:
                d.line(q, fill=halo, width=5)
            d.line(q, fill=body, width=2)
    # damage dents: black notches bitten out of the hull edge, one per hit taken
    rng = random.Random(kind)
    pts = sh["body"][0]
    for k in range(dents):
        px_, py_ = pts[(k * 7 + 3) % len(pts)]
        cx_, cy_ = rot([(px_ * 0.85, py_ * 0.85)], x, y, ang, s)[0]
        r = 3 + rng.randrange(3)
        d.polygon([(cx_ - r, cy_), (cx_, cy_ - r), (cx_ + r, cy_ + 1), (cx_ + 1, cy_ + r)], fill=detail)


def enemy(d, kind, x, y, ang, tone, frame=0, dents=0):
    """Threats are black cores everywhere. By night a 2 px white rim carries
    the silhouette, so an enemy never matches a white cloud top."""
    draw_shape(d, kind, x, y, ang, 0, 1, halo=1, halo_w=1, frame=frame, dents=dents)


DIAL_R = 30


def clear_disc(img, tone, r=DIAL_R + 14, x=CX, y=CY):
    """Clouds never cross the plane: restore the bare sky inside the dial."""
    tmp = Image.new("1", (W, H), 0)
    sky(tmp, tone)
    p, q = img.load(), tmp.load()
    for j in range(int(y - r), int(y + r) + 1):
        for i in range(int(x - r), int(x + r) + 1):
            if 0 <= i < W and 0 <= j < H and (i - x) ** 2 + (j - y) ** 2 <= r * r:
                p[i, j] = q[i, j]


def dial(d, tone, heading, x=CX, y=CY, r=DIAL_R):
    """The heading dial: 24 ticks around the plane (every 90 degrees long), and
    a notch where the crank points. It is the crank, drawn."""
    ink = 1 if dark(tone) else 0
    for k in range(24):
        a = math.radians(k * 15)
        L = 5 if k % 6 == 0 else 2
        d.line((x + math.sin(a) * r, y - math.cos(a) * r, x + math.sin(a) * (r + L), y - math.cos(a) * (r + L)),
               fill=ink, width=2 if k % 6 == 0 else 1)
    a = math.radians(heading)
    tip = (x + math.sin(a) * (r - 3), y - math.cos(a) * (r - 3))
    l_ = (x + math.sin(a - 0.22) * (r + 11), y - math.cos(a - 0.22) * (r + 11))
    r_ = (x + math.sin(a + 0.22) * (r + 11), y - math.cos(a + 0.22) * (r + 11))
    d.polygon([tip, l_, r_], fill=ink)
    d.line([tip, l_, r_, tip], fill=1 - ink, width=1)


# The player's ship, by design. Local coords, nose up, drawn at s = 1.2 (~40 px).
# Every design must stay unlike every enemy: biplane, prop monoplane, rotor,
# delta jet, saucer. Detail kinds: poly (black fill), line, tick (dial ticks).
PLAYER_DESIGNS = {
    "A swept": dict(                                       # the round-1..3 chrono-fighter
        body=[[(0, -19), (3, -13), (3, 9), (9, 15), (9, 18), (-9, 18), (-9, 15), (-3, 9), (-3, -13)],
              [(-18, 3), (-3, -7), (3, -7), (18, 3), (18, 8), (3, 4), (-3, 4), (-18, 8)]],
        detail=[("poly", [(-15, 3), (0, -4), (15, 3), (15, 6), (0, -1), (-15, 6)]), ("poly", ell(2, 4.5, 0, -9, 10))]),
    "B twin-boom": dict(                                   # an H from above: reads at any heading
        body=[[(0, -15), (4, -10), (4, 7), (-4, 7), (-4, -10)], rectp(-20, -3, 20, 4),
              [(-10, -14), (-7, -16), (-6, 15), (-11, 15)], [(10, -14), (7, -16), (6, 15), (11, 15)],
              rectp(-11, 12, 11, 17)],
        detail=[("poly", ell(2.2, 4, 0, -7, 10)), ("line", [(-12, -17), (-5, -17)]), ("line", [(5, -17), (12, -17)]),
                ("poly", rectp(-20, 0, -12, 4)), ("poly", rectp(12, 0, 20, 4))]),
    "C forward-swept": dict(                               # X-29-ish: wings that reach forward, canards
        body=[[(0, -21), (3, -14), (3, 12), (6, 18), (-6, 18), (-3, 12), (-3, -14)],
              [(-3, 2), (-17, -7), (-19, -4), (-4, 9)], [(3, 2), (17, -7), (19, -4), (4, 9)],
              [(-3, -11), (-9, -8), (-9, -6), (-3, -7)], [(3, -11), (9, -8), (9, -6), (3, -7)],
              [(-3, 13), (-9, 17), (-9, 19), (-3, 17)], [(3, 13), (9, 17), (9, 19), (3, 17)]],
        detail=[("poly", ell(1.8, 4, 0, -13, 10)), ("poly", [(-16, -6), (-4, 2), (-4, 4), (-17, -4)]),
                ("poly", [(16, -6), (4, 2), (4, 4), (17, -4)])]),
    "D ring-wing": dict(                                   # a dart through a ring: the dial, flying
        body=[[(0, -22), (3, -15), (3, 14), (7, 19), (-7, 19), (-3, 14), (-3, -15)], ell(15, 15, 0, 3, 32)],
        holes=[ell(10, 10, 0, 3, 28)],
        detail=[("poly", ell(1.8, 4, 0, -12, 10)), ("tick", (0, 3, 12.5)),
                ("poly", [(13.5 * math.cos(math.radians(a)), 3 + 13.5 * math.sin(math.radians(a))) for a in range(200, 341, 10)]
                 + [(11 * math.cos(math.radians(a)), 3 + 11 * math.sin(math.radians(a))) for a in range(340, 199, -10)])],
        keep=[[(0, -22), (3, -15), (3, 14), (7, 19), (-7, 19), (-3, 14), (-3, -15)]]),
    "E flying-wing": dict(                                 # a boomerang with a sawtooth trailing edge
        body=[[(0, -16), (22, 5), (22, 9), (15, 7), (11, 11), (6, 7), (0, 11), (-6, 7), (-11, 11), (-15, 7), (-22, 9),
               (-22, 5)]],
        detail=[("poly", [(0, -12), (19, 5), (17, 6), (0, -9), (-17, 6), (-19, 5)]), ("poly", ell(3, 4.5, 0, -3, 12))]),
    "F racer": dict(                                       # a 1930s air racer: big wings, prop disc, stripes
        body=[[(0, -18), (3, -16), (4, -8), (3, 14), (0, 16), (-3, 14), (-4, -8), (-3, -16)], ell(20, 5, 0, -3, 24),
              ell(8, 2.6, 0, 13, 14), ell(9, 2, 0, -20, 12)],
        detail=[("poly", ell(1.8, 4, 0, -10, 10)),
                ("poly", [(-19, -5), (-10, -7.5), (-4, -8), (-4, -6), (-10, -5.5), (-19, -3)]),
                ("poly", [(19, -5), (10, -7.5), (4, -8), (4, -6), (10, -5.5), (19, -3)]),
                ("line", [(-8, -20), (8, -20)])]),
}
# The ship evolves with the era: always one generation ahead of the enemies,
# so its silhouette never matches a threat. One livery throughout: white body,
# black canopy, black leading-edge stripe. The warp rebuilds it.
PLAYER_DESIGNS["G early-jet"] = dict(                     # twin pods under a straight wing (vs prop fighters)
    body=[[(0, -19), (3, -14), (3, 12), (8, 17), (8, 19), (-8, 19), (-8, 17), (-3, 12), (-3, -14)],
          [(-19, -1), (-3, -4), (3, -4), (19, -1), (19, 4), (3, 3), (-3, 3), (-19, 4)],
          ell(2.6, 7, -10, 0, 12), ell(2.6, 7, 10, 0, 12)],
    detail=[("poly", ell(1.8, 4, 0, -10, 10)), ("poly", [(-19, -1), (-3, -4), (-3, -2), (-19, 1)]),
            ("poly", [(19, -1), (3, -4), (3, -2), (19, 1)]), ("line", [(-10, -7), (-10, -5)]),
            ("line", [(10, -7), (10, -5)])])
PLAYER_BY_ERA = {1910: "F racer", 1940: "G early-jet", 1970: "A swept", 1982: "E flying-wing", 2001: "D ring-wing"}
PLAYER_STYLE = "A swept"


def player(d, ang, x=CX, y=CY, s=1.2, design=None):
    """White body, 2 px black stroke, 1 px white halo: reads on every sky.
    The black markings are the player's alone (no enemy carries them)."""
    sh = PLAYER_DESIGNS[design or PLAYER_STYLE]
    polys = [rot(p, x, y, ang, s) for p in sh["body"]]
    holes = [rot(p, x, y, ang, s) for p in sh.get("holes", [])]
    rings(d._image, polys, [(3, 1), (2, 0)], holes=holes)
    # the body fill (the hole stays sky); the fuselage over the ring is filled whole
    rings(d._image, polys, [(0, 1)], holes=holes)
    for p in sh.get("keep", []):
        q = rot(p, x, y, ang, s)
        rings(d._image, [q], [(0, 1)])
    for typ, data in sh["detail"]:
        if typ == "poly":
            d.polygon(rot(data, x, y, ang, s), fill=0)
        elif typ == "line":
            d.line(rot(data, x, y, ang, s), fill=0, width=2)
        elif typ == "tick":
            ox, oy, r = data
            for k in range(4):
                a = math.radians(k * 90 + 45)
                d.line(rot([(ox + math.sin(a) * (r - 2), oy - math.cos(a) * (r - 2)),
                            (ox + math.sin(a) * (r + 2), oy - math.cos(a) * (r + 2))], x, y, ang, s), fill=0, width=2)


def ideate_ladder():
    """mockups/ideate_ladder.png: the ship per era, 2x zoom over a 1x crop of
    that era's gameplay frame (A palette)."""
    out = os.path.join(HERE, "mockups")
    scenes = {1910: s_play_1910, 1940: s_play_1940, 1970: s_play_1970, 1982: s_play_1982, 2001: s_play_ufo}
    cw = 168
    sheet = Image.new("1", (cw * 5, 120 + 26 + 140), 1)
    sd = ImageDraw.Draw(sheet)
    for i, era in enumerate(ERAS):
        x0 = i * cw
        z = Image.new("1", (56, 56), 1)
        player(ImageDraw.Draw(z), 0, 28, 30, design=PLAYER_BY_ERA[era])
        sheet.paste(z.resize((112, 112), Image.NEAREST), (x0 + 28, 4))
        stroke_text(sd, str(era), x0 + cw // 2, 122, 3, 0, 2, anchor="c")
        crop = scenes[era](PALETTES["A"]).crop((CX - 80, CY - 66, CX + 80, CY + 66))
        sheet.paste(crop, (x0 + 4, 148))
        sd.line((x0 + cw - 1, 0, x0 + cw - 1, sheet.size[1]), fill=0)
    sheet.convert("L").save(os.path.join(out, "ideate_ladder.png"))
    print("wrote ideate_ladder.png")


def ideate_player():
    """mockups/ideate_player.png (each design: 3x zoom, headings, three skies)
    and mockups/ideate_context.png (each design in the 1940 and 1982 scenes)."""
    global PLAYER_STYLE
    out = os.path.join(HERE, "mockups")
    names = list(PLAYER_DESIGNS)
    rowh, cell = 104, 70
    cells = [("w", 0), ("w", 45), ("w", 110), ("d", 200), ("k", 300), ("k", 60)]
    sheet = Image.new("1", (132 + 8 + cell * len(cells), len(names) * rowh), 1)
    sd = ImageDraw.Draw(sheet)
    for r, name in enumerate(names):
        y0 = r * rowh
        z = Image.new("1", (51, 51), 1)                       # 2x zoom, heading 30
        player(ImageDraw.Draw(z), 30, 25, 25, design=name)
        sheet.paste(z.resize((102, 102), Image.NEAREST), (0, y0))
        F_MED.draw(sheet, name, 110, y0 + 2, 0)
        strip = Image.new("1", (cell * len(cells), 80), 1)    # true 1x: what the LCD shows
        st = ImageDraw.Draw(strip)
        for i, (tone, a) in enumerate(cells):
            sky(strip, tone, (i * cell, 0, i * cell + cell, 80))
            if tone != "w":
                dial(st, tone, a + 20, i * cell + cell // 2, 40, r=30)
            player(st, a, i * cell + cell // 2, 40, design=name)
        sheet.paste(strip, (110, y0 + 20))
        sd.line((0, y0 + rowh - 1, sheet.size[0], y0 + rowh - 1), fill=0)
    sheet.convert("L").save(os.path.join(out, "ideate_player.png"))
    # in context at true 1x
    ctx = Image.new("1", (3 * (W + 8), 4 * (H + 8)), 0)
    for i, name in enumerate(names):
        PLAYER_STYLE = name
        a = s_play_1940(PALETTES["A"])
        b = s_play_1982(PALETTES["A"])
        F_MED.draw(a, name, 150, 200, 0)
        ctx.paste(a, ((i % 3) * (W + 8), (i // 3) * 2 * (H + 8)))
        ctx.paste(b, ((i % 3) * (W + 8), (i // 3) * 2 * (H + 8) + H + 8))
    PLAYER_STYLE = "A swept"
    ctx.convert("L").save(os.path.join(out, "ideate_context.png"))
    print("wrote ideate_player.png, ideate_context.png")


# ---------------------------------------------------------------- clouds


def cloud_mask(w, h, seed):
    """A top-down cumulus: a cluster of round puffs inside a w x h ellipse
    (no flat belly -- a flat bottom reads as a horizon from above)."""
    m = Image.new("L", (w + 12, h + 12), 0)
    md = ImageDraw.Draw(m)
    rng = random.Random(seed)
    cx, cy = 6 + w / 2, 6 + h / 2
    md.ellipse((cx - w * 0.3, cy - h * 0.3, cx + w * 0.3, cy + h * 0.3), fill=255)
    m.puffs = []
    for _ in range(max(5, (w * h) // 260)):
        a = rng.random() * math.tau
        rr = rng.random() ** 0.6
        px_ = cx + math.cos(a) * rr * (w / 2 - h * 0.18)
        py_ = cy + math.sin(a) * rr * (h / 2 - h * 0.18)
        r = h * (0.16 + 0.14 * rng.random())
        md.ellipse((px_ - r, py_ - r, px_ + r, py_ + r), fill=255)
        m.puffs.append((px_, py_, r))
    return m


def cloud(img, x, y, w, h, layer, tone, seed=1):
    """Clouds are TONE, never solid ink (the art rule: solid ink belongs to
    what can kill you and to you). By day: white bodies, dotted rims and
    dotted bellies. By night: grey (checker) bodies with a white highlight on
    the upper rim. Near banks are the one exception: they pass over enemies,
    so they get a hard rim to show depth."""
    m = cloud_mask(w, h, seed)
    mp, ip = m.load(), img.load()
    mw, mh = m.size
    dk = dark(tone)

    def ins(i, j):
        return 0 <= i < mw and 0 <= j < mh and mp[i, j] > 127

    rim_w = 2 if layer == "near" else 1
    # each sub-puff's lit rim (top-left arc), so a bank shows its lumps
    lit = set()
    if False:                                              # round 3: interiors stay calm
        puffs = m.puffs if layer == "mid" else m.puffs[::3]   # near banks: a few creases, not many
        for px_, py_, r in puffs:
            for t in range(160, 290, 2):
                a = math.radians(t)
                for dr in ((0, 1) if layer == "mid" else (0,)):
                    i, j = int(px_ + math.cos(a) * (r - dr)), int(py_ + math.sin(a) * (r - dr))
                    lit.add((i, j))
    for j in range(mh):
        for i in range(mw):
            X, Y = x + i - 6, y + j - 6
            if not (0 <= X < img.size[0] and 0 <= Y < img.size[1]):
                continue
            inside = ins(i, j)
            near_edge = (not inside) and any(ins(i + a, j + b) for a in range(-rim_w, rim_w + 1)
                                             for b in range(-rim_w, rim_w + 1))
            top_edge = inside and (not ins(i, j - 2) or not ins(i - 2, j))
            belly = inside and (not ins(i + 4, j + 4) or not ins(i + 2, j + 5))   # shadow side
            if dk:
                if layer == "far":
                    if inside:
                        ip[X, Y] = 1 if (X % 3 == 0 and Y % 3 == 0) else 0
                elif layer == "mid":
                    if top_edge or (inside and (i, j) in lit and ins(i + 2, j + 2)):
                        ip[X, Y] = 1
                    elif inside:
                        ip[X, Y] = 1 if (belly and (X + Y) % 4 == 0) or (not belly and (X + Y) % 2 == 0) else 0
                else:                                              # near: white bank, grey belly, black rim
                    if inside:
                        ip[X, Y] = (X + Y) % 2 if belly else (0 if (i, j) in lit and ins(i + 2, j + 2)
                                                              and (X + Y) % 2 else 1)
                    elif near_edge:
                        ip[X, Y] = 0
            else:
                if inside:
                    if (i, j) in lit and ins(i + 2, j + 2) and not belly:
                        ip[X, Y] = 0 if (X + Y) % 2 == 0 else 1     # a dotted crease between puffs
                    elif belly:
                        ip[X, Y] = 0 if ((X % 2 == 0 and Y % 2 == 0) if layer != "near" else (X + Y) % 2 == 0) else 1
                    else:
                        ip[X, Y] = 1
                elif near_edge:
                    if layer == "near":
                        ip[X, Y] = 0
                    elif (X + Y) % 2 == 0:
                        ip[X, Y] = 0


# ---------------------------------------------------------------- small actors and effects


def rock(d, x, y, r, seed):
    """2001 debris: a lumpy white-rimmed rock with a grey face."""
    rng = random.Random(seed)
    pts = [(x + math.cos(k * math.tau / 9) * r * (0.75 + 0.3 * rng.random()),
            y + math.sin(k * math.tau / 9) * r * (0.75 + 0.3 * rng.random())) for k in range(9)]
    d.polygon(pts, fill=0, outline=1)
    img = d._image
    p = img.load()
    for j in range(int(y - r), int(y + r)):
        for i in range(int(x - r), int(x + r)):
            if 0 <= i < W and 0 <= j < H and (i - x) ** 2 + (j - y) ** 2 < (r * 0.6) ** 2 and (i + j) % 2 == 0 \
                    and (i - x) + (j - y) > 0:
                p[i, j] = 1


def bullet(d, x, y, mine=True):
    if mine:
        d.rectangle((x - 2, y - 2, x + 2, y + 2), fill=0)
        d.rectangle((x - 1, y - 1, x + 1, y + 1), fill=1)
    else:                                                  # enemy shot: a solid diamond with a halo
        d.polygon([(x, y - 5), (x + 5, y), (x, y + 5), (x - 5, y)], fill=1)
        d.polygon([(x, y - 3), (x + 3, y), (x, y + 3), (x - 3, y)], fill=0)


def missile(d, x, y, ang, tone):
    body, det = (1, 0) if dark(tone) else (0, 1)
    a = math.radians(ang)
    dx, dy = math.sin(a), -math.cos(a)
    for k in range(1, 6):                                   # smoke trail, puffs shrinking
        r = 3.5 - k * 0.5
        tx, ty = x - dx * (8 + k * 6), y - dy * (8 + k * 6)
        d.ellipse((tx - r, ty - r, tx + r, ty + r), fill=None, outline=body, width=1)
    p = rot([(0, -7), (2, -4), (2, 5), (4, 7), (-4, 7), (-2, 5), (-2, -4)], x, y, ang)
    d.line(p + [p[0]], fill=det, width=3)
    d.polygon(p, fill=body)


def parachute(d, x, y, frame=0):
    sway = (-1, 0, 1, 0)[frame % 4]
    d.pieslice((x - 13 + sway, y - 14, x + 13 + sway, y + 10), 180, 360, fill=1)
    d.pieslice((x - 11 + sway, y - 12, x + 11 + sway, y + 8), 180, 360, fill=0)
    for k in (-5, 5):                                      # two white gores: a canopy, not a cloud
        d.line((x + k + sway, y - 11, x + k * 1.4 + sway, y - 2), fill=1, width=2)
    for k in (-10, 10):
        d.line((x + k + sway, y - 2, x, y + 6), fill=0, width=1)
    d.rectangle((x - 2, y + 5, x + 2, y + 11), fill=0)
    d.ellipse((x - 2, y + 2, x + 2, y + 6), fill=0)
    d.rectangle((x - 1, y + 6, x + 1, y + 9), fill=1)


def burst(d, x, y, r, tone, frame=0):
    body, det = (1, 0) if dark(tone) else (0, 1)
    pts = []
    for k in range(16):
        rr = r if k % 2 == 0 else r * 0.45
        a = k * math.pi / 8 + frame * 0.3
        pts.append((x + rr * math.cos(a), y + rr * math.sin(a)))
    d.polygon(pts, fill=body, outline=det)
    d.ellipse((x - r * 0.3, y - r * 0.3, x + r * 0.3, y + r * 0.3), fill=det)


def edge_arrow(d, tx, ty, kind="enemy", frame=0):
    """A chevron on the screen edge pointing at an off-screen thing (tx, ty)."""
    ang = math.atan2(ty - CY, tx - CX)
    m = 10
    # clamp to the inset rect
    sx = CX + math.cos(ang) * 1000
    sy = CY + math.sin(ang) * 1000
    k = min((W / 2 - m) / max(1e-6, abs(sx - CX)), (H / 2 - m - 8) / max(1e-6, abs(sy - CY)))
    ex, ey = CX + (sx - CX) * k, CY + 8 + (sy - CY) * k
    size = {"enemy": 10, "missile": 11, "boss": 16}[kind]
    tip = (ex + math.cos(ang) * size, ey + math.sin(ang) * size)
    l = (ex + math.cos(ang + 2.4) * size, ey + math.sin(ang + 2.4) * size)
    r = (ex + math.cos(ang - 2.4) * size, ey + math.sin(ang - 2.4) * size)
    if kind == "boss" and frame % 2:
        return
    d.polygon([tip, l, (ex, ey), r], fill=0 if kind != "boss" else 1, outline=1 if kind != "boss" else 0)
    if kind == "boss":
        d.line([tip, l, (ex, ey), r, tip], fill=0, width=2)
    if kind == "missile":                                  # the notch: a gap at the chevron's heart
        d.ellipse((ex - 2, ey - 2, ex + 2, ey + 2), fill=1, outline=0)


# ---------------------------------------------------------------- HUD (2 text items: score, year)


def hud(img, d, score, year, lives=3, gauge=0.4, gauge_full=False, frame=0, best=None):
    # score and year: the same stroke digits, white on a black rim, no boxes
    sc, yr = f"{score:,}", str(year)
    d.rounded_rectangle((0, -4, stroke_width(sc, 3) + 16, 28), 5, fill=0, outline=1, width=2)
    d.rounded_rectangle((W - stroke_width(yr, 3) - 17, -4, W - 1, 28), 5, fill=0, outline=1, width=2)
    stroke_text(d, sc, 8, 6, 3, 1, 2)
    stroke_text(d, yr, W - 9, 6, 3, 1, 2, anchor="r")
    # one dark strip along the bottom: reserve ships left, the gauge centre
    d.rectangle((0, H - 21, W - 1, H - 1), fill=0)
    d.line((0, H - 22, W - 1, H - 22), fill=1)
    for i in range(lives):
        x = 14 + i * 20
        draw_shape(d, "player", x, H - 10, 0, 1, 0, s=0.46)
    # the era gauge, bottom centre: 7 plane icons, one lit per 8 kills (the
    # manual's 56-kill gauge); when full they strobe and the boss icon joins
    cells, step = 7, 20
    gx0 = W // 2 - (cells * step) // 2
    filled = cells if gauge_full else int(gauge * cells + 1e-6)
    kind = ENEMY[year]
    for k in range(cells):
        x = gx0 + k * step + step // 2
        lit = k < filled and not (gauge_full and frame % 2)
        if lit:
            draw_shape(d, kind, x, H - 10, 0, 1, 0, s=0.66)
        else:                                              # unlit: a hollow outline of the plane
            draw_shape(d, kind, x, H - 10, 0, 0, 0, halo=1, halo_w=1, s=0.66)
    if gauge_full:
        draw_shape(d, BOSS[year], gx0 + cells * step + 12, H - 10, 90, 1, 0, s=0.17)


def popup(img, d, s, x, y):
    w_ = F_SMALL.width(s) + 6
    d.rectangle((x - w_ // 2, y, x + w_ // 2, y + 13), fill=0)
    F_SMALL.draw(img, s, x - w_ // 2 + 3, y + 1, 1)


def plate(img, d, s, cx, y, font=F_MED, inverse=False, pad=8):
    w_ = font.width(s) + pad * 2
    h_ = font.h + 6
    bg, fg = (1, 0) if inverse else (0, 1)
    d.rectangle((cx - w_ // 2 + 3, y + 3, cx + w_ // 2 + 3, y + h_ + 3), fill=0)
    d.rectangle((cx - w_ // 2, y, cx + w_ // 2, y + h_), fill=bg, outline=fg if inverse else 1, width=2)
    font.draw(img, s, cx - font.width(s) // 2, y + 3, fg)


# ---------------------------------------------------------------- scene layout


def field(img, d, era, tone, frame=0, seed=0, enemies=(), clouds=True, near=True, extra=None):
    """Sky, far and mid clouds, enemies, the player, near clouds, in that order."""
    rng = random.Random(seed * 31 + era)
    if clouds and era == 2001:
        for k in range(8):                                 # faint dust lanes behind the debris
            cloud(img, (k % 4) * 110 + rng.randrange(-30, 30), (k // 4) * 120 + rng.randrange(0, 60),
                  rng.randrange(70, 120), rng.randrange(30, 50), "far", tone, seed=seed * 90 + k)
        for k in range(30):                                # 2001: debris, not clouds
            gx, gy = k % 6, k // 6
            rock(d, gx * 70 + rng.randrange(0, 50), gy * 50 + rng.randrange(0, 40),
                 rng.randrange(4, 9) if k % 3 else rng.randrange(12, 24), seed * 50 + k)
    elif clouds:
        # far: small puffs on a jittered grid, so the sky is never a bare
        # field; mid: rounder banks scattered on a looser grid
        for k in range(28):                                # far: small, light, everywhere
            gx, gy = k % 7, k // 7
            cloud(img, gx * 60 + rng.randrange(-16, 24), gy * 56 + rng.randrange(-4, 34), rng.randrange(24, 40),
                  rng.randrange(16, 24), "far", tone, seed=seed * 100 + k)
        for k in range(16):                                # a jittered 4x4 grid of small banks: no dead patch
            gx, gy = k % 4, k // 4
            cloud(img, gx * 104 + (46 if gy % 2 else 0) + rng.randrange(-34, 10), gy * 58 + rng.randrange(-12, 12),
                  rng.randrange(46, 72), rng.randrange(30, 42), "mid", tone, seed=seed * 200 + k)
    clear_disc(img, tone)
    for e in enemies:
        kind = e[0]
        if kind == "bullet":
            bullet(d, e[1], e[2], mine=e[3])
        elif kind == "missile":
            missile(d, e[1], e[2], e[3], tone)
        elif kind == "para":
            parachute(d, e[1], e[2], frame)
        elif kind == "burst":
            burst(d, e[1], e[2], e[3], tone, frame)
        elif kind in BOSS.values():
            draw_shape(d, kind, e[1], e[2], e[3], 0, 1, halo=1, halo_w=2, frame=frame,
                       dents=e[4] if len(e) > 4 else 0, s=1.7)
        else:
            enemy(d, kind, e[1], e[2], e[3], tone, frame)
    if extra:
        extra(img, d)
    if near and era != 2001:                              # near puffs hang over a screen edge, per scene
        spots = [(-50, H - 96), (W - 70, 70), (-60, 10), (W - 90, H - 110), (120, H - 60), (210, -70)]
        nr = random.Random(seed * 13)
        for k in nr.sample(range(len(spots)), 2):
            cloud(img, spots[k][0], spots[k][1], 140, 104, "near", tone, seed=seed * 7 + k)


def s_play(pal, era, seed, ang, enemies, score, gauge, popup_=None, arrows=(), lives=3, gauge_full=False, frame=0):
    tone = pal[era]
    img, d = new(tone)
    field(img, d, era, tone, frame, seed, enemies)
    dial(d, tone, ang + 24)
    player(d, ang, design=PLAYER_BY_ERA[era])
    for a in arrows:
        edge_arrow(d, *a, frame=frame) if len(a) == 3 else edge_arrow(d, a[0], a[1])
    if popup_:
        popup(img, d, *popup_)
    hud(img, d, score, era, lives, gauge, gauge_full, frame)
    return img


def s_play_1910(pal):
    k = ENEMY[1910]
    return s_play(pal, 1910, 1, 60, [
        (k, 268, 70, 230), (k, 300, 92, 235), (k, 332, 114, 240), (k, 300, 136, 245), (k, 268, 158, 250),
        (k, 92, 60, 120), ("bullet", 222, 112, True), ("bullet", 240, 101, True), ("bullet", 258, 91, True),
        ("bullet", 130, 84, False), ("para", 84, 168), ("burst", 150, 186, 12)], 12_400, 0.25,
        popup_=("+100", 150, 200), arrows=[(-60, 300, "enemy"), (480, 260, "enemy")])


def s_play_1940(pal):
    k = ENEMY[1940]
    return s_play(pal, 1940, 2, 300, [
        (k, 96, 60, 100), (k, 70, 84, 100), (k, 122, 84, 100), (k, 44, 108, 100), (k, 148, 108, 100),
        (k, 320, 170, 290), (k, 290, 60, 200), ("bullet", 180, 112, True), ("bullet", 162, 102, True),
        ("bullet", 300, 150, False), ("bullet", 284, 142, False), ("para", 330, 96)], 48_250, 0.62,
        popup_=("V +1,500", 96, 34), arrows=[(200, -80, "enemy"), (520, 100, "enemy")])


def s_play_1970(pal):
    k = ENEMY[1970]
    return s_play(pal, 1970, 3, 135, [
        (k, 300, 84, 200), (k, 96, 168, 30), (k, 70, 70, 120), (k, 336, 150, 250), ("missile", 262, 170, 300),
        ("bullet", 222, 146, True), ("bullet", 238, 162, True), ("burst", 316, 184, 14)], 91_700, 0.5,
        arrows=[(700, 400, "missile"), (-100, -40, "enemy")], frame=1)


def s_boss_1940(pal):
    k = ENEMY[1940]
    return s_play(pal, 1940, 4, 270, [
        ("bomber", 86, 110, 270, 3), (k, 320, 60, 220), (k, 330, 176, 300),
        ("bullet", 160, 116, True), ("bullet", 140, 110, True), ("bullet", 120, 104, True),
        ("bullet", 64, 140, False), ("bullet", 104, 136, False)], 61_900, 1.0, arrows=[(-200, 90, "boss")],
        gauge_full=True, frame=0)


def s_play_1982(pal):
    k = ENEMY[1982]
    return s_play(pal, 1982, 5, 30, [
        (k, 260, 54, 210), (k, 300, 132, 250), (k, 98, 180, 60), ("missile", 120, 70, 120),
        ("missile", 300, 196, 300), ("bullet", 210, 104, True), ("bullet", 220, 86, True),
        ("burst", 330, 90, 16)], 182_300, 0.75, arrows=[(-200, 60, "missile"), (470, -50, "enemy")], lives=2)


def s_play_ufo(pal):
    k = ENEMY[2001]
    tone = pal[2001]
    img, d = new(tone)
    field(img, d, 2001, tone, 0, 6, [
        ("mother", 330, 190, 0, 5), (k, 120, 64, 0), (k, 84, 150, 0), (k, 260, 70, 0),
        ("bullet", 236, 150, True), ("bullet", 256, 162, True), ("bullet", 276, 174, True),
        ("bullet", 150, 92, False)], clouds=True, near=False)
    dial(d, tone, 140)
    player(d, 125, design=PLAYER_BY_ERA[2001])
    edge_arrow(d, 600, 360, "boss")
    hud(img, d, 264_900, 2001, 2, 1.0, True)
    return img


def s_title(pal):
    tone = pal[1982]
    img, d = new(tone)
    k = ENEMY[1940]
    field(img, d, 1940, tone, 0, 8, [(k, 262, 104, 250), ("bullet", 236, 116, False), ("bullet", 250, 110, False),
                                     (k, 352, 176, 300), (k, 60, 196, 60), ("para", 92, 140)], near=False)
    # a clear band for the wordmark: the sky, nothing else
    sky(img, tone, (0, 0, W, 66))
    stroke_text_rimmed(d, "CRANKRONOS", W // 2, 10, 7, 5, 1, 0, anchor="c")
    # the hook: the five eras as icons, joined by an arrow
    d.line((86, 78, 314, 78), fill=1, width=2)
    d.polygon([(314, 73), (322, 78), (314, 83)], fill=1)
    for i, era in enumerate(ERAS):
        x = 86 + i * 54
        d.ellipse((x - 11, 67, x + 11, 89), fill=1)
        draw_shape(d, ENEMY[era], x, 78, 0, 0, 1, s=0.62)
    clear_disc(img, tone, r=40, x=W // 2 - 10, y=150)
    dial(d, tone, 80, x=W // 2 - 10, y=150, r=34)
    player(d, 70, x=W // 2 - 10, y=150, s=1.4)
    plate(img, d, "PRESS A", W // 2, 210, F_MED)
    return img


def s_card(pal, era=1970, sub="ERA 3"):
    tone = pal[era]
    img, d = new(tone)
    field(img, d, era, tone, 0, 9, [], near=False)
    # the year fills the frame: stroke digits 60 px tall
    stroke_text_rimmed(d, str(era), W // 2, 60, 10, 6, 1, 0, anchor="c")
    plate(img, d, sub, W // 2, 150, F_MED)
    k = ENEMY[era]
    for i, x in enumerate((60, 100, 300, 340)):            # the new era's squadron streams in
        enemy(d, k, x, 206 - (i % 2) * 10, 90 if x < 200 else 270, tone)
    player(d, 0, W // 2, 214)
    return img


def warp_frame(pal, t, frame):
    """t in 0..1 across the ~3 s warp: break-up, speed lines, year roll, dither cross-fade."""
    a, b = 1940, 1970
    ta, tb = pal[a], pal[b]
    img, d = new(ta)
    # cross-fade: Bayer 4x4 threshold reveals the next sky
    bayer = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
    nxt = Image.new("1", (W, H), 0)
    sky(nxt, tb)
    p, q = img.load(), nxt.load()
    lvl = max(0, min(16, int((t - 0.35) / 0.5 * 16)))
    for y in range(H):
        for x in range(W):
            if bayer[y % 4][x % 4] < lvl:
                p[x, y] = q[x, y]
    tone = tb if t > 0.6 else ta
    ink = 1 if dark(tone) else 0
    if t < 0.35:                                          # the real flagship, cut in four, drifting apart
        piece = Image.new("1", (180, 140), 1)
        pd_ = ImageDraw.Draw(piece)
        draw_shape(pd_, "bomber", 90, 70, 270, 0, 1, halo=1, halo_w=1, s=1.6, dents=6)
        off = 10 + t * 150
        burst(d, 130, 110, 30 + t * 40, ta, frame)
        for qx, qy in ((0, 0), (1, 0), (0, 1), (1, 1)):
            box = (qx * 90, qy * 70, qx * 90 + 90, qy * 70 + 70)
            part = piece.crop(box).rotate((qx - 0.5) * (qy - 0.5) * 4 * 40 * t, expand=False, fillcolor=1)
            mask = part.point(lambda v: 255 if v == 0 else 0, "L").filter(ImageFilter.MaxFilter(3))
            ox = 130 - 90 + qx * 90 + int((qx - 0.5) * off)
            oy = 110 - 70 + qy * 70 + int((qy - 0.5) * off * 0.7)
            white = Image.new("1", part.size, 1)
            img.paste(white, (ox, oy), mask)
            img.paste(part, (ox, oy), part.point(lambda v: 255 if v == 0 else 0, "L"))
        if t < 0.15:                                      # one-frame invert flash
            img.paste(Image.eval(img.convert("L"), lambda v: 255 - v).convert("1"))
    # radial speed lines converging on the plane, longer as t grows
    rng = random.Random(3)
    for k in range(64):
        ang = rng.random() * math.tau
        r0 = 40 + rng.random() * 30 + (1 - t) * 120
        r1 = r0 + 30 + t * 140
        d.line((CX + math.cos(ang) * r0, CY + math.sin(ang) * r0 * 0.8,
                CX + math.cos(ang) * r1, CY + math.sin(ang) * r1 * 0.8), fill=ink, width=2 if k % 3 else 1)
    player(d, 125 * max(0.0, 1 - t / 0.9))               # the same plane, easing round to north
    # the year rolls: old digits slide up and out, new ones in from below
    if t > 0.25:
        r = max(0.0, min(1.0, (t - 0.3) / 0.4))
        clip = Image.new("1", (W, 72), 1)
        cd = ImageDraw.Draw(clip)
        stroke_text(cd, str(a), W // 2, int(6 - r * 70), 10, 0, 6, anchor="c")
        stroke_text(cd, str(b), W // 2, int(76 - r * 70), 10, 0, 6, anchor="c")
        cm = clip.point(lambda v: 255 if v == 0 else 0, "L").filter(ImageFilter.MaxFilter(7))
        y0 = 16
        pp, cp, mp = img.load(), clip.load(), cm.load()
        for y in range(72):
            for x in range(W):
                if cp[x, y] == 0:
                    pp[x, y0 + y] = 1
                elif mp[x, y] > 0:
                    pp[x, y0 + y] = 0
    return img


def s_warp(pal):
    return warp_frame(pal, 0.8, 3)


def menu_ground(era=1982, seed=11):
    """Menus sit in the world: the night sky and a few far clouds, no actors."""
    img, d = new("k")
    rng = random.Random(seed)
    for k in range(8):
        cloud(img, (k % 4) * 110 + rng.randrange(-30, 30), (k // 4) * 130 + rng.randrange(0, 60),
              rng.randrange(60, 100), rng.randrange(26, 40), "far", "k", seed=seed * 10 + k)
    return img, d


def s_results(pal, beat=4):
    """Beats: 1 the era timeline stamps, 2 the score counts up, 3 chips fill,
    4 the rank bar fills. The layout is fixed from beat 1; beats fill it in."""
    img, d = menu_ground(seed=4)
    reached = 3
    d.line((60, 36, 340, 36), fill=1, width=2)
    for i, era in enumerate(ERAS):
        x = 60 + i * 70
        on = i < reached
        d.ellipse((x - 21, 15, x + 21, 57), fill=1 if on else 0, outline=1, width=2)
        draw_shape(d, ENEMY[era], x, 36, 0, 0 if on else 1, 1 if on else 0, s=0.9)
        if on:
            d.line((x + 9, 50, x + 21, 38), fill=0, width=4)
            d.line((x + 5, 46, x + 9, 50), fill=0, width=4)
    d.ellipse((60 + reached * 70 - 25, 11, 60 + reached * 70 + 25, 61), outline=1, width=1)
    player(d, 90, 60 + reached * 70 - 34, 36, s=0.5)        # the plane, parked where the run ended
    # 2. the score counts up (a partial value on beat 1)
    score = {1: "0", 2: "182,300"}.get(min(beat, 2))
    stroke_text_rimmed(d, score, W // 2, 72, 6, 4, 1, 0, anchor="c")
    # 3. chips: boxes always, counts and icons from beat 3
    chips = [("para", "7"), ("mono", "112"), ("bomber", "3")]
    for i, (k, n) in enumerate(chips):
        x = 92 + i * 108
        d.rounded_rectangle((x - 46, 124, x + 46, 162), 6, fill=0, outline=1, width=2)
        if beat >= 3:
            if k == "para":
                parachute(d, x - 24, 144)
            else:
                draw_shape(d, k, x - 24, 143, 90, 1, 0, halo=0, s=0.9 if k == "mono" else 0.3)
            stroke_text(d, n, x + 22, 136, 3, 1, 2, anchor="c")
    # 4. the rank bar: frame always, fill on beat 4
    F_MED.draw(img, "ACE OF 1982", 40, 174, 1)
    d.rectangle((40, 196, 280, 210), outline=1, width=2)
    if beat >= 4:
        d.rectangle((44, 200, 44 + int(232 * 0.64), 206), fill=1)
        F_SMALL.draw(img, "next 250,000", 280 - F_SMALL.width("next 250,000"), 214, 1)
    draw_shape(d, "bigjet", 336, 204, 270, 0, 1, halo=1, halo_w=2, s=0.62, dents=4)
    return img


def s_initials(pal):
    img, d = menu_ground(seed=5)
    plate(img, d, "NEW BEST  ARCADE", W // 2, 14, F_MED, inverse=True)
    for i, ch in enumerate("KAI"):
        x = 120 + i * 80
        stroke_text_rimmed(d, ch, x, 80, 10, 6, 1, 0, anchor="c")
        if i == 2:
            d.polygon([(x - 10, 66), (x + 10, 66), (x, 54)], fill=1)
            d.polygon([(x - 10, 152), (x + 10, 152), (x, 164)], fill=1)
            d.line((x - 26, 170, x + 26, 170), fill=1, width=3)
    stroke_text(d, "182,300", W // 2, 192, 4, 1, 3, anchor="c")
    return img


def s_select(pal):
    img, d = menu_ground(seed=6)
    plate(img, d, "SORTIES", W // 2, 8, F_MED, inverse=True)
    medals = {(0, 0): "g", (0, 1): "g", (0, 2): "s", (1, 0): "g", (1, 1): "b"}
    for i, era in enumerate(ERAS):
        x = 48 + i * 76
        d.rounded_rectangle((x - 32, 40, x + 32, 172), 8, outline=1, width=2)
        stroke_text(d, str(era), x, 48, 2, 1, 2, anchor="c")
        tone = pal[era]
        draw_shape(d, ENEMY[era], x, 76, 0, 1, 0)
        for j in range(3):
            y = 104 + j * 22
            sel = (i, j) == (1, 2)
            m = medals.get((i, j))
            if sel:
                d.rectangle((x - 26, y - 9, x + 26, y + 9), fill=1)
            fg = 0 if sel else 1
            if m:                                         # a medal: disc, ring, and its grade's notch count
                d.ellipse((x - 8, y - 8, x + 8, y + 8), fill=fg)
                d.ellipse((x - 5, y - 5, x + 5, y + 5), outline=1 - fg, width=1)
                for n in range({"g": 3, "s": 2, "b": 1}[m]):
                    d.rectangle((x - 3 + n * 3, y - 1, x - 2 + n * 3, y + 1), fill=1 - fg)
            else:
                d.ellipse((x - 7, y - 7, x + 7, y + 7), outline=fg, width=2)
            if i > 2 and not sel:                         # locked: a padlock glyph instead
                d.rectangle((x - 6, y - 7, x + 6, y + 7), fill=0)
                d.rectangle((x - 5, y - 1, x + 5, y + 6), fill=1)
                d.arc((x - 4, y - 8, x + 4, y + 2), 180, 360, fill=1, width=2)
    # the selected sortie: name + goal icons + par
    d.rounded_rectangle((20, 182, 380, 232), 8, fill=1)
    F_MED.draw(img, "BOMBER ESCORT", 32, 188, 0)
    F_SMALL.draw(img, "par 1:40", 32, 212, 0)
    for k in range(5):
        draw_shape(d, "mono", 230 + k * 28, 207, 0, 0, 1, s=0.8)
    return img


def s_feats(pal):
    img, d = menu_ground(seed=7)
    plate(img, d, "FEATS 7/14", W // 2, 8, F_MED, inverse=True)
    icons = list(ENEMY.values()) + list(BOSS.values()) + ["para", "player", "burst", "missile"]
    for i in range(14):
        x = 56 + (i % 7) * 48
        y = 74 + (i // 7) * 60
        got = i in (0, 1, 2, 5, 6, 10, 11)
        sel = i == 6
        d.ellipse((x - 20, y - 20, x + 20, y + 20), fill=1 if got else 0, outline=1, width=3 if sel else 1)
        k = icons[i]
        fg = 0 if got else 1
        if k == "para":
            parachute(d, x, y)
        elif k == "burst":
            burst(d, x, y, 12, "w" if got else "k")
        elif k == "missile":
            missile(d, x + 4, y + 4, 45, "w" if got else "k")
        else:
            draw_shape(d, k, x, y, 0, fg, 1 - fg, s=0.8 if k in ENEMY.values() or k == "player" else 0.32)
        if sel:
            d.polygon([(x - 6, y + 28), (x + 6, y + 28), (x, y + 22)], fill=1)
    d.rounded_rectangle((20, 196, 380, 228), 8, fill=1)
    F_MED.draw(img, "Zeppelin down without a scratch", 32, 203, 0)
    return img


SCREENS = [("01_title", s_title), ("02_card", s_card), ("03_play-1910", s_play_1910),
           ("04_play-1940", s_play_1940), ("05_play-1970", s_play_1970), ("06_boss-1940", s_boss_1940),
           ("07_warp", s_warp), ("08_play-1982", s_play_1982), ("09_play-ufo", s_play_ufo),
           ("10_results", s_results), ("11_initials", s_initials), ("12_select", s_select),
           ("13_feats", s_feats)]


def mockups(only=None):
    out = os.path.join(HERE, "mockups")
    os.makedirs(out, exist_ok=True)
    for pname, pal in PALETTES.items():
        if only and pname not in only:
            continue
        shots = []
        for name, fn in SCREENS:
            img = fn(pal)
            img.convert("L").save(os.path.join(out, f"{pname}_{name}.png"))
            shots.append(img)
        # ceremony strips: the warp and the results beats, as rubric bursts
        for k, t in enumerate((0.1, 0.3, 0.45, 0.6, 0.75, 0.95)):
            warp_frame(pal, t, k).convert("L").save(os.path.join(out, f"{pname}_07_warp@{k + 1}.png"))
        for k in range(1, 5):
            s_results(pal, k).convert("L").save(os.path.join(out, f"{pname}_10_results@{k}.png"))
        cols = 3
        rows = (len(shots) + cols - 1) // cols
        sheet = Image.new("1", (cols * (W + 12), rows * (H + 10)), 0)
        for i, im in enumerate(shots):
            sheet.paste(im, ((i % cols) * (W + 12), (i // cols) * (H + 10)))
        sheet.convert("L").save(os.path.join(out, f"sheet_{pname}.png"))
    print("wrote", out)


# ---------------------------------------------------------------- export (art.lua's images)

SHIP_ORDER = ["F racer", "G early-jet", "A swept", "E flying-wing", "D ring-wing"]   # by era
FOE_ORDER = ["biplane", "mono", "heli", "jet", "ufo"]
BOSS_ORDER = ["blimp", "bomber", "twinrotor", "bigjet", "mother"]
ROT = 32                                                   # baked headings, 11.25 degrees apart


def _bake(name, cw, ch, n, draw, cols=16, tone_pair=(0, 1)):
    """Render `draw(img, d, cx, cy, i)` for i in 0..n-1 into an imagetable
    PNG. Each cell is drawn on black and on white; where the two agree the
    pixel is the sprite's, where they differ it is transparent."""
    cols = min(cols, n)
    rows = (n + cols - 1) // cols
    out = Image.new("RGBA", (cw * cols, ch * rows), (0, 0, 0, 0))
    op = out.load()
    for i in range(n):
        cells = []
        for bg in tone_pair:
            c = Image.new("1", (cw, ch), bg)
            draw(c, ImageDraw.Draw(c), cw // 2, ch // 2, i)
            cells.append(c.load())
        ox, oy = (i % cols) * cw, (i // cols) * ch
        for y in range(ch):
            for x in range(cw):
                a, b = cells[0][x, y], cells[1][x, y]
                if a == b:
                    op[ox + x, oy + y] = (255, 255, 255, 255) if a else (0, 0, 0, 255)
    path = os.path.join(HERE, "source", "images", f"{name}-table-{cw}-{ch}.png")
    out.save(path)
    return n


def _bake_one(name, w, h, draw):
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    cells = []
    for bg in (0, 1):
        c = Image.new("1", (w, h), bg)
        draw(c, ImageDraw.Draw(c))
        cells.append(c.load())
    op = out.load()
    for y in range(h):
        for x in range(w):
            if cells[0][x, y] == cells[1][x, y]:
                op[x, y] = (255, 255, 255, 255) if cells[0][x, y] else (0, 0, 0, 255)
    out.save(os.path.join(HERE, "source", "images", f"{name}.png"))


def bomb(d, x, y):
    d.ellipse((x - 4, y - 4, x + 4, y + 4), fill=1)
    d.ellipse((x - 3, y - 3, x + 3, y + 3), fill=0)
    d.point((x - 1, y - 1), fill=1)


def boomerang(d, x, y, frame):
    pts = rot([(-7, 2), (0, -6), (7, 2), (4, 3), (0, -2), (-4, 3)], x, y, frame * 45)
    d.polygon(pts, fill=0, outline=1)


def export():
    os.makedirs(os.path.join(HERE, "source", "images"), exist_ok=True)
    counts = {}
    counts["ship"] = _bake("ship", 56, 56, 5 * ROT,
                           lambda im, d, cx, cy, i: player(d, (i % ROT) * 360 / ROT, cx, cy, design=SHIP_ORDER[i // ROT]))

    def foe(im, d, cx, cy, i):
        k, r, f = i // (ROT * 2), (i // 2) % ROT, i % 2
        enemy(d, FOE_ORDER[k], cx, cy, r * 360 / ROT, "w", frame=f * 2)
    counts["foe"] = _bake("foe", 40, 40, 5 * ROT * 2, foe)

    def boss(im, d, cx, cy, i):
        k, hd, dmg = i // 8, (i // 4) % 2, i % 4
        draw_shape(d, BOSS_ORDER[k], cx, cy, 90 if hd == 0 else 270, 0, 1, halo=1, halo_w=2, s=1.7, dents=dmg * 2)
    counts["boss"] = _bake("boss", 176, 176, 5 * 2 * 4, boss, cols=8)

    def midbomber(im, d, cx, cy, i):
        draw_shape(d, "bomber", cx, cy, i * 360 / ROT, 0, 1, halo=1, halo_w=1, s=0.75)
    counts["midbomber"] = _bake("midbomber", 72, 72, ROT, midbomber)

    def missile_(im, d, cx, cy, i):
        p = rot([(0, -7), (2, -4), (2, 5), (4, 7), (-4, 7), (-2, 5), (-2, -4)], cx, cy, i * 360 / ROT)
        d.line(p + [p[0]], fill=1, width=3)
        d.polygon(p, fill=0)
    counts["missile"] = _bake("missile", 20, 20, ROT, missile_)
    counts["para"] = _bake("para", 32, 32, 4, lambda im, d, cx, cy, i: parachute(d, cx, cy + 2, i))
    counts["burst"] = _bake("burst", 72, 72, 6, lambda im, d, cx, cy, i: burst(d, cx, cy, 8 + i * 5, "w", i))

    def shots(im, d, cx, cy, i):
        if i == 0:
            bullet(d, cx, cy, True)
        elif i == 1:
            bullet(d, cx, cy, False)
        elif i == 2:
            bomb(d, cx, cy)
        else:
            boomerang(d, cx, cy, i - 3)
    counts["shots"] = _bake("shots", 16, 16, 7, shots)

    def rocks(im, d, cx, cy, i):
        rock(d, cx, cy, (6, 9, 13, 17, 21, 23)[i % 6], 500 + i)
    counts["rock"] = _bake("rock", 52, 52, 6, rocks)

    # clouds: day (white bodies, dotted rims) and night (grey bodies, white upper rim)
    for tone_name, tone in (("day", "w"), ("night", "k")):
        for layer, (cw, ch, w, h, n) in (("far", (52, 36, 36, 22, 8)), ("mid", (100, 70, 84, 52, 8)),
                                        ("near", (176, 132, 150, 110, 6))):
            def cl(im, d, cx, cy, i, layer=layer, tone=tone, w=w, h=h):
                cloud(im, cx - w // 2, cy - h // 2, w, h, layer, tone, seed=hash((layer, i)) % 10000 + i * 7)
            counts[f"cloud-{tone_name}-{layer}"] = _bake(f"cloud-{tone_name}-{layer}", cw, ch, n, cl, cols=4)

    def icons(im, d, cx, cy, i):
        if i < 5:                                            # reserve ships
            player(d, 0, cx, cy, s=0.46, design=SHIP_ORDER[i])
        elif i < 10:                                         # gauge, lit
            draw_shape(d, FOE_ORDER[i - 5], cx, cy, 0, 1, 0, s=0.66)
        elif i < 15:                                         # gauge, hollow
            draw_shape(d, FOE_ORDER[i - 10], cx, cy, 0, 0, 0, halo=1, halo_w=1, s=0.66)
        else:                                                # flagship icon for the full gauge
            draw_shape(d, BOSS_ORDER[i - 15], cx, cy, 90, 1, 0, s=0.17)
    counts["icon"] = _bake("icon", 24, 24, 20, icons, tone_pair=(0, 1))

    def badges(im, d, cx, cy, i):
        era, on = i // 2, i % 2 == 1
        d.ellipse((cx - 21, cy - 21, cx + 21, cy + 21), fill=1 if on else 0, outline=1, width=2)
        draw_shape(d, FOE_ORDER[era], cx, cy, 0, 0 if on else 1, 1 if on else 0, s=0.9)
        if on:
            d.line((cx + 9, cy + 14, cx + 21, cy + 2), fill=0, width=4)
            d.line((cx + 5, cy + 10, cx + 9, cy + 14), fill=0, width=4)
    counts["badge"] = _bake("badge", 46, 46, 10, badges)

    feat_icons = ["biplane", "mono", "para", "blimp", "bomber", "heli", "ufo", "mother", "missile", "player", "jet",
                  "bigjet", "twinrotor", "burst"]

    def feats(im, d, cx, cy, i):
        k, got = feat_icons[i // 2], i % 2 == 1
        d.ellipse((cx - 20, cy - 20, cx + 20, cy + 20), fill=1 if got else 0, outline=1, width=1)
        fg = 0 if got else 1
        if k == "para":
            parachute(d, cx, cy)
        elif k == "burst":
            burst(d, cx, cy, 12, "w" if got else "k")
        elif k == "missile":
            missile(d, cx + 4, cy + 4, 45, "w" if got else "k")
        elif k == "player":
            player(d, 0, cx, cy, s=0.8, design="A swept")
        else:
            draw_shape(d, k, cx, cy, 0, fg, 1 - fg, s=0.8 if k in FOE_ORDER else 0.32)
    counts["feat"] = _bake("feat", 44, 44, 28, feats, cols=14)

    def wordmark_img(im, d):
        stroke_text_rimmed(d, "CRANKRONOS", 190, 6, 7, 5, 1, 0, anchor="c")
    _bake_one("wordmark", 380, 58, wordmark_img)
    # the launcher card, icon and launch image are codex art, finished by
    # art/finish_art.py into source/images/launcher (Kai, 2026-10-09)
    # the render suite's stub reads the real frame counts and cell sizes from here
    sizes = {"ship": (56, 56), "foe": (40, 40), "boss": (176, 176), "midbomber": (72, 72), "missile": (20, 20),
             "para": (32, 32), "burst": (72, 72), "shots": (16, 16), "rock": (52, 52), "icon": (24, 24),
             "badge": (46, 46), "feat": (44, 44)}
    for tn in ("day", "night"):
        sizes[f"cloud-{tn}-far"], sizes[f"cloud-{tn}-mid"], sizes[f"cloud-{tn}-near"] = (52, 36), (100, 70), (176, 132)
    lines = ["-- Generated by make_art.py export. NEVER EDIT.", "return {"]
    for k, v in counts.items():
        w, h = sizes[k]
        lines.append(f'  ["{k}"] = {{ {w}, {h}, {v} }},')
    lines.append("}")
    with open(os.path.join(HERE, "tests", "image_counts.lua"), "w") as fh:
        fh.write("\n".join(lines) + "\n")
    print("exported:", ", ".join(f"{k} {v}" for k, v in counts.items()))


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "mockups"
    if cmd == "mockups":
        mockups(sys.argv[2:] or None)
    elif cmd == "export":
        export()
    elif cmd == "ideate":
        ideate_player()
        ideate_ladder()
    else:
        print("usage: make_art.py mockups [A D L]")
        sys.exit(2)
