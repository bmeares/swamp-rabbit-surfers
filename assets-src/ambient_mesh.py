"""Indexed lofts in Godot coordinates. Preserve each vehicle's authored GLB rig and skin."""

import json
import math
import struct
from pathlib import Path
from tempfile import NamedTemporaryFile

import numpy as np

from validate_assets import accessor, read_glb


def replace(path: Path, data: bytes):
    if path.exists() and path.read_bytes() == data:
        return
    with NamedTemporaryFile(dir=path.parent, delete=False) as stream:
        stream.write(data)
    Path(stream.name).chmod(0o644)
    Path(stream.name).replace(path)


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def rounded(w, h, radius, n):
    """Perimeter, CCW starting at the top of the right edge."""
    r = min(w * 0.499, h * 0.499, radius)
    return [
        (x * (w / 2 - r) + r * math.cos(a), y * (h / 2 - r) + r * math.sin(a))
        for i, (x, y) in enumerate([(1, 1), (-1, 1), (-1, -1), (1, -1)])
        for a in np.linspace(i * math.pi / 2, (i + 1) * math.pi / 2, n + 1)
    ]


# UV cells are shared with the existing linear mask, lamp map and ORM atlas.
PAINT, SEAL, TIRE, STEEL, CHROME, IVORY, BRASS, HEAD, HUB, GRILL, AMBER, GLASS, BED, RED, HILLS, WELL = range(
    16
)


