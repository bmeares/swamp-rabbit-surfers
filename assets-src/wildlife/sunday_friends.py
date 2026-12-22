"""Build the Sunday Rides cottontail, squirrel and mallard pair.

python3 assets-src/wildlife/sunday_friends.py scratch/game/assets/v2/wildlife
Requires NumPy and Pillow. The shipped GLBs are also the rig templates. Rebuild
in a copy, then run tools/check_trail_friends.gd after import. No Blender,
external art or atlas inputs. Millimetres, +Y nose, +Z up until serialization.
"""

import argparse
import json
import struct
import tempfile
from io import BytesIO
from math import cos, pi, sin
from pathlib import Path

import numpy as np
from PIL import Image


def atomic(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as dst:
        dst.write(data)
    temp = Path(dst.name)
    temp.chmod(0o644)
    temp.replace(path)


def glb(path):
    data = path.read_bytes()
    size = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20 : 20 + size]), data[28 + size :]


def norm(v):
    return v / np.linalg.norm(v, axis=-1, keepdims=True)


def rgb(color):
    return np.array(tuple(bytes.fromhex(color))) if isinstance(color, str) else color


def mix(a, b, t):
    return rgb(a) + (rgb(b) - rgb(a)) * np.clip(t, 0, 1)[..., None]


