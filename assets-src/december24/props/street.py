"""Street furniture. The two junction assets face -X in the city builder."""

from math import cos, pi, sin, tau

import numpy as np
from export import build
from mesh import (
    S,
    X,
    Y,
    Z,
    bark,
    brass,
    cedar,
    cream,
    dark,
    gold,
    ink,
    iron,
    lime,
    metal,
    milk,
    mint,
    oak,
    peach,
    red,
    rot,
    sea,
    teal,
    unit,
    wood,
)


def dumpster(m):
    for s in S:
        for t in S:
            p = np.array([s * 0.676, 0.093, t * 0.394])
            m.cyl(p - X * 0.048, p + X * 0.048, 0.091, ink)
            m.cyl(p - X * 0.055, p + X * 0.055, 0.043, metal)
            m.box(p + 0.077 * Y, (0.165, 0.098, 0.078), iron, 0.017)
    m.panel((0, 0.525, 0), 1.74, 1.064, 0.751, 0.089, "347963", Y)
    for y, w, d, h, c in [
        (0.214, 1.79, 1.094, 0.106, dark),
        (0.272, 1.8, 1.11, 0.042, "519d75"),
        (0.847, 1.88, 1.171, 0.101, "509879"),
        (0.9, 1.87, 1.163, 0.035, dark),
    ]:
        m.panel((0, y, 0), w, d, h, 0.095, c, Y)
    for s in S:
        for j in [-0.73, -0.56, 0.56, 0.73]:
            m.box((j, 0.55, s * 0.533), (0.064, 0.544, 0.037), "4e956d", 0.016)
        m.box((s * 0.888, 0.599, 0), (0.117, 0.194, 0.842), dark, 0.025)
        for t in S:
            m.box((s * 0.892, 0.599, t * 0.422), (0.087, 0.115, 0.054), ink)
        m.box((0.46 * s, 0.97, 0), (0.889, 0.14, 1.139), iron, 0.053)
        for j in range(4):
            m.box((s * (0.145 + j * 0.21), 1.042, 0.038), (0.086, 0.056, 0.85), dark, 0.023)
        m.cyl((0.46 * s - 0.195, 0.983, -0.582), (0.46 * s + 0.195, 0.983, -0.582), 0.037, ink)
        m.cyl((0.46 * s - 0.34, 0.971, 0.567), (0.46 * s + 0.34, 0.971, 0.567), 0.046, ink)
        m.panel((0, 0.55, s * 0.537), 0.524, 0.286, 0.025, 0.049, dark)
        # Three little amber chevrons, visible from either side of the alley.
        for j in [-0.14, 0, 0.14]:
            for t in S:
                m.beam(
                    (j - 0.043, 0.55 + t * 0.071, s * 0.555),
                    (j + 0.033, 0.55, s * 0.555),
                    0.037,
                    0.015,
                    gold,
                    x=Y,
                )


