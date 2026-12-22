"""Rebuild six Sunday Rides stops in an existing assets/v2 directory.

Run python -B assets-src/build_sunday_stops.py [path/to/assets/v2].
Requires NumPy, fontTools and Shapely >= 2.1. Both original and rebuilt
exports supply the game contracts. The pavilion also moves the two supports in the middle of a bay so it
has clear access from the trail. Other collision faces remain unchanged.
Coordinates are metres, +Y up, -Z toward the road or trail.
"""

import argparse
import json
import struct
from math import cos, pi, sin
from pathlib import Path
from tempfile import NamedTemporaryFile

import numpy as np
from build_market_days import (
    IVORY,
    LAMP,
    Model,
    X,
    Y,
    Z,
    angles,
    frame,
    occlusion,
    rgb,
    unit,
)
from build_sunday_civic import glyph
from validate_assets import read_glb
from vehicles import trolley_layout as atlas

BASE = Path(__file__).resolve().parents[1] / "game/assets/v2"
cream, butter, orange = "fff0c4", "ffbd47", "ee6933"
green, pine, mint = "218b6c", "185b4b", "a3e3ae"
ink, silver, tan, leather = "22313a", "c1d2c9", "dc9153", "763d29"
BOTH = (-1, 1)
SCREEN = 11
BLADE, PLATE = 20, 21


class Stop(Model):
    def text(self, words, p, width, height, color, normal=-Z):
        axis = np.cross(Y, normal)
        letters = [glyph(ch, False) for ch in words]
        sx = width / sum(g[0] for g in letters)
        sy = height / max(y for f, _ in glyph("H", False)[1] for _, y in f)
        pos = p - axis * (width / 2) - Y * (height / 2)
        for advance, faces, _ in letters:
            for tri, _ in faces:
                self.face([pos + axis * x * sx + Y * y * sy for x, y in tri], color, normal)
            pos += axis * advance * sx

    def beam(self, a, b, w, d, c, side=X):
        """Rectangular section along a rafter, letterboard or brace."""
        i = len(self.vertices)
        v = np.subtract(b, a)
        basis = np.stack((side, unit(v), unit(np.cross(side, v))))
        self.box((0, 0, 0), (w, np.linalg.norm(v), d), c)
        for j in range(i, len(self.vertices)):
            r = self.vertices[j]
            self.vertices[j] = (*((np.array(a) + b) * 0.5 + r[:3] @ basis), *(r[3:6] @ basis), *r[6:])

    def disc(self, p, n, r, c, segments=14, cell=IVORY):
        a, b, _ = frame(n)
        self.face([p + r * (a * cos(t) + b * sin(t)) for t in angles(segments)], c, n, cell)

    def rabbit(self, p, n, r):
        """A little cottontail in a round wayfinding badge."""
        a, b, _ = frame(n)
        self.disc(p, n, r, butter)
        self.disc(p + n * 0.002, n, r * 0.87, pine)
        for x in BOTH:
            self.leaf(
                p + n * 0.004 + b * 0.02 * r + a * x * 0.08 * r,
                p + n * 0.004 + b * 0.72 * r + a * x * 0.39 * r,
                0.135 * r,
                cream,
                n,
            )
        self.disc(p + n * 0.006 - b * 0.16 * r, n, r * 0.42, cream, 12)
        for x in BOTH:
            self.disc(p + n * 0.008 - b * 0.125 * r + a * x * 0.18 * r, n, r * 0.049, pine, 6)
        self.disc(p + n * 0.008 - b * 0.28 * r, n, r * 0.064, orange, 6)


