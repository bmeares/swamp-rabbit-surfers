"""Rebuild the Saturday Market tent and curbside kitchen. Python 3 + NumPy.

Run python3 assets-src/build_market_days.py [path/to/props]. Run after any
legacy build_street_props.py export. Coordinates are metres, +Y up, -Z front.
All paint, fruit shading and fabric checks are vertex colours. Reuse the street
prop PBR atlas and lamp UVs so World._night_map can still replace the material.
"""

import argparse
import json
import struct
from math import cos, pi, sin, tau
from pathlib import Path
from tempfile import NamedTemporaryFile

import numpy as np

X, Y, Z = np.eye(3)
# Cell 7 is the atlas' ivory textile. 10 is the pool of incandescent light.
IVORY, LAMP = 7, 10
cream, butter, gold = "fff4d0", "ffca58", "ea862f"
red, rose, wine = "eb4933", "fb7955", "852d36"
mint, teal, pine = "84dfc0", "16998d", "124843"
green, lime, olive = "64aa48", "bad853", "327248"
ink, rubber, steel = "23333d", "27232d", "b3c7c6"
wood, maple, bark = "b66a38", "f5b560", "63332b"


def unit(v):
    return v / np.maximum(1e-10, np.linalg.norm(v, axis=-1, keepdims=True))


def rgb(c):
    return np.array(list(bytes.fromhex(c)) if isinstance(c, str) else c, float)


def frame(n):
    n = unit(np.array(n, float))
    a = unit(np.cross(Y if abs(n[1]) < 0.95 else -Z, n))
    return a, np.cross(n, a), n


def angles(n):
    return np.arange(n) * tau / n


def outline(w, h, r, steps):
    if not r:
        return np.array([(w / 2, h / 2), (-w / 2, h / 2), (-w / 2, -h / 2), (w / 2, -h / 2)])
    r = min(r, 0.49 * w, 0.49 * h)
    return np.array(
        [
            (u * (w / 2 - r) + r * cos(t), v * (h / 2 - r) + r * sin(t))
            for i, (u, v) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1)))
            for t in np.linspace(i * pi / 2, (i + 1) * pi / 2, steps + 1)
        ]
    )


