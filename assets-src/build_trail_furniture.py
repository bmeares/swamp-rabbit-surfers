"""Rebuild the visible meshes of seven Sunday Rides park props (Python + NumPy).

Run python assets-src/build_trail_furniture.py [output_directory] after the
original street and pocket park exports. The shipped GLBs are also valid
templates. Retain their collision bytes, local transforms, markers, atlas
aliases and material settings. Like Market Days, all colour and contact
shade live on one opaque surface. Coordinates are metres, Y up and -Z front.
"""

import argparse
import json
import struct
from math import cos, pi, sin
from pathlib import Path
from tempfile import NamedTemporaryFile

import numpy as np
from build_market_days import LAMP, Model, X, Y, Z, angles, frame, occlusion, rgb, unit
from validate_assets import read_glb

PROPS = Path(__file__).resolve().parents[1] / "game/assets/v2/props"
IRON, PINE, ENAMEL, TURQUOISE = "213c3d", "18534e", "237568", "34a295"
BRONZE, BRASS, HONEY, CREAM = "98562c", "eda744", "ffcf68", "fff0cc"
OAK, MAPLE, CEDAR, BARK = "c67c44", "e59b54", "a45532", "733e2e"
STEEL, INK, SKY, POPPY = "a3c3c6", "233039", "459cb7", "e66139"
SIDES = (-1, 1)


def shades(c, values):
    return rgb(c) * np.array(values)[:, None]


def pipe(m, points, radii, c, axis, n=8, caps=False):
    """Swept casting in a plane. The fixed axis prevents twisting on bends."""
    path = np.array(points)
    direction = unit(np.diff(path, axis=0))
    along = unit(np.vstack((direction[0], direction[1:] + direction[:-1], direction[-1])))
    radial = (
        axis * np.cos(angles(n))[:, None] + np.cross(along, axis)[:, None, :] * np.sin(angles(n))[:, None]
    )
    rings = path[:, None, :] + radial * np.broadcast_to(radii, len(path))[:, None, None]
    cols = np.broadcast_to(rgb(c), path.shape)
    m.patch(rings, cols[:, None, :], radial, True, normals=radial)
    if caps:
        m.face(rings[0], cols[0], -along[0])
        m.face(rings[-1], cols[-1], along[-1])


def timber(m, a, b, w, h, c, across=X, bevel=0.014):
    """Chamfered square-section beam, width along 'across'."""
    d = unit(np.subtract(b, a))
    v = np.cross(d, across)
    u = w / 2
    t = h / 2
    k = min(bevel, u * 0.6, t * 0.6)
    profile = [
        (u, t - k),
        (u - k, t),
        (-u + k, t),
        (-u, t - k),
        (-u, k - t),
        (k - u, -t),
        (u - k, -t),
        (u, k - t),
    ]
    offset = np.array([x * across + y * v for x, y in profile])
    normals = unit(
        np.array(
            [
                np.sign(x) * across * (1 if abs(x) == u else 0.18)
                + np.sign(y) * v * (1 if abs(y) == t else 0.18)
                for x, y in profile
            ]
        )
    )
    colour = rgb(c) * (1 + 0.12 * normals[:, 1:2])
    m.patch([a + offset, b + offset], colour, offset, True, normals=np.broadcast_to(normals, (2, 8, 3)))
    m.face(a + offset, rgb(c) * 0.80, -d)
    m.face(b + offset, rgb(c) * 0.84, d)


def stud(m, p, n, r=0.017, c=BRASS):
    m.lathe(
        p,
        n,
        np.array([(-0.12, 1), (0.17, 1), (0.48, 0.64)]) * r,
        shades(c, [0.56, 0.90, 1.17]),
        7,
        caps=False,
    )
    a, b, d = frame(n)
    m.face([p + r * (0.48 * d + 0.64 * (a * cos(t) + b * sin(t))) for t in angles(7)], rgb(c) * 1.12, d)