def mailbox(m):
    m.box((0, 0.595, 0.066), (0.151, 1.168, 0.151), cedar, 0.019)
    m.box((0, 0.124, 0.066), (0.177, 0.242, 0.175), dark, 0.026)
    m.box((0, 0.252, 0.066), (0.183, 0.043, 0.181), gold, 0.011)
    m.beam((0, 0.85, 0.066), (0, 1.15, -0.259), 0.091, 0.079, wood, 0.012)
    m.box((0, 1.141, -0.09), (0.231, 0.121, 0.736), wood, 0.023)
    m.panel((0, 1.218, -0.091), 0.386, 0.743, 0.075, 0.038, teal, Y)
    for z, d, r, c in [
        (-0.07, 0.68, 0.188, teal),
        (-0.412, 0.042, 0.195, gold),
        (-0.443, 0.031, 0.173, dark),
    ]:
        arc = [(r * cos(t), 1.454 + r * sin(t)) for t in np.linspace(0, pi, 17)] + [
            (-r, 1.221),
            (r, 1.221),
        ]
        m.loft([[(x, y, q) for x, y in arc] for q in [z - d * 0.5, z + d * 0.5]], c)
    m.panel((0, 1.425, -0.462), 0.251, 0.053, 0.016, 0.021, ink)
    m.panel((0, 1.467, -0.469), 0.258, 0.026, 0.022, 0.012, cream)
    m.box((0, 1.602, -0.459), (0.089, 0.039, 0.043), gold, 0.009)
    for s in S:
        for z in [-0.343, 0.194]:
            m.cyl((s * 0.19, 1.321, z), (s * 0.203, 1.321, z), 0.024, brass)
        m.box((s * 0.188, 1.283, -0.072), (0.016, 0.023, 0.661), mint)
    m.cyl((0.18, 1.379, -0.16), (0.221, 1.379, -0.16), 0.063, red, 18)
    m.cyl((0.215, 1.379, -0.16), (0.235, 1.379, -0.16), 0.028, gold)
    m.box((0.207, 1.524, -0.16), (0.031, 0.308, 0.047), red, 0.011)
    m.panel((0.207, 1.661, -0.087), 0.199, 0.112, 0.038, 0.021, red, X, 3, Z)


def hydrant(m):
    wine = "993d3e"
    m.lathe(
        (0, 0, 0),
        [
            (0, 0.196),
            (0.04, 0.204),
            (0.073, 0.204),
            (0.093, 0.168),
            (0.143, 0.145),
            (0.237, 0.135),
            (0.54, 0.135),
            (0.583, 0.174),
            (0.617, 0.175),
            (0.649, 0.161),
            (0.71, 0.122),
            (0.744, 0.068),
        ],
        red,
        24,
    )
    for y, d, r, c in [
        (0.085, 0.026, 0.177, wine),
        (0.183, 0.022, 0.151, wine),
        (0.553, 0.057, 0.204, wine),
        (0.591, 0.032, 0.207, peach),
    ]:
        m.cyl(Y * y, Y * (y + d), r, c, 20)
    m.cyl(Y * 0.729, Y * 0.8, 0.065, gold, 6, smooth=False)
    for a in np.arange(8) * pi / 4:
        p = np.array([0.174 * cos(a), 0.61, 0.174 * sin(a)])
        m.cyl(p, p + 0.031 * Y, 0.019, brass, 6, smooth=False)
    for axis in [-Z, X, -X]:
        p = Y * 0.382
        q = 1.08 if axis[2] else 0.875
        m.lathe(
            p,
            [
                (0.07, 0.127 * q),
                (0.15, 0.119 * q),
                (0.173, 0.137 * q),
                (0.199, 0.13 * q),
                (0.225, 0.096 * q),
            ],
            red,
            16,
            axis,
        )
        m.cyl(p + axis * 0.139, p + axis * 0.168, 0.125 * q, wine, 16)
        m.cyl(p + axis * 0.209, p + axis * 0.238, 0.093 * q, gold, 16)
        m.cyl(p + axis * 0.231, p + axis * 0.257, 0.057 * q, wine, 6, smooth=False)
    for s in S:
        m.tube(
            [
                (s * (0.022 + 0.163 * t), 0.344 - 0.141 * sin(pi * t), -0.214 * (1 - t) - 0.103 * t)
                for t in np.linspace(0, 1, 10)
            ],
            0.011,
            iron,
            6,
        )


def pole(m, h, r):
    m.lathe(
        (0, 0, 0),
        [(0, 2 * r), (0.08, 2 * r), (0.11, 1.78 * r), (0.43, 1.38 * r), (0.5, r), (h, 0.88 * r)],
        iron,
        12,
    )
    for y, rr, c in [(0.089, 1.91, dark), (0.44, 1.4, brass), (0.49, 1.25, dark)]:
        m.cyl(y * Y, (y + 0.038) * Y, r * rr, c)
    m.ball(Y * h, r, metal)