class Model:
    def __init__(self):
        self.vertices = []
        self.tris = []

    def patch(self, rows, c, out, wrap=False, cell=IVORY, normals=None):
        p = np.asarray(rows, float)
        h, w = p.shape[:2]
        u = np.roll(p, -1, 1) - np.roll(p, 1, 1) if wrap else np.gradient(p, axis=1)
        v = np.gradient(p, axis=0)
        normal = unit(np.cross(unit(u), unit(v))) if normals is None else normals
        if np.sum(normal * out) < 0:
            normal = -normal
        rev = np.sum(np.cross(u, v) * normal) < 0
        cols = np.broadcast_to(rgb(c), p.shape)
        base = len(self.vertices)
        for j in range(h):
            for i in range(w):
                self.vertices.append((*p[j, i], *normal[j, i], *cols[j, i], cell))
                if j and (i or wrap):
                    b = base + j * w + i
                    a = b - 1 if i else b + w - 1
                    q = (a - w, b - w, b, a)
                    if rev:
                        q = q[::-1]
                    self.tris.extend([(q[0], q[1], q[2]), (q[0], q[2], q[3])])

    def face(self, points, c, out, cell=IVORY):
        pts = np.asarray(points, float)
        n = unit(np.asarray(out, float))
        start = len(self.vertices)
        for p, col in zip(pts, np.broadcast_to(rgb(c), pts.shape)):
            self.vertices.append((*p, *n, *col, cell))
        for i in range(1, len(pts) - 1):
            f = (start, start + i, start + i + 1)
            if np.dot(np.cross(pts[i] - pts[0], pts[i + 1] - pts[0]), n) < 0:
                f = f[::-1]
            self.tris.append(f)

    def box(self, p, size, c):
        p = np.asarray(p)
        for i, n in enumerate((X, Y, Z)):
            a, b = np.roll(n, 1) * size / 2, np.roll(n, 2) * size / 2
            for s in (-1, 1):
                o = p + n * size * s / 2
                self.face([o - a - b, o + a - b, o + a + b, o - a + b], c, n * s)

    def block(self, p, size, c, r=0.05, bevel=0.018, n=2, axis=Y):
        """Rounded cabinet. Round the two cap lips independently of the plan radius."""
        a, b, d = frame(axis)
        w, h, depth = np.abs([a, b, d]) @ size
        bevel = min(bevel, depth * 0.42, r * 0.8)
        profile = outline(w, h, r, n)

        def ring(z, k):
            x, y = (profile * (1 - k / np.array([w, h]))).T
            return p + z * d + x[:, None] * a + y[:, None] * b

        t = depth / 2
        rows = [ring(-t, 2 * bevel), ring(-t + bevel, 0), ring(t - bevel, 0), ring(t, 2 * bevel)]
        self.patch(rows, rgb(c) * np.array([0.76, 0.9, 1, 1.06])[:, None, None], np.array(rows) - p, True)
        self.face(rows[0], rgb(c) * 0.75, -d)
        self.face(rows[-1], rgb(c) * 1.06, d)

    def lathe(self, origin, axis, profile, c, n=10, cell=IVORY, caps=True):
        a, b, d = frame(axis)
        sides = np.array([a * cos(t) + b * sin(t) for t in angles(n)])
        rings = [origin + d * z + sides * r for z, r in profile]
        colors = np.broadcast_to(rgb(c), (len(profile), 3))
        self.patch(rings, colors[:, None, :], sides, True, cell)
        if caps:
            self.face(rings[0], colors[0], -d, cell)
            self.face(rings[-1], colors[-1], d, cell)

    def rod(self, a, b, r, c, n=6, caps=False):
        d = np.subtract(b, a)
        self.lathe(a, d, [(0, r), (np.linalg.norm(d), r)], c, n, caps=caps)

    def fruit(self, p, r, c, n=7, axis=Y, cell=IVORY):
        a, b, d = frame(axis)
        w, h, depth = np.broadcast_to(r, (3,))
        sides = np.array([w * a * cos(t) + depth * b * sin(t) for t in angles(n)])
        rings = [
            p + d * h * z + sides * rr for z, rr in [(-0.92, 0.42), (-0.12, 1), (0.63, 0.87), (0.95, 0.45)]
        ]
        colors = np.array(
            [
                rgb(c) * (0.72, 0.54, 0.58),
                rgb(c) * (0.98, 0.84, 0.82),
                rgb(c),
                rgb(c) * 0.68 + rgb(cream) * 0.32,
            ]
        )
        self.patch(rings, colors[:, None, :], sides, True, cell, normals=unit(np.array(rings) - p))
        self.face(rings[0], colors[0], -d, cell)
        self.face(rings[-1], colors[-1], d, cell)

    def leaf(self, p, q, width, c=green, out=-Z):
        a = np.subtract(q, p)
        b = unit(np.cross(out, a)) * width
        m = p + a * 0.46 + out * width * 0.38
        for side in (-1, 1):
            k = m + b * side - out * width * 0.45
            normal = unit(out + side * b / width * 0.48)
            self.face([p, k, m], rgb(c) * 0.78, normal)
            self.face([m, k, q], rgb(c) * 1.13, normal)

    def badge(self, p, axis, r):
        """Blushed Upstate peach and two leaves, in relief."""
        a, b, d = frame(axis)

        def at(x, y, z):
            return p + r * (x * a + y * b + z * d)

        self.lathe(p, d, np.array([(-0.13, 1), (0.025, 1), (0.07, 0.94)]) * r, maple, 20)
        self.lathe(p, d, np.array([(0.068, 0.875), (0.085, 0.875)]) * r, pine, 20)
        for side in (-1, 1):
            self.fruit(
                at(0.18 * side, -0.13, 0.115),
                r * np.array([0.36, 0.47, 0.172]),
                "ffad45" if side == 1 else rose,
                9,
                axis=b,
            )
        self.leaf(at(0, 0.29, 0.17), at(0.58, 0.57, 0.145), 0.17 * r, lime, d)
        self.leaf(at(0, 0.29, 0.17), at(-0.42, 0.63, 0.145), 0.155 * r, green, d)


def jars(m, p, n=4, step=0.17):
    for i in range(n):
        o = np.asarray(p) + i * step * X
        jam = [gold, red, "bd3f57", butter][i % 4]
        m.lathe(
            o,
            Y,
            [(0, 0.056), (0.03, 0.073), (0.175, 0.073), (0.2, 0.054)],
            [rgb(bark), rgb(jam) * 0.85, rgb(jam), rgb(butter)],
            6,
        )
        m.lathe(o, Y, [(0.055, 0.075), (0.13, 0.075)], cream, 6, caps=False)
        m.lathe(o, Y, [(0.195, 0.068), (0.23, 0.066)], red if i % 2 else butter, 6)


