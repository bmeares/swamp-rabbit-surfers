"""Ella Mae Logan play set. Match deck, treads and chute in the yard kit."""

from math import cos, pi, sin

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
    frame,
    gold,
    honey,
    ink,
    iron,
    milk,
    mint,
    oak,
    peach,
    red,
    rose,
    rot,
    sea,
    teal,
    wood,
)


def tower(m):
    m.box((0, 1.32, 0), (2.28, 0.15, 2.28), bark, 0.035)
    for i in range(9):
        m.box(((i - 4) * 0.25, 1.41, 0), (0.247, 0.08, 2.25), [cedar, oak, "df9558"][i % 3])
    for x in S:
        for z in S:
            p = np.array([1.04 * x, 0, 1.04 * z])
            m.lathe(p, [(0, 0.135), (0.15, 0.135), (0.2, 0.096), (2.81, 0.096), (2.9, 0.13)], teal, 10)
            for y in [0.17, 1.46, 2.69]:
                m.cyl(p + y * Y, p + (y + 0.082) * Y, 0.113, gold, 12)
    for k in range(4):
        # Splayed roof panels meet a separately rolled painted eave.
        i = len(m.pts)
        for j in range(7):
            a = -1 + j * 2 / 7
            b = a + 2 / 7
            rows = []
            for w, y in [(1.43, 2.83), (1.39, 2.91), (0.92, 3.065), (0.15, 3.54)]:
                rows.append([(w * u, y, -w) for u in (a, b)])
            m.loft(rows, [red, "e96b50", red, "f48156"][j % 4], False, closed=False)
        m.beam((-1.414, 2.87, -1.414), (-0.12, 3.54, -0.12), 0.056, 0.056, peach)
        m.box((0, 2.827, -1.387), (2.84, 0.13, 0.13), red, 0.033)
        m.box((0, 2.76, -1.36), (2.75, 0.048, 0.07), gold)
        m.box((0, 2.76, -1.04), (2.22, 0.14, 0.15), wood)
        for s in S:
            m.beam((s * 0.99, 2.39, -1.04), (s * 0.64, 2.74, -1.04), 0.095, 0.105, cedar)
        segments = [(-0.76, 0.42), (0.76, 0.42)] if k in (0, 3) else [(0, 1.98)]
        for x, w in segments:
            m.panel((x, 1.835, -1.04), w, 0.78, 0.098, 0.098, sea)
            m.box((x, 2.208, -1.04), (w + 0.035, 0.099, 0.135), mint, 0.024)
            if w > 1:
                for u in [-0.7, -0.42, 0, 0.42, 0.7]:
                    m.cyl((u, 1.86, -1.08), (u, 1.86, -1.105), 0.126 if u else 0.206, gold, 10)
                    m.cyl((u, 1.86, -1.10), (u, 1.86, -1.113), 0.082 if u else 0.165, dark, 10)
                m.ball((0, 1.83, -1.116), (0.085, 0.071, 0.012), cream, 10, 5)
                for s in S:
                    m.ball((s * 0.043, 1.92, -1.116), (0.029, 0.072, 0.012), cream, 8, 4)
        m.transform(i, rot(k * pi / 2))
    m.cyl((0, 3.48, 0), (0, 3.585, 0), 0.233, teal, 12, 0.127)
    m.ball((0, 3.61, 0), (0.113, 0.116, 0.113), gold)
    for j in range(7):
        y = 0.2 * (j + 1)
        z = -2.92 + 0.28 * j
        m.box((0, y - 0.122, z), (1, 0.2, 0.265), wood)
        m.box((0, y - 0.04, z), (1.08, 0.081, 0.297), oak)
    for s in S:
        x = s * 0.566
        m.beam((x, 0.08, -3), (x, 1.365, -1.06), 0.105, 0.19, teal, 0.02)
        for u in [0, 0.5, 1]:
            p = np.array([x, 0.125 + 1.23 * u, -2.92 + 1.88 * u])
            m.cyl(p, p + 0.794 * Y, 0.052, teal)
        m.tube(
            [
                (x, 0.81, -2.97),
                (x, 0.93, -2.97),
                (x, 0.98, -2.91),
                (x, 2.19, -1.11),
                (x, 2.21, -1),
                (x, 2.21, -0.79),
            ],
            0.061,
            gold,
        )
    m.beam((-2.37, 0.03, 0), (-1.04, 1.36, 0), 1.85, 0.135, sea, 0.035, Z)
    for j in range(5):
        for s in S:
            p = np.array([-2.29 + j * 0.258, 0.26 + j * 0.258, s * 0.4 + 0.17 * sin(4 * j + s)])
            m.ball(p, (0.124, 0.074, 0.105), [gold, red, mint, peach][(j + (s + 1)) % 4], 7, 4)
    path = [(1.075 + 3.325 * t, 0.30 + 1.14 * (1 - t) ** 1.8) for t in np.linspace(0, 1, 14)]
    prof = [
        (-0.4, 0.16),
        (-0.39, 0.21),
        (-0.33, 0.22),
        (-0.30, 0.17),
        (-0.288, 0.065),
        (-0.243, 0),
        (0.243, 0),
        (0.288, 0.065),
        (0.30, 0.17),
        (0.33, 0.22),
        (0.39, 0.21),
        (0.4, 0.16),
        (0.39, -0.03),
        (0.33, -0.084),
        (-0.33, -0.084),
        (-0.39, -0.03),
    ]
    m.loft([[(x, y + dy, z) for z, dy in prof] for x, y in path], gold, caps=False)
    for s in S:
        m.tube([(x, y + 0.2, s * 0.359) for x, y in path], 0.052, peach, 7, Z)
    m.box((4.359, 0.312, 0), (0.092, 0.189, 0.77), gold, 0.032)
    for s in S:
        m.box((4.375, 0.42, s * 0.35), (0.05, 0.186, 0.091), gold, 0.016)
    m.box((4.06, 0.131, 0), (0.28, 0.255, 0.56), teal, 0.057)


