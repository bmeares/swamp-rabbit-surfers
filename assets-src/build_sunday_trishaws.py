"""Sunday Rides • front-bench trishaw and Greenville Bike Taxi.

python assets-src/build_sunday_trishaws.py --out <staged vehicles directory>
Uses numpy. Either the shipped GLBs or an earlier build supply the immutable
rig, bind matrices, marker nodes and shared material. Replaces only geometry.
Coordinates throughout are metres, Godot/glTF axes (+Y up, -Z forward).
"""

import argparse
import json
import math
import os
import struct
import tempfile
from functools import lru_cache
from pathlib import Path

import numpy as np

VEHICLES = Path(__file__).resolve().parents[1] / "game/assets/v2/vehicles"
LIMITS = {"trishaw": 45732, "pedicab": 2832}
X, Y, Z = np.eye(3)
TAU = math.tau
v = np.array
# Enamel, twisted cane, gum rubber and painted metal. Colours multiply the
# ivory swatch in the vehicle atlas. No new texture, sampler or draw call.
CREAM = "fff8df"
GOLD = "ffb833"
CHERRY = "ff5334"
RED = "cf2b23"
OX = "8f3021"
LEATHER = "b84c29"
SADDLE = "672f24"
PINE = "094a49"
TEAL = "078884"
DARK = "162c37"
GUM = "222533"
STEEL = "93a696"
BRASS = "fac55c"
RIM = "d9dfd1"


def unit(a):
    return a / np.linalg.norm(a, axis=-1, keepdims=True)


@lru_cache(None)
def tint(hexcode):
    rgb = np.array(list(bytes.fromhex(hexcode))) / 255
    return np.where(rgb > 0.04045, ((rgb + 0.055) / 1.055) ** 2.4, rgb / 12.92)


def read(path):
    data = path.read_bytes()
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20 : 20 + size])
    return doc, data[28 + size :]


def array(doc, raw, i):
    a = doc["accessors"][i]
    view = doc["bufferViews"][a["bufferView"]]
    w = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    return np.frombuffer(
        raw,
        {5121: "u1", 5123: "<u2", 5126: "<f4"}[a["componentType"]],
        a["count"] * w,
        view.get("byteOffset", 0) + a.get("byteOffset", 0),
    ).reshape(-1, w)


def chunk(key, data):
    return struct.pack("<I", len(data)) + key + data


def pack(doc, arrays):
    raw = bytearray()
    doc["bufferViews"] = []
    doc["accessors"] = []
    for i, arr in enumerate(arrays):
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(raw), "byteLength": arr.nbytes})
        raw.extend(arr.tobytes())
        raw.extend(b"\0" * (-len(raw) % 4))
        entry = {
            "bufferView": i,
            "componentType": {1: 5121, 2: 5123, 4: 5126}[arr.itemsize],
            "count": len(arr),
            "type": {1: "SCALAR", 2: "VEC2", 3: "VEC3", 4: "VEC4", 16: "MAT4"}[arr.shape[1]],
        }
        if i == 0:
            entry.update(min=arr.min(axis=0).tolist(), max=arr.max(axis=0).tolist())
        doc["accessors"].append(entry)
    doc["meshes"][0]["primitives"][0]["attributes"]["COLOR_0"] = 8
    doc["asset"]["generator"] = "Sunday Rides / build_sunday_trishaws.py"
    doc["buffers"][0]["byteLength"] = len(raw)
    header = json.dumps(doc, separators=(",", ":")).encode()
    body = chunk(b"JSON", header + b" " * (-len(header) % 4)) + chunk(b"BIN\0", raw)
    return struct.pack("<4sII", b"glTF", 2, len(body) + 12) + body


