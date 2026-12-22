"""Small indexed mesh tools for the two Sunday Rides transit vehicles.

Authoring space is metres, Z up, +Y forward. Convert once, on output.
"""

import itertools
import json
import os
import struct
import tempfile
from math import cos, pi, sin, tau
from pathlib import Path

import numpy as np

X, Y, Z = np.eye(3)
ZERO = np.zeros(3)


def atomic(path, data):
    path = Path(path)
    path.parent.mkdir(exist_ok=True, parents=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temp:
        temp.write(data)
    os.chmod(temp.name, 0o644)
    os.replace(temp.name, path)


def unit(v):
    return v / np.linalg.norm(v)


def godot(v):
    x, y, z = v
    return [float(x), float(z), float(-y)]


def frame(axis):
    # Looking from outside, screen-right and screen-up cross to the face normal.
    n = unit(np.asarray(axis))
    u = unit(np.cross(Y if abs(n[2]) > 0.99 else Z, n))
    return u, np.cross(n, u), n


def outline(w, h, r, steps):
    """Counterclockwise rounded rectangle and its exact perimeter normals."""
    if not r:
        return [(sx * w / 2, sy * h / 2, sx, sy) for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
    max_radius = min(w, h) / 2
    assert 0 < r <= max_radius + 1e-6, (w, h, r)
    points = []
    for i, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for j in range(steps + 1):
            angle = (i + j / steps) * pi / 2
            a, b = cos(angle), sin(angle)
            points.append((sx * (w / 2 - r) + a * r, sy * (h / 2 - r) + b * r, a, b))
    return points


class Mesh:
    def __init__(self, atlas, far=False):
        self.atlas = atlas
        self.far = far
        self.part = "chassis"
        self.glass = False
        self.groups = {}

    def face(self, pts, ink, ns=None, uv=None):
        """Convex polygon. The batch key keeps glass out of paint material overrides."""
        if ns is None:
            n = unit(np.cross(np.subtract(pts[1], pts[0]), np.subtract(pts[-1], pts[0])))
            ns = [n] * len(pts)
        if uv is None:
            uv = [(0.5, 0.5)] * len(pts)
        verts, ids = self.groups.setdefault((self.part, self.glass), ({}, []))
        indices = []
        for p, n, (u, v) in zip(pts, ns, uv, strict=True):
            row = (*godot(p), *godot(n), *self.atlas.uv(ink, u, v))
            indices.append(verts.setdefault(row, len(verts)))
        for j in range(1, len(pts) - 1):
            ids.append((indices[0], indices[j], indices[j + 1]))

    def join(self, a, b, ink, na=None, nb=None, loop=True):
        assert len(a) == len(b)
        for i in range(len(a) if loop else len(a) - 1):
            j = (i + 1) % len(a)
            normals = None if na is None else (na[i], na[j], nb[j], nb[i])
            self.face((a[i], a[j], b[j], b[i]), ink, normals)

    def panel(self, center, axis, w, h, ink, r=0.0, steps=4, mirror=False):
        """Single mapped face in an arbitrary plane, including rounded glass and signs."""
        u, v, n = frame(axis)
        path = outline(w, h, r, (3 if ink == "badge" else 1) if self.far else steps)
        pts = [center + u * x + v * y for x, y, _, _ in path]
        uv = [(0.5 + (-x if mirror else x) / w, 0.5 + y / h) for x, y, _, _ in path]
        self.face(pts, ink, [n] * len(pts), uv)

    def box(self, center, size, ink, r=0.0, bevel=0.0, axis=Z, steps=3):
        """Rounded extrusion with flat broad sides and independently rolled rims."""
        u, v, n = frame(axis)
        w, h, d = [abs(a) @ size for a in (u, v, n)]
        assert min(w, h, d) > 0
        if self.far:
            steps, bevel = 1, 0.0
            if r < 0.065:
                r = 0.0
        r = min(r, 0.499 * min(w, h))
        b = min(r * 0.95, bevel, d * 0.48)
        path = outline(w, h, r, steps)
        if not r:
            lo = [center + x * u + y * v - n * d / 2 for x, y, _, _ in path]
            hi = [p + n * d for p in lo]
            self.face(lo[::-1], ink)
            self.face(hi, ink)
            self.join(lo, hi, ink)
            return
        layers = [(-d / 2, 0.0, 0.0), (d / 2, 0.0, 0.0)]
        if b:
            layers = [
                (s * (d / 2 - b + b * sin(a)), b * (1 - cos(a)), s * a)
                for s in (-1, 1)
                for a in ((pi / 2, pi / 4, 0.0) if s < 0 else (0.0, pi / 4, pi / 2))
            ]
        prev = None
        for z, inset, angle in layers:
            pts = [center + u * (x - a * inset) + v * (y - c * inset) + n * z for x, y, a, c in path]
            normals = [(a * u + c * v) * cos(angle) + n * sin(angle) for _, _, a, c in path]
            if prev:
                self.join(prev[0], pts, ink, prev[1], normals)
            else:
                self.face(pts[::-1], ink, [-n] * len(pts))
            prev = pts, normals
        self.face(pts, ink, [n] * len(pts))

    def ring(self, center, axis, width, height, radius, trim, depth, ink, steps=4):
        """Open rounded window frame. Its aperture is also a real hole on the cabin side."""
        u, v, n = frame(axis)
        steps = 1 if self.far else steps
        outer = outline(width, height, 0, steps)
        inner = outline(width - 2 * trim, height - 2 * trim, radius - trim, steps)

        # Use a single square exterior loop and a rounded inner loop. The frame
        # must stay solid in profile when the door turns almost edge-on.
        def loop(path, sign):
            return [center + x * u + y * v + n * sign * depth / 2 for x, y, _, _ in path]

        self.join(loop(outer, -1), loop(outer, 1), ink)
        self.join(loop(inner, 1), loop(inner, -1), ink)
        for sign in (-1, 1):
            edge = loop(outer, sign)
            opening = loop(inner, sign)
            for i, tip in enumerate(edge):
                j = (i + 1) % 4
                start = i * (steps + 1)
                for k in range(start, start + steps):
                    self.face([tip, opening[k + 1], opening[k]][::sign], ink)
                self.face([tip, edge[j], opening[j * (steps + 1)], opening[start + steps]][::sign], ink)

    def spin(self, center, axis, profile, inks, count=20):
        """Lathed profile ordered rear to front. Radii of zero make planar end caps."""
        u, v, n = frame(axis)
        if self.far:
            count = min(count, 12)
        radial = [u * cos(i * tau / count) + v * sin(i * tau / count) for i in range(count)]
        previous = None
        for j, (z, r) in enumerate(profile):
            points = [center + n * z + a * r for a in radial] if r else []
            if j:
                ink = inks if isinstance(inks, str) else inks[j - 1]
                if not previous:
                    self.face(points[::-1], ink, [-n] * count)
                elif not points:
                    self.face(previous, ink, [n] * count)
                else:
                    z0, r0 = profile[j - 1]
                    normals = [unit(a * (z - z0) - n * (r - r0)) for a in radial]
                    self.join(previous, points, ink, normals, normals)
            previous = points

    def rod(self, a, b, r, ink, count=8):
        axis = np.subtract(b, a)
        d = np.linalg.norm(axis)
        self.spin(a, axis, [(0, 0), (0, r), (d, r), (d, 0)], ink, count)

    def pipe(self, pts, r, ink, count=8):
        """Continuous bent tube with shared miter rings and capped ends."""
        pts = np.asarray(pts)
        dirs = [unit(b - a) for a, b in itertools.pairwise(pts)]
        u = frame(dirs[0])[0]
        before = dirs[0]
        prev = None
        for i, p in enumerate(pts):
            n = unit(dirs[max(i - 1, 0)] + dirs[min(i, len(dirs) - 1)])
            # Parallel transport keeps the tube from twisting at a right-angle bend.
            u = u - (before + n) * (u @ n) / (1 + before @ n)
            before = n
            v = unit(np.cross(n, u))
            u = np.cross(v, n)
            normals = [u * cos(j * tau / count) + v * sin(j * tau / count) for j in range(count)]
            path = [p + r * a for a in normals]
            if prev:
                self.join(prev[0], path, ink, prev[1], normals)
            else:
                self.face(path[::-1], ink, [-n] * count)
            prev = path, normals
        self.face(path, ink, [n] * count)


class GLB:
    """One single-material surface per rigid part, or one skinned batch per material."""

    def __init__(self, stem):
        self.buf = bytearray()
        images = [{"uri": f"{stem}_{s}.png"} for s in ("albedo", "normal", "orm", "emissive")]
        self.doc = {
            "asset": {"version": "2.0", "generator": "Sunday Rides transit workshop"},
            "scene": 0,
            "scenes": [{"nodes": []}],
            "nodes": [],
            "meshes": [],
            "images": images,
            "textures": [{"source": i, "sampler": 0} for i in range(4)],
            "samplers": [{"wrapS": 33071, "wrapT": 33071, "magFilter": 9729, "minFilter": 9987}],
            "materials": [],
            "accessors": [],
            "bufferViews": [],
        }
        for glass in [False, True]:
            material = {
                "name": stem + ("_glass" if glass else ""),
                "pbrMetallicRoughness": {
                    "baseColorTexture": {"index": 0},
                    "metallicRoughnessTexture": {"index": 2},
                    "baseColorFactor": [1, 1, 1, 0.65 if glass else 1],
                },
                "normalTexture": {"index": 1},
                "occlusionTexture": {"index": 2},
                "emissiveTexture": {"index": 3},
                "emissiveFactor": [1, 1, 1],
            }
            if glass:
                material.update(alphaMode="BLEND", doubleSided=True)
            self.doc["materials"].append(material)

    def node(self, name, position=None, parent=None, **params):
        node = dict(name=name, **params)
        if position is not None:
            node["translation"] = godot(position)
        nodes = self.doc["nodes"]
        idx = len(nodes)
        nodes.append(node)
        if parent is None:
            self.doc["scenes"][0]["nodes"].append(idx)
        else:
            nodes[parent].setdefault("children", []).append(idx)
        return idx

    def data(self, rows, kind="VEC3", component=5126, bounds=False):
        a = np.asarray(rows, dtype={5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}[component])
        assert np.isfinite(a).all()
        views, accessors = self.doc["bufferViews"], self.doc["accessors"]
        views.append({"buffer": 0, "byteOffset": len(self.buf), "byteLength": a.nbytes})
        self.buf.extend(a.tobytes())
        self.buf.extend(b"\0" * (-len(self.buf) % 4))
        acc = {"bufferView": len(views) - 1, "componentType": component, "count": len(a), "type": kind}
        if bounds:
            acc.update(min=a.min(axis=0).tolist(), max=a.max(axis=0).tolist())
        accessors.append(acc)
        return len(accessors) - 1

    def mesh(self, name, groups, glass=False, pivot=ZERO, joints=None):
        data, indices, weights = [], [], []
        for (part, is_glass), (vertices, faces) in groups.items():
            if is_glass != glass or (not joints and part != name):
                continue
            indices.extend(np.asarray(faces) + len(data))
            data.extend(vertices.keys())
            if joints:
                weights.extend([(joints.index(part), 0, 0, 0)] * len(vertices))
        arr = np.asarray(data)
        assert np.allclose(np.linalg.norm(arr[:, 3:6], axis=1), 1, atol=0.001)
        pos = arr[:, :3] - godot(pivot)
        idx = np.asarray(indices)
        a, b, c = pos[idx].transpose(1, 0, 2)
        areas = np.linalg.norm(np.cross(b - a, c - a), axis=1)
        assert min(areas) > 1.0e-10, (name, min(areas), pos[idx[np.argmin(areas)]])
        # Panel UVs use screen-right U and down V. The flat swatches use the
        # same orthonormal frame, avoiding degenerate UV tangent generation.
        normals = arr[:, 3:6]
        up = np.tile(Y, (len(arr), 1))
        up[np.abs(normals[:, 1]) > 0.99] = -Z
        tangent = np.cross(up, normals)
        tangent /= np.linalg.norm(tangent, axis=1, keepdims=True)
        attrs = {
            "POSITION": self.data(pos, bounds=True),
            "NORMAL": self.data(normals),
            "TANGENT": self.data(np.column_stack((tangent, -np.ones(len(arr)))), "VEC4"),
            "TEXCOORD_0": self.data(arr[:, 6:], "VEC2"),
        }
        if joints:
            attrs.update(
                JOINTS_0=self.data(weights, "VEC4", 5121),
                WEIGHTS_0=self.data([(1, 0, 0, 0)] * len(data), "VEC4"),
            )
        prim = {
            "attributes": attrs,
            "indices": self.data(idx.flatten(), "SCALAR", 5125 if len(data) > 65535 else 5123),
            "material": int(glass),
        }
        meshes = self.doc["meshes"]
        meshes.append({"name": name + ("_glazing" if glass else ""), "primitives": [prim]})
        return len(meshes) - 1

    def save(self, path):
        self.doc["buffers"] = [{"byteLength": len(self.buf)}]
        doc = json.dumps(self.doc, separators=(",", ":")).encode()
        doc += b" " * (-len(doc) % 4)
        header = struct.pack("<4sIIII", b"glTF", 2, len(doc) + len(self.buf) + 28, len(doc), 0x4E4F534A)
        atomic(path, header + doc + struct.pack("<I4s", len(self.buf), b"BIN\0") + self.buf)
        tris = sum(
            self.doc["accessors"][m["primitives"][0]["indices"]]["count"] // 3 for m in self.doc["meshes"]
        )
        print(path.name, tris, "triangles", len(self.doc["meshes"]), "meshes", path.stat().st_size, "bytes")
