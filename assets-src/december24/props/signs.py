"""Kiosks and garden signs. The runtime owns all changeable lettering."""

from math import cos, pi, sin

import numpy as np
from export import build
from mesh import (
    S,
    Y,
    Z,
    brass,
    cedar,
    cream,
    dark,
    frame,
    gold,
    ink,
    iron,
    mint,
    oak,
    peach,
    red,
    sea,
    teal,
    wood,
)


def gable(m, y, w, d, col, base, dy):
    for s in S:
        a = np.array([0, y, 0])
        b = np.array([s * w, y - dy, 0])
        m.beam(a, b, d, 0.098, col, 0.019, Z)
        for t in S:
            q = Z * t * (d / 2 - 0.006)
            m.beam(a + q, b + q, 0.082, 0.119, base, 0.019, Z)
        for z in np.linspace(-d * 0.42, d * 0.42, 5):
            q = z * Z + Y * 0.054
            m.beam(a + q, b + q, 0.023, 0.019, sea if col == teal else peach, x=Z)
        for t in S:
            m.face(
                [(0, y, t * d * 0.321), (s * w, y - dy, t * d * 0.321), (0, y - dy, t * d * 0.321)], dark
            )
    m.cyl((0, y + 0.034, -d * 0.535), (0, y + 0.034, d * 0.535), 0.053, base)


def rabbit(m, p, r, c):
    m.ball(p, (0.29 * r, 0.246 * r, 0.051 * r), c, 12, 6)
    for s in S:
        m.ball(
            p + r * np.array([s * 0.146, 0.306, 0]),
            r * np.array([0.091, 0.234, 0.035]),
            c,
            10,
            6,
            frame((s * 0.31, 1, 0))[[0, 2, 1]] * np.array([1, 1, -1]),
        )
        m.ball(p + r * np.array([s * 0.122, 0.01, -0.052]), r * 0.031, ink, 7, 4)


def kiosk(m):
    for s in S:
        x = s * 0.9
        m.box((x, 1.309, 0), (0.222, 2.618, 0.236), wood, 0.028)
        for y, h, w, c in [
            (0.13, 0.26, 0.294, dark),
            (0.279, 0.072, 0.261, gold),
            (2.385, 0.119, 0.268, teal),
        ]:
            m.box((x, y, 0), (w, h, w), c, 0.015)
        m.beam((x, 2.197, 0), (s * 0.584, 2.583, 0), 0.122, 0.13, cedar, 0.012)
        for z in S:
            m.beam((x, 2.249, 0), (x, 2.584, z * 0.462), 0.113, 0.117, oak, 0.012)
    m.box((0, 1.569, 0.018), (1.683, 1.694, 0.171), dark, 0.022)
    m.panel((0, 1.57, -0.072), 1.127, 1.576, 0.018, 0.042, gold)
    for s in S:
        m.box((s * 0.719, 1.572, -0.079), (0.232, 1.576, 0.054), teal, 0.014)
        for y in [0.899, 2.236]:
            m.cyl((s * 0.719, y, -0.09), (s * 0.719, y, -0.132), 0.034, gold, 8)
        for y in [0.715, 2.445]:
            m.box((0, y, s * 0.109), (1.801, 0.106, 0.122), sea, 0.016)
    for j in range(7):
        m.box(((j - 3) * 0.219, 1.588, 0.114), (0.211, 1.585, 0.038), [wood, cedar][j % 2], 0.008)
    m.box((0, 0.727, -0.176), (1.83, 0.085, 0.169), oak, 0.019)
    gable(m, 2.968, 1.171, 1.447, teal, cedar, 0.374)
    m.cyl((0, 2.62, -0.438), (0, 2.62, -0.513), 0.197, gold, 24)
    m.cyl((0, 2.62, -0.514), (0, 2.62, -0.539), 0.155, teal, 24)
    rabbit(m, np.array([0, 2.586, -0.543]), 0.286, cream)


