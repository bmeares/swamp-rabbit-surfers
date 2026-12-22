"""Build the Paris Mountain lookout over either generation of the v2 exports.

python3 assets-src/build_sunday_lookout.py [landmarks_directory]
Requires NumPy and Pillow with FreeType. Metres in Godot axes, +Z to the trail.
The local Fire Tower Trail research (game-v2-unreal, codex-0115 and fable-0103)
describes a stone foundation and chimney. The masonry, illustrated trail sign
and planting here are interpretations fitted to the four existing colliders.
"""

import argparse
import io
import itertools
import json
import struct
from math import cos, sin, tau
from pathlib import Path
from random import Random
from tempfile import NamedTemporaryFile

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from validate_assets import accessor, read_glb

GAME = Path(__file__).resolve().parents[1] / "game"
LANDMARKS = GAME / "assets/v2/landmarks"
NAME = "paris_mountain_fire_tower_ruin"
STONE = ["c2a68d", "907b6d", "b49780", "868088", "ab9691", "d5b596", "89766c", "bba287", "8d8588", "bea089"]
MORTAR = "625457"
FERN = ["6eaa51", "487e43", "a1bc4f", "609648", "37725a"]
PANEL = (1056, 800, 2016, 1428)


def sign():
    """Small park print. Bold shapes and type survive the 512px mobile import."""
    image = Image.new("RGB", (960, 628), "#ffe4ab")
    d = ImageDraw.Draw(image)
    pine, sun, rock = "#193f3c", "#ffbe53", "#673833"
    d.ellipse((84, 40, 314, 270), fill=sun)
    for k, color in enumerate(("#c48b68", "#748c81", "#3c7061", pine)):
        y = 278 + k * 76
        crest = [(x, y + int(55 * sin(x * 0.013 + 4 * k) + 24 * cos(x * 0.023))) for x in range(0, 965, 8)]
        d.polygon(crest + [(960, 628), (0, 628)], color)
    for x, y, s in ((40, 245, 74), (107, 402, 53), (373, 330, 83), (454, 395, 59)):
        for j in range(4):
            w = int(s * (0.45 + 0.18 * j))
            h = y + j * 54
            d.polygon([(x, h), (x - w, h + 120), (x + w, h + 120)], pine)
    # Splayed watchtower on the ridge, with a hip roof and sunlit windows.
    for j in range(3):
        y, w = 202 + j * 96, 55 + j * 18
        for side in (-1, 1):
            p = (235 + side * w, y)
            d.line([p, (235 + side * (w + 18), y + 96)], rock, 18)
            d.line([p, (235 - side * (w + 18), y + 96)], rock, 9)
        d.line([(235 - w, y), (235 + w, y)], rock, 12)
    d.rectangle((151, 106, 319, 192), rock)
    for x in (167, 218, 269):
        d.rectangle((x, 121, x + 34, 162), sun)
    d.polygon([(122, 113), (235, 47), (348, 113)], "#a74a34")
    d.rectangle((126, 184, 344, 205), rock)
    d.rounded_rectangle((420, 28, 934, 429), radius=32, fill=pine)
    fonts = GAME / "ui/fonts"

    def label(x, y, text, size, color, headline=False):
        path = "fraunces/Fraunces.ttf" if headline else "sourcesans3/SourceSans3.ttf"
        font = ImageFont.truetype(str(fonts / path), size)
        font.set_variation_by_axes([72, 780, 65, 1] if headline else [800])
        d.text((x, y), text, font=font, fill=color, anchor="mm")

    label(677, 88, "PARIS MOUNTAIN", 52, sun)
    label(677, 200, "Fire", 150, "#fff3cb", True)
    label(677, 339, "Tower", 142, "#fff3cb", True)
    d.rectangle((0, 490, 959, 627), pine)
    d.line((44, 508, 916, 508), sun, 6)
    label(480, 562, "OLD LOOKOUT SITE", 75, "#fff3cb")
    return image