def wheel(m, sign):
    o = np.array([0, 0.34, 0.72 * sign])
    directions = np.array([Y * cos(t) + Z * sin(t) for t in angles(32)])
    # Swept cross section from spoke bed through the pale sidewall and tread.
    section = [
        (-0.012, 0.242, silver),
        (-0.023, 0.26, cream),
        (-0.04, 0.274, cream),
        (-0.045, 0.284, ink),
        (-0.044, 0.317, ink),
        (-0.024, 0.34, "2c3033"),
    ]
    profile = section + [(-x, r, c) for x, r, c in reversed(section)] + section[:1]
    rows = [o + directions * r + x * X for x, r, c in profile]
    for first, last, cell in [(0, 3, IVORY), (3, 8, 2), (8, 12, IVORY)]:
        shape = np.array(rows[first : last + 1])
        colors = np.array([rgb(c) for x, r, c in profile[first : last + 1]])
        m.patch(shape, colors[:, None, :], shape - (o + 0.29 * directions), True, cell)
    m.lathe(o, X, [(-0.079, 0.028), (-0.047, 0.046), (0.047, 0.046), (0.079, 0.028)], silver, 10, 3)
    for j, t in enumerate(angles(18)):
        m.rod(o + X * 0.044 * (-1) ** j, o + 0.245 * (Y * cos(t) + Z * sin(t)), 0.0045, silver, 3)
    # Rolled mudguards clear the tread and follow the original front witness.
    arc = np.linspace(-0.92, pi / 2 + 0.36, 17)
    rad = np.array([Y * cos(t) + sign * Z * sin(t) for t in arc])
    reach = 1.0843602418899536 - 0.72
    rad[np.argmin(abs(arc - pi / 2))] = sign * Z
    for x, r, l, k, c in [
        (-0.058, 0.348, -0.044, reach, butter),
        (-0.044, reach, 0.044, reach, green),
        (0.044, reach, 0.058, 0.348, butter),
    ]:
        m.patch([o + x * X + r * rad, o + l * X + k * rad], c, rad)
    for s in BOTH:
        m.rod(o + s * X * 0.066, o + s * X * 0.05 + sign * Z * 0.347 + Y * 0.05, 0.008, silver, 5)
        m.disc(o + s * X * 0.081, s * X, 0.023, butter, 8)