def plank(m, center, length, width, depth, c, bolt, seed, normal=Y, crown=0):
    """Rounded end grain, eased upper lip, recessed screws and tapered grain."""
    face = np.asarray(center)
    side = np.cross(X, normal)
    half = length / 2
    w = width / 2
    k = 0.012

    # End bands are darker than the middle, as on the Falls overlook bench.
    def surface(x, y, z=0):
        return face + x * X + y * side + z * normal

    rows, ns = [], []
    sections = [
        (-half, 0.016),
        (-half + 0.022, 0),
        (-half + 0.09, 0),
        (half - 0.09, 0),
        (half - 0.022, 0),
        (half, 0.016),
    ]
    if crown:
        sections[3:3] = [(-0.58, 0), (-0.33, 0), (0, 0), (0.33, 0), (0.58, 0)]
    for x, inset in sections:
        low = -w + inset
        hi = w - inset + crown * max(0, 1 - (x / 0.69) ** 2) ** 2
        edge = 0.009 if inset else 0
        outline = [
            (low + k, -edge),
            (hi - k, -edge),
            (hi, -k - edge),
            (hi, k - depth + edge),
            (hi - k, edge - depth),
            (low + k, edge - depth),
            (low, k - depth + edge),
            (low, -k - edge),
        ]
        rows.append([surface(x, y, z) for y, z in outline])
        ns.append(
            [
                unit(y * side + z * normal + np.sign(x) * inset * 33 * X)
                for y, z in [
                    (-0.18, 1),
                    (0.18, 1),
                    (1, 0.20),
                    (1, -0.20),
                    (0.16, -1),
                    (-0.16, -1),
                    (-1, -0.2),
                    (-1, 0.2),
                ]
            ]
        )
    cols = shades(c, [1.09, 1.04, 0.93, 0.78, 0.64, 0.64, 0.76, 0.95])[None, :, :]
    tint = np.array([0.80 if i else 1 - 0.07 * abs(x) / half for x, i in sections])
    m.patch(rows, cols * tint[:, None, None], np.array(ns), True, normals=np.array(ns))
    m.face(rows[0], rgb(c) * 0.72, -X)
    m.face(rows[-1], rgb(c) * 0.72, X)
    for s in SIDES:
        stud(m, surface(s * bolt, 0), normal, 0.015625, BRONZE)
    rng = np.random.default_rng(seed)
    if seed % 3 == 1:
        origin = surface(rng.uniform(-0.50, 0.50), rng.uniform(-0.24, 0.24) * w, 0.0016)
        growth = np.array(
            [(0.049 * cos(t) + 0.018 * sin(t) ** 2) * X + 0.010 * sin(t) * side for t in angles(12)]
        )
        m.patch(
            [origin + growth, origin + 0.68 * growth + 0.0004 * normal],
            rgb(c) * 0.83,
            normal,
            True,
            normals=np.broadcast_to(normal, (2, 12, 3)),
        )
        m.face(origin + 0.68 * growth + 0.0004 * normal, rgb(c) * 1.07, normal)
        m.face(origin + 0.42 * growth + 0.001 * normal, rgb(c) * 0.82, normal)
    for j in range(5):
        x = rng.uniform(-0.61, 0.61) * half
        y = rng.uniform(-0.55, 0.55) * w
        span = rng.uniform(0.09, 0.25)
        off = rng.uniform(-0.005, 0.005)

        def point(u, v, x=x, y=y, span=span, off=off):
            return surface(x + u * span, y + v + off * u, 0.0013)

        m.face(
            [point(-1, 0), point(-0.18, 0.004), point(1, 0), point(0.17, -0.0025)],
            rgb(c) * (0.89 if j % 2 else 1.135),
            normal,
        )


def rabbit(m, p, n, radius):
    """Ivory rabbit in low relief on an enamel medallion."""
    u, v, d = frame(n)

    def at(x, y, z):
        return p + radius * (x * u + y * v + z * d)

    m.lathe(
        p,
        d,
        np.array([(-0.14, 0.91), (0.01, 1), (0.10, 0.915), (0.11, 0.80)]) * radius,
        [rgb(c) for c in (BRONZE, BRASS, HONEY, PINE)],
        18,
    )
    for x, y, w, h, a in [
        (-0.18, -0.19, 0.37, 0.25, -0.16),
        (0.22, 0.015, 0.23, 0.24, 0.0),
        (0.046, 0.35, 0.097, 0.35, 0.52),
        (0.3, 0.38, 0.093, 0.31, -0.08),
        (-0.54, -0.095, 0.126, 0.12, 0),
    ]:
        ring = [
            at(
                x + w * cos(t) * cos(a) - h * sin(t) * sin(a),
                y + w * cos(t) * sin(a) + h * sin(t) * cos(a),
                0.13,
            )
            for t in angles(9)
        ]
        # Use separate relief heights at the overlaps between ears and head.
        front = np.array(ring) + d * radius * (0.04 + w * 0.16)
        m.patch(
            [np.array(ring) - d * radius * 0.04, front],
            rgb(CREAM) * 0.83,
            np.array(ring) - at(x, y, 0.13),
            True,
        )
        m.face(front, CREAM, d)
    stud(m, at(0.294, 0.08, 0.20), n, 0.043 * radius, INK)


def bench(m):
    # The contact plane is 1 cm below the seat markers, as on the original.
    for j, c in enumerate([OAK, MAPLE, "da8a49", "dd8f52", "cc763e"]):
        plank(
            m, (0, [0.514, 0.52, 0.52, 0.52, 0.525][j], -0.269 + j * 0.132), 1.95, 0.122, 0.062, c, 0.789, j
        )
    normal = unit(0.16 * Y - Z)
    for j, c in enumerate(["b5683b", "c67643", "d38349", "d58a52", "df9052"]):
        p = (0, 0.607 + j * 0.104, 0.266 + j * 0.01664)
        plank(m, p, 1.95, 0.093, 0.067, c, 0.789, 10 + j, normal, 0.060984 if j == 4 else 0)
    rabbit(m, np.array([0, 1.045, 0.326]), normal, 0.065)
    for s in SIDES:
        x = s * 0.789
        for sign in SIDES:
            z = sign * 0.235
            m.block((x, 0.024, z), (0.196, 0.048, 0.17), IRON, 0.034, 0.009, 1)
            for t in SIDES:
                stud(m, np.array([x + 0.069 * t, 0.048, z]), Y, 0.015)
            m.lathe(
                (x, 0, z),
                Y,
                [(0.035, 0.068), (0.068, 0.068), (0.084, 0.053), (0.106, 0.052)],
                [rgb(c) for c in (IRON, PINE, ENAMEL, BRASS)],
                9,
            )
            pipe(
                m,
                [(x, 0.097, z), (x, 0.19, z * 0.96), (x, 0.309, z * 0.74), (x, 0.412, z * 0.49)],
                [0.055, 0.044, 0.046, 0.065],
                PINE,
                X,
                9,
            )
        pipe(
            m,
            [
                (x, 0.417, -0.309),
                (x, 0.414, -0.25),
                (x, 0.41, 0.165),
                (x, 0.423, 0.276),
                (x, 0.475, 0.344),
                (x, 0.592, 0.366),
                (x, 1.049, 0.426766),
            ],
            [0.034, 0.05, 0.055, 0.054, 0.043, 0.042, 0.043],
            PINE,
            X,
            10,
            True,
        )
        # Continuous rolled arm returns to the casting below the seat.
        pipe(
            m,
            [
                (x, 0.421, -0.156),
                (x, 0.522, -0.222),
                (x, 0.631, -0.271),
                (x, 0.703, -0.265),
                (x, 0.754, -0.226),
                (x, 0.777, -0.157),
                (x, 0.781, 0.066),
                (x, 0.776, 0.162),
                (x, 0.736, 0.233),
                (x, 0.675, 0.286),
            ],
            [0.045, 0.036, 0.033, 0.036, 0.04, 0.043, 0.044, 0.039, 0.035, 0.042],
            ENAMEL,
            X,
            10,
        )
        for z in [-0.135, 0.125]:
            m.lathe((x, 0.78, z), Z, [(-0.01, 0.045), (0.009, 0.045)], BRASS, 10, caps=False)
        stud(m, np.array([x + s * 0.05, 0.414, 0]), s * X, 0.031)
        stud(m, np.array([x, 0.417, -0.309]), -Z, 0.022)
        for z in [-0.235, 0.235]:
            m.lathe((x, 0, z), Y, [(0.088, 0.055), (0.103, 0.055)], BRASS, 9)
    m.rod((-0.789, 0.395, 0), (0.789, 0.395, 0), 0.041, IRON, 8)