def stop(m):
    pole(m, 2.246, 0.057)
    for y in (1.871, 2.217):
        m.box((0, y, -0.091), (0.092, 0.058, 0.135), metal, 0.01)
    for z, r, c in [
        (-0.125, 0.384, iron),
        (-0.146, 0.372, "c13a39"),
        (-0.151, 0.352, milk),
        (-0.156, 0.33, "c13a39"),
    ]:
        m.cyl((0, 2.044, z + 0.004), (0, 2.044, z - 0.005), r, c, 8, phase=pi / 8, smooth=False)
    # Rounded sign-painter's strokes. +X reads left when looking down +Z.
    for j, paths in enumerate(
        [
            [
                [
                    [0.86, 0.86],
                    [0.72, 1],
                    [0.24, 1],
                    [0.08, 0.83],
                    [0.08, 0.68],
                    [0.23, 0.555],
                    [0.74, 0.45],
                    [0.9, 0.32],
                    [0.9, 0.15],
                    [0.73, 0],
                    [0.2, 0],
                    [0.04, 0.15],
                ]
            ],
            [[[0, 1], [1, 1]], [[0.5, 1], [0.5, 0]]],
            [
                [
                    [0.3, 0],
                    [0.08, 0.18],
                    [0.08, 0.82],
                    [0.3, 1],
                    [0.7, 1],
                    [0.92, 0.82],
                    [0.92, 0.18],
                    [0.7, 0],
                    [0.3, 0],
                ]
            ],
            [[[0.1, 0], [0.1, 1], [0.7, 1], [0.92, 0.87], [0.92, 0.64], [0.72, 0.5], [0.1, 0.5]]],
        ]
    ):
        for line in paths:
            pts = [((1.5 - j) * 0.127 + (0.5 - x) * 0.088, 1.959 + 0.17 * y, -0.164) for x, y in line]
            for a, b in zip(pts, pts[1:]):
                v = 0.0146 * unit(np.cross(np.subtract(b, a), Z))
                m.face([a - v, a + v, b + v, b - v], milk)
            for p in pts:
                m.face(
                    [p + 0.0147 * np.array([cos(t), -sin(t), -0.018]) for t in np.arange(8) * pi / 4],
                    milk,
                )
    for y in (1.831, 2.257):
        m.cyl((0, y, -0.158), (0, y, -0.167), 0.013, metal, 8)
    m.transform(0, rot(pi / 2))


def signal(m):
    m.panel((0, 0.074, 0.112), 0.742, 0.783, 0.148, 0.106, dark, Y)
    m.panel((0, 0.162, 0.11), 0.56, 0.598, 0.052, 0.082, iron, Y)
    m.cyl(Y * 0.17, Y * 0.31, 0.23, iron, 12, 0.19)
    for s in S:
        for t in S:
            m.cyl(
                (s * 0.231, 0.182, 0.11 + t * 0.224),
                (s * 0.231, 0.222, 0.11 + t * 0.224),
                0.022,
                brass,
                6,
            )
    pole(m, 4.29, 0.106)
    for y in (3.225, 4.162):
        m.cyl(Y * (y - 0.059), Y * (y + 0.059), 0.139, dark)
        m.box((0, y, -0.105), (0.193, 0.145, 0.229), iron, 0.032)
    m.panel((0, 3.677, -0.19), 0.742, 1.548, 0.084, 0.129, dark)
    m.panel((0, 3.677, -0.236), 0.695, 1.503, 0.019, 0.109, gold)
    for j, c in enumerate(["964641", "ac733e", "61d6a0"]):
        y = 4.14 - j * 0.46
        m.panel((0, y, -0.297), 0.484, 0.45, 0.151, 0.074, iron)
        m.cyl((0, y, -0.368), (0, y, -0.395), 0.184, ink, 20)
        m.ball((0, y, -0.394), (0.151, 0.151, 0.046), c, 16, 7)
        m.ball((-0.047, y + 0.063, -0.433), (0.044, 0.019, 0.008), "b8f5c9" if j == 2 else peach, 8, 4)
        for r in [0.188, 0.206]:
            m.loft(
                [
                    [
                        (r * cos(t), y + r * sin(t), -0.378 - u * (0.069 + 0.103 * sin(t)))
                        for t in np.linspace(-0.1, pi + 0.1, 14)
                    ]
                    for u in (0, 1)
                ],
                dark,
                False,
                closed=False,
            )
        m.tube(
            [
                (0.196 * cos(t), y + 0.196 * sin(t), -0.447 - 0.103 * sin(t))
                for t in np.linspace(-0.1, pi + 0.1, 14)
            ],
            0.012,
            iron,
            6,
            Z,
        )
    m.transform(0, rot(pi / 2))


