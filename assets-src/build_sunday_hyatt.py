"""Sunday Rides | Hyatt Regency Greenville and NOMA Square.

From the repository root use --out DIR to stage both LODs and the four maps,
--check DIR to compare to a fresh build. Uses NumPy and Pillow. Inputs are the
shipped GLB pair (either generation) for the unmodified scene, glass, material
and physics data, and the game's Source Sans. No photographs are embedded.
In the Main Street facade frame u runs right (Godot -X), d toward Main (-Z).
"""

import argparse
import hashlib
import io
import json
import random
import struct
from itertools import pairwise
from math import cos, exp, pi, sin, tau
from pathlib import Path
from tempfile import NamedTemporaryFile

import build_sunday_peace as facade
import numpy as np
from build_sunday_peace import MAPS, SIZE, Mesh, Wall, gradient, label, rgb, scale
from PIL import Image, ImageDraw, ImageFilter
from validate_assets import accessor, read_glb

LANDMARKS = Path(__file__).resolve().parents[1] / "game/assets/v2/landmarks"
NAME = "hyatt_regency"
M = Mesh()
REGIONS = {}
MAIN = Wall(0, 0, -1)
INK, CHAMPAGNE, PORCELAIN = "273342", "d9b680", "fff3da"
SILVER = ("metal", "d5e0e1")
WALNUT = "965333"
BOTH = (-1, 1)