def soft(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def spot(x, y, u, v, w, h, fade=0.45):
    return soft(((x - u) / w) ** 2 + ((y - v) / h) ** 2, 1, fade)


class Paint:
    """UVs fold around the centre plane. Leave gutters for mip filtering."""

    def __init__(self, size=512):
        self.size = size
        self.uv = {}
        self.color = np.full((size, size, 3), 125, np.uint8)
        self.orm = np.full_like(self.color, (255, 228, 0))

    def tile(self, key, rect, fn, rough=220):
        x, y, w, h = rect
        self.uv[key] = (np.array([x + 4, y + 4]) / 256, np.array([w - 8, h - 8]) / 256)
        scale = self.size // 256
        i, j, m, n = (v * scale for v in rect)
        v, u = np.mgrid[:n, :m]
        u = np.clip(((u + 0.5) / scale - 4) / (w - 8), 0, 1)
        v = np.clip(((v + 0.5) / scale - 4) / (h - 8), 0, 1)
        color = fn(u, v) if callable(fn) else rgb(fn)
        self.color[j : j + n, i : i + m] = np.clip(color, 0, 255)
        self.orm[j : j + n, i : i + m, 1] = rough

    def save(self, folder, name):
        for suffix, pixels in (("albedo", self.color), ("orm", self.orm)):
            out = BytesIO()
            Image.fromarray(pixels).save(out, format="PNG")
            atomic(folder / f"{name}_{suffix}.png", out.getvalue())


def blend(a, b, t):
    return {a: 1 - t, b: t}


class Model:
    def __init__(self, paint):
        self.paint = paint
        self.points, self.faces, self.uv, self.weights = [], [], [], []

    def loft(self, rows, sides, tile, bone, *, side=1, axis="up", shape=None):
        """Rows are x, y, z, width radius, depth radius and optional skin.
        Zero-radius ends are welded poles. 'back' sweeps toward the tail.
        """
        origin, span = self.paint.uv[tile]
        prev = []
        rows = list(rows)
        centers = np.array([r[:3] for r in rows], float)
        for k, row in enumerate(rows):
            c = centers[k]
            w, h = row[3:5]
            t = k / (len(rows) - 1)
            tangent = norm(centers[min(k + 1, len(rows) - 1)] - centers[max(k - 1, 0)])
            if axis == "up":
                a, b = np.eye(3)[:2]
            elif axis == "back":
                a, b = np.eye(3)[[0, 2]]
            elif axis == "smile":
                b = norm(np.cross(tangent, [0, 1, 0]))
                a = np.cross(b, tangent)
            elif axis == "front":
                a, b = np.eye(3)[[0, 2]]
                b = -b
            else:
                b = norm(np.cross(tangent, [1, 0, 0]))
                a = np.cross(b, tangent)
            ring = []
            for i in range(sides if w else 1):
                u = 2 * i / sides
                x, y = sin(pi * u), cos(pi * u)
                point = c + a * x * w + b * y * h
                if shape is not None:
                    point = shape(point, c, x, y, t)
                ring.append(len(self.points))
                self.points.append(point * [side, 1, 1])
                self.uv.append(origin + span * [min(u, 2 - u) if w else 0.5, t])
                self.weights.append(row[5] if len(row) > 5 else bone)
            if prev:
                for i in range(sides):
                    p = prev[i % len(prev)]
                    q = prev[(i + 1) % len(prev)]
                    r = ring[i % len(ring)]
                    s = ring[(i + 1) % len(ring)]
                    if p != q:
                        self.faces.append((p, r, q)[::side])
                    if r != s:
                        self.faces.append((q, r, s)[::side])
            prev = ring

    def oval(self, center, radius, sides, steps, tile, bone, side=1, shape=None):
        x, y, z = center
        w, d, h = radius
        rows = [
            (x, y, z - h * cos(pi * i / steps), w * r, d * r)
            for i in range(steps + 1)
            for r in [sin(pi * i / steps) if 0 < i < steps else 0]
        ]
        self.loft(rows, sides, tile, bone, side=side, shape=shape)

    def save(self, path):
        j, binary = glb(path)
        skin = j["skins"][0]
        bones = [j["nodes"][i]["name"] for i in skin["joints"]]
        limit = 2400 if path.stem.endswith("_lod1") else 6000
        assert len(self.faces) <= limit, (path, len(self.faces))
        # Keep the original rest envelope and all placement markers exactly.
        old = j["accessors"][0]
        lower, upper = np.array(old["min"]), np.array(old["max"])
        p = np.array(self.points)[:, [0, 2, 1]] * [1, 1, -1]
        p = lower + (p - p.min(axis=0)) * (upper - lower) / np.ptp(p, axis=0)
        f = np.array(self.faces)
        a, b, c = p[f].transpose(1, 0, 2)
        face_normal = norm(np.cross(b - a, c - a))
        normal = np.zeros_like(p)
        for i in range(3):
            np.add.at(normal, f[:, i], face_normal)
        normal = norm(normal)
        assert np.isfinite(normal).all()
        joints = np.zeros((len(p), 4), "u1")
        weights = np.zeros((len(p), 4), "<f4")
        for i, skinning in enumerate(self.weights):
            if isinstance(skinning, str):
                skinning = {skinning: 1}
            for k, (bone, w) in enumerate(skinning.items()):
                joints[i, k] = bones.index(bone)
                weights[i, k] = w
        assert np.allclose(weights.sum(axis=1), 1) and weights.min() >= 0
        # Replace only the six geometry views, preserving every key and bind.
        arrays = [p, normal, self.uv, joints, weights, f.flatten()]
        buf = bytearray()
        for i, view in enumerate(j["bufferViews"]):
            start, size = view.get("byteOffset", 0), view["byteLength"]
            if i < 6:
                acc = j["accessors"][i]
                assert acc["bufferView"] == i
                dtype = {5126: "<f4", 5121: "u1", 5123: "<u2"}[acc["componentType"]]
                data = np.array(arrays[i], dtype=dtype).tobytes()
                acc["count"] = len(arrays[i])
            else:
                data = binary[start : start + size]
            view.update(byteOffset=len(buf), byteLength=len(data))
            buf.extend(data)
            buf.extend(bytes(-len(buf) % 4))
        j["buffers"][0]["byteLength"] = len(buf)
        header = json.dumps(j, separators=(",", ":")).encode()
        header += b" " * (-len(header) % 4)
        parts = (
            struct.pack("<I4s", len(header), b"JSON") + header + struct.pack("<I4s", len(buf), b"BIN") + buf
        )
        atomic(path, struct.pack("<4sII", b"glTF", 2, 12 + len(parts)) + parts)
        print(path.stem, len(p), "vertices", len(f), "triangles")


def common(p):
    p.tile("eye", (0, 224, 48, 32), lambda u, t: mix("231622", "89462a", soft(t, 0.57, 0.08)), 130)
    p.tile("shine", (48, 224, 24, 32), "fffae6", 205)
    p.tile("ink", (72, 224, 24, 32), "3f2224", 210)
    p.tile("nose", (96, 224, 32, 32), lambda u, t: mix("55292c", "aa5250", t), 166)


def eye(m, side, center, angle, radius, short=False):
    # A domed cocoa iris set into the cheek, with a fixed upper catchlight.
    n = np.array([sin(angle), cos(angle), 0.05])
    a = np.array([cos(angle), -sin(angle), 0])
    c = np.array(center)

    def rotate(point, row, x, y, t):
        return c + a * point[0] + n * point[1] + [0, 0, point[2]]

    m.oval(
        (0, 0, 0),
        (radius, radius * 0.55, radius * 1.15),
        8 if short else 14,
        5 if short else 8,
        "eye",
        "head",
        side,
        rotate,
    )
    for x, y, z, r in [(-0.26, 0.475, 0.4, 0.245), (0.35, 0.45, -0.24, 0.102)][: 1 if short else 2]:
        pos = c + radius * (x * a + y * n + [0, 0, z])
        m.oval(pos, [radius * r] * 3, 6 if short else 8, 4, "shine", "head", side)


def mammal_paint(squirrel):
    p = Paint()
    common(p)
    back = "685550" if squirrel else "82412f"
    main = "9c8b7e" if squirrel else "c37a46"
    gold = "d69a63" if squirrel else "e8a260"
    bib = "ffedce"

    def face(u, t):
        cheek = spot(u, t, 0.245, 0.43, 0.32, 0.34, 0.04)
        c = mix(main, back, soft(u - 0.32 * t, 0.17, 0.78) * 0.85)
        c = mix(c, gold, cheek * 0.87)
        # Dipped cream cheek and narrower forehead blaze.
        edge = 0.47 - 0.34 * soft(u, 0.04, 0.65) + 0.03 * np.sin(12 * u)
        edge += (0.05 if squirrel else 0.126) * soft(u, 0.085, 0.0)
        if squirrel:
            edge += 0.058 * spot(u, t, 0.31, 0.405, 0.13, 0.32, 0.3)
        c = mix(c, mix("dab28d", bib, soft(t, 0.0, 0.32)), soft(t, edge + 0.023, edge - 0.02))
        c = mix(c, "ec9a78", spot(u, t, 0.338, 0.404, 0.110, 0.073, 0.1) * 0.77)
        c = mix(c, "ffe4a6", spot(u, t, 0.225, 0.671 - 0.36 * (u - 0.213), 0.061, 0.026) * 0.94)
        for x, y, w, h in [
            (0.041, 0.739, 0.021, 0.052),
            (0.102, 0.777, 0.015, 0.036),
            (0.067, 0.817, 0.011, 0.022),
        ]:
            c = mix(c, gold, spot(u, t, x, y, w, h) * (0.25 if squirrel else 0.84))
        return c

    p.tile("face", (0, 0, 148, 124), face)

    def ear(u, t):
        c = mix(main, back, 0.35 + 0.64 * soft(t, 0.60, 0.85))
        c = mix(c, "613737", soft(t, 0.74, 0.91) * 0.75)
        c = mix(c, gold, spot(u, t, 0.19, 0.53, 0.17, 0.46, 0.05))
        heart = spot(u, t, 0, 0.493, 0.238, 0.373, 0.81)
        return mix(c, mix("b45146", "ffa587", soft(t, 0.2, 0.72)), heart)

    p.tile("ear", (148, 0, 48, 124), ear)

    def coat(u, t):
        c = mix(main, back, soft(u, 0.22, 0.85) * 0.82 + soft(t, 0.5, 0.96) * 0.28)
        c = mix(c, gold, spot(u, t, 0.255, 0.40, 0.207, 0.44, 0.01) * 0.74)
        edge = 0.21 + 0.34 * soft(t, 0.48, 0.16) + 0.05 * np.sin(t * 8)
        edge -= 0.33 * soft(t, 0.55, 0.78)
        if squirrel:
            # When the body pivots upright, the front half of the underside is the bib.
            edge = 0.33 + 0.18 * soft(t, 0.65, 0.14) - 0.48 * soft(t, 0.62, 0.83)
            edge -= 0.09 * np.cos(9 * t)
        for x, y, w, h in [
            (0.65, 0.68, 0.023, 0.041),
            (0.60, 0.655, 0.017, 0.027),
            (0.68, 0.61, 0.021, 0.033),
            (0.73, 0.725, 0.013, 0.025),
            (0.64, 0.75, 0.012, 0.023),
        ]:
            c = mix(c, gold, spot(u, t, x + (t - y) * 0.42, y, w, h) * 0.45)
        return mix(c, mix("d9b896", bib, 0.45 + t), soft(u, edge + 0.055, edge - 0.04))

    p.tile("coat", (0, 124, 96, 100), coat)
    p.tile("limb", (96, 124, 62, 100), lambda u, t: mix(mix(gold, main, soft(t, 0, 0.61)), back, 0.46 * u))
    p.tile("cream", (196, 0, 60, 64), lambda u, t: mix("d6a878", bib, soft(t, 0.04, 0.62)))

    def sock(u, t):
        c = mix(mix(main, gold, t), bib, soft(t, 0.47, 0.67))
        return mix(c, "b27956", spot(u, t, 0.84, 0.8, 0.034, 0.15, 0.03) * 0.48)

    p.tile("paw", (196, 64, 60, 60), sock)
    p.tile("lock", (128, 224, 64, 32), lambda u, t: mix(main, gold, 0.61 * t))

    def brush(u, t):
        r = abs(u - 0.5) * 2
        r += 0.033 * np.sin(44 * t - 8 * r) + 0.025 * np.sin(64 * t + 11 * r)
        c = mix(back, main, 0.7 * r + 0.3 * t)
        c = mix(c, "553d38", soft(r, 0.49, 0.65) * 0.69)
        c = mix(c, "f7dbaf", soft(r, 0.48 + 0.055 * np.sin(t * 24), 0.76))
        for x, y, w, h in [
            (0.32, 0.57, 0.037, 0.08),
            (0.39, 0.62, 0.027, 0.058),
            (0.35, 0.70, 0.023, 0.05),
            (0.65, 0.33, 0.045, 0.086),
            (0.58, 0.4, 0.029, 0.056),
            (0.65, 0.46, 0.028, 0.048),
        ]:
            c = mix(c, "f3c990", spot(u, t, x - 0.39 * (t - y), y, w, h, 0.2) * 0.54)
        return mix(c, "ffebc7", soft(t, 0.78, 0.98))

    p.tile("brush", (158, 124, 98, 100), brush)
    p.tile(
        "cotton",
        (192, 224, 64, 32),
        lambda u, t: mix("ffefd3", "be865c", soft(t, 0.59 + 0.07 * np.cos(13 * u), 0.92)),
    )
    return p


def mammal_face(m, squirrel):
    start = len(m.points)
    # Broad, low cheeks with a short projecting bridge between them.
    profile = [
        (122, 105, 0, 0),
        (123, 108, 25, 28),
        (122, 114, 44, 43),
        (120, 124, 56, 54),
        (118, 137, 65, 61),
        (116, 150, 69, 64),
        (114, 163, 68, 62),
        (112, 177, 64, 59),
        (110, 191, 59, 53),
        (108, 203, 50, 46),
        (107, 212, 38, 34),
        (106, 217, 21, 20),
        (106, 219, 0, 0),
    ]

    def cheeks(p, c, x, y, t):
        p[1] += max(y, 0) ** 6 * 5 * np.exp(-(((t - 0.375) / 0.135) ** 2))
        return p

    m.loft([(0, y, z, w, h) for y, z, w, h in profile], 28, "face", "head", shape=cheeks)
    for s in (-1, 1):
        eye(m, s, (41, 163.3, 165), 0.63, 12.7)
        # Smile follows both muzzle pads.
        m.oval((10, 173, 139), (16.2, 11.1, 11.3), 16, 8, "cream", "head", s)
        m.loft(
            [
                (0, 182.9, 140, 0, 0),
                (0.6, 183.2, 137.7, 1.26, 1.26),
                (3.5, 183.6, 135.6, 1.33, 1.33),
                (6, 184, 134.6, 1.3, 1.3),
                (9, 183.8, 134, 1.34, 1.34),
                (12, 183.85, 134.75, 1.24, 1.24),
                (14, 183.6, 136.0, 1.12, 1.12),
                (16, 183, 138.2, 0, 0),
            ],
            8,
            "ink",
            "head",
            side=s,
            axis="smile",
        )
    m.loft(
        [
            (0, 183, 142, 0, 0),
            (0, 183, 144, 4, 3.9),
            (0, 183, 148, 8.1, 6),
            (0, 183, 151, 7.7, 5.5),
            (0, 182, 153, 5, 4),
            (0, 181, 154, 0, 0),
        ],
        16,
        "ink" if squirrel else "nose",
        "head",
    )
    m.oval((0, 183, 141), (1.48, 1.58, 5.0), 8, 4, "ink", "head")
    # Swept forelock.
    # A bent, rounded lock in front of the near ear and a shorter echo.
    for x, y, z, h in [(-12, 124, 205, 24), (4, 122, 205, 20)]:
        m.loft(
            [
                (x, y, z - 8, 0, 0),
                (x, y, z, 12, 14),
                (x, y, z + 10, 12, 12),
                (x + 2, y - 2, z + h - 6, 10, 11),
                (x + 6, y - 5, z + h - 2, 7, 8),
                (x + 10, y - 9, z + h, 4, 5),
                (x + 15, y - 14, z + h + 1, 0, 0),
            ],
            12,
            "lock",
            "head",
        )
    if squirrel:
        for i in range(start, len(m.points)):
            m.points[i] = (m.points[i] - [0, 189, 160]) * [0.885, 0.844, 0.896] + [0, 159.167, 161]
    for s in (-1, 1):

        def cup(point, c, x, y, t, sign=s):
            if y > 0:
                point[1] -= y**5 * (7 if squirrel else 11) * sin(pi * t)
            point[1] -= (point[0] - c[0]) * (0.24 if sign == 1 else 0.35)
            return point

        if squirrel:
            rows = [
                (26, 102, 186, 0, 0),
                (30, 99, 196, 13, 9),
                (33, 96, 209, 16, 10),
                (37, 93, 223, 14, 9),
                (39, 91, 232, 9, 7),
                (40, 90, 236, 5, 4),
                (40, 90, 237, 0, 0),
            ]
            bone = "head"
        else:
            rows = [
                (21, 112, 197, 0, 0),
                (23, 110, 208, 12, 8),
                (25, 108, 219, 15, 9),
                (28, 105, 233, 18, 10),
                (31, 101, 248, 21, 11),
                (35, 97, 263, 21, 11),
                (38, 95, 276, 17.5, 10),
                (40, 95, 285, 11, 7),
                (40, 96, 288.5, 6, 4),
                (40, 97, 290, 0, 0),
            ]
            if s == -1:
                rows = [
                    (x + 0.352 * (z - 204), y - 0.32 * (z - 204), z - 0.192 * (z - 204), w, d)
                    for x, y, z, w, d in rows
                ]
            bone = "ear.L" if s == 1 else "ear.R"
        m.loft(rows, 20, "ear", bone, side=s, shape=cup)


def rabbit(m):
    mammal_face(m, False)
    m.loft(
        [
            (0, -19, 28, 0, 0),
            (0, -18, 31, 28, 51),
            (0, -16, 42, 51, 81),
            (0, -13, 61, 71, 102),
            (0, -12, 86, 77, 116),
            (0, -12, 116, 78, 123),
            (0, -12, 142, 73, 118),
            (0, -14, 166, 64, 103),
            (0, -25, 182, 47, 74),
            (0, -36, 192, 31, 49),
            (0, -38, 196, 0, 0),
        ],
        22,
        "coat",
        "body",
    )
    for s, label in [(1, "L"), (-1, "R")]:
        arm = "front_" + label
        wrist = arm + "_lower"
        hip = "rear_" + label
        knee = hip + "_lower"
        ankle = hip + "_paw"
        m.loft(
            [
                (30, 94, 8, 0, 0, wrist),
                (30, 94, 16, 17, 16, blend(wrist, "root", 0.13)),
                (31, 90, 31, 17, 16, wrist),
                (33, 82, 53, 20, 19, blend(arm, wrist, 0.65)),
                (34, 77, 71, 23, 24),
                (34, 70, 91, 25, 26),
                (34, 68, 112, 21, 21),
                (32, 65, 124, 0, 0),
            ],
            12,
            "limb",
            arm,
            side=s,
        )
        paw(m, s, blend(wrist, "root", 0.16), 30, 103, 21, 32, 17)
        # Single continuous fold behind the haunch, flexing at the hock.
        m.loft(
            [
                (49, -91, 12, 0, 0, knee),
                (49, -85, 17, 15, 14, knee),
                (49, -71, 33, 20, 19, knee),
                (49, -45, 44, 25, 25, blend(hip, knee, 0.84)),
                (49, -31, 58, 30, 39, blend(hip, knee, 0.52)),
                (49, -36, 78, 36, 52, blend(hip, knee, 0.15)),
                (48, -49, 104, 38, 61),
                (46, -60, 127, 34, 57),
                (43, -67, 145, 25, 45),
                (41, -68, 158, 0, 0),
            ],
            16,
            "limb",
            hip,
            side=s,
        )
        paw(m, s, blend(knee, ankle, 0.27), 50, -46, 21, 56, 16)
    m.loft(
        [
            (0, -130, 96, 0, 0),
            (0, -133, 98, 13, 12),
            (0, -134, 104, 24, 20),
            (0, -134, 113, 30, 26),
            (0, -132, 125, 33, 30.42),
            (0, -131, 137, 32, 30),
            (0, -130, 148, 27, 26),
            (0, -130, 157, 17, 18),
            (0, -134, 162, 8, 8),
            (0, -140, 164, 0, 0),
        ],
        20,
        "cotton",
        "tail",
    )


def paw(m, side, bone, x, y, w, d, h):
    def toes(p, c, a, b, t):
        p[2] = max(0, p[2])
        if t > 0.66:
            groove = np.exp(-(((abs(a) - 0.39) / 0.13) ** 2))
            p[1] -= d * 0.053 * groove
            p[2] -= h * 0.16 * groove
        if isinstance(bone, str) and bone.startswith("rear_") and d < 50:
            p[2] = max(0, p[2] - 0.23 * (p[0] - x) + 0.8)
        return p

    rows = [
        (x, y + d * f, h * z, w * r, h * v)
        for f, z, r, v in [
            (-1, 1, 0, 0),
            (-0.84, 1, 0.62, 0.76),
            (-0.5, 1, 0.86, 1),
            (0.04, 1, 1, 1.15),
            (0.48, 0.87, 0.98, 0.97),
            (0.8, 0.77, 0.82, 0.78),
            (0.96, 0.68, 0.49, 0.5),
            (1, 0.67, 0, 0),
        ]
    ]
    m.loft(rows, 16, "paw", bone, side=side, axis="front", shape=toes)


def squirrel(m):
    mammal_face(m, True)
    m.loft(
        [
            (0, -14, 43, 0, 0),
            (0, -14, 50, 34, 74),
            (0, -13, 62, 49, 97),
            (0, -13, 87, 60, 108),
            (0, -15, 113, 62, 115),
            (0, -15, 135, 61, 118),
            (0, -12, 152, 57, 111),
            (0, -11, 171, 46, 94),
            (0, -19, 182, 31, 67),
            (0, -31, 189, 0, 0),
        ],
        20,
        "coat",
        "body",
    )
    for side, label in [(1, "L"), (-1, "R")]:
        arm = "front_" + label
        fore = arm + "_lower"
        hip = "rear_" + label
        shin = hip + "_lower"
        m.loft(
            [
                (43, 105, 10, 0, 0, fore),
                (43, 102, 19, 12, 14, fore),
                (43, 97, 41, 16, 17, fore),
                (43, 90, 68, 18, 18, blend(arm, fore, 0.51)),
                (43, 84, 87, 20, 22),
                (42, 79, 112, 24, 26),
                (41, 75, 135, 20, 22),
                (40, 69, 151, 0, 0),
            ],
            12,
            "limb",
            arm,
            side=side,
        )
        paw(m, side, arm + "_paw", 43, 113, 13, 23, 12)
        m.loft(
            [
                (43, -70, 10, 0, 0, shin),
                (43, -76, 18, 14, 14, shin),
                (43, -94, 43, 15, 18, shin),
                (43, -110, 66, 20, 23, blend(hip, shin, 0.7)),
                (43, -106, 84, 25, 29, blend(hip, shin, 0.15)),
                (42, -92, 112, 29, 40),
                (41, -78, 139, 28, 39),
                (41, -74, 158, 22, 30),
                (40, -74, 171, 0, 0),
            ],
            14,
            "limb",
            hip,
            side=side,
        )
        paw(m, side, hip + "_paw", 43, -43, 15, 48, 12)
    # A broad ribbon of silver guard hairs traces the brush's outer edges.
    rows = [
        (-77, 133, 0, 0),
        (-102, 137, 22, 24),
        (-131, 144, 28, 31),
        (-159, 157, 33, 39),
        (-181, 174, 38, 45),
        (-197, 196, 43, 53),
        (-208, 223, 48, 59),
        (-214, 252, 51, 62),
        (-215, 281, 54, 63),
        (-210, 310, 56, 63),
        (-200, 336, 57, 63),
        (-182, 357, 56, 61),
        (-158, 370, 53, 59),
        (-131, 375, 50, 54),
        (-105, 371, 44, 48),
        (-84, 360, 37, 38),
        (-65, 346, 26, 28),
        (-51, 338, 16, 16),
        (-40, 335, 6, 7),
        (-34, 335, 0, 0),
    ]

    def weights(i):
        for k, j in enumerate((5, 9, 13)):
            if i < j + 2:
                return blend("tail" + str(k), "tail" + str(k + 1), soft(i, j - 2, j + 2))
        return "tail3"

    m.loft(
        [(0, y, z, w, d, weights(i)) for i, (y, z, w, d) in enumerate(rows)],
        18,
        "brush",
        "tail0",
        axis="curve",
    )


def duck_paint():
    p = Paint(1024)
    common(p)
    duck_tiles(p, False)
    duck_tiles(p, True)
    p.tile("feet", (128, 224, 32, 32), "df7730")
    p.tile("tail", (160, 224, 32, 32), lambda u, t: mix("242632", "fff3d8", soft(t, 0.53, 0.58)))
    p.tile("brown", (192, 224, 32, 32), "84482d")
    p.tile("curl", (224, 224, 32, 32), "262731")
    return p


def duck_tiles(p, hen):
    x, prefix = (128, "hen") if hen else (0, "drake")

    def face(u, t):
        if hen:
            c = mix("f8dba0", "c48348", soft(t, 0.32, 0.8))
            brow = 0.502 + 0.077 * soft(u, 0.22, 0.79)
            c = mix(c, "ffdc91", soft(t, brow, brow + 0.10))
            c = mix(
                c,
                "714530",
                soft(t, brow + 0.135 - 0.1 * soft(u, 0.56, 0.95), brow + 0.183 - 0.1 * soft(u, 0.56, 0.95)),
            )
            c = mix(c, "593028", soft(abs(t - brow), 0.067, 0.03) * soft(u, 0.1, 0.31) * soft(u, 0.89, 0.55))
            return mix(c, "e8a368", spot(u, t, 0.4, 0.375, 0.137, 0.079, 0.16))
        c = mix("11414a", "238363", soft(t, 0.15, 0.67))
        c = mix(c, "124044", soft(u, 0.4, 0.88) * 0.56 + soft(t, 0.68, 0.97) * 0.6)
        c = mix(c, "56ae77", spot(u, t, 0.40, 0.40, 0.22, 0.17, 0.04) * 0.83)
        for a, b in [(0.415, 0.43), (0.475, 0.454), (0.50, 0.411)]:
            c = mix(c, "93c98a", spot(u, t, a + 0.6 * (t - b), b, 0.021, 0.018))
        return c

    p.tile(prefix + "face", (x, 0, 128, 78), face)

    def collar(u, t):
        if hen:
            return mix("ad6938", "ffe1a8", soft(t - 0.25 * u, 0.25, 0.69))
        c = mix("96472e", "71302b", soft(t, 0.12, 0.5))
        c = mix(c, "ffefd4", soft(t, 0.354, 0.381))
        return mix(c, "175656", soft(t, 0.512, 0.549))

    def body(u, v):
        t = v * 20 / 12
        if hen:
            c = mix("f1cb91", "995432", soft(t, 0.10, 0.66))
            for k in range(5):
                for i in range(9):
                    a = 0.086 * i + 0.043 * (k % 2)
                    h = 0.317 + 0.099 * k + 0.022 * np.sin(i * 4 + k * 1.3)
                    # Staggered feather tips with warm ochre edges.
                    center = a + 0.14 * (t - h)
                    edge = spot(u, t, center, h, 0.038, 0.065, 0.53)
                    c = mix(c, "e8ad6b", edge * 0.58)
                    c = mix(c, "6d3825", spot(u, t, center, h + 0.024, 0.031, 0.057, 0.51) * 0.62)
        else:
            c = mix("fff0d4", "b39e88", soft(t, 0.2, 0.79))
            c = mix(c, "342832", soft(u, 0.68, 0.76) * soft(t, 0.29, 0.45))
            apron = 0.348 - 0.145 * soft(t, 0.54, 0.23) + 0.49 * soft(t, 0.67, 1.04)
            c = mix(
                c,
                mix("b15c35", "883722", soft(t, 0.40, 0.86)),
                soft(u, apron + 0.022, apron - 0.023) * soft(t, 0.27, 0.373),
            )
        return mix(c, collar(u, (20 * v - 9) / 11), soft(v, 0.50, 0.642))

    p.tile(prefix + "body", (x, 78, 128, 66), body)

    def wing(u, t):
        c = mix("cc9059" if hen else "b6a88b", "653929" if hen else "665349", t)
        c = mix(c, "3e3130", soft(t, 0.59, 0.82))
        for j in range(3):
            for k in range(4):
                a, b = 0.23 + 0.135 * k + 0.06 * (j % 2), 0.22 + 0.122 * j
                f = spot(u, t, a + 0.24 * (t - b), b, 0.058, 0.102, 0.57)
                c = mix(c, "845034" if hen else "877366", f * 0.97)
                c = mix(
                    c,
                    "ebbe80" if hen else "ead6b0",
                    spot(u, t, a + 0.24 * (t - b), b + 0.045, 0.036, 0.051, 0.62) * 0.67,
                )
        spec = t - 0.10 * (u - 0.4)
        w = soft(u, 0.28, 0.32) * soft(u, 0.90, 0.825)
        c = mix(c, "fff0d9", w * soft(spec, 0.48, 0.50) * soft(spec, 0.78, 0.76))
        return mix(
            c,
            mix("2d386e", "4368b0", soft(u, 0.36, 0.69)),
            w * soft(spec, 0.525, 0.54) * soft(spec, 0.733, 0.715),
        )

    p.tile(prefix + "wing", (x, 144, 82, 80), wing)

    def bill(u, t):
        c = mix("b5572c" if hen else "e78b25", "fe9447" if hen else "ffda5e", soft(u, 0.36, 0.78))
        if hen:
            c = mix(c, "603c32", soft(t, 0.6, 0.28) * soft(u, 0.65, 0.89))
        return mix(c, "8f4224", soft(abs(u - 0.43), 0.054, 0.016))

    p.tile(prefix + "bill", (x + 82, 144, 46, 80), bill, 177)


def mallard(m, hen, lod):
    key = "hen" if hen else "drake"

    def lathe(rows, sides, tile, bone, **kw):
        if lod and len(rows) > 9:
            rows = rows[:-1:2] + [rows[-1]]
        m.loft(rows, sides[1 if lod else 0], key + tile, bone, **kw)

    body = [
        (0, -20, 71, 0, 0),
        (0, -19, 75, 40, 86),
        (0, -18, 84, 68, 122),
        (0, -14, 99, 90, 145),
        (0, -14, 116, 103, 163),
        (0, -15, 138, 108, 175),
        (0, -12, 159, 108, 185),
        (0, -8, 177, 103, 184),
        (0, 4, 194, 96, 173),
        (0, 28, 206, 86, 150),
        (0, 56, 213, 76, 122),
        (0, 87, 217, 66, 92, blend("body", "neck", 0.18)),
        (0, 112, 223, 59, 68, blend("body", "neck", 0.41)),
        (0, 128, 232, 52, 54, blend("body", "neck", 0.84)),
        (0, 139, 245, 47, 46, blend("neck", "neck_upper", 0.19)),
        (0, 148, 257, 44, 44, blend("neck", "neck_upper", 0.5)),
        (0, 155, 270, 43, 44, blend("neck", "neck_upper", 0.81)),
        (0, 162, 285, 44, 45, "neck_upper"),
        (0, 173, 300, 42, 42, blend("neck_upper", "head", 0.46)),
        (0, 181, 316, 35, 35, "head"),
        (0, 188, 332, 0, 0, "head"),
    ]
    lathe(body, (24, 16), "body", "body")
    m.loft(
        [
            (0, -128, 162, 0, 0),
            (0, -158, 172, 49, 17),
            (0, -190, 183, 48, 14),
            (0, -218, 195, 37, 10),
            (0, -231, 201, 23, 6),
            (0, -235, 203, 0, 0),
        ],
        8 if lod else 14,
        "brown" if hen else "tail",
        "tail",
        axis="back",
    )
    if not hen:
        m.loft(
            [
                (0, -136, 177, 0, 0),
                (0, -158, 195, 14, 9),
                (0, -173, 213, 13, 9),
                (0, -172, 229, 11, 8),
                (0, -157, 237, 9, 6),
                (0, -144, 234, 6, 4),
                (0, -140, 225, 0, 0),
            ],
            6 if lod else 10,
            "curl",
            "tail",
            axis="curve",
        )
    head = [
        (0, 188, 259, 0, 0),
        (0, 191, 263, 27, 30),
        (0, 192, 271, 44, 48),
        (0, 191, 283, 56, 58),
        (0, 190, 296, 63, 64),
        (0, 189, 310, 65, 67),
        (0, 188, 324, 64, 66),
        (0, 186, 338, 60, 62),
        (0, 183, 350, 53, 56),
        (0, 182, 361, 44, 46),
        (0, 181, 369, 32, 34),
        (0, 181, 374.8, 17, 18),
        (0, 181, 376.6, 0, 0),
    ]
    lathe(head, (24, 16), "face", "head")
    for side in (1, -1):
        eye(m, side, (47, 232, 319), 0.84, 13.1, lod)
    # Flat spatula with a curved seam, flared corners and rounded nail.
    bill = [
        (0, 219, 308, 0, 0),
        (0, 234, 304, 32, 20),
        (0, 248, 300, 32, 18),
        (0, 263, 296, 28, 14),
        (0, 281, 294, 29, 11),
        (0, 296, 294, 30, 10),
        (0, 308, 294, 22, 8),
        (0, 313, 294, 12, 5),
        (0, 314, 294, 0, 0),
    ]

    def curve(p, c, x, y, t):
        p[2] += x * x * 3.8 * (1 - t)
        return p

    lathe(bill, (16, 12), "bill", "head", axis="front", shape=curve)
    # Inverse of the common folded-wing pose in float, preen and idle.
    # Sculpt against the flank, then carry the surface back to bind space.
    folded = np.array(
        [
            [-0.1327, -0.3946, -0.7584, 254.2886],
            [-0.4934, 0.0616, 0.0568, 21.571],
            [-0.0106, 0.3817, -0.6386, 339.906],
            [0, 0, 0, 1],
        ]
    )
    unfold = np.linalg.inv(folded)

    def wing(p, c, x, y, t):
        p[0] -= y * 14 * sin(t * pi)
        return (unfold @ [*p, 1])[:3]

    for s, label in [(1, "L"), (-1, "R")]:
        m.oval((13, 264, 309.6 if not lod else 308), (3.4, 5.5, 2.3), 6 if lod else 8, 4, "ink", "head", s)
        arm, tip = "wing." + label, "wingtip." + label
        rows = [
            (82, 20, 174, 0, 0),
            (83, 14, 174, 18, 24),
            (85, -1, 175, 27, 36),
            (87, -22, 176, 31, 42),
            (86, -48, 176, 31, 44),
            (83, -73, 176, 30, 42),
            (79, -99, 177, 28, 39),
            (74, -124, 179, 25, 34),
            (68, -149, 183, 21, 28),
            (60, -173, 190, 17, 21),
            (52, -196, 197, 12, 14),
            (47, -214, 204, 8, 8),
            (43, -224, 210, 0, 0),
        ]
        lathe(
            [(x, y, z, w, d, blend(arm, tip, soft(-y, 82, 145))) for x, y, z, w, d in rows],
            (16, 10),
            "wing",
            arm,
            side=s,
            axis="back",
            shape=wing,
        )
        leg, foot = "leg." + label, "foot." + label
        m.loft(
            [
                (49, -51, 7, 0, 0, foot),
                (49, -55, 12, 8, 9, foot),
                (49, -63, 46, 9, 10, blend(leg, foot, 0.56)),
                (49, -52, 79, 11, 12),
                (49, -47, 102, 0, 0),
            ],
            6 if lod else 10,
            "feet",
            leg,
            side=s,
        )
        m.loft(
            [
                (49, -70, 8, 0, 0),
                (49, -57, 9, 12, 8),
                (49, -29, 7, 20, 5),
                (49, -6, 5.5, 26, 4.23),
                (49, 1, 5, 21, 3),
                (49, 6, 5, 0, 0),
            ],
            8 if lod else 12,
            "feet",
            foot,
            side=s,
            axis="front",
        )


def build(folder, targets):
    for species in targets:
        if species in ("grey_squirrel", "swamp_rabbit"):
            paint = mammal_paint(species == "grey_squirrel")
            model = Model(paint)
            if species == "swamp_rabbit":
                rabbit(model)
            else:
                squirrel(model)
            model.save(folder / (species + ".glb"))
        else:
            paint = duck_paint()
            for hen in (False, True):
                for lod in (False, True):
                    model = Model(paint)
                    mallard(model, hen, lod)
                    name = "mallard" + ("_hen" if hen else "") + ("_lod1" if lod else "")
                    model.save(folder / (name + ".glb"))
        paint.save(folder, species)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--only", choices=["swamp_rabbit", "grey_squirrel", "mallard"])
    args = parser.parse_args()
    build(args.folder, [args.only] if args.only else ["swamp_rabbit", "grey_squirrel", "mallard"])
