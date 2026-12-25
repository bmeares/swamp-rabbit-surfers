"""Lofted, vertex-painted toys. All dimensions in metres. Local +Y is the lathe axis."""

import json
import struct
from math import cos, pi, sin, tau
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "game/games/art"
TINT = ("fffdfb", 0.75)
CREAM = "fff1ce"
OAT = "f1cf98"
HONEY = "ffbd4b"
BRASS = ("f8b74c", 0.5)
WOOD = "b86c41"
OAK = "de9454"
BARK = "784231"
INK = "392738"
TEAL = "287776"
RUST = "ce4935"
LEAF = "669e3a"
LIME = "a3c947"
Z = (0, 0, 1)
Y = (0, 1, 0)
X = (1, 0, 0)


def unit(a):
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1.0e-14)


def frame(axis, side=X):
    u = unit(np.array(axis, float))
    if abs(np.dot(u, side)) > 0.999:
        side = Z
    v = unit(np.cross(side, u))
    return np.array([np.cross(u, v), u, v])


def paint(c):
    c, a = c if isinstance(c, tuple) else (c, 1)
    return np.array([*bytes.fromhex(c), 255 * a], float)


def bake(points, normals, faces, colors):
    """Estimate occlusion from the solid angle of nearby triangles. Warm skylight ramp."""
    a, b, c = points[faces].transpose(1, 0, 2)
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1) * 0.5
    centers = (a + b + c) / 3
    reach = min(0.38, max(0.08, np.ptp(points, axis=0).max() * 0.16))
    tree = cKDTree(centers)
    occ = np.zeros(len(points))
    for start in range(0, len(points), 512):
        p = points[start : start + 512]
        dist, i = tree.query(p, k=min(80, len(centers)))
        delta = centers[i] - p[:, None]
        facing = (delta * normals[start : start + 512, None]).sum(2)
        weight = np.clip(facing / (dist + 0.0001) - 0.045, 0, 1) * np.clip(
            1 - dist / reach, 0, 1
        )
        occ[start : start + len(p)] = (
            weight * area[i] / (dist**2 + area[i] + 1.0e-9)
        ).sum(1)
    height = (points[:, 1] - points[:, 1].min()) / max(0.001, np.ptp(points[:, 1]))
    light = (
        0.9 + 0.13 * height + 0.055 * normals[:, 1] - 0.23 * (1 - np.exp(-occ * 0.5))
    )
    shade = 1 + (light[:, None] - 1) * [1.02, 1.1, 0.82]
    colors[:, :3] *= shade
    return np.clip(np.rint(colors), 0, 255).astype("u1")