def paint(path):
    # Use only spare cells below the legacy kit. Normal and ORM are neutral here.
    atlas = Image.open(path).convert("RGB")
    atlas.paste(sign(), PANEL)
    rng = Random(5921)
    for k in range(4):
        tile = Image.new("RGB", (256, 256), "#f8f5f2")
        d = ImageDraw.Draw(tile)
        for _ in range(115):
            x, y = rng.randrange(256), rng.randrange(256)
            w, h = rng.randrange(4, 76), rng.randrange(3, 21)
            d.polygon(
                [(x, y), (x + w, y - h // 2), (x + w // 2, y + h)],
                rng.choice(("#f1f0f0", "#e7e6e5", "#fffdf8")),
            )
        for _ in range(3 + k * 3):
            x, y = rng.randrange(256), rng.randrange(144, 260) if k < 3 else rng.randrange(256)
            hue = rng.choice(("#d6dcad", "#c4cdaa", "#e9e7c2", "#efc77b"))
            for _ in range(14):
                u, v = x + rng.randrange(-25, 26), y + rng.randrange(-15, 16)
                r = rng.randrange(2, 12)
                d.ellipse((u - r, v - r, u + r, v + r), hue)
        atlas.paste(tile, (1024 + 256 * k, 1536))
    atlas.paste("#ffffff", (1024, 1792, 2048, 2048))
    # A bare path at the centre. Drifts of oak litter darken the masonry bases.
    floor = Image.new("RGB", (1024, 1024), "#928559")
    d = ImageDraw.Draw(floor)
    for r, color in ((395, "#a17d56"), (283, "#b28a60"), (209, "#c2976a")):
        d.ellipse((512 - r, 490 - r, 512 + r, 490 + r), color)
        d.line([(501, 133), (475, 591), (562, 1024)], color, int(0.73 * r))
    for _ in range(5200):
        x, y = rng.randrange(1024), rng.randrange(1024)
        if abs(x - 512) < 84 and rng.random() < 0.78:
            continue
        c = rng.choice(("#815740", "#b86e3f", "#db974b", "#a7693f", "#dcb074", "#846338", "#ce7845"))
        dx, dy = rng.randint(-6, 6), rng.randint(-6, 6)
        d.polygon(
            [(x - dx, y - dy), (x - dy // 2, y + dx // 2), (x + dx, y + dy), (x + dy // 2, y - dx // 2)], c
        )
    # The summit rises through the level clearing. Shade the visible
    # approach with earth and broken patches of shade under the plants.
    dust = np.asarray(floor, dtype=float)
    vz, vx = np.mgrid[:1024, :1024]
    x, z = (vx - 512) / 43, (vz - 1280 + 768) / 43
    shade = 0.84 + 0.026 * np.sin(x * 3 + z) * np.sin(z * 4 - x * 0.9)
    for u, v, w in (
        (-2.3, 2.5, 1.7),
        (2.63, 2.6, 1.28),
        (0.9, 4, 0.84),
        (3.66, 5.4, 1.14),
        (6.5, 3.6, 1.65),
        (-3.4, 7.1, 1.3),
        (-5.9, 4.5, 1.36),
        (7.1, 5.9, 1.74),
    ):
        shade *= 1 - 0.4 * np.exp(-((x - u) ** 2 + (z - v) ** 2) / w**2)
    atlas.paste(Image.fromarray((dust * (np.rint(45 * shade[:, :, None]) / 45)).astype("u1")), (0, 768))
    buf = io.BytesIO()
    atlas.save(buf, format="PNG", compress_level=9)
    return buf.getvalue()


def rgb(hexcode):
    return np.array(list(bytes.fromhex(hexcode)), dtype=float)


class Mesh:
    def __init__(self, far, seed):
        self.r = Random(seed)
        self.far = far
        self.verts = []
        self.faces = []

    def face(self, points, color, shade=None, uv=None):
        i = len(self.verts)
        base = rgb(color)
        for j, p in enumerate(points):
            c = base if shade is None else base * shade[j]
            self.verts.append((*p, *(uv[j] if uv else (1408, 1920)), *c))
        for j in range(2, len(points)):
            self.faces.append((i, i + j - 1, i + j))

    def block(self, x, z, y, w, d, h, color=None, *, cap=False, angle=0, rough=0.187):
        """Dress a broken stone with clipped corners, a tilted bed and a worn lip."""
        stone = color is None
        if stone:
            color = self.r.choice(STONE)
        r = self.r.uniform
        c, s = cos(angle), sin(angle)
        rim = []
        for a, b in ((-1, -1), (-1, 1), (1, 1), (1, -1)):
            if self.far or not rough:
                rim.append((a * w / 2, b * d / 2))
                continue
            cut = min(w, d, h * 2) * rough * r(0.46, 1.55)
            p, q = (a * (w / 2 - cut), b * d / 2), (a * w / 2, b * (d / 2 - cut))
            rim.extend((p, q) if a == b else (q, p))
        lean = rough * r(-0.59, 0.59)

        def ring(t, f):
            return [
                (x + (a * c - b * s) * f, y + h * (t + lean * a / w), z + (a * s + b * c) * f) for a, b in rim
            ]

        # Omit the second chamfer ring on buried and ground-level stones.
        lip = rough and not self.far and (cap or (stone and y + h > 0.23 and z > -0.55))
        low, high = ring(0, 1), ring(1, 0.935 if lip else 1)
        mid = ring(0.84, 1) if lip else high
        for i in range(len(low)):
            j = (i + 1) % len(low)
            uv = None
            if stone or cap:
                u = 1024 + 256 * (self.r.randrange(4) if stone else 2)
                uv = [(u + 20, 1770), (u + 236, 1770), (u + 236, 1556), (u + 20, 1556)]
            self.face([low[i], low[j], mid[j], mid[i]], color, (0.70, 0.70, 1, 1), uv)
            if lip:
                self.face([mid[i], mid[j], high[j], high[i]], color, (0.96, 0.96, 1.06, 1.06))
        self.face(high, color)
        if (y > 0.82 or cap) and not self.far and color != MORTAR:
            self.face(low[::-1], color, [0.51] * len(low))

    def course(self, x, z, y, w, d, h, n, across=False):
        # Split beds at different points on adjacent courses. The dark inset
        # hearting seals cracks without filling the opening of the fireplace.
        if self.far:
            n = max(1, n // 2)
        if n > 1 and y > 0.01:
            self.block(
                x,
                z,
                y - 0.004,
                w * 0.89 if not across else d * 0.86,
                d * 0.86 if not across else w * 0.89,
                h * 0.81,
                MORTAR,
                rough=0,
            )
        ends = [-w / 2] + [w * ((i + self.r.uniform(-0.22, 0.22)) / n - 0.5) for i in range(1, n)] + [w / 2]
        for a, b in itertools.pairwise(ends):
            length = b - a - 0.009
            depth = d * self.r.uniform(0.89, 1.045)
            u = (a + b) / 2
            if across:
                self.block(x, z + u, y, depth, length, h * 1.015)
            else:
                self.block(x + u, z, y, length, depth, h * 1.015)

    def arrays(self, bounds):
        a = np.asarray(self.verts)
        xyz = a[:, :3]
        # Match the original extrema of this specific surface, including the
        # independently authored distance variant. No hidden bounds geometry.
        lo, hi = np.array(bounds)
        span = np.ptp(xyz, axis=0)
        xyz[:] = lo + (xyz - xyz.min(0)) * (hi - lo) / np.where(span == 0, 1, span)
        t = np.array(self.faces)
        p, q, r = xyz[t].transpose(1, 0, 2)
        area = np.cross(q - p, r - p)
        assert np.linalg.norm(area, axis=1).min() > 1e-10
        normal = np.zeros_like(xyz)
        for col in t.T:
            np.add.at(normal, col, area)
        normal /= np.linalg.norm(normal, axis=1)[:, None]
        tangent = np.cross([0, 1, 0], normal)
        tangent[np.abs(normal[:, 1]) > 0.99999999] = (1, 0, 0)
        tangent -= normal * (normal * tangent).sum(1)[:, None]
        tangent /= np.linalg.norm(tangent, axis=1)[:, None]
        color = np.rint(255 * (np.clip(a[:, 5:], 0, 255) / 255) ** 1.32)
        data = np.c_[xyz, normal, a[:, 3:5] / 2048, tangent, color].astype("<f4")
        # Compact shared edges and index in order of first use.
        _, ix, inv = np.unique(data, axis=0, return_index=True, return_inverse=True)
        order = np.argsort(ix)
        data = data[ix[order]]
        idx = np.argsort(order)[inv.ravel()[t.ravel()]]
        return {
            "POSITION": data[:, :3],
            "NORMAL": data[:, 3:6],
            "TEXCOORD_0": data[:, 6:8],
            "TANGENT": np.c_[data[:, 8:11], np.ones(len(data))],
            "COLOR_0": np.c_[data[:, 11:], np.full(len(data), 255)],
        }, idx


def foundations(m):
    # Three orphaned piers and a broken return on each side of the old roadbed.
    for x, z, h in ((2.6, -2.6, 0.81), (-2.6, -2.6, 0.69), (2.6, 2.6, 0.73)):
        m.course(x, z, 0, 1.53, 1.45, 0.20, 3)
        m.course(x, z, 0.19, 1.25, 1.18, (h - 0.27) * 0.53, 2)
        m.course(x, z, 0.19 + (h - 0.27) * 0.53, 1.14, 1.12, (h - 0.27) * 0.47, 2, True)
        m.block(x, z, h - 0.08, 1.17, 1.14, 0.09, "ccb99e", cap=True)
        m.block(x, z, h, 0.55, 0.51, 0.052, "653e35", rough=0)
        if m.far:
            continue
        for a in (-0.18, 0.18):
            for b in (-0.17, 0.17):
                m.block(x + a, z + b, h + 0.047, 0.066, 0.066, 0.087, "a65432", angle=0.32, rough=0)
        if z > 0 or x < 0:
            m.block(x, z, h + 0.048, 0.15, 0.18, 0.18, "834029", angle=-0.29, rough=0)
    # Small offset hearth with deep jambs, soot-blackened back and one
    # fieldstone lintel. The upper stack continues in the old tall surface.
    top = 0.95 if m.far else 1.07
    m.course(-2.35, 2.44, 0, 1.92, 1.47, 0.19, 3)
    m.block(-2.30, 2.07, 0.17, 1.42, 0.4, 0.73, "3e3335", rough=0)
    m.block(-2.32, 2.57, 0.18, 1.05, 0.9, 0.29, "55464a", rough=0)
    if not m.far:
        m.course(-2.32, 3.042, 0.175, 1.34, 0.63, 0.272, 3)
        m.block(-2.32, 2.59, 0.434, 1.08, 0.87, 0.052, "493837", rough=0)
        # The back of the firebox shows a few courses of sooted brick.
        for i in range(4):
            for j in range(5):
                x = -2.86 + j * 0.25 + (i % 2) * 0.12
                if x > -1.79:
                    continue
                y = 0.487 + 0.098 * i
                m.face(
                    [
                        (x - 0.12, y, 2.28),
                        (x + 0.12, y, 2.28),
                        (x + 0.12, y + 0.092, 2.28),
                        (x - 0.12, y + 0.092, 2.28),
                    ],
                    ("794438", "683c34", "5d3735", "593538")[(j + i) % 4],
                    (0.61, 0.61, 0.97, 0.97),
                )
        m.block(-2.32, 3.103, 0.43, 1.26, 0.408, 0.067, "927962", cap=True)
    for x in (-3, -1.64):
        for i in range(3):
            m.block(
                x, 2.45, 0.18 + i * (top - 0.41) / 3, 0.454 - 0.03 * i, 1.06 - i * 0.065, (top - 0.41) / 3
            )
    m.block(-2.32, 2.39, top - 0.24, 1.78, 1.07, 0.24, "b19985", cap=True)
    m.block(-2.32, 2.8, top - 0.24, 1.07, 0.19, 0.063, "514040", rough=0)
    for x, z, w, h in ((-2.73, -0.22, 3.39, 0.285), (2.68, -0.85, 2.17, 0.29), (2.68, 1.38, 1.01, 0.22)):
        m.course(x, z, 0, w, 0.57, h, round(w / 0.49), True)
        m.course(x, z - w * 0.16, h - 0.01, w * 0.64, 0.51, h * 0.93, round(w / 0.75), True)
        if w > 3:
            m.course(x, z - 1, h * 1.9, 1.18, 0.47, 0.21, 2, True)
    # Interrupted rear wall and the first tread of the old stair.
    m.course(-1.3, -2.66, 0, 1.23, 0.6, 0.24, 2)
    m.course(1.54, -2.66, 0, 0.9, 0.55, 0.17, 2)
    m.course(0.86, 4.04, 0, 1.58, 0.81, 0.135, 3)
    if not m.far:
        m.course(-3.98, 2.58, 0.0, 1.52, 0.65, 0.3, 3)
        m.course(-3.98, 2.58, 0.292, 1.5, 0.62, 0.3, 3)
        m.course(-3.98, 2.58, 0.579, 1.48, 0.59, 0.253, 3)
        m.course(-3.71, 2.58, 0.82, 0.95, 0.54, 0.221, 2)
        m.course(3.93, 2.62, 0, 1.27, 0.56, 0.21, 2)
        m.course(3.78, 2.62, 0.2, 0.97, 0.49, 0.188, 2)
        # A spalled joint through the front lintel.
        for x, y, dx, dy in (
            (-2.79, 1.066, 0.051, -0.089),
            (-2.739, 0.977, -0.034, -0.049),
            (-2.773, 0.928, 0.082, -0.096),
        ):
            m.face(
                [
                    (x, y, 2.929),
                    (x + dx, y + dy, 2.929),
                    (x + dx + 0.009, y + dy, 2.929),
                    (x + 0.013, y, 2.929),
                ],
                "624d42",
            )
    if not m.far:
        for x, z in (
            (-5.2, -0.3),
            (5.2, -1),
            (-3.5, -5.1),
            (-0.68, 5.42),
            (-2, 3.47),
            (3.6, 3.2),
            (1.3, -2),
            (-1.6, -1.3),
            (1.5, 3.4),
            (-1.2, 2.9),
            (3.9, 2.88),
        ):
            m.block(x, z, 0, 0.36, 0.31, m.r.uniform(0.10, 0.27), angle=m.r.random() * 2)


def chimney(m):
    # A slipped shoulder, a slate drip course and an uneven, partly open flue.
    y = 0.94 if m.far else 1.05
    tip = 3.52 if m.far else 3.58
    for i, (w, d, n) in enumerate(((1.14, 0.93, 3), (1.04, 0.88, 2), (0.92, 0.81, 2), (0.86, 0.76, 2))):
        h = (1.88 - y) / (4 - i)
        m.course(-2.14 - i * 0.036, 2.20, y, w, d, h, n)
        y += h
    m.block(-2.25, 2.21, 1.86, 0.91, 0.83, 0.105, "907a6a", cap=True)
    y = 1.96
    for i in range(6):
        h = (0.18, 0.239, 0.192, 0.15, 0.215, 0.21)[i]
        m.course(-2.277 + 0.017 * sin(i), 2.224, y, 0.72, 0.69, h, 2, bool(i % 2))
        y += h
    m.block(-2.285, 2.23, y - 0.026, 0.814, 0.809, 0.111, "ab9482", cap=True)
    m.block(-2.285, 2.23, y + 0.074, 0.51, 0.51, 0.022, "32292f", rough=0)
    for x, z, w, d, h in (
        (-2.55, 2.23, 0.209, 0.716, 0.195),
        (-2, 2.23, 0.21, 0.71, 0.13),
        (-2.28, 2.46, 0.36, 0.208, 0.115),
        (-2.28, 1.97, 0.37, 0.2, tip - y - 0.08),
    ):
        m.block(x, z, y + 0.08, w, d, h)
    # The surviving iron angle and its broken brace, diagonally opposite.
    base = 0.802 if m.far else 0.65
    m.block(2.52, -2.54, base, 0.17, 0.16, 2.065 - base, "873e29", rough=0)
    m.block(2.53, -2.61, base, 0.261, 0.047, 2.14 - base, "b55830", rough=0)
    m.block(2.565, -2.55, 1.37, 0.27, 0.21, 0.218, "613b36", rough=0)
    m.face([(2.49, 1.4, -2.54), (2.49, 1.53, -2.54), (1.92, 1.93, -2.54), (1.92, 1.79, -2.54)], "a75231")
    m.face([(1.92, 1.79, -2.55), (1.92, 1.93, -2.55), (2.49, 1.53, -2.55), (2.49, 1.4, -2.55)], "894433")
    if not m.far:
        m.face([(2.49, 1.53, -2.54), (2.49, 1.53, -2.55), (1.92, 1.93, -2.55), (1.92, 1.93, -2.54)], "bd7846")
        m.face([(1.92, 1.79, -2.54), (1.92, 1.93, -2.54), (1.92, 1.93, -2.55), (1.92, 1.79, -2.55)], "6d3c35")
        for y in (1.279, 1.411, 1.505):
            m.block(2.529, -2.44, y, 0.055, 0.046, 0.053, "b86839", rough=0)
        for x, y, z, w in (
            (-2.41, 1.943, 2.537, 0.43),
            (-2.398, 3.226, 2.236, 0.52),
            (-2.1, 1.255, 2.58, 0.38),
            (-2.36, 2.53, 2.543, 0.245),
        ):
            rock(m, x, z, y, w / 2, 0.104, 0.063, "899842", 6)
        # Two trails of heart-shaped leaves follow the exposed mortar beds.
        ivy(m, -2.47, 3.26, 2.663, 0.66, 0.089)
        ivy(m, -2.08, 1.97, 2.675, 0.69, 0.104)
        ivy(m, -1.805, 1.28, 2.65, 0.26, 0.079)


def ivy(m, x, y, z, drop, size):
    n = round(drop / (size * 0.7))
    for i in range(n):
        u, v = x + 0.041 * sin(i * 0.88), y - drop * i / n
        a, b = x + 0.041 * sin((i + 1) * 0.88), y - drop * (i + 1) / n
        m.face([(u, v, z), (a, b, z), (a + 0.014, b, z), (u + 0.014, v, z)], "546337")
        side = 1 if i % 2 else -1
        w = size * (1.15 - 0.44 * i / n)
        u += w * side * 0.6
        t = z + 0.008 + 0.004 * (i % 3)
        edge = [
            (u - w * 0.74, v - w * 0.31, t),
            (u + side * w * 0.24, v - w * 1.28, t + 0.017),
            (u + w * 0.74, v - w * 0.31, t),
            (u + w * 0.51, v + w * 0.23, t),
            (u, v, t),
            (u - w * 0.48, v + w * 0.23, t),
        ]
        c = m.r.choice(("99b638", "729441", "a0b948", "4e843f", "618732"))
        for j in range(6):
            m.face([edge[j - 1], edge[j], (u, v - w * 0.38, t + 0.033)], c, (0.87, 0.87, 1.12))


def rock(m, x, z, y, w, d, h, color, n):
    # Low fractured ledges. One continuous ring keeps the overhangs closed.
    edge = []
    for i in range(n):
        a = -tau * i / n
        r = m.r.uniform(0.87, 1.11)
        edge.append((w * cos(a) * r, d * sin(a) * r))
    low = [(x + u, y, z + v) for u, v in edge]
    mid = [(x + u * 0.94, y + h * m.r.uniform(0.48, 0.81), z + v * 0.95) for u, v in edge]
    top = [(x + u * 0.72, y + h, z + v * 0.68) for u, v in edge]
    for i in range(n):
        j = (i + 1) % n
        a = low if m.far else mid
        if not m.far:
            m.face([low[i], low[j], mid[j], mid[i]], color, (0.53, 0.53, 0.89, 0.89))
        m.face([a[i], a[j], top[j], top[i]], color, (0.79, 0.79, 1.03, 1.03))
    m.face(top, color)


def ledge(m):
    for i, (x, z, w, d, h) in enumerate(
        (
            (0.4, -8.4, 3.91, 2.49, 0.81),
            (-3, -7.42, 2.05, 1.59, 0.64),
            (3.8, -7.13, 1.67, 1.6, 0.62),
            (1.4, -10.31, 2.74, 1.52, 0.45),
            (-4.6, -2.25, 0.8, 0.72, 1.19),
            (5.78, -3.43, 1.19, 1.16, 0.79),
            (-1.7, -10.29, 1.35, 0.85, 0.64),
            (-5.71, 4.51, 1.12, 1.2, 0.56),
            (6.59, 3.63, 1.24, 1.14, 0.54),
            (-7.61, 0.23, 0.65, 0.61, 0.37),
            (7.54, -0.92, 0.71, 0.48, 0.32),
        )
    ):
        if m.far and i > 5:
            break
        rock(m, x, z, 0, w, d, h, ("ad9e93", "958c89", "baaa92", "8b8079")[i % 4], 10 if i == 0 else 7)
        if not m.far and i in (0, 2, 4, 5, 7, 8):
            for j in range(2):
                a = j * 2.1 + 0.76
                rock(
                    m,
                    x + w * cos(a),
                    z + d * sin(a),
                    0,
                    0.34 * w,
                    0.34 * d,
                    h * (0.26 + 0.13 * j),
                    m.r.choice(STONE),
                    6,
                )
            if i != 4:
                rock(m, x - 0.42 * w, z + 0.31 * d, h - 0.04, 0.24 * w, 0.32 * d, 0.075, "809044", 7)


def clearing(m):
    n = 22 if m.far else 52

    def point(i, f):
        angle = -tau * (i % n) / n
        r = f * (9.7 + 0.78 * sin(angle * 3) + 0.44 * sin(angle * 7))
        return (r * cos(angle), 0.02 + 0.01 * f, r * sin(angle))

    def surface(pts, shade):
        m.face(pts, "ffffff", shade, [(512 + x * 43, 1280 + z * 43) for x, y, z in pts])

    for i in range(n):
        surface([(0, 0.02, 0), point(i, 0.63), point(i + 1, 0.63)], (1, 1, 1))
        surface([point(i, 0.63), point(i, 1), point(i + 1, 1), point(i + 1, 0.63)], (1, 0.82, 0.82, 1))


def rosette(m, x, z, y, size, count):
    """Folded, arching leaves. Both sides read against the sky from below."""
    phase = m.r.random() * tau
    for i in range(count):
        a = i * 2.40 + phase
        u, v = cos(a), sin(a)
        length = size * m.r.uniform(0.54, 1)
        h = size * m.r.uniform(0.45, 1.07)
        color = m.r.choice(FERN)

        def point(t, k, b, length=length, h=h, u=u, v=v):
            return (x + length * (u * t - v * k), y + h * b, z + length * (v * t + u * k))

        p = point(0, 0, 0)
        tip = point(1, 0, 0.72)
        left, right = point(0.55, -0.174, 0.83), point(0.55, 0.174, 0.83)
        vein = point(0.54, 0, 0.97)
        m.face([p, right, vein], color, (0.46, 0.8, 1.07))
        m.face([p, vein, left], color, (0.46, 1.07, 0.86))
        m.face([left, vein, tip], color, (0.86, 1.07, 1.15))
        m.face([vein, right, tip], color, (1.07, 0.8, 1.15))
        m.face([p, left, tip, right], color, (0.52, 0.79, 0.87, 0.76))


def flowers(m, x, z, y, size):
    for i in range(5):
        a = i * 2.4
        u, v = x + size * cos(a) * 0.24, z + size * sin(a) * 0.24
        h = y + size * m.r.uniform(0.53, 0.8)
        # Tilted white to blush-pink laurel cups with honey-coloured centres.
        rim = [
            (u + 0.149 * size * cos(t), h - 0.12 * size * sin(t), v + 0.155 * size * sin(t))
            for t in (k * tau / 5 for k in range(5))
        ]
        for j in range(5):
            m.face(
                [rim[j], rim[j - 1], (u, h - size * 0.049, v)],
                ("ffd9c9", "fff2cf", "fda898")[i % 3],
                (1, 1, 0.66),
            )
        m.face(
            [
                (u, h + size * 0.05, v - size * 0.04),
                (u - size * 0.05, h - size * 0.036, v + size * 0.054),
                (u + size * 0.05, h - size * 0.036, v + size * 0.054),
            ],
            "ffb63e",
        )
        m.face(
            [(u - size * 0.011, h - size * 0.55, v), (u + size * 0.011, h - size * 0.55, v), (u, h, v)],
            "5d813e",
        )


def understory(m):
    spots = [(-4.6, -8.8, 1.17), (5.2, -8.02, 1.03), (-6.65, -4.8, 1.24), (7.24, -1.86, 1.04)]
    if not m.far:
        spots += [
            (-7.6, 2, 0.97),
            (6.9, 5.65, 1.01),
            (-3.7, 7.32, 0.83),
            (4.4, -9.82, 0.65),
            (-3.9, 2.47, 0.79),
            (3.89, 2.2, 0.74),
            (4.45, 5.28, 0.57),
            (2.71, 4.96, 0.39),
            (-1.41, 1.97, 0.74),
            (3.36, -2.9, 0.69),
            (-6.36, 3.34, 0.54),
            (1.77, -3.2, 0.71),
            (-3.85, 3.5, 0.63),
            (-1.03, 2.85, 0.55),
            (2.14, -0.48, 0.59),
            (4.2, 2.34, 0.63),
        ]
    for j, (x, z, s) in enumerate(spots):
        for i in range(1 if z < -2 else 2):
            a = 2.1 * i + j
            w = s * (0.73 if i else 0.8)
            u, v = x + s * 0.46 * cos(a), z + s * 0.45 * sin(a)
            h = s * (0.93 if not i else 0.61)
            if j in (8, 12, 14, 15):
                h += 0.34
            rock(m, u, v, 0, w, w * 0.93, h, ("487842", "709442", "59853d", "3c7150")[(i + j) % 4], 6)
            if not m.far and i == 0 and z > -1.5:
                rosette(m, u, v, h * 0.68, w * 0.88, 6)
                if j % 3:
                    flowers(m, u, v, h * 0.8, w * 0.89)
    if not m.far:
        for x, z, s, y in (
            (-2.99, 3.1, 0.49, 0.39),
            (-1.47, 3.04, 0.53, 0.29),
            (-2.25, 3.6, 0.39, 0.235),
            (1.81, 2.67, 0.47, 0.02),
            (2.5, 3.49, 0.43, 0),
            (3.02, 3.4, 0.32, 0.02),
            (3.1, 5.32, 0.31, 0),
            (4.3, 5.53, 0.34, 0),
            (-4.76, 2.29, 0.44, 0.03),
            (-1.55, -2.5, 0.45, 0.32),
            (2.28, -1.84, 0.48, 0.17),
            (3.36, 0.43, 0.42, 0.02),
            (-3.1, 0.3, 0.65, 0.54),
            (-3.24, 1.96, 0.54, 0.51),
            (3.43, 1.06, 0.61, 0.02),
            (-0.81, 2.3, 0.53, 0.36),
            (-1.11, 3.3, 0.52, 0.22),
            (-3.46, 3.23, 0.58, 0.48),
            (-3.93, 3.39, 0.47, 0.47),
            (-2.48, 3.44, 0.31, 0.36),
            (1.68, 4.04, 0.25, 0.05),
        ):
            rosette(m, x, z, y, s, 7)
            if s > 0.4:
                flowers(m, x, z, y, s)


BUILD = {
    "footings": foundations,
    "leg_stubs": chimney,
    "clearing": clearing,
    "outcrop": ledge,
    "shrubs": understory,
}


def model(path, far):
    doc, src = read_glb(path)
    views, access = [], []
    buf = bytearray()

    def pack(spec, data):
        views.append({"buffer": 0, "byteOffset": len(buf), "byteLength": len(data)})
        access.append(dict(spec, bufferView=len(views) - 1))
        buf.extend(data)
        buf.extend(bytes(-len(buf) % 4))
        return len(access) - 1

    def copy(i):
        spec = doc["accessors"][i]
        view = doc["bufferViews"][spec["bufferView"]]
        start = view.get("byteOffset", 0)
        assert "byteStride" not in view
        return pack(spec, src[start : start + view["byteLength"]])

    def store(a, dtype="<f4", **kw):
        kind = "SCALAR" if a.ndim == 1 else "VEC" + str(a.shape[1])
        component = {"<f4": 5126, "<u2": 5123, "u1": 5121}[dtype]
        return pack(dict(type=kind, count=len(a), componentType=component, **kw), a.astype(dtype).tobytes())

    for i, mesh in enumerate(doc["meshes"]):
        name = mesh["name"]
        (p,) = mesh["primitives"]
        attrs = p["attributes"]
        if name not in BUILD:
            if name == "interpretive_sign":
                # Replace the old panel UVs from positions, preserving the wood frame.
                uv = np.array(accessor(doc, src, attrs["TEXCOORD_0"]))
                xyz = np.array(accessor(doc, src, attrs["POSITION"]))
                mask = ((uv[:, 0] > 0.75) & (uv[:, 0] < 0.875) & (uv[:, 1] < 0.125)) | (uv[:, 1] > 0.35)
                assert mask.sum() == 4
                a, b, c, d = PANEL
                uv[mask, 0] = np.where(xyz[mask, 0] < 3.6, a, c) / 2048
                uv[mask, 1] = np.where(xyz[mask, 1] > 0.98, b, d) / 2048
            p["attributes"] = {
                k: store(uv) if name == "interpretive_sign" and k == "TEXCOORD_0" else copy(j)
                for k, j in attrs.items()
            }
            p["indices"] = copy(p["indices"])
            continue
        spec = doc["accessors"][attrs["POSITION"]]
        m = Mesh(far, 1275 + i)
        BUILD[name](m)
        a, idx = m.arrays((spec["min"], spec["max"]))
        assert idx.max() < 65536
        p["attributes"] = {
            "POSITION": store(a["POSITION"], min=spec["min"], max=spec["max"]),
            "NORMAL": store(a["NORMAL"]),
            "TEXCOORD_0": store(a["TEXCOORD_0"]),
            "TANGENT": store(a["TANGENT"]),
            "COLOR_0": store(a["COLOR_0"], "u1", normalized=True),
        }
        p["indices"] = store(idx, "<u2")

    doc.update(accessors=access, bufferViews=views, buffers=[{"byteLength": len(buf)}])
    doc["asset"]["generator"] = "Sunday Rides / Paris Mountain"
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    return (
        struct.pack("<4sIII4s", b"glTF", 2, len(js) + len(buf) + 28, len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(buf), b"BIN\0")
        + buf
    )


def outputs(directory):
    for far in (False, True):
        path = directory / (NAME + ("_lod1" if far else "") + ".glb")
        yield path, model(path, far)
    path = directory / (NAME + "_albedo.png")
    yield path, paint(path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=LANDMARKS)
    for path, blob in list(outputs(parser.parse_args().directory)):
        if path.read_bytes() != blob:
            with NamedTemporaryFile(dir=path.parent, delete=False) as f:
                f.write(blob)
            tmp = Path(f.name)
            tmp.chmod(0o644)
            tmp.replace(path)
        print(path.name, len(blob), "bytes")
