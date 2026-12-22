"""Nine small bronze casts for Sunday Rides, in the original downtown GLB.

Run python assets-src/build_sunday_mice.py [output_directory] with NumPy
and Pillow. Use the shipped file or Blender export for the node metadata,
per-pose bounds and one shared material. All visible surfaces are built here.
Sculpt in millimetres, Y up, +Z towards the viewer. Export facing Godot -Z.
"""

import argparse
import itertools
import json
import struct
from io import BytesIO
from math import cos, radians, sin, tau
from pathlib import Path
from tempfile import NamedTemporaryFile

import numpy as np
from PIL import Image
from validate_assets import read_glb

PROPS = Path(__file__).resolve().parents[1] / "game/assets/v2/props"
NAME = "mice_on_main"
X, Y, Z = np.eye(3)
SIDES = (-1, 1)


def install(dest, data):
    if dest.exists() and dest.read_bytes() == data:
        return
    with NamedTemporaryFile(dir=dest.parent, delete=False) as f:
        f.write(data)
    tmp = Path(f.name)
    tmp.chmod(0o644)
    tmp.replace(dest)


def unit(a):
    return a / np.linalg.norm(a, axis=-1, keepdims=True)


def rotation(yaw=0, pitch=0, roll=0):
    def turn(a):
        t = radians(a)
        return np.array([[cos(t), -sin(t)], [sin(t), cos(t)]])

    u, v, w = np.eye(3), np.eye(3), np.eye(3)
    u[::2, ::2] = turn(-yaw)
    v[1:, 1:] = turn(-pitch)
    w[:2, :2] = turn(roll)
    return u @ v @ w


def paint(directory):
    """Across the casting, V traces wear from recessed oxide to rubbed gold.
    Reserve the right quarter for the engraved book leaves and umbrella.
    """
    rng = np.random.default_rng(1989)
    y, x = (np.indices((512, 512)) + 0.5) / 512

    def noise(size):
        return np.asarray(
            Image.fromarray(rng.standard_normal((size, size)).astype("f")).resize(
                (512, 512), Image.Resampling.BICUBIC
            )
        )

    cloud, grain, pits = noise(13), noise(52), noise(310)
    oxide = np.clip((cloud + 0.6 * grain + 0.13 * pits - 0.4) * 0.64, 0, 1)
    wear = y + (0.030 * cloud + 0.016 * grain + 0.011 * pits) * np.clip(8 * y - 1, 0, 1)

    def ramp(colors):
        return np.stack(
            [np.interp(wear, list(colors), c) for c in zip(*[bytes.fromhex(s) for s in colors.values()])],
            axis=2,
        )

    color = ramp(
        {
            0.04: "241619",
            0.105: "39231f",
            0.20: "46352d",
            0.30: "523728",
            0.46: "734631",
            0.62: "975f3e",
            0.80: "d39555",
            0.96: "ffe7af",
        }
    )
    patina = np.clip(oxide * 0.70 + 0.14, 0, 1) * np.clip(1 - abs(y - 0.34) * 4.4, 0, 1)
    color += patina[:, :, None] * ([42, 93, 81] - color)
    color *= 1 + (0.013 * pits + 0.012 * grain)[:, :, None]
    height = 0.046 * pits + 0.087 * grain + 0.07 * cloud
    rough = np.clip(0.68 - 0.29 * y + 0.09 * patina + 0.022 * grain, 0.27, 0.75)
    metal = np.clip(0.58 + 0.13 * y - 0.28 * patina, 0.12, 0.72)
    rough[y < 0.08] = 0.28
    metal[y < 0.08] = 0.34
    metal[y > 0.91] = 0.18

    # Low relief writing, inset rules and a small embossed sun on the open book.
    u = (x - 0.77) / 0.20
    v = (y - 0.035) / 0.43
    pages = (x > 0.74) & (y < 0.5)
    rim = np.minimum(np.minimum(u, 1 - u), np.minimum(v, 1 - v))
    lines = (
        (abs((v - 0.37) % 0.10 - 0.05) < 0.011)
        & (v > 0.37)
        & (v < 0.86)
        & (u > 0.18)
        & (u < 0.83 - 0.16 * (v > 0.79))
    )
    sun = np.hypot((u - 0.5) * 0.67, v - 0.245)
    detail = lines | (abs(rim - 0.075) < 0.011) | (abs(sun - 0.068) < 0.011) | (sun < 0.036)
    color[pages] = [226, 168, 95] + grain[pages, None] * 3.5
    color[pages & detail] = [117, 66, 33]
    height[pages & detail] -= 0.58
    # Green oxidation follows the midrib and veins of a bowed leaf.
    leaf = (x > 0.74) & (y > 0.5)
    side = abs(u - 0.5)
    veins = (side < 0.018) | (abs((y * 2 - side * 0.45) % 0.143 - 0.071) < 0.008)
    color[leaf] = [60, 122, 95] + cloud[leaf, None] * 8 + grain[leaf, None] * 5
    color[leaf & veins] = [185, 171, 92]
    height[leaf & veins] += 0.46
    metal[x > 0.74] = 0.43
    rough[x > 0.74] = 0.5
    # A warm umber glaze lies in the shade of the ear rims.
    inside = (x > 0.584) & (x < 0.707)
    color[inside] = (
        ramp({0.09: "41221c", 0.24: "743625", 0.42: "aa6645", 0.77: "d39a5c", 0.87: "f2b76c"})[inside]
        + 3 * grain[inside, None]
    )
    silk = x < 0.104
    color[silk] = [172, 36, 39] + grain[silk, None] * 4 + (y[silk, None] - 0.5) * [108, 44, 38]
    rough[silk] = 0.73
    metal[silk] = 0.08
    dy, dx = np.gradient(height)
    normal = unit(np.stack([-dx, dy, np.ones_like(dx)], axis=2))
    orm = np.stack([np.ones_like(x), rough, metal], axis=2)
    for key, values in (("albedo", color), ("normal", 127.5 * (normal + 1)), ("orm", 255 * orm)):
        buf = BytesIO()
        Image.fromarray(np.clip(np.rint(values), 0, 255).astype("uint8")).save(buf, "PNG", optimize=True)
        install(directory / f"{NAME}_{key}.png", buf.getvalue())


