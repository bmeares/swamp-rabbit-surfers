"""Rebuild the Lanneau-Norwood-Funderburk House from either generation of v2 GLBs.

python3 assets-src/build_sunday_lanneau.py [landmarks_directory]
Uses build_sunday_civic's mesh writer and dependencies. All dimensions in metres,
x right from Belmont Avenue, d towards the street, z up. The street elevation
follows the SCDAH archive (S10817723026), NPS photo 1e563204-afce-4298-9dd7-
bce5ecc135b9 and the 2025 To Die for Images front view, including its ironwork.
https://nationalregister.sc.gov/greenville/S10817723026/index.htm
https://todieforimages.com/2025/06/25/lanneau-norwood-funderburk-house-of-greenville-south-carolina/
"""

from argparse import ArgumentParser
from itertools import pairwise
from math import atan2, ceil, cos, hypot, pi, sin, tan
from pathlib import Path
from tempfile import TemporaryDirectory

from build_sunday_civic import (
    BOTH,
    CREAM,
    GLASS,
    GLOW,
    LANDMARKS,
    MILK,
    Site,
    export,
    midpoints,
    mul,
)
from check_sunday_civic import contract
from validate_assets import read_glb

NAME = "lanneau_norwood_funderburk_house"
ORIGINAL = {
    "": "3b76d03ebc2a085b072c07ff0a80ccaa992633f61b0d1b95338736079d1c5fa4",
    "_lod1": "8d149d2084ace05061ac64d970fd449007f15cc90f41645e2b1f9b571121e64d",
}
ROSE, SALMON, PLASTER = "e8bca9", "d99d85", "f5cbb3"
BISQUE, STONE, WARM = "ffdfb9", "ccb299", "edc894"
SLATE, RIDGE, IRON, GOLD = "575972", "878498", "2e2939", "ffb34e"
PINE, GREEN, WALNUT = "224954", "35746a", "703833"
T = tan(pi / 8)


