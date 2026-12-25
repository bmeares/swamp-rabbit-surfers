"""Ambient fleet. One skinned surface per car, also used in bind pose by
parked traffic. Keep every pigment in its original paint-mask atlas cell."""

from math import cos, pi, sin, tau

import numpy as np
from export import build
from mesh import S, X, Y, Z, rounded, unit

SPECS = {
    # half-width, length/2, belt, roof, cabin corners, tire radius and axles
    "sedan": (0.91, 2.325, 0.88, 1.46, -1.28, -0.54, 0.66, 1.49, 0.32, -1.36, 1.36),
    "small_suv": (0.93, 2.175, 1.0, 1.72, -1.26, -0.65, 1.47, 1.98, 0.36, -1.25, 1.27),
    "pickup": (0.99, 2.64, 1.13, 1.80, -1.43, -0.88, 0.42, 0.65, 0.39, -1.60, 1.56),
    "delivery_van": (0.97, 2.5, 1.13, 2.35, -1.86, -1.25, 2.18, 2.35, 0.36, -1.54, 1.46),
}


def badge(m, points, c, uv):
    # A centre fan interpolates the texture inside the bevel.
    p = np.array(points)
    n = unit(np.cross(p[1] - p[0], p[-1] - p[0]))
    m.add(
        [*p, p.mean(0)],
        n,
        [(len(p), i, (i + 1) % len(p)) for i in range(len(p))],
        c,
        [*uv, np.mean(uv, 0)],
    )


