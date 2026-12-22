"""Rebuild the Sunday Rides Greenville Zoo and Rusty the Rabbit landmarks.

Run python -B assets-src/build_sunday_zoo.py --out build/poinsett/zoo-rabbit/after
Requires Python, numpy, Pillow, OpenCV, shapely 2.1+, Montserrat Bold and the
existing landmark files as templates. Works with either the prior or current
delivery. Drop --out to regenerate in game/assets/v2/landmarks atomically.

The entrance keeps the game's wider span and off-centre ticket house, with
details inspired by the Cleveland Park entrance. The foliage, relief animals,
illustrations and steelwork are authored here, with no photo dependencies.
"""

import argparse
import itertools
from math import cos, sin, tau
from pathlib import Path

import numpy as np
import shapely
import sunday_zoo_rusty
from sunday_zoo_mesh import FRONT, GLB, LANDMARKS, RIGHT, UP, ZOO, Mesh, unit
from sunday_zoo_paint import LABELS, atlas, letters, paint


def lettering(m, label, x0, x1, y0, y1, z, key):
    for shape in letters(label):

        def point(x, y):
            return np.array([x0 + x * (x1 - x0), y1 - y * (y1 - y0), z])

        for tri in shapely.constrained_delaunay_triangles(shape).geoms:
            m.face([point(x, y) for x, y in tri.exterior.coords[:-1]], key, want=FRONT)
        for edge in [shape.exterior, *shape.interiors]:
            path = [point(x, y) for x, y in edge.coords]
            for a, b in itertools.pairwise(path):
                m.face(
                    [a, b, b - FRONT * 0.058, a - FRONT * 0.058],
                    "steel" if key == "ink" else "terracotta",
                )


def disc(m, x, y, z, r, key, n=10):
    m.rod((x, y, z), (x, y, z + 0.023), r, key, n)


def petal(m, root, tip, width, key, normal=FRONT):
    # Two folded facets sharing a crease.
    a, b = np.asarray(root), np.asarray(tip)
    side = unit(np.cross(b - a, normal)) * width
    c = 0.52 * a + 0.48 * b
    high = c + normal * (width * 0.59)
    for edge in [c + side, c - side]:
        for p in [a, b]:
            m.face([p, high, edge], key, want=normal)


def giraffe(m, low):
    # Carved giraffe looking down the fascia. Its ossicones set the old top witness.
    m.beam((-3.77, 4.43, 0.151), (-3.61, 5.97, 0.151), 0.202, 0.104, "honey")
    m.box((-3.529, 5.893, 0.18), (0.332, 0.296, 0.15), "honey")
    m.box((-3.30, 5.858, 0.192), (0.238, 0.171, 0.161), "orange")
    for x in [-3.64, -3.49]:
        m.box((x, 6.09, 0.16), (0.052, 0.175, 0.055), "honey")
        m.box((x, 6.143000305, 0.16), (0.078, 0.074, 0.076), "cocoa")
    if low:
        return
    petal(m, [-3.68, 5.93, 0.208], [-3.996, 6.036, 0.208], 0.078, "orange")
    disc(m, -3.54, 5.94, 0.257, 0.051, "ink")
    disc(m, -3.519, 5.954, 0.282, 0.016, "bud", 7)
    disc(m, -3.246, 5.88, 0.274, 0.021, "cocoa", 6)
    for j in range(7):
        x = -3.75 + 0.018 * j
        y = 4.59 + j * 0.171
        disc(m, x + (-1) ** j * 0.039, y, 0.204, 0.055, "cocoa", 6)
        m.beam((x - 0.06, y + 0.015, 0.147), (x - 0.161, y - 0.084, 0.147), 0.08, 0.062, "cocoa")


def lion(m, low):
    c = np.array([3.607, 4.99, 0.13])
    if not low:
        for i in range(11):
            a = i * tau / 11
            d = np.array([sin(a), cos(a), 0])
            petal(m, c + d * 0.186, c + d * 0.522, 0.136, "orange" if i % 2 else "terracotta")
    disc(m, *c, 0.412, "terracotta", 12 if not low else 6)
    disc(m, 3.607, 4.973, 0.169, 0.306, "honey", 11 if not low else 6)
    if low:
        return
    for s in [-1, 1]:
        disc(m, 3.607 + s * 0.211, 5.18, 0.183, 0.101, "honey")
        disc(m, 3.607 + s * 0.118, 5.021, 0.195, 0.036, "ink")
        disc(m, 3.607 + s * 0.066, 4.87, 0.198, 0.095, "cream")
    disc(m, 3.607, 4.934, 0.222, 0.063, "ink", 5)