def pane(guest=None):
    # Behind the curtain wall, a gallery of plum shadows, bronze screens,
    # elevator doors and chandelier globes. The lobby has seating and an oak
    # reception desk. Paint only the interior light into the emission map.
    room = guest is not None
    w, h = (160, 96) if room else (992, 224)
    stops = (
        [(0, "243345"), (22, "658699"), (53, "435b73"), (83, "2d4255"), (95, "212d3e")]
        if room
        else [
            (0, "20273b"),
            (35, "504154"),
            (81, "956b59"),
            (149, "744c41"),
            (195, "2e303d"),
            (223, "76544a"),
        ]
    )
    base = gradient(w, h, stops)
    if room and guest < 2:
        night = Image.new("RGB", (w, h))
    else:
        night = gradient(
            w,
            h,
            [(0, "473146"), (40, "c58242"), (70, "976046"), (95, "4e3130")]
            if room
            else [
                (0, "2e1828"),
                (34, "ac5c34"),
                (70, "ffbc6e"),
                (155, "a6542b"),
                (205, "48222a"),
                (223, "79422e"),
            ],
        )
    for image in (base, night):
        lit = image is night
        if lit and room and guest < 2:
            continue
        d = ImageDraw.Draw(image, "RGBA")
        for i in range(1 if room else 8):
            x = i * 124
            if not room:
                d.rectangle((x + 2, 28, x + 33, 195), (45, 23, 38, 140))
                for a in range(6):
                    d.line((x + 3 + a * 5, 30, x + 3 + a * 5, 192), (254, 180, 101, 120), 2)
                d.rectangle((x + 36, 48, x + 120, 169), (35, 33, 50, 100))
                d.rectangle((x + 41, 53, x + 115, 148), (251, 177, 106, 83))
                d.line((x + 36, 47, x + 120, 47), (250, 183, 115, 220), 3)
                if i in (1, 2, 5):
                    d.rectangle((x, 143, x + 124, 196), (40, 24, 25, 185))
                    for a in range(15):
                        d.line((x + a * 8, 149, x + a * 8, 190), (214, 139, 70, 148), 3)
                    d.line((x, 143, x + 124, 143), (253, 211, 148, 235), 5)
                else:
                    for a in (38, 84):
                        d.rounded_rectangle((x + a - 5, 143, x + a + 32, 186), 9, (45, 38, 56, 190))
                        d.rounded_rectangle((x + a - 8, 162, x + a + 36, 178), 4, (240, 145, 77, 144))
                for j in range(3):
                    cx = x + 53 + 24 * j
                    cy = 78 + (i * 23 + j * 17) % 43
                    d.line((cx, 0, cx, cy), (37, 22, 23, 197), 2)
                    for rad, alpha in [(24, 24), (14, 55), (9, 220)]:
                        d.ellipse((cx - rad, cy - rad, cx + rad, cy + rad), (255, 224, 148, alpha))
            else:
                for a in range(w):
                    if a < [15, 56, 30, 71][guest] or a > [123, 135, 144, 142][guest]:
                        d.line(
                            (a, 0, a, 88),
                            (
                                255,
                                202,
                                146,
                                int(55 + 31 * cos(a * 0.6)) if not lit else int(100 + 56 * cos(a * 0.6)),
                            ),
                        )
                d.rectangle((0, 79, 160, 96), (24, 30, 44, 134))
                if guest >= 2:
                    x = 95 if guest == 3 else 57
                    d.rectangle((x - 22, 71, x + 24, 81), (23, 29, 41, 140))
                    d.line((x, 51, x, 72), (35, 26, 36, 207), 3)
                    d.polygon(
                        [(x - 13, 37), (x + 13, 37), (x + 18, 54), (x - 18, 54)],
                        (255, 222, 149, 249 if lit else 88),
                    )
        if not lit:
            # Loose painted reflections of the trees and opposing hotels.
            r = random.Random(324)
            for j in range(w // 18):
                x = j * 18
                d.rectangle((x, 9, x + 13, h * 0.49), (105, 182, 214, 36))
            for j in range(w // 3):
                x = r.randint(0, w)
                y = h * (0.65 + 0.14 * cos(x * 0.035)) + r.random() * h * 0.27
                d.ellipse((x - 9, y - 6, x + 11, y + 11), (16, 49, 57, 42))
            for x in range(0, w + 90, 119):
                for off, t in [(0, 5), (9, 23), (37, 3)]:
                    u = x + off
                    d.polygon(
                        [(u, 0), (u + t, 0), (u + t - h * 0.49, h), (u - h * 0.49, h)], (210, 239, 251, 32)
                    )
        elif room and guest == 3:
            night = night.point(lambda v: v * 0.69)
    return base, night


def gallery():
    day = gradient(608, 224, [(0, "355674"), (52, "7595a4"), (166, "5a5f6c"), (223, "30263b")])
    night = gradient(608, 224, [(0, "27152c"), (67, "b9613c"), (182, "77382c"), (223, "321625")])
    for im in (day, night):
        d = ImageDraw.Draw(im, "RGBA")
        for i in range(8):
            x = 76 * i
            d.rectangle((x + 17, 39, x + 62, 212), (23, 24, 49, 124))
            d.rectangle((x + 21, 43, x + 58, 191), (25, 23, 41, 109))
            d.line((x + 1, 0, x + 1, 224), (28, 29, 49, 118), 6)
            d.line((x + 17, 39, x + 60, 39), (249, 168, 111, 147), 4)
            if i not in (2, 5):
                d.rounded_rectangle((x + 4, 68, x + 11, 104), 4, (255, 198, 103, 220 if im is night else 78))
                d.ellipse((x - 14, 42, x + 27, 130), (255, 155, 64, 46))
            d.rectangle((x, 0, x + 75, 223), (10, 23, 41, [20, 60, 40, 22, 11, 50, 9, 43][i]))
        d.line((0, 188, 608, 188), (23, 30, 45, 120), 12)
        d.line((0, 180, 608, 180), (255, 192, 124, 110), 3)
    return day, night


def atlas():
    base = Image.new("RGB", (SIZE, SIZE))
    em = Image.new("RGB", base.size)
    height = Image.new("L", base.size, 128)
    orm = Image.new("RGB", base.size, (255, 186, 0))

    def patch(name, x, y, im, emission=None, rough=185, metal=0, relief=None):
        w, h = im.size
        REGIONS[name] = (x, y, w, h)
        for canvas, tile in (
            (base, im),
            (em, emission),
            (height, relief),
            (orm, Image.new("RGB", im.size, (255, rough, metal))),
        ):
            if tile is not None:
                border = ((16, 16), (16, 16)) + (((0, 0),) if tile.mode == "RGB" else ())
                canvas.paste(Image.fromarray(np.pad(np.asarray(tile), border, mode="edge")), (x - 16, y - 16))

    patch("gallery", 16, 16, *gallery(), rough=144)
    for j in range(4):
        patch("room" + str(j), 656 + j % 2 * 192, 16 + j // 2 * 128, *pane(j), rough=98, metal=47)
    patch("lobby", 16, 272, *pane(), rough=113, metal=23)
    r = random.Random(583)
    im = Image.new("RGB", (352, 224), rgb("88786f"))
    ht = Image.new("L", im.size, 103)
    draw, relief = ImageDraw.Draw(im), ImageDraw.Draw(ht)
    for j in range(8):
        for i in range(-1, 8):
            x, y = i * 44 + j % 2 * 22, j * 28
            color = scale(rgb(r.choice(["d0bca2", "ba9f89", "c4b19c", "d4c6b1"])), r.uniform(0.93, 1.08))
            draw.rectangle((x + 1, y + 1, x + 43, y + 27), color)
            draw.line((x + 1, y + 1, x + 42, y + 1), scale(color, 1.12), 2)
            relief.rectangle((x + 1, y + 1, x + 43, y + 27), 138)
    patch("pavers", 16, 528, im, rough=215, relief=ht)
    im = gradient(224, 224, [(0, "c2b7ae"), (15, "fff8e9"), (162, "eaddcc"), (223, "b7ada7")])
    ht = Image.new("L", im.size, 128)
    for j in range(0, 224, 8):
        ImageDraw.Draw(im, "RGBA").line((0, j, 224, j), (131, 131, 125, 71), 3)
        ImageDraw.Draw(ht).line((0, j, 224, j), 112, 3)
    patch("precast", 400, 528, im, rough=205, relief=ht)
    im = Image.new("RGB", (352, 224), rgb("b5825a"))
    yy, xx = np.mgrid[:224, :352]
    glow = np.exp(-(((xx - 176) / 83) ** 2 + ((yy - 112) / 81) ** 2))
    light = Image.fromarray(np.uint8(glow[:, :, None] * [181, 109, 49] + [30, 13, 9]))
    d = ImageDraw.Draw(im, "RGBA")
    for y in range(0, 224, 28):
        d.line((0, y, 352, y), (55, 28, 22, 161), 3)
        for j in range(9):
            a, b = r.randrange(352), y + r.randrange(1, 28)
            d.line((a, b, a + 90, b), (88, 36, 35, 61))
    patch("soffit", 656, 528, im, light)
    for name, x, y, w, h, words, color in [
        ("hotel", 16, 784, 608, 96, "H Y A T T   R E G E N C Y", "24323b"),
        ("noma", 16, 912, 288, 96, "N O M A", "435641"),
        ("address", 336, 912, 288, 96, "220   N   M A I N", "28353d"),
    ]:
        im = Image.new("RGB", (w, h), rgb(color))
        label(im, words, (16, 16, w - 32, h - 32), "fff3cb")
        patch(name, x, y, im, im.point(lambda v: max(0, v - 54)))
    for i, (name, c, e, rough, metal) in enumerate(
        [
            ("matte", "ffffff", "000000", 193, 0),
            ("metal", "ffffff", "000000", 94, 91),
            ("lamp", "fff1cf", "ffcd7c", 112, 0),
            ("violet", "c8d7ed", "9178ed", 110, 0),
            ("cove", "ffd395", "bd6e36", 144, 0),
            ("opal", "fbf4ff", "efd6af", 128, 0),
        ]
    ):
        patch(
            name,
            656 + (i % 4) * 96,
            784 + i // 4 * 128,
            Image.new("RGB", (64, 96), rgb(c)),
            Image.new("RGB", (64, 96), rgb(e)),
            rough,
            metal,
        )
        # A thin mullion can occupy a fraction of one screen pixel. Keep
        # the UV footprint small so the mip filter retains its own colour.
        x, y, width, length = REGIONS[name]
        REGIONS[name] = (x + width // 2 - 3, y + length // 2 - 3, 6, 6)
    im = Image.new("RGB", (160, 96), rgb("253543"))
    label(im, "VALET", (9, 24, 142, 48))
    patch("valet", 848, 912, im, im.point(lambda v: max(0, v - 76)))
    grain = np.random.default_rng(245).normal(0, 4, (SIZE, SIZE))
    base = Image.fromarray(np.clip(np.asarray(base) + grain[:, :, None], 0, 255).astype("uint8"))
    dy, dx = np.gradient(np.array(height.filter(ImageFilter.GaussianBlur(1.8)), float))
    normal = Image.fromarray(
        np.uint8(
            np.clip(
                np.stack([128 - dx * 2, 128 + dy * 2, 255 - (dx * dx + dy * dy) * 0.014], axis=-1), 0, 255
            )
        )
    )
    return base, normal, orm, em


def flat(w, u, y, d, width, depth, m, down=False, shade=1):
    # Horizontal projection, with an explicit underside for the curved soffit.
    points = [w.pt(u + i * width / 2, y, d + j * depth / 2) for i, j in [(-1, 1), (1, 1), (1, -1), (-1, -1)]]
    M.face(points[::-1] if down else points, m, shade=shade)


def ribbon(w, width, h, low, seed):
    r = random.Random(seed)
    floors = round(h / 3.6)
    inset = 1.62 if width < 20 else 2.2
    span = width - 2 * inset
    count = round(span / 2.2)
    pitch = span / count
    rooms = (floors - 1) * count
    occupied = set(r.sample(range(rooms), round(rooms * 0.31)))
    w.panel(0, h / 2, -0.21, width, h, INK)
    for s in BOTH:
        w.box(s * (width - inset) * 0.5, (h + 3.8) / 2, 0, inset, h - 3.8, 0.48, "efe7d7", False)
    for j in range(1, floors):
        y = j * 3.6 + 1.72
        for i in range(count):
            u = (i + 0.5 - count / 2) * pitch
            pane_id = r.choice((2, 3)) if (j - 1) * count + i in occupied else r.choice((0, 1))
            w.panel(
                u,
                y,
                0,
                pitch - 0.08,
                1.85,
                ("room" + str(pane_id), r.choice(["bbd0e6", "f3eee9", "c3cddd", "fffbef"])),
                shade=[0.8, 0.8, 1, 1],
            )
            if not low:
                w.panel(u - pitch / 2, y, 0.05, 0.065, 1.88, SILVER)
        if not low:
            w.box(0, y - 0.96, 0.08, span, 0.11, 0.45, "d1c8ba", False)
            w.box(0, y + 0.98, 0.06, span, 0.12, 0.39, "b0a596", False)
        bottom = y + 0.94
        band = min(1.76, h - bottom)
        w.panel(0, bottom + band / 2, 0.24, span, band, "precast")
        if j == floors - 1:
            continue
        w.panel(0, bottom + 0.94, 0.26, width, 0.074, "afa198")
    w.panel(0, 4.09, 0.245, span, 0.62, "precast")
    w.box(0, h + 0.02, 0.04, width + 0.18, 0.27, 0.61, PORCELAIN)
    w.box(0, 3.76, 0.09, width, 0.29, 0.72, "d9c9b2", False)
    storefront(w, 0, 0, width, 3.65, low)


def storefront(w, u, d, width, h, low):
    n = round(width / 2.25)
    for i in range(n):
        x = u + width * ((i + 0.5) / n - 0.5)
        w.panel(x, h / 2, d, width / n, h, "lobby", ((i % 8) / 8, 0, (i % 8 + 1) / 8, 1))
        if not low:
            w.box(x - width / n / 2, h / 2, d + 0.03, 0.085, h, 0.14, SILVER, False)
    for y, t, col in [(0.14, 0.28, INK), (h * 0.72, 0.09, SILVER), (h - 0.07, 0.14, CHAMPAGNE)]:
        w.box(u, y, d + 0.08, width, t, 0.14, col, False)
    for i in range(0, n, 3):
        w.box(u + width * (i / n - 0.5), h / 2, d + 0.1, 0.32, h, 0.38, "d4c5ac", False)


def wings(low):
    for j, (x, z, b, h) in enumerate([(-25, 6, 44, 28.8), (25, 10, 36, 32.4), (0, 23, 10, 32.4)]):
        a = 36 if x == 0 else 14
        if x:
            ribbon(Wall(x, z - b / 2, -1), a, h, low, 102 + j)
            ribbon(Wall(x + (-7 if x < 0 else 7), z, 0, 1 if x < 0 else -1), b, h, low, 212 + j)
        ribbon(Wall(x, 28), a, h, low, 330 + j)
        if x == -25:
            Wall(-18, 23, 0, -1).panel(0, 30.6, 0, 10, 3.6, "precast")
        # Gravel, capped edge, air handlers with twin fan cowls.
        flat(MAIN, -x, h, -z, a, b, "857e70")
        MAIN.box(-x, h + 0.89, -z - 2, 6.5, 1.74, 3.7, "b2b5ad")
        for t in BOTH:
            u = -x + t * 1.49
            MAIN.rod((u, h + 1.75, -z - 2), (u, h + 1.89, -z - 2), 1.04, INK, 10 if low else 20, True)
            if not low:
                for k in range(-4, 5):
                    MAIN.box(
                        u,
                        h + 1.906,
                        -z - 2 + k * 0.22,
                        1.96 * (1 - (0.22 * k) ** 2) ** 0.5,
                        0.04,
                        0.046,
                        SILVER,
                    )
                for k in range(6):
                    MAIN.panel(u, h + 0.35 + k * 0.2, -z - 0.13, 2.7, 0.1, "596167")
        if x:
            MAIN.box(-x, h + 0.16, -z - b / 2 + 0.29, a - 0.3, 0.3, 0.4, "c1baa9")


def atrium(low):
    w = MAIN
    # The projecting transparent shell sits at d=20.84. A deep, open
    # gallery can be seen through it from either end of the square.
    w.panel(0, 18, 14.6, 36, 36, INK)
    for i in range(7):
        y = 4.5 + i * 4.5
        for s in BOTH:
            w.panel(s * 9, y + 2.25, 14.72, 18, 4.5, "gallery", shade=[0.74, 0.74, 1, 1])
            w.box(s * 10.4, y + 0.12, 16.37, 15.2, 0.36, 3.28, "c5906d")
            w.panel(s * 10.4, y + 0.09, 18.025, 15.2, 0.21, "lamp")
            w.panel(s * 10.4, y + 0.72, 17.87, 15.2, 0.79, "583842")
            w.box(s * 10.4, y + 1.14, 17.91, 15.2, 0.084, 0.2, "cove", False)
            if not low:
                for k in range(16):
                    w.panel(s * (2.93 + k * 0.99), y + 0.7, 17.93, 0.046, 0.85, CHAMPAGNE)
        w.panel(0, y + 0.13, 15.3, 5.75, 0.21, "cove")
    for x in [-2.87, -1.9, 1.9, 2.87]:
        w.box(x, 20.18, 15.7, 0.17, 31.36, 0.26, CHAMPAGNE, False)
        w.panel(x, 20.18, 15.85, 0.084, 31.36, "cove")
    # Diagonal web members run back to a second steel grid. Their front
    # knuckles catch the lavender grazers, behind the silver mullions.
    for i in range(17):
        x = -18 + 2.25 * i
        w.box(x, 20.28, 20.59, 0.145, 31.44, 0.31, "ebe9e1", False)
        w.panel(x - 0.025, 20.28, 20.862, 0.115, 31.44, "violet")
        if not low:
            w.box(x, 20.28, 19.76, 0.095, 31.44, 0.13, SILVER)
        if i == 16:
            continue
        for j in range(7):
            y = 4.5 + 4.5 * j
            for s in BOTH:
                a = x + 1.125 * (1 - s)
                b = x + 1.125 * (1 + s)
                if low:
                    M.face(
                        [
                            w.pt(u, v, 20.25)
                            for u, v in [
                                (a - 0.046, y),
                                (a + 0.046, y),
                                (b + 0.046, y + 4.5),
                                (b - 0.046, y + 4.5),
                            ]
                        ],
                        "e7e2da",
                    )
                else:
                    w.rod((a, y, 19.77), (b, y + 4.5, 20.53), 0.048, "eadde0", 4)
                    if s == 1 or i == 15:
                        w.rod((a, y, 19.77), (a, y, 20.54), 0.053, SILVER, 4)
    for j in range(15):
        y = 4.5 + 2.25 * j
        w.box(0, y, 20.51, 36.21, 0.116, 0.27, "f3efe7", False)
        if j % 2 == 0:
            w.panel(0, y + 0.084, 20.856, 36.2, 0.077, "violet")
    w.box(0, 35.97, 20.32, 36.4, 0.44, 1.04, "ece7d8")
    w.panel(0, 35.83, 20.862, 36.4, 0.075, "violet")
    for s in BOTH:
        side = Wall(18 * s, 0, 0, -s)
        # The wing hides most of the atrium's return. Show only the exposed
        # bays to avoid coplanar rooms inside the neighbouring hotel facade.
        front, h = (8, 32.4) if s == 1 else (16, 28.8)
        for a, b, y0 in [(front, 20.84, 0), (-18, front, h)]:
            t = s * (a + b) * 0.5
            span = b - a
            side.panel(t, (36 + y0) / 2, 0.03, span, 36 - y0, "375365")
            for j in range(8):
                y = max(y0, 4.5 * j)
                if y >= 4.5 * (j + 1):
                    continue
                height = 4.5 * (j + 1) - y
                side.panel(t, y + height / 2, 0.05, span, height, "gallery" if j else "lobby")
                side.panel(t, y + 0.065, 0.112, span, 0.13, "cove")
            n = round(span / 2.3)
            for j in range(n + int(y0 == 0)):
                x = s * (a + j * span / n)
                side.box(x, (36 + y0) / 2, 0.125, 0.12, 36 - y0, 0.17, "e2e4df", False)
            for j in range(1, 17):
                if j * 2.25 >= y0:
                    side.panel(t, j * 2.25, 0.19, span, 0.097, "e2e4df")
    rear = Wall(0, 18)
    rear.panel(0, 34.2, 0, 36, 3.6, "345162")
    for x in range(-18, 19, 3):
        rear.panel(x, 34.2, 0.07, 0.13, 3.6, "dde2de")
    flat(w, 0, 35.86, 1.35, 36.16, 38.77, "416378")
    for x in range(-18, 19, 3):
        w.box(x, 35.96, 1.35, 0.15, 0.26, 38.79, SILVER)
    for i in range(9):
        w.box(0, 35.92, -17.95 + 4.8 * i, 36.12, 0.09, 0.13, "c2cfd0")


def entrance(low):
    w = MAIN
    # Steel-framed twin sliding door sets, fanlights and the bronze pilasters.
    for s in BOTH:
        storefront(w, s * 10.8, 20.22, 14.4, 4.54, low)
        w.box(3.93 * s, 2.2, 20.46, 0.66, 4.4, 0.57, WALNUT)
        for dx in (-0.28, 0.28):
            w.panel(3.93 * s + dx, 2.19, 20.76, 0.055, 4.14, CHAMPAGNE)
        w.panel(3.93 * s, 1.99, 20.77, 0.19, 0.84, "lamp")
        w.box(3.93 * s, 0.19, 20.55, 0.72, 0.38, 0.58, INK)
    for i in range(6):
        u = (i - 2.5) * 1.2
        w.panel(u, 1.62, 20.48, 1.2, 3.24, "lobby", (i / 8, 0, (i + 1) / 8, 1))
        w.frame(u, 1.62, 20.56, 1.2, 3.24, 0.069, 0.13, SILVER)
        w.panel(u, 0.23, 20.636, 1.1, 0.27, INK)
        w.panel(u, 1.22, 20.642, 1.08, 0.05, "d3d9d8")
        if not low:
            x = u + (0.43 if i % 2 == 0 else -0.43)
            w.rod((x, 0.91, 20.8), (x, 1.84, 20.8), 0.034, CHAMPAGNE, 8, True)
            for y in (1, 1.74):
                w.rod((x, y, 20.6), (x, y, 20.8), 0.027, SILVER)
    w.box(0, 3.81, 20.44, 7.42, 1.15, 0.57, INK)
    w.panel(0, 3.78, 20.742, 3.05, 0.77, "address")
    w.panel(0, 3.29, 20.754, 7.17, 0.051, "cove")
    flat(w, 0, 0.025, 21.66, 6.72, 1.65, "354049")
    flat(w, 0, 0.032, 21.66, 6.45, 1.47, "5a5350")
    flat(w, 0, 0.038, 21.66, 4.68, 0.98, "hotel")
    for u in (9.95, -12.6):
        w.box(u, 2.26, 20.47, 4.59, 4.45, 0.68, WALNUT)
        for y in range(1, 12):
            w.panel(u, 0.36 * y, 20.826, 4.54, 0.023, "6b4035")
        w.box(u, 2.18, 20.86, 4.24, 1.54, 0.15, CHAMPAGNE)
        if u > 0:
            w.panel(u, 2.18, 20.948, 4.14, 1.42, "253543")
            w.panel(u, 2.18, 20.965, 2.49, 1.36, "valet")
            for j in (1.43, 1.67):
                for sign in BOTH:
                    M.face(
                        [
                            w.pt(u + j + a, 2.18 + sign * b, 20.97)
                            for a, b in [(0, 0), (0.09, 0), (0.3, 0.25), (0.21, 0.25)]
                        ],
                        "lamp",
                    )
        else:
            w.panel(u, 2.18, 20.948, 4.14, 1.42, "noma")
        if not low:
            for x in (-1.38, 0, 1.38):
                w.rod((u + x, 3.31, 20.8), (u + x, 3.31, 21.26), 0.035, INK, 6)
                w.rod((u + x, 3.19, 21.19), (u + x, 3.37, 21.27), 0.103, INK, 8, True)
                w.rod((u + x, 3.174, 21.175), (u + x, 3.2, 21.19), 0.09, "lamp", 8, True)

    # Curved valet fascia, recessed bronze ceiling panels with a warm wash.
    def edge(u):
        return 25.75 - 1.42 * min(1, abs(u) / 17) ** 2 + 1.48 * max(0, (u - 17) / 15) ** 2

    ends = [-18 + i * 2.5 for i in range(21)]
    for a, b in pairwise(ends):
        da, db = edge(a), edge(b)
        for y0, y1, d, m in [
            (4.28, 4.98, 0, "243141"),
            (4.29, 4.36, 0.018, CHAMPAGNE),
            (4.37, 4.42, 0.016, "cove"),
        ]:
            M.face([w.pt(a, y0, da + d), w.pt(b, y0, db + d), w.pt(b, y1, db + d), w.pt(a, y1, da + d)], m)
        M.face([w.pt(a, 4.98, da), w.pt(b, 4.98, db), w.pt(b, 4.98, 20.18), w.pt(a, 4.98, 20.18)], "53616a")
        M.face([w.pt(a, 4.28, 20.18), w.pt(b, 4.28, 20.18), w.pt(b, 4.28, db), w.pt(a, 4.28, da)], "soffit")
        u = (a + b) / 2
        if not low:
            d = (da + db) / 4 + 10.09
            w.rod((u, 4.227, d), (u, 4.277, d), 0.153, INK, 10, True)
            w.rod((u, 4.215, d), (u, 4.23, d), 0.118, "lamp", 10, True)
            w.box(a, 4.267, (da + 20.18) / 2, 0.031, 0.02, da - 20.18, INK)
    w.box(7, 4.61, 20.23, 50, 0.72, 0.17, INK)
    for u in (-18, 32):
        w.box(u, 4.63, (edge(u) + 20.18) / 2, 0.11, 0.7, edge(u) - 20.18, "243141")
    w.box(0, 4.89, 25.86, 11.14, 1.45, 0.4, "1e2837")
    w.panel(0, 4.89, 26.071, 10.95, 1.28, "hotel")
    for y in [4.18, 5.59]:
        w.box(0, y, 26.06, 11.1, 0.054, 0.086, CHAMPAGNE, False)
    # Round piers correspond to the four existing column colliders.
    for u in (-15, -7.5, 15, 28):
        n = 8 if low else 16
        w.rod((u, 0, 24), (u, 4.28, 24), 0.28, SILVER, n)
        if not low:
            for y, h, r, m in [
                (0, 0.2, 0.327, INK),
                (0.21, 0.06, 0.31, CHAMPAGNE),
                (1.43, 0.06, 0.29, CHAMPAGNE),
                (2.91, 0.06, 0.29, CHAMPAGNE),
                (4.07, 0.2, 0.37, INK),
                (4.12, 0.07, 0.38, "cove"),
            ]:
                w.rod((u, y, 24), (u, y + h, 24), r, m, n, True)
            for i in range(6):
                t = i * tau / 6
                a = u + 0.278 * sin(t)
                b = 24 + 0.278 * cos(t)
                w.rod((a, 0.28, b), (a, 4.09, b), 0.017, "faf2d9", 4)
    # Under the extended drop-off roof the right wing is set back to d=16.
    w.box(25, 4.63, 18.06, 14, 0.67, 4.41, "394653")
    for i in range(7):
        flat(w, 19 + 2 * i, 4.28, 18.1, 2, 4.33, "soffit", True)


def sculpture(low):
    # Woven polished ribbons, based on the NOMA plaza's loop sculpture.
    # Reuse the footprint of the northern planter and leave the route clear.
    w = MAIN
    u, d = -20, 28
    w.box(u, 0.94, d, 2.53, 0.35, 1.77, "313b46")
    w.panel(u, 0.91, d + 0.896, 2.33, 0.061, "lamp")
    for row in range(4):
        radius = (0.43, 0.87, 0.82, 0.4)[row]
        for k in range(4):
            angle = k * pi * 0.5 + row * pi * 0.25

            def band(t, edge, offset=0, *, radius=radius, angle=angle, row=row):
                a = radius + (0.56 + offset) * cos(t)
                b = (0.81 + offset) * sin(t) + 0.15 * edge
                return w.pt(
                    u + a * cos(angle) - b * sin(angle),
                    1.77 + row * 0.97 + 0.69 * cos(t) + 0.47 * sin(t) - 0.115 * edge,
                    d + a * sin(angle) + b * cos(angle),
                )

            n = 9 if low else 18
            for i in range(n):
                a, b = i * tau / n, (i + 1) * tau / n
                M.face(
                    [band(a, -1), band(b, -1), band(b, 1), band(a, 1)],
                    ("metal", ["dce1da", "fff6dc", "c2ced7", "aab5c9"][k]),
                    shade=0.67 + 0.31 * cos(a + 0.3),
                )
                if not low:
                    M.face([band(a, 1), band(b, 1), band(b, 1, 0.034), band(a, 1, 0.034)], "opal")


def bush(u, y, d, r, h, m, n):
    w = MAIN

    def pt(i, j):
        t = i * tau / n + j * 0.18
        a = r * (0.78, 1, 0.58)[j]
        return w.pt(u + cos(t) * a, y + j * h * 0.38, d + sin(t) * a)

    for i in range(n):
        for j in range(2):
            M.face(
                (pt(i, j), pt(i, j + 1), pt(i + 1, j + 1)), m, shade=[0.45, 0.68, 0.93][j : j + 2] + [0.85]
            )
            M.face(
                (pt(i, j), pt(i + 1, j + 1), pt(i + 1, j)),
                m,
                shade=[0.47, 0.75, 0.47] if j == 0 else [0.72, 1, 0.72],
            )
        M.face((pt(i, 2), w.pt(u, y + h, d), pt(i + 1, 2)), m)


def garden(low):
    w = MAIN
    r = random.Random(406)
    for u in (-27, -20, 20, 27):
        w.box(u, 0.38, 28, 3.4, 0.76, 2.2, "c6af96")
        w.box(u, 0.084, 28, 3.43, 0.16, 2.24, INK)
        w.box(u, 0.76, 28, 3.47, 0.102, 2.28, "f3e5ce")
        if u == -20:
            sculpture(low)
            continue
        flat(w, u, 0.814, 28, 3.19, 1.98, "533832")
        for i in range(3):
            x = u + i - 1
            bush(x, 0.82, 28, 0.66, 0.83, r.choice(["628443", "547b4c", "73993e"]), 5 if low else 8)
        if abs(u) == 27:
            # A pair of plaza trees with lights spiraling up the trunks.
            w.rod((u, 1.13, 28), (u + 0.09, 5, 28), 0.154, "665042", 7, False, 0.081)
            for i in range(8):
                t = i * 2.4
                a = 1.29 if i < 5 else 0.85
                x = u + a * cos(t)
                z = 28 + a * sin(t)
                y = 4.21 + 0.36 * i
                w.rod((u + 0.05, 2.73 + 0.28 * i, 28), (x, y + 0.47, z), 0.089, "745641", 5, False, 0.033)
                color = ["668b44", "8fa84f", "557f4a", "80a04d"][i % 4]
                bush(x, y - 0.48, z, 1.31, 2.14, color, 5 if low else 8)
                if not low:
                    bush(x + 0.53 * cos(t), y - 0.52, z + 0.49 * sin(t), 0.86, 1.27, "739641", 6)
            if not low:
                for k in range(44):
                    t = k * 0.84
                    x = u + 0.05 + 0.175 * cos(t)
                    z = 28 + 0.175 * sin(t)
                    w.box(x, 1.55 + k * 0.072, z, 0.079, 0.08, 0.079, "lamp")
        if low:
            continue
        for i in range(42):
            t = i * tau / 42
            x = u + 1.39 * cos(t)
            z = 28 + 0.79 * sin(t)
            dx = r.uniform(-0.21, 0.21)
            y = r.uniform(1.11, 1.48)
            M.face(
                [w.pt(x - 0.09, 0.87, z), w.pt(x + dx, y, z + 0.14), w.pt(x + 0.1, 0.88, z + 0.09)],
                r.choice(["92ae46", "3a6a43", "b3bc51"]),
            )
            if i % 2 == 0:
                bush(
                    x + dx,
                    y - 0.05,
                    z + 0.14,
                    0.119,
                    0.15,
                    r.choice(["ea6247", "ffad35", "ffe7a8", "ee7069"]),
                    4,
                )
        # Low slatted seats on the square side of the beds.
        for s in BOTH:
            w.box(u + s * 1.14, 0.23, 26.54, 0.12, 0.46, 0.55, INK)
        for k in range(4):
            w.box(u, 0.49, 26.31 + k * 0.147, 3.21, 0.079, 0.132, "b57443")
    if low:
        return
    for u in (-10.02, -5.58, 5.58, 12.9):
        # Tapered pots, fan palms, cream flowers flanking the sliding doors.
        w.rod((u, 0, 21.52), (u, 0.88, 21.52), 0.27, "9f6041", 12, True, 0.48)
        w.rod((u, 0.8, 21.52), (u, 0.89, 21.52), 0.502, CHAMPAGNE, 12, True)
        bush(u, 0.89, 21.52, 0.47, 0.43, "52783b", 7)
        for i in range(18):
            t = i * tau / 18
            x, z = cos(t), sin(t)
            h = r.uniform(1.17, 2.02)
            a = w.pt(u, 1.03, 21.52)
            b = w.pt(u + 0.33 * x - 0.1 * z, h, 21.52 + 0.33 * z + 0.1 * x)
            c = w.pt(u + 0.33 * x + 0.1 * z, h, 21.52 + 0.33 * z - 0.1 * x)
            tip = w.pt(u + 0.67 * x, h - 0.18, 21.52 + 0.67 * z)
            col = r.choice(["6f983f", "50783c", "9cba59"])
            M.face((a, b, c), col)
            M.face((b, tip, c), col, shade=0.78)
            if i % 3 == 0:
                bush(u + 0.49 * x, h - 0.16, 21.52 + 0.49 * z, 0.105, 0.16, "ffd08b", 4)


def plaza(low):
    w = MAIN
    # Continuous court at grade. Keep the old lower bound in the thin edge
    # return so both meshes cull and stream at exactly the original distances.
    bottom = -0.0025 if low else -0.002499997615814209
    w.panel(0, bottom / 2, 30.4, 70.4, -bottom, "978475")
    for i in range(16):
        for j in range(19):
            u, d = -33 + i * 4.4, -28.8 + j * 3.2
            if abs(u) < 28 and -26 < d < 6:
                continue
            if low or d < 19:
                flat(w, u, 0, d, 4.4, 3.2, "pavers", shade=0.67)
                continue

            # Bake contact under the piers, seats and urns into the
            # paving vertices. No shadow cards over the riding surface.
            def shade(x, z):
                f = 0.73 - 0.33 * max(0, min(1, (26.3 - z) * 0.44)) if -18 < x < 32 else 0.73
                for a, b in [
                    (-15, 24),
                    (-7.5, 24),
                    (15, 24),
                    (28, 24),
                    (-12.8, 27.7),
                    (-7.6, 28.26),
                    (7.6, 27.7),
                    (12.8, 28.26),
                ]:
                    f -= 0.29 * exp(-((x - a) ** 2 + (z - b) ** 2) * 0.77)
                for a in (-27, -20, 20, 27):
                    f -= 0.51 * exp(-((x - a) ** 2 * 0.26 + (z - 28) ** 2 * 0.43))
                return max(0.12, f)

            for k in range(6):
                for t in range(4):
                    a = u + 4.4 * (k / 6 - 0.5)
                    b = d + 3.2 * (t / 4 - 0.5)
                    points = [(a + du * 4.4 / 6, b + dv * 0.8) for du, dv in [(0, 1), (1, 1), (1, 0), (0, 0)]]
                    M.face(
                        [w.pt(x, 0, z) for x, z in points],
                        "pavers",
                        (k / 6, t / 4, (k + 1) / 6, (t + 1) / 4),
                        [shade(x, z) for x, z in points],
                    )
    for u in (-17.2, -4.92, 4.92, 17.2):
        flat(w, u, 0.012, 25.44, 0.44, 9.83, "e6d8be")
        flat(w, u, 0.015, 25.44, 0.065, 9.83, "ad8661")
    for d in (25.65, 30.16):
        flat(w, 0, 0.018, d, 70.4, 0.26, "e2d4be")
    if low:
        return
    for j, u in enumerate((-12.8, -7.6, 7.6, 12.8)):
        d = 27.95 + (0.31 if j % 2 else -0.25)
        w.rod((u, 0.025, d), (u, 0.08, d), 0.345, INK, 10, True)
        w.rod((u, 0.08, d), (u, 0.75, d), 0.07, INK, 8)
        w.rod((u, 0.73, d), (u, 0.81, d), 0.697, WALNUT, 18, True)
        for i in range(3):
            # Lightweight lime folding chairs like the festival seating.
            a = i * tau / 3 + j * 0.82
            x, z = u + 1.14 * sin(a), d + 1.14 * cos(a)
            seat = Wall(-x, -z, -cos(a), sin(a))
            lime = "b6ce48"
            seat.box(0, 0.476, 0, 0.542, 0.056, 0.485, lime)
            for k in range(3):
                seat.box(0, 0.706 + k * 0.119, 0.257, 0.527, 0.092, 0.05, lime)
            for s in BOTH:
                for k in BOTH:
                    seat.rod((s * 0.23, 0.01, k * 0.242), (s * 0.211, 0.461, k * 0.174), 0.022, lime, 5)
                seat.rod((s * 0.23, 0.467, 0.219), (s * 0.23, 0.999, 0.252), 0.025, lime, 5)
        if j % 2:
            w.rod((u, 0.814, d), (u, 1.03, d), 0.086, "e9a257", 8, True, 0.109)
            bush(u, 1.03, d, 0.152, 0.18, "7c9a45", 6)


def geometry(low):
    M.points.clear()
    M.uv.clear()
    M.colors.clear()
    M.index.clear()
    wings(low)
    atrium(low)
    entrance(low)
    garden(low)
    plaza(low)
    arrays = M.arrays()
    ids = np.asarray(M.index)
    assert all(np.isfinite(a).all() for a in arrays.values())
    tri = arrays["POSITION"][ids.reshape(-1, 3)]
    twice_area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1)
    assert twice_area.min() > 1e-5, "degenerate faces"
    corners = np.unique(tri.reshape(-1, 3), axis=0, return_inverse=True)[1].reshape(-1, 3)
    assert len(np.unique(np.sort(corners, axis=1), axis=0)) == len(tri), "duplicate faces"
    assert len(ids) // 3 < (11474 if low else 81482), len(ids) // 3
    return arrays, ids


def contract(doc, data):
    """Fingerprint gameplay, glass positions and draw assignments, excluding render art."""
    fixed = {k: doc[k] for k in ("nodes", "scenes", "materials", "samplers", "textures", "images")}
    for mesh in doc["meshes"]:
        name = mesh["name"]
        (prim,) = mesh["primitives"]
        pos = doc["accessors"][prim["attributes"]["POSITION"]]
        fixed[name] = [prim["material"], pos["min"], pos["max"]]
        if name.endswith("-colonly") or name == "atrium_glass":
            fixed[name].extend(
                accessor(doc, data, i) for i in (prim["attributes"]["POSITION"], prim["indices"])
            )
    return hashlib.sha256(json.dumps(fixed, sort_keys=True).encode()).hexdigest()


# Digests of the original Blender exports, including the marker hierarchy,
# bounds per mesh and all 13 collision meshes in exact triangle order.
CONTRACT = (
    "f2e5770baf11c6ecd3aefaeb5c4e740579ded90f0259d772659cca299ecfed3f",
    "ac7b7c351c018cb2b570ea68e4868e51a00b2876fbd7616b2e51decb7828a38c",
)


# Same buffer packing as the Heritage Green exporter. Copy the original
# attachments and collider data verbatim. The glass has no texture, but
# world_builder._night_map assigns the atlas to *both* surfaces. Aim the
# glass UV at a dark swatch so it can't double the balcony lights.
def export(path, low):
    doc, old = read_glb(path)
    assert contract(doc, old) == CONTRACT[low], f"Unexpected source scene {path}"
    data = bytearray()
    views = []
    access = []

    def pack(spec, blob):
        access.append(dict(spec, bufferView=len(views)))
        views.append({"buffer": 0, "byteOffset": len(data), "byteLength": len(blob)})
        data.extend(blob)
        data.extend(bytes(-len(data) % 4))
        return len(access) - 1

    def copy(i):
        spec = doc["accessors"][i]
        view = doc["bufferViews"][spec["bufferView"]]
        assert "byteStride" not in view
        p = view.get("byteOffset", 0)
        return pack(spec, old[p : p + view["byteLength"]])

    def add(a, dtype="<f4", **kw):
        kind = "SCALAR" if a.ndim == 1 else "VEC" + str(a.shape[1])
        return pack(
            dict(
                componentType={"<f4": 5126, "u1": 5121, "<u2": 5123, "<u4": 5125}[dtype],
                type=kind,
                count=len(a),
                **kw,
            ),
            a.astype(dtype).tobytes(),
        )

    attr, ids = geometry(low)
    p = attr["POSITION"].astype("<f4")
    for mesh in doc["meshes"]:
        (prim,) = mesh["primitives"]
        if mesh["name"].endswith("-colonly") or mesh["name"] == "atrium_glass":
            prim["indices"] = copy(prim["indices"])
            prim["attributes"] = {
                k: add(np.tile([[0.67, 0.78], [0.67, 0.84], [0.69, 0.84], [0.69, 0.78]], (3, 1)))
                if k == "TEXCOORD_0"
                else copy(v)
                for k, v in prim["attributes"].items()
            }
            continue
        assert mesh["name"] == path.stem
        spec = doc["accessors"][prim["attributes"]["POSITION"]]
        assert np.array_equal([p.min(0), p.max(0)], [spec["min"], spec["max"]]), (path, p.min(0), p.max(0))
        prim["attributes"] = {
            "POSITION": add(p, min=spec["min"], max=spec["max"]),
            "NORMAL": add(attr["NORMAL"]),
            "TEXCOORD_0": add(attr["TEXCOORD_0"]),
            "TANGENT": add(attr["TANGENT"]),
            "COLOR_0": add(attr["COLOR_0"], "u1", normalized=True),
        }
        prim["indices"] = add(ids, "<u2" if len(p) < 65536 else "<u4")
    doc.update(accessors=access, bufferViews=views, buffers=[{"byteLength": len(data)}])
    assert contract(doc, data) == CONTRACT[low], "Changed scene contract"
    doc["asset"]["generator"] = "Sunday Rides / Hyatt Regency Greenville"
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    out = (
        struct.pack("<4sIII4s", b"glTF", 2, len(js) + len(data) + 28, len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )
    print(path.stem, len(ids) // 3 + 6, "triangles,", len(p), "opaque vertices,", len(out), "bytes")
    return out


def generate(source):
    # The shared Wall methods draw into their module's current mesh.
    # Scope the Hyatt draw target so a batch can also generate Peace Center.
    previous = facade.M, facade.REGIONS
    try:
        facade.M, facade.REGIONS = M, REGIONS
        return build(source)
    finally:
        facade.M, facade.REGIONS = previous


def build(source):
    result = {}
    images = atlas()
    # Sample the UV regions with the game's actual 512px emissive budget.
    em = np.asarray(images[3].resize((512, 512), Image.Resampling.LANCZOS))
    for key, (x, y, w, h) in REGIONS.items():
        patch = em[y // 2 : (y + h) // 2, x // 2 : (x + w) // 2]
        if key in ("room0", "room1", "metal", "matte", "precast", "pavers"):
            assert patch.max() == 0, key
        else:
            assert patch.max() > 60, key
    for key, im in zip(MAPS, images):
        data = io.BytesIO()
        im.save(data, format="PNG")
        result[f"{NAME}_{key}.png"] = data.getvalue()
    for lod, suffix in enumerate(("", "_lod1")):
        name = f"{NAME}{suffix}.glb"
        result[name] = export(source / name, lod)
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--out", type=Path)
    group.add_argument("--check", type=Path)
    parser.add_argument("--source", type=Path, default=LANDMARKS)
    args = parser.parse_args()
    for name, blob in generate(args.source).items():
        if args.out:
            args.out.mkdir(exist_ok=True, parents=True)
            with NamedTemporaryFile(dir=args.out, delete=False) as f:
                f.write(blob)
            tmp = Path(f.name)
            tmp.chmod(0o644)
            tmp.replace(args.out / name)
        else:
            assert (args.check / name).read_bytes() == blob, name
        print(hashlib.sha256(blob).hexdigest(), name)