class Toy:
    def __init__(self):
        self.nodes = {}
        self.node("body")

    def node(self, name, at=(0, 0, 0), parent=None):
        self.parts = []
        self.nodes[name] = (np.asarray(at), parent, self.parts)

    def grid(self, rings, color, loop=False):
        """Stitch rings, welding poles, then compute angle-weighted smooth normals."""
        r = np.asarray(rings, float)
        m, n, _ = r.shape
        p = r.reshape(-1, 3)
        cols = (
            np.tile(paint(color), (m * n, 1))
            if not isinstance(color, list)
            else np.repeat([paint(c) for c in color], n, 0)
        )
        ids = np.arange(m * n).reshape(m, n)
        for line, ring in zip(ids, r):
            if np.ptp(ring, axis=0).max() < 1.0e-8:
                line[:] = line[0]
        a = ids if loop else ids[:-1]
        b = np.roll(ids, -1, axis=0) if loop else ids[1:]
        c = np.roll(b, -1, axis=1)
        d = np.roll(a, -1, axis=1)
        f = np.stack([a, b, c, a, c, d], -1).reshape(-1, 3)
        f = f[(f[:, 0] != f[:, 1]) & (f[:, 0] != f[:, 2]) & (f[:, 1] != f[:, 2])]
        used, idx = np.unique(f.ravel(), return_inverse=True)
        self.parts.append((p[used], cols[used], idx.reshape(-1, 3)))

    def loft(
        self, at, profile, color, n=16, axis=Y, power=1, warp=None, side=X, cap=True
    ):
        """Rows are (height, radius[, depth[, x offset[, z offset]]])."""
        t = np.arange(n) * tau / n
        x, z = np.cos(t), np.sin(t)
        x, z = [np.sign(q) * np.abs(q) ** power for q in (x, z)]
        rings = []
        for i, row in enumerate(profile):
            h, w, *extra = row
            d, dx, dz = (extra + [0, 0])[:3] if extra else (w, 0, 0)
            ring = np.array([dx + x * w, np.full(n, h), dz + z * d]).T
            rings.append(warp(ring, t, i) if warp else ring)
        if cap:
            for k in (0, -1):
                if np.ptp(rings[k], axis=0).max() > 1.0e-8:
                    rings.insert(
                        0 if k == 0 else len(rings), np.tile(rings[k].mean(0), (n, 1))
                    )
                    if isinstance(color, list):
                        color = [color[0]] + color if k == 0 else color + [color[-1]]
        self.grid(np.array(rings) @ frame(axis, side) + at, color)

    def oval(self, at, r, color, n=12, m=8, axis=Y, power=1, **kwargs):
        rx, ry, rz = r if np.ndim(r) else (r, r, r)
        rows = []
        for t in np.linspace(-pi / 2, pi / 2, m + 1):
            w = cos(t) ** power if abs(t) < pi / 2 else 0
            rows.append((ry * np.sign(t) * abs(sin(t)) ** power, rx * w, rz * w))
        self.loft(at, rows, color, n, axis, power, **kwargs)

    def box(self, at, size, color, r=0.025, axis=Y, side=X, steps=2, bevel=1):
        """Rounded corners around the perimeter and a smaller bevel along each edge."""
        w, h, d = np.array(size) * 0.5
        r = min(r, w * 0.99, d * 0.99)
        b = min(h * 0.7, r * 0.8)
        t = np.concatenate(
            [np.linspace(i * pi / 2, (i + 1) * pi / 2, steps + 1) for i in range(4)]
        )
        x = np.repeat([1, -1, -1, 1], steps + 1) * (w - r)
        z = np.repeat([1, 1, -1, -1], steps + 1) * (d - r)
        rings = []
        corners = [(-h, r - b), (-h + b, r), (h - b, r), (h, r - b)]
        if bevel > 1:
            arc = [
                (h - b + b * sin(a), r - b + b * cos(a))
                for a in np.linspace(0, pi / 2, bevel + 1)
            ]
            corners = [(-y, s) for y, s in reversed(arc)] + arc
        for y, s in corners:
            rings.append(
                np.stack([x + s * np.cos(t), np.full_like(x, y), z + s * np.sin(t)], 1)
            )
        rings = (
            [np.tile([0, -h, 0], (len(t), 1))]
            + rings
            + [np.tile([0, h, 0], (len(t), 1))]
        )
        self.grid(np.array(rings) @ frame(axis, side) + at, color)

    def rod(self, a, b, r, color, n=10):
        a, b = np.array(a), np.array(b)
        h = np.linalg.norm(b - a) * 0.5
        bevel = min(h * 0.45, r * 0.24)
        self.loft(
            (a + b) * 0.5,
            [(-h, r - bevel), (-h + bevel, r), (h - bevel, r), (h, r - bevel)],
            color,
            n,
            b - a,
        )

    def tube(self, path, r, color, n=7, loop=False, side=X):
        p = np.asarray(path)
        tangents = np.roll(p, -1, axis=0) - np.roll(p, 1, axis=0)
        if not loop:
            tangents[0] = p[1] - p[0]
            tangents[-1] = p[-1] - p[-2]
        t = np.arange(n) * tau / n
        circles = np.stack([np.cos(t), np.zeros(n), np.sin(t)], 1)
        rings = []
        for a, u, radius in zip(p, tangents, np.broadcast_to(r, len(p))):
            basis = frame(u, side)
            side = basis[0]
            rings.append(a + radius * circles @ basis)
        if not loop:
            rings = [np.tile(p[0], (n, 1))] + rings + [np.tile(p[-1], (n, 1))]
        self.grid(rings, color, loop)

    def ring(self, at, r, thick, color, axis=Y, n=20, m=6):
        t = np.arange(n) * tau / n
        path = (
            np.stack([np.cos(t) * r, np.zeros(n), np.sin(t) * r], 1) @ frame(axis) + at
        )
        self.tube(path, thick, color, m, True, axis)

    def save(self, name, folder=ART):
        data = bytearray()
        views, access, meshes, nodes = [], [], [], []

        def put(a, typ, code, **kw):
            views.append({"buffer": 0, "byteOffset": len(data), "byteLength": a.nbytes})
            data.extend(a.tobytes())
            data.extend(bytes(-len(data) % 4))
            access.append(
                dict(
                    bufferView=len(views) - 1,
                    count=len(a),
                    type=typ,
                    componentType=code,
                    **kw,
                )
            )
            return len(access) - 1

        chunks = []
        count = 0
        for _, _, parts in self.nodes.values():
            for p, c, f in parts:
                chunks.append((p, c, f + count))
                count += len(p)
        p, c, f = [np.concatenate(column) for column in zip(*chunks)]
        if name.startswith("kart_"):
            assert 6000 <= len(f) <= 10000, (name, len(f))
            assert abs(p[:, 1].min()) < 1e-5
        assert len(p) == len(c) and np.isfinite(p).all()
        normals = np.zeros_like(p)
        for k in range(3):
            a, b, d = f[:, k], f[:, (k + 1) % 3], f[:, (k + 2) % 3]
            u, v = unit(p[b] - p[a]), unit(p[d] - p[a])
            angle = np.arccos(np.clip((u * v).sum(1), -1, 1))
            np.add.at(normals, a, unit(np.cross(u, v)) * angle[:, None])
        normals = unit(normals)
        assert np.min(np.linalg.norm(normals, axis=1)) > 0.99
        colors = bake(p, normals, f, c)
        i = j = 0
        roots = []
        for key, (origin, parent, parts) in self.nodes.items():
            shift = origin - self.nodes[parent][0] if parent else origin
            node = {"name": key, "translation": shift.tolist()}
            if parent:
                nodes[list(self.nodes).index(parent)].setdefault("children", []).append(
                    len(nodes)
                )
            else:
                roots.append(len(nodes))
            nodes.append(node)
            if not parts:
                continue
            end = i + sum(len(a) for a, _, _ in parts)
            last = j + sum(len(a) for _, _, a in parts)
            pos = (p[i:end] - origin).astype("<f4")
            attrs = {
                "POSITION": put(
                    pos, "VEC3", 5126, min=pos.min(0).tolist(), max=pos.max(0).tolist()
                ),
                "NORMAL": put(normals[i:end].astype("<f4"), "VEC3", 5126),
                "COLOR_0": put(colors[i:end], "VEC4", 5121, normalized=True),
            }
            assert len(pos) < 65536
            idx = put((f[j:last] - i).ravel().astype("<u2"), "SCALAR", 5123)
            node["mesh"] = len(meshes)
            meshes.append(
                {"name": key, "primitives": [{"attributes": attrs, "indices": idx}]}
            )
            i, j = end, last
        doc = {
            "asset": {"version": "2.0", "generator": "Swamp Rabbit Surfers Party"},
            "scene": 0,
            "scenes": [{"nodes": roots}],
            "nodes": nodes,
            "meshes": meshes,
            "buffers": [{"byteLength": len(data)}],
            "bufferViews": views,
            "accessors": access,
        }
        js = json.dumps(doc, separators=(",", ":")).encode()
        js += b" " * (-len(js) % 4)
        glb = (
            struct.pack(
                "<4sIII4s", b"glTF", 2, 28 + len(js) + len(data), len(js), b"JSON"
            )
            + js
            + struct.pack("<I4s", len(data), b"BIN\0")
            + data
        )
        path = folder / (name + ".glb")
        tmp = path.with_suffix(".tmp")
        tmp.write_bytes(glb)
        tmp.replace(path)
        print(name, len(f), "tris", p.min(0).round(3), p.max(0).round(3), flush=True)
