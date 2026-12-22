"""Auro and Spinks Family bridges, Unity Park, Greenville.

Run python assets-src/build_sunday_unity_bridges.py DIR with a v2 landmarks
directory. Requires NumPy, Shapely >= 2.1 and fontTools. The original exports
and later builds both supply the scene, lights, materials and deck collision.
Only the visible bridge primitive is replaced. Geometry is in Godot metres,
Y up, X along span.

The Unity Park aerials show Auro's forked saddles, V crossheads,
lettering and open web. The Spinks approach study shows rolled horizontal
slats in front of the diagonals, timber with silver edge strips and a dark sill.
All the modelling and colour work is procedural. No photos are inputs.
"""

import argparse
import json
import struct
from functools import lru_cache
from itertools import pairwise
from math import cos, sin, tau
from pathlib import Path

import numpy as np
import shapely as shp
from build_sunday_civic import Curves, font
from build_sunday_crossings import BONE, SIDES, Mesh, X, Y, Z, hare, install, raw, unit
from validate_assets import read_glb

AURO = "unity_park_bridge"
SPINKS = AURO + "_west"
SPAN = {AURO: 51, SPINKS: 34}
# Visible budgets include the separate 624-triangle light strip on Auro.
LIMIT = {AURO: 80000, SPINKS: 50719}

INK, IRON, WEB, RUST, RIM = "302836", "493939", "643d33", "884c39", "ad6845"
BRASS, STEEL, PALE = "b38856", "837f77", "bcb8a2"


@lru_cache(None)
def tint(color, cell):
    # The two albedo maps agree on these cells. The night pass owns cell 2.
    def linear(hex_rgb):
        c = np.array(list(bytes.fromhex(hex_rgb))) / 255
        return ((c + 0.055) / 1.055) ** 2.4

    return linear(color) / linear({7: "bfbea9", 14: "594835"}[cell])


