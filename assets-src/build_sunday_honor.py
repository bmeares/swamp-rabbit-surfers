"""Wong Honor Tower, Unity Park | Sunday Rides.

Run python assets-src/build_sunday_honor.py DIR to rebuild in a v2 landmarks
directory, or add --check to verify. Requires NumPy. The input can be either
the shipped Blender file or a previous build. Keep the collision discs, deck
viewpoint, lighting and aliased Unity atlas from that file.

The November 2025 Unity Park and dedication-day DJI studies inform the raked
plinth, spiralling screen and recessed roof. No reference images are used as
assets. Glazing, lettering, stairs and material finishes are interpretations.
All dimensions are in local Godot metres, +Y up, front -Z.
"""

import argparse
import json
import struct
from functools import lru_cache
from itertools import pairwise
from math import cos, pi, sin, tau
from pathlib import Path

import numpy as np
from build_sunday_crossings import Mesh, X, Y, Z, install, raw, unit
from validate_assets import read_glb

NAME = "unity_park_observation_tower"
DECK, TOP = 30.18, 38.1
SIXTH = tau / 6
SIDES = (-1, 1)
IRON, BLUE, BRONZE, RIM = "282634", "384458", "804437", "c18e57"
STONE, WARM, SHADE = "beb6a3", "bc9b79", "746360"
# Central sRGB colours of the Unity atlas. Tint brushed plaster (7) in
# linear light. Keep the dedicated emission cell (2) for the small lamps.
CELLS = {
    7: "bfbea9",
    2: "f0eede",
}


@lru_cache(None)
def tint(color, cell):
    def linear(s):
        return ((np.array(list(bytes.fromhex(s))) / 255 + 0.055) / 1.055) ** 2.4

    return linear(color) / linear(CELLS[cell])