class Cast:
    def __init__(self):
        self.vertices = []
        self.faces = []

    def point(self, p, uv):
        self.vertices.append([*p, *uv])
        return len(self.vertices) - 1

    def ring(self, p, wear):
        return [
            self.point(q, (0.355 + 0.006 * q[0] + 0.0018 * q[2], value))
            for q, value in zip(p, np.broadcast_to(wear, len(p)))
        ]

    def loft(self, rings):
        """Join a succession of equal rings, optional poles at either end."""
        for a, b in itertools.pairwise(rings):
            for i in range(max(len(a), len(b))):
                l, r = a[(i - 1) % len(a)], a[i % len(a)]
                s, t = b[(i - 1) % len(b)], b[i % len(b)]
                if l != r:
                    self.faces.append((l, r, t))
                if s != t:
                    self.faces.append((l, t, s))

    def oval(self, c, axes, profile, n, shine=0.09):
        # (depth, horizontal and vertical radii, vertical offset, wear)
        a = np.arange(n) * tau / n
        rings = []
        for z, w, h, dy, t in profile:
            if not w:
                rings.append(self.ring([c + axes @ [0, dy, z]], t))
                continue
            p = np.stack([w * np.cos(a), dy + h * np.sin(a), np.full(n, z)], axis=1) @ axes.T
            rings.append(self.ring(p + c, t + shine * (p[:, 1] - axes[1, 2] * z) / max(h, w)))
        self.loft(rings)
        return rings

    def paw(self, start, end, r, wear=0.66, n=5):
        d = unit(np.subtract(end, start))
        a = unit(np.cross(Y if abs(d[1]) < 0.93 else Z, d))
        basis = np.stack([a, np.cross(d, a), d], axis=1)
        length = np.linalg.norm(np.subtract(end, start))
        self.oval(
            start,
            basis,
            [
                (0, 0, 0, 0, 0.28),
                (0.28 * length, r, r, 0, 0.41),
                (0.74 * length, 1.04 * r, 0.95 * r, 0, wear),
                (0.94 * length, 0.72 * r, 0.65 * r, 0, wear + 0.05),
                (length, 0, 0, 0, wear + 0.08),
            ],
            n,
        )

    def sweep(self, path, r0, r1, n=5, wear=0.4):
        p = np.array(path, float)
        d = unit(np.gradient(p, axis=0))
        a = np.arange(n) * tau / n
        rings = []
        axis = X if abs(d[0, 1]) > 0.85 else Y
        for i, (c, w, r) in enumerate(zip(p, d, np.linspace(r0, r1, len(p)))):
            axis = unit(axis - w * np.dot(axis, w))
            if i == len(p) - 1:
                rings.append(self.ring([c], wear + 0.16 * (wear > 0.1)))
            else:
                radial = np.outer(np.cos(a), axis) + np.outer(np.sin(a), np.cross(w, axis))
                rings.append(
                    self.ring(
                        c + r * radial, wear + (0.09 * radial[:, 1] + 0.11 * i / len(p)) * (wear > 0.1)
                    )
                )
        self.loft(rings)