def cobra(m):
    n = 6 if m.low else 14
    m.lathe(
        (0, 0, 0),
        [
            (0, 0.24),
            (0.12, 0.24),
            (0.19, 0.213),
            (0.24, 0.174),
            (0.89, 0.143),
            (0.967, 0.116),
            (7.41, 0.087),
            (7.868, 0.092),
        ],
        iron,
        n,
    )
    for y, r, c in [
        (0.149, 0.23, dark),
        (0.86, 0.166, dark),
        (0.949, 0.142, brass),
        (7.41, 0.123, dark),
        (7.79, 0.128, brass),
    ]:
        if not m.low or y in [0.149, 7.79]:
            m.cyl(y * Y, (y + 0.073) * Y, r, c, n)
    if not m.low:
        for a in np.arange(8) * pi / 4:
            p = 0.188 * np.array([cos(a), 0, sin(a)])
            m.cyl(p + 0.152 * Y, p + 0.21 * Y, 0.03, metal, 6)
    m.tube(
        [
            (0, 7.817 + 1.388 * (1 - (1 - t) ** 2.51), -0.042 - 2.354 * t**1.64)
            for t in np.linspace(0, 1, 8 if m.low else 19)
        ],
        0.077,
        iron,
        n,
        X,
    )
    m.beam((0, 7.435, 0), (0, 8.921, -0.807), 0.081, 0.074, iron)
    if not m.low:
        m.cyl(Y * 7.86, Y * 7.98, 0.091, dark, n)
    p = np.array([0, 9.113, -2.437])
    m.ball(p, (0.242, 0.175, 0.54), iron, n, 6 if m.low else 10)
    m.ball(p - 0.046 * Y, (0.247, 0.075, 0.522), brass, n, 5)
    m.ball(p - 0.087 * Y, (0.216, 0.108, 0.468), "lit", n, 6)
    if not m.low:
        for z in np.linspace(-2.66, -2.285, 5):
            m.box((0, 9.269, z), (0.205, 0.043, 0.032), dark, 0.007)


def bicycle(m, x, y, z, k, c):
    for s in S:
        m.tube(
            [
                (x + k * (s * 0.133 + 0.085 * cos(t)), y + k * 0.085 * sin(t), z)
                for t in np.linspace(0, tau, 13)
            ],
            k * 0.012,
            c,
            5,
            Z,
        )
    for pts in [
        [(-0.133, 0), (-0.076, 0.119), (0.079, 0.122), (0.018, 0), (-0.133, 0)],
        [(0.133, 0), (0.018, 0), (-0.083, 0.165), (-0.131, 0.169)],
        [(0.133, 0), (0.065, 0.16)],
        [(0.065, 0.16), (0.113, 0.16)],
    ]:
        m.tube([(x + k * u, y + k * v, z) for u, v in pts], k * 0.012, c, 6, Z)


