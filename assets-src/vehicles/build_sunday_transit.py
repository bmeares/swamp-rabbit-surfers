"""Rebuild only the Greenlink bus and Greenville trolley in a destination directory.

python3 assets-src/vehicles/build_sunday_transit.py --out game/assets/v2/vehicles
Requires NumPy, Pillow and the bundled game fonts. This file and transit_livery.py
define the Sunday Rides meshes and UVs. The older Blender exporters and
revise_bus_glow.py target different layouts and will overwrite these assets.
Both trolley distances use trolley_coach_* so stops can keep their trolley_* atlas.
After import, tools/check_sunday_transit.gd exercises the gameplay controllers.
"""

import argparse
import itertools
from math import cos, pi, sin, sqrt, tau
from pathlib import Path

import numpy as np
from transit_livery import Atlas
from transit_mesh import GLB, ZERO, Mesh, X, Y, Z, godot


class Coach(Mesh):
    def __init__(self, atlas, trolley=False, far=False):
        super().__init__(atlas, far)
        self.trolley = trolley
        self.half = 1.25 if trolley else 1.275
        self.front = 4.30 if trolley else 6.0
        self.back = -4.20 if trolley else -6.0
        self.radius = 0.50 if trolley else 0.48
        self.track = 1.075 if trolley else 1.11
        self.axles = (2.717, -2.55) if trolley else (3.85, -3.55)
        self.arch = 0.557 if trolley else 0.562
        self.trim = 0.046 if trolley else 0.036
        self.bottom = 0.43 if trolley else 0.36
        self.belt = 1.48 if trolley else 1.39
        self.floor = 0.73 if trolley else 0.44
        self.lo = self.back + 0.21
        self.hi = self.front - 0.21
        self.doors = [(3.35, 4.20)] if trolley else [(4.49, 5.67), (-1.08, 0.15)]
        self.pivots = {"chassis": ZERO}
        self.markers = {}
        self.chassis = "trolley_body" if trolley else "chassis"
        self.part = self.chassis
        self.pivots[self.chassis] = ZERO

    def wheel(self, sign, front):
        """Tires and dish rims share a single exact rotation axis. Nothing passes across the arch."""
        hub = np.array((sign * self.track, self.axles[0 if front else 1], self.radius))
        if self.trolley:
            self.part = "wheel_" + ("f" if front else "r") + ("r" if sign > 0 else "l")
        else:
            self.part = "wheel_" + ("front_" if front else "rear_") + ("R" if sign > 0 else "L")
        self.pivots[self.part] = hub
        axis = X * sign
        r = self.radius
        if self.far:
            self.spin(
                hub,
                axis,
                [(-0.14, 0), (-0.14, r), (0.138, r), (0.15, 0.31), (0.15, 0)],
                ["tread", "tread", "tire", "alloy"],
            )
            self.spin(hub, axis, [(0.15, 0.14), (0.18, 0.12), (0.18, 0)], ["navy", "brass"])
        else:
            # Two rolled shoulders, a small raised sidewall rib, separate rim lip and dished web.
            self.spin(
                hub,
                axis,
                [
                    (-0.132, 0),
                    (-0.132, r - 0.063),
                    (-0.115, r - 0.02),
                    (-0.084, r),
                    (0.083, r),
                    (0.117, r - 0.016),
                    (0.137, r - 0.054),
                    (0.14, r - 0.083),
                    (0.142, r - 0.095),
                    (0.14, r - 0.102),
                    (0.134, 0.313),
                    (0.145, 0.302),
                    (0.153, 0.275),
                    (0.119, 0.252),
                    (0.112, 0.158),
                    (0.149, 0.132),
                    (0.149, 0),
                ],
                [
                    "liner",
                    "tire",
                    "tread",
                    "tread",
                    "tread",
                    "tire",
                    "tire",
                    "carbon",
                    "tire",
                    "tire",
                    "steel",
                    "rim",
                    "alloy",
                    "steel" if front else "carbon",
                    "alloy",
                    "steel",
                ],
                36,
            )
            self.spin(
                hub,
                axis,
                [(0.15, 0.104), (0.174, 0.094), (0.184, 0.067), (0.184, 0)],
                ["navy" if self.trolley else "pine", "brass" if self.trolley else "rim", "alloy"],
                20,
            )
            for i in range(8):
                a = tau * i / 8
                at = hub + (Y * cos(a) + Z * sin(a)) * 0.204
                self.spin(at, axis, [(0.117, 0.036), (0.123, 0.031), (0.123, 0)], ["alloy", "liner"], 8)
                at = hub + (Y * cos(a + pi / 8) + Z * sin(a + pi / 8)) * 0.118
                self.spin(
                    at,
                    axis,
                    [(0.147, 0.015), (0.166, 0.014), (0.166, 0)],
                    ["steel", "gold" if self.trolley else "rim"],
                    6,
                )
        self.part = self.chassis

    def arch_lip(self, sign, y):
        r = self.arch
        ax = sign * X
        cuts = 8 if self.far else 24

        def arc(radius, offset):
            center = ax * (self.half + offset) + y * Y + self.radius * Z
            path = [
                center + radius * (Y * cos(a * pi / cuts) + Z * sin(a * pi / cuts)) for a in range(cuts + 1)
            ]
            return [
                path[0] + Z * (self.bottom - self.radius),
                *path,
                path[-1] + Z * (self.bottom - self.radius),
            ]

        layers = [
            (r, -0.052),
            (r, 0.019),
            (r + 0.012, 0.03),
            (r + self.trim, 0.029),
            (r + self.trim + 0.01, -0.002),
        ]
        colors = ["liner", "bronze", "gold", "brass"] if self.trolley else ["liner", "seal", "carbon", "seal"]
        if self.far:
            layers, colors = [(r, 0.015), (r + self.trim, 0.015)], ["cream"]
        for a, b, color in zip(layers, layers[1:], colors):
            strip1, strip2 = arc(*a), arc(*b)
            if sign > 0:
                strip1, strip2 = strip2, strip1
            self.join(strip1, strip2, color, loop=False)

    def lower_side(self, sign, a, b):
        """Single continuous mapped side skin and return, with semicircular arch cutouts."""
        ax = X * sign

        def p(y, z, depth=0):
            return ax * (self.half + depth) + y * Y + z * Z

        steps = 8 if self.far else 24
        r = self.arch
        line = [(a, self.bottom)]
        for y in sorted(self.axles):
            if a < y < b:
                assert a <= y - r and y + r <= b
                line.append((y - r, self.bottom))
                line.extend(
                    (y - r * cos(pi * j / steps), self.radius + r * sin(pi * j / steps))
                    for j in range(steps + 1)
                )
                line.append((y + r, self.bottom))
                self.arch_lip(sign, y)
        line.append((b, self.bottom))
        for (l, z0), (h, z1) in itertools.pairwise(line):
            if h - l < 1e-6:
                continue
            path = [(l, z0), (h, z1), (h, self.belt), (l, self.belt)][::sign]
            side = [p(y, z) for y, z in path]
            if self.trolley:
                self.face(side, "navy")
            else:
                self.face(
                    side,
                    "side",
                    [ax] * 4,
                    [
                        ((y - self.lo) / (self.hi - self.lo), (z - self.bottom) / (self.belt - self.bottom))
                        for y, z in path
                    ],
                )
            if not self.far:
                self.face([pt - ax * 0.056 for pt in side[::-1]], "cherry" if self.trolley else "chalk")
        # Close the two jambs, lower return and belt reveal.
        self.join(
            [p(y, z) for y, z in line][::sign], [p(y, z, -0.056) for y, z in line][::sign], "liner", loop=False
        )
        for y, s in ((a, sign), (b, -sign)):
            self.face(
                [p(y, self.bottom), p(y, self.bottom, -0.056), p(y, self.belt, -0.056), p(y, self.belt)][::s],
                "navy" if self.trolley else "pine",
            )
        self.box(
            p((a + b) / 2, self.belt, -0.015),
            (0.128, b - a, 0.101),
            "cream" if self.trolley else "seal",
            0.025,
            axis=X,
        )
        if self.trolley:
            self.box(p((a + b) / 2, self.belt - 0.077, 0.014), (0.044, b - a, 0.028), "brass")
        if not self.far:
            # Rails terminate at each opening. No horizontal rail crosses a hub.
            for l, h in self.intervals(a, b, [(y - r - 0.06, y + r + 0.06) for y in self.axles]):
                if h - l > 0.20:
                    self.box(
                        p((l + h) / 2, self.bottom + 0.065, 0.008),
                        (0.042, h - l, 0.082),
                        "blue" if self.trolley else "pine",
                        0.018,
                        axis=X,
                    )
                    self.box(
                        p((l + h) / 2, self.bottom + 0.107, 0.022),
                        (0.012, h - l - 0.02, 0.012),
                        "brass" if self.trolley else "alloy",
                    )

    @staticmethod
    def intervals(a, b, gaps):
        for l, h in sorted(gaps):
            if l > a:
                yield a, min(l, b)
            a = max(h, a)
            if a >= b:
                return
        if b > a:
            yield a, b

    def underframe(self):
        """The low deck fits between the wheels. Wing floors stop at the enclosed wells."""
        f = self.floor
        center = (self.front + self.back) / 2
        length = self.front - self.back
        wheel_limit = 0.65 if not self.trolley else 0.835
        self.box((0, center, f - 0.091), (wheel_limit * 2, length - 0.18, 0.18), "floor")
        self.box((0, center, 0.308), (1.16, length - 0.39, 0.116), "liner", 0.09)
        if self.far:
            # Mass behind the open bays keeps the same dark lower silhouette.
            for s in (-1, 1):
                self.box((s * 1.144, -0.367, 1.408), (0.088, 7.204, 0.566), "cherry")
                self.box((s * 0.937, -0.367, 1.206), (0.439, 7.204, 0.112), "quilt")
            return
        for s in [-1, 1]:
            edge = self.half - 0.055
            for l, h in self.intervals(
                self.back + 0.1, self.front - 0.1, [(y - 0.594, y + 0.594) for y in self.axles]
            ):
                if self.trolley and s > 0:
                    h = min(h, self.doors[0][0])
                if h <= l:
                    continue
                self.box(
                    (s * (wheel_limit + edge) / 2, (l + h) / 2, f - 0.068),
                    (edge - wheel_limit, h - l, 0.136),
                    "floor",
                )
            for y in self.axles:
                # Rounded vault, inset beyond the tire envelope even at maximum steering.
                top = self.radius + self.arch + 0.04
                self.box(
                    (s * (wheel_limit + 0.021), y, (top + f) / 2),
                    (0.041, 1.185, top - f),
                    "cherry" if self.trolley else "carbon",
                    0.12,
                    axis=X,
                )
                self.box(
                    (s * (wheel_limit + edge) / 2, y, top - 0.018),
                    (edge - wheel_limit, 1.188, 0.036),
                    "cherry" if self.trolley else "carbon",
                    0.016,
                )
                for d in [-1, 1]:
                    self.box(
                        (s * (wheel_limit + edge) / 2, y + d * 0.573, (top + f) / 2),
                        (edge - wheel_limit, 0.04, top - f),
                        "cherry" if self.trolley else "carbon",
                    )
            markers = [self.lo + 0.20, self.hi - 0.16 if s < 0 else self.doors[0][0] - 0.13]
            if not self.trolley:
                markers = [self.lo + 0.088, self.hi - 0.16 if s < 0 else 3.696]
            for y in markers:
                self.box((s * (self.half + 0.017), y, 1.216), (0.043, 0.148, 0.076), "seal", 0.032, axis=X)
                self.box(
                    (s * (self.half + 0.044), y, 1.216),
                    (0.023, 0.134, 0.052),
                    "tail" if y < 0 else "amber",
                    0.025,
                    axis=X,
                )
        for y in self.axles:
            # The spindle is the sole intentional intersection at the wheel centre.
            self.rod(
                (-self.track + 0.098, y, self.radius), (self.track - 0.098, y, self.radius), 0.066, "liner"
            )
        for x in (-0.31, 0.31):
            self.box((x, center, f + 0.002), (0.023, length - 0.30, 0.005), "sand" if self.trolley else "steel")

    def corner(self, s, end, bottom, top, ink, r=0.21):
        """Quarter-round end return tangent to side and front skins."""
        center = X * s * (self.half - r) + Y * ((self.front if end > 0 else self.back) - end * r)
        dirs = [X * s * cos(t) + Y * end * sin(t) for t in np.linspace(0, pi / 2, 4 if self.far else 8)]
        if s * end < 0:
            dirs.reverse()

        def section(radius, z):
            return [center + v * radius + Z * z for v in dirs]

        if ink == "side":
            u = 1 if end > 0 else 0
            lower, upper = section(r, bottom), section(r, top)
            for i in range(len(dirs) - 1):
                self.face(
                    [lower[i], lower[i + 1], upper[i + 1], upper[i]],
                    ink,
                    [dirs[i], dirs[i + 1], dirs[i + 1], dirs[i]],
                    [(u, 0), (u, 0), (u, 1), (u, 1)],
                )
            ink = "chalk"
        else:
            self.join(section(r, bottom), section(r, top), ink, dirs, dirs, False)
        if not self.far:
            inner = [-d for d in dirs]
            self.join(section(r - 0.057, top), section(r - 0.057, bottom), ink, inner, inner, False)
            self.join(section(r, top), section(r - 0.057, top), ink, loop=False)
            self.join(section(r - 0.057, bottom), section(r, bottom), ink, loop=False)

    def window(self, center, axis, w, h, r=0.09, trim=0.046, ink="seal", glass="glass"):
        self.ring(center, axis, w, h, r, trim, 0.069, ink, 3)
        self.glass = True
        self.panel(center, axis, w - trim * 1.96, h - trim * 1.96, glass, r - trim, 3)
        self.glass = False

    def door(self, i):
        a, b = self.doors[i]
        self.part = "door_rear" if i else "door_front"
        x = self.half
        hinge = np.array((x + 0.046, b - 0.012, self.floor))
        self.pivots[self.part] = hinge
        y = (a + b) / 2
        w = b - a - 0.029
        bottom = 0.366 if self.trolley else 0.456
        top = 2.411 if self.trolley else 2.574
        mid = 1.48 if self.trolley else 1.13
        if self.trolley:
            self.box((x, y, (bottom + mid) / 2), (0.073, w, mid - bottom), "navy", 0.037, 0.01, X)
            self.window((x, y, (top + mid) / 2), X, w, top - mid, 0.116, 0.07, "red")
            self.box((x + 0.026, y, mid), (0.05, w, 0.066), "cream", 0.022, axis=X)
            self.panel((x + 0.039, y, 0.933), X, 0.481, 0.481, "badge", 0.239)
        else:
            # One leaf per rig hinge, two tall glass lights and a cushioned bottom rail.
            for side in [-1, 1]:
                yc = y + side * w * 0.25
                self.window(
                    (x, yc, (top + bottom) / 2), X, w * 0.5, top - bottom, 0.086, 0.06, "seal", "sideglass"
                )
                self.box((x, yc, mid), (0.072, w * 0.5 - 0.093, 0.071), "seal")
                if not self.far:
                    self.pipe(
                        [
                            (x - 0.028, yc - 0.09, 1.0),
                            (x - 0.10, yc - 0.09, 1.06),
                            (x - 0.10, yc - 0.09, 1.75),
                            (x - 0.028, yc - 0.09, 1.81),
                        ],
                        0.017,
                        "brass",
                    )
            self.box((x, y, bottom + 0.041), (0.08, w, 0.08), "seal", 0.022, axis=X)
        if not self.far:
            for z in [bottom + 0.18, top - 0.26]:
                self.rod(
                    (hinge[0], hinge[1], z),
                    (hinge[0], hinge[1], z + 0.13),
                    0.032,
                    "brass" if self.trolley else "steel",
                )
        self.part = self.chassis
        if not i:
            self.markers["board_point"] = (x + 0.61, y, 0.0)
        if self.far:
            return
        if self.trolley:
            # Recess the step cassette below the deck. A boxed riser connects each tread.
            for j in range(2):
                self.box((1.13 - j * 0.2, y, 0.317 + j * 0.191), (0.2, w + 0.018, 0.071), "cherry", 0.016)
                self.box((1.206 - j * 0.2, y, 0.355 + j * 0.191), (0.034, w, 0.012), "gold")
                self.box((1.018 - j * 0.2, y, 0.41 + j * 0.191), (0.025, w, 0.19), "cherry")
                self.box((1.032 - j * 0.2, y, 0.421 + j * 0.191), (0.009, 0.142, 0.038), "milk")
            self.box((0.822, y, 0.725), (0.032, w, 0.017), "brass")
        else:
            self.box((x - 0.026, y, 0.399), (0.108, w + 0.016, 0.081), "carbon", 0.012)
            self.box((x - 0.086, y, 0.445), (0.126, w, 0.009), "brass")
            self.box((x - 0.363, y, 0.444), (0.405, w - 0.13, 0.008), "mat", 0.027)
            self.box((x - 0.159, y, 0.45), (0.017, w - 0.13, 0.005), "steel")
        # Hinge hardware is fixed to the leading jamb, not floating in space.
        for z in [bottom + 0.24, top - 0.20]:
            self.box((x + 0.019, b + 0.022, z), (0.086, 0.045, 0.05), "bronze" if self.trolley else "carbon")

    def cab(self):
        if self.far:
            return
        x, y, z = self.markers["driver" if self.trolley else "driver_seat"]
        f = self.floor
        panel = "cherry" if self.trolley else "carbon"
        front = self.front
        self.box((x, y, (f + z) / 2 - 0.05), (0.34, 0.36, z - f - 0.1), panel, 0.052)
        self.box((x, y, z - 0.059), (0.56, 0.5, 0.118), "tread", 0.075, 0.025)
        self.box((x, y - 0.223, z + 0.331), (0.53, 0.105, 0.72), "tread", 0.083, axis=Y)
        self.box((x, y - 0.158, z + 0.37), (0.423, 0.036, 0.535), "carbon", 0.058, axis=Y)
        self.box((x, front - 0.25, 1.235), (0.97, 0.38, 0.253), panel, 0.09, 0.03)
        self.box((x, front - 0.24, 1.38), (0.54, 0.24, 0.14), "seal", 0.062, axis=Y)
        for j in range(3):
            self.spin(
                (x + j * 0.146 - 0.146, front - 0.368, 1.393),
                -Y,
                [(0, 0.056), (0.012, 0.05), (0.012, 0)],
                ["alloy", "milk"],
                12,
            )
        # Steering column, angled handwheel and three spokes.
        center = np.array((x, front - (0.43 if self.trolley else 0.58), 1.535))
        self.rod((x, front - 0.25, 1.21), center, 0.043, "seal")
        spokes = [
            center + 0.19 * (X * cos(a) + (0.75 * Y + 0.6614 * Z) * sin(a)) for a in np.linspace(0, tau, 25)
        ]
        self.pipe(spokes, 0.017, "tread")
        for k in (2, 10, 18):
            self.rod(center, spokes[k], 0.014, "steel")
        if not self.trolley:
            self.box((0.17, 5.26, 0.88), (0.27, 0.32, 0.87), "seal", 0.042, 0.019)
            self.box((0.17, 5.26, 1.37), (0.34, 0.37, 0.18), "steel", 0.042, 0.019)
            self.box((0.17, 5.24, 1.472), (0.231, 0.197, 0.025), "ink", 0.02)
            self.box((0.17, 5.24, 1.49), (0.134, 0.052, 0.012), "lagoon")
            self.pipe(
                [
                    (0.01, 4.31, f),
                    (0.01, 4.31, 1.11),
                    (0.09, 4.35, 1.19),
                    (0.14, 4.81, 1.19),
                    (0.14, 4.88, 1.11),
                    (0.14, 4.88, f),
                ],
                0.022,
                "brass",
            )

    def cabin(self):
        self.markers["driver" if self.trolley else "driver_seat"] = (
            (-0.62, 3.59, 1.31) if self.trolley else (-0.70, 4.8, 1.18)
        )
        self.cab()
        f = self.floor
        if self.trolley:
            for i, y in enumerate((-2.52, -0.36, 1.8)):
                for j, s in enumerate([1, -1]):
                    self.markers["seat_" + str(i * 2 + j + 1)] = (s * 0.92, y, 1.28)
        if self.far:
            return
        if self.trolley:
            # Longitudinal slatted benches with a fold-up section beside the priority bay.
            for s in [-1, 1]:
                runs = (
                    [(-3.9, -1.05), (-0.97, 0.28), (1.36, 3.181)]
                    if s > 0
                    else [(-3.9, -1.05), (-0.97, 1.1), (1.17, 3.122)]
                )
                for a, b in runs:
                    y, w = (a + b) / 2, b - a
                    for d in (a + 0.14, b - 0.14):
                        self.box((s * 0.789, d, 0.94), (0.085, 0.082, 0.414), "cherry")
                        self.box((s * 0.94, d, 1.11), (0.466, 0.082, 0.075), "cherry")
                        self.box((s * 1.15, d, 1.422), (0.055, 0.064, 0.55), "cherry")
                    for j in range(4):
                        self.box(
                            (s * (0.755 + j * 0.12), y, 1.18),
                            (0.114, w, 0.058),
                            "honey" if j % 2 else "oak",
                            0.012,
                        )
                    for j in range(4):
                        self.box(
                            (s * 1.106, y, 1.295 + 0.117 * j),
                            (0.05, w, 0.107),
                            "honey" if j % 2 else "oak",
                            0.014,
                            axis=X,
                        )
                    self.box(
                        (s * 0.931, y, 1.24),
                        (0.445, w - 0.054, 0.074),
                        "priority" if s > 0 and a > 1 else "quilt",
                        0.066,
                    )
                    for d in (a + 0.038, b - 0.038):
                        self.pipe(
                            [
                                (s * 0.745, d, 1.19),
                                (s * 0.745, d, 1.37),
                                (s * 0.794, d, 1.422),
                                (s * 1.1, d, 1.422),
                            ],
                            0.019,
                            "brass",
                        )
            self.box((1.134, 0.81, 1.23), (0.095, 0.92, 0.425), "priority", 0.055, axis=X)
            self.panel((1.08, 0.81, 1.23), -X, 0.23, 0.23, "access", 0.02)
            self.pipe(
                [
                    (0.595, 3.286, f),
                    (0.595, 3.286, 1.41),
                    (0.661, 3.286, 1.47),
                    (1.082, 3.286, 1.47),
                    (1.154, 3.286, 1.41),
                    (1.154, 3.286, 1.12),
                ],
                0.022,
                "brass",
            )
            for x in [-0.66, 0.66]:
                self.rod((x, -3.99, 2.39), (x, 3.29, 2.39), 0.021, "brass")
                for y in [-3.13, -1.03, 1.07, 3.17]:
                    self.rod((x, y, 2.392), (x, y, 2.73), 0.015, "bronze")
                for y in [-2.55, -0.45, 1.65]:
                    self.pipe(
                        [
                            (x, y - 0.044, 2.39),
                            (x, y - 0.101, 2.19),
                            (x, y - 0.08, 2.164),
                            (x, y + 0.08, 2.164),
                            (x, y + 0.101, 2.19),
                            (x, y + 0.044, 2.39),
                        ],
                        0.015,
                        "cherry",
                    )
            for y in [-3, -1, 1, 3]:
                self.spin(
                    (0, y, 2.73),
                    -Z,
                    [(0, 0.157), (0.052, 0.146), (0.064, 0.132), (0.116, 0.091), (0.116, 0)],
                    ["bronze", "brass", "bulb", "lit"],
                    16,
                )
        else:
            # Forward-facing rear seats, raised clear of the wheel vaults.
            for s in [-1, 1]:
                for y in [-5.18, -4.31, -3.46, -2.59, -1.72] + ([0.02, 0.88] if s < 0 else []):
                    x = s * 0.811
                    z = 1.24 if y < -2.0 else 0.962
                    foot = 1.083 if abs(y - self.axles[1]) < 0.6 else f
                    self.box((s * 0.784, y, (foot + z - 0.095) / 2), (0.237, 0.271, z - 0.095 - foot), "carbon")
                    self.box((x, y, z - 0.046), (0.688, 0.475, 0.105), "vinyl", 0.062)
                    self.box((x, y - 0.22, z + 0.316), (0.68, 0.104, 0.674), "vinyl", 0.079, axis=Y)
                    self.box((x, y - 0.165, z + 0.337), (0.548, 0.023, 0.424), "piping", 0.043, axis=Y)
                    self.pipe(
                        [
                            (x - 0.146, y - 0.229, z + 0.62),
                            (x - 0.146, y - 0.229, z + 0.719),
                            (x + 0.146, y - 0.229, z + 0.719),
                            (x + 0.146, y - 0.229, z + 0.62),
                        ],
                        0.018,
                        "alloy",
                    )
                # Side-facing priority pair. Right-side jump seat is stowed for mobility aids.
                for y in [0.68, 1.3] if s > 0 else [1.84, 2.5]:
                    self.box((s * 0.906, y, 0.919), (0.465, 0.593, 0.11), "priority", 0.054)
                    self.box((s * 1.117, y, 1.236), (0.091, 0.591, 0.56), "priority", 0.046, axis=X)
                    self.box((s * 0.93, y, 0.655), (0.27, 0.114, 0.427), "steel")
                if s > 0:
                    self.box((1.12, 2.44, 1.149), (0.105, 1.36, 0.524), "priority", 0.06, axis=X)
                    self.panel((1.062, 2.44, 1.15), -X, 0.336, 0.336, "access", 0.043)
                    for y in (1.858, 3.022):
                        self.box((1.038, y, 0.5), (0.244, 0.115, 0.112), "carbon")
                    self.box((0.725, 2.44, 0.444), (0.832, 1.474, 0.006), "mat", 0.052)
                for y in [-5.69, -3.04, -1.264, 0.268, 3.208, 4.40]:
                    self.rod((s * 0.532, y, f), (s * 0.532, y, 2.66), 0.02, "brass")
                self.rod((s * 0.532, -5.7, 2.404), (s * 0.532, 4.41, 2.404), 0.022, "brass")
                for y in [-4.71, -3.84, -2.43, -1.621, 0.78, 1.52, 2.26, 2.97]:
                    self.pipe(
                        [
                            (s * 0.532, y, 2.405),
                            (s * 0.532, y - 0.124, 2.175),
                            (s * 0.532, y + 0.124, 2.175),
                            (s * 0.532, y, 2.405),
                        ],
                        0.014,
                        "pine",
                        6,
                    )
                for y in [-4, -1, 2, 4]:
                    self.box((s * 0.735, y, 2.621), (0.16, 1.69, 0.066), "sand", 0.067)
                    self.box((s * 0.735, y, 2.582), (0.118, 1.57, 0.02), "bulb", 0.042)
                    self.markers["interior_light_" + str(y)] = (0, y, 2.597)
            self.box((0, -5.69, 0.733), (2.29, 0.37, 0.584), "carbon", 0.048)

    def mirrors(self):
        for s in (-1, 1):
            # The support runs above the swept door and the housing ahead of the hinge.
            y = self.front - 0.057
            x = s * (1.444 if self.trolley else 1.48)
            z = 2.12 if self.trolley else 2.22
            self.pipe(
                [
                    (s * 1.13, y - 0.19, z + 0.455),
                    (s * 1.323, y - 0.19, z + 0.455),
                    (x, y, z + 0.339),
                    (x, y, z + 0.094),
                ],
                0.029,
                "bronze" if self.trolley else "seal",
            )
            self.box((x, y, z), (0.208, 0.096, 0.408), "bronze" if self.trolley else "seal", 0.06, axis=Y)
            if not self.far:
                self.box((x, y - 0.05, z), (0.166, 0.022, 0.345), "mirror", 0.043, axis=Y)
                self.box(
                    (x, y + 0.05, z + 0.066),
                    (0.148, 0.012, 0.034),
                    "brass" if self.trolley else "amber",
                    0.012,
                    axis=Y,
                )

    def end_lamp(self, s, front):
        """Turned stepped lamp bezels, with separate lens and mounting plinth."""
        end = 1 if front else -1
        y = self.front if front else self.back
        x = s * (0.865 if self.trolley else 0.934)
        z = 0.961 if front else 0.989
        tag = "headlight_" if front else "taillight_"
        tag += ("l" if s < 0 else "r") if self.trolley else str(s)
        n = end * Y
        if self.trolley:
            r = 0.162 if front else 0.113
            self.spin(
                (x, y - 0.022 * end, z),
                n,
                [
                    (0, r * 0.74),
                    (0.052, r),
                    (0.108, r),
                    (0.13, r * 0.898),
                    (0.134, r * 0.763),
                    (0.169, r * 0.592),
                    (0.169, 0),
                ],
                ["bronze", "brass", "gold", "bronze", "lit" if front else "tail", "lit" if front else "tail"],
                20,
            )
            self.spin(
                (x, y, z + 0.277),
                n,
                [(0, 0.077), (0.041, 0.066), (0.061, 0.053), (0.061, 0)],
                ["brass", "amber", "amber"],
                12,
            )
            self.markers[tag] = (x, y + end * 0.147, z)
        else:
            self.box((x, y, z), (0.412, 0.094, 0.392 if front else 0.594), "seal", 0.105, 0.018, Y)
            if front:
                self.box((x, y + 0.046, z + 0.107), (0.267, 0.024, 0.047), "amber", 0.022, axis=Y)
                for dx in [-0.087, 0.087]:
                    self.spin(
                        (x + dx, y + 0.046, z - 0.032),
                        n,
                        [(0, 0.086), (0.025, 0.08), (0.029, 0.071), (0.049, 0.056), (0.049, 0)],
                        ["steel", "rim", "lit", "lit"],
                        16,
                    )
            else:
                for i, ink in enumerate(["tail", "lit", "amber"]):
                    self.spin(
                        (x, y - 0.046, z + 0.175 * (i - 1)),
                        n,
                        [(0, 0.085), (0.016, 0.077), (0.038, 0.064), (0.038, 0)],
                        ["steel", ink, ink],
                        16,
                    )
            self.markers[tag] = (x, y + end * 0.095, z)

    def ends(self):
        for end in [-1, 1]:
            front = end > 0
            y = self.front if front else self.back
            n = Y * end

            def at(x, z, d=0, y=y, end=end):
                return (x, y + end * d, z)

            t = self.trolley
            color = "navy" if t else "ivory"
            lateral = self.half - 0.21
            for s in [-1, 1]:
                r = 0.064 if t and front and s > 0 else 0.21
                self.corner(s, end, self.bottom, self.belt, "navy" if t else "side", r)
                self.corner(s, end, self.belt, 2.721 if t else 2.75, "red" if t else "seal", r)
                self.end_lamp(s, front)
            ext = 0.146 if t and front else 0
            if ext:
                self.box(at(lateral + ext / 2, 2.079, -0.034), (ext, 0.068, 1.199), "red")
                self.box((1.22, 4.218, 0.962), (0.056, 0.042, 1.059), "navy")
            if t:
                self.box(
                    at(ext / 2, (self.bottom + self.belt) * 0.5, -0.044),
                    (lateral * 2 + ext, 0.088, self.belt - self.bottom),
                    color,
                )
            else:
                u = 1 if front else 0
                self.box(
                    at(0, (self.bottom + self.belt) / 2, -0.046),
                    (lateral * 2, 0.083, self.belt - self.bottom),
                    "chalk",
                )
                self.face(
                    [
                        at(end * lateral, self.bottom),
                        at(-end * lateral, self.bottom),
                        at(-end * lateral, self.belt),
                        at(end * lateral, self.belt),
                    ],
                    "side",
                    [n] * 4,
                    [(u, 0), (u, 0), (u, 1), (u, 1)],
                )
            self.box(
                at(0, self.belt, -0.014),
                (self.half * 2 - 0.128, 0.101, 0.096),
                "cream" if t else "seal",
                0.046,
                axis=Z,
            )
            self.box(
                at(0, 0.482, 0.064),
                (self.half * 2 + 0.015, 0.248, 0.221),
                "navy" if t else "seal",
                0.114,
                0.038,
                Z,
                4,
            )
            self.box(
                at(0, 0.493, 0.186),
                (self.half * 2 - 0.116, 0.036, 0.089),
                "brass" if t else "steel",
                0.038,
                axis=Y,
            )
            if not self.far:
                for x in [-0.896, 0.896]:
                    self.box(
                        at(x, 0.481, 0.192), (0.136, 0.062, 0.18), "bronze" if t else "carbon", 0.035, axis=Y
                    )
            if t:
                self.box(at(0, 0.784, 0.036), (1.09, 0.095, 0.286), "brass", 0.064, 0.012, Y)
                self.panel(at(0, 0.784, 0.087), n, 1.02, 0.213, "grille", 0.038)
                self.spin(
                    at(0, 1.146, 0.0),
                    n,
                    [(0, 0.205), (0.044, 0.22), (0.069, 0.205), (0.069, 0)],
                    ["bronze", "brass", "navy"],
                    24,
                )
                self.panel(at(0, 1.146, 0.071), n, 0.406, 0.406, "badge", 0.202, 6)
                for s in [-1, 1]:
                    self.box(at(s * 0.484, 1.154, 0.013), (0.47, 0.026, 0.025), "brass")
                    self.box(at(s * 0.43, 1.095, 0.013), (0.351, 0.026, 0.016), "brass")
            elif front:
                self.panel(at(0, 1.158, 0.008), n, 1.202, 0.312, "logo")
                self.box(at(0, 0.792, 0.018), (1.392, 0.046, 0.249), "pine", 0.063, axis=Y)
                self.panel(at(0, 0.794, 0.043), n, 1.248, 0.189, "grille", 0.04)
            else:
                self.box(at(0, 1.012, 0.027), (1.313, 0.068, 0.607), "pine", 0.062, axis=Y)
                self.panel(at(0, 1.012, 0.067), n, 1.22, 0.54, "grille", 0.037)
                if not self.far:
                    for z in np.linspace(0.787, 1.26, 9):
                        self.box(at(0, z, 0.077), (1.17, 0.037, 0.016), "steel")
            # A shaped black or red brow, with a flush destination insert.
            top = 2.373 if t else 2.585
            midpoint = (top + self.belt) / 2
            width = self.half - 0.21
            for s in [-1, 1]:
                self.window(
                    at(s * width / 2, midpoint, -0.016),
                    n,
                    width,
                    top - self.belt,
                    0.131 if t else 0.092,
                    0.057 if t else 0.038,
                    "red" if t else "seal",
                    "glass" if front or t else "sideglass",
                )
                if front and not self.far:
                    self.rod(at(s * 0.196, 1.431, 0.069), at(s * 0.592, 1.837, 0.073), 0.015, "seal")
                    self.rod(at(s * 0.499, 1.646, 0.076), at(s * 0.743, 2.125, 0.076), 0.018, "ink")
                    self.spin(
                        at(s * 0.196, 1.431, 0.017),
                        n,
                        [(0, 0.043), (0.068, 0.042), (0.068, 0)],
                        ["bronze" if t else "steel", "seal"],
                        10,
                    )
            self.box(
                at(0, top + 0.164, -0.021),
                (width * 2 + 0.035, 0.153, 0.334),
                "red" if t else "seal",
                0.068,
                0.024,
                Y,
            )
            self.box(
                at(0, top + 0.155, 0.062), (1.947, 0.088, 0.297), "brass" if t else "carbon", 0.075, 0.017, Y
            )
            self.panel(at(0, top + 0.155, 0.108), n, 1.88, 0.245, "board", 0.046)
        self.mirrors()

    def bus_sides(self):
        x = self.half
        for s in [-1, 1]:
            for a, b in self.intervals(self.lo, self.hi, self.doors if s == 1 else []):
                self.lower_side(s, a, b)
                bays = max(1, round((b - a) / 1.424))
                width = (b - a) / bays
                if b - a < 0.25:
                    self.box((s * (x - 0.027), (a + b) / 2, 1.99), (0.074, b - a, 1.211), "seal")
                else:
                    for i in range(bays):
                        y = a + (i + 0.5) * width
                        self.window(
                            (s * (x - 0.019), y, 1.9875), s * X, width, 1.195, 0.105, 0.044, "seal", "sideglass"
                        )
                        self.box((s * (x - 0.02), y, 2.301), (0.063, width - 0.078, 0.038), "seal")
                        self.box((s * (x - 0.012), y, 2.324), (0.035, width - 0.094, 0.009), "steel")
                if b - a > 0.4:
                    self.box((s * (x + 0.019), (a + b) / 2, 1.325), (0.019, b - a, 0.033), "lime")
            self.box((s * (x - 0.027), 0, 2.649), (0.085, self.hi - self.lo, 0.135), "seal")
            self.box((s * x, 0, 2.731), (0.044, self.hi - self.lo, 0.036), "green")
            # Place lettering on the light part of the sweep, leaving the wheel lip clear.
            self.panel((s * (x + 0.006), 1.724, 1.054), s * X, 2.278, 0.466, "logo")
            self.box((s * (x + 0.01), -4.943, 0.919), (0.032, 1.282, 0.576), "pine", 0.055, axis=X)
            self.panel((s * (x + 0.03), -4.943, 0.924), s * X, 1.195, 0.466, "grille", 0.043)
            self.panel((s * (x + 0.012), -2.112, 1.097), s * X, 0.415, 0.415, "badge", 0.205, 6)
            self.panel((s * (x + 0.012), 4.211, 1.17), s * X, 0.246, 0.246, "access", 0.032)
            if s == 1:
                self.box((x - 0.021, 3.788, 2.431), (0.097, 1.177, 0.246), "seal", 0.045, axis=X)
                self.panel((x + 0.03, 3.788, 2.432), X, 1.071, 0.187, "board", 0.02)
            else:
                self.box((-x - 0.016, 5.036, 0.868), (0.044, 1.01, 0.465), "ivory", 0.046, axis=X)
                self.panel((-x - 0.041, 5.036, 0.868), -X, 0.951, 0.35, "small", 0.031)
            for y in [-5.345, -1.812, 1.821, 5.345]:
                self.box((s * (x + 0.013), y, 2.868), (0.041, 0.159, 0.065), "amber", 0.03, axis=X)

    def bus_roof(self):
        self.box((0, 0, 2.844), (2.586, 12.044, 0.399), "ivory", 0.261, 0.118, Z, 5)
        self.box((0, -2.426, 3.061), (2.042, 5.316, 0.18), "chalk", 0.344, 0.072, Z, 5)
        self.box((0, -2.426, 3.183), (1.934, 5.134, 0.184), "ivory", 0.306, 0.081, Z, 5)
        for s in [-1, 1]:
            self.box((s * 0.959, -2.448, 3.163), (0.022, 3.987, 0.086), "steel", 0.04, axis=X)
            for j in range(13):
                self.box((s * 0.974, -4.22 + 0.146 * j, 3.175), (0.016, 0.069, 0.112), "carbon", 0.024, axis=X)
        for y in [-3.874, -2.57]:
            self.spin((0, y, 3.273), Z, [(0, 0.58), (0.031, 0.546), (0.031, 0)], ["alloy", "ink"], 28)
            for j in range(-6, 7):
                dx = sqrt(0.512**2 - (j * 0.078) ** 2)
                self.box((0, y + j * 0.078, 3.319), (dx * 2, 0.029, 0.033), "steel")
            self.spin((0, y, 3.333), Z, [(0, 0.124), (0.019, 0.12), (0.019, 0)], ["steel", "chalk"], 18)
        self.box((0, 2.646, 3.053), (1.166, 0.895, 0.083), "chalk", 0.128, 0.036)
        self.box((0, 2.646, 3.096), (0.983, 0.735, 0.059), "ivory", 0.092, 0.026)
        for end in [-1, 1]:
            for x in [-0.923, -0.196, 0, 0.196, 0.923]:
                self.box(
                    (x, end * 6.005, 2.942), (0.117, 0.04, 0.061), "amber" if end > 0 else "tail", 0.027, axis=Y
                )

    def rack(self):
        """Two tire cradles with hooked retaining arms on a common crossbar."""
        for s in [-1, 1]:
            self.pipe(
                [
                    (s * 0.558, 6.166, 0.49),
                    (s * 0.558, 6.291, 0.49),
                    (s * 0.558, 6.34, 0.594),
                    (s * 0.558, 6.577, 0.594),
                ],
                0.028,
                "seal",
            )
            self.spin(
                (s * 0.555, 6.243, 0.512), s * X, [(0, 0.061), (0.059, 0.061), (0.059, 0)], ["steel", "rim"], 10
            )
            for j in [-1, 1]:
                y = 6.433 + j * 0.114
                path = [
                    (s * 0.234, y, 0.638),
                    (s * 0.781, y, 0.638),
                    (s * 0.883, y, 0.754),
                    (s * 0.883, y + 0.078, 0.754),
                    (s * 0.781, y + 0.078, 0.638),
                    (s * 0.234, y + 0.078, 0.638),
                    (s * 0.234, y, 0.638),
                ]
                self.pipe(path, 0.016, "steel")
            self.pipe(
                [
                    (s * 0.694, 6.588, 0.647),
                    (s * 0.592, 6.588, 0.741),
                    (s * 0.166, 6.588, 0.74),
                    (s * 0.097, 6.588, 0.821),
                ],
                0.019,
                "carbon",
            )
            self.rod((s * 0.097, 6.589, 0.806), (s * 0.097, 6.589, 0.89), 0.026, "brass")
        self.rod((-0.72, 6.533, 0.589), (0.72, 6.533, 0.589), 0.025, "steel")

    def trolley_sides(self):
        for s in [-1, 1]:
            a = self.lo
            b = self.doors[0][0] if s == 1 else self.hi
            x = s * self.half
            self.lower_side(s, a, b)

            def at(y, z, offset=0, x=x, s=s):
                return (x + s * offset, y, z)

            self.box(at(0.104, 0.985, 0.007), (0.049, 3.923, 0.704), "blue", 0.119, axis=X)
            self.panel(at(0.104, 0.985, 0.035), s * X, 3.863, 0.65, "side", 0.087)
            self.panel(at(-3.559, 0.95, 0.01), s * X, 0.558, 0.558, "badge", 0.274, 6)
            self.panel(at(2.717, 1.258, 0.009), s * X, 0.227, 0.227, "access", 0.022)
            self.box(at(0.05, 2.575, -0.031), (0.115, 8.088, 0.312), "red")
            self.box(at(0.05, 2.458, 0.017), (0.037, 8.092, 0.025), "gold")
            self.box(at(0.05, 2.686, 0.023), (0.047, 8.124, 0.031), "cream")
            self.box(at(0.05, 2.568, 0.033), (0.037, 1.818, 0.234), "navy", 0.055, axis=X)
            self.panel(at(0.05, 2.568, 0.059), s * X, 1.749, 0.207, "small", 0.04)
            if s < 0:
                self.window(
                    at((self.hi + self.doors[0][0]) / 2, 1.979, -0.021),
                    -X,
                    self.hi - self.doors[0][0],
                    0.926,
                    0.116,
                    0.061,
                    "red",
                )
                self.box(at(3.75, 0.994, 0.018), (0.045, 0.549, 0.676), "blue", 0.056, axis=X)
                self.panel(at(3.75, 0.994, 0.045), -X, 0.442, 0.442, "badge", 0.218, 5)
            posts = np.linspace(a + 0.042, self.doors[0][0] - 0.082, 8)
            for y in posts:
                self.box(at(y, 1.993, -0.029), (0.126, 0.102, 0.972), "red", 0.02)
                if not self.far:
                    self.box(at(y, 1.998, 0.034), (0.013, 0.031, 0.78), "gold")
                    self.box(at(y, 1.578, -0.03), (0.15, 0.151, 0.11), "oxblood", 0.013)
                    self.box(at(y, 1.639, -0.03), (0.145, 0.144, 0.025), "brass")
                    self.box(at(y, 2.352, -0.03), (0.159, 0.176, 0.091), "oxblood")
            if self.far:
                self.box(
                    at((posts[0] + posts[-1]) / 2, 1.81, -0.025), (0.033, posts[-1] - posts[0], 0.037), "brass"
                )
            for l, h in itertools.pairwise(posts):
                yc, w = (l + h) / 2, h - l - 0.086
                # Curved spandrels under the eaves, open air below the canvas roll.
                for side in [-1, 1]:
                    arc = []
                    for j in range(3 if self.far else 7):
                        angle = j * pi * 0.5 / (2 if self.far else 6)
                        arc.append((yc + side * (w / 2 - 0.26 + 0.26 * cos(angle)), 2.153 + 0.236 * sin(angle)))
                    path = [*arc, (arc[-1][0], 2.432), (arc[0][0], 2.432)]
                    # Triangulate from the outer top corner so the hollow remains open.
                    for depth, normal in [(0.021, s), (-0.08, -s)]:
                        pts = [at(y, z, depth) for y, z in path]
                        for j in range(len(arc)):
                            self.face([pts[-1], pts[j], pts[j + 1]][:: (-normal * side)], "red")
                    outer = [at(y, z, 0.021) for y, z in arc]
                    inner = [at(y, z, -0.08) for y, z in arc]
                    self.join(outer[:: s * side], inner[:: s * side], "oxblood", loop=False)
                self.box(at(yc, 2.409, -0.028), (0.103, w - 0.505, 0.049), "red")
                if not self.far:
                    self.rod(at(l + 0.075, 2.282, -0.143), at(h - 0.075, 2.282, -0.143), 0.066, "cream", 10)
                    for offset in [-0.29, 0.29]:
                        self.rod(
                            at(yc + offset - 0.024, 2.282, -0.143),
                            at(yc + offset + 0.024, 2.282, -0.143),
                            0.071,
                            "cherry",
                        )
                        self.box(at(yc + offset, 2.374, -0.14), (0.038, 0.044, 0.081), "cherry")
                    for z in [1.698, 1.859]:
                        self.rod(at(l + 0.028, z, -0.038), at(h - 0.028, z, -0.038), 0.017, "brass")
            if s == 1:
                self.box(at(4.222, 1.971, -0.026), (0.082, 0.047, 0.987), "red")
                self.box(at(4.136, 2.573, -0.027), (0.091, 0.212, 0.308), "red")

    def trolley_roof(self):
        # Rolled, overhanging eaves and a domed clerestory cap.
        self.box((0, 0.09, 2.743), (2.698, 8.843, 0.103), "cream", 0.239, 0.032, Z, 5)
        self.box((0, 0.09, 2.822), (2.72, 8.905, 0.111), "oxblood", 0.269, 0.043, Z, 5)
        self.box((0, 0.09, 2.878), (2.649, 8.759, 0.127), "red", 0.32, 0.072, Z, 5)
        self.box((0, -0.036, 2.96), (1.53, 7.671, 0.092), "oxblood", 0.257, 0.039, Z, 4)
        self.box((0, -0.036, 3.069), (1.388, 7.553, 0.165), "clere", 0.156)
        self.box((0, -0.036, 3.147), (1.576, 7.798, 0.063), "cream", 0.268, 0.02)
        self.box((0, -0.036, 3.211), (1.574, 7.788, 0.106), "canopy", 0.273, 0.045)
        for s in [-1, 1]:
            for y in np.linspace(-3.61, 3.538, 15 if not self.far else 8):
                self.box((s * 0.693, y, 3.060), (0.055, 0.062, 0.131), "oxblood")
            if not self.far:
                for y in np.linspace(-3.75, 3.75, 9):
                    self.box((s * 0.998, y, 2.944), (0.447, 0.023, 0.019), "canopy", 0.009)
                self.box((s * 1.328, 0.04, 2.878), (0.011, 7.981, 0.019), "brass")
                for y in [-3.862, -2.016, 2.016, 3.862]:
                    self.box((s * 1.363, y, 2.826), (0.054, 0.116, 0.052), "amber", 0.026, axis=X)
        for end in [-1, 1]:
            for s in [-1, 1]:
                self.spin(
                    (s * 0.965, 0.09 + end * 4.416, 2.823),
                    end * Y,
                    [(0, 0.063), (0.052, 0.052), (0.067, 0.039), (0.067, 0)],
                    ["brass", "amber" if end > 0 else "tail", "amber" if end > 0 else "tail"],
                    10,
                )
        # Yoke and hanging bell clear the roof throughout the +/-0.45 rad rocking motion.
        y = 4.099
        self.pipe(
            [
                (-0.266, y, 2.935),
                (-0.266, y, 3.213),
                (-0.216, y, 3.265),
                (0.216, y, 3.265),
                (0.266, y, 3.213),
                (0.266, y, 2.935),
            ],
            0.027,
            "bronze",
        )
        self.part = "bell"
        self.pivots["bell"] = (0, y, 3.245)
        self.spin(
            self.pivots["bell"],
            -Z,
            [
                (0, 0.029),
                (0.046, 0.037),
                (0.061, 0.079),
                (0.101, 0.105),
                (0.173, 0.12),
                (0.194, 0.15),
                (0.215, 0.155),
                (0.215, 0.125),
                (0.175, 0.094),
                (0.175, 0),
            ],
            ["bronze", "brass", "gold", "brass", "brass", "gold", "bronze", "bronze", "cherry"],
            18,
        )
        if not self.far:
            self.spin(
                (0, y, 3.070),
                -Z,
                [(0, 0.025), (0.043, 0.029), (0.055, 0.042), (0.077, 0.03), (0.077, 0)],
                ["bronze", "brass", "gold", "bronze"],
                10,
            )
        self.part = self.chassis

    def build(self):
        for s in [-1, 1]:
            for front in [True, False]:
                self.wheel(s, front)
        self.underframe()
        self.cabin()
        self.ends()
        for i in range(len(self.doors)):
            self.door(i)
        if self.trolley:
            self.trolley_sides()
            self.trolley_roof()
        else:
            self.bus_sides()
            self.bus_roof()
            self.rack()
        self.markers["front_reference"] = (
            0,
            max(-row[2] for verts, _ in self.groups.values() for row in verts),
            0,
        )

    def export(self, folder):
        glb = GLB(self.atlas.stem)
        if self.trolley:
            name = "trolley_lod1" if self.far else "trolley"
            for part, glass in self.groups:
                if glass:
                    continue
                pivot = self.pivots[part]
                root = glb.node(part, pivot, mesh=glb.mesh(part, self.groups, pivot=pivot))
                if (part, True) in self.groups:
                    glb.node(part + "_glazing", parent=root, mesh=glb.mesh(part, self.groups, True, pivot))
        else:
            name = "greenlink_bus"
            root = glb.node("greenlink_bus_rig")
            chassis = glb.node("chassis", parent=root)
            bones = ["chassis"]
            nodes = [chassis]
            binds = [np.eye(4)]
            for part, pivot in self.pivots.items():
                if part == "chassis":
                    continue
                base = np.eye(4)
                base[:3, 3] = godot(pivot)
                parent = chassis
                delta = pivot
                if part.startswith("wheel_front"):
                    bones.append("steer_front_" + part[-1])
                    parent = glb.node(bones[-1], pivot, chassis)
                    nodes.append(parent)
                    binds.append(np.linalg.inv(base).T)
                    delta = ZERO
                if part.startswith("wheel"):
                    # -90 degrees around Z takes local Y onto Godot +X.
                    base[:3, :3] = [[0, 1, 0], [-1, 0, 0], [0, 0, 1]]
                    rotation = [0, 0, -sqrt(0.5), sqrt(0.5)]
                else:
                    rotation = [0, 0, 0, 1]
                bones.append(part)
                nodes.append(glb.node(part, delta, parent, rotation=rotation))
                binds.append(np.linalg.inv(base).T)
            glb.doc["skins"] = [
                {
                    "name": "greenlink_bus",
                    "skeleton": chassis,
                    "joints": nodes,
                    "inverseBindMatrices": glb.data(binds, "MAT4"),
                }
            ]
            for glass in (False, True):
                mesh = glb.mesh(name, self.groups, glass, joints=bones)
                glb.node(name + ("_glazing" if glass else ""), parent=root, mesh=mesh, skin=0)
        for marker, position in self.markers.items():
            parent = None if self.trolley or "light" not in marker else chassis
            glb.node(marker, position, parent)
        glb.save(folder / (name + ".glb"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    for trolley in (False, True):
        atlas = Atlas(trolley)
        atlas.save(args.out)
        for far in [False, True] if trolley else [False]:
            model = Coach(atlas, trolley, far)
            model.build()
            model.export(args.out)


if __name__ == "__main__":
    main()
