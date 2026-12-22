"""Build the numbered Sunday Rides market stalls and curbside kitchens.

Run python3 assets-src/build_market_vendors.py [path/to/props]. The unnumbered
peach tent and taco truck are built separately by build_market_days.py.
"""

import argparse
from itertools import pairwise
from math import cos, pi, sin
from pathlib import Path
from tempfile import TemporaryDirectory
from typing import NamedTuple

import build_market_days as market
import numpy as np
from build_market_days import (
    Model,
    X,
    Y,
    Z,
    angles,
    bark,
    butter,
    cream,
    frame,
    gold,
    green,
    ink,
    lime,
    maple,
    mint,
    olive,
    pine,
    red,
    rgb,
    rose,
    steel,
    teal,
    unit,
    wine,
    wood,
)


class Vendor(NamedTuple):
    motif: str
    paint: str
    shadow: str
    trim: str
    stripe: str


# In the order of MARKET_STALLS and TRUCK_VENDORS, beginning at index one.
STALLS = [
    Vendor("bee", "ed9326", "763937", "ffcf42", "ffb422"),
    Vendor("carrot", "489859", "195744", "c7e75c", "72c952"),
    Vendor("loaf", "4387b3", "313f6c", "ffbe66", "70b2de"),
    Vendor("pickle", "248482", "143e56", "c5dd52", "9dd949"),
    Vendor("daisy", "eb6890", "883066", "ffce61", "ff8eab"),
    Vendor("wedge", "cb482e", "7e3026", "ffca46", "f25330"),
    Vendor("berry", "9151a6", "55285d", "ff94ad", "934cab"),
]
TRUCKS = [
    Vendor("dog", "cf382c", "772631", "ffa840", "ffa51e"),
    Vendor("scoops", "f9809c", "a53c61", "ffc9b3", "55d9c7"),
    Vendor("crepe", "475c99", "292f50", "94bddc", "f48a68"),
]
berry = "ed2852"
blueberry = "5e529a"


