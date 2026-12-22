"""Mesh tools for the Sunday zoo and rabbit assets. Author facing +Z, export facing -Z."""

import json
import os
import struct
from io import BytesIO
from math import cos, sin, tau
from pathlib import Path
from tempfile import NamedTemporaryFile

import numpy as np
from validate_assets import read_glb

ROOT = Path(__file__).resolve().parents[1]
LANDMARKS = ROOT / "game/assets/v2/landmarks"
ZOO = "greenville_zoo_gate"
RUSTY = "rusty_the_rabbit"
ROT = np.array([-1, 1, -1])
UP = np.array([0.0, 1.0, 0.0])
FRONT = np.array([0.0, 0.0, 1.0])
RIGHT = np.array([1.0, 0.0, 0.0])


def unit(v):
    return v / np.maximum(1e-15, np.linalg.norm(v, axis=-1, keepdims=True))


def save(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write(data)
    os.chmod(tmp.name, 0o644)
    os.replace(tmp.name, path)


def png(path, im):
    out = BytesIO()
    im.save(out, format="PNG")
    save(path, out.getvalue())


class GLB:
    """Replace visual streams in place in the glTF graph. Preserve the collider payloads verbatim."""

    def __init__(self, path):
        self.doc, buf = read_glb(path)
        self.data = []
        for i, v in enumerate(self.doc["bufferViews"]):
            assert i == self.doc["accessors"][i]["bufferView"] and "byteStride" not in v
            offset = v.get("byteOffset", 0)
            self.data.append(buf[offset : offset + v["byteLength"]])
        self.parts = {m["name"]: m["primitives"][0] for m in self.doc["meshes"]}

    def arrays(self, name):
        p = self.parts[name]

        def read(i):
            a = self.doc["accessors"][i]
            return np.frombuffer(
                self.data[i], {5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]]
            ).reshape(a["count"], -1)

        return {k: read(v) for k, v in p["attributes"].items()}, read(p["indices"]).reshape(-1, 3)

    def replace(self, name, mesh, keep=None):
        p = self.parts[name]
        arrays, idx = mesh.arrays()
        if keep is not None:
            old, tri = self.arrays(name)
            used, remap = np.unique(tri[keep], return_inverse=True)
            idx = np.r_[remap.reshape(-1, 3), idx + len(used)]
            arrays = {k: np.vstack([old[k][used], new]) for k, new in arrays.items()}
        for key, i in p["attributes"].items():
            a = self.doc["accessors"][i]
            raw = arrays[key].astype("<f4")
            a["count"] = len(raw)
            if key == "POSITION":
                a["min"] = raw.min(axis=0).tolist()
                a["max"] = raw.max(axis=0).tolist()
            self.data[i] = raw.tobytes()
        a = self.doc["accessors"][p["indices"]]
        a["count"] = idx.size
        a["componentType"] = 5123 if idx.max() < 65535 else 5125
        self.data[p["indices"]] = idx.astype("<u2" if a["componentType"] == 5123 else "<u4").tobytes()
        print(name, len(idx), "tris", len(raw), "vertices")

    def write(self, path):
        buf = bytearray()
        for view, data in zip(self.doc["bufferViews"], self.data):
            view.update(byteOffset=len(buf), byteLength=len(data))
            buf.extend(data)
            buf.extend(bytes(-len(buf) % 4))
        self.doc["buffers"][0]["byteLength"] = len(buf)
        meta = json.dumps(self.doc, separators=(",", ":")).encode()
        meta += b" " * (-len(meta) % 4)
        save(
            path,
            struct.pack("<4sIII4s", b"glTF", 2, 28 + len(meta) + len(buf), len(meta), b"JSON")
            + meta
            + struct.pack("<I4s", len(buf), b"BIN\0")
            + buf,
        )


