"""Rebuild the neighborhood churches, school and McHan gazebo, both distance tiers.

python3 assets-src/build_sunday_steeples.py [directory of existing v2 building GLBs]
Uses the same dependencies and front-facing coordinate frame as build_sunday_civic.
Visual surfaces only. Keep the source scene, colliders, UV atlases and marker transforms.

Reference photographs for the octagonal spire and school portico
https://pipeorgandatabase.org/instruments/19515
https://www.cardcow.com/36062/greenville-south-carolina-parker-district-high-school/
"""

import argparse
import json
import struct
from itertools import pairwise
from math import ceil, cos, pi, sin, tau
from pathlib import Path
from tempfile import NamedTemporaryFile

import numpy as np
from build_sunday_civic import (
    BOTH,
    BRICK,
    CREAM,
    GLASS,
    GLOW,
    MILK,
    Site,
    arrays,
    midpoints,
    mul,
)
from validate_assets import read_glb

BUILDINGS = Path(__file__).resolve().parents[1] / "game/assets/v2/buildings"
GOTHIC, STONE, WHITE = "church_brick_gothic", "church_stone", "church_white_clapboard"
SCHOOL, GAZEBO = "school_1920s", "rectangular_gazebo"
NAMES = (GOTHIC, STONE, WHITE, SCHOOL, GAZEBO)
INK, SLATE, COPPER, HONEY = "241b2b", "404655", "347672", "ffb548"
WALNUT, OAK, OAT, SHADE = "5c3229", "c77439", "f2d6af", "886854"
# Points inside the six pieces of the existing leaded-glass tile. Keeping
# each facet inside one colour also works with the aliased night texture.
RUBY, BLUE, GOLD, GREEN, VIOLET, PEARL = range(6)