def face(m, c, angles, sleep=False, fold=0):
    axes = rotation(*angles)

    def at(x, y, z):
        return c + axes @ [x, y, z]

    # Broad cheeks round into a continuous sloped bridge and tapered muzzle.
    head = m.oval(
        c,
        axes,
        [
            (-11, 0, 0, 0, 0.32),
            (-7.8, 9.3, 8.7, 0, 0.39),
            (-2, 12.5, 11.4, 0, 0.52),
            (3.5, 12.2, 10.9, -0.35, 0.6),
            (8.5, 9.8, 8.0, -1.3, 0.64),
            (13, 6.5, 5.1, -2.6, 0.77),
            (16.3, 3.2, 2.9, -2.55, 0.78),
            (17.1, 0, 0, -2.5, 0.68),
        ],
        10,
        0.109,
    )
    # Three tiny punch marks on each cheek. Locate them directly on the
    # muzzle facets using barycentric coordinates, clear of the socket.
    cheeks, tip = head[-3:-1]
    for edge in (0, 4, 5, 9):
        right = (edge + 1) % len(cheeks)
        a, b, d = np.array([m.vertices[k][:3] for k in (cheeks[edge], cheeks[right], tip[right])])
        normal = unit(np.cross(b - a, d - a))
        tangent = unit(b - a)
        across = np.cross(normal, tangent)
        for u, v in [(0.40, 0.22)] if edge in (0, 4) else [(0.57, 0.19), (0.12, 0.48)]:
            p = a + u * (b - a) + v * (d - a) + normal * 0.075
            ring = m.ring([p + 0.49 * q for q in (tangent, across, -tangent, -across)], 0.105)
            m.faces.extend([(ring[0], ring[1], ring[2]), (ring[0], ring[2], ring[3])])
    m.oval(
        at(0, -2.22, 16.55),
        axes,
        [
            (-1.3, 0, 0, 0, 0.08),
            (0, 3.08, 2.25, 0, 0.066),
            (1.71, 2.27, 1.65, 0.1, 0.09),
            (2.23, 0, 0, 0.28, 0.092),
        ],
        7,
        0.025,
    )
    for s in SIDES:
        # Thin rolled lip around a deep, shadowed cup. The sockets lean out.
        ear = axes @ rotation(s * 22, 3 - fold, s * -18)
        cup = m.oval(
            at(s * 10.5, 8.8, -4),
            ear,
            [
                (-3.6, 0, 0, 0, 0.32),
                (-0.9, 9.1, 9.8, 0, 0.50),
                (1.9, 9.0, 9.65, 0, 0.79),
                (1.95, 7.1, 7.7, 0.3, 0.345),
                (-1.84, 0, 0, -1, 0.13),
            ],
            10,
            0.065,
        )
        for k in cup[-2] + cup[-1]:
            q = m.vertices[k]
            q[3] = 0.642 + 0.0017 * q[0]
        eye = axes @ rotation(s * 39, 14)
        center = at(s * 7.65, 1.42, 9.53)
        if sleep:
            m.sweep(
                [center + eye @ [x, 0.21 * x * x - 0.58, 0] for x in (-2.4, -1.4, 0, 1.4, 2.4)],
                0.62,
                0.35,
                4,
                0.015,
            )
        else:
            m.oval(
                center,
                eye,
                [(-0.24, 2.55, 2.92, 0, 0.056), (1.42, 1.89, 2.27, 0, 0.04), (1.93, 0, 0, 0, 0.047)],
                8,
                0,
            )
            # A hammered point of light stays visible when the side street is in shade.
            p = center + eye @ [-0.58, 0.71, 1.8]
            m.oval(p, eye, [(0, 0.73, 0.76, 0, 0.95), (0.31, 0, 0, 0, 0.98)], 6, 0)