class Mesh:
    def __init__(self, low):
        self.low = low
        self.vertices = []
        self.indices = []
        self.bone = 0
        self.markers = {}

    def grid(self, rows, cell, outward, uv=None, loop=False, normals=None):
        """Loft a rectangular grid. Only the horizontal direction can wrap."""
        p = np.asarray(rows, dtype=float)
        width = p.shape[1]
        du = np.roll(p, -1, axis=1) - np.roll(p, 1, axis=1) if loop else np.gradient(p, axis=1)
        dv = np.gradient(p, axis=0)
        norm = unit(np.cross(unit(du), unit(dv))) if normals is None else np.asarray(normals)
        facing = outward(p) if callable(outward) else np.asarray(outward)
        if np.sum(norm * facing) < 0:
            norm = -norm
        # The surface can turn past its original normal, e.g. a lip folded into a well.
        # Use one winding for the whole patch.
        reverse = np.sum(np.cross(du, dv) * norm) < 0
        start = len(self.vertices)
        for j, row in enumerate(p):
            for i, pt in enumerate(row):
                u, v = uv(pt, i, j) if uv else (0.12, 0.39) if cell == PAINT else (0.5, 0.5)
                assert -0.001 <= u <= 1.001 and -0.001 <= v <= 1.001, (u, v)
                tex = ((cell % 4 + 0.06 + 0.88 * u) / 4, (cell // 4 + 0.06 + 0.88 * v) / 4)
                self.vertices.append((*pt, *norm[j, i], *tex, self.bone))
                if j:
                    if not i and not loop:
                        continue
                    b = start + j * width + i
                    a = b - 1 if i else b + width - 1
                    q = (a - width, b - width, b, a)
                    if reverse:
                        q = q[::-1]
                    self.indices.extend((q[0], q[1], q[2], q[0], q[2], q[3]))

    def face(self, ring, cell, outward, uv=None):
        """Fan over a convex polygon, including gently domed medallions."""
        p = np.asarray(ring)
        center = p.mean(axis=0)
        n = unit(np.asarray(outward))
        idx = len(self.vertices)
        for i, vtx in enumerate([*p, center]):
            u, v = uv(vtx) if uv else (0.12, 0.39) if cell == PAINT else (0.5, 0.5)
            self.vertices.append(
                (*vtx, *n, (cell % 4 + 0.06 + 0.88 * u) / 4, (cell // 4 + 0.06 + 0.88 * v) / 4, self.bone)
            )
            if i < len(p):
                a, b = i, (i + 1) % len(p)
                if np.dot(np.cross(p[a] - center, p[b] - center), n) < 0:
                    a, b = b, a
                self.indices.extend((idx + a, idx + b, idx + len(p)))

    def plaque(self, center, normal, w, h, radius, layers, n=None, artwork=False):
        """A shaped inset or raised appliqué. Layers give (inset, relief, pigment)."""
        normal = unit(np.asarray(normal))
        right = unit(np.cross([0.0, 1.0, 0.0], normal))
        up = np.cross(normal, right)
        points = rounded(w, h, radius, n if n is not None else (1 if self.low else 3))
        last = None
        for inset, depth, color in layers:
            org = np.asarray(center) + normal * depth
            sx, sy = 1 - 2 * inset / w, 1 - 2 * inset / h
            ring = [org + right * x * sx + up * y * sy for x, y in points]
            if last is not None:
                self.grid([last, ring], color, normal, loop=True)
            last = ring

        def uv(p):
            u = 0.5 + np.dot(p - org, right) / (w * sx)
            v = np.dot(p - org, up) / (h * sy)
            return u, 0.195 - 0.34 * v if artwork == "plate" else 0.5 - v

        self.face(last, color, normal, uv if artwork else None)

    def tube(self, path, r, color, sides=None):
        path = np.array(path)
        dirs = unit(np.gradient(path, axis=0))
        ref = np.eye(3)[np.argmin(np.max(abs(dirs), axis=0))]
        a = unit(np.cross(dirs, ref))
        b = np.cross(dirs, a)
        sides = sides or (4 if self.low else 8)
        angles = np.arange(sides) * math.tau / sides
        normal = np.cos(angles)[:, None] * a[:, None] + np.sin(angles)[:, None] * b[:, None]
        rings = path[:, None] + r * normal
        self.grid(rings, color, normal, loop=True, normals=normal)
        self.face(rings[0], color, -dirs[0])
        self.face(rings[-1], color, dirs[-1])

    def export(self, path):
        # Use the already-importable vehicle as a template. Retain the shared texture
        # aliases, named steering pivots, inverse binds and original marker hierarchy.
        doc, old = read_glb(path)
        skin = doc["skins"][0]
        binds = accessor(doc, old, skin["inverseBindMatrices"])
        assert [doc["nodes"][i]["name"] for i in skin["joints"]] == [
            "chassis",
            "steer_front_L",
            "wheel_front_L",
            "steer_front_R",
            "wheel_front_R",
            "wheel_rear_L",
            "wheel_rear_R",
        ]
        doc["asset"]["generator"] = "Swamp Rabbit Surfers / ambient vehicles"
        doc["accessors"], doc["bufferViews"] = [], []
        buf = bytearray()

        def write(array, kind, dtype="<f4", **fields):
            values = np.asarray(array, dtype=dtype)
            i = len(doc["accessors"])
            doc["accessors"].append(
                dict(
                    bufferView=i,
                    type=kind,
                    count=len(values),
                    componentType={"<f4": 5126, "<u2": 5123, "u1": 5121}[dtype],
                    **fields,
                )
            )
            doc["bufferViews"].append(dict(buffer=0, byteOffset=len(buf), byteLength=values.nbytes))
            buf.extend(values.tobytes())
            buf.extend(bytes(-len(buf) % 4))
            return i

        data = np.array(self.vertices, dtype="<f4")
        pos, normals, uv, bone = data[:, :3], data[:, 3:6], data[:, 6:8], data[:, 8]
        # The sides and the rolled ends have separate UVs. Give coincident
        # paint vertices a common normal so the lacquer highlight flows over
        # the join. Leave hard creases alone, particularly around mirrors.
        paint = (uv < 0.25).all(axis=1)
        points, ids = np.unique(pos[paint].round(5), axis=0, return_inverse=True)
        sums = np.zeros_like(points)
        np.add.at(sums, ids, normals[paint])
        smooth = unit(sums)[ids]
        keep = (smooth * normals[paint]).sum(axis=1) > 0.9
        normals[paint] = np.where(keep[:, None], smooth, normals[paint])
        assert np.allclose(np.linalg.norm(normals, axis=1), 1, atol=0.001)
        assert len(pos) < 65536
        weights = np.zeros((len(pos), 4))
        weights[:, 0] = 1.0
        joints = weights * bone[:, None]
        # Material normal map is a flat lacquer tile. Supply an orthogonal frame
        # even on constant-UV trim, avoiding importer-generated tangent seams.
        tangent = unit(np.cross(normals, np.eye(3)[np.argmin(abs(normals), axis=1)]))
        attributes = dict(
            POSITION=write(pos, "VEC3", min=pos.min(0).tolist(), max=pos.max(0).tolist()),
            NORMAL=write(normals, "VEC3"),
            TEXCOORD_0=write(uv, "VEC2"),
            TANGENT=write(np.c_[tangent, np.ones(len(pos))], "VEC4"),
            JOINTS_0=write(joints, "VEC4", "u1"),
            WEIGHTS_0=write(weights, "VEC4"),
        )
        (prim,) = doc["meshes"][0]["primitives"]
        prim.update(attributes=attributes, indices=write(self.indices, "SCALAR", "<u2"))
        skin["inverseBindMatrices"] = write(binds, "MAT4")
        self.markers["front_reference"] = [0, 0, float(pos[:, 2].min())]
        for node in doc["nodes"]:
            if node["name"] in self.markers:
                node["translation"] = self.markers[node["name"]]
        doc["buffers"] = [dict(byteLength=len(buf))]
        js = json.dumps(doc, separators=(",", ":")).encode()
        js += b" " * (-len(js) % 4)
        glb = struct.pack("<4sIII4s", b"glTF", 2, 28 + len(js) + len(buf), len(js), b"JSON")
        replace(path, glb + js + struct.pack("<I4s", len(buf), b"BIN\0") + buf)
        return len(self.indices) // 3