def shelter(m):
    b = 0 if m.low else 0.021
    for s in S:
        for t in S:
            p = np.array([s * 1.85, 0, t * 0.647])
            m.box(p + 1.222 * Y, (0.117, 2.444, 0.117), dark, b)
            m.box(p + 0.102 * Y, (0.209, 0.202, 0.208), iron, b)
            m.box(p + 0.235 * Y, (0.141, 0.063, 0.142), gold, b)
            if not m.low:
                m.beam(p + 1.949 * Y, p - s * 0.42 * X + 2.387 * Y, 0.087, 0.096, teal, 0.012)
                m.box(p + 2.32 * Y, (0.178, 0.123, 0.177), gold, 0.014)
        for y in [0.395, 2.161]:
            m.box((s * 1.85, y, 0), (0.07, 0.078, 1.29), teal, b)
            m.box((0, y, 0.653), (3.71, 0.073, 0.075), teal, b)
        if not m.low:
            m.box((s * 1.85, 1.015, 0), (0.035, 0.066, 1.264), gold)
            m.box((s * 1.85, 1.118, 0), (0.035, 0.038, 1.264), mint)
            m.box((0, 1.015, 0.648), (3.66, 0.068, 0.046), gold)
            m.box((0, 1.118, 0.648), (3.66, 0.035, 0.047), mint)
    for z in S:
        m.box((0, 2.395, 0.632 * z), (4.05, 0.108, 0.127), dark, b)
    m.panel((0, 2.23, -0.649), 2.804, 0.334, 0.117, 0.062, teal, n=1 if m.low else 3)
    m.box((1.42, 1.481, 0.599), (0.51, 0.769, 0.106), dark, b)
    m.box((1.42, 1.481, 0.554), (0.466, 0.731, 0.024), gold)

    # The canopy follows a shallow barrel vault with end caps and standing seams.
    def roof(x, t):
        return np.array([x, 2.716 - 0.29 * t * t, 0.946 * t])

    path = np.linspace(-1, 1, 9 if m.low else 17)
    for x in [-2.101, 2.101]:
        m.tube([roof(x, t) for t in path], 0.069, gold, 6 if m.low else 10, X)
    m.loft([[roof(x, t) for t in path] for x in [-2.102, 2.102]], teal, False, closed=False)
    for s in S:
        m.box((0, 2.419, s * 0.937), (4.23, 0.118, 0.086), sea, b)
        m.box((0, 2.396, s * 0.938), (4.23, 0.043, 0.086), gold)
    if not m.low:
        for x in np.linspace(-1.73, 1.73, 7):
            m.tube([roof(x, t) for t in path], 0.017, sea, 5, X)
        for x in [-1.85, 1.85]:
            m.tube([roof(x, t) - 0.062 * Y for t in path], 0.05, dark, 8, X)
            m.box((x, 2.377, 0), (0.084, 0.094, 1.77), dark, b)
    for x in [-1.27, 0.25]:
        m.box((x, 0.241, 0.341), (0.115, 0.47, 0.432), iron, b)
        m.box((x, 0.064, 0.341), (0.199, 0.124, 0.502), dark, b)
        m.beam((x, 0.397, 0.486), (x, 1.023, 0.596), 0.084, 0.069, iron)
    for j in range(4):
        m.box((-0.51, 0.462, 0.13 + j * 0.13), (2.07, 0.087, 0.126), [oak, cedar][j % 2], b)
        if j < 3:
            m.box(
                (-0.51, 0.644 + 0.149 * j, 0.46 + j * 0.026), (2.07, 0.14, 0.079), [cedar, oak][j % 2], b
            )


