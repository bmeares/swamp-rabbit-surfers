"""Rebuild the four traffic bodies and their parked LODs, retaining the shipped rigs.

Run python assets-src/build_ambient_vehicles.py --write, then import the changed
GLBs and atlas in Godot. All geometry uses metres, Y up and -Z forward.
"""

import hashlib
import json
import math
import sys
from pathlib import Path

import numpy as np

from ambient_mesh import (
    AMBER,
    BED,
    BRASS,
    GLASS,
    GRILL,
    HEAD,
    HILLS,
    HUB,
    IVORY,
    PAINT,
    RED,
    SEAL,
    TIRE,
    WELL,
    Mesh,
    replace,
    rounded,
)
from build_ambient_vehicle_textures import paint_atlas

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game/assets/v2/vehicles"

# Body width, length, roof, rolling radius and the two axle stations in the rig.
DATA = {
    "sedan": (1.82, 4.65, 1.46, 0.32, -1.36, 1.36),
    "small_suv": (1.86, 4.35, 1.72, 0.36, -1.25, 1.27),
    "pickup": (1.98, 5.28, 1.80, 0.39, -1.60, 1.56),
    "delivery_van": (1.94, 5.0, 2.35, 0.36, -1.54, 1.46),
}

# Belt height, bottom and top of windscreen, top and bottom of rear glass.
CABIN = {
    "sedan": (0.88, -1.28, -0.54, 0.66, 1.49),
    "small_suv": (1.00, -1.26, -0.65, 1.47, 1.98),
    "pickup": (1.13, -1.43, -0.88, 0.42, 0.65),
    "delivery_van": (1.13, -1.86, -1.25, 2.18, 2.35),
}


