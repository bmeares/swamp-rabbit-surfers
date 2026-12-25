"""Gardens, fences and seating. Picket and masonry modules snap every 2 m."""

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
    leaf,
    metal,
    milk,
    mint,
    oak,
    peach,
    red,
    rose,
    rot,
    rounded,
    sea,
    teal,
    wood,
)


def sprig(m, p, k, j):
    # Bent, folded leaves facing up and out, with a warm central vein.
    for i in range(7):
        t = j * 1.933 + i * 2.4
        u = np.array([cos(t), 0, sin(t)])
        v = np.cross(u, Y)
        a = p + k * Y * 0.014
        b = p + k * (u * 0.127 + Y * (0.18 + i * 0.013))
        e = p + k * (u * (0.261 - 0.016 * i) + Y * (0.129 + i * 0.041))
        c = [teal, "34775d", "82ab56", "afc962", "4f965c", "72b260", "619859"][(i + j) % 7]
        rows = []
        for t, width in [(0.0, 0.012), (0.28, 0.074), (0.6, 0.084), (0.858, 0.061), (1, 0.009)]:
            mid = (1 - t) ** 2 * a + 2 * t * (1 - t) * b + t * t * e
            rows.append([mid + v * k * width, mid + Y * 0.32 * k * width, mid - v * k * width])
        m.loft(rows, c, False, closed=False)
    if j % 3 != 1:
        q = p + k * (0.465 + 0.061 * cos(j * 7)) * Y
        m.cyl(p, q, 0.015 * k, leaf, 6)
        for i in range(5):
            a = tau * i / 5
            m.ball(
                q + 0.062 * k * np.array([cos(a), 0.18, sin(a)]),
                k * np.array([0.052, 0.048, 0.053]),
                [cream, red, rose, peach][j % 4],
                7,
                4,
            )
        m.ball(q + 0.041 * k * Y, 0.046 * k, gold, 8, 4)