def medallion(m, v, p, d, r):
    """Enamel signs. Work in local sign space so the food reads on both flanks."""
    a, b, d = frame(d)
    m.lathe(p, d, r * np.array([(-0.13, 1), (0.05, 1), (0.09, 0.95)]), butter, 16)
    m.face(
        [p + r * (0.10 * d + 0.885 * (a * cos(t) + b * sin(t))) for t in angles(16)],
        v.shadow,
        d,
    )

    def path(points, c, layer):
        pts = [p + r * (x * a + y * b + (0.11 + 0.014 * layer) * d) for x, y in points]
        m.face(pts, rgb(c) * np.linspace(0.91, 1.08, len(pts))[:, None], d)

    def oval(x, y, w, h, c, layer=1, tilt=0, count=10):
        u, k = np.array([cos(tilt), sin(tilt)]), np.array([-sin(tilt), cos(tilt)])
        path(
            [(x, y) + u * w * cos(t) + k * h * sin(t) for t in angles(count)], c, layer
        )

    def line(x, y, xx, yy, width, c, layer):
        u, k = unit(np.array([y - yy, xx - x])) * width
        path(
            [(x - u, y - k), (xx - u, yy - k), (xx + u, yy + k), (x + u, y + k)],
            c,
            layer,
        )

    if v.motif == "bee":
        for s in [-1, 1]:
            oval(0.18 * s, 0.32, 0.15, 0.31, cream, 1, -0.65 * s)
        oval(0, -0.135, 0.615, 0.39, "ffba16", 2, count=14)
        for x in [-0.18, 0.12]:
            oval(x, -0.135, 0.091, 0.37, bark, 3)
        oval(0.422, -0.08, 0.043, 0.067, ink, 3)
        oval(0.44, -0.217, 0.07, 0.04, rose, 3)
    elif v.motif == "carrot":
        for t in (0.1, 0.75, 1.5):
            oval(
                0.185 + 0.235 * cos(t),
                0.184 + 0.235 * sin(t),
                0.279,
                0.115,
                lime if t < 1 else green,
                1,
                t,
            )
        path(
            [
                (-0.59, -0.52),
                (0.26, -0.147),
                (0.34, 0.02),
                (0.06, 0.32),
                (-0.16, 0.26),
                (-0.58, -0.41),
            ],
            "ff842d",
            2,
        )
        for i in range(2):
            line(
                -0.29 + 0.17 * i,
                -0.024 + 0.16 * i,
                -0.16 + 0.17 * i,
                -0.149 + 0.16 * i,
                0.038,
                butter,
                3,
            )
    elif v.motif == "loaf":
        oval(0, 0, 0.76, 0.398, "f39836", 1, 0.36, 16)
        for x in [-0.29, 0, 0.29]:
            oval(x, x * 0.36 + 0.071, 0.061, 0.238, cream, 2, 0.32)
    elif v.motif == "pickle":
        oval(-0.135, 0.051, 0.369, 0.693, green, 1, -0.47, 14)
        for x, y in [(-0.38, 0.03), (-0.21, 0.305), (-0.021, 0.45), (-0.09, 0.09)]:
            oval(x, y, 0.043, 0.061, lime, 2)
        oval(0.293, -0.26, 0.38, 0.38, olive, 3)
        oval(0.293, -0.26, 0.31, 0.31, lime, 4)
        for t in angles(3):
            oval(
                0.293 + 0.137 * cos(t),
                -0.26 + 0.137 * sin(t),
                0.084,
                0.041,
                cream,
                5,
                t,
            )
    elif v.motif == "daisy":
        for t in angles(8):
            oval(0.421 * cos(t), 0.421 * sin(t), 0.301, 0.157, cream, 1, t)
        oval(0, 0, 0.272, 0.272, butter, 2)
    elif v.motif == "wedge":
        path([(-0.65, -0.38), (0.61, -0.38), (0.61, 0.15), (-0.65, 0.04)], butter, 1)
        path([(-0.65, 0.04), (0.61, 0.15), (0.26, 0.51)], cream, 2)
        for x, y, w in [
            (-0.36, -0.18, 0.116),
            (0.02, -0.09, 0.086),
            (0.35, -0.21, 0.13),
        ]:
            oval(x, y, w, w, gold, 3)
    elif v.motif == "berry":
        path(
            [
                (-0.51, 0.12),
                (-0.38, -0.276),
                (0, -0.676),
                (0.38, -0.276),
                (0.51, 0.12),
                (0.32, 0.39),
                (-0.32, 0.39),
            ],
            berry,
            1,
        )
        for s in [-1, 0, 1]:
            oval(0.194 * s, 0.388 if s else 0.497, 0.102, 0.232, lime, 2, -s * 1.31)
        for x, y in [
            (-0.24, 0.04),
            (0, 0.079),
            (0.24, 0.04),
            (-0.12, -0.204),
            (0.12, -0.204),
            (0, -0.424),
        ]:
            oval(x, y, 0.032, 0.062, cream, 3, count=6)
    elif v.motif == "dog":
        oval(0, 0, 0.681, 0.408, maple, 1, 0.26, 14)
        oval(0, 0, 0.767, 0.201, red, 2, 0.26, 14)
        pts = [
            (x, x * 0.26 + 0.088 * (-1) ** i)
            for i, x in enumerate(np.linspace(-0.5, 0.5, 7))
        ]
        for i in range(6):
            line(*pts[i], *pts[i + 1], 0.045, butter, 3)
    elif v.motif == "scoops":
        path([(-0.337, 0.067), (0, -0.746), (0.337, 0.067)], maple, 1)
        oval(-0.165, 0.177, 0.267, 0.256, mint, 2)
        oval(0.17, 0.181, 0.26, 0.256, cream, 3)
        oval(0, 0.451, 0.261, 0.243, "ff82a1", 4)
        oval(0.08, 0.686, 0.107, 0.107, berry, 5)
    elif v.motif == "crepe":
        for i in range(3):
            oval(0.295 * (i - 1), 0.348, 0.176, 0.199, [berry, cream, berry][i], 1)
        path([(0, -0.726), (-0.583, 0.292), (0.557, 0.19)], butter, 2)
        path([(0, -0.726), (-0.583, 0.292), (0.318, -0.13)], gold, 3)
        path([(0, -0.726), (-0.24, -0.318), (0.557, 0.19)], cream, 4)


