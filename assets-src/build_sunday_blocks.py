"""Sunday Rides side streets. Run python3 assets-src/build_sunday_blocks.py [directory].

Rebuild the main visual of each existing neighborhood GLB and its 80 m tier.
The remaining primitives are inputs, including their exact selector UVs. Uses
the house mesh tools and the Textile Crescent window profiles (NumPy, Pillow).
As in those kits, X runs along a wall, Y projects toward the street, Z is up.

Local reference photographs in data/greenville_photo_refs.txt include the
stepped hoods, black sashes and iron at Verdae (2024-01-26 23:37), the green
carriage doors near Field Street (2024-05-29 23:13) and the canopies, brick
soldiers and divided lights on the west side (2026-05-04 21:14). The profiles
in data/neighborhoods set the mix of housing and industrial architecture.
"""

import argparse
import json
import struct
from itertools import pairwise
from math import atan2, ceil, cos, hypot, pi, sin
from pathlib import Path
from tempfile import NamedTemporaryFile

import numpy as np
from build_sunday_houses import BRICK, GLASS, LAMP, arrays, tint, white
from build_sunday_mills import (
    Mill,
    copper,
    honey,
    ink,
    iron,
    jade,
    lead,
    oat,
    rust,
    signs,
    stone,
)
from validate_assets import read_glb

# Shell only. Doors, signs and collision draw from their own original buffers.
LIMITS = {
    "townhouse_row_3": (9444, 3972),
    "townhouse_row_5": (14356, 5120),
    "mixed_use_3f": (7698, 3994),
    "warehouse_brick_2f": (15455, 2998),
    "warehouse_brick_3f": (21647, 3998),
    "warehouse_brick_4f": (27839, 4998),
}
cream, sand = "fff4dd", "d7bea0"
slate, blue, claret, teal = "35414c", "32546a", "943e38", "327575"
brass, mahogany, shadow = "efb96e", "6c392f", "443337"


