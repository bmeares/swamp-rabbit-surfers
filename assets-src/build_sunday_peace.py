"""Sunday Rides • Peace Center. Python 3.10+, NumPy, Pillow (FreeType), zstd CLI on Python <3.14.

Run from repo root with --out DIR (a landmarks directory) or --check DIR.
The meshes, drawings and maps are generated from scratch. No old GLB, Blender,
external images, font install or live import required. The only art inputs are
the game's two UI typefaces. Uses game/data/performance/terrain_startup.bin
for the physical grade. Stage in a scratch directory before importing.
Coordinates are Godot metres. Main faces -Z, the Reedy faces -X.
"""

import argparse
import hashlib
import io
import json
import math
import random
import struct
import tempfile
from math import cos, hypot, pi, sin, sqrt, tau
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

NAME = "peace_center"
SIZE = 1024  # actual imported albedo budget
MAPS = ("albedo", "normal", "orm", "emissive")
REGIONS = {}
FONT = Path("game/ui/fonts")
R = random.Random(5190)


def rgb(hexcode):
    return tuple(bytes.fromhex(hexcode))


def scale(c, value):
    return tuple(max(0, min(255, round(x * value))) for x in c)


def gradient(w, h, stops):
    channels = [
        np.interp(np.arange(h), [y for y, c in stops], [rgb(c)[i] for y, c in stops]) for i in range(3)
    ]
    return Image.fromarray(np.repeat(np.stack(channels, axis=1)[:, None, :], w, axis=1).astype("uint8"))


def label(im, words, rect, color="fff2cb", serif=False):
    f = ImageFont.truetype(FONT / ("fraunces/Fraunces.ttf" if serif else "sourcesans3/SourceSans3.ttf"), 120)
    f.set_variation_by_axes([70, 800, 55, 1] if serif else [750])
    x, y, w, h = rect
    a, b, c, d = f.getbbox(words)
    mask = Image.new("L", (c - a, d - b))
    ImageDraw.Draw(mask).text((-a, -b), words, font=f, fill=255)
    im.paste(rgb(color), (x, y, x + w, y + h), mask.resize((w, h), Image.Resampling.LANCZOS))