def body(m, center, pitch, depth, radius, height):
    m.oval(
        center,
        rotation(0, pitch),
        [
            (z * depth, w * radius, h * height, dy * height, t)
            for z, w, h, dy, t in [
                (-1, 0, 0, 0, 0.28),
                (-0.81, 0.77, 0.79, 0, 0.38),
                (-0.43, 1, 1, 0.01, 0.4),
                (0.11, 0.97, 0.96, 0, 0.47),
                (0.65, 0.75, 0.79, -0.03, 0.53),
                (1, 0, 0, 0, 0.29),
            ]
        ],
        10,
        0.14,
    )


def book(m):
    # Sharply folded covers, thick leaves and an inset engraving on each page.
    for s in SIDES:
        u = np.array([s, 0.12, -0.18])
        v = np.array([0, -0.55, 0.835])
        w = unit(np.cross(v, u)) * s
        corners = np.array([[0, 0], [1, 0], [1, 1], [0, 1]])
        rings = []
        for k, width, h, t in [
            (-2.7, 15.5, 9, 0.21),
            (-1.7, 15.5, 9, 0.38),
            (-1.55, 14.6, 8.4, 0.67),
            (0, 14.6, 8.4, 0.83),
        ]:
            p = np.array([u * a * width + v * (b * 2 - 1) * h + w * k + [0, 20, 21] for a, b in corners])
            rings.append(m.ring(p[::-s], t))
        m.loft(rings)
        a, b, c, d = rings[0]
        m.faces.extend([(a, c, b), (a, d, c)])
        ids = [m.point(q, (0.77 + 0.20 * i, 0.035 + 0.43 * j)) for q, (i, j) in zip(p, corners)]
        a, b, c, d = ids[::-s]
        m.faces.extend([(a, b, c), (a, c, d)])


def leaf(m):
    m.sweep([(12, 27, 14), (16, 36, 14), (20, 49, 11), (16, 54, 5), (10, 61, 1)], 1.7, 1.25, 5, 0.47)
    rows = []
    for i, (z, w, h) in enumerate(
        [(-20, 3, 55), (-14, 19, 61), (-4, 26, 64), (8, 26, 66), (21, 16, 65), (33, 1, 60)]
    ):
        rows.append(
            [
                m.point([x * w, h - 6 * abs(x) - x * 3, z], (0.87 + x * w * 0.0038, 0.54 + i * 0.083))
                for x in (-1, 0, 1)
            ]
        )
    for a, b in itertools.pairwise(rows):
        for j in range(2):
            m.faces.extend([(a[j], b[j], a[j + 1]), (a[j + 1], b[j], b[j + 1])])


def scarf(m):
    # A single winter scarf, inspired by the downtown red-scarf photograph.
    rows = []
    for h, r, t in [(26, 12, 0.18), (28, 14, 0.45), (32, 14, 0.69), (34, 11.5, 0.78)]:
        rows.append(
            [
                m.point([r * sin(a), h + 1.6 * sin(a), r * cos(a) + 1], (0.048 + 0.018 * sin(a), t))
                for a in np.arange(10) * tau / 10
            ]
        )
    m.loft(rows)
    ends = []
    for x, y, z, t in [(8, 32, 10, 0.4), (11, 29, 11, 0.69), (12, 20, 12, 0.56), (16, 12, 10, 0.40)]:
        ends.append([m.point([x + a, y, z - a * 0.49], (0.05 + a * 0.01, t)) for a in (-3, 3)])
    for (a, b), (c, d) in itertools.pairwise(ends):
        m.faces.extend([(a, b, c), (c, b, d)])