def fleet(m, kind):
    w, l, b, h, a, f, r, z, R, front, back = SPECS[kind]
    sedan, suv, truck, van = [kind == name for name in SPECS]
    low = m.low
    n = 2 if low else 4
    frontlamp = [0.588, 0.632, 0.692, 0.672][list(SPECS).index(kind)]

    def shell(levels, c, cap=True):
        rows = []
        for y, width, lo, hi, rad in levels:
            rows.append([(x, y, (hi + lo) / 2 - v) for x, v in rounded(width, (hi - lo) / 2, rad, n)])
        m.loft(rows, c, False)
        if cap:
            m.face(rows[-1], c)

    # Narrow inner chassis, with an arched lower edge on both side panels.
    sill = R - 0.071
    m.box((0, (sill + b) / 2, 0), ((w - 0.217) * 2, b - sill, 2 * l - 0.27), "well")
    top = b - 0.066
    for s in S:
        path = [(-l + 0.178, sill)]
        for t in [front, back]:
            d = R + 0.046
            arch = [(t - d * cos(u), R + d * sin(u)) for u in np.linspace(0, pi, 7 if low else 15)]
            path += [(t - d - 0.006, sill), *arch, (t + d + 0.006, sill)]
            if not low:
                m.tube(
                    [(s * (w + 0.005), y, q) for q, y in arch],
                    0.023 if sedan else 0.035,
                    "chrome" if sedan else "seal",
                    6,
                    X,
                )
            # Return into wheel well.
            m.loft(
                [[(s * (w - 0.212), y, q) for q, y in arch], [(s * w, y, q) for q, y in arch]],
                "well",
                False,
                closed=False,
            )
        path.append((l - 0.178, sill))
        if s > 0:
            path = path[::-1]
        rows = [[(s * w, y, t) for t, y in path], [(s * w, top, t) for t, y in path]]
        uv = [[(0.1, 0.85 - 0.59 * (y - sill) / (b - sill)) for x, y, q in row] for row in rows]
        m.loft(rows, "paint", False, closed=False, uv=uv)
        for side in S:
            # Round the front and rear aprons into the quarters.
            arc = [
                (s * (w - 0.178 + 0.178 * cos(u)), side * (l - 0.178 + 0.178 * sin(u)))
                for u in np.linspace(0, pi / 2, n + 1)
            ]
            arc.append((0, side * l))
            if s * side > 0:
                arc.reverse()
            m.loft([[(x, y, q) for x, q in arc] for y in (sill, top)], "paint", False, closed=False)
        m.box(
            (s * w, sill + 0.048, (front + back) / 2),
            (0.054, 0.092, back - front - 2 * R - 0.107),
            "seal" if not sedan else "chrome",
            0 if low else 0.018,
        )
    shell(
        [
            (top - 0.005, w, -l, l, 0.178),
            (b - 0.012, w - 0.012, -l + 0.01, l - 0.01, 0.19),
            (b + 0.025, w - 0.069, -l + 0.069, l - 0.069, 0.175),
        ],
        "paint",
    )
    # Greenhouse, rain gutter and crowned roof.
    wb = w - 0.07
    wt = w - 0.17
    H = h - 0.098
    B = b + 0.019
    shell([(B - 0.005, wb, a, z, 0.125), (H, wt, f, r, 0.125)], "paint")
    shell(
        [
            (H - 0.011, wt + 0.026, f - 0.043, r + 0.043, 0.175),
            (h - 0.037, wt + 0.024, f - 0.033, r + 0.033, 0.172),
            (h, wt - 0.04, f + 0.04, r - 0.04, 0.161),
        ],
        "paint" if sedan else "ivory",
    )

    def window(mapper, c="glass", reverse=False):
        for seal in [False] if low else [True, False]:
            ring = rounded(0.5, 0.5, 0.112, 1 if low else 4)
            if reverse:
                ring = ring[::-1]
            uv = [(x + 0.5, 0.5 - y) for x, y in ring]
            scale = 0.995 if seal else 0.94
            pos = [mapper(0.5 + u * scale, 0.5 + v * scale, 0.006 if seal else 0.013) for u, v in ring]
            badge(m, pos, "seal" if seal else c, uv)

    def pane(u, v, d, tail):
        v = 0.075 + 0.866 * v
        t = z + (r - z) * v + d if tail else a + (f - a) * v - d
        return ((2 * u - 1) * (wb + (wt - wb) * v - 0.104), B + (H - B) * v, t)

    window(lambda u, v, d: pane(u, v, d, False), reverse=True)
    if not van:
        window(lambda u, v, d: pane(u, v, d, True))
    for s in S:
        div = 0.139 if sedan else 0.116

        def flank(u, v, d):
            v = 0.066 + v * 0.879
            lo = a + (f - a) * v + 0.115
            hi = z + (r - z) * v - 0.115
            if not truck:
                if rear:
                    lo = div + 0.036
                else:
                    hi = div - 0.036
            return (s * (wb + (wt - wb) * v + d), B + (H - B) * v, lo + (hi - lo) * u)

        for rear in [False] if truck else [False, True]:
            window(flank, "hills" if van and rear else "glass", s > 0)
        if low:
            m.box((s * w, b - 0.077, 0), (0.021, 0.041, 2 * l - 0.39), "brass")
            m.box((s * (w + 0.065), b + 0.118, a + 0.305), (0.27, 0.135, 0.126), "paint")
            for q in [0.12] if truck else [-0.05, 0.65]:
                m.box((s * (w + 0.01), b - 0.19, q), (0.035, 0.043, 0.174), "seal")
            if suv:
                m.box((s * 0.573, h + 0.019, (r + f) / 2), (0.066, 0.052, r - f - 0.26), "seal")
        if not low:
            m.box((s * w, b - 0.068, 0), (0.025, 0.038, 2 * l - 0.39), "chrome", 0.008)
            m.box((s * (w + 0.003), b - 0.104, 0), (0.015, 0.024, 2 * l - 0.438), "brass")
            if not truck:
                m.box((s * (w + 0.003), (b + sill) / 2, div), (0.012, b - sill - 0.12, 0.012), "seal")
            for q in [-0.02, 0.34] if van else ([0.12] if truck else [-0.05, 0.965]):
                m.box((s * (w + 0.012), b - 0.195, q), (0.045, 0.061, 0.219), "seal", 0.013)
                m.box((s * (w + 0.035), b - 0.183, q), (0.035, 0.037, 0.173), "chrome", 0.012)
            m.beam(
                (s * (w - 0.10), b + 0.064, a + 0.37),
                (s * (w + 0.102), b + 0.117, a + 0.316),
                0.048,
                0.048,
                "seal",
            )
            m.panel((s * (w + 0.098), b + 0.146, a + 0.31), 0.204, 0.152, 0.13, 0.060, "paint", -Z)
            m.panel((s * (w + 0.098), b + 0.146, a + 0.38), 0.171, 0.115, 0.023, 0.04, "seal")
            if suv:
                m.beam(
                    (s * 0.573, h + 0.019, f + 0.15),
                    (s * 0.573, h + 0.019, r - 0.15),
                    0.054,
                    0.052,
                    "seal",
                    0.014,
                )
                for q in (f + 0.214, r - 0.214):
                    m.box((s * 0.573, h, q), (0.07, 0.081, 0.13), "seal")
    if truck:
        m.box((0, b + 0.031, 1.55), (1.76, 0.016, 1.855), "well")
        for s in S:
            m.box((s * 0.867, b + 0.102, 1.557), (0.18, 0.206, 1.849), "paint", 0.0 if low else 0.035)
            m.box((s * 0.863, b + 0.213, 1.557), (0.193, 0.043, 1.87), "seal")
        m.box((0, b + 0.082, l - 0.157), (1.86, 0.186, 0.21), "paint")
        m.box((0, b + 0.19, l - 0.157), (1.87, 0.042, 0.204), "seal")
        if not low:
            for j in range(8):
                m.box(((j - 3.5) * 0.186, b + 0.05, 1.546), (0.17, 0.024, 1.715), "bed")
            m.box((0, b + 0.111, l - 0.046), (0.335, 0.069, 0.034), "seal", 0.016)
    if van:
        for s in S:
            window(
                lambda u, v, d: (
                    s * 0.361 + (u - 0.5) * 0.668,
                    B + 0.123 + v * 0.834,
                    z + (r - z) * (0.123 + v * 0.834) / (H - B) + d,
                )
            )
            if not low:
                m.box((s * 0.085, b + 0.022, z + 0.012), (0.092, 0.073, 0.034), "seal", 0.012)
        if not low:
            m.beam((0, B, z + 0.003), (0, H, r + 0.003), 0.024, 0.02, "seal")
    # Wrap-around bumper, dark mounting rubber, number plates and round lamps.
    y = b - 0.25
    for s in S:
        bumper = s * (l - 0.065)
        m.panel(
            (0, sill + 0.079, bumper),
            w * 2 + 0.019,
            0.339,
            0.147,
            0.152,
            "chrome" if sedan or truck else "seal",
            Y,
            n,
        )
        if not low:
            m.panel((0, sill + 0.108, bumper), w * 2 + 0.027, 0.348, 0.052, 0.164, "brass", Y, n)
            m.panel(
                (0, sill + 0.077, bumper),
                w * 2 + 0.032,
                0.355,
                0.086,
                0.165,
                "chrome" if sedan or truck else "seal",
                Y,
                n,
            )
        for t in S:
            p = np.array([frontlamp * t, y, s * l])
            if s < 0 and (sedan or van):
                m.cyl(p - 0.03 * Z, p - 0.052 * Z, 0.145, "seal", 10 if low else 20)
                m.cyl(p - 0.051 * Z, p - 0.08 * Z, 0.119, "headlight", 10 if low else 20, 0.104)
                if not low:
                    m.cyl(p - 0.043 * Z, p - 0.054 * Z, 0.129, "chrome", 20)
            else:
                width = 0.305 if s < 0 else 0.33
                height = 0.177 if s < 0 or sedan else 0.286
                m.panel(p + s * 0.021 * Z, width + 0.05, height + 0.05, 0.073, 0.064, "seal", Z, n)
                m.panel(
                    p + s * 0.06 * Z,
                    width,
                    height,
                    0.052,
                    0.058,
                    "headlight" if s < 0 else "taillight",
                    Z,
                    n,
                )
                if s > 0 and not low:
                    m.panel(p + 0.087 * Z + 0.018 * Y, width * 0.82, 0.041, 0.013, 0.015, "ivory", Z, 2)
            if low:
                m.box(
                    p + s * 0.088 * Z if s > 0 else p - 0.17 * Y - 0.023 * Z,
                    (0.16, 0.037, 0.013),
                    "ivory" if s > 0 else "amber",
                )
            if not low and s < 0:
                m.panel(p - 0.172 * Y - 0.025 * Z, 0.123, 0.053, 0.067, 0.023, "amber", Z, 2)
        if low:
            m.box(
                (0, sill + 0.13, s * (l + (0.111 if truck or suv else 0.105))),
                (1.53, 0.026, 0.017),
                "brass",
            )
        elif truck or suv:
            for t in S:
                m.box((t * 0.55, sill + 0.076, s * (l + 0.076)), (0.107, 0.163, 0.088), "seal", 0.022)
        if s > 0:
            m.panel((0, y, l + 0.029), 0.57, 0.21, 0.086, 0.07, "seal", Z, n)
            badge(
                m,
                [
                    (u * 0.416, y + v * 0.123, l + 0.078)
                    for u, v in [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
                ],
                "bed",
                [(0, 0.39), (1, 0.39), (1, 0.04), (0, 0.04)],
            )
        else:
            W = 0.638 if sedan else (0.705 if suv else 0.761)
            m.panel((0, y, -l - 0.026), W + 0.071, 0.298, 0.081, 0.106, "chrome", Z, n)
            m.panel((0, y, -l - 0.064), W, 0.248, 0.051, 0.089, "well", Z, n)
            if not low:
                if truck:
                    for k in range(-4, 5):
                        m.box((k * 0.072, y, -l - 0.097), (0.025, 0.172, 0.017), "steel")
                else:
                    for k in S:
                        m.box((0, y + k * 0.053, -l - 0.097), (W - 0.113, 0.019, 0.017), "steel")
                m.cyl((0, y, -l - 0.085), (0, y, -l - 0.114), 0.074, "brass", 12)
    # Each wheel is bound wholly to the original wheel bone.
    for z0, left in [(front, 2), (back, 5)]:
        for s in S:
            m.bone = left + (0 if s < 0 else (2 if left == 2 else 1))
            p = np.array([s * (w - 0.09), R, z0])
            axis = s * X
            t = 14 if low else 20
            profile = (
                [(-0.111, R), (0.109, R)]
                if low
                else [(-0.117, 0.87 * R), (-0.094, R), (0.079, R), (0.118, R * 0.923), (0.122, R * 0.73)]
            )
            m.lathe(p, profile, "tire", t, axis)
            if not low:
                m.cyl(p + 0.12 * axis, p + 0.136 * axis, 0.677 * R, "chrome", t, R * 0.63)
            ring = np.arange(t) * tau / t
            badge(
                m,
                [p + 0.139 * axis + R * 0.617 * (Y * cos(i) + s * Z * sin(i)) for i in ring],
                "hub",
                [(0.5 + 0.515 * cos(i), 0.5 - 0.515 * sin(i)) for i in ring],
            )
            if not low:
                m.cyl(p + 0.137 * axis, p + 0.16 * axis, 0.179 * R, "brass", 12, 0.154 * R)


if __name__ == "__main__":
    build({name: lambda m, n=name: fleet(m, n) for name in SPECS})