def counter(m):
    m.panel((0, 0.915, 0), 0.461, 0.342, 1.828, 0.085, cedar, Y)
    for y, h, w, d, c in [
        (0.09, 0.18, 0.535, 0.435, dark),
        (0.2, 0.06, 0.521, 0.401, gold),
        (0.843, 0.064, 0.494, 0.37, teal),
        (1.757, 0.127, 0.504, 0.405, teal),
    ]:
        m.panel((0, y, 0), w, d, h, 0.068, c, Y)
    m.panel((0, 1.311, -0.162), 0.434, 0.795, 0.145, 0.067, dark)
    m.panel((0, 1.327, -0.241), 0.37, 0.629, 0.029, 0.044, "356473")
    for i in range(5):
        m.panel(((i - 2) * 0.059, 1.096, -0.259), 0.038, 0.055 + i * 0.035, 0.009, 0.013, mint)
    m.panel((0, 1.492, -0.258), 0.244, 0.049, 0.009, 0.018, cream)
    m.cyl((0, 0.537, -0.147), (0, 0.537, -0.189), 0.174, teal, 20)
    rabbit(m, np.array([0, 0.5, -0.189]), 0.31, cream)
    R = frame([0, -0.18, 1])
    m.box((0, 1.88, 0), (0.678, 0.077, 0.634), iron, 0.017, R)
    for i in range(4):
        for j in range(3):
            m.box(
                np.array([0.153 * (i - 1.5), 0.044, 0.184 * (j - 1)]) @ R + Y * 1.88,
                (0.139, 0.014, 0.166),
                dark if (i + j) % 2 else "37596c",
                R=R,
            )


def historic(m):
    m.lathe(
        (0, 0, 0),
        [(0, 0.154), (0.085, 0.154), (0.149, 0.109), (0.232, 0.091), (0.243, 0.063), (1.721, 0.063)],
        iron,
    )
    for y in [0.149, 1.426, 1.503]:
        m.cyl(y * Y, (y + 0.053) * Y, 0.102, brass)
    # Keep the text panel at its marker. Godot places the label at z=-.125.
    for z, w, h, c in [
        (0, 1.328, 1.198, iron),
        (-0.079, 1.275, 1.143, gold),
        (-0.091, 1.207, 1.077, dark),
    ]:
        m.panel((0, 2.063, z), w, h, 0.145 if z == 0 else 0.021, 0.112, c)
    m.panel((0, 2.04, -0.113), 1.08, 0.597, 0.009, 0.016, dark)
    for z, r, c in [(0.043, 0.407, iron), (-0.04, 0.371, gold), (-0.053, 0.339, dark)]:
        m.cyl((0, 2.512, z), (0, 2.512, z - 0.059), r, c, 24)
    # Sunburst in relief above the label.
    for a in np.linspace(0.21, pi - 0.21, 9):
        q = np.array([cos(a), sin(a), 0])
        m.beam((0, 2.6, -0.116) + q * 0.061, (0, 2.6, -0.116) + q * 0.205, 0.025, 0.028, gold, x=Z)
    for s in S:
        for y in [1.593, 2.509]:
            m.cyl((s * 0.536, y, -0.095), (s * 0.536, y, -0.124), 0.032, gold, 8)
    m.box((0, 1.633, -0.107), (0.63, 0.03, 0.026), gold, 0.008)


def park(m, county):
    col, trim = (wood, "853f2b") if county else (teal, dark)
    for s in S:
        p = np.array([1.211 * s, 0, 0])
        m.box(p + 1.159 * Y, (0.168, 2.311, 0.155), col, 0.019)
        for y, h, w, c in [
            (0.101, 0.202, 0.204, iron),
            (0.237, 0.069, 0.194, gold),
            (0.989, 0.11, 0.204, trim),
            (2.219, 0.115, 0.213, trim),
            (2.331, 0.072, 0.204, gold),
        ]:
            m.box(p + y * Y, (w, h, w), c, 0.013)
        m.ball(p + 2.389 * Y, (0.095, 0.114, 0.094), oak if county else gold)
        for y in [0.998, 2.226]:
            m.cyl(p + Y * y - 0.092 * Z, p + Y * y - 0.121 * Z, 0.038, gold, 10)
        m.beam((1.196 * s, 0.657, 0), (0.839 * s, 0.989, 0), 0.082, 0.082, col, 0.011)
    m.panel((0, 1.593, 0.008), 2.373, 1.369, 0.124, 0.075, trim)
    m.panel((0, 1.6, -0.058), 2.259, 1.197, 0.029, 0.044, "f4cd83")
    for y, c in [(0.904, col), (0.936, gold)]:
        m.box((0, y, 0), (2.394, 0.051, 0.176), c, 0.012)
    for s in S:
        for z in S:
            m.face([(0, 2.41, z * 0.064), (1.16 * s, 2.227, z * 0.064), (0, 2.227, z * 0.064)], trim)
        m.beam((1.202 * s, 2.245, 0), (0, 2.425, 0), 0.175, 0.06, gold, 0.013, Z)
    for y in [1.101, 2.083]:
        m.box((0, y, 0.087), (2.376, 0.079, 0.055), col, 0.012)
        for s in S:
            m.cyl((s * 1.025, y, 0.108), (s * 1.025, y, 0.128), 0.026, brass, 8)
    m.cyl((0, 2.297, -0.061), (0, 2.297, -0.106), 0.078, gold, 4, smooth=False)
    m.cyl((0, 2.297, -0.106), (0, 2.297, -0.117), 0.044, col, 4, smooth=False)


