"""TD SYNNEX Playground and Greenville Water Splash Pad, Unity Park.

python assets-src/build_sunday_unity_play.py game/assets/v2/landmarks

Requires NumPy. Start from the original Blender exports or a previous build.
Replace only the equipment surface in each GLB. The game owns the spray,
mosaic rings, plaza walks, shade umbrellas, music garden and seasonal finish.
Keep the supplied slides, mounds and jet locations in Godot metres (+Y up).

The swept pickets, pitched timber huts, green chutes and granite worn flat
for sitting draw on the project's Greenville site studies. The carvings and
inlaid river motifs are original. No reference pictures are used as assets.
"""

import argparse
import json
import struct
from itertools import pairwise
from math import cos, exp, pi, sin, tau
from pathlib import Path
from random import Random

import numpy as np
from build_sunday_crossings import X, Y, Z, install, raw
from validate_assets import read_glb

PLAY = "unity_park_playground"
PAD = "unity_park_splash_pad"
# world/market/unity_play.gdshader chooses finishes per vertex from these UV
# cells. Keep complete faces inside one cell, away from quantized boundaries.
AMBER, ROPE, IRON, SAND, CEDAR, IVORY = 0, 2, 3, 5, 6, 7
TURF, LIME, HONEY, RED, WOOD = 8, 9, 10, 13, 14
# At ground level the shader lifts the turf and turns cell 14 into blue rubber.
RIVER = WOOD
SIDES = (-1, 1)
TOP = 7.674870491027832


def unit(v):
    return v / np.linalg.norm(v, axis=-1, keepdims=True)


def cross_plane(d):
    u = unit(np.cross(Z if abs(d[1]) > 0.97 else Y, d))
    return u, np.cross(d, u)


def polar(a):
    return X * cos(a) - Z * sin(a)


def circle(n):
    a = np.arange(n) * tau / n
    return np.cos(a)[:, None], np.sin(a)[:, None]