class Mesh:
    def __init__(self, path):
        self.doc, raw = read(path)
        skin = self.doc["skins"][0]
        self.bind = array(self.doc, raw, skin["inverseBindMatrices"])
        self.names = [self.doc["nodes"][j]["name"] for j in skin["joints"]]
        self.taxi = "wheel_front" in self.names
        self.points = []
        self.colors = []
        self.bones = []
        self.indices = []

    def add(self, points, faces, color, bone="frame", flip=False):
        p = v(points).reshape(-1, 3)
        faces = v(faces).reshape(-1, 3)
        self.indices.extend((faces[:, ::-1] if flip else faces) + len(self.points))
        self.points.extend(p)
        self.colors.extend([tint(color)] * len(p) if isinstance(color, str) else color)
        self.bones.extend([self.names.index(bone)] * len(p))

    def strip(self, rings, color, bone="frame", closed=True, flip=False, caps=False):
        rows, n, _ = np.shape(rings)
        faces = []
        for j in range(rows - 1):
            for i in range(n - int(not closed)):
                a = j * n + i
                b = j * n + (i + 1) % n
                faces.extend(((a, b, b + n), (a, b + n, a + n)))
        self.add(rings, faces, color, bone, flip)
        if caps:
            for k in [0, -1]:
                self.cap(rings[k], color if isinstance(color, str) else color[k], bone, flip ^ (k == 0))

    def cap(self, points, color, bone="frame", flip=False):
        self.add(
            points,
            [(0, i, i + 1) for i in range(1, len(points) - 1)],
            color if isinstance(color, str) else [color] * len(points),
            bone,
            flip,
        )

    def tube(self, path, r, color, bone="frame", n=None, caps=False):
        """Parallel-transport a section along the bent centre line."""
        n = n or (6 if self.taxi else 12)
        path = v(path)
        tangent = unit(np.gradient(path, axis=0))
        a = np.eye(3)[np.argmin(abs(tangent[0]))]
        ang = TAU * np.arange(n)[:, None] / n
        rings = []
        for center, t, radius in zip(path, tangent, np.broadcast_to(r, len(path))):
            b = unit(np.cross(t, a))
            a = np.cross(b, t)
            rings.append(center + radius * (np.cos(ang) * a + np.sin(ang) * b))
        self.strip(rings, color, bone, caps=caps)

    def disk(self, p, u, w, color, n=12, bone="frame"):
        a = TAU * np.arange(n)[:, None] / n
        self.cap(p + np.cos(a) * u + np.sin(a) * w, color, bone)

    def plinth(self, center, size, r, color, bevel=0, bone="frame", steps=None):
        """Rounded horizontal rectangle with an optional rolled edge."""
        x, y, z = v(size) / 2
        steps = steps or (1 if self.taxi else 5)

        def ring(h, d):
            out = []
            for i, (sx, sz) in enumerate([(1, -1), (-1, -1), (-1, 1), (1, 1)]):
                for a in np.linspace(i * TAU / 4, (i + 1) * TAU / 4, steps + 1):
                    out.append(
                        v(center)
                        + [sx * (x - r) + (r - d) * math.cos(a), h, sz * (z - r) - (r - d) * math.sin(a)]
                    )
            return out

        rows = [ring(-y + bevel, 0), ring(y - bevel, 0)]
        if bevel:
            rows = [ring(-y, bevel)] + rows + [ring(y, bevel)]
        self.strip(rows, color, bone, caps=True)

    def finish(self):
        p = np.asarray(self.points, dtype="<f4")
        # Preserve even the Blender exporter's last bit at the six extrema.
        # Reject real changes to the footprint, height or front reference.
        bounds = self.doc["accessors"][0]
        for side, edge in [("min", p.min(0)), ("max", p.max(0))]:
            assert np.allclose(edge, bounds[side], rtol=0, atol=2e-7)
            for i, target in enumerate(bounds[side]):
                p[p[:, i] == edge[i], i] = target
        idx = np.asarray(self.indices, dtype="<u2")
        a, b, c = p[idx].transpose(1, 0, 2)
        fn = unit(np.cross(b - a, c - a))
        normals = np.zeros_like(p)
        for corner in idx.T:
            np.add.at(normals, corner, fn)
        normals = unit(normals)
        # A small oblique planar unwrap within the neutral glazed tile.
        u = unit(v([0.68, 0.19, 0.71]))
        w = unit(v([-0.35, 0.93, 0.13]))
        uv = (0.875, 0.375) + 0.045 * np.column_stack((p @ u, p @ w))
        tangent = unit(u - (normals @ u)[:, None] * normals)
        hand = np.sign(np.cross(normals, tangent) @ w)
        tangent = np.column_stack((tangent, hand)).astype("<f4")
        joints = np.zeros((len(p), 4), dtype="u1")
        joints[:, 0] = self.bones
        weights = np.zeros_like(joints, dtype="<f4")
        weights[:, 0] = 1
        colors = np.asarray(self.colors, dtype="<f4")
        assert len(p) < 65536 and np.isfinite(normals).all() and len(p) == len(colors)
        return pack(
            self.doc,
            [
                p,
                normals,
                uv.astype("<f4"),
                tangent,
                joints,
                weights,
                idx.reshape(-1, 1),
                self.bind,
                colors,
            ],
        )