def gate(m, low):
    for x in [-3.3, 3.3, -8.4]:
        side = x == -8.4
        w = 1.03 if side else 1.32
        top = 2.88 if side else 4.135
        m.box((x, 0.45, 0), (w + 0.06, 0.74, w + 0.06), "stone")
        m.box((x, 0.881, 0), (w + 0.146, 0.123, w + 0.146), "cap")
        m.box((x, (top + 0.94) / 2, 0), (w - 0.089, top - 0.94, w - 0.089), "stucco")
        m.box((x, top - 0.099, 0), (w + 0.17, 0.198, w + 0.17), "trim")
        if not low:
            m.box((x, 0.167, 0), (w + 0.156, 0.167, w + 0.156), "counter")
            m.box((x, top - 0.263, 0), (w + 0.075, 0.142, w + 0.075), "soffit")
            for s in (-1, 1):
                for k in (-1, 1):
                    m.box(
                        (x + s * (w / 2 - 0.077), (top + 0.884) / 2, k * (w / 2 - 0.077)),
                        (0.129, top - 0.884, 0.129),
                        "counter",
                    )
                m.box((x + s * (w / 2 - 0.242), 1.89, w / 2 - 0.039), (0.043, 1.88, 0.052), "soffit")
        if side:
            m.box((x, 1.855, 0.501), (0.688, 0.778, 0.081), "counter", front="plaque")
            continue
        sign = np.sign(x)
        m.box((x, 2.472, 0.723), (0.268, 0.637, 0.234), "steel")
        m.box((x, 2.48, 0.922), (0.357, 0.423, 0.304), "lamp_glass")
        m.box((x, 2.749, 0.925), (0.459, 0.115, 0.432), "trim")
        if not low:
            m.box((x, 2.235, 0.925), (0.399, 0.08, 0.356), "counter")
            for s in (-1, 1):
                m.box((x + s * 0.159, 2.48, 1.08), (0.04, 0.457, 0.037), "bronze")
                m.rod((x + s * 0.35, 0.08, 1), (x + s * 0.35, 0.204, 1), 0.117, "steel")
                m.rod((x + s * 0.35, 0.204, 1), (x + s * 0.35, 0.22, 1), 0.092, "lens")
        m.beam(
            (x - sign * 0.454, 3.246, -0.274), (x - sign * 1.524, 4.072, -0.274), 0.19, 0.214, "bronze"
        )
    m.box((4.116, 0.78, -0.596), (0.622, 1.4, 0.494), "stone")
    m.box((-5.85, 1.037, 0), (4.15, 1.914, 0.497), "stone")
    m.box((-5.85, 2.049, 0), (4.168, 0.137, 0.651), "cap")
    m.box((-5.85, 1.246, 0.278), (3.764, 1.172, 0.083), "counter", front="frieze")
    if not low:
        m.box((-5.85, 1.25, -0.265), (3.814, 1.254, 0.079), "trim", back="frieze")
        for x in [-4.45, -7.25]:
            m.rod((x, 0.08, 1.05), (x, 0.185, 1.05), 0.1, "steel")
            m.rod((x, 0.185, 1.05), (x, 0.20, 1.05), 0.081, "lens")
        for y in [0.62, 1.877]:
            m.box((-5.85, y, 0.316), (3.845, 0.093, 0.1), "bronze")
    m.box((0, 4.12, -0.055), (8.737, 0.188, 1.539), "trim")
    m.box((0, 4.925, -0.236), (8.552, 1.475, 0.58), "trim")
    m.box(
        (0, 4.93, 0.064), (8.36, 1.321, 0.052), "silhouette", front="zoo_sign_back" if low else "zoo_sign"
    )
    m.box((0, 5.678, -0.308), (8.748, 0.105, 0.780), "silhouette")
    m.box((0, 4.232, 0.255), (8.661, 0.098, 0.421), "soffit")
    m.box((0, 4.934, -0.539), (6.583, 0.957, 0.056), "trim", back="welcome")
    if not low:
        for label, a, b, key in LABELS:
            lo, hi = (4.454, 5.31) if key == "ink" else (4.645, 5.222)
            lettering(m, label, a, b, lo, hi, 0.142, key)
        for x in np.linspace(-2.38, 2.38, 9):
            m.box((x, 4.011, -0.144), (0.111, 0.095, 1.268), "counter")
        for x in [-1.47, 0, 1.47]:
            m.rod((x, 3.977, 0.469), (x, 4.032, 0.469), 0.132, "lamp_glass")
        for s in [-1, 1]:
            for i in range(6):
                x = s * (4.05 - 0.137 * i)
                petal(
                    m,
                    [x, 4.287, 0.262],
                    [x + s * (0.125 * i - 0.308), 4.55 + 0.154 * cos(i), 0.285],
                    0.121,
                    ["ivy", "fern", "leaflet", "lime"][i % 4],
                )
    giraffe(m, low)
    lion(m, low)


