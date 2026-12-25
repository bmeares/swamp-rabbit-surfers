"""Sunday Rides • Fluor Field at the West End. Run with --out SCRATCH_DIR.

Rebuild the architecture around the accepted field, collision and anchor data in
the installed GLB (or --source FILE). The source can be this script's own output.
All illustrations are drawn procedurally. No photographs needed. Units are
Godot metres, and wall coordinates are right/up/out as seen by a spectator.
Requires Python 3.10+, numpy and Pillow with FreeType. Run from the repo root.
"""

import argparse
import hashlib
import json
import random
import struct
import sys
from math import ceil, cos, hypot, pi, radians, sin, tau
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

sys.path.insert(0, str(Path("assets-src").resolve()))
from validate_assets import read_glb, accessor

NAME = "fluor_field"
SOURCE = Path("game/assets/v2/landmarks/fluor_field.glb")
MAPS = ["albedo", "normal", "orm", "emissive"]
REG = {}
R = random.Random(356)
INK = "182c42"
IRON = "23433e"
GREEN = "206252"
BONE = "ffedc6"
GOLD = "ffc353"
RED = "c53a3a"
STONE = "d3bd9c"
REED = "485f5e"


def rgb(s):
    return tuple(bytes.fromhex(s))


def color(s, f):
    return tuple(min(255, round(x * f)) for x in rgb(s))


def tile(w, h, c):
    return Image.new("RGB", (w, h), rgb(c))


def typeface(im, words, xywh, c=BONE, serif=False):
    font = ImageFont.truetype(
        "game/ui/fonts/" + ("fraunces/Fraunces.ttf" if serif else "sourcesans3/SourceSans3.ttf"), 120
    )
    font.set_variation_by_axes([60, 860, 55, 1] if serif else [840])
    a, b, r, t = font.getbbox(words)
    mask = Image.new("L", (r - a, t - b))
    ImageDraw.Draw(mask).text((-a, -b), words, font=font, fill=255)
    x, y, w, h = xywh
    im.paste(rgb(c), (x, y, x + w, y + h), mask.resize((w, h), Image.Resampling.LANCZOS))


def poster():
    im = tile(160, 224, INK)
    d = ImageDraw.Draw(im)
    d.rectangle((3, 3, 156, 220), outline=rgb(GOLD), width=2)
    typeface(im, "FLUOR FIELD", (18, 14, 124, 16), serif=True)
    typeface(im, "AT THE WEST END", (38, 35, 84, 7), GOLD)
    d.rectangle((10, 52, 149, 173), fill=rgb(BONE))
    for i, c in enumerate(("335479", RED, "f09546", "649655")):
        u = i * 8
        d.pieslice((16 + u, 55 + u, 142 - u, 168 - u), 194, 347, rgb(c))
    d.polygon([(79, 150), (33, 109), (50, 85), (108, 85), (125, 109)], rgb("6fa659"))
    d.polygon([(79, 150), (55, 129), (79, 111), (103, 129)], rgb("d3814d"))
    d.polygon([(79, 144), (63, 129), (79, 116), (95, 129)], rgb("6fa659"))
    for sign in [-1, 1]:
        for i in range(5):
            x = 79 + sign * (19 + 9 * i)
            y = 158 - 7 * i
            d.polygon(
                [(x, y), (x + sign * 8, y - 6), (x + sign * 4, y - 13), (x - sign * 4, y - 7)],
                rgb(("e7a240", "365b80")[i % 2]),
            )
    typeface(im, "SEATING GUIDE", (18, 181, 124, 13))
    typeface(im, "G R E E N V I L L E   •   S C", (23, 202, 114, 7), GOLD)
    return im


def scoreboard():
    im = tile(480, 224, "123835")
    d = ImageDraw.Draw(im)
    d.rectangle((3, 3, 476, 220), outline=rgb(BONE), width=3)
    typeface(im, "G R E E N V I L L E", (23, 15, 258, 19))
    typeface(im, "B   S   O", (334, 15, 115, 19), GOLD)
    for i in range(3):
        for j in range(3 if i == 0 else 2):
            x = 336 + 48 * i + 13 * j
            d.ellipse((x, 42, x + 9, 51), rgb(["96cd83", GOLD, RED][i]) if not j else rgb("314b43"))
    for i, key in enumerate(["VISITORS", "DRIVE"]):
        typeface(im, key, (19, 102 + i * 40, 102, 23), serif=True)
    for i, c in enumerate("123456789RHE"):
        x = 145 + 27 * i
        typeface(im, c, (x, 68, 14, 18), GOLD)
        for j, nums in enumerate(["001000   140", "01201    460"]):
            y = 98 + 40 * j
            d.rectangle((x - 4, y, x + 18, y + 31), rgb("0e2929"))
            if nums[i] != " ":
                typeface(im, nums[i], (x, y + 4, 15, 23))
    typeface(im, "F L U O R   F I E L D   •   W E S T   E N D", (35, 184, 410, 19))
    return im