def picnic_table(m):
    for j, c in enumerate(["bd693b", "db8747", "e29a55", "cc7540", "da874a"]):
        plank(m, (0, 0.8225, (j - 2) * 0.145), 2.25, 0.135, 0.070, c, 0.75, 25 + j)
    for s in SIDES:
        for j, c in enumerate(["d68649", "e5954a"]):
            plank(m, (0, 0.49, s * (0.66 + j * 0.14)), 2.25, 0.13, 0.065, c, 0.75, 40 + j + 3 * s)
        x = s * 0.75
        timber(m, (x, 0.361, -0.84), (x, 0.361, 0.84), 0.133, 0.13, PINE)
        timber(m, (x, 0.692, -0.336), (x, 0.692, 0.336), 0.14, 0.121, CEDAR)
        timber(m, (x, 0.39, 0), (s * 0.20, 0.71, 0), 0.09, 0.09, OAK, Z)
        for t in SIDES:
            z = 0.67 * t
            timber(m, (x, 0.04, z), (x, 0.722, 0.168 * t), 0.11, 0.127, OAK)
            m.block((x, 0.033, z), (0.178, 0.066, 0.21), PINE, 0.028, 0.01, 1)
            timber(m, (x, 0.054, z - 0.010 * t), (x, 0.137, z - 0.071 * t), 0.136, 0.15, ENAMEL)
            stud(m, np.array([x, 0.361, 0.84 * t]), t * Z, 0.024)
            for h, offset in [(0.69, 0.21), (0.36, 0.428), (0.36, 0.73)]:
                p = np.array([x + 0.071 * s, h, offset * t])
                m.rod(p - X * s * 0.012, p + X * s * 0.009, 0.038, IRON, 10, True)
                stud(m, p + X * s * 0.009, s * X, 0.026)
            timber(m, (x, 0.31, z * 0.78), (x, 0.406, z * 1.17), 0.092, 0.063, ENAMEL)
    timber(m, (-0.77, 0.687, 0), (0.77, 0.687, 0), 0.13, 0.11, CEDAR, Z)


def bike_rack(m):
    # The raised bicycle sits high enough for a lock to pass underneath.
    arc = [(0.38 * cos(t), 0.59 + 0.38 * sin(t), 0) for t in np.linspace(0, pi, 21)]
    pipe(m, [(0.38, 0.05, 0), *arc, (-0.38, 0.05, 0)], 0.041, ENAMEL, Z, 12)
    for s in SIDES:
        p = s * 0.38 * X
        m.block(p + 0.021 * Y, (0.18, 0.042, 0.22), IRON, 0.047, 0.01, 2)
        m.lathe(
            p,
            Y,
            [(0.04, 0.068), (0.068, 0.068), (0.081, 0.054), (0.122, 0.05), (0.134, 0.042)],
            [rgb(c) for c in (IRON, PINE, TURQUOISE, ENAMEL, IRON)],
            12,
        )
        for t in SIDES:
            stud(m, p + 0.042 * Y + t * 0.083 * Z, Y, 0.016, BRASS)
        m.lathe(
            p,
            Y,
            [(0.149, 0.042), (0.165, 0.043), (0.226, 0.043), (0.238, 0.042)],
            [rgb(c) for c in (BRASS, HONEY, HONEY, BRASS)],
            12,
        )
        for y in [0.545, 0.632]:
            m.lathe(p, Y, [(y, 0.045), (y + 0.024, 0.045)], PINE, 12)
    m.rod((-0.38, 0.577, 0), (0.38, 0.577, 0), 0.026, PINE, 9)
    for s in SIDES:
        t = np.linspace(0, 2 * pi, 15)
        tire = np.array([0.147 * s + 0.092 * np.cos(t), 0.687 + 0.092 * np.sin(t), np.zeros_like(t)]).T
        pipe(m, tire, 0.014, BRASS, Z, 6)
        m.rod((s * 0.147, 0.687, -0.021), (s * 0.147, 0.687, 0.021), 0.024, CREAM, 8, True)
    for points in [
        [(-0.147, 0.687), (-0.04, 0.789), (0.014, 0.687), (-0.147, 0.687)],
        [(0.014, 0.687), (0.113, 0.79), (-0.04, 0.789), (-0.055, 0.82)],
        [(0.147, 0.687), (0.106, 0.823), (0.143, 0.838)],
        [(-0.087, 0.82), (-0.014, 0.82)],
    ]:
        pipe(m, [(x, y, 0) for x, y in points], 0.013, HONEY, Z, 7, True)