class PlayMesh:
    """Flat joinery and continuous moulded surfaces in one indexed primitive."""

    def __init__(self):
        self.parts = []
        self.faces = []
        self.count = 0

    def add(self, p, n, u, uv, cell, f):
        v = np.empty((len(p), 12), dtype="<f4")
        v[:, :3], v[:, 3:6], v[:, 8:11], v[:, 11] = p, n, u, 1
        v[:, 6:8] = (np.array((cell % 4, cell // 4)) + 0.11 + 0.78 * uv) * 0.25
        self.parts.append(v)
        self.faces.append(np.asarray(f) + self.count)
        self.count += len(v)

    def face(self, p, cell):
        p = np.asarray(p)
        u = unit(p[1] - p[0])
        n = unit(np.cross(u, p[2] - p[0]))
        uv = (p - p[0]) @ np.stack([u, np.cross(n, u)]).T
        uv = (uv - uv.min(0)) / np.maximum(0.12, np.ptp(uv, axis=0))
        self.add(p, n, u, uv, cell, [(0, k - 1, k) for k in range(2, len(p))])

    def grid(self, points, cell, closed=False, normals=None):
        """Each row follows U. Rows advance along V, U cross V faces out."""
        p = np.array(points)
        h, w = p.shape[:2]
        if closed:
            du = np.roll(p, -1, axis=1) - np.roll(p, 1, axis=1)
        else:
            du = np.gradient(p, axis=1)
        n = unit(np.cross(du, np.gradient(p, axis=0))) if normals is None else normals
        u = unit(du - n * np.sum(du * n, axis=-1, keepdims=True))
        if closed:
            p, n, u = (np.concatenate((v, v[:, :1]), axis=1) for v in (p, n, u))
            w += 1
        a = np.arange(w * h).reshape(h, w)[:-1, :-1].ravel()[:, None]
        f = a + np.array([0, 1, w + 1, 0, w + 1, w])
        uv = np.mgrid[:h, :w][::-1].reshape(2, -1).T / [w - 1, h - 1]
        self.add(*(v.reshape(-1, 3) for v in (p, n, u)), uv, cell, f.reshape(-1, 3))

    def disc(self, p, u, v, cell, n=12):
        c, s = circle(n)
        self.face(p + c * u + s * v, cell)

    def beam(self, a, b, width, depth, cell, bevel=0, cap=True):
        u, v = cross_plane(unit(np.subtract(b, a)))
        x, y = width / 2, depth / 2
        r = bevel
        if r:
            section = [
                (-x + r, -y),
                (x - r, -y),
                (x, -y + r),
                (x, y - r),
                (x - r, y),
                (-x + r, y),
                (-x, y - r),
                (-x, -y + r),
            ]
        else:
            section = [(-x, -y), (x, -y), (x, y), (-x, y)]
        edge = np.asarray(section) @ np.array([u, v])
        self.bridge(a + edge, b + edge, cell, cap)

    def bridge(self, a, b, cell, cap=True):
        if cap:
            self.face(a[::-1], cell)
            self.face(b, cell)
        for j in range(len(a)):
            self.face([a[j - 1], a[j], b[j], b[j - 1]], cell)

    def tube(self, path, r, cell, sides=7, cap=False):
        # Transport a circular section down the curve. The frame stays
        # continuous over vertical rises, sagging spans and tight returns.
        p = np.array(path)
        directions = unit(np.gradient(p, axis=0))
        c, s = circle(sides)
        u = cross_plane(directions[0])[0]
        rows = []
        for q, d, radius in zip(p, directions, np.broadcast_to(r, len(p))):
            u = unit(u - u.dot(d) * d)
            rows.append(q + radius * (c * u + s * np.cross(d, u)))
        self.grid(rows, cell, True)
        if cap:
            self.face(rows[0][::-1], cell)
            self.face(rows[-1], cell)

    def rod(self, a, b, r, cell, sides=8, cap=True):
        self.tube([a, b], r, cell, sides, cap)

    def turn(self, p, profile, n=12, cap=True):
        """Surface of revolution with crisp joints between courses."""
        c, s = circle(n)
        ring = c * X - s * Z
        for (y, r, _), (h, d, cell) in pairwise(profile):
            self.grid([p + y * Y + r * ring, p + h * Y + d * ring], cell, True)
        if cap:
            y, r, cell = profile[-1]
            self.face(p + y * Y + r * ring, cell)

    def arrays(self):
        return np.concatenate(self.parts), np.concatenate(self.faces)


def height(x, z):
    # Same analytical skin as build_unity_play.py and the runtime shader.
    edge = max(0, min(1, (18 - abs(x)) / 3, (14 - abs(z)) / 3))
    return edge * (
        3.7 * exp(-(((x + 5) / 5.8) ** 2) - (z / 6.5) ** 2)
        + 2.25 * exp(-(((x - 7) / 4.5) ** 2) - ((z - 4) / 5) ** 2)
    )


def at(x, z, lift=0):
    return np.array((x, height(x, z) + lift, z))


def ground_post(m, x, z, top, r, cell=WOOD):
    # Seat low posts just under the rendered turf, safely outside the
    # shader's 18 mm grass band. Sink hillside posts into the grade.
    p = at(x, z)
    p[1] += 0.027 if p[1] < 0.13 else -0.13
    m.rod(p, (x, top, z), r, cell, 9, False)
    m.disc(np.array([x, top, z]), -X * r, Z * r, cell, 9)


def stone(m, p, width, depth, rise, rng, seat=False):
    # Hand-split granite. Offset each nearly level seat from its rough
    # foot. The four outermost blocks retain the exact survey extents.
    fixed = seat and (width == 0.75 or depth == 0.6)
    n = 8 if fixed else rng.randrange(7, 11)
    start = 0 if fixed else rng.uniform(0, pi / 2)
    edge = []
    power = rng.uniform(0.63, 0.98)
    for i in range(n):
        jitter = 0 if fixed and i % 2 == 0 else rng.uniform(-0.21, 0.21)
        q = polar(start + tau * (i + jitter) / n)
        edge.append(np.sign(q) * np.abs(q) ** power * [width, 0, depth])
    edge = np.array(edge)
    drift = polar(rng.uniform(0, tau)) * rng.uniform(0.031, 0.109) * depth
    cap = p + Y * rise + drift
    band0 = p + edge * rng.uniform(0.77, 0.924)
    band1 = np.array([p + d + rng.uniform(0.16, 0.44) * Y * rise for d in edge])
    band2 = np.array(
        [
            p
            + d * rng.uniform(0.831, 0.949)
            + drift * 0.29
            + Y * rise * rng.uniform(0.591, 0.879)
            for d in edge
        ]
    )
    band3 = cap + edge * rng.uniform(0.566, 0.744)
    for k, (a, b) in enumerate(pairwise([band0, band1, band2, band3])):
        for i in range(n):
            cell = IRON if not seat and k == 0 else IVORY
            m.face([a[i - 1], a[i], b[i]], cell)
            if seat and k == 2 and rng.random() < 0.18:
                cell = SAND
            m.face([a[i - 1], b[i], b[i - 1]], cell)
    m.face(band3, IVORY)
    if seat and rise < 0.69:
        # Thin seams of quartz just below the worn edge.
        a = polar(rng.uniform(0, pi))
        b = np.cross(Y, a)
        q = cap + Y * 0.003 - 0.17 * a + rng.uniform(-0.09, 0.09) * b
        for j in range(rng.choice((1, 2, 3))):
            t = q + a * rng.uniform(0.064, 0.129) + b * rng.uniform(-0.052, 0.052)
            m.face([q - 0.008 * b, t, q + 0.008 * b], SAND)
            q = t


def fountain_grate(m, p):
    # The nozzle opens at the actual jet_NN. Drain slots fan around it,
    # between a raised metal ring and the dark recess under the vanes.
    m.turn(
        p,
        [
            (0.098, 0.210, None),
            (0.109, 0.178, IVORY),
            (0.112, 0.154, IRON),
            (0.125, 0.145, IRON),
            (0.125, 0.123, IRON),
            (0.112, 0.116, ROPE),
            (0.112, 0.053, ROPE),
            (0.135, 0.044, IRON),
        ],
        16,
        False,
    )
    m.disc(p + 0.135 * Y, 0.044 * X, -0.044 * Z, ROPE, 16)
    for i in range(8):
        a = i * tau / 8
        u = polar(a)
        v = polar(a + pi / 2)
        root = p + 0.048 * u + 0.126 * Y
        tip = p + 0.123 * polar(a + 0.185) + 0.124 * Y
        corners = np.array(
            [root - 0.009 * v, tip - 0.014 * v, tip + 0.014 * v, root + 0.009 * v]
        )
        m.face(corners, IRON)
        for j in (1, 3):
            b, c = corners[j - 1], corners[j]
            m.face([b - Y * 0.013, c - Y * 0.013, c, b], IRON)
        if i % 2 == 0:
            m.disc(p + 0.134 * u + 0.128 * Y, u * 0.007, v * 0.007, IVORY, 6)


def paving(m):
    # WaterBands already lays the teal ceramic work at .113. Fit the joints
    # under those ripples and through the gaps between the sprays. Each joint
    # is cut into the slab, with its floor just below the walking height.
    m.turn(0 * X, [(0, 11, None), (0.069, 11, IVORY), (0.1, 10.98, SAND)], 192, False)
    m.disc(0 * X, 11 * X, 11 * Z, IVORY, 96)
    m.disc(0.1 * Y, 0.376 * X, -0.376 * Z, SAND, 48)
    for ri, ro, count, steps in [
        (0.375, 2.19, 8, 16),
        (2.19, 4.515, 8, 16),
        (4.515, 6.76, 14, 10),
        (6.76, 9.44, 20, 9),
        (9.44, 10.98, 40, 5),
    ]:
        for i in range(count):
            a = (i - 0.5) * tau / count
            b = (i + 0.5) * tau / count

            def ray(angle, offset, y, radii=(ri, ro)):
                d = polar(angle)
                n = polar(angle + pi / 2)
                return [r * d + n * offset + y * Y for r in radii]

            lines = [ray(a, 0, 0.093), ray(a, 0.014, 0.1)]
            lines.extend(ray(a + (b - a) * j / steps, 0, 0.1) for j in range(1, steps))
            lines.extend([ray(b, -0.014, 0.1), ray(b, 0, 0.093)])
            m.grid(lines[1:-1], SAND)
            for e in (lines[:2], lines[-2:]):
                m.grid(e, IVORY)

    # Cut a four-petalled dogwood inside the first full ripple. Trace
    # the contour in stone and turn the narrow metal rim into its notch.
    def arc(a, b, c, d, steps):
        return [
            (1 - t) ** 3 * a
            + 3 * (1 - t) ** 2 * t * b
            + 3 * (1 - t) * t * t * c
            + t**3 * d
            for t in np.linspace(0, 1, steps, endpoint=False)
        ]

    for i in range(4):
        u = polar(i * pi / 2)
        v = np.cross(Y, u)

        def petal(u, q):
            return (
                arc(
                    0.512 * u,
                    0.645 * u + 0.112 * q,
                    0.963 * u + 0.543 * q,
                    1.364 * u + 0.543 * q,
                    9,
                )
                + arc(
                    1.364 * u + 0.543 * q,
                    1.653 * u + 0.543 * q,
                    1.782 * u + 0.463 * q,
                    1.782 * u + 0.241 * q,
                    6,
                )
                + arc(
                    1.782 * u + 0.241 * q,
                    1.782 * u + 0.059 * q,
                    1.586 * u + 0.093 * q,
                    1.566 * u,
                    5,
                )
            )

        edge = np.array(petal(u, -v) + [1.566 * u] + petal(u, v)[:0:-1])
        along = unit(np.roll(edge, -1, axis=0) - np.roll(edge, 1, axis=0))
        inset = edge + 0.024 * np.cross(Y, along) + 0.106 * Y
        m.grid([edge + 0.104 * Y, inset], IRON, True)
        mid = 1.139 * u + 0.106 * Y
        for j in range(len(inset)):
            m.face([mid, inset[j - 1], inset[j]], IVORY)
        p = 0.111 * Y + u * 0.617
        m.face([p - 0.028 * v, p + 0.886 * u, p + 0.028 * v], IRON)
        for side in SIDES:
            q = p + u * 0.392 + side * 0.021 * v
            m.face(
                [q - 0.033 * u, q + 0.392 * u + 0.24 * side * v, q + 0.035 * u][
                    ::-side
                ],
                SAND,
            )

    m.turn(
        0 * X,
        [
            (0.099, 0.244, None),
            (0.108, 0.22, IRON),
            (0.108, 0.15, IRON),
            (0.108, 0.12, IVORY),
        ],
        32,
    )
    for i in range(12):
        u = polar(tau * i / 12)
        m.disc(0.185 * u + 0.111 * Y, 0.022 * u, 0.013 * np.cross(Y, u), ROPE, 8)


def splash(m, nodes):
    paving(m)
    for i in range(42):
        x, y, z = nodes[f"jet_{i:02}"]
        assert abs(y - 0.135) < 1e-6
        fountain_grate(m, x * X + z * Z)
    rng = Random(916)
    for i in range(32):
        if i % 8 < 2:
            continue
        # Match the original Blender float32 centre before adding the radius.
        p = (12 * polar(i * tau / 32)).astype("<f4")
        w = 0.75 if i in (15, 31) else rng.uniform(0.61, 0.75)
        d = 0.60 if i in (7, 23) else rng.uniform(0.47, 0.60)
        h = 0.7 if i == 7 else rng.uniform(0.40, 0.62)
        stone(m, p, w, d, h, rng, True)


def slide_point(nodes, i, t):
    # Recover the supplied collider centreline from its actual pair of
    # markers. The open chutes curve sideways, the tall tube is straight.
    a, b = nodes[f"slide_{i}_top"], nodes[f"slide_{i}_bottom"]
    x = a[0] + (0, 0.8, 0.7)[i] * sin(pi * t)
    y = b[1] - 0.10 + (a[1] - b[1] - 0.06) * (1 - t) ** 2
    return np.array([x, y, a[2] + (b[2] - a[2]) * t])


def chute_section(i):
    w, h = (0.68, 0.30) if i == 2 else (0.62, 0.22)
    return np.array([w * u * X + h * abs(u) ** 6 * Y for u in np.linspace(-1, 1, 13)])


def barrel(m, nodes):
    # Hollow tube with a flat running bed, smooth crown, flared outlets
    # and overlapping moulded seams. Both the rider and exit see an inside.
    base = chute_section(0)
    crown = [
        0.714 * cos(a) * X + (0.638 + 0.838 * sin(a)) * Y
        for a in np.linspace(-pi / 6, 7 * pi / 6, 21)[1:-1]
    ]
    profile = np.vstack([base, crown])
    offset = unit(profile - Y * 0.635)

    def station(t, shell=0):
        return slide_point(nodes, 0, t) + profile + shell * offset

    # The shader raises vertices within 18 mm of the analytical hill by
    # 39 mm. Sample either side of its crossings, keeping the interior on
    # the true parabola with less than 5 mm chord error across the gaps.
    steps = np.r_[
        np.linspace(0, 0.266, 10),
        0.307,
        0.336,
        0.369,
        0.4,
        0.455,
        np.linspace(0.484, 0.72, 9),
        np.linspace(0.785, 0.88, 4),
        0.921,
        0.971,
        1,
    ]
    m.grid([station(t) for t in steps], LIME, True)
    m.grid([station(t, 0.047)[::-1] for t in steps], LIME, True)
    for i in range(9):
        t = i / 8
        if i in (0, 8):
            s = 1 if i == 0 else -1
            section = [
                (t, 0, LIME),
                (t - 0.002 * s, 0.024, LIME),
                (t - 0.001 * s, 0.085, IRON),
                (t + 0.004 * s, 0.116, HONEY),
                (t + 0.012 * s, 0.116, HONEY),
                (t + 0.017 * s, 0.077, IRON),
                (t + 0.018 * s, 0.051, IRON),
            ]
        else:
            s = 1
            # A second fine seam inside the crown gives the mouth depth.
            # Stop well above the running surface.
            m.grid([station(t + dt, -0.008)[13:] for dt in (-0.0018, 0.0018)], IRON)
            section = [
                (t - 0.006, 0.04, LIME),
                (t - 0.003, 0.081, IRON),
                (t + 0.003, 0.081, IRON),
                (t + 0.006, 0.04, LIME),
            ]
        for (a, lo, _), (b, hi, cell) in pairwise(section):
            m.grid([station(a, lo)[::-s], station(b, hi)[::-s]], cell, True)
    for s in SIDES:
        m.tube(
            [slide_point(nodes, 0, t) + s * X * 0.705 + Y * 0.374 for t in steps],
            0.025,
            IRON,
            5,
        )


def open_slide(m, nodes, i):
    cross = chute_section(i)
    pts = [slide_point(nodes, i, t) for t in np.linspace(0, 1, 41 if i == 1 else 25)]
    m.grid([p + cross for p in pts], LIME)
    # A returned lip creates a solid section when seen from the side.
    underside = cross[::2].copy()
    underside[:, 1] -= 0.088
    underside[0] -= 0.03 * X
    underside[-1] += 0.03 * X
    m.grid([p + underside[::-1] for p in pts], IRON)
    for j, s in [(0, -1), (-1, 1)]:
        m.grid([[p + cross[j], p + underside[j]][::s] for p in pts], LIME)
        m.tube([p + cross[j] for p in pts], 0.051, LIME, 7, True)
        m.tube([p + underside[j] for p in pts], 0.026, IRON, 5, True)
        # Round handles alongside the opening, clear of the running bed.
        q = pts[0] + s * X * (cross[-1, 0] + 0.079)
        m.tube(
            [
                q + Z * 0.20,
                q + Z * 0.20 + Y * 0.79,
                q + Y * 0.891 + Z * 0.105,
                q + Y * 0.891 - Z * 0.071,
                q + Y * 0.814 - Z * 0.19,
                q + Y * 0.139 - Z * 0.271,
            ],
            0.044,
            HONEY,
            8,
            True,
        )
    for p, s in [(pts[0], 1), (pts[-1], -1)]:
        for j in range(6):
            # The underside is sampled every other point on the bed.
            q = underside[j : j + 2]
            a, b, c = cross[2 * j : 2 * j + 3]
            mid = (q[0] + q[1]) * 0.5
            for row in ([a, q[0], mid, b], [b, mid, q[1], c]):
                m.face(p + np.array(row)[::s], LIME)
    for t in [0.117, 0.326, 0.56]:
        p = slide_point(nodes, i, t) - 0.11 * Y
        m.beam(p - X * 0.421, p + X * 0.421, 0.131, 0.104, IRON, 0.016)
        for s in SIDES:
            q = p + X * 0.32 * s
            base = at(q[0], q[2])
            if q[1] - base[1] > 0.12:
                m.rod(base - 0.105 * Y, q, 0.072, IRON, 8, False)
                m.rod(q - 0.121 * Y, q - 0.064 * Y, 0.083, HONEY, 8)


def hills(m, nodes):
    # Keep the two peaks. Roll the blue safety bed around the swing bay.
    # Share normals at the contour so the two finishes meet without a ridge.
    z_values = np.r_[
        np.linspace(14, -1.7, 29, endpoint=False),
        np.linspace(-1.7, -12.35, 24, endpoint=False),
        np.linspace(-12.35, -14, 4),
    ]
    grid = []
    normals = []
    for z in z_values:
        k = max(-1, min(1, (z + 7.025) / 5.325))
        reach = 0.58 + 4.14 * max(0, 1 - k * k) ** 0.41
        center = -12 - 0.28 * sin(k * 4)
        left, right = center - reach, center + reach
        row = []
        normal = []
        centres = []
        for i in [1, 2]:
            a, b = nodes[f"slide_{i}_top"], nodes[f"slide_{i}_bottom"]
            t = max(0, min(1, (z - a[2]) / (b[2] - a[2])))
            centres.append(slide_point(nodes, i, t))
        x1, x2 = centres[0][0], centres[1][0]
        for x in np.r_[
            np.linspace(-18, left, 5, endpoint=False),
            np.linspace(left, right, 16, endpoint=False),
            np.linspace(right, -5.86, 6, endpoint=False),
            [-5.86, -5.57, -5.32, -5.0, -4.68, -4.43],
            np.linspace(-4.14, x2 - 0.89, 5, endpoint=False),
            x2 + np.array([-0.89, -0.55, -0.31, 0, 0.31, 0.55]),
            np.linspace(x2 + 0.89, x1 - 0.88, 12, endpoint=False),
            x1 + np.array([-0.88, -0.54, -0.3, 0, 0.3, 0.54]),
            np.linspace(x1 + 0.88, 18, 16),
        ]:
            p = at(x, z)
            # The stock skin poked through the bottom of the enclosed run.
            # Recess just the covered portion beneath its unchanged collider.
            if abs(x + 5) < 0.61 and -9.5 <= z <= -1.3:
                bed = slide_point(nodes, 0, min(1, (-z - 1.3) / 8))[1]
                p[1] = min(p[1], bed - 0.14)
            for cx, bed, cz in centres:
                if abs(cx - x) < 0.58 and abs(cz - z) < 0.28:
                    p[1] = min(p[1], bed - 0.077)
            row.append(p)
            normal.append(
                (
                    height(x - 0.07, z) - height(x + 0.07, z),
                    0.14,
                    height(x, z - 0.07) - height(x, z + 0.07),
                )
            )
        grid.append(row)
        normals.append(normal)
    p, n = np.array(grid), unit(np.array(normals))
    for j, k in [(0, 29), (29, 53), (53, len(grid) - 1)]:
        for a, b in [(0, 5), (5, 21), (21, len(row) - 1)]:
            cell = RIVER if j == 29 and a == 5 else TURF
            m.grid(p[j : k + 1, a : b + 1], cell, normals=n[j : k + 1, a : b + 1])


def rabbit(m, p, u, r, back):
    # Inset from the swept pickets. A small enamel hare faces each gate.
    n = np.cross(u, Y)
    m.rod(p - 0.054 * n, p, r, ROPE, 24)
    m.disc(p + 0.007 * n, u * r * 0.94, Y * r * 0.94, HONEY, 24)
    m.disc(p + 0.014 * n, u * r * 0.84, Y * r * 0.84, back, 24)
    p = p + 0.023 * n

    def spot(x, y, w, h, tilt=0, cell=IVORY, offset=0):
        a, b = cos(tilt) * u + sin(tilt) * Y, cos(tilt) * Y - sin(tilt) * u
        m.disc(p + r * (u * x + Y * y) + offset * n, r * w * a, r * h * b, cell, 12)

    spot(-0.124, -0.192, 0.389, 0.318, 0.24)
    spot(0.293, 0.017, 0.254, 0.219, -0.52, offset=0.003)
    spot(0.239, 0.367, 0.096, 0.326, 0.19, offset=0.004)
    spot(0.019, 0.313, 0.084, 0.339, 0.68, offset=0.006)
    spot(-0.501, -0.262, 0.122, 0.134, offset=0.005)
    spot(0.074, -0.456, 0.311, 0.074, offset=0.004)
    spot(0.36, 0.054, 0.046, 0.046, cell=ROPE, offset=0.011)


def fence(m):
    # Each dark picket bends outward below its carved spear tip, as at the
    # trail-side fence. Keep both 6 m gates clear, including the two lamps.
    for side in SIDES:
        sections = [
            (-17.5 * X + side * 13.5 * Z, X, 14.5),
            (3 * X + side * 13.5 * Z, X, 14.5),
            (side * 17.5 * X - 13.5 * Z, Z, 27.0),
        ]
        for p, u, length in sections:
            n = np.cross(u, Y)
            for h in [0.24, 0.635]:
                m.beam(p + Y * h, p + Y * h + u * length, 0.072, 0.068, ROPE)
            count = round(length / 0.318)
            for i in range(count):
                q = p + u * ((i + 0.5) * length / count)
                if i % 8 == 3:
                    m.beam(q + 0.036 * Y, q + 0.872 * Y, 0.129, 0.139, ROPE, 0.019)
                    m.rod(q + Y * 0.854, q + Y * 0.927, [0.113, 0.079], CEDAR, 6)
                    continue
                h = 0.89 + 0.027 * sin(i * 1.77)
                rows = []
                for y, w, lean in [
                    (0.061, 0.056, 0),
                    (0.477, 0.057, 0.014),
                    (0.844, 0.068, 0.075),
                ]:
                    c = q + Y * y * h + n * lean * side * (1 if u is X else -1)
                    rows.append(
                        np.array(
                            [
                                c + u * x * w + n * z * 0.027
                                for x, z in [(1, 1), (1, -1), (-1, -1), (-1, 1)]
                            ]
                        )
                    )
                for a, b in pairwise(rows):
                    m.bridge(a, b, ROPE, False)
                peak = q + Y * (h + 0.044) + n * 0.096 * side * (1 if u is X else -1)
                for j in range(4):
                    m.face([rows[-1][j - 1], rows[-1][j], peak], ROPE)
        for s in SIDES:
            q = 3.119 * s * X + 13.5 * side * Z
            m.beam(q + 0.033 * Y, q + 1.123 * Y, 0.181, 0.204, CEDAR, 0.024)
            m.turn(
                q,
                [
                    (0.966, 0.149, None),
                    (1.045, 0.156, IRON),
                    (1.121, 0.145, HONEY),
                    (1.234, 0.042, WOOD),
                ],
                8,
            )
            m.beam(q + Y * 0.68, q + X * 0.454 * s + Y * 0.68, 0.141, 0.131, ROPE)
            rabbit(
                m,
                q + X * 0.309 * s + Y * 0.676 + Z * 0.123 * side,
                X * side,
                0.365,
                IRON,
            )


def hip_roof(m, p, rise, width):
    # Five overlapping cedar courses kick out at the eaves. Follow each
    # hip with a raised seam and close the top with a small turned cap.
    for n in (X, -Z, -X, Z):
        u = np.cross(Y, n)

        def edge(r, h, n=n, u=u):
            return np.array([p + (n + u * s) * r + Y * h for s in SIDES])

        def course(a, b, cell):
            m.face([a[0], a[1], b[1], b[0]], cell)

        eave = edge(width, 0)
        course(edge(width - 0.37, -0.019), eave, ROPE)
        course(eave, edge(width, 0.077), CEDAR)
        course(edge(width, 0.077), edge(width - 0.017, 0.101), HONEY)
        heights = [
            (0.101, width - 0.017),
            (0.194, width * 0.727),
            (0.301, width * 0.554),
            (0.447, width * 0.393),
            (0.629, width * 0.217),
            (0.857, 0.075),
        ]
        for j, ((y, r), (h, d)) in enumerate(pairwise(heights)):
            bottom = edge(r, y * rise if j else y)
            top = edge(d - 0.041, h * rise - 0.047)
            course(bottom, top, WOOD)
            course(top, edge(d, h * rise - 0.036), ROPE)
            course(edge(d, h * rise - 0.036), edge(d, h * rise), WOOD)
            # A timber bead caps each angled joint.
            a = bottom[0] - Y * 0.008
            b = edge(d, h * rise)[0] - Y * 0.008
            m.beam(a, b, 0.077, 0.096, CEDAR, cap=False)
        # Recessed cedar ceiling above an open clerestory.
        m.face([p - Y * 0.005, eave[1] - 0.035 * Y, eave[0] - 0.035 * Y], CEDAR)
        for j in [-1.0, -0.52, 0.0, 0.52, 1.0]:
            a = p + (width - 0.16) * n + j * u - Y * 0.055
            m.beam(a - 0.456 * n, a, 0.086, 0.103, WOOD)
    m.turn(
        p,
        [
            (rise * 0.811, 0.158, None),
            (rise * 0.849, 0.183, IRON),
            (rise * 0.886, 0.175, HONEY),
            (rise * 0.967, 0.072, CEDAR),
            (rise, 0.046, HONEY),
        ],
        8,
    )


def screen(m, p, n, door=False):
    u = np.cross(Y, n)
    end = -0.038 if door else 1.15
    for y, w in [(0.16, 0.111), (1.14, 0.163)]:
        a = p + Y * y
        m.beam(a - u * 1.15, a + u * end, w, 0.113, ROPE, 0.018)
    for j in range(-5, 0 if door else 6):
        foot = p + u * (j * 0.183) + n * 0.053
        h = 1.101 + 0.064 * (0.5 + 0.5 * cos(j * pi / 5))
        w, horiz = (0.148, 0.077) if n[2] else (0.077, 0.148)
        m.beam(foot + 0.104 * Y, foot + h * Y, w, horiz, WOOD)
        q = foot + n * 0.046
        m.disc(q + Y * 0.19, 0.019 * u, 0.019 * Y, IRON, 6)
    m.beam(
        p + 1.214 * Y - 1.177 * u,
        p + 1.214 * Y + (end + 0.027) * u,
        0.201,
        0.081,
        CEDAR,
        0.024,
    )


def clubhouse(m, nodes, i):
    marker = nodes[f"slide_{i}_top"]
    p = marker - 0.20 * Y + 1.30 * Z
    half = 1.155 if i == 2 else 1.192
    roof = p + Y * (1.886 if i == 2 else 1.78)
    peak = (TOP - 0.15, 6.024, TOP)[i]
    hip_roof(m, roof, peak - roof[1], 1.641 if i == 2 else 1.704)
    for j in range(14):
        q = p + X * ((j - 6.5) * 0.178)
        m.beam(q + Z * 1.252, q - Z * 1.252, 0.168, 0.096, WOOD)
    for s in SIDES:
        q = p + s * X * half
        if (i, s) not in ((0, 1), (2, -1)):
            screen(m, q, X * s, door=i == 1 and s == -1)
        for t in SIDES:
            a = q + t * Z * half
            b = a + (roof[1] - p[1]) * Y
            base = at(a[0], a[2])
            # Slightly taper the peeled logs, band the bearing and slot
            # the diagonal knee braces under the header.
            m.tube(
                [base - Y * 0.146, a - 0.193 * Y, a + 0.26 * Y, b + 0.039 * Y],
                [0.138, 0.115, 0.112, 0.098],
                WOOD,
                9,
            )
            m.rod(base + 0.06 * Y, base + 0.239 * Y, 0.144, IRON, 9)
            m.rod(a + 0.151 * Y, a + 0.221 * Y, 0.123, HONEY, 10)
            m.beam(
                b - 0.548 * Y,
                b - 0.144 * Y - (X * s + Z * t) * 0.369,
                0.105,
                0.101,
                WOOD,
                0.012,
            )
        for n in (X * s, Z * s):
            u = np.cross(Y, n)
            a = p + 1.197 * n - 0.134 * Y
            m.beam(a - 1.345 * u, a + 1.345 * u, 0.172, 0.187, CEDAR, 0.016)
            a = roof + 1.209 * n - 0.15 * Y
            m.beam(a - 1.363 * u, a + 1.363 * u, 0.165, 0.233, CEDAR, 0.017)
            m.beam(
                a - 1.381 * u + 0.092 * n + 0.083 * Y,
                a + 1.381 * u + 0.092 * n + 0.083 * Y,
                0.028,
                0.046,
                HONEY,
            )
            for t in SIDES:
                m.disc(
                    a + u * 1.142 * t + n * 0.091 - Y * 0.024,
                    u * 0.043,
                    Y * 0.043,
                    IRON,
                    8,
                )
        # The bottom of each short front panel follows the chute shoulder.
        for j in range(2):
            a = p + X * (0.861 + 0.16 * j) * s - Z * 1.2
            m.beam(a + Y * 0.021, a + Y * 1.063, 0.129, 0.097, WOOD)
        a = p + X * 0.784 * s - Z * 1.193
        m.beam(a + Y * 1.048, a + Y * 1.048 + X * 0.379 * s, 0.146, 0.112, CEDAR, 0.021)
        m.rod(a, a + Y * 1.074, 0.059, IRON, 8)
    if i == 2:
        screen(m, p + half * Z, Z)
    else:
        for s in SIDES:
            a = p + X * 0.897 * s + Z * half
            m.beam(a, a + Y * 1.12, 0.297, 0.074, WOOD)
    # Tiny diamond-shaped bronze plates in the two front corners.
    for s in SIDES:
        a = p + X * 0.927 * s - Z * 1.274 + Y * 0.683
        m.face([a + X * 0.126, a - 0.199 * Y, a - 0.126 * X, a + 0.199 * Y], HONEY)
        m.disc(a - 0.014 * Z, 0.063 * X, -0.063 * Y, IRON, 8)


def link_bridge(m, level):
    def plank(x, z, lift):
        return (
            (-3 + x) * X + z * Z + (level + lift - 0.105 * (1.0 - (x / 0.76) ** 2)) * Y
        )

    for x in np.linspace(-0.676, 0.676, 10):
        m.beam(plank(x, -0.891, 0), plank(x, 0.891, 0), 0.141, 0.101, CEDAR, 0.013)
    for s in SIDES:

        def run(y, s=s):
            return [plank(x, s * 0.809, y) for x in np.linspace(-0.85, 0.85, 11)]

        for h, r in [(-0.086, 0.059), (0.617, 0.023), (1.112, 0.046)]:
            m.tube(run(h), r, ROPE, 7)
        for a, b in zip(run(-0.018), run(1.119)):
            m.rod(a, b, 0.019, ROPE, 5, False)
            m.rod(b - Y * 0.041, b + 0.041 * Y, 0.051, RED, 6, False)
        for j in SIDES:
            p = plank(0.853 * j, s * 0.809, 0.0)
            m.rod(p, p + 1.204 * Y, 0.076, WOOD, 8)
            m.rod(p + 1.14 * Y, p + 1.215 * Y, 0.086, HONEY, 8)


def stairs(m, level):
    # The old steps started at y=0 under a metre of turf. Fit the same
    # nineteen-step span to the actual hillside, leaving the top door open.
    a = at(-5, 7.45, 0.174)
    b = -5 * X + level * Y + 1.246 * Z
    for j in range(19):
        q = a + (b - a) * ((j + 0.5) / 19)
        m.beam(q - 0.689 * X, q + 0.689 * X, 0.309, 0.104, WOOD, 0.014)
        q = q + 0.12 * Z + 0.056 * Y
        m.face(
            [
                q - 0.592 * X + 0.016 * Z,
                q + 0.592 * X + 0.016 * Z,
                q + 0.592 * X - 0.016 * Z,
                q - 0.592 * X - 0.016 * Z,
            ],
            HONEY,
        )
    for s in SIDES:
        p = 0.639 * s * X
        m.beam(a + p - 0.111 * Y, b + p - 0.111 * Y, 0.109, 0.184, ROPE, 0.021)
        rail = p + Y * 0.96
        m.rod(a + rail, b + rail, 0.063, CEDAR, 9)
        for t in [0, 0.25, 0.5, 0.75, 1]:
            q = a + (b - a) * t + p
            ground_post(m, q[0], q[2], q[1] + 1.035, 0.066)
            m.rod(q + Y * 0.985, q + Y * 1.061, 0.074, HONEY, 8)
    # Grips and rungs behind the smaller hilltop hut.
    p = 7 * X + Z * 5.191
    h = height(7, 4) + 1.05
    for j in range(6):
        q = p + Y * (h - 0.20 - 0.236 * j) + Z * (0.123 + j * 0.197)
        m.rod(q - 0.527 * X, q + 0.527 * X, 0.049, WOOD, 8)
    for s in SIDES:
        q = p + s * 0.51 * X
        m.rod(at(q[0], 6.528), q + h * Y, 0.075, CEDAR)
        m.tube(
            [
                q + Y * h + Z * 0.771 - Y * 0.779,
                q + 0.959 * Y + h * Y + 0.169 * Z,
                q + 1.061 * Y + h * Y,
                q + Y * (h + 1.06) - 0.173 * Z,
                q - 0.294 * Z + Y * (h + 0.91),
                q - 0.294 * Z + Y * h,
            ],
            0.038,
            IRON,
            7,
        )


def sensory_panels(m):
    # Three relief panels follow the grade. These are the playground's
    # original chimes, rollers and drums. The playable music garden is
    # placed separately by the world builder.
    def top(x):
        return at(x, 8, 1.552 + 0.115 * sin(pi * (x - 10) / 2.0) ** 2)

    for x in (10, 12, 14, 16):
        p = at(x, 8, 1.7)
        ground_post(m, x, 8, p[1], 0.092)
        m.turn(
            p,
            [
                (-0.101, 0.101, None),
                (-0.042, 0.108, IRON),
                (0.017, 0.108, HONEY),
                (0.094, 0.043, CEDAR),
            ],
            8,
        )
    for x in (10, 12, 14):
        pts = np.linspace(x, x + 2.0, 13)
        for j in range(12):
            t = (pts[j] + pts[j + 1]) * 0.5
            m.beam(at(t, 8, 0.614), top(t), 0.157, 0.091, WOOD)
        for a, b in pairwise(pts):
            m.beam(top(a), top(b), 0.147, 0.107, CEDAR, 0.018, False)
        m.beam(at(x, 8, 0.639), at(x + 2, 8, 0.639), 0.131, 0.105, ROPE, 0.017)
        m.tube([top(t) - 0.072 * Z + 0.029 * Y for t in pts], 0.023, HONEY, 6)
    for i in range(7):
        x = 10.35 + 0.21 * i
        p = at(x, 8, 0.68) - 0.13 * Z
        h = 0.38 + 0.24 * sin(i)
        q = p + Y * h
        m.rod(q, top(x) - 0.119 * Z, 0.014, ROPE, 5, False)
        m.rod(top(x) - 0.119 * Z, top(x), 0.036, IRON, 7)
        m.rod(p, q, 0.047, IRON, 9)
        m.rod(q - 0.041 * Y, q + 0.013 * Y, 0.052, HONEY, 9)
        m.rod(p, p + 0.028 * Y, 0.052, IVORY, 9)
    for i in range(6):
        x = 12.3 + 0.28 * i
        p = at(x, 8, 1.15) - 0.25 * Z
        m.rod(p - 0.346 * Y, p + 0.345 * Y, 0.027, IRON, 7)
        for s in SIDES:
            q = p + Y * s * 0.338
            m.rod(q - 0.018 * Z, q + 0.25 * Z, 0.039, IRON, 7)
        cell = [AMBER, RED, HONEY][i % 3]
        m.turn(
            p,
            [
                (-0.28, 0.074, None),
                (-0.25, 0.096, cell),
                (-0.165, 0.096, cell),
                (-0.136, 0.085, IVORY),
                (-0.106, 0.096, cell),
                (0.106, 0.096, cell),
                (0.136, 0.085, IVORY),
                (0.165, 0.096, cell),
                (0.25, 0.096, cell),
                (0.28, 0.074, cell),
            ],
            9,
        )
        m.disc(p - Y * 0.28, X * 0.074, Z * 0.074, cell, 9)
    for i in range(3):
        p = at(14.5 + i * 0.46, 7.5, 0.9)
        m.rod(p - Y * 0.873, p - Y * 0.24, 0.058, IRON)
        m.turn(
            p,
            [
                (-0.323, 0.091, None),
                (-0.302, 0.128, IRON),
                (-0.261, 0.144, HONEY),
                (-0.089, 0.171, RED),
                (-0.025, 0.183, IRON),
                (0.002, 0.177, HONEY),
                (0.021, 0.157, IVORY),
            ],
            14,
        )
        for j in range(6):
            q = polar(j * pi / 3)
            m.rod(
                p - 0.26 * Y + 0.142 * q,
                p - 0.06 * Y + 0.177 * q,
                0.016,
                IRON,
                5,
                False,
            )


def stepping_stones(m):
    sizes = Random(772)
    roughness = Random(815)
    for i in range(12):
        p = at(3 + i * 0.68, -8.7 - sin(i * 0.6))
        r = sizes.uniform(0.25, 0.48)
        stone(m, p, r, 0.8 * r, 0.82 * r, roughness)


def river_bed(m):
    # Pale swirls of poured rubber and three little Reedy River fish in
    # the blue bay. Follow the mounds and the shader's 39 mm turf lift.
    def surface(x, z, y=0):
        return at(x, z, 0.053 + y)

    for k in range(3):
        strip = []
        for t in np.linspace(0, 1, 37):
            x = -15.24 + t * 6.16 + sin(k) * 0.23
            z = -9.31 - 0.19 * k + 0.314 * sin(t * tau - 0.24 * k)
            w = 0.046 * (sin(t * pi) ** 0.74 + 0.023) * (1 - 0.2 * k)
            strip.append([surface(x, z - w), surface(x, z + w)])
        m.grid(strip, LIME)

    def darter(x, z, a, r):
        def cut(u, v, h=0):
            return surface(
                x + r * (u * cos(a) + v * sin(a)), z + r * (v * cos(a) - u * sin(a)), h
            )

        fish = []
        for t in np.linspace(0, 1, 10):
            u = t * 0.665 - 0.312
            v = 0.01 + 0.123 * sin(t * pi) ** 0.743
            fish.append([cut(u, -v), cut(u, v)])
        m.grid(fish, IVORY)
        m.face([cut(-0.3, 0), cut(-0.48, -0.154), cut(-0.451, 0)], HONEY)
        m.face([cut(-0.3, 0), cut(-0.451, 0), cut(-0.48, 0.154)], HONEY)
        m.face([cut(0.086, -0.107), cut(0.021, -0.212), cut(-0.132, -0.105)], HONEY)
        m.disc(cut(0.211, 0, 0.007), X * 0.029 * r, -Z * 0.029 * r, IRON, 8)

    darter(-13.61, -9.89, 0.42, 0.81)
    darter(-12.31, -10.24, -0.45, 1.0)
    darter(-10.53, -8.86, -0.28, 0.68)


def hoop(m, p, u, v, r, cell, steps=16, sides=5):
    c, s = circle(sides)
    rows = []
    for i in range(steps + 1):
        a = tau * i / steps
        rim = cos(a) * u + sin(a) * v
        d = unit(-sin(a) * u + cos(a) * v)
        arm = unit(np.cross(np.cross(d, rim), d))
        rows.append(p + rim + r * (c * arm + s * np.cross(d, arm)))
    m.grid(rows, cell, True)


def scramble(m):
    # Two knotted shoulders of the climbing net. Run beside the stair
    # stringers so neither the steps nor the top marker are crossed.
    for s in SIDES:

        def knot(j, k, s=s):
            z = 9.0 - 7.60 * j / 16
            x = -5 + s * (0.821 + 0.393 * k)
            return at(x, z, 0.181)

        for k in range(4):
            path = [knot(j, k) for j in range(17)]
            m.tube(path, 0.029 if k in (0, 3) else 0.022, ROPE, 5)
            for j in (0, 16):
                q = knot(j, k)
                m.rod(q - 0.19 * Y, q + 0.044 * Y, 0.052, IRON, 6)
        for j in range(17):
            m.tube([knot(j, k) for k in range(4)], 0.021, ROPE, 5)
            for k in range(j % 2, 4, 2):
                q = knot(j, k)
                m.rod(
                    q - 0.054 * X,
                    q + 0.054 * X,
                    0.038,
                    RED if j % 4 else HONEY,
                    5,
                    False,
                )


def pyramid(m):
    p = at(-12, 0)
    peak = p + Y * 3.40
    m.rod(p, peak, [0.129, 0.082], IRON, 12)
    m.turn(
        peak,
        [
            (-0.158, 0.117, None),
            (-0.045, 0.128, HONEY),
            (0.012, 0.145, RED),
            (0.117, 0.046, RED),
        ],
        10,
    )
    feet = []
    for i in range(4):
        q = p + 2.1 * polar(i * pi / 2 + pi / 4)
        foot = at(q[0], q[2], 0.144)
        feet.append(foot)
        m.rod(foot - 0.207 * Y, foot + 0.041 * Y, 0.116, IRON, 8)
        m.rod(foot, peak, 0.032, ROPE, 6, False)
    for i in range(4):
        a, b = feet[i - 1], feet[i]

        def tie(t, u, a=a, b=b):
            q = a + (b - a) * u - 0.28 * Y * u * (1 - u)
            return q + (peak - q) * t

        for u in [0.333, 0.667]:
            m.rod(tie(0.016, u), tie(0.89, u), 0.019, ROPE, 5, False)
        for j in range(1, 8):
            t = j / 8
            m.tube([tie(t, k / 3) for k in range(4)], 0.026, ROPE, 5)
            q = tie(t, 1)
            d = unit(peak - b)
            m.rod(q - 0.05 * d, q + 0.05 * d, 0.049, HONEY if j % 3 else RED, 6, False)
        # A triangular landing hangs from the lower courses.
        corner = tie(0.375, 1)
        center = p + 1.298 * Y
        m.face([center, tie(0.375, 0), corner], RED if i % 2 else LIME)


def tunnel(m):
    # Hoops attached to four peeled posts with the low point of the net
    # cradling a rolling plank floor. Maintain the original two openings.
    def hub(t):
        p = at(-2 + 8 * t, 4.8, 1.30)
        # Ease into the opening, just clear of the corner post.
        rise = height(7, 4) + 1.05 + 0.62 - height(6, 4.8) - 1.30
        return p + (Y * rise - 0.18 * Z) * max(0, 4 * t - 3) ** 2

    for j in range(13):
        ring = hub(j / 12)
        strong = j % 3 == 0
        hoop(
            m,
            ring,
            0.75 * Z,
            0.75 * Y,
            0.048 if strong else 0.024,
            RED if strong else ROPE,
            20 if strong else 16,
            6 if strong else 5,
        )
    for k in range(12):
        angle = k * pi / 6
        offset = 0.75 * (Z * cos(angle) + Y * sin(angle))
        m.tube(
            [hub(j / 12) + offset for j in range(13)],
            0.027 if k % 3 == 0 else 0.02,
            ROPE,
            5,
        )
    for j in range(24):
        p = hub(j / 24) - Y * 0.62
        m.beam(p - 0.416 * Z, p + 0.416 * Z, 0.248, 0.068, CEDAR, 0.012)
    for t in (0, 1):
        q = hub(t)
        for s in SIDES:
            p = q + Z * (0.90 * s + 0.18 * t)
            ground_post(m, p[0], p[2], p[1] + 1.135, 0.098)
            m.rod(p + Y * 1.046, p + Y * 1.171, 0.113, HONEY, 8)
            for h in [-0.436, 0.436]:
                m.rod(q + h * Y + s * 0.539 * Z, p + h * Y, 0.046, IRON, 6)
            m.rod(p - 0.63 * Y, q - 0.63 * Y + s * 0.395 * Z, 0.054, IRON, 6)
        m.beam(
            q + Y * 0.922 - Z * 1.05, q + Y * 0.922 + Z * 1.05, 0.15, 0.14, WOOD, 0.021
        )
        m.rod(q + 0.746 * Y, q + 0.89 * Y, 0.075, IRON, 8)


def logs(m):
    for i in range(15):
        x = -13 + i * 0.45
        z = 2 - sin(i * 0.55) * 1.5
        q = at(x, z, 0.4 + 0.25 * sin(i * 0.4))
        ground_post(m, x, z, q[1], 0.142)
        m.disc(q + Y * 0.004, X * 0.117, -Z * 0.117, HONEY, 9)
        m.disc(q + Y * 0.009, X * 0.063, -Z * 0.062, CEDAR, 8)
    last = None
    for i in range(7):
        x = -1 + i * 1.6
        z = 11 - sin(i)
        q = at(x, z, 0.344)
        ground_post(m, x, z, q[1] - 0.061, 0.122, CEDAR)
        if last is not None:
            m.rod(last, q, 0.129, WOOD, 9)
            d = unit(q - last)
            for f in [0.12, 0.88]:
                a = last + (q - last) * f
                m.rod(a - d * 0.031, a + d * 0.031, 0.137, ROPE, 9, False)
        last = q


def swing_seat(m, p, kind, beam_y):
    # Flexible belt, wraparound bucket and high back. Pale trim follows
    # the rolled edge of each seat.
    w = [0.263, 0.258, 0.345][kind]
    cell = [LIME, AMBER, RED][kind]

    def edge(t, z):
        return p + t * w * X + (0.171 if kind == 0 else 0.059) * t**4 * Y + z * Z

    front = [edge(t, -0.178) for t in np.linspace(-1, 1, 11)]
    back = [edge(t, 0.178) for t in np.linspace(-1, 1, 11)]
    m.grid([back, front], cell)
    m.grid([np.array(front) - 0.048 * Y, np.array(back) - 0.048 * Y], cell)
    for row, s in [(front, -1), (back, 1)]:
        m.grid([row, np.array(row) - 0.048 * Y][::-s], cell)
        m.tube(row, 0.022, IVORY if kind == 2 else cell, 6)
    if kind == 1:
        arc = np.linspace(-0.45, pi + 0.45, 15)
        base = [p + w * cos(t) * X + 0.192 * sin(t) * Z for t in arc]
        lip = [
            q + 0.322 * Y + 0.034 * X * cos(t) + 0.028 * Z * sin(t)
            for q, t in zip(base, arc)
        ]
        m.grid([base[::-1], lip[::-1]], cell)
        m.tube(lip, 0.03, HONEY, 7, True)
        m.tube(
            [p + s * w * X - 0.151 * Z + Y * 0.248 for s in SIDES], 0.032, IRON, 8, True
        )
        m.beam(p - 0.161 * Z, p + 0.252 * Y - 0.161 * Z, 0.077, 0.043, HONEY, 0.01)
    if kind == 2:
        neck = []
        for y, z, width in [
            (0, 0.124, 0.975),
            (0.162, 0.185, 1.0),
            (0.484, 0.251, 0.965),
            (0.781, 0.286, 0.932),
            (0.887, 0.286, 0.744),
        ]:
            row = []
            for t in np.linspace(-1, 1, 9):
                row.append(p + X * (width * t * w) + Y * y + Z * (z - 0.148 * t * t))
            neck.append(row)
        m.grid([row[::-1] for row in neck], cell)
        m.grid(np.array(neck) + 0.042 * Z, cell)
        m.tube(
            [row[0] for row in neck] + neck[-1][1:] + [row[-1] for row in neck[-2::-1]],
            0.034,
            cell,
            7,
            True,
        )
        m.beam(
            p - 0.171 * X + 0.745 * Y + 0.194 * Z,
            p + 0.171 * X + 0.745 * Y + 0.194 * Z,
            0.097,
            0.156,
            HONEY,
            0.037,
        )
        for s in SIDES:
            m.tube(
                [
                    p + X * 0.204 * s + 0.66 * Y + 0.203 * Z,
                    p + X * 0.209 * s + 0.465 * Y - 0.046 * Z,
                    p + X * 0.152 * s + 0.215 * Y - 0.146 * Z,
                    p + X * 0.039 * s + 0.179 * Y - 0.158 * Z,
                ],
                0.031,
                IRON,
                7,
            )
        m.beam(
            p - 0.081 * X + 0.18 * Y - 0.163 * Z,
            p + 0.081 * X + 0.18 * Y - 0.163 * Z,
            0.079,
            0.096,
            HONEY,
            0.019,
        )
        m.rod(p - 0.165 * Z, p - 0.165 * Z + Y * 0.159, 0.041, IRON)
    for s in SIDES:
        q = p + s * w * X
        swivel = q + 0.096 * X * s
        swivel[1] = beam_y
        a = q + 0.398 * Y + s * 0.03 * X
        for z in SIDES:
            b = edge(s, z * 0.136) - 0.013 * Y
            m.rod(b, a, 0.022, IRON, 6, False)
        m.rod(a, swivel, 0.019, IRON, 6, False)
        direction = unit(swivel - a)
        m.rod(a, a + 0.609 * direction, 0.031, HONEY, 7)
        m.rod(swivel - X * 0.061, swivel + X * 0.061, 0.153, IRON, 10)
        m.rod(swivel - 0.237 * Y, swivel - 0.144 * Y, 0.062, IRON, 8)


def swings(m):
    center = at(-12, -7)
    top = center + Y * 3.4
    m.rod(top - 4.29 * X, top + 4.29 * X, 0.143, WOOD, 12)
    for s in SIDES:
        p = top + s * X * 4
        m.rod(p - 0.16 * X, p + 0.16 * X, 0.17, IRON, 12)
        m.disc(p + s * 0.295 * X, 0.118 * Y, 0.118 * s * Z, HONEY, 12)
        m.disc(p + s * 0.301 * X, 0.069 * Y, 0.069 * s * Z, CEDAR, 10)
        for t in SIDES:
            foot = at(p[0], p[2] + t * 1.4, 0.024)
            d = unit(p - foot)
            m.rod(foot + 0.226 * d, p, [0.121, 0.097], WOOD, 10)
            c, k = circle(10)
            u, v = cross_plane(d)
            start = foot.copy()
            start[1] = max(0.023, start[1] - 0.136)
            m.grid(
                [
                    start + 0.144 * (c * u + k * np.cross(Y, u)),
                    foot + 0.283 * d + 0.134 * (c * u + k * v),
                ],
                IRON,
                True,
            )
            m.disc(foot + 0.283 * d, 0.134 * u, 0.134 * v, IRON, 10)
            m.rod(p - d * 0.471, p - d * 0.329, 0.128, HONEY, 9)
            m.beam(p - d * 0.617, p - X * 0.733 * s, 0.087, 0.112, CEDAR, 0.016)
    for i, x in enumerate([-14.5, -12, -9.5]):
        p = x * X - 7 * Z + Y * (center[1] + 0.58)
        swing_seat(m, p, i, top[1])


def roundabout(m, x, z, r):
    p = at(x, z)
    m.turn(
        p,
        [
            (0.043, 0.86 * r, None),
            (0.082, r, IRON),
            (0.139, r, RED),
            (0.157, 0.971 * r, HONEY),
            (0.157, 0.823 * r, AMBER),
            (0.157, 0.797 * r, IVORY),
        ],
        32,
    )
    m.turn(
        p,
        [
            (0.157, 0.185, None),
            (0.234, 0.15, IRON),
            (0.269, 0.092, HONEY),
            (0.811, 0.062, IRON),
            (0.885, 0.091, HONEY),
            (0.922, 0.077, RED),
        ],
        10,
    )
    grip = 0.299 * r
    hoop(m, p + Y * 0.805, X * grip, Z * grip, 0.033, IRON, 24, 6)
    for i in range(3):
        a = i * tau / 3
        u = polar(a)
        v = polar(a + pi / 2)
        seat = p + 0.628 * r * u
        radius = min(0.287, r * 0.297)
        m.turn(
            seat,
            [
                (0.14, 0.088, None),
                (0.335, 0.05, IRON),
                (0.38, radius * 0.742, IRON),
                (0.444, radius, RED),
                (0.492, radius, HONEY),
                (0.467, radius * 0.85, RED),
            ],
            12,
        )
        m.rod(p + Y * 0.808, p + u * grip + Y * 0.808, 0.028, IRON, 6, False)
        m.tube(
            [
                seat
                + radius * 0.82 * v * s
                + 0.482 * Y
                + u * radius * 0.41
                + Y * (0.181 * (1 - s * s))
                for s in np.linspace(-1, 1, 7)
            ],
            0.029,
            HONEY,
            7,
            True,
        )
        # Ivory seed inlays between the three seats.
        q = p + 0.161 * Y
        m.disc(q + r * 0.592 * u * -1, u * r * 0.123, v * r * 0.062, IVORY, 10)


def bench(m, x, z):
    p = at(x, z)
    for s in SIDES:
        q = p + s * 1.02 * X
        profile = [
            q - 0.257 * Z + Y * 0.035,
            q - 0.218 * Z + 0.314 * Y,
            q - 0.139 * Z + 0.396 * Y,
            q + 0.217 * Z + Y * 0.396,
            q + 0.289 * Z + 0.297 * Y,
            q + 0.311 * Z + 0.032 * Y,
        ]
        m.tube(profile, 0.052, IRON, 8, True)
        for foot in [profile[0], profile[-1]]:
            m.rod(foot - Y * 0.019, foot + Y * 0.021, 0.104, IRON, 8)
        m.tube(
            [profile[-2], q + Z * 0.338 + 0.602 * Y, q + 0.471 * Z + Y * 1.097],
            0.043,
            IRON,
            8,
            True,
        )
        m.tube(
            [
                q - 0.237 * Z + Y * 0.384,
                q - 0.207 * Z + Y * 0.666,
                q - 0.15 * Z + Y * 0.724,
                q + 0.346 * Z + Y * 0.721,
            ],
            0.03,
            IRON,
            7,
        )
    for j in range(4):
        q = p + 0.473 * Y + Z * (j - 1.5) * 0.157
        m.beam(q - 1.4 * X, q + 1.4 * X, 0.147, 0.074, WOOD, 0.014)
    for j in range(3):
        q = p + Y * (0.688 + j * 0.149) + Z * (0.305 + 0.039 * j)
        m.beam(q - 1.4 * X, q + 1.4 * X, 0.074, 0.126, CEDAR, 0.015)
        for s in SIDES:
            m.disc(q + X * 1.03 * s - Z * 0.041, X * 0.019, -Y * 0.019, IRON, 6)


def awning(m, corners):
    pts = []
    for x, z, h in corners:
        p = at(x, z, h)
        pts.append(p)
        if (x, z) == (16, -11):
            # One existing light shares this corner. Fork the two feet over
            # it, retaining both the light and the original canopy anchor.
            for s in SIDES:
                m.rod(at(x + 0.331 * s, z, 0.027), p - Y * 3.132, 0.072, IRON, 8)
            m.rod(p - 3.182 * Y, p, 0.092, IRON, 9)
        else:
            ground_post(m, x, z, p[1], 0.091, IRON)
        m.rod(p - 0.062 * Y, p + 0.051 * Y, 0.121, HONEY, 9)
    mid = np.mean(pts, axis=0)
    center = mid - Y * 0.51
    if np.cross(pts[1] - pts[0], pts[2] - pts[1])[1] < 0:
        pts.reverse()
    pts = [p + 0.23 * unit(mid - p) - 0.135 * Y for p in pts]
    for j in range(3):
        a, b = pts[j - 1], pts[j]
        m.rod(a, a + 0.312 * unit(a - mid) + 0.135 * Y, 0.027, IRON, 6, False)
        inward = unit(mid - (a + b) / 2)
        edge = [
            a + t * (b - a) + 4 * t * (1 - t) * (0.314 * inward - 0.166 * Y)
            for t in np.linspace(0, 1, 13)
        ]
        for i, (q, r) in enumerate(pairwise(edge)):

            def panel(p, t):
                return center + (p - center) * t - Y * (0.225 * t * (1 - t))

            cell = IVORY if i in (0, 1, 10, 11) else HONEY
            m.face([center, panel(q, 0.38), panel(r, 0.38)], cell)
            for lo, hi in [(0.38, 0.73), (0.73, 1)]:
                m.face([panel(q, lo), panel(q, hi), panel(r, hi), panel(r, lo)], cell)
            m.face([q, q - 0.059 * Y, r - 0.059 * Y, r], RED)
        m.tube(edge, 0.032, RED, 6)
        m.tube([center, a], 0.018, CEDAR, 5)


def playground(m, nodes):
    hills(m, nodes)
    fence(m)
    level = nodes["slide_0_top"][1] - 0.2
    for i in range(3):
        clubhouse(m, nodes, i)
        if i == 0:
            barrel(m, nodes)
        else:
            open_slide(m, nodes, i)
    link_bridge(m, level)
    stairs(m, level)
    scramble(m)
    pyramid(m)
    tunnel(m)
    logs(m)
    swings(m)
    river_bed(m)
    sensory_panels(m)
    stepping_stones(m)
    roundabout(m, 12, -3, 1.2)
    roundabout(m, 13, -7, 0.7)
    for x, z in [(-11, 11), (9, -11), (13, 11)]:
        bench(m, x, z)
    awning(m, [(-16, 12, 3.8), (-7, 12, 4.2), (-14, 7, 3.5)])
    awning(m, [(8, -10, 4), (16, -11, 4.4), (15, -4, 3.8)])


def generate(path):
    name = path.stem
    doc, buf = read_glb(path)
    nodes = {
        node["name"]: np.asarray(node["translation"])
        for node in doc["nodes"]
        if "translation" in node
    }
    # glTF buffers are kept in their original order. Offsets can change,
    # but every other surface is copied unmodified, including water_jets.
    m = PlayMesh()
    if name == PAD:
        splash(m, nodes)
    else:
        assert name == PLAY
        playground(m, nodes)
    v, f = m.arrays()
    (surface,) = next(
        mesh["primitives"] for mesh in doc["meshes"] if mesh["name"] == name
    )
    attr = surface["attributes"]
    pos = doc["accessors"][attr["POSITION"]]
    assert np.array_equal(v[:, :3].min(0), pos["min"]), v[:, :3].min(0)
    assert np.array_equal(v[:, :3].max(0), pos["max"]), v[:, :3].max(0)
    assert np.isfinite(v).all()
    index = surface["indices"]
    dtype = {5123: "<u2", 5125: "<u4"}[doc["accessors"][index]["componentType"]]
    assert f.min() >= 0 and f.max() < np.iinfo(dtype).max
    new = {
        attr["POSITION"]: v[:, :3],
        attr["NORMAL"]: v[:, 3:6],
        attr["TEXCOORD_0"]: v[:, 6:8],
        attr["TANGENT"]: v[:, 8:12],
        index: f.astype(dtype).ravel(),
    }
    out = bytearray()
    for i, acc in enumerate(doc["accessors"]):
        assert acc["bufferView"] == i
        if i in new:
            block = new[i].tobytes()
            acc["count"] = len(new[i])
        else:
            block = raw(doc, buf, i)
        doc["bufferViews"][i].update(byteOffset=len(out), byteLength=len(block))
        out.extend(block)
        out.extend(b"\0" * (-len(out) % 4))
    doc["buffers"][0]["byteLength"] = len(out)
    doc["asset"]["generator"] = "build_sunday_unity_play.py"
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
    args = parser.parse_args()
    for stem in (PLAY, PAD):
        path = args.directory / (stem + ".glb")
        result = generate(path)
        if path.read_bytes() != result:
            install(path, result)
        print(path)
