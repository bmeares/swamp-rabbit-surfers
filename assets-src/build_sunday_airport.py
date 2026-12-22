"""Sunday Rides • Greenville Downtown Airport. Python 3.10+, NumPy, Shapely 2.1+, fontTools.

python3 assets-src/build_sunday_airport.py [landmarks_directory]

Use original or Sunday GLBs as templates. The three models share the original
KGMU PBR atlas, including the amber and red lamp swatches. Preserve all nodes,
materials, buffers for the colliders, and the exact bounds. Dimensions in metres
(x right as seen from the apron, depth towards the apron, height above grade).
"""

import argparse
from itertools import pairwise
from math import cos, pi, sin, tau
from pathlib import Path
from tempfile import TemporaryDirectory

from build_sunday_civic import (
    BOTH,
    CREAM,
    GLOW,
    LANDMARKS,
    Site,
    export,
    midpoints,
    mul,
)

NAVY = "16315a"
INK = "121f33"
BLUE = "205584"
RED = "ce4332"
GOLD = "ffad35"
STONE = "c6b59f"
PEARL = "f9faff"
SLATE = "53687e"
WOOD = "b76738"


class Airfield(Site):
    def trim(self, x, d, z, w, h, color, side=0.075, cell=7):
        self.box(x, d, z, w, side, h, color, cell)

    def glazing(self, x, d, z, w, h, count, trim=NAVY, lit=True):
        """Sky above the distant tree line, reflected runway and ceiling lights."""
        self.box(x, d + 0.04, z, w + 0.1, 0.11, h + 0.1, trim)
        a = w / count
        for j, xx in enumerate(midpoints(x, w, count)):
            with self.at(xx, d + 0.101):
                c = self.r.choice(["76bbdf", "6fb1d8", "6ba5d2"])
                self.panel(0, 0, z + h * 0.106, a - 0.062, h * 0.754, c, bottom=0.57, top=1.18)
                self.panel(0, 0.002, z - h * 0.355, a - 0.062, h * 0.255, "467595", bottom=0.47, top=1.18)
                self.panel(0, 0.01, z - h * 0.211, a - 0.073, h * 0.043, "648daa")
                # Narrow diagonal glints stop at the glazing bars.
                if j % 3 != 2:
                    for dx, width in [(-0.43, 0.14), (-0.24, 0.044)]:
                        self.face(
                            [
                                (a * u, 0.012, z + h * v)
                                for u, v in [
                                    (dx, -0.18),
                                    (dx + width, -0.18),
                                    (dx + 0.54 + width, 0.395),
                                    (dx + 0.54, 0.395),
                                ]
                            ],
                            "a1d9f5",
                            shade=[0.58, 0.58, 1, 1],
                        )
                if lit:
                    self.panel(0, 0.017, z + h * 0.384, a * 0.49, 0.056, CREAM, GLOW)
                if j:
                    self.trim(-a / 2, 0.025, z, 0.065, h, trim, 0.065)
        for s in BOTH:
            self.trim(x + s * w / 2, d + 0.11, z, 0.09, h + 0.13, trim, 0.14)
            self.trim(x, d + 0.11, z + s * h / 2, w, 0.08, trim, 0.14)
        self.trim(x, d + 0.142, z + 0.29 * h, w, 0.053, trim)
        self.trim(x, d + 0.12, z - h / 2 - 0.07, w + 0.29, 0.12, CREAM, 0.29)

    def sconce(self, x, d, z):
        self.box(x, d, z, 0.22, 0.14, 0.54, NAVY)
        self.post(x, d + 0.115, z - 0.19, z + 0.19, 0.103, CREAM, 8, GLOW)
        for dz in (-0.21, 0.21):
            self.post(x, d + 0.115, z + dz - 0.035, z + dz + 0.035, 0.145, GOLD, 8)

    def insignia(self, d, z, r, clock=False):
        """Enamel wings around the clock or around a little climbing monoplane."""
        for i in range(3):
            for s in BOTH:
                a = z + r * (0.48 - 0.35 * i)
                length = (2.98 - 0.41 * i) * r
                self.bar((s * 0.7 * r, a), (s * length, a + 0.11 * r), d, 0.23 * r, GOLD, 0.04)
                self.bar((s * 0.7 * r, a - 0.14 * r), (s * length, a - 0.03 * r), d - 0.01, 0.065 * r, WOOD)
        for i, (f, c) in enumerate(
            [(1.16, INK), (1.09, GOLD), (0.98, NAVY), (0.89, CREAM if clock else BLUE)]
        ):
            self.disk(0, d + 0.016 + i * 0.014, z, f * r, c, n=36)
        if clock:
            for i in range(12):
                t = tau * i / 12
                self.bar(
                    (0.69 * r * cos(t), z + 0.69 * r * sin(t)),
                    (0.82 * r * cos(t), z + 0.82 * r * sin(t)),
                    d + 0.07,
                    0.066 * r,
                    NAVY,
                )
            for x, y in [(-0.38, 0.26), (0.39, 0.55)]:
                self.bar((0, z), (x * r, z + y * r), d + 0.09, 0.08 * r, NAVY)
            self.disk(0, d + 0.108, z, r * 0.103, RED, n=12)
        else:
            for a, b, w in [
                ((-0.59, -0.42), (0.6, 0.43), 0.18),
                ((-0.1, 0.68), (0.38, -0.51), 0.19),
                ((-0.61, -0.12), (-0.36, -0.55), 0.11),
            ]:
                self.bar((r * a[0], z + r * a[1]), (r * b[0], z + r * b[1]), d + 0.07, r * w, CREAM)

    def bench(self, x, d):
        for i in range(5):
            self.box(x, d - 0.23 + i * 0.116, 0.61, 2.39, 0.10, 0.064, WOOD)
        for i in range(3):
            self.box(x, d - 0.24, 0.78 + i * 0.14, 2.39, 0.073, 0.115, "d28346")
        for s in BOTH:
            a = x + s * 0.93
            self.box(a, d, 0.54, 0.073, 0.59, 0.075, NAVY)
            self.box(a, d + 0.22, 0.37, 0.073, 0.073, 0.43, NAVY)
            self.box(a, d - 0.32, 0.63, 0.073, 0.076, 0.96, NAVY)
            self.box(a, d - 0.02, 0.787, 0.063, 0.61, 0.047, NAVY)
            self.box(a, d + 0.235, 0.68, 0.054, 0.055, 0.21, NAVY)

    def pavement(self, w, length, pitch):
        self.box(0, 0, 0.067, w, length, 0.134, "958f89")
        nx, ny = round(w / pitch), round(length / pitch)
        for x in midpoints(0, w, nx):
            for d in midpoints(0, length, ny):
                self.flat(
                    x, d, 0.15, w / nx - 0.018, length / ny - 0.018, mul("e0d7ca", self.r.uniform(0.926, 1))
                )

    def tower(self):
        # Tower stem with recessed stair lights and a wraparound gallery.
        self.box(0, 0, 9.1, 5.5, 5.5, 3.10, PEARL)
        for i in range(4):
            with self.at(0, 0, i * pi / 2):
                self.glazing(0, 2.75, 9.06, 3.27, 1.2, 4)
                for s in BOTH:
                    self.trim(2.33 * s, 2.787, 9.04, 0.22, 2.84, STONE, 0.17)
                self.rail((-3.63, 10.67), (3.63, 10.67), 3.63, NAVY)
                self.trim(0, 3.73, 10.51, 7.47, 0.085, GOLD)
        self.box(0, 0, 10.31, 6.54, 6.54, 0.33, BLUE)
        self.box(0, 0, 10.49, 7.5, 7.5, 0.32, CREAM)
        self.box(0, 0, 10.652, 7.32, 7.32, 0.045, SLATE)
        # The eight forward-canted faces share their corner lines exactly.
        for i in range(8):
            with self.at(0, 0, i * pi / 4):
                for z1, r1, z2, r2, c in [
                    (10.66, 2.68, 11.05, 2.68, NAVY),
                    (11.05, 2.68, 11.2, 2.71, GOLD),
                    (11.2, 2.71, 13.17, 3.2, INK),
                    (13.17, 3.2, 13.32, 3.39, BLUE),
                    (13.32, 3.39, 13.48, 3.39, PEARL),
                    (13.48, 3.39, 13.59, 3.27, NAVY),
                    (13.59, 3.27, 13.82, 0.86, "5988a5"),
                ]:
                    a, b = r1 * (2**0.5 - 1), r2 * (2**0.5 - 1)
                    self.face([(-a, r1, z1), (a, r1, z1), (b, r2, z2), (-b, r2, z2)], c)

                def pane(u, v):
                    return (u * (2.71 + 0.49 * v) * 0.4142, 2.71 + 0.49 * v + 0.017, 11.2 + v * 1.97)

                for s in BOTH:
                    for offset, coords, col, light in [
                        (
                            0,
                            [(0.023, 0.035), (0.942, 0.035), (0.942, 0.957), (0.023, 0.957)],
                            "67a8ce",
                            [0.42, 0.42, 1.25, 1.25],
                        ),
                        (
                            0.014,
                            [(0.11, 0.18), (0.31, 0.18), (0.88, 0.82), (0.68, 0.82)],
                            "91ceec",
                            [0.55, 0.55, 1, 1],
                        ),
                    ]:
                        glass = [pane(s * u, v) for u, v in coords]
                        self.face([(x, y + offset, z) for x, y, z in glass][::s], col, shade=light[::s])
                    self.trim(0.62 * s, 3.19, 12.97, 0.65, 0.06, CREAM, 0.044, GLOW)
        self.post(0, 0, 13.77, 13.88, 0.99, NAVY)
        self.post(0, 0, 13.86, 14.25, 0.28, INK)
        self.lathe(0, 0, [(14.2, 0.22), (14.26, 0.31), (14.64, 0.31), (14.76, 0.19)], CREAM, 12, 13)
        self.post(0, 0, 14.74, 14.81, 0.22, INK)
        for s in BOTH:
            x = s * 2.96
            self.post(x, -3.03, 10.67, 16.5, 0.042, SLATE, 8)
            for j in range(4):
                self.post(x, -3.03, 13.93 + j * 0.57, 14.21 + j * 0.57, 0.052, RED, 8)
            self.box(x, -3.03, 15.12, 0.75, 0.055, 0.05, NAVY)

    def portico(self):
        # A solid covered porch. The runtime name board and the FBO lettering
        # sit on two fascias at d=9.18 and 9.22 respectively.
        self.box(0, 8.55, 3.97, 10.38, 1.15, 1.26, PEARL)
        self.box(0, 8.81, 3.5, 8.33, 0.72, 0.62, CREAM)
        self.box(0, 9.107, 4.35, 10.05, 0.065, 1.12, NAVY)
        self.text("GREENVILLE DOWNTOWN AIRPORT", 0, 9.153, 4.35, 8.41, 0.398, CREAM)
        self.trim(0, 9.15, 3.88, 10.14, 0.087, GOLD, 0.138)
        self.trim(0, 9.15, 4.82, 10.14, 0.083, GOLD, 0.138)
        self.trim(0, 9.16, 3.18, 8.58, 0.10, BLUE, 0.156)
        for s in BOTH:
            for dz in (-0.135, 0, 0.135):
                self.trim(3.18 * s, 9.204, 3.48 + dz, 1.3 - abs(dz) * 3, 0.052, GOLD, 0.035)
            for x in [3.95, 4.61]:
                a = x * s
                self.box(a, 8.88, 1.87, 0.43, 0.55, 3.44, BLUE)
                self.trim(a, 9.165, 1.9, 0.185, 2.58, NAVY)
                for z in [0.31, 3.21]:
                    self.box(a, 8.88, z, 0.565, 0.66, 0.315, NAVY)
                    self.box(a, 8.88, z + 0.168, 0.55, 0.641, 0.067, GOLD)
                if x == 3.95:
                    self.sconce(a, 9.195, 2.38)
            self.bar((0, 7.61), (s * 5.67, 4.59), 9.39, 0.272, BLUE, 6.37)
            self.bar((0, 7.53), (s * 5.63, 4.53), 9.435, 0.104, CREAM, 0.11)
            self.bar((0, 7.31), (s * 4.79, 4.77), 9.185, 0.073, STONE, 0.16)
        self.face([(-5.29, 9.02, 4.69), (5.29, 9.02, 4.69), (0, 9.02, 7.5)], PEARL)
        self.insignia(9.103, 5.65, 0.59, True)
        self.doors(0, 8.39, 0.15, 3.19, 2.88, NAVY)
        for s in BOTH:
            self.glazing(s * 2.56, 8.39, 1.74, 1.56, 2.59, 2)
        self.box(0, 8.17, 1.75, 7.3, 0.44, 3.2, CREAM)
        self.box(0, 8.795, 3.126, 6.78, 0.55, 0.09, WOOD)
        for x in midpoints(0, 6, 4):
            self.post(x, 8.85, 3.04, 3.09, 0.127, CREAM, 10, GLOW)
        self.flat(0, 9.21, 0.176, 3.13, 1.09, NAVY)
        self.flat(0, 9.21, 0.184, 2.95, 0.956, BLUE)
        for s in BOTH:
            self.flat(1.32 * s, 9.21, 0.192, 0.052, 0.75, GOLD)

    def terminal(self):
        self.pavement(38, 26, 2.35)
        for s in BOTH:
            self.flat(3.2 * s, 0, 0.167, 0.106, 25.94, WOOD)
            for d in (-10.83, 10.83):
                self.flat(s * 10.67, d, 0.164, 14.8, 0.087, STONE)
            self.flat(s * 18.03, 0, 0.165, 0.098, 25.98, STONE)
        # Garden plinth and an observation terrace over the long lobby.
        self.box(0, 0, 2.15, 34, 16, 4, PEARL)
        self.box(0, 0, 0.46, 34.18, 16.18, 0.61, STONE)
        self.box(0, 0, 0.8, 34.24, 16.24, 0.145, CREAM)
        self.box(0, 0, 3.72, 34.49, 16.48, 0.268, NAVY)
        self.box(0, 0, 3.949, 35.06, 17.03, 0.257, BLUE)
        self.box(0, 0, 4.096, 35.09, 17.05, 0.073, GOLD)
        self.box(0, 0, 4.163, 34.95, 16.95, 0.106, CREAM)
        self.flat(0, 0, 4.226, 34.42, 16.42, "9ba7ad")
        for face in range(4):
            with self.at(0, 0, face * pi / 2):
                side = face % 2
                d = 17 if side else 8
                for x in midpoints(0, 15.75 if side else 32.4, 4 if side else 8):
                    if not side and abs(x) < 4:
                        continue
                    self.glazing(x, d, 2.17, 3.165, 2.42, 3)
                    self.trim(x, d + 0.176, 3.476, 3.46, 0.126, BLUE, 0.52)
                    for s in BOTH:
                        self.trim(x + 1.77 * s, d + 0.082, 2.2, 0.14, 2.64, "dfdace", 0.22)
                    self.trim(x, d + 0.119, 0.57, 3.2, 0.18, "a59b91")
                for s in BOTH:
                    a = s * (7.93 if side else 16.93)
                    self.trim(a, d + 0.084, 2.0, 0.28, 3.69, CREAM, 0.20)
                if face == 2:
                    self.doors(0, 8.012, 0.15, 3.5, 3.05, NAVY)
                    self.box(0, 8.77, 3.47, 8.21, 1.98, 0.364, NAVY)
                    self.trim(0, 9.77, 3.57, 8.22, 0.087, GOLD)
                    for s in BOTH:
                        self.glazing(s * 2.92, 8, 1.96, 1.55, 2.23, 2)
                        self.box(s * 3.79, 9.41, 1.77, 0.29, 0.29, 3.23, BLUE)
                    self.box(0, 9.52, 4.21, 8.09, 0.235, 1.29, BLUE)
                    self.text("GREENVILLE", 0, 9.66, 4.4, 6.54, 0.54, CREAM, depth=0.073)
                    self.text("DOWNTOWN AIRPORT", 0, 9.655, 3.92, 4.76, 0.216, GOLD)
        self.box(0, -2, 5.87, 24, 10, 3.45, PEARL)
        self.box(0, -2, 4.545, 24.18, 10.17, 0.48, "e6e2d8")
        self.box(0, -2, 7.104, 24.16, 10.19, 0.39, CREAM)
        self.box(0, -2, 7.361, 24.65, 10.58, 0.21, NAVY)
        self.box(0, -2, 7.527, 24.79, 10.72, 0.153, BLUE)
        self.box(0, -2, 7.624, 24.71, 10.68, 0.05, GOLD)
        self.flat(0, -2, 7.66, 24.21, 10.18, "8496a7")
        for face in range(4):
            with self.at(0, -2, face * pi / 2):
                side = face % 2
                d = 12 if side else 5
                for x in midpoints(0, 9 if side else 23.1, 3 if side else 7):
                    self.glazing(x, d, 5.846, 2.65 if side else 2.97, 1.7, 3)
                self.trim(0, d + 0.172, 6.89, 10.36 if side else 24.39, 0.153, BLUE, 0.65)
                if not side:
                    self.trim(0, d + 0.126, 4.754, 24.24, 0.109, GOLD, 0.185)
        for x in midpoints(0, 23, 29):
            self.flat(x, -2, 7.683, 0.042, 10.17, SLATE)
        for s in BOTH:
            self.rail((5.28 * s, 4.235), (16.96 * s, 4.235), 8.192, NAVY)
            with self.at(0, 0, -s * pi / 2):
                self.rail((-8.19 * s, 4.235), (8.19 * s, 4.235), 17, NAVY)
            with self.at(0, 0, pi):
                self.rail((0.01 * s, 4.235), (16.96 * s, 4.235), 8.192, NAVY)
            for x in [7.3, 11.28, 15]:
                self.box(s * x, 6.63, 4.499, 2.6, 0.75, 0.54, WOOD)
                self.box(s * x, 6.63, 4.76, 2.665, 0.79, 0.09, CREAM)
                for xx in midpoints(s * x, 2.02, 4):
                    self.shrub(xx, 6.63, 4.78, 0.386, 0.586, self.r.choice(["63934d", "4a895f", "759c47"]))
            for d in [-4.2, -0.09]:
                x = s * 8.9
                self.box(x, d, 7.96, 2.39, 1.95, 0.56, "c4c4b7")
                for dx in [-0.565, 0.565]:
                    self.post(x + dx, d, 8.21, 8.28, 0.489, NAVY, 16)
                    self.post(x + dx, d, 8.27, 8.3, 0.123, SLATE, 12)
                    for i in range(7):
                        u, v = cos(tau * i / 7), sin(tau * i / 7)
                        self.face(
                            [
                                (x + dx + j * u - k * v, d + j * v + k * u, 8.296)
                                for j, k in [(0.106, 0), (0.42, -0.116), (0.42, 0.08), (0.106, 0.06)]
                            ],
                            "879ba4",
                        )
                for j in range(4):
                    self.trim(x, d + 0.99, 7.812 + j * 0.105, 2.05, 0.055, SLATE)
        with self.at(0, -2):
            self.tower()
        self.portico()
        for s in BOTH:
            for d in [10.02, -10.36]:
                for x in [8.83, 15.05]:
                    with self.at(x * s, d, pi if d < 0 else 0):
                        self.garden(0, 0, 3.41, 1.19, RED if x > 12 else "ffbc37", 2)
                with self.at(s * 11.92, d, pi if d < 0 else 0):
                    self.bench(0, 0)
            for x in [8.27, 16.77]:
                self.lamp(s * x, 11.92, 1.03)
            self.sconce(4.965 * s, 8.141, 2.51)
            with self.at(0, 0, -s * pi / 2):
                for a in [-4.13, 4.13]:
                    self.garden(a, 18.144, 3.7, 1.21, "ee6446", 2)
                self.sconce(0, 17.125, 2.5)
            for d in (-10.88, 11.72):
                self.lamp(s * 2.78, d, 1.07)
            # Farther back from the rail, the spotting terrace has slatted
            # seats, mosaic tables and striped parasols.
            with self.at(0, 0, -s * pi / 2):
                for a in (-4.3, 1.41):
                    self.terrace(a, 14.6, RED if s > 0 else BLUE)
        for i in range(4):
            with self.at(0, -2, i * pi / 2):
                self.text("G M U", 0, 2.823, 9.923, 1.56, 0.337, BLUE, depth=0.043)

    def terrace(self, x, d, c):
        floor = 4.24
        self.post(x, d, floor, floor + 0.16, 0.321, SLATE)
        self.post(x, d, floor + 0.14, floor + 0.79, 0.083, NAVY)
        self.post(x, d, floor + 0.734, floor + 0.82, 0.705, WOOD, 20)
        self.post(x, d, floor + 0.819, floor + 0.854, 0.68, CREAM, 20)
        self.post(x, d, floor + 0.85, floor + 2.923, 0.047, WOOD)
        for i in range(16):
            t = tau * i / 16
            a, b = t, t + tau / 16
            top = (x, d, floor + 2.961)
            p, q = [(x + 1.387 * cos(t), d + 1.387 * sin(t), floor + 2.481) for t in (a, b)]
            col = c if i % 2 else CREAM
            self.face([top, q, p], col)
            self.face([p, q, (q[0], q[1], q[2] - 0.146), (p[0], p[1], p[2] - 0.146)], col)
        self.post(x, d, floor + 2.948, floor + 3.066, 0.081, GOLD)
        for j in range(4):
            with self.at(x, d, j * pi / 2):
                for a in midpoints(0, 0.482, 5):
                    self.box(a, 1.014, floor + 0.451, 0.084, 0.457, 0.046, WOOD)
                for s in BOTH:
                    for k in BOTH:
                        self.box(0.191 * s, 1.014 + k * 0.187, floor + 0.219, 0.049, 0.051, 0.441, NAVY)
                    self.box(0.191 * s, 1.24, floor + 0.635, 0.049, 0.051, 0.539, NAVY)
                for k in range(3):
                    self.box(0, 1.267, floor + 0.634 + 0.095 * k, 0.51, 0.052, 0.078, WOOD)

    def hangar(self, large):
        # Measured from the accepted GLBs, including the rolled gutter edges.
        w, d, clear, eave, peak, extent = (
            (20, 18, 16, 8, 10.8, 20.5103931427) if large else (12, 11, 10, 6.2, 8.5, 12.5100002289)
        )
        paint = BLUE if large else "a23b32"
        accent = GOLD if large else "ff9755"
        self.pavement(2 * w + 1, 2 * d + 2, 3.2)
        run = w + 0.48
        ridge = 10.8319997787 if large else 8.5320005417
        base = 7.805 if large else 6.024
        span = d + 0.39

        # Folded sheet roof, in shadow on the underside. Standing seams drain
        # towards the gutters. A double row of translucent rooflights.
        def roof(x):
            return peak - 0.06 - (peak - eave) * abs(x) / run

        for s in BOTH:

            def strip(a, b, lo, hi, dy, c, s=s):
                p = [(s * x, v, roof(x) + dy) for x, v in [(a, lo), (a, hi), (b, hi), (b, lo)]]
                self.face(p[::s], c)

            strip(0, run, -span, span, -0.115, "afa992")
            for j, t in enumerate(midpoints(0, 2 * span, round(span * 1.41))):
                half = span / round(span * 1.41)
                strip(0, run, t - half, t + half, 0, mul("ccdae4", self.r.uniform(0.89, 1)))
                if j:
                    strip(0.12, run, t - half - 0.028, t - half + 0.029, 0.024, "8b99af")
                    strip(0.12, run, t - half + 0.031, t - half + 0.056, 0.028, PEARL)
            for v in midpoints(0, 2 * d - 3, 4 if large else 3):
                for dy in [0.044, -0.14]:
                    strip(0.39 * w, 0.66 * w, v - 0.84, v + 0.84, dy, SLATE)
                    for j in range(4):
                        a = 0.4 * w + j * 0.064 * w
                        strip(
                            a, a + 0.058 * w, v - 0.724, v + 0.724, dy * 1.16, "a9dcf6" if dy > 0 else CREAM
                        )
            self.box(s * (extent - 0.096), 0, eave - 0.17, 0.192, 2 * span, 0.256, paint)
            self.box(s * (w + 0.215), 0, eave - 0.18, 0.36, 2 * span, 0.192, INK)
            self.box(s * w, 0, eave / 2 + 0.021, 0.174, 2 * d, eave - 0.232, PEARL)
            for t in BOTH:
                self.post(s * (w + 0.246), t * (d - 0.39), 0.15, eave - 0.19, 0.081, SLATE, 8)
            # Side windows wrap both long elevations. The retracted door is
            # stacked against its jamb, well outside the plane sweep.
            with self.at(0, 0, -s * pi / 2):
                for x in midpoints(0, 2 * d - 0.23, round(2 * d / 0.54)):
                    self.trim(x, w + 0.096, eave / 2, 0.052, eave - 0.46, "c4c5c0", 0.052)
                for z, h, c in [(0.78, 1.27, paint), (1.55, 0.143, accent), (1.715, 0.091, paint)]:
                    self.trim(0, w + 0.153, z, 2 * d, h, c, 0.052)
                for x in midpoints(0, 2 * d - 1, 6 if large else 4):
                    self.glazing(x, w + 0.15, eave - 1.65, 3.67, 1.34, 4, lit=False)
                self.box(-d * 0.64, w + 0.21, 1.43, 1.54, 0.21, 2.58, NAVY)
                self.trim(-d * 0.64, w + 0.33, 1.43, 1.26, 2.34, paint)
                self.trim(-d * 0.64, w + 0.385, 1.96, 0.82, 0.73, "6593b2")
                self.trim(-d * 0.64 + 0.41, w + 0.42, 1.23, 0.28, 0.053, CREAM)
                self.box(-d * 0.64, w + 0.24, 2.81, 1.95, 0.485, 0.158, accent)
            x = s * (w + clear) / 2
            self.box(x, d - 0.183, base / 2 + 0.09, w - clear, 0.273, base - 0.126, NAVY)
            for xx in midpoints(x, w - clear - 0.18, 4 if large else 2):
                self.trim(xx, d + 0.014, base / 2 + 0.125, 0.844, base - 0.346, paint, 0.114)
                self.trim(xx, d + 0.082, base - 0.986, 0.73, 1.04, "78adce")
                self.trim(xx, d + 0.096, base - 0.986, 0.738, 0.073, NAVY)
            self.trim(x, d + 0.103, 1.47, w - clear, 0.173, accent)
            self.trim(x, d + 0.102, 1.21, w - clear, 0.068, PEARL)
            self.box(s * (clear + 0.097), d + 0.04, base / 2 + 0.076, 0.194, 0.323, base - 0.152, INK)
            self.box(s * (w - 0.064), d + 0.01, base / 2, 0.21, 0.284, base - 0.12, CREAM)
            for j in range(4):
                self.bar(
                    (s * (clear + 0.052), 0.39 + 0.256 * j),
                    (s * (clear + 0.147), 0.487 + 0.256 * j),
                    d + 0.21,
                    0.119,
                    GOLD,
                )
            self.sconce(x, d + 0.166, 3.31)
            line = s * (5.5 if large else 4.5)
            self.flat(line, 0, 0.166, 0.123, d * 1.58, CREAM)
            for j in range(4):
                self.flat(s * (clear - 0.4), d - 1 - j * 0.75, 0.169, 0.16, 0.47, GOLD)
            self.flat(s * (clear + 0.95), 0, 0.167, 0.123, d * 1.86, accent)
        self.box(0, 0, ridge - 0.072, 0.323, 2 * span, 0.144, SLATE)
        # Both gables are closed above the swept opening, with high clerestory
        # panes and slim layered bargeboards over the end grain.
        self.box(0, -d, eave / 2 + 0.015, 2 * w, 0.172, eave - 0.239, PEARL)
        for end in BOTH:
            with self.at(0, 0, 0 if end == 1 else pi):
                self.face(
                    [
                        (-w, d - 0.016, base),
                        (w, d - 0.016, base),
                        (w, d - 0.016, roof(w)),
                        (0, d - 0.016, roof(0)),
                        (-w, d - 0.016, roof(w)),
                    ],
                    CREAM,
                )
                for s in BOTH:
                    self.bar((0, peak - 0.178), (s * run, eave - 0.178), span + 0.084, 0.264, paint, 0.48)
                    self.bar((0, peak - 0.121), (s * run, eave - 0.121), span + 0.094, 0.052, CREAM, 0.025)
                    a = s * w * 0.48
                    self.glazing(a, d + 0.008, base + 0.485, w * 0.37, 0.532, 5, lit=False)
                if end < 0:
                    for x in midpoints(0, 2 * w, round(2 * w / 0.54)):
                        self.trim(x, d + 0.1, base / 2 + 0.096, 0.051, base - 0.122, "c5c6c0", 0.052)
                    self.trim(0, d + 0.152, 0.726, 2 * w, 1.14, paint)
                    self.trim(0, d + 0.152, 1.446, 2 * w, 0.137, accent)
                    self.trim(0, d + 0.145, base - 0.23, 2 * w, 0.23, paint)
                    self.insignia(d + 0.236, base - 1.61, 1.14)
                    for s in BOTH:
                        self.glazing(s * w * 0.614, d + 0.146, 3.56, w * 0.46, 1.81, 6)
        self.box(0, d - 0.07, base + 0.06, 2 * w + 0.31, 0.29, 0.31, paint)
        self.trim(0, d + 0.075, base + 0.151, 2 * w, 0.07, accent)
        title = 8.17 if large else 6.29
        front = 18.24 if large else 11.18
        self.box(0, front - 0.143, title + 0.04, 9.635, 0.235, 0.944, NAVY)
        self.text("GMU  HANGAR", 0, front - 0.012, title, 3.79, 0.315, CREAM)
        for s in BOTH:
            self.trim(0, front + 0.061, title + 0.038 + s * 0.434, 9.62, 0.055, GOLD)
            self.trim(s * 4.72, front + 0.031, title + 0.039, 0.167, 0.90, accent)
            for j in range(3):
                self.trim(
                    s * 3.09, front + 0.089, title + 0.122 * (j - 1), 1.11 + 0.21 * j, 0.051, CREAM, 0.023
                )
        self.insignia(d + 0.18, title + (1.244 if large else 1.025), 0.57 if large else 0.408)
        # Exposed Pratt trusses, local task lamps, a shaded rear workshop.
        for y in midpoints(0, d * 2, 7 if large else 5):
            h = base - 0.035
            self.box(0, y, h, w * 2 - 0.29, 0.151, 0.145, NAVY)
            for s in BOTH:
                self.box(s * (w - 0.226), y, h / 2 + 0.085, 0.259, 0.275, h - 0.17, NAVY)
                self.bar(
                    (0, roof(0) - 0.21), (s * (w - 0.154), roof(w) - 0.21), y + 0.09, 0.136, NAVY, 0.18
                )
                count = 6 if large else 4
                for j in range(count):
                    x = s * w * j / count
                    a = s * w * (j + 1) / count
                    if j or s > 0:
                        self.bar((x, h), (x, roof(x) - 0.211), y + 0.039, 0.094, SLATE, 0.08)
                    self.bar((x, roof(x) - 0.211), (a, h), y + 0.053, 0.097, paint, 0.1)
        for x in [-13, 0, 13] if large else [-8, 0, 8]:
            for y in [-9, 9] if large else [1]:
                z = roof(x) - 0.45
                self.box(x, y, z, 1.46, 0.477, 0.107, SLATE)
                self.box(x, y, z - 0.073, 1.203, 0.338, 0.06, CREAM, GLOW)
                for s in BOTH:
                    self.post(x + s * 0.445, y, z, roof(x + s * 0.445) - 0.077, 0.028, INK, 6)
            if x:
                self.box(x, d + 0.136, base - 0.072, 0.697, 0.21, 0.097, CREAM, GLOW)
        self.trim(0, -d + 0.125, 1.06, 2 * w, 1.81, paint)
        self.trim(0, -d + 0.125, 2.096, 2 * w, 0.122, accent)
        for s in BOTH:
            self.glazing(w * 0.638 * s, -d + 0.143, 3.82, w * 0.492, 1.4, 6)
            with self.at((w - 3.3) * s, -d + 0.54):
                self.workbench()
            with self.at(0, 0, s * pi / 2):
                for x in midpoints(0, 2 * d - 2, 6 if large else 4):
                    self.glazing(x, -w + 0.1, eave - 1.67, 3.46, 1.24, 3, lit=False)
        self.mural(-d + 0.167, 3.94, 1.2 if large else 0.9)
        for j in range(-3, 4):
            self.flat(0, j * 1.96, 0.171, 0.097, 1.026, GOLD)
        self.flat(0, -d * 0.61, 0.174, 4, 0.133, GOLD)

    def workbench(self):
        self.box(0, 0, 0.67, 3.19, 0.752, 1.04, NAVY)
        self.box(0, 0, 1.225, 3.31, 0.879, 0.123, "db9951")
        for a in [-1, 0, 1]:
            for j in range(3):
                z = 0.41 + j * 0.292
                self.trim(a, 0.384, z, 0.936, 0.249, RED)
                self.trim(a, 0.428, z + 0.055, 0.536, 0.04, CREAM)
        self.trim(0, -0.297, 1.979, 3.28, 1.245, WOOD)
        for a in midpoints(0, 3, 10):
            self.trim(a, -0.23, 2.24, 0.118, 0.38, SLATE)
            self.trim(a, -0.23, 1.92, 0.087, 0.39, self.r.choice([RED, NAVY, GOLD]))
        self.box(0, -0.136, 2.697, 3.35, 0.529, 0.122, NAVY)
        self.box(0, -0.096, 2.612, 2.49, 0.287, 0.067, CREAM, GLOW)
        for x in [-1.29, -0.97, 1.054]:
            self.post(x, 0.138, 1.287, 1.573, 0.126, CREAM, 8)
            self.post(x, 0.138, 1.401, 1.52, 0.131, self.r.choice([BLUE, RED]), 8)

    def mural(self, d, z, k):
        """Painted Piedmont hills, setting sun and a yellow training plane."""
        with self.at(0, d):
            self.trim(0, 0, z, k * 8.2, k * 3.59, NAVY)
            self.panel(0, 0.046, z, k * 7.93, k * 3.31, "88cdf5", bottom=1.19, top=0.78)
            self.disk(1.94 * k, 0.059, z + 0.22 * k, k * 1.107, "ffbb56")
            for i, color in enumerate(["498ab0", "286182", "163c58"]):
                points = [
                    (x, z + k * (self.r.uniform(-0.468, 0.146) - 0.421 * i))
                    for x in midpoints(0, 8.24 * k, 24)
                ]
                for (x, y), (a, b) in pairwise(points):
                    self.face(
                        [
                            (xx, 0.071 + 0.012 * i, zz)
                            for xx, zz in [(x, z - k * 1.62), (a, z - k * 1.62), (a, b), (x, y)]
                        ],
                        color,
                    )

            def line(a, b, w, c, depth):
                self.bar((k * a[0], z + k * a[1]), (k * b[0], z + k * b[1]), depth, w * k, c)

            line((-3.78, 0.112), (-1.12, 0.338), 0.051, CREAM, 0.118)
            line((-3.78, 0.299), (-1.12, 0.427), 0.043, CREAM, 0.118)
            for x in (-0.27, 0.155):
                self.disk(x * k, 0.122, z + 0.734 * k, 0.283 * k, NAVY, n=12)
            line((-0.145, 0.635), (0.12, 0.826), 0.08, "b6eaff", 0.129)
            line((-1.29, 0.346), (0.99, 0.673), 0.29, GOLD, 0.148)
            line((-0.976, 0.735), (-1.29, 0.316), 0.182, GOLD, 0.15)
            line((-0.46, 0.049), (0.218, 0.51), 0.244, GOLD, 0.151)
            line((0.977, 0.509), (0.917, 0.853), 0.097, INK, 0.153)
            line((1.187, 0.202), (1.031, 1.23), 0.057, INK, 0.164)
            self.disk(1.106 * k, 0.173, z + 0.692 * k, k * 0.101, RED, n=12)
            self.text("G M U", 0, 0.165, z - 1.063 * k, 2.46 * k, 0.564 * k, CREAM)