def park_swing_set(m):
    # Logan Park's lime supports, tangerine crossbar and dark blue deck.
    lime, blue = "9abd3c", "296986"
    m.rod((-2.09, 2.8, 0), (2.09, 2.8, 0), 0.075, "f59627", 12)
    for s in SIDES:
        x = 2 * s
        m.block((x, 2.754, 0), (0.253, 0.242, 0.218), lime, 0.056, 0.027, 2, X)
        m.lathe(
            (x, 2.779, 0),
            s * X,
            [(0.105, 0.09), (0.141, 0.09), (0.16, 0.071)],
            [rgb(PINE), rgb(ENAMEL), rgb(TURQUOISE)],
            12,
        )
        for t in SIDES:
            z = 1.30 * t
            foot = np.array([x, 0.04, z])
            v = unit([0, 2.76, -z])
            m.block((x, 0.032, z), (0.20, 0.064, 0.20), PINE, 0.039, 0.01, 1)
            m.lathe(
                foot,
                v,
                [
                    (-0.006, 0.081),
                    (0.19, 0.081),
                    (0.21, 0.07),
                    (0.26, 0.065),
                    (1.365, 0.065),
                    (2.88, 0.065),
                    (2.934, 0.083),
                    (3.024, 0.083),
                ],
                [rgb(c) for c in [PINE, ENAMEL, HONEY, BRASS, lime, "b6d145", HONEY, BRASS]],
                10,
            )
            m.lathe(foot, v, [(1.357, 0.078), (1.464, 0.078)], blue, 10)
            stud(m, foot + v * 1.41 + s * 0.075 * X, s * X, 0.028)
        m.rod((x, 1.315, -0.70), (x, 1.315, 0.70), 0.047, blue, 9)
    for s in SIDES:
        cx = 0.8 * s
        for t in SIDES:
            x = cx + 0.267 * t
            m.lathe(
                (x, 2.789, 0),
                X,
                [(-0.069, 0.083), (-0.05, 0.086), (0.05, 0.086), (0.069, 0.083)],
                [rgb(v) for v in (IRON, ENAMEL, ENAMEL, IRON)],
                10,
            )
            m.block((x, 2.677, 0), (0.084, 0.124, 0.095), INK, 0.026, 0.01, 1)
            stud(m, np.array([x, 2.671, -0.048]), -Z, 0.029, HONEY)
            # Pinch guards around the lower chain, with turned ferrules.
            o = np.array([x, 0, 0])
            m.lathe(
                o,
                Y,
                [(0.55, 0.029), (0.61, 0.031), (0.65, 0.023), (1.40, 0.023), (1.43, 0.029), (1.475, 0.029)],
                [rgb(v) for v in (STEEL, IRON, BRASS, HONEY, BRASS, IRON)],
                7,
            )
            rings = [(1.468 + i * 0.041, 0.018 if i % 2 else 0.010) for i in range(30)]
            m.lathe(o, Y, rings, [rgb(STEEL if i % 2 else IRON) for i in range(30)], 5, caps=False)
            for u in SIDES:
                m.rod((x, 0.496, u * 0.117), (x, 0.579, 0), 0.014, STEEL, 6)
                stud(m, np.array([x + t * 0.022, 0.502, u * 0.097]), t * X, 0.018)
        # Flat in the middle to meet the seat. Soften and curl up the ends.
        rows = []
        for u in [-0.29, -0.266, -0.21, -0.14, 0.14, 0.21, 0.266, 0.29]:
            lift = max(abs(u) - 0.14, 0) ** 2 * 1.5
            z = 0.17 - max(0, abs(u) - 0.266)
            profile = [
                (-z + 0.017, 0),
                (z - 0.017, 0),
                (z, -0.015),
                (z, -0.053),
                (z - 0.014, -0.075),
                (-z + 0.014, -0.075),
                (-z, -0.053),
                (-z, -0.015),
            ]
            rows.append([(cx + u, 0.5175 + lift + h, w) for w, h in profile])
        col = "398aac" if s == 1 else POPPY
        m.patch(
            rows,
            [rgb(v) for v in [col, col, col, col, INK, INK, col, col]],
            np.array(rows) - [cx, 0.48, 0],
            True,
        )
        m.face(rows[0], INK, -X)
        m.face(rows[-1], INK, X)