def swings(m, park=False):
    h, w, d = (2.76, 2.0, 1.28) if park else (2.45, 2.155, 0.763)
    post, bar = (sea, cedar) if park else (teal, gold)
    m.cyl((-w - 0.107, h, 0), (w + 0.107, h, 0), 0.11, bar, 16)
    for s in S:
        x = w * s
        for f in S:
            a = np.array([x, 0, f * d])
            b = np.array([x, h, 0])
            m.cyl(a + (b - a) * 0.021, b, 0.087, post, 12)
            m.lathe(a, [(0, 0.137), (0.07, 0.137), (0.16, 0.114)], dark, 12)
            m.cyl(a + (b - a) * 0.032, a + (b - a) * 0.09, 0.105, dark)
            m.cyl(a + (b - a) * 0.087, a + (b - a) * 0.112, 0.111, gold)
        m.cyl((x, h * 0.46, -d * 0.54), (x, h * 0.46, d * 0.54), 0.057, post)
        m.cyl((x - 0.107, h, 0), (x + 0.107, h, 0), 0.149, red if not park else dark, 16)
        m.ball((x + s * 0.109, h, 0), (0.045, 0.104, 0.104), gold)
    for j, x in enumerate([-0.8, 0.8] if park else [-1.3, 0, 1.3]):
        bucket = not park and j == 2
        w = 0.31 if park else 0.245
        for s in S:
            p = np.array([x + s * (w + 0.064), h, 0])
            m.cyl(p - X * 0.067, p + X * 0.067, 0.131, dark)
            m.cyl(p - X * 0.029, p + X * 0.029, 0.14, gold)
            a = np.array([x + s * w, 0.695 if bucket else 0.6, 0])
            m.cyl(p, a, 0.021, brass, 8)
            for u in (0, 0.915):
                b = a + (p - a) * u
                m.cyl(b, b + 0.142 * Y, 0.039, dark, 9)
            m.ball(a, 0.051, gold, 8, 4)
        if bucket:
            for y, dy, c in [(0.549, 0.10, red), (0.78, 0.106, peach)]:
                m.panel((x, y, 0), 0.533, 0.426, dy, 0.115, c, Y)
            for z in [-0.146, 0.146]:
                m.box((x, 0.675, z), (0.414 if z > 0 else 0.085, 0.19, 0.08), red, 0.025)
            for s in S:
                m.box((x + s * 0.21, 0.68, 0), (0.076, 0.247, 0.24), red, 0.023)
        else:
            m.loft(
                [
                    [
                        (x + w * u, (0.488 if park else 0.51) + 0.089 * u**4 + v, z)
                        for z, v in [
                            (-0.132, 0.026),
                            (-0.11, 0.047),
                            (0.11, 0.047),
                            (0.132, 0.026),
                            (0.132, -0.028),
                            (-0.132, -0.028),
                        ]
                    ]
                    for u in np.linspace(-1, 1, 11)
                ],
                (red, teal)[j],
            )