def bike(m, low):
    for s in BOTH:
        wheel(m, s)
    crank = np.array([0, 0.34, 0.05])
    seat = np.array([0, 0.84, 0.26])
    head = np.array([0, 0.79, -0.48])
    # Twin stays leave the wheels clear. The curved step-through has a
    # contrasting inset and a fully enclosed chain guard on the drive side.
    for s in BOTH:
        rear = np.array([s * 0.065, 0.34, 0.72])
        for end in (seat, crank):
            m.rod(rear, end, 0.021, green, 8)
        m.rod((s * 0.066, 0.34, -0.72), head, 0.025, green, 8)
        m.rod((s * 0.065, 0.34, 0.72), (s * 0.096, 0.76, 0.86), 0.012, silver, 6)
        m.rod((s * 0.075, 0.755, 0.4), (s * 0.096, 0.76, 0.93), 0.012, silver, 6)
        m.rod((s * 0.073, 0.755, 0.4), seat, 0.014, silver, 6)
    for z in np.linspace(0.46, 0.91, 5):
        m.rod((-0.094, 0.76, z), (0.094, 0.76, z), 0.012, tan, 5)
    m.block((0, 0.739, 0.949), (0.125, 0.07, 0.045), "ce3928", 0.02, 0.007, 1, Z)
    m.rod(crank, seat, 0.043, green, 10)
    path = [(0, 0.39, 0.116), (0, 0.393, -0.12), (0, 0.45, -0.244), (0, 0.697, -0.495)]
    bend = np.array(path)
    frames = unit(np.cross(np.gradient(bend, axis=0), X))
    rings = np.array(
        [
            pt + 0.057 * (np.cos(angles(12))[:, None] * X + np.sin(angles(12))[:, None] * up)
            for pt, up in zip(bend, frames)
        ]
    )
    m.patch(rings, green, rings - bend[:, None, :], True)
    m.face(rings[0], green, bend[0] - bend[1])
    m.rod((0, 0.54, 0.13), (0, 0.555, -0.189), 0.018, cream, 8)
    m.rod((0, 0.555, -0.189), head, 0.018, cream, 8)
    m.rod((0, 0.658, -0.542), head, 0.053, pine, 10, True)
    m.rod(head, (0, 0.975, -0.408), 0.024, silver, 10)
    m.rod(seat, (0, 1, 0.31), 0.022, silver, 10)
    m.rod((0, 0.795, 0.24), seat, 0.048, butter, 10, True)
    m.block((0, 0.99, 0.318), (0.25, 0.10, 0.252), leather, 0.10, 0.03, 3)
    m.fruit((0, 0.99, 0.211), (0.067, 0.042, 0.14), leather, 10)
    m.block((0.079, 0.34, 0.374), (0.037, 0.129, 0.76), cream, 0.064, 0.01, 3, X)
    m.lathe(crank, X, [(-0.126, 0.034), (0.074, 0.034), (0.086, 0.125), (0.106, 0.114)], pine, 16)
    m.disc(crank + 0.108 * X, X, 0.084, butter)
    for s in BOTH:
        p = crank + s * np.array([0.122, 0.11, 0.117])
        m.rod(crank + X * s * 0.121, p, 0.018, silver, 6)
        m.box(p + X * 0.055 * s, (0.142, 0.042, 0.095), ink)
        m.box(p + X * 0.057 * s + Z * 0.049, (0.102, 0.022, 0.006), butter)
        m.rod((0, 0.966, -0.41), (s * 0.23, 1.075, -0.333), 0.019, silver, 8)
        m.rod((s * 0.23, 1.075, -0.333), (s * 0.31, 1.075, -0.22), 0.026, leather, 8, True)
        m.lathe((s * 0.31, 1.075, -0.22), s * X, [(0, 0.026), (0.026, 0.022)], butter, 8)
        m.rod((s * 0.209, 1.064, -0.344), (s * 0.3, 1.037, -0.298), 0.009, silver, 6)
    m.fruit((0.18, 1.084, -0.351), 0.039, butter, 8)
    # Tapered open market basket with bent rails, slats and a mounted lamp.
    m.rod(head, (0, 0.93, -0.68), 0.022, ink, 8)
    m.block((0, 0.921, -0.695), (0.417, 0.041, 0.349), pine, 0.05, 0.012, 2)
    for y, w, d, r, c in [
        (0.938, 0.21, 0.173, 0.012, tan),
        (1.095, 0.24, 0.202, 0.01, green),
        (1.172, 0.255, 0.219, 0.02, tan),
    ]:
        for s in BOTH:
            m.rod((-w, y, -0.695 + d * s), (w, y, -0.695 + d * s), r, c, 8, True)
            m.rod((w * s, y, -0.695 - d), (w * s, y, -0.695 + d), r, c, 8)
    for s in BOTH:
        for f in np.linspace(-1, 1, 7):
            m.rod(
                (0.21 * f, 0.938, -0.695 + 0.173 * s),
                (0.255 * f, 1.172, -0.695 + 0.219 * s),
                0.01,
                green,
                5,
            )
        for f in np.linspace(-0.75, 0.75, 5):
            m.rod(
                (0.21 * s, 0.938, -0.695 + 0.173 * f),
                (0.255 * s, 1.172, -0.695 + 0.219 * f),
                0.009,
                green,
                5,
            )
    m.rabbit(np.array([0, 1.061, -0.933]), -Z, 0.094)
    m.lathe((0, 0.875, -0.82), -Z, [(0, 0.035), (0.071, 0.055), (0.087, 0.045)], butter, 10)
    m.disc(np.array([0, 0.875, -0.91]), -Z, 0.038, cream)