# Each canopy has its own cut, from a low pointed peak to a broad pavilion.
# Panels, top half-width/depth, shoulder lift, scallop depth.
CUTS = {
    "bee": (7, 0.19, 0.19, -0.08, 0.11),
    "carrot": (5, 0.63, 0.09, 0.035, 0.042),
    "loaf": (9, 0.38, 0.46, 0.058, 0.072),
    "pickle": (7, 0.07, 0.68, 0.03, 0.014),
    "daisy": (9, 0.04, 0.04, -0.10, 0.138),
    "wedge": (5, 0.64, 0.46, 0.016, 0.103),
    "berry": (7, 0.25, 0.25, 0.11, 0.079),
}


def canopy(m, v):
    count, w, depth, lift, scallop = CUTS[v.motif]
    m.box((0, 3.164, 0), (w * 2, 0.032, depth * 2), v.stripe)
    for d in (-Z, X, Z, -X):
        a = np.cross(Y, d)

        def edge(t, s, d=d, a=a):
            radial = d + a * (2 * t - 1)
            outer = radial * 1.55
            if outer[2] < 0:
                outer[2] *= 1.558 / 1.55
            h = 3.18 - 0.77 * s + lift * sin(pi * s) - 0.05 * sin(pi * t) * s
            return radial * [w, 0, depth] * (1 - s) + outer * s + Y * h

        for i in range(count):
            c = cream if i % 2 else v.stripe
            steps = np.linspace(i / count, (i + 1) / count, 5)
            roof = np.array([[edge(t, s) for t in steps] for s in (0, 0.54, 1)])
            m.patch(roof, rgb(c) * np.array([1.08, 1, 0.92])[:, None, None], Y)
            hem = (
                roof[-1]
                - np.array([0.139 + scallop * sin(t * pi / 4) for t in range(5)])[
                    :, None
                ]
                * Y
            )
            m.patch([roof[-1], hem], c, d)
            m.patch([hem, hem - 0.035 * Y], v.shadow, d)
            m.patch([hem - 0.035 * Y, hem - 0.052 * Y], v.trim, d)
        m.rod(
            a * 1.42 + d * 1.42 + 2.28 * Y,
            -a * 1.42 + d * 1.42 + 2.28 * Y,
            0.032,
            steel,
        )
        m.rod(a * 1.42 + d * 1.42 + 2.28 * Y, 2.98 * Y, 0.03, steel)
    for x in (-1.42, 1.42):
        for z in (-1.42, 1.42):
            o = x * X + z * Z
            m.lathe(
                o,
                Y,
                [(0, 0.13), (0.065, 0.13), (0.11, 0.092), (0.27, 0.08)],
                v.shadow,
                8,
            )
            m.rod(o + 0.23 * Y, o + 2.32 * Y, 0.048, "ffdd98", 8)
            for h in [0.29, 1.23, 2.03]:
                m.lathe(o + h * Y, Y, [(-0.04, 0.063), (0.038, 0.063)], v.paint, 6)
        market.garland(m, (x, 2.18, -1.42), (x, 2.18, 1.42), 0.22, 9)
    m.block((0, 1.911, -1.34), (1.25, 0.254, 0.092), maple, 0.11, 0.015, axis=-Z)
    m.block((0, 1.92, -1.388), (1.19, 0.199, 0.056), v.shadow, 0.095, 0.01, axis=-Z)
    medallion(m, v, np.array([0, 1.904, -1.446]), -Z, 0.339)
    for s in (-1, 1):
        m.rod((s * 0.465, 1.99, -1.34), (s * 0.465, 2.3, -1.34), 0.016, bark)
        for i in range(3):
            m.leaf(
                (s * (0.35 + i * 0.065), 1.89, -1.422),
                (s * (0.416 + i * 0.065), 1.95, -1.422),
                0.019,
                v.trim,
            )
        market.garland(m, (s * 0.56, 1.965, -1.42), (s * 1.42, 2.16, -1.42), 0.11, 5)