def tickets(m, low):
    x = 8.05
    m.box((x, 0.372, -1.4), (7.5, 0.584, 4.8), "stone")
    m.box((x, 2.006, -1.4), (7.491, 2.686, 4.796), "stucco")
    m.box((x, 0.698, -1.4), (7.637, 0.115, 4.91), "cap")
    # Double fascia and standing seam roof, low ridge parallel to the facade.
    m.box((x, 3.357, -1.4), (9.3, 0.167, 6.6), "counter")
    m.box((x, 3.464, -1.4), (9.232, 0.128, 6.564), "trim")
    for s in [-1, 1]:
        edge = -1.4 + 3.227 * s
        f = np.array([0, 0.8662, s * 3.227])
        n = np.cross(f, RIGHT) * s
        m.box(
            (x, 3.919, -1.4 + s * 1.6135),
            (9.2, 0.113, np.linalg.norm(f)),
            "roof",
            (RIGHT, unit(n), unit(np.array([0, -s * 0.8662, 3.227]))),
        )
        if not low:
            for px in np.linspace(3.48, 12.62, 19):
                m.beam((px, 3.554, edge), (px, 4.422, -1.4), 0.038, 0.052, "trim")
        m.face(
            [(x + s * 3.76, 3.37, -3.8), (x + s * 3.76, 3.37, 1), (x + s * 3.76, 4.324, -1.4)],
            "stucco",
            want=RIGHT * s,
        )
    m.box((x, 4.414375, -1.4), (9.248, 0.12875, 0.211), "trim")
    for px in [4.389, 11.711]:
        for z in [0.984, -3.784]:
            m.box((px, 1.734, z), (0.223, 3.303, 0.221), "counter")
        if not low:
            for z in np.linspace(-3.44, 0.62, 12):
                m.box((px + np.sign(px - x) * 0.166, 1.977, z), (0.055, 2.462, 0.044), "soffit")
    m.box((11.861, 1.466, -1.42), (1.34, 2.717, 0.159), "counter", axes=(-FRONT, UP, RIGHT), front="door")
    m.box((x, 2.039, -3.817), (6.522, 1.554, 0.086), "bronze", back="frieze")
    for px in [6.1, 8.05, 10]:
        m.box((px, 1.712, 1.064), (1.607, 1.572, 0.219), "awning", front="ticket_window")
        m.box((px, 0.984, 1.219), (1.802, 0.131, 0.562), "counter", top="soffit")
        if low:
            continue
        for s in [-1, 1]:
            m.box((px + s * 0.795, 1.724, 1.185), (0.111, 1.612, 0.157), "awning")
            m.beam((px + s * 0.639, 0.698, 1.049), (px + s * 0.639, 0.937, 1.426), 0.081, 0.092, "bronze")
            m.box((px + s * 0.514, 2.207, 1.198), (0.05, 0.454, 0.061), "awning")
        m.box((px, 1.99, 1.203), (1.545, 0.064, 0.083), "awning")
        m.box((px, 2.436, 1.218), (1.733, 0.092, 0.151), "awning")
        m.rod((px, 2.507, 1.30), (px, 2.56, 1.30), 0.125, "lamp_glass")
        # The lamp is visible through the dark glass from the path.
        m.rod((px, 2.341, 1.199), (px, 2.091, 1.199), 0.013, "counter", 5)
        m.rod((px, 2.112, 1.199), (px, 1.921, 1.199), 0.071, "terracotta", 9, 0.232)
        m.rod((px, 1.917, 1.199), (px, 1.886, 1.199), 0.213, "lamp_glass", 9, 0.135)
        # Half-round brass voice grille and an inset pass-through slot.
        disc(m, px, 1.531, 1.18, 0.122, "bronze")
        for j in [-1, 0, 1]:
            m.box((px + j * 0.046, 1.527, 1.21), (0.012, 0.117, 0.015), "ink")
        m.box((px, 1.098, 1.202), (0.498, 0.091, 0.152), "steel")
    for px in [5.109, 7.074, 9.026, 10.991]:
        m.box((px, 1.733, 1.107), (0.161, 1.973, 0.242), "counter")
        if not low:
            m.beam((px, 2.149, 1.194), (px, 2.55, 1.75), 0.109, 0.125, "bronze")
            m.box((px, 2.625, 1.489), (0.176, 0.139, 1.209), "counter")
    m.box((x, 2.622, 1.539), (6.662, 0.122, 1.223), "trim")
    m.box((x, 2.956, 1.749), (4.18, 0.617, 0.26), "counter", front="tickets_sign" if low else "trim")
    if not low:
        lettering(m, "TICKETS", 6.66, 9.44, 2.797, 3.141, 1.931, "bud")
        for y in [2.669, 3.262]:
            m.box((x, y, 1.872), (4.289, 0.052, 0.118), "honey")
        for px in [5.48, 10.62]:
            disc(m, px, 2.974, 1.767, 0.124, "honey")
            for j in range(4):
                a = (j - 1.5) * 0.708
                disc(m, px + 0.194 * sin(a), 2.974 + 0.185 * cos(a), 1.768, 0.05, "honey", 7)
        for px in np.linspace(4.6, 11.5, 23):
            m.box((px, 1.949, -3.81), (0.045, 2.314, 0.043), "interior")
            if px < 5 or px > 11.1:
                m.box((px, 1.949, 1.031), (0.045, 2.314, 0.079), "interior")


