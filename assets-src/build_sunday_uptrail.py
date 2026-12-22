"""Sunday Rides • Furman, Travelers Rest and Hampton Station.

python assets-src/build_sunday_uptrail.py DIR  (v2 landmarks copy)
Use NumPy, Pillow, Shapely 2.1+ and fontTools as in build_cafe_exterior.
Start with either the original Blender exports or this script's output. We
keep the site furniture, infrastructure, collision and gameplay hierarchy.
Mesh extras record how many original triangles to retain on the next build.
Authoring frame matches the old kits, Z up, +Y towards the trail (-Z in game).

Photo studies: SC Picture Project's Furman Bell Tower, Furman Lakeside
Amphitheater, Hampton Station homepage and the Travelers Rest Monitor's
Saturday Harvest Market Scenes. No photographic textures.
"""

import argparse
import io
import json
import struct
from math import cos, pi, sin, tau
from pathlib import Path
from tempfile import NamedTemporaryFile

import build_cafe_exterior as kit
import numpy as np
from build_cafe_exterior import X, Y, Z, unit
from build_sunday_peace import gradient
from PIL import Image, ImageDraw

FURMAN = "furman_bell_tower"
DEPOT = "travelers_rest_depot"
HAMPTON = "hampton_station"
NAMES = (FURMAN, DEPOT, HAMPTON)
LIMITS = {FURMAN: (60000, 8000), DEPOT: (30000, 4000), HAMPTON: (150000, 35000)}
white, cream, ink, iron, gold, amber = (
    "ffffff",
    "ffe7b5",
    "242331",
    "35404a",
    "ffc357",
    "ee8b31",
)
green, jade, red, clay, brown, wood = (
    "174745",
    "299487",
    "cf4136",
    "a44131",
    "693835",
    "be7042",
)
signs = (-1, 1)
faces = (Y, X, -Y, -X)


def read(path):
    b = path.read_bytes()
    length = struct.unpack_from("<I", b, 12)[0]
    return json.loads(b[20 : 20 + length]), b[28 + length :]


def data(doc, b, i):
    a = doc["accessors"][i]
    v = doc["bufferViews"][a["bufferView"]]
    assert not a.get("byteOffset") and not v.get("byteStride")
    dtype = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}[a["componentType"]]
    return np.frombuffer(
        b,
        dtype,
        a["count"] * {"VEC2": 2, "VEC3": 3, "VEC4": 4, "SCALAR": 1}[a["type"]],
        v.get("byteOffset", 0),
    ).reshape(a["count"], -1)


def install(path, b):
    with NamedTemporaryFile(dir=path.parent, delete=False) as f:
        f.write(b)
    tmp = Path(f.name)
    tmp.chmod(0o644)
    tmp.replace(path)