def repaint(m, palette, min_height=0):
    """Replace exact paint hues, retaining the source model's baked gradients."""
    vs = np.asarray(m.vertices)
    colors = vs[:, 6:9].copy()
    for old, new in palette.items():
        scale = colors / rgb(old)
        match = (np.ptp(scale, axis=1) < 1e-6) & (vs[:, 1] >= min_height)
        vs[match, 6:9] = scale[match] * rgb(new)
    m.vertices = list(vs)


def counters(m, v):
    market.tablecloth(m)
    repaint(m, {red: v.paint, "fa9480": rgb(cream) * 0.45 + rgb(v.paint) * 0.55})
    canopy(m, v)
    for s in (-1, 1):
        x = s * 1.118
        m.box((x, 0.485, -0.61), (0.52, 0.89, 1.26), v.shadow)
        for j in range(5):
            m.box(
                (x, 0.138 + 0.156 * j, -0.61),
                (0.535, 0.138, 1.27),
                rgb(v.paint) * (1 if j % 2 else 0.91),
            )
        for side in (-1, 1):
            m.box((x + side * 0.232, 0.49, -1.256), (0.048, 0.82, 0.038), v.shadow)
            for h in [0.24, 0.72]:
                m.lathe(
                    (x + side * 0.232, h, -1.278),
                    -Z,
                    [(0, 0.016), (0.006, 0.016)],
                    butter,
                    5,
                )
        m.block((x, 0.936, -0.61), (0.618, 0.10, 1.35), maple)
        medallion(m, v, np.array([x, 0.515, -1.265]), -Z, 0.186)


def basket(m, p, r, h):
    m.lathe(
        p,
        Y,
        [(0, r * 0.72), (h * 0.86, r), (h, r)],
        [rgb(wood), rgb(maple), rgb(bark)],
        10,
    )
    for k in [0.19, 0.68]:
        m.lathe(
            p,
            Y,
            [
                (h * k, r * (0.732 + 0.33 * k)),
                (h * (k + 0.094), r * (0.766 + 0.33 * k)),
            ],
            wood,
            10,
            caps=False,
        )


def jars(m, v, p, count, row):
    for i in range(count):
        k = (i + row) % 3
        q = p + (i - (count - 1) / 2) * 0.179 * X
        color = {
            "bee": ["ffab15", gold, butter],
            "pickle": [olive, green, "7eb242"],
            "berry": [berry, blueberry, "c83667"],
        }[v.motif][k]
        h = {"bee": 0.218, "pickle": 0.283, "berry": 0.174}[v.motif]
        m.lathe(
            q,
            Y,
            [(0, 0.064), (0.12 * h, 0.081), (0.84 * h, 0.081), (h, 0.059)],
            [rgb(bark), rgb(color) * 0.78, rgb(color), rgb(cream)],
            6,
        )
        m.lathe(q, Y, [(0.28 * h, 0.083), (0.67 * h, 0.083)], cream, 6, caps=False)
        m.face(
            [
                q + [0.029 * cos(t), 0.475 * h + 0.029 * sin(t), -0.081]
                for t in angles(6)
            ],
            color,
            -Z,
        )
        if v.motif == "berry":
            for j, t in enumerate(angles(8)):
                a, b = (X * cos(k) + Z * sin(k) for k in [t, t + pi / 4])
                m.face(
                    [
                        q + h * Y + 0.075 * a,
                        q + h * Y + 0.075 * b,
                        q + Y * (h - 0.043) + 0.106 * (a + b) / 2,
                    ],
                    cream if j % 2 else berry,
                    a + b,
                )
        lid = [butter, gold, maple][k] if v.motif == "bee" else v.paint
        m.lathe(q, Y, [(h - 0.005, 0.074), (h + 0.031, 0.073)], lid, 6)