def wheel(g, c, r, bone):
    # The whole profile revolves with its axle, including the cream sidewalls.
    t = g.taxi
    n = 20 if t else 52
    a = TAU * np.arange(n)[:, None] / n
    radial = Y * np.cos(a) + Z * np.sin(a)
    if t:
        profile = [
            (-0.015, 0.077, BRASS),
            (-0.035, 0.05, CREAM),
            (-0.037, 0.04, GUM),
            (0, 0, GUM),
            (0.037, 0.04, GUM),
            (0.035, 0.05, CREAM),
            (0.015, 0.077, BRASS),
        ]
    else:
        profile = [
            (-0.009, 0.084, STEEL),
            (-0.017, 0.078, BRASS),
            (-0.017, 0.070, RIM),
            (-0.028, 0.066, CREAM),
            (-0.032, 0.05, CREAM),
            (-0.032, 0.047, GUM),
            (-0.032, 0.031, GUM),
            (-0.022, 0.009, GUM),
            (0, 0, DARK),
            (0.022, 0.009, GUM),
            (0.032, 0.031, GUM),
            (0.032, 0.047, GUM),
            (0.032, 0.05, CREAM),
            (0.028, 0.066, CREAM),
            (0.017, 0.070, RIM),
            (0.017, 0.078, BRASS),
            (0.009, 0.084, STEEL),
        ]
    rings = [c + x * X + (r - d) * radial for x, d, _ in profile]
    colors = [tint(col) for x, d, col in profile for _ in range(n)]
    g.strip(rings + [rings[0]], colors + colors[:n], bone)
    spokes = 8 if t else 18
    for j in range(spokes):
        b = j * TAU / spokes
        d = math.cos(b) * Y + math.sin(b) * Z
        end = c + (r - 0.071) * d
        if t:
            # Two-sided flat aero blades.
            q = np.cross(X, d)
            blade = [c - 0.012 * q, c + 0.012 * q, end + 0.006 * q, end - 0.006 * q]
            g.cap(blade, RIM, bone)
            g.cap(blade, RIM, bone, True)
        else:
            start = c + (-1) ** j * 0.021 * X + 0.023 * np.cross(X, d)
            g.tube([start, end], 0.0042, STEEL, bone, 5)
    w = 0.049 if t else (0.0315 if c[0] > 0 else 0.0455)
    g.tube([c - X * w, c + X * w], 0.045, BRASS, bone, 8 if t else 14, True)
    if t:
        for sign in [-1, 1]:
            g.disk(c + sign * X * (w + 0.0007), Y * 0.027, Z * 0.027 * sign, PINE, 8, bone)
    else:
        for sign in [-1, 1]:
            g.disk(c + sign * X * (w + 0.0005), Y * 0.028, Z * 0.028 * sign, TEAL, 14, bone)


def fender(g, c, r, bone="frame"):
    t = g.taxi
    arc = np.linspace(-1.17, 1.18 if t or c[0] else 0.94, 9 if t else 27)[:, None]
    radial = np.cos(arc) * Y + np.sin(arc) * Z
    w = 0.052 if t else 0.049
    profile = (
        [(-w, 0.026), (0, 0.059), (w, 0.026)]
        if t
        else [
            (-w, 0.024),
            (-w, 0.038),
            (-w * 0.78, 0.052),
            (0, 0.059),
            (w * 0.78, 0.052),
            (w, 0.038),
            (w, 0.024),
        ]
    )
    if not t and c[0] != 0:
        w = 0.0325
        profile = [(x * w / 0.049, d) for x, d in profile]
        c = c - X * 0.007
    rings = [c + X * x + radial * (r + d) for x, d in profile]
    g.strip(rings, CHERRY if t else TEAL, bone, False)
    if not t:
        g.strip([rings[-1], rings[0]], PINE, bone, False)
        for i in [0, -1]:
            g.cap([ring[i] for ring in rings], PINE, bone, flip=(i != 0))
            g.tube(rings[i], 0.006, GOLD, bone, 6)
        g.strip([c + X * x + radial * (r + 0.06) for x in [-0.011, 0.011]], CREAM, bone, False)


