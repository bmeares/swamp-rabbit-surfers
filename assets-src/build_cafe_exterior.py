"""Swamp Rabbit Cafe & Grocery • Cedar Lane Road.

Run python assets-src/build_cafe_exterior.py after the original build_cafe.py
export or directly on an existing v2 cafe (safe to repeat). Keeps its gameplay
nodes, collider buffers, material and texture paths. Requires NumPy, Pillow,
fontTools and Shapely >= 2.1. All lettering uses the game's Source Sans 3.

Reference views include local DJI sheet 231dc3e175 (courtyard
sails), codex-cafe-current-reference.jpg (rafters, hatch and lights), Bikabout
Taste of Greenville (pink rooftop bike, lettering and masonry), HappyCow
74366_291378 (painted cow), Bon Appetit (yellow door). Original geometry
and procedural paint only. Metres, +x right from the trail, +y into the shop,
+z up. The export maps these axes to Godot -X, +Z, +Y.
"""

import hashlib
import itertools
import json
import random
import struct
from functools import lru_cache
from math import cos, pi, sin, tau
from pathlib import Path
from tempfile import NamedTemporaryFile

import numpy as np
from fontTools.pens.basePen import BasePen
from fontTools.ttLib import TTFont
from PIL import Image, ImageDraw, ImageFont
from shapely import Polygon, constrained_delaunay_triangles, orient_polygons

GAME = Path(__file__).resolve().parents[1] / "game"
FONT = GAME / "ui/fonts/sourcesans3/SourceSans3.ttf"
DIR = GAME / "assets/v2/landmarks"
ID = "swamp_rabbit_cafe"
GLB = DIR / (ID + ".glb")
X, Y, Z = np.eye(3)
rng = random.Random(205)
cream, ivory, sun, gold = "fff3ce", "fffdf0", "ffce52", "ee9231"
rose, tomato, wine, berry = "ff4772", "ec5436", "80352e", "b63a4c"
pine, jade, mint, leaf, lime = "164542", "208272", "85dbc0", "568836", "b5d455"
ink, steel, iron, bark = "26343c", "a8b6b2", "55616a", "603734"
cedar, honey, toast = "c97b43", "f7b960", "975030"
tables = [(x, y) for x in (6.9, 0.5, -6.6) for y in (-4.4, -7.2)]
posts = [-9.2, -4.6, 0, 4.6, 9.2]
# Two banks with a straight riding aisle from the bakery window.
# Godot X is mirrored here. See coffee_patio.gd.
racks = [8.15, 6.75, 1.35, -0.05, -1.45, -2.85, -4.25]
planters = [-10.7, 10.7]

# Coordinates in the 1024px in-game albedo. The other three maps have
# progressively lower import limits. Keep bright cells well inside their gutters.
tiles = {
    "brick": (0, 0, 384, 256),
    "wood": (384, 0, 384, 128),
    "plank": (384, 128, 384, 128),
    "glass": (768, 0, 256, 256),
    "ground": (0, 256, 640, 320),
    "white": (640, 256, 64, 64),
    "lamp": (704, 256, 64, 64),
    "metal": (768, 256, 64, 64),
    "lit": (832, 256, 64, 64),
    "soft": (896, 256, 64, 64),
    "letter": (960, 256, 64, 64),
    "menu": (640, 320, 192, 256),
    "poster": (832, 320, 192, 256),
    "name": (0, 576, 640, 96),
    "pickup": (640, 576, 256, 96),
    "address": (896, 576, 128, 96),
    "cafe": (0, 672, 256, 112),
    "local": (256, 672, 256, 112),
    "open": (512, 672, 144, 112),
    "loaf": (656, 672, 184, 112),
    "farm": (840, 672, 184, 112),
    "shelves": (0, 784, 512, 240),
    "produce": (512, 784, 512, 240),
}


@lru_cache(None)
def font(size, weight):
    f = ImageFont.truetype(str(FONT), size)
    f.set_variation_by_axes([weight])
    return f


def label(draw, xy, text, size, color=cream, weight=800):
    draw.text(xy, text, font=font(size, weight), fill="#" + color, anchor="mm")