def preserves(m, v, p, side):
    if not side:
        # Three stepped rows with alternating flavours.
        for i in range(3):
            q = p + (i - 1) * 0.241 * Z
            if i:
                m.box(q + 0.071 * i * Y, (0.742, 0.142 * i, 0.235), wood)
            jars(m, v, q + 0.142 * i * Y, 3, i)
        return
    for i in range(2):
        q = p + (0.442 + i * 0.265) * Z
        if i:
            m.box(q + 0.08 * Y, (0.54, 0.16, 0.245), wood)
        jars(m, v, q + i * 0.16 * Y, 3, i)
    if v.motif == "bee":
        # Domed skeps with straw coils, a dark entrance and a honey dipper.
        for j, radius in enumerate([0.198, 0.21, 0.2, 0.18, 0.15, 0.107, 0.063]):
            m.lathe(
                p + Y * (0.024 + j * 0.057),
                Y,
                [(-0.024, radius * 0.93), (0, radius), (0.034, radius * 0.91)],
                [rgb(wood), rgb(butter), rgb(maple)],
                10,
            )
        m.lathe(p + [0, 0.099, -0.195], -Z, [(0, 0.052), (0.016, 0.046)], bark, 8)
        q = p + 0.08 * Y + 0.14 * Z
        d = unit(0.44 * side * X + Y)
        m.rod(q, q + 0.42 * d, 0.022, maple)
        for i in range(4):
            m.lathe(
                q + (0.414 + i * 0.033) * d, d, [(0, 0.065), (0.026, 0.064)], gold, 7
            )
    elif v.motif == "pickle":
        basket(m, p, 0.207, 0.228)
        for i, t in enumerate(angles(7)):
            a = X * cos(t) + Z * sin(t)
            q = p + 0.127 * a + (0.289 + 0.034 * cos(3 * t)) * Y
            d = unit(Y + 0.415 * a)
            m.fruit(q, (0.063, 0.205, 0.063), [green, olive, lime][i % 3], 6, d)
            for j in range(2):
                m.lathe(
                    q + 0.058 * a + 0.065 * j * Y,
                    a,
                    [(0, 0.013), (0.008, 0.009)],
                    lime,
                    4,
                )
        m.fruit(p + 0.33 * Y, (0.072, 0.193, 0.072), green, 6)
    else:
        basket(m, p, 0.211, 0.142)
        for i, t in enumerate(angles(9)):
            a = X * cos(t) + Z * sin(t)
            q = p + (0.156 if i % 2 else 0.109) * a + (0.177 if i % 2 else 0.23) * Y
            m.fruit(q, (0.075, 0.086, 0.075), berry if side == 1 else blueberry, 6)
            for s in [-1, 1]:
                m.leaf(q + 0.069 * Y, q + 0.125 * Y + 0.064 * X * s, 0.03, lime)
        m.fruit(p + 0.274 * Y, 0.083, red if side == 1 else blueberry, 6)


def produce(m, p, kind):
    if kind == 0:
        m.fruit(p, (0.136, 0.161, 0.135), lime, 7)
        for i, t in enumerate(angles(9)):
            a = X * cos(t) + Z * sin(t)
            m.leaf(
                p - 0.093 * Y,
                p + 0.142 * Y + a * 0.153,
                0.115,
                green if i % 2 else "8fcb46",
                a,
            )
    else:
        d = unit(Y + 0.32 * kind * X)
        if kind == 1:
            m.lathe(
                p, d, [(-0.123, 0.018), (0.099, 0.085), (0.143, 0.052)], "ff8227", 7
            )
        else:
            m.fruit(p, (0.098, 0.116, 0.098), "ed3353", 6)
        for t in angles(5):
            a = X * cos(t) + Z * sin(t)
            m.leaf(
                p + 0.089 * d,
                p + (0.31 + 0.048 * cos(3 * t)) * d + 0.13 * a,
                0.057,
                lime if t < pi else green,
                a,
            )


def bread(m, p, baguette, tilt):
    d = unit(Y + tilt) if baguette else unit(X + 0.18 * tilt * Z)
    r, length = (0.083, 0.354) if baguette else (0.141, 0.17)
    m.fruit(p, (r, length, r), "f39b47" if d[0] + d[2] > 0 else "d67628", 8, d)
    a = unit(np.cross(d, X)) if baguette else unit(np.cross(d, -Y - Z))
    for i in [-1, 0, 1]:
        # The slashes sit just above the crust, tilted across the loaf.
        u = np.cross(a, d) * r * 0.61 + d * 0.035
        q = p + i * length * 0.344 * d + r * (0.965 - 0.058 * abs(i)) * a
        m.leaf(q - u, q + u, 0.017, cream, a)


