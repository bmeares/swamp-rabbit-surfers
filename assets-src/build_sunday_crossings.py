"""Rebuild the Sunday Rides trail crossings in a v2 landmarks directory.

Run python assets-src/build_sunday_crossings.py DIR. Requires NumPy.
Accepts the original Blender exports or the previous output as templates.
Author directly in the game's Y-up frame. Keep all game-owned collision,
reference nodes, material graphs and the selectable mural verbatim.

The trusses are game modules, with the cable guards of the local boardwalks
and weathering steel reminiscent of the railroad. Springer's flat lintel,
green rails and yellow bollard follow the site study in trail-features.md.
The detailing and the little running hare are original game artwork.
"""

import argparse
import itertools
import json
import struct
from functools import lru_cache
from math import cos, sin, tau
from pathlib import Path
from random import Random
from tempfile import NamedTemporaryFile

import numpy as np
from validate_assets import read_glb

TUNNEL = "springer_street_tunnel"
LIMITS = {
    "srt_truss_bridge_30m": (18940, 11000),
    "srt_truss_bridge_60m": (36172, 28000),
    TUNNEL: (7608, 3500),
}
X, Y, Z = np.eye(3)
SIDES = (-1, 1)

# Original trail_atlas swatches, sRGB. Cell 10 alone can emit.
CELLS = {
    7: "aeaa9b",
    5: "b68060",
    13: "daad2a",
    14: "795b3d",
    10: "bc8f33",
}
IRON, RUST, PATINA, EDGE = "45353b", "874637", "653831", "ae6542"
PINE, JADE, INK, BRASS, BONE = "215751", "34776a", "2a2832", "d39732", "ada995"


@lru_cache(None)
def tint(hex_color, cell):
    def linear(rgb):
        a = np.array(list(bytes.fromhex(rgb))) / 255.0
        return ((a + 0.055) / 1.055) ** 2.4

    return np.minimum(1, linear(hex_color) / linear(CELLS[cell]))


def unit(a):
    return a / np.linalg.norm(a)