def drinking_fountain(m):
    # Fluted cast pedestal, stepped plinth and cantilevered child-height bowl.
    m.lathe(
        (0, 0, 0),
        Y,
        [
            (0, 0.24),
            (0.038, 0.24),
            (0.062, 0.228),
            (0.069, 0.205),
            (0.112, 0.191),
            (0.14, 0.167),
            (0.168, 0.159),
            (0.195, 0.146),
            (0.702, 0.146),
            (0.731, 0.156),
            (0.755, 0.164),
            (0.798, 0.164),
            (0.838, 0.14),
        ],
        [
            rgb(c)
            for c in (
                IRON,
                PINE,
                ENAMEL,
                IRON,
                PINE,
                TURQUOISE,
                BRASS,
                ENAMEL,
                PINE,
                ENAMEL,
                BRASS,
                PINE,
                IRON,
            )
        ],
        24,
    )
    for t in angles(16):
        v = X * cos(t) + Z * sin(t)
        m.lathe(
            0.146 * v,
            Y,
            [(0.186, 0.005), (0.219, 0.014), (0.679, 0.014), (0.718, 0.005)],
            [rgb(c) for c in [PINE, ENAMEL, TURQUOISE, PINE]],
            6,
            caps=False,
        )
    timber(m, (0.112, 0.549, 0), (0.423, 0.549, 0), 0.13, 0.125, PINE, Z)
    pipe(
        m,
        [(0.128, 0.321, 0), (0.201, 0.418, 0), (0.298, 0.478, 0), (0.415, 0.516, 0)],
        [0.05, 0.036, 0.038, 0.055],
        ENAMEL,
        Z,
    )
    m.lathe(
        0.42 * X,
        Y,
        [(0.505, 0.058), (0.526, 0.075), (0.547, 0.08), (0.595, 0.08)],
        [rgb(v) for v in (IRON, BRASS, PINE, ENAMEL)],
        12,
    )
    # Water-drop relief on the front access plate.
    o = 0.467 * Y - 0.156 * Z
    m.lathe(
        o,
        -Z,
        [(-0.044, 0.091), (0.008, 0.094), (0.018, 0.087), (0.019, 0.074)],
        [rgb(c) for c in [IRON, BRASS, HONEY, PINE]],
        18,
    )
    m.fruit(o - 0.024 * Z - 0.009 * Y, (0.032, 0.033, 0.009), "80deda", 9)
    m.face([o - 0.026 * Z + x * X + y * Y for x, y in [(-0.031, 0), (0.031, 0), (0, 0.055)]], "92e5dd", -Z)
    for x, y in [(0, 0.93), (0.42, 0.69)]:
        p = x * X + y * Y
        # Return the rolled rim into the basin and slope to a recessed strainer.
        profile = [
            (-0.126, 0.076),
            (-0.114, 0.135),
            (-0.081, 0.183),
            (-0.034, 0.21),
            (-0.016, 0.213),
            (-0.014, 0.229),
            (0, 0.238),
            (0.014, 0.232),
            (0.018, 0.213),
            (0.008, 0.202),
            (-0.019, 0.193),
            (-0.057, 0.163),
            (-0.081, 0.092),
            (-0.084, 0.045),
        ]
        m.lathe(
            p,
            Y,
            profile,
            [
                rgb(c)
                for c in [
                    IRON,
                    PINE,
                    ENAMEL,
                    TURQUOISE,
                    IRON,
                    "798b91",
                    STEEL,
                    "e5e8d4",
                    CREAM,
                    "adc7cc",
                    "769399",
                    "92aeb1",
                    STEEL,
                    IRON,
                ]
            ],
            24,
        )
        m.lathe(p, Y, [(-0.085, 0.043), (-0.079, 0.041)], INK, 12)
        for dx in [-0.019, 0, 0.019]:
            m.rod(p + dx * X - 0.078 * Y - 0.029 * Z, p + dx * X - 0.078 * Y + 0.029 * Z, 0.0045, STEEL, 5)
        m.lathe(
            p - 0.163 * Z,
            Y,
            [(-0.067, 0.042), (0.021, 0.044), (0.034, 0.029)],
            [rgb(IRON), rgb(STEEL), rgb(CREAM)],
            10,
        )
        pipe(
            m,
            [
                p + a * Y + b * Z
                for a, b in [
                    (0.028, -0.163),
                    (0.092, -0.163),
                    (0.121, -0.151),
                    (0.134, -0.123),
                    (0.134, -0.10),
                    (0.134, -0.08),
                    (0.121, -0.052),
                    (0.101, -0.04),
                ]
            ],
            0.024,
            STEEL,
            X,
            12,
            True,
        )
        m.rod(p + 0.100 * Y - 0.04 * Z, p + 0.103 * Y - 0.041 * Z, 0.015, INK, 9, True)
        # Wide brass palm button, read from both standing and seated heights.
        m.lathe(
            p - 0.072 * Y,
            -Z,
            [(0.16, 0.052), (0.195, 0.052), (0.203, 0.045), (0.212, 0.042), (0.221, 0.035)],
            [rgb(c) for c in (IRON, ENAMEL, BRONZE, BRASS, HONEY)],
            14,
        )


def book(m, x, w, h, c, tilt, band):
    """An actual binding and cream page block, visible inside the cabinet."""
    up = Y * cos(tilt) + X * sin(tilt)
    across = X * cos(tilt) - Y * sin(tilt)
    p = x * X + Y * (1.255 + 0.5 * w * abs(sin(tilt))) - 0.173 * Z
    timber(m, p, p + up * h, w, 0.070, c, across, 0.009)

    def span(a, b, width, z, depth, colour):
        timber(m, p + a * up + z * Z, p + b * up + z * Z, width, depth, colour, across, 0.002)

    span(0.008, h - 0.008, w - 0.012, 0.108, 0.168, CREAM)
    for side in SIDES:
        o = p + side * across * (w * 0.5 - 0.003) + 0.11 * Z
        timber(m, o, o + up * h, 0.006, 0.19, c, across, 0.0015)
    for y in [0.03, h - 0.044, h - 0.028]:
        span(y, y + 0.007, w - 0.012, -0.035, 0.005, band)
    span(h * 0.51, h * 0.72, w * 0.59, -0.035, 0.004, band)
    span(h * 0.56, h * 0.67, w * 0.30, -0.038, 0.003, c)