def sculpt(i):
    m = Cast()
    # Crouching, sitting and stretching change the sweep of the back and
    # where the weight rests. Keep pads and tail curves in ground space.
    if i in (1, 5, 7):
        body(m, (0, 20, -2), 73, 22, 14, 14)
        for s in SIDES:
            m.paw((s * 8, 8, -8), (s * 10, 1, 14), 4.9, 0.67)
        if i == 1:
            face(m, (0, 39, 6), (-7, -14, 7))
            book(m)
            for s in SIDES:
                m.paw((s * 8, 24, 2), (s * 14, 21, 21), 3.9)
        elif i == 5:
            face(m, (0, 40, 5), (-18, 11, -10))
            m.paw((8, 25, 1), (16, 34, 15), 4.2)
            m.paw((-8, 24, 4), (-2, 28, 16), 3.8)
            leaf(m)
        else:
            face(m, (0, 41, 4), (-24, 12, 7))
            for s in SIDES:
                m.paw((s * 9, 24, 2), (s * 2, 25, 17), 4.35)
        path = [
            (0, 11, -11),
            (1, 5, -19),
            (7, 2, -25),
            (16, 2, -28),
            (24, 2, -25),
            (29, 2, -18),
            (30, 2, -9),
            (27, 2, -4),
        ]
        if i == 5:
            path = [(-x, y, z) for x, y, z in path]
    elif i == 2:
        body(m, (0, 12, -6), -6, 21, 16, 13)
        face(m, (4, 12, 13), (-42, 0, 12), fold=10)
        for s in SIDES:
            m.paw((s * 9, 9, -13), (s * 13, 2, 4), 4.5)
            m.paw((s * 6, 9, 5), (s * 6 + 5, 2, 21), 3.5)
        path = [
            (-1, 8, -21),
            (-12, 4, -24),
            (-19, 2, -17),
            (-21, 2, -5),
            (-21, 2, 8),
            (-18, 2, 19),
            (-9, 2, 26),
            (2, 2, 28),
            (12, 2, 26),
            (19, 3, 21),
        ]
    elif i == 3:
        body(m, (0, 19, 1), 45, 24, 14, 14)
        face(m, (0, 37, 19), (-12, 16, 9))
        for s in SIDES:
            m.paw((s * 8, 10, -13), (s * 11, 1, 1), 5)
            m.paw((s * 7, 24, 8), (s * 8, 30, 34), 3.7)
        path = [
            (0, 8, -15),
            (1, 5, -23),
            (3, 2, -33),
            (2, 2, -42),
            (-3, 2, -49),
            (-12, 2, -52),
            (-20, 2, -49),
            (-24, 2, -43),
        ]
    elif i == 4:
        body(m, (0, 13, 0), 8, 23, 14, 13)
        face(m, (2, 21, 21), (32, 16, -11))
        for s in SIDES:
            m.paw((s * 9, 10, -15), (s * 12, 1, 1), 4.6)
        m.paw((-8, 14, 10), (-8, 1, 25), 3.7)
        m.paw((8, 14, 10), (11, 12, 30), 3.6)
        path = [
            (0, 7, -18),
            (-1, 3, -27),
            (2, 2, -39),
            (8, 2, -47),
            (19, 2, -51),
            (28, 2, -47),
            (31, 3, -40),
            (28, 4, -34),
        ]
    elif i == 6:
        body(m, (0, 14, 0), -6, 26, 14, 12)
        face(m, (0, 17, 24), (-14, 4, -5), fold=12)
        m.paw((-8, 10, -12), (-10, 7, -36), 4.8)
        m.paw((9, 12, -13), (11, 1, -4), 5)
        m.paw((-7, 13, 12), (-9, 1, 38), 3.5)
        m.paw((7, 12, 10), (8, 8, 24), 3.5)
        path = [
            (0, 13, -20),
            (0, 9, -29),
            (4, 6, -39),
            (5, 5, -47),
            (2, 6, -56),
            (-4, 10, -64),
            (-9, 12, -70),
        ]
    elif i == 8:
        body(m, (0, 11, -3), -7, 24, 15, 11)
        face(m, (1, 11, 20), (-18, -2, -10), sleep=True, fold=22)
        for s in SIDES:
            m.paw((s * 8, 8, -17), (s * 12, 1, 0), 4)
            m.paw((s * 6, 8, 8), (s * 6, 2, 35), 3.5)
        path = [
            (0, 7, -20),
            (0, 3, -29),
            (4, 2, -36),
            (12, 2, -38),
            (19, 2, -34),
            (23, 2, -24),
            (22, 2, -12),
            (18, 2, -1),
            (17, 2, 11),
            (21, 2, 17),
        ]
    elif i == 9:
        body(m, (0, 17, -13), 36, 21, 14, 14)
        face(m, (0, 27, 5), (9, -29, 13))
        for s in SIDES:
            m.paw((s * 9, 11, -19), (s * 11, 1, -6), 4.8)
            m.paw((s * 7, 17, -5), (s * 8, -0.5, 4), 3.6)
        path = [
            (0, 9, -22),
            (-3, 4, -29),
            (-10, 2, -32),
            (-15, 2, -29),
            (-17, 2, -22),
            (-16, 2, -16),
            (-13, 2, -11),
        ]
    else:
        raise ValueError(i)
    tip = np.array(path[-1])
    path.insert(-1, tip + 0.1 * (np.array(path[-2]) - tip))
    m.sweep(path, 2.65, 1.0)
    if i == 7:
        scarf(m)
    return m