class Mesh:
    def __init__(self, low):
        self.low = low
        self.vertices = []
        self.faces = []
        self.rng = Random(850)

    def face(self, points, color, cell=7, shade=1.0, uv=None):
        p = np.asarray(points)
        u = unit(p[1] - p[0])
        normal = unit(np.cross(u, p[2] - p[0]))
        if uv is None:
            # Keep mip sampling well within a single atlas cell.
            uv = (p - p[0]) @ np.array([u, np.cross(normal, u)]).T
            uv = 0.5 + (uv - (uv.max(0) + uv.min(0)) / 2) * 0.6 / np.maximum(
                1, np.ptp(uv, axis=0)
            )
        uv = (np.asarray(uv) + (cell % 4, cell // 4)) * 0.25
        rgb = tint(color, cell) * np.broadcast_to(shade, len(p))[:, None]
        packed = np.minimum(255, np.rint(rgb * 255))
        base = len(self.vertices)
        for a, b, c in zip(p, uv, packed):
            self.vertices.append((*a, *normal, *b, *c, 255))
        for i in range(2, len(p)):
            self.faces.append((base, base + i - 1, base + i))

    def sweep(self, start, end, profile, color, cell=7, cap=True):
        # Profile runs CCW as viewed from the end of the extrusion.
        a, b = np.array(start) + profile, np.array(end) + profile
        if cap:
            self.face(a[::-1], color, cell, 0.85)
            self.face(b, color, cell, 0.85)
        for i in range(len(profile)):
            self.face([a[i - 1], a[i], b[i], b[i - 1]], color, cell)

    def beam(self, a, b, w, h, color, bevel=0, cell=7, cap=True):
        d = unit(np.subtract(b, a))
        u = unit(np.cross(Y if abs(d[1]) < 0.99 else Z, d))
        v = np.cross(d, u)
        w, h = w / 2, h / 2
        k = bevel
        coords = (
            [(-w, -h), (w, -h), (w, h), (-w, h)]
            if not k
            else [
                (-w + k, -h),
                (w - k, -h),
                (w, -h + k),
                (w, h - k),
                (w - k, h),
                (-w + k, h),
                (-w, h - k),
                (-w, -h + k),
            ]
        )
        self.sweep(a, b, np.array(coords) @ np.array([u, v]), color, cell, cap)

    def box(self, p, size, color, cell=7):
        w, h, d = size
        self.beam(p - X * w / 2, p + X * w / 2, d, h, color, cell=cell)

    def round(self, a, b, r, color, n=6, cell=7, cap=True):
        d = unit(np.subtract(b, a))
        u = unit(np.cross(Y if abs(d[1]) < 0.99 else Z, d))
        v = np.cross(d, u)
        self.sweep(
            a,
            b,
            np.array(
                [r * (cos(i * tau / n) * u + sin(i * tau / n) * v) for i in range(n)]
            ),
            color,
            cell,
            cap,
        )

    def disc(self, p, u, v, color, n=8, cell=7):
        self.face(
            [p + cos(i * tau / n) * u + sin(i * tau / n) * v for i in range(n)],
            color,
            cell,
        )


def decking(m, span):
    # A continuous dark bed closes even the hairline between chamfers.
    # Per-board grain, a sun-worn middle and shadow where the rail meets it.
    a = span / 2
    m.box((0, 0.102, 0), (span, 0.176, 4.2), "513830")
    for z in [-1.95, -0.65, 0.65, 1.95]:
        m.box((0, 0.034, z), (span, 0.068, 0.14), IRON)
    for i in range(span * 4):
        x = -a + i * 0.25
        end = x + 0.25
        if i == 0:
            x += 0.124
        if i == span * 4 - 1:
            end -= 0.124
        shade = m.rng.uniform(0.69, 0.99)
        left, right = x + 0.006, end - 0.006
        u = m.rng.uniform(0.11, 0.45)
        strips = [(-2.1, 0.43), (-1.65, 0.91), (0.14, 1.03), (1.65, 0.91), (2.1, 0.43)]
        if m.low:
            strips = [(-2.1, 0.57), (0, 1.05), (2.1, 0.57)]
        for (l, s), (r, t) in itertools.pairwise(strips):
            uv = [
                (u, (l + 3) / 6),
                (u, (r + 3) / 6),
                (u + 0.39, (r + 3) / 6),
                (u + 0.39, (l + 3) / 6),
            ]
            m.face(
                [(left, 0.2, l), (left, 0.2, r), (right, 0.2, r), (right, 0.2, l)],
                "795438",
                14,
                np.array([s, t, t, s]) * shade,
                uv,
            )
        for p, q in [(x, left), (right, end)]:
            y0, y1 = (0.194, 0.2) if p == x else (0.2, 0.194)
            m.face(
                [(p, y0, -2.1), (p, y0, 2.1), (q, y1, 2.1), (q, y1, -2.1)],
                "78523b",
                14,
                0.8,
            )
        if not m.low:
            for z in [-1.83, 1.83]:
                m.disc(((x + end) / 2, 0.2015, z), X * 0.019, -Z * 0.019, IRON, 6)
    for s in SIDES:
        # Flush steel transition and dark expansion seam at the bank.
        m.box((s * (a - 0.062), 0.194, 0), (0.124, 0.012, 4.2), IRON)


def hare(m, p, u):
    # Raised enamel medallion, read on the approach from either direction.
    n = np.cross(u, Y)
    m.round(p, p + n * 0.034, 0.278, IRON, 16)
    m.disc(p + n * 0.038, u * 0.257, Y * 0.257, BRASS, 20, 13)
    m.disc(p + n * 0.042, u * 0.235, Y * 0.235, PINE, 20)

    def part(points):
        m.face([p + n * 0.049 + x * u + y * Y for x, y in points], BONE)

    part(
        [
            (-0.11, -0.046),
            (-0.08, 0.036),
            (-0.015, 0.067),
            (0.102, 0.028),
            (0.062, -0.038),
            (-0.045, -0.078),
        ][::-1]
    )
    part(
        [
            (0.049, 0.043),
            (0.12, 0.092),
            (0.181, 0.055),
            (0.184, 0.024),
            (0.088, -0.001),
        ][::-1]
    )
    part([(0.11, 0.074), (-0.025, 0.165), (-0.067, 0.158), (0.048, 0.074)])
    part([(0.085, 0.056), (-0.086, 0.101), (-0.053, 0.067), (0.067, 0.041)])
    part([(-0.049, -0.027), (-0.167, -0.106), (-0.112, -0.1), (-0.018, -0.057)])
    part([(0.018, -0.03), (0.127, -0.107), (0.169, -0.1), (0.083, -0.046)])
    m.disc(p + n * 0.05 - u * 0.12 + Y * 0.006, u * 0.032, Y * 0.032, BONE)
    m.disc(p + n * 0.054 + u * 0.136 + Y * 0.055, u * 0.01, Y * 0.01, INK, 6)


def truss(m, span):
    a = span / 2
    bays = span // 5
    decking(m, span)
    for s in SIDES:
        z = s * 2.17
        # Paired flanges catch the sky and leave the web in shade.
        for y in [0.16, 3.49]:
            m.box((0, y, z), (span, 0.21, 0.128), PATINA)
            for dy in [-0.117, 0.117]:
                m.box((0, y + dy, z), (span, 0.036, 0.204), RUST)
        # Cable guard on its own posts with a round-edged cypress cap.
        m.box((0, 0.315, s * 2.115), (span, 0.115, 0.104), IRON)
        m.box((0, 1.24, s * 2.105), (span, 0.079, 0.092), IRON)
        m.beam(
            (-a, 1.32, s * 2.09), (a, 1.32, s * 2.09), 0.15, 0.098, "b67d48", 0.022, 5
        )
        for j in range(6):
            m.round(
                (-a, 0.483 + j * 0.126, s * 2.099),
                (a, 0.483 + j * 0.126, s * 2.099),
                0.012,
                "99968b",
                5,
            )
        for i in range(bays):
            x = i * 5 - a
            for j in (1, 2, 3):
                u = x + j * 1.25
                m.box((u, 0.79, s * 2.112), (0.068, 0.91, 0.068), IRON)
                if not m.low:
                    for y in [0.402, 1.159]:
                        m.box((u, y, s * 2.11), (0.086, 0.055, 0.083), EDGE)
            # Split the X braces across the two faces of the truss.
            for j in SIDES:
                z0 = z + s * j * 0.048
                p = np.array([x, 0.32 if j == 1 else 3.43, z0])
                q = np.array([x + 5, 3.43 if j == 1 else 0.32, z0])
                m.beam(
                    p,
                    q,
                    0.083,
                    0.152 if j == 1 else 0.099,
                    RUST if j == 1 else PATINA,
                    0 if m.low else 0.013,
                )
            m.box((x + 2.5, 1.875, z), (0.245, 0.226, 0.199), PATINA)
            if not m.low:
                m.round(
                    (x + 2.5, 1.875, z - 0.12),
                    (x + 2.5, 1.875, z + 0.12),
                    0.042,
                    "a97e5c",
                )
        for i in range(bays + 1):
            x = i * 5 - a
            end = i in (0, bays)
            m.beam(
                (x, 0.099, z), (x, 3.605, z), 0.212, 0.187, RUST, 0 if m.low else 0.016
            )
            if not m.low:
                for j in SIDES:
                    m.box((x + j * 0.091, 1.86, z), (0.045, 3.11, 0.22), PATINA)
            for y in [0.28, 3.445]:
                m.beam((x, y, z - 0.119), (x, y, z + 0.119), 0.46, 0.51, PATINA, 0.072)
                for j in SIDES:
                    for dy in [-0.145, 0.145]:
                        if m.low and not end:
                            continue
                        m.round(
                            (x + j * 0.127, y + dy, z - 0.135),
                            (x + j * 0.127, y + dy, z + 0.135),
                            0.033,
                            "aa845f",
                            6,
                        )
            if end:
                k = np.sign(x)
                m.box((x + k * 0.119, 1.16, z), (0.046, 0.56, 0.173), INK)
                for h in [0.993, 1.16, 1.327]:
                    m.box((x + k * 0.147, h, z), (0.02, 0.105, 0.127), BRASS, 13)
                m.box((x, 0.09, z), (0.42, 0.18, 0.26), IRON)
                m.box((x, 0.044, z), (0.45, 0.088, 0.269), "806959")
    for i in range(bays + 1):
        x = i * 5 - a
        end = i in (0, bays)
        m.box((x, 3.49, 0), (0.121, 0.215, 4.33), PATINA)
        for y in [3.364, 3.615]:
            m.box((x, y, 0), (0.232, 0.041, 4.33), RUST)
        for s in SIDES:
            m.beam((x, 2.69, s * 2.15), (x, 3.473, s * 1.4), 0.111, 0.143, RUST, 0.014)
            if not m.low or end:
                for d in SIDES:
                    m.face(
                        [
                            (x + d * 0.083, 3.38, s * 2.094),
                            (x + d * 0.083, 2.765, s * 2.094),
                            (x + d * 0.083, 3.38, s * 1.508),
                        ][:: s * d],
                        PATINA,
                    )
                    for z, y in [(1.81, 3.29), (1.991, 3.09), (1.991, 3.29)]:
                        m.disc(
                            (x + d * 0.092, y, z * s), Y * 0.032, d * Z * 0.032, EDGE, 6
                        )
        if end:
            k = int(np.sign(x))
            for s in SIDES:
                m.box(
                    (x + k * 0.068, 3.489, s * 0.984), (0.029, 0.038, 1.47), BRASS, 13
                )
            hare(m, np.array([x + k * 0.123, 3.421, 0]), -k * Z)
        if i < bays:
            for s in SIDES:
                p = np.array([x, 3.502 + s * 0.035, -s * 2.15])
                q = np.array([x + 5, 3.502 + s * 0.035, s * 2.15])
                m.round(p, q, 0.026, IRON)
                if not m.low:
                    m.round(0.8 * p + 0.2 * q, 0.75 * p + 0.25 * q, 0.054, EDGE)
                    m.round(0.2 * p + 0.8 * q, 0.25 * p + 0.75 * q, 0.054, EDGE)


def lining(m):
    # Wall returns never project through the optional mural (at x=2.995).
    # Shade individual pours, darken their cold joints and damp lower edges.
    m.box((0, 0.071, 0), (6.4, 0.142, 39.98), "555055")
    m.box((0, 3.58, 0), (6.8, 0.36, 40), "756f65")
    for s in SIDES:
        m.box((s * 3.215, 1.78, 0), (0.37, 3.56, 40), "635f58")
    for i in range(10):
        z0 = i * 4 - 20
        z1 = z0 + 4
        # Return columns continue the wall for the final 26.2 cm.
        start, stop = max(-19.738, z0), min(19.738, z1)
        value = m.rng.uniform(0.89, 1)
        for s in SIDES:
            # Recessed tie marks and vertical form joints.
            slices = [(0.16, 0.32), (0.36, 0.64), (1.0, 1.0), (2.68, 1.0), (3.38, 0.5)]
            if m.low:
                slices = [(0.16, 0.45), (1.56, 1.0), (3.38, 0.58)]
            for (a, b), (c, d) in itertools.pairwise(slices):
                for x, z, xx, zz, k in [
                    (3.03, start, 3, start + 0.021, 0.67),
                    (3, start + 0.021, 3, stop - 0.021, value),
                    (3, stop - 0.021, 3.03, stop, 0.56),
                ]:
                    pts = [
                        (s * x, a, z),
                        (s * xx, a, zz),
                        (s * xx, c, zz),
                        (s * x, c, z),
                    ]
                    m.face(pts[::s], BONE, 7, np.array([b, b, d, d])[::s] * k)
            if not m.low:
                for z in [z0 + 0.36, z1 - 0.36]:
                    for y in [0.72, 2.65]:
                        m.disc((s * 2.998, y, z), Z * 0.032, s * Y * 0.032, "747166")
                        m.disc(
                            (s * 2.996, y + 0.006, z),
                            Z * 0.024,
                            s * Y * 0.024,
                            "555253",
                        )
        # Cast ceiling, recessed lights and their junction boxes.
        for left, right, a, b in [(-3, 0, 0.46, 1.0), (0, 3, 1.0, 0.46)]:
            m.face(
                [
                    (left, 3.38, z0 + 0.021),
                    (right, 3.38, z0 + 0.021),
                    (right, 3.38, z1 - 0.021),
                    (left, 3.38, z1 - 0.021),
                ],
                "9d9286",
                7,
                [a, b, b, a],
            )
        z = z0 + 2
        m.beam((-0.61, 3.342, z), (0.61, 3.342, z), 0.322, 0.09, INK, 0.028)
        m.box((0, 3.292, z), (1.072, 0.025, 0.247), "bc8f33", 10)
        if not m.low:
            for s in SIDES:
                m.box((s * 0.56, 3.292, z), (0.082, 0.049, 0.312), "857660")
            for x in [-0.398, -0.2, 0, 0.2, 0.398]:
                m.box((x, 3.278, z), (0.014, 0.021, 0.264), IRON)

        # Fully tiled floor: a smooth contact plane, fine cuts in the concrete
        # and an inset runnel along each side, all drawn at exactly 16 cm.
        def floor(x, xx, z, zz, color, k=1.0):
            m.face(
                [(x, 0.16, z), (x, 0.16, zz), (xx, 0.16, zz), (xx, 0.16, z)],
                color,
                7,
                k,
            )

        for x, xx, a, b in [
            (-2.72, -1, 0.7, 0.94),
            (-1, 1, 0.94, 0.94),
            (1, 2.72, 0.94, 0.7),
        ]:
            floor(x, xx, z0 + 0.036, z1, "a79f8e", np.array([a, a, b, b]) * value)
        floor(-2.72, 2.72, z0, z0 + 0.036, "837a6f")
        for s in SIDES:
            left, right = sorted((s * 2.72, s * 3))
            if i in (0, 3, 6, 9):
                floor(left, right, z0, z - 0.4, "68665e")
                floor(left, right, z + 0.4, z1, "68665e")
                for j in range(10):
                    t = z - 0.4 + 0.08 * j
                    floor(left, right, t, t + 0.04, "343037")
                    floor(left, right, t + 0.04, t + 0.08, "787676")
            else:
                floor(left, right, z0, z1, "68665e")
    for s in SIDES:
        m.round((s * 0.254, 3.362, -20), (s * 0.254, 3.362, 20), 0.024, "675951")
        m.beam(
            (s * 2.899, 3.29, -20), (s * 2.899, 3.29, 20), 0.222, 0.185, "918981", 0.064
        )
        if not m.low:
            for z in range(-19, 20, 2):
                m.box((s * 0.254, 3.36, z), (0.075, 0.066, 0.042), "827668")
    for s in SIDES:
        m.face(
            [(-3, 0, 20 * s), (3, 0, 20 * s), (3, 0.16, 20 * s), (-3, 0.16, 20 * s)][
                ::s
            ],
            "847c6e",
        )


def portal(m, s):
    # The world builds the bank across the fascia at |z|=20.2.
    # Show the cast stone, narrow drip mould and sill in front of it.
    z = s * 20
    for d in SIDES:
        x = d * 4.8
        m.beam(
            (x, 1.75, z - s * 0.21), (x, 1.75, z + s * 0.21), 3.3, 3.5, "928977", 0.04
        )
        m.box((x, 3.495, z + s * 0.035), (3.298, 0.177, 0.46), "afa590")
        m.box((x, 3.367, z + s * 0.21), (3.292, 0.055, 0.04), "605954")
        for j in range(3):
            p = d * (3.7 + 1.1 * j)
            col = m.rng.uniform(0.84, 1.0)
            m.face(
                [
                    (p - 0.543, 0.065, z + s * 0.217),
                    (p + 0.543, 0.065, z + s * 0.217),
                    (p + 0.543, 3.34, z + s * 0.217),
                    (p - 0.543, 3.34, z + s * 0.217),
                ][::s],
                BONE,
                7,
                np.array([0.33, 0.33, col, col])[::s],
            )
            if not m.low:
                for y in [1.16, 2.82]:
                    for dx in [-0.33, 0.33]:
                        m.disc(
                            (p + dx, y, z + s * 0.225),
                            X * 0.031,
                            s * Y * 0.031,
                            "756d63",
                        )
        m.beam(
            (d * 3.207, 1.727, z - 0.262),
            (d * 3.207, 1.727, z + 0.262),
            0.414,
            3.454,
            "a59b87",
            0.039,
        )
        m.box((d * 3.204, 0.293, z + s * 0.226), (0.402, 0.586, 0.112), "716963")
        # Small reflector in a painted recess, in line with the bollard.
        m.box((d * 3.209, 1.167, z + s * 0.274), (0.155, 0.475, 0.026), PINE)
        for h in [1.063, 1.235]:
            m.box((d * 3.209, h, z + s * 0.293), (0.114, 0.113, 0.013), BRASS, 13)
    m.beam((-3.557, 3.546, z), (3.557, 3.546, z), 0.552, 0.49, "9d9683", 0.04)
    m.box((0, 3.718, z + s * 0.262), (7.165, 0.088, 0.076), BONE)
    m.box((0, 3.38, z + s * 0.284), (6.993, 0.037, 0.03), "766a5a")
    # Cast iron pipe rail with couplings, base shoes and short balusters.
    for y in [3.924, 4.309]:
        m.round((-3.557, y, z), (3.557, y, z), 0.042 if y > 4 else 0.027, JADE, 8)
    for i in range(29):
        x = (i - 14) * 0.25
        if i % 4 == 0:
            m.round((x, 3.753, z), (x, 4.36, z), 0.052, PINE, 8)
            m.box((x, 3.811, z), (0.184, 0.058, 0.19), PINE)
            if not m.low:
                for y in [3.914, 4.297]:
                    m.round((x, y - 0.042, z), (x, y + 0.042, z), 0.065, JADE, 8)
        else:
            m.round(
                (x, 3.925, z), (x, 4.31, z), 0.018, JADE, 4 if m.low else 5, cap=False
            )
    # Traffic yellow bollard in its socket. Radii follow the collision rod.
    for y, yy, r, color, cell in [
        (0.16, 0.203, 0.119, INK, 7),
        (0.203, 0.26, 0.081, IRON, 7),
        (0.26, 0.978, 0.07, "daad2a", 13),
        (0.978, 1.036, 0.071, INK, 7),
        (1.036, 1.153, 0.072, BONE, 7),
        (1.153, 1.208, 0.071, INK, 7),
        (1.208, 1.294, 0.071, "daad2a", 13),
        (1.294, 1.33, 0.063, "daad2a", 13),
    ]:
        m.round(
            (0, y, z),
            (0, yy, z),
            r,
            color,
            8 if m.low else 16,
            cell,
            cap=yy in (0.203, 0.26, 1.294, 1.33),
        )


def model(name, low):
    m = Mesh(low)
    if name == TUNNEL:
        lining(m)
        for s in SIDES:
            portal(m, s)
    else:
        truss(m, int(name.split("_")[-1][:-1]))
    return m


def raw(doc, buf, i):
    a = doc["accessors"][i]
    view = doc["bufferViews"][a["bufferView"]]
    assert not a.get("byteOffset") and not view.get("byteStride")
    start = view.get("byteOffset", 0)
    return buf[start : start + view["byteLength"]]


def generate(path, name, low):
    doc, buf = read_glb(path)
    m = model(name, low)
    assert len(m.faces) + (40 if name == TUNNEL else 0) <= LIMITS[name][low]
    model_node = next(n for n in doc["nodes"] if n["name"] == name)
    (surface,) = doc["meshes"][model_node["mesh"]]["primitives"]
    attrs = surface["attributes"]
    original = doc["accessors"][attrs["POSITION"]]
    v = np.asarray(m.vertices, dtype="<f4")
    for axis in range(3):
        # Match even the original Blender export's float32 rounding.
        for key in ("min", "max"):
            bound = original[key][axis]
            close = np.abs(v[:, axis] - bound) < 1e-6
            assert np.any(close)
            v[close, axis] = bound
    assert np.array_equal(v[:, :3].min(0), original["min"])
    assert np.array_equal(v[:, :3].max(0), original["max"])
    idx = np.array(m.faces, dtype="<u2" if len(v) < 65536 else "<u4").ravel()
    # The importer regenerates tangents. Reuse that slot for vertex tint so
    # that every collider and selectable primitive keeps its accessor IDs.
    if "TANGENT" in attrs:
        attrs["COLOR_0"] = attrs.pop("TANGENT")
    updates = {
        attrs["POSITION"]: v[:, :3],
        attrs["NORMAL"]: v[:, 3:6],
        attrs["TEXCOORD_0"]: v[:, 6:8],
        attrs["COLOR_0"]: v[:, 8:].astype("u1"),
        surface["indices"]: idx,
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
            if data.dtype.char == "B":
                acc["normalized"] = True
            payload = data.tobytes()
        else:
            payload = raw(doc, buf, i)
        out.extend(bytes(-len(out) % 4))
        doc["bufferViews"][i].update(byteOffset=len(out), byteLength=len(payload))
        out.extend(payload)
    out.extend(bytes(-len(out) % 4))
    doc["buffers"][0]["byteLength"] = len(out)
    doc["asset"]["generator"] = "build_sunday_crossings.py"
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


def install(path, contents):
    with NamedTemporaryFile(dir=path.parent, delete=False) as f:
        f.write(contents)
    tmp = Path(f.name)
    tmp.chmod(0o644)
    tmp.replace(path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    for name in LIMITS:
        for low in (False, True):
            path = args.directory / (name + ("_lod1" if low else "") + ".glb")
            install(path, generate(path, name, low))
            print(path)