def little_free_library(m):
    # A tiny painted Greenville porch, down to the shiplap and brass hinges.
    m.block((0, 0.058, 0), (0.256, 0.116, 0.256), PINE, 0.044, 0.014, 2)
    timber(m, (0, 0.095, 0), (0, 1.15, 0), 0.176, 0.176, OAK)
    for y in [0.154, 0.93, 1.102]:
        m.block((0, y, 0), (0.211, 0.06, 0.211), CEDAR, 0.019, 0.009, 1)
    for s in SIDES:
        timber(m, (s * 0.054, 0.895, 0), (s * 0.278, 1.142, 0), 0.098, 0.072, MAPLE, Z)
    m.block((0, 1.159, 0), (0.823, 0.085, 0.545), PINE, 0.048, 0.014, 2)
    m.block((0, 1.218, 0), (0.795, 0.074, 0.521), HONEY, 0.042, 0.012, 1)
    m.block((0, 1.554, 0.187), (0.69, 0.619, 0.081), IRON, 0.023, 0.006, 1)
    for s in SIDES:
        for j in range(6):
            y = 1.302 + j * 0.099
            m.block((s * 0.32, y, 0), (0.078, 0.097, 0.426), ENAMEL if j % 2 else "297e6e", 0.012, 0.006, 1)
        for z in [-0.196, 0.196]:
            timber(m, (s * 0.353, 1.242, z), (s * 0.353, 1.87, z), 0.062, 0.056, TURQUOISE, Z, 0.008)
        timber(m, (s * 0.317, 1.246, -0.24), (s * 0.317, 1.837, -0.24), 0.071, 0.066, CREAM)
    for y in [1.247, 1.824]:
        m.block((0, y, -0.24), (0.718, 0.067, 0.067), CREAM, 0.014, 0.008, 1)
    # Two piles of books with a leaning edition in the open gap.
    for i, (x, h, c, a) in enumerate(
        [
            (-0.25, 0.419, POPPY, 0),
            (-0.182, 0.365, SKY, 0),
            (-0.114, 0.388, HONEY, 0),
            (-0.047, 0.329, "a54961", 0),
            (0.092, 0.412, "48aa86", -0.25),
            (0.199, 0.363, "47628d", 0),
            (0.26, 0.456, "e5933e", 0),
        ]
    ):
        book(m, x, 0.061, h, c, a, CREAM if i != 2 else BARK)
    for y in [1.344, 1.71]:
        m.block((0.32, y, -0.274), (0.074, 0.048, 0.012), BRONZE, 0.007, 0.004, 1, Z)
        m.rod((0.353, y - 0.041, -0.279), (0.353, y + 0.041, -0.279), 0.014, BRASS, 8, True)
        stud(m, np.array([0.303, y, -0.28]), -Z, 0.009)
    m.lathe(
        (-0.318, 1.524, -0.269),
        -Z,
        [
            (0, 0.042),
            (0.016, 0.038),
            (0.024, 0.017),
            (0.043, 0.017),
            (0.05, 0.031),
            (0.063, 0.03),
            (0.072281, 0.022),
        ],
        [rgb(c) for c in [BRONZE, BRASS, IRON, BRONZE, BRASS, HONEY, BRASS]],
        12,
    )
    m.block((0, 1.89, 0), (0.797, 0.085, 0.536), PINE, 0.027, 0.014, 2)
    for s in SIDES:
        z = 0.232 * s
        m.face([(-0.433, 1.909, z), (0.433, 1.909, z), (0, 2.236, z)], ENAMEL, s * Z)
        # A little open book under the peak.
        for t in SIDES:
            p = np.array([0, 1.962, z + 0.003 * s])
            q = p + 0.094 * t * X + 0.022 * Y
            mid = p + 0.042 * t * X + 0.022 * Y + 0.011 * s * Z
            m.patch([[p, mid, q], [p + 0.076 * Y, mid + 0.082 * Y, q + 0.077 * Y]], CREAM, s * Z)
            timber(
                m, p + 0.01 * s * Z - 0.013 * Y, q + 0.01 * s * Z - 0.013 * Y, 0.025, 0.014, HONEY, Z, 0.003
            )
        for t in SIDES:
            timber(m, (0.445 * t, 1.924, 0.275 * s), (0, 2.24, 0.275 * s), 0.066, 0.057, CREAM, Z, 0.009)
        # Three courses of individually lipped red roof boards per pitch.
        slope = s * 0.446 * X - 0.318 * Y
        for i, col in enumerate(["ce4e32", "db5636", "e7633e"]):
            a = 2.235 * Y + i / 3 * slope
            b = 2.235 * Y + (i + 1) / 3 * slope
            timber(m, a, b, 0.638, 0.069, col, Z, 0.008)
            m.block(b + Y * 0.006, (0.048, 0.059, 0.64), "ba422e", 0.014, 0.006, 1)
    m.block((0, 2.248, 0), (0.122, 0.064, 0.64), POPPY, 0.029, 0.01, 2, Z)


def pendant(m, z):
    # The two light markers sit just beneath the opal diffusers.
    p = z * Z
    m.rod(p + Y * 2.837, p + Y * 4.065, 0.018, IRON, 7)
    m.lathe(
        p,
        Y,
        [(2.698, 0.266), (2.729, 0.266), (2.784, 0.139), (2.827, 0.096), (2.906, 0.065)],
        [rgb(c) for c in (BRASS, HONEY, ENAMEL, PINE, IRON)],
        14,
    )
    m.lathe(p, Y, [(2.60, 0.075), (2.627, 0.128), (2.668, 0.143), (2.713, 0.143)], CREAM, 14, LAMP)
    m.lathe(p, Y, [(2.60, 0.055), (2.612, 0.085)], BRONZE, 12)