def station(m):
    m.panel((-0.35, 0.037, -0.225), 6.599, 0.76, 0.074, 0.129, iron, Y)
    m.panel((-0.35, 0.076, -0.225), 6.535, 0.691, 0.035, 0.125, metal, Y)
    x = -3.17
    m.panel((x, 0.907, -0.11), 0.61, 0.434, 1.675, 0.119, teal, Y)
    for y, col in [(0.18, dark), (1.72, gold), (1.657, dark), (0.932, mint)]:
        m.panel((x, y, -0.11), 0.688, 0.48, 0.085, 0.117, col, Y)
    m.panel((x, 1.325, -0.333), 0.509, 0.535, 0.055, 0.055, dark)
    m.panel((x, 1.386, -0.364), 0.429, 0.317, 0.018, 0.025, "86d2cd")
    m.panel((x, 1.122, -0.364), 0.222, 0.064, 0.017, 0.022, ink)
    m.box((x - 0.186, 1.122, -0.367), (0.067, 0.063, 0.026), gold, 0.011)
    for j in range(4):
        m.box((x + 0.057 * (j % 2), 1.483 - 0.056 * j, -0.38), (0.294 - 0.048 * j, 0.021, 0.012), cream)
    bicycle(m, x, 0.526, -0.336, 1.015, cream)
    for x in range(-2, 3):
        m.lathe(
            (x, 0, -0.167),
            [(0.078, 0.18), (0.146, 0.18), (0.21, 0.145), (0.66, 0.114), (0.795, 0.144)],
            teal,
            12,
        )
        for y, c in [(0.176, dark), (0.6, mint), (0.729, gold)]:
            m.cyl((x, y, -0.167), (x, y + 0.061, -0.167), 0.156, c)
        m.panel((x, 0.832, -0.092), 0.353, 0.535, 0.137, 0.086, dark, Y)
        for s in S:
            m.box((x + s * 0.113, 0.872, 0.096), (0.105, 0.144, 0.23), teal, 0.034)
        m.cyl((x, 0.44, -0.287), (x, 0.44, -0.315), 0.104, cream, 16)
        m.cyl((x, 0.44, -0.316), (x, 0.44, -0.322), 0.065, sea, 16)
        m.box((x, 0.835, -0.367), (0.142, 0.043, 0.031), lime, 0.014)


def cone(m):
    c = "ed7138"
    m.panel((0, 0.036, 0), 0.561, 0.561, 0.072, 0.059, iron, Y)
    m.panel((0, 0.081, 0), 0.524, 0.524, 0.056, 0.062, c, Y)
    for y, v, col in [
        (0.096, 0.244, c),
        (0.244, 0.361, cream),
        (0.361, 0.462, c),
        (0.462, 0.557, cream),
        (0.557, 0.698, c),
    ]:
        m.cyl(Y * y, Y * v, 0.243 - y * 0.264, col, 24, 0.243 - v * 0.264, False)
    m.lathe((0, 0, 0), [(0.094, 0.23), (0.127, 0.225), (0.143, 0.207)], c, 24)
    m.lathe(
        (0, 0, 0), [(0.68, 0.059), (0.698, 0.061), (0.706, 0.052), (0.706, 0.032)], c, 24, caps=False
    )
    m.cyl(Y * 0.664, Y * 0.703, 0.032, bark, 18)


def rack(m):
    for s in S:
        x = s * 0.391
        m.lathe(
            (x, 0, 0), [(0, 0.101), (0.042, 0.101), (0.073, 0.084), (0.112, 0.058), (0.593, 0.053)], teal
        )
        for y in [0.09, 0.51]:
            m.cyl((x, y, 0), (x, y + 0.072, 0), 0.061, gold)
    m.tube(
        [(0.391 * cos(t), 0.578 + 0.391 * sin(t), 0) for t in np.linspace(0, pi, 21)], 0.053, teal, 10, Z
    )
    m.cyl((-0.391, 0.511, 0), (0.391, 0.511, 0), 0.032, dark)
    bicycle(m, 0, 0.658, 0, 1.385, gold)


if __name__ == "__main__":
    build(
        dict(
            dumpster=dumpster,
            mailbox_post=mailbox,
            fire_hydrant=hydrant,
            stop_sign=stop,
            traffic_signal=signal,
            lamp_post_cobra=cobra,
            bus_stop_shelter=shelter,
            bcycle_station=station,
            traffic_cone=cone,
            bike_rack=rack,
        )
    )