def harvest(m, p, side, bakery):
    if side:
        basket(m, p, 0.231, 0.253)
        for i, t in enumerate(angles(5 if bakery else 6)):
            a = X * cos(t) + Z * sin(t)
            if bakery:
                bread(
                    m, p + a * 0.143 + Y * (0.411 + 0.045 * cos(2 * t)), True, 0.31 * a
                )
            else:
                produce(m, p + a * 0.151 + 0.293 * Y, side)
        p = p + 0.66 * Z
        basket(m, p, 0.253, 0.152)
        for i in (-1, 1):
            q = p + i * 0.114 * Z + 0.212 * Y
            if bakery:
                bread(m, q, False, i)
            else:
                produce(m, q, 0)
    else:
        market.crate(m, p)
        for j in range(2):
            for i in range(2 if bakery else 3):
                q = (
                    p
                    + (0.353 * (i - 0.5) if bakery else 0.222 * (i - 1)) * X
                    + (j - 0.5) * 0.256 * Z
                    + Y * (0.301 + 0.063 * j)
                )
                if bakery:
                    bread(m, q, False, (-1) ** (i + j))
                else:
                    produce(m, q, 0 if p[0] == 0 else int(np.sign(p[0])))


def flowers(m, p, n, h, palette, hanging=False):
    m.lathe(
        p,
        Y,
        [(0, 0.118), (0.235, 0.173), (0.258, 0.187)],
        [rgb(teal), rgb(mint), rgb(cream)],
        9,
    )
    m.lathe(p, Y, [(0.197, 0.171), (0.227, 0.177)], butter, 9, caps=False)
    for i, t in enumerate(angles(n)):
        a = X * cos(t) + Z * sin(t)
        q = p + Y * (h + 0.086 * sin(2 * t)) + a * 0.182
        d = unit(a + (0.079 if hanging else 0.48) * Y)
        m.rod(p + 0.243 * Y, q, 0.01, olive, 4)
        m.leaf(
            p + 0.238 * Y, p + a * 0.261 + 0.394 * Y, 0.075, green if i % 2 else lime, d
        )
        b, c, _ = frame(d)
        for theta in angles(7):
            u = b * cos(theta) + c * sin(theta)
            m.leaf(q, q + u * 0.124, 0.057, palette[i % len(palette)], d)
        m.lathe(q, d, [(0, 0.053), (0.031, 0.044)], butter if i % 2 else bark, 7)
    if hanging:
        for s in [-1, 1]:
            m.rod(
                p + 0.16 * s * Z + 0.232 * Y, p + 0.836 * Y + 0.184 * Z, 0.009, maple, 4
            )


def cheese(m, p, side):
    def wheel(q, r, h, color):
        m.lathe(
            q,
            Y,
            [(0, 0.91 * r), (0.02, r), (h - 0.02, r), (h, 0.91 * r)],
            [rgb(bark), rgb(color) * 0.82, rgb(color), rgb(butter)],
            12,
        )
        m.lathe(
            q, Y, [(h * 0.39, r + 0.002), (h * 0.59, r + 0.002)], cream, 12, caps=False
        )

    def wedge(q):
        pts = [
            q + u * X + w * Z
            for u, w in [(-0.171, -0.08), (0.171, -0.08), (0.124, 0.097)]
        ]
        m.face(pts, gold, -Y)
        m.face(pts + 0.16 * Y, butter, Y)
        for i, (a, b) in enumerate(zip(pts, pts[1:] + pts[:1])):
            m.face(
                [a, b, b + 0.16 * Y, a + 0.16 * Y],
                red if i == 1 else "ffb324",
                np.cross(Y, b - a),
            )
        for u, y, r in [
            (-0.093, 0.064, 0.024),
            (0.002, 0.104, 0.031),
            (0.103, 0.055, 0.032),
        ]:
            m.lathe(q + [u, y, -0.08], -Z, [(0, r), (0.005, r)], wood, 6)
        for u, w in [(-0.021, -0.042), (0.107, 0.022)]:
            m.lathe(q + [u, 0.16, w], Y, [(0, 0.025), (0.005, 0.025)], gold, 6)

    if side:
        for i in range(2):
            wheel(p + 0.154 * i * Y, 0.23 - i * 0.027, 0.154, red if i == 0 else gold)
        wedge(p + 0.308 * Y)
        wheel(p + 0.691 * Z, 0.245, 0.21, butter)
        wheel(p + 0.691 * Z + 0.21 * Y, 0.183, 0.185, red)
    else:
        wheel(p + 0.083 * Z, 0.311, 0.192, red if p[0] == 0 else gold)
        wheel(p + 0.083 * Z + 0.192 * Y, 0.206, 0.151, butter)
        for i in [-1, 1]:
            wedge(p + 0.185 * i * X - 0.301 * Z)