def station(m, low):
    m.block((-0.35, 0.04, -0.475), (6.65, 0.08, 0.35), "8b9289", 0.08, 0.016, 2)
    m.box((-0.35, 0.082, -0.546), (6.41, 0.01, 0.033), cream)
    for i in range(5):
        # Keep the tire corridor open on the left of each lock.
        x = i - 2 + 0.28
        m.block((x, 0.0435, -0.15), (0.25, 0.087, 0.66), ink, 0.037, 0.01, 1)
        m.block((x, 0.37, 0), (0.2, 0.58, 0.36), green, 0.056, 0.022, 1)
        m.block((x, 0.149, 0), (0.224, 0.127, 0.382), pine, 0.045, 0.016, 1)
        m.box((x, 0.54, 0), (0.207, 0.065, 0.365), butter)
        m.block((x - 0.043, 0.699, 0), (0.315, 0.154, 0.375), pine, 0.05, 0.028, 1)
        m.box((x - 0.173, 0.686, 0), (0.24, 0.085, 0.18), ink)
        for s in BOTH:
            m.rod((x - 0.17, 0.689, 0.074 * s), (x - 0.365, 0.722, 0.095 * s), 0.025, silver, 6, True)
            m.disc(np.array([x, 0.395, s * 0.182]), s * Z, 0.078, cream, 10)
            m.text(str(i + 1), (x, 0.395, s * 0.185), 0.079, 0.097, pine, s * Z)
            m.box((x - 0.04, 0.708, s * 0.189), (0.14, 0.025, 0.009), mint)
        m.box((x - 0.04, 0.779, 0), (0.147, 0.011, 0.074), ink)
        m.box((x - 0.04, 0.786, 0), (0.098, 0.006, 0.012), butter)
    x = -3.17
    m.block((x, 0.046, -0.10), (0.62, 0.092, 0.62), "d4c8ad", 0.09, 0.018)
    m.block((x, 0.883, -0.10), (0.48, 1.641, 0.35), green, 0.073, 0.028, 3)
    m.block((x, 0.207, -0.10), (0.502, 0.26, 0.384), pine, 0.063, 0.021)
    m.block((x, 1.361, -0.1), (0.524, 0.681, 0.425), pine, 0.061, 0.02)
    m.block((x, 1.697, -0.118), (0.584, 0.046, 0.517), butter, 0.072, 0.015)
    m.block((x, 1.34, -0.301), (0.38, 0.487, 0.065), ink, 0.048, 0.01, 2, Z)
    # The map uses the dim emissive screen tile. Paper strips and the
    # simplified line of trail stops stay legible even in direct sun.
    screen = np.array([x, 1.34, -0.337])
    m.face(
        [screen + 0.155 * a * X + 0.205 * b * Y for a, b in [(-1, -1), (1, -1), (1, 1), (-1, 1)]],
        "ffffff",
        -Z,
        SCREEN,
    )
    prev = None
    for i in range(5):
        pt = screen + X * (-0.08 + (0.036 if i in (1, 2) else 0)) + Y * (0.14 - i * 0.07) - Z * 0.004
        if prev is not None:
            m.rod(prev, pt, 0.006, butter, 5)
        m.disc(pt - 0.008 * Z, -Z, 0.016, orange if i == 3 else cream, 9)
        m.box((x + 0.058, pt[1], -0.343), (0.112 - i % 2 * 0.04, 0.012, 0.004), mint)
        prev = pt
    m.text("BCycle", (x, 1.627, -0.322), 0.352, 0.061, cream)
    m.text("RIDE THE TRAIL", (x, 0.887, -0.283), 0.40, 0.042, cream)
    m.box((x, 1.01, -0.316), (0.207, 0.063, 0.027), ink)
    m.box((x, 1.01, -0.333), (0.142, 0.012, 0.012), butter)
    m.rabbit(np.array([x, 0.615, -0.282]), -Z, 0.16)
    m.rabbit(np.array([x, 1.37, 0.118]), Z, 0.194)
    m.text("BCycle", (x, 0.86, 0.083), 0.405, 0.089, cream, Z)