class Tower(Mesh):
    def __init__(self):
        super().__init__(False)

    def face(self, points, color, cell=7, shade=1.0):
        p = np.asarray(points)
        u = unit(p[1] - p[0])
        n = unit(np.cross(u, p[2] - p[0]))
        uv = (p - p[0]) @ np.stack([u, np.cross(n, u)]).T
        uv = (uv - uv.min(0)) * (0.68 / np.maximum(0.25, np.ptp(uv, axis=0)))
        uv = (uv + (0.16 + cell % 4, 0.16 + cell // 4)) / 4
        rgb = np.broadcast_to(shade, len(p))[:, None] * tint(color, cell)
        rgb = np.rint(np.clip(rgb, 0, 1) * 255)
        k = len(self.vertices)
        for v, tex, c in zip(p, uv, rgb):
            self.vertices.append((*v, *n, *tex, *u, 1, *c, 255))
        for i in range(2, len(p)):
            self.faces.append((k, k + i - 1, k + i))


def radial(a):
    return X * cos(a) - Z * sin(a)


def spin(h):
    # Match the original three runs of crown lights exactly at the top.
    return h * pi * 0.6 / TOP - max(0, (33.1 - h) / (33.1 - 3.6)) * (
        SIXTH + 3.6 * pi * 0.6 / TOP
    )


def corner(i, h, r):
    return radial(i * SIXTH + spin(h)) * r + Y * h


def ring(m, h, radius, depth, height, color):
    a = spin(h)
    pts = [radial(i * SIXTH + a) * radius + h * Y for i in range(6)]
    for i in range(6):
        m.beam(
            pts[i - 1], pts[i], depth, height, color, min(0.018, height / 4, depth / 4)
        )


def shell(m):
    # Continuous folded edges. The six boards of a course meet on a shared
    # radial cut. A small bevel catches the light along the front lip, with
    # baked shade at the lower fold and slight variations from end to end.
    for crown, count, start, step, r in (
        (False, 128, 3.71, (29.91 - 3.71) / 127, 4.25),
        (True, 19, 33.7625, 0.225, 4.02),
    ):
        for j in range(count):
            h = start + j * step
            half = 0.084 if not crown else 0.071
            section = [
                (0, -half + 0.017),
                (0, half - 0.017),
                (-0.021, half),
                (-0.18, half),
                (-0.18, -half),
                (-0.021, -half),
            ]
            for i in range(6):
                a, b = radial(i * SIXTH + spin(h)), radial((i + 1) * SIXTH + spin(h))
                patina = m.rng.uniform(0.9, 1.06)
                v = [a, b]
                strips = [np.array(v) * (r + d) + Y * (h + y) for d, y in section]
                # Dark return, amber nose, fine sunlit arris.
                for k, (color, value) in enumerate(
                    [
                        ("bc8957", 1),
                        ("dca96c", 1),
                        ("b7824e", 0.91),
                        ("965d42", 1),
                        ("b17b4e", 0.93),
                        ("b8764c", 0.95),
                    ]
                ):
                    p, q = strips[k], strips[(k + 1) % len(strips)]
                    if k == 0:
                        stops = [
                            (0, 0.78),
                            (0.23, 1),
                            (0.68, m.rng.uniform(0.85, 1.03)),
                            (1, 0.82),
                        ]
                        for (s, sv), (t, tv) in pairwise(stops):
                            lo, hi = p[1] - p[0], q[1] - q[0]
                            m.face(
                                [
                                    p[0] + lo * s,
                                    p[0] + lo * t,
                                    q[0] + hi * t,
                                    q[0] + hi * s,
                                ],
                                color,
                                shade=np.array([sv * 0.88, tv * 0.88, tv, sv]) * patina,
                            )
                    else:
                        m.face([p[0], p[1], q[1], q[0]], color, shade=value * patina)

    # Recessed dark uprights leave the knife-edge copper silhouette clear.
    for i in range(6):
        for start, end, r, count in [(3.54, 30.05, 4.015, 34), (33.57, 38, 3.79, 8)]:
            pts = [corner(i, h, r) for h in np.linspace(start, end, count + 1)]
            for a, b in pairwise(pts):
                m.round(a, b, 0.079, IRON, 6, cap=False)
        m.beam(corner(i, 36.22, 3.79), corner(i + 1, 38, 3.79), 0.08, 0.085, BLUE)
    # Continue the three preserved light strips through the deeper crown.
    # The narrow diffuser sits between courses, clear of the metal returns.
    for h in [35.9, 36.8, 37.7]:
        for i in range(6):
            p, q = corner(i, h, 3.98), corner(i + 1, h, 3.98)
            m.beam(
                p + (q - p) * 0.033, q - (q - p) * 0.033, 0.087, 0.036, "f0debb", cell=2
            )
    ring(m, 38, 3.92, 0.22, 0.2, IRON)
    ring(m, 33.61, 3.92, 0.20, 0.16, IRON)
    ring(m, 30.045, 4.21, 0.16, 0.17, IRON)


def cylinder(m, r, y0, y1, n, shade, a=0):
    pts = np.array([radial(a + i * tau / n) * r for i in range(n)])
    m.sweep(y0 * Y, y1 * Y, pts, shade)


def roof(m):
    # The parapet is open above a pale roof membrane. The stair and lift
    # enclosures and the hatch can be seen through the highest louvers.
    for y, h, r, color in [
        (33.675, 0.13, 3.82, IRON),
        (33.805, 0.08, 3.87, WARM),
        (36.1, 0.15, 3.79, STONE),
    ]:
        cylinder(m, r, y, y + h, 6, color, spin(y))
    cylinder(m, 1.66, 33.64, 36.11, 32, BLUE)
    for i in range(6):
        p = corner(i, 33.65, 3.7)
        m.beam(p, corner(i + 1, 36.1, 3.7), 0.115, 0.12, IRON)
        m.beam(corner(i, 36.29, 3.73), corner(i + 1, 36.29, 3.73), 0.1, 0.14, BLUE)
        m.beam(corner(i, 33.645, 1.5), corner(i, 33.645, 3.7), 0.14, 0.14, BRONZE)
        for s in SIDES:
            mid = (corner(i, 36.32, 3.47) + corner(i + 1, 36.32, 3.47)) / 2
            u = radial(spin(36.32) + (i + 0.5) * SIXTH + pi / 2)
            m.beam(
                mid + u * (s * 0.75 - 0.48),
                mid + u * (s * 0.75 + 0.48),
                0.14,
                0.13,
                IRON,
            )
    m.box((-1, 36.32, 0), (1.1, 0.18, 1.4), BLUE)
    m.box((-1, 36.43, 0), (1.18, 0.07, 1.48), IRON)
    for s in SIDES:
        m.box((-1.57, 36.45, s * 0.44), (0.08, 0.06, 0.19), RIM)
    m.box((0.3, 36.26, 0), (0.97, 0.035, 1.18), "9b9a92")
    for j in range(10):
        m.box((0.3, 36.29, 0.1 * j - 0.45), (0.77, 0.04, 0.043), SHADE)


def stair(m):
    # Four turns, 44 steps each. Wedge treads meet without the overlapping
    # inner corners of rectangular boards. Continuous stringers carry the rails.
    for i in range(176):
        h = 0.1 + (DECK - 0.1) * i / 176
        k = 0.1 + (DECK - 0.1) * (i + 1) / 176
        a, b = radial(2.08 + i * tau / 44), radial(2.08 + (i + 1) * tau / 44)
        m.sweep(
            (k - 0.132) * Y,
            (k - 0.017) * Y,
            np.array([1.45 * a, 3.03 * a, 3.03 * b, 1.45 * b]),
            WARM,
        )
        m.beam(1.47 * a + Y * (k - 0.07), 3.01 * a + Y * (k - 0.07), 0.048, 0.09, STONE)
        for r in [1.53, 2.96]:
            p, q = a * r + Y * h, b * r + Y * k
            m.beam(
                p + Y * (0.045 if i == 0 else -0.095),
                q - Y * 0.095,
                0.13,
                0.24,
                BLUE,
                cap=False,
            )
            # Terminate the rail below the unbroken playable floor.
            if i >= 169:
                continue
            m.round(p + Y * 1.1, q + Y * 1.1, 0.043, RIM, 7, cap=False)
            m.round(p + Y * 0.57, q + Y * 0.57, 0.021, BLUE, 5, cap=False)
            m.round(p, p + 1.11 * Y, 0.026, IRON, 6, cap=False)
        if i % 11 == 0:
            level = Y * max(0.12, h - 0.2)
            m.beam(a * 1.09 + level, a * 2.96 + level, 0.12, 0.17, IRON)


def lift(m):
    # The deck cache is at local (.49, -.51) and the zip mat at (-2.41,
    # .50). Step the top enclosure back, keeping both and the lookout clear.
    for center, r, base, top, count, facing in [
        (0 * X, 1.29, 0.1, DECK - 0.14, 10, -Z),
        (-1.12 * X - 1.4 * Z, 0.86, DECK, 33.68, 1, X),
    ]:
        unit_height = (top - base) / count
        for i in range(24):
            p, q = [center + radial(j * tau / 24) * r for j in (i, i + 1)]
            m.beam(p + base * Y, p + top * Y, 0.065, 0.065, BLUE)
            for j in range(count):
                a, b = (
                    p + (base + j * unit_height) * Y,
                    q + (base + j * unit_height) * Y,
                )
                rise = Y * unit_height
                m.face(
                    [a, b, b + rise, a + rise], "6795a0", shade=[0.32, 0.38, 0.84, 0.94]
                )
                m.beam(a + rise - 0.048 * Y, b + rise - 0.048 * Y, 0.115, 0.102, BLUE)
                if count == 1:
                    m.beam(a + 0.084 * Y, b + 0.084 * Y, 0.128, 0.166, BLUE)
                    m.beam(a + 2.64 * Y, b + 2.64 * Y, 0.082, 0.052, RIM)
        u = np.cross(Y, facing)
        p = center + (r + 0.045) * facing + base * Y
        for s in SIDES:
            a = p + u * 0.565 * s
            m.beam(a, a + Y * 2.36, 0.146, 0.146, IRON, 0.018)
            a = p + u * 0.247 * s + Y * 1.17
            m.beam(a - u * 0.239, a + u * 0.239, 0.073, 2.24, "65848a")
            a += facing * 0.046
            m.beam(a - u * 0.21, a + u * 0.21, 0.035, 1.91, "315268")
            m.beam(a - u * 0.21 - Y * 0.73, a + u * 0.21 - Y * 0.73, 0.055, 0.036, RIM)
        for h in [0.04, 2.28]:
            m.beam(p - 0.56 * u + Y * h, p + 0.56 * u + Y * h, 0.17, 0.1, RIM)
        m.beam(
            p - 0.18 * u + Y * 2.46,
            p + 0.18 * u + Y * 2.46,
            0.082,
            0.092,
            "fff8dc",
            cell=2,
        )


def deck(m):
    # Original deck level and circular walking surface. Six outer fascia
    # segments frame the floor. Keep a clear landing at (2, 30.18, 0).
    cylinder(m, 3.78, DECK - 0.17, DECK - 0.015, 96, BRONZE)
    angle = spin(DECK)
    m.disc(Y * DECK, 0.23 * X, -0.23 * Z, RIM, 96)
    for i in range(96):
        a, b = radial(i * tau / 96), radial((i + 1) * tau / 96)
        k = m.rng.uniform(0.8, 1.02)
        for r, t, c in [(0.23, 3.48, "c09265"), (3.48, 3.54, IRON), (3.54, 3.78, RIM)]:
            m.face(
                [
                    a * r + Y * DECK,
                    a * t + Y * DECK,
                    b * t + Y * DECK,
                    b * r + Y * DECK,
                ],
                c,
                shade=np.array([0.72, 1, 0.92, 0.66]) * k,
            )
    for i in range(6):
        # Sloped posts, diagonal ties and cable infill, with a wood hand cap.
        a, b = radial(i * SIXTH + angle), radial((i + 1) * SIXTH + angle)
        p, q = 4.28 * a + Y * DECK, 4.28 * b + Y * DECK
        m.face(
            [3.77 * a + Y * (DECK - 0.007), p, q, 3.77 * b + Y * (DECK - 0.007)], WARM
        )
        m.beam(p - Y * 0.08, q - Y * 0.08, 0.18, 0.19, IRON)
        r, s = corner(i, 33.57, 3.91), corner(i + 1, 33.57, 3.91)
        m.beam(p, r, 0.095, 0.095, IRON, 0.015)
        # Reverse the diagonal behind the zip mat to leave the cable clear.
        first, last = (q, r) if i == 1 else (p, s)
        m.beam(first, last, 0.032, 0.038, BLUE)
        j, k = p + (r - p) * 0.34, q + (s - q) * 0.34
        m.beam(j, k, 0.115, 0.093, BRONZE, 0.016)
        m.beam(j + Y * 0.055, k + Y * 0.055, 0.152, 0.055, RIM, 0.01)
        for n in range(1, 9):
            u = n * 0.036
            m.round(p + (r - p) * u, q + (s - q) * u, 0.009, BLUE, 4, cap=False)
        for n in [0.25, 0.5, 0.75]:
            m.beam(p + (q - p) * n, j + (k - j) * n, 0.035, 0.038, IRON)
    # Pale curved stair balustrade behind the lift.
    for i in range(10):
        a, b = radial(0.64 + i * 0.155), radial(0.64 + (i + 1) * 0.155)
        p, q = 2.8 * a + Y * DECK, 2.8 * b + Y * DECK
        m.beam(p + Y * 0.53, q + Y * 0.53, 0.084, 1.08, STONE)
        m.beam(p, q, 0.117, 0.16, BLUE)
        m.beam(p + Y * 1.1, q + Y * 1.1, 0.157, 0.09, RIM, 0.012)
        m.beam(p, p + 1.1 * Y, 0.111, 0.031, BLUE)


# Simple original signwriter's strokes in a 4 by 6 grid, raised off the fascia.
LETTER = {
    "H": ["00 06", "03 43", "40 46"],
    "O": ["10 30 41 45 36 16 05 01 10"],
    "N": ["00 06 40 46"],
    "T": ["06 46", "26 20"],
    "W": ["06 10 23 30 46"],
    "E": ["46 06 00 40", "03 33"],
    "R": ["00 06 36 45 44 33 03", "23 40"],
    "G": ["45 36 16 05 01 10 30 41 43 23"],
}


def sign(m, origin, u):
    text = "WONG HONOR TOWER"
    for i, ch in enumerate(text):
        for path in LETTER.get(ch, []):
            pts = [
                origin
                + u * ((i - 7.5) * 0.192 + (int(x) - 2) * 0.029)
                + Y * (int(y) - 3) * 0.035
                for x, y in path.split()
            ]
            for p, q in pairwise(pts):
                m.round(p, q, 0.021, IRON, 6)


def plinth(m):
    # A broad chamfered concrete lintel, carried on piers skewed in the
    # direction of the tower's twist. Dark reveals behind the masonry joints.
    for i in range(6):
        plinth_bay(m, i)


def plinth_bay(m, i):
    n = radial((i + 0.5) * SIXTH)
    u = np.cross(Y, n)
    center = 3.67 * n

    def bar(x, y, z, length, height, depth, color, bevel=0, cell=7):
        p = center + x * u + y * Y + z * n
        m.beam(
            p - u * length / 2,
            p + u * length / 2,
            depth,
            height,
            color,
            bevel,
            cell,
        )

    bar(0, 3.115, 0, 4.283, 0.85, 0.39, "afa899", 0.028)
    bar(0, 3.571, 0.012, 4.316, 0.079, 0.397, IRON, 0.012)
    bar(0, 3.505, 0.095, 4.36, 0.065, 0.258, STONE, 0.013)
    bar(0, 2.709, 0.092, 4.34, 0.104, 0.232, WARM, 0.023)
    for k in range(5):
        bar((k - 2) * 0.867, 3.121, 0.201, 0.862, 0.704, 0.037, STONE, 0.009)
    if i in (1, 4):
        sign(m, center + Y * 3.11 + n * 0.248, u)
    else:
        for x in [-1.8, -0.9, 0, 0.9, 1.8]:
            for y in [2.91, 3.34]:
                p = center + x * u + y * Y + n * 0.224
                m.disc(p, u * 0.024, Y * 0.024, SHADE)
    # Skew toward the head, with a limestone arris and
    # course lines.
    a = radial(i * SIXTH)
    tangent = np.cross(Y, a)

    def pier(h):
        return 4.14 * a + h * Y + tangent * (h - 2.67) * 0.294

    for j in range(5):
        y = j * 0.54
        p, q = pier(max(0.09, y)), pier(y + 0.55)
        m.beam(p, q, 0.563, 0.544, STONE, 0.048)
        if j:
            m.beam(p, p + 0.019 * Y, 0.588, 0.571, "9a887a", 0.045)
    # Surface-mounted bronze lanterns with a narrow warm diffuser.
    for s in SIDES:
        x = s * 1.31
        bar(x, 2.602, -0.08, 0.386, 0.12, 0.23, IRON, 0.019)
        bar(x, 2.54, -0.08, 0.289, 0.05, 0.181, "ffe6aa", 0.01, 2)
    # Leave the main approach open so the lift is visible at rider height.
    # Glazed side bays catch a simplified reflection of the park and sky.
    if i in (1, 4):
        return
    for j in range(5):
        x = (j - 2) * 0.766
        p = center + u * x - n * 0.326
        for y, h, c, d in [
            (0.103, 0.49, "405765", 0.66),
            (0.593, 0.88, "456d73", 0.79),
            (1.473, 1.145, "7299a2", 0.56),
        ]:
            a, b = p - u * 0.382 + y * Y, p + u * 0.382 + y * Y
            m.face([a, b, b + h * Y, a + h * Y], c, shade=[d, d * 0.91, 0.94, 1])
            m.face([b, a, a + h * Y, b + h * Y], BLUE)
        for v, w in [(0.16, 0.088), (0.33, 0.028)]:
            a = p + n * 0.006 + Y * 1.68 + u * (v - 0.49)
            b = a + Y * 0.923 + u * 0.349
            m.face(
                [a, a + u * w, b + u * w, b],
                "9fadab",
                shade=[0.49, 0.49, 0.94, 0.94],
            )
        bar(x, 1.427, -0.314, 0.76, 0.025, 0.036, RIM)
    for j in range(6):
        p = center + u * ((j - 2.5) * 0.766) - n * 0.321
        m.beam(p + 0.1 * Y, p + 2.68 * Y, 0.079, 0.079, IRON, 0.009)
    bar(0, 0.216, -0.316, 3.96, 0.239, 0.151, BLUE, 0.018)
    bar(0, 2.61, -0.316, 3.96, 0.186, 0.151, IRON, 0.013)


def plaza(m):
    # Low relief scored into the existing apron without raising its surface.
    m.disc(0 * X, 8 * X, 8 * Z, SHADE, 128)
    for i in range(128):
        a, b = radial(i * tau / 128), radial((i + 1) * tau / 128)
        m.face([a * 8, b * 8, b * 8 + Y * 0.1, a * 8 + Y * 0.1], SHADE)
        for j, (r, t, c) in enumerate(
            [
                (0, 3.28, "8c827a"),
                (3.28, 4.42, "a19888"),
                (4.42, 4.58, "bdb8a7"),
                (4.58, 6.22, "a3978a"),
                (6.22, 6.30, WARM),
                (6.30, 7.78, "a29889"),
                (7.78, 8, STONE),
            ]
        ):
            pts = [r * a, t * a, t * b, r * b] if j else [r * a, t * a, t * b]
            m.face(np.array(pts) + Y * 0.1, c, shade=m.rng.uniform(0.87, 1.02))


def generate(path):
    doc, buf = read_glb(path)
    mesh = Tower()
    for fn in (plaza, plinth, stair, lift, deck, shell, roof):
        fn(mesh)
    assert 50000 <= len(mesh.faces) + 216 <= 85136, len(mesh.faces)
    v = np.array(mesh.vertices, dtype="<f4")
    indices = np.array(mesh.faces, dtype="<u4")
    assert np.isfinite(v).all()
    p, q, r = v[indices, :3].transpose(1, 0, 2)
    faces = np.cross(q - p, r - p)
    assert (np.sum(faces * v[indices[:, 0], 3:6], axis=1) > 1e-9).all()
    assert np.allclose(np.linalg.norm(v[:, 3:6], axis=1), 1.0)
    assert np.allclose((v[:, 3:6] * v[:, 8:11]).sum(axis=1), 0, atol=1e-6)
    (primitive,) = next(m["primitives"] for m in doc["meshes"] if m["name"] == NAME)
    attrs = primitive["attributes"]
    assert np.array_equal(v[:, :3].min(0), [-8, 0, -8]), v[:, :3].min(0)
    assert np.array_equal(v[:, :3].max(0), [8, np.float32(TOP), 8]), v[:, :3].max(0)
    if "COLOR_0" not in attrs:
        i = len(doc["accessors"])
        attrs["COLOR_0"] = i
        doc["accessors"].append(
            {"bufferView": i, "componentType": 5121, "type": "VEC4", "normalized": True}
        )
        doc["bufferViews"].append({"buffer": 0, "target": 34962})
    updates = {
        attrs["POSITION"]: v[:, :3],
        attrs["NORMAL"]: v[:, 3:6],
        attrs["TEXCOORD_0"]: v[:, 6:8],
        attrs["TANGENT"]: v[:, 8:12],
        attrs["COLOR_0"]: v[:, 12:].astype("u1"),
        primitive["indices"]: indices.ravel(),
    }
    out = bytearray()
    for i, acc in enumerate(doc["accessors"]):
        assert acc["bufferView"] == i
        if i in updates:
            payload = updates[i].tobytes()
            acc["count"] = len(updates[i])
        else:
            payload = raw(doc, buf, i)
        assert len(payload) % 4 == 0
        doc["bufferViews"][i].update(byteOffset=len(out), byteLength=len(payload))
        out.extend(payload)
    doc["buffers"][0]["byteLength"] = len(out)
    doc["asset"]["generator"] = "build_sunday_honor.py"
    doc["extras"].pop("b39_louvers", None)
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    return (
        struct.pack(
            "<4sIII4s", b"glTF", 2, 28 + len(header) + len(out), len(header), b"JSON"
        )
        + header
        + struct.pack("<I4s", len(out), b"BIN\0")
        + out
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    path = args.directory / (NAME + ".glb")
    output = generate(path)
    if args.check:
        assert output == path.read_bytes(), "Regeneration differs"
        print("Rebuild and geometry checks passed:", path)
    else:
        install(path, output)
        print(path)