def bicycle(g):
    t = g.taxi
    offset = 0 if t else 0.22
    crank = v([0, 0.36, offset - 0.02])
    head = v([0, 0.98, offset - 0.42])
    saddle = v([0, 1.04, offset + 0.18])
    handle = head + 0.14 * Y - 0.04 * Z
    color = RED if t else TEAL
    single = v([0, 0.34, -0.67 if t else 0.68])
    bar = "handlebar"
    wheel(g, single, 0.34, "wheel_front" if t else "wheel_rear")
    for side, bone in [(1, "wheel_L"), (-1, "wheel_R")]:
        c = v([side * (0.62 if t else 0.66), 0.30, 1.12 if t else -0.86])
        wheel(g, c, 0.30, bone)
        fender(g, c, 0.30)
    axle = v([0, 0.30, 1.12 if t else -0.86])
    span = 0.62 if t else 0.66
    g.tube([axle - X * span, axle + X * span], 0.033, DARK)
    # Dropped loop frame. Keep the head tube on the steering pivot.
    neck = saddle - 0.12 * Y - 0.03 * Z
    g.tube([crank, neck], 0.035, color)
    g.tube([neck, saddle + 0.02 * Y], 0.023, BRASS)
    g.tube(
        [crank, crank + 0.06 * Y - 0.17 * Z, head - 0.31 * Y + 0.039 * Z, head - 0.10 * Y],
        [0.036, 0.043, 0.043, 0.032],
        color,
    )
    g.tube([neck, neck - 0.12 * Z - 0.068 * Y, head - 0.18 * Y + 0.15 * Z, head - 0.06 * Y], 0.022, color)
    g.tube([head - 0.14 * Y, head + 0.033 * Y], 0.041, color)
    g.tube([head, handle], 0.023, BRASS, bar)
    g.tube([handle - 0.29 * X, handle + 0.29 * X], 0.016, STEEL, bar)
    g.plinth(saddle + 0.018 * Y - 0.025 * Z, (0.18, 0.064, 0.29), 0.078, SADDLE, 0 if t else 0.019)
    g.tube([crank - 0.092 * X, crank + 0.092 * X], 0.052, DARK, "crank", 8, True)
    for s in [-1, 1]:
        lateral = s * X
        g.tube(
            [handle + 0.19 * lateral, handle + 0.307 * lateral],
            0.018,
            SADDLE,
            bar,
            n=8 if t else 12,
            caps=True,
        )
        pedal = crank + lateral * 0.145 + Y * s * 0.165
        g.tube([crank + lateral * 0.065, pedal], 0.018, BRASS, "crank")
        g.plinth(pedal, (0.11, 0.020, 0.085), 0.017, DARK, 0 if t else 0.005, "crank", 1)
        if t:
            g.tube(
                [
                    head - 0.08 * Y + 0.053 * lateral,
                    single + 0.070 * lateral + Y * 0.097 + 0.062 * Z,
                    single + 0.047 * lateral,
                ],
                [0.027, 0.022, 0.018],
                RED,
                bar,
            )
            # Twin chassis rails clear both feet of the rear passenger.
            g.tube([crank, v([s * 0.32, 0.35, 0.39]), v([s * 0.45, 0.30, 1.12])], 0.035, PINE)
        else:
            g.tube([single + 0.056 * lateral, crank + 0.055 * lateral], 0.019, PINE)
            g.tube(
                [
                    single + 0.056 * lateral,
                    neck + 0.055 * lateral - Y * 0.108 + Z * 0.043,
                    neck + 0.016 * lateral,
                ],
                0.017,
                TEAL,
            )
            g.tube(
                [
                    head - 0.12 * Y + 0.03 * lateral,
                    head - 0.426 * Y + 0.03 * lateral - 0.012 * Z,
                    head - 0.516 * Y - 0.064 * Z + 0.034 * lateral,
                    head - 0.56 * Y - 0.16 * Z + 0.145 * lateral,
                    axle + 0.49 * lateral,
                ],
                0.031,
                TEAL,
            )
            g.tube([handle + lateral * 0.18, handle + lateral * 0.21], 0.018, GOLD, bar, caps=True)
            g.tube(
                [
                    handle + lateral * 0.19,
                    handle + lateral * 0.161 - 0.07 * Y - 0.03 * Z,
                    head + 0.109 * lateral - 0.115 * Y - 0.033 * Z,
                    head + 0.04 * lateral - 0.124 * Y,
                    head - 0.109 * Y,
                ],
                0.006,
                DARK,
                bar,
                6,
            )
            g.tube(
                [handle + lateral * 0.22, handle + lateral * 0.29 - 0.032 * Y + 0.038 * Z],
                0.009,
                BRASS,
                bar,
                6,
                True,
            )
    if t:
        g.tube([head - 0.08 * Y - 0.062 * X, head - 0.08 * Y + 0.062 * X], 0.031, RED, bar, caps=True)
        # Arched front mudguard, a thin contrasting crown above the tyre.
        arc = np.linspace(-1.05, 0.86, 10)[:, None]
        radial = np.cos(arc) * Y + np.sin(arc) * Z
        g.strip(
            [single + x * X + radial * r for x, r in [(-0.05, 0.361), (0, 0.388), (0.05, 0.361)]],
            CHERRY,
            bar,
            False,
        )
        # Bullet lamp and fork crown.
        g.tube([head - 0.02 * Y, head - 0.02 * Y - 0.106 * Z], [0.035, 0.057], BRASS, bar, 8)
        g.disk(head - 0.02 * Y - 0.107 * Z, 0.046 * X, -0.046 * Y, CREAM, 8, bar)
    else:
        fender(g, single, 0.34)
        for p in [head, neck]:
            g.tube([p - 0.016 * Y, p + 0.016 * Y], 0.042, BRASS, caps=True)
        # Chain, bevelled sprocket and rear carrier with an inset tail light.
        for c, rad, b in [(crank, 0.097, "crank"), (single, 0.045, "wheel_rear")]:
            a = np.linspace(0, TAU, 32)[:, None]
            g.tube(c - 0.076 * X + rad * (np.cos(a) * Y + np.sin(a) * Z), 0.009, BRASS, b, 8)
            for i in range(5):
                ang = i * TAU / 5
                g.tube(
                    [c - 0.076 * X, c - 0.076 * X + rad * (math.cos(ang) * Y + math.sin(ang) * Z)],
                    0.009,
                    STEEL,
                    b,
                    6,
                )
        for s in [-1, 1]:
            g.tube([crank - 0.076 * X + s * 0.10 * Y, single - 0.076 * X + s * 0.048 * Y], 0.008, DARK)
            g.tube(
                [single + s * 0.051 * X, v([s * 0.085, 0.754, 0.971]), v([s * 0.085, 0.754, 0.56]), neck],
                0.011,
                BRASS,
            )
        g.plinth((0, 0.763, 0.775), (0.194, 0.032, 0.46), 0.045, SADDLE, 0.007)
        for j in range(-1, 2):
            g.plinth((0.061 * j, 0.781, 0.775), (0.056, 0.012, 0.431), 0.024, LEATHER, 0.004, steps=3)
        for zz in [0.623, 0.924]:
            g.tube(
                [
                    [-0.088, 0.751, zz],
                    [-0.103, 0.774, zz],
                    [-0.085, 0.791, zz],
                    [0, 0.791, zz],
                    [0.085, 0.791, zz],
                    [0.103, 0.774, zz],
                    [0.088, 0.751, zz],
                ],
                0.008,
                BRASS,
                n=8,
            )
        # A small enamel bell inboard of the left thumb.
        bell = handle - 0.121 * X
        g.tube([bell, bell - 0.039 * Y], 0.012, BRASS, bar)
        g.tube(
            [bell - 0.041 * Y, bell - 0.023 * Y, bell - 0.008 * Y],
            [0.038, 0.036, 0.014],
            BRASS,
            bar,
            n=16,
            caps=True,
        )
        g.plinth((0, 0.73, 0.98225168), (0.167, 0.079, 0.043), 0.019, BRASS, 0.008)
        g.plinth((0, 0.73, 1.00925168), (0.135, 0.055, 0.024), 0.011, CHERRY, 0.005)