class Parish(Site):
    def __init__(self, name, far):
        super().__init__()
        self.far = far
        self.white = name == WHITE
        self.stone = name == STONE
        self.gothic = name == GOTHIC
        self.wall = "f7f0e8" if self.stone else "ffffff"
        self.trim = CREAM if self.white or self.stone else OAT
        self.accent = COPPER if self.stone else ("306358" if self.white else "893331")
        self.slate = "386059" if self.stone else SLATE

    def relief(self, x, d, z, w, h, c, depth=0.09):
        if self.far:
            self.panel(x, d, z, w, h, c)
        else:
            self.box(x, d - depth / 2, z, w, depth, h, c)

    def wall_panel(self, d, w, h):
        if self.white:
            self.panel(0, d, h / 2, w, h, self.wall, 0)
            if not self.far:
                for i in range(2, int(h / 0.213)):
                    self.panel(0, d + 0.008, i * 0.213, w, 0.036, "c6bbb0", MILK, 0.95, 0.75)
            return
        nx, ny = ceil(w / 4), ceil(h / 4)
        for x in midpoints(0, w, nx):
            for z in midpoints(h / 2, h, ny):
                self.panel(x, d, z, w / nx, h / ny, self.wall, BRICK, 0.86 if z < h / ny else 1)
        if not self.far and not self.gothic:
            # Offset ashlar and burnt headers interrupt the repeating wall tile.
            dx, dz = (0.59, 0.29) if self.stone else (0.32, 0.14)
            for i in range(int(h / dz)):
                for k in self.r.sample(range(int(w / dx) - 1), int(w / dx * 0.033)):
                    x = -w / 2 + dx * (0.55 + k + (i % 2) * 0.5)
                    c = self.r.choice(
                        ("b1967f", "cfb196", "a69889") if self.stone else ("904530", "692d29", "ac5c3c")
                    )
                    self.panel(x, d + 0.005, (i + 0.5) * dz, dx * 0.92, dz * 0.86, c)

    def glass(self, points, d, index):
        uv = ((index + 0.66) * 86 / 512, 0.044)
        self.face([(x, d, z) for x, z in points], CREAM, GLASS, uv=[uv] * len(points))

    def jewel(self, x, d, z, w, h, i):
        self.glass([(x - w, z), (x, z - h), (x + w, z), (x, z + h)], d, i)

    def rose(self, x, d, z, r, n=12):
        # Limestone rounds, alternating petals and a gilt centre boss.
        segments = 24 if self.far else 48
        for j, (k, c) in enumerate([(1.26, SHADE), (1.2, self.trim), (1.1, OAK), (1.04, INK)]):
            self.disk(x, d + j * 0.018, z, r * k, c, n=segments)
        for i in range(n):
            a = tau * i / n

            def pt(rad, da=0, a=a):
                return x + rad * r * cos(a + da * tau / n), z + rad * r * sin(a + da * tau / n)

            col = (BLUE, GREEN) if self.white else (RUBY, BLUE) if self.gothic else (BLUE, VIOLET)
            self.glass(
                [pt(0.19), pt(0.62, -0.42), pt(0.94, -0.22), pt(0.98), pt(0.94, 0.22), pt(0.62, 0.42)],
                d + 0.072,
                col[i % 2],
            )
            if not self.far:
                self.glass(
                    [pt(0.36), pt(0.62, -0.20), pt(0.84), pt(0.62, 0.20)], d + 0.083, PEARL if i % 2 else GOLD
                )
                self.glass([pt(0.64, 0.5), pt(0.91, 0.32), pt(0.96, 0.5), pt(0.91, 0.68)], d + 0.084, GREEN)
                self.bar(pt(1.03, 0.5), pt(1.21, 0.5), d + 0.09, 0.023, SHADE)
        self.disk(x, d + 0.102, z, r * 0.24, self.trim, n=12)
        self.disk(x, d + 0.115, z, r * 0.17, HONEY, GLOW, n=12)

    def arch(self, x, d, base, w, h, door=False):
        # Two-centre Gothic arch or semicircular Romanesque head.
        r = w / 2
        spring = base + h - r * (1.62 if self.gothic else 1)
        n = 6 if self.far else 8

        def cap(radius):
            if self.gothic:
                return [
                    (
                        x + s * radius * (2 * cos(i * pi / (3 * n)) - 1),
                        spring + radius * 1.62 * sin(i * pi / (3 * n)) / sin(pi / 3),
                    )
                    for s, seq in [(1, range(n + 1)), (-1, range(n - 1, -1, -1))]
                    for i in seq
                ]
            return [(x + radius * cos(i * pi / n), spring + radius * sin(i * pi / n)) for i in range(n + 1)]

        t = 0.24 if door else 0.13
        for i, (delta, c) in enumerate([(1.24 * t, SHADE), (t, self.trim), (0, INK)]):
            points = [(x - r - delta, base), (x + r + delta, base)] + cap(r + delta)
            self.face([(a, d + 0.02 * i, b) for a, b in points], c)
        if not self.far:
            for a, b in pairwise(cap(r + t)):
                self.face(
                    [(a[0], d, a[1]), (b[0], d, b[1]), (b[0], d + 0.02, b[1]), (a[0], d + 0.02, a[1])], OAT
                )
            for a, b in zip(cap(r)[1:-1:2], cap(r + t)[1:-1:2]):
                self.bar(a, b, d + 0.051, 0.024, SHADE)
            for s in BOTH:
                self.box(
                    x + s * (r + t / 2),
                    d + 0.024,
                    (spring + base) / 2,
                    t * 0.93,
                    0.13,
                    spring - base,
                    self.trim,
                )
                self.box(x + s * (r + t / 2), d + 0.052, spring, t + 0.11, 0.19, 0.12, CREAM)
            self.box(x, d + 0.069, base - 0.09, w + t * 3, 0.25, 0.16, self.trim)
            self.box(x, d + 0.057, base - 0.2, w + t * 2, 0.15, 0.06, SHADE)
        else:
            self.panel(x, d + 0.065, base - 0.08, w + t * 3, 0.15, self.trim)
        if door:
            return
        # Jewel lights rise from a pair of leaded lancets. Fan-shaped
        # panes turn the corner without a square patch at the spring.
        arc = cap(r * 0.91)
        for i, (a, b) in enumerate(pairwise(arc)):
            self.glass([(x, spring), a, b], d + 0.056, [BLUE, PEARL, GOLD, GREEN][i % 4])
        for s in BOTH:
            xx = x + s * r * 0.47
            rows = 1 if spring - base < 1 else (2 if self.far else 4)
            step = (spring - base) / rows
            for i, z in enumerate(midpoints((spring + base) / 2, spring - base, rows)):
                dx, dz = r * 0.405, step * 0.456
                self.glass(
                    [(xx - dx, z - dz), (xx + dx, z - dz), (xx + dx, z + dz), (xx - dx, z + dz)],
                    d + 0.058,
                    (BLUE, GREEN)[i % 2] if self.white else (BLUE, VIOLET, BLUE, GREEN)[i % 4],
                )
                if not self.far and rows > 1:
                    self.jewel(xx, d + 0.068, z, dx * 0.84, dz * 0.94, (GOLD, PEARL, RUBY, PEARL)[i % 4])
                    self.jewel(xx, d + 0.077, z, dx * 0.4, dz * 0.55, BLUE if i % 2 else GREEN)
        if not self.far:
            self.bar((x, base), (x, spring), d + 0.092, 0.065, INK, 0.052)
            self.disk(x, d + 0.1, spring, r * 0.31, INK, n=12)
            self.disk(x, d + 0.116, spring, r * 0.22, HONEY, GLOW, n=12)

    def entry(self, d, w):
        # Follow entry-colonly with a narrow projecting stone nosing.
        self.box(0, d + 0.70, 0.222, w, 1.4, 0.444, SHADE)
        self.box(0, d + 0.70, 0.42, w + 0.043, 1.4, 0.06, OAT)
        for i in range(3):
            h = 0.45 - 0.15 * i
            self.box(0, d + 1.60 + 0.4 * i, h / 2, w, 0.4, h, SHADE if not self.far else OAT)
            if not self.far:
                self.box(0, d + 1.60 + 0.4 * i, h - 0.027, w + 0.043, 0.4, 0.058, OAT)
        self.box(0, d + 0.18, 1.79, 2.5, 0.32, 2.68, INK)
        for s in BOTH:
            self.relief(s * 0.59, d + 0.363, 1.78, 1.13, 2.58, self.accent)
            self.relief(s * 1.26, d + 0.385, 1.79, 0.16, 2.68, self.trim, 0.35)
            if self.far:
                self.panel(s * 0.59, d + 0.39, 2.28, 0.82, 1.22, "355468")
                continue
            for x in [s * 0.355, s * 0.822]:
                for z, h in [(1.08, 0.81), (2.19, 1.18)]:
                    self.panel(x, d + 0.38, z, 0.391, h, WALNUT)
                    self.box(x, d + 0.391, z, 0.32, 0.04, h - 0.10, mul(self.accent, 1.28))
            self.box(s * 0.142, d + 0.42, 1.58, 0.09, 0.055, 0.47, HONEY)
            self.box(s * 0.59, d + 0.396, 0.58, 1.04, 0.06, 0.106, OAK)
            for h in (0.82, 2.68):
                self.box(s * 0.958, d + 0.43, h, 0.365, 0.046, 0.061, INK)
            # Porch lanterns, one over the actual pool marker.
            for z, depth, width, c, cell in [
                (2.86, 0.22, 0.15, "ffdb88", GLOW),
                (3.08, 0.10, 0.26, INK, MILK),
                (2.68, 0.07, 0.22, INK, MILK),
            ]:
                self.box(s * 1.6, d + 0.51, z, width, width, depth, c, cell)
            self.box(s * 1.6, d + 0.24, 3.04, 0.07, 0.51, 0.07, INK)
            self.box(s * 1.6, d + 0.53, 3.18, 0.075, 0.075, 0.12, HONEY)
            for i in BOTH:
                self.box(s * 1.6 + i * 0.077, d + 0.582, 2.86, 0.023, 0.022, 0.33, INK)
        self.box(0, d + 0.23, 3.17, 2.86, 0.43, 0.17, self.trim)

    def tower(self, x, d, top):
        r = 1.05 if self.white else 1.75
        with self.at(x, d):
            for j in range(4):
                with self.at(0, 0, j * pi / 2):
                    if self.white:
                        self.panel(0, r, top - 1.1, r * 2, 2.2, CREAM)
                        self.panel(0, r + 0.02, top - 0.7, 1.17, 0.75, self.accent)
                        for k in range(4):
                            self.relief(0, r + 0.06, top - 0.95 + 0.17 * k, 1.06, 0.09, OAT)
                    else:
                        self.wall_panel(r, 2 * r, top)
                        if j in (0, 3):
                            self.arch(0, r + 0.046, 1.48, 1.55, 3.7)
                        if j != 1:
                            self.arch(0, r + 0.046, top - 4.75, 1.49, 3.61)
                        if not self.far:
                            # Paired pilasters and stone weathering at each landing.
                            for s in BOTH:
                                self.box(
                                    s * (r - 0.28),
                                    r + 0.07,
                                    top * 0.49,
                                    0.29,
                                    0.22,
                                    top * 0.98,
                                    self.wall,
                                    BRICK,
                                )
                                for z in [0.65, top - 5.25, top - 0.54]:
                                    self.box(s * (r - 0.28), r + 0.11, z, 0.39, 0.25, 0.18, OAT)
                    for s in BOTH:
                        x0 = s * r * 0.78
                        if not self.far:
                            self.bar((x0, top + 1.15), (x0 * 0.55, top + 1.91), 0.78 * r, 0.13, self.trim, 0.13)
                            self.box(x0, 0.78 * r, top + 1.68, 0.36, 0.37, 0.19, CREAM)
                        if s == 1:
                            self.box(x0, 0.78 * r, top + 1, 0.25, 0.25, 1.94, self.trim)
            for z, w, h, c in [
                (top - 0.53, 0.07, 0.11, self.trim),
                (top - 0.16, 0.15, 0.21, SHADE),
                (top, 0.23, 0.21, self.trim),
                (top + 0.21, 0.05, 0.18, self.accent),
                (top + 1.92, 0.06, 0.22, self.trim),
                (top + 2.075, 0.23, 0.15, self.slate),
            ]:
                self.box(0, 0, z, 2 * (r + w), 2 * (r + w), h, c)
            if not self.white:
                for z in [0.6, top - 5.25]:
                    self.box(0, 0, z, 2 * r + 0.29, 2 * r + 0.29, 0.16, self.trim)
            # The clapper hangs below the flared lip at the noon bell marker.
            n = 8 if self.far else 16
            self.lathe(
                0,
                0,
                [
                    (top + 0.53, 0.52),
                    (top + 0.63, 0.51),
                    (top + 0.79, 0.34),
                    (top + 1.21, 0.28),
                    (top + 1.37, 0.12),
                ],
                HONEY,
                n,
            )
            if not self.far:
                self.post(0, 0, top + 0.48, top + 0.55, 0.53, OAK, n)
                self.post(0, 0, top + 0.37, top + 0.52, 0.102, WALNUT, n)
                self.post(0, 0, top + 1.34, top + 1.85, 0.08, INK, n)
            if self.stone:
                for j in range(4):
                    with self.at(0, 0, j * pi / 2):
                        self.face(
                            [(-2.08, 2.08, top + 2.12), (2.08, 2.08, top + 2.12), (0, 0, top + 4)], self.slate
                        )
                        self.box(0, 2.03, top + 2.1, 4.16, 0.12, 0.16, SHADE)
                finial = top + 4
            else:
                eave = 1.49 if self.white else 2.695
                finial = top + 7.1
                self.lathe(0, 0, [(top + 2.1, eave), (top + 2.34, eave * 0.81), (finial, 0.058)], self.slate, 8)
                if not self.far:
                    for j in range(8):
                        with self.at(0, 0, j * pi / 4):
                            self.face(
                                [
                                    (-0.037, eave * 0.81 + 0.011, top + 2.34),
                                    (0.037, eave * 0.81 + 0.011, top + 2.34),
                                    (0.014, 0.069, finial),
                                    (-0.014, 0.069, finial),
                                ],
                                "a38162",
                            )
                    self.post(0, 0, top + 2.05, top + 2.13, eave, OAK, 8)
            self.lathe(0, 0, [(finial - 0.05, 0.06), (finial + 0.12, 0.145), (finial + 0.24, 0.065)], HONEY, 8)
            self.box(0, 0, finial + 0.61, 0.097, 0.097, 0.98, HONEY)
            self.box(0, 0, finial + 0.75, 0.71, 0.114, 0.103, HONEY)

    def nave_roof(self, w, d, h, back):
        peak = h + (0.12 + 3.1 if self.white else 0.12 + 4.2)
        span = (4.5 if self.far else 4.525750637054443) if self.white else w + 0.52
        front = d + 0.48
        for s in BOTH:
            with self.at(0, 0, 0 if s == 1 else pi):
                # Bargeboards frame the attic and a secondary rear window.
                self.face(
                    [(-w, d, h - 0.05), (w, d, h - 0.05), (0, d, peak)],
                    self.wall,
                    0 if self.white else BRICK,
                    uv=[(0.05, 0.95), (0.95, 0.95), (0.5, 0.05)],
                )
                for k in BOTH:
                    self.bar((k * w, h), (0, peak), d + 0.065, 0.18, self.trim)
                    if not self.far:
                        self.bar((k * (w - 0.41), h), (0, peak - 0.33), d + 0.061, 0.11, self.accent)
                self.box(0, d + 0.06, h - 0.05, w * 2, 0.23, 0.17, self.trim)
            a, b = (-back, front) if s > 0 else (-front, back)
            with self.at(0, 0, 0 if s > 0 else pi):
                self.face(
                    [(0, a, peak + 0.13), (0, b, peak + 0.13), (span, b, h - 0.08), (span, a, h - 0.08)],
                    self.slate,
                )
                self.box(span - 0.081, (a + b) / 2, h - 0.15, 0.162, b - a, 0.19, self.trim)
                for dd in [a, b]:
                    self.bar(
                        (0, peak + 0.02), (span - 0.055, h - 0.16), dd, 0.18, self.trim, 0.07 if dd == b else 0
                    )
                if not self.far:
                    for depth in midpoints((a + b) / 2, b - a, int((b - a) / 0.64)):
                        self.face(
                            [
                                (0, depth, peak + 0.146),
                                (0, depth + 0.041, peak + 0.146),
                                (span, depth + 0.041, h - 0.064),
                                (span, depth, h - 0.064),
                            ],
                            mul(self.slate, 1.44),
                        )
        self.box(0, (front - back) / 2, peak + 0.13, 0.21, front + back, 0.18, self.accent)

    def church(self):
        w, d, h, top = (4, 8, 4.6, 8.1) if self.white else (7, 12, 7.4, 11) if self.stone else (6, 11, 7.2, 12)
        back = 13.07699966430664 if self.stone else d + (0.5 if self.far else 0.555)
        self.nave_roof(w, d, h, back)
        self.flat(0, 0, h - 0.12, 2 * w, 2 * d, INK)
        self.box(0, 0, 0.31, 2 * w + 0.17, 2 * d + 0.17, 0.62, "84432c" if self.white else SHADE)
        self.box(0, 0, 0.64, 2 * w + 0.25, 2 * d + 0.25, 0.13, self.trim)
        for s in BOTH:
            with self.at(0, 0, 0 if s > 0 else pi):
                self.wall_panel(d, 2 * w, h)
                for k in BOTH:
                    self.relief(k * (w - 0.13), d + 0.15, h / 2, 0.23, h, self.trim, 0.25)
                if s < 0:
                    for x in [-w * 0.6, 0, w * 0.6]:
                        self.arch(x, d + 0.053, 1.32, 1.26 if self.white else 1.83, 2.79 if self.white else 4.6)
                    self.rose(0, d + 0.12, h + 1.08, 0.73 if self.white else 1.025, 8)
                elif self.white:
                    for k in BOTH:
                        self.arch(k * 2.64, d + 0.053, 1.23, 1.19, 2.87)
                    self.rose(0, d + 0.16, 5.53, 0.81, 8)
                    for k in BOTH:
                        self.bar((k * 2, 3.5), (0, 4.34), d + 0.62, 0.17, CREAM, 0.58)
                    self.box(0, d + 0.311, 3.41, 4.06, 0.64, 0.16, self.accent)
                    self.face(
                        [(-1.74, d + 0.52, 3.47), (1.74, d + 0.52, 3.47), (0, d + 0.52, 4.22)], self.accent
                    )
                else:
                    self.rose(0, d + 0.162, h + 1.04, 1.51)
                    self.arch(-w * 0.61, d + 0.06, 1.41, 1.61, 4.43)
                    self.arch(0, d + 0.2, 0.45, 3.62, 5.19, True)
                    self.arch(0, d + 0.28, 3.09, 2.34, 1.99)
                    self.box(0, d + 0.292, 3.17, 2.85, 0.25, 0.22, self.trim)
                    if not self.far:
                        for k in BOTH:
                            self.box(k * 1.74, d + 0.327, 1.74, 0.124, 0.162, 2.58, OAT)
                            for z in [0.59, 2.98]:
                                self.box(k * 1.74, d + 0.346, z, 0.24, 0.2, 0.154, CREAM)
            with self.at(0, 0, s * pi / 2):
                self.wall_panel(w, 2 * d, h)
                self.box(0, w + 0.06, h - 0.3, d * 2, 0.22, 0.31, self.accent)
                n = 4 if self.white else 6
                for i, x in enumerate(midpoints(0, 2 * d, n)):
                    if not self.white and s == 1 and i == n - 1:
                        continue
                    self.arch(x, w + 0.061, 1.3, 1.23 if self.white else 1.83, 2.75 if self.white else 4.81)
                for i in range(n + 1):
                    x = (i / n - 0.5) * (2 * d - 0.76)
                    if self.white:
                        self.relief(x, w + 0.097, h / 2, 0.19, h, CREAM, 0.181)
                    elif s != 1 or i < n:
                        for j, (z, proj, width, height) in enumerate(
                            [(1.22, 0.902, 0.77, 2.44), (3.5, 0.64, 0.61, 2.17), (5.48, 0.4, 0.48, 1.81)]
                        ):
                            extent = proj - 0.01 if self.stone and not self.far else proj
                            self.box(x, w + extent / 2, z, width, extent, height, self.wall, BRICK)
                            if self.stone and not self.far:
                                for zz in midpoints(z, height, 6):
                                    self.panel(x, w + proj, zz, width, 0.026, SHADE)
                            if not self.far:
                                self.box(x, w + proj / 2, z + height * 0.5, width + 0.07, proj, 0.15, self.trim)
                    if not self.far:
                        self.bar((x, h - 0.84), (x + 0.44, h - 0.31), w + 0.17, 0.11, self.trim, 0.13)
                        self.bar((x, h - 0.84), (x - 0.44, h - 0.31), w + 0.17, 0.11, self.trim, 0.13)
        self.entry(d, 3.4)
        self.tower(0 if self.white else w - 1.65, d - (1.35 if self.white else 0.9), top)

    def sash(self, x, d, z, w, h):
        self.panel(x, d, z, w + 0.23, h + 0.24, WALNUT)
        self.panel(x, d + 0.023, z, w + 0.115, h + 0.14, CREAM)
        self.panel(x, d + 0.044, z, w - 0.083, h - 0.112, "6292a2", MILK, 0.46, 1)
        self.relief(x, d + 0.14, z - h / 2 - 0.08, w + 0.42, 0.17, OAT, 0.23)
        self.relief(x, d + 0.142, z + h / 2 + 0.09, w + 0.31, 0.185, OAT, 0.234)
        self.panel(x, d + 0.092, z, w, 0.095, CREAM)
        if not self.far:
            self.box(x, d + 0.13, z + h / 2 + 0.098, 0.25, 0.124, 0.29, CREAM)
            self.panel(x, d + 0.061, z - h * 0.28, w - 0.1, 0.06, "86b2b3")
            self.panel(x, d + 0.061, z + h * 0.31, w - 0.1, 0.06, "86b2b3")
            self.panel(x, d + 0.056, z + h * 0.42, w - 0.1, h * 0.099, "315463")
            self.panel(x, d + 0.057, z - h * 0.413, w - 0.1, h * 0.085, "304453")
            for s in BOTH:
                self.box(x + s * w * 0.5, d + 0.055, z, 0.092, 0.101, h, CREAM)
                self.panel(x + s * w / 6, d + 0.082, z, 0.057, h, CREAM)
                self.panel(x, d + 0.081, z + s * h / 4, w, 0.054, CREAM)
        else:
            self.panel(x, d + 0.08, z, 0.073, h, CREAM)

    def school(self):
        self.accent = "24554e"
        self.box(0, 0, 0.31, 28.25, 18.25, 0.62, SHADE)
        self.box(0, 0, 8.62, 28.06, 18.06, 0.18, SLATE)
        for k in range(4):
            with self.at(0, 0, k * pi / 2):
                w, d = (28, 9) if k % 2 == 0 else (18, 14)
                self.wall_panel(d, w, 9.18)
                self.box(0, d - 0.075, 8.94, w, 0.148, 0.48, "843a2c")
                for z, dep, h, c in [
                    (0.65, 0.28, 0.16, OAT),
                    (4.2, 0.21, 0.132, SHADE),
                    (8.02, 0.26, 0.21, WALNUT),
                    (8.28, 0.58, 0.26, self.trim),
                    (9.21, 0.76, 0.18, self.trim),
                ]:
                    self.box(0, d, z, w + 0.3, dep, h, c)
                for s in BOTH:
                    self.box(s * (w / 2 - 0.233), d + 0.026, 4.26, 0.42, 0.36, 7.95, SHADE)
                    if not self.far:
                        for i in range(20):
                            a = 0.37 if i % 2 else 0.57
                            self.box(s * (w / 2 - a / 2), d + 0.143, 0.932 + i * 0.366, a, 0.21, 0.328, OAT)
                xs = (
                    [-11.6, -9.52, -7.44, -5.36, 5.36, 7.44, 9.52, 11.6]
                    if k % 2 == 0
                    else [-6.92, -4.84, -2.76, 2.76, 4.84, 6.92]
                )
                if k == 2:
                    xs += [-2.43, 0, 2.43]
                for x in xs:
                    for z in (2.42, 6.15):
                        self.sash(x, d + 0.03, z, 1.57, 2.42)
                if k % 2:
                    for z in (2.42, 6.15):
                        self.rose(0, d + 0.076, z, 0.76, 8)
                if not self.far:
                    for x in midpoints(0, w - 0.4, int(w / 0.42)):
                        self.box(x, d + 0.155, 8.092, 0.165, 0.19, 0.171, OAT)
                    for x in midpoints(0, w - 1, int(w / 2.6)):
                        self.panel(x, d + 0.044, 8.753, 1.98, 0.46, WALNUT)
                        self.panel(x, d + 0.051, 8.753, 1.87, 0.368, "995038")
                        self.bar((x - 0.13, 8.623), (x + 0.13, 8.883), d + 0.064, 0.102, OAT)
                        self.bar((x + 0.13, 8.623), (x - 0.13, 8.883), d + 0.069, 0.102, OAT)
        # Four tall columns, a low pediment, cornice returns and corner quoins
        # based on Greenville's Parker District High School photographs.
        self.entry(9, 4.6)
        for z in (2.48, 6.15):
            for x in BOTH:
                self.sash(2.76 * x, 9.05, z, 1.33, 2.35)
        self.sash(0, 9.046, 6.15, 1.94, 2.35)
        self.box(0, 9.17, 3.65, 2.45, 0.24, 0.75, INK)
        self.panel(0, 9.31, 3.65, 2.32, 0.62, "668589")
        for x in midpoints(0, 2.32, 7):
            self.panel(x, 9.35, 3.65, 0.044, 0.62, CREAM)
        for x in [-3.79, -1.82, 1.82, 3.79]:
            for z, w, h, c in [
                (0.34, 0.76, 0.68, SHADE),
                (0.757, 0.84, 0.16, OAT),
                (7.65, 0.76, 0.28, OAT),
                (7.884, 0.86, 0.19, CREAM),
            ]:
                self.box(x, 10.02, z, w, w, h, c)
            self.lathe(x, 10.02, [(0.821, 0.321), (7.55, 0.244)], CREAM, 8 if self.far else 16)
            if not self.far:
                for z in [0.85, 0.99, 7.34, 7.48]:
                    self.post(x, 10.02, z, z + 0.09, 0.376, OAT)
        self.box(0, 9.695, 8.34, 8.84, 1.73, 0.81, OAT)
        self.box(0, 9.771, 8.87, 9.14, 1.91, 0.31, CREAM)
        self.box(0, 9.786, 7.96, 8.97, 1.84, 0.17, CREAM)
        if not self.far:
            self.text("SCHOOL", 0, 10.589, 8.335, 4.13, 0.494, WALNUT, serif=True, depth=0.042)
            for x in midpoints(0, 8.78, 27):
                self.box(x, 10.61, 8.69, 0.146, 0.18, 0.163, OAT)
        for dd in [8.92, 10.57]:
            self.face([(-4.62, dd, 9.02), (4.62, dd, 9.02), (0, dd, 10.47)], OAT)
        for s in BOTH:
            self.face(
                [
                    (s * 4.71, 8.92, 9.1),
                    (s * 4.71, 10.77, 9.1),
                    (0, 10.77, 10.547930717468262),
                    (0, 8.92, 10.547930717468262),
                ],
                SLATE,
            )
            self.bar((0, 10.435), (s * 4.69, 9.002), 10.788, 0.213, CREAM, 0.28)
            self.bar((0, 10.22), (s * 3.87, 9.059), 10.622, 0.062, SHADE)
        self.rose(0, 10.645, 9.565, 0.391, 8)

    def gazebo(self):
        # The MultiMesh timber shader routes blue-dominant vertex colours to
        # its shingle branch. Preserve the clear -Z entrance and post centres.
        cedar, planks, pine, dark = "a45a30", "edac66", "35544b", "653726"
        # The six fixed post centres straddle a sloping yard. Pitch the
        # boards and lower joinery together, leaving posts and rafters plumb.
        self.box(0, 0, 0.117, 4, 6, 0.234, dark)
        for x in midpoints(0, 4, 14):
            self.flat(x, 0, 0.243, 0.278, 6, mul(planks, self.r.uniform(0.76, 1)))
        for s in BOTH:
            for d in [-2.85, 0, 2.85]:
                # The six post centres match the runtime's 18 cm collision boxes.
                for lo, hi, r, c in [
                    (0.05, 2.85, 0.09, cedar),
                    (0.22, 0.47, 0.127, dark),
                    (0.47, 0.55, 0.127, planks),
                ]:
                    corners = [(s * 1.85 + a * r, d + b * r) for a, b in [(-1, 1), (1, 1), (1, -1), (-1, -1)]]
                    for (u, v), (uu, vv) in pairwise(corners + [corners[0]]):
                        self.face([(u, v, lo), (uu, vv, lo), (uu, vv, hi), (u, v, hi)], c)
                    if hi == 0.55:
                        self.face([(u, v, hi) for u, v in corners], planks)
            with self.at(0, 0, 0 if s > 0 else pi):
                self.box(0, 2.85, 2.61, 4.32, 0.211, 0.203, cedar)
                self.panel(0, 2.966, 2.535, 4.33, 0.042, planks)
                for k in BOTH:
                    self.bar((1.85 * k, 2), (k * 1.225, 2.573), 2.931, 0.145, cedar, 0.15)
                    self.bar((0, 3.35), (k * 2.31, 2.69), 3.35, 0.127, planks, 0.183)
                    self.bar((k * 0.27, 3.20), (k * 1.1, 2.684), 2.931, 0.082, cedar)
                self.box(0, 2.85, 3, 0.144, 0.16, 0.76, dark)
                self.panel(0, 2.973, 2.872, 0.293, 0.256, HONEY)
            with self.at(0, 0, s * pi / 2):
                self.box(0, 1.85, 2.614, 6.45, 0.175, 0.234, dark)
                for a in [-2.85, 0, 2.85]:
                    for k in BOTH:
                        if a * k <= 0:
                            self.bar((a, 2.02), (a + k * 0.632, 2.59), 1.919, 0.148, cedar, 0.143)
                self.box(0, 2.264, 2.697, 6.68, 0.169, 0.14, cedar)
                for x in midpoints(0, 6.46, 7):
                    self.panel(x, 2.328, 2.668, 0.129, 0.139, planks)
                    self.flat(x, 2.075, 2.598, 0.129, 0.487, planks)
        for k in (-1, 1, 2):
            with self.at(0, 0, k * pi / 2):
                w, d, n = (3.7, 2.85, 3) if k == 2 else (5.7, 1.85, 4)
                self.box(0, d, 0.343, w, 0.094, 0.105, cedar)
                self.box(0, d, 1.061, w, 0.174, 0.116, dark)
                self.flat(0, d, 1.127, w, 0.178, planks)
                for x in midpoints(0, w, n):
                    for j in BOTH:
                        self.bar(
                            (x - w * 0.45 / n * j, 0.37),
                            (x + w * 0.45 / n * j, 1.038),
                            d + 0.032 * j,
                            0.094,
                            planks,
                        )
        for s in BOTH:
            with self.at(0, 0, 0 if s > 0 else pi):
                self.face([(0, -3.35, 3.46), (0, 3.35, 3.46), (2.35, 3.35, 2.789), (2.35, -3.35, 2.789)], pine)
                self.face(
                    [(0, -3.343, 3.347), (2.35, -3.343, 2.676), (2.35, 3.343, 2.676), (0, 3.343, 3.347)], cedar
                )
        self.box(0, 0, 3.443, 0.184, 6.7, 0.114, dark)
        # In Godot coordinates the rendered turf rises at the back
        # of McHan's deck. Keep the front lip low on the downhill side.
        for i, (x, y, z, *attrs) in enumerate(self.vert):
            if 0.2 <= y <= 1.15:
                self.vert[i] = (x, y + 0.011 - 0.064 * x + 0.027 * z, z, *attrs)


