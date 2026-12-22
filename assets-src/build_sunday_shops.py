"""Main Street shops for Sunday Rides. Python 3 + NumPy + Pillow.

    python3 assets-src/build_sunday_shops.py [game/assets/v2/buildings]

Use either export of the v2 storefronts as templates. Keep the original sign,
awning, indexed colliders, anchors and material bindings. The world replaces
the awning with shop_garden, but the rooftop race still uses the GLB fabric.

Coordinates follow build_sunday_houses. X runs along the street, Y points
out to the street (Godot -Z), Z is height. Each facade has its own local origin
on the wall. Proportions from the project's Main Street and Court Square
studies, especially the side alley, Trio's goosenecks, the arched stone bays
at the parade and the checkerboard arcade.
"""

import argparse
import json
import struct
from itertools import pairwise
from math import ceil, cos, floor, pi, sin, tau
from pathlib import Path
from tempfile import NamedTemporaryFile

import numpy as np
from build_sunday_houses import (
    BRICK,
    GLASS,
    IVORY,
    LAMP,
    WARM,
    House,
    arrays,
    tint,
    white,
)
from validate_assets import read_glb

BUILDINGS = Path(__file__).resolve().parents[1] / "game/assets/v2/buildings"
SIGNS = (-1, 1)
INK, IRON, SLATE, JADE = "292435", "283741", "587280", "247672"
WALNUT, CEDAR, SAFFRON, CORAL = "613831", "b0603a", "f6b040", "db5439"
BISQUE, OAT, GOLD, MINT = "dab28a", "fff1dc", "ffbf5f", "8abbaa"

# Wall wash (on the existing masonry atlas), shop joinery, upper sash, trim,
# showcase arrangement. No shop names are painted on these shared modules.
FINISH = {
    "brick_2f": ("ffede0", "165c59", "ffecd3", "ffd5a8", 0),
    "brick_3f": ("fff7e7", "673c32", "e3e8dd", "e8b388", 1),
    "brick_4f": ("f7d7bf", "254858", "384355", "ffdec4", 2),
    "brick_5f": ("efdad9", "215556", "fff2da", "ffe0b8", 3),
    "brick_2f_narrow": ("ffefe2", "89352f", "ffdda9", "fae0c0", 4),
    "brick_3f_corner": ("ffddd7", "284d45", "f4d8ae", "f5c389", 5),
    "stone_2f": ("fff9ea", "244c5c", "714339", "fff1de", 2),
    "stone_3f": ("f1eeee", "702e30", "355254", "fff7e3", 4),
    "stone_4f": ("ffeedd", "215449", "563a34", "fff2dd", 5),
    "stone_5f": ("faeddb", "653931", "314250", "fff0cc", 1),
    "stone_4f_corner": ("fbf2ea", "175761", "375866", "fff2dc", 3),
    "painted_2f": ("f6fae3", "a33c30", "2b5557", "fff5d4", 4),
    "painted_3f": ("c7f6ff", "3f3b50", "fffdf2", "ffefe1", 0),
    "painted_4f": ("f9e9c8", "73322f", "475868", "fff3de", 2),
    "painted_5f": ("d3dced", "203e50", "f5eacf", "ffdbad", 5),
    "painted_3f_narrow": ("e1ffed", "89403c", "2a4852", "fff0d3", 1),
}


def centers(a, b, n):
    return [a + (b - a) * (j + 0.5) / n for j in range(n)]


