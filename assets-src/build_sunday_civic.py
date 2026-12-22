"""Build the five Heritage Green exteriors in a directory of existing v2 GLBs.

python3 assets-src/build_sunday_civic.py [landmarks_directory]
Needs NumPy, fontTools and Shapely >= 2.1. Rebuilds from either generation of
the exports. Only the render surface changes. The v2 textures, attachments,
scene tree and collider buffers are reused verbatim. Distances are metres,
(x, d, z) right, towards viewer, up when facing the entrance from the street.
"""

import argparse
import json
import struct
from contextlib import contextmanager
from functools import cache
from itertools import pairwise
from math import ceil, cos, hypot, pi, sin, tau
from pathlib import Path
from random import Random
from tempfile import NamedTemporaryFile

import numpy as np
import shapely as shp
from fontTools.pens.basePen import BasePen
from fontTools.ttLib import TTFont
from validate_assets import read_glb

ROOT = Path(__file__).resolve().parents[1]
LANDMARKS = ROOT / "game/assets/v2/landmarks"
CREAM, SAND, SHALE, BRASS, TEAL, INK = "fffdf9", "efdbc2", "57576a", "ffb456", "176675", "242237"
MILK, BRICK, GLOW, GLASS = 7, 1, 10, 11
BOTH = (-1, 1)


@cache
def rgb(color):
    return tuple(bytes.fromhex(color)) if isinstance(color, str) else color


def mul(color, k):
    return tuple(min(255, c * k) for c in rgb(color))


def midpoints(x, w, n):
    return [x + w * ((i + 0.5) / n - 0.5) for i in range(n)]


class Curves(BasePen):
    """Tessellate the game's typefaces once per glyph, including counters."""

    def __init__(self, glyphs):
        super().__init__(glyphs)
        self.poly = shp.Polygon()

    def _moveTo(self, p):
        self.line = [p]

    def _lineTo(self, p):
        self.line.append(p)

    def _qCurveToOne(self, p, q):
        a = self.line[-1]
        for t in (0.25, 0.5, 0.75, 1):
            self.line.append(
                tuple((1 - t) ** 2 * i + 2 * t * (1 - t) * j + t * t * k for i, j, k in zip(a, p, q))
            )

    def _closePath(self):
        self.poly = self.poly.symmetric_difference(shp.Polygon(self.line).buffer(0))


@cache
def font(serif):
    base = "fraunces/Fraunces.ttf" if serif else "sourcesans3/SourceSans3.ttf"
    f = TTFont(ROOT / "game/ui/fonts" / base)
    return f.getBestCmap(), f.getGlyphSet(location={"wght": 760})


@cache
def glyph(c, serif, lit=False):
    cmap, letters = font(serif)
    g = letters[cmap[ord(c)]]
    pen = Curves(letters)
    g.draw(pen)
    shape = pen.poly.simplify(4)

    # Channel letters have cream faces and slender brass rims. The rims
    # use the shared lamp swatch so lettering remains visible after dusk.
    def fill(poly, cell):
        return [
            (list(t.exterior.coords)[:3], cell)
            for t in shp.orient_polygons(shp.constrained_delaunay_triangles(poly)).geoms
        ]

    if lit:
        inset = shape.buffer(-14, join_style="bevel").simplify(3).intersection(shape)
        faces = fill(inset, MILK) + fill(shape.difference(inset), GLOW)
    else:
        faces = fill(shape, MILK)
    edges = [
        e
        for poly in shp.get_parts(shp.orient_polygons(shape))
        for ring in shp.get_rings(poly)
        for e in pairwise(ring.coords)
    ]
    return g.width, faces, edges