def atlas():
    noise = np.random.default_rng(205)
    paint = Image.new("RGB", (1024, 1024), "white")
    glow = Image.new("RGB", paint.size)
    orm = Image.new("RGB", paint.size, (255, 207, 0))
    relief = np.zeros((1024, 1024), float)
    for key, (x, y, w, h) in tiles.items():
        panel = Image.new("RGB", (w, h), "white")
        d = ImageDraw.Draw(panel)
        u, v = np.meshgrid(np.arange(w), np.arange(h))
        if key == "brick":
            # Thin ochre joints and misfired faces. Continuous running bond.
            for row in range(20):
                for i in range(-1, 13):
                    a = i * 32 + 16 * (row % 2)
                    b = round(row * 12.8)
                    c = round((row + 1) * 12.8) - 1
                    d.rectangle((a, b, a + 31, c), "#e1ad89")
                    d.rectangle(
                        (a + 1, b + 1, a + 31, c),
                        rng.choice(
                            ["#bd6040", "#c36944", "#b75637", "#b3563c", "#cb6b49", "#ae5340", "#c2603c"]
                        ),
                    )
                    d.line((a + 1, c, a + 31, c), "#95452f")
            relief[y : y + h, x : x + w] = ((v % 12.8 > 2) & ((u + 16 * (v // 12.8)) % 32 > 2)) * 0.4
        if key in ("wood", "plank"):
            phase = v + 1.2 * np.sin(u * 0.051 + v * 0.23) + 2.1 * np.sin(u * 0.02 + v * 0.35)
            grain = 7 * np.sin(phase * 1.71) + 5 * np.cos(phase * 3.51) + 3 * np.sin(phase * 0.37)
            a = grain[:, :, None] + [242, 217, 188]
            if key == "plank":
                a[v % 32 < 2] = [155, 106, 86]
                a[v % 32 == 2] = [255, 236, 198]
            panel = Image.fromarray(np.clip(a, 0, 255).astype("uint8"))
            relief[y : y + h, x : x + w] = grain * 0.016
        if key == "glass":
            # Sky at the top of each sash and tree silhouettes at its foot.
            s = np.clip(v / 212, 0, 1)[:, :, None]
            a = np.array([45, 74, 99]) * (1 - s) + [146, 195, 203] * s
            a += ((u + v * 0.44) % 174 < 31)[:, :, None] * 18
            panel = Image.fromarray(a.astype("uint8"))
            d = ImageDraw.Draw(panel)
            for i in range(45):
                k = rng.randrange(w)
                r = rng.randrange(15, 54)
                d.ellipse(
                    (k - r, h - r - rng.randrange(36), k + r, h + 60),
                    rng.choice(["#355661", "#426976", "#446169"]),
                )
        if key == "ground":
            # Recesses are baked into the one walkable plane. No extra decals.
            for j in range(38):
                for i in range(-1, 37):
                    a = 18 * i + (j % 2) * 9
                    b = j * 9
                    col = rng.choice(["#e4c4a6", "#dfbb9f", "#e6cba9", "#d9b795", "#edcfae"])
                    d.rectangle((a, b, a + 17, b + 8), "#b0927a")
                    d.rectangle((a + 1, b + 1, a + 17, b + 8), col)
            xx = (u - 320) / 25
            yy = (v - 160) / 28
            shade = 1 - 0.31 * np.exp(-np.abs(yy - 5) * 2)

            def shadow(cx, cy, sx, sy, intensity, shade=shade, xx=xx, yy=yy):
                shade[:] -= intensity * np.exp(-(((xx - cx) / sx) ** 2) - ((yy - cy) / sy) ** 2)

            for cx, cy in tables:
                shadow(cx, cy + 7, 1.35, 0.94, 0.26)
                for i in [-1, 1]:
                    for j in [-1, 1]:
                        shadow(cx + i * 0.76, cy + 7 + j * 0.68, 0.18, 0.18, 0.39)
            for cx in posts:
                shadow(cx, -1.6, 0.25, 0.25, 0.5)
            for cx in planters:
                shadow(cx, 0.6, 0.85, 1.14, 0.52)
            for cx in racks:
                for i in (-1, 1):
                    shadow(cx + i * 0.35, -3.7, 0.17, 0.16, 0.41)
            shadow(3.3, 4.44, 2.7, 0.61, 0.38)
            panel = Image.fromarray((np.array(panel) * shade[:, :, None]).astype("uint8"))
        if key in ["menu", "poster"]:
            d.rectangle((0, 0, w, h), "#18433e" if key == "menu" else "#fff0c4")
            d.rounded_rectangle((10, 10, w - 11, h - 11), 13, outline="#f6b541", width=3)
            if key == "menu":
                label(d, (96, 43), "C A F E", 33, sun)
                for i, line in enumerate(["Drip coffee", "Iced latte", "Cold brew", "Sweet tea"]):
                    label(d, (96, 95 + 31 * i), line, 24)
                d.line((28, 70, 164, 70), "#fff1c5", 3)
                label(d, (96, 225), "•    •    •", 22, sun)
            else:
                label(d, (96, 44), "EAT LOCAL", 28, pine)
                label(d, (96, 211), "RIDE BIKES", 28, pine)
                for i in [-1, 1]:
                    d.ellipse((96 + i * 42 - 29, 111, 96 + i * 42 + 29, 169), outline="#204345", width=6)
                d.line(
                    [
                        (54, 140),
                        (76, 99),
                        (93, 140),
                        (54, 140),
                        (93, 140),
                        (123, 99),
                        (76, 99),
                        (70, 88),
                        (83, 88),
                    ],
                    "#e25737",
                    6,
                )
                d.line([(138, 140), (118, 85), (138, 85)], "#e25737", 6)
                d.line([(60, 88), (80, 88)], "#204345", 7)
            for px in [19, 172]:
                d.ellipse((px - 3, 20, px + 3, 26), "#cd843e")
        if key in ("name", "pickup", "address", "cafe", "local", "open", "loaf", "farm"):
            title, size, bg, fg = {
                "name": ("S W A M P   R A B B I T", 55, pine, cream),
                "pickup": ("PICK UP HERE", 34, pine, cream),
                "address": ("205-E", 36, ivory, ink),
                "cafe": ("B A K E R Y", 37, pine, cream),
                "local": ("G R O C E R Y", 32, pine, cream),
                "open": ("OPEN", 39, tomato, ivory),
                "loaf": ("STECCA", 37, cream, bark),
                "farm": ("LOCAL", 38, cream, pine),
            }[key]
            d.rectangle((0, 0, w, h), "#" + bg)
            label(d, (w // 2, h // 2 - 2), title, size, fg)
            if key == "name":
                for k in (30, w - 30):
                    d.ellipse((k - 6, 42, k + 6, 54), "#ffbe4b")
        if key in ("shelves", "produce"):
            d.rectangle((0, 0, w, h), "#502f2d")
            for j in range(3):
                for i in range(19):
                    a = i * 27 + 3
                    b = j * 76 + 63
                    col = rng.choice(["#ffc753", "#ecc480", "#d95832", "#eea66c", "#9bb345", "#559775"])
                    if key == "shelves":
                        top = b - rng.randint(28, 47)
                        d.rounded_rectangle((a, top, a + 21, b), 5, col)
                        d.rectangle((a + 1, top - 4, a + 20, top + 2), "#c89348")
                        d.rectangle((a + 1, top + 8, a + 20, top + 20), "#ffebc0")
                        d.ellipse((a + 7, top + 9, a + 14, top + 16), "#ba4d32")
                    else:
                        for k in range(3):
                            d.ellipse((a - 6, b - 51 + 16 * k, a + 22, b - 26 + 16 * k), col)
                        d.rectangle((a - 4, b - 9, a + 26, b + 5), "#dea061")
                d.rectangle((0, b + 3, w, b + 9), "#ad6134")
        if key in ("brick", "wood", "plank", "ground"):
            a = np.array(panel) + noise.normal(0, 4, (h, w, 1))
            panel = Image.fromarray(np.clip(a, 0, 255).astype("uint8"))
        paint.paste(panel, (x, y))
        if key in ("glass", "metal"):
            orm.paste((255, 99, 12 if key == "glass" else 92), (x, y, x + w, y + h))
        if key in ("lamp", "lit", "soft", "letter", "glass"):
            light = {
                "lamp": "#ffda86",
                "lit": "#ffaf53",
                "soft": "#6a391d",
                "letter": "#aa7944",
                "glass": "#26171b",
            }[key]
            glow.paste(light, (x, y, x + w, y + h))
        elif key == "ground":
            # Spill on pavers from the existing string-light rows. Emission
            # rides the world's night multiplier, just like the bulbs.
            spill = np.zeros_like(shade)
            for cx in (-6.9, -2.3, 2.3, 6.9):
                for cy in (-1.3, 1.42, 4.31):
                    spill += np.exp(-(((xx - cx) / 2.042) ** 2) - ((yy - cy) / 1.63) ** 2)
            g = np.array(panel) * (spill * shade)[:, :, None] * [0.365, 0.237, 0.1]
            glow.paste(Image.fromarray(g.astype("uint8")), (x, y))
        elif key not in ("white", "metal", "brick"):
            power = {
                "shelves": 0.45,
                "produce": 0.48,
                "name": 0.61,
                "pickup": 0.61,
                "open": 0.68,
                "wood": 0.281,
                "plank": 0.115,
            }.get(key, 0.34)
            glow.paste(
                Image.fromarray((np.array(panel) * [power, power * 0.8, power * 0.53]).astype("uint8")),
                (x, y),
            )
    dy, dx = np.gradient(relief)
    n = unit(np.stack((-dx, dy, np.ones_like(dx)), axis=-1))
    normal = Image.fromarray(np.rint(127.5 + 127.5 * n).astype("uint8"))
    return {"albedo": paint, "normal": normal, "orm": orm, "emissive": glow}


def unit(vector):
    return vector / np.maximum(np.linalg.norm(vector, axis=-1, keepdims=True), 1e-10)


def tangent_frame(axis):
    n = unit(axis)
    a = unit(np.cross(Y if abs(n[2]) > 0.96 else Z, n))
    return a, np.cross(n, a), n


@lru_cache(None)
def rgb(color):
    return np.array(tuple(bytes.fromhex(color)), float)


class Mesh:
    def __init__(self):
        self.points = []
        self.uv = []
        self.colors = []
        self.indices = []
        self.count = 0

    def face(self, points, color, tex="white", uv=None):
        # Face order is bottom-left, bottom-right, top-right, top-left.
        n = len(points)
        if uv is None:
            uv = [(0, 1), (1, 1), (1, 0), (0, 0)] if n == 4 else [(0.5, 0.5)] * n
        x, y, w, h = tiles[tex]
        self.points.extend(points)
        self.uv.extend(((x + 6 + u * (w - 12), y + 6 + v * (h - 12)) for u, v in uv))
        self.colors.extend([rgb(color) if isinstance(color, str) else color] * n)
        for i in range(1, n - 1):
            self.indices.append((self.count, self.count + i, self.count + i + 1))
        self.count += n

    def box(self, center, dims, color, tex="white", bevel=0, axes=(X, Y, Z)):
        center = np.array(center)
        half = np.array(dims) / 2
        b = min(bevel, min(half) * 0.84)
        for i in range(3):
            u, v = (i + 1) % 3, (i + 2) % 3
            for sign in (1, -1):
                p = center + axes[i] * half[i] * sign
                a = axes[u] * (half[u] - b) * sign
                c = axes[v] * (half[v] - b)
                if half[u] < half[v]:
                    a, c = c, -a
                self.face((p - a - c, p + a - c, p + a + c, p - a + c), color, tex)
            if b:
                for j in (-1, 1):
                    for k in (-1, 1):
                        p = center + axes[u] * (half[u] - b) * j + axes[v] * (half[v] - b) * k
                        a = axes[i] * (half[i] - b) * j * k
                        d = p + axes[u] * b * j
                        e = p + axes[v] * b * k
                        self.face([d - a, e - a, e + a, d + a], color, tex)
        if b:
            for i in (-1, 1):
                for j in (-1, 1):
                    for k in (-1, 1):
                        p = center + np.array([i, j, k]) * (half - b) @ np.array(axes)
                        corners = [p + s * b * a for s, a in zip((i, j, k), axes)]
                        self.face(corners[:: i * j * k], color, tex)

    def rod(self, start, end, r, color, n=8, tex="white", r2=None, caps=True):
        p, q = np.array(start), np.array(end)
        a, b, _ = tangent_frame(q - p)
        ring = [a * cos(i * tau / n) + b * sin(i * tau / n) for i in range(n)]
        lo = [p + r * v for v in ring]
        hi = [q + (r if r2 is None else r2) * v for v in ring]
        for i in range(n):
            self.face([lo[i - 1], lo[i], hi[i], hi[i - 1]], color, tex)
        if caps:
            self.face(lo[::-1], color, tex)
            self.face(hi, color, tex)

    def ball(self, center, radii, color, n=7, bands=4, tex="white", tilt=0):
        ring = None
        for k in range(bands + 1):
            a = pi * (k / bands - 0.5)
            u, v, w = radii
            pts = []
            for i in range(n):
                x = u * cos(a) * cos(i * tau / n)
                z = w * sin(a)
                pts.append(
                    np.array(center)
                    + [
                        x * cos(tilt) + z * sin(tilt),
                        v * cos(a) * sin(i * tau / n),
                        z * cos(tilt) - x * sin(tilt),
                    ]
                )
            if ring is not None:
                for i in range(n):
                    face = [ring[i - 1], ring[i], pts[i], pts[i - 1]]
                    if k == 1:
                        face.pop(0)
                    if k == bands:
                        face.pop()
                    self.face(face, color, tex)
            ring = pts

    def tube(self, points, r, color, tex="white", n=6, closed=False):
        pts = np.array(points)
        rings = []
        for i, p in enumerate(pts):
            a = pts[i - 1] if i or closed else p
            b = pts[(i + 1) % len(pts)] if i + 1 < len(pts) or closed else p
            # Tubes are in vertical x-z planes.
            perp = unit(np.cross(b - a, Y))
            rings.append([p + r * (Y * cos(j * tau / n) + perp * sin(j * tau / n)) for j in range(n)])
        for i in range(0 if closed else 1, len(pts)):
            for j in range(n):
                self.face(
                    [rings[i - 1][j - 1], rings[i - 1][j], rings[i][j], rings[i][j - 1]], color, tex
                )

    def panel(self, center, width, height, tex, color="ffffff", axis=X):
        p = np.array(center)
        a = axis * width / 2
        b = Z * height / 2
        self.face([p - a - b, p + a - b, p + a + b, p - a + b], color, tex)


mesh = Mesh()
box, rod, ball, panel, tube = mesh.box, mesh.rod, mesh.ball, mesh.panel, mesh.tube


class Outline(BasePen):
    """Flatten quadratic Source Sans outlines for physical fascia letters."""

    def __init__(self, glyphs):
        super().__init__(glyphs)
        self.contours = []

    def _moveTo(self, p):
        self.contours.append([p])

    def _lineTo(self, p):
        self.contours[-1].append(p)

    def _qCurveToOne(self, p1, p2):
        start = self.contours[-1][-1]
        for t in (0.25, 0.5, 0.75, 1):
            self._lineTo(
                tuple(
                    a * (1 - t) ** 2 + b * 2 * t * (1 - t) + c * t * t for a, b, c in zip(start, p1, p2)
                )
            )


typeface = TTFont(FONT)
glyphs = typeface.getGlyphSet(location={"wght": 700})
cmap = typeface.getBestCmap()


@lru_cache(None)
def glyph(char):
    g = glyphs[cmap[ord(char)]]
    pen = Outline(glyphs)
    g.draw(pen)
    shape = Polygon()
    for path in sorted(pen.contours, key=lambda a: Polygon(a).exterior.is_ccw):
        contour = Polygon(path)
        if contour.exterior.is_ccw:
            shape = shape.difference(contour.buffer(0))
        else:
            shape = shape.union(contour.buffer(0))
    return g.width, orient_polygons(shape)


def cutout(shape, origin, horizontal, vertical, color, depth=0, tex="white"):
    normal = unit(np.cross(horizontal, vertical))

    def point(x, y):
        return origin + horizontal * x + vertical * y

    for tri in constrained_delaunay_triangles(shape).geoms:
        verts = [point(x, y) for x, y in tri.exterior.coords[:3]]
        mesh.face(verts if tri.exterior.is_ccw else verts[::-1], color, tex)
    if not depth:
        return
    for poly in getattr(shape, "geoms", [shape]):
        for edge in [poly.exterior, *poly.interiors]:
            points = [point(x, y) for x, y in edge.coords]
            for a, b in itertools.pairwise(points):
                mesh.face([a - normal * depth, b - normal * depth, b, a], "c8aa8a")


def letters(text, center, width, color, axis=X, curve=0, depth=0, tex="white"):
    runs = [glyph(c) for c in text]
    spacing = 85
    s = width / (sum(w + spacing for w, _ in runs) - spacing)
    left = -width / 2
    for w, shape in runs:
        x = left + w * s / 2
        tilt = 4 * x * curve / width
        up = Z * cos(tilt) - axis * sin(tilt)
        right = Z * sin(tilt) + axis * cos(tilt)
        pos = np.array(center) + x * axis + Z * (2 * x * x * curve / width)
        if not shape.is_empty:
            cutout(shape, pos - right * s * w / 2 - up * s * 330, right * s, up * s, color, depth, tex)
        left += (w + spacing) * s


def export():
    # Preserve all gameplay data byte for byte. Both legacy and revised GLBs
    # place the two collision meshes first, with eight independent views.
    old = GLB.read_bytes()
    (length,) = struct.unpack_from("<I", old, 12)
    doc = json.loads(old[20 : 20 + length])
    data = bytearray(old[28 + length : 28 + length + 1332])
    assert (
        hashlib.sha256(data).hexdigest()
        == "ec8b0078099e6c403f9167b84f441750a1454a24d3433939e53fdff849ef6650"
    )
    assert [m["name"] for m in doc["meshes"]] == ["building-colonly", "patio-colonly", ID]
    del doc["bufferViews"][8:], doc["accessors"][8:]

    def add(array, kind="VEC3", dtype="<f4", position=False):
        index = len(doc["accessors"])
        a = np.array(array, dtype=dtype)
        data.extend(bytes(-len(data) % 4))
        doc["bufferViews"].append(
            {
                "buffer": 0,
                "byteOffset": len(data),
                "byteLength": a.nbytes,
                "target": 34963 if kind == "SCALAR" else 34962,
            }
        )
        data.extend(a.tobytes())
        acc = {
            "bufferView": index,
            "type": kind,
            "count": len(a),
            "componentType": {"<f4": 5126, "<u4": 5125, "<u2": 5123, "u1": 5121}[dtype],
        }
        if position:
            acc.update(min=a.min(0).tolist(), max=a.max(0).tolist())
        if dtype == "u1":
            acc.update(normalized=True)
        doc["accessors"].append(acc)
        return index

    p = np.array(mesh.points)[:, [0, 2, 1]] * [-1, 1, 1]
    uv = np.array(mesh.uv) / 1024
    tri = np.array(mesh.indices)
    normal = np.zeros_like(p)
    a, b, c = p[tri].transpose(1, 0, 2)
    cross = np.cross(b - a, c - a)
    assert np.min(np.linalg.norm(cross, axis=1)) > 1e-12
    assert np.allclose(p.min(0), [-12.5, 0, -12]) and np.allclose(p.max(0), [12.5, 7.729, 12.215])
    assert 50000 <= len(tri) <= 150000
    for corner in tri.T:
        np.add.at(normal, corner, cross)
    normal = unit(normal)
    color = np.array(mesh.colors)
    # Baked contact shade where the cases meet shelves and the sash
    # boxes meet their jambs. Keep edge highlights on projecting trim.
    _x, h, z = p.T
    inside = (h > 0.68) & (h < 2.55) & (z >= -2) & (z < -1)
    color[inside] *= np.clip(1 - 0.24 * (z[inside] + 2), 0.76, 1)[:, None]
    # A hint of reflected light at the base of the brick.
    color *= 1 - np.maximum(-normal[:, 1:2], 0) * [0.13, 0.13, 0.1]
    color *= 1 - np.exp(-np.maximum(p[:, 1:2] - 0.12, 0) * 5) * np.minimum(
        1, np.abs(normal[:, 1:2] - 1)
    ) * [0.16, 0.17, 0.15]
    rgba = np.column_stack((np.rint(((color + 14) / 269) ** 2.4 * 255), np.full(len(p), 255)))
    # Weld vertices only across matching hard edges, colors and UV borders.
    packed = np.column_stack((p, normal, uv, rgba))
    _, keep, remap = np.unique(np.round(packed, 6), axis=0, return_index=True, return_inverse=True)
    attrs = {
        "POSITION": add(p[keep], position=True),
        "NORMAL": add(normal[keep]),
        "TEXCOORD_0": add(uv[keep], "VEC2"),
        "COLOR_0": add(rgba[keep], "VEC4", "u1"),
    }
    indices = add(remap[tri].ravel(), "SCALAR", "<u2" if len(keep) < 65536 else "<u4")
    doc["meshes"][2]["primitives"] = [{"attributes": attrs, "indices": indices, "material": 0}]
    doc["asset"]["generator"] = "build_cafe_exterior.py"
    data.extend(bytes(-len(data) % 4))
    doc["buffers"][0]["byteLength"] = len(data)
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    binary = (
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(data), len(header), b"JSON") + header
    )
    binary += struct.pack("<I4s", len(data), b"BIN\0") + data
    print(len(tri), "triangles", len(keep), "vertices", len(binary), "bytes", p.min(0), p.max(0))
    for key, image in atlas().items():
        limit = {"normal": 256, "orm": 256, "emissive": 512, "albedo": 1024}[key]
        with NamedTemporaryFile(dir=DIR, delete=False) as fp:
            image.resize((limit, limit), Image.Resampling.LANCZOS).save(fp, format="PNG")
        replace(fp.name, DIR / (ID + "_" + key + ".png"))
    with NamedTemporaryFile(dir=DIR, delete=False) as fp:
        fp.write(binary)
    replace(fp.name, GLB)


def replace(temp, destination):
    path = Path(temp)
    path.chmod(0o644)
    path.replace(destination)


def brickwork(start, axis, length, bottom, top):
    # Split long walls at repeat boundaries. Front cutouts use the same
    # running bond origin even where a window begins midway through a course.
    origin = np.array(start)
    u0 = origin @ axis

    def slices(a, b, repeat):
        stops = (
            [a]
            + [
                v
                for v in np.arange(np.floor(a / repeat) * repeat, b, repeat)
                if a + 0.001 < v < b - 0.001
            ]
            + [b]
        )
        for i, j in itertools.pairwise(stops):
            t = np.floor((i + 0.001) / repeat)
            yield i, j, i / repeat - t, j / repeat - t

    for x, x1, u, u1 in slices(u0, u0 + length, 3.6):
        for z, z1, v, v1 in slices(bottom, top, 2.6):
            a = origin + axis * (x - u0)
            b = origin + axis * (x1 - u0)
            mesh.face(
                [a + Z * z, b + Z * z, b + Z * z1, a + Z * z1],
                "ffffff",
                "brick",
                [(u, 1 - v), (u1, 1 - v), (u1, 1 - v1), (u, 1 - v1)],
            )


def mural():
    # East-facing end wall. Cow and arched lettering painted on the brick.
    yellow = "ffc25b"
    path = [
        (0, 56),
        (4, 63),
        (11, 67),
        (7, 74),
        (16, 71),
        (21, 73),
        (25, 78),
        (24, 71),
        (30, 65),
        (45, 64),
        (56, 65),
        (70, 63),
        (84, 65),
        (95, 61),
        (99, 52),
        (98, 32),
        (100, 23),
        (97, 27),
        (94, 38),
        (93, 49),
        (90, 36),
        (88, 29),
        (90, 16),
        (89, 3),
        (82, 3),
        (85, 8),
        (82, 21),
        (78, 25),
        (76, 17),
        (77, 5),
        (71, 5),
        (72, 15),
        (70, 27),
        (64, 30),
        (62, 26),
        (59, 29),
        (55, 31),
        (43, 30),
        (38, 32),
        (36, 19),
        (37, 3),
        (30, 3),
        (32, 10),
        (29, 28),
        (26, 20),
        (26, 5),
        (20, 5),
        (23, 15),
        (22, 34),
        (16, 47),
        (15, 54),
        (7, 51),
        (2, 51),
    ]
    cutout(orient_polygons(Polygon(path)), [10.021, 3.21, 2.2], Y * 0.035, Z * 0.032, yellow)
    letters("EAT LOCAL.", (10.02, 5, 5.25), 7.45, ivory, Y, -0.127)
    letters("RIDE BIKES.", (10.02, 5, 1.61), 7.45, ivory, Y, 0.103)
    letters("SWAMP RABBIT CAFE & GROCERY", (10.022, 5, 0.66), 9.55, yellow, Y, 0.09)


def sash(p, axis, w=1.04, h=1.17, light=False):
    normal = np.cross(axis, Z)
    a = np.array(p) + normal * 0.03

    def trim(x, z, dx, dz, t, color):
        box(a + axis * x + Z * z + normal * t / 2, (dx, t, dz), color, axes=(axis, -normal, Z))

    trim(0, 0, w + 0.1, h + 0.1, 0.04, bark)
    for i in (-1, 1):
        trim(i * w / 2, 0, 0.058, h, 0.11, cream)
        trim(0, i * h / 2, w + 0.06, 0.066, 0.11, cream)
    panel(a + normal * 0.049, w, h, "glass", axis=axis)
    if light:
        panel(a + normal * 0.054 - Z * h * 0.25, w - 0.06, h * 0.45, "lit", "ffc36b", axis)
        trim(0, -h * 0.25, 0.031, h * 0.5, 0.07, bark)
    trim(0, 0, w, 0.044, 0.109, cream)
    trim(0, -h * 0.5 - 0.085, w + 0.24, 0.12, 0.155, toast)
    for i in range(-5, 6):
        trim(i * w * 0.101, -h * 0.5 - 0.08, w * 0.093, 0.116, 0.171, cedar)


def building():
    # Recess the displays and bakery behind the collision plane, at y=-2.
    wall = -10
    bays = [
        (-7.42, 2.78, 0.72),
        (-4.35, 2.3, 0.72),
        (-1.1, 1.55, 0.12),
        (3.3, 4, 0.96),
        (7.62, 2.76, 0.72),
    ]
    for x, w, z in bays:
        brickwork((wall, -2, 0), X, x - w / 2 - wall, 0.12, 3)
        if z > 0.12:
            brickwork((x - w / 2, -2, 0), X, w, 0.12, z)
        brickwork((x - w / 2, -2, 0), X, w, 2.56, 3)
        wall = x + w / 2
    brickwork((wall, -2, 0), X, 10 - wall, 0.12, 3)
    brickwork((-10, -2, 0), X, 20, 3, 5.94)
    brickwork((10, 12, 0), -X, 20, 0.12, 7.18)
    for side in [-1, 1]:
        brickwork((10 * side, 5 - 7 * side, 0), Y * side, 14, 0.12, 7.18)
    # Trim end walls neatly under the single-pitch roof.
    roof_slope = 1.24 / 14
    for i, (x, y, z) in enumerate(mesh.points):
        if z > 5.94:
            mesh.points[i] = [x, y, min(z, 5.94 + roof_slope * (y + 2))]
    for x in (-8.58, -6.58, -3.6, -1.6, 1.6, 3.6, 6.58, 8.58):
        sash((x, -2, 5.045), X, light=x in (-6.58, 1.6, 8.58))
        sash((x, 12, 5.26), -X, h=1.54, light=x in (-8.58, 3.6))
        sash((x, 12, 1.84), -X, h=1.73, light=x in (-3.6, 6.58))
    for y in (0.1, 2.15, 7.55, 9.6):
        for z in [1.74, 4.92]:
            sash((-10, y, z), -Y, h=1.44, light=y == 2.15)
    for x in (-9.77, 9.77):
        rod((x, -2.088, 0.13), (x, -2.088, 5.96), 0.065, bark, 10)
        for z in (0.53, 2.9, 4.81):
            rod((x, -2.088, z), (x, -2.088, z + 0.046), 0.074, iron)
    # Subtle variation under the roof on the service side.
    for x in (-9.55, 9.55):
        rod((x, 12.086, 0.12), (x, 12.086, 7.165), 0.073, bark, 9)
        for z in (0.32, 2.93, 5.72):
            rod((x, 12.086, z), (x, 12.086, z + 0.067), 0.082, iron, 9)
    # Rear service doors, and painted bakery end on the opposite elevation.
    for p, axis in [((0, 12, 1.34), -X), ((-10, 4.88, 1.34), -Y)]:
        n = np.cross(axis, Z)
        box(p + n * 0.045, (1.98, 0.075, 2.44), bark, axes=(axis, -n, Z))
        for sign in [-1, 1]:
            a = p + axis * 0.455 * sign + n * 0.096
            box(a, (0.877, 0.064, 2.31), jade, "plank", axes=(axis, -n, Z))
            panel(a + n * 0.041 + Z * 0.34, 0.55, 0.72, "glass", axis=axis)
            rod(
                a + n * 0.08 + axis * 0.34 * sign - Z * 0.26,
                a + n * 0.08 + axis * 0.34 * sign,
                0.033,
                cream,
            )
    letters("BAKERY", (-10.022, 4.88, 3.56), 3.96, cream, -Y, tex="letter")
    letters("SWAMP RABBIT", (0, 12.024, 3.38), 7.2, cream, -X, tex="letter")
    mural()
    slope = unit(Y + Z * roof_slope)
    normal = np.cross(X, slope)
    box((0, 5, 6.56), (20.51, 14.43, 0.15), iron, axes=(X, slope, normal))
    for x in (-6.7, 6.7):
        for j in range(2):
            p = np.array([x + j * 0.53, 6.2, 6.76])
            rod(p - Z * 0.12, p + Z * 0.37, 0.122, iron, 10)
            rod(p + Z * 0.35, p + Z * 0.48, 0.179, steel, 10, "metal", r2=0.089)
    for i in range(-22, 23):
        p = np.array([i * 0.451, 5, 6.56]) + normal * 0.086
        box(p, (0.049, 14.4, 0.032), "667375", "metal", axes=(X, slope, normal))
    for y, z in [(-2.149, 5.953), (12.14, 7.17)]:
        box((0, y, z), (20.59, 0.15, 0.173), ink)
        box((0, y, z + 0.08), (20.59, 0.15, 0.026), steel)
    panel((-7.58, -2.05, 5.46), 0.92, 0.48, "address")


def rooftop():
    # Red steel road bike, bound to the roof instead of floating above it.
    offset = np.array([0.3, -1.97, 6.04])

    def at(x, z):
        return offset + X * x + Z * z

    def pipe(a, b, r=0.04, c=rose):
        rod(at(*a), at(*b), r, c, 8, caps=False)

    for x in (-0.94, 0.94):
        pts = [at(x + 0.55 * cos(t), 0.57 + 0.55 * sin(t)) for t in np.arange(40) * tau / 40]
        tube(pts, 0.039, wine, n=7, closed=True)
        tube([p + Y * (-0.026) for p in pts], 0.018, rose, n=5, closed=True)
        for p in pts[::2]:
            rod(at(x, 0.57), p, 0.009, steel, 4, caps=False)
        rod(at(x, 0.57) - Y * 0.074, at(x, 0.57) + Y * 0.074, 0.055, ink)
        box(at(x, 0.011), (0.41, 0.27, 0.065), ink)
    for a, b in [
        ((-0.94, 0.57), (-0.18, 0.45)),
        ((-0.18, 0.45), (-0.48, 1.45)),
        ((-0.48, 1.45), (-0.94, 0.57)),
        ((-0.48, 1.45), (0.57, 1.38)),
        ((0.57, 1.38), (-0.18, 0.45)),
        ((0.52, 1.56), (0.94, 0.57)),
    ]:
        pipe(a, b)
    pipe((-0.48, 1.45), (-0.55, 1.63), 0.032, steel)
    box(at(-0.56, 1.639), (0.42, 0.142, 0.10), wine, bevel=0.029)
    tube(
        [
            at(x, z)
            for x, z in (
                (0.52, 1.5),
                (0.54, 1.6),
                (0.91, 1.6),
                (1, 1.54),
                (1, 1.45),
                (0.93, 1.4),
                (0.82, 1.4),
            )
        ],
        0.036,
        ink,
    )
    rod(at(-0.18, 0.45) - Y * 0.071, at(-0.18, 0.45) + Y * 0.05, 0.14, honey, 14)
    pipe((-0.31, 0.27), (-0.05, 0.63), 0.022, ink)


def awning():
    # Sloping tin over the middle tables, wooden trellis and canvas sails
    # over the outer ones. All posts use the original five positions.
    for x in posts:
        box((x, -8.6, 1.785), (0.19, 0.19, 3.33), honey, "wood", 0.009)
        for z in (0.26, 2.95):
            box((x, -8.6, z), (0.211, 0.21, 0.16), pine)
            for h in [-0.04, 0.04]:
                rod((x, -8.72, z + h), (x, -8.69, z + h), 0.023, gold)
        for sign in [-1, 1]:
            rod((x, -8.6, 2.72), (x + sign * 0.63, -8.6, 3.32), 0.088, cedar, 4, "wood")
    for y in (-8.6, -2.19):
        box((0, y, 3.345), (20, 0.221, 0.245), honey, "wood", 0.018)
        box((0, y, 3.231), (20, 0.23, 0.041), cedar)
    for x in [-9.23, -4.59, 4.59, 9.23] + [i * 0.56 for i in range(-7, 8)]:
        box((x, -5.51, 3.475), (0.105, 6.99, 0.174), cedar, "wood", 0.009)
    box((0, -5.49, 3.602), (9.25, 6.98, 0.09), steel)
    for i in range(-20, 21):
        box((i * 0.222, -5.49, 3.66), (0.03, 6.98, 0.038), iron)
    for side in [-1, 1]:
        for x, y in [(9.23 * side, -8.6), (4.58 * side, -2.16)]:
            rod((x, y, 3.35), (x, y, 4.25), 0.046, ink)
            ball((x, y, 4.235), (0.081, 0.081, 0.058), gold)

        def sail(u, v, side=side):
            # Concave hem and alternating high/low corners.
            return [
                side * (6.905 + u * (2.25 - 0.32 * (1 - v * v))),
                -5.38 + v * (3.12 - 0.39 * (1 - u * u)),
                3.785 - 0.38 * u * v - 0.104 * (2 - u * u - v * v),
            ]

        for i in range(10):
            for j in range(12):
                corners = [
                    sail((i + dx) / 5 - 1, (j + dy) / 6 - 1)
                    for dx, dy in [(0, 0), (1, 0), (1, 1), (0, 1)]
                ]
                mesh.face(corners[::side], cream)
                mesh.face(corners[::-side], "fff0bc", "soft")
        for sign in [-1, 1]:
            for swap in [False, True]:
                path = [sail(t, sign) if swap else sail(sign, t) for t in np.linspace(-1, 1, 13)]
                for a, b in itertools.pairwise(path):
                    rod(a, b, 0.023, honey, 5, caps=False)
        for x in (4.61, 9.2):
            for y in (-8.6, -2.17):
                p = sail(-1 if x < 6 else 1, -1 if y < -4 else 1)
                rod(p, (x * side, y, p[2]), 0.016, ink)
    # Powder-coated fascia with the name under the raised white letters.
    box((0, -8.932, 3.315), (9.59, 0.155, 0.645), pine, bevel=0.025)
    panel((0, -9.021, 3.315), 5.59, 0.634, "name")
    for z in (3.025, 3.605):
        box((0, -9.039, z), (9.51, 0.035, 0.033), gold)
    for s in (-1, 1):
        box((s * 3.7, -9.023, 3.31), (1.05, 0.031, 0.03), gold)
        for direction in (-1, 1):
            for j in range(4):
                x = s * (3.26 + j * 0.22)
                rod((x, -9.05, 3.31), (x + s * 0.134, -9.05, 3.31 + 0.119 * direction), 0.037, honey, 5)
    box((0, -8.934, 3.966), (9.69, 0.143, 0.82), bark, bevel=0.04)
    box((0, -9.013, 3.966), (9.59, 0.04, 0.75), pine, bevel=0.018)
    for z in (3.612, 4.329):
        box((0, -9.047, z), (9.59, 0.022, 0.028), honey)
    letters("CAFE & GROCERY", (0, -9.126, 3.974), 8.9, ivory, depth=0.107, tex="letter")
    for y in (-3.55, -6.22, -8.34):
        for i in range(4):
            pts = []
            for j in range(17):
                a = j / 16
                z = 3.166 - 0.273 * sin(a * pi)
                x = posts[i] + 4.6 * a
                pts.append((x, y, z))
                if j % 4 == 2:
                    rod((x, y, z), (x, y, z - 0.122), 0.028, ink, 6)
                    rod((x, y, z - 0.11), (x, y, z - 0.15), 0.046, gold)
                    ball((x, y, z - 0.20), (0.079, 0.079, 0.091), ivory, 8, 4, "lamp")
            tube(pts, 0.014, ink, n=5)
    for x in (-6.9, 0, 6.9):
        if x:
            box((x, -4.67, 3.365), (4.71, 0.132, 0.123), cedar, "wood")
        rod((x, -4.67, 3.46), (x, -4.67, 2.85), 0.035, ink)
        rod((x, -4.67, 2.79), (x, -4.67, 2.955), 0.176, ink, 14)
        rod((x, -4.67, 2.777), (x, -4.67, 2.805), 0.151, gold, 14)
        for i in range(5):
            a = i * tau / 5
            d = X * cos(a) + Y * sin(a)
            box(
                np.array([x, -4.67, 2.86]) + d * 0.472,
                (0.693, 0.153, 0.042),
                pine,
                bevel=0.017,
                axes=(d, np.cross(Z, d), Z),
            )


def terrace():
    # Top surface continuous with patio-colonly, pavers facing the counter.
    box((0, 0, 0.056), (25, 24, 0.112), "bd9576")
    for x in (-11.24, 11.24):
        for j in range(6):
            box((x, -0.83333 + j * 2.33333, 0.115), (2.476, 2.31, 0.01), "e1c8a6")
    mesh.face(
        [(-12.5, -12, 0.12), (12.5, -12, 0.12), (12.5, -2, 0.12), (-12.5, -2, 0.12)],
        "ffffff",
        "ground",
        [(0, 0), (1, 0), (1, 1), (0, 1)],
    )
    for x in racks:
        pts = [(x - 0.35, -10.7, 0.13)] + [
            (x - 0.35 * cos(a), -10.7, 0.64 + 0.35 * sin(a)) for a in np.linspace(0, pi, 15)
        ]
        pts.append((x + 0.35, -10.7, 0.13))
        tube(pts, 0.033, jade, n=9)
        for sign in [-1, 1]:
            a = x + 0.35 * sign
            box((a, -10.7, 0.138), (0.062, 0.066, 0.036), iron)
            rod((a, -10.7, 0.51), (a, -10.7, 0.58), 0.034, cream)
    for i, (x, y) in enumerate(tables):
        for j in range(5):
            box(
                (x, y + (j - 2) * 0.143, 0.79),
                (2.25, 0.136, 0.066),
                rng.choice([honey, "e89b58", "f6b977"]),
                "wood",
                0.012,
            )
        for sign in [-1, 1]:
            for j in range(2):
                box((x, y + sign * (0.65 + j * 0.14), 0.46), (2.25, 0.131, 0.06), honey, "wood", 0.011)
            for dx in [-0.76, 0.76]:
                rod((x + dx, y + sign * 0.68, 0.13), (x + dx, y + sign * 0.19, 0.77), 0.062, pine, 8)
                box((x + dx, y + sign * 0.68, 0.144), (0.143, 0.116, 0.048), ink)
                rod((x + dx, y + sign * 0.71, 0.483), (x + dx, y + sign * 0.71, 0.492), 0.02, ink, 6)
        for dx in [-0.76, 0.76]:
            box((x + dx, y, 0.39), (0.1, 1.68, 0.085), pine)
            box((x + dx, y, 0.717), (0.14, 0.68, 0.085), pine)
        if i in (0, 4):
            flowers(np.array([x + 0.79, y, 0.824]), small=True)
        if i in (1, 5):
            cup(x - 0.72, y, 0.824)
    for x in planters:
        box((x, -6.4, 0.4925), (1.096, 1.496, 0.745), cedar, "plank", 0.03)
        for z in (0.23, 0.78):
            box((x, -6.4, z), (1.1, 1.5, 0.056), pine)
        box((x, -6.4, 0.86), (0.99, 1.397, 0.02), bark)
        for y in [-6.81, -6.4, -5.99]:
            flowers(np.array([x, y, 0.87]))


def flowers(p, small=False):
    s = 0.37 if small else 1
    if small:
        rod(p, p + Z * 0.138, 0.055, jade, 9, r2=0.078)
        rod(p + Z * 0.125, p + Z * 0.152, 0.083, mint)
        p = p + Z * 0.14
    for i in range(13 if not small else 5):
        a = i * 2.4
        d = np.array([cos(a), sin(a), 0])
        h = rng.uniform(0.23, 0.58)
        leaf_color = rng.choice([lime, "81aa44", leaf, jade])
        q = p + s * (d * 0.32 + Z * h)
        rod(p, q, 0.019 * s, leaf_color, 4, r2=0.009 * s, caps=False)
        ball((p + q) * 0.5, (0.13 * s, 0.107 * s, 0.224 * s), leaf_color, 5, 3, tilt=0.91 * cos(a))
        if i % 2 == 0:
            color = rng.choice([ivory, "ffb33a", "ff8251", "ff8da3"])
            for j in range(5):
                b = tau * j / 5
                ball(
                    q + 0.064 * s * np.array([cos(b), 0.41 * sin(b), 0.78 * sin(b)]),
                    (0.052 * s, 0.049 * s, 0.059 * s),
                    color,
                    5,
                    2,
                )
            ball(q - Y * 0.044 * s, (0.051 * s, 0.032 * s, 0.047 * s), gold, 6, 3)


def cup(x, y, z):
    rod((x, y, z), (x, y, z + 0.18), 0.049, ivory, 10, r2=0.073)
    rod((x, y, z + 0.05), (x, y, z + 0.134), 0.061, jade, 10, r2=0.07)
    rod((x, y, z + 0.18), (x, y, z + 0.204), 0.078, ink, 10, r2=0.068)
    ball((x, y - 0.067, z + 0.092), (0.025, 0.007, 0.026), sun, 7, 3)


def framed_sign(x, y, z, w, h, key):
    box((x, y, z), (w + 0.081, 0.058, h + 0.081), bark, "wood", 0.012)
    box((x, y - 0.032, z), (w + 0.046, 0.041, h + 0.046), honey, "wood")
    panel((x, y - 0.058, z), w, h, key)


def breads(x, y, z):
    for i in range(5):
        tilt = (i - 2) * 0.18
        a = x + tilt * 0.84
        h = rng.uniform(0.24, 0.33)
        ball((a, y, z + 0.24), (0.097, 0.098, h), rng.choice([honey, gold, "ef9f42"]), 8, 5, tilt=tilt)
        for b in (0, 0.1, 0.2):
            ball(
                (a + b * sin(tilt), y - 0.087, z + 0.24 + b * cos(tilt)),
                (0.057, 0.011, 0.019),
                cream,
                6,
                2,
                tilt=tilt - 0.29,
            )
    crate(x, y, z, 0.94, "loaf")


def crate(x, y, z, w, tag):
    box((x, y, z + 0.055), (w, 0.36, 0.11), toast)
    for i in [-1, 1]:
        box((x + i * (w / 2 - 0.023), y, z + 0.123), (0.046, 0.396, 0.246), cedar, "wood")
        for j in range(2):
            box((x, y + 0.18 * i, z + j * 0.13 + 0.057), (w, 0.04, 0.108), honey, "wood", 0.009)
    panel((x, y - 0.209, z + 0.127), 0.421, 0.206, tag)


def fruit(x, y, z, color):
    crate(x, y, z, 1, "farm")
    for row in range(2):
        for i in range(6 - row):
            a = x + (i - 2.5 + row * 0.5) * 0.152
            p = np.array([a, y + 0.081 * row - 0.04, z + 0.218 + 0.098 * row])
            ball(p, (0.083, 0.093, 0.09), rng.choice(color), 7, 4)
            ball(p + [0.024, 0, 0.085], (0.04, 0.019, 0.019), leaf, 5, 2, tilt=-0.38)
            ball(p + [-0.023, -0.072, 0.039], (0.015, 0.009, 0.014), cream, 4, 2)


def display_bay(x, w, z, kind):
    # Recessed jambs and light boxes carry the depth of the grocery behind
    # the original shell collider. Everything in the cases stays inside it.
    h = 2.56 - z
    for side in (-1, 1):
        box((x + side * w / 2, -1.56, z + h / 2), (0.087, 1.15, h + 0.12), bark, "wood")
        box((x + side * w / 2, -2.084, z + h / 2), (0.09, 0.145, h + 0.16), honey, "wood", 0.016)
    for a in (z, 2.56):
        box((x, -1.53, a), (w + 0.14, 1.11, 0.114), bark, "wood")
        box((x, -2.112, a), (w + 0.22, 0.126, 0.095), honey, "wood", 0.013)
    panel((x, -1.01, z + h / 2), w, h, "produce" if kind == "farm" else "shelves")
    if kind == "pickup":
        box((x, -1.076, 1.711), (1.56, 0.14, 1.605), bark, "plank")
        panel((x, -1.161, 1.705), 1.41, 1.485, "plank", cedar)
        for dx in (-1.35, 1.35):
            for level in (1.432, 1.948):
                box((x + dx, -1.114, level), (1.24, 0.21, 0.054), honey, "wood")
    if kind == "bread":
        box((x, -1.13, 1.614), (w - 0.1, 0.12, 1.80), toast, "plank")
        for k in range(2):
            z0 = 1.31 + 0.396 * k
            box((x, -1.28, z0), (w - 0.14, 0.39, 0.066), honey, "wood")
            for i in range(6):
                a = x + (i - 2.5) * 0.395
                ball((a, -1.298, z0 + 0.117), (0.18, 0.11, 0.129), gold if i % 3 else honey, 7, 4)
                for dx in (-0.047, 0.047):
                    ball((a + dx, -1.384, z0 + 0.17), (0.013, 0.022, 0.058), cream, 5, 2, tilt=0.54)
    for i in (-1, 1):
        p = x + i * w * 0.278
        rod((p, -1.6, 2.53), (p, -1.6, 2.23), 0.014, ink, 5)
        rod((p, -1.6, 2.21), (p, -1.6, 2.31), 0.147, jade, 10, r2=0.044)
        ball((p, -1.6, 2.192), (0.073, 0.073, 0.062), cream, 8, 4, "lamp")
    if kind == "pickup":
        return
    box((x, -1.76, z + 0.1), (w + 0.22, 0.92, 0.09), honey, "wood", 0.012)
    if kind == "farm":
        fruit(x - 0.56, -1.89, z + 0.15, [tomato, berry, rose])
        fruit(x + 0.56, -1.89, z + 0.15, [lime, leaf, "baca47"])
    elif kind == "bread":
        for a in (-0.59, 0.59):
            breads(x + a, -1.88, z + 0.15)
    else:
        for i in range(7):
            a = x + 0.288 * (i - 3)
            box((a, -1.87, z + 0.33), (0.225, 0.197, 0.37), honey, "plank", 0.019)
            box((a, -1.87, z + 0.533), (0.215, 0.12, 0.045), toast)
            panel((a, -1.974, z + 0.34), 0.16, 0.139, "farm")
    box((x, -2.067, 2.095), (w, 0.103, 0.064), pine)
    for i in (-1, 1):
        box((x + 0.249 * i * w, -2.067, 1.689), (0.051, 0.101, 1.69), pine)
    if kind in ("bread", "farm"):
        framed_sign(x, -2.141, 2.32, 1.6, 0.42, "cafe" if kind == "bread" else "local")


def storefront():
    display_bay(-7.42, 2.78, 0.72, "farm")
    display_bay(-4.35, 2.3, 0.72, "bags")
    display_bay(7.62, 2.76, 0.72, "bread")
    display_bay(3.3, 4, 0.96, "pickup")
    # Tall mustard door and transom in the centre of the delivery landing.
    x = -1.1
    box((x, -1.957, 1.36), (1.61, 0.119, 2.48), pine)
    box((x, -2.036, 1.334), (1.34, 0.1, 2.38), sun, "soft", bevel=0.027)
    box((x, -2.094, 1.61), (0.711, 0.055, 1.57), bark, bevel=0.02)
    panel((x, -2.127, 1.61), 0.631, 1.49, "glass")
    for z in (1.18, 2.03):
        box((x, -2.138, z), (0.64, 0.025, 0.037), gold)
    for dx in (-0.751, 0.751):
        box((x + dx, -2.083, 1.34), (0.126, 0.17, 2.44), honey, "wood")
    box((x, -2.091, 2.554), (1.71, 0.18, 0.133), honey, "wood", 0.017)
    box((x, -2.089, 0.475), (1, 0.046, 0.419), gold, bevel=0.02)
    box((x, -2.118, 0.475), (0.913, 0.024, 0.342), sun, "soft")
    rod((x - 0.517, -2.184, 1.002), (x - 0.517, -2.184, 1.459), 0.026, ink)
    for z in (1.029, 1.436):
        rod((x - 0.517, -2.184, z), (x - 0.517, -2.07, z), 0.024, ink)
    for dx in (-0.19, 0.19):
        rod((x, -2.166, 1.937), (x + dx, -2.166, 1.692), 0.009, bark, 5)
    framed_sign(x, -2.16, 1.58, 0.46, 0.245, "open")
    framed_sign(-2.546, -2.046, 1.687, 0.716, 1.03, "poster")
    framed_sign(0.54, -2.049, 1.646, 0.94, 1.298, "menu")
    # Rolled up serving hatch, coffee equipment and the original sill.
    box((3.3, -2.64, 1.04), (4.2, 1.15, 0.13), honey, "wood", 0.024)
    box((3.3, -2.32, 0.548), (3.965, 0.588, 0.872), pine, "plank")
    for x in (1.44, 5.16):
        rod((x, -2.085, 0.37), (x, -3.085, 0.976), 0.064, bark, 4)
        rod((x, -2.17, 3.08), (x, -2.968, 2.553), 0.017, iron)
    box((3.3, -2.57, 2.566), (4.17, 1.01, 0.081), gold, "plank", 0.017)
    box((3.3, -3.062, 2.567), (4.29, 0.083, 0.155), sun, bevel=0.01)
    framed_sign(3.3, -3.15, 2.603, 2.114, 0.47, "pickup")
    box((2.169, -1.86, 1.35), (1.027, 0.431, 0.468), tomato, bevel=0.036)
    box((2.169, -2.109, 1.288), (0.883, 0.095, 0.258), ink)
    box((2.169, -2.175, 1.145), (0.95, 0.195, 0.051), steel, "metal")
    for x0 in (1.957, 2.37):
        rod((x0, -2.174, 1.426), (x0, -2.174, 1.365), 0.064, steel, 10, "metal")
        rod((x0, -2.174, 1.359), (x0 + 0.109, -2.22, 1.361), 0.019, honey)
        rod((x0, -2.174, 1.157), (x0, -2.174, 1.258), 0.052, ivory, 9, r2=0.068)
    box((2.169, -2.129, 1.539), (1.011, 0.117, 0.104), steel, "metal")
    for i in range(3):
        rod((1.92 + i * 0.249, -2.177, 1.54), (1.92 + i * 0.249, -2.214, 1.54), 0.029, cream)
        cup(1.98 + i * 0.2, -1.899, 1.583)
    breads(4.69, -2.381, 1.105)
    # Cinnamon rolls cooling on a shallow enamel tray, clear of the serving space.
    box((2.24, -2.843, 1.127), (0.58, 0.38, 0.045), cream, bevel=0.021)
    for j in range(2):
        for i in range(3):
            p = np.array([2.24 + (i - 1) * 0.171, -2.843 + (j - 0.5) * 0.171, 1.18])
            ball(p, (0.084, 0.083, 0.062), gold, 8, 4)
            for k in range(3):
                ball(p + Y * (k - 1) * 0.032 + Z * 0.051, (0.059, 0.01, 0.008), ivory, 6, 2)
    # Narrow brass rails pick up the light around the recessed service front.
    for z in (0.203, 0.881):
        box((3.3, -2.64, z), (4.014, 0.061, 0.047), honey)
    for x0 in (1.384, 2.29, 4.31, 5.216):
        box((x0, -2.637, 0.542), (0.071, 0.061, 0.716), jade)
    letters("SWAMP RABBIT", (3.3, -2.693, 0.552), 1.815, cream, tex="letter")
    cup(4.085, -2.798, 1.105)
    cup(4.286, -2.869, 1.105)
    for j in range(2):
        x = 1.59 + j * 0.27
        box((x, -2.592, 1.316), (0.221, 0.178, 0.422), honey, "wood", 0.012)
        box((x, -2.592, 1.548), (0.209, 0.093, 0.059), cedar)
        panel((x, -2.689, 1.348), 0.177, 0.142, "farm")


def bicycle_wheel(center, r, axis):
    n = np.cross(axis, Z)
    ring = []
    for j in range(32):
        p = center + r * (axis * cos(j * tau / 32) + Z * sin(j * tau / 32))
        ring.append(p)
        if j % 2 == 0:
            rod(center, p, 0.005, toast, 4, caps=False)
    for i, p in enumerate(ring):
        rod(ring[i - 1], p, 0.021, pine, 6, caps=False)
    rod(center - n * 0.019, center + n * 0.019, 0.045, gold)


def badge(center, axis, size=1):
    # The original cafe mark sets a bicycle wheel between a fork and knife.
    # Keep the spokes and cutlery in relief so the sign reads at an angle.
    n = np.cross(axis, Z)
    p = np.array(center)
    rod(p - n * 0.026, p + n * 0.024, 0.622 * size, pine, 36)
    rod(p + n * 0.024, p + n * 0.036, 0.571 * size, cream, 36, "soft")
    if size < 1:
        rod(p - n * 0.038, p - n * 0.026, 0.56 * size, cream, 28, "soft")
        bicycle_wheel(p - n * 0.059, 0.377 * size, -axis)
    a = p + n * 0.054
    bicycle_wheel(a, 0.265 * size, axis)
    for sign in [-1, 1]:
        b = a + sign * axis * 0.355 * size
        rod(b - Z * 0.229 * size, b + Z * 0.11 * size, 0.019 * size, pine, 6)
        if sign < 0:
            rod(b + Z * 0.054 * size, b + Z * 0.127 * size, 0.019 * size, pine, 6, r2=0.048 * size)
            for j in (-1, 0, 1):
                c = b + j * axis * 0.034 * size
                rod(c + Z * 0.12 * size, c + Z * 0.231 * size, 0.009 * size, pine, 4)
        else:
            rod(b + Z * 0.014 * size, b + Z * 0.231 * size, 0.045 * size, pine, 6, r2=0.013 * size)
    letters("SWAMP RABBIT", a + Z * 0.427 * size, 0.762 * size, bark, axis, -0.25)
    letters("CAFE & GROCERY", a - Z * 0.427 * size, 0.813 * size, bark, axis, 0.25)


def accents():
    badge((3.3, -1.187, 1.734), X)
    for axis, p in [(-X, [0, 12.096, 2.82]), (-Y, [-10.13, 4.88, 2.82])]:
        # Shallow wall-mounted service lamps, above the loading doors.
        n = np.cross(axis, Z)
        for sign in [-1, 1]:
            a = np.array(p) + axis * sign * 1.16
            rod(a - n * 0.14, a, 0.075, ink)
            rod(a, a - Z * 0.09, 0.033, ink)
            rod(a - Z * 0.15, a - Z * 0.07, 0.11, pine, 9, r2=0.046)
            ball(a - Z * 0.174, (0.062, 0.062, 0.063), ivory, 7, 4, "lamp")
    # Two small signs hung from the outer timbers, well over rider height.
    for side in [-1, 1]:
        p = np.array([side * 9.235, -4.12, 2.902])
        for dy in [-0.205, 0.205]:
            rod(p + Y * dy + Z * 0.32, p + Y * dy + Z * 0.55, 0.012, ink, 5)
        badge(p, Y * side, 0.685)
    # Vines on the two ends of the timber crossbar.
    for x in (-9.2, 9.2):
        for y in (-7.45, -5.29):
            p = np.array([x, y, 2.879])
            for dx in (-0.13, 0.13):
                rod(p + X * dx, p + Z * 0.55, 0.011, ink, 5)
            rod(p - Z * 0.162, p + Z * 0.033, 0.115, toast, 9, "wood", r2=0.186)
            rod(p, p + Z * 0.04, 0.199, cedar, 10)
            for k in range(11):
                a = k * tau / 11
                d = np.array([cos(a), sin(a), 0])
                b = p + d * 0.161 + Z * 0.073
                ball(b, (0.132, 0.103, 0.115), rng.choice([leaf, lime, jade]), 6, 3, tilt=cos(a))
                if k % 2:
                    for j in range(3):
                        ball(
                            b + d * 0.076 - Z * (0.084 + j * 0.075),
                            (0.058, 0.056, 0.083),
                            [leaf, lime, "82b93a"][j],
                            5,
                            3,
                            tilt=0.49 * cos(a),
                        )
                else:
                    ball(b + Z * 0.087, (0.069, 0.062, 0.075), rng.choice([rose, ivory, sun]), 6, 3)


if __name__ == "__main__":
    building()
    rooftop()
    storefront()
    awning()
    terrace()
    accents()
    export()