class Vehicle(Mesh):
    def __init__(self, name, low):
        super().__init__(low)
        self.name = name
        self.sedan = name == "sedan"
        self.suv = name == "small_suv"
        self.truck = name == "pickup"
        self.van = name == "delivery_van"
        w, length, self.roof, self.r, self.front, self.rear = DATA[name]
        self.belt, self.a, self.b, self.c, self.d = CABIN[name]
        self.width = w / 2
        self.end = length / 2
        self.sill = 0.19 if self.sedan else 0.24
        self.shoulder = self.belt - 0.105
        self.arch = self.r + 0.05
        self.corner = 0.306 if self.sedan else 0.236
        self.flat = self.end - self.corner
        self.trim = IVORY if self.sedan else SEAL
        self.body()
        self.cabin()
        self.details()
        self.fascia()
        # Roll the bonnet and rear deck down into their fascias. Deform the
        # complete fittings too, to keep the lamps flush with the surrounding metal.
        for i, vertex in enumerate(self.vertices):
            x, y, z = vertex[:3]
            dy = self.drop(z)
            self.vertices[i] = (x, y - dy, z, *vertex[3:])
        for point in self.markers.values():
            point[1] -= self.drop(point[2])
        for i, axle in enumerate([self.front, self.rear]):
            for side in [-1, 1]:
                self.bone = ((2, 4), (5, 6))[i][side > 0]
                self.wheel(side, axle)

    def drop(self, z):
        if z < self.front:
            return (0.078 if self.sedan else 0.05) * min(
                1.0, ((z - self.front) / (self.end - self.front)) ** 2
            )
        if z > self.rear and self.sedan:
            return 0.051 * min(1.0, ((z - self.rear) / (self.end - self.rear)) ** 2)
        return 0.0

    def wheel(self, side, z):
        r = self.r
        angles = np.arange(16 if self.low else 32) * math.tau / (16 if self.low else 32)

        def ring(x, radius):
            return [
                (side * (self.width - 0.09 + x), r + r * radius * math.cos(a), z + r * radius * math.sin(a))
                for a in angles
            ]

        out = (side, 0, 0)
        profile = [(-0.105, 0.83), (-0.063, 1.0), (0.062, 1.0), (0.104, 0.93), (0.119, 0.74), (0.11, 0.62)]
        if not self.low:
            profile = [
                (-0.108, 0.70),
                (-0.108, 0.88),
                (-0.10, 0.95),
                (-0.082, 0.986),
                (-0.055, 1.0),
                (0.065, 1.0),
                (0.093, 0.976),
                (0.111, 0.926),
                (0.119, 0.85),
                (0.119, 0.77),
                (0.113, 0.735),
                (0.117, 0.712),
                (0.103, 0.63),
            ]
        rings = [ring(x, rad) for x, rad in profile]
        self.grid(
            rings,
            TIRE,
            lambda p: (p - [side * (self.width - 0.09), r, z]) * [0, 1, 1],
            lambda p, i, j: (0.5, 1 - abs(profile[j][0]) / 0.12),
            loop=True,
        )
        self.face(rings[0], WELL, (-side, 0, 0))
        cap = ring(0.125, 0.605)
        self.grid([rings[-1], cap], IVORY, out, loop=True)
        self.face(cap, HUB, out, lambda p: (0.5 + (p[2] - z) / (r * 1.21), 0.5 - (p[1] - r) / (r * 1.21)))
        if not self.low:
            self.grid([ring(0.125, 0.205), ring(0.138, 0.175), ring(0.142, 0.142)], IVORY, out, loop=True)
            self.face(ring(0.142, 0.142), BRASS, out)

    def body(self):
        # The outer shell shares its sill boundary with a recessed liner. Each
        # arch has its own semicircle, with no flat plate cutting through the tire.
        w, f, a = self.width, self.flat, self.arch
        y0, y1, y2 = self.sill, self.shoulder, self.belt
        sills = [(-f, y0)]
        intervals = []
        for z in [self.front, self.rear]:
            intervals.append(len(sills))
            sills.append((z - a - 0.043, y0))
            sills.extend(
                (z + a * math.cos(t), self.r + a * math.sin(t))
                for t in np.linspace(math.pi, 0, 9 if self.low else 17)
            )
            sills.append((z + a + 0.043, y0))
        sills.append((f, y0))
        # Flat belt line, swelling fenders and a rolled edge at the rocker panel.
        levels = [(0, -0.048), (0.13, -0.009), (0.71, 0.002), (1.0, 0)]
        if not self.low:
            levels = [
                (0, -0.056),
                (0.042, -0.026),
                (0.093, -0.012),
                (0.24, 0),
                (0.43, -0.004),
                (0.67, 0.004),
                (0.88, 0.008),
                (1.0, 0),
            ]
        crown = [(0.5, -0.017), (0.87, -0.066), (1.0, -0.145)]
        if not self.low:
            crown = [(0.28, -0.004), (0.57, -0.019), (0.79, -0.041), (0.93, -0.078), (1.0, -0.145)]

        def station(low):
            floor = min(1.0, (low - y0) / 0.11)
            rows = [(low + (y1 - low) * t, dx * (1 - floor)) for t, dx in levels]
            return rows + [(y1 + t * (y2 - y1), dx) for t, dx in crown]

        def lacquer(p, i, j):
            return (0.12, min(1.0, (y2 - p[1]) / (y2 - y0)))

        for side in [-1, 1]:
            rows = np.array(
                [[(side * (w + dx), y, z) for y, dx in station(low)] for z, low in sills]
            ).transpose(1, 0, 2)
            out = (side, 0, 0)
            # Map the continuous rocker panel onto either a single or a
            # double door, keeping the fine shut lines within the paint tile.
            j = intervals[1]
            self.grid(rows[:, :j], PAINT, out, lacquer)
            self.grid(rows[:, j:], PAINT, out, lacquer)
            left = 0.51 if self.sedan or self.suv else 0.25
            right = 0.99 if self.sedan or self.suv else 0.47
            self.grid(
                rows[:, j - 1 : j + 1],
                PAINT,
                out,
                lambda p, i, k: (right if i else left, lacquer(p, i, k)[1]),
            )
            for start, z in zip(intervals, [self.front, self.rear]):
                lip = rows[0, start : start + (11 if self.low else 19)]
                inner = lip.copy()
                inner[:, 0] = side * (w - 0.26)
                self.grid([lip, inner], WELL, lambda p: ([0, self.r, z] - p) * [0, 1, 1])
                self.face(inner, WELL, out)
                outer = lip.copy()
                outer[:, 0] = side * (w + 0.021)
                rim = outer.copy()
                rim[:, 1:] += (rim[:, 1:] - [self.r, z]) * (0.038 / a)
                rim[[0, -1], 1] = y0
                rim[:, 0] -= side * 0.025
                self.grid([lip, outer, rim], self.trim, out)
            for i, j in [(0, 1), (intervals[1] - 1, intervals[1]), (-2, -1)]:
                strip = rows[0, [i, j]]
                base = strip.copy()
                base[:, 0] = side * (w - 0.26)
                self.grid([strip, base], SEAL, (0, -1, 0))

        for end in [-1, 1]:
            # Rounded bumper corners connect each side to a continuous closed nose.
            rows = []
            top = []
            for y, offset in station(y0):
                r = self.corner + offset
                row = [
                    (side * (w - self.corner + r * math.sin(t)), y, end * (f + r * math.cos(t)))
                    for side in [-1, 1]
                    for t in np.linspace(math.pi / 2, 0, 4 if self.low else 7)[::-side]
                ]
                rows.append(row)
            self.grid(rows, PAINT, (0, 0, end), lacquer)
            self.face([*rows[0], (w - 0.26, y0, end * f), (-w + 0.26, y0, end * f)], SEAL, (0, -1, 0))
            # The cargo bed is open. There is no second deck underneath its liner.
            inner_z = 0.62 if self.truck else 0.0
            if self.truck and end == 1:
                continue
            top.extend(rows[-1])
            top.extend([(w - 0.145, y2, inner_z), (-w + 0.145, y2, inner_z)])
            self.face(top, PAINT, (0, 1, 0), lambda p: (0.12, 0.08))
        # Share the sill and liner endpoints, including their end curvature.
        stations = [sills[i][0] for i in [0, 1, intervals[1] - 1, intervals[1], -2, -1]]
        self.grid([[(-w + 0.26, y0, z), (w - 0.26, y0, z)] for z in stations], WELL, (0, -1, 0))
        if self.truck:
            self.bed()

    def bed(self):
        w, h, z = self.width, self.belt, self.end
        x, lo, hi = w - 0.17, 0.64, z - 0.17
        floor = self.r * 2 + 0.095
        corners = [(-x, lo), (x, lo), (x, hi), (-x, hi)]
        self.grid(
            [[(a, y, b) for a, b in corners] for y in [floor, h]],
            SEAL,
            lambda p: ([0, 0, (lo + hi) / 2] - p) * [1, 0, 1],
            loop=True,
        )
        self.face([(a, floor, b) for a, b in corners], BED, (0, 1, 0))
        for u in np.linspace(-0.65, 0.65, 6):
            self.tube([(u, floor, lo), (u, floor, hi)], 0.012, BRASS, 4)
        edge = [
            (-w + 0.098, h, lo),
            (-w + 0.098, h, z - 0.21),
            (-w + 0.17, h, z - 0.098),
            (w - 0.17, h, z - 0.098),
            (w - 0.098, h, z - 0.21),
            (w - 0.098, h, lo),
        ]
        self.tube(edge, 0.085, SEAL, 6 if self.low else 10)
        self.tube([(-x, h, lo), (x, h, lo)], 0.045, SEAL)

    def cabin(self):
        # Each window bay is a closed annulus of bodywork around a bevel,
        # rubber seal and recessed pane. The glass follows the cabin's taper.
        h0 = self.belt - 0.052
        h1 = self.roof - (0.127 if self.sedan else 0.145)
        w0 = self.width - 0.079
        w1 = self.width - (0.21 if self.sedan else 0.162)
        corner = 0.105

        def window(fn, outward, span, color=GLASS):
            inset = 0.054 if color == GLASS else 0.11
            height = h1 - h0

            def point(u, v, depth):
                return np.array(fn(u / span + 0.5, v / height + 0.5)) + np.array(outward) * depth

            n = 2 if self.low else 4
            last = None
            for pad, relief, material in [
                (0.0, 0, PAINT),
                (inset, 0.006, PAINT),
                (inset + 0.022, -0.008, SEAL),
                (inset + 0.034, -0.014, SEAL),
            ]:
                if self.low and pad == inset + 0.022:
                    continue
                coords = rounded(span - 2 * pad, height - 2 * pad, 0.001 if pad == 0 else 0.091, n)
                ring = [point(x, y, relief) for x, y in coords]
                if last is not None:
                    self.grid([last, ring], material, outward, loop=True)
                last = ring
            # Project the reflection onto the actual plane, keeping the
            # reflected bands straight over the trapezoidal panes.
            edge = np.array(ring)
            normal = np.cross(edge[1] - edge[0], edge[len(edge) // 2] - edge[0])
            if np.dot(normal, outward) < 0:
                normal = -normal
            axis = 2 if abs(normal[0]) > abs(normal[2]) else 0
            start = edge.min(0)
            size = edge.max(0) - start
            self.face(
                ring,
                color,
                normal,
                lambda p: ((p[axis] - start[axis]) / size[axis], 1 - (p[1] - start[1]) / size[1]),
            )

        for s in [-1, 1]:
            joins = [(-0.06, -0.06)] if not self.truck else []
            if self.suv:
                joins.append((1.03, 0.95))
            if self.van:
                joins = [(-0.30, -0.30)]
            cuts = [(self.a + corner, self.b + corner), *joins, (self.d - corner, self.c - corner)]
            for j, ((a, b), (c, d)) in enumerate(zip(cuts, cuts[1:])):

                def panel(u, v):
                    z0, z1 = a + (b - a) * v, c + (d - c) * v
                    return (s * (w0 + (w1 - w0) * v), h0 + (h1 - h0) * v, z0 + (z1 - z0) * u)

                window(panel, (s, 0, 0), (c - a + d - b) * 0.5, HILLS if self.van and j else GLASS)
            for end, (a, b) in enumerate([(self.a, self.b), (self.d, self.c)]):
                sign = 2 * end - 1
                arc = np.linspace(0, math.pi / 2, 3 if self.low else 6)
                self.grid(
                    [
                        [
                            (
                                s * (w - corner + corner * math.cos(t)),
                                h,
                                z + sign * corner * (math.sin(t) - 1),
                            )
                            for t in arc
                        ]
                        for w, h, z in [(w0, h0, a), (w1, h1, b)]
                    ],
                    PAINT,
                    (s, 0, sign),
                )
        for end, (a, b) in zip([-1, 1], [(self.a, self.b), (self.d, self.c)]):

            def screen(u, v):
                return ((2 * u - 1) * (w0 + (w1 - w0) * v - corner), h0 + (h1 - h0) * v, a + (b - a) * v)

            normal = np.array([0, -end * (b - a) / (h1 - h0), end])
            normal /= np.linalg.norm(normal)
            if self.van and end == 1:
                for off in [0, 0.5]:
                    window(lambda u, v: screen(off + u * 0.5, v), normal, w1 - corner)
            else:
                window(screen, normal, w0 + w1 - 2 * corner)
        # The roof edge overlaps the glass surrounds, then rolls over into
        # a single arched crown. The SUV also has a pair of roof runners.
        mid = (self.b + self.c) * 0.5
        length = self.c - self.b
        profile = [(-0.018, 0.004), (0.015, 0.038), (0.069, 0.016), (0.113, -0.075), (0.141, -0.29)]
        color = PAINT if self.sedan else IVORY
        rows = []
        for rise, dx in profile:
            w = w1 + dx
            points = rounded(2 * w, length + 2 * dx, max(0.07, 0.14 + dx), 2 if self.low else 5)
            rows.append([(x, h1 + rise * (self.roof - h1) / 0.141, z + mid) for x, z in points])
        self.grid(rows, color, (0, 1, 0), loop=True)
        self.face(rows[-1], color, (0, 1, 0))
        if self.suv:
            for s in [-1, 1]:
                x = s * 0.57
                self.tube(
                    [
                        (x, self.roof - 0.106, self.b + 0.06),
                        (x, self.roof + 0.016, self.b + 0.24),
                        (x, self.roof + 0.016, self.c - 0.25),
                        (x, self.roof - 0.106, self.c - 0.10),
                    ],
                    0.03,
                    SEAL,
                )

    def details(self):
        # Quarter mirrors, winged pulls and lower step trim.
        w, h = self.width, self.belt
        for s in [-1, 1]:
            z = self.a + 0.395
            self.tube([(s * (w - 0.115), h + 0.076, z), (s * (w + 0.086), h + 0.144, z - 0.026)], 0.033, SEAL)
            self.plaque(
                (s * (w + 0.097), h + 0.164, z),
                (s * 0.26, 0, 1),
                0.233,
                0.148,
                0.064,
                [(0, -0.062, PAINT), (0.01, 0.003, PAINT), (0.029, 0.008, SEAL), (0.034, 0.009, GLASS)],
                artwork=True,
            )
            self.plaque(
                (s * (w + 0.097), h + 0.164, z),
                (-s * 0.26, 0, -1),
                0.233,
                0.148,
                0.064,
                [(0, 0.062, PAINT), (0.034, 0.103, PAINT)],
            )
            handles = [0.31] if self.truck else [-0.23]
            if self.sedan or self.suv:
                handles.append(0.79)
            if self.van:
                handles = [-0.47, 0.01]
            for at in handles:
                self.plaque(
                    (s * (w + 0.009), h - 0.186, at),
                    (s, 0, 0),
                    0.207,
                    0.055,
                    0.021,
                    [(0, 0, SEAL), (0.01, 0.02, SEAL), (0.015, 0.029, IVORY)],
                )
            self.tube(
                [
                    (s * (w - 0.007), self.sill + 0.083, self.front + self.arch + 0.05),
                    (s * (w - 0.007), self.sill + 0.083, self.rear - self.arch - 0.05),
                ],
                0.029 if not self.truck else 0.055,
                self.trim,
            )
            self.tube(
                [(s * w, h - 0.085, -self.flat + 0.024), (s * w, h - 0.085, self.flat - 0.024)], 0.012, IVORY
            )

    def fascia(self):
        w, h, e = self.width, self.belt, self.end
        # Small oval headlamps on the saloon, squarer units on the taller cars.
        x = w - (0.322 if self.sedan else 0.298)
        y = h - 0.241
        for side in [-1, 1]:
            for end in [-1, 1]:
                dx = x * side
                front = end == -1
                width = 0.298 if front else 0.32
                height = 0.274 if front else 0.143
                if self.truck:
                    width, height = (0.314, 0.224) if front else (0.2, 0.318)
                if self.suv:
                    width, height = (0.354, 0.172) if front else (0.324, 0.164)
                if self.van:
                    width, height = (0.261, 0.26) if front else (0.19, 0.292)
                radius = 0.138 if self.sedan or self.van else 0.052
                n = (2 if self.sedan or self.van else 1) if self.low else (5 if self.sedan or self.van else 3)
                color = HEAD if front else RED
                layers = [
                    (0.0, -0.018, SEAL),
                    (0.012, 0.02, SEAL),
                    (0.030, 0.033, IVORY),
                    (0.036, 0.03, color),
                ]
                if not self.low:
                    layers += [(0.047, 0.044, color)]
                self.plaque((dx, y, end * e), (0, 0, end), width, height, radius, layers, n, True)
                label = ("headlight_" if front else "taillight_") + ("L" if side == -1 else "R")
                self.markers[label] = [dx, y, end * (e + 0.041)]
            self.plaque(
                (side * x, y - 0.174, -e),
                (0, 0, -1),
                0.121,
                0.044,
                0.019,
                [(0, 0, SEAL), (0.008, 0.018, AMBER)],
            )
        for end in [-1, 1]:
            path = [
                (x, self.sill + 0.13, end * (e + dz))
                for x, dz in [
                    (-w + 0.025, -0.227),
                    (-w + 0.068, -0.061),
                    (-w + 0.211, 0.035),
                    (w - 0.211, 0.035),
                    (w - 0.068, -0.061),
                    (w - 0.025, -0.227),
                ]
            ]
            self.tube(path, 0.075, IVORY if self.sedan or self.truck else SEAL, 6 if self.low else 10)
            self.tube(
                [(x, y + 0.016, z + end * 0.071) for x, y, z in path[1:-1]],
                0.014,
                BRASS,
                4 if self.low else 8,
            )
        grille = {
            "sedan": (0.697, 0.171, 0.085, -0.061),
            "small_suv": (0.812, 0.195, 0.057, 0),
            "pickup": (0.999, 0.369, 0.064, -0.055),
            "delivery_van": (0.66, 0.234, 0.108, -0.058),
        }
        width, height, radius, offset = grille[self.name]
        self.plaque(
            (0, y + offset, -e),
            (0, 0, -1),
            width,
            height,
            radius,
            [(0, 0, SEAL), (0.018, 0.022, IVORY), (0.032, 0.015, GRILL)],
            2 if self.low else 4,
            True,
        )
        badge = y + offset if self.suv or self.truck else y + 0.089
        self.plaque(
            (0, badge, -e - 0.024),
            (0, 0, -1),
            0.124,
            0.093,
            0.044,
            [(0, 0, IVORY), (0.015, 0.021, BRASS)],
            2 if self.low else 4,
        )
        if self.sedan or self.van:
            self.tube(
                [
                    (-0.19, badge + 0.013, -e - 0.024),
                    (0, badge, -e - 0.024),
                    (0.19, badge + 0.013, -e - 0.024),
                ],
                0.018,
                IVORY,
                4,
            )
        if self.truck or self.van:
            self.tube([(-0.45, y + 0.182, e + 0.007), (0.45, y + 0.182, e + 0.007)], 0.018, IVORY, 4)
            self.plaque(
                (0, y + 0.18, e + 0.021), (0, 0, 1), 0.234, 0.071, 0.018, [(0, 0, SEAL), (0.015, 0.028, SEAL)]
            )
        self.plaque(
            (0, y, e),
            (0, 0, 1),
            0.695,
            0.194,
            0.075,
            [(0, 0, SEAL), (0.022, 0.012, SEAL)],
            2 if self.low else 4,
        )
        self.plaque(
            (0, y, e + 0.021),
            (0, 0, 1),
            0.342,
            0.14,
            0.024,
            [(0, 0, BRASS), (0.014, 0.012, BED)],
            artwork="plate",
        )
        if not self.low:
            self.tube([(-0.48, self.sill, -0.24 + e), (-0.48, self.sill, e + 0.008)], 0.043, SEAL)
        self.markers["exhaust"] = [-0.48, self.sill, e + 0.008]


def main():
    sys.path.insert(0, str(ROOT / "tools"))
    import srs_write_gate

    srs_write_gate.require("ambient vehicles, textures and catalog", watch=["game/assets/v2/vehicles"])
    paint_atlas(OUT)
    catalog = OUT / "ambient_vehicle_catalog.json"
    cat = json.loads(catalog.read_text())
    for module in cat["modules"]:
        module["metadata"]["paint_variants_srgb"] = {
            "river_blue": [98, 148, 167],
            "persimmon": [211, 100, 70],
            "honey": [239, 185, 86],
            "jade": [89, 157, 143],
            "paper": [246, 228, 194],
            "sage": [152, 172, 118],
            "brick": [170, 83, 82],
            "periwinkle": [114, 132, 163],
            "apricot": [230, 151, 105],
            "sea_glass": [185, 206, 202],
        }
        name = module["name"]
        for low, entry in [(False, module), (True, module["lod1"])]:
            mesh = Vehicle(name, low)
            path = OUT / (name + ("_lod1" if low else "") + ".glb")
            entry["triangles"] = mesh.export(path)
            assert entry["triangles"] <= (3819 if low else 14000)
            entry["sha256"] = hashlib.sha256(path.read_bytes()).hexdigest()
            print(path.stem, entry["triangles"], "triangles", len(mesh.vertices), "vertices")
        for tex in module["textures"].values():
            tex["sha256"] = hashlib.sha256((ROOT / tex["file"]).read_bytes()).hexdigest()
    replace(catalog, (json.dumps(cat, indent=2) + "\n").encode())


if __name__ == "__main__":
    main()