class Site:
    def __init__(self):
        self.vert = []
        self.tri = []
        self.foliage = []
        self.frame = (0, 0, 1, 0)
        self.r = Random(724)

    @contextmanager
    def at(self, x, d, a=0):
        saved = self.frame
        X, D, u, v = saved
        self.frame = X + x * u - d * v, D + d * u + x * v, u * cos(a) - v * sin(a), v * cos(a) + u * sin(a)
        yield
        self.frame = saved

    def face(self, p, c, cell=MILK, shade=None, uv=None):
        # Hard-edged panels. The seam is welded only if all attributes match.
        X, D, u, v = self.frame
        off = len(self.vert)
        col = rgb(c)
        for i, (x, d, z) in enumerate(p):
            s, t = uv[i] if uv else (0.5, 0.5)
            self.vert.append(
                (
                    -(X + x * u - d * v),
                    z,
                    -(D + d * u + x * v),
                    (cell % 4 + s) / 4,
                    (cell // 4 + t) / 4,
                    *(mul(col, shade[i]) if shade else col),
                )
            )
        for i in range(2, len(p)):
            self.tri.append((off, off + i - 1, off + i))

    def panel(self, x, d, z, w, h, c, cell=MILK, bottom=0.95, top=1):
        a, b = x - w / 2, x + w / 2
        bottom_z, t = z - h / 2, z + h / 2
        u, v = 0.08, 0.92
        if cell == GLASS:
            u, v = 0.165, 0.33
        self.face(
            [(a, d, bottom_z), (b, d, bottom_z), (b, d, t), (a, d, t)],
            c,
            cell,
            [bottom, bottom, top, top],
            [(0.09, v), (0.91, v), (0.91, u), (0.09, u)],
        )

    def flat(self, x, d, z, w, depth, c):
        a, b = x - w / 2, x + w / 2
        rear, r = d - depth / 2, d + depth / 2
        self.face([(a, rear, z), (a, r, z), (b, r, z), (b, rear, z)], c)

    def box(self, x, d, z, w, depth, h, c, cell=MILK):
        # Centre coordinates. Keep soffits and rear faces for airborne views.
        a, b = x - w / 2, x + w / 2
        rear, r = d - depth / 2, d + depth / 2
        p = [(a, r), (b, r), (b, rear), (a, rear)]
        low = [(u, v, z - h / 2) for u, v in p]
        hi = [(u, v, z + h / 2) for u, v in p]
        self.face(hi, c, cell)
        self.face(low[::-1], mul(c, 0.8), cell)
        for i in range(4):
            self.face([low[i - 1], low[i], hi[i], hi[i - 1]], c, cell, [0.92, 0.92, 1, 1])

    def text(self, s, x, d, z, w, h, c=CREAM, *, serif=False, depth=0, curve=0, cell=MILK):
        # Fit the cap height, leaving space for lower-case descenders.
        gs = [glyph(i, serif, cell == GLOW) for i in s]
        sx = w / sum(g[0] for g in gs)
        sz = h / max(y for f, _ in glyph("H", serif)[1] for _, y in f)
        pen = x - w / 2

        def point(p, extra):
            X = pen + sx * p[0]
            D = d + extra
            if curve:
                X, D = D * sin(X / curve), D * cos(X / curve)
            return X, D, z + sz * p[1] - h / 2

        for width, faces, edges in gs:
            for f, tile in faces:
                self.face([point(p, depth) for p in f], c, tile)
            if depth:
                shadow = mul(c, 0.55)
                for a, b in edges:
                    self.face([point(a, 0), point(b, 0), point(b, depth), point(a, depth)], shadow)
            pen += width * sx

    def bar(self, a, b, d, w, c, depth=0.0):
        x, z = a
        xx, zz = b
        k = 0.5 * w / hypot(xx - x, zz - z)
        u, v = (z - zz) * k, (xx - x) * k
        p = [(x - u, d, z - v), (xx - u, d, zz - v), (xx + u, d, zz + v), (x + u, d, z + v)]
        self.face(p, c)
        if depth:
            q = [(i, j - depth, k) for i, j, k in p]
            self.face(q[::-1], c)
            for i in range(4):
                self.face([p[i - 1], q[i - 1], q[i], p[i]], c)

    def disk(self, x, d, z, r, c, cell=MILK, n=32, aspect=1):
        self.face([(x + r * cos(i * tau / n), d, z + r * aspect * sin(i * tau / n)) for i in range(n)], c, cell)

    def lathe(self, x, d, profile, c, n=12, cell=MILK):
        # Closed ends and shared faceted rings. Profile is (height, radius).
        rings = [
            [(x + r * sin(i * tau / n), d + r * cos(i * tau / n), z) for i in range(n)] for z, r in profile
        ]
        for a, b in pairwise(rings):
            for i in range(n):
                self.face([a[i - 1], a[i], b[i], b[i - 1]], c, cell)
        self.face(rings[0][::-1], c, cell)
        self.face(rings[-1], c, cell)

    def post(self, x, d, lo, hi, r, c, n=10, cell=MILK):
        self.lathe(x, d, [(lo, r), (hi, r)], c, n, cell)

    def brick(self, x, d, z, w, h, c=CREAM):
        # Running bond wraps the four elevations in metre-scale patches.
        nx, nz = ceil(w / 4.4), ceil(h / 4.6)
        for a in midpoints(x, w, nx):
            for b in midpoints(z, h, nz):
                self.panel(a, d, b, w / nx, h / nz, c, BRICK, 0.88 if b - h / nz / 2 < 0.5 else 1)

    def hall(self, x, d, w, length, h):
        with self.at(x, d):
            for a, b, e in [
                (0, length / 2, w),
                (pi, length / 2, w),
                (-pi / 2, w / 2, length),
                (pi / 2, w / 2, length),
            ]:
                with self.at(0, 0, a):
                    self.brick(0, b, h / 2, e, h)
            self.box(0, 0, 0.23, w + 0.15, length + 0.15, 0.46, "cfb39a")
            self.box(0, 0, h - 0.19, w + 0.18, length + 0.18, 0.21, "713e38")
            self.box(0, 0, h + 0.015, w + 0.46, length + 0.46, 0.18, SHALE)
            self.flat(0, 0, h + 0.13, w - 0.45, length - 0.45, "707583")

    def plaza(self, w, back, front):
        self.flat(0, (front - back) / 2, 0, w, front + back, "b9a28d")
        nx, ny = ceil(w / 2), ceil((front + back) / 2)
        for x in midpoints(0, w, nx):
            for d in midpoints((front - back) / 2, front + back, ny):
                self.flat(
                    x,
                    d,
                    0.014,
                    w / nx - 0.019,
                    (front + back) / ny - 0.019,
                    mul("f6e6d0", self.r.uniform(0.93, 1)),
                )
        for s in BOTH:
            self.flat(s * (w / 2 - 0.41), (front - back) / 2, 0.028, 0.42, front + back, "c38363")

    def lamp(self, x, d, h=1):
        self.lathe(
            x, d, [(0, 0.15), (0.09, 0.15), (0.12, 0.094), (h - 0.14, 0.078), (h - 0.12, 0.125)], INK, 10
        )
        self.post(x, d, h - 0.12, h + 0.04, 0.109, CREAM, 10, GLOW)
        self.lathe(x, d, [(h + 0.04, 0.15), (h + 0.09, 0.15), (h + 0.14, 0.05)], TEAL, 10)

    def window(self, x, d, z, w, h, cols=2, rows=2, trim=INK, bright=True):
        self.box(x, d + 0.032, z, w + 0.17, 0.135, h + 0.17, INK)
        a = w / cols
        for j, xx in enumerate(midpoints(x, w, cols)):
            for i, zz in enumerate(midpoints(z, h, rows)):
                # An opaque reflected horizon and strips of warm ceiling.
                lit = bright and i == rows - 1 and j % 3 != 1
                pane_h = h / rows
                color = "77b4c7" if i else "508997"
                self.panel(xx, d + 0.11, zz, a - 0.05, pane_h - 0.055, color, MILK, 0.57, 1.11)
                if lit:
                    self.panel(xx, d + 0.116, zz + pane_h * 0.31, a - 0.07, pane_h * 0.313, CREAM, GLASS)
                    if a > 0.9:
                        self.panel(xx, d + 0.124, zz + pane_h * 0.286, a * 0.54, 0.053, CREAM, GLOW)
                if not i and pane_h > 1.45:
                    # Sky glancing across the glass, cut at the transom.
                    self.face(
                        [
                            (xx + u * a, d + 0.119, zz + v * pane_h)
                            for u, v in [(-0.398, -0.29), (-0.225, -0.29), (0.261, 0.38), (0.088, 0.38)]
                        ],
                        "83bcca",
                        shade=(0.46, 0.46, 0.83, 0.83),
                    )
            if j:
                self.box(xx - a / 2, d + 0.124, z, 0.067, 0.086, h, trim)
        for s in BOTH:
            self.box(x + s * (w / 2 + 0.035), d + 0.12, z, 0.094, 0.16, h + 0.18, trim)
            self.box(x, d + 0.12, z + s * (h / 2 + 0.034), w, 0.16, 0.09, trim)
        for zz in midpoints(z, h, rows)[1:]:
            self.box(x, d + 0.137, zz - h / rows / 2, w, 0.08, 0.065, trim)

    def doors(self, x, d, lo, w=2.5, h=2.72, trim=TEAL):
        self.window(x, d, lo + h / 2 + 0.05, w, h - 0.1, 2, 1, trim, False)
        for s in BOTH:
            xx = x + s * w * 0.25
            self.box(xx, d + 0.16, lo + 0.14, w * 0.5 - 0.06, 0.06, 0.21, trim)
            self.panel(xx, d + 0.169, lo + h - 0.24, w * 0.32, 0.064, CREAM, GLOW)
            self.panel(xx, d + 0.137, lo + 0.468, w * 0.435, 0.435, "36495e", MILK, 0.77, 1.2)
            self.panel(xx, d + 0.17, lo + 1.32, w * 0.42, 0.042, "7bbfc4")
            self.disk(xx, d + 0.182, lo + 1.43, 0.089, SAND, n=12)
            for z in [0.81, 1.39]:
                self.box(x + s * 0.16, d + 0.218, lo + z, 0.052, 0.18, 0.055, BRASS)
            self.post(x + s * 0.16, d + 0.295, lo + 0.75, lo + 1.45, 0.036, BRASS)
        self.box(x, d + 0.22, lo + 0.026, w + 0.139, 0.52, 0.052, "b8a592")

    def shrub(self, x, d, z, r, h, c, n=9):
        # Staggered rings give a lumpy clipped silhouette and self shade.
        start = len(self.vert)
        rings = []
        for j, (f, t) in enumerate([(0.68, 0), (1, 0.35), (0.84, 0.74), (0.42, 1)]):
            ring = []
            for i in range(n):
                a = (i + 0.5 * (j % 2)) * tau / n
                b = r * f * self.r.uniform(0.91, 1.08)
                ring.append((x + b * sin(a), d + b * cos(a), z + t * h * self.r.uniform(0.93, 1.05)))
            rings.append(ring)
        for k, (a, b) in enumerate(pairwise(rings)):
            for i in range(n):
                m = mul(c, self.r.uniform(0.9, 1.08))
                low, u = [0.54, 0.76, 0.92, 1.12][k : k + 2]
                self.face([a[i - 1], a[i], b[i]], m, shade=[low, low, u])
                self.face([b[i], b[i - 1], a[i - 1]], m, shade=[u, u, low])
        self.face(rings[-1], mul(c, 1.09))
        self.foliage.append((start, len(self.vert)))

    def garden(self, x, d, w, depth, flower="ff7860", n=2):
        # Low cast stone curbs, mulch and mixed drifts of clipped boxwood,
        # fountain grass and flower heads. Keep clear of the walkable entries.
        self.box(x, d, 0.15, w, depth, 0.3, "997060")
        self.box(x, d, 0.326, w + 0.09, depth + 0.09, 0.107, SAND)
        self.flat(x, d, 0.384, w - 0.23, depth - 0.23, "573738")
        count = max(2, round(w / 0.83))
        for i, a in enumerate(midpoints(x, w - 0.24, count)):
            r = self.r.uniform(0.42, 0.6)
            h = self.r.uniform(0.59, 1.04)
            self.shrub(a, d - depth * 0.11, 0.36, r, h, self.r.choice(["477d53", "749544", "659842", "50885a"]))
            for j in range(n):
                b = a + self.r.uniform(-0.3, 0.3)
                y = d + depth * 0.26 + self.r.uniform(-0.08, 0.08)
                self.shrub(b, y, 0.36, 0.26, 0.43, self.r.choice(["96b74f", "649747", "b0bc47"]), 7)
                for k in range(7):
                    t = k * tau / 7
                    xx, dd = b + 0.19 * cos(t), y + 0.19 * sin(t)
                    self.shrub(
                        xx,
                        dd,
                        0.676 + self.r.uniform(-0.06, 0.08),
                        0.086,
                        0.113,
                        CREAM if (i + j) % 4 == 0 else flower,
                        5,
                    )
                for k in range(8):
                    t = k * tau / 8
                    p = (b + 0.32 * sin(t), y + 0.32 * cos(t), 0.63 + self.r.random() * 0.33)
                    left = (b - 0.08 * cos(t), y + 0.08 * sin(t), 0.39)
                    u = (b + 0.08 * cos(t), y - 0.08 * sin(t), 0.39)
                    self.face([left, u, p], "95b556")
                    self.face([u, left, p], "547e48")

    def rail(self, a, b, d, c=INK):
        x, z = a
        xx, zz = b
        n = ceil(abs(xx - x) / 0.32)
        for i in range(n + 1):
            h = zz * i / n + z * (1 - i / n)
            self.box(x + (xx - x) * i / n, d, h + 0.48, 0.045, 0.045, 0.96, c)
        for h in (0.18, 0.94):
            self.bar((x, z + h), (xx, zz + h), d + 0.039, 0.071, c, 0.078)
        self.bar((x, z + 1), (xx, zz + 1), d + 0.052, 0.06, BRASS, 0.104)

    def steps(self, x, d, w, run, h, n):
        for i in range(n):
            z = h * (1 - i / n)
            y = d + run * (i + 0.5) / n
            self.box(x, y, z / 2, w, run / n, z, "dcc8b5")
            self.box(x, y + run / n / 2, z - 0.035, w + 0.02, 0.081, 0.07, CREAM)
            self.panel(x, y + run / n / 2 + 0.01, z - 0.092, w, 0.035, "a97a5f")
        for s in BOTH:
            with self.at(x + s * (w / 2 + 0.09), d, pi / 2):
                self.rail((0, h), (run, 0), 0)

    def ramp(self, x, d, w, run, h):
        # Top, underside skirt and triangular cheeks. The collision plane is
        # continuous, including its joint with the plaza at the low end.
        left, r = x - w / 2, x + w / 2
        self.face([(left, d, h), (left, d + run, 0), (r, d + run, 0), (r, d, h)], SAND)
        for a, side in [(left, -1), (r, 1)]:
            self.face([(a, d, h), (a, d, 0), (a, d + run, 0)][::-side], "ac8572")
            with self.at(a, d, pi / 2):
                self.rail((0, h), (run, 0), 0)

    def banner(self, x, d, z, w, h, base, accent):
        # Original screen-printed mountains and a low sun.
        self.box(x, d, z, w, 0.095, h, base)
        for s in BOTH:
            self.box(x, d, z + s * h / 2, w + 0.22, 0.13, 0.068, BRASS)
        if self.motif == "book":
            self.disk(x, d + 0.07, z + 0.21 * h, 0.374 * w, accent)
            for s in BOTH:
                self.face(
                    [
                        (x + u * w * s, d + 0.095, z + v * h)
                        for u, v in [(0.019, -0.22), (0.423, -0.136), (0.423, 0.086), (0.019, 0.029)]
                    ][::s],
                    CREAM,
                )
                self.bar((x, z - 0.243 * h), (x + s * 0.45 * w, z - 0.154 * h), d + 0.097, 0.075, BRASS)
            for i, word in enumerate(["R", "E", "A", "D"]):
                self.text(word, x + (i - 1.5) * w * 0.212, d + 0.116, z - h * 0.353, 0.334, 0.353)
            return
        if self.motif == "play":
            self.disk(x, d + 0.06, z + 0.235 * h, 0.284 * w, accent)
            self.face(
                [(x + u * w, d + 0.082, z + v * h) for u, v in [(-0.32, 0.024), (0.32, 0.024), (0, -0.224)]],
                CREAM,
            )
            self.panel(x, d + 0.092, z - 0.329 * h, 0.392 * w, 0.392 * w, "9153b9")
            return
        if self.motif == "mill":
            self.disk(x, d + 0.06, z + 0.245 * h, 0.29 * w, accent)
            self.panel(x, d + 0.081, z - 0.124 * h, 0.842 * w, 0.4 * h, "984333")
            self.panel(x + 0.205 * w, d + 0.095, z + 0.109 * h, 0.166 * w, 0.493 * h, "ae513c")
            for i in range(3):
                for j in range(3):
                    self.panel(
                        x + (i - 1) * w * 0.238, d + 0.11, z - (j + 0.3) * h * 0.096, 0.132 * w, 0.047 * h, SAND
                    )
            self.text("SC", x, d + 0.112, z - 0.404 * h, 0.845, 0.46)
            return
        # One continuous Blue Ridge triptych across the front banners.
        phase = (x - 8.881) / 4.545 if abs(d - 14.239) < 0.01 else x * 0.45
        if abs(phase) < 0.3 or d != 14.239:
            self.disk(x + w * 0.09, d + 0.06, z + 0.166 * h, 0.28 * w, accent)
        for i, col in enumerate(["e8784f", "298290", "21415a"]):
            y = d + 0.072 + i * 0.014
            for j in range(8):
                a, b = j / 8, (j + 1) / 8

                def ridge(t, i=i):
                    return z + h * (0.107 * cos((t + phase) * 3 + i * 2.03) - i * 0.124 + 0.067)

                self.face(
                    [
                        (x + (t - 0.5) * w, y, v)
                        for t, v in [(a, z - h / 2), (b, z - h / 2), (b, ridge(b)), (a, ridge(a))]
                    ],
                    col,
                )

    def rooflight(self, x, d, z, w, length, h):
        self.box(x, d, z + h * 0.45, w, length, h * 0.9, "665964")
        self.box(x, d, z + h * 0.96, w + 0.24, length + 0.24, h * 0.08, "b2b0a0")
        for i in midpoints(x, w - 0.22, round(w / 0.55)):
            self.box(i, d, z + h * 0.87, 0.055, length + 0.12, h * 0.15, "b6afa0")
        for s in BOTH:
            for i in range(5):
                self.box(
                    x,
                    d + s * (length / 2 + 0.027),
                    z + h * (0.23 + i * 0.13),
                    w - 0.2,
                    0.085,
                    h * 0.056,
                    "a4a998",
                )

    def bookcase(self, x, d, z, w, rows):
        for j in range(rows):
            a = x - w / 2
            while a < x + w / 2 - 0.12:
                width = min(x + w / 2 - a, self.r.uniform(0.062, 0.148))
                h = self.r.uniform(0.18, 0.31)
                b = z + j * 0.38
                self.panel(
                    a + width / 2,
                    d,
                    b + h / 2,
                    width - 0.01,
                    h,
                    self.r.choice(["b3574a", "bb904e", "5c8797", "82987b", "e8d395", "894751"]),
                )
                self.panel(a + width / 2, d + 0.01, b + h * 0.72, width - 0.028, 0.024, SAND)
                a += width
            self.box(x, d + 0.025, z + j * 0.38, w + 0.08, 0.1, 0.056, "874536")

    def library(self):
        self.motif = "book"
        self.plaza(60, 25, 25)
        self.hall(0, -9, 54, 29, 10.8)
        # Glazed reading galleries along the two wings and the garden side.
        for a, d, w, count in [(0, 5.5, 54, 12), (pi, 23.5, 54, 12), (-pi / 2, 27, 29, 7), (pi / 2, 27, 29, 7)]:
            with self.at(0, -9 if abs(a) == pi / 2 else 0, a):
                for x in midpoints(0, w, count):
                    if a == 0 and abs(x) < 15:
                        continue
                    self.window(x, d, 2.44, w / count - 0.98, 3.05, 2, 2, TEAL)
                    self.window(x, d, 7.4, w / count - 0.34, 4.35, 3, 2, TEAL)
                    self.box(x, d + 0.24, 4.86, w / count, 0.74, 0.22, "945f44")
                    if a == 0:
                        self.bookcase(x, d + 0.16, 1.04, 3.25, 3)
                self.box(0, d + 0.22, 10.27, w + 0.6, 0.82, 0.25, TEAL)
                self.box(0, d + 0.36, 10.45, w + 0.7, 0.66, 0.11, SAND)
        for s in BOTH:
            self.rooflight(s * 18, -12, 10.93, 6, 5, 1.36)
            self.garden(s * 19, 8.2, 6, 2.1, "ff9360")
            self.garden(s * 15, 18.5, 8, 2.35, "f57972")
            for i in range(4):
                self.lamp(s * 22, 10 + 2 * i)
        # The glass drum is recessed into a thick brick crescent and a
        # continuous soffit. Stagger the colonnade to leave the doors clear.
        self.post(0, 0, 8.55, 11.98, 16, "ae6647", 72)
        self.post(0, 0, 8.45, 8.6, 16.18, SAND, 72)
        self.post(0, 0, 11.96, 12.09, 16.12, "985643", 72)
        self.post(0, 0, 12.09, 13.51, 13.81, TEAL, 72)
        self.post(0, 0, 13.42, 13.57, 14, SAND, 72)
        # Tall clerestory lights are spaced more widely than the ground-floor mullions.
        for i in range(48):
            with self.at(0, 0, (i + 0.5) * tau / 48):
                self.window(0, 13.8, 12.76, 1.67, 1.11, 1, 1, "78adb2")
        for i in range(-14, 14):
            a = (i + 0.5) * tau / 72
            with self.at(0, 0, a):
                self.brick(0, 16, 10.28, 1.4, 3.29)
                if abs(a) > 1.04:
                    self.box(0, 15.16, 4.25, 1.42, 1.73, 8.5, "ae6447")
                    self.brick(0, 16.04, 4.25, 1.43, 8.5)
                    continue
                self.window(0, 14.91, 4.247, 1.225, 8.30, 1, 4, TEAL)
                if 0.31 < abs(a) < 0.91 and i % 3 != 0:
                    self.bookcase(0, 15.046, 0.33, 1.15, 3)
        for i in (-3, -2, -1, 1, 2, 3):
            a = i * 0.3
            x, d = 15.64 * sin(a), 15.64 * cos(a)
            self.lathe(
                x,
                d,
                [(0, 0.39), (0.26, 0.39), (0.36, 0.323), (8.13, 0.323), (8.31, 0.41), (8.46, 0.41)],
                "e1aa87",
                18,
            )
            for z in [0.36, 8.13]:
                self.post(x, d, z, z + 0.066, 0.349, BRASS, 18)
        for i in range(8):
            a = (i - 3.5) * 0.3
            self.post(15.6 * sin(a), 15.6 * cos(a), 8.393, 8.46, 0.21, CREAM, 14, GLOW)
        self.text("HUGHES MAIN", 0, 16.023, 11.49, 5, 0.36, curve=16, depth=0.11)
        self.text("Library", 0, 16.028, 10.38, 9.15, 1.34, serif=True, curve=16, depth=0.13, cell=GLOW)
        self.text("GREENVILLE COUNTY LIBRARY SYSTEM", 0, 16.024, 8.98, 8.6, 0.28, curve=16)
        self.box(0, 15.06, 1.72, 5.55, 0.4, 3.44, TEAL)
        for s in BOTH:
            self.doors(1.29 * s, 15.28, 0.01, 2.41, 2.84)
        self.box(0, 15.69, 3.54, 6.8, 2.1, 0.28, "216560")
        self.box(0, 15.69, 3.69, 6.91, 2.16, 0.085, BRASS)
        self.text("WELCOME", 0, 15.29, 3.198, 2.23, 0.27)
        for s in BOTH:
            self.box(1.29 * s, 16.1, 3.37, 1.76, 0.104, 0.049, CREAM, GLOW)
            self.banner(s * 19, 6.04, 6, 1.86, 5, "286877", "ffce65")
        # The outdoor reading bench looks at the south-east corner of the
        # rear wing. Everything here is wall-mounted, clear of the seats.
        with self.at(0, 0, pi):
            for x in (-24.75, -20.25, -15.75):
                self.bookcase(x, 23.654, 1.02, 3.32, 3)
                self.box(x, 23.771, 4.682, 2.72, 0.14, 0.058, CREAM, GLOW)
            self.box(-21.79, 23.97, 4.882, 8.889, 0.337, 0.892, TEAL)
            self.text("HUGHES MAIN LIBRARY", -21.79, 24.163, 4.888, 8.01, 0.517)
            self.banner(-18.03, 23.957, 7.619, 1.83, 4.37, "286877", "ffce65")
        # Returned books are collected just behind the interaction anchor.
        self.box(-7.2, 18.93, 0.79, 1.72, 0.85, 1.58, TEAL)
        self.box(-7.2, 18.93, 1.62, 1.91, 0.99, 0.16, BRASS)
        self.box(-7.2, 19.39, 1.07, 1.4, 0.131, 0.28, INK)
        self.box(-7.2, 19.46, 0.93, 1.47, 0.16, 0.062, BRASS)
        self.text("BOOK RETURN", -7.2, 19.377, 1.394, 1.54, 0.176)
        self.bar((-7.2, 0.364), (-7.2, 0.687), 19.383, 0.04, CREAM)
        for s in BOTH:
            self.bar((-7.2, 0.364), (-7.2 + s * 0.4, 0.453), 19.383, 0.055, CREAM)
            self.panel(-7.2 + s * 0.211, 19.378, 0.59, 0.365, 0.23, SAND)

    def sigal(self):
        self.plaza(33, 12.5, 12.5)
        self.hall(0, -2, 25, 16, 7.6)
        self.box(0, -2, 7.57, 27.16, 18.16, 0.21, SAND)
        self.box(0, -2, 7.79, 27.32, 18.32, 0.24, CREAM)
        self.box(0, -2, 7.94, 27.41, 18.41, 0.094, TEAL)
        # Four sloping copper planes over the historic bottling works.
        roof = [(-13.65, 7.15, 7.95), (13.65, 7.15, 7.95), (13.65, -11.15, 7.95), (-13.65, -11.15, 7.95)]
        ridge = [(-5, -2, 9.25), (5, -2, 9.25)]
        for i in range(4):
            a, b = roof[i - 1], roof[i]
            ridge_start, r = ridge[i // 2], ridge[(i + 1) // 2 % 2]
            self.face([a, b, r, ridge_start] if ridge_start != r else [a, b, ridge_start], "456370")
        self.box(0, -2, 9.215, 10.17, 0.24, 0.135738677978516, "556474")
        for s in BOTH:
            for x in midpoints(0, 26.9, 39):
                end = max(-5, min(5, x))
                self.face(
                    [
                        (x + t, -2 + 9.15 * s, 7.974) if i == 0 else (end + t, -2, 9.27)
                        for i, t in [(0, -0.02), (0, 0.02), (1, 0.02), (1, -0.02)]
                    ][::s],
                    "888780",
                )
        mulberry = "8e3167"
        for a, d, w, n in [(0, 6, 25, 7), (pi, 10, 25, 7), (-pi / 2, 12.5, 16, 4), (pi / 2, 12.5, 16, 4)]:
            with self.at(0, -2 if abs(a) == pi / 2 else 0, a):
                for z in [3.78, 7.29]:
                    self.box(0, d + 0.054, z, w + 0.25, 0.19, 0.122, SAND)
                for x in midpoints(0, w - 1.91, n):
                    for z in [2.06, 5.55]:
                        if not a and abs(x) < 0.01 and z < 3:
                            continue
                        self.window(x, d, z, 1.62, 2.24, 3, 4, INK)
                        self.box(x, d + 0.119, z - 1.264, 1.99, 0.42, 0.202, SAND)
                        self.box(x, d + 0.086, z + 1.254, 1.94, 0.27, 0.17, "944839")
                for s in BOTH:
                    self.post(s * (w / 2 - 0.47), d + 0.116, 0.075, 7.47, 0.074, CREAM)
                    for z in [2.19, 5.66]:
                        self.post(s * (w / 2 - 0.47), d + 0.116, z, z + 0.108, 0.098, BRASS)
                for x in midpoints(0, (w - 1.91) * (n + 1) / n, n + 1):
                    self.box(x, d + 0.134, 6.88, 0.216, 0.248, 1.204, CREAM)
                    self.box(x, d + 0.53, 7.31, 0.246, 1.08, 0.237, CREAM)
                    self.box(x, d + 0.134, 6.34, 0.289, 0.291, 0.105, SAND)
                    with self.at(x, d, pi / 2):
                        curve = [
                            (0.14 + 0.915 * (1 - cos(i * pi / 16)), 6.29 + 1.06 * sin(i * pi / 16))
                            for i in range(9)
                        ]
                        for p, q in pairwise(curve):
                            self.bar(p, q, 0.102, 0.124, SAND, 0.204)
                    for dx in [-0.91, 0.91]:
                        self.box(x + dx, d + 0.81, 7.41, 0.18, 0.48, 0.139, SAND)
                if abs(a) == pi / 2:
                    self.box(0, d + 0.181, 3.79, 11, 0.15, 0.933, mulberry)
                    self.text("SIGAL MUSIC MUSEUM", 0, d + 0.27, 3.79, 9.89, 0.488, serif=True)
        self.box(0, 7.1, 0.225, 4.4, 1.8, 0.45, SAND)
        self.steps(0, 8, 4.4, 1.2, 0.45, 3)
        with self.at(-2.2, 7.1, pi / 2):
            self.ramp(0, 0, 1.4, 4.8, 0.45)
        self.doors(0, 6.05, 0.45, 2.1, 2.63, mulberry)
        # Keyboard frieze below the projecting nameboard.
        self.box(0, 6.56, 3.275, 3.42, 1.29, 0.18, mulberry)
        for i, x in enumerate(midpoints(0, 3.36, 21)):
            self.box(x, 7.213, 3.278, 0.15, 0.08, 0.215, CREAM)
            if i % 7 in (0, 1, 3, 4, 5):
                self.box(x + 0.079, 7.254, 3.33, 0.088, 0.051, 0.128, INK)
        self.box(0, 6.277, 3.965, 6.22, 0.315, 1.166, BRASS)
        self.box(0, 6.433, 3.965, 6.094, 0.078, 1.05, mulberry)
        self.text("Sigal", 0, 6.484, 4.077, 3.25, 0.636, serif=True, depth=0.046, cell=GLOW)
        for s in BOTH:
            self.disk(s * 2.37, 6.489, 3.96, 0.133, BRASS, GLOW)
            # Amber carriage lanterns at the threshold.
            self.box(s * 1.437, 6.13, 2.472, 0.278, 0.304, 0.592, INK)
            self.box(s * 1.437, 6.286, 2.472, 0.197, 0.199, 0.397, CREAM, GLOW)
            self.box(s * 1.437, 6.283, 2.728, 0.343, 0.284, 0.123, BRASS)
            for h in [1, 6.9]:
                self.box(s * 8, 6.31, h, 0.247, 0.29, 0.374, INK)
                self.panel(s * 8, 6.469, h, 0.162, 0.273, CREAM, GLOW)
            for d in [-7, 2, 10]:
                self.lamp(s * 14.3, d, 0.98)
        self.garden(-9.91, 9, 4.69, 2.26, "e9739c", 6)
        self.garden(7.27, 8.2, 8.2, 2.34, "ea89ac", 6)
        # Plum and ivory monument with an inlaid sound-wave motif.
        self.box(-10.05, 10.67, 1.296, 4.68, 0.53, 2.592, CREAM)
        for s in BOTH:
            with self.at(-10.05, 10.67, 0 if s > 0 else pi):
                self.face(
                    [(-2.35, 0.282, 0.24), (2.35, 0.282, 0.24), (2.35, 0.282, 2.47), (-2.35, 0.282, 1.74)],
                    mulberry,
                )
                self.text("SIGAL", 0.51, 0.308, 1.352, 2.85, 0.589, serif=True, depth=0.024)
                self.text("MUSIC MUSEUM", 0.51, 0.31, 0.775, 2.84, 0.286)
                for i, x in enumerate(midpoints(-1.467, 1.129, 11)):
                    self.panel(x, 0.326, 1.103, 0.049, 0.222 + abs(cos(i * 1.3)) * 0.71, BRASS, GLOW)
        self.box(-10.05, 10.67, 0.112, 4.89, 0.646, 0.224, INK)

    def arch(self, x, d, z, w, h):
        r = w / 2
        spring = z + h - r
        self.window(x, d, (z + spring) / 2, w, spring - z, 3, 2)
        self.face(
            [(x + r * cos(i * pi / 20), d + 0.115, spring + r * sin(i * pi / 20)) for i in range(21)], "346b7a"
        )
        for i in range(20):
            a, b = i * pi / 20, (i + 1) * pi / 20
            self.face(
                [
                    (x + k * cos(t), d + 0.2, spring + k * sin(t))
                    for k, t in [(r, a), (r + 0.31, a), (r + 0.31, b), (r, b)]
                ],
                "d48459" if i % 2 else "bb6246",
            )
        for s in BOTH:
            self.box(x + s * (r + 0.161), d + 0.135, (spring + z) / 2, 0.287, 0.25, spring - z, "b15c40")
            self.box(x + s * r / 3, d + 0.148, spring + r * 0.47, 0.068, 0.06, r * 0.94, INK)
        self.box(x, d + 0.155, z - 0.11, w + 0.68, 0.46, 0.217, SAND)
        self.box(x, d + 0.142, spring + r + 0.13, 0.33, 0.34, 0.419, SAND)

    def clock(self, d):
        for i, (r, c) in enumerate([(1.754, "803d34"), (1.658, SAND), (1.52, INK), (1.411, CREAM)]):
            self.disk(0, d + 0.08 + 0.032 * i, 16.71, r, c, GLOW if i == 3 else MILK, n=56)

        def tick(t, r):
            return sin(t) * r, 16.71 + cos(t) * r

        for j in range(60):
            a = j * tau / 60
            self.bar(
                tick(a, 1.233 if j % 5 else 1.095), tick(a, 1.338), d + 0.203, 0.036 if j % 5 else 0.112, INK
            )
        for j in [12, 3, 6, 9]:
            x, z = tick(j * pi / 6, 0.839)
            self.text(str(j), x, d + 0.216, z, 0.401 if j == 12 else 0.214, 0.277, INK, serif=True)
        for a, r in [(1.02, 1.15), (-0.929, 0.781)]:
            self.bar(tick(a, -0.183), tick(a, r), d + 0.281, 0.101, INK, 0.047)
        self.disk(0, d + 0.311, 16.71, 0.112, "bc612a", n=12)

    def history(self):
        self.motif = "mill"
        self.plaza(50, 21, 23)
        self.hall(0, -2, 40, 30, 11)
        self.hall(-8, 10, 8, 9, 19.2)
        for z, w, depth, h, c in [
            (14.29, 8.67, 9.67, 0.35, SAND),
            (14.52, 8.35, 9.35, 0.108, "a36c49"),
            (19.16, 9.15, 10.15, 0.278, CREAM),
            (19.385, 9.34, 10.34, 0.168, SAND),
            (19.5225, 9.51, 10.51, 0.105, SHALE),
        ]:
            self.box(-8, 10, z, w, depth, h, c)
        for a, d in [(0, 4.5), (pi / 2, 4), (-pi / 2, 4), (pi, 4.5)]:
            with self.at(-8, 10, a):
                self.clock(d)
                for x in midpoints(0, 8, 13):
                    self.box(x, d + 0.188, 18.809, 0.268, 0.492, 0.488, SAND)
                for s in BOTH:
                    self.box(s * 1.129, d + 0.063, 12.105, 1.23, 0.22, 3.506, SAND)
                    self.panel(s * 1.129, d + 0.19, 12.105, 1.111, 3.259, SHALE)
                    for z in midpoints(12.105, 3.216, 19):
                        self.box(s * 1.129, d + 0.235, z, 1.094, 0.121, 0.057, "b1aa98")
                if not a:
                    self.arch(0, d, 4.33, 4.04, 5.31)
                    self.window(0, d, 1.961, 4.13, 3.43, 3, 2)
                for s in BOTH:
                    self.box(s * 3.712, d + 0.045, 12.08, 0.42, 0.107, 3.833, "a55239")
        for a, d, w, n in [(pi, 17, 40, 7), (-pi / 2, 20, 30, 5), (pi / 2, 20, 30, 5)]:
            with self.at(0, -2 if abs(a) == pi / 2 else 0, a):
                for x in midpoints(0, w, n):
                    self.arch(x, d, 4.16, 3.09, 4.937)
                    self.window(x, d, 2.05, 3.01, 2.46, 3, 2, TEAL)
                    self.box(x, d + 0.09, 9.854, 4.22, 0.355, 0.165, "ba653e")
        self.arch(-16.12, 13, 4.41, 3.855, 4.793)
        self.window(-16.12, 13, 2.088, 3.68, 2.54, 3, 2)
        for x in [9.337, 17.938]:
            self.box(x, 13.16, 5.1, 1.17, 0.52, 10.2, "a75940")
            self.brick(x, 13.425, 5.1, 1.183, 10.2)
        self.disk(13.645, 13.075, 7.207, 2.403, "ca7350")
        self.disk(13.645, 13.105, 7.207, 2.201, SAND)
        self.disk(13.645, 13.145, 7.207, 2.069, "518ca8")
        for i in range(12):
            a = i * pi / 6
            self.bar((13.645, 7.207), (13.645 + 2.091 * cos(a), 7.207 + 2.091 * sin(a)), 13.214, 0.079, INK)
        self.disk(13.645, 13.23, 7.207, 0.57, SAND)
        self.disk(13.645, 13.248, 7.207, 0.46, BRASS, GLOW)
        self.window(13.61, 13, 2.13, 5.45, 2.47, 4, 2)
        self.box(2, 14, 3.9, 11, 2.2, 7.8, "3b5254")
        for x in midpoints(2, 11, 6):
            for z in midpoints(3.9, 7.8, 4):
                self.box(x, 15.144, z, 1.803, 0.157, 1.92, "adc4c3")
        self.box(2, 14.05, 7.789, 11.36, 2.59, 0.22, TEAL)
        for x in [-0.66, 2, 4.66]:
            self.doors(x, 15.248, 0.023, 2.51, 2.95, "28565f")
        # A segmental canopy with a lit underside and copper fascia.
        for i in range(24):
            a, b = 11.36 * i / 24 - 5.68, 11.36 * (i + 1) / 24 - 5.68
            p, q = (2 + a, 4.07 - 0.61 * (a / 5.68) ** 2), (2 + b, 4.07 - 0.61 * (b / 5.68) ** 2)
            self.bar(p, q, 17.49, 0.255, TEAL, 2.45)
            self.bar(p, q, 17.51, 0.073, BRASS)
        for x in [-3, 2, 7]:
            self.post(x, 16, 3.482, 3.582, 0.188, CREAM, 14, GLOW)
            self.post(x, 16, 3.581, 4.035 if x == 2 else 3.643, 0.199, TEAL, 14)
        self.box(2, 15.25, 6.046, 9.6, 0.146, 2.332, "304d5b")
        self.text("UPCOUNTRY", 2, 15.351, 6.494, 8.56, 0.922, CREAM, serif=True, depth=0.095, cell=GLOW)
        self.text("HISTORY MUSEUM", 2, 15.345, 5.454, 7.52, 0.541, CREAM, depth=0.068)
        for x in [-5, 9]:
            for d in [18, 22]:
                self.lamp(x, d, 0.98)
        for s in BOTH:
            self.garden(2 + s * 12.23, 16.452, 8.32, 2.19, "ffab4a", 3)
            self.garden(s * 19.43, 20.37, 6.21, 2.23, "f67367", 3)
            self.rooflight(s * 11, -9, 11.14, 6, 4, 1.27)
            self.banner(-13.46 if s < 0 else 9.355, 13.68, 5.85, 1.783, 5.97, "337771", "ffcf5c")

    def childrens(self):
        self.motif = "play"
        self.plaza(54, 21, 23)
        self.hall(0, -2, 44, 30, 11)
        for s in BOTH:
            self.rooflight(s * 12, -9, 11.14, 7, 5, 1.552)
        red, orange, leaf, aqua, berry = "ef482d", "ffb914", "92c535", "00adbf", "8643ae"
        paint = [red, orange, leaf, aqua, berry]
        for a, d, w, n in [(0, 13, 44, 8), (pi, 17, 44, 8), (-pi / 2, 22, 30, 6), (pi / 2, 22, 30, 6)]:
            with self.at(0, -2 if abs(a) == pi / 2 else 0, a):
                self.window(0, d, 6.974, w - 0.056, 1.186, 3 * n, 1)
                self.box(0, d + 0.24, 5.418, w + 0.56, 0.562, 1.842, "bd7956")
                self.brick(0, d + 0.535, 5.418, w + 0.552, 1.842)
                self.box(0, d + 0.323, 7.762, w + 0.766, 0.691, 0.28, "e2b991")
                self.box(0, d + 0.29, 9.404, w + 0.75, 0.656, 3.063, "cb986b")
                self.brick(0, d + 0.63, 9.4, w + 0.768, 3.017)
                self.box(0, d + 0.303, 10.965, w + 0.925, 0.916, 0.114, SHALE)
                self.box(0, d + 0.31, 4.49, w + 0.689, 0.786, 0.224, red)
                for i, x in enumerate(midpoints(0, w, n)):
                    if not a:
                        if abs(x) < 7:
                            continue
                        self.window(x, d, 2.904, 5, 2.576, 3, 2, TEAL)
                    else:
                        self.window(x, d, 2.25, w / n - 1.08, 2.958, 3, 2, TEAL)
                        self.box(x, d + 0.21, 3.94, w / n - 0.761, 0.813, 0.295, paint[i % 5])
                    if a:
                        self.disk(x, d + 0.668, 9.289, 0.764, paint[i % 5])
                        self.disk(x, d + 0.694, 9.289, 0.388, CREAM)
        self.box(-1.2, 14.5, 0.684, 46.4, 3, 1.368, "a96f53")
        self.box(-1.2, 14.5, 1.43, 46.4, 3, 0.14, SAND)
        self.steps(0, 16, 12, 5.5, 1.5, 10)
        self.ramp(-23.2, 16, 2.4, 6, 1.5)
        self.rail((-22, 1.5), (-6, 1.5), 16, c=TEAL)
        self.rail((6, 1.5), (22, 1.5), 16, c=TEAL)
        with self.at(-24.4, 13, pi / 2):
            self.rail((0, 1.5), (3, 1.5), 0)
        for x in [-20, -14, -8, 8, 14, 20]:
            self.lathe(
                x, 14.6, [(1.5, 0.34), (1.68, 0.34), (1.77, 0.275), (4.195, 0.275), (4.32, 0.35)], SAND, 14
            )
            self.post(x, 14.6, 1.682, 1.817, 0.32, TEAL, 14)
        self.box(0, 14.26, 4.368, 44, 2.562, 0.202, red)
        self.box(0, 15.547, 4.433, 44, 0.134, 0.143, orange)
        for x, label, col in [
            (-5.25, "GUESTS", "166996"),
            (-2.625, "GUESTS", "55782b"),
            (0, "MEMBERS", berry),
            (2.625, "MEMBERS", "007373"),
            (5.25, "EXIT", "c83436"),
        ]:
            self.doors(x, 13.063, 1.5, 2.452, 2.201, col)
            self.box(x, 13.384, 3.986, 2.622, 0.467, 0.536, col)
            self.text(label, x, 13.625, 3.999, 1.12 if label == "EXIT" else 1.74, 0.267, cell=GLOW)
            self.box(x, 14.587, 4.249, 1.36, 0.19, 0.055, CREAM, GLOW)
        self.text("The Children’s Museum", 0.356, 13.681, 9.673, 21.3, 1.057, "233154", serif=True, depth=0.101)
        self.text("OF THE UPSTATE", 5.95, 13.673, 8.484, 9.18, 0.498, "243857", depth=0.082, cell=GLOW)
        # A graphic sunburst on the parapet uses the five play colours.
        for i in range(10):
            a = i * pi / 5

            def spoke(r, a=a):
                return -12 + r * cos(a), 9.383 + r * sin(a)

            self.bar(spoke(0.697), spoke(1.251), 13.806, 0.267, paint[i % 5], 0.155)
        self.disk(-12, 13.8, 9.383, 0.555, orange, GLOW)
        # Inlaid bulbs beneath the projecting rainbow frieze.
        for x in midpoints(0, 43.3, 42):
            self.disk(x, 15.627, 4.432, 0.046, CREAM, GLOW, n=8)
        for i in range(28):
            self.box((i - 13.5) * 1.563, 13.619, 5.41, 1.46, 0.187, 0.783, paint[i % 5])
        # A balancing rabbit built from primary solids, inside the sculpture collider.
        self.box(17, 18, 0.274, 3.991, 2.993, 0.548, "ad6447")
        self.box(17, 18, 0.59, 4, 3, 0.142, CREAM)
        for s in BOTH:
            self.bar((17 + 0.78 * s, 0.7), (17 + 0.47 * s, 1.85), 18.46, 0.579, aqua if s < 0 else berry, 0.91)
            self.bar(
                (17 + 0.56 * s, 2.06), (17 + 1.64 * s, 2.976), 18.404, 0.52, orange if s < 0 else leaf, 0.815
            )
            self.bar((17 + 0.25 * s, 4.053), (17 + 0.6 * s, 5.54), 18.31, 0.565, berry if s < 0 else aqua, 0.62)
            self.bar((17 + 0.29 * s, 4.414), (17 + 0.58 * s, 5.44), 18.332, 0.222, "ff8e80")
        self.lathe(17, 18, [(1.542, 0.835), (1.719, 1.023), (2.861, 0.877), (3.11, 0.353)], red, 16)
        self.lathe(
            17, 18, [(2.949, 0.352), (3.18, 0.793), (3.711, 0.969), (4.216, 0.757), (4.46, 0.307)], orange, 16
        )
        for s in BOTH:
            self.disk(17 + 0.384 * s, 18.904, 3.869, 0.088, INK, n=12)
        self.disk(17, 18.973, 3.574, 0.136, "bd4828", n=12)
        self.disk(17, 19.013, 2.162, 0.343, CREAM, n=12)
        for s in BOTH:
            self.garden(12 * s, 18.52, 5.33, 2.28, "ffa848", 4)
            self.post(9 * s, 21, 0, 4.964, 0.085, INK)
            self.box(s * 9, 21, 0.188, 0.294, 0.294, 0.376, TEAL)
            self.banner(9 * s + 0.79 * s, 21, 3.36, 1.25, 2.22, aqua if s < 0 else red, orange)
            for t in BOTH:
                self.bar((9 * s, 4.611), (9 * s + t * 0.912, 5.27), 21.052, 0.117, INK, 0.104)
                self.post(9 * s + t * 0.86, 21, 5.127, 5.248, 0.296, CREAM, 12, GLOW)
                self.lathe(9 * s + t * 0.86, 21, [(5.235, 0.354), (5.319, 0.354), (5.445, 0.087)], TEAL, 12)
        self.garden(-17.985, 19.676, 6, 2.23, "f2748e", 4)
        self.garden(23, 19.413, 5.297, 2.11, "ff9254", 4)

    def gallery(self, x, d, w, length, h):
        self.box(x, d, h / 2, w - 0.036, length - 0.036, h, "b4a596")
        self.box(x, d, h, w + 0.23, length + 0.23, 0.159, SHALE)
        self.flat(x, d, h + 0.09, w - 0.49, length - 0.49, "92887a")
        for a, y, b in [
            (0, length / 2, w),
            (pi, length / 2, w),
            (-pi / 2, w / 2, length),
            (pi / 2, w / 2, length),
        ]:
            with self.at(x, d, a):
                for xx in midpoints(0, b, round(b / 1.286)):
                    width = b / round(b / 1.286)
                    col = mul(CREAM, self.r.uniform(0.926, 1))
                    for zz in midpoints(h / 2, h, 4):
                        self.box(xx, y + 0.011, zz, width - 0.022, 0.074, h / 4 - 0.043, col)
                        for s in BOTH:
                            self.panel(xx + s * width * 0.244, y + 0.063, zz, 0.038, h / 4 - 0.051, "d8caba")
                self.box(0, y + 0.057, 0.33, b, 0.21, 0.66, "ab917c")
                if a != 0 and (a == pi or (x < 0 and a > 0) or (x > 0 and a < 0)):
                    self.window(0, y + 0.09, h - 0.952, b - 2.28, 1.169, round(b / 1.618), 1, TEAL)
                    for i, xx in enumerate(midpoints(0, b, 4)):
                        self.banner(
                            xx,
                            y + 0.175,
                            5.78,
                            2.617,
                            6.561,
                            ["d8513a", "17738f", "e99738", "712a53"][i],
                            "ffcb74",
                        )

    def art(self):
        self.motif = "ridge"
        self.plaza(55, 20.5, 22.5)
        self.gallery(-10, 2, 20, 24, 13)
        self.gallery(11, -1, 22, 30, 12)
        self.rooflight(-9, -3, 13.09, 10, 9, 1.572)
        self.rooflight(11, -7, 12.09, 14, 8, 1.912)
        self.window(-4.2, 14.104, 6.62, 6.894, 9.62, 5, 4, TEAL)
        self.box(-4.2, 14.32, 5.21, 4.616, 0.634, 6.422, INK)
        self.window(-4.2, 14.678, 5.807, 3.834, 3.312, 3, 2)
        self.doors(-4.2, 14.667, 2, 3.834, 2.957, "274859")
        for s in BOTH:
            self.box(-4.2 + s * 2.287, 14.518, 5.21, 0.463, 1.028, 6.42, CREAM)
            self.box(-4.2 + s * 2.554, 14.402, 5.21, 0.088, 0.828, 6.42, BRASS)
        self.box(-4.2, 14.558, 8.318, 5.038, 1.119, 0.531, CREAM)
        self.box(-4.2, 14.589, 8.554, 5.22, 1.148, 0.088, BRASS)
        self.box(-4.2, 14.933, 8.029, 3.87, 0.174, 0.056, CREAM, GLOW)
        self.text("GCMA", -4.2, 14.856, 6.384, 3.29, 0.836, depth=0.059, cell=GLOW)
        self.text("GREENVILLE COUNTY", -13.693, 14.1, 5.788, 10.257, 0.794, INK, depth=0.107)
        self.text("MUSEUM OF ART", -13.693, 14.093, 4.504, 10.245, 0.983, INK, depth=0.103)
        for x in [-1.1, -7.4]:
            self.box(x, 14.546, 8.48, 0.26, 0.506, 0.401, TEAL)
            self.panel(x, 14.813, 8.449, 0.171, 0.259, CREAM, GLOW)
        self.box(-4.1, 15.3, 1, 9.2, 2.4, 2, "d2bc9e")
        self.steps(-4.1, 16.5, 9.2, 5.5, 2, 10)
        with self.at(0.5, 15.2, -pi / 2):
            self.ramp(0, 0, 2.2, 18.5, 2)
        self.box(-9.227, 15.374, 1.48, 0.882, 2.649, 2.96, SAND)
        self.box(-9.227, 15.374, 2.973, 0.984, 2.813, 0.154, CREAM)
        self.box(0.57, 16.63, 1.48, 0.85, 0.56, 2.96, SAND)
        self.box(0.57, 16.63, 2.973, 0.952, 0.714, 0.154, CREAM)
        for i, x in enumerate([4.336, 8.881, 13.428]):
            self.banner(x, 14.239, 7.145, 3.773, 7.521, ["f18939", "ea713d", "d95e4a"][i], "ffbc4e")
        self.box(0.089, 14.082, 7.344, 0.483, 0.39, 9.56, "3b3841")
        self.garden(-17.85, 17.655, 9.017, 2.34, "ffc763", 5)
        self.garden(7.543, 19.42, 9.14, 2.12, "f38650", 5)
        for x in [-24, -12, 8, 24]:
            for d in [18, 22]:
                self.lamp(x, d, 0.98)
        # Three folded, twisting sails on a stepped weathering-steel base.
        self.box(17, 19.21, 0.33, 4.71, 3.436, 0.66, "985c45")
        self.box(17, 19.21, 0.69, 4.245, 3.283, 0.122, INK)
        for j, color in enumerate(["ce4d28", "fe9336", "196878"]):
            rings = []
            for i in range(33):
                t = i / 32
                a = j * tau / 3 + t * 3.68
                r = 0.557 + 0.63 * sin(t * pi)
                w = 0.16 + 0.804 * sin(t * pi)
                x = 17 + cos(a) * r + t * t * 1.318
                d = 19.21 + 0.669 * sin(a) * r
                z = 0.74 + (5.9 - j * 0.803) * t
                rings.append(
                    [
                        (x + cos(a) * u - sin(a) * v, d + sin(a) * u + cos(a) * v, z)
                        for u, v in [(-0.1, w), (0.159, 0.13), (0.046, -w), (-0.147, 0.04)]
                    ]
                )
            for a, b in pairwise(rings):
                for k in range(4):
                    self.face([a[k - 1], a[k], b[k], b[k - 1]], mul(color, [1, 0.83, 1, 0.72][k]))
            self.face(rings[-1], color)


BUILDERS = {
    "hughes_main_library": Site.library,
    "sigal_music_museum": Site.sigal,
    "upcountry_history_museum": Site.history,
    "childrens_museum_upstate": Site.childrens,
    "greenville_county_museum_of_art": Site.art,
}


def arrays(mesh):
    a = np.asarray(mesh.vert)
    xyz, uv = a[:, :3], a[:, 3:5]
    ids = np.asarray(mesh.tri)
    u, v, w = xyz[ids].transpose(1, 0, 2)
    normals = np.cross(v - u, w - u)
    sizes = np.linalg.norm(normals, axis=1)
    assert sizes.min() > 1e-10, (sizes.min(), xyz[ids[sizes.argmin()]])
    n = np.empty_like(xyz)
    n[ids] = (normals / sizes[:, None])[:, None, :]
    # Soft normals across foliage only. Reuse the same point colour on
    # neighbouring petals, so the foliage can be indexed compactly.
    mask = np.zeros(len(n), dtype=bool)
    for lo, hi in mesh.foliage:
        mask[lo:hi] = True
    points, groups = np.unique(xyz[mask], axis=0, return_inverse=True)
    sums = np.zeros((len(points), 6))
    groups = groups.ravel()
    np.add.at(sums, groups, np.c_[n[mask], a[mask, 5:]])
    smooth = sums[:, :3] / np.linalg.norm(sums[:, :3], axis=1)[:, None]
    # Keep a hard edge at concave joins between individual lobes.
    flat = n[mask]
    rounded = smooth[groups]
    n[mask] = np.where((rounded * flat).sum(1)[:, None] > 0.1, rounded, flat)
    a[mask, 5:] = (sums[:, 3:] / np.bincount(groups)[:, None])[groups]
    tangent = np.cross(n, [0, 1, 0])
    tangent[np.abs(n[:, 1]) > 1.0 - 1.0e-14] = [1, 0, 0]
    tangent /= np.linalg.norm(tangent, axis=1)[:, None]
    # Warm reflected light under the eaves and soft occlusion at grade.
    shade = 1 - np.clip(1 - xyz[:, 1:2] / 0.9, 0, 1) * [0.31, 0.27, 0.18]
    shade *= 1 + np.minimum(n[:, 1:2], 0) * [0.21, 0.23, 0.26]
    colors = np.rint(255 * ((a[:, 5:] + 14) / 269) ** 1.46 * shade)
    attrs = np.c_[xyz, n, uv, tangent, colors].round(7)
    # Stable first-use indexing preserves spatial locality for mesh LODs.
    _, ix, inv = np.unique(attrs, axis=0, return_index=True, return_inverse=True)
    order = np.argsort(ix)
    attrs = attrs[ix[order]]
    index = np.argsort(order)[inv.ravel()[ids.ravel()]]
    return {
        "POSITION": attrs[:, :3],
        "NORMAL": attrs[:, 3:6],
        "TEXCOORD_0": attrs[:, 6:8],
        "TANGENT": np.c_[attrs[:, 8:11], np.ones(len(attrs))],
        "COLOR_0": np.c_[attrs[:, 11:], np.full(len(attrs), 255)],
    }, index


def export(path, site):
    doc, old = read_glb(path)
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

    attr, ids = arrays(site)
    p = attr["POSITION"].astype("<f4")
    for mesh in doc["meshes"]:
        (prim,) = mesh["primitives"]
        if mesh["name"].endswith("-colonly"):
            prim["indices"] = copy(prim["indices"])
            prim["attributes"] = {k: copy(v) for k, v in prim["attributes"].items()}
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
    doc["asset"]["generator"] = "Sunday Rides / Heritage Green"
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    out = (
        struct.pack("<4sIII4s", b"glTF", 2, len(js) + len(data) + 28, len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )
    if out != path.read_bytes():
        with NamedTemporaryFile(dir=path.parent, delete=False) as f:
            f.write(out)
        tmp = Path(f.name)
        tmp.chmod(0o644)
        tmp.replace(path)
    print(path.stem, len(ids) // 3, "triangles", len(p), "vertices", len(out), "bytes", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=LANDMARKS)
    options = parser.parse_args()
    for name, build in BUILDERS.items():
        site = Site()
        build(site)
        export(options.directory / (name + ".glb"), site)