def trolley(m, low):
    # Main Street cast pedestal, beaded collars, flared milk-glass lantern.
    n = 6 if low else 12
    m.lathe((0, 0, 0), Y, [(0, 0.2), (0.064, 0.2)], "c7bba5", n)
    if low:
        for i, (x, y, z, a, b, c, *rest) in enumerate(m.vertices):
            m.vertices[i] = (-z, y, x, -c, b, a, *rest)
    foot = [(0.058, 0.126), (0.14, 0.109), (0.397, 0.056), (2.666, 0.043)]
    if not low:
        foot = [
            (0.058, 0.136),
            (0.106, 0.136),
            (0.13, 0.111),
            (0.173, 0.11),
            (0.191, 0.086),
            (0.365, 0.075),
            (0.394, 0.092),
            (0.43, 0.09),
            (0.452, 0.049),
            (2.66, 0.049),
        ]
    m.lathe((0, 0, 0), Y, foot, pine, n, caps=False)
    if not low:
        for y, r in [
            (0.128, 0.114),
            (0.4, 0.093),
            (1.258, 0.063),
            (1.748, 0.063),
            (2.021, 0.063),
            (2.476, 0.063),
        ]:
            m.lathe((0, y, 0), Y, [(0, r), (0.028, r)], butter, 8)
    m.lathe((0, 0, 0), Y, [(2.592, 0.056), (2.666, 0.116)], pine, n)
    m.lathe((0, 0, 0), Y, [(2.657, 0.089), (2.842, 0.13)], "ffffff", n, LAMP, False)
    if not low:
        for t in angles(6):
            vec = X * cos(t) + Z * sin(t)
            m.rod(0.093 * vec + 2.65 * Y, 0.135 * vec + 2.853 * Y, 0.009, pine, 4)
    cap = [(2.83, 0.151), (2.872, 0.157), (2.933, 0.046), (2.97, 0.028)]
    m.lathe((0, 0, 0), Y, cap, [rgb(pine), rgb(green), rgb(pine), rgb(butter)], n)
    for y in (2.1, 2.42):
        m.box((0.085, y, 0), (0.106, 0.046, 0.046), butter)
    if not low:
        m.beam((0, 1.83, 0), (0.271, 2.081, 0), 0.036, 0.033, pine, Z)
        m.rod((0.106, 1.974, 0), (0.106, 2.073, 0), 0.013, butter, 6)
        m.rod((0.037, 2.551, 0), (0.51, 2.46, 0), 0.018, butter, 6, True)
    for x, y, z, w, h, cell in [(0.31, 2.26, 0, 0.46, 0.42, BLADE), (0, 1.52, -0.062, 0.3, 0.36, PLATE)]:
        if low:
            m.box((x, y, z), (w, 0.46 if cell == BLADE else 0.39, 0.042), butter)
        else:
            m.block((x, y, z), (w, h + 0.057, 0.059), butter, 0.045, 0.009, 1, Z)
        for s in BOTH:
            if s > 0 and cell == PLATE:
                continue
            mid = np.array([x, y, z + s * 0.032])
            m.face(
                [
                    mid + X * w * 0.485 * i + Y * h * 0.5 * j
                    for i, j in [(-1, -1), (1, -1), (1, 1), (-1, 1)]
                ],
                "ffffff",
                Z * s,
                cell,
            )