def gardens(m, low):
    rng = np.random.default_rng(47)
    for x, z, width, depth in [
        (-6, 5, 2.4, 1.2),
        (6, 5, 2.4, 1.2),
        (-11.5, 6.4, 3, 1),
        (11.5, 6.4, 3, 1),
        (-5.9, 2.7, 3.4, 0.8),
    ]:
        m.box((x, 0.744, z), (width - 0.135, 0.029, depth - 0.145), "ivy")
        for i in range(5):
            c = np.array([x + (i - 2) * width * 0.165, 0.753, z + sin(i) * depth * 0.168])
            height = rng.uniform(0.296, 0.59)
            if low:
                m.box(
                    c + UP * 0.113,
                    (width * 0.215, height * 0.68, depth * 0.49),
                    "fern" if i % 2 else "leaflet",
                )
                continue
            for j in range(11):
                angle = tau * (j / 11 + 0.21 * i)
                d = np.array([sin(angle), 0, cos(angle)])
                p = c + d * rng.uniform(0.24, 0.48) + UP * rng.uniform(0.18, height)
                normal = unit(d + UP * 1.175)
                key = ["fern", "leaflet", "ivy", "lime"][j % 4]
                petal(m, c, p, 0.116, key, normal)
                petal(m, c, p, 0.116, "ivy", -normal)
            for j in range(3):
                center = c + np.array(
                    [
                        rng.uniform(-0.223, 0.223),
                        height * rng.uniform(0.64, 1.055),
                        rng.uniform(-0.23, 0.23),
                    ]
                )
                m.rod(c, center, 0.014, "fern", 4, cap=False)
                key = rng.choice(["bud", "gold", "petal", "berry"])
                for k in range(5):
                    a = k * tau / 5
                    p = center + RIGHT * 0.109 * sin(a) + (UP * 0.71 - FRONT * 0.71) * 0.109 * cos(a)
                    petal(m, center, p, 0.045, key, unit(UP + FRONT))
                m.rod(center, center + 0.023 * (UP + FRONT), 0.033, "sun", 5)


def zoo(src, out):
    rects, uv = atlas(src)
    paint(src, out, rects)
    for low in (False, True):
        path = ZOO + ("_lod1" if low else "") + ".glb"
        scene = GLB(src / path)
        for name, draw in [("gate", gate), ("ticket_building", tickets), ("furnishings", gardens)]:
            m = Mesh(uv)
            draw(m, low)
            keep = None
            if name == "furnishings":
                # Retain the authored benches, bins, lamp posts and planter masonry.
                # Replace the foliage entirely, including on subsequent rebuilds.
                a, idx = scene.arrays(name)
                cell = np.floor(a["TEXCOORD_0"][idx].mean(axis=1) * 8).astype(int)
                keep = ~np.isin(cell[:, 0] + 8 * cell[:, 1], [12, 13, 30, 55, 63])
            scene.replace(name, m, keep)
        scene.write(out / path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--src", type=Path, default=LANDMARKS)
    parser.add_argument("--out", type=Path, default=LANDMARKS)
    args = parser.parse_args()
    zoo(args.src, args.out)
    sunday_zoo_rusty.build(args.src, args.out)