def bunny(m):
    m.panel((0, 0.034, 0), 0.55, 0.415, 0.068, 0.072, dark, Y)
    for x in S:
        for z in S:
            m.cyl((x * 0.206, 0.064, z * 0.134), (x * 0.206, 0.096, z * 0.134), 0.023, brass, 6)
    m.tube(
        [
            (0.091 * cos(t), 0.073 + 0.411 * t / (8 * pi), 0.091 * sin(t))
            for t in np.linspace(0, 8 * pi, 61)
        ],
        0.025,
        iron,
        8,
        Y,
    )
    m.cyl((0, 0.447, 0), (0, 0.51, 0), 0.137, dark)
    m.ball((0, 0.722, 0), (0.212, 0.237, 0.379), honey, 20, 11)
    m.ball((0, 0.786, -0.203), (0.175, 0.197, 0.163), honey)
    m.ball((0, 0.98, -0.295), (0.204, 0.194, 0.211), oak, 20, 12)
    m.ball((0, 0.826, 0.373), 0.098, milk)
    m.ball((0, 0.909, 0.106), (0.179, 0.069, 0.21), teal)
    m.ball((0, 0.942, 0.112), (0.161, 0.046, 0.188), mint)
    m.cyl((-0.29, 0.93, -0.144), (0.29, 0.93, -0.144), 0.023, iron)
    m.cyl((-0.3, 0.54, -0.087), (0.3, 0.54, -0.087), 0.022, iron)
    for s in S:
        m.ball((s * 0.259, 0.93, -0.144), (0.068, 0.038, 0.038), red, 10, 6)
        m.panel((s * 0.249, 0.543, -0.087), 0.132, 0.178, 0.051, 0.035, teal, Y)
        R = frame([0.31 * s, 1, 0.19])
        m.ball((s * 0.096, 1.216, -0.263), (0.064, 0.056, 0.209), oak, 12, 7, R)
        m.ball((s * 0.096, 1.233, -0.301), (0.041, 0.029, 0.15), rose, 10, 6, R)
        m.ball((s * 0.11, 1.012, -0.461), (0.031, 0.04, 0.024), ink, 10, 6)
        m.ball((s * 0.109, 1.027, -0.483), 0.009, milk, 7, 4)
        m.ball((s * 0.137, 0.957, -0.44), (0.043, 0.022, 0.024), peach, 8, 5)
        m.ball((s * 0.041, 0.936, -0.47), (0.068, 0.05, 0.05), cream)
    m.ball((0, 0.974, -0.516), (0.03, 0.019, 0.018), bark)
    m.ball((0, 0.805, -0.253), (0.194, 0.068, 0.189), red)
    m.ball((0, 0.782, -0.433), 0.043, gold)


def sail(m):
    pts = np.array([[-3, 4.2, 2], [3.2, 3.4, 1.5], [0.2, 3.8, -3.2]])
    for x, h, z in pts:
        m.lathe(
            (x, 0, z), [(-0.3, 0.143), (0.16, 0.143), (0.24, 0.114), (h - 0.09, 0.09), (h, 0.106)], teal
        )
        for y in [0.17, h - 0.39, h - 0.13]:
            m.cyl((x, y, z), (x, y + 0.09, z), 0.126, gold)
        m.ball((x, h, z), (0.108, 0.104, 0.108), peach)
    n = 16

    def spot(i, j):
        u = i / n
        v = j / n
        w = 1 - u - v
        p = u * pts[0] + v * pts[1] + w * pts[2]
        return p * (0.965 - 0.40 * (u * v + w * u + v * w)) + Y * (
            -0.16 + 1.16 * (u * v + w * u + v * w) - 5 * u * v * w
        )

    for i in range(n):
        for j in range(n - i):
            a, b, c = spot(i, j), spot(i + 1, j), spot(i, j + 1)
            color = [teal, sea, "49aea3", mint, cream, gold, "ef8756", red][i // 2]
            m.face([a, b, c], color)
            if i + j < n - 1:
                m.face([c, b, spot(i + 1, j + 1)], color)
    for j, edge in enumerate([lambda i: spot(i, 0), lambda i: spot(n - i, i), lambda i: spot(0, n - i)]):
        m.tube([edge(i) for i in range(n + 1)], 0.036, cream, 7, Y)
        m.cyl(edge(0), pts[[2, 0, 1][j]] - 0.316 * Y, 0.035, brass)
        m.ball(edge(0), 0.073, gold, 8, 5)


if __name__ == "__main__":
    build(
        dict(
            playground_slide_tower=tower,
            playground_swing_set=swings,
            playground_spring_rider=bunny,
            playground_shade_sail=sail,
            park_swing_set=lambda m: swings(m, True),
        )
    )