def dogwood(g, c, u, w, size):
    """Painted four-lobed blossom, like the flowers on the riding helmets."""
    normal = unit(np.cross(u, w))
    for i in range(4):
        d = math.cos(TAU * i / 4) * u + math.sin(TAU * i / 4) * w
        across = np.cross(normal, d)
        leaf = [
            c + size * (x * d + y * across)
            for x, y in [
                (0.08, 0),
                (0.51, -0.34),
                (0.88, -0.31),
                (1, -0.13),
                (0.93, 0),
                (1, 0.13),
                (0.88, 0.31),
                (0.51, 0.34),
            ]
        ]
        g.cap(leaf, CREAM)
    g.disk(c + 0.002 * normal, 0.29 * size * u, 0.29 * size * w, GOLD, 10)


def canopy(g):
    # Barrel roof with a central skylight over the passenger. The tallest
    # seated hairstyles can exceed the Bike Taxi's 1.65 m height envelope.
    def point(i, z):
        t = i / 7 * 2 - 1
        return v([0.68 * t, 1.65 - 0.095 * (abs(t) ** 2.7 - (1 / 7) ** 2.7), z])

    for i in range(7):
        cloth = CHERRY if i % 2 == 0 else CREAM

        def panel(a, b, c, d, cloth=cloth):
            g.cap([a, c, d, b], cloth)
            g.cap([a, b, d, c], RED if cloth == CHERRY else CREAM)

        def rim(p, q, depth, cloth=cloth):
            # p to q counterclockwise as seen from above.
            ends = [p, 0.78 * p + 0.22 * q, 0.22 * p + 0.78 * q, q]
            hem = [a - depth * f * Y for f, a in zip([0.68, 0.97, 0.97, 0.68], ends)]
            g.strip([ends, hem], cloth, closed=False)
            g.strip([ends, hem], cloth, closed=False, flip=True)
            g.strip([hem, v(hem) - 0.014 * Y], GOLD, closed=False, flip=True)

        a, b = point(i, 0.483), point(i + 1, 0.483)
        c, d = point(i, 1.61), point(i + 1, 1.61)
        rim(c, d, 0.129)
        rim(b, a, 0.102)
        # Wrap the eaves around an octagonal opening.
        if i in [0, 6]:
            panel(a, b, c, d)
        else:

            def window(j, back):
                t = abs(j - 3.5) / 2.5
                return point(j, 1.021 + (0.395 if back else -0.369) * (1 - 0.45 * t**4))

            panel(a, b, window(i, False), window(i + 1, False))
            panel(window(i, True), window(i + 1, True), c, d)
    for s in [-1, 1]:
        edge = [point(0 if s < 0 else 7, z) for z in [0.483, 1.61]]
        g.strip([edge, v(edge) - 0.087 * Y], RED, closed=False, flip=(s < 0))
        g.strip([v(edge) - 0.087 * Y, v(edge) - 0.101 * Y], GOLD, closed=False, flip=(s < 0))
        g.tube([[s * 0.55, 1.54, 1.61], [s * 0.55, 1.54, 0.483]], 0.022, PINE, n=6)