class Shop(House):
    def __init__(self, md, far, bounds):
        self.kind = md["name"].removeprefix("storefront_")
        self.style = md["style"]
        self.floors = md["total_floors"]
        self.narrow = md["variant"] == "narrow"
        self.corner = md["variant"] == "corner"
        self.width, self.depth = md["footprint_m"]
        self.h = md["roof_height_m"]
        self.wall, self.enamel, self.sash, self.trim, self.display = FINISH[self.kind]
        self.lo, self.hi = bounds
        self.far = far
        self.bungalow = False
        self.vertices = []
        self.indices = []
        self.frame = (0, 0, 1, 0)
        self.balcony = (0 if self.style == "painted" else 1) if md["balcony_surfaces"] else None
        # The world clamps the entrance centre on the 4 m lots. Keep the
        # full 1.60 x 2.60 m opening leading into its pooled 3.60 m lobby.
        self.entry_x = max(md["markers_godot_m"]["entrance"][0], -self.width / 2 + 1.15)

    def rail(self, x, d, z, w, h, c, back=0, *, skip="", cell=IVORY):
        """A member let into the wall, with open back and optional hidden edges."""
        self.box(x, (back + d) / 2, z, w, d - back, h, c, cell, "b" + skip)

    def pane(self, a, b, l, t, d, color=white, cell=IVORY, *, shade=1, lit=False):
        u, v = (0.19, 0.55) if lit else (0.65, 0.92)
        if cell != GLASS:
            u, v = 0.12, 0.88
        self.face(
            [(a, d, l), (a, d, t), (b, d, t), (b, d, l)],
            color,
            cell,
            [(0.1, v), (0.1, u), (0.9, u), (0.9, v)],
            (shade, 1, 1, shade),
        )

    def diamond(self, x, d, z, w, h, c, cell=IVORY):
        self.face([(x - w, d, z), (x, d, z + h), (x + w, d, z), (x, d, z - h)], c, cell)

    def disk(self, x, d, z, r, c, cell=IVORY, n=10):
        self.face([(x + r * sin(tau * i / n), d, z + r * cos(tau * i / n)) for i in range(n)], c, cell)

    def pot(self, x, d, z, profile, c, n=8, cell=IVORY):
        """Turned shapes, closed top and bottom. Profile entries are (height, radius)."""
        rings = [
            [(x + r * sin(tau * i / n), d + r * cos(tau * i / n), z + h) for i in range(n)]
            for h, r in profile
        ]
        for lower, upper in pairwise(rings):
            for j in range(n):
                self.face([lower[j - 1], upper[j - 1], upper[j], lower[j]], c, cell)
        self.face(rings[0], c, cell)
        self.face(rings[-1][::-1], c, cell)

    def masonry(self, a, b, l, t, d=0, wash=None):
        """Continue the bond through lintels and between stacked floors. Repeat
        in whole brick pairs inside the atlas, leaving gutters on all sides.
        """
        stone = self.style == "stone"
        sx, sy = (2.0, 3.1 * 2 / 3) if stone else (8 / 3, 3.1)
        ux, uy = (342, 340) if stone else (432, 456)
        for i in range(floor(a / sx), ceil(b / sx)):
            x0, x1 = max(a, i * sx), min(b, (i + 1) * sx)
            if x1 - x0 < 1e-5:
                continue
            u, r = [(36 + ux * (x / sx - i)) / 512 for x in (x0, x1)]
            for j in range(floor(l / sy), ceil(t / sy)):
                z0, z1 = max(l, j * sy), min(t, (j + 1) * sy)
                if z1 - z0 < 1e-5:
                    continue
                v, s = [(28 + uy * (1 + j - z / sy)) / 512 for z in (z1, z0)]
                self.face(
                    [(x0, d, z0), (x0, d, z1), (x1, d, z1), (x1, d, z0)],
                    wash or self.wall,
                    BRICK,
                    [(u, s), (u, v), (r, v), (r, s)],
                )

    def glass(self, x, d, l, t, w, seed, lit, shop=False):
        """A cool reflected sky above the meeting rail and a diagonal glint
        on deep glass. The original emissive swatch only lights selected panes.
        """
        a, b = x - w / 2, x + w / 2
        h = t - l
        self.pane(a, b, l, t, d, white, GLASS, lit=lit, shade=0.71)
        color = ("6c98a5", "6ba1aa", "648698", "749ca8")[seed % 4]
        k = 0.27 if shop else 0.35
        self.face(
            [
                (a, d + 0.006, t - h * k),
                (a, d + 0.006, t),
                (b, d + 0.006, t),
                (b, d + 0.006, t - h * (k - 0.08)),
            ],
            color,
            shade=(0.54, 0.97, 1, 0.66),
        )
        if not self.far or shop:
            for u, v in ((0.12, 0.14), (0.3, 0.037)):
                self.face(
                    [
                        (a + i * w, d + 0.014, l + j * h)
                        for i, j in ((u, 0), (u + 0.4, 1), (u + 0.4 + v, 1), (u + v, 0))
                    ],
                    "95b6bb",
                    shade=(0.4, 0.9, 0.86, 0.43),
                )
                if self.far:
                    break

    def picture(self, x, d, z, w, seed):
        """Gilt frames with little cut-paper views of the Blue Ridge."""
        h = w * 0.67
        self.rect(x, d, z, w, h, GOLD)
        self.rect(x, d + 0.008, z, w * 0.95, h * 0.93, OAT)
        a, b = x - w * 0.41, x + w * 0.41
        base = z - h * 0.35
        self.pane(a, b, base, z + h * 0.35, d + 0.015, ("fb9865", "8ec4c6")[seed % 2], shade=0.8)
        self.disk(x + w * 0.14, d + 0.022, z + h * 0.14, w * 0.078, OAT, WARM, 8 if self.far else 14)
        for i, (sx, c) in enumerate(((-0.18, SLATE), (0.15, "266260"), (-0.08, "244157"))):
            y = d + 0.027 + i * 0.006
            self.face([(a, y, base), (x + sx * w, y, z + (0.21 - i * 0.14) * h), (b, y, base)], c)

    def fern(self, x, d, z, size, seed):
        c = (CORAL, "4d9398", "eda246")[seed % 3]
        r = size * 0.22
        h = size * 0.36
        if self.far:
            self.face([(x - r * 0.75, d, z), (x - r, d, z + h), (x + r, d, z + h), (x + r * 0.75, d, z)], c)
        else:
            self.pot(x, d, z, [(0, r * 0.7), (h * 0.73, r), (h * 0.78, r * 1.1), (h, r * 1.1)], c)
            self.rect(x, d + r * 1.08, z + 0.61 * h, r * 1.8, h * 0.09, OAT)
        n = 5 if self.far else 9
        for i in range(n):
            angle = -1.13 + 2.26 * i / (n - 1)
            length = size * (0.6 + (i % 3) * 0.08)
            dx, dz = sin(angle) * length, cos(angle) * length
            o = (x, d + 0.01 * i, z + 0.91 * h)
            a, b, t = o
            self.face(
                [
                    o,
                    (a + dx * 0.44 - dz * 0.14, b, t + 0.44 * dz + dx * 0.14),
                    (a + dx, b, t + dz),
                    (a + dx * 0.58 + dz * 0.13, b, t + 0.58 * dz - dx * 0.13),
                ],
                ("4b9461", "adc449", "72b351", "43a681")[(seed + i) % 4],
                shade=(0.61, 0.88, 1, 0.71),
            )

    def books(self, x, d, z, w, seed):
        n = max(4, round(w / 0.08))
        for i, a in enumerate(centers(x - w / 2, x + w / 2, n)):
            k = seed * 3 + i * 7
            c = (CORAL, MINT, GOLD, SLATE, "cc4244", OAT, "397d7d", "cd763c", "6c5177")[k % 9]
            h = 0.195 + 0.023 * (k % 5)
            if self.far:
                self.rect(a, d, z + h / 2, w / n * 0.93, h, c)
            else:
                front = d + 0.012 * (k % 3)
                self.rail(a, front, z + h / 2, w / n * 0.93, h, c, d - 0.13, skip="d")
                self.rect(a, front + 0.005, z + h * 0.72, w / n * 0.75, 0.024, BISQUE)
                self.rect(a, front + 0.005, z + 0.034, w / n * 0.79, 0.011, GOLD)

    def crockery(self, x, d, z, shape):
        color = (MINT, "e28647", OAT)[shape]
        h = (0.32, 0.21, 0.148)[shape]
        if self.far:
            self.rect(x, d, z + h * 0.5, 0.16, h, color)
            return
        if shape == 2:
            self.pot(x, d, z, [(0, 0.086), (0.022, 0.118)], BISQUE)
            self.pot(x, d, z + 0.022, [(0, 0.052), (0.04, 0.08), (0.124, 0.092)], OAT)
            self.disk(x + 0.094, d, z + 0.092, 0.042, OAT)
            self.disk(x + 0.094, d + 0.005, z + 0.092, 0.022, WALNUT)
        else:
            self.pot(x, d, z, [(0, 0.066), (h * 0.4, 0.105), (h * 0.82, 0.057), (h, 0.063)], color)
            self.pot(x, d, z + h, [(0, 0.068), (0.024, 0.068)], GOLD)

    def pendant(self, x, d, z, drop, color):
        """Copper cord, enamel shade with a rolled rim and warm milk glass."""
        if self.far:
            self.rect(x, d, z - drop * 0.5, 0.032, drop, IRON)
            self.disk(x, d + 0.01, z - drop - 0.08, 0.082, white, LAMP, 8)
            self.face(
                [
                    (x - 0.17, d + 0.02, z - drop - 0.08),
                    (x - 0.07, d + 0.02, z - drop + 0.04),
                    (x + 0.07, d + 0.02, z - drop + 0.04),
                    (x + 0.17, d + 0.02, z - drop - 0.08),
                ],
                color,
            )
            return
        self.lathe(x, d, [(z - drop, 0.012), (z, 0.012)], IRON, 5)
        self.pot(x, d, z - drop - 0.19, [(0, 0.038), (0.048, 0.076), (0.128, 0.088)], white, 9, LAMP)
        self.pot(x, d, z - drop - 0.08, [(0, 0.16), (0.023, 0.16), (0.113, 0.062), (0.134, 0.061)], color, 10)
        self.lathe(x, d, [(z - drop - 0.079, 0.165), (z - drop - 0.062, 0.165)], GOLD, 10)

    def showcase(self, x, w, theme):
        """Shallow window displays fit inside the lobby's 30 cm front wall."""
        a, b = x - w / 2, x + w / 2
        self.glass(x, -0.265, 0.565, 2.595, w, theme, True, shop=True)
        self.rail(x, 0.135, 0.295, w, 0.59, self.enamel, -0.27, skip="lrd")
        self.rail(x, 0.205, 0.6, w, 0.082, BISQUE, -0.268, skip="lr")
        self.rect(x, 0.211, 0.61, w, 0.022, GOLD)
        self.rail(x, 0.16, 0.087, w, 0.174, IRON, skip="lrd")
        self.rect(x, 0.143, 0.365, w - 0.18, 0.254, tint(self.enamel, 1.37))
        self.rect(x, 0.151, 0.365, w - 0.235, 0.199, tint(self.enamel, 0.72))
        if not self.far:
            for s in SIGNS:
                self.diamond(x + s * (w / 2 - 0.21), 0.16, 0.365, 0.047, 0.064, GOLD)
            self.rect(x, 0.156, 0.462, w - 0.25, 0.018, GOLD)

        # Transom and prismatic coloured border. Lamps hang just behind it.
        color = (MINT, "f9cc70", "ff906b", "88c8cf")[theme % 4]
        self.pane(a, b, 2.19, 2.598, 0.068, color, WARM, shade=0.8)
        self.rail(x, 0.163, 2.19, w, 0.09, self.enamel, 0.03, skip="lr")
        self.rect(x, 0.172, 2.186, w, 0.023, GOLD)
        panes = 4 if theme % 2 == 0 else 3
        for j, xx in enumerate(centers(a, b, panes)):
            self.rect(xx, 0.078, 2.408, w / panes - 0.046, 0.352, IRON)
            if not self.far:
                self.diamond(xx, 0.09, 2.405, 0.108, 0.155, color, WARM if j % 2 else IVORY)
                self.diamond(xx, 0.101, 2.405, 0.047, 0.078, OAT, LAMP)
        self.pendant(
            x + (0.16 if theme % 2 else -0.19),
            -0.023,
            2.605,
            0.6 + (theme % 3) * 0.075,
            (JADE, CORAL, SAFFRON)[theme % 3],
        )

        # Stagger the table and the lower run of the display. Keep the
        # central part of each window quiet enough to read from a bicycle.
        s = -1 if theme in (0, 3, 5) else 1
        table = x + 0.18 * w * s
        self.rail(table, 0.053, 0.811, w * 0.46, 0.34, WALNUT, -0.222, skip="ud")
        self.rail(table, 0.081, 0.997, w * 0.5, 0.048, CEDAR, -0.227)
        self.rect(table, 0.062, 0.929, w * 0.46, 0.026, GOLD)
        if theme in (0, 3):
            self.picture(table, -0.215, 1.26, min(w * 0.4, 0.63), theme)
            self.books(x - 0.2 * s * w, 0.051, 0.641, w * 0.3, theme)
            if not self.far:
                self.fern(table + 0.19, -0.031, 1.021, 0.29, theme)
        elif theme in (1, 4):
            self.fern(table, -0.041, 1.021, 0.48, theme)
            for j in range(2):
                self.crockery(x - s * (w * 0.215 + (j - 0.5) * 0.254), -0.05, 0.641, 2 if theme == 1 else j)
        else:
            self.fern(x - 0.237 * w * s, -0.032, 0.641, 0.54, theme)
            if theme == 2:
                self.books(table, 0.046, 1.021, w * 0.366, theme)
            else:
                for j in range(2):
                    self.crockery(table + (j - 0.5) * 0.262, -0.05, 1.021, j)
        if not self.far:
            # Angled little cards on gilded feet under the glass.
            u = x + 0.342 * s * w
            self.rail(u, 0.112, 0.657, 0.164, 0.032, GOLD, 0.054, skip="d")
            self.rect(u, 0.094, 0.753, 0.19, 0.156, OAT)
            for j, length in enumerate((0.094, 0.133, 0.099)):
                self.rect(u, 0.099, 0.793 - 0.038 * j, length, 0.018, CORAL if j == 0 else INK)

    def leaf(self, x, w):
        """Glazed door with recessed panels, kick plate and a return handle."""
        a, b = x - w / 2, x + w / 2
        self.pane(a, b, 0.028, 2.56, 0, self.enamel)
        self.glass(x, 0.014, 0.56, 2.415, w - 0.17, 3, True)
        self.rail(x, 0.043, 1.978, w - 0.14, 0.063, self.enamel)
        self.rect(x, 0.032, 0.146, w - 0.10, 0.155, GOLD)
        self.rect(x, 0.006, 0.37, w - 0.174, 0.179, tint(self.enamel, 1.38))
        self.rect(x, 0.015, 0.37, w - 0.221, 0.125, tint(self.enamel, 0.73))
        self.rail(a + 0.082, 0.056, 1.167, 0.085, 0.553, WALNUT)
        self.box(a + 0.082, 0.109, 1.167, 0.042, 0.052, 0.49, GOLD, skip="ud")
        for z in (0.926, 1.41):
            self.rail(a + 0.082, 0.139, z, 0.05, 0.048, GOLD, 0.051)

    def lobby(self, a, b):
        """The walk-in lobby shares the runtime's interior extents. Its lined
        returns and back wall also close the shell outside the 30 m lobby pool.
        """
        w = self.width - 0.67
        back = -3.563
        inside = -0.335
        self.pane(-w / 2, w / 2, 0, 3.022, back, "a76042", shade=0.41)
        for s in SIGNS:
            with self.at(s * w / 2, 0, s * pi / 2):
                p, q = sorted((s * back, s * inside))
                self.pane(p, q, 0, 3.022, 0, "e6bb86", shade=0.54)
                self.pane(p, q, 0, 0.912, 0.015, self.enamel)
                self.pane(p, q, 0.912, 0.967, 0.022, CEDAR)
                self.picture((p + q) / 2, 0.02, 1.8, 1.27, self.display)
        # The inner face stops at the exact opening in world_builder._lobby.
        for l, r, z in [(-w / 2, a, 0), (b, w / 2, 0), (a, b, 2.6)]:
            self.pane(r, l, z, 3.022, inside, "ba8b68")
        self.face(
            [(-w / 2, back, 0.036), (w / 2, back, 0.036), (w / 2, inside, 0.036), (-w / 2, inside, 0.036)],
            "996142",
        )
        self.face(
            [(w / 2, back, 3.022), (-w / 2, back, 3.022), (-w / 2, inside, 3.022), (w / 2, inside, 3.022)],
            "bd8261",
        )
        self.pane(-w / 2, w / 2, 0.14, 1.06, back + 0.028, self.enamel)
        self.rail(0, back + 0.17, 1.06, w, 0.092, CEDAR, back)
        self.pane(-w / 2, w / 2, 2.85, 2.91, back + 0.017, GOLD, WARM)
        self.picture(self.entry_x, back + 0.07, 1.922, 1.42, self.display)
        self.pendant(self.entry_x, -2.5, 3.02, 0.398, self.enamel)
        if not self.narrow:
            self.picture(1.626, back + 0.07, 1.92, 1.81, self.display + 1)
            self.pendant(0.8, -2.5, 3.02, 0.45, CORAL)
        if not self.far:
            self.fern(b + 0.49, back + 0.04, 1.106, 0.518, self.display)
            self.books(b + 1.05, back + 0.146, 1.106, 0.4, 6)
        # Open door parked inside on the right jamb, entirely clear of the path.
        with self.at(b + 0.145, -0.343, pi / 2):
            self.leaf(-0.392, 0.782)
        # Tiled threshold, framed in brass, like the checkerboard on the square.
        self.box(self.entry_x, -0.354, 0.024, 1.6, 1.09, 0.048, GOLD, skip="bd")
        n = 4 if self.far else 8
        r = 1.52 / n
        for i in range(n):
            for j in range(n // 2):
                x, y = a + 0.04 + i * r, -0.65 + j * r
                self.face(
                    [(x, y, 0.053), (x + r, y, 0.053), (x + r, y + r, 0.053), (x, y + r, 0.053)],
                    OAT if (i + j) % 2 else IRON,
                )

    def portico(self, side, reach):
        """Street joinery, mounting board and shade supports. Sign and fabric
        are separate selectable mesh nodes. The coloured stripe is per instance.
        """
        r = self.width / 2
        a, b = self.entry_x - 0.8, self.entry_x + 0.8
        if side:
            # The second front has an entrance marker but no walk-in lobby.
            for x in (self.entry_x - 0.4, self.entry_x + 0.4):
                with self.at(x, -0.116):
                    self.leaf(0, 0.8)
            self.rail(self.entry_x, 0.04, 1.28, 0.052, 2.56, self.enamel, -0.145, skip="ud")
            self.rail(self.entry_x, 0.14, 0.056, 1.60, 0.112, BISQUE, -0.123, skip="d")
        else:
            self.lobby(a, b)

        self.rail(0, 0.205, 2.679, self.width, 0.158, IRON, -0.34, skip="u")
        self.rail(0, 0.286, 2.99, self.width - 0.20, 0.515, self.enamel, -0.342)
        self.rail(0, 0.344, 3.243, self.width - 0.128, 0.052, GOLD, 0.136)
        self.rail(0, 0.252, 3.294, self.width - 0.02, 0.077, self.trim, -0.05)
        self.rail(0, 0.221, 2.62, self.width - 0.086, 0.05, GOLD, 0.142)
        left, right = b + 0.328, r - (0.32 if self.narrow else 0.42)
        n = 1 if self.narrow else (4 if (self.style == "painted" and self.floors in (2, 5)) else 3)
        step = (right - left) / n
        for i in range(n):
            x = left + step * (i + 0.5)
            self.showcase(x, step, (self.display + i * 2 + side) % 6)
            if i:
                self.rail(x - step / 2, 0.201, 1.3, 0.124, 2.6, self.enamel, -0.27, skip="ud")
                self.rect(x - step / 2, 0.21, 1.441, 0.029, 2.198, GOLD)
                self.rail(x - step / 2, 0.22, 0.28, 0.164, 0.56, IRON, 0.154, skip="d")
        # Fluted or recessed pilasters, returned all the way to the glazing.
        for lo, hi in [(-r, a), (b, left), (right, r)]:
            x, w = (lo + hi) / 2, hi - lo
            self.rail(x, 0.172, 1.3, w, 2.6, self.enamel, -0.342, skip="ud")
            self.rail(x, 0.235, 0.179, w - 0.026, 0.358, IRON, 0.167, skip="d")
            self.rail(x, 0.243, 0.376, w - 0.01, 0.063, BISQUE, 0.163)
            self.rail(x, 0.229, 2.444, w - 0.018, 0.288, self.trim, 0.152, skip="u")
            self.rect(x, 0.238, 2.391, w - 0.027, 0.036, GOLD)
            self.rect(x, 0.183, 1.358, w - 0.105, 1.815, tint(self.enamel, 0.72))
            for s in SIGNS:
                self.rect(x + s * (w / 2 - 0.052), 0.197, 1.357, 0.028, 1.823, self.trim)
            if not self.far:
                for z in (0.55, 2.102):
                    self.diamond(x, 0.191, z, 0.07, 0.08, GOLD)
                self.rect(x, 0.19, 1.316, 0.024, 1.247, tint(self.enamel, 1.42))
        # Solid end blocks and slender goosenecks between, clear of the
        # planters at +/-2.48 and of the central walkable balcony.
        for s in SIGNS:
            x = (r - 0.164) * s
            self.rail(x, 0.349, 2.99, 0.112, 0.46, WALNUT, 0)
            self.diamond(x, 0.359, 2.99, 0.045, 0.131, GOLD)
            x = (1.339 if self.narrow else 1.381) * s
            self.rail(x, 0.221, 3.4, 0.141, 0.18, IRON)
            with self.at(x, 0, pi / 2):
                line = [(0.18, 3.394), (0.361, 3.526), (0.564, 3.536), (0.666, 3.429)]
                for u, v in pairwise(line):
                    self.bar(u, v, 0.018, 0.039, IRON, 0.036)
            if self.far:
                self.rail(x, 0.769, 3.408, 0.22, 0.092, IRON, 0.55)
                self.rect(x, 0.78, 3.368, 0.182, 0.042, white, LAMP)
            else:
                self.pot(
                    x, 0.67, 3.358, [(0, 0.156), (0.022, 0.156), (0.104, 0.053), (0.131, 0.047)], IRON, 9
                )
                self.lathe(x, 0.67, [(3.357, 0.161), (3.374, 0.161)], GOLD, 9)
                self.pot(x, 0.67, 3.331, [(0, 0.078), (0.024, 0.132), (0.036, 0.126)], white, 9, LAMP)

        # Original valance starts at .24 m and stops at 1.18 m. Tie the
        # stretcher to the face of the pilasters below both fabric profiles.
        tip = min(reach, 1.151379)
        self.box(0, tip - 0.026, 2.347, self.width - 0.372, 0.052, 0.044, IRON)
        for s in SIGNS:
            with self.at(s * (r - 0.231), 0, pi / 2):
                self.bar((0.141, 2.105), (tip - 0.024, 2.35), 0.023, 0.042, IRON, 0.046)
                self.bar((0.159, 2.509), (tip - 0.025, 2.341), 0.02, 0.035, IRON, 0.04)
                if not self.far:
                    self.bar((0.353, 2.142), (0.58, 2.412), 0.016, 0.031, GOLD, 0.031)
                    for s2 in SIGNS:
                        self.disk(0.261, s2 * 0.026, 2.136, 0.046, GOLD, n=8)

    def fanlight(self, x, z, w, rise, seed):
        """Segmental lintel with tapered voussoirs, a proud key and radial iron."""
        stone = self.style == "stone"
        color = self.trim if stone else "ca6847"
        n = 5 if self.far else 11
        r = w * 0.5

        def edge(i, outer, d):
            f = 2 * i / n - 1
            return (x + (r + outer * 0.165) * f, d, z + (1 - f * f) * rise + outer * 0.164)

        self.face([edge(i, 0, 0.016) for i in range(n + 1)], "3c6070" if seed % 2 else "39535d")
        for i in range(n):
            key = i == n // 2
            depth = 0.217 if key else 0.132
            p, q = edge(i, 0, depth), edge(i + 1, 0, depth)
            a, b = edge(i, 1, depth), edge(i + 1, 1, depth)
            self.face([p, a, b, q], OAT if key else tint(color, (0.89, 1, 0.94)[i % 3]))
            if not self.far:
                self.face([p, q, edge(i + 1, 0, 0.012), edge(i, 0, 0.012)], tint(color, 0.6))
                self.face([a, edge(i, 1, 0), edge(i + 1, 1, 0), b], tint(color, 0.96))
                if key:
                    for j in (i, i + 1):
                        side = [edge(j, 0, 0.132), edge(j, 1, 0.132), edge(j, 1, depth), edge(j, 0, depth)]
                        self.face(side if j == i else side[::-1], BISQUE)
        if self.far:
            return
        for i in (2, 4, 7, 9):
            px, _, pz = edge(i, 0, 0)
            self.bar((x, z), (px, pz), 0.041, 0.033, self.trim)
        self.disk(x, 0.052, z, 0.092, GOLD, n=10)

    def upper_window(self, x, low, high, w, rise, seed, balcony, box):
        """Recessed sash with reveals, meeting rail and individually drawn shades."""
        a, b = x - w / 2, x + w / 2
        z, h = (low + high) / 2, high - low
        stone = self.style == "stone"
        painted = self.style == "painted"
        surround = self.trim if stone or painted else "a45640"
        self.pane(a, b, low, high, -0.137, INK)
        self.glass(x, -0.128, low + 0.073, high - 0.071, w - 0.159, seed, seed % 5 in (0, 1, 3))
        # Drawn shades, linen drapes or a clear sash. The far tier keeps the
        # same rooms lit, including the lower sashes on the balconies.
        if seed % 4 == 1:
            self.rect(x, -0.098, high - 0.264, w - 0.16, 0.409, BISQUE, WARM, shade=0.74)
            self.rect(x, -0.089, high - 0.454, w - 0.179, 0.046, GOLD)
        elif seed % 4 != 2:
            for s in SIGNS:
                end = x + s * (w / 2 - 0.081)
                u = end - s * w * 0.19
                p = sorted((end, u))
                self.pane(
                    *p, low + 0.085, high - 0.078, -0.097, "e8a164", WARM if seed % 3 else IVORY, shade=0.67
                )
                if not self.far:
                    self.face(
                        [
                            (end, -0.09, low + 0.086),
                            (end, -0.09, high - 0.076),
                            (u, -0.09, high - 0.076),
                            (end - s * w * 0.089, -0.09, low + 0.086),
                        ],
                        "cc744d",
                        shade=(0.57, 0.9, 0.71, 1),
                    )
        for s in SIGNS:
            xx = x + s * w / 2
            self.rail(xx + s * 0.052, 0.068, z, 0.125, h, surround, -0.138, skip="ud")
            self.rect(xx - s * 0.04, -0.048, z, 0.084, h, self.sash)
            if not self.far:
                self.rail(xx + s * 0.098, 0.096, z, 0.047, h, tint(surround, 1.13), 0.043, skip="ud")
                self.rect(xx - s * 0.084, -0.043, z, 0.024, h, tint(self.trim, 0.86))
        for v in (low, high):
            self.rail(x, 0.067, v, w, 0.137, self.sash, -0.138, skip="lr")
        y = low + h * (0.73 if balcony or painted else 0.56)
        self.rail(x, -0.024, y, w - 0.012, 0.062, self.sash, -0.11, skip="lr")
        cols = 2 if balcony or not painted else 3
        for i in range(1, cols):
            xx = a + i * w / cols
            if self.far:
                self.rect(xx, -0.014, z, 0.067, h, self.sash)
            else:
                self.rail(xx, 0.007, z, 0.072, h, self.sash, -0.097, skip="ud")
                self.rect(xx, 0.016, z, 0.023, h, tint(self.trim, 0.84))
        if not self.far:
            for xx in centers(a, b, cols):
                self.rect(xx, -0.046, (high + y) / 2, 0.029, high - y, self.sash)
            if not balcony:
                self.rect(x, -0.053, (high + y) / 2, w - 0.119, 0.034, self.sash)
            else:
                for s in SIGNS:
                    self.rail(x + s * 0.093, 0.018, low + 1.055, 0.031, 0.303, GOLD, -0.11)
        # The flower troughs supplied by shop_garden start 3.6575 m above
        # ground. Their solid shelf is part of the shell, including LOD1.
        if box:
            self.rail(x, 0.581, 3.59875, 1.83, 0.1175, self.trim, -0.013)
            for s in SIGNS:
                self.rail(x + s * 0.602, 0.451, 3.453, 0.128, 0.183, tint(self.trim, 0.82), skip="u")
        if not balcony:
            self.rail(x, 0.278, low - 0.069, w + 0.443, 0.143, self.trim, -0.014)
            if not self.far:
                self.rail(x, 0.193, low - 0.185, w + 0.267, 0.091, tint(self.trim, 0.82), skip="u")
                self.rect(x, 0.285, low - 0.047, w + 0.404, 0.026, OAT)
        if rise:
            self.fanlight(x, high, w, rise, seed)
        else:
            self.rail(x, 0.159, high + 0.11, w + 0.338, 0.181, self.trim if not painted else self.sash)
            if not self.far:
                self.rail(x, 0.232, high + 0.212, w + 0.478, 0.078, self.trim)
                if painted:
                    for u in centers(a, b, 3):
                        self.diamond(u, 0.172, high + 0.11, 0.056, 0.065, GOLD)
                elif stone:
                    self.rail(x, 0.202, high + 0.121, 0.207, 0.259, OAT)

    def gallery(self, base, reach):
        """A central French balcony with wrought iron returns. The top of
        the slab coincides with balcony-colonly, including the +X return.
        """
        self.rail(0, 1.185, base - 0.055, 2.15, 0.11, IRON, -0.02)
        self.rect(0, 1.191, base - 0.041, 2.11, 0.028, GOLD)
        if self.narrow:
            # On this one balcony the flower box is behind the balustrade.
            self.rail(0, 0.564, 3.609, 1.77, 0.097, self.enamel)
            for s in SIGNS:
                self.rail(s * 0.632, 0.424, 3.455, 0.09, 0.23, IRON, skip="ud")
        front = reach - 0.034
        for s in SIGNS:
            self.box(s * 1.033, front, base + 0.54, 0.072, 0.063, 1.08, IRON, skip="d")
            self.box(s * 1.033, front, base + 1.078, 0.094, 0.067, 0.063, GOLD, skip="d")
            with self.at(s * 0.824, 0, pi / 2):
                if base > 4:
                    self.bar((0.027, base - 0.666), (1.082, base - 0.124), 0.042, 0.084, IRON, 0.084)
                else:
                    # Keep the underside of the painted-row deck above the sign.
                    self.bar((0.360, base - 0.146), (1.058, base - 0.133), 0.04, 0.049, GOLD, 0.08)
            with self.at(s * 1.033, 0, pi / 2):
                for z in (base + 0.131, base + 1.012):
                    self.box(0.587, 0, z, front, 0.052, 0.054, IRON)
                for u in centers(0.092, front - 0.036, 6):
                    if self.far:
                        self.rect(u, 0, base + 0.577, 0.038, 0.865, IRON)
                    else:
                        self.box(u, 0, base + 0.577, 0.034, 0.033, 0.871, IRON, skip="ud")
        for z, height in [(0.13, 0.041), (0.842, 0.037), (1.012, 0.067)]:
            self.box(0, front, base + z, 2.045, 0.068, height, IRON, skip="lr")
        self.rect(0, reach - 0.003, base + 1.052, 2.031, 0.013, CEDAR)
        for i, x in enumerate(centers(-1.016, 1.016, 11)):
            if self.far:
                self.rect(x, front, base + 0.577, 0.036, 0.865, IRON)
            else:
                self.box(x, front, base + 0.577, 0.029, 0.031, 0.879, IRON, skip="ud")
                self.diamond(x, front + 0.023, base + 0.922, 0.053, 0.062, GOLD)
                if i % 2:
                    for s in SIGNS:
                        self.bar((x, base + 0.83), (x + 0.172 * s, base + 0.498), front + 0.019, 0.024, IRON)
                        self.bar((x, base + 0.152), (x + 0.172 * s, base + 0.498), front + 0.019, 0.024, IRON)
                    self.diamond(x, front + 0.026, base + 0.498, 0.047, 0.09, GOLD)

    def stories(self, side, reach):
        r = self.width / 2
        xs = [0] if self.narrow else [-2.48, 0, 2.48]
        for i in range(self.floors - 1):
            floor_z = 3.3 + 3.1 * i
            balcony = i == self.balcony
            for j, x in enumerate(xs):
                door = balcony and x == 0
                trough = i == 0 and not door and (self.narrow or x != 0)
                seed = self.display * 3 + self.floors + i * 7 + j * 11 + side
                low = floor_z + (0.083 if door else 0.603)
                arched = (
                    self.style == "brick"
                    and (i == 0 or i == self.floors - 2)
                    or self.style == "stone"
                    and (i == 0 or self.floors == 5 and i == 3)
                    or self.narrow
                    and i == 1
                )
                rise = (0.438 if self.style == "stone" else 0.296) if arched else 0
                high = floor_z + 2.446 - rise
                w = 1.55 if door else 1.49 + (0.15 if self.style == "painted" else 0)
                if self.narrow:
                    w += 0.273
                if j == 1 and not door and self.style == "stone":
                    w += 0.15
                # Punched openings, not a glazed layer floating in front of
                # the brick. Keep the jambs and the sash in the distance tier.
                left = -r if not j else (xs[j - 1] + x) / 2
                right = r if j == len(xs) - 1 else (x + xs[j + 1]) / 2
                a, b = x - w / 2, x + w / 2
                self.masonry(left, a, floor_z, floor_z + 3.1)
                self.masonry(b, right, floor_z, floor_z + 3.1)
                self.masonry(a, b, floor_z, low)
                self.masonry(a, b, high, floor_z + 3.1)
                self.upper_window(x, low, high, w, rise, seed, door, trough)
            if balcony:
                self.gallery(floor_z + 0.04, reach)
            if i:
                self.rail(0, 0.094, floor_z + 0.025, self.width - 0.044, 0.117, self.trim)
                if not self.far:
                    self.rect(0, 0.014, floor_z - 0.098, self.width - 0.044, 0.094, tint(self.enamel, 0.82))
                    self.rail(0, 0.133, floor_z + 0.109, self.width - 0.018, 0.063, tint(self.trim, 0.82))
        # Pilasters and their capitals bind the upper floors into bays.
        for s in SIGNS:
            xx = s * (r - 0.171)
            self.rail(
                xx,
                0.131,
                (3.31 + self.h) / 2,
                0.26,
                self.h - 3.31,
                self.trim if self.style != "brick" else "a45339",
            )
            if not self.far:
                self.rect(xx, 0.14, (3.31 + self.h) / 2, 0.092, self.h - 3.43, tint(self.trim, 0.73))
                for i in range(self.floors - 1):
                    z = 3.475 + i * 3.1
                    self.rail(xx, 0.164, z, 0.329, 0.263, self.trim)
                    self.rail(xx, 0.198, z + 0.153, 0.342, 0.05, BISQUE)
                    self.diamond(xx, 0.179, z, 0.091, 0.093, self.enamel)

    def narrow_trim(self):
        """Folding shutters and rosettes on the two single-bay shop houses."""
        brick = self.style == "brick"
        color = "264e4a" if brick else self.sash
        for i in range(self.floors - 1):
            z = 4.898 + i * 3.1
            for s in SIGNS:
                x = s * 1.393
                self.rail(x, 0.084, z, 0.461, 1.913, color)
                for u in SIGNS:
                    self.rail(x + u * 0.194, 0.126, z, 0.063, 1.899, tint(color, 1.32), 0.068)
                    zz = z + 0.914 * u
                    self.rail(x, 0.139, zz, 0.462, 0.073, color, 0.062)
                for level in centers(z - 0.873, z + 0.873, 16):
                    if self.far:
                        self.rect(x, 0.108, level, 0.349, 0.063, tint(color, 1.31))
                    else:
                        self.rail(x, 0.124, level, 0.345, 0.068, tint(color, 1.31), 0.078, skip="lr")
                        self.rect(x, 0.129, level + 0.029, 0.336, 0.012, tint(MINT, 0.67))
                if not self.far:
                    for v in SIGNS:
                        self.rail(x, 0.144, z + v * 0.565, 0.419, 0.054, IRON, 0.112)
                        for u in SIGNS:
                            self.disk(x + u * 0.164, 0.149, z + v * 0.565, 0.019, GOLD, n=7)
                cx, cz = s * 1.379, z + 1.142
                self.disk(cx, 0.022, cz, 0.159, self.trim, n=14)
                self.disk(cx, 0.027, cz, 0.127, color, n=14)
                for j in range(6):
                    t = tau * j / 6
                    self.diamond(cx + 0.076 * sin(t), 0.034, cz + 0.076 * cos(t), 0.031, 0.038, GOLD)
                self.disk(cx, 0.037, cz, 0.037, OAT, n=8)
        if brick:
            # Rubbed brick quoins and cream impost courses at the narrow lot.
            for s in SIGNS:
                for i, z in enumerate(centers(3.68, self.h - 0.34, 16)):
                    w = 0.279 if i % 2 else 0.333
                    self.rail(s * 1.828, 0.177, z, w, 0.136, ("b96342", "ce7d54")[i % 2], 0.126)
                for i in range(3):
                    self.rail(s * 1.415, 0.115, 3.557 + i * 0.094, 0.465 - i * 0.043, 0.075, self.trim)
                self.sconce(s * 1.831)

    def sconce(self, x):
        """The two brass carriage lights either side of the little brick shop."""
        d, z = 0.346, 1.676
        self.rail(x, 0.241, z, 0.16, 0.453, IRON, 0.163)
        self.rail(x, d, z - 0.18, 0.054, 0.055, CEDAR, 0.218)
        if self.far:
            self.box(x, d, z, 0.204, 0.189, 0.311, white, WARM, skip="ud")
            self.box(x, d, z + 0.18, 0.237, 0.218, 0.063, IRON)
            self.box(x, d, z - 0.18, 0.237, 0.218, 0.063, IRON)
            return
        self.pot(x, d, z - 0.261, [(0, 0.03), (0.043, 0.034), (0.089, 0.126), (0.119, 0.122)], IRON, 12)
        self.pot(x, d, z - 0.15, [(0, 0.091), (0.301, 0.112)], white, 8, WARM)
        for i in range(8):
            with self.at(x, d, tau * i / 8):
                self.box(0, 0.109, z, 0.022, 0.025, 0.317, IRON, skip="ud")
                self.diamond(0, 0.126, z + 0.079, 0.021, 0.043, GOLD)
        self.pot(x, d, z + 0.15, [(0, 0.141), (0.038, 0.141), (0.111, 0.047), (0.122, 0.024)], IRON, 12)
        self.pot(x, d, z + 0.264, [(0, 0.022), (0.039, 0.037), (0.081, 0.009)], GOLD, 10)
        for v in (-0.163, 0.173):
            rad = 0.145 if v > 0 else 0.129
            self.lathe(x, d, [(z + v, rad), (z + v + 0.015, rad)], GOLD, 12)

    def cornice(self, side):
        """Shadow line, dentils and a rolled crown. The cap widens a little
        at its front edge to retain the kit's 17 cm eaves at row ends.
        """
        h, w = self.h, self.width
        r = w / 2
        brick = self.style == "brick"
        painted = self.style == "painted"
        color = self.enamel if painted else self.trim
        small = self.far and self.corner
        # Slightly different courses on neighbouring fronts keep projecting
        # row ends from sharing a coplanar face, even on flat lots.
        top = h + (0.191 if brick else 0.269 if painted else 0.352)
        self.rail(0, 0.212, h - 0.218, w, 0.286, tint(color, 0.64))
        self.rail(0, 0.284, h - 0.369, w - 0.052, 0.091, color, 0.064)
        self.rail(0, 0.329, (top + h - 0.18) / 2, w - 0.012, top - h + 0.042, color, -0.169)
        # At the outside corner the two cornices meet with a mitred return.
        end = r if self.corner else r + 0.17
        a, b = (-r, r + 0.118) if side else (-r - 0.17, end)
        self.box((a + b) / 2, 0.088, top - 0.055, b - a, 0.711, 0.11, self.trim)
        if small:
            return
        self.rail(0, 0.377, top - 0.132, w, 0.049, GOLD if painted else BISQUE, 0.28)
        count = (8 if self.narrow else 15) if brick else (5 if self.narrow else 11)
        for j, x in enumerate(centers(-r + 0.05, r - 0.05, count)):
            if self.far:
                self.rect(x, 0.315, h - 0.217, 0.19, 0.209, self.trim)
            else:
                self.rail(x, 0.302, h - 0.235, 0.172, 0.211, self.trim, 0.188)
                self.rail(x, 0.347, h - 0.158, 0.218, 0.096, self.trim, 0.201)
                if j % 2 == 0:
                    self.diamond(x, 0.314, h - 0.26, 0.058, 0.061, self.enamel)
        if self.floors == 2 or self.narrow or self.corner:
            # A taller central coping on the oldest, shorter shop lots.
            span = min(w * 0.62, 2.85)
            self.rail(0, 0.311, top + 0.127, span, 0.274, color, -0.101)
            self.rail(0, 0.348, top + 0.277, span + 0.137, 0.067, self.trim, -0.142)
            self.rect(0, 0.317, top + 0.132, span - 0.124, 0.161, tint(self.enamel, 0.83))
            for j in range(3):
                self.diamond((j - 1) * 0.198, 0.328, top + 0.135, 0.074, 0.067, GOLD)
        if not self.far:
            for s in SIGNS:
                x = s * (r - 0.283)
                self.rail(x, 0.39, h - 0.044, 0.398, 0.366, color, 0.301)
                self.disk(x, 0.402, h - 0.042, 0.142, self.enamel, n=14)
                for i in range(6):
                    a = tau * i / 6
                    self.diamond(x + 0.081 * cos(a), 0.412, h - 0.042 + 0.081 * sin(a), 0.034, 0.034, GOLD)
                self.disk(x, 0.412, h - 0.042, 0.037, OAT, n=7)

    def rear(self):
        """A service elevation and quieter fire walls for the spaces between lots."""
        w, dep, h = self.width, self.depth, self.h
        small = self.far and self.corner
        for s in SIGNS:
            if s > 0 and self.corner:
                continue
            with self.at(s * (w / 2 - 0.015), 0, -s * pi / 2):
                self.masonry(-dep / 2, dep / 2, 0, h + 0.136, wash=tint(self.wall, 0.9))
                self.rect(0, 0.009, 0.222, dep, 0.444, tint(self.trim, 0.55))
                self.rect(0, 0.008, h - 0.271, dep, 0.096, tint(self.trim, 0.75))
                if not self.far:
                    # Vertical rain stains under the coping, and pilasters
                    # held within the lot so neighbours can touch cleanly.
                    for u in centers(-dep / 2, dep / 2, 4):
                        self.masonry(u - 0.119, u + 0.119, 0.47, h, 0.011, tint(self.wall, 0.71))
                        self.rect(u, 0.017, h - 0.459, 0.299, 0.123, self.trim)
        with self.at(0, -dep / 2 + 0.012, pi):
            self.masonry(-w / 2, w / 2, 0, h + 0.115, wash=tint(self.wall, 0.83))
            self.rect(0, 0.015, 0.247, w - 0.01, 0.494, tint(self.trim, 0.49))
            n = 1 if self.narrow else 3
            for i in range(self.floors - 1):
                z = 4.93 + 3.1 * i
                for j, x in enumerate(centers(-w * 0.431, w * 0.431, n)):
                    if small:
                        self.rect(x, 0.025, z, 1.152, 1.529, INK)
                        self.pane(
                            x - 0.465,
                            x + 0.465,
                            z - 0.689,
                            z + 0.681,
                            0.037,
                            white,
                            GLASS,
                            lit=(i + j) % 3 == 0,
                        )
                        continue
                    self.rect(x, 0.016, z, 1.432, 1.706, self.trim)
                    self.rect(x, 0.025, z, 1.311, 1.587, INK)
                    self.glass(x, 0.034, z - 0.721, z + 0.721, 1.178, i + j, (i + j) % 3 == 0)
                    self.rect(x, 0.063, z, 0.047, 1.532, self.sash)
                    self.rect(x, 0.071, z + 0.166, 1.213, 0.059, self.sash)
                    if not self.far:
                        self.rail(x, 0.122, z - 0.865, 1.598, 0.143, BISQUE)
                        self.rail(x, 0.097, z + 0.901, 1.563, 0.144, tint(self.trim, 0.78))
                        for xx in (x - 0.309, x + 0.309):
                            self.rect(xx, 0.072, z + 0.445, 0.033, 0.567, self.sash)
            x = -w * 0.182
            self.rect(x, 0.029, 1.211, 1.348, 2.422, WALNUT)
            self.rect(x, 0.037, 1.139, 1.127, 2.278, self.enamel)
            self.pane(x - 0.392, x + 0.392, 1.403, 2.087, 0.051, white, GLASS, lit=True)
            if small:
                return
            self.rail(x, 0.129, 2.402, 1.537, 0.124, BISQUE)
            self.rect(x, 0.055, 0.237, 0.936, 0.238, SLATE)
            self.rail(x + 0.447, 0.125, 1.054, 0.067, 0.248, GOLD, 0.027)
            self.rect(x, 0.061, 1.747, 0.061, 0.713, self.enamel)
            self.rect(x, 0.069, 1.747, 0.846, 0.056, self.enamel)
            self.rail(x, 0.128, 2.744, 0.208, 0.192, white, 0, cell=LAMP)
            self.rail(x, 0.131, 2.844, 0.273, 0.08, IRON)
            for s in SIGNS:
                x = s * (w / 2 - 0.164)
                self.lathe(x, 0.057, [(0.086, 0.05), (h, 0.05)], IRON, 4 if self.far else 8)
                if not self.far:
                    for i in range(self.floors):
                        z = 0.271 + i * 3.1
                        self.rail(x, 0.12, z, 0.151, 0.085, CEDAR)
            if not self.far:
                # Utility grilles and panel boxes in the alley.
                for j in range(1 if self.narrow else 3):
                    x = (0.832 if self.narrow else 0.474) + j * 0.918
                    self.rail(x, 0.076, 1.405, 0.682, 1.023, IRON)
                    for z in centers(0.996, 1.804, 9):
                        self.rail(x, 0.118, z, 0.568, 0.047, SLATE, 0.064, skip="lr")

    def roof(self):
        """Flat walkable roof, narrow stone coping and galvanized equipment."""
        r, f, h = self.width / 2, self.depth / 2, self.h
        self.face([(-r, -f, h), (r, -f, h), (r, f, h), (-r, f, h)], "655c5a")
        self.box(0, -f + 0.024, h + 0.104, self.width - 0.026, 0.288, 0.208, self.trim, skip="d")
        for s in SIGNS:
            if self.corner and s > 0:
                continue
            self.box(s * (r - 0.086), 0, h + 0.118, 0.17, self.depth - 0.25, 0.236, self.trim, skip="d")
        # The original far meshes have slightly different condenser heights.
        top = self.hi[1]
        x, y = self.width * 0.204, -self.depth * 0.224
        self.box(x, y, (top + h - 0.104) / 2, 1.32, 1.24, top - h - 0.104, "899394", skip="d")
        self.box(x, y, top - 0.093, 1.398, 1.298, 0.096, "bdbfb1")
        segments = 8 if self.far else 20
        self.face(
            [
                (x + 0.513 * cos(tau * i / segments), y + 0.513 * sin(tau * i / segments), top - 0.037)
                for i in range(segments)
            ],
            INK,
        )
        if self.far:
            self.box(x, y, top - 0.013, 0.939, 0.055, 0.026, SLATE, skip="d")
            self.box(-x, -y * 0.83, h + 0.338, 0.41, 0.412, 0.676, WALNUT, skip="d")
            self.box(-x, -y * 0.83, h + 0.719, 0.497, 0.497, 0.093, BISQUE)
            return
        for i in range(4):
            with self.at(x, y, i * pi / 2):
                sign_y = (0.631, 0.671)[i % 2]
                self.rect(0, sign_y, h + 0.466, 1.081, 0.648, IRON)
                for z in centers(h + 0.145, h + 0.774, 10):
                    self.rail(0, sign_y + 0.034, z, 1.052, 0.028, SLATE, sign_y - 0.012, skip="lr")
        for i in range(6):
            with self.at(x, y, i * tau / 6):
                self.face(
                    [
                        (0, 0, top - 0.033),
                        (0.425, 0.054, top - 0.033),
                        (0.331, 0.247, top - 0.033),
                        (0.054, 0.163, top - 0.033),
                    ],
                    "74888c",
                )
        for u in centers(-0.486, 0.486, 13):
            self.box(x + u, y, top - 0.013, 0.018, 2 * (0.255 - u * u) ** 0.5, 0.026, "bdceb9", skip="d")
        self.box(-x, -y * 0.83, h + 0.328, 0.41, 0.412, 0.656, WALNUT, skip="d")
        for i in range(5):
            self.box(
                -x, -y * 0.83, h + i * 0.122 + 0.092, 0.416, 0.418, 0.109, tint(CEDAR, 0.95 - 0.048 * (i % 3))
            )
        self.box(-x, -y * 0.83, h + 0.696, 0.497, 0.497, 0.093, BISQUE)
        self.pot(
            -x, -y * 0.83, h + 0.73, [(0, 0.143), (0.138, 0.137), (0.153, 0.198), (0.203, 0.23)], IRON, 12
        )
        for i in centers(-r + 0.3, r - 0.3, 5 if self.narrow else 9):
            self.box(i, 0, h + 0.011, 0.022, self.depth - 0.437, 0.022, "736960", skip="d")

    def build(self):
        f = self.depth / 2
        for side in range(1 + self.corner):
            reach = (self.hi[0] if side else -self.lo[2]) - f
            with self.at(f if side else 0, 0 if side else f, -pi / 2 if side else 0):
                self.portico(side, reach)
                self.stories(side, reach)
                self.cornice(side)
                if self.narrow:
                    self.narrow_trim()
        self.rear()
        self.roof()


def rebuild(path, md, far):
    """Replace only the largest primitive. Each template has one compact
    buffer view per accessor, including its independent fabric and sign.
    Preserve the original accessor numbers even on subsequent runs.
    """
    doc, old = read_glb(path)
    shell = next(mesh for mesh in doc["meshes"] if mesh["name"] == md["name"])
    (prim,) = shell["primitives"]
    attrs = prim["attributes"]
    views = doc["bufferViews"]
    access = doc["accessors"]
    spec = access[attrs["POSITION"]]
    bounds = [spec["min"], spec["max"]]
    model = Shop(md, far, bounds)
    model.build()
    surface, ids = arrays(model)
    xyz = surface["POSITION"].astype("<f4")
    assert np.array_equal([xyz.min(0), xyz.max(0)], bounds), path
    assert ids.max() < 65536 and access[prim["indices"]]["componentType"] == 5123, path
    triangles = len(ids) // 3
    triangles += sum(
        access[p["indices"]]["count"] // 3
        for mesh in doc["meshes"]
        if mesh["name"] in ("sign", "awning")
        for p in mesh["primitives"]
    )
    cap = (md["lod1"] if far else md)["triangles"]
    assert (1 if far else 5000) <= triangles <= cap, (path, triangles, cap)
    if "COLOR_0" not in attrs:
        attrs["COLOR_0"] = len(access)
        access.append({"componentType": 5121, "type": "VEC4", "normalized": True, "bufferView": len(views)})
        views.append({"buffer": 0, "target": 34962})

    changes = {}
    for attr, index in attrs.items():
        a = access[index]
        a["count"] = len(xyz)
        changes[a["bufferView"]] = surface[attr].astype("u1" if attr == "COLOR_0" else "<f4").tobytes()
    ix = access[prim["indices"]]
    ix.update(count=len(ids), min=[0], max=[int(ids.max())])
    changes[ix["bufferView"]] = ids.astype("<u2").tobytes()

    buf = bytearray()
    for i, view in enumerate(views):
        if i in changes:
            payload = changes[i]
        else:
            off = view.get("byteOffset", 0)
            payload = old[off : off + view["byteLength"]]
        view.update(byteOffset=len(buf), byteLength=len(payload))
        buf.extend(payload)
        buf.extend(bytes(-len(buf) % 4))
    doc["buffers"][0]["byteLength"] = len(buf)
    doc["asset"]["generator"] = "Sunday Rides / Main Street"
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    output = (
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(buf), len(header), b"JSON")
        + header
        + struct.pack("<I4s", len(buf), b"BIN\0")
        + buf
    )
    if path.read_bytes() != output:
        with NamedTemporaryFile(dir=path.parent, delete=False) as f:
            f.write(output)
        tmp = Path(f.name)
        tmp.chmod(0o644)
        tmp.replace(path)
    print(
        f"{path.stem:37} {triangles:5} / {cap:5} triangles   {len(xyz):5} shell vertices   {len(output):7} bytes"
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=BUILDINGS)
    directory = parser.parse_args().directory
    catalog = json.loads((BUILDINGS / "storefront_catalog.json").read_text())
    for module in catalog["modules"]:
        for far, entry in enumerate((module, module["lod1"])):
            rebuild(directory / Path(entry["path"]).name, module, bool(far))


if __name__ == "__main__":
    main()