def picnic_shelter(m):
    # Flat 12 cm landing, fine expansion joints flush with the walk surface.
    m.block((0, 0.059, 0), (6, 0.118, 10), "b79677", 0.14, 0.019, 2)
    for i in range(3):
        for j in range(5):
            m.face(
                [
                    (x + 2 * i - 2, 0.12, z + 2 * j - 4)
                    for x, z in [(-0.981, -0.981), (0.981, -0.981), (0.981, 0.981), (-0.981, 0.981)]
                ],
                "dac1a0" if (i + j) % 2 else "d8bd99",
                Y,
            )
    for s in SIDES:
        x = 2.4 * s
        for z in [-4.35, 0, 4.35]:
            p = x * X + z * Z
            # Sandstone courses and a dressed cap below the cedar posts.
            for i, (h, w, c) in enumerate(
                [
                    (0.134, 0.416, "956d56"),
                    (0.129, 0.39, "ae8566"),
                    (0.127, 0.388, "bd9273"),
                    (0.067, 0.432, "dfb282"),
                ]
            ):
                o = [0.12, 0.254, 0.383, 0.510][i]
                timber(m, p + o * Y, p + (o + h - 0.005) * Y, w, w, c, bevel=0.024)
                if i != 3:
                    m.box(p + (o + h) * Y, (w - 0.043, 0.013, w - 0.043), BARK)
            timber(m, p + 0.55 * Y, p + 2.775 * Y, 0.215, 0.215, OAK, bevel=0.022)
            for y, h, w, c in [
                (0.623, 0.095, 0.25, PINE),
                (0.685, 0.03, 0.233, BRASS),
                (2.53, 0.078, 0.258, PINE),
                (2.602, 0.077, 0.301, CEDAR),
            ]:
                timber(m, p + (y - h * 0.5) * Y, p + (y + h * 0.5) * Y, w, w, c, bevel=0.021)
            for t in SIDES:
                if z * t <= 0:
                    timber(m, p + 2.046 * Y, p + 2.69 * Y + t * 0.681 * Z, 0.145, 0.156, CEDAR)
            timber(m, p + 2.046 * Y, p + 2.715 * Y - 0.714 * s * X, 0.152, 0.154, MAPLE, Z)
            for d in [X * s, Z * (1 if z >= 0 else -1)]:
                stud(m, p + 2.18 * Y + d * 0.107, d, 0.039, BRONZE)
        timber(m, (x, 2.762, -4.908), (x, 2.762, 4.908), 0.225, 0.26, CEDAR)
        timber(m, (x, 2.865, -4.94), (x, 2.865, 4.94), 0.241, 0.064, MAPLE)
        for z in [-4.35, 0, 4.35]:
            timber(m, (x, 2.79, z), (0, 4.109, z), 0.17, 0.184, MAPLE, Z)
            timber(m, (s * 1.55, 2.76, z), (s * 0.42, 3.85, z), 0.12, 0.126, OAK, Z)
            for a in [0.53, 1.46, 2.31]:
                stud(
                    m,
                    np.array([a * s, 2.739, z + 0.11 * np.sign(z or 1)]),
                    Z * np.sign(z or 1),
                    0.045,
                    BRONZE,
                )
        # Tongue-and-groove soffit and a seamed green roof. The eave
        # projects past the collider exactly as on the original shelter.
        ridge = Y * 4.216
        run = 2.959 * s * X - 1.565 * Y
        up = unit(Y + X * s * 0.529)
        for i in range(12):
            a = ridge + run * i / 12
            b = ridge + run * (i + 1) / 12
            mid = (a + b) * 0.5
            timber(
                m,
                mid - 5.001 * Z,
                mid + 5.001 * Z,
                np.linalg.norm(b - a) - 0.008,
                0.084,
                ["bf7441", "c8864d", "cc8b55"][i % 3],
                unit(run),
                0.009,
            )
        a = ridge + 0.057 * up
        b = a + run
        m.face([a - 5.001 * Z, b - 5.001 * Z, b + 5.001 * Z, a + 5.001 * Z], "347369", up)
        for z in np.linspace(-4.75, 4.75, 20):
            m.rod(a + z * Z, b + z * Z, 0.024, "54978a", 5)
        timber(m, (2.946 * s, 2.615, -5.047), (2.946 * s, 2.615, 5.047), 0.146946, 0.157, PINE)
        timber(m, (2.953 * s, 2.566, -5.05), (2.953 * s, 2.566, 5.05), 0.120, 0.036, HONEY, bevel=0.009)
        for t in SIDES:
            timber(m, (0, 4.186, t * 4.987), (s * 2.97, 2.615, t * 4.987), 0.136, 0.166, CREAM, Z)
            timber(m, (0, 4.149, t * 4.916), (s * 2.91, 2.61, t * 4.916), 0.083, 0.21, PINE, Z)
    for z in [-4.35, 0, 4.35]:
        timber(m, (-2.556, 2.745, z), (2.556, 2.745, z), 0.215, 0.207, OAK, Z)
        timber(m, (0, 2.714, z), (0, 4.182, z), 0.193, 0.187, CEDAR)
        d = np.sign(z or 1) * Z
        # A little sunrise on the truss plate above the path.
        for alloy, width, height, offset in [(PINE, 0.283, 0.306, 0.096), (HONEY, 0.204, 0.244, 0.14)]:
            arch = [
                z * Z + 2.718 * Y + width * cos(t) * X + height * sin(t) * Y for t in np.linspace(0, pi, 15)
            ]
            m.patch(
                [np.array(arch) + d * offset, np.array(arch) + d * (offset + 0.048)],
                alloy,
                np.array(arch) - z * Z - 2.718 * Y,
                False,
            )
            m.face(np.array(arch) + d * (offset + 0.048), alloy, d)
        for angle in np.linspace(0.15, pi - 0.15, 7):
            origin = z * Z + 2.719 * Y + d * 0.189
            m.face(
                [
                    origin + 0.09 * (X * cos(angle - delta) + Y * sin(angle - delta))
                    for delta in [-0.135, 0.135]
                ]
                + [origin + 0.19 * (X * cos(angle) + Y * sin(angle))],
                POPPY,
                d,
            )
    timber(m, (0, 4.082, -4.96), (0, 4.082, 4.96), 0.18, 0.205, CEDAR)
    timber(m, (0, 4.257, -5.055), (0, 4.257, 5.055), 0.238, 0.086, PINE, bevel=0.021)
    for s in SIDES:
        pendant(m, 3.5 * s)