def taxi_body(g):
    for s in [-1, 1]:

        def rail(path, r, col, s=s):
            g.tube([(s * x, y, z) for x, y, z in path], r, col, n=6)

        rail([(0.51, 0.33, 1.29), (0.54, 0.78, 1.41), (0.55, 1.55, 1.50)], 0.025, PINE)
        rail([(0.51, 0.47, 0.86), (0.56, 0.82, 0.86), (0.55, 1.54, 0.78)], 0.021, GOLD)
        rail([(0.52, 0.31, 0.85), (0.55, 0.71, 0.84), (0.55, 0.79, 0.90), (0.54, 0.79, 1.42)], 0.03, TEAL)
        rail([(0.59, 0.11, 0.52), (0.50, 0.11, 0.52), (0.45, 0.32, 0.70)], 0.025, PINE)
        g.plinth((s * 0.50, 0.114, 0.55), (0.264, 0.039, 0.37), 0.055, BRASS)
        g.plinth((s * 0.50, 0.136, 0.55), (0.214, 0.009, 0.316), 0.046, LEATHER)
        # The arcing fender needs stays at both ends.
        rail([(0.52, 0.35, 0.83), (0.62, 0.425, 0.816)], 0.022, PINE)
        rail([(0.52, 0.35, 1.398), (0.62, 0.425, 1.422)], 0.022, PINE)
    g.plinth((0, 0.327, 1.113), (1.12, 0.20, 0.654), 0.09, PINE, 0.033)
    g.plinth((0, 0.426, 1.113), (1.13, 0.05, 0.66), 0.098, BRASS)
    g.plinth((0, 0.47, 1.054), (1.055, 0.11, 0.57), 0.068, LEATHER, 0.027)
    g.plinth((0, 0.72, 1.366), (1.075, 0.56, 0.15), 0.073, LEATHER, 0.036)
    g.plinth((0, 0.698, 1.438), (1.119, 0.576, 0.157), 0.075, TEAL, 0.036)
    g.plinth((0, 0.97, 1.419), (1.14, 0.048, 0.185), 0.09, BRASS)
    # Coachbuilder's badge on the rear apron, visible from the ride camera.
    badge = v([0, 0.705, 1.519])
    g.disk(badge, 0.231 * X, 0.231 * Y, GOLD, 20)
    g.disk(badge + 0.002 * Z, 0.208 * X, 0.208 * Y, PINE, 20)
    dogwood(g, badge + 0.004 * Z, X, Y, 0.158)
    for s in [-1, 1]:
        for j in range(3):
            g.cap(
                [
                    badge + v([s * x, y, 0.001])
                    for x, y in [
                        (0.209, -0.035 + j * 0.052),
                        (0.46 - j * 0.045, 0.011 + j * 0.052),
                        (0.43 - j * 0.045, 0.041 + j * 0.052),
                        (0.199, -0.009 + j * 0.052),
                    ]
                ],
                CREAM,
                flip=s < 0,
            )
        p = v([s * 0.413, 0.342, 1.455])
        g.disk(p, 0.079 * X, 0.079 * Y, GOLD)
        g.disk(p + 0.002 * Z, 0.057 * X, 0.057 * Y, CHERRY)
    canopy(g)