def pavilion(m, low):
    # A post at either side of each bay. Keep the slab flush around the bays
    # and accessible entry, with an inlaid edge stripe and parking marks.
    m.block((0, 0.1, 0), (8.6, 0.2, 6.6), "c8bfa9", 0.098, 0.026, 1)
    for x in (-2.5, 0, 2.5):
        m.box((x, 0.201, 2.10), (1.32, 0.006, 0.082), cream)
        for s in BOTH:
            m.box((x + 0.638 * s, 0.201, 1.74), (0.047, 0.006, 0.681), cream)
    for s in BOTH:
        m.box((s * 4.097, 0.202, 0), (0.076, 0.006, 6.24), pine)
        m.box((0, 0.201, s * 3.153), (8.166, 0.006, 0.062), pine)
    wood, cedar, shadow = "cd8546", "f6b970", "82452a"
    for x in (-3.8, -1.25, 1.25, 3.8):
        for s in BOTH:
            z = 2.8 * s
            m.box((x, 1.621, z), (0.208, 2.842, 0.208), wood)
            for y, w, h, c in [
                (0.36, 0.285, 0.316, pine),
                (0.542, 0.26, 0.051, butter),
                (2.789, 0.307, 0.185, shadow),
                (2.892, 0.346, 0.064, cedar),
            ]:
                m.box((x, y, z), (w, h, w), c)
            for dx in BOTH:
                if abs(x + dx) < 4:
                    m.beam((x, 2.206, z), (x + dx * 0.88, 3.017, z), 0.146, 0.13, cedar, Z)
            m.beam((x, 2.201, z), (x, 3, s * 1.946), 0.133, 0.142, cedar)
            if not low:
                for shift in BOTH:
                    m.box((x + shift * 0.076, 1.635, z + s * 0.105), (0.016, 2.122, 0.009), cedar)
                for y in (0.37, 2.681):
                    m.disc(
                        np.array([x, y, z + s * (0.145 if y < 1 else 0.109)]), s * Z, 0.034, butter, 8
                    )
        m.box((x, 3.033, 0), (0.194, 0.196, 6.53), wood)
        m.box((x, 3.55, 0), (0.145, 1.008, 0.15), cedar)
        for s in BOTH:
            m.beam((x, 4.029, 0), (x, 3.039, 3.273 * s), 0.18, 0.18, cedar)
            m.beam((x, 3.10, 0), (x, 3.669, 1.16 * s), 0.114, 0.13, wood)
    # Deep timber soffits, standing seams, a contrasting ridge and bargeboards.
    for s in BOTH:
        m.box((0, 3.019, 2.8 * s), (8.62, 0.223, 0.24), wood)
        m.beam((0, 4.01, 0), (0, 2.978, 3.39 * s), 8.817, 0.112, shadow)
        m.beam((0, 4.084, 0), (0, 3.05, 3.399 * s), 8.984, 0.07, green)
        m.box((0, 3.034, s * 3.374), (9, 0.173, 0.144), pine)
        m.box((0, 3.01, s * 3.444), (8.964, 0.048, 0.012), cream)
        for x in np.linspace(-4.22, 4.22, 15 if low else 23):
            m.beam((x, 4.124, 0), (x, 3.091, s * 3.417), 0.041, 0.052, "64b38a")
            if not low:
                m.box((x, 2.953, s * 3.118), (0.085, 0.107, 0.554), cedar)
        for dx in BOTH:
            m.beam((dx * 4.424, 4.042, 0), (dx * 4.424, 3.002, 3.411 * s), 0.152, 0.19, cream)
            m.beam((dx * 4.487, 4, 0), (dx * 4.487, 2.966, 3.41 * s), 0.023, 0.065, pine)
    m.box((0, 4.12108, 0), (8.997, 0.12, 0.173), pine)
    # Suspended lamps align with both pool marks, only the diffusers glow.
    for x in (-2.2, 2.2):
        m.rod((x, 3.41, 0), (x, 4, 0), 0.025, ink, 6)
        m.lathe((x, 3.3, 0), Y, [(0.049, 0.299), (0.196, 0.082)], pine, 8)
        m.lathe((x, 3.3, 0), Y, [(-0.083, 0.129), (0.056, 0.198)], "ffffff", 8, LAMP)
        m.lathe((x, 3.3, 0), Y, [(0.021, 0.299), (0.052, 0.304)], butter, 8, caps=False)
    # Twin signs are above the rider envelope. The same clear opening
    # remains visible from either end of the trail.
    for s in BOTH:
        m.block((0, 2.747, s * 3.344), (4.998, 0.465, 0.175), pine, 0.113, 0.021, 1, Z)
        m.text("ADAPTIVE SPORTS", (0, 2.746, s * 3.44), 3.866, 0.265, cream, s * Z)
        for dx in BOTH:
            m.box((dx * 2.07, 2.975, s * 3.125), (0.092, 0.118, 0.368), wood)
            m.disc(np.array([dx * 2.189, 2.746, s * 3.44]), Z * s, 0.171, butter, 12)
            m.disc(np.array([dx * 2.189, 2.746, s * 3.444]), Z * s, 0.136, green, 12)
            for t in angles(6):
                a = X * cos(t) + Y * sin(t)
                b = unit(np.cross(Z, a)) * 0.013
                o = dx * 2.189 * X + 2.746 * Y + s * 3.448 * Z
                m.face([o - b, o + b, o + 0.142 * a + b, o + 0.142 * a - b], butter, s * Z)