def bed(m):
    for s in S:
        for y, c in [(0.116, wood), (0.303, cedar)]:
            m.box((s * 0.445, y, 0), (0.106, 0.186, 2.98), c, 0.017)
            m.box((0, y, s * 1.445), (0.877, 0.184, 0.108), c, 0.017)
        for t in S:
            p = np.array([s * 0.423, 0, t * 1.414])
            m.box(p + 0.23 * Y, (0.164, 0.46, 0.177), oak, 0.025)
            for y in [0.124, 0.314]:
                m.cyl(p + Y * y + t * 0.079 * Z, p + Y * y + t * 0.099 * Z, 0.025, iron, 8)
        m.box((s * 0.443, 0.42, 0), (0.122, 0.055, 2.716), oak, 0.013)
        m.box((0, 0.42, s * 1.45), (0.696, 0.055, 0.123), oak, 0.013)
    m.box((0, 0.183, 0), (0.845, 0.366, 2.87), "633f39")
    for j in range(12):
        sprig(
            m, np.array([0.19 * (-1) ** j, 0.354, (j // 2 - 2.5) * 0.441]), 0.94 + 0.147 * sin(j * 4), j
        )


def planter(m):
    m.panel((0, 0.134, 0), 1.943, 0.984, 0.263, 0.123, "a77a61", Y)
    m.panel((0, 0.55, 0), 1.874, 0.927, 0.826, 0.116, "c38863", Y)
    for y, d, w, h, c in [
        (0.225, 1.018, 1.975, 0.082, "e3b48a"),
        (0.924, 1.025, 2, 0.064, "995b48"),
        (1.014, 1.22, 2.153, 0.146, "efd3ac"),
    ]:
        m.panel((0, y, 0), w, d, h, 0.113, c, Y)
    for s in S:
        m.panel((0, 0.576, s * 0.467), 1.571, 0.469, 0.038, 0.113, "af7056")
        m.panel((0, 0.576, s * 0.497), 1.486, 0.404, 0.038, 0.112, "d5986a")
        for j in range(3):
            m.cyl(
                ((j - 1) * 0.41, 0.57, s * 0.51),
                ((j - 1) * 0.41, 0.57, s * 0.548),
                0.119,
                "f5d2a2",
                4,
                phase=0,
                smooth=False,
            )
    m.panel((0, 1.088, 0), 1.92, 0.973, 0.024, 0.11, bark, Y)
    for j in range(10):
        sprig(m, np.array([0.378 * (j // 2 - 2), 1.09, 0.24 * (-1) ** j]), 1 + 0.141 * sin(4 * j), j + 2)


def brick(m):
    m.box((0, 0.465, 0), (1.982, 0.929, 0.274), "976757")
    for j in range(6):
        count = 5 + j % 2
        for i in range(count):
            a = max(-0.994, -0.994 - 0.2 * (j % 2) + 0.4 * i)
            b = min(0.994, -0.994 - 0.2 * (j % 2) + 0.4 * (i + 1))
            m.box(
                ((a + b) / 2, 0.082 + 0.151 * j, 0),
                (b - a - 0.008, 0.146, 0.317),
                ["ba6246", "b1583d", "c37554", "a1503f", "ad604d"][(j * 3 + i * 7) % 5],
                0.012,
            )
    m.box((0, 0.941, 0), (1.996, 0.056, 0.363), "824e40", 0.012)
    for s in S:
        m.box((s * 0.5, 1.023, 0), (0.998, 0.137, 0.418), "edc7a1", 0.025)


def chain(m):
    for s in S:
        m.cyl((s, 0, 0), (s, 1.565, 0), 0.046, iron)
        m.ball((s, 1.565, 0), (0.06, 0.06, 0.06), metal)
        m.cyl((s, 0, 0), (s, 0.105, 0), 0.061, dark)
        for y in [0.145, 1.483]:
            m.cyl((s, y, 0), (s, y + 0.047, 0), 0.053, brass)
    for y in [0.135, 1.501]:
        m.cyl((-1, y, 0), (1, y, 0), 0.034, metal)
    for s in S:
        for j in range(-7, 8):
            k = 0.825 + 0.209 * j
            left = max(-0.979, 0.139 - k)
            right = min(0.979, 1.501 - k)
            if left >= right:
                continue
            m.cyl(
                (s * left, k + left, 0.009 * s),
                (s * right, k + right, 0.009 * s),
                0.011,
                "7a9891",
                5,
                caps=False,
            )


def picket(m):
    for y in [0.306, 0.9]:
        m.box((0, y, -0.054), (2, 0.117, 0.072), "ebcd9e", 0.013)
    for j in range(11):
        p = np.array([0.2 * (j - 5), 0, 0.023])
        h = 1.043 + 0.144 * ((j - 5) / 5) ** 2
        w = 0.093 if j in (0, 10) else 0.078
        m.box(p + 0.5 * h * Y, (w * 2, h, 0.124), cream, 0.013)
        m.loft(
            [
                [(u, y + 0.0, v + 0.023) for u, v in rounded(dw, dd, 0.011, 1)] + np.array([p[0], 0, 0])
                for dw, dd, y in [(w, 0.062, h - 0.01), (w, 0.062, h + 0.021), (0.018, 0.015, h + 0.144)]
            ],
            milk,
        )
        if j in (0, 10):
            m.box(p + (h - 0.047) * Y, (0.201, 0.069, 0.155), "edbb76", 0.012)
        else:
            for y in [0.305, 0.91]:
                m.cyl(p + 0.06 * Z + y * Y, p + 0.072 * Z + y * Y, 0.012, brass, 6)


def stroller(m):
    b = 0 if m.low else 0.014
    n = 8 if m.low else 14
    for s in S:
        x = 0.248 * s
        for z, r in [(-0.315, 0.1), (0.319, 0.132)]:
            q = np.array([s * 0.277, r, z])
            m.cyl(q - 0.035 * X, q + 0.035 * X, r, ink, n)
            m.cyl(q + s * 0.035 * X, q + s * 0.041 * X, r * 0.72, cream, n)
            if not m.low:
                m.cyl(q + s * 0.041 * X, q + s * 0.05 * X, r * 0.419, sea, n)
                m.cyl(q + s * 0.049 * X, q + s * 0.056 * X, r * 0.158, gold, 8)
        m.beam((x, 0.11, -0.311), (x, 1.05, 0.49), 0.037, 0.037, iron, b)
        m.beam((x, 0.13, 0.321), (x, 0.61, -0.247), 0.041, 0.041, iron, b)
        m.cyl((x, 0.43, -0.044), (s * 0.304, 0.43, -0.044), 0.053, gold, n)
        m.cyl((x, 0.607, -0.219), (x, 0.607, 0.23), 0.023, teal, n)
        if not m.low:
            m.panel((s * 0.22, 0.514, -0.016), 0.407, 0.157, 0.06, 0.058, sea, X, 3, Z)
            m.cyl((x, 0.594, 0.174), (x, 0.824, 0.21), 0.02, dark)
    for z, r in [(-0.315, 0.1), (0.319, 0.132)]:
        m.cyl((-0.27, r, z), (0.27, r, z), 0.022, iron, n)
    m.panel((0, 0.257, -0.017), 0.448, 0.51, 0.097, 0.066, dark, Y, 1 if m.low else 3)
    m.box((0, 0.445, -0.026), (0.453, 0.098, 0.421), mint, b)
    m.box((0, 0.326, -0.315), (0.427, 0.049, 0.176), teal, b)
    m.beam((0, 0.467, 0.145), (0, 0.881, 0.244), 0.432, 0.082, sea, b)
    m.cyl((-0.256, 1.054, 0.498), (0.256, 1.054, 0.498), 0.034, bark, n)
    m.cyl((-0.251, 0.61, -0.213), (0.251, 0.61, -0.213), 0.031, oak, n)
    for i in range(7):
        a = -0.253 + i * 0.506 / 7

        def row(x):
            return [
                (x, 0.746 + 0.347 * sin(t), 0.041 + 0.292 * cos(t))
                for t in np.linspace(0.14, 2.64, 6 if m.low else 12)
            ]

        m.loft(
            [row(a), row(a + 0.506 / 7)],
            (teal, sea, teal, cream, teal, sea, teal)[i],
            False,
            closed=False,
        )
    m.cyl((-0.263, 0.912, -0.215), (0.263, 0.912, -0.215), 0.024, gold, n)
    if not m.low:
        for s in S:
            m.tube(row(s * 0.252), 0.018, teal, 7, X)
            m.face([(s * 0.251, 0.674, 0.15), *row(s * 0.251)[:8]], sea)


def porch(m):
    b = 0 if m.low else 0.016
    for j in range(6):
        m.box((0, 0.516, -0.31 + j * 0.117), (1.65, 0.068, 0.112), [oak, "df9356"][j % 2], b)
    for j in range(13):
        x = (j - 6) * 0.124
        top = 1.209 - 0.136 * (x / 0.8) ** 2
        m.beam((x, 0.517, 0.228), (x, top, 0.365), 0.118, 0.069, [cedar, oak, "de9056"][j % 3], b)
    for s in S:
        x = s * 0.779
        m.box((x, 0.490, -0.019), (0.093, 0.045, 0.721), bark, b)
        m.box((x, 0.673, -0.273), (0.072, 0.264, 0.075), wood, b)
        m.box((x, 0.795, -0.033), (0.152, 0.083, 0.711), oak, b)
        for z in [-0.281, 0.263]:
            m.cyl((s * 0.853, 0.51, z), (s * 0.83, 1.264, 0), 0.014, iron, 6)
            m.cyl((s * 0.804, 0.511, z), (s * 0.873, 0.511, z), 0.042, brass, 8)
        m.cyl((s * 0.83, 1.26, 0), (s * 0.83, 2.217, 0), 0.017, iron, 7)
        for y in [1.257, 2.16]:
            m.cyl((s * 0.83, y, 0), (s * 0.83, y + 0.072, 0), 0.039, gold, 8)
        if not m.low:
            m.panel((s * 0.531, 0.603, -0.004), 0.437, 0.438, 0.126, 0.099, teal, Y)
            for z in [-0.097, 0.087]:
                m.box((s * 0.531, 0.667, z), (0.418, 0.012, 0.038), cream)
    m.box((0, 0.667, 0.314), (1.664, 0.103, 0.084), wood, b)
    m.tube(
        [(x, 1.187 - 0.144 * (x / 0.8) ** 2, 0.359) for x in np.linspace(-0.837, 0.837, 12)],
        0.046,
        wood,
        8,
        Z,
    )


def gazebo(m):
    # The first bay is open toward -Z. Use an eight-sided drum with a
    # scalloped skirt and rolled copper seams up to the ventilator.
    def drum(y0, y1, r0, r1, col):
        m.cyl(Y * y0, Y * y1, r0, col, 8, r1, phase=pi / 8, smooth=False)

    drum(0, 0.196, 2.063, 2.063, wood)
    drum(0.178, 0.246, 2.105, 2.105, cedar)
    drum(0.244, 0.289, 2.043, 2.043, oak)
    for y, z, w, c in [(0.06, -2.031, 1.539, cedar), (0.151, -1.918, 1.492, oak)]:
        m.box((0, y, z), (w, 0.115, 0.371), c, 0.022)
    # Clipped deck planks follow the octagon around the stairs.
    for j in range(-10, 11):
        x0 = j * 0.179 - 0.087
        x1 = j * 0.179 + 0.087

        def depth(x):
            return min(1.882, 2.663 - abs(x))

        m.face(
            [
                (x0, 0.292, -depth(x0)),
                (x0, 0.292, depth(x0)),
                (x1, 0.292, depth(x1)),
                (x1, 0.292, -depth(x1)),
            ],
            ["e7a46b", "edb77b", "eab077"][j % 3],
        )
    for k in range(8):
        i = len(m.pts)
        x = 1.697
        p = np.array([x * np.tan(pi / 8), 0, -x])
        m.box(p + 1.516 * Y, (0.141, 2.489, 0.141), cream, 0.021)
        for y, w, h, col in [
            (0.42, 0.218, 0.291, teal),
            (0.59, 0.226, 0.071, gold),
            (2.522, 0.192, 0.081, teal),
            (2.623, 0.239, 0.122, cream),
        ]:
            m.box(p + y * Y, (w, h, w), col)
        for s in S:
            m.beam((s * 0.702, 2.228, -x), (s * 0.285, 2.65, -x), 0.097, 0.109, cream, x=Z)
        m.box((0, 2.579, -x), (1.422, 0.078, 0.082), cream, 0.008)
        for j in [-0.355, 0, 0.355]:
            m.cyl((j, 2.521, -x + 0.047), (j, 2.521, -x - 0.047), 0.054, gold, 4, smooth=False)
        if k:
            for y, w, c in [(0.443, 0.079, teal), (1.051, 0.095, teal), (1.124, 0.053, oak)]:
                m.box((0, y, -x), (1.376, w, 0.128), c)
            for j in [-0.51, -0.34, -0.178, 0.178, 0.34, 0.51]:
                m.box((j, 0.756, -x), (0.054, 0.557, 0.062), cream)
            for s in S:
                for t in S:
                    m.beam((0, 0.756 + t * 0.251, -x), (s * 0.179, 0.756, -x), 0.07, 0.044, gold, x=Z)
        m.transform(i, rot(k * pi / 4))
    for a, b, u, v, c in [
        (2.62, 2.728, 2.073, 2.079, wood),
        (2.728, 2.785, 2.291, 2.291, gold),
        (2.785, 2.879, 2.366, 2.366, teal),
        (2.879, 3.021, 2.362, 1.93, "367e77"),
        (3.021, 3.624, 1.932, 0.45, teal),
        (3.604, 3.675, 0.49, 0.49, gold),
        (3.668, 3.833, 0.378, 0.378, dark),
        (3.833, 3.875, 0.515, 0.515, sea),
        (3.875, 4.049, 0.518, 0.063, teal),
    ]:
        drum(a, b, u, v, c)
    for k in range(8):
        v = np.array([cos(k * pi / 4 + pi / 8), 0, sin(k * pi / 4 + pi / 8)])
        m.tube([v * 2.354 + 2.878 * Y, v * 1.931 + 3.023 * Y, v * 0.448 + 3.627 * Y], 0.029, sea, 6, Y)
        m.box(v * 0.358 + 3.752 * Y, (0.053, 0.164, 0.052), cream)
    m.ball(Y * 4.064, 0.093, gold, 10, 6)
    m.cyl(Y * 2.46, Y * 2.8, 0.085, dark)
    m.ball(Y * 2.498, (0.186, 0.192, 0.186), "lit")


if __name__ == "__main__":
    build(
        dict(
            garden_bed=bed,
            garden_fence_brick_wall=brick,
            garden_fence_chain_link=chain,
            garden_fence_picket=picket,
            sidewalk_planter=planter,
            stroller=stroller,
            porch_swing=porch,
            gazebo=gazebo,
        )
    )