def atlas():
    base = tile(1024, 1024, INK)
    orm = tile(1024, 1024, "ffca00")
    height = Image.new("L", base.size)
    emit = tile(1024, 1024, "000000")

    def put(name, x, y, im, light=0, rough=200, metal=0, relief=None, b=12):
        w, h = im.size
        REG[name] = (x, y, w, h)
        lum = light if isinstance(light, Image.Image) else im.point(lambda v: v * light)
        for dst, src in [
            (base, im),
            (emit, lum),
            (orm, Image.new("RGB", im.size, (255, rough, metal))),
            (height, relief),
        ]:
            if src:
                dst.paste(
                    Image.fromarray(
                        np.pad(
                            np.array(src),
                            [(b, b), (b, b)] + ([(0, 0)] if src.mode == "RGB" else []),
                            mode="edge",
                        )
                    ),
                    (x - b, y - b),
                )

    # These four cells belong to the retained playing surface and apron.
    for x, y, c in [(0, 0, "45733e"), (256, 0, "396737"), (0, 768, "b06c4a"), (768, 256, "fff5dc")]:
        put(c, x, y, tile(256, 256, c), b=0)
    put("score", 528, 16, scoreboard(), 0.61)
    brick = tile(360, 224, "c49572")
    relief = Image.new("L", brick.size)
    d, e = ImageDraw.Draw(brick), ImageDraw.Draw(relief)
    for j in range(16):
        y = j * 14
        for i in range(-1, 13):
            x = i * 30 + j % 2 * 15
            c = R.choice(["a45438", "a34d32", "ab533d", "90452f", "b06044", "854233", "964537", "ac674a"])
            f = R.uniform(0.85, 1.1)
            d.rectangle((x + 1, y + 1, x + 29, y + 12), color(c, f))
            d.line((x + 1, y + 1, x + 29, y + 1), color(c, 1.32))
            d.line((x + 2, y + 12, x + 28, y + 12), color(c, 0.76))
            e.rectangle((x + 1, y + 1, x + 29, y + 12), 165)
    put("brick", 12, 272, brick, rough=227, relief=relief)
    put("map", 396, 272, poster(), 0.42)
    glass = tile(176, 224, "2e434d")
    glow = tile(176, 224, "48241b")
    d, e = ImageDraw.Draw(glass), ImageDraw.Draw(glow)
    for y in range(224):
        d.line((0, y, 175, y), color("93bec6", max(0.3, 1 - y * 0.004)))
    for i in range(9):
        x = i * 22
        y = R.randrange(85, 126)
        d.rectangle((x, y, x + 22, 223), rgb(R.choice(["415360", "4a535c", "524446"])))
        d.polygon(((x, y), (x + 12, y - 10), (x + 22, y)), rgb(INK))
        for a in range(2):
            d.rectangle((x + 4 + 10 * a, y + 6, x + 8 + 10 * a, y + 17), rgb("96765b"))
        e.rectangle((x + 3, 62, x + 20, 173), rgb(R.choice(["915234", "ce8547", "602e28"])))
    for x in [2, 21, 135]:
        d.polygon(((x, 0), (x + 14, 0), (x - 47, 169), (x - 61, 169)), rgb("75959f"))
    e.rounded_rectangle((38, 25, 140, 39), 4, rgb("ffdda1"))
    put("glass", 580, 272, glass, glow, 94, 45)
    for i, (name, c, light, r, m) in enumerate(
        [
            ("plain", "ffffff", 0, 196, 0),
            ("lamp", "fff3cd", 1, 110, 20),
            ("lit", "ffb348", 0.95, 120, 0),
            ("neon", "ea3634", 0.91, 132, 40),
            ("steel", "ffffff", 0, 120, 95),
        ]
    ):
        put(name, 12 + i * 104, 526, tile(80, 60, c), light, r, m)
    for i, (name, words, c, fg) in enumerate(
        [
            ("tickets", "TICKETS", INK, BONE),
            ("gate", "AT THE WEST END", GREEN, BONE),
            ("club", "G R E E N V I L L E", INK, GOLD),
            ("drive", "Drive", RED, BONE),
            ("356", "DISTRICT 356", INK, BONE),
            ("park", "FLUOR     FIELD", INK, BONE),
            ("cafe", "Trailside", GREEN, BONE),
            ("welcome", "WELCOME TO FLUOR FIELD", "157278", BONE),
            ("porch", "THE PORCH", "83442b", BONE),
            ("310", "310", GREEN, BONE),
        ]
    ):
        im = tile(232, 56, c)
        ImageDraw.Draw(im).rectangle((2, 2, 229, 53), outline=rgb(fg), width=2)
        typeface(im, words, (13, 12, 206, 32), fg, i in (0, 3, 5, 6))
        if name == "park":
            ImageDraw.Draw(im).polygon(
                [
                    (
                        116 + (11 if j % 2 == 0 else 4.5) * sin(j * pi / 5),
                        28 - (11 if j % 2 == 0 else 4.5) * cos(j * pi / 5),
                    )
                    for j in range(10)
                ],
                rgb(GOLD),
            )
        put(name, 12 + 256 * ((i + 2) % 4), 526 + 84 * ((i + 2) // 4), im, 0.82)
    # Hand-lettered video panel with a stitched baseball over the Blue Ridge.
    im = tile(480, 224, "ed9154")
    d = ImageDraw.Draw(im)
    for j, c in enumerate(["c66646", "865064", "393956", INK]):
        d.polygon(
            [(0, 224)]
            + [(i * 20, int(55 + j * 28 + 23 * sin(i * 0.78 + j) + R.randint(-10, 10))) for i in range(25)]
            + [(480, 224)],
            rgb(c),
        )
    d.ellipse((310, 27, 460, 177), rgb(BONE))
    for side in [-1, 1]:
        d.line([(386 + side * (99 - 76 * cos(i / 73)), 100 + i) for i in range(-55, 56)], rgb(RED), 3)
    for sign in [-1, 1]:
        for k in range(-5, 6):
            y = k * 11
            x = 386 + sign * (99 - 76 * cos(y / 73))
            d.line((x - 7, 100 + y - 4, x + 7, 100 + y + 3), rgb(RED), 3)
    typeface(im, "GREENVILLE", (21, 21, 267, 26), INK)
    typeface(im, "Drive", (25, 69, 264, 99), RED, True)
    typeface(im, "Drive", (20, 64, 264, 99), BONE, True)
    typeface(im, "F L U O R    F I E L D    •    W E S T    E N D", (33, 186, 414, 23), GOLD)
    put("screen", 272, 788, im, 0.9)
    paving = tile(224, 224, "978372")
    d = ImageDraw.Draw(paving)
    for y in range(0, 224, 56):
        for x in range(0, 224, 56):
            d.rectangle((x + 1, y + 1, x + 55, y + 55), color("d2bda1", R.uniform(0.9, 1.04)))
            d.line((x + 1, y + 1, x + 55, y + 1), rgb("f1dcbb"))
    put("paver", 784, 788, paving)
    noise = np.random.default_rng(356).normal(0, 3.4, base.size)
    base = Image.fromarray(np.clip(np.asarray(base) + noise[:, :, None], 0, 255).astype("uint8"))
    dy, dx = np.gradient(np.asarray(height.filter(ImageFilter.GaussianBlur(1.5)), float))
    normal = Image.fromarray(
        np.clip(
            np.stack([128 - 1.8 * dx, 128 + 1.8 * dy, 255 - 0.012 * (dx * dx + dy * dy)], axis=-1), 0, 255
        ).astype("uint8")
    )
    return base, normal, orm, emit


P = []
UV = []
C = []
I = []


def face(points, m, shade=1, uv=(0, 0, 1, 1)):
    i = len(P)
    P.extend(points)
    I.extend((i, i + 1, i + 2))
    if len(points) == 4:
        I.extend((i, i + 2, i + 3))
    name, c = m if isinstance(m, tuple) else ((m, "ffffff") if m in REG else ("plain", m))
    x, y, w, h = REG[name]
    u, v, a, b = (
        uv if name not in ("plain", "steel", "lamp", "lit", "neon", "b06c4a") else (0.4, 0.4, 0.6, 0.6)
    )
    UV.extend(
        [
            ((x + j * w) / 1024, (y + k * h) / 1024)
            for j, k in [(u, b), (a, b), (a, v), (u, v)][: len(points)]
        ]
    )
    col = [(x / 255) ** 2.2 * 255 for x in rgb(c)]
    shades = shade if isinstance(shade, (list, tuple)) else (shade,) * 4
    C.extend([tuple(min(255, round(f * x)) for x in col) + (255,) for f in shades[: len(points)]])


class Wall:
    def __init__(self, x, z, a=0):
        self.x, self.z, self.c, self.s = x, z, cos(a), sin(a)

    def p(self, u, y, d=0):
        return self.x + self.c * u - self.s * d, y, self.z + self.s * u + self.c * d

    def panel(self, u, y, d, w, h, m, shade=1, uv=(0, 0, 1, 1)):
        face(
            [
                self.p(u + i * w, y + j * h, d)
                for i, j in [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
            ],
            m,
            shade,
            uv,
        )

    def box(self, u, y, d, w, h, t, m, back=True):
        a, b, c, e, f, g, l, k = [
            self.p(u + i * w, y + j * h, d + o * t)
            for o in (0.5, -0.5)
            for i, j in [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
        ]
        face((a, b, c, e), m)
        if back:
            face((g, f, k, l), m)
        face((f, a, e, k), m, 0.85)
        face((b, g, l, c), m, 0.85)
        face((e, c, l, k), m)
        face((f, g, b, a), m, 0.66)

    def rod(self, a, b, r, m, sides=5, r2=None, cap=False):
        a, b = self.p(*a), self.p(*b)
        axis = unit(sub(b, a))
        x = unit(cross(axis, (1, 0, 0) if abs(axis[0]) < 0.8 else (0, 1, 0)))
        y = cross(axis, x)

        def ring(o, rad):
            return [
                tuple(
                    o[k] + rad * (x[k] * cos(tau * i / sides) + y[k] * sin(tau * i / sides))
                    for k in range(3)
                )
                for i in range(sides)
            ]

        bot, top = ring(a, r), ring(b, r if r2 is None else r2)
        for i in range(sides):
            face((bot[i - 1], bot[i], top[i], top[i - 1]), m)
            if cap:
                face((top[i - 1], top[i], b), m)

    def brick(self, u, y, d, w, h):
        nx, ny = max(1, round(w / 4.2)), max(1, round(h / 2.4))
        for j in range(ny):
            for i in range(nx):
                a, b = w / nx, h / ny
                self.panel(
                    u - w / 2 + (i + 0.5) * a,
                    y - h / 2 + (j + 0.5) * b,
                    d,
                    a,
                    b,
                    "brick",
                    (0.6, 0.6, 1, 1) if not j else (1, 1, 0.72, 0.72),
                    (0, 0, min(1, a / 4.2), min(1, b / 2.4)),
                )


def unit(a):
    return tuple(x / hypot(*a) for x in a)


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b, strict=True))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def between(a, b):
    from math import atan2

    x, y, z = sub(b, a)
    return Wall((a[0] + b[0]) / 2, (a[2] + b[2]) / 2, atan2(z, x)), hypot(x, z)


def up(p, y):
    return p[0], p[1] + y, p[2]


def mix(a, b, t):
    return tuple(x * (1 - t) + y * t for x, y in zip(a, b, strict=True))


def radial(a, r, y=0):
    return sin(a) * r, y, 43 - cos(a) * r


def chord(a, b, y, h, m):
    face((up(a, y), up(b, y), up(b, y + h), up(a, y + h)), m, (0.68, 0.68, 1, 1))


world = Wall(0, 0)


def span(a, b, r, m=IRON):
    world.rod(a, b, r, m, 4)


def sign(w, u, y, d, width, height, name):
    w.box(u, y, d, width + 0.08, height + 0.08, 0.09, INK)
    w.panel(u, y, d + 0.054, width, height, name)


def sconce(w, u, h, d):
    w.rod((u, h, d), (u, h + 0.16, d + 0.32), 0.035, IRON)
    w.rod((u, h + 0.16, d + 0.32), (u, h + 0.02, d + 0.5), 0.035, IRON)
    w.rod((u, h + 0.05, d + 0.5), (u, h - 0.14, d + 0.5), 0.061, IRON, 9, 0.24)
    w.rod((u, h - 0.14, d + 0.5), (u, h - 0.28, d + 0.5), 0.14, "lamp", 9, 0.074, True)


def letters(w):
    # Individual cast channel letters and rails, open counters.
    strokes = {
        "F": [(0, 0, 0, 1), (0, 1, 0.78, 1), (0, 0.54, 0.61, 0.54)],
        "L": [(0, 1, 0, 0), (0, 0, 0.73, 0)],
        "U": [
            (0, 1, 0, 0.12),
            (0, 0.12, 0.14, 0),
            (0.14, 0, 0.59, 0),
            (0.59, 0, 0.73, 0.12),
            (0.73, 0.12, 0.73, 1),
        ],
        "O": [
            (0, 0.12, 0, 0.88),
            (0, 0.88, 0.14, 1),
            (0.14, 1, 0.59, 1),
            (0.59, 1, 0.73, 0.88),
            (0.73, 0.88, 0.73, 0.12),
            (0.73, 0.12, 0.59, 0),
            (0.59, 0, 0.14, 0),
            (0.14, 0, 0, 0.12),
        ],
        "R": [
            (0, 0, 0, 1),
            (0, 1, 0.57, 1),
            (0.57, 1, 0.73, 0.87),
            (0.73, 0.87, 0.73, 0.62),
            (0.73, 0.62, 0.56, 0.49),
            (0.56, 0.49, 0, 0.49),
            (0.33, 0.49, 0.77, 0),
        ],
        "I": [(0.36, 0, 0.36, 1), (0.1, 1, 0.62, 1), (0.1, 0, 0.62, 0)],
        "E": [(0, 0, 0, 1), (0, 1, 0.75, 1), (0, 0.5, 0.61, 0.5), (0, 0, 0.75, 0)],
        "D": [
            (0, 0, 0, 1),
            (0, 1, 0.47, 1),
            (0.47, 1, 0.72, 0.8),
            (0.72, 0.8, 0.72, 0.2),
            (0.72, 0.2, 0.47, 0),
            (0.47, 0, 0, 0),
        ],
    }
    for i, key in enumerate("FLUOR FIELD"):
        if key == " ":
            continue
        u = (i - 5) * 1.03 - 0.32
        for x, y, X, Y in strokes[key]:
            dx, dy = (X - x) * 0.86, (Y - y) * 1.24
            scale = 0.099 / hypot(dx, dy)
            a, b = dx * scale, dy * scale
            start, end = (u + x * 0.86, 7.22 + y * 1.24), (u + X * 0.86, 7.22 + Y * 1.24)
            pts = [
                (start[0] - a + b, start[1] - b - a),
                (end[0] + a + b, end[1] + b - a),
                (end[0] + a - b, end[1] + b + a),
                (start[0] - a - b, start[1] - b + a),
            ]
            front = [w.p(j, k, 0.26 + 0.004 * strokes[key].index((x, y, X, Y))) for j, k in pts]
            back = [w.p(j, k, 0.06) for j, k in pts]
            face(front, "neon")
            face(back[::-1], "9d382f")
            for j in range(4):
                face((front[j - 1], back[j - 1], back[j], front[j]), "882331")
        w.box(u + 0.3, 7.135, 0, 0.055, 0.34, 0.06, IRON)


def basket(w, u):
    # Hanging baskets with fluted terracotta rims, a loose spill of greenery
    # and small coral and gold flowers. Clear of the ticket ledges and the gate.
    w.rod((u, 3.24, 2.63), (u, 3.33, 3.07), 0.032, IRON)
    for j in [-1, 1]:
        w.rod((u, 3.33, 3.07), (u + 0.25 * j, 2.53, 3.05), 0.012, IRON, 4)
    w.rod((u, 2.21, 3.05), (u, 2.49, 3.05), 0.139, "a34c31", 10, 0.32)
    w.rod((u, 2.46, 3.05), (u, 2.54, 3.05), 0.34, "de8556", 10, cap=True)
    for i in range(22):
        a = i * 2.39996
        e = 0.41 * (i / 22) ** 0.55
        x = u + e * sin(a)
        z = 3.05 + e * cos(a)
        y = 2.55 + 0.22 * cos(e * 4) + R.uniform(-0.04, 0.03)
        w.rod(
            (u, 2.51, 3.05),
            (x, y, z),
            0.12,
            R.choice(["435e33", "506c33", "749043", "749947"]),
            5,
            0.071,
            True,
        )
        if i % 2:
            w.rod(
                (x, y - 0.03, z),
                (x, y + 0.086, z),
                0.081,
                R.choice(["ed6949", "f4b542", "fa7859"]),
                6,
                0.097,
                True,
            )
            w.rod((x, y + 0.087, z), (x, y + 0.117, z), 0.041, "ffdb77", 5, 0.018, True)


def gate():
    w = Wall(-79, -23, pi / 2)
    # Patterned plaza, stone bands lining the gate opening.
    for i in range(5):
        for j in range(12):
            u = -21 + j * 38 / 12
            d = 7 - i * 3.2
            face(
                [
                    w.p(x, 0.006, z)
                    for x, z in [(u, d), (u + 38 / 12, d), (u + 38 / 12, d - 3.2), (u, d - 3.2)]
                ],
                "paver",
            )
    for s in [-1, 1]:
        v = 10.5 * s
        w.box(v, 2.2, 0, 13.97, 4.4, 4.98, "884833")
        w.box(v, 0.18, 0, 14.1, 0.36, 5.12, "866957")
        for side in [-1, 1]:
            front = Wall(-79, -23 + v, side * pi / 2)
            front.brick(0, 2.2, 2.5, 14, 4.4)
            end = Wall(-79, -23 + v + side * 7, 0 if side == 1 else pi)
            end.brick(0, 2.2, 0, 5, 4.4)
            face([end.p(-2.7, 4.41), end.p(2.7, 4.41), end.p(0, 5.94)], "brick")
            end.box(0, 4.35, 0.04, 5.14, 0.17, 0.21, BONE)
            sign(end, 0, 2.65, 0.07, 2.7, 0.82, "drive")
            face(
                [
                    front.p(-7.42, 4.43, 2.99),
                    front.p(7.42, 4.43, 2.99),
                    front.p(7.42, 6, 0),
                    front.p(-7.42, 6, 0),
                ],
                ("steel", "a2acac"),
            )
            front.box(0, 4.35, 2.93, 14.92, 0.19, 0.17, BONE)
            for i in range(32):
                x = -7.37 + i * 0.475
                front.rod((x, 4.45, 3), (x, 6.03, 0), 0.031, ("steel", "dae0d5"), 4)
                front.box(x, 4.24, 2.72, 0.085, 0.18, 0.55, "ccbba3")
            for x in [-6.72, 6.72]:
                front.box(x, 2.2, 2.54, 0.22, 4.4, 0.2, "brick")
                sconce(front, x, 3.68, 2.62)
            for i in range(3):
                x = (i - 1) * 4.12
                if i < 2 and side == 1:
                    basket(front, x + 2.045)
                # Recessed counters, pass-through slots, hanging navy signs and illustrated programmes.
                front.box(x + 0.95, 2.52, 2.53, 1.66, 3.36, 0.09, "412a22")
                front.panel(x + 0.95, 2.52, 2.59, 1.45, 3.25, "glass")
                for dx in [0.19, 1.71]:
                    front.box(x + dx, 2.51, 2.64, 0.08, 3.23, 0.13, IRON)
                for y in [1.34, 2.62, 3.92]:
                    front.box(x + 0.95, y, 2.63, 1.51, 0.071, 0.11, "b3a481")
                front.box(x + 0.95, 0.97, 2.7, 1.88, 0.14, 0.53, STONE)
                front.box(x + 0.95, 1.09, 2.73, 0.59, 0.1, 0.21, INK)
                front.rod((x + 0.95, 1.81, 2.59), (x + 0.95, 1.81, 2.67), 0.115, "bba97e", 12, cap=True)
                front.box(x - 0.95, 2.03, 2.53, 1.57, 2.12, 0.09, INK)
                front.panel(x - 0.95, 2.03, 2.588, 1.48, 2.04, "map")
                sign(front, x + 0.95, 3.44, 2.87, 2.14, 0.58, "tickets")
                for j in [-0.74, 0.74]:
                    front.rod((x + 0.95 + j, 3.72, 2.87), (x + 0.95 + j, 4.36, 2.87), 0.024, IRON, 4)
        w.box(v, 6, 0, 14.93, 0.14, 0.22, "c4cbc4")
        # Masonry tower at each jamb, with paired lamps, caps and recessed medallions.
        x = s * 3.31
        w.box(x, 3.25, 0, 1.18, 6.5, 1.65, "brick")
        for j in range(3):
            w.panel(x, 1.1 + j * 2.18, 0.839, 1.19, 2.19, "brick", uv=(0, 0, 0.28, 1))
        for y, b, h in [
            (0.26, 1.4, 0.52),
            (0.62, 1.32, 0.18),
            (4.17, 1.33, 0.2),
            (6.25, 1.39, 0.2),
            (6.6, 1.56, 0.24),
        ]:
            w.box(x, y, 0, b, h, b + 0.6, STONE)
        sconce(w, x, 3.85, 0.88)
        # Illuminated crest below the capstone.
        x = s * 3.14
        w.rod((x, 5.77, 0.845), (x, 5.77, 0.94), 0.338, IRON, 16, cap=True)
        w.rod((x, 5.77, 0.943), (x, 5.77, 0.97), 0.28, "lamp", 16, cap=True)
        for j in [-1, 1]:
            for k in range(6):

                def stitch(n, x=x, j=j):
                    return (x + j * (0.091 + 0.069 * ((n - 3) / 3) ** 2), 5.77 + 0.067 * (n - 3), 0.995)

                w.rod(stitch(k), stitch(k + 1), 0.016, RED, 4)
                a, b, c = stitch(k)
                w.rod((a - 0.031, b - 0.018, c), (a + 0.031, b + 0.018, c), 0.011, RED, 4)
        # Gate leaves lie along the passage, leaving the walk collision open.
        for i in range(10):
            d = 0.2 + i * 0.21
            w.rod((s * 2.53, 0.12, d), (s * 2.53, 2.66, d), 0.032, IRON)
            w.rod((s * 2.53, 2.66, d), (s * 2.53, 2.81, d), 0.062, GOLD, 5, 0.008)
        for y in [0.21, 2.31, 2.55]:
            w.box(s * 2.53, y, 1.15, 0.105, 0.08, 2.05, IRON)
    w.box(0, 5.42, 0, 6.64, 2.34, 1.34, "aa7856")
    w.panel(0, 5.48, 0.691, 5.52, 1.9, "glass")
    for i in range(9):
        w.box(-2.72 + i * 0.68, 5.47, 0.74, 0.072, 1.9, 0.14, BONE)
    w.box(0, 4.42, 0, 6.33, 0.29, 1.99, IRON)
    w.box(0, 6.69, 0, 11.71, 0.42, 1.66, GREEN)
    w.box(0, 7.09, 0.074, 11.47, 0.12, 0.23, IRON)
    w.box(0, 6.935, 0, 11.95, 0.1, 1.81, BONE)
    for s in [-1, 1]:
        w.rod((s * 3.84, 5.52, 0), (s * 5.69, 6.58, 0), 0.12, IRON)
        w.rod((s * 1.79, 4.21, 0), (s * 1.79, 4.31, 0), 0.22, "lamp", 9, 0.32, True)
    sign(w, 0, 4.31, 1.06, 5.08, 0.62, "gate")
    for k in range(23):
        w.rod((-0.5 * k + 5.5, 6.66, 0.825), (-0.5 * k + 5.5, 6.66, 0.922), 0.046, "lamp", 6, cap=True)
    for i in [-1, 0, 1]:
        bunting(w, i * 1.78, 6.32, 0.859, 0.89)
    letters(w)


def seat(w, u, y, d, blue):
    # Moulded shell, raised seat pan, narrow bracket. Two tone enamel lips.
    c = R.choice(
        ["294a68", "305776", "2a506b", "375d78"] if blue else ["215046", "275748", "326458", "296156"]
    )

    def p(x, h, t):
        return w.p(u + x, y + h, d + t)

    face(
        (p(-0.246, 0.36, 0.28), p(0.246, 0.36, 0.28), p(0.246, 0.4, -0.21), p(-0.246, 0.4, -0.21)),
        c,
        (1, 1, 0.44, 0.44),
    )
    face((p(-0.246, 0.36, 0.28), p(-0.246, 0.4, -0.21), p(-0.22, 0.21, -0.15)), IRON)
    face((p(0.246, 0.4, -0.21), p(0.246, 0.36, 0.28), p(0.22, 0.21, -0.15)), IRON)
    face(
        (p(-0.245, 0.37, -0.16), p(0.245, 0.37, -0.16), p(0.245, 0.87, -0.28), p(-0.245, 0.87, -0.28)),
        c,
        (0.46, 0.46, 1, 1),
    )
    face(
        (p(-0.245, 0.87, -0.28), p(0.245, 0.87, -0.28), p(0.21, 0.94, -0.32), p(-0.21, 0.94, -0.32)),
        c,
        1.35,
    )
    face((p(-0.16, 0, -0.15), p(0.16, 0, -0.15), p(0.21, 0.38, -0.15), p(-0.21, 0.38, -0.15)), IRON)
    face((p(-0.245, 0.31, 0.28), p(0.245, 0.31, 0.28), p(0.245, 0.36, 0.28), p(-0.245, 0.36, 0.28)), c)


def bunting(w, u, y, d, r):
    for k in range(14):

        def pt(i, t):
            return w.p(
                u + t * r * cos(i * pi / 14), y - 0.58 * t * r * sin(i * pi / 14), d + 0.045 * (i % 2)
            )

        for outer, inner, m in [(1, 0.75, RED), (0.75, 0.51, BONE), (0.51, 0.25, INK)]:
            face((pt(k, outer), pt(k, inner), pt(k + 1, inner), pt(k + 1, outer)), m)
        face((pt(k, 0.25), pt(k + 1, 0.25), pt(0, 0)), RED)


def rail(a, b):
    for h in [0.07, 0.55, 1.1]:
        span(up(a, h), up(b, h), 0.054 if h != 0.55 else 0.023)
    n = ceil(hypot(*sub(a, b)) / 1.3)
    for i in range(n):
        p = mix(a, b, i / n)
        span(p, up(p, 1.11), 0.044)


def bowl():
    # Central capstone is the furthest point along +Z on the accepted footprint.
    world.box(0, 7.13, 87.15, 0.65, 0.31, 0.352374267578125, STONE)
    for i in range(40):
        a, b = [radians(68 + 5.6 * j) for j in [i, i + 1]]
        A = lambda r, h=0, a=a: radial(a, r, h)
        B = lambda r, h=0, b=b: radial(b, r, h)
        # Padded wall, screen suspended on slim steel poles behind the plate.
        w, l = between(A(24), B(24))
        w.box(0, 0.53, 0, l + 0.036, 1.06, 0.22, GREEN)
        span(A(24, 1.08), B(24, 1.08), 0.06, IRON)
        if 6 <= i < 34:
            if i % 4 == 2:
                span(A(24, 1), A(24, 8.1), 0.068)
            span(A(24, 8), B(24, 8), 0.031)
            for j in range(4):
                p = mix(A(24), B(24), j / 4)
                w0 = Wall(p[0], p[2], (a + b) * 0.5)
                w0.panel(0, 4.5, 0, 0.011, 6.93, IRON)
            for j in range(1, 11):
                w.panel(0, 1.05 + j * 0.65, 0, l, 0.012, IRON)
        if i == 34:
            span(A(24, 1), A(24, 8), 0.068)
        for j in range(8):
            r, y = 24 + j * 2, 0.6 + j * 0.62
            face((A(r, y), B(r, y), B(r + 2, y), A(r + 2, y)), "b3a992", (1, 1, 0.59, 0.59))
            chord(A(r), B(r), max(0, y - 0.62), min(0.62, y), "817669")
            # One shell centred on every Drive fan, with unoccupied seats between
            # them. Set aisles in the gaps between groups of eight event columns.
            pitch = radians(220 / 71)
            radius = 25 + j * 1.9
            for col in range(72):
                u = radians(70) + pitch * col
                if not a <= u < b:
                    continue
                x, _, z = radial(u, radius)
                seat(Wall(x, z, u), 0, y, 0, i < 7 or i >= 33)
                if col == 71:
                    continue
                if col % 8 != 7:
                    n = round(radius * pitch / 0.61)
                    for k in range(1, n):
                        direction = u + pitch * k / n
                        x, _, z = radial(direction, radius)
                        seat(Wall(x, z, direction), 0, y, 0, i < 7 or i >= 33)
                    continue
                center = u + pitch / 2
                aisle = Wall(0, 43, center)
                # Three granite treads per 62cm riser. Stay clear of the first
                # row padding and leave the full width of the concourse untouched.
                if j:
                    for k in range(3):
                        depth = r - 1.35 + 0.45 * k
                        h = y - 0.62 + (k + 1) * (0.62 / 3)
                        aisle.box(0, h - 0.105, -depth - 0.23, 0.81, 0.21, 0.46, "dfcdad")
                    if j in (1, 4, 7):
                        aisle.rod((0, y - 0.6, -r + 1.35), (0, y + 0.21, -r + 1.35), 0.039, IRON, 4)
                        aisle.rod((0, y + 0.21, -r + 1.35), (0, y + 0.83, -r), 0.039, IRON, 4)
                        aisle.rod((0, y + 0.83, -r), (0, y, -r), 0.039, IRON, 4)
        face((A(40, 5), B(40, 5), B(44, 5), A(44, 5)), "b7ac94")
        rail(A(40, 5), B(40, 5))
        # Street side with brick colonnade and clerestory windows. Keep all trim
        # below the accepted 87.326 m outer edge at the apex of the curve.
        ext, L = between(B(44), A(44))
        ext.brick(0, 3.56, 0, L + 0.02, 7.12)
        ext.box(-L / 2, 3.55, 0.092, 0.54, 7.1, 0.2, "brick")
        ext.box(0, 0.38, 0.096, L + 0.05, 0.76, 0.2, "93735a")
        ext.box(0, 4.16, 0.105, L + 0.04, 0.19, 0.25, STONE)
        ext.box(0, 7.13, 0.115, L + 0.06, 0.27, 0.25, BONE)
        for y in [2.42, 5.65]:
            ext.panel(0, y, 0.021, 3.14, 2.29, "glass")
            for k in [-2, -1, 0, 1, 2]:
                ext.box(k * 0.77, y, 0.087, 0.081, 2.3, 0.106, IRON, False)
            ext.box(0, y + 0.55, 0.097, 3.14, 0.09, 0.1, IRON, False)
            ext.box(0, y - 1.17, 0.116, 3.37, 0.139, 0.216, STONE, False)
        if i % 4 == 1:
            bunting(ext, 0, 4.17, 0.247, 1.6)
        hall, _ = between(A(44), B(44))
        if 5 <= i < 35:
            hall.panel(0, 7.87, 0.032, L, 1.56, "brick")
            ext.panel(0, 7.99, 0, L + 0.021, 1.62, "brick", uv=(0, 0, 1, 0.66))
            hall.panel(0, 6.62, 0.062, 3.38, 3.13, "glass")
            hall.box(0, 8.04, 0.16, 3.6, 0.22, 0.43, "lit")
            if i % 3 == 1:
                sign(hall, 0, 7.53, 0.137, 2.7, 0.53, ["cafe", "drive", "356"][(i // 3) % 3])
            hall.box(-L * 0.5, 6.98, 0.128, 0.36, 3.99, 0.31, STONE)
            span(A(40, 5), A(40, 12.86), 0.14, IRON)
            # Glass press suites cantilever above, with a clear four-metre path below.
            face((A(38, 8.68), B(38, 8.68), B(44, 8.68), A(44, 8.68)), "8d7154")
            for near, far in [(A, B), (B, A)]:
                r = 38 if near == A else 44
                suite, l = between(near(r), far(r))
                suite.panel(0, 10.7, 0, l + 0.02, 4.0, "bc926c")
                suite.panel(0, 10.83, 0.035, l - 0.35, 2.58, "glass")
                for k in [-1, 0, 1]:
                    suite.box(k * l * 0.226, 10.85, 0.075, 0.074, 2.6, 0.091, "ddd6b7", False)
                suite.box(0, 9.24, 0.098, l + 0.07, 0.29, 0.19, BONE)
                suite.box(-l / 2, 10.71, 0.081, 0.21, 3.94, 0.18, IRON)
                if r == 38:
                    suite.box(0, 8.64, 0.12, l + 0.07, 1.06, 0.24, GREEN)
                    if i % 3 == 0 and abs(i - 19.5) > 2:
                        bunting(suite, 0, 9.14, 0.269, 1.57)
                    if i % 5 == 0:
                        sign(suite, 0, 8.55, 0.27, 3.19, 0.7, "drive")
            # Green sheet roof, trussed overhang and lamps.
            for r, t, h, H in [(44, 38, 12.7, 13.2), (38, 29, 13.2, 14.2)]:
                face((A(r, h), A(t, H), B(t, H), B(r, h)), "426c61")
                span(A(r, h + 0.02), A(t, H + 0.02), 0.076, "70967c")
            chord(A(29), B(29), 13.72, 0.51, IRON)
            span(A(29, 14.26), B(29, 14.26), 0.071, BONE)
            span(A(40, 12.77), A(29, 13.96), 0.13)
            span(A(40, 11.4), A(29, 13.96), 0.093)
            for j in range(5):
                r = 40 - j * 2
                span(A(r, 12.74 + j * 0.22), A(r - 2, 11.84 + j * 0.47), 0.055)
                span(A(r - 2, 11.84 + j * 0.47), A(r - 2, 12.96 + j * 0.22), 0.055)
            spot, ll = between(A(30), B(30))
            spot.box(0, 13.56, 0, 1.55, 0.21, 0.66, IRON)
            spot.box(0, 13.42, 0, 1.34, 0.11, 0.56, "lamp")
            if i in [5, 34]:
                face(
                    (A(38, 8.69), A(44, 8.69), A(44, 12.7), A(38, 13.2))
                    if i == 5
                    else (B(38, 8.69), B(44, 8.69), B(44, 12.7), B(38, 13.2)),
                    "brick",
                )
    w = Wall(0, 80.24, pi)
    sign(w, 0, 8.61, 0.16, 13.85, 1.38, "welcome")


def wing(s):
    # Dugout openings and the tapered walkway follow stands-colonly exactly.
    angle = radians(68 * s)
    a, end = radial(angle, 24), radial(s * pi / 4, 94)
    w, L = between(a, end) if s < 0 else between(end, a)
    x = lambda t: s * (L * 0.5 - t)

    def path(f, side):
        return up(mix(radial(angle, 40 + 4 * side), w.p(x(L), 0, -8 - 4 * side), f), 5 * (1 - f))

    for k in range(24):
        f = k / 24
        p, q, r, t = path(f, 0), path(f + 1 / 24, 0), path(f + 1 / 24, 1), path(f, 1)
        face((p, q, r, t), "paver")
        for v, b in [(p, q), (t, r)]:
            rail(v, b)
        for u, v in [(t, r), (q, p)]:
            a0, b0 = up(u, -u[1]), up(v, -v[1])
            if v[1] < 0.001:
                face((a0, b0, u), "brick")
            elif u[1] < 0.001:
                face((a0, b0, v), "brick")
            else:
                face((a0, b0, v, u), "brick", uv=(0, 0, 0.84, min(1, max(u[1], v[1]) / 3.8)))
        if k % 3 == 0:
            span(t, up(t, 3.6), 0.06)
            span(up(t, 3.6), up(t, 3.81), 0.145, "lamp")
            span(up(t, 3.81), up(t, 3.9), 0.17)
    for f, t in [(0, 7), (8.2, 19), (20.2, L)]:
        c = x((f + t) * 0.5)
        w.box(c, 0.525, 0, t - f, 1.05, 0.2, GREEN)
        w.box(c, 1.06, 0, t - f, 0.07, 0.24, INK)
        n = ceil((t - f) / 2.4)
        for k in range(n):
            w.panel(x(f + (t - f) * (k + 0.5) / n), 0.55, 0.109, (t - f) / n - 0.036, 0.94, "235e52")
    # The radial end of the bowl points diagonally into the straight
    # section. Close each step at that seam. Its projection in this frame
    # also gives the exact clipped start of each wing row.
    dx, _, dz = sub(radial(angle, 25), a)
    along = -s * (dx * w.c + dz * w.s)
    outward = dx * w.s - dz * w.c
    cut = along / outward
    for j in range(8):
        r = 24 + 2 * j
        high = 0.6 + 0.62 * j
        chord(radial(angle, r), radial(angle, r + 2), 0, high, "998471")
    # Pointed apron outside the first few rows and behind the low wall.
    # Leave a 3 cm reveal above the retained flush grass skirt.
    face((up(a, 0.03), w.p(x(3.3 * cut), 0.03, -3.3), w.p(x(7), 0.03, -3.3), w.p(x(7), 0.03, 0)), STONE)
    u = x(13.6)
    w.box(u, 1.05, -3.2, 13.2, 2.1, 0.18, IRON)
    w.box(u, 1.22, -3.06, 12.94, 1.48, 0.1, "275951")
    w.box(u, 0.48, -2.5, 11.66, 0.14, 0.54, "c48b56")
    for j in range(5):
        w.box(u - 5.5 + j * 2.75, 0.21, -2.5, 0.1, 0.42, 0.34, INK)
        w.box(u - 5.5 + j * 2.75, 2.02, -1.74, 0.74, 0.06, 0.16, "lamp")
    for j in [-1, 1]:
        w.box(u + j * 6.6, 1.05, -1.6, 0.18, 2.1, 3.2, GREEN)
        w.box(u + j * 5.4, 1.06, -0.14, 0.116, 2.12, 0.14, IRON)
        sign(w, u + j * 3.82, 1.42, -2.98, 3.04, 0.7, "drive")
    w.box(u, 0.024, -1.6, 13.2, 0.048, 3.2, "9c866b")
    w.box(u, 2.21, -1.6, 13.6, 0.22, 3.49, IRON)
    w.panel(u, 2.21, 0.16, 7.96, 0.21, "club")
    face([w.p(u + i, 2.34, z) for i, z in [(-6, 0.02), (6, 0.02), (6, -3.13), (-6, -3.13)]], "park")
    for j in range(4):
        # Stop short of the inner ramp rail (8m). The previous solid wings
        # protruded through the path, which has its own sloping collision.
        d0 = 3.3 + j * 1.12
        d1 = d0 + 1.12
        y = 2.38 + j * 0.42
        start, end = cut * d0, 22.5
        deck = (w.p(x(start), y, -d0), w.p(x(end), y, -d0), w.p(x(end), y, -d1), w.p(x(cut * d1), y, -d1))
        face(deck, "b2a794")
        base = y - 0.42 if j else 0
        face((deck[0], deck[1], up(deck[1], base - y), up(deck[0], base - y)), "857a6d")
        face((deck[1], deck[2], up(deck[2], -y), up(deck[1], -y)), "brick")
        if j == 3:
            face((deck[2], deck[3], up(deck[3], -y), up(deck[2], -y)), "857a6d")
        for k in range(int((end - cut * d1) / 0.605)):
            seat(w, x(cut * d1 + 0.35 + k * 0.605), y, -d0 - 0.53, True)
    # Family berm, with a covered picnic deck on the first base side.
    # Keep the berm strictly inside the inner sloping ramp wall (z = -8 m) so
    # it never protrudes through the brick retaining wall on the stadium exterior.
    for k in range(16):
        f0 = 0.31 + k * 0.69 / 16
        for j in range(7):

            def bp(f, l):
                return w.p(x(f * L), 0.012 + 3.8 * (1 - f) * sin(pi * l / 7), -7.9 * l / 7)

            face(
                [bp(f0 + i * 0.69 / 16, j + h) for i, h in [(0, 0), (1, 0), (1, 1), (0, 1)]],
                ("789648" if k % 2 else "86a450") if s > 0 else "c0ad91",
            )
    w.box(x(L), 0.55, -3.9, 0.21, 1.1, 7.8, "brick")
    if s < 0:
        # Connect the entry to the level end of the ramp without covering the plaza.
        face([(-70, 0.012, -26), path(1, 0), path(1, 1), (-70, 0.012, -20)], STONE)
    if s > 0:
        c = x(33)
        w.box(c, 1.27, -5.38, 16, 2.53, 4.53, "brick")
        w.box(c, 2.62, -5.38, 16.4, 0.18, 4.67, STONE)
        for j in range(5):
            at = c - 7.85 + j * 3.92
            for d in [-3.29, -7.44]:
                w.box(at, 4.4, d, 0.15, 3.54, 0.15, IRON)
                for sign0 in [-1, 1]:
                    w.rod((at, 5.23, d), (at + sign0 * 0.74, 6.07, d), 0.064, IRON)
            if j < 4:
                w.box(at + 1.92, 3.42, -5.34, 2.5, 0.09, 0.77, "ac7544")
                for k in [-1, 1]:
                    w.box(at + 1.92, 3.11, -5.34 + k * 0.81, 2.53, 0.09, 0.38, "cf9354")
                    w.box(at + 1.92 + k * 0.74, 3.04, -5.34, 0.11, 0.69, 0.5, IRON)
                bunting(w, at + 1.94, 3.71, -3.06, 1.83)
        for d in [-2.62, -7.91]:
            face(
                [
                    w.p(c + i, y, z)
                    for i, y, z in [(-8.6, 6.1, d), (8.6, 6.1, d), (8.6, 7.24, -5.34), (-8.6, 7.24, -5.34)]
                ],
                "3c6a58",
            )
            w.box(c, 6.11, d, 17.32, 0.26, 0.2, GREEN)
        w.box(c, 3.7, -3.15, 16, 0.13, 0.12, IRON)
        sign(w, c, 6.06, -2.45, 5.3, 1.21, "porch")


def light(w):
    w.rod((0, 0, 0), (0, 24.9, 0), 0.31, ("steel", "a5a8a1"), 12, 0.152)
    w.rod((0, 0, 0), (0, 1.42, 0), 0.51, STONE, 9, 0.41, True)
    for h in [5, 10, 15, 20, 22.95]:
        w.rod((0, h, 0), (0, h + 0.18, 0), 0.28, REED, 8)
    for h in [23.22, 24.23, 25.32]:
        w.box(0, h, 0, 7.79, 0.16, 0.19, REED)
    for j in range(9):
        u = (j - 4) * 0.91
        w.box(u, 24.25, 0, 0.105, 2.18, 0.19, REED)
        if j % 2:
            w.rod((u, 23.2, 0), (0, 21.31, 0), 0.066, REED)
        for h in [23.85, 24.88]:
            w.rod((u, h, -0.29), (u, h - 0.16, 0.28), 0.215, ("steel", "57747a"), 8, 0.432)
            w.rod((u, h - 0.16, 0.28), (u, h - 0.185, 0.37), 0.446, ("steel", "c1c1b7"), 8, 0.38)
            w.rod((u, h - 0.185, 0.37), (u, h - 0.22, 0.43), 0.38, "lamp", 8, 0.344, True)
        if j < 8:
            w.rod((u, 23.24, -0.16), (u + 0.91, 25.28, -0.16), 0.041, REED)
    for j in [-1, 1]:
        w.rod((j * 3.78, 23.21, 0), (0, 20.61, 0), 0.078, REED)


def outfield():
    def at(i):
        a = (i - 24) * pi / 96
        return radial(a, 128 - 34 * abs(a / (pi / 4)))

    for i in range(48):
        a, b = at(i), at(i + 1)
        w, l = between(a, b)
        h = 9.14 if i < 16 else 3.2
        w.box(0, h / 2, 0, l + 0.02, h, 0.22, "275b4d")
        for j in range(3):
            w.panel(
                (j - 1) * l / 3,
                h / 2,
                0.12,
                l / 3 - 0.032,
                h - 0.19,
                ("276152" if j % 2 else "265e4e"),
                (0.66, 0.66, 1, 1),
            )
        w.box(0, h, 0.005, l + 0.061, 0.123, 0.17, GOLD)
        w.box(0, 0.12, 0, l + 0.04, 0.24, 0.18, IRON)
        if i < 16:
            w.box(0, 4.46, -0.18, 0.36, 8.92, 0.24, IRON)
            # The Monster's narrow drink rail and the two rows of seats behind it.
            w.box(0, 9.04, -1.54, l + 0.08, 0.2, 2.93, IRON)
            rail(up(a, h), up(b, h))
            for k in range(5):
                seat(w, -l * 0.4 + k * l * 0.2, 9.14, -0.68, False)
                seat(w, -l * 0.4 + k * l * 0.2, 9.52, -2.06, False)
            w.box(0, 9.31, -2.28, l + 0.19, 0.41, 1.44, REED)
            w.box(0, 9.94, -2.96, l + 0.23, 0.92, 0.11, GREEN)
            if i == 1:
                sign(w, 0, 6.6, 0.18, 1.51, 0.87, "310")
            if i in (4, 12):
                sign(w, 0, 6.25, 0.18, l - 0.48, 1.61, "drive")
            if i % 4 == 2:
                w.rod((0, 9.29, -2.9), (0, 14.44, -2.9), 0.057, STONE)
                face(
                    [w.p(0, 14.36, -2.9), w.p(0, 13.2, -2.9), w.p(2.6, 13.91, -2.7)],
                    RED if i % 8 == 2 else BONE,
                )
        elif 21 <= i <= 26:
            w.box(0, 6.04, -0.02, l + 0.01, 5.7, 0.14, "173e37")
        elif i % 2 == 0 and i != 20:
            panel, width = between(a, at(i + 2))
            sign(
                panel,
                0,
                1.55,
                0.34,
                width - 0.21,
                2.51,
                ["356", "cafe", "drive", "park", "club"][i // 2 % 5],
            )
    # Inset hand-operated line score and large video board beyond right centre.
    w, L = between(at(6), at(10))
    sign(w, 0, 4.67, 0.34, L, 7.49, "score")
    for j in [-1, 1]:
        w.box(j * L / 2, 4.68, 0.35, 0.17, 7.82, 0.26, BONE)
        w.box(0, 4.68 + j * 3.8, 0.35, L + 0.29, 0.15, 0.24, BONE)

    w, L = between(at(29), at(35))
    for i in [-1, 0, 1]:
        w.box(i * L * 0.4, 9.7, -1.76, 0.49, 19.4, 0.61, IRON)
        w.box(i * L * 0.4, 2.5, -1.76, 1.28, 5, 1.3, "brick")
    for j in range(5):
        w.box(0, 7.8 + j * 2.4, -1.74, L, 0.23, 0.96, IRON)
    w.box(0, 12.13, -1.05, L + 0.62, 10.83, 0.84, INK)
    w.panel(0, 12.13, -0.591, L, 10.31, "screen")
    for sign0 in [-1, 1]:
        w.box(0, 12.13 + sign0 * 5.29, -0.49, L + 0.68, 0.19, 0.26, GOLD)
        w.box(sign0 * (L / 2 + 0.21), 12.13, -0.49, 0.2, 10.74, 0.26, GOLD)
    sign(w, 0, 19.52, -0.93, 15.4, 3.93, "park")
    sign(w, 0, 5.93, -0.93, 15.4, 1.56, "club")
    # Clock with applied indices.
    w.rod((0, 22.67, -1), (0, 22.67, -0.68), 1.66, IRON, 28, cap=True)
    w.rod((0, 22.67, -0.67), (0, 22.67, -0.59), 1.464, "lamp", 28, cap=True)
    for k in range(12):
        a = k * pi / 6
        w.rod(
            (sin(a) * 1.11, 22.67 + cos(a) * 1.11, -0.51),
            (sin(a) * 1.36, 22.67 + cos(a) * 1.36, -0.51),
            0.065,
            INK,
        )
    for x, y in [(0.35, 0.83), (-1.01, 0.29)]:
        w.rod((0, 22.67, -0.5), (x, 22.67 + y, -0.5), 0.091, INK)
    for s in [-1, 1]:
        x, _, z = radial(s * pi / 4, 94)
        w = Wall(x, z, -s * pi / 4)
        w.rod((0, 0, 0), (0, 17, 0), 0.125, GOLD, 9)
        w.rod((-s * 1.24, 3, 0), (-s * 1.24, 17, 0), 0.045, GOLD)
        for k in range(22):
            w.rod((0, 16.91 - k * 0.653, 0), (-s * 1.24, 16.91 - k * 0.653, 0), 0.023, GOLD, 4)
        light(Wall(x + s * 2.23, z - 9.73, -s * 0.68))
    for a in [100, 150, 210, 260]:
        x, _, z = radial(radians(a), 46)
        light(Wall(x, z, radians(a)))


def diamond():
    # Clay cut-outs, chalk and the grounds crew’s raked edges. The underlying
    # accepted turf, foul lines, bases, mound and all physics stay untouched.
    for x, z, r in [(0, 43, 3.67), (19.4, 23.6, 2.16), (-19.4, 23.6, 2.16), (0, 4.2, 2.21)]:
        for k in range(40):

            def circle(i, rad, x=x, z=z):
                return x + sin(i * tau / 40) * rad, 0.098, z + cos(i * tau / 40) * rad

            face(((x, 0.098, z), circle(k, r - 0.19), circle(k + 1, r - 0.19)), "b06c4a")
            face(
                (circle(k, r - 0.19), circle(k, r), circle(k + 1, r), circle(k + 1, r - 0.19)),
                ("b06c4a", "f6ebdb"),
            )
    for s in [-1, 1]:
        w = Wall(0, 43, -pi / 4 if s > 0 else -3 * pi / 4)
        face(
            [w.p(x, 0.087, z) for x, z in [(3.4, 1.09), (25.61, 1.09), (25.61, -1.09), (3.4, -1.09)]],
            "b06c4a",
        )
        for v in [-1, 1]:
            world.box(s * 0.99 + v * 0.595, 0.115, 43, 0.07, 0.014, 1.85, BONE)
            world.box(s * 0.99, 0.115, 43 + v * 0.89, 1.15, 0.014, 0.07, BONE)
        # On-deck circle and coaching box.
        for i in range(24):

            def pt(k, r, s=s):
                return s * 14 + r * sin(tau * k / 24), 0.022, 39 + r * cos(tau * k / 24)

            face((pt(i, 1.38), pt(i, 1.46), pt(i + 1, 1.46), pt(i + 1, 1.38)), BONE)
        for d in [2.6, 3.69]:
            w.box(23, 0.022, s * d, 4.5, 0.016, 0.078, BONE)
        w.box(25.23, 0.022, s * 3.145, 0.078, 0.016, 1.16, BONE)


def arrays():
    pos = np.array(P, "<f4")
    # Round the analytically constructed rim to the accepted single-precision extrema.
    for axis, extreme, measure in [(2, -85.10692596435547, min)]:
        old = measure(pos[:, axis])
        assert abs(old - extreme) < 0.0001, (old, extreme)
        pos[pos[:, axis] == old, axis] = extreme
    idx = np.array(I, "<u4").reshape(-1, 3)
    uv = np.array(UV, "<f4")
    tri = pos[idx]
    norm = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    length = np.linalg.norm(norm, axis=1)
    assert length.min() > 1.0e-8, tri[length.argmin()]
    n = np.empty_like(pos)
    t = np.empty((len(P), 4), "<f4")
    for j in range(3):
        n[idx[:, j]] = norm / length[:, None]
        t[idx[:, j], :3] = tri[:, 1] - tri[:, 0]
    t[:, 3] = -1
    t[:, :3] -= n * (n * t[:, :3]).sum(axis=1)[:, None]
    t[:, :3] /= np.linalg.norm(t[:, :3], axis=1)[:, None]
    assert np.isfinite(t).all()
    return {
        "POSITION": pos,
        "NORMAL": n,
        "TEXCOORD_0": uv,
        "TANGENT": t,
        "COLOR_0": np.array(C, "u1"),
        "indices": idx.reshape(-1),
    }


def blocks(doc, buf):
    return [
        buf[v.get("byteOffset", 0) : v.get("byteOffset", 0) + v["byteLength"]] for v in doc["bufferViews"]
    ]


def structure(doc):
    return next(m for m in doc["meshes"] if m["name"] == "fluor_field_structure")["primitives"][0]


def fingerprint(doc, buf):
    # Includes all indexed faces, order, attributes and exact floating-point coordinates.
    vals = blocks(doc, buf)
    digest = hashlib.sha256()
    for m in doc["meshes"]:
        if m["name"] == "fluor_field_structure":
            continue
        for pr in m["primitives"]:
            for a in [*pr["attributes"].values(), pr["indices"]]:
                digest.update(vals[doc["accessors"][a]["bufferView"]])
    return digest.hexdigest()


def encode(source):
    doc, buf = read_glb(source)
    views = blocks(doc, buf)
    pr = structure(doc)
    attrs = pr["attributes"]
    acc = doc["accessors"]
    if "COLOR_0" not in attrs:
        attrs["COLOR_0"] = len(acc)
        acc.append({"bufferView": len(views), "componentType": 5121, "normalized": True, "type": "VEC4"})
        doc["bufferViews"].append({"buffer": 0, "target": 34962})
        views.append(b"")
    for key, arr in arrays().items():
        slot = acc[attrs[key] if key != "indices" else pr["indices"]]
        if key == "POSITION":
            slot["min"] = [float(x) for x in arr.min(axis=0)]
            slot["max"] = [float(x) for x in arr.max(axis=0)]
            print("bounds", slot["min"], slot["max"])
        slot["count"] = len(arr)
        if key == "indices":
            slot["componentType"] = 5125
        views[slot["bufferView"]] = arr.tobytes()
    data = bytearray()
    for view, b in zip(doc["bufferViews"], views, strict=True):
        view["byteOffset"] = len(data)
        view["byteLength"] = len(b)
        data.extend(b)
        data.extend(bytes(-len(data) % 4))
    doc["buffers"][0]["byteLength"] = len(data)
    doc["asset"]["generator"] = "Sunday Rides / build_sunday_fluor.py"
    raw = json.dumps(doc, separators=(",", ":")).encode()
    raw += b" " * (-len(raw) % 4)
    return (
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(raw) + len(data), len(raw), b"JSON")
        + raw
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )


def check_seats(g, b):
    m = structure(g)
    pos = np.array(accessor(g, b, m["attributes"]["POSITION"]))
    idx = np.array(accessor(g, b, m["indices"])).reshape(-1, 3)
    p = pos[idx]
    # Lower front edges of seat pans are level, 0.492 m wide. Back is
    # 0.49 m behind and 0.04 m above this edge. Reconstruct chair centers.
    q = p[
        (abs(np.linalg.norm(p[:, 1] - p[:, 0], axis=1) - 0.492) < 1.0e-4)
        & (abs(p[:, 2, 1] - p[:, 1, 1] - 0.04) < 1.0e-4)
    ]
    centers = (q[:, 0] + q[:, 2]) / 2
    targets = []
    for row in range(8):
        for col in range(72):
            a = radians(70 + col * 220 / 71)
            radius = 25 + row * 1.9 - 0.035
            targets.append((radius * sin(a), 0.6 + row * 0.62 + 0.38, 43 - radius * cos(a)))
    errors = np.linalg.norm(np.array(targets)[:, None, :] - centers[None, :, :], axis=2)
    result = dict(
        fan_positions=len(targets),
        modeled_seats=len(centers),
        max_chair_error_m=float(errors.min(axis=1).max()),
        unique_assignments=len(np.unique(errors.argmin(axis=1))),
    )
    print("Drive alignment", result)
    assert result["max_chair_error_m"] < 0.00001 and result["unique_assignments"] == 576


def check(source, path):
    a, b = read_glb(source)
    d, e = read_glb(path / NAME_WITH_SUFFIX)
    assert (
        fingerprint(a, b)
        == fingerprint(d, e)
        == "7f57696500b2700761cddd564d25f613e82d6e3949760b1a042ba4699c1e13b1"
    )
    for model in (a, d):
        primitive = structure(model)
        bounds = model["accessors"][primitive["attributes"]["POSITION"]]
        assert bounds["min"] == [-86, 0, -85.10692596435547]
        assert bounds["max"][1:] == [25.399999618530273, 87.32618713378906]
        assert 75.5 <= bounds["max"][0] <= 77.6, bounds["max"]
    for key in ("nodes", "materials", "images", "textures", "samplers", "scenes"):
        assert a[key] == d[key]
    n = sum(
        d["accessors"][p["indices"]]["count"] // 3
        for m in d["meshes"]
        if not m["name"].endswith("-colonly")
        for p in m["primitives"]
    )
    assert 50000 <= n <= 150000, n
    check_seats(d, e)
    print("Visible triangles", n, "preserved arrays SHA256", fingerprint(d, e))
    for name in MAPS:
        with Image.open(path / f"{NAME}_{name}.png") as im:
            assert im.size == (1024, 1024) and im.mode == "RGB"
            im.verify()


NAME_WITH_SUFFIX = NAME + ".glb"
if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=SOURCE)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--check", type=Path)
    group.add_argument("--out", type=Path)
    args = parser.parse_args()
    if args.out:
        assert args.source.resolve() != (args.out / NAME_WITH_SUFFIX).resolve()
        args.out.mkdir(parents=True, exist_ok=True)
        for name, im in zip(MAPS, atlas(), strict=True):
            im.save(args.out / f"{NAME}_{name}.png")
        for step in [gate, bowl, lambda: wing(1), lambda: wing(-1), outfield, diamond]:
            step()
            print(step.__name__, len(I) // 3, np.min(P, axis=0), np.max(P, axis=0))
        (args.out / NAME_WITH_SUFFIX).write_bytes(encode(args.source))
    check(args.source, args.out or args.check)