def neighborhood(m):
    m.box((0, 0.733, 0), (3.991, 1.463, 0.732), "965642", 0.029)
    for s in S:
        for j in range(8):
            for k in range(2):
                x = s * (1.699 + 0.196 * k)
                m.box(
                    (x, 0.119 + 0.177 * j, 0),
                    (0.191, 0.168, 0.881),
                    [wood, "b3644b", "a95d48"][(j + k) % 3],
                    0.014,
                )
        for y, h, w, c in [(1.475, 0.116, 0.649, cream), (1.553, 0.077, 0.536, "d7ab7a")]:
            m.box((s * 1.771, y, 0), (w, h, 0.985), c, 0.032)
        m.box((1.772 * s, 1.62, 0), (0.441, 0.097, 0.773), cream, 0.037)
        m.cyl((s * 1.781, 0.918, -0.427), (s * 1.781, 0.918, -0.481), 0.186, gold, 4, smooth=False)
        m.cyl((s * 1.781, 0.918, -0.482), (s * 1.781, 0.918, -0.492), 0.136, dark, 4, smooth=False)
    for y, h, w, d, c in [
        (0.101, 0.191, 4.223, 1.028, "b87458"),
        (0.229, 0.108, 4.156, 0.993, "f0d4ac"),
        (0.463, 0.09, 3.411, 0.866, wood),
        (1.407, 0.168, 3.421, 0.921, cream),
    ]:
        m.box((0, y, 0), (w, h, d), c, 0.024)
    m.panel((0, 0.911, -0.392), 3.291, 0.829, 0.11, 0.059, dark)
    m.panel((0, 0.911, -0.443), 3.222, 0.758, 0.016, 0.029, gold)
    m.cyl((0, 1.437, -0.441), (0, 1.437, -0.536), 0.139, teal, 4, smooth=False)
    m.cyl((0, 1.437, -0.536), (0, 1.437, -0.548), 0.076, gold, 4, smooth=False)


def library(m):
    m.box((0, 0.572, 0), (0.184, 1.144, 0.184), cedar, 0.023)
    for y, h, w, c in [
        (0.107, 0.214, 0.228, dark),
        (0.241, 0.078, 0.209, gold),
        (0.947, 0.08, 0.224, teal),
    ]:
        m.box((0, y, 0), (w, h, w), c, 0.012)
    for s in S:
        m.beam((0, 0.801, 0), (s * 0.278, 1.127, 0), 0.068, 0.072, wood, 0.011)
        m.box((s * 0.336, 1.509, 0), (0.085, 0.811, 0.453), teal, 0.015)
    m.box((0, 1.506, 0.2), (0.723, 0.808, 0.08), dark, 0.018)
    for y in [1.129, 1.503, 1.875]:
        m.box((0, y, 0), (0.784, 0.068, 0.519), oak, 0.012)
    for row in range(2):
        for j in range(8):
            h = 0.186 + 0.083 * (0.5 + 0.5 * sin(j * 7 + row * 1.56))
            x = (j - 3.5) * 0.069
            y = 1.168 + row * 0.374
            c = [red, mint, gold, cream, sea, "796491", peach, "4496a0"][(j + row * 5) % 8]
            m.box((x, y + h * 0.5, -0.014), (0.063, h, 0.327), c, 0.007)
            for v in [0.024, h - 0.036]:
                m.box((x, y + v, -0.179), (0.051, 0.014, 0.011), cream if c != cream else gold)
    for s in S:
        m.box((s * 0.318, 1.51, -0.242), (0.053, 0.717, 0.056), sea, 0.011)
    for y in [1.276, 1.76]:
        m.box((0.345, y, -0.269), (0.075, 0.072, 0.035), gold, 0.01)
    m.ball((-0.313, 1.51, -0.292), 0.046, gold)
    gable(m, 2.191, 0.459, 0.611, red, peach, 0.309)
    m.cyl((0, 2, -0.185), (0, 2, -0.237), 0.113, teal, 20)
    rabbit(m, np.array([0, 1.98, -0.24]), 0.202, cream)


if __name__ == "__main__":
    build(
        dict(
            trailhead_kiosk=kiosk,
            trail_counter=counter,
            historic_marker=historic,
            park_sign=lambda m: park(m, False),
            park_sign_county=lambda m: park(m, True),
            neighborhood_sign=neighborhood,
            little_free_library=library,
        )
    )