ASSETS = {
    "props/bcycle_bike": (bike, 5592),
    "props/bcycle_station": (station, 3712),
    "vehicles/trolley_stop": (trolley, 840),
    "vehicles/trolley_stop_lod1": (trolley, 236),
    "landmarks/adaptive_sports_pavilion": (pavilion, 4040),
    "landmarks/adaptive_sports_pavilion_lod1": (pavilion, 3000),
}


def surface(model, maker, spec):
    v = np.array(model.vertices)
    idx = np.array(model.tris)
    pos, n, paint, cell = v[:, :3], v[:, 3:6], v[:, 6:9], v[:, 9].astype(int)
    # Snap only original export rounding at the envelope, never scale a model.
    for i, key in enumerate(("min", "max")):
        edge = (pos.min(0), pos.max(0))[i]
        assert np.allclose(edge, spec[key], atol=3e-7, rtol=0), edge
        pos[:] = np.where(pos == edge, spec[key], pos)

    # Planar projection into a small area of each swatch. Split vertices on
    # projection changes so even the narrowest spokes have UV area.
    a, b, c = pos[idx].transpose(1, 0, 2)
    cross = np.cross(b - a, c - a)
    axis = np.argmax(abs(cross), 1)
    assert np.min(np.linalg.norm(cross, axis=1)) > 1e-9
    pairs, inv = np.unique(np.stack((idx.ravel(), np.repeat(axis, 3)), 1), axis=0, return_inverse=True)
    ids, axis = pairs.T
    p, normal, cell = pos[ids], n[ids], cell[ids]
    u, v = np.eye(3)[(axis + 1) % 3], np.eye(3)[(axis + 2) % 3]
    local = np.stack([(p * t).sum(1) for t in (u, v)], 1)
    tangent = unit(u - normal * (u * normal).sum(1, keepdims=True))
    handed = np.where((np.cross(normal, tangent) * v).sum(1) < 0, -1.0, 1.0)
    # Sample the dielectric ivory base under painted surfaces and keep the
    # two light maps and the original trolley sign islands isolated.
    base = np.array([174, 170, 155] if maker is pavilion else [231, 225, 204])
    uv = (np.stack((cell % 4, cell // 4), 1) + 0.5) / 4 + local * 0.012
    if maker is trolley:
        base = np.array(atlas.SWATCHES["sign_white"][0])
        for key, tile in [(IVORY, "sign_white"), (LAMP, "lamp")]:
            pick = cell == key
            x, y, w, h = atlas.swatch_rect(tile)
            uv[pick] = np.array([(x + w) / 2, (y + h) / 2]) / atlas.SIZE + local[pick] * 0.006
        for key, tile in [(BLADE, "stop_blade"), (PLATE, "stop_info")]:
            pick = cell == key
            x, y, w, h = atlas.PANELS[tile]
            for s in BOTH:
                face = pick & (normal[:, 2] * s > 0)
                if not np.any(face):
                    continue
                coords = p[face, :2] * [s, -1]
                uv[face] = (
                    [x, y] + (coords - coords.min(0)) / np.ptp(coords, axis=0) * [w - x, h - y]
                ) / atlas.SIZE
                tangent[face] = s * X
                handed[face] = -1
    color = np.clip((paint[ids] + 14) / (base + 14), 0, 1) ** 2.4
    # The contact baker uses a fixed-size depth volume.
    centered = pos - (pos.max(0) + pos.min(0)) * 0.5
    scale = min(1, 4.6 / np.linalg.norm(centered, axis=1).max())
    color *= occlusion(centered * scale, n, idx)[ids]
    color[cell != IVORY] = 1
    assert len(p) < 65536
    return {
        "POSITION": p.astype("<f4"),
        "NORMAL": normal.astype("<f4"),
        "TEXCOORD_0": uv.astype("<f4"),
        "TANGENT": np.c_[tangent, handed].astype("<f4"),
        "COLOR_0": np.c_[np.rint(255 * color), np.full(len(p), 255)].astype("u1"),
    }, inv.ravel().astype("<u2")


def bay_supports(doc, data):
    """Shift the pair at X=0 out of the arriving passenger's path.
    Reuse the box colliders of the original posts at the bay dividers.
    The same transform is applied to both levels of detail, once.
    """
    from validate_assets import accessor
    (p,) = doc["meshes"][1]["primitives"]
    group = p["attributes"]
    xyz = np.array(accessor(doc, data, group["POSITION"]), dtype="<f4")
    mask = abs(xyz[:, 0]) < .2
    if not mask.any():
        assert np.count_nonzero(abs(abs(xyz[:, 0])-1.25) < .2) == 96
        return {}
    assert mask.sum() == 48
    changes = {}
    for role, address in group.items():
        original = np.array(accessor(doc, data, address), dtype="<f4")
        copy = original[mask].copy()
        if role == "POSITION":
            original[mask, 0] -= 1.25
            copy[:, 0] += 1.25
        changes[address] = np.concatenate([original, copy])
    indices = np.array(accessor(doc, data, p["indices"]), dtype="<u2").reshape(-1, 3)
    central = mask[indices].all(axis=1)
    assert central.sum() == 24 and np.array_equal(central, mask[indices].any(axis=1))
    remap = np.cumsum(mask) - 1 + len(xyz)
    extra = remap[indices[central]].astype("<u2")
    changes[p["indices"]] = np.concatenate([indices, extra]).ravel()
    return changes


def build(path, key):
    maker, limit = ASSETS[key]
    model = Stop()
    maker(model, key.endswith("_lod1"))
    assert len(model.tris) <= limit, (key, len(model.tris))
    doc, old = read_glb(path)
    (prim,) = doc["meshes"][0]["primitives"]
    attrs = prim["attributes"]
    access = doc["accessors"]
    views = doc["bufferViews"]
    arrays, indices = surface(model, maker, access[attrs["POSITION"]])
    if "COLOR_0" not in attrs:
        attrs["COLOR_0"] = len(access)
        access.append(
            {"bufferView": len(views), "componentType": 5121, "normalized": True, "type": "VEC4"}
        )
        views.append({"buffer": 0, "target": 34962})
    changes = {attrs[name]: a for name, a in arrays.items()}
    changes[prim["indices"]] = indices
    if maker is pavilion:
        changes.update(bay_supports(doc, old))
    data = bytearray()
    for i, view in enumerate(views):
        assert access[i]["bufferView"] == i and "byteStride" not in view
        if i in changes:
            a = changes[i]
            spec = access[i]
            spec["count"] = len(a)
            if "min" in spec:
                spec["min"] = np.atleast_1d(a.min(0)).tolist()
                spec["max"] = np.atleast_1d(a.max(0)).tolist()
            blob = a.tobytes()
        else:
            start = view.get("byteOffset", 0)
            blob = old[start : start + view["byteLength"]]
        view.update(byteOffset=len(data), byteLength=len(blob))
        data.extend(blob)
        data.extend(bytes(-len(data) % 4))
    doc["asset"]["generator"] = "Sunday Rides / Street stops"
    if maker is trolley:
        doc["extras"]["opus_asset"]["triangles"] = len(model.tris)
    doc["buffers"][0]["byteLength"] = len(data)
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    return (
        struct.pack("<4sIII4s", b"glTF", 2, len(js) + len(data) + 28, len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )


def main(directory):
    for key in ASSETS:
        path = directory / (key + ".glb")
        result = build(path, key)
        if path.read_bytes() != result:
            with NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
                tmp.write(result)
            Path(tmp.name).chmod(0o644)
            Path(tmp.name).replace(path)
        print(key, len(result), "bytes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", nargs="?", type=Path, default=BASE)
    main(parser.parse_args().directory)