class Mesh:
    def __init__(self, regions):
        self.regions = regions
        self.vertices = []
        self.coords = []
        self.indices = []
        self.normals = []

    def face(self, points, key, uv=None, want=None, normals=None):
        v = np.asarray(points)
        if uv is None:
            uv = [(0, 1), (1, 1), (1, 0), (0, 0)][: len(v)]
        x, y, w, h = self.regions[key]
        tc = np.asarray(uv) * (w, h) + (x, y)
        start = len(self.vertices)
        n = np.cross(v[1] - v[0], v[2] - v[0])
        flip = want is not None and np.dot(n, want) < 0
        if flip:
            n = -n
        self.vertices.extend(v)
        self.coords.extend(tc)
        self.normals.extend([unit(n)] * len(v) if normals is None else normals)
        for i in range(1, len(v) - 1):
            self.indices.append(
                (start, start + i + 1, start + i) if flip else (start, start + i, start + i + 1)
            )

    def box(self, c, d, key, axes=(RIGHT, UP, FRONT), front=None, back=None, top=None):
        c = np.array(c)
        a, b, f = np.asarray(axes) * np.asarray(d)[:, None] * 0.5
        for i, j, n, k in [
            (a, b, f, front),
            (f, b, -a, None),
            (-a, b, -f, back),
            (-f, b, a, None),
            (a, -f, b, top),
            (a, f, -b, None),
        ]:
            self.face([c + n - i - j, c + n + i - j, c + n + i + j, c + n - i + j], k or key)

    def beam(self, a, b, w, d, key):
        along = unit(np.subtract(b, a))
        out = unit(np.cross(along, FRONT if abs(along[2]) < 0.95 else UP))
        self.box(
            np.add(a, b) / 2,
            (w, np.linalg.norm(np.subtract(b, a)), d),
            key,
            (out, along, np.cross(out, along)),
        )

    def rod(self, a, b, r, key, n=8, r2=None, cap=True):
        a, b = np.asarray(a), np.asarray(b)
        along = unit(b - a)
        axis = unit(np.cross(along, FRONT if abs(along[2]) < 0.95 else UP))
        side = np.cross(along, axis)
        ring = np.array([axis * cos(t * tau / n) + side * sin(t * tau / n) for t in range(n)])
        p, q = a + ring * r, b + ring * (r if r2 is None else r2)
        if not cap:
            # Share the sweep vertices around the weld, duplicating only its UV seam.
            x, y, w, h = self.regions[key]
            for j in range(n + 1):
                i = j % n
                at = len(self.vertices)
                self.vertices.extend([p[i], q[i]])
                self.normals.extend([ring[i], ring[i]])
                self.coords.extend([(x + w * j / n, y + h), (x + w * j / n, y)])
                if j:
                    self.indices.extend([(at - 2, at, at + 1), (at - 2, at + 1, at - 1)])
            return
        for j in range(n):
            i = j - 1
            self.face([p[i], p[j], q[j], q[i]], key, normals=ring[[i, j, j, i]])
            if cap:
                self.face([a, p[j], p[i]], key)
                self.face([b, q[i], q[j]], key)

    def arrays(self):
        p = np.asarray(self.vertices) * ROT
        uv = np.asarray(self.coords)
        n = unit(np.asarray(self.normals) * ROT)
        idx = np.asarray(self.indices)
        a, b = (p[idx[:, i]] - p[idx[:, 0]] for i in [1, 2])
        u, v = (uv[idx[:, i]] - uv[idx[:, 0]] for i in [1, 2])
        sign = np.sign(u[:, 0] * v[:, 1] - u[:, 1] * v[:, 0])[:, None]
        s = (a * v[:, 1:] - b * u[:, 1:]) * sign
        t = (b * u[:, :1] - a * v[:, :1]) * sign
        tan, bitan = np.zeros_like(p), np.zeros_like(p)
        for col in idx.T:
            np.add.at(tan, col, s)
            np.add.at(bitan, col, t)
        tang = unit(tan - (tan * n).sum(axis=1, keepdims=True) * n)
        handed = np.where((np.cross(n, tang) * bitan).sum(axis=1) < 0, -1, 1)
        return {"POSITION": p, "NORMAL": n, "TEXCOORD_0": uv, "TANGENT": np.c_[tang, handed]}, idx