class Bridge(Mesh):
    def __init__(self, name):
        super().__init__(False)
        self.half = SPAN[name] / 2
        self.west = name == SPINKS

    def y(self, x):
        return -0.35 * (x / self.half) ** 2

    def face(self, points, color, cell=7, shade=1.0, uv=None):
        p = np.asarray(points)
        t = unit(p[1] - p[0])
        n = unit(np.cross(t, p[2] - p[0]))
        # Planar UVs with a gutter to keep the atlas sampler clear of adjacent
        # swatches, even on the long runs of trim viewed at grazing incidence.
        if uv is None:
            uv = (p - p[0]) @ np.stack([t, np.cross(n, t)]).T
            uv = (uv - uv.min(0)) * (0.68 / np.maximum(0.25, np.ptp(uv, axis=0)))
        else:
            # Project whole boards together. Keep a single normal across
            # their coplanar fibre strips, sharing vertices along the grain.
            n = np.round(n, decimals=10)
        k = self.append(p, np.broadcast_to(n, p.shape), uv, color, cell, shade)
        for i in range(2, len(p)):
            self.faces.append((k, k + i - 1, k + i))

    def append(self, p, normals, uv, color, cell=7, shade=1.0):
        uv = (uv + (0.16 + cell % 4, 0.16 + cell // 4)) / 4
        rgb = tint(color, cell) * np.broadcast_to(shade, len(p))[:, None]
        rgb = np.rint(np.clip(rgb, 0, 1) * 255)
        k = len(self.vertices)
        for v, n, tex, c in zip(p, normals, uv, rgb):
            self.vertices.append((*v, *n, *tex, *c, 255))
        return k

    def run(self, xs, z, h, section, caps=True):
        """Sweep a closed y,z profile on vertical cuts along the deck crown.

        Each entry carries the colour of the face to its next corner. A strip
        shares both vertices at each cut. Use the analytic deck tangent there
        to keep the highlight continuous along the run, with crisp arrises.
        """
        offsets = np.array([(0, dy, dz) for dy, dz, _ in section])
        rings = np.array([offsets + (x, self.y(x) + h, z) for x in xs])
        if caps:
            self.face(rings[0][::-1], section[0][2], shade=0.85)
            self.face(rings[-1], section[0][2], shade=0.85)
        grade = np.array([(1, -0.7 * x / self.half**2, 0) for x in xs])
        along = 0.68 * (xs - xs[0]) / (xs[-1] - xs[0])
        for i in range(len(section)):
            delta = offsets[i] - offsets[i - 1]
            normals = np.cross(delta, grade)
            normals /= np.linalg.norm(normals, axis=1, keepdims=True)
            points = rings[:, [i - 1, i]].reshape(-1, 3)
            across = min(0.68, 2.72 * np.linalg.norm(delta))
            uv = np.column_stack((np.tile([0, across], len(xs)), np.repeat(along, 2)))
            k = self.append(
                points, np.repeat(normals, 2, axis=0), uv, section[i - 1][2]
            )
            for j in range(k, k + len(points) - 2, 2):
                self.faces.extend(((j, j + 1, j + 3), (j, j + 3, j + 2)))

    def strip(self, xs, z, h, depth, width, color, top=None):
        a, b = depth / 2, width / 2
        self.run(
            xs,
            z,
            h,
            [(-a, -b, color), (a, -b, top or color), (a, b, color), (-a, b, color)],
        )

    def stud(self, p, n, r=0.026, color=BRASS):
        """Dark washer and a short, flush-backed hex head."""
        u = unit(np.cross(Y if not n[1] else Z, n))
        v = np.cross(n, u)
        self.disc(p + n * 0.002, u * (r * 1.30), v * (r * 1.30), IRON, 8)
        ring = np.array(
            [r * (cos(i * tau / 6) * u + sin(i * tau / 6) * v) for i in range(6)]
        )
        self.sweep(p, p + n * r * 0.53, ring, color, cap=False)
        self.face(p + n * r * 0.53 + ring, color)


def trail_pin(m, p, n):
    """Cast the trail kit's running hare into a small bronze and enamel pin."""

    u = np.cross(Y, n)
    pieces = []

    class Enamel(Mesh):
        def face(self, points, color, cell=7, shade=1.0):
            # Fuse the overlapping cream shapes into one enamel inlay.
            if color == BONE:
                pieces.append(shp.Polygon(np.array(points) @ np.stack([u, Y]).T))
                return
            # The truss kit's gold is in cell 13 on a different texture.
            m.face(
                p + 0.68 * np.array(points), BRASS if cell == 13 else color, shade=shade
            )

    hare(Enamel(False), np.zeros(3), u)
    inlay = shp.constrained_delaunay_triangles(shp.union_all(pieces).simplify(0.0003))
    for tri in shp.orient_polygons(inlay).geoms:
        m.face(
            [
                p + 0.68 * (n * 0.049 + u * x + Y * y)
                for x, y in list(tri.exterior.coords)[:3]
            ],
            BONE,
        )


def deck(m):
    # Five crosscut boards per metre, each with a sun-worn centre and softer
    # timber in the shadow of the handrail. The wandering grain runs across
    # the bridge. Shade it in the wood itself to avoid layered decals at speed.
    a = m.half
    stations = [
        (-2, 0.49),
        (-1.71, 0.86),
        (-0.89, 1.0),
        (0.10, 1.04),
        (1.13, 0.99),
        (1.71, 0.86),
        (2, 0.49),
    ]
    for i in range(int(10 * a)):
        x = -a + i / 5
        u = m.rng.uniform(0.21, 0.46)
        v = m.rng.uniform(0.62, 0.8)
        tone = m.rng.uniform(0.74, 1.04)
        streak = m.rng.uniform(0.55, 0.79)
        rows = []
        # A tapered dark fibre and a lighter vein break up the long cuts.
        phase = m.rng.uniform(0, tau)
        for z, shadow in stations:
            g = u + m.rng.uniform(-0.047, 0.047)
            k = v + m.rng.uniform(-0.036, 0.036)
            fade = 0.68 + 0.32 * cos(phase + z * 1.5)
            grain = [
                (0, 0.54),
                (0.048, 0.94),
                (g - 0.08 * fade, 1.0),
                (g, 1 - (1 - streak) * fade),
                (g + 0.048 * fade, 1.03),
                (k, 1.13 - 0.06 * fade),
                (k + 0.063, 0.86 + 0.06 * fade),
                (0.952, 1.0),
                (1, 0.54),
            ]
            row = []
            for t, light in grain:
                # A single plane per board between the two exact grade samples.
                h = m.y(x) * (1 - t) + m.y(x + 0.2) * t
                row.append(
                    (
                        (x + t * 0.2, h - (0.0025 if t in (0, 1) else 0), z),
                        light * shadow,
                    )
                )
            rows.append(row)
        for r, s in pairwise(rows):
            for j in range(1, len(r)):
                pts, shades = zip(r[j - 1], s[j - 1], s[j], r[j])
                color = "806044" if m.west else "876749"
                uv = np.array([((z + 2) * 0.17, (xx - x) * 3.4) for xx, _, z in pts])
                m.face(pts, color, shade=tone * np.asarray(shades), uv=uv)
        for side in SIDES:
            z = side * 2
            p, q = [(xx, m.y(xx) - 0.0025, z) for xx in (x, x + 0.2)]
            m.face(
                [p, np.array(p) - 0.138 * Y, np.array(q) - 0.138 * Y, q][::side],
                "58402c",
                14,
                shade=tone,
            )
            # Countersunk fasteners sit below the player mesh's wear allowance.
            p = np.array([x + 0.10, m.y(x + 0.1) + 0.0019, side * 1.757])
            m.disc(p, X * 0.016, -Z * 0.016, INK, 8)
            m.disc(p + 0.0013 * Y, X * 0.010, -Z * 0.010, STEEL, 6)
    # Ends, soffit and load-bearing stringers. The original cross beams
    # project 75 mm past each end and set the runtime span scaling.
    xs = np.linspace(-a, a, int(2 * a) + 1)
    trim = np.linspace(-a + 0.021, a - 0.021, len(xs))
    for s in SIDES:
        p = np.array([s * a, m.y(a) - 0.0025, 0])
        m.face(
            [p - 2 * Z, p - 2 * Z - 0.138 * Y, p + 2 * Z - 0.138 * Y, p + 2 * Z][::-s],
            "513732",
        )
        m.strip(trim, s * 1.979, -0.012, 0.031, 0.043, IRON, STEEL)
    for l, r in pairwise(xs):
        p, q = [np.array([xx, m.y(xx) - 0.14, 0]) for xx in (l, r)]
        m.face([p - 2 * Z, q - 2 * Z, q + 2 * Z, p + 2 * Z], "513832", 14)
    # Set the web back from each flange end so their end grain is distinct.
    webs = np.linspace(-a + 0.041, a - 0.041, len(xs))
    for z in (-1.54, -0.52, 0.52, 1.54):
        m.strip(webs, z, -0.19, 0.108, 0.083, IRON)
        m.strip(xs, z, -0.247, 0.022, 0.153, WEB)
    for x in np.linspace(-a, a, 18 if m.west else 26):
        y = m.y(x)
        m.box((x, y - 0.198, 0), (0.073, 0.118, 4.124), IRON)
        m.box((x, y - 0.270, 0), (0.15, 0.027, 4.16), WEB)
    for s in SIDES:
        # Weathering steel edge girder. Spinks stops short of the bank junctions.
        t = 14 if m.west else a - 0.009
        xs = np.linspace(-t, t, round(2 * t) + 1)
        z = s * 2.08
        webs = np.linspace(-t + 0.018, t - 0.018, len(xs))
        m.strip(webs, z, -0.211, 0.3, 0.089, WEB)
        m.strip(xs, z, -0.056, 0.046, 0.18, RUST, RIM)
        # Lower outside arris at the extremity of the old tilted flange.
        bottom = -0.6372926831245422 - m.y(t) if m.west else -0.40
        m.strip(xs, z, bottom + 0.022, 0.044, 0.18, RUST)


class CastPen(Curves):
    # Source Sans has separate overlapping strokes in the A and R. Union
    # their contours before cutting the counters, so the face stays solid.
    def _closePath(self):
        shape = shp.Polygon(self.line)
        if shape.exterior.is_ccw:
            self.poly = self.poly.difference(shape)
        else:
            self.poly = self.poly.union(shape)


@lru_cache(None)
def letter(ch):
    cmap, letters = font(False)
    g = letters[cmap[ord(ch)]]
    pen = CastPen(letters)
    g.draw(pen)
    outline = shp.orient_polygons(pen.poly.simplify(4))
    facets = shp.orient_polygons(shp.constrained_delaunay_triangles(outline))
    faces = [list(t.exterior.coords)[:3] for t in facets.geoms]
    edges = [
        segment
        for piece in shp.get_parts(outline)
        for ring in shp.get_rings(piece)
        for segment in pairwise(ring.coords)
    ]
    return g.width + 44, faces, edges


def lettering(m, words, p, n, width, height, depth):
    """Cast letters in the same Source Sans used for Greenville wayfinding."""
    u = np.cross(Y, n)
    letters = [letter(c) for c in words]
    dx = width / sum(advance for advance, _, _ in letters)
    dy = height / max(y for tri in letter("H")[1] for _, y in tri)
    left = p - u * width / 2 - Y * height / 2

    def point(x, y):
        return left + u * ((x + 22) * dx) + Y * (y * dy)

    for advance, faces, edges in letters:
        for tri in faces:
            m.face([point(*q) + n * depth for q in tri], PALE)
        for a, b in edges:
            l, r = point(*a), point(*b)
            m.face([l, r, r + n * depth, l + n * depth], BRASS)
        left += u * (advance * dx)


def cap(m, xs, z):
    # Rolled edges: a dark reveal under a warm, hand-polished upper flange.
    m.run(
        xs,
        z,
        1.28,
        [
            (-0.065, -0.062, WEB),
            (-0.052, -0.077, "9b603e"),
            (0.044, -0.077, "b27b4c"),
            (0.065, -0.056, "b88750"),
            (0.065, 0.056, "b27b4c"),
            (0.044, 0.077, "9b603e"),
            (-0.052, 0.077, WEB),
            (-0.065, 0.062, IRON),
        ],
    )


def spinks(m):
    xs = np.linspace(-14, 14, 29)
    for s in SIDES:
        z = s * 2.092
        cap(m, xs, s * 2.08)
        sill = np.linspace(-13.98, 13.98, len(xs))
        m.strip(sill, s * 2.08, 0.023, 0.116, 0.134, WEB, RUST)
        # Rolled square slats in front of the truss, set with the high corner
        # up so the top arris catches a thin line of sun from either direction.
        slats = np.linspace(-13.925, 13.925, 29)
        for j in range(1, 10):
            m.run(
                slats,
                s * 2.015,
                j * 0.116,
                [
                    (-0.023, 0, IRON),
                    (-0.005, -0.023, WEB),
                    (0.004, -0.023, "865340"),
                    (0.023, 0, "865340"),
                    (0.004, 0.023, WEB),
                    (-0.005, 0.023, IRON),
                ],
                caps=False,  # Both ends are buried in the post returns.
            )
        for i in range(13):
            x = -13 + 2 * i
            h, k = (0.12, 1.2) if i % 2 == 0 else (1.2, 0.12)
            p = np.array([x, m.y(x) + h, z])
            q = np.array([x + 2, m.y(x + 2) + k, z])
            # Both cuts sit inside the bolted plate. They do not cross at
            # the post centre or need caps behind the plate.
            inset = 0.063 * unit(q - p)
            m.beam(p + inset, q - inset, 0.112, 0.15, RUST, 0.014, cap=False)
        for x in [-13.924, *range(-13, 14, 2), 13.924]:
            y = m.y(x)
            if abs(x) > 13:
                end = 1 if x > 0 else -1
                # Wider returns swallow the ends of all nine slats.
                edge = s * 2.07
                m.beam(
                    (x, y - 0.06, edge), (x, y + 1.261, edge), 0.136, 0.164, WEB, 0.011
                )
                # Small brass end markers, flush with the open turning mouth.
                m.box((x + end * 0.068, y + 1.01, edge), (0.008, 0.362, 0.117), INK)
                for h in (0.905, 1.01, 1.115):
                    m.box((x + end * 0.074, y + h, edge), (0.004, 0.058, 0.096), BRASS)
                continue
            m.beam((x, y - 0.06, z), (x, y + 1.261, z), 0.136, 0.116, WEB, 0.011)
            # Clamp the cap through its web. Tie the post foot to the next
            # crossbeam with an exposed four-bolt haunch below the sill.
            m.box((x, y + 1.276, s * 2.001), (0.119, 0.061, 0.009), WEB)
            m.stud(np.array([x, y + 1.276, s * 1.9965]), -s * Z, 0.018)
            m.stud(np.array([x, y + 1.276, s * 2.157]), s * Z, 0.018, RIM)
            m.beam(
                (x, y - 0.196, s * 2.119),
                (x, y - 0.196, s * 2.151),
                0.278,
                0.294,
                WEB,
                0.036,
            )
            for dx in SIDES:
                for dy in SIDES:
                    m.stud(
                        np.array([x + dx * 0.081, y - 0.196 + dy * 0.079, s * 2.151]),
                        s * Z,
                        0.025,
                        RIM,
                    )
            for h in (0.147, 1.142):
                # A clipped plate pins the post to the truss at each joint.
                m.beam(
                    (x, y + h, s * 2.033),
                    (x, y + h, s * 2.151),
                    0.378,
                    0.236,
                    WEB,
                    0.039,
                )
                for offset in SIDES:
                    for f in SIDES:
                        face = s * (2.151 if f == 1 else 2.033)
                        bolt = np.array(
                            [x + offset * 0.116, y + (0.174 if h < 1 else 1.114), face]
                        )
                        m.stud(bolt, f * s * Z)
                # The second row sits on the river side clear of the slats.
                for offset in SIDES:
                    m.stud(
                        np.array(
                            [
                                x + offset * 0.105,
                                y + (0.079 if h < 1 else 1.21),
                                s * 2.151,
                            ]
                        ),
                        s * Z,
                        0.021,
                        RIM,
                    )
        for end in SIDES:
            p = np.array([12.08 * end, m.y(12.08) + 0.92, s * 1.966])
            n = -s * Z
            m.beam(p - n * 0.036, p, 1.56, 0.305, IRON, 0.055)
            m.beam(p, p + n * 0.008, 1.516, 0.271, BRASS, 0.043)
            m.beam(p + n * 0.008, p + n * 0.012, 1.48, 0.235, "20554e", 0.038)
            lettering(m, "SPINKS", p + n * 0.012, n, 0.867, 0.134, 0.01)
            for offset in SIDES:
                m.stud(p + n * 0.012 + X * (offset * 0.64), n, 0.026)


def guard(m):
    # Slim welded mesh with the original ten horizontal wires. Keep the
    # polished edge above the underside lamps, whose housings terminate at
    # y + 1.22 and whose lenses point down and in toward the riding line.
    xs = np.linspace(-25.5, 25.5, 35)
    for s in SIDES:
        z = s * 2.08
        cap(m, xs, z)
        m.strip(xs, z, 0.024, 0.119, 0.126, IRON, RUST)
        m.strip(xs, s * 2.107, 1.145, 0.043, 0.066, WEB, RUST)
        for j in range(10):
            m.run(
                xs,
                z,
                0.144 + 0.103 * j,
                [
                    (-0.011, 0, "675e56"),
                    (0, -0.011, "938b7a"),
                    (0.011, 0, "938b7a"),
                    (0, 0.011, "675e56"),
                ],
            )
        for x1, x2 in pairwise(xs):
            for j in range(1, 9):
                x = x1 + (x2 - x1) * j / 9
                y = m.y(x)
                m.round(
                    (x, y + 0.064, s * 2.094),
                    (x, y + 1.135, s * 2.094),
                    0.008,
                    "766f65",
                    4,
                    cap=False,
                )
        for pos in xs:
            end = abs(pos) == m.half
            x = pos - np.sign(pos) * 0.071 if end else pos
            y = m.y(x)
            w = 0.14 if end else 0.083
            m.beam((x, y - 0.057, z), (x, y + 1.228, z), w, 0.092, RUST, 0.009)
            for h in (0.126, 1.099):
                m.box((x, y + h, z), (w + 0.014, 0.086, 0.111), WEB)
                m.stud(np.array([x, y + h, s * 2.0245]), -s * Z, 0.019)
            if end:
                k = np.sign(x)
                m.box((x + k * 0.07, y + 0.944, z), (0.012, 0.432, 0.102), INK)
                for h in (0.823, 0.944, 1.065):
                    m.box((x + k * 0.077, y + h, z), (0.006, 0.068, 0.085), BRASS)


def crosshead(m, x):
    # Form the V from vertical cuts so both arms meet at one clean mitre.
    # Upper and lower flanges project beyond the darker web just as on the
    # tower. Leave open sky between the V and the horizontal name beam.
    for y, w, h, color in [
        (0, 0.197, 0.206, WEB),
        (-0.12, 0.297, 0.034, RUST),
        (0.12, 0.297, 0.034, RUST),
    ]:
        section = np.array(
            [
                (-w / 2, -h / 2, 0),
                (w / 2, -h / 2, 0),
                (w / 2, h / 2, 0),
                (-w / 2, h / 2, 0),
            ]
        )
        rings = [
            section + (x, y + level, z)
            for z, level in [(-2.58, 9.65), (0, 8.899), (2.58, 9.65)]
        ]
        m.face(rings[0][::-1], color)
        m.face(rings[-1], color)
        for a, b in pairwise(rings):
            for i in range(4):
                m.face([a[i - 1], a[i], b[i], b[i - 1]], color)
    m.box((x, 8.75, 0), (0.216, 0.354, 5.172), WEB)
    for h in (8.56, 8.94):
        m.box((x, h, 0), (0.313, 0.04, 5.2), RUST)


def tower(m, end):
    x = 16 * end
    for s in SIDES:
        z = 2.6 * s
        # The original open web sits directly on the game's poured footing.
        # Widen only the cheeks of the fork around the cable bearing.
        m.beam((x, -2.245, z), (x, -2.095, z), 0.8, 0.9, IRON, 0.048)
        m.beam((x, -2.095, z), (x, -2.04, z), 0.611, 0.722, WEB, 0.044)
        for a in SIDES:
            for b in SIDES:
                m.stud(np.array([x + a * 0.245, -2.04, z + b * 0.284]), Y, 0.047, STEEL)
        m.box((x, 3.735, z), (0.323, 11.60, 0.067), WEB)
        for side in SIDES:
            cx = x + side * 0.18
            m.beam((cx, -2.04, z), (cx, 9.937, z), 0.07, 0.48, RUST, 0.012)
            # A very narrow sunlit arris along the outer return of each flange.
            for v in SIDES:
                m.box(
                    (cx + side * 0.026, 3.84, z + v * 0.215), (0.024, 11.75, 0.03), RIM
                )
            m.beam((cx, 9.42, z), (cx, 9.977, z), 0.114, 0.624, RUST, 0.021)
            m.box((cx, 9.97, z), (0.118, 0.03, 0.627), WEB)
            for b in SIDES:
                m.stud(
                    np.array([cx + side * 0.057, 9.668, z + b * 0.224]),
                    side * X,
                    0.036,
                    STEEL,
                )
        # Shoulder and forked saddle. Silver cap with two dark grooves.
        m.beam((x, 9.489, z), (x, 9.601, z), 0.308, 0.451, IRON, 0.024)
        m.beam((x, 9.607, z - 0.25), (x, 9.607, z + 0.25), 0.252, 0.139, STEEL, 0.034)
        m.beam(
            (x, 9.915, z - 0.22), (x, 9.915, z + 0.22), 0.273, 0.152, "97978b", 0.046
        )
        for off in (-0.135, 0.135):
            m.box((x, 9.992, z + off), (0.185, 0.016, 0.023), INK)
        # Transverse bracket at deck level ties the outer tower web into the
        # edge girder, leaving the trail beneath the suspension span clear.
        y = m.y(x)
        m.box((x, y - 0.225, 2.333 * s), (0.284, 0.249, 0.505), WEB)
        m.box((x, y - 0.085, 2.333 * s), (0.372, 0.047, 0.53), RUST)
        for side in SIDES:
            for h in (y - 0.18, y + 0.12, 8.74, 9.30):
                for d in (-0.135, 0.135):
                    m.stud(
                        np.array([x + side * 0.215, h, z + d]), side * X, 0.034, BRASS
                    )
        # Cheek plate and the small enamel trail marker, just above cap
        # height. Leave the full silhouette of the tower flanges exposed.
        axis = end * X
        center = np.array([x, y + 1.902, z])
        m.beam(center + axis * 0.209, center + axis * 0.233, 0.424, 0.611, WEB, 0.058)
        trail_pin(m, center + axis * 0.233, axis)
        for h in (-0.237, 0.237):
            for off in (-0.138, 0.138):
                m.stud(center + axis * 0.233 + off * Z + h * Y, axis, 0.023, RIM)
        # The short diagonal knee in the reference braces the bank side
        # only. The central span and the trail under it stay completely open.
        low = np.array([x + end * 0.209, -1.783, z])
        high = np.array([19.31 * end, m.y(19.31) - 0.315, s * 2.083])
        m.beam(low, high, 0.193, 0.185, WEB, 0.012, cap=False)
        up = unit(np.cross(high - low, unit(np.cross(Y, high - low))))
        for side in SIDES:
            off = up * side * 0.094
            m.beam(low + off, high + off, 0.246, 0.029, RUST, cap=False)
        # The two bearing shoes enclose the cut web and both flanges.
        m.beam(low - axis * 0.008, low + axis * 0.083, 0.432, 0.43, RUST, 0.034)
        m.beam(high - 0.162 * Z, high + 0.162 * Z, 0.473, 0.24, WEB, 0.035)
        for side in SIDES:
            for h in (-0.152, 0.152):
                m.stud(low + axis * 0.083 + side * 0.16 * Z + h * Y, axis, 0.03)
            m.stud(high + s * 0.162 * Z + side * 0.137 * X, s * Z, 0.034, RIM)
    crosshead(m, x)
    # The approaching aerial view shows pale AURO BRIDGE lettering centered
    # on the outside of the crosshead, not an extra sign above the span.
    p = np.array([x + end * 0.165, 8.75, 0])
    n = end * X
    m.beam(p - n * 0.068, p, 4.52, 0.342, IRON, 0.032)
    lettering(m, "AURO BRIDGE", p, n, 3.53, 0.265, 0.025)
    for s in SIDES:
        for i in (1.93, 2.12):
            m.stud(p + s * i * Z, n, 0.041)


def suspension(m):
    # Continuous paired catenary-like curves over the original parabolic
    # guide points. Shared mitres avoid a chain of flat caps in highlights.
    for s in SIDES:
        z = s * 2.6

        def point(x, z=z):
            return np.array([x, 2.05 + 7.6 * (x / 16) ** 2, z])

        def tangent(x):
            return unit(X + Y * (15.2 * x / 256))

        def wire(x):
            up = np.cross(Z, tangent(x))
            return [
                point(x) + 0.044 * (Z * cos(t) + up * sin(t))
                for t in np.linspace(0, tau, 8, endpoint=False)
            ]

        for a, b in pairwise([wire(x) for x in np.linspace(-16, 16, 65)]):
            for j in range(8):
                m.face(
                    [a[j - 1], a[j], b[j], b[j - 1]], "807967" if j <= 4 else "615e5b"
                )
        # Short ferrules, exposed pins and bronze shoes read as small knots
        # on the sweep. The deck pick-ups are on the original two-metre pitch.
        for x in range(-14, 15, 2):
            a = point(x)
            b = np.array([x, m.y(x) + 0.044, s * 2.097])
            d = unit(b - a)
            t = tangent(x)
            m.round(a - t * 0.108, a + t * 0.108, 0.077, IRON, 8)
            for v in SIDES:
                p = a + v * t * 0.071
                m.round(p - t * 0.012, p + t * 0.012, 0.081, BRASS, 8, cap=False)
            m.round(a, b, 0.018, STEEL, 6, cap=False)
            m.round(a + 0.057 * d, a + 0.219 * d, 0.041, BRASS)
            m.round(b - 0.354 * d, b - 0.111 * d, 0.04, "a68c65", 8)
            m.round(b - 0.170 * d, b - 0.053 * d, 0.055, WEB)
            p = np.array([x, m.y(x) - 0.092, s * 2.17])
            m.beam(p - 0.066 * Z, p + 0.066 * Z, 0.205, 0.406, WEB, 0.04)
            for h in (0.102, -0.104):
                m.stud(p + 0.066 * s * Z + h * Y, s * Z, 0.036)
        for end in SIDES:
            a, b = point(end * 16), np.array([end * 25.5, -0.35, z])
            d = unit(a - b)
            m.round(a, b + 0.105 * d, 0.044, "827867", 8, cap=False)
            # Tie-back at the edge of the existing bank, inside the original
            # crossbeam extents. The shoe joins the girder below the boards.
            x = 25.282 * end
            m.box((x, -0.529, s * 2.39), (0.398, 0.219, 0.79), WEB)
            m.beam((x, -0.44, z), (x, -0.32, z), 0.448, 0.418, RUST, 0.042)
            m.beam(b + 0.035 * d, b + 0.473 * d, 0.163, 0.154, WEB, 0.032)
            m.round(b + 0.437 * d, b + 0.895 * d, 0.071, STEEL, 8)
            m.round(b + 0.765 * d, b + 0.832 * d, 0.082, BRASS, 8)
            m.round(a - 0.636 * d, a - 0.266 * d, 0.081, IRON, 8)
            for off in SIDES:
                m.stud(np.array([x, -0.32, z + off * 0.14]), Y, 0.035)


def generate(path):
    doc, buf = read_glb(path)
    m = Bridge(path.stem)
    deck(m)
    if m.west:
        spinks(m)
    else:
        guard(m)
        suspension(m)
        for end in SIDES:
            tower(m, end)
    (surface,) = next(
        mesh["primitives"] for mesh in doc["meshes"] if mesh["name"] == path.stem
    )
    attrs = surface["attributes"]
    bound = doc["accessors"][attrs["POSITION"]]
    v = np.array(m.vertices, dtype="<f4")
    for key in ("min", "max"):
        for axis, h in enumerate(bound[key]):
            # Preserve the Blender floats down to the final bit, including
            # the slightly undersize 2.17 m flange width of the west span.
            close = np.abs(v[:, axis] - h) < 1e-6
            assert close.any(), (path.stem, key, axis, h)
            v[close, axis] = h
    assert np.array_equal(v[:, :3].min(0), bound["min"])
    assert np.array_equal(v[:, :3].max(0), bound["max"])
    v, remap = np.unique(v, axis=0, return_inverse=True)
    indices = remap.ravel()[m.faces].astype("<u2" if len(v) < 65536 else "<u4")
    count = len(indices) + (0 if m.west else 624)
    assert 50000 <= count <= LIMIT[path.stem], (path.stem, count)

    # As on the trail kit, Godot rebuilds tangents at import. Reuse their
    # accessor for tint so all other views, including the light rig, retain
    # their original accessor IDs. Do not re-encode any collision bytes.
    if "TANGENT" in attrs:
        attrs["COLOR_0"] = attrs.pop("TANGENT")
    updates = {
        attrs["POSITION"]: v[:, :3],
        attrs["NORMAL"]: v[:, 3:6],
        attrs["TEXCOORD_0"]: v[:, 6:8],
        attrs["COLOR_0"]: v[:, 8:].astype("u1"),
        surface["indices"]: indices.ravel(),
    }
    out = bytearray()
    for i, acc in enumerate(doc["accessors"]):
        assert acc["bufferView"] == i
        if i in updates:
            data = updates[i]
            acc.update(
                count=len(data),
                componentType={"f": 5126, "B": 5121, "I": 5125, "H": 5123}[
                    data.dtype.char
                ],
            )
            if i == attrs["COLOR_0"]:
                acc["normalized"] = True
            payload = data.tobytes()
        else:
            payload = raw(doc, buf, i)
        out.extend(bytes(-len(out) % 4))
        doc["bufferViews"][i].update(byteOffset=len(out), byteLength=len(payload))
        out.extend(payload)
    out.extend(bytes(-len(out) % 4))
    doc["buffers"][0]["byteLength"] = len(out)
    doc["asset"]["generator"] = "build_sunday_unity_bridges.py"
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
    directory = parser.parse_args().directory
    paths = [directory / (name + ".glb") for name in SPAN]
    outputs = [generate(path) for path in paths]
    for path, data in zip(paths, outputs):
        install(path, data)
        print(path)