def build(path):
    """Replace only visual buffer views, keeping collision accessors in place."""
    far = path.stem.endswith("_lod1")
    name = path.stem.removesuffix("_lod1")
    model = Parish(name, far)
    if name == GAZEBO:
        model.gazebo()
    elif name == SCHOOL:
        model.school()
    else:
        model.church()
    attr, ids = arrays(model)
    doc, buf = read_glb(path)
    (mesh,) = [m for m in doc["meshes"] if not m["name"].endswith("-colonly")]
    (prim,) = mesh["primitives"]
    refs = prim["attributes"]
    views = doc["bufferViews"]
    access = doc["accessors"]
    blobs = []
    for view in views:
        offset = view.get("byteOffset", 0)
        blobs.append(buf[offset : offset + view["byteLength"]])
    if name == GAZEBO:
        attr.pop("TANGENT")
        attr["TEXCOORD_1"] = np.zeros_like(attr["TEXCOORD_0"])
    elif "COLOR_0" not in refs:
        refs["COLOR_0"] = len(access)
        access.append({"bufferView": len(views), "type": "VEC4"})
        views.append({"buffer": 0, "target": 34962})
        blobs.append(b"")
    p = attr["POSITION"].astype("<f4")
    spec = access[refs["POSITION"]]
    assert np.array_equal([p.min(0), p.max(0)], np.float32([spec["min"], spec["max"]])), (
        path,
        p.min(0),
        p.max(0),
    )
    assert len(p) < 65536
    for key, index in {**refs, "indices": prim["indices"]}.items():
        a = access[index]
        values = ids if key == "indices" else attr[key]
        dtype, component = {"COLOR_0": ("u1", 5121), "indices": ("<u2", 5123)}.get(key, ("<f4", 5126))
        a.update(count=len(values), componentType=component)
        if key == "COLOR_0":
            a["normalized"] = True
        blobs[a["bufferView"]] = values.astype(dtype).tobytes()
    data = bytearray()
    for view, blob in zip(views, blobs):
        view.update(byteOffset=len(data), byteLength=len(blob))
        data.extend(blob)
        data.extend(bytes(-len(data) % 4))
    doc["buffers"] = [{"byteLength": len(data)}]
    doc["asset"]["generator"] = "Sunday Rides / Greenville neighborhood steeples"
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    out = (
        struct.pack("<4sIII4s", b"glTF", 2, len(js) + len(data) + 28, len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )
    if path.read_bytes() != out:
        with NamedTemporaryFile(dir=path.parent, delete=False) as f:
            f.write(out)
        tmp = Path(f.name)
        tmp.chmod(0o644)
        tmp.replace(path)
    print(path.stem, len(ids) // 3, "triangles", len(p), "vertices", len(out), "bytes", flush=True)


def paths(directory):
    for name in NAMES:
        yield directory / (name + ".glb")
        if name != GAZEBO:
            yield directory / (name + "_lod1.glb")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=BUILDINGS)
    for target in paths(parser.parse_args().directory):
        build(target)