def stall(m, v):
    counters(m, v)
    for side in [-1, 1]:
        p = np.array([side * 1.118, 0.986, -1.008])
        display(m, v, p, side)
        if v.motif == "daisy":
            flowers(m, p + 0.753 * Z, 6, 0.61, [rose, cream, butter])
            flowers(
                m, np.array([side * 1.135, 1.444, 1.236]), 5, 0.356, [berry, rose], True
            )
    for x in [-0.80, 0, 0.80]:
        display(m, v, np.array([x, 0.902, 0.851]), 0)


def display(m, v, p, side):
    if v.motif in ("bee", "pickle", "berry"):
        preserves(m, v, p, side)
    elif v.motif in ("carrot", "loaf"):
        harvest(m, p, side, v.motif == "loaf")
    elif v.motif == "wedge":
        cheese(m, p, side)
    elif v.motif == "daisy":
        flowers(
            m, p, 8, 0.54 if side else 0.62, [berry, cream, "ef79a9", butter, blueberry]
        )


class Kitchen(Model):
    """Reserve triangles for the roof model and window display."""

    def __init__(self):
        super().__init__()
        self.signs = []

    def badge(self, p, axis, r):
        self.signs.append((p, axis, r))

    def lathe(self, origin, axis, profile, c, n=10, **kw):
        super().lathe(origin, axis, profile, c, 16 if n == 16 else max(4, n - 2), **kw)

    def block(self, p, size, c, r=0.05, bevel=0.018, n=2, axis=Y):
        super().block(p, size, c, r, bevel, max(1, n - 1), axis)


def hotdog(m, p, k):
    for s in [-1, 1]:
        m.fruit(
            p + k * (0.072 * Y + 0.082 * s * X),
            k * np.array([0.086, 0.251, 0.091]),
            maple,
            8,
            Z,
        )
    m.lathe(
        p + k * 0.136 * Y,
        Z,
        k
        * np.array(
            [
                (-0.312, 0.034),
                (-0.289, 0.073),
                (-0.252, 0.082),
                (0.252, 0.082),
                (0.289, 0.073),
                (0.312, 0.034),
            ]
        ),
        red,
        10,
    )
    # Curl mustard down the window side of the dog so riders can see it.
    pts = []
    for i, z in enumerate(np.linspace(-0.227, 0.227, 17)):
        t = 0.72 + 0.58 * cos(i * pi / 2)
        pts.append(p + k * (0.136 * Y + 0.082 * (X * sin(t) + Y * cos(t)) + z * Z))
    for a, b in pairwise(pts):
        m.rod(a, b, k * 0.016, butter, 5)
    for a in pts[::2]:
        m.fruit(a, k * 0.016, butter, 4)


def sundae(m, p, k):
    m.lathe(p, Y, np.array([(0, 0.022), (0.22, 0.101), (0.244, 0.102)]) * k, maple, 9)
    m.lathe(p, Y, np.array([(0.211, 0.106), (0.25, 0.106)]) * k, gold, 9)
    for i, flavor in enumerate([mint, cream, "ff84a4"]):
        q = p + k * ((0.256 + 0.098 * (i == 2)) * Y + [-0.081, 0.081, 0][i] * Z)
        m.fruit(q, 0.116 * k, flavor, 7)
    m.fruit(p + k * (0.462 * Y + 0.028 * Z), 0.038 * k, berry, 6)
    m.rod(
        p + k * (0.47 * Y + 0.028 * Z),
        p + k * (0.524 * Y + 0.073 * Z),
        0.008 * k,
        olive,
        4,
    )