def trishaw_body(g):
    # Low step between the wheels. The passengers' soles land at .060 m
    # (player) and .063 / .098 m (crowd), well below the front axle.
    g.plinth((0, 0.036, -1.168), (1.13, 0.042, 0.504), 0.109, TEAL, 0.011)
    g.plinth((0, 0.056, -1.167), (1.073, 0.006, 0.463), 0.097, SADDLE, 0.002)
    for j in range(-5, 6):
        g.plinth(
            (j * 0.092, 0.059, -1.165),
            (0.083, 0.006, 0.423 - 0.032 * (abs(j) == 5)),
            0.019,
            LEATHER if j % 2 else "d36b32",
            0.002,
            steps=2,
        )
    g.plinth((0, 0.392, -0.723), (1.137, 0.157, 0.558), 0.144, PINE, 0.048)
    g.plinth((0, 0.46, -0.759), (1.16, 0.071, 0.597), 0.135, TEAL, 0.022)
    g.plinth((0, 0.492, -0.756), (1.14, 0.026, 0.588), 0.105, BRASS, 0.008)
    g.plinth((0, 0.537, -0.773), (1.117, 0.106, 0.589), 0.107, LEATHER, 0.037)
    g.plinth((0, 0.554, -0.773), (1.119, 0.013, 0.593), 0.106, GOLD, 0.005)
    # Curved seat shell, contrasting welt and fluted upholstery. The back
    # sweeps away from the steering pivot and returns around both occupants.
    g.plinth((0, 0.754, -0.455), (1.16, 0.62, 0.174), 0.084, TEAL, 0.045)
    g.plinth((0, 0.807, -0.529), (1.108, 0.548, 0.165), 0.08, OX, 0.057)
    for j in range(-4, 5):
        g.plinth(
            (j * 0.119, 0.809, -0.564),
            (0.128, 0.528 - 0.006 * j * j, 0.139),
            0.061,
            LEATHER if abs(j) < 4 else OX,
            0.038,
            steps=4,
        )
    g.plinth((0, 1.05, -0.493), (1.132, 0.042, 0.223), 0.107, GOLD, 0.013)
    g.plinth((0, 1.081, -0.493), (1.131, 0.049, 0.219), 0.106, SADDLE, 0.018)
    # Rear-facing fan of cream and gilt pinstripes.
    p = v([0, 0.774, -0.366])
    for r, col in [(0.177, GOLD), (0.159, PINE)]:
        g.disk(p, r * X, r * Y, col, 40)
        p = p + 0.002 * Z
    dogwood(g, p, X, Y, 0.127)
    for s in [-1, 1]:
        for j in range(3):
            g.cap(
                [
                    p + v([s * x, y, 0])
                    for x, y in [
                        (0.165, -0.032 + j * 0.045),
                        (0.434 - j * 0.046, 0.054 + j * 0.042),
                        (0.413 - j * 0.046, 0.076 + j * 0.042),
                        (0.148, -0.011 + j * 0.045),
                    ]
                ],
                CREAM if j != 1 else GOLD,
                flip=s < 0,
            )
        # Deep coach sides cut down to meet the step. Keep the outside of
        # the shell behind the tyre, and the top rail outside the sleeves.
        # Each section specifies longitudinal position and lower and upper edges.
        profile = [
            (0.40, 0.472, 0.834),
            (0.43, 0.379, 0.916),
            (0.49, 0.34, 0.951),
            (0.56, 0.322, 0.956),
            (0.65, 0.321, 0.926),
            (0.74, 0.319, 0.889),
            (0.89, 0.31, 0.819),
            (1.018, 0.293, 0.753),
            (1.101, 0.23, 0.694),
            (1.146, 0.159, 0.599),
            (1.155, 0.076, 0.29),
            (1.22, 0.056, 0.174),
            (1.315, 0.056, 0.092),
        ]

        def flank(x, side=s, section=profile):
            return [v([[side * x, row[height], -row[0]] for row in section]) for height in (1, 2)]

        inner, outer = flank(0.552), flank(0.592)
        for rows, col, reverse in [
            (outer, TEAL, s < 0),
            (inner, PINE, s > 0),
            ([inner[0], outer[0]], PINE, s < 0),
            ([inner[1], outer[1]], TEAL, s > 0),
        ]:
            g.strip(rows, col, closed=False, flip=reverse)
        for idx in [0, -1]:
            g.cap(
                [inner[0][idx], outer[0][idx], outer[1][idx], inner[1][idx]],
                TEAL,
                flip=(idx == 0) ^ (s < 0),
            )
        g.tube((inner[1] + outer[1]) * 0.5, 0.024, BRASS, caps=True)
        g.tube(
            [[s * 0.574, h + 0.014, -d] for d, l, h in profile[:8]],
            [0.033, 0.04, 0.04, 0.04, 0.04, 0.039, 0.036, 0.027],
            SADDLE,
            caps=True,
        )
        g.tube([[s * 0.596, h - 0.061, -d] for d, l, h in profile[:9]], 0.008, CREAM, n=8, caps=True)
        g.tube([[s * 0.595, h - 0.088, -d] for d, l, h in profile[:9]], 0.005, GOLD, n=8, caps=True)
        # Brass side roundel, ruby tail lamp and forward-facing lantern.
        center = v([s * 0.599, 0.668, -0.556])
        for r, col in [(0.127, GOLD), (0.113, PINE)]:
            g.disk(center, r * Y, r * s * Z, col, 32)
            center = center + 0.002 * s * X
        dogwood(g, center, Y, s * Z, 0.092)
        for d, col in [(-1, CREAM), (1, CHERRY)]:
            mount = v([s * 0.561, 0.49, -0.756 + d * 0.410])
            g.tube(
                [mount - d * 0.066 * Z, mount, mount + 0.028 * d * Z],
                [0.049, 0.066, 0.063],
                BRASS,
                n=16,
                caps=True,
            )
            g.disk(mount + 0.029 * d * Z, 0.05 * X, d * 0.05 * Y, col, 16)
        for d in [-1, 1]:
            g.tube(
                [[s * 0.572, 0.386, -0.86 + d * 0.246], [s * 0.633, 0.432, -0.86 + d * 0.302]],
                0.017,
                GOLD,
            )


def build(path):
    g = Mesh(path)
    bicycle(g)
    (taxi_body if g.taxi else trishaw_body)(g)
    assert len(g.indices) <= LIMITS[path.stem]
    return g.finish()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=VEHICLES)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    for k in LIMITS:
        data = build(args.source / (k + ".glb"))
        output = args.out / (k + ".glb")
        with tempfile.NamedTemporaryFile(dir=args.out, delete=False) as tmp:
            tmp.write(data)
        os.chmod(tmp.name, 0o644)
        os.replace(tmp.name, output)
        print(output, len(data))


if __name__ == "__main__":
    main()