def build(create, directory):
    name = create.__name__
    path = PROPS / (name + ".glb")
    doc, old = read_glb(path)
    (visual,) = doc["meshes"][0]["primitives"]
    assert doc["meshes"][0]["name"] == name
    attrs = visual["attributes"]
    position = doc["accessors"][attrs["POSITION"]]
    bounds = np.array([position["min"], position["max"]])
    m = Model()
    create(m)
    vertices, ids = np.unique(np.array(m.vertices).round(7), axis=0, return_inverse=True)
    triangles = ids.ravel()[m.tris]
    pts, normals = vertices[:, :3], vertices[:, 3:6]
    lo, hi = pts.min(0), pts.max(0)
    print(name, len(triangles), "triangles", len(pts), "vertices", lo, hi)
    assert 1000 <= len(triangles) <= 6500 and len(pts) < 65536
    assert np.allclose([lo, hi], bounds, atol=0.00001), bounds
    assert np.allclose(np.linalg.norm(normals, axis=1), 1, atol=0.001)
    a, b, c = pts[triangles].transpose(1, 0, 2)
    face_normals = np.cross(b - a, c - a)
    assert np.min(np.linalg.norm(face_normals, axis=1)) > 1e-9
    assert np.all(np.sum(face_normals * normals[triangles].mean(axis=1), axis=1) > 0)
    tangent = unit(np.cross(normals, np.eye(3)[np.argmin(abs(normals), axis=1)]))
    cell = vertices[:, 9]
    uv = (np.c_[cell % 4, cell // 4] + 0.5) / 4
    # Compensate the ivory atlas swatch and gently cool the ground bounce.
    color = np.clip((vertices[:, 6:9] + 14) / [247, 239, 218], 0, 1) ** 2.4
    color *= 1 - np.clip(1 - pts[:, 1:2] / 0.45, 0, 1) * [0.41, 0.34, 0.24]
    # Keep the whole subject inside Market Days' directional depth maps.
    scale = min(2, 4.68 / np.max(np.linalg.norm(pts - (lo + hi) / 2, axis=1)))
    shade = occlusion((pts - (lo + hi) / 2) * scale, normals, triangles)
    color *= 0.19 + 0.81 * shade

    # The original exports store one accessor per buffer view. Replace only
    # the visual streams and keep every imported collider byte-for-byte.
    views = doc["bufferViews"]
    accessors = doc["accessors"]
    assert len(views) == len(accessors) and all(
        a["bufferView"] == i and "byteStride" not in views[i] for i, a in enumerate(accessors)
    )
    chunks = [old[v["byteOffset"] : v["byteOffset"] + v["byteLength"]] for v in views]
    if "COLOR_0" not in attrs:
        attrs["COLOR_0"] = len(accessors)
        accessors.append(
            {"bufferView": len(views), "componentType": 5121, "type": "VEC4", "normalized": True}
        )
        views.append({"buffer": 0, "target": 34962})
        chunks.append(b"")

    def write(i, values, dtype="<f4"):
        acc = accessors[i]
        acc["count"] = len(values)
        chunks[acc["bufferView"]] = np.asarray(values, dtype=dtype).tobytes()

    write(attrs["POSITION"], pts)
    write(attrs["NORMAL"], normals)
    write(attrs["TEXCOORD_0"], uv)
    write(attrs["TANGENT"], np.c_[tangent, np.ones(len(pts))])
    write(attrs["COLOR_0"], np.c_[np.rint(color * 255), np.full(len(pts), 255)], "u1")
    assert accessors[visual["indices"]]["componentType"] == 5123
    write(visual["indices"], triangles.ravel(), "<u2")
    buf = bytearray()
    for chunk, view in zip(chunks, views):
        view.update(byteOffset=len(buf), byteLength=len(chunk))
        buf.extend(chunk)
        buf.extend(bytes(-len(buf) % 4))
    doc["buffers"][0]["byteLength"] = len(buf)
    doc["asset"]["generator"] = "Sunday Rides / Trail furniture"
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    result = (
        struct.pack("<4sIII4s", b"glTF", 2, len(js) + len(buf) + 28, len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(buf), b"BIN\0")
        + buf
    )
    dest = directory / path.name
    if dest.exists() and dest.read_bytes() == result:
        return
    with NamedTemporaryFile(dir=directory, delete=False) as tmp:
        tmp.write(result)
    Path(tmp.name).chmod(0o644)
    Path(tmp.name).replace(dest)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=PROPS)
    output = parser.parse_args().directory
    output.mkdir(exist_ok=True, parents=True)
    for model in [
        bench,
        picnic_table,
        bike_rack,
        park_swing_set,
        drinking_fountain,
        little_free_library,
        picnic_shelter,
    ]:
        build(model, output)