def bond(paving):
    # A double course of stretchers and a fine lip of sun on the fired face.
    w, h = 480, 352
    bw, bh = (80, 44) if paving else (30, 11)
    im = Image.new("RGB", (w, h), rgb("897464" if paving else "ac8270"))
    depth = Image.new("L", im.size)
    d, relief = ImageDraw.Draw(im), ImageDraw.Draw(depth)
    r = random.Random(275)
    for y in range(0, h, bh):
        for x in range(-bw + (y // bh % 2) * bw // 2, w, bw):
            v = r.gauss(1, 0.045 if paving else 0.078)
            col = scale(
                rgb(
                    r.choice(["caba9d", "d3c3aa", "c8b49d"])
                    if paving
                    else r.choice(["ae5035", "ad4d35", "a94936", "b6583d", "a74a39"])
                ),
                v,
            )
            box = (x + 1, y + 1, x + bw - 1, y + bh - 1)
            d.rectangle(box, col)
            d.line((x + 1, y + 1, x + bw - 2, y + 1), scale(col, 1.13))
            d.line((x + 1, y + bh - 1, x + bw - 1, y + bh - 1), scale(col, 0.85))
            relief.rectangle(box, 159)
    return im, depth


def glazing(high):
    # Two continuous painted panoramas, wrapped over multiple real bays. Keep
    # reflections cool during the day. Only the interior emits after sunset.
    w, h = 736, 224 if high else 96
    im = gradient(
        w,
        h,
        [(0, "456478"), (18, "95bec8"), (70, "7094a6"), (130, "496578"), (174, "35414e"), (223, "75564b")]
        if high
        else [(0, "2a3544"), (22, "76584a"), (54, "967560"), (78, "51413d"), (95, "373238")],
    )
    em = gradient(
        w,
        h,
        [(0, "301c24"), (25, "774635"), (90, "52322b"), (134, "22121b"), (212, "845238")]
        if high
        else [(0, "673223"), (26, "cf8a50"), (50, "ac6340"), (79, "63351d"), (95, "33171a")],
    )
    r = random.Random(h)
    for img, night in ((im, False), (em, True)):
        d = ImageDraw.Draw(img, "RGBA")
        for x in range(0, w, 92):
            d.rectangle((x + 9, 0, x + 16, h), (18, 28, 46, 75))
            d.rectangle((x + 17, 0, x + 18, h), (255, 234, 192, 48))
            if high:
                for j in range(4):
                    d.line((x + j * 23, 97, x + j * 23, 118), (23, 25, 33, 160), 2)
                d.line((x, 97, x + 92, 97), (251, 215, 144, 112), 2)
                d.rectangle((x, 116, x + 92, 128), (31, 28, 35, 160))
                d.line((x, 126, x + 92, 126), (249, 167, 79, 150 if night else 60), 2)
            else:
                for i in range(5):
                    d.line((x + 49 + i * 7, 5, x + 49 + i * 7, 76), (35, 20, 24, 76), 3)
                d.rectangle((x + 24, 66, x + 92, 90), (33, 19, 26, 117))
            # Landing, curtains and little pools of light behind the glass.
            bay = x // 92
            if bay in (1, 2, 5):
                for a in range(0, 92, 8):
                    d.rectangle((x + a, h - 77, x + a + 4, h - 8), (201, 108, 46, 52 if night else 26))
                d.rectangle((x + 35, h - 49, x + 88, h - 12), (41, 25, 32, 92))
            if bay in (6, 7):
                for a in range(0, 92, 8):
                    t = h - 63 + ((bay - 6) * 92 + a) * 0.26
                    d.rectangle((x + a, t, x + a + 8, h - 4), (28, 22, 31, 106))
                    d.line((x + a, t, x + a + 8, t), (255, 215, 127, 125), 2)
                    d.line((x + a, t - 26, x + a, t), (41, 29, 26, 160))
                d.line((x, h - 89 + (bay - 6) * 24, x + 92, h - 89 + (bay - 5) * 24), (255, 198, 108, 148), 2)
            d.rectangle((x, 0, x + 91, h), (16, 35, 55, [76, 5, 16, 53, 11, 24, 57, 72][bay]))
            bulbs = ([0, 3, 0, 1, 0, 2, 0, 0] if high else [1, 0, 2, 0, 0, 1, 0, 0])[bay]
            for n in range(bulbs):
                i = n - (bulbs - 1) * 0.5
                px, py = (
                    x + 47 + i * 17,
                    (156 if high else 22) + [0, 0, 9, 7, 3, 4, 0, 0][bay] + (5 if i == 0 else -5),
                )
                d.line((px, 128 if high else 0, px, py), (41, 33, 29, 155), 1)
                d.ellipse((px - 10, py - 9, px + 10, py + 9), (255, 184, 93, 34))
                d.ellipse((px - 5, py - 5, px + 5, py + 5), (255, 221, 155, 215 if night else 136))
        d.line((0, h - 9, w, h - 9), (255, 196, 110, 93), 2)
    d = ImageDraw.Draw(im, "RGBA")
    # Loose tree silhouettes in the reflection above the bronze kick rail.
    for i in range(185):
        x = r.randrange(w)
        y = h - (h * (0.13 + 0.115 * cos(4 * pi * x / w) + 0.08 * sin(10 * pi * x / w)) + r.randint(-9, 7))
        d.ellipse((x - 14, y - 11, x + 14, y + 29), (25, 62, 68, 60 if high else 39))
    # Reflection of the opposite facade and sky across the upper sash.
    if not high:
        for x in range(0, w, 23):
            d.rectangle((x, 10, x + 17, 43), (91, 152, 174, 45))
            d.rectangle((x, 26, x + 17, 28), (23, 34, 55, 28))
        d.line((0, 44, w, 44), (222, 224, 204, 61), 2)
    for x in range(-100, w, 133):
        for off, ww in [(0, 5), (11, 29), (55, 2)]:
            a = x + off
            d.polygon(
                [(a, 0), (a + ww, 0), (a + ww - h * 0.55, h), (a - h * 0.55, h)],
                (215, 245, 250, 25 if high else 13),
            )
    return im, em


def playbill(kind):
    # Original screen prints: river and keys, upright bass, matinee notes.
    red, ink, sun, mint, paper = "cf4933", "152f40", "f3aa3e", "62b8ab", "ffe5b4"
    wide = kind == "jazz"
    im = Image.new("RGB", (512, 128) if wide else (224, 160), rgb(ink))
    d = ImageDraw.Draw(im)
    if wide:
        d.ellipse((371, 8, 496, 133), rgb(sun))
        d.ellipse((385, 21, 482, 118), rgb(red))
        for i in range(4):
            d.line(
                [(x, round(103 + 9 * sin(x * 0.036) + i * 7)) for x in range(512)],
                rgb(mint if i % 2 == 0 else ink),
                5,
            )
        for i in range(9):
            x = 364 + i * 15
            y = 53 + round(8 * sin(i * 0.8))
            d.rectangle((x, y, x + 12, y + 45), rgb(paper))
            if i % 7 in (0, 1, 3, 4, 5):
                d.rectangle((x + 9, y, x + 16, y + 24), rgb(ink))
        label(im, "ON THE REEDY", (26, 12, 165, 14), sun)
        label(im, "River Jazz", (21, 32, 328, 57), paper, True)
    else:
        im = Image.new("RGB", (112, 224), rgb(red if kind == "bass" else mint))
        d = ImageDraw.Draw(im)
        d.ellipse((6, 8, 106, 108), rgb(sun if kind == "bass" else paper))
        if kind == "bass":
            d.ellipse((20, 80, 85, 158), rgb(ink))
            d.ellipse((25, 53, 77, 107), rgb(ink))
            d.line((50, 29, 50, 127), rgb(ink), 13)
            for x in [47, 50, 53]:
                d.line((x, 31, x, 133), rgb(sun))
            d.line((37, 111, 64, 111), rgb(paper), 3)
            d.ellipse((42, 16, 58, 34), rgb(ink))
            label(im, "STRINGS", (7, 170, 98, 19), paper)
            label(im, "IN THE HALL", (12, 196, 88, 9), paper)
        else:
            for i in range(5):
                d.line([(x, round(120 + 9 * sin(x * 0.058) + i * 5)) for x in range(112)], rgb(ink), 2)
            for x, y in [(22, 85), (78, 68)]:
                d.ellipse((x - 12, y, x + 10, y + 17), rgb(ink))
                d.line((x + 8, y + 7, x + 8, y - 43), rgb(ink), 5)
            d.line((30, 42, 86, 25), rgb(ink), 11)
            label(im, "MATINÉE", (6, 169, 100, 20), ink, True)
            label(im, "SUNDAY", (18, 195, 76, 10), ink)
    return im


def atlas():
    base = Image.new("RGB", (SIZE, SIZE))
    em = Image.new("RGB", base.size)
    height = Image.new("L", base.size)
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

    for i, name in enumerate(("brick", "pavers")):
        im, relief = bond(i)
        patch(name, 16 + i * 512, 16, im, rough=221, relief=relief)
    for high in (True, False):
        patch("sky" if high else "foyer", 16, 400 if high else 656, *glazing(high), rough=102, metal=24)
    for k, xy in (("jazz", (16, 784)), ("bass", (560, 784)), ("notes", (704, 784))):
        im = playbill(k)
        patch(k, *xy, im, im.point(lambda v: v * 0.44))
    for k, y, words in (
        ("hall", 400, "CONCERT HALL"),
        ("tickets", 480, "BOX OFFICE"),
        ("stage", 560, "STAGE DOOR"),
    ):
        im = Image.new("RGB", (224, 48), rgb("21313a"))
        label(im, words, (11, 10, 202, 28))
        patch(k, 784, y, im, im.point(lambda v: v * 0.85))
    for k, y, c, rough in [("stone", 640, "eee5d5", 210), ("wood", 704, "ce8953", 158)]:
        im = Image.new("RGB", (224, 32), rgb(c))
        if k == "wood":
            r = random.Random(29)
            for i in range(70):
                x, y0 = r.randrange(224), r.randrange(32)
                ImageDraw.Draw(im).line((x, y0, x + 47, y0), scale(rgb(c), r.uniform(0.83, 1.12)))
        patch(k, 784, y, im, rough=rough)
    for i, (k, c, e, rough, metal) in enumerate(
        [
            ("matte", "ffffff", "000000", 196, 0),
            ("metal", "ffffff", "000000", 136, 90),
            ("lamp", "fff5cc", "ffe4a6", 117, 0),
            ("lit", "f4b469", "db8942", 120, 0),
        ]
    ):
        patch(
            k,
            848,
            784 + i * 64,
            Image.new("RGB", (160, 32), rgb(c)),
            Image.new("RGB", (160, 32), rgb(e)),
            rough,
            metal,
        )
    im = Image.new("RGB", (512, 64), rgb("21313a"))
    label(im, "C O N C E R T   H A L L", (15, 11, 482, 42))
    patch("canopy", 16, 944, im, im.point(lambda v: v * 0.92))
    # Dry paper tooth and faint clouds of colour in the clay and limestone.
    rng = np.random.default_rng(21)
    grain = rng.normal(0, 3, (SIZE, SIZE))
    for n in (72, 247):
        grain += np.array(
            Image.fromarray(rng.normal(0, 2.8, (n, n)).astype("f")).resize(
                base.size, Image.Resampling.BICUBIC
            )
        )
    base = Image.fromarray(np.clip(np.asarray(base) + grain[:, :, None], 0, 255).astype("uint8"))
    dy, dx = np.gradient(np.array(height.filter(ImageFilter.GaussianBlur(1.4)), float))
    normals = Image.fromarray(
        np.clip(
            np.stack([128 - dx * 1.8, 128 + dy * 1.8, 255 - (dx * dx + dy * dy) * 0.012], axis=-1), 0, 255
        ).astype("uint8")
    )
    return base, normals, orm, em


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def unit(v):
    n = math.hypot(*v)
    return tuple(x / n for x in v)


WHITE = "ffffff"
BLACK = "263139"
BRONZE = "4b4140"
STEEL = "587078"
GOLD = "eca95e"
LIME = "stone"


class Mesh:
    def __init__(self):
        self.points = []
        self.uv = []
        self.colors = []
        self.index = []

    def face(self, pts, material, uv=(0, 0, 1, 1), shade=1):
        # Face order: lower left, lower right, upper right, upper left.
        i = len(self.points)
        self.index.extend((i, i + 1, i + 2))
        if len(pts) == 4:
            self.index.extend((i, i + 2, i + 3))
        self.points.extend(pts)
        name, color = (
            material
            if isinstance(material, tuple)
            else (material, WHITE)
            if material in REGIONS
            else ("matte", material)
        )
        x, y, w, h = REGIONS[name]
        if name in ("matte", "lamp", "lit", "metal"):
            uv = (0.3, 0.25, 0.7, 0.75)
        u, v, U, V = uv
        for a, b in [(u, V), (U, V), (U, v), (u, v)][: len(pts)]:
            self.uv.append(((x + a * w) / SIZE, (y + b * h) / SIZE))
        tint = rgb(color)
        if isinstance(shade, (int, float)):
            shade = [shade] * 4
        for f in shade[: len(pts)]:
            self.colors.append([int(255 * (c / 255) ** 2.2 * f + 0.5) for c in tint] + [255])

    def arrays(self):
        # Flat hard edges. Generate tangent frames once per face, including
        # rods and the triangular fan caps, before Godot simplifies the mesh.
        p = np.array(self.points, dtype="<f4")
        idx = np.array(self.index).reshape(-1, 3)
        tri = p[idx]
        x = tri[:, 1] - tri[:, 0]
        y = tri[:, 2] - tri[:, 0]
        n = np.cross(x, y)
        # The paving uses a world-aligned stone bond even across clipped
        # triangles. Its tangent follows U, not an arbitrary polygon edge.
        uv = np.array(self.uv)[idx]
        du = uv[:, 1] - uv[:, 0]
        dv = uv[:, 2] - uv[:, 0]
        x = y * du[:, 1, None] - x * dv[:, 1, None]
        tangents = np.empty((len(p), 4), "<f4")
        normals = np.empty_like(p)
        for j in range(3):
            normals[idx[:, j]] = n / np.linalg.norm(n, axis=1)[:, None]
            tangents[idx[:, j], :3] = x / np.linalg.norm(x, axis=1)[:, None]
        tangents[:, 3] = -1
        return {
            "POSITION": p,
            "NORMAL": normals,
            "TEXCOORD_0": np.array(self.uv, "<f4"),
            "COLOR_0": np.array(self.colors, "u1"),
            "TANGENT": tangents,
        }


M = Mesh()


class Wall:
    """A right-handed frame on a facade. u runs right, depth faces the street."""

    def __init__(self, x, z, ux=1, uz=0):
        self.x, self.z, self.ux, self.uz = x, z, ux, uz

    def pt(self, u, y, d):
        return (self.x + self.ux * u - self.uz * d, y, self.z + self.uz * u + self.ux * d)

    def panel(self, u, y, d, w, h, m, uv=(0, 0, 1, 1), shade=1):
        M.face(
            [
                self.pt(u + i * w, y + j * h, d)
                for i, j in [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
            ],
            m,
            uv,
            shade,
        )

    def box(self, u, y, d, w, h, t, m, back=True):
        a, b, c, e, f, g, l, k = [
            self.pt(u + i * w, y + j * h, d + z * t)
            for z in [0.5, -0.5]
            for i, j in [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
        ]
        M.face((a, b, c, e), m)
        if back:
            M.face((g, f, k, l), m)
        M.face((f, a, e, k), m, shade=0.86)
        M.face((b, g, l, c), m, shade=0.86)
        M.face((e, c, l, k), m)
        M.face((f, g, b, a), m, shade=0.72)

    def frame(self, u, y, d, w, h, b, t, m):
        for sign in [-1, 1]:
            self.box(u + sign * (w - b) * 0.5, y, d, b, h, t, m, False)
            self.box(u, y + sign * (h - b) * 0.5, d, w - 2 * b, b, t, m, False)

    def rod(self, start, end, r, m, n=8, caps=False, r2=None):
        a = self.pt(*start)
        b = self.pt(*end)
        axis = unit(sub(b, a))
        x = unit(cross(axis, (1, 0, 0) if abs(axis[0]) < 0.8 else (0, 1, 0)))
        y = cross(axis, x)

        def circle(center, radius):
            return [
                tuple(
                    center[j] + radius * (cos(i * tau / n) * x[j] + sin(i * tau / n) * y[j]) for j in range(3)
                )
                for i in range(n)
            ]

        bot, top = circle(a, r), circle(b, r if r2 is None else r2)
        for i in range(n):
            M.face((bot[i - 1], bot[i], top[i], top[i - 1]), m)
            if caps:
                M.face((bot[i], bot[i - 1], a), m)
                M.face((top[i - 1], top[i], b), m)

    def brick(self, u, y, d, w, h, tint=WHITE):
        cols, rows = max(1, round(w / 5)), max(1, round(h / 4))
        for i in range(cols):
            for j in range(rows):
                self.panel(
                    u - w / 2 + (i + 0.5) * w / cols,
                    y - h / 2 + (j + 0.5) * h / rows,
                    d,
                    w / cols,
                    h / rows,
                    ("brick", tint),
                    (0, 0, min(1, w / cols / 4.7), min(1, h / rows / 3.65)),
                )


WORLD = Wall(0, 0)
MAIN = Wall(0, -18, -1)
RIVER = Wall(-25.5, -2, 0, 1)
BACK = Wall(0, 25.5)


def ring(i):
    a = -pi + i * tau / 96
    return (24 * sin(a), 1 - 17 * cos(a))


def ellipse():
    # Concert drum. Bring the limestone band around both flanks of the fly
    # tower. The rear half of the drum disappears into the brick stage house.
    for i in range(96):
        x, z = ring(i)
        X, Z = ring(i + 1)
        width = hypot(X - x, Z - z)
        wall = Wall((x + X) / 2, (z + Z) / 2, (x - X) / width, (z - Z) / width)
        if z > 0 and abs(x) < 20.5 and abs(X) < 20.5:
            continue
        for j in range(4):
            wall.panel(
                0, 9.6 + (j + 0.5) * 3.375, 0, width, 3.375, "brick", ((i % 3) / 3, 0, (i % 3 + 1) / 3, 1)
            )
        for y, h, depth, mat in [
            (12.05, 0.13, 0.084, "7b3d31"),
            (15.03, 0.115, 0.09, "79392b"),
            (18.35, 0.21, 0.14, "713c30"),
            (18.52, 0.075, 0.16, "c88160"),
            (22.33, 0.15, 0.12, "774033"),
            (22.99, 0.22, 0.2, BRONZE),
        ]:
            wall.box(0, y, depth * 0.43, width + 0.03, h, depth, mat, False)
        if i % 3 == 1 and (z < 0 or abs(x) > 21.75):
            inset(wall, 0)
        M.face(((X, 23.06, Z), (x, 23.06, z), (0, 23.06, 1)), "635c58")
    # A stepped brick shoulder above the entrance, with deeply set clerestory lights.
    w = Wall(0, -16.52, -1)
    w.brick(0, 11.76, 0, 34, 4.18)
    for s in [-1, 1]:
        Wall(-17 * s, -12.62, 0, s).brick(0, 11.76, 0, 7.8, 4.18)
    w.box(0, 13.86, -3.68, 34.35, 0.15, 7.95, BRONZE)
    w.box(0, 13.72, 0.055, 34, 0.12, 0.2, "c5805a")
    for i in range(-7, 8):
        u = 2.12 * i
        w.box(u, 11.65, 0.055, 1.42, 1.91, 0.13, "6c3528", False)
        w.panel(u, 11.56, 0.123, 1.18, 1.61, "foyer", (0.375, 0, 0.465, 1), 0.55)
        w.frame(u, 11.56, 0.158, 1.3, 1.78, 0.095, 0.12, BRONZE)
        w.box(u, 11.56, 0.21, 0.063, 1.62, 0.11, BLACK)
        w.box(u, 12.52, 0.14, 1.52, 0.24, 0.27, "984631", False)


def inset(wall, u):
    wall.box(u, 20.32, 0.055, 2.04, 2.12, 0.14, "70392f", False)
    wall.box(u, 20.36, 0.12, 1.89, 1.97, 0.14, ("stone", "cfa983"), False)
    wall.box(u, 20.36, 0.18, 1.75, 1.82, 0.085, ("stone", "ffe1b8"), False)
    wall.box(u, 19.37, 0.13, 1.99, 0.115, 0.37, ("stone", "d4b197"), False)


def framed_art(w, u, y, d, width, height, art):
    w.box(u, y, d, width + 0.18, height + 0.18, 0.16, BLACK, False)
    w.frame(u, y, d + 0.11, width + 0.11, height + 0.11, 0.064, 0.105, ("metal", GOLD))
    w.panel(u, y, d + 0.09, width, height, art)


def doors(w, u, y, d, count, width):
    # Pairs of glazed doors, toe plates, rails, real standoff pull handles.
    panel = width / count
    for i in range(count):
        x = u - width / 2 + panel * (i + 0.5)
        w.panel(x, y + 1.25, d, panel, 2.5, "foyer", (i / 8, 0.01, (i + 1) / 8, 1))
        w.frame(x, y + 1.25, d + 0.053, panel, 2.5, 0.094, 0.113, ("metal", BRONZE))
        w.box(x, y + 0.165, d + 0.083, panel - 0.18, 0.18, 0.072, ("metal", STEEL), False)
        w.box(x, y + 0.99, d + 0.084, panel - 0.18, 0.068, 0.054, ("metal", BRONZE), False)
        a = x + (0.5 * panel - 0.19) * (1 if i % 2 == 0 else -1)
        w.rod((a, y + 0.78, d + 0.24), (a, y + 1.63, d + 0.24), 0.029, ("metal", GOLD), 10, True)
        for h in [0.84, 1.57]:
            w.rod((a, y + h, d + 0.04), (a, y + h, d + 0.24), 0.028, ("metal", GOLD))
    w.box(u, y + 2.55, d + 0.035, width + 0.17, 0.12, 0.17, BLACK)


def curtain(w, width, bays, transom, river=False):
    # Spaced structural fins with secondary pressure caps. Wide, quiet panels
    # keep the reflected skyline legible at bicycle speed.
    pitch = width / bays
    for i in range(bays):
        u = -width / 2 + (i + 0.5) * pitch
        v = (i % 8) / 8
        shade = R.uniform(0.82, 1)
        w.panel(u, transom / 2, 0, pitch, transom, "foyer", (v, 0, v + 1 / 8, 1), shade)
        w.panel(u, (9.55 + transom) / 2, 0, pitch, 9.55 - transom, "sky", (v, 0, v + 1 / 8, 1), shade)
    for i in range(bays + 1):
        u = -width / 2 + i * pitch
        w.box(u, 4.79, 0.051, 0.10, 9.58, 0.15, BLACK, False)
        if i % 2 == 0:
            w.box(u, (transom + 9.56) / 2, 0.182, 0.135, 9.56 - transom, 0.31, ("metal", "7f9598"), False)
            w.box(u, (transom + 9.56) / 2, 0.342, 0.064, 9.56 - transom, 0.035, ("metal", "d3cabb"), False)
    for y in (transom - 0.55, transom, transom + (9.55 - transom) * 0.51, 8.99):
        w.box(0, y, 0.04, width, 0.079, 0.115, BLACK, False)
    for y, h, d, t, m in [
        (9.57, 0.18, 0.31, 1.13, BLACK),
        (9.69, 0.115, 0.32, 1.2, LIME),
        (transom, 0.17, 0.32, 1.02, BRONZE),
        (transom + 0.12, 0.085, 0.4, 1.01, LIME),
        (0.22, 0.44, 0.04, 0.25, ("stone", "c4ac95")),
    ]:
        w.box(0, y, d, width + 0.05, h, t, m)
    if river:
        for j in range(-7, 8):
            u = j * 2
            w.box(u, 9.46, 0.9, 0.12, 0.13, 2.16, STEEL)
            w.rod((u, 8.36, 0.14), (u, 9.42, 1.84), 0.035, ("metal", "c5b6a1"))
            w.box(u, transom - 0.15, 0.74, 0.115, 0.14, 1.93, BLACK)
            if j % 2 == 0:
                w.rod((u, transom - 0.25, 1.35), (u, transom - 0.19, 1.35), 0.116, "lamp", 10, True)
        for i in range(5):
            w.box(0, 9.56, 0.98 + 0.23 * i, 29, 0.076, 0.154, LIME)
        w.box(0, transom, 0.98, 29, 0.11, 1.69, "wood")
        w.box(0, transom, 1.89, 29, 0.18, 0.15, STEEL)
        w.box(0, transom + 0.13, 1.89, 29, 0.082, 0.16, LIME)


def lobby():
    WORLD.box(0, 9.59, -2, 51.16, 0.18, 32.19, "655e59")
    curtain(MAIN, 51, 26, 4.19)
    curtain(RIVER, 32, 16, 3.27, True)
    curtain(Wall(25.5, -2, 0, -1), 32, 16, 4.75)
    for sign in (-1, 1):
        curtain(Wall(23.25 * sign, 14), 4.5, 2, 3.27)
        MAIN.box(25.51 * sign, 4.89, 0.09, 0.54, 9.78, 0.96, LIME)
    # River entrance below the louvres, and a pair of show cases on the walk.
    for u in (-9, 9):
        doors(RIVER, u, 0.038, 0.21, 2, 2.23)
    for u, art in [(-3, "bass"), (3, "notes")]:
        framed_art(RIVER, u, 1.65, 0.20, 1.04, 2.08, art)
    RIVER.box(0, 0.61, 0.27, 3.74, 1.2, 0.46, ("stone", "ccb49e"))
    RIVER.box(0, 1.24, 0.32, 3.86, 0.12, 0.58, LIME)
    # Ticket counter with two brass grilles and pass-through trays.
    for u in (-0.98, 0.98):
        RIVER.panel(u, 1.85, 0.18, 1.65, 1.13, "foyer", (0.27, 0.20, 0.37, 0.88))
        RIVER.frame(u, 1.84, 0.235, 1.73, 1.23, 0.084, 0.18, ("metal", BRONZE))
        RIVER.box(u, 1.307, 0.45, 0.42, 0.04, 0.32, ("metal", GOLD))
        RIVER.rod((u, 1.835, 0.19), (u, 1.835, 0.235), 0.121, ("metal", GOLD), 12, True)
        for j in (-1, 0, 1):
            RIVER.box(u, 1.835 + 0.043 * j, 0.24, 0.115, 0.017, 0.017, BRONZE)
    RIVER.panel(0, 2.67, 0.26, 3.74, 0.72, "tickets")
    RIVER.frame(0, 2.67, 0.28, 3.87, 0.84, 0.08, 0.14, BRONZE)
    w = MAIN
    # The stone portal sits on the entrance marker, offset along Main.
    for x in (6.29, 12.71):
        w.box(x, 5.62, 0.56, 0.58, 11.24, 1.28, LIME)
        w.box(x, 5.62, 1.205, 0.35, 11.24, 0.065, ("stone", "e7d3b2"), False)
        for i in range(1, 9):
            w.box(x, 1.24 * i, 1.223, 0.59, 0.022, 0.048, "b49c84", False)
    w.box(9.5, 11.21, -0.09, 7.02, 0.35, 2.62, LIME)
    w.box(9.5, 11.4, 0.76, 7.43, 0.16, 4.46, STEEL)
    for i in range(19):
        w.box(6.7 + i * 0.31, 11.115, 1.95, 0.084, 0.135, 1.9, ("metal", "aeafa6"))
    w.panel(9.5, 7.68, 0.39, 5.92, 6.9, "sky", (0.125, 0, 0.5, 1))
    for x in (8.04, 9.5, 10.96):
        w.box(x, 7.68, 0.46, 0.109, 6.9, 0.205, BLACK, False)
    w.box(9.5, 9.64, 0.49, 5.87, 0.12, 0.21, BLACK)
    w.box(9.5, 1.87, 0.22, 5.97, 3.74, 0.31, BLACK)
    doors(w, 9.5, 0.87, 0.45, 6, 5.72)
    w.panel(9.5, 3.87, 0.476, 5.89, 0.75, "foyer", (0, 0, 0.375, 0.24))
    # Cable hung canopy. Downlight cups follow the existing pool markers.
    w.box(9.5, 4.23, 2.31, 13.1, 0.19, 4.58, ("metal", STEEL))
    w.box(9.5, 4.119, 2.31, 12.92, 0.065, 4.405, "wood")
    for i in range(14):
        w.box(9.5, 4.08, 0.38 + i * 0.282, 12.92, 0.024, 0.023, "905636")
    for i in range(11):
        x = 3.2 + i * 1.26
        w.box(x, 4.35, 2.29, 0.124, 0.145, 4.36, BLACK)
        if i % 2 == 0:
            w.rod((x, 6.53, 0.14), (x, 4.41, 4.24), 0.038, ("metal", "b9ad9d"))
            w.box(x, 6.54, 0.15, 0.215, 0.25, 0.32, BRONZE)
    for x in (4, 7.5, 9.5, 11, 14.5):
        w.rod((x, 4.04, 2.4), (x, 4.10, 2.4), 0.163, BLACK, 12, True)
        w.rod((x, 4.022, 2.4), (x, 4.05, 2.4), 0.121, "lamp", 12, True)
    w.box(9.5, 4.25, 4.59, 13.27, 0.61, 0.29, "343a3e")
    w.box(9.5, 4.58, 4.61, 13.39, 0.09, 0.39, ("metal", GOLD))
    w.box(9.5, 3.945, 4.61, 13.37, 0.068, 0.38, ("metal", GOLD))
    w.panel(9.5, 4.26, 4.758, 6.65, 0.57, "canopy")
    for s in (-1, 1):
        for j in range(8):
            x = 9.5 + s * (3.54 + 0.38 * j)
            w.rod((x, 4.26, 4.72), (x, 4.26, 4.802), 0.061, "lamp", 8, True)
    # The actual hall has a low, long season banner on the lobby return.
    framed_art(w, -3.54, 3.01, 0.29, 7.7, 1.93, "jazz")
    for u, art in [(2.72, "bass"), (16.68, "notes")]:
        framed_art(w, u, 2.56, 0.22, 1.15, 2.3, art)
    for x in (-21.55, -13.75, 21.55):
        w.box(x, 2.05, 0.17, 0.4, 4.1, 0.55, LIME)
    for i in range(2):
        framed_art(w, -17.64 + i * 5.87, 6.42, 0.415, 1.62, 3.24, ("bass", "notes")[i])


def sconce(w, u, h, d):
    w.box(u, h, d, 0.22, 0.83, 0.27, BLACK)
    w.rod((u, h - 0.29, d + 0.19), (u, h + 0.29, d + 0.19), 0.135, "lamp", 10, True)
    for i in (-1, 1):
        w.rod((u, h + i * 0.29, d + 0.19), (u, h + i * 0.38, d + 0.19), 0.17, ("metal", BRONZE), 10, True)


def stage():
    for w, width, bays in [
        (BACK, 42, 8),
        (Wall(0, -1.5, -1), 42, 8),
        (Wall(-21, 12, 0, 1), 27, 5),
        (Wall(21, 12, 0, -1), 27, 5),
    ]:
        w.brick(0, 13, 0, width, 26)
        for y, h, t, m in [
            (25.91, 0.18, 0.23, BRONZE),
            (25.59, 0.19, 0.13, "833e30"),
            (22.34, 0.15, 0.13, "73392b"),
            (18.52, 0.075, 0.16, "c88160"),
            (18.35, 0.21, 0.14, "713c30"),
            (15.03, 0.115, 0.09, "79392b"),
            (12.05, 0.13, 0.084, "7b3d31"),
            (9.34, 0.23, 0.26, "6e3026"),
            (9.58, 0.09, 0.32, "c0855b"),
        ]:
            w.box(0, y, t * 0.42, width + t * 0.8, h, t, m, False)
        for j in range(bays):
            u = ((j + 0.5) / bays - 0.5) * width
            if w is BACK or w.ux == 0 and u * w.uz > 0:
                inset(w, u)
            elif w.ux == 0 and j == 2:
                inset(w, 0.26 * w.uz)
            for i in (-1, 1):
                w.box(u + i * 1.92, 24.01, 0.03, 0.145, 2.57, 0.14, "934531", False)
            w.box(u, 25.26, 0.06, 4.02, 0.135, 0.14, "99462f", False)
    # Service door, paneled loading bays, paired stairs-facing portals. Keep
    # the upper brick fields broad, as seen from the opposite river bank.
    for w, bays in [
        (BACK, range(-3, 4)),
        (Wall(-21, 19.75, 0, 1), range(-1, 2, 2)),
        (Wall(21, 19.75, 0, -1), range(-1, 2, 2)),
    ]:
        for i in bays:
            u = i * (5.66 if w is BACK else 2.66)
            if i == 0:
                doors(w, 0, 0.035, 0.29, 4, 4.16)
                w.box(0, 3.22, 0.95, 5.62, 0.25, 2.16, BRONZE)
                w.box(0, 3.38, 0.96, 5.8, 0.085, 2.29, LIME)
                w.panel(0, 2.885, 0.37, 3.15, 0.48, "stage")
                for x in (-1.63, 1.63):
                    w.rod((x, 3.065, 1.53), (x, 3.112, 1.53), 0.152, "lamp", 10, True)
                    w.rod((x, 4.5, 0.096), (x, 3.47, 1.91), 0.038, STEEL)
            elif w is BACK and abs(i) == 1:
                framed_art(w, u, 2.77, 0.17, 1.98, 3.96, "notes" if i < 0 else "bass")
            else:
                w.box(u, 2.58, 0.033, 4.07, 5.16, 0.13, "793727", False)
                w.panel(u, 2.41, 0.126, 3.71, 4.68, BRONZE)
                w.frame(u, 2.42, 0.19, 3.83, 4.76, 0.14, 0.3, BRONZE)
                for k in range(18):
                    w.box(u, 0.18 + k * 0.251, 0.156, 3.56, 0.229, 0.1, ("metal", "81908d"), False)
                w.box(u, 5.07, 0.25, 4.36, 0.22, 0.53, ("stone", "c99776"), False)
            w.box(u, 7.12, 0.086, 3.52, 1.68, 0.23, "723529", False)
            w.frame(u, 7.12, 0.26, 3.28, 1.45, 0.12, 0.23, BRONZE)
            w.panel(u, 7.12, 0.21, 3.13, 1.27, "foyer", ((i % 3) * 0.25, 0.1, (i % 3 + 1) * 0.25, 0.94))
            for v in (-0.78, 0, 0.78):
                w.box(u + v, 7.12, 0.295, 0.089, 1.34, 0.18, BLACK)
            w.box(u, 6.36, 0.28, 3.64, 0.138, 0.65, ("stone", "e5c396"))
        for i in range(-4, 4) if w is BACK else range(-1, 2):
            u = (i + 0.5) * 5.66 if w is BACK else i * 5.29
            w.box(u, 4.58, 0.14, 0.59, 9.16, 0.37, "994432", False)
            w.brick(u, 4.58, 0.34, 0.57, 9.16, "efcbb6")
            w.box(u, 9.11, 0.16, 0.82, 0.25, 0.5, ("stone", "c5987d"))
            sconce(w, u, 3.6, 0.45)
    WORLD.box(0, 25.95, 12, 42.12, 0.1, 27.12, "615b57")
    for x in (-20.94, 20.94):
        BACK.rod((x, 0.06, 0.12), (x, 25.94, 0.12), 0.105, ("metal", BRONZE))
    for x in (-12, 12):
        for z in (6, 19):
            WORLD.box(x, 26.19, z, 5.11, 0.38, 3.04, BLACK)
            WORLD.box(x, 26.87, z, 4.8, 1.21, 2.74, ("metal", "918f84"))
            for i in (-1, 1):
                w = Wall(x, z + i * 1.4, i)
                for h in range(6):
                    w.box(0, 26.47 + 0.167 * h, 0, 4.42, 0.102, 0.11, STEEL, False)
                a = x + i * 1.16
                WORLD.rod((a, 27.47, z), (a, 27.614, z), 1.015, BRONZE, 24, True)
                WORLD.rod((a, 27.47, z), (a, 27.61, z), 1.021, BLACK, 24)
                for k in range(-4, 5):
                    WORLD.box(
                        a, 27.6595, z + k * 0.207, 1.95 * sqrt(1 - (k * 0.207) ** 2), 0.065, 0.046, STEEL
                    )


class Grade:
    """Project the apron directly onto Terrain3D's NW–SE triangulation.

    Clip each source triangle at y=0 (the original walkable slab) and at
    local stone borders. No bilinear resampling or extra collision skin.
    """

    def __init__(self):
        path = Path("game/data")
        raw = (path / "performance/terrain_startup.bin").read_bytes()
        try:
            from compression import zstd

            data = zstd.decompress(raw)
        except ImportError:
            import subprocess

            data = subprocess.run(["zstd", "-dc"], input=raw, stdout=subprocess.PIPE, check=True).stdout
        info = json.loads((path / "heightmap_4m.json").read_text())
        self.heights = np.frombuffer(data, "<f2").reshape(info["rows"], info["cols"])
        self.x0, self.z0 = info["top_left_x_m"], info["top_left_z_m"]
        lm = next(row for row in json.loads((path / "landmarks.json").read_text()) if row["id"] == NAME)
        self.x, self.z = lm["x"], lm["z"]
        angle = math.radians(lm["heading_deg"])
        self.c, self.s = cos(angle), sin(angle)
        self.y = self.sample(0, 0) + 0.04  # world_builder._lm_ground_lift
        assert abs(self.y - 9.093905) < 0.003, self.y

    def sample(self, x, z):
        a = (self.x + self.c * x - self.s * z - self.x0) / 4
        b = (self.z + self.s * x + self.c * z - self.z0) / 4
        i, j = int(a), int(b)
        u, v = a - i, b - j
        (nw, ne), (sw, se) = self.heights[j : j + 2, i : i + 2].astype(float)
        return nw * (1 - max(u, v)) + ne * max(0, u - v) + sw * max(0, v - u) + se * min(u, v)

    def top(self, x, z):
        return max(0, self.sample(x, z) - self.y) + 0.023

    def node(self, i, j, u, v):
        x, z = self.x0 + 4 * i - self.x, self.z0 + 4 * j - self.z
        return (self.c * x + self.s * z, float(self.heights[j, i]) - self.y, self.c * z - self.s * x, u, v)

    @staticmethod
    def clip(poly, k, val, sign):
        out = []
        for a, b in zip(poly[-1:] + poly[:-1], poly):
            da, db = sign * (a[k] - val), sign * (b[k] - val)
            if da * db < 0:
                out.append(tuple(p + (q - p) * da / (da - db) for p, q in zip(a, b)))
            if db >= 0:
                out.append(b)
        return out

    @staticmethod
    def contact(x, z):
        # Ambient contact tint in the same opaque paving batch. The soft
        # occlusion remains visible on tiers without dynamic shadows.
        def distance(cx, cz, rx, rz):
            return max(0, abs(x - cx) - rx, abs(z - cz) - rz)

        wall = min(distance(0, -2, 25.5, 16), distance(0, 12, 21, 13.5))
        seats = distance(19 if x > 0 else -19, -24 if z > -27 else -31, 2.07, 0.3)
        bed = distance(29 if x > 0 else -29, -23.5, 2.02, 5.3)
        shade = min(1, 0.45 + wall * 0.34, 0.49 + seats * 0.67, 0.48 + bed * 0.58)
        if -16.1 < x < -3 and -22.5 < z < -18:
            shade *= 0.87
        return shade

    def slab(self):
        i0, j0 = int((self.x - self.x0) / 4), int((self.z - self.z0) / 4)
        for i in range(i0 - 14, i0 + 15):
            for j in range(j0 - 14, j0 + 15):
                a, b, c, d = [self.node(i + u, j + v, u, v) for u, v in [(0, 0), (1, 0), (1, 1), (0, 1)]]
                for tri in [[a, d, c], [a, c, b]]:
                    if all(abs(p[0]) < 20 and -17 < p[2] < 25 for p in tri):
                        continue
                    for axis, edge, side in [(0, -37, 1), (0, 37, -1), (2, -35, 1), (2, 35, -1)]:
                        tri = self.clip(tri, axis, edge, side)
                    if len(tri) < 3:
                        continue
                    # Dark stone bands frame the entrance and the side walks.
                    parts = [tri]
                    planes = [
                        (1, 0),
                        (0, -34.6),
                        (0, -34),
                        (0, -13.25),
                        (0, -12.81),
                        (0, -6.19),
                        (0, -5.75),
                        (0, 34),
                        (0, 34.6),
                        (2, -32),
                        (2, -31.45),
                        (2, 30),
                        (2, 30.55),
                    ]
                    if min(p[2] for p in tri) < -17:
                        planes.extend((2, v) for v in [-32.2, -31, -30, -25, -24.25, -23.75, -23, -19.3, -18])
                        planes.extend(
                            (0, v * s) for v in [16.1, 17.1, 21, 22, 26.2, 27, 31, 32] for s in (-1, 1)
                        )
                    planes.extend((0, v * s) for v in [25.5, 26.8, 21.1] for s in (-1, 1))
                    planes.extend([(2, 25.5), (2, 26.8)])
                    for axis, edge in planes:
                        pieces = []
                        for poly in parts:
                            if min(p[axis] for p in poly) < edge < max(p[axis] for p in poly):
                                pieces.extend(self.clip(poly, axis, edge, s) for s in (-1, 1))
                            else:
                                pieces.append(poly)
                        parts = pieces
                    for poly in parts:
                        x, _y, z, _u, _v = np.mean(poly, axis=0)
                        border = (
                            34 < abs(x) < 34.6
                            or -32 < z < -31.45
                            or 30 < z < 30.55
                            or (z < -18 and 3.31 < abs(x + 9.5) < 3.75)
                        )
                        mat = ("pavers", "ae8976" if border else WHITE)
                        for k in range(2, len(poly)):
                            pts = [poly[0], poly[k - 1], poly[k]]
                            xyz = [(x, max(y, 0) + 0.023, z) for x, y, z, u, v in pts]
                            if cross(sub(xyz[1], xyz[0]), sub(xyz[2], xyz[0]))[1] < 1e-6:
                                continue
                            M.face(xyz, mat, shade=[self.contact(x, z) for x, _, z in xyz])
                            M.uv[-3:] = [
                                ((528 + 480 * u) / SIZE, (16 + 352 * v) / SIZE) for x, y, z, u, v in pts
                            ]


def bench(grade, x, z, sign):
    w = Wall(x, z, sign)
    y = grade.top(x, z)
    print(f"Seat local {x}, {y + 0.47:.3f}, {z} faces {sign:+}Z")
    for i in range(5):
        w.box(0, y + 0.43, (i - 2) * 0.118, 4.34, 0.08, 0.105, "wood")
    for i in range(4):
        w.box(0, y + 0.60 + 0.126 * i, -0.284 - i * 0.018, 4.36, 0.11, 0.073, "wood")
    for u in [-1.88, 0, 1.88]:
        for d in [-0.2, 0.2]:
            top = grade.top(x + sign * u, z + sign * d)
            w.rod((u, top - 0.015, d), (u, y + 0.38, d), 0.049, BLACK, 10)
            w.rod((u, top - 0.015, d), (u, top + 0.045, d), 0.11, BRONZE, 10, True)
        w.box(u, y + 0.36, 0, 0.092, 0.076, 0.62, BRONZE)
        w.rod((u, y + 0.32, -0.25), (u, y + 1.03, -0.397), 0.054, BLACK, 10, True)
        w.rod((u, y + 0.39, 0.226), (u, y + 0.7, 0.226), 0.035, BLACK)
        w.rod((u, y + 0.69, -0.3), (u, y + 0.69, 0.242), 0.046, BRONZE, 10, True)
        for i in range(4):
            w.rod(
                (u, y + 0.60 + 0.126 * i, -0.255 - i * 0.018),
                (u, y + 0.60 + 0.126 * i, -0.231 - i * 0.018),
                0.017,
                ("metal", GOLD),
                6,
                True,
            )


def crown(x, y, z, r, h, color, n=7):
    # Small cut-leaf topiary crowns. Cool dark undergrowth to sunlit tips.
    phase = R.random() * tau
    rings = []
    for scale_, height in [(0.7, -0.67), (1, 0), (0.65, 0.72)]:
        ringpoints = []
        for i in range(n):
            a = phase + tau * i / n
            radius = scale_ * r * R.uniform(0.83, 1.1)
            ringpoints.append(
                (x + radius * cos(a), y + h * (height + R.uniform(-0.1, 0.1)), z - radius * sin(a))
            )
        rings.append(ringpoints)
    for i in range(n):
        for j in range(2):
            a, b = rings[j : j + 2]
            M.face(
                (a[i - 1], a[i], b[i], b[i - 1]),
                color,
                shade=[0.45, 0.45, 0.78, 0.78] if j == 0 else [0.78, 0.78, 0.96, 0.96],
            )
        M.face((rings[2][i - 1], rings[2][i], (x, y + h, z)), color)
        M.face((rings[0][i], rings[0][i - 1], (x, y - h, z)), color, shade=0.4)


def bed(grade, x, z):
    y = grade.top(x, z)
    # A coursed stone seat wall over deep footings on either side of Main.
    w = Wall(x, z)
    w.box(0, (y + 0.48) / 2, 0, 3.83, y + 0.48, 10.4, "827568")
    for side in (-1, 1):
        for j in range(3):
            for i in range(8):
                w.box(
                    1.915 * side,
                    y - 0.115 + 0.225 * j,
                    (i - 3.5) * 1.293,
                    0.12,
                    0.215,
                    1.264,
                    (LIME, R.choice(["bfa68a", "b7a188", "c9b197"])),
                )
            for i in range(3):
                w.box(
                    (i - 1) * 1.28,
                    y - 0.115 + 0.225 * j,
                    5.22 * side,
                    1.269,
                    0.215,
                    0.18,
                    (LIME, R.choice(["bfa68a", "b7a188", "c9b197"])),
                )
        w.box(1.76 * side, y + 0.525, 0, 0.61, 0.145, 10.73, LIME)
        w.box(0, y + 0.525, 5.063 * side, 2.91, 0.145, 0.604, LIME)
    w.box(0, y + 0.49, 0, 3, 0.075, 9.55, "453a30")
    for i in range(8):
        for j in (-1, 1):
            a = x + j * 0.69
            b = z + (i - 3.5) * 1.16
            crown(
                a,
                y + 0.72,
                b,
                0.84,
                R.uniform(0.43, 0.73),
                R.choice(["689239", "7f9f45", "4e783a", "98ac4b"]),
            )
            for k in range(4):
                dx, dz = R.uniform(-0.53, 0.53), R.uniform(-0.47, 0.47)
                crown(
                    a + dx,
                    y + 1.15 - 0.33 * (dx * dx + dz * dz),
                    b + dz,
                    0.154,
                    0.166,
                    R.choice(["ffc44c", "f47745", "ffdb9d", "d95c40"]),
                    5,
                )


def plaza():
    grade = Grade()
    grade.slab()
    for x in (-19, 19):
        for z, sign in [(-24, -1), (-31, 1)]:
            bench(grade, x, z, sign)
    for sign in (-1, 1):
        bed(grade, 29 * sign, -23.5)
        for z in (-17, -32):
            x = 33 * sign
            y = grade.top(x, z)
            w = Wall(x, z)
            w.rod((0, y - 0.02, 0), (0, 4.76, 0), 0.104, BLACK, 12, r2=0.072)
            w.rod((0, y - 0.02, 0), (0, y + 0.48, 0), 0.182, BRONZE, 12, True, 0.132)
            for h, r in [(y + 0.52, 0.14), (4.47, 0.115), (4.65, 0.16)]:
                w.rod((0, h - 0.05, 0), (0, h, 0), r, ("metal", GOLD), 12, True)
            w.rod((0, 4.68, 0), (0, 5.14, 0), 0.165, "lamp", 12, True, 0.262)
            w.rod((0, 5.14, 0), (0, 5.29, 0), 0.369, BLACK, 12, True, 0.119)
            for j in range(6):
                a = j * tau / 6
                w.rod(
                    (0.161 * cos(a), 4.68, 0.161 * sin(a)),
                    (0.261 * cos(a), 5.14, 0.261 * sin(a)),
                    0.019,
                    BLACK,
                    5,
                )


def terrace():
    grade = Grade()
    # Pots hug the glass outside the entrance pairs and the ticket counter.
    for x, z in [(-26.26, z) for z in (-15, -12.96, -7, -5, 1, 3, 9.1, 11.2)] + [
        (x, -19.76) for x in (-13.36, -5.64, 10.2, 19.3)
    ]:
        y = grade.top(x, z)
        for a, b, r, s, m in [
            (0, 0.09, 0.37, 0.37, BRONZE),
            (0.08, 0.67, 0.32, 0.485, ("stone", "bb8061")),
            (0.61, 0.76, 0.501, 0.53, ("stone", "d29970")),
            (0.75, 0.79, 0.455, 0.455, "54392d"),
        ]:
            WORLD.rod((x, y + a, z), (x, y + b, z), r, m, 14, True, s)
        crown(x, y + 1.01, z, 0.46, 0.58, "5b8138", 9)
        for i in range(10):
            a = i * tau / 10
            dx, dz = cos(a), sin(a)
            crown(
                x + dx * 0.36,
                y + 0.91,
                z + dz * 0.36,
                0.214,
                0.18,
                R.choice(["91a23f", "628335", "779746"]),
                6,
            )
            crown(
                x + dx * 0.41,
                y + R.uniform(1, 1.22),
                z + dz * 0.41,
                0.097,
                0.103,
                R.choice(["fff0c0", "fc9b4b", "f06b3b"]),
                5,
            )
    # Brass and opal wall lights beside the full-height portal.
    for u in (6.29, 12.71):
        sconce(MAIN, u, 2.64, 1.37)
    for u in (-10.36, -7.64, 7.64, 10.36):
        sconce(RIVER, u, 2.11, 0.25)


# Indexed collision triangles use the original order and winding, including
# the legacy inward-facing flight shell. Keep all marker transforms unchanged.
def geometry():
    global M
    M = Mesh()
    R.seed(5190)
    ellipse()
    stage()
    lobby()
    plaza()
    terrace()
    return M


def collision():
    hall = [(x, y, z) for y in (9.6, 23.1) for x, z in map(ring, range(96))]
    indices = []
    for start, step, base in [(0, -1, 0), (95, 1, 96)]:
        for stride in [1, 2, 4, 8, 16]:
            for i in range(0, 96, 2 * stride):
                indices.extend(base + (start + step * (i + k * stride)) % 96 for k in range(3))
        indices.extend(base + (start + step * k * 32) % 96 for k in (1, 2, 0))
    for i in range(96):
        j = (i + 1) % 96
        indices.extend((i, j, j + 96, i, j + 96, i + 96))
    yield "hall", hall, indices

    def cube(a, y, b, c):
        pts = [(x, h, z) for h in (0, y) for z in (b, c) for x in (-a, a)]
        return pts, [
            0,
            2,
            3,
            0,
            3,
            1,
            4,
            5,
            7,
            4,
            7,
            6,
            0,
            1,
            5,
            0,
            5,
            4,
            2,
            6,
            7,
            2,
            7,
            3,
            0,
            4,
            6,
            0,
            6,
            2,
            1,
            3,
            7,
            1,
            7,
            5,
        ]

    yield "lobby", *cube(25.5, 9.6, 14, -18)
    yield "plaza", [(-37, 0, 35), (37, 0, 35), (37, 0, -35), (-37, 0, -35)], [0, 1, 2, 0, 2, 3]
    yield "stage_house", *cube(21, 26, 25.5, -1.5)


def nodes():
    rows = {
        "entrance": [-9.5, 0, -19],
        "front_reference": [0, 0, -35],
        "light": [-9.5, 3.4000000953674316, -20.399999618530273],
        "plaza": [0, 0, -25],
    }
    for x in (-4, -7.5, -11, -14.5):
        rows[f"entry_light_{x}"] = [x, *rows["light"][1:]]
    for x in (33, -33):
        for z in (17, 32):
            rows[f"plaza_light_{x}_{z}"] = [x, 4.949999809265137, -z]
    meshes = ["hall-colonly", "lobby-colonly", NAME, "plaza-colonly", "stage_house-colonly"]
    out = []
    for key in [
        "entrance",
        *[k for k in rows if k.startswith("entry_light")],
        "front_reference",
        meshes[0],
        "light",
        meshes[1],
        NAME,
        "plaza",
        meshes[3],
        *[k for k in rows if k.startswith("plaza_light")],
        meshes[4],
    ]:
        item = {"name": key}
        if key in rows:
            item["translation"] = rows[key]
        else:
            item["mesh"] = meshes.index(key)
        if key == "front_reference":
            item["extras"] = {"meaning": "Blender +Y / Godot -Z visual extent"}
        out.append(item)
    return out


def glb(mesh):
    buf = bytearray()
    anchors = nodes()
    doc = {
        "asset": {"version": "2.0", "generator": "Sunday Rides / Peace Center"},
        "scene": 0,
        "scenes": [{"name": "Scene", "nodes": list(range(len(anchors)))}],
        "nodes": anchors,
        "meshes": [],
        "materials": [
            {
                "name": NAME,
                "pbrMetallicRoughness": {
                    "baseColorTexture": {"index": 0},
                    "metallicRoughnessTexture": {"index": 2},
                },
                "normalTexture": {"index": 1},
                "occlusionTexture": {"index": 2},
                "emissiveTexture": {"index": 3},
                "emissiveFactor": [1, 1, 1],
            }
        ],
        "textures": [{"source": i, "sampler": 0} for i in range(4)],
        "images": [{"uri": f"{NAME}_{m}.png"} for m in MAPS],
        "samplers": [{"magFilter": 9729, "minFilter": 9987}],
        "accessors": [],
        "bufferViews": [],
    }

    def append(array, bounds=False):
        data = array.tobytes()
        view = len(doc["bufferViews"])
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(buf), "byteLength": len(data)})
        buf.extend(data)
        buf.extend(bytes(-len(buf) % 4))
        k = array.shape[1] if array.ndim == 2 else 1
        acc = {
            "bufferView": view,
            "componentType": {"B": 5121, "H": 5123, "I": 5125, "f": 5126}[array.dtype.char],
            "count": len(array),
            "type": "SCALAR" if k == 1 else f"VEC{k}",
        }
        if bounds:
            acc.update(min=array.min(axis=0).tolist(), max=array.max(axis=0).tolist())
        if array.dtype.char == "B":
            acc["normalized"] = True
        doc["accessors"].append(acc)
        return view

    def add(name, attributes, index):
        prim = {
            "attributes": {key: append(value, key == "POSITION") for key, value in attributes.items()},
            "material": 0,
            "indices": append(np.array(index, dtype="<u4" if max(index) > 65535 else "<u2")),
        }
        doc["meshes"].append({"name": name, "primitives": [prim]})

    for key, pts, idx in collision():
        if key == "plaza":
            add(NAME, mesh.arrays(), mesh.index)
        add(key + "-colonly", {"POSITION": np.array(pts, "<f4")}, idx)
    doc["buffers"] = [{"byteLength": len(buf)}]
    meta = json.dumps(doc, separators=(",", ":")).encode()
    meta += b" " * (-len(meta) % 4)
    return (
        struct.pack("<4sIIII", b"glTF", 2, len(meta) + len(buf) + 28, len(meta), 0x4E4F534A)
        + meta
        + struct.pack("<I4s", len(buf), b"BIN\0")
        + buf
    )


COLLISION_SHA = {
    "hall-colonly": "22c895bb8efa124810eef78304d77374b34877b7c93601ccc87c3b10981682d8",
    "lobby-colonly": "70a21a34d8544fe9b6336508a2c9dba81f6746dd4a12099332d025733731c7f0",
    "plaza-colonly": "59d683c13a08e66722771e5d57c892d14fcf0bad320438f7e14c84891d65222f",
    "stage_house-colonly": "1c82abdb1f3c35fe0c84d4df8840d26531ba1e715da4b4fd0f717ad7e7ea41d4",
}


def check_paving(pos, uv, idx):
    # The atlas's paver rectangle uniquely identifies the walking surface.
    # Probe the stored triangles, including points between their vertices.
    mask = (
        (uv[:, 0] >= 528 / SIZE)
        & (uv[:, 0] <= 1008 / SIZE)
        & (uv[:, 1] >= 16 / SIZE)
        & (uv[:, 1] <= 368 / SIZE)
    )
    walk = pos[idx[mask[idx].all(axis=1)]]
    cross_y = np.cross(walk[:, 1] - walk[:, 0], walk[:, 2] - walk[:, 0])[:, 1]
    assert (cross_y > 0).all() and cross_y.sum() / 2 > 3000
    grade = Grade()
    for point in [walk.reshape(-1, 3), walk.mean(axis=1)]:
        err = max(abs(y - grade.top(float(x), float(z))) for x, y, z in point)
        assert err < 0.0001, err
    print(f"Apron {len(walk)} triangles, +23 mm from terrain/slab, checked vertices and centroids")


def validate(blob):
    n = struct.unpack_from("<I", blob, 12)[0]
    doc = json.loads(blob[20 : 20 + n])
    assert struct.unpack_from("<4sII", blob) == (b"glTF", 2, len(blob))
    assert (
        hashlib.sha256(json.dumps(doc["nodes"], sort_keys=True).encode()).hexdigest()
        == "0bdb39310630f4ac1415984d6d2ac97f89db99b89c1fa3ccea8a406eba7b0dca"
    )

    def get(idx):
        acc = doc["accessors"][idx]
        view = doc["bufferViews"][acc["bufferView"]]
        dt = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[acc["componentType"]]
        return np.frombuffer(
            blob, dt, offset=28 + n + view["byteOffset"], count=view["byteLength"] // np.dtype(dt).itemsize
        ).reshape(acc["count"], -1)

    assert len(doc["meshes"]) == 5 and len(doc["materials"]) == 1
    mat = doc["materials"][0]
    assert mat["emissiveTexture"]["index"] == 3 and mat["emissiveFactor"] == [1, 1, 1]
    assert mat["normalTexture"]["index"] == 1 and mat["occlusionTexture"]["index"] == 2
    assert mat["pbrMetallicRoughness"]["baseColorTexture"]["index"] == 0
    assert mat["pbrMetallicRoughness"]["metallicRoughnessTexture"]["index"] == 2
    for mesh in doc["meshes"]:
        (p,) = mesh["primitives"]
        idx = get(p["indices"]).reshape(-1, 3)
        a = {key: get(val) for key, val in p["attributes"].items()}
        pos = a["POSITION"]
        tri = pos[idx]
        if mesh["name"] != NAME:
            assert hashlib.sha256(tri.tobytes()).hexdigest() == COLLISION_SHA[mesh["name"]], mesh["name"]
            continue
        check_paving(pos, a["TEXCOORD_0"], idx)
        print("Visual triangles", len(idx), "vertices", len(pos), "bytes", len(blob))
        assert 50000 <= len(idx) <= 150000
        assert np.array_equal(pos.min(axis=0), [-37, 0, -35])
        assert np.array_equal(pos.max(axis=0), np.array([37, 27.692, 35], "<f4"))
        assert all(len(v) == len(pos) and np.isfinite(v).all() for v in a.values())
        assert ((a["TEXCOORD_0"] >= 0) & (a["TEXCOORD_0"] <= 1)).all()
        assert np.allclose(np.linalg.norm(a["NORMAL"], axis=1), 1)
        assert np.allclose(np.linalg.norm(a["TANGENT"][:, :3], axis=1), 1)
        assert np.min(np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1)) > 0
    assert [p["uri"] for p in doc["images"]] == [f"{NAME}_{k}.png" for k in MAPS]
    print("PASS • four legacy collision triangle buffers, anchors, bounds, single batch, UVs and frames")


def build(path):
    path.mkdir(parents=True, exist_ok=True)
    images = atlas()
    model = glb(geometry())
    validate(model)
    output = {}
    for name, im in zip(MAPS, images):
        data = io.BytesIO()
        im.save(data, format="PNG")
        output[f"{NAME}_{name}.png"] = data.getvalue()
    output[f"{NAME}.glb"] = model
    for key, value in output.items():
        with tempfile.NamedTemporaryFile(dir=path, delete=False) as f:
            f.write(value)
        tmp = Path(f.name)
        tmp.chmod(0o644)
        tmp.replace(path / key)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--out", type=Path)
    group.add_argument("--check", type=Path)
    opts = parser.parse_args()
    if opts.out:
        build(opts.out)
    else:
        validate((opts.check / f"{NAME}.glb").read_bytes())
        for name in MAPS:
            with Image.open(opts.check / f"{NAME}_{name}.png") as im:
                assert im.size == (SIZE, SIZE) and im.mode == "RGB"
                im.verify()