def garland(m, p, q, drop, count):
    def point(t):
        return np.asarray(p) * (1 - t) + np.asarray(q) * t - Y * (drop * sin(pi * t))

    for i in range(count):
        a, b = point(i / count), point((i + 1) / count)
        m.rod(a, b, 0.01, bark, 4)
        t = (i + 0.5) / count
        c = (a + b) * 0.5
        if i % 2:
            m.rod(c, c - Y * 0.058, 0.026, pine, 5)
            m.fruit(c - Y * 0.092, 0.054, cream, 6, cell=LAMP)
        else:
            m.face(
                [point(t - 0.36 / count), point(t + 0.36 / count), c - Y * 0.205],
                [rose, butter, teal, red][(i // 2) % 4],
                unit(np.cross(Y, b - a)),
            )


def canopy(m):
    # Curved cotton roof with four tension seams, contrasting welt and scalloped hem.
    for d in (-Z, X, Z, -X):
        a = np.cross(Y, d)

        def edge(t, s, d=d, a=a):
            y = 3.18 - 0.77 * s - 0.13 * sin(pi * s) - 0.065 * sin(t * pi) * s
            p = d * (1.55 * s) + a * ((2 * t - 1) * 1.55 * s) + Y * y
            p[2] *= 1.558 / 1.55 if p[2] < 0 else 1.0
            return p

        for j in range(7):
            steps = [(j + i / 5) / 7 for i in range(6)]
            cloth = "fff8e9" if j % 2 else "f8e5ce"
            roof = [[edge(t, s) for t in steps] for s in [0.025, 0.42, 1]]
            m.patch(roof, rgb(cloth) * np.array([1, 0.965, 0.96])[:, None, None], Y)
            m.face([[0, 3.18, 0], roof[0][0], roof[0][-1]], cloth, Y)
            row = roof[-1]
            c = teal if j % 2 else "208376"
            sag = [0.173 + 0.078 * sin(i * pi / 5) ** 0.68 for i in range(6)]
            hem = [pt - Y * h for pt, h in zip(row, sag)]
            m.patch([row, [p + 0.055 * Y for p in hem]], cloth, d)
            m.patch([[p + 0.055 * Y for p in hem], [p + 0.022 * Y for p in hem]], c, d)
            m.patch([[p + 0.022 * Y for p in hem], hem], butter, d)
        m.rod(a * 1.42 + d * 1.42 + 2.28 * Y, -a * 1.42 + d * 1.42 + 2.28 * Y, 0.032, steel)
        m.rod(a * 1.42 + d * 1.42 + 2.28 * Y, 2.98 * Y, 0.03, steel)
    for x in (-1.42, 1.42):
        for z in (-1.42, 1.42):
            o = x * X + z * Z
            m.lathe(o, Y, [(0, 0.13), (0.065, 0.13), (0.11, 0.092), (0.27, 0.08)], pine, 8)
            m.rod(o + Y * 0.23, o + Y * 2.32, 0.048, "ffdd98", 8)
            for h in [0.29, 1.23, 2.03]:
                m.lathe(o + Y * h, Y, [(-0.04, 0.063), (0.027, 0.063), (0.049, 0.053)], teal, 6)
        garland(m, (x, 2.18, -1.42), (x, 2.18, 1.42), 0.22, 9)
    # A sun-baked oak sign hangs below the front trim.
    m.block((0, 1.911, -1.34), (1.25, 0.254, 0.092), wood, 0.11, 0.015, axis=-Z)
    m.block((0, 1.92, -1.388), (1.19, 0.199, 0.056), pine, 0.095, 0.01, axis=-Z)
    m.badge(np.array([0, 1.904, -1.446]), -Z, 0.332)
    for s in [-1, 1]:
        m.rod((s * 0.465, 1.99, -1.34), (s * 0.465, 2.3, -1.34), 0.016, bark)
        for i in range(3):
            m.leaf(
                (s * (0.32 + i * 0.07), 1.90, -1.422), (s * (0.39 + i * 0.07), 1.96, -1.422), 0.018, butter
            )
        garland(m, (s * 0.56, 1.965, -1.42), (s * 1.42, 2.16, -1.42), 0.11, 5)


def tablecloth(m):
    # Red gingham running continuously around the corners. Individual checks
    # follow the pleats, with cool shadow at the hem and under the table edge.
    m.box((0, 0.827, 0.85), (2.46, 0.10, 0.86), bark)
    m.box((0, 0.886, 0.85), (2.5, 0.03, 0.90), cream)
    for d in [X, -X, -Z, Z]:
        a = np.cross(Y, d)
        n = 18 if d[2] else 6
        o = Z * 0.85 + d * (0.45 if d[2] else 1.25)

        def point(i, j, o=o, a=a, n=n, d=d):
            fold = sin(i * pi / 2)
            return (
                o
                + a * (i / n - 0.5) * ((0.90 if n == 6 else 2.5) + 0.08 * (j / 6) ** 2)
                + Y * (0.90 - j * 0.134 + 0.015 * fold * j / 6)
                + d * ((0.04 + 0.027 * fold) * (j / 6) ** 2)
            )

        for i in range(n):
            for j in range(6):
                pigment = rgb([cream, "fa9480", red][i % 2 + j % 2])

                def color(k, l, pigment=pigment):
                    return (
                        pigment
                        * (0.93 + 0.07 * sin(k * pi / 2))
                        * (0.84 if l == 0 else 1 - 0.24 * (l / 6) ** 3)
                    )

                cells = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                m.face([point(*v) for v in cells], [color(*v) for v in cells], d)


def crate(m, p, w=0.752):
    for j in range(3):
        m.box(p + Y * (0.046 + 0.087 * j), (w, 0.076, 0.584), [wood, "de8945", maple][j])
    for s in (-1, 1):
        for k in (-1, 1):
            m.box(p + s * X * (w * 0.5 - 0.041) + k * Z * 0.291 + Y * 0.136, (0.08, 0.26, 0.04), wood)
        m.box(p + Y * 0.17 + s * Z * 0.303, (0.267, 0.122, 0.019), bark)
        m.box(p + Y * 0.175 + s * Z * 0.315, (0.224, 0.091, 0.01), cream)
        for i in [-1, 0, 1]:
            m.box(p + Y * 0.173 + s * Z * 0.324 + X * i * 0.05, (0.023, 0.04 if i else 0.056, 0.009), pine)


def bouquet(m, p):
    m.lathe(p, Y, [(0, 0.125), (0.265, 0.159), (0.27, 0.177), (0.302, 0.179)], teal, 9)
    m.lathe(p, Y, [(0.28, 0.181), (0.309, 0.181)], butter, 9, caps=False)
    for i, t in enumerate(angles(6)):
        a = X * cos(t) + Z * sin(t)
        q = p + Y * (0.49 + 0.105 * sin(2 * t)) + a * 0.173
        d = unit(a + 0.53 * Y)
        m.rod(p + Y * 0.25, q, 0.009, olive, 4)
        m.leaf(p + Y * 0.245, p + a * 0.255 + Y * 0.406, 0.05, lime, d)
        b, c, _ = frame(d)
        for angle in angles(6):
            side = b * cos(angle) + c * sin(angle)
            m.leaf(q, q + side * 0.105, 0.037, [butter, rose, "ffce4c", cream][i % 4], d)
        m.fruit(q + d * 0.021, 0.042, bark if i % 2 == 0 else gold, 5)


def tent(m):
    canopy(m)
    tablecloth(m)
    # Peach pyramids, rosy tomatoes and fresh greens above slatted crates.
    for j, x in enumerate((-0.80, 0, 0.80)):
        p = x * X + 0.904 * Y + 0.87 * Z
        crate(m, p)
        for k in range(2):
            for i in range(4 - k):
                for l in range(3 - k):
                    q = (
                        p
                        + X * (i - 1.5 + k * 0.5) * 0.17
                        + Z * (l - 1 + 0.5 * k) * 0.179
                        + Y * (0.302 + 0.124 * k)
                    )
                    q += Y * 0.024 * sin(7 * i + l) + X * 0.009 * cos(7 * l + i)
                    palette = [(red, "fc563a"), ("ff9e3d", "ffd24c"), (green, lime)][j]
                    m.fruit(q, (0.098, 0.096, 0.095), palette[(i + l + k) % 2], 5)
                    if k or (i + l) % 2:
                        m.leaf(
                            q + Y * 0.078,
                            q + Y * 0.134 + X * (0.09 if (i + k) % 2 else -0.09),
                            0.033,
                            olive if j != 2 else green,
                        )
    # Honey and preserves on a tiered display with galvanized flower buckets.
    for s in (-1, 1):
        x = s * 1.118
        m.box((x, 0.485, -0.61), (0.52, 0.89, 1.26), pine)
        for sign in (-1, 1):
            m.box((x + sign * 0.232, 0.49, -1.256), (0.048, 0.82, 0.038), pine)
            for h in [0.24, 0.72]:
                m.lathe((x + sign * 0.232, h, -1.278), -Z, [(0, 0.016), (0.006, 0.016)], butter, 5)
        for j in range(5):
            m.box((x, 0.138 + 0.156 * j, -0.61), (0.535, 0.138, 1.27), "208376" if j % 2 else teal)
        m.block((x, 0.936, -0.61), (0.618, 0.10, 1.35), maple)
        bouquet(m, np.array([x, 0.986, -1.01]))
        m.box((x, 1.05, -0.281), (0.529, 0.128, 0.406), wood)
        jars(m, (x - 0.166, 1.114, -0.22), 3)
        jars(m, (x - 0.166, 0.987, -0.578), 3)


def wheel(m, s, z):
    # Domed hub, inset cream whitewall, deep rubber shoulder, roll-formed fender.
    p = np.array([0, 0.45, z])
    d = s * X
    m.lathe(p, d, [(0.78, 0.35), (0.84, 0.45), (1.09, 0.45), (1.154, 0.405), (1.18, 0.31)], rubber, 16)
    m.lathe(p, d, [(1.18, 0.332), (1.194, 0.304), (1.195, 0.242)], cream, 16, caps=False)
    m.lathe(p, d, [(1.193, 0.248), (1.219, 0.187), (1.22, 0.111)], teal, 16, caps=False)
    m.lathe(p, d, [(1.222, 0.128), (1.249, 0.109), (1.263, 0.067)], butter, 10)
    arc = np.linspace(-0.05, pi + 0.05, 13)
    radial = np.array([Z * cos(t) + Y * sin(t) for t in arc])
    profiles = [(1.069, 0.454), (1.157, 0.491), (1.17, 0.526), (1.147, 0.564), (1.056, 0.566)]
    rings = [p + d * x + radial * r for x, r in profiles]
    m.patch(rings, np.array([rgb(k) for k in [pine, teal, mint, "7ad9b0", teal]])[:, None, :], d)
    m.face([p + d * 1.072 + v * 0.495 for v in radial], ink, d)


def glint(m, p, axis, width, h):
    a, b, d = frame(axis)
    for x, w in [(-0.24, 0.118), (-0.085, 0.043)]:
        q = p + a * width * x - b * h * 0.42
        m.face(
            [
                q,
                q + a * width * w,
                q + a * (width * w + h * 0.54) + b * h * 0.84,
                q + a * h * 0.54 + b * h * 0.84,
            ],
            [rgb(c) for c in ("416777", "416777", "9ccec9", "9ccec9")],
            d,
        )


def cab(m):
    # Cab-over split windshield, wrapped glass corners and a broad visor.
    m.block((0, 1.885, -1.95), (2.128, 1.14, 1.98), cream, 0.30, 0.09, 3)
    m.block((0, 1.932, -2.04), (2.158, 0.824, 1.886), ink, 0.31, 0.033, 4)
    rings = []
    profile = outline(2.186, 1.91, 0.32, 5)
    for h, k in [(1.557, 0.996), (1.599, 1), (2.23, 1), (2.29, 0.996)]:
        rings.append([np.array([x * k, h, -2.045 - z * k]) for x, z in profile])
    cols = np.array([rgb(c) for c in ("213343", "325369", "588294", "27394a")])
    m.patch(rings, cols[:, None, :], np.array(rings) - [0, 1.94, -2.045], True)
    m.box((0, 1.937, -3.002), (0.063, 0.818, 0.026), ink)
    for side in (-1, 1):
        m.rod((side * 0.118, 1.545, -3.026), (side * 0.473, 1.621, -3.026), 0.015, ink, 5)
        m.rod((side * 0.219, 1.602, -3.026), (side * 0.704, 1.64, -3.026), 0.019, ink, 5, True)
    for side in (-1, 1):
        glint(m, (0.412 * side, 1.919, -3.006), -Z, 0.737, 0.656)
        m.box((side * 1.095, 1.923, -2.53), (0.026, 0.814, 0.077), cream)
        m.box((side * 1.095, 1.924, -1.415), (0.026, 0.817, 0.166), cream)
        glint(m, (side * 1.097, 1.92, -2.014), X * side, 0.964, 0.723)
        for h in [1.722, 1.804]:
            m.rod((side * 1.075, h, -2.53), (side * 1.329, h + 0.047, -2.48), 0.024, ink)
        m.block((side * 1.341, 1.87, -2.49), (0.178, 0.352, 0.178), teal, 0.08, 0.036, 2, axis=Z)
        m.block((side * 1.341, 1.87, -2.399), (0.142, 0.295, 0.027), ink, 0.066, 0.006, 1, axis=Z)
        m.box((side * 1.067, 1.144, -1.364), (0.022, 0.551, 0.013), pine)
        m.box((side * 1.094, 1.193, -1.544), (0.064, 0.052, 0.225), butter)
    m.block((0, 2.399, -1.93), (2.273, 0.192, 2.289), cream, 0.378, 0.062, 4)
    m.block((0, 2.347, -1.93), (2.289, 0.049, 2.315), butter, 0.385, 0.016, 3)
    for x in [-0.39, 0, 0.39]:
        m.fruit((x, 2.463, -3.034), (0.081, 0.044, 0.047), butter, 7, cell=LAMP)
    # Bumper, gold whiskers and a familiar pair of oversized milk-glass lamps.
    m.block((0, 0.576, -2.999), (2.191, 0.208, 0.252), cream, 0.119, 0.048, 3)
    m.block((0, 0.574, -3.051), (2.198, 0.064, 0.145), gold, 0.07, 0.017, 2)
    m.block((0, 0.954, -2.99), (1.105, 0.441, 0.091), pine, 0.17, 0.022, 3, axis=-Z)
    for i in range(3):
        m.block(
            (0, 0.84 + i * 0.103, -3.041),
            (0.84 if i == 0 else 0.948, 0.038, 0.036),
            mint,
            0.018,
            0.007,
            1,
            axis=-Z,
        )
    for x in (-0.791, 0.791):
        o = np.array([x, 1.023, -2.958])
        m.lathe(o, -Z, [(-0.05, 0.22), (0.048, 0.218), (0.083, 0.188)], cream, 16)
        m.lathe(o, -Z, [(0.083, 0.176), (0.101, 0.169)], gold, 16, caps=False)
        m.lathe(o, -Z, [(0.103, 0.151), (0.137, 0.131), (0.151, 0.085)], cream, 16, cell=LAMP)
    m.badge(np.array([0, 1.293, -3.013]), -Z, 0.138)


def kitchen(m):
    # Actual open window. The deep wall, shelves, lamp rail and bottles are
    # visible in parallax from both ends of the serving counter.
    m.block((-0.283, 2.05, 0.825), (1.604, 1.522, 4.308), cream, 0.22, 0.053, 3)
    for z, w in [(-1.02, 0.62), (2.488, 0.986)]:
        m.block((0.59, 2.05, z), (0.99, 1.52, w), cream, 0.159, 0.05, 2)
    m.block((0, 2.70, 0.825), (2.19, 0.34, 4.32), cream, 0.242, 0.047, 3)
    m.block((0, 2.864, 0.825), (2.264, 0.136, 4.37), teal, 0.269, 0.04, 3)
    m.block((0, 2.975, 0.825), (2.26, 0.213, 4.378), cream, 0.26, 0.088, 3)
    # Fluted rooftop extractor.
    m.block((-0.179, 3.158, 1.801), (1.19, 0.214, 0.95), steel, 0.15, 0.056)
    for i in range(6):
        m.box((-0.179, 3.26, 1.496 + i * 0.129), (0.82, 0.009, 0.066), ink)
    m.box((0.526, 1.98, 0.62), (0.061, 1.117, 2.78), "74412c")
    for z in (-0.666, 1.916):
        m.box((0.81, 1.971, z), (0.64, 1.148, 0.092), wood)
        m.box((1.12, 1.971, z), (0.09, 1.143, 0.115), maple)
    m.box((0.742, 1.955, 0.622), (0.415, 0.056, 2.472), maple)
    m.box((0.819, 2.465, 0.622), (0.124, 0.063, 2.478), wood)
    for j in range(9):
        o = np.array([0.764, 1.986, -0.428 + 0.257 * j])
        hue = [teal, red, gold, lime, rose][j % 5]
        m.lathe(o, Y, [(0, 0.078), (0.201, 0.078), (0.24, 0.041), (0.305, 0.038)], hue, 7)
        m.lathe(o, Y, [(0.047, 0.08), (0.154, 0.08)], cream, 7, caps=False)
        m.lathe(o, Y, [(0.296, 0.042), (0.332, 0.047)], butter, 6)
    for z in [-0.399, 0.605, 1.603]:
        o = np.array([0.833, 2.441, z])
        m.rod(o, o - 0.104 * Y, 0.016, bark)
        m.lathe(o, Y, [(-0.174, 0.135), (-0.074, 0.042)], red, 9)
        m.fruit(o - 0.182 * Y, 0.068, butter, 7, cell=LAMP)
    for z in [1.083, 1.417]:
        m.lathe((0.874, 1.469, z), Y, [(0, 0.13), (0.28, 0.13), (0.314, 0.106), (0.33, 0.071)], steel, 10)
        m.lathe((0.874, 1.792, z), Y, [(0, 0.045), (0.042, 0.042)], ink, 8)
    # Oak counter sits just under the interaction empty. Keep the centre
    # clear for the game's existing menu pole.
    m.block((1.389, 1.339, 0.55), (0.824, 0.111, 3.074), maple, 0.105, 0.027)
    m.box((0.776, 1.453, 0.63), (0.616, 0.04, 2.481), wood)
    m.block((1.374, 1.268, 0.55), (0.785, 0.056, 3.019), wine, 0.073, 0.016)
    for z in [-0.67, 1.77]:
        m.rod((1.065, 0.852, z), (1.67, 1.278, z), 0.041, wood, 6)
    for i in range(3):
        o = np.array([1.44, 1.395, -0.649 + i * 0.148])
        m.lathe(o, Y, [(0, 0.053), (0.172, 0.078), (0.191, 0.078)], red if i % 2 == 0 else teal, 8)
        m.lathe(o, Y, [(0.181, 0.086), (0.208, 0.071)], cream, 8)
        m.rod(o + 0.194 * Y, o + 0.31 * Y + 0.032 * Z, 0.012, butter, 5, True)
    for i, c in enumerate([red, butter]):
        m.lathe(
            (1.473, 1.396, 1.535 + i * 0.163),
            Y,
            [(0, 0.069), (0.195, 0.067), (0.231, 0.036), (0.307, 0.009)],
            c,
            8,
        )
    # Fabric awning rolls over the batten into a row of scallops.
    for j in range(11):
        c = red if j % 2 == 0 else cream
        zz = np.linspace(-1.012 + j * 0.284, -1.012 + (j + 1) * 0.284, 5)
        rows = [
            [(x, h, z) for z in zz]
            for x, h in [(1.067, 2.786), (1.605, 2.692), (1.966, 2.584), (2.02, 2.513)]
        ]
        m.patch(rows, rgb(c) * np.array([0.82, 1.06, 0.98, 0.8])[:, None, None], Y)
        edge = [(2.02, 2.4 - 0.086 * sin(i * pi / 4), z) for i, z in enumerate(zz)]
        m.patch([rows[-1], edge], c, X)
        m.patch([edge, np.array(edge) - Y * 0.025], butter, X)
    for z in [-0.927, 2.029]:
        m.rod((1.065, 1.865, z), (1.909, 2.558, z), 0.027, wood)
    m.rod((1.93, 2.491, -0.98), (1.93, 2.491, 2.068), 0.041, maple, 8, True)
    garland(m, (1.874, 2.456, -0.93), (1.874, 2.456, 2.03), 0.177, 12)
    # Two-tone sunshine pinstripes on the service side.
    for side in [-1, 1]:
        for i in range(3):
            z = 0.55 + side * (0.34 + i * 0.21)
            m.leaf((1.076, 0.845, z), (1.076, 1.036, z + side * 0.21), 0.069, butter, X)
    m.badge(np.array([1.087, 0.93, 0.55]), X, 0.251)


def truck(m):
    m.block((0, 0.502, 0), (1.845, 0.347, 5.563), ink, 0.17, 0.054)
    m.block((0, 0.936, 0), (2.14, 0.959, 5.984), teal, 0.277, 0.095, 4)
    m.block((0, 1.395, 0), (2.163, 0.12, 6.008), mint, 0.27, 0.037, 3)
    m.block((0, 1.343, 0), (2.171, 0.042, 6.01), butter, 0.27, 0.014, 3)
    for s in (-1, 1):
        for z in [-2.024, 1.976]:
            wheel(m, s, z)
        m.box((s * 1.071, 0.567, 0), (0.039, 0.074, 2.916), butter)
        m.box((s * 1.08, 0.643, 0), (0.016, 0.027, 2.83), cream)
    cab(m)
    kitchen(m)
    # A little service hatch on the back, with inset glass and paired tail lights.
    m.block((0, 0.565, 2.971), (2.053, 0.164, 0.168), cream, 0.08, 0.027, 1)
    m.block((0, 1.99, 2.986), (1.247, 1.018, 0.047), teal, 0.102, 0.011, 1, axis=Z)
    m.block((0, 2.08, 3.012), (1.062, 0.642, 0.04), ink, 0.088, 0.009, 1, axis=Z)
    glint(m, (0, 2.08, 3.035), Z, 1.04, 0.613)
    m.box((0, 1.615, 3.023), (0.241, 0.049, 0.048), butter)
    m.box((0, 0.915, 3.005), (0.562, 0.186, 0.056), pine)
    m.box((0, 0.915, 3.036), (0.422, 0.122, 0.013), cream)
    for s in (-1, 1):
        for h, c in [(1.126, red), (0.875, gold)]:
            m.lathe((s * 0.797, h, 2.948), Z, [(0, 0.121), (0.067, 0.116), (0.08, 0.093)], c, 9)
    m.badge(np.array([-1.105, 2.066, 0.756]), -X, 0.587)
    for s in (-1, 1):
        for i in range(3):
            z = 0.756 + s * (0.57 + 0.22 * i)
            m.leaf((-1.099, 2.04, z), (-1.1, 2.25, z + s * 0.264), 0.079, teal, -X)
            m.leaf((-1.099, 2.015, z), (-1.1, 1.905, z + s * 0.223), 0.055, gold, -X)


def collision(truck):
    m = Model()
    if truck:
        m.box((0, 1.515, 0), (2.25, 3.03, 6.10), cream)
    else:
        m.box((0, 0.42, 0.85), (2.4, 0.84, 0.70), cream)
        for x in [-1.42, 1.42]:
            for z in [-1.42, 1.42]:
                m.rod((x, 0, z), (x, 2.45, z), 0.055, cream, 8, True)
    return m


def occlusion(pts, n, triangles):
    """Bake soft contact shade. Sample surface area into directional depth maps.
    Everything is static, so this works even on the low mobile lighting tier.
    """
    a, b, c = pts[triangles].transpose(1, 0, 2)
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1) * 0.5
    count = np.ceil(area * 1700).astype(int)
    i = np.repeat(np.arange(len(a)), count)
    u, v = np.random.default_rng(153).random((2, len(i), 1))
    cloud = a[i] + np.sqrt(u) * (b[i] - a[i] + v * (c[i] - b[i]))
    total = np.zeros(len(pts))
    shade = np.zeros(len(pts))
    for j in range(32):
        h = (j + 0.5) / 16 - 1
        angle = j * 2.39996323
        x, y, d = frame(Y * h + (X * cos(angle) + Z * sin(angle)) * np.sqrt(1 - h * h))

        def project(p, x=x, y=y, d=d):
            s, t = ((p @ np.array([x, y]).T) * 26 + 128).astype(int).T
            return s * 256 + t, p @ d

        ids, z = project(cloud)
        depth = np.full(256 * 256, -10.0)
        np.maximum.at(depth, ids, z)
        loc, distance = project(pts + n * 0.033)
        weight = np.maximum(n @ d, 0)
        total += weight
        shade += weight * (depth[loc] > distance + 0.036)
    return 1 - np.clip(shade / total * 1.38, 0, 1)[:, None] * np.array([0.48, 0.53, 0.44])


def export(directory, name, create):
    truck = name == "food_truck"
    visual = Model()
    create(visual)
    assert 1000 <= len(visual.tris) <= 10000, (name, len(visual.tris))
    bounds = (
        [[-1.43, 0, -3.125], [2.02, 3.265, 3.055]] if truck else [[-1.55, 0, -1.558], [1.55, 3.18, 1.55]]
    )
    anchors = (
        {"counter": [1.65, 1.4, 0.55], "service": [2.3, 0, 0.55], "light": [1.8, 2.35, 0.55]}
        if truck
        else {"counter": [0, 0.88, 0.45], "service": [0, 0, -2.05]}
    )
    anchors["front_reference"] = [0, 0, bounds[0][2]]
    nodes = [{"name": k, "translation": v} for k, v in anchors.items()]
    meshes = []
    accessors = []
    views = []
    data = bytearray()

    def add(array, kind, dtype="<f4", **extra):
        a = np.asarray(array, dtype=dtype)
        assert np.isfinite(a).all()
        index = len(views)
        views.append({"buffer": 0, "byteOffset": len(data), "byteLength": a.nbytes})
        data.extend(a.tobytes())
        data.extend(bytes(-len(data) % 4))
        accessors.append(
            dict(
                bufferView=index,
                componentType={"<f4": 5126, "<u2": 5123, "u1": 5121}[dtype],
                count=len(a),
                type=kind,
                **extra,
            )
        )
        return index

    for label, m in ((name, visual), ("structure-colonly", collision(truck))):
        v, ids = np.unique(np.array(m.vertices).round(6), axis=0, return_inverse=True)
        pts = v[:, :3]
        n = v[:, 3:6]
        indices = ids.ravel()[m.tris]
        assert len(pts) < 65536 and np.allclose(np.linalg.norm(n, axis=1), 1, atol=0.001)
        a, b, c = pts[indices].transpose(1, 0, 2)
        assert np.min(np.linalg.norm(np.cross(b - a, c - a), axis=1)) > 1e-9
        attrs = {
            "POSITION": add(pts, "VEC3", min=pts.min(0).tolist(), max=pts.max(0).tolist()),
            "NORMAL": add(n, "VEC3"),
        }
        if m is visual:
            print(name, len(indices), "triangles", len(pts), "vertices", pts.min(0), pts.max(0))
            assert np.allclose([pts.min(0), pts.max(0)], bounds, atol=0.00001)
            cell = v[:, 9]
            uv = (np.c_[cell % 4, cell // 4] + 0.5) / 4
            tangent = unit(np.cross(n, np.eye(3)[np.argmin(abs(n), axis=1)]))
            # Compensate for the warm ivory swatch. Cool the bounce near the ground.
            rgb_linear = np.power(np.clip((v[:, 6:9] + 14) / np.array([247, 239, 218]), 0, 1), 2.4)
            bounce = np.clip((0.56 - pts[:, 1:2]) / 0.56, 0, 1)
            rgb_linear *= 1 - bounce * np.array([0.46, 0.38, 0.23])
            rgb_linear *= occlusion(pts, n, indices)
            colors = np.column_stack((np.rint(rgb_linear * 255), np.full(len(n), 255)))
            attrs.update(
                COLOR_0=add(colors, "VEC4", "u1", normalized=True),
                TEXCOORD_0=add(uv, "VEC2"),
                TANGENT=add(np.c_[tangent, np.ones(len(n))], "VEC4"),
            )
        nodes.append({"name": label, "mesh": len(meshes)})
        primitive = {"attributes": attrs, "indices": add(indices.ravel(), "SCALAR", "<u2"), "material": 0}
        meshes.append({"name": label, "primitives": [primitive]})

    images = [{"uri": f"street_prop_atlas_{kind}.png"} for kind in ["albedo", "normal", "orm", "emissive"]]
    # Preserve the project's canonical texture alias. Only this normal is imported.
    images[1] = {"uri": "../landmarks/trail_atlas_normal.png", "extras": {"srs_uri": images[1]["uri"]}}
    mat = {
        "name": "street_prop_atlas",
        "doubleSided": True,
        "pbrMetallicRoughness": {
            "baseColorTexture": {"index": 0},
            "metallicRoughnessTexture": {"index": 2},
        },
        "normalTexture": {"index": 1},
        "occlusionTexture": {"index": 2},
        "emissiveTexture": {"index": 3},
        "emissiveFactor": [1, 1, 1],
    }
    doc = {
        "asset": {"version": "2.0", "generator": "Sunday Rides / Market Days"},
        "scene": 0,
        "scenes": [{"name": "Scene", "nodes": list(range(len(nodes)))}],
        "nodes": nodes,
        "meshes": meshes,
        "images": images,
        "textures": [{"source": i} for i in range(4)],
        "materials": [mat],
        "bufferViews": views,
        "accessors": accessors,
        "buffers": [{"byteLength": len(data)}],
    }
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    result = (
        struct.pack("<4sIII4s", b"glTF", 2, len(js) + len(data) + 28, len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )
    path = directory / (name + ".glb")
    if path.exists() and path.read_bytes() == result:
        return
    with NamedTemporaryFile(dir=directory, delete=False) as tmp:
        tmp.write(result)
    Path(tmp.name).chmod(0o644)
    Path(tmp.name).replace(path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "directory",
        type=Path,
        nargs="?",
        default=Path(__file__).resolve().parents[1] / "game/assets/v2/props",
    )
    args = parser.parse_args()
    export(args.directory, "market_tent", tent)
    export(args.directory, "food_truck", truck)