def swatch(cell, offset=0):
    # Swatches in pixel units on a logical 2048 atlas.
    return (cell % 8 * 256 + offset, cell // 8 * 256, 256, 256)


def setup(name):
    if name == FURMAN:
        kit.tiles = {
            "white": swatch(34, 768),
            "light": swatch(25, 768),
            "lit": swatch(4, 768),
            "plaque": swatch(36, 768),
            "wash": (0, 0, 512, 2048),
        }
    elif name == DEPOT:
        kit.tiles = {
            "white": swatch(4),
            "light": swatch(11),
            "glass": swatch(28),
            "name": (0, 1024, 1024, 256),
        }
    else:
        kit.tiles = {
            k: (i % 4 * 512, i // 4 * 512, 512, 512)
            for k, i in {"white": 13, "light": 10, "glass": 11, "brick": 1}.items()
        }


class Art(kit.Mesh):
    def face(self, points, color, tex="white", uv=None):
        if tex == "white" or tex == "light" or tex == "lit":
            uv = [(0.5, 0.5)] * len(points)
        elif tex == "wash":
            uv = [
                (
                    0.5 + np.clip((p[0] if abs(p[1]) >= abs(p[0]) else p[1]) / 6.8, -0.48, 0.48),
                    1 - p[2] / 27.5,
                )
                for p in points
            ]
        super().face(points, color, tex, uv)

    def beam(self, p, q, w, h, color):
        a, b, c = kit.tangent_frame(np.subtract(q, p))
        self.box(
            np.add(p, q) / 2,
            (w, h, np.linalg.norm(np.subtract(q, p))),
            color,
            axes=(a, b, c),
        )

    def facade(self, p, n, w, h, d, color, bevel=0):
        self.box(p, (w, d, h), color, bevel=bevel, axes=(np.cross(n, Z), n, Z))

    def sign(self, p, n, w, h, tex):
        self.panel(p, w, h, tex, axis=np.cross(Z, n))

    def text(self, p, n, w, words, c, depth=0):
        kit.mesh = self
        kit.letters(words, p, w, c, axis=np.cross(Z, n), depth=depth)

    def arrays(self):
        p = np.asarray(self.points)[:, [0, 2, 1]] * [1, 1, -1]
        t = np.asarray(self.indices)
        a, b, c = p[t].transpose(1, 0, 2)
        cross = np.cross(b - a, c - a)
        normal = np.zeros_like(p)
        for i in t.T:
            np.add.at(normal, i, cross)
        normal = unit(normal)
        color = np.asarray(self.colors) * (1 - 0.12 * np.maximum(-normal[:, 1:2], 0))
        color *= 1 - 0.15 * np.exp(-np.maximum(p[:, 1:2] - 0.12, 0) * 4) * (1 - np.maximum(normal[:, 1:2], 0))
        rgba = np.column_stack((np.rint(((color + 14) / 269) ** 2.4 * 255), np.full(len(p), 255))).astype(
            "u1"
        )
        return [p, normal, np.array(self.uv) / 2048, rgba], t


def build(path, name, low):
    doc, b = read(path)
    setup(name)
    old = dict(doc)
    doc.update(accessors=[], bufferViews=[])
    out = bytearray()

    def add(array, kind, position=False, source=None):
        dt = {
            np.dtype("u1"): 5121,
            np.dtype("<u2"): 5123,
            np.dtype("<u4"): 5125,
            np.dtype("<f4"): 5126,
        }
        out.extend(bytes(-len(out) % 4))
        i = len(doc["accessors"])
        acc = {"bufferView": i, "type": kind, "componentType": dt[array.dtype], "count": len(array)}
        if position:
            acc.update(min=array.min(0).tolist(), max=array.max(0).tolist())
        if array.dtype == np.uint8:
            acc.update(normalized=True)
        if source is not None:
            acc = dict(old["accessors"][source], bufferView=i)
        doc["bufferViews"].append(
            {
                "buffer": 0,
                "byteOffset": len(out),
                "byteLength": array.nbytes,
                "target": 34963 if kind == "SCALAR" else 34962,
            }
        )
        doc["accessors"].append(acc)
        out.extend(array.tobytes())
        return i

    total = 0
    for node in doc["nodes"]:
        if "mesh" not in node:
            continue
        key = node["name"].removesuffix("_lod1")
        mesh = doc["meshes"][node["mesh"]]
        (p,) = mesh["primitives"]

        def copy(i):
            return add(data(old, b, i), old["accessors"][i]["type"], source=i)

        if key.endswith("-colonly"):
            p["attributes"] = {k: copy(i) for k, i in p["attributes"].items()}
            p["indices"] = copy(p["indices"])
            continue
        attrs = p["attributes"]
        tri = data(old, b, p["indices"]).reshape(-1, 3)
        base = mesh.get("extras", {}).get("siteTriangles")
        pos, norm, uv = [data(old, b, attrs[k]) for k in ("POSITION", "NORMAL", "TEXCOORD_0")]
        if base is None:
            tri = retain(key, pos, uv, tri)
        else:
            tri = tri[:base]
        a, c, d = pos[tri].transpose(1, 0, 2)
        tri = tri[np.linalg.norm(np.cross(c - a, d - a), axis=1) > 1e-10]
        keep, tri = np.unique(tri, return_inverse=True)
        tri = tri.reshape(-1, 3)
        col = tint(key, pos[keep], uv[keep])
        arrays = [pos[keep], norm[keep], uv[keep], col]
        mesh["extras"] = {"siteTriangles": len(tri)}
        art = Art()
        if key != "platform":  # Preserve the fitted brick ramp, only change its tint.
            PAINT[key](art, low)
        if art.indices:
            fresh, idx = art.arrays()
            arrays = [np.vstack((a, v)) for a, v in zip(arrays, fresh)]
            tri = np.vstack((tri, idx + len(keep)))
        # Pack once per surface, welding only identical corners.
        packed = np.hstack(arrays).astype("<f4")
        _, sel, idx = np.unique(packed, axis=0, return_index=True, return_inverse=True)
        idx = idx.reshape(-1)[tri]
        a, c, d = packed[sel, :3][idx].transpose(1, 0, 2)
        valid = np.linalg.norm(np.cross(c - a, d - a), axis=1) > 1e-10
        assert valid.all(), key
        p["attributes"] = {
            k: add(
                v[sel].astype("u1" if k == "COLOR_0" else "<f4"),
                "VEC" + str(v.shape[1]),
                k == "POSITION",
            )
            for k, v in zip(("POSITION", "NORMAL", "TEXCOORD_0", "COLOR_0"), arrays)
        }
        p["indices"] = add(idx.ravel().astype("<u2" if len(sel) < 65536 else "<u4"), "SCALAR")
        total += len(tri)
        print(key, len(tri), end=" ")
    print("total", total, "/", LIMITS[name][low])
    assert total <= LIMITS[name][low]
    out.extend(bytes(-len(out) % 4))
    doc["buffers"][0]["byteLength"] = len(out)
    doc["asset"]["generator"] = "build_sunday_uptrail.py"
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    install(
        path,
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(out), len(header), b"JSON")
        + header
        + struct.pack("<I4s", len(out), b"BIN\0")
        + out,
    )


def retain(key, p, uv, t):
    if key == "tower":
        return t[:0]
    x, h, z = p[t].mean(1).T
    u, v = uv[t].mean(1).T
    tile = (u * 4).astype(int) + 4 * (v * 4).astype(int)
    if key == "hampton_station":
        # Replace the warehouse glazing, battered canopy, old mural and
        # coplanar undersides of the pavers. Leave the plaza and ramp intact.
        hall = ((x < -9.1) | ((x > 11.6) & (z > -8) & (z < 58))) & (h > 0.001)
        canopy = (x < -5.6) & (x > -9.11) & (h > 0.86)
        return t[
            ~(
                hall
                | canopy
                | (
                    (h < 0.001)
                    & (np.ptp(p[t, 0], axis=1) < 0.71)
                    & (x < 4)
                    & (x > -5.5)
                    & (z > -65)
                    & (tile == 5)
                )
            )
        ]
    if key == "depot":
        # Remove the low, obstructed fascia. Re-pitch the deep eaves.
        roof = ((h > 2.34) & (np.abs(z - 1.75) > 2.35)) | (
            (h > 3.59)
            & (np.abs(x + 13.6) > 0.4)
            & (np.abs(x + 16.03) > 0.005)
            & (np.abs(x + 2.4) > 0.005)
            & (np.abs(x + 5.97) > 0.005)
        )
        nameboard = (x > -10.24) & (x < -6.56) & (h > 2.61) & (h < 3.39) & (z < -0.522) & (z > -0.61)
        return t[~(roof | nameboard)]
    return t


def tint(key, pos, uv):
    h = pos[:, 1]
    u, v = uv.T
    color = np.ones_like(pos)
    if key in ("amphitheater", "walk"):
        color *= np.array([0.86, 0.77, 0.71])
        color[h < 0.1] *= 0.79
    if key in ("market_shed", "depot", "furnishings", "platform"):
        tile = (u * 8).astype(int) + 8 * (v * 8).astype(int)
        color[tile == 3] = [0.25, 0.59, 0.98]
        color[tile == 7] = [1, 0.97, 0.81]
        color[tile == 5] = [0.6, 0.71, 0.76]
        color[tile == 2] = [1, 0.83, 0.79]
        color[tile == 0] = [1, 0.84, 0.64]
        color[tile == 8] = [0.85, 0.76, 0.67]
    if key == "hampton_station":
        tile = (u * 4).astype(int) + 4 * (v * 4).astype(int)
        color[tile == 5] = [0.69, 0.574, 0.49]
        color[tile == 7] = [0.56, 0.53, 0.5]
        color[tile == 6] = [1, 0.95, 0.89]
    return np.column_stack((np.rint(color * 255), np.full(len(pos), 255))).astype("u1")


def tower(m, low):
    # Four elevations share a stack of pierced walls, recessed reveals and
    # projecting stones. Clock and louvres live on their own planes.
    creamstone = "f3dfbf"
    ash = "b49980"

    def course(h, width, thick, c):
        m.box((0, 0, h), (width, width, thick), c, bevel=0 if low else 0.016)

    for z, w, t, c in [
        (0.075, 8, 0.15, ash),
        (0.325, 7.3, 0.35, "d6c0a5"),
        (4.99, 6.61, 0.22, creamstone),
        (8.98, 5.04, 0.14, creamstone),
        (12.98, 5.12, 0.18, white),
        (16.7, 5.12, 0.18, white),
        (20.29, 5.18, 0.22, white),
        (24.28, 5.77, 0.24, creamstone),
    ]:
        course(z, w, t, c)
    if not low:
        for z, w in [
            (4.88, 6.25),
            (8.91, 4.88),
            (12.89, 4.88),
            (16.61, 4.9),
            (20.18, 4.91),
            (24.16, 5.07),
        ]:
            course(z - 0.08, w, 0.14, ash)
            course(z - 0.21, w - 0.07, 0.13, creamstone)
            course(z + 0.16, w + 0.27, 0.06, "bca180")
    for n in faces:
        u = np.cross(Z, n)

        def point(x, y, z, u=u, n=n):
            return u * x + n * y + Z * z

        def block(x, y, z, w, d, h, c, n=n):
            m.facade(point(x, y, z), n, w, h, d, c)

        def arch(x, y, z, r, band, depth, c, segments, u=u, n=n):
            last = None
            for t in np.linspace(0, pi, segments + 1):
                a = point(x + r * cos(t), y, z + r * sin(t))
                b = a + band * (u * cos(t) + Z * sin(t))
                if last is not None:
                    p, q = last
                    m.face([p, q, b, a], c)
                    if not low:
                        m.face([q, q - n * depth, b - n * depth, b], creamstone)
                        m.face([p, a, a - n * depth, p - n * depth], ash)
                last = a, b

        for index, (base, top, r, spring, spacing, sill) in enumerate(
            [
                (0.5, 4.90, 1.23, 2.92, 0, 0.5),
                (5.1, 8.95, 0.385, 8.05, 0.68, 5.82),
                (9, 12.94, 0.385, 12, 0.68, 9.84),
                (13, 16.7, 0, 0, 0, 13),
                (16.7, 20.25, 0.48, 19.18, 0.69, 17.24),
                (20.3, 24.25, 0.56, 22.99, 0.7, 20.73),
            ]
        ):
            d = 3.1 if index == 0 else 2.36
            width = d if n[1] else d - 0.32

            def surface(a, b, c, e, d=d, index=index):
                m.face([point(x, d, z) for x, z in (a, b, c, e)], "efdcc3", "wash")
                if not low or index in (0, 4, 5):
                    m.face(
                        [point(x, d - 0.32, z) for x, z in (e, c, b, a)],
                        "ae8566",
                        "lit" if index >= 4 else "white",
                    )

            def side(a, b, d=d, n=n):
                p, q = [point(x, d, z) for x, z in (a, b)]
                m.face([p, q, q - n * 0.32, p - n * 0.32], "bba182")

            if not r:
                surface((-width, base), (width, base), (width, top), (-width, top))
                continue
            cursor = -width
            for x in [-spacing, spacing] if spacing else [0]:
                l, b = x - r, x + r
                surface((cursor, base), (l, base), (l, top), (cursor, top))
                if sill > base:
                    surface((l, base), (b, base), (b, sill), (l, sill))
                    side((l, sill), (b, sill))
                side((l, spring), (l, sill))
                side((b, sill), (b, spring))
                seg = 5 if low else 14
                a = (b, spring)
                for angle in np.linspace(0, pi, seg + 1)[1:]:
                    end = (x + r * cos(angle), spring + r * sin(angle))
                    surface(end, a, (a[0], top), (end[0], top))
                    side(a, end)
                    a = end
                cursor = b
                if index in (1, 2):
                    block(
                        x,
                        d - 0.36,
                        (sill + spring + r) / 2,
                        r * 2 + 0.04,
                        0.06,
                        spring + r - sill + 0.05,
                        ink,
                    )
                    if not low:
                        for z in np.arange(sill + 0.12, spring + 0.01, 0.16):
                            block(x, d - 0.265, z, r * 2, 0.11, 0.075, "524337")
                if not low or not index:
                    band = 0.12 if index else 0.24
                    arch(x, d + 0.13, spring, r, band, 0.15, white, seg)
                    block(
                        x,
                        d + 0.143,
                        spring + r + band * 0.5,
                        band * 1.22,
                        0.18,
                        band * 1.55,
                        creamstone,
                    )
                    for s in signs:
                        block(
                            x + s * (r + band / 2),
                            d + 0.06,
                            (sill + spring) / 2,
                            band,
                            0.125,
                            spring - sill,
                            creamstone,
                        )
                        block(
                            x + s * (r + band / 2),
                            d + 0.11,
                            spring,
                            band + 0.13,
                            0.20,
                            0.09,
                            white,
                        )
                if index and not low:
                    block(x, d + 0.04, sill - 0.04, 2 * r + 0.32, 0.23, 0.12, white)
            surface((cursor, base), (width, base), (width, top), (cursor, top))
            if index >= 4 and not low:
                block(0, d - 0.03, sill + 0.54, 3, 0.18, 0.11, white)
                for k in range(-7, 8):
                    m.rod(
                        point(k * 0.18, d - 0.03, sill),
                        point(k * 0.18, d - 0.03, sill + 0.52),
                        0.04,
                        creamstone,
                        6,
                        caps=False,
                    )
        # Fluted corner lesenes, inset lozenges, cornice dentils.
        for s in signs:
            block(2.73 * s, 3.14, 2.65, 0.72, 0.14, 4.3, creamstone)
            block(2.1 * s, 2.4, 14.65, 0.52, 0.12, 19.15, creamstone)
            if low:
                continue
            for h in (0.69, 4.54):
                block(2.72 * s, 3.18, h, 0.79, 0.23, 0.34, white)
            for h in [5.4, 8.56, 9.28, 12.52, 13.34, 16.25, 17.02, 19.83, 20.66, 23.81]:
                block(2.1 * s, 2.46, h, 0.63, 0.18, 0.19, white)
            for i in signs:
                block(2.73 * s + 0.24 * i, 3.22, 2.61, 0.045, 0.05, 3.5, ash)
            for h in [1.21, 2.92, 4.38]:
                block(s * 1.85, 3.15, h, 0.78, 0.18, 0.13, white)
            m.rod(
                point(s * 1.83, 3.20, 0.5),
                point(s * 1.83, 3.20, 2.9),
                0.185,
                creamstone,
                12,
                r2=0.148,
            )
            for h, r in [(0.62, 0.24), (0.85, 0.2), (2.74, 0.19), (2.84, 0.23)]:
                m.rod(
                    point(s * 1.83, 3.20, h - 0.055),
                    point(s * 1.83, 3.20, h + 0.055),
                    r,
                    white,
                    12,
                )
            arch(s * 1.83, 3.19, 3.76, 0.25, 0.078, 0.11, creamstone, 10)
            m.rod(point(s * 1.83, 3.11, 3.76), point(s * 1.83, 3.17, 3.76), 0.24, ash, 16)
        if not low:
            for x in np.linspace(-2.42, 2.42, 13):
                block(x, 2.56, 23.83, 0.17, 0.45, 0.28, creamstone)
            for h in (8.56, 12.54, 16.22, 19.85, 23.57):
                for x in np.linspace(-1.56, 1.56, 9):
                    arch(x, 2.43, h - 0.14, 0.12, 0.055, 0.08, white, 5)
        # Dial at ten past ten, raised gold indices, blued hands.
        c = point(0, 2.4, 14.78)
        for r, d, col, tex in [
            (1.31, 0.09, ash, "white"),
            (1.2, 0.155, ink, "white"),
            (1.118, 0.19, gold, "white"),
            (1.04, 0.209, white, "light"),
        ]:
            if low and r in (1.31, 1.118):
                continue
            m.rod(
                c + n * (d - 0.04),
                c + n * d,
                r,
                col,
                12 if low else 48,
                tex,
                caps=False,
            )
            m.face(
                [
                    c + n * d + r * (u * cos(t) + Z * sin(t))
                    for t in np.arange(12 if low else 48) * tau / (12 if low else 48)
                ],
                col,
                tex,
            )
        for i in range(12 if not low else 0):
            t = i * pi / 6
            v = Z * cos(t) + u * sin(t)
            m.beam(c + n * 0.23 + 0.78 * v, c + n * 0.23 + 0.98 * v, 0.065, 0.04, ink)
        for a, b in [(-0.98, 0.59), (1.04, 0.78)]:
            v = Z * cos(a) + u * sin(a)
            m.beam(c + 0.27 * n - 0.12 * v, c + 0.27 * n + v * b, 0.105, 0.075, ink)
        if not low:
            m.rod(c + 0.25 * n, c + 0.34 * n, 0.101, amber, 12)
        # Hipped copper cap with turned seams and a pronounced shadow line.
        m.face([point(-2.94, 2.94, 24.4), point(2.94, 2.94, 24.4), Z * 25.68], "37776d")
        if not low:
            for x in np.linspace(-2.94, 2.94, 13):
                m.rod(
                    point(x, 2.94, 24.411),
                    point(x * 0.05, 0.147, 25.628),
                    0.022,
                    "6aa791",
                    5,
                    caps=False,
                )
            block(0, 2.88, 24.394, 5.86, 0.12, 0.09, green)
        for s in signs:
            block(s * 1.5, 4.15, 0.08, 0.34, 0.34, 0.16, iron)
            if not low:
                m.facade(point(s * 1.5, 4.15, 0.17), n, 0.22, 0.018, 0.22, white)
    # Central door and bell chamber.
    course(2.68, 3.6, 4.36, "95775d")
    m.box((0, 1.84, 1.73), (1.52, 0.09, 2.46), brown)
    if not low:
        for s in signs:
            for h in (1.15, 2.24):
                m.box((0.36 * s, 1.91, h), (0.595, 0.075, 0.925), wood, bevel=0.03)
                m.box((0.36 * s, 1.96, h), (0.46, 0.04, 0.78), "8c412b")
            m.ball((s * 0.105, 2, 1.57), (0.06, 0.073, 0.06), gold)
            m.box((s * 0.87, 1.91, 1.76), (0.19, 0.18, 2.52), creamstone)
            m.box((s * 1.25, 1.94, 2.29), (0.21, 0.26, 0.39), white, "light")
            for h in [2.05, 2.52]:
                m.box((s * 1.25, 1.94, h), (0.3, 0.32, 0.09), iron)
        m.box((0, 1.93, 3.1), (2.1, 0.27, 0.19), creamstone)
        m.sign((0, 1.83, 3.68), Y, 1.15, 0.83, "plaque")
    for n in (X, -X, -Y):
        c = n * 1.83 + Z * 1.78
        m.facade(c, n, 1.71, 2.56, 0.11, green)
        if not low:
            for s in signs:
                p = c + np.cross(Z, n) * 0.396 * s
                m.facade(p + n * 0.084, n, 0.709, 2.42, 0.078, brown)
                for h in [-0.56, 0.56]:
                    m.facade(p + n * 0.131 + Z * h, n, 0.588, 0.955, 0.054, wood)
                    m.facade(p + n * 0.168 + Z * h, n, 0.47, 0.82, 0.03, "854832")
                m.ball(
                    c + n * 0.238 + np.cross(Z, n) * s * 0.099,
                    (0.074, 0.074, 0.078),
                    gold,
                )
                m.facade(
                    c + n * 0.076 + np.cross(Z, n) * s * 0.93,
                    n,
                    0.18,
                    2.59,
                    0.214,
                    creamstone,
                )
            m.facade(c + n * 0.13 + Z * 1.36, n, 2.14, 0.174, 0.26, creamstone)
            m.sign(n * 1.84 + Z * 3.68, n, 1.16, 0.81, "plaque")
    for h in (17, 20.23, 24.06):
        course(h, 4.24, 0.11, brown)
    for k in range(2):
        z = 19.7 + k * 3.67
        m.box((0, 0, z), (4.2, 0.16, 0.17), brown)
        for x in [-0.73, 0.73]:
            for a, b, r, t in [
                (0, 0.19, 0.11, 0.27),
                (0.19, 0.71, 0.27, 0.36),
                (0.71, 0.94, 0.36, 0.54),
                (0.94, 1, 0.54, 0.55),
            ]:
                if low and a not in (0.19, 0.71):
                    continue
                m.rod(
                    (x, 0, z - b),
                    (x, 0, z - a),
                    t,
                    "d28b47" if a != 0.94 else gold,
                    6 if low else 16,
                    r2=r,
                    caps=False,
                )
            if not low:
                m.ball((x, 0, z - 1.04), (0.12, 0.12, 0.15), brown)
    m.rod(Z * 25.46, Z * 26.82, 0.082, gold, 8, r2=0.02)
    m.ball((0, 0, 25.93), (0.195, 0.195, 0.21), gold, 6 if low else 12, 3 if low else 6)


def amphitheater(m, low):
    # Cable-supported shell, shallow enough to retain the original sight line.
    m.box((-20, -48.95, 0.007), (44.8, 35.48, 0.014), "86a953")
    for i in range(10 if low else 24):

        def pos(k, y):
            t = k / (10 if low else 24)
            return np.array([-29.55 + 19.1 * t, y, 5.08 + 1.62 * sin(pi * t) - 0.16 * (y + 42) / 4])

        a, b, c, d = pos(i, -42), pos(i + 1, -42), pos(i + 1, -38), pos(i, -38)
        m.face([a, b, c, d], cream)
        m.face([d, c, b, a], "dac19b")
        m.face([a - Z * 0.12, b - Z * 0.12, b, a], white)
        if not low:
            m.rod(a - Z * 0.15, b - Z * 0.15, 0.058, iron, 6)
            if i % 3 == 0:
                m.rod(a - Z * 0.15, d - Z * 0.15, 0.052, iron, 6)
                m.ball(a - Z * 0.29, (0.155, 0.155, 0.115), white, 6, 3, "light")
    for x in [-29.6, -10.4]:
        m.box((x, -40.55, 3.05), (1.46, 0.16, 5.9), clay)
        if not low:
            m.box((x, -40.66, 2.7), (0.88, 0.12, 3.65), wood)
            for z in np.arange(1.01, 4.57, 0.28):
                m.box((x, -40.75, z), (0.85, 0.09, 0.18), brown)


def flowers(m, p, size):
    for i in range(5):
        angle = i * tau / 5
        a = p + size * np.array([0.57 * cos(angle), 0.44 * sin(angle), 0.16 * sin(3 * angle)])
        m.ball(
            a,
            np.array([0.42, 0.34, 0.39]) * size,
            ["4d883d", "86ad3f", "327749"][i % 3],
            5,
            2,
            tilt=cos(angle),
        )
        m.ball(
            a + Z * size * 0.32,
            np.full(3, 0.215 * size),
            [gold, "f54e54", "fff0ce"][i % 3],
            5,
            2,
        )


def depot(m, low):
    # Lift the edge of the long station roof clear of the platform signs.
    for s in signs:
        e = -1.75 + s * 3.95

        def slope(x, t, s=s):
            return np.array(
                [
                    x,
                    -1.75 + s * t,
                    5.24 - min(t, 2.25) * 0.6494 - max(t - 2.25, 0) * 0.31,
                ]
            )

        for i, j in [(0, 2.25), (2.25, 3.95)]:
            pts = [slope(-16.9, i), slope(-1.5, i), slope(-1.5, j), slope(-16.9, j)][::s]
            m.face(pts, "276c63")
            m.face([p - 0.14 * Z for p in pts[::-1]], wood)
            for x in (-16.85, -1.55):
                m.beam(
                    slope(x, i) - Z * 0.065,
                    slope(x, j - 0.042) - Z * 0.065,
                    0.09,
                    0.176,
                    green,
                )
            if not low:
                for x in np.linspace(-16.82, -1.58, 30):
                    m.rod(slope(x, i), slope(x, j - 0.03), 0.023, "4b9280", 5, caps=False)
                for x in np.linspace(-16.58, -1.82, 21):
                    m.beam(
                        slope(x, i) - Z * 0.17,
                        slope(x, j - 0.06) - Z * 0.17,
                        0.08,
                        0.115,
                        "934627",
                    )
        m.box((-9.2, e - s * 0.05, 3.15), (15.4, 0.1, 0.19), green)
        m.box((-9.2, e - s * 0.054, 3.22), (15.4, 0.095, 0.046), gold)
        for x in [-15.7, -13.2, -10.05, -6.22, -2.5]:
            m.beam((x, -1.75 + s * 2.28, 2.46), (x, e - s * 0.33, 3.11), 0.14, 0.12, green)
    m.box((-9.2, -1.75, 5.237), (15.44 if not low else 15.4, 0.28, 0.09), green)
    for x in [-16.03, -2.4, -5.97]:
        tri = [np.array([x, y, 3.57]) for y in (-4, 0.5)] + [np.array([x, -1.75, 5.11])]
        for s in signs:
            m.face([p + s * 0.005 * X for p in tri[::s]], "e3b16c")
        if x != -5.97:
            n = X if x == -2.4 else -X
            c = np.array([x, -1.75, 4.08]) + n * 0.09
            m.facade(c, n, 3.18, 0.72, 0.12, green)
            m.sign(c + n * 0.065, n, 3.06, 0.65, "name")
    # Front nameboard outboard of the knee braces.
    m.box((-10.7, 2.105, 2.895), (4.72, 0.125, 0.58), green)
    m.sign((-10.7, 2.172, 2.895), Y, 4.62, 0.535, "name")
    for x in (-12.8, -8.6):
        m.box((x, 2.11, 3.17), (0.054, 0.08, 0.25), gold)
    if low:
        return
    for x in (-2.5,):
        for y in (0.4, -1.75, -3.9):
            for z in (0.59, 2.94, 3.18):
                m.box((x, y, z), (0.29, 0.29, 0.095), gold)
            m.box((x, y, 0.44), (0.32, 0.32, 0.22), red)
    for i in range(12):
        angle = i * pi / 6
        m.beam(
            np.array([-3.42, 0.602, 2.42]) + 0.263 * (X * cos(angle) + Z * sin(angle)),
            np.array([-3.42, 0.602, 2.42]) + 0.319 * (X * cos(angle) + Z * sin(angle)),
            0.033,
            0.028,
            ink,
        )
    # Divided lights over dark green casings and a paneled ticket door.
    for x, y, n, w in [
        (-14.6, 0.5, Y, 0.9),
        (-7.4, 0.5, Y, 0.9),
        (-11.6, 1.3, Y, 1.6),
        (-9.6, -4, -Y, 0.9),
        (-7.5, -4, -Y, 0.9),
        (-16, -2.6, -X, 0.9),
        (-16, -0.9, -X, 0.9),
        (-6, -0.6, X, 0.9),
    ]:
        c = np.array([x, y, 2.02 if w > 1 else 2.07])
        m.facade(c + 0.092 * n, n, w + 0.19, 1.65, 0.095, green)
        m.sign(c + 0.146 * n, n, w, 1.48, "glass")
        for offset in np.linspace(-w / 2, w / 2, 5 if w > 1 else 3):
            m.facade(c + 0.17 * n + np.cross(Z, n) * offset, n, 0.043, 1.5, 0.04, cream)
        for h in [-0.75, -0.21, 0.27, 0.75]:
            m.facade(c + 0.17 * n + Z * h, n, w + 0.055, 0.048, 0.042, cream)
        m.facade(c + 0.15 * n - Z * 0.85, n, w + 0.35, 0.13, 0.27, "a54529")
    for x, y, n in [(-8.9, 0.5, Y), (-6, -2.9, X)]:
        u = np.cross(Z, n)
        c = np.array([x, y, 1.32])
        m.facade(c + 0.102 * n, n, 1.06, 2.22, 0.12, "a93421")
        m.sign(c + 0.17 * n + Z * 0.43, n, 0.81, 0.96, "glass")
        for s in signs:
            m.facade(c + n * 0.18 + Z * 0.43 + u * 0.42 * s, n, 0.05, 1, 0.05, gold)
            m.facade(
                c + n * 0.17 + u * 0.226 * s - Z * 0.56,
                n,
                0.39,
                0.76,
                0.06,
                "782821",
                0.02,
            )
            m.facade(c + n * 0.2 + u * 0.226 * s - Z * 0.56, n, 0.29, 0.64, 0.045, red)
        for h in (0, 0.45, 0.92):
            m.facade(c + n * 0.19 + Z * h, n, 0.84, 0.047, 0.04, gold)
        m.ball(c + n * 0.24 + u * 0.421 - Z * 0.19, (0.058, 0.058, 0.058), gold)
    # Board relief, honey corbels, sill boxes and station clock on the porch.
    for x in np.arange(-15.85, -6.1, 0.28):
        if min(abs(x - i) for i in (-14.6, -7.4, -8.9)) > 0.57 and abs(x + 11.6) > 1.35:
            m.box((x, 0.496, 2.47), (0.047, 0.055, 1.75), "e7ad66")
    for x, y in [(-14.6, 0.5), (-11.6, 1.3)]:
        m.box((x, y + 0.27, 1.12), (1.25, 0.32, 0.24), green)
        for i in (-0.39, 0, 0.39):
            flowers(m, np.array([x + i, y + 0.28, 1.33]), 0.225)
    c = np.array([-3.42, 0.44, 2.42])
    m.rod(c - Y * 0.1, c + Y * 0.1, 0.42, green, 20)
    m.rod(c + Y * 0.1, c + Y * 0.14, 0.365, white, 20, "light")
    m.box((-3.42, 0.44, 3.09), (0.05, 0.05, 0.56), iron)
    for x in (-0.22, 0.16):
        m.beam(c + Y * 0.16, c + Y * 0.16 + X * x + Z * 0.17, 0.039, 0.04, ink)


def market_shed(m, low):
    # Echo the bulbs strung at the station between exposed beam ends.
    if not low:
        for x in (4.5, 8.5, 12.5, 16.5):
            for i in range(5):
                y = -1.6 - 1.21 * i
                z = 3.61 - 0.41 * sin(i * pi / 4)
                if i:
                    m.rod(
                        (x, y + 1.21, 3.61 - 0.41 * sin((i - 1) * pi / 4)),
                        (x, y, z),
                        0.016,
                        iron,
                        4,
                        caps=False,
                    )
                m.ball((x, y, z - 0.075), (0.077, 0.077, 0.096), white, 6, 3, "light")
    # Station colours carry over into the market in a string of fabric pennants.
    for y in [-0.5, -7.5]:
        for x in np.arange(2.5, 19, 4):
            m.box((x, y, 0.5), (0.375, 0.375, 0.46), green)
            if not low:
                for z in (0.75, 2.62, 3.04):
                    m.box((x, y, z), (0.346, 0.346, 0.087), gold)
    for bay in range(4):
        x = 2.5 + bay * 4
        for k in range(8):

            def point(i, x=x):
                return np.array([x + i * 0.5, 0.065, 3.2 - 0.35 * sin(pi * i / 8)])

            a, b = point(k), point(k + 1)
            c = (a + b) * 0.5 - Z * 0.41
            if bay == 1:
                continue
            col = [red, gold, jade, "ff7952", cream][(k + 2 * bay) % 5]
            m.face([a, b, c], col)
            m.face([a, c, b], col)
            if not low:
                m.rod(a, b, 0.019, brown, 4, caps=False)
        if low:
            continue
        y = -4 + (0.8 if bay % 2 else -0.6)
        for j in range(3):
            p = np.array([x + 1.25 + 0.75 * j, y - 0.05, 1.15])
            for h in (-0.14, -0.03):
                m.box(p + Y * 0.203 + Z * h, (0.58, 0.021, 0.067), wood)
            for i in range(4):
                for k in range(2):
                    fruit = p + np.array(
                        [
                            -0.21 + 0.14 * i,
                            0.14 * k - 0.07,
                            0.025 + 0.025 * sin(i + bay),
                        ]
                    )
                    col = ["ed4230", "ff9225", "87b138", "a82b39", "fbc73d", "74405c"][(j + bay) % 6]
                    m.ball(fruit, (0.078, 0.072, 0.09), col, 5, 2)
                    if k:
                        m.face(
                            [
                                fruit + Z * 0.073,
                                fruit + X * 0.08 + Z * 0.14,
                                fruit + X * 0.01 + Z * 0.138,
                            ],
                            green,
                        )
        for k in signs:
            m.box((x + 2 + k * 1.13, y, 0.59), (0.13, 0.91, 0.7), green)
    if not low:
        for s in signs:
            for x in np.linspace(1.8, 19.22, 25):
                m.rod(
                    (x, -4, 5.58),
                    (x, -4 + s * 4.47, 3.39),
                    0.028,
                    "518671",
                    5,
                    caps=False,
                )


def furnishings(m, low):
    if low:
        return
    for i in range(8):
        flowers(m, np.array([-2.02 + 0.404 * i, 5.94, 0.56]), 0.23)
    for x, y in [(-16.9, 1.3), (-16.9, -5.3), (1.3, 4.9), (19, 1.9), (1.6, -7.8)]:
        flowers(m, np.array([x, y, 0.93]), 0.33)


def windows(directory):
    # Dedicated 128 px window and neutral paint swatch, same material and
    # old tile boundaries. Keep emission restricted to the existing lamp cell.
    path = directory / "hampton_station_albedo.png"
    canvas = Image.open(path).convert("RGB")
    size = canvas.width // 4
    glass = gradient(
        128,
        128,
        [
            (0, "202837"),
            (21, "87b9c7"),
            (53, "6e8c9a"),
            (72, "34515d"),
            (105, "44353c"),
            (127, "815745"),
        ],
    )
    d = ImageDraw.Draw(glass, "RGBA")
    for x in [6, 28, 82, 110]:
        d.rectangle((x, 66, x + 15, 112), (250, 153, 68, 160))
        for y in (80, 96, 108):
            d.rectangle((x, y, x + 18, y + 2), (26, 29, 38, 190))
            for i in range(4):
                d.rectangle(
                    (x + i * 4, y - 7 + i % 2 * 3, x + i * 4 + 2, y - 1),
                    (61, 46, 41, 180),
                )
    for x in (27, 92):
        d.line((x, 0, x, 28), (27, 25, 30, 225), 2)
        d.ellipse((x - 10, 19, x + 10, 39), (255, 184, 81, 55))
        d.ellipse((x - 4, 26, x + 4, 33), (255, 218, 133, 255))
        d.polygon([(x - 9, 28), (x + 9, 28), (x + 3, 23), (x - 3, 23)], (19, 25, 33, 255))
    for x in (-35, 30, 42, 100):
        d.polygon([(x, 0), (x + 16, 0), (x - 40, 128), (x - 56, 128)], (184, 228, 251, 43))
    canvas.paste(glass.resize((size, size)), (3 * size, 2 * size))
    canvas.paste((255, 255, 255), (size, 3 * size, 2 * size, 4 * size))

    f = io.BytesIO()
    canvas.save(f, format="PNG")
    install(path, f.getvalue())


def hampton_station(m, low):
    # A complete circuit around both sheds. On the long shed the glazing
    # breaks for raised loading doors. The companion hall opens at grade.
    for hall, (cx, cy, w, length, bays) in enumerate([(-27, -5, 34.4, 150, 12), (31, -25, 38, 65, 5)]):
        depth = length / bays
        for bay in range(bays):
            y = cy - length / 2 + (bay + 0.5) * depth
            m.box((cx, y, 5.92), (w, depth, 0.13), "978779")
            m.box((cx, y + depth / 2, 6.08), (w + 0.28, 0.135, 0.32), "dbd1b7")
            if not low:
                for s in signs:
                    p = np.array([cx + w * 0.24 * s, y, 6.21])
                    m.box(p, (1.68, 1.36, 0.67), "8d928b")
                    m.rod(p + Z * 0.32, p + Z * 0.49, 0.48, iron, 12)
                    for t in signs:
                        for h in [-0.12, 0, 0.12]:
                            m.box(p + Z * h + X * 0.86 * t, (0.06, 1.22, 0.05), iron)
                for j in range(1, 8):
                    m.box((cx, y + depth * (j / 8 - 0.5), 6), (w, 0.063, 0.06), "aea99c")
        for n in faces:
            end = bool(n[1])
            size = w if end else length
            origin = X * cx + Y * cy + n * (length if end else w) / 2
            u = np.cross(Z, n)

            def at(x, d, h, origin=origin, u=u, n=n):
                return origin + u * x + n * d + Z * h

            def block(x, d, h, a, b, c, col, n=n):
                m.facade(at(x, d, h), n, a, c, b, col)

            # Brickwork follows the original masonry UV density.
            count = round(size / 2.56)
            for j in range(count):
                for k in range(2):
                    m.sign(
                        at((j + 0.5 - count / 2) * size / count, 0, 1.49 + k * 2.98),
                        n,
                        size / count,
                        2.98,
                        "brick",
                    )
            block(0, 0.035, 5.91, size + 0.26, 0.25, 0.25, "80402e")
            block(0, 0.047, 6.08, size + 0.38, 0.37, 0.115, "ddc6a4")
            block(0, 0.023, 0.21, size, 0.12, 0.42, "86604c")
            is_dock = not hall and n[0] > 0
            if not hall and n[1] > 0:
                # Painted name and the rust tank emblem on the trail end wall.
                block(0, 0.08, 2.99, 33.1, 0.15, 4.62, "f0dcb0")
                for s in signs:
                    block(0, 0.17, 2.99 + s * 2.15, 32.8, 0.05, 0.104, green)
                block(-13.92, 0.18, 3, 4.46, 0.06, 4, green)
                block(-13.92, 0.235, 3.85, 1.7, 0.065, 0.98, cream)
                m.face(
                    [
                        at(-14.94, 0.28, 4.4),
                        at(-12.9, 0.28, 4.4),
                        at(-13.92, 0.28, 4.92),
                    ],
                    cream,
                )
                for s in signs:
                    for q in signs:
                        m.beam(
                            at(-13.92 + s * 0.71, 0.245, 3.36),
                            at(-13.92 + q * 1.13, 0.245, 1.36),
                            0.093,
                            0.087,
                            cream,
                        )
                m.text(at(2.38, 0.201, 3.1), n, 25.8, "HAMPTON  STATION", green)
                block(2.38, 0.208, 1.67, 25.5, 0.052, 0.101, clay)
                continue
            num = 3 if end else bays
            step = size / num
            for j in range(num):
                center = (j + 0.5 - num / 2) * step
                entry = is_dock or (hall and n[0] < 0) or end or j % 3 == 0
                accent = [green, clay, "26627a", "ad4c24", "903637"][j % 5]
                base = 0.85 if is_dock else 0.04
                top = 4.14 if is_dock else 4.66
                for s in signs:
                    x = center + s * step * 0.49
                    block(x, 0.079, 2.92, 0.33, 0.25, 5.84, "934331")
                    if not low:
                        block(x, 0.194, 5.41, 0.46, 0.16, 0.21, "ce9873")
                        block(x, 0.18, 0.48, 0.46, 0.17, 0.76, "774234")
                    # Soldier course, blue rolled-steel panes and stone sill.
                    mid = center + s * step * 0.278
                    width = step * 0.288
                    z0 = base + 0.55
                    z1 = top - 0.19
                    block(
                        mid,
                        0.079,
                        (z0 + z1) / 2,
                        width + 0.25,
                        0.104,
                        z1 - z0 + 0.23,
                        ink,
                    )
                    m.sign(at(mid, 0.138, (z0 + z1) / 2), n, width, z1 - z0, "glass")
                    if not low and (entry or j % 2 == 0):
                        # Pendant lamps just behind the upper muntins. Keep
                        # the same bulb swatch as the existing festoon lights.
                        for k in signs:
                            cx_lamp = mid + width * 0.313 * k
                            bottom = z1 - 0.37
                            block(cx_lamp, 0.147, z1 - 0.11, 0.025, 0.017, 0.223, iron)
                            block(cx_lamp, 0.151, bottom + 0.112, 0.33, 0.022, 0.086, iron)
                            m.ball(at(cx_lamp, 0.151, bottom), (0.089, 0.089, 0.091), white, 7, 3, "light")
                    block(mid, 0.16, z0 - 0.12, width + 0.51, 0.37, 0.16, "dfb690")
                    block(mid, 0.115, z1 + 0.18, width + 0.45, 0.17, 0.23, "733b30")
                    for k in [-1, 0, 1] if not low else [0]:
                        block(
                            mid + k * width / 4,
                            0.159,
                            (z0 + z1) / 2,
                            0.058,
                            0.06,
                            z1 - z0,
                            iron,
                        )
                    for k in [1, 2, 3] if not low else [2]:
                        block(mid, 0.164, z0 + k * (z1 - z0) / 4, width, 0.06, 0.072, ink)
                    if not low:
                        for k in range(12):
                            block(
                                mid + width * (k - 5.5) / 12,
                                0.208,
                                z1 + 0.19,
                                width / 12 - 0.02,
                                0.045,
                                0.24,
                                ["b86142", "a94a36", "974432"][(j + k) % 3],
                            )
                        for k in signs:
                            block(
                                mid + k * (width / 2 + 0.013),
                                0.174,
                                (z0 + z1) / 2,
                                0.066,
                                0.091,
                                z1 - z0,
                                iron,
                            )
                if not entry:
                    block(center, 0.15, 2.91, 1.09, 0.24, 5.82, "a74b35")
                    continue
                # Brass kickplates, glazed doors, transom lettering, hanging blades.
                height = 2.59
                block(center, 0.1, base + height / 2, 2.82, 0.26, height, accent)
                for s in signs:
                    x = center + s * 0.627
                    m.sign(at(x, 0.245, base + 1.5), n, 1.117, 1.866, "glass")
                    block(x, 0.25, base + 0.18, 1.13, 0.05, 0.235, "bb7751")
                    if not low:
                        for h in [0.55, 1.15, 2.46]:
                            block(x, 0.263, base + h, 1.19, 0.074, 0.078, accent)
                        block(x, 0.265, base + 1.83, 0.048, 0.055, 1.2, accent)
                        block(center + s * 0.157, 0.36, base + 1, 0.061, 0.074, 0.57, gold)
                        for h in [0.76, 1.24]:
                            block(
                                center + s * 0.157,
                                0.315,
                                base + h,
                                0.069,
                                0.146,
                                0.044,
                                gold,
                            )
                block(center, 0.204, base + 2.92, 3.26, 0.19, 0.66, accent)
                block(center, 0.175, base + 3.29, 3.56, 0.43, 0.105, wood)
                if not low:
                    for s in signs:
                        block(
                            center,
                            0.313,
                            base + 2.92 + s * 0.274,
                            3.17,
                            0.039,
                            0.025,
                            gold,
                        )
                    if is_dock or end or n[0] < 0:
                        words = [
                            "STUDIO",
                            "COFFEE",
                            "POTTERY",
                            "KITCHEN",
                            "PRINTS",
                            "MARKET",
                        ][j % 6]
                        m.text(at(center, 0.327, base + 2.91), n, 2.24, words, cream)
                    if is_dock:
                        x = center + 1.91
                        block(x, 0.69, 3.97, 0.057, 1.24, 0.087, iron)
                        block(x, 0.95, 3.52, 0.135, 0.82, 0.82, accent)
                        for s in signs:
                            c = at(x + 0.08 * s, 0.95, 3.52)
                            m.rod(c, c + u * s * 0.025, 0.315, cream, 12)
                            m.rod(c + u * s * 0.03, c + u * s * 0.057, 0.209, accent, 10)
                        for s in signs:
                            c = at(center + s * 1.59, 0.48, 3.73)
                            m.rod(c + Z * 0.27, c + Z * 0.35 - n * 0.46, 0.041, iron, 6)
                            m.rod(c + Z * 0.13, c + Z * 0.28, 0.096, iron, 8)
                            m.rod(c + Z * 0.025, c + Z * 0.16, 0.215, accent, 10, r2=0.076)
                            m.ball(c, (0.111, 0.111, 0.109), white, 6, 3, "light")
                if not is_dock:
                    block(center, 0.69, base + 3.52, 3.96, 1.44, 0.18, green)
                    block(center, 1.39, base + 3.47, 4, 0.109, 0.185, accent)
                    for s in signs:
                        m.beam(
                            at(center + 1.79 * s, 0.08, base + 2.68),
                            at(center + 1.79 * s, 1.29, base + 3.45),
                            0.1,
                            0.1,
                            wood,
                        )
    # Covered dock spans all the way to the wall. Keep clear of ramp.
    m.box((-9.39, -5, 0.42), (0.81, 150, 0.84), "997962")
    m.box((-7.66, -5, 4.65), (4.15, 150, 0.18), "456061")
    m.box((-5.62, -5, 4.54), (0.17, 150, 0.31), green)
    m.box((-5.59, -5, 4.69), (0.18, 150, 0.073), wood)
    for y in range(-73, 69, 12):
        m.box((-5.98, y, 2.695), (0.14, 0.14, 3.69), iron)
        m.box((-7.71, y, 4.46), (3.97, 0.16, 0.22), wood)
        m.beam((-6, y, 3.17), (-7.32, y, 4.46), 0.154, 0.18, wood)
        m.rod((-7.2, y, 4.33), (-7.2, y, 4.38), 0.217, white, 8, "light")
        if not low:
            for s in signs:
                m.beam((-5.98, y, 3.27), (-5.98, y + s * 1.37, 4.54), 0.14, 0.135, "ae5c31")
            for h in [1.14, 3.14, 4.23]:
                m.box((-5.98, y, h), (0.21, 0.21, 0.119), gold)
            for i in range(1, 6):
                m.box((-7.7, y - 6 + i * 2, 4.51), (4.12, 0.106, 0.119), "935236")
    # Rub rail, fluted dock bumpers and hanging baskets.
    m.box((-6.194, -5, 0.739), (0.043, 149.9, 0.137), "624132")
    m.box((-6.173, -5, 0.788), (0.038, 149.9, 0.036), "f2b253")
    for y in range(-73, 69, 12):
        for side in signs:
            m.box((-6.15, y + side * 0.89, 0.47), (0.157, 0.28, 0.728), iron)
            if low:
                continue
            for h in [0.22, 0.35, 0.48, 0.61, 0.74]:
                m.box((-6.07, y + side * 0.89, h), (0.045, 0.245, 0.051), "59534d")
        if not low:
            cy_basket = y + 2.75
            basket = np.array([-5.59, cy_basket, 3.31])
            m.rod(basket - Z * 0.245, basket, 0.214, "a74721", 10, r2=0.37)
            for a in [0, 2.09, 4.19]:
                m.rod(basket + np.array([0.34 * cos(a), 0.34 * sin(a), 0]), basket + Z * 1.17, 0.014, iron, 4)
            flowers(m, basket + Z * 0.172, 0.45)
            for k in range(5):
                c = basket + np.array([0.32, 0.155 * (k - 2), -0.044])
                for i in range(3 + (k % 2)):
                    m.ball(
                        c + X * (i * 0.018) - Z * (i * 0.121),
                        (0.086, 0.087, 0.123),
                        ["82b535", "3f702c", "669735"][i % 3],
                        5,
                        2,
                    )
    # Patio tables with stitched, two-tone parasols.
    for i, (x, y) in enumerate([(2, -48), (7, -36), (2, -24), (7, -12), (3, 2), (6, 72), (24, 72), (42, 72)]):
        center = np.array([x, y, 2.8])
        m.rod((x, y, 0.79), center, 0.049, brown, 6)
        for k in range(10):

            def rim(t, center=center):
                return center + np.array([1.55 * cos(t), 1.55 * sin(t), -0.52])

            a, b = rim(k * tau / 10), rim((k + 1) * tau / 10)
            col = cream if k % 2 else [red, jade, amber][i % 3]
            m.face([a, b, center], col)
            m.face([a, b, b - Z * 0.155, a - Z * 0.155], col)
        if not low:
            m.ball(center, (0.095, 0.095, 0.122), gold)
    if not low:
        for x, y in [(10, -54), (10, -18), (4, 9), (50, 15), (50, 60)]:
            for k in range(4):
                flowers(m, np.array([x + 0.61 * (k - 1.5), y, 1.3]), 0.39)


def water_tower(m, low):
    c = np.array([92.64, -88.76, 0])
    for h in [6, 12, 18, 22.76]:
        r = 4 - h * 1.3 / 24
        for n in faces:
            m.facade(c + Z * h + n * r, n, r * 2, 0.157, 0.176, "784430")
    for h in [22.92, 28.97]:
        m.rod(c + Z * h, c + Z * (h + 0.14), 3.73, "87472e", 18 if low else 48)
    if low:
        return
    for k in range(32):
        t = k * tau / 32
        v = X * cos(t) + Y * sin(t)
        m.rod(c + v * 3.52 + Z * 23, c + v * 3.52 + Z * 29, 0.051, "83422a", 5, caps=False)
        m.rod(
            c + v * 3.64 + Z * 29.1,
            c + v * 0.21 + Z * 30.94,
            0.043,
            "673928",
            5,
            caps=False,
        )
        for z in [23.3, 25.8, 28.7]:
            m.ball(c + v * 3.56 + Z * z, (0.075, 0.075, 0.075), "b66d41", 5, 2)


def walk(m, low):
    # Turf inside the retaining wall, below the original paving. The terrain
    # beneath this section of the approach is cut away by the lake.
    m.face(
        [(14.96 * cos(t), 1 + 15.94 * sin(t), 0.011) for t in np.arange(48) * tau / 48],
        "8daf51",
    )
    m.box((0, -19.9, 0.0075), (9.14, 12.23, 0.015), "8cac4d")
    m.box((0, -28.2, 0.008), (87.7, 4.4, 0.016), "83a44b")
    for s in signs:
        m.box((s * 1.55, -16.1, 0.048), (0.10, 20.09, 0.065), "b48768")
        if low:
            continue
        for i in range(8):
            x = s * (3.22 + 0.26 * sin(i * 3))
            c = np.array([x, -24 + i * 2.13, 0.412])
            m.ball(c, (0.73, 0.93, 0.41), ["618636", "457434", "5f842f"][i % 3], 7, 4)
            flowers(m, c + Z * 0.38, 0.396)
        for i in range(7):
            a = (i + 1) * pi / 8
            c = np.array([s * 7 * cos(a), s * 7 * sin(a), 0.65])
            if i != 3:
                flowers(m, c, 0.44)


PAINT = {
    "tower": tower,
    "walk": walk,
    "amphitheater": amphitheater,
    "depot": depot,
    "market_shed": market_shed,
    "furnishings": furnishings,
    "hampton_station": hampton_station,
    "water_tower": water_tower,
}


def main(directory):
    # The cafe authoring helpers keep a current material sheet and text
    # destination. Restore them if several builders run in one process.
    defaults = kit.tiles, kit.mesh
    try:
        for name in NAMES:
            for low in (False, True):
                build(directory / (name + ("_lod1" if low else "") + ".glb"), name, low)
        windows(directory)
    finally:
        kit.tiles, kit.mesh = defaults


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    main(parser.parse_args().directory)