def crepe(m, p, k):
    q = p + 0.403 * k * Y
    for s in [-1, 1]:
        tip = p + 0.033 * s * k * X
        a = q + k * (0.056 * s * X - 0.21 * Z)
        b = q + k * (0.056 * s * X + 0.21 * Z)
        c = q + k * (0.056 * s * X + 0.026 * Y)
        m.face([tip, a, c, b], butter, X * s)
        m.face(
            [
                tip + 0.003 * s * X,
                a + 0.004 * s * X,
                q + k * (0.057 * s * X - 0.126 * Y + 0.143 * Z),
            ],
            gold,
            X * s,
        )
        m.face(
            [
                tip + 0.005 * s * X,
                b + 0.007 * s * X,
                q + k * (0.069 * s * X - 0.184 * Y - 0.112 * Z),
            ],
            cream,
            X * s,
        )
        m.face(
            [
                p - 0.033 * k * X,
                p + 0.033 * k * X,
                q + k * (0.056 * X + s * 0.21 * Z),
                q + k * (-0.056 * X + s * 0.21 * Z),
            ],
            maple,
            Z * s,
        )
    for i, color in enumerate([berry, cream, blueberry, cream, berry]):
        m.fruit(
            q + k * (0.074 * (i - 2) * Z + (0.027 * (i % 2) + 0.018) * Y),
            0.069 * k,
            color,
            6,
        )


def kitchen(m, v):
    body = Kitchen()
    market.truck(body)
    repaint(
        body,
        {
            teal: v.paint,
            pine: v.shadow,
            mint: v.trim,
            "7ad9b0": v.trim,
            wine: v.shadow,
            rose: v.paint,
        },
    )
    # Keep the red tail lights and ketchup bottles independent of the awning.
    repaint(body, {red: v.stripe}, min_height=1.8)
    m.vertices = body.vertices
    m.tris = body.tris
    for sign in body.signs:
        medallion(m, v, *sign)
    medallion(m, v, np.array([1.112, 2.014, 2.513]), X, 0.401)
    # Oversized diner roof sculpture, echoed by a sample on the oak counter.
    item = {"dog": hotdog, "scoops": sundae, "crepe": crepe}[v.motif]
    k = {"dog": 2.43, "scoops": 1.29, "crepe": 1.34}[v.motif]
    roof = np.array([0, 2.495, -2.087])
    m.block(
        roof + 0.034 * Y,
        (0.816, 0.073, 1.486 if item == hotdog else 0.76),
        v.paint,
        0.16,
    )
    item(m, roof + 0.066 * Y, k)
    counter = np.array([1.468, 1.396, 1.013])
    m.lathe(
        counter,
        Y,
        [(0, 0.16), (0.043, 0.237 if item == hotdog else 0.179)],
        v.paint,
        10,
    )
    if item != hotdog:
        m.lathe(counter, Y, [(0.041, 0.072), (0.169, 0.082)], v.trim, 9)
    item(m, counter + 0.042 * Y, 0.74 if item == hotdog else 0.94)


def build(directory, base, vendors, create):
    # The shared exporter keys bounds, anchors and collisions by base model.
    # Stage each export privately and move only the numbered asset into place.
    with TemporaryDirectory(dir=directory) as scratch:
        for i, vendor in enumerate(vendors, 1):
            dest = directory / f"{base}_{i}.glb"
            print(dest.name, vendor.motif, end=" ")
            market.export(
                Path(scratch), base, lambda m, vendor=vendor: create(m, vendor)
            )
            src = Path(scratch) / f"{base}.glb"
            if not dest.exists() or dest.read_bytes() != src.read_bytes():
                src.replace(dest)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "directory",
        type=Path,
        nargs="?",
        default=Path(__file__).resolve().parents[1] / "game/assets/v2/props",
    )
    args = parser.parse_args()
    build(args.directory, "market_tent", STALLS, stall)
    build(args.directory, "food_truck", TRUCKS, kitchen)