class House(Site):
    def __init__(self, low):
        super().__init__()
        self.low = low

    def face(self, p, c, cell=MILK, shade=None, uv=None):
        # The restored Sigal albedo and the aliased Peace Center PBR maps
        # overlap only in part. Keep plaster on unlit paper, lamps on amber.
        if cell == MILK:
            uv = [(0.50, 0.2)] * len(p)
        elif cell == GLOW:
            cell, uv = 15, [(0.42, 0.6)] * len(p)
        elif cell == GLASS:
            cell, uv = 10, [(0.32, 0.28)] * len(p)
        super().face(p, c, cell, shade, uv)

    def ring(self, z, radius, w, d, color, inner=None, n=None, depth=0, rise=1):
        """Round hood with a real soffit, outer edge and set-back fanlight."""
        n = n or (5 if self.low else 10)

        def arc(r, y):
            return [(r * cos(i * pi / n), y, z + rise * r * sin(i * pi / n)) for i in range(n + 1)]

        outer, inset = arc(radius + w, d), arc(radius, d)
        if inner:
            self.face(
                arc(radius, d - 0.019),
                inner,
                shade=[0.8 + 0.25 * sin(i * pi / n) for i in range(n + 1)],
            )
        for i in range(n):
            a, b = outer[i : i + 2]
            f, g = inset[i : i + 2]
            self.face([a, b, g, f], color)
            if depth:
                for u, v in [(a, b), (g, f)]:
                    self.face(
                        [u, (u[0], d - depth, u[2]), (v[0], d - depth, v[2]), v],
                        mul(color, 0.87),
                    )

    def sash(self, x, d, b, w, h, shutters=False, segment=False):
        with self.at(x, d):
            r = w / 2
            rise = 0.62 if segment else 1
            z = b + h - r * rise
            m = (b + z) / 2
            trim = CREAM
            # Stone hood and keystone, double-hung sash with rolled shade.
            self.ring(
                z,
                r,
                0.15,
                0.165,
                trim,
                "558397",
                depth=0 if self.low else 0.177,
                rise=rise,
            )
            for s in BOTH:
                self.box(s * (r + 0.058), 0.065, m, w * 0.055 + 0.052, 0.15, z - b, BISQUE)
                if not self.low:
                    self.box(s * (r + 0.076), 0.102, z - 0.061, 0.206, 0.21, 0.125, CREAM)
                if shutters:
                    sx = s * (r + 0.423)
                    self.box(sx, 0.066, m, 0.485, 0.12, z - b + 0.1, PINE)
                    if not self.low:
                        self.panel(sx, 0.14, m, 0.38, z - b - 0.12, GREEN)
                        for q in midpoints(m, z - b - 0.2, 12):
                            self.panel(sx, 0.145, q, 0.36, 0.039, "60a18a")
                        self.panel(sx, 0.165, m, 0.48, 0.105, PINE)
            self.box(0, 0.113, b - 0.035, w + 0.43, 0.37, 0.13, CREAM)
            self.panel(0, 0.045, m, w + 0.04, z - b, IRON)
            curtain = self.r.random() < 0.38
            for j in range(2):
                level = m + (j - 0.5) * (z - b) / 2
                col = "659aac" if j else "427386"
                self.panel(
                    0,
                    0.061,
                    level,
                    w - 0.05,
                    (z - b) / 2 - 0.046,
                    col,
                    bottom=0.58,
                    top=1.12,
                )
            if curtain:
                shade_h = (z - b) * 0.29
                self.panel(0, 0.07, z - shade_h / 2, w - 0.05, shade_h, BISQUE, GLASS)
                if not self.low:
                    self.panel(0, 0.078, z - shade_h, w - 0.046, 0.041, WARM)
                    self.panel(0.31 * r, 0.088, z - shade_h - 0.074, 0.012, 0.13, BISQUE)
                    self.disk(0.31 * r, 0.091, z - shade_h - 0.14, 0.021, GOLD, n=6)
            if self.low:
                self.panel(0, 0.093, m, w, 0.063, BISQUE)
                return
            for s in BOTH:
                # Tied curtains seen through the lower pane.
                if curtain:
                    self.face(
                        [
                            (s * x, 0.074, t)
                            for x, t in [
                                (r - 0.023, b + 0.05),
                                (r - 0.165, b + 0.05),
                                (r - 0.065, m),
                                (r - 0.025, m),
                            ]
                        ][::-s],
                        WARM,
                    )
            self.bar((-0.68 * r, b + 0.19), (-0.14 * r, m - 0.12), 0.077, 0.048, "81b0bc")
            self.panel(0, 0.126, m, w + 0.07, 0.068, CREAM)
            self.panel(0, 0.119, (b + z + rise * r) / 2, 0.044, h, BISQUE)
            self.panel(0, 0.127, z, w, 0.05, BISQUE)
            self.panel(0, 0.128, b + 0.05, w, 0.064, WARM)
            self.box(0, 0.155, z + (r + 0.087) * rise, 0.163, 0.101, 0.196, BISQUE)
            self.box(0, 0.083, b - 0.131, w + 0.18, 0.218, 0.07, STONE)

    def corbel(self, x, d, z):
        with self.at(x, d):
            self.box(0, 0.088, z - 0.185, 0.138, 0.25, 0.40, BISQUE)
            self.box(0, 0.155, z - 0.071, 0.19, 0.399, 0.154, CREAM)
            if not self.low:
                self.panel(0, 0.222, z - 0.235, 0.112, 0.161, CREAM)
                self.disk(0, 0.23, z - 0.267, 0.042, GOLD, n=8)

    def octagon(self, profile, c):
        # Inradius, not circumradius, so trim can follow each facet exactly.
        rings = []
        for h, r in profile:
            rings.append(
                [
                    (
                        r / cos(pi / 8) * sin((i + 0.5) * pi / 4),
                        r / cos(pi / 8) * cos((i + 0.5) * pi / 4),
                        h,
                    )
                    for i in range(8)
                ]
            )
        for a, b in pairwise(rings):
            for i in range(8):
                self.face([a[i - 1], a[i], b[i], b[i - 1]], c, shade=[0.91, 0.91, 1, 1])
        self.face(rings[0][::-1], mul(c, 0.8))
        self.face(rings[-1], c)

    def iron(self, w, z, h, ornate=True):
        """Local frontage centred on (0,0). Repeated pierced diamond panels."""
        for t in [z + 0.06, z + h]:
            self.box(0, 0, t, w, 0.068, 0.058, IRON)
        if self.low:
            for x in midpoints(0, w, ceil(w / 0.47)):
                self.panel(x, 0, z + h / 2, 0.048, h, IRON)
            return
        count = max(1, round(w / 0.43))
        for x in midpoints(0, w, count):
            r = w / count / 2
            self.box(x - r, 0, z + h * 0.51, 0.034, 0.038, h, IRON)
            if ornate:
                for s in BOTH:
                    for t in BOTH:
                        self.bar(
                            (x, z + h * 0.52 + t * (h * 0.5 - 0.066)),
                            (x + s * r, z + h * 0.52),
                            0.011,
                            0.028,
                            IRON,
                        )
                self.disk(x - r, 0.027, z + h * 0.52, 0.045, GOLD, n=6)
        self.box(w / 2, 0, z + h * 0.51, 0.036, 0.04, h, IRON)

    def cap(self, z, r, tower=False):
        """Bell-cast slate, raised seam ribs, cresting and corner spears."""
        h = 1.96 if tower else 1.45
        slope = [
            (z + h * t, r * k)
            for t, k in [
                (0, 1),
                (0.18, 0.827),
                (0.45, 0.694),
                (0.75, 0.605),
                (1, 0.581),
            ]
        ]
        self.octagon(slope, SLATE)
        self.octagon(
            [
                (z + h - 0.04, r * 0.61),
                (z + h + 0.045, r * 0.64),
                (z + h + 0.125, r * 0.64),
            ],
            CREAM,
        )
        self.octagon([(z + h + 0.125, r * 0.56), (z + h + 0.19, r * 0.56)], RIDGE)
        for j in range(8):
            with self.at(0, 0, j * pi / 4):
                if not self.low:
                    for (u, a), (v, b) in pairwise(slope):
                        self.face(
                            [
                                (a * T - 0.036, a + 0.019, u),
                                (a * T + 0.009, a + 0.019, u),
                                (b * T + 0.009, b + 0.019, v),
                                (b * T - 0.036, b + 0.019, v),
                            ],
                            RIDGE,
                        )
                        # Overlapping courses, a fine shadow at their hem.
                        k = 0.055
                        self.face(
                            [
                                (-a * T, a + 0.009, u),
                                (a * T, a + 0.009, u),
                                (
                                    (a + k * (b - a)) * T,
                                    a + k * (b - a) + 0.009,
                                    u + k * (v - u),
                                ),
                                (
                                    -(a + k * (b - a)) * T,
                                    a + k * (b - a) + 0.009,
                                    u + k * (v - u),
                                ),
                            ],
                            IRON,
                        )
                y = 0.503 * r
                with self.at(0, y):
                    self.iron(2 * T * y, z + h + 0.18, 0.5)
                    self.post(y * T, 0, z + h + 0.17, z + h + 0.80, 0.034, IRON, 5)
                    if not self.low:
                        self.lathe(
                            y * T,
                            0,
                            [
                                (z + h + 0.71, 0.02),
                                (z + h + 0.78, 0.062),
                                (z + h + 0.864, 0.01),
                            ],
                            GOLD,
                            6,
                        )

    def pavilion(self, x):
        tower = x == 0
        y = 2.25 if tower else 3.6
        r = 2.125 if tower else 2.2
        base = 8.54 if tower else 0
        top = 12.37 if tower else 8.46
        with self.at(x, y):
            self.octagon([(base, r), (top, r)], ROSE)
            for z, t, k, c in [
                (top - 0.33, 0.087, 0.07, BISQUE),
                (top - 0.10, 0.13, 0.17, WARM),
                (top, 0.155, 0.29, CREAM),
                (top + 0.147, 0.076, 0.33, RIDGE),
            ]:
                self.octagon([(z, r + k), (z + t, r + k)], c)
            for j in range(8):
                with self.at(0, 0, j * pi / 4):
                    if tower:
                        self.sash(
                            0,
                            r,
                            9.62 if j in [0, 1, 7] else 10.38,
                            1.015,
                            2.26 if j in [0, 1, 7] else 1.57,
                        )
                        if j == 0:
                            self.box(0, r + 0.194, 9.45, 1.68, 0.508, 0.14, CREAM)
                            with self.at(0, r + 0.421):
                                self.iron(1.54, 9.51, 0.76)
                                for s in BOTH:
                                    with self.at(0.77 * s, -0.223, pi / 2):
                                        self.iron(0.446, 9.51, 0.76, False)
                    elif j in (7, 0, 1):
                        for lo in [1.32, 5.24]:
                            self.sash(0, r, lo, 1.10 if j == 0 else 0.84, 2.44, segment=True)
                    if not self.low:
                        self.corbel(T * r - 0.21, r, top - 0.09)
                        self.corbel(-T * r + 0.21, r, top - 0.09)
            if tower:
                self.cap(12.62, 2.35, True)
                # Dormer projects from the front slate face.
                self.box(0, 1.6, 13.284, 1.14, 1.13, 1.30, ROSE)
                self.sash(0, 2.17, 12.735, 0.827, 1.705)
                for s in BOTH:
                    self.bar((0, 14.716), (s * 0.73, 14.193), 2.355, 0.14, CREAM, 1.14)
                self.post(0, 0, 14.73, 15.68, 0.055, IRON, 8)
                peak = 15.880908966064453 if self.low else 15.880000114440918
                self.lathe(
                    0,
                    0,
                    [(15.54, 0.049), (15.676, 0.151), (15.755, 0.118), (peak, 0.016)],
                    GOLD,
                    8,
                )
            else:
                self.octagon([(8.68, 2.03), (9.34, 2.03)], SALMON)
                self.octagon([(9.26, 2.1), (9.375, 2.1)], BISQUE)
                for j in range(8):
                    with self.at(0, 0, j * pi / 4):
                        self.panel(0, 2.041, 8.982, 1.29, 0.357, STONE)
                        self.panel(0, 2.049, 8.982, 1.19, 0.257, PLASTER)
                self.cap(9.38, 2.04)

    def block(self):
        self.box(0, -1.6, 4.275, 16.8, 12.2, 8.55, ROSE)
        for z, h, w, d, c in [
            (0.4, 0.8, 16.92, 12.26, SALMON),
            (0.83, 0.16, 17.04, 12.4, STONE),
            (4.66, 0.12, 16.91, 12.32, BISQUE),
            (8.12, 0.1, 17.02, 12.41, BISQUE),
            (8.40, 0.208, 17.43, 12.68, WARM),
            (8.565, 0.16, 17.64, 12.82, CREAM),
            (8.68, 0.087, 17.75, 12.95, SLATE),
        ]:
            self.box(0, -1.6, z, w, d, h, c)
        for side in BOTH:
            with self.at(side * 8.4, -1.6, -side * pi / 2):
                self.brick(0, 0.07, 0.393, 12.238, 0.785)
                for x in midpoints(0, 11.2, 4):
                    for b in (1.24, 5.17):
                        self.sash(x, 0, b, 1.11, 2.48, True)
                for x in midpoints(0, 12.1, 10):
                    self.corbel(x, 0, 8.316)
                if not self.low:
                    for x in [-5.54, 5.54]:
                        self.post(x, 0.106, 0.19, 8.34, 0.075, PINE, 7)
                        for z in (1.32, 4.5, 7.9):
                            self.post(x, 0.106, z, z + 0.09, 0.093, GOLD, 7)
            self.pavilion(side * 6.2)
            for b in [1.36, 5.23]:
                for x in [2.31, 3.34]:
                    self.sash(side * x, 4.5, b, 0.69, 2.37)
            # Paired corbelled chimney stacks sit behind the pavilion roofs.
            for d in (-4.52, 1.52):
                with self.at(side * 4.52, d):
                    self.box(0, 0, 10.18, 1.02, 1.13, 2.94, SALMON)
                    self.box(0, 0, 11.56, 1.106, 1.22, 0.15, ROSE)
                    self.box(0, 0, 11.75, 1.22, 1.31, 0.232, BISQUE)
                    self.box(0, 0, 11.914, 1.27, 1.35, 0.111, STONE)
                    self.flat(0, 0, 11.975, 0.835, 0.921, IRON)
                    if not self.low:
                        for j in BOTH:
                            with self.at(0, 0, j * pi / 2):
                                self.brick(0, 0.517, 10.695, 1.126, 1.5)
                        self.brick(0, 0.571, 10.695, 1.02, 1.5)
                        with self.at(0, 0, pi):
                            self.brick(0, 0.571, 10.695, 1.02, 1.5)
        with self.at(0, -7.7, pi):
            self.brick(0, 0.041, 0.393, 16.921, 0.785)
            for x in midpoints(0, 15.9, 5):
                for b in [1.24, 5.17]:
                    self.sash(x, 0, b, 1.15, 2.48, True)
            for x in midpoints(0, 16.6, 14):
                self.corbel(x, 0, 8.316)
        # Truncated hip with standing seams.
        lower = [(s * 8.83, -1.6 + t * 6.469, 8.72) for s, t in [(-1, 1), (1, 1), (1, -1), (-1, -1)]]
        upper = [(s * 6.41, -1.6 + t * 3.68, 10.057) for s, t in [(-1, 1), (1, 1), (1, -1), (-1, -1)]]
        self.face(upper, SLATE)
        for i in range(4):
            a, b = lower[i - 1], lower[i]
            c, d = upper[i - 1], upper[i]
            self.face([a, b, d, c], SLATE, shade=[0.85, 0.85, 1, 1])
            if not self.low:

                def point(p, q, k):
                    return (
                        p[0] + k * (q[0] - p[0]),
                        p[1] + k * (q[1] - p[1]),
                        p[2] + 0.018,
                    )

                count = 21 if i % 2 else 15
                for j in range(count):
                    t = j / count
                    self.face(
                        [
                            point(a, b, t),
                            point(a, b, t + 0.003),
                            point(c, d, t + 0.003),
                            point(c, d, t),
                        ],
                        RIDGE,
                    )
        self.box(0, -1.6, 10.056, 12.92, 7.46, 0.094, RIDGE)
        # The centre bay returns to a narrower octagon at the main cornice.
        with self.at(0, 3.35):
            self.octagon([(0, 1.99), (8.395, 1.99)], PLASTER)
            self.octagon([(8.32, 2.156), (8.575, 2.156)], BISQUE)
            self.octagon([(8.575, 2.23), (8.704, 2.23)], CREAM)
            self.octagon([(8.704, 2.204), (8.811, 2.204)], SLATE)
            for j in [-1, 0, 1]:
                with self.at(0, 0, j * pi / 4):
                    self.sash(0, 1.99, 5.032, 1.081 if j == 0 else 0.825, 2.62)
                    for s in BOTH:
                        self.corbel(0.64 * s, 1.99, 8.319)
                    if j:
                        self.sash(0, 1.99, 1.30, 0.825, 2.31)
        self.pavilion(0)

    def entry(self):
        with self.at(0, 5.34):
            self.box(0, 0.044, 2.17, 1.74, 0.11, 2.275, IRON)
            self.ring(3.271, 0.786, 0.17, 0.237, CREAM, "648698", depth=0.22)
            for s in BOTH:
                self.box(s * 0.877, 0.12, 2.158, 0.157, 0.228, 2.245, CREAM)
                self.box(s * 0.877, 0.135, 1.237, 0.211, 0.267, 0.37, BISQUE)
                self.box(s * 0.877, 0.135, 3.258, 0.253, 0.267, 0.15, BISQUE)
                x = s * 0.38
                self.box(x, 0.122, 2.151, 0.733, 0.08, 2.169, PINE)
                if not self.low:
                    for z, h in [(1.46, 0.51), (2.448, 1.225)]:
                        self.box(x, 0.168, z, 0.588, 0.048, h, GREEN)
                        self.panel(x, 0.195, z, 0.49, h - 0.108, "1e3646")
                        self.panel(x, 0.201, z, 0.419, h - 0.19, PINE)
                    self.disk(x, 0.208, 2.521, 0.135, GOLD, n=8, aspect=1.62)
                    self.disk(x, 0.216, 2.521, 0.083, WALNUT, n=8, aspect=1.56)
                    self.box(s * 0.102, 0.213, 2.116, 0.084, 0.052, 0.373, GOLD)
                    self.post(s * 0.102, 0.281, 2.009, 2.227, 0.03, GOLD, 7)
                    for z in [2.02, 2.224]:
                        self.box(s * 0.102, 0.248, z, 0.06, 0.115, 0.054, WARM)
            self.box(0, 0.211, 3.271, 1.693, 0.109, 0.116, BISQUE)
            if not self.low:
                for i in range(1, 6):
                    a = i * pi / 6
                    self.bar(
                        (0, 3.27),
                        (0.79 * cos(a), 3.27 + 0.79 * sin(a)),
                        0.236,
                        0.036,
                        WARM,
                    )
                self.disk(0, 0.241, 3.325, 0.128, GOLD, n=12)
                self.box(0, 0.293, 3.039, 0.575, 0.108, 0.239, WARM)
                self.panel(0, 0.352, 3.039, 0.536, 0.197, PINE)
                self.text("417", 0, 0.362, 3.039, 0.345, 0.148, CREAM, serif=True)
                self.flat(0, 0.707, 1.063, 1.61, 0.774, WALNUT)
                self.flat(0, 0.707, 1.069, 1.49, 0.659, WARM)
                self.flat(0, 0.707, 1.075, 1.44, 0.603, PINE)
                for i in range(7):
                    x = (i - 3) * 0.165
                    self.face(
                        [
                            (x - 0.044, 0.707, 1.079),
                            (x, 0.863, 1.079),
                            (x + 0.044, 0.707, 1.079),
                            (x, 0.551, 1.079),
                        ],
                        GOLD,
                    )

    def porch(self):
        # Seven tread tops exactly track the physical stairs. The garden
        # edge and ironwork stay clear of the walk to the porch marker.
        for i in range(7):
            d = 9.70 - 0.24 * i
            z = 0.15 * (i + 1)
            self.box(0, d, (z - 0.027) / 2, 5.4, 0.24, z - 0.027, STONE)
            # The outer lip is also the front_reference witness on both meshes.
            lip = 9.84999942779541 - 0.24 * i
            self.box(0, lip - 0.153, z - 0.026, 5.47, 0.306, 0.052, BISQUE)
        for x in BOTH:
            for i in range(7):
                self.box(
                    x * 2.93,
                    9.7 - 0.24 * i,
                    0.134 + i * 0.075,
                    0.402,
                    0.24,
                    0.268 + i * 0.15,
                    ROSE,
                )
            with self.at(2.927 * x, 8.942, -pi / 2):
                self.bar((-0.85, 0.219), (0.85, 1.319), 0.25, 0.159, CREAM, 0.5)
                for h in [0.172, 0.982]:
                    self.bar((-0.84, h + 0.265), (0.84, h + 1.315), 0.041, 0.071, IRON, 0.082)
                for j in range(11 if not self.low else 5):
                    u = j / (10 if not self.low else 4)
                    self.post(
                        -0.821 + 1.642 * u,
                        0,
                        0.318 + 1.027 * u,
                        1.26 + 1.027 * u,
                        0.025,
                        IRON,
                        5,
                    )
        self.box(0, 6, 0.50, 19, 3, 1, SALMON)
        self.box(0, 7.772, 0.513, 6.11, 0.756, 1.026, SALMON)
        self.box(0, 6, 1.011, 19, 3, 0.078, STONE)
        self.box(0, 7.825, 1.026, 6.11, 0.65, 0.048, BISQUE)
        # Deep porch soffit follows the angled front railing.
        self.box(0, 5.956, 4.447, 19.115, 3.371, 0.222, WARM)
        self.box(0, 7.719, 4.466, 6.23, 1.114, 0.184, WARM)
        self.box(0, 5.929, 4.598, 19.21, 3.413, 0.081, SLATE)
        self.box(0, 7.873, 4.597, 6.29, 0.80, 0.082, SLATE)
        if not self.low:
            for d in midpoints(6, 2.92, 16):
                self.box(
                    0,
                    d,
                    1.051,
                    18.96,
                    0.17,
                    0.008,
                    mul("da946d", 1 + 0.052 * sin(17 * d)),
                )
                self.box(0, d, 4.328, 18.92, 0.034, 0.022, BISQUE)
        points = [
            (-9.416, 4.69),
            (-9.416, 7.395),
            (-6.345, 7.395),
            (-4.399, 7.395),
            (-3.0, 8.11),
            (-1.95, 8.11),
            (1.95, 8.11),
            (3.0, 8.11),
            (4.399, 7.395),
            (6.345, 7.395),
            (9.416, 7.395),
            (9.416, 4.69),
        ]
        for i, ((x, y), (u, v)) in enumerate(pairwise(points)):
            w = hypot(u - x, v - y)
            with self.at((x + u) / 2, (y + v) / 2, atan2(v - y, u - x)):
                self.box(0, 0, 4.262, w + 0.05, 0.237, 0.25, BISQUE)
                self.box(0, 0, 4.426, w + 0.11, 0.303, 0.106, CREAM)
                self.box(0, 0, 4.545, w + 0.118, 0.364, 0.156, CREAM)
                self.box(0, 0, 4.632, w + 0.09, 0.316, 0.036, WARM)
                self.iron(w, 4.642, 0.443)
                if i in (3, 7):
                    self.box(0, -0.407, 4.414, w, 0.837, 0.23, WARM)
                    self.box(0, -0.4, 4.574, w, 0.868, 0.11, SLATE)
                    self.box(0, -0.396, 0.524, w, 0.86, 1.04, SALMON)
                if i in (4, 5, 6):
                    continue
                self.box(0, 0, 1.331, w, 0.222, 0.612, ROSE)
                self.box(0, 0, 1.666, w, 0.27, 0.103, CREAM)
                if i not in (0, 10):
                    self.brick(0, 0.113, 0.523, w, 1.018)
                    if not self.low:
                        self.brick(0, 0.117, 1.335, w, 0.587)
                        self.panel(0, 0.123, 1.326, w - 0.212, 0.359, ROSE)
                if not self.low:
                    for s in BOTH:
                        self.bar(
                            (s * (w / 2 - 0.4), 1.661),
                            (s * (w / 2 - 0.167), 1.843),
                            0.107,
                            0.10,
                            CREAM,
                            0.204,
                        )
        for s in BOTH:
            self.box(s * 8.929, 4.69, 4.24, 1.17, 0.218, 0.218, BISQUE)
        for i, (x, y) in enumerate(points):
            if i in [4, 7]:
                continue
            with self.at(x, y):
                self.box(0, 0, 1.438, 0.39, 0.367, 0.816, SALMON)
                self.box(0, 0, 1.882, 0.448, 0.419, 0.138, CREAM)
                self.box(0, 0, 3.036, 0.17, 0.172, 2.218, CREAM)
                self.box(0, 0, 4.093, 0.294, 0.297, 0.191, CREAM)
                if not self.low:
                    self.box(0, 0, 2.01, 0.23, 0.229, 0.115, BISQUE)
                    self.box(0, 0, 3.952, 0.228, 0.223, 0.078, WARM)
                    self.box(0, 0.093, 2.982, 0.074, 0.021, 1.658, BISQUE)
                    for s in BOTH:
                        if abs(x) > 9 and s * x > 0:
                            continue
                        for a, b in pairwise(
                            [
                                (0.075, 3.52),
                                (0.174, 3.79),
                                (0.32, 3.97),
                                (0.508, 4.088),
                                (0.644, 4.145),
                            ]
                        ):
                            self.bar(
                                (a[0] * s, a[1]),
                                (b[0] * s, b[1]),
                                0.056,
                                0.097,
                                CREAM,
                                0.112,
                            )
                        self.disk(s * 0.253, 0.071, 4.031, 0.108, CREAM, n=10)
                        self.disk(s * 0.253, 0.077, 4.031, 0.054, GOLD, n=8)
        self.entry()

    def lantern(self, x, y, z):
        with self.at(x, y):
            self.lathe(0, 0, [(z - 0.19, 0.045), (z - 0.108, 0.17), (z - 0.068, 0.17)], IRON, 8)
            self.lathe(0, 0, [(z - 0.068, 0.138), (z + 0.274, 0.185)], CREAM, 6, GLOW)
            self.lathe(
                0,
                0,
                [
                    (z + 0.266, 0.225),
                    (z + 0.314, 0.225),
                    (z + 0.429, 0.055),
                    (z + 0.503, 0.033),
                ],
                IRON,
                8,
            )
            if not self.low:
                for s in BOTH:
                    self.bar(
                        (s * 0.122, z - 0.074),
                        (s * 0.157, z + 0.27),
                        0.101,
                        0.031,
                        IRON,
                        0.04,
                    )
                self.post(0, 0, z + 0.297, z + 0.337, 0.219, GOLD, 8)

    def planting(self):
        for s in BOTH:
            edge = 9.645 if s == -1 else 10.555
            w = edge - 3.48
            x = (edge - w / 2) * s
            self.box(x, 8.331, 0.169, w - 0.081, 1.486, 0.338, ROSE)
            self.box(x, 8.331, 0.362, w, 1.54, 0.112, BISQUE)
            self.box(x, 8.331, 0.427, w - 0.237, 1.297, 0.052, WALNUT)
            for i, u in enumerate(midpoints(x, w - 0.901, 6)):
                self.shrub(
                    u,
                    8.196,
                    0.424,
                    0.589,
                    1.164 if i % 2 else 0.934,
                    ["577845", "99ac51", "407259"][i % 3],
                    5 if self.low else 8,
                )
            for i, u in enumerate(midpoints(x, w - 0.39, 12)):
                color = ["f67071", "ffc967", "ff998f", "fff4d6"][i // 3]
                h = self.r.uniform(0.71, 1)
                self.shrub(u, 8.752, 0.457, 0.333, h - 0.31, "66a144", 5)
                if self.low:
                    self.shrub(u, 8.785, h, 0.183, 0.197, color, 4)
                else:
                    for n in range(6):
                        a = n * pi / 3
                        self.shrub(
                            u + 0.173 * sin(a),
                            8.799 + 0.139 * cos(a),
                            h + self.r.uniform(-0.012, 0.141),
                            0.118,
                            0.172,
                            color,
                            5,
                        )
            self.lathe(
                s * 3.169,
                9.271,
                [
                    (0, 0.215),
                    (0.19, 0.215),
                    (0.37, 0.137),
                    (1.054, 0.083),
                    (1.184, 0.136),
                    (1.28, 0.081),
                    (2.679, 0.061),
                    (2.814, 0.117),
                ],
                IRON,
                8,
            )
            self.lantern(s * 3.169, 9.271, 2.94)
            if self.low:
                continue
            for z in (0.461, 1.194, 2.738):
                self.post(s * 3.169, 9.271, z, z + 0.047, 0.133, GOLD, 8)
            with self.at(s * 5.268, 7.165):
                for a in BOTH:
                    self.bar((0.19 * a, 3.336), (0, 4.21), 0, 0.023, IRON, 0.023)
                self.lathe(0, 0, [(3.095, 0.112), (3.189, 0.249), (3.367, 0.29)], "b85b37", 10)
                self.post(0, 0, 3.325, 3.395, 0.307, WARM, 10)
                self.shrub(0, 0, 3.34, 0.377, 0.357, "74a54e")
                for i in range(8):
                    a = i * pi / 4
                    self.shrub(
                        0.30 * sin(a),
                        0.30 * cos(a),
                        3.348 + 0.048 * sin(3 * a),
                        0.121,
                        0.153,
                        "ff857c",
                        5,
                    )
                    if i % 2 == 0:
                        self.shrub(
                            0.32 * sin(a),
                            0.32 * cos(a),
                            3.128,
                            0.102,
                            0.352,
                            "648739",
                            5,
                        )
        self.lantern(0, 6.941, 3.555)
        self.post(0, 6.941, 3.945, 4.394, 0.031, IRON, 6)
        if not self.low:
            self.furniture()

    def furniture(self):
        # A swing, a cushion, a tea table and a pair of books under the eaves.
        with self.at(7.32, 6.513, -0.19):
            for s in BOTH:
                for t in BOTH:
                    self.post(s * 0.791, t * 0.255, 1.42, 4.335, 0.019, IRON, 6)
                self.box(0.792 * s, 0, 1.714, 0.088, 0.677, 0.09, WALNUT)
                self.box(0.792 * s, 0.238, 1.565, 0.092, 0.09, 0.292, WALNUT)
            for d in midpoints(0, 0.637, 5):
                self.box(0, d, 1.411, 1.741, 0.118, 0.084, "a95936")
            for x in midpoints(0, 1.692, 9):
                self.box(x, -0.309, 1.689, 0.169, 0.083, 0.535, "b87343")
            self.box(0, -0.312, 1.998, 1.755, 0.105, 0.111, WALNUT)
            self.box(0, 0.006, 1.487, 1.424, 0.477, 0.114, GREEN)
            self.box(0.433, -0.127, 1.694, 0.431, 0.203, 0.331, "ffa843")
            for x in [0.268, 0.364, 0.499, 0.597]:
                self.panel(x, -0.018, 1.694, 0.031, 0.326, CREAM)
        with self.at(-7.415, 6.573, 0.153):
            self.post(0, 0, 1.064, 1.114, 0.284, IRON)
            self.post(0, 0, 1.115, 1.657, 0.067, IRON)
            self.post(0, 0, 1.655, 1.745, 0.43, WALNUT, 12)
            for k, c in enumerate([PINE, SALMON]):
                with self.at(-0.133, 0.024, k * 0.335):
                    self.box(0, 0, 1.789 + k * 0.077, 0.26, 0.28, 0.077, c)
                    self.panel(0, 0.147, 1.789 + k * 0.077, 0.239, 0.048, BISQUE)
            self.post(0.19, 0.101, 1.748, 1.92, 0.083, CREAM, 9)
            self.post(0.19, 0.101, 1.917, 1.926, 0.065, WALNUT, 9)


def build(directory):
    with TemporaryDirectory(dir=directory) as tmp:
        staged = []
        for suffix, digest in ORIGINAL.items():
            target = directory / (NAME + suffix + ".glb")
            assert contract(*read_glb(target)) == digest, target
            # The civic exporter expects a file matching the visual mesh name.
            scratch = Path(tmp) / "lanneau_house.glb"
            scratch.write_bytes(target.read_bytes())
            site = House(bool(suffix))
            site.block()
            site.porch()
            site.planting()
            export(scratch, site)
            dest = Path(tmp) / target.name
            dest.write_bytes(
                scratch.read_bytes().replace(
                    b"Sunday Rides / Heritage Green",
                    b"Sunday Rides / Belmont Avenue",
                    1,
                )
            )
            assert contract(*read_glb(dest)) == digest
            if target.read_bytes() != dest.read_bytes():
                dest.chmod(0o644)
                staged.append((dest, target))
        for dest, target in staged:
            dest.replace(target)


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=LANDMARKS)
    build(parser.parse_args().directory.resolve())