def build(directory):
    # Use the Sunday civic packer for stable indexing and exact collision copies.
    # Stage first, so a failed bounds check leaves the existing assets intact.
    with TemporaryDirectory(dir=directory) as tmp:
        staged = []
        for name in ("kgmu_terminal", "kgmu_hangar", "kgmu_hangar_large"):
            target = directory / (name + ".glb")
            scratch = Path(tmp) / target.name
            scratch.write_bytes(target.read_bytes())
            site = Airfield()
            if name == "kgmu_terminal":
                site.terminal()
            else:
                site.hangar(name.endswith("_large"))
            export(scratch, site)
            # Keep the GLB chunk sizes and padding intact when crediting the site.
            tag = b"Sunday Rides / Heritage Green"
            contents = scratch.read_bytes()
            assert contents.count(tag) == 1
            payload = contents.replace(tag, b"Sunday Rides / Downtown Field", 1)
            assert len(payload) == scratch.stat().st_size
            if payload != target.read_bytes():
                dest = Path(tmp) / ("new-" + target.name)
                dest.write_bytes(payload)
                dest.chmod(0o644)
                staged.append((dest, target))
        for dest, target in staged:
            dest.replace(target)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", nargs="?", type=Path, default=LANDMARKS)
    build(parser.parse_args().directory.resolve())