class Block(Mill):
    def __init__(self, name, far, bounds):
        self.kind, self.far = name, far
        self.lo, self.hi = bounds
        self.bungalow = False
        self.frame = (0, 0, 1, 0)
        self.vertices, self.indices = [], []

    def brickwork(self, x, y, bottom, w, h, wash=white):
        # One atlas repeat every few metres, keeping the bond a consistent
        # scale on the broad elevations, narrow piers and the parapet.
        nx, nz = ceil(w / 3.25), ceil(h / 3.25)
        for i in range(nx):
            for j in range(nz):
                self.rect(
                    x + w * ((i + 0.5) / nx - 0.5),
                    y,
                    bottom + h * (j + 0.5) / nz,
                    w / nx,
                    h / nz,
                    wash,
                    BRICK,
                    shade=0.85 if j == 0 and bottom == 0 else 1,
                )

    def glazing(self, x, y, z, w, h, seed, lit=False):
        # Each bright light stays entirely on the warm part of the old glass
        # swatch. Retain a few dark rooms, even directly above a lit shop.
        if lit or seed % 7 in (1, 4):
            self.face(
                [
                    (x - w / 2, y, z - h / 2),
                    (x - w / 2, y, z + h / 2),
                    (x + w / 2, y, z + h / 2),
                    (x + w / 2, y, z - h / 2),
                ],
                white,
                GLASS,
                [(0.12, 0.55), (0.12, 0.20), (0.88, 0.20), (0.88, 0.55)],
            )
        else:
            self.rect(x, y, z, w, h, ("648797", "759a9e", "587988", "668895")[seed % 4], shade=0.45)

    def sash(self, x, y, z, w, h, seed, trim=cream, frame=slate, paired=False):
        self.rect(x, y + 0.014, z, w + 0.21, h + 0.2, shadow)
        self.rect(x, y + 0.034, z, w + 0.094, h + 0.083, trim)
        self.rect(x, y + 0.048, z, w, h, frame)
        self.glazing(x, y + 0.058, z, w - 0.132, h - 0.131, seed)
        self.rect(x, y + 0.082, z - 0.03, w - 0.042, 0.085, frame)
        self.rect(x, y + 0.092, z, 0.104 if paired else 0.055, h - 0.042, frame)
        if not self.far:
            if paired:
                for s in signs:
                    self.rect(x + s * w * 0.25, y + 0.079, z, 0.042, h - 0.041, frame)
            for s in signs:
                self.rect(x, y + 0.073, z + s * h * 0.246, w - 0.042, 0.046, frame)
                self.box(x + s * (w / 2 + 0.068), y + 0.073, z, 0.121, 0.146, h + 0.14, trim, skip="bud")
            if seed % 3 == 0:
                self.rect(x, y + 0.065, z + h * 0.368, w - 0.135, h * 0.18, "9ab5b0", shade=0.72)
        self.ledge(x, y, z - h / 2 - 0.1, w + 0.416, 0.268, 0.151, trim)
        self.ledge(x, y, z + h / 2 + 0.121, w + 0.368, 0.188, 0.146, trim)
        self.rect(x, y + 0.021, z + h / 2 + 0.03, w + 0.214, 0.037, mahogany)
        if not self.far:
            self.ledge(x, y, z + h / 2 + 0.23, w + 0.48, 0.252, 0.073, sand)
            self.rect(x, y + 0.024, z - h / 2 - 0.221, w + 0.179, 0.085, shadow)

    def lantern(self, x, y, z):
        # Lantern centre at the corresponding light marker. Leave a gap
        # behind the cage for the scroll and its mounting plate.
        self.box(x, y - 0.183, z + 0.089, 0.123, 0.326, 0.087, iron, skip="b")
        self.box(x, y, z, 0.192, 0.181, 0.325, white, LAMP, skip="ud")
        for s in signs:
            self.box(x, y, z + s * 0.186, 0.265, 0.248, 0.064, iron)
            self.rect(x + s * 0.092, y + 0.098, z, 0.033, 0.335, slate)
        if not self.far:
            self.lathe(x, y, [(z + 0.214, 0.16), (z + 0.331, 0.046), (z + 0.394, 0.031)], iron, 8)
            self.box(x, y - 0.315, z, 0.18, 0.09, 0.407, brass)
            self.box(x, y, z - 0.257, 0.061, 0.062, 0.079, brass)
            self.rect(x, y + 0.112, z - 0.055, 0.197, 0.019, iron)

    def fold(self, points, color):
        # A flared skirt or bent leaf needs a normal on each of its two facets.
        a, b, c, d = points
        self.face([a, b, c], color)
        self.face([a, c, d], color)

    def flowers(self, x, y, z, w, paint, seed):
        # A zinc planter with a folded lip, drooping leaves and geraniums.
        self.box(x, y + 0.118, z, w, 0.236, 0.188, paint, skip="b")
        self.rect(x, y + 0.247, z + 0.065, w + 0.04, 0.045, brass)
        n = round(w / 0.19)
        for i in range(n):
            u = x + w * ((i + 0.5) / n - 0.5)
            top = z + 0.267 + 0.024 * ((i * 7 + seed) % 4)
            c = ("60864c", "467447", "7f9d4d")[(i + seed) % 3]
            bloom = ("ffb848", "f9584c", "ffddaf")[(seed + i // 3) % 3]
            self.fold(
                [
                    (u - 0.135, y + 0.114, z + 0.09),
                    (u - 0.079, y + 0.168, top),
                    (u + 0.116, y + 0.157, top - 0.042),
                    (u + 0.13, y + 0.19, z + 0.092),
                ],
                c,
            )
            self.disk(u, y + 0.224, top - 0.022, 0.079, bloom, 5 if self.far else 7)
            if not self.far:
                s = 1 if i % 2 else -1
                self.face(
                    [
                        (u - 0.069, y + 0.132, z + 0.099),
                        (u + 0.056, y + 0.162, z + 0.227),
                        (u + s * 0.118, y + 0.321, z + 0.08),
                    ],
                    tint(c, 1.18),
                )
                self.face(
                    [
                        (u, y + 0.239, z + 0.09),
                        (u + 0.054, y + 0.29, z + 0.177),
                        (u - 0.058, y + 0.288, z - 0.017),
                    ],
                    c,
                )
                self.disk(u - 0.031, y + 0.237, top - 0.053, 0.018, honey, 4)

    def bay(self, x, y, bottom, split, top, width, depth, trim, paint, seed):
        """Two-storey canted timber bay. Windows follow all three faces."""
        half, mid = width / 2, width * 0.28
        edge = [(-half, 0), (-mid, depth), (mid, depth), (half, 0)]

        # Cap and plinth are flared to carry a drip edge around both corners.
        def rim(scale, d, h):
            return [(x + u * scale, y + v * d, h) for u, v in edge]

        def skirt(a, b, color):
            for i in range(3):
                self.fold([a[i], b[i], b[i + 1], a[i + 1]], color)

        base = rim(1, 1, bottom)
        lip = rim(1.055, 1.14, top)
        skirt(rim(1.025, 1.065, bottom - 0.131), base, sand)
        skirt(rim(1, 1, top - 0.117), lip, trim)
        skirt(lip, rim(1.055, 1.14, top + 0.079), iron)
        skirt(rim(1.055, 1.14, top + 0.079), rim(0.89, 0.13, top + 0.486), paint)
        self.face(rim(0.89, 0.13, top + 0.486)[::-1], lead)
        self.face(rim(1.025, 1.065, bottom - 0.131), shadow)
        for j, ((a, b), (c, d)) in enumerate(pairwise(edge)):
            w = hypot(c - a, d - b)
            with self.at(x + (a + c) / 2, y + (b + d) / 2, atan2(d - b, c - a)):
                self.rect(0, 0, (top + bottom) / 2, w, top - bottom, trim, shade=0.87)
                for k, (lo, hi) in enumerate([(bottom + 0.236, split - 0.372), (split + 0.335, top - 0.189)]):
                    z = (lo + hi) / 2
                    h = hi - lo
                    self.rect(0, 0.016, z, w - 0.144, h, slate)
                    self.glazing(0, 0.025, z, w - 0.22, h - 0.13, seed + 3 * k)
                    self.rect(0, 0.039, z, w - 0.167, 0.069, trim)
                    if j == 1:
                        for s in signs:
                            self.rect(s * w * 0.15, 0.055, z, 0.07, h, trim)
                    if not self.far:
                        for s in signs:
                            self.rect(0, 0.034, z + s * 0.227 * h, w - 0.189, 0.033, slate)
                        self.box(0, 0.043, lo - 0.042, w + 0.023, 0.084, 0.093, cream, skip="blr")
                self.rect(0, 0.023, split, w - 0.104, 0.492, paint)
                self.rect(0, 0.042, split, w - 0.204, 0.379, tint(paint, 1.34))
                self.rect(0, 0.063, split, w - 0.277, 0.298, paint)
                if not self.far:
                    self.box(0, 0.056, split + 0.322, w, 0.112, 0.098, trim, skip="blr")
                    self.box(0, 0.063, top - 0.097, w, 0.126, 0.082, sand, skip="blr")
                    self.box(0, 0.045, bottom + 0.089, w, 0.09, 0.107, trim, skip="blr")
                    if j == 1:
                        for u in (-0.244 * w, 0.244 * w):
                            self.rect(u, 0.075, split, 0.072, 0.435, tint(paint, 1.5))
                        self.face(
                            [
                                (-0.127, 0.081, split),
                                (0, 0.081, split + 0.119),
                                (0.127, 0.081, split),
                                (0, 0.081, split - 0.119),
                            ],
                            brass,
                        )
        if not self.far:
            for u, v in edge:
                self.box(
                    x + u, y + v + 0.017, (bottom + top) / 2, 0.115, 0.115, top - bottom, trim, skip="ud"
                )

    def stoop(self, x, paint):
        # Use the original three horizontal walk heights, including the 1.4 m
        # landing. The leaf and three raised panels are separate runtime meshes.
        front = -self.lo[2]
        self.box(x, 6.683, 0.184, 1.886, 1.366, 0.368, white, BRICK, skip="bud")
        for a, b, h in [(6, 7.4, 0.45), (7.4, 7.8, 0.3), (7.8, front, 0.15)]:
            if a > 6:
                self.box(x, (a + b) / 2, (h - 0.082) / 2, 1.87, b - a, h - 0.082, stone, skip="bud")
            self.box(x, (a + b) / 2, h - 0.041, 1.9, b - a, 0.082, cream, skip="b")
        self.rect(x, 6.051, 1.617, 1.278, 2.37, ink)
        self.box(x, 6.189, 0.468, 1.324, 0.377, 0.036, sand, skip="bd")
        for s in signs:
            self.ledge(x + s * 0.643, 6, 1.641, 0.172, 0.354, 2.375, cream)
            if not self.far:
                self.ledge(x + s * 0.643, 6.348, 1.727, 0.078, 0.029, 2.038, sand)
                self.ledge(x + s * 0.643, 6, 0.633, 0.205, 0.386, 0.358, stone)
            # Posts stand on the treads. The handrail runs down to a finial.
            with self.at(x + s * 0.879, 6, -pi / 2):
                for u, z in [(0.23, 0.45), (1.19, 0.45), (2.072, 0.15)]:
                    self.box(-u, 0, z + 0.467, 0.069, 0.069, 0.934, ink, skip="ud")
                    self.box(-u, 0, z + 0.946, 0.092, 0.092, 0.058, brass, skip="d")
                for u, v in [((-0.17, 1.351), (-1.208, 1.351)), ((-1.2, 1.351), (-2.119, 1.03))]:
                    self.bar(u, v, 0.044, 0.076, slate, 0.088)
                if not self.far:
                    for j in range(1, 10):
                        t = 0.2 + 0.18 * j
                        h = 0.45 if t < 1.4 else 0.3 if t < 1.8 else 0.15
                        self.bar((-t, h), (-t, 1.324 - 0.34 * max(t - 1.195, 0)), 0.016, 0.034, ink, 0.032)
                    self.bar((-0.23, 0.591), (-1.186, 0.591), 0.027, 0.043, iron, 0.054)
        # Sunray transom and a shallow standing-seam hood on swept braces.
        self.ledge(x, 6, 2.834, 1.596, 0.409, 0.119, cream)
        fan = [(x + 0.662 * cos(i * pi / 12), 6.235, 2.891 + 0.382 * sin(i * pi / 12)) for i in range(13)]
        self.face(fan[::-1], blue)
        for a, b in pairwise(fan):
            self.bar((a[0], a[2]), (b[0], b[2]), 6.337, 0.103, cream)
        for a in fan[2:-1:2]:
            self.bar((x, 2.894), (a[0], a[2]), 6.27, 0.035, cream)
        self.disk(x, 6.294, 2.931, 0.088, brass, 8)
        self.box(x, 6.504, 3.379, 1.989, 1.008, 0.144, cream, skip="b")
        self.box(x, 6.533, 3.467, 2.107, 1.066, 0.096, iron, skip="b")
        self.face(
            [
                (x - 1.054, 7.06, 3.511),
                (x - 0.921, 6, 3.806),
                (x + 0.921, 6, 3.806),
                (x + 1.054, 7.06, 3.511),
            ],
            paint,
        )
        for s in signs:
            self.face(
                [(x + s * 1.054, 7.06, 3.511), (x + s * 0.921, 6, 3.806), (x + s * 1.054, 6, 3.511)], paint
            )
            with self.at(x + s * 0.756, 6, -pi / 2):
                self.bar((-0.114, 2.739), (-0.866, 3.356), 0.049, 0.083, iron, 0.098)
                self.bar((-0.154, 3.145), (-0.69, 3.145), 0.034, 0.041, brass, 0.071)
        self.lantern(x - 0.90, 6.5, 2.75)
        if not self.far:
            self.box(x + 0.394, 6.3, 1.493, 0.071, 0.103, 0.187, brass)
            self.box(x, 6.303, 1.814, 0.32, 0.061, 0.085, brass)
            self.rect(x, 6.343, 1.809, 0.263, 0.028, mahogany)

    def townhouse(self, count):
        w = 6 * count
        eave = 9.192
        peak = self.hi[1]
        for i in range(count):
            x = (i + 0.5) * 6 - w / 2
            # Local whitewashed end houses flank a pair in warm running bond.
            wash, paint = [
                ("e8dbb9", jade),
                ("f4ded2", blue),
                ("fff4dc", claret),
                ("dfc1b3", jade),
                ("d6dfd7", blue),
            ][i]
            gable = i % 2 == 0
            with self.at(x):
                if gable:
                    self.rect(0, 6, eave / 2, 6, eave, wash, shade=0.91)
                else:
                    self.brickwork(0, 6, 0, 6, eave, wash)
                self.ledge(0, 6, 0.275, 5.99, 0.11, 0.55, "bc957c")
                self.ledge(0, 6, 0.565, 5.995, 0.148, 0.089, stone)
                self.stoop(-1.3, paint)
                self.bay(1.094, 6, 0.804, 3.57, 6.271, 2.73, 0.736, cream, paint, 11 + i)
                self.flowers(1.094, 6.824, 0.919, 1.469, paint, i)
                for j in range(2):
                    self.sash(-1.303, 6, 4.994 + j * 2.937, 1.182, 1.868, 5 * i + j + 1, cream)
                self.sash(1.102, 6, 7.931, 1.849, 1.868, 13 + i, cream, slate, True)
                self.ledge(-1.30, 6, 3.964, 2.046, 0.157, 0.088, sand)
                self.ledge(0, 6, 9.117, 5.992, 0.254, 0.118, cream)
                if gable:
                    self.face([(-3, 6, eave), (0, 6, peak - 0.061), (3, 6, eave)], wash)
                    for s in signs:
                        self.bar((0, peak - 0.089), (s * 3, eave - 0.034), 6.362, 0.128, cream, 0.36)
                        self.bar((0, peak - 0.184), (s * 2.704, eave - 0.059), 6.197, 0.046, sand)
                        self.face(
                            [
                                (0, 6.38, peak),
                                (s * 3, 6.38, eave + 0.041),
                                (s * 3, -1, eave + 0.041),
                                (0, -1, peak),
                            ],
                            slate,
                        )
                    self.face([(-3, -1, eave), (3, -1, eave), (0, -1, peak)], iron)
                    self.disk(0, 6.057, 9.478, 0.246, cream, 12)
                    self.disk(0, 6.084, 9.478, 0.191, paint, 12)
                    for t in (-1, 0, 1):
                        self.rect(0, 6.096, 9.478 + t * 0.078, 0.315, 0.043, sand)
                else:
                    self.box(0, 5.693, 9.457, 5.993, 0.619, 0.543, white, BRICK, skip="d")
                    self.box(0, 5.926, 9.703, 5.997, 0.672, 0.135, sand)
                    self.box(0, 6.114, 9.584, 5.989, 0.488, 0.115, cream, skip="b")
                    for k in range(13):
                        self.ledge((k - 6) * 0.446, 6, 9.359, 0.152, 0.277, 0.274, cream)
                for s in signs:
                    self.ledge(s * 2.871, 6, 4.832, 0.233, 0.159, 8.502, stone if gable else rust)
                if not self.far:
                    self.box(2.846, 6.201, 4.651, 0.077, 0.101, 8.926, slate, skip="ud")
                    for z in (1.88, 4.113, 6.913):
                        self.ledge(2.846, 6.123, z, 0.125, 0.151, 0.084, brass)
                # The flat roofs meet below the gables and behind the cornices.
                self.box(0, 0, eave - 0.024, 6, 12, 0.084, lead, skip="fblrd")
                with self.at(angle=pi):
                    self.brickwork(0, 6, 0, 6, eave, "ebd5ce")
                    for j in range(3):
                        for s in signs:
                            self.sash(s * 1.34, 6, 1.98 + 2.98 * j, 1.346, 1.784, 2 * i + 4 * j + s)
        for side in signs:
            with self.at(angle=side * pi / 2):
                self.brickwork(0, w / 2, 0, 12, eave)
                for j in range(3):
                    for k in (-1, 0, 1):
                        self.sash(k * 3.424, w / 2, 1.98 + 2.98 * j, 1.317, 1.785, j + 4 * k + side)
                self.ledge(0, w / 2, 0.268, 12, 0.089, 0.536, stone)
                self.ledge(0, w / 2, 9.112, 12, 0.222, 0.19, cream)
        self.box(0, -5.967, 9.219, 2 * self.hi[0], 2 * (self.hi[2] - 5.967), 0.138, slate)
        for s in signs:
            self.box(
                s * (w / 2 + 0.108), 0.285, 9.244, 2 * (self.hi[0] - w / 2 - 0.108), 11.612, 0.128, slate
            )

    def shopfront(self, paint, seed):
        # The brass rails frame the three separately translated sign planes.
        # Their faces (5.2 x .55 at y=6.29) stay clear for runtime selection.
        self.rect(0, 5.748, 1.824, 5.66, 3.648, ink)
        self.box(0, 5.992, 3.452, 5.376, 0.557, 0.701, paint, skip="b")
        for z in (3.143, 3.768):
            self.box(0, 6.217, z, 5.395, 0.207, 0.064, brass, skip="b")
        for s in signs:
            self.ledge(s * 2.843, 5.724, 1.921, 0.3, 0.441, 3.842, cream)
            self.ledge(s * 2.843, 5.724, 0.269, 0.313, 0.499, 0.538, sand)
            self.ledge(s * 2.843, 5.72, 3.742, 0.312, 0.528, 0.125, sand)
            self.ledge(s * 2.649, 5.737, 1.552, 0.112, 0.386, 3.104, paint)
            self.rect(s * 2.366, 5.84, 1.456, 0.302, 2.842, paint)
            self.rect(s * 2.366, 5.868, 1.492, 0.195, 2.076, slate)
        self.ledge(0, 5.74, 3.86, 5.972, 0.538, 0.116, cream)
        self.ledge(0, 5.746, 4.079, 5.995, 0.562, 0.135, stone)
        self.box(0, 6.223, 3.96, 0.579, 0.258, 0.14, slate)
        self.box(0, 6.282, 3.958, 0.394, 0.184, 0.088, white, LAMP, skip="b")
        # Recessed shop door, transom, brass kick plate and display plinth.
        self.box(-1.75, 5.86, 1.452, 1.438, 0.176, 2.871, paint, skip="b")
        self.glazing(-1.75, 5.969, 1.615, 1.146, 1.843, seed + 1)
        self.ledge(-1.75, 5.965, 0.373, 1.17, 0.067, 0.424, tint(paint, 1.35))
        self.rect(-1.75, 6.046, 0.373, 1.047, 0.317, paint)
        self.ledge(-1.75, 5.873, 0.046, 1.527, 0.398, 0.092, stone)
        self.rect(-1.75, 5.961, 0.168, 1.282, 0.101, brass)
        self.ledge(-1.318, 5.973, 1.248, 0.069, 0.081, 0.518, brass)
        self.rect(-1.75, 5.98, 2.185, 1.166, 0.073, paint)
        self.rect(-1.75, 5.993, 2.376, 0.052, 0.342, paint)
        self.ledge(0.814, 5.774, 0.244, 3.53, 0.303, 0.488, paint)
        self.ledge(0.814, 5.806, 0.487, 3.611, 0.342, 0.095, stone)
        self.glazing(0.814, 5.818, 1.528, 3.43, 2.056, seed + 2, lit=seed == 1)
        for k in range(3):
            u = 0.814 + 1.15 * (k - 1)
            self.rect(u, 6.092, 0.261, 1.03, 0.313, tint(paint, 1.52))
            self.rect(u, 6.105, 0.261, 0.93, 0.237, paint)
            if not self.far:
                self.face(
                    [
                        (u + 0.488, 5.847, 2.44),
                        (u + 0.174, 5.847, 2.44),
                        (u - 0.506, 5.847, 1.179),
                        (u - 0.487, 5.847, 0.77),
                    ],
                    "779ca0",
                )
            # A potted plant, a shelf of books or the warm row of loaves
            # against a dark shop interior. Nothing names a specific business.
            if seed == 0:
                self.rect(u, 5.886, 0.725, 0.39, 0.369, "ba6844")
                self.rect(u, 5.9, 0.889, 0.482, 0.104, "da8351")
                for i in range(-2, 3):
                    self.face(
                        [
                            (u - 0.066, 5.895, 0.921),
                            (u + 0.056, 5.895, 0.921),
                            (u + 0.197 * i, 5.867, 1.504 - 0.098 * abs(i)),
                        ],
                        "86b45c" if i % 2 else "507654",
                    )
            elif seed == 1:
                for i in range(6):
                    h = 0.22 + 0.065 * ((i * 7 + k) % 4)
                    self.rect(
                        u + (i - 2.5) * 0.147,
                        5.891,
                        0.548 + h / 2,
                        0.127,
                        h,
                        (cream, claret, copper, blue, jade, honey)[(k + i) % 6],
                    )
            else:
                for i in (-1, 0, 1):
                    self.disk(u + i * 0.311, 5.901, 0.766, 0.129, honey if i else copper, 7)
                self.rect(u, 5.924, 0.576, 0.965, 0.111, mahogany)
            if not self.far:
                # Reflected lintel, pendant cords and small enamel shades.
                self.rect(u, 5.871, 2.143, 0.022, 0.651, ink)
                self.face(
                    [
                        (u - 0.181, 5.89, 1.775),
                        (u - 0.082, 5.89, 1.92),
                        (u + 0.082, 5.89, 1.92),
                        (u + 0.181, 5.89, 1.775),
                    ],
                    brass,
                )
                self.rect(u, 5.902, 1.751, 0.215, 0.066, white, LAMP)
        for i in range(4):
            self.ledge(0.814 + (i - 1.5) * 1.15, 5.797, 1.593, 0.097, 0.25, 2.169, paint)
        for i in range(9):
            self.glazing((i - 4) * 0.565, 5.976, 2.801, 0.498, 0.37, i + 3 * seed)
        self.ledge(0, 5.917, 2.554, 5.226, 0.172, 0.113, paint)
        # Short, striped quarter-round canopies fit under the ledge. The
        # round-ended valance sits inside the shallower mixed-use LOD bounds.
        end = -self.lo[2]
        stripe = 3.612 / 15
        for j in range(15):
            c = paint if j % 3 != 1 else cream
            x = 0.815 + (j - 7) * stripe
            a, b = x - stripe / 2, x + stripe / 2
            profile = [(5.986, 3.079), (6.235, 3.032), (end - 0.046, 2.921), (end, 2.758)]
            for (v, z), (u, t) in pairwise(profile):
                self.face([(a, u, t), (a, v, z), (b, v, z), (b, u, t)], c)
            self.face(
                [
                    (a, end, 2.758),
                    (b, end, 2.758),
                    (b, end, 2.645),
                    (x + 0.061, end, 2.586),
                    (x - 0.061, end, 2.586),
                    (a, end, 2.645),
                ],
                c,
            )
        for s in signs:
            u = 0.815 + s * 1.806
            self.face([(u, 5.986, 2.758)] + [(u, v, z) for v, z in profile], paint)

    def shops(self):
        upper = 10.136
        # The street wall sets back behind the canopy and the centre oriel.
        for s in signs:
            with self.at(angle=s * pi / 2):
                self.brickwork(-0.136 * s, 9, 0, 11.728, upper)
                for i in (-1, 0, 1):
                    for j in range(3):
                        self.sash(i * 3.533, 9, 1.863 + j * 3.164, 1.665, 2.016, i * 7 + j, cream, iron, True)
                self.ledge(0, 9, 0.318, 11.46, 0.114, 0.636, sand)
                self.ledge(0, 9, 3.838, 11.69, 0.216, 0.196, stone)
        with self.at(angle=pi):
            self.brickwork(0, 6, 0, 18, upper)
            for i in range(-2, 3):
                for j in range(3):
                    self.sash(i * 3.506, 6, 1.863 + j * 3.164, 1.636, 2.016, i + j * 5, cream, iron, True)
            self.ledge(0, 6, 0.318, 17.995, 0.122, 0.636, sand)
            self.ledge(0, 6, 3.855, 17.995, 0.218, 0.193, stone)
        self.box(0, -0.137, 10.059, 18, 11.728, 0.162, lead, skip="fblrd")
        self.box(0, -0.049, 10.151, 2 * self.hi[0], 2 * (self.hi[2] - 0.049), 0.161, cream, skip="d")
        self.box(0, -0.078, 10.266, 18.216, 12.251, 0.093, slate, skip="d")
        for i, paint in enumerate((jade, claret, blue)):
            with self.at((i - 1) * 6):
                self.brickwork(0, 5.728, 0, 6, upper, (white, "ffd5bb", "ede0cc")[i])
                self.shopfront(paint, i)
                for s in signs:
                    self.ledge(s * 2.819, 5.727, 7.118, 0.34, 0.17, 5.962, white, BRICK)
                    self.ledge(s * 2.819, 5.738, 9.801, 0.345, 0.224, 0.255, sand)
                if i == 1:
                    self.bay(0, 5.729, 4.391, 7.049, 9.558, 3.356, 0.536, cream, blue, 6)
                    for s in signs:
                        for j in range(2):
                            self.sash(s * 2.146, 5.729, 5.737 + 2.753 * j, 0.638, 1.818, 8 + j)
                else:
                    for s in signs:
                        for j in range(2):
                            self.sash(
                                s * 1.264,
                                5.729,
                                5.737 + 2.753 * j,
                                1.87,
                                1.985,
                                3 * i + j + s,
                                cream,
                                blue,
                                True,
                            )
                        self.flowers(s * 1.264, 5.978, 4.746, 1.534, paint, 2 * i + s)
                        # French rails with iron stanchions and brass caps.
                        self.box(s * 1.264, 5.957, 5.276, 2.17, 0.069, 0.063, slate)
                        self.rect(s * 1.264, 6.006, 5.308, 2.164, 0.032, brass)
                        for k in range(-5, 6):
                            u = s * 1.264 + 0.202 * k
                            self.rect(u, 5.96, 4.986, 0.046, 0.563, iron)
                self.ledge(0, 5.724, 9.933, 5.986, 0.371, 0.143, sand)
                self.ledge(0, 5.714, 10.076, 5.966, 0.503, 0.125, cream)
                for k in range(-6, 7):
                    self.ledge(0.414 * k, 5.716, 9.8, 0.179, 0.318, 0.19, stone)
                # A stepped brick attic over the centre shop, echoing the
                # smaller flanking blind panels without copying their height.
                top = self.hi[1] if i == 1 else 10.668
                self.box(0, 5.614, (10.25 + top) / 2, 5.983, 0.529, top - 10.25, white, BRICK, skip="du")
                self.box(0, 5.707, top - 0.078, 5.991, 0.774, 0.156, cream, skip="d")
                if i == 1:
                    self.ledge(0, 5.878, 10.662, 4.949, 0.089, 0.472, rust)
                    self.ledge(0, 5.897, 10.662, 4.791, 0.11, 0.366, "bf714c")
                    self.disk(0, 6.032, 10.677, 0.347, cream)
                    self.disk(0, 6.049, 10.677, 0.272, jade)
                    self.face(
                        [
                            (-0.178, 6.063, 10.677),
                            (0, 6.063, 10.86),
                            (0.178, 6.063, 10.677),
                            (0, 6.063, 10.492),
                        ],
                        brass,
                    )

    def ghost(self, z, word):
        # A hand-painted commodity mark on the selectable, worn ochre field.
        # No invented firm, address or founding year. From the road +X points
        # left, so the local lettering frame runs in the opposite direction.
        # Each stroke is in cap-height units, including the slab serifs.
        strokes = {
            "T": [(-0.46, 0.438, 0.46, 0.438), (0, 0.43, 0, -0.425), (-0.235, -0.438, 0.235, -0.438)],
            "N": [(-0.34, -0.5, -0.34, 0.5), (-0.365, 0.446, 0.366, -0.448), (0.34, -0.5, 0.34, 0.5)],
            "L": [(-0.326, -0.5, -0.326, 0.5), (-0.37, -0.438, 0.42, -0.438), (-0.455, 0.44, -0.152, 0.44)],
            "I": [(0, -0.5, 0, 0.5), (-0.246, 0.438, 0.246, 0.438), (-0.246, -0.438, 0.246, -0.438)],
            "H": [(-0.34, -0.5, -0.34, 0.5), (0.34, -0.5, 0.34, 0.5), (-0.34, 0, 0.34, 0)],
            "W": [
                (-0.476, 0.49, -0.237, -0.48),
                (-0.237, -0.48, 0, 0.24),
                (0, 0.24, 0.237, -0.48),
                (0.237, -0.48, 0.476, 0.49),
            ],
        }
        self.rect(0, 8.032, z, 8.156, 2.584, rust)
        for s in signs:
            self.ledge(4.196 * s, 8, z, 0.249, 0.178, 2.631, "b75f40")
            self.ledge(0, 8, z + 1.338 * s, 8.779, 0.221, 0.151, stone)
            self.rect(3.478 * s, 8.092, z, 0.422, 0.047, sand)
            self.face(
                [
                    (3.13 * s, 8.1, z),
                    (3.27 * s, 8.1, z + 0.165),
                    (3.41 * s, 8.1, z),
                    (3.27 * s, 8.1, z - 0.165),
                ],
                cream,
            )
            self.rect(0, 8.087, z + 0.833 * s, 5.91, 0.041, stone)
        for i, ch in enumerate(word):
            x = ((len(word) - 1) * 0.5 - i) * 5.893 / len(word)
            w = 5.31 / len(word)
            for shadow_pass in [False] if self.far else [True, False]:
                y = 8.074 if shadow_pass else 8.106
                fill = mahogany if shadow_pass else ("ffdfa5", "f3e3c6", "ffeebf")[i % 3]

                def point(u, v, x=x, w=w, shadow_pass=shadow_pass):
                    return x - w * u - (0.048 if shadow_pass else 0), z + v * 1.238 - (
                        0.051 if shadow_pass else 0
                    )

                if ch in "CO":
                    n = 8 if self.far else 16
                    angles = [j * 2 * pi / n for j in range(n + 1)]
                    if ch == "C":
                        angles = angles[n // 8 : -n // 8]

                    def curve(t, d, y=y, point=point):
                        u, h = point(cos(t) * (0.443 - d * 0.169), sin(t) * (0.505 - d * 0.128))
                        return (u, y, h)

                    for a, b in pairwise(angles):
                        self.face([curve(a, 0), curve(b, 0), curve(b, 1), curve(a, 1)], fill)
                else:
                    for j, (a, b, c, d) in enumerate(strokes[ch]):
                        self.bar(point(a, b), point(c, d), y + 0.004 * j, 0.164, fill)
                if not shadow_pass and not self.far:
                    # Fine breaks in the paint echo the eroded border.
                    for k in range(4):
                        p = x + ((k * 7 + 2 * i) % 11 - 5) * 0.071
                        h = z + ((i * 4 + 7 * k) % 13 - 6) * 0.091
                        self.face(
                            [
                                (p - 0.062, 8.142, h),
                                (p + 0.018, 8.142, h + 0.05),
                                (p + 0.082, 8.142, h - 0.012),
                            ],
                            "af8f68",
                        )

    def loading_bay(self, x, paint, index):
        # Broad sliding doors with a glazed segmental head. The piers leave
        # room for the separate service entrance beside the last pair.
        r = 1.991
        self.ledge(x, 8, 1.842, 4.432, 0.141, 3.293, ink)
        self.ledge(x, 8.117, 1.731, 4.174, 0.095, 3.015, paint)
        spring = 2.533
        bottom = 1.58
        self.rect(x, 8.228, (spring + bottom) / 2, 2 * r, spring - bottom, iron)
        self.glazing(x, 8.249, (spring + bottom) / 2, 2 * r - 0.115, spring - bottom - 0.069, index)
        n = 6 if self.far else 12
        head = [
            (x + r * f, 8.248, spring + 0.59 * (1 - f * f)) for f in [2 * i / n - 1 for i in range(n + 1)]
        ]
        self.face(head, "739093")
        for a, b in pairwise(head):
            self.bar((a[0], a[2]), (b[0], b[2]), 8.279, 0.131, tint(paint, 1.35))
        self.rect(x, 8.272, spring, 2 * r, 0.077, paint)
        self.rect(x, 8.274, 2.034, 2 * r, 0.068, paint)
        self.rect(x, 8.288, 1.554, 2 * r, 0.133, tint(paint, 1.33))
        for k in (-2, -1, 1, 2):
            t = spring + 0.592 * (1 - (k / 3) ** 2)
            self.rect(x + r * k / 3, 8.294, (t + bottom) / 2, 0.079, t - bottom, paint)
        for s in signs:
            self.ledge(x + s * 0.057, 8.204, 1.792, 0.097, 0.133, 2.916, tint(paint, 1.27))
            self.ledge(x + s * 2.024, 8.138, 1.805, 0.161, 0.196, 2.997, tint(paint, 1.38))
            mid = x + s * 1.022
            self.rect(mid, 8.224, 0.946, 1.743, 0.967, tint(paint, 0.77))
            self.rect(mid, 8.238, 0.951, 1.642, 0.856, paint)
            self.ledge(x + s * 0.182, 8.25, 1.169, 0.061, 0.144, 0.288, brass)
            if not self.far:
                for k in range(-3, 4):
                    self.rect(mid + 0.209 * k, 8.251, 0.952, 0.02, 0.854, tint(paint, 0.58))
                self.bar(
                    (x + s * 0.212, 0.519), (x + s * 1.852, 1.376), 8.295, 0.108, tint(paint, 1.28), 0.042
                )
                for h in (0.719, 1.431, 2.716):
                    self.ledge(x + s * 1.867, 8.3, h, 0.344, 0.062, 0.083, iron)
                    self.disk(x + s * 1.739, 8.379, h, 0.034, brass, 6)
                self.box(x + s * 1.58, 8.281, 3.366, 0.252, 0.118, 0.244, slate)
                self.disk(x + s * 1.58, 8.361, 3.457, 0.114, ink, 10)
                self.disk(x + s * 1.58, 8.383, 3.457, 0.037, brass, 6)
        self.ledge(x, 8.121, 3.359, 4.279, 0.217, 0.117, iron)
        self.ledge(x, 8.129, 3.476, 4.335, 0.113, 0.096, stone)

    def docks(self, paint):
        for i, x in enumerate((-5.5, 0, 5.5)):
            # Same three dock widths and offsets as shell-colonly.
            edge = -self.lo[2]
            self.box(x, (8.005 + edge) / 2, 0.138, 4.7, edge - 8.005, 0.276, "a88c75", skip="bdu")
            self.box(x, (8.005 + edge) / 2, 0.298, 4.711, edge - 8.005, 0.044, sand, skip="b")
            self.loading_bay(x - 0.712, paint if i != 1 else "457675", i)
        for x in (-8.687, -3.449, 2.042, 7.008):
            self.ledge(x, 8, 1.917, 0.378, 0.365, 3.834, "f7dfca", BRICK)
            self.ledge(x, 8, 0.31, 0.457, 0.447, 0.62, stone)
            self.ledge(x, 8, 3.455, 0.487, 0.44, 0.175, sand)
            # Angled tie beneath the cantilever and a warm lamp under its edge.
            with self.at(x, 8, -pi / 2):
                self.bar((-0.21, 2.846), (-0.935, 3.568), 0.069, 0.112, slate, 0.138)
                self.bar((-0.289, 3.516), (-0.987, 3.516), 0.082, 0.141, iron, 0.164)
            self.ledge(x, 8.372, 2.658, 0.14, 0.109, 0.251, white, LAMP)
            self.ledge(x, 8.373, 2.821, 0.217, 0.163, 0.082, iron)
        # Steel loading canopy and rolled fascia. Push only as far as the dock.
        self.face(
            [(-8.953, 9.032, 3.661), (-8.953, 8, 3.981), (8.946, 8, 3.981), (8.946, 9.032, 3.661)], slate
        )
        self.box(0, 8.941, 3.604, 17.896, 0.189, 0.158, iron)
        self.rect(0, 9.044, 3.625, 17.851, 0.055, copper)
        if not self.far:
            for i in range(-14, 15):
                x = i * 0.611
                self.face(
                    [
                        (x, 9.005, 3.689),
                        (x, 8.012, 3.995),
                        (x + 0.035, 8.012, 3.995),
                        (x + 0.035, 9.005, 3.689),
                    ],
                    lead,
                )
        # The city resolves this marker to the door of its six-deep lobby.
        x = 7.9
        self.ledge(x, 8, 1.47, 1.496, 0.104, 2.94, ink)
        self.ledge(x, 8.08, 1.384, 1.312, 0.091, 2.768, paint)
        self.glazing(x, 8.193, 1.846, 1.047, 1.481, 2, lit=True)
        for s in signs:
            self.ledge(x + s * 0.692, 8, 0.5 * 2.857, 0.134, 0.305, 2.857, cream)
        self.ledge(x, 8, 2.931, 1.65, 0.363, 0.15, stone)
        self.rect(x, 8.247, 1.846, 0.068, 1.499, paint)
        for h in (1.605, 2.101):
            self.rect(x, 8.218, h, 1.111, 0.06, paint)
        self.ledge(x + 0.419, 8.16, 1.029, 0.069, 0.135, 0.391, brass)
        self.ledge(x, 8.113, 0.673, 1.037, 0.107, 0.49, tint(paint, 1.43))
        self.rect(x, 8.233, 0.673, 0.915, 0.38, paint)
        self.lantern(x, 8.6, 3.3)

    def warehouse(self, floors):
        h = 3.8 * floors + 0.4
        paint, wash, word = {
            2: (jade, "fff8e3", "COTTON"),
            3: (blue, white, "CLOTH"),
            4: (claret, "f5ded7", "TWILL"),
        }[floors]
        for side in range(4):
            n = 4 if side % 2 else 5
            w, y = (16, 8.98) if side % 2 else (17.96, 8)
            pitch = (w - 0.58) / n
            with self.at(angle=side * pi / 2):
                self.brickwork(0, y, 0, w, h + 0.412, wash)
                if side:
                    self.ledge(0, y, 0.208, w, 0.098, 0.416, "9e7c69")
                    self.ledge(0, y, 0.449, w, 0.151, 0.092, stone)
                for j in range(n):
                    x = pitch * (j - (n - 1) / 2)
                    for level in range(0 if side else 1, floors):
                        if not side and level == floors - 1 and abs(x) < 4.8:
                            continue
                        # Tall arcades face both the street and the back lane.
                        # These are the same fired brick and enamel steel
                        # profiles as the neighbouring mill windows.
                        seed = side * 19 + j * 7 + level * 13 + floors
                        self.window(
                            x,
                            y,
                            0.672 + level * 3.8,
                            pitch - 0.982,
                            2.716,
                            seed,
                            oat if level == floors - 1 and floors == 2 else "c36345",
                        )
                for j in range(n + 1):
                    x = (j - n / 2) * pitch
                    top = h - 0.43 if side or abs(x) > 4.8 else h - 4.2
                    low = 0 if side else 3.882
                    if top <= low:
                        continue
                    self.ledge(x, y, (low + top) / 2, 0.31, 0.143, top - low, "eac8ba", BRICK)
                    self.ledge(x, y, top - 0.056, 0.491, 0.203, 0.153, stone)
                    if not self.far:
                        self.ledge(x, y, low + 0.336, 0.425, 0.197, 0.672, "b77c5d")
                        self.ledge(x, y, low + 0.687, 0.467, 0.237, 0.097, sand)
                        for level in range(1, floors):
                            z = level * 3.8 + 0.083
                            if low + 0.25 < z < top - 0.25:
                                self.disk(x, y + 0.164, z, 0.151, iron, 8)
                                self.disk(x, y + 0.186, z, 0.052, brass, 6)
                        if j in (0, n):
                            self.box(
                                x,
                                y + 0.197,
                                (top + low) / 2,
                                0.083,
                                0.089,
                                top - low - 0.12,
                                slate,
                                skip="ud",
                            )
                            for a in (0.23, 0.61):
                                self.ledge(x, y + 0.193, low + (top - low) * a, 0.149, 0.067, 0.13, copper)
                self.ledge(0, y, h - 0.245, w, 0.214, 0.131, rust)
                self.ledge(0, y, h - 0.065, w, 0.242, 0.155, stone)
                if not self.far:
                    for j in range(n * 5):
                        x = pitch * ((j + 0.5) / 5 - n / 2)
                        self.ledge(x, y, h - 0.322, 0.221, 0.237, 0.243, "c17655")
                if not side:
                    self.docks(paint)
                    self.ghost(h - 1.85, word)
        # Stepped tablet over the sign and a shallow ridge ventilator. Coping
        # reaches the two subtly different LOD extents, the ridge sets height.
        self.box(0, 0, h + 0.423, self.hi[0] * 2, self.hi[2] * 2, 0.144, iron)
        self.box(0, 0, h + 0.498, 18.455, 16.511, 0.054, sand, skip="d")
        self.box(0, 7.756, h + 0.628, 9.682, 0.578, 0.308, white, BRICK, skip="d")
        self.box(0, 7.824, h + 0.834, 9.866, 0.806, 0.126, cream, skip="d")
        self.box(0, 7.763, h + 0.964, 4.935, 0.593, 0.271, white, BRICK, skip="d")
        self.box(0, 7.786, h + 1.121, 5.206, 0.765, 0.124, sand, skip="d")
        self.rect(0, 8.084, h + 0.973, 4.113, 0.082, rust)
        self.box(0, -1.669, h + 0.895, 12.822, 4.463, 0.824, slate, skip="ud")
        for s in signs:
            with self.at(0, -1.669, 0 if s == 1 else pi):
                self.rect(0, 2.245, h + 0.913, 12.714, 0.669, "789396", shade=0.54)
                for i in range(-8, 9):
                    self.rect(i * 0.742, 2.269, h + 0.91, 0.082, 0.714, iron)
                if not self.far:
                    for k in (-1, 0, 1):
                        self.rect(0, 2.288, h + 0.91 + 0.159 * k, 12.765, 0.048, iron)
                self.box(0, 2.32, h + 1.284, 13.31, 0.14, 0.092, copper)
                self.face(
                    [
                        (-6.655, 2.396, h + 1.325),
                        (6.655, 2.396, h + 1.325),
                        (6.655, 0, self.hi[1]),
                        (-6.655, 0, self.hi[1]),
                    ],
                    lead,
                )
                self.face([(6.411, 2.23, h + 1.307), (6.411, 0, self.hi[1]), (6.411, -2.23, h + 1.307)], iron)


def build(path):
    doc, original = read_glb(path)
    name = path.stem.removesuffix("_lod1")
    far = name != path.stem
    body = next(m for m in doc["meshes"] if m["name"] == name)
    (prim,) = body["primitives"]
    attr = prim["attributes"]
    positions = doc["accessors"][attr["POSITION"]]
    model = Block(name, far, (positions["min"], positions["max"]))
    if name.startswith("townhouse"):
        model.townhouse(int(name[-1]))
    elif name == "mixed_use_3f":
        model.shops()
    else:
        model.warehouse(int(name[-2]))
    geometry, indices = arrays(model)
    assert len(indices) // 3 <= LIMITS[name][far], (name, far, len(indices) // 3)
    assert prim["material"] == 0 and len(geometry["POSITION"]) < 65536

    # Replace the shell streams in their original views. Leave shared door
    # indices, transforms, materials, selectors and collider payloads intact.
    access, views = doc["accessors"], doc["bufferViews"]
    if "COLOR_0" not in attr:
        attr["COLOR_0"] = len(access)
        access.append({"bufferView": len(views), "type": "VEC4", "componentType": 5121, "normalized": True})
        views.append({"buffer": 0, "target": 34962})
    updates = {}
    for field, index in {**attr, "indices": prim["indices"]}.items():
        record = access[index]
        data = indices if field == "indices" else geometry[field]
        dtype = {5121: "u1", 5123: "<u2", 5126: "<f4"}[record["componentType"]]
        values = data.astype(dtype)
        record["count"] = len(data)
        if field == "POSITION":
            assert np.array_equal([values.min(0), values.max(0)], [model.lo, model.hi]), path
        if field == "indices":
            record.update(min=[int(values.min())], max=[int(values.max())])
        updates[record["bufferView"]] = values.tobytes()
    binary = bytearray()
    for i, view in enumerate(views):
        if i in updates:
            blob = updates[i]
        else:
            start = view.get("byteOffset", 0)
            blob = original[start : start + view["byteLength"]]
        view.update(byteOffset=len(binary), byteLength=len(blob))
        binary.extend(blob)
        binary.extend(bytes(-len(binary) % 4))
    doc["buffers"][0]["byteLength"] = len(binary)
    doc["asset"]["generator"] = "Sunday Rides / Greenville side streets"
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    out = (
        struct.pack("<4sIII4s", b"glTF", 2, len(js) + len(binary) + 28, len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(binary), b"BIN\0")
        + binary
    )
    if path.read_bytes() != out:
        with NamedTemporaryFile(dir=path.parent, delete=False) as f:
            f.write(out)
        Path(f.name).chmod(0o644)
        Path(f.name).replace(path)
    print(path.stem, len(indices) // 3, len(geometry["POSITION"]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "directory",
        nargs="?",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "game/assets/v2/buildings",
    )
    root = parser.parse_args().directory
    for name in LIMITS:
        for suffix in ("", "_lod1"):
            build(root / (name + suffix + ".glb"))


if __name__ == "__main__":
    main()