def streams(m, bounds):
    vertices = np.array(m.vertices)
    # Match each original footprint exactly, including the buried portion.
    pos = vertices[:, :3] * [1, 1, -1]
    uv = vertices[:, 3:]
    tri = np.array(m.faces)[:, ::-1]
    lo, hi = bounds
    pos = (lo + (hi - lo) * (pos - pos.min(0)) / np.ptp(pos, axis=0)).astype("<f4")
    assert np.array_equal([pos.min(0), pos.max(0)], bounds)
    a, b, c = pos[tri].transpose(1, 0, 2)
    normals = np.zeros_like(pos)
    cross = np.cross(b - a, c - a)
    assert np.linalg.norm(cross, axis=1).min() > 1e-10
    for ids in tri.T:
        np.add.at(normals, ids, unit(cross))
    normals = unit(normals)
    tangent = unit(np.cross(normals, np.where(abs(normals[:, 1:2]) > 0.95, Z, Y)))
    assert np.all(np.sum(cross * normals[tri].mean(axis=1), axis=1) > 0)
    assert np.isfinite(normals).all() and np.isfinite(tangent).all()
    assert np.all((uv >= 0) & (uv <= 1)), (uv.min(0), uv.max(0))
    return pos, normals, uv, np.c_[tangent, np.ones(len(pos))], tri.ravel()


def build(directory):
    doc, _ = read_glb(PROPS / f"{NAME}.glb")
    buf = bytearray()
    count = 0
    assert len(doc["bufferViews"]) == len(doc["accessors"])
    for i, mesh in enumerate(doc["meshes"], 1):
        assert mesh["name"] == f"mouse_{i}"
        (primitive,) = mesh["primitives"]
        attrs = primitive["attributes"]
        position = doc["accessors"][attrs["POSITION"]]
        bounds = np.array([position["min"], position["max"]])
        m = sculpt(i)
        data = streams(m, bounds)
        print(mesh["name"], len(m.faces), "triangles", len(m.vertices), "vertices")
        count += len(m.faces)
        # The leaf pose omits tangents. Preserve that layout and let Godot
        # compute them at import as it does for the Blender file.
        ids = [attrs.get(k) for k in ("POSITION", "NORMAL", "TEXCOORD_0", "TANGENT")] + [
            primitive["indices"]
        ]
        for index, values in zip(ids, data):
            if index is None:
                continue
            accessor = doc["accessors"][index]
            view = doc["bufferViews"][accessor["bufferView"]]
            chunk = values.astype({5126: "<f4", 5123: "<u2"}[accessor["componentType"]]).tobytes()
            accessor["count"] = len(values)
            view.update(byteOffset=len(buf), byteLength=len(chunk))
            buf.extend(chunk)
            buf.extend(bytes(-len(buf) % 4))
    print("Total", count)
    assert len(doc["meshes"]) == 9 and count <= 5760
    doc["asset"]["generator"] = "Sunday Rides / Mice on Main"
    doc["buffers"][0]["byteLength"] = len(buf)
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    data = (
        struct.pack("<4sIII4s", b"glTF", 2, len(js) + len(buf) + 28, len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(buf), b"BIN\0")
        + buf
    )
    directory.mkdir(exist_ok=True, parents=True)
    paint(directory)
    install(directory / f"{NAME}.glb", data)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=PROPS)
    build(parser.parse_args().directory)
