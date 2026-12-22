"""Rebuild the three trail signs placed by World in a directory of existing props.

python -B assets-src/build_sunday_wayfinding.py [path/to/assets/v2/props]
Uses the same dependencies, game lettering and contact baker as Sunday stops.
The numbers and the junction directions belong to the game. +Y up, -Z front.
"""

import argparse
import json
import struct
from functools import cache
from pathlib import Path
from tempfile import NamedTemporaryFile

import numpy as np
import shapely as shp
from build_market_days import Y, Z, outline, rgb
from build_sunday_civic import Curves, font
from build_sunday_stops import Stop, pavilion, surface
from build_trail_furniture import PROPS, SIDES, stud, timber
from validate_assets import read_glb

PINE, TEAL, JADE, MINT = "124541", "17695b", "259079", "98cc92"
IRON, WOOD, TOAST, GOLD, CREAM = "213738", "aa5735", "d68749", "ffad3e", "fff3cd"


class SignPen(Curves):
    """Unite overlapping strokes (Source Sans A and R) before triangulation."""

    def _closePath(self):
        contour = shp.Polygon(self.line)
        if contour.exterior.is_ccw:
            self.poly = self.poly.difference(contour)
        else:
            self.poly = self.poly.union(contour)


@cache
def letter(ch):
    cmap, letters = font(False)
    g = letters[cmap[ord(ch)]]
    pen = SignPen(letters)
    g.draw(pen)
    shape = pen.poly.simplify(4)
    faces = [list(t.exterior.coords)[:3] for t in shp.constrained_delaunay_triangles(shape).geoms]
    return g.width + 44, faces


class Paint(Stop):
    """Brush coordinates are left to right as seen from the trail."""

    def text(self, words, p, width, height, color, normal=-Z):
        axis = np.cross(Y, normal)
        run = [letter(c) for c in words]
        dx = width / (sum(a for a, _ in run) - 44)
        dy = height / max(y for face in letter("H")[1] for _, y in face)
        left = p - axis * width / 2 - Y * height / 2
        for advance, faces in run:
            for tri in faces:
                self.face([left + axis * x * dx + Y * y * dy for x, y in tri], color, normal)
            left += axis * advance * dx

    def panel(self, x, y, depth, w, h, c, corner=0, n=3):
        self.face([(-x - u, y + v, -depth) for u, v in outline(w, h, corner, n)], c, -Z)

    def trail(self, points, width, d, c):
        p = np.array(points)
        tangents = np.gradient(p, axis=0)
        sides = tangents[:, ::-1] * [-1, 1]
        sides *= width * 0.5 / np.linalg.norm(sides, axis=1, keepdims=True)
        a, b = [np.c_[(p + s) * [-1, 1], np.full(len(p), -d)] for s in [sides, -sides]]
        for i in range(1, len(p)):
            self.face([a[i - 1], b[i - 1], b[i], a[i]], c, -Z)

    def crown(self, width, bottom, top, rise):
        # Bowed head and soft corners above a rolled brass edge.
        w = width / 2
        ys = top - rise
        a = np.linspace(0, np.pi, 17)
        contour = [(w * np.cos(t), ys + rise * np.sin(t)) for t in a]
        for s in SIDES:
            for t in np.linspace(0, np.pi / 2, 5)[::-s]:
                contour.append(
                    (s * (w - 0.065 + 0.065 * np.cos(t)), bottom + 0.065 - 0.065 * np.sin(t))
                )
        mid = (top + bottom) / 2

        def ring(inset, d):
            return np.array(
                [
                    (x * (1 - inset / w), mid + (y - mid) * (1 - inset / (top - mid)), -d)
                    for x, y in contour
                ]
            )

        rings = [ring(0.012, 0.006), ring(0, 0.023), ring(0, 0.078), ring(0.014, 0.094)]
        self.patch(
            rings,
            np.array([rgb(c) for c in (IRON, TEAL, PINE, GOLD)])[:, None, :],
            np.array(rings) - [0, mid, -0.05],
            True,
        )
        self.face(rings[0], TEAL, Z)
        self.face(rings[-1], GOLD, -Z)
        self.face(ring(0.024, 0.096), CREAM, -Z)
        self.face(ring(0.035, 0.098), PINE, -Z)

    def post(self, h):
        timber(self, (0, 0.02, 0), (0, h, 0), 0.13, 0.13, WOOD)
        # Forged shoe, sunlit enamel bands, and a pair of saddle bolts.
        self.block((0, 0.101, -0.009), (0.17, 0.202, 0.148), IRON, 0.022, 0.009)
        for y, c, t in [(0.201, GOLD, 0.026), (h - 0.045, TEAL, 0.09), (h - 0.1, GOLD, 0.023)]:
            timber(self, (0, y - t / 2, -0.006), (0, y + t / 2, -0.006), 0.15, 0.142, c)
        for y in [0.127, h - 0.045]:
            stud(self, np.array([0, y, -0.083]), -Z, 0.017)
        for s in SIDES:
            for dx in (0.02, 0.043):
                self.face(
                    [
                        (s * dx, 0.24, -0.0657),
                        (s * (dx - 0.007), 0.36, -0.0657),
                        (s * (dx - 0.003), h - 0.145, -0.0657),
                    ],
                    TOAST,
                    -Z,
                )

    def grove(self, x, y, h, d, c):
        for i in range(3):
            w = h * (0.32 - 0.055 * i)
            t = y + h * 0.24 * i
            self.face([(-x - w, t, -d), (-x + w, t, -d), (-x, t + h * 0.52, -d)], c, -Z)


def badge(m, y, r, extent, back):
    # Stop.rabbit's raised ear ridge is the forward witness on both signs.
    depth = extent - (0.004 + 0.135 * r * 0.38)
    m.lathe(
        np.array([0, y, 0]), -Z, [(back, r * 0.92), (depth - 0.005, r), (depth - 0.001, r)], GOLD, 22
    )
    m.rabbit(np.array([0, y, -depth]), -Z, r)


def mile_marker(m):
    m.post(0.808)
    m.crown(0.54, 0.71, 1.57, 0.205)
    m.panel(0, 1.107, 0.1, 0.448, 0.132, GOLD, 0.036)
    m.text("MILE", np.array([0, 1.109, -0.103]), 0.337, 0.082, IRON)
    # Blank dark field centred on the live, one- or two-digit Label3D.
    m.panel(0, 0.904, 0.1, 0.44, 0.242, IRON, 0.052)
    for s in SIDES:
        m.grove(0.154 * s, 1.206, 0.158, 0.101, MINT)
        m.grove(0.099 * s, 1.206, 0.113, 0.102, JADE)
        stud(m, np.array([s * 0.196, 0.781, -0.099]), -Z, 0.014)
    for y in [1.302, 1.345]:
        for x in SIDES:
            m.panel(0.181 * x, y, 0.105, 0.055, 0.015, GOLD, 0.007)
    badge(m, 1.354, 0.151, 0.121, 0.099)
    m.text("SRT", np.array([0, 1.35, -0.003]), 0.36, 0.102, CREAM, Z)
    for s in SIDES:
        m.box((0, 0.84 + 0.34 * (s + 1) / 2, 0.012), (0.408, 0.065, 0.028), IRON)
        for x in SIDES:
            stud(m, np.array([x * 0.16, 0.84 + 0.34 * (s + 1) / 2, 0.026]), Z)


def trail_sign(m):
    m.post(1.49)
    m.crown(1.08, 1.395, 2.185, 0.138)
    m.text("SWAMP RABBIT", np.array([0, 2.05, -0.104]), 0.791, 0.09, CREAM)
    m.text("TRAIL", np.array([0, 1.492, -0.105]), 0.372, 0.079, CREAM)
    for s in SIDES:
        m.panel(0.32 * s, 1.492, 0.104, 0.185, 0.014, GOLD, 0.007)
        stud(m, np.array([s * 0.465, 1.481, -0.099]), -Z, 0.017)
        stud(m, np.array([s * 0.465, 2.005, -0.099]), -Z, 0.017)
    # Layers of foothills behind the junction lettering. Keep the middle
    # dark and unlettered where the optional Three Parks directions land.
    m.disc(np.array([-0.105, 1.826, -0.099]), -Z, 0.103, "eb8543", 24)
    for x, y, w in [(-0.231, 1.862, 0.106), (-0.153, 1.892, 0.139), (0.244, 1.926, 0.063)]:
        m.panel(x, y, 0.099, w, 0.014, "e6b871", 0.006)
    for d, heights, c in [
        (0.100, [1.74, 1.86, 1.77, 1.816, 1.74, 1.86, 1.72], TEAL),
        (0.102, [1.66, 1.73, 1.70, 1.65, 1.72, 1.75, 1.64], JADE),
    ]:
        xx = np.linspace(-0.493, 0.493, len(heights))
        for i in range(1, len(xx)):
            m.face(
                [
                    (xx[i - 1], 1.56, -d),
                    (xx[i], 1.56, -d),
                    (xx[i], heights[i], -d),
                    (xx[i - 1], heights[i - 1], -d),
                ],
                c,
                -Z,
            )
    for s in SIDES:
        for x, h, c in [(0.36, 0.33, MINT), (0.269, 0.232, PINE), (0.442, 0.163, TEAL)]:
            m.grove(s * x, 1.56, h, 0.107 - 0.008 * x, c)
    # A winding stripe narrows towards the foothills.
    t = np.linspace(0, 1, 18)
    bends = 0.13 * np.sin(2 * np.pi * t - 1.66) * (1 - 0.46 * t)
    for i in range(1, len(t)):
        m.face(
            [
                (-bends[j] + side * (0.037 - 0.033 * t[j]), 1.56 + 0.156 * t[j], -0.108)
                for j, side in [(i - 1, -1), (i - 1, 1), (i, 1), (i, -1)]
            ],
            GOLD,
            -Z,
        )
    badge(m, 1.23, 0.158, 0.1323, 0.06)
    # Back plate is visible to riders approaching from the other direction.
    m.text("SWAMP RABBIT", np.array([0, 1.996, -0.002]), 0.91, 0.105, CREAM, Z)
    m.text("TRAIL", np.array([0, 1.807, -0.002]), 0.49, 0.118, GOLD, Z)
    m.box((0, 1.55, 0.012), (0.91, 0.078, 0.028), IRON)
    for s in SIDES:
        stud(m, np.array([s * 0.382, 1.55, 0.026]), Z, 0.022)


def schematic(m):
    """World._mm_source picks only the largest mesh. Leave the selectable
    map_board intact at -.083, with this five-stop print directly behind it.
    """
    m.panel(0, 1.57, 0.061, 1.0, 1.5, CREAM)
    m.panel(0, 2.207, 0.063, 1.0, 0.226, PINE)
    m.text("TRAIL MAP", np.array([0, 2.207, -0.066]), 0.792, 0.119, CREAM)
    m.panel(0, 2.08, 0.064, 1.0, 0.031, GOLD)
    stops = [
        (-0.25, 1.935, "TR"),
        (-0.138, 1.715, "FURMAN"),
        (-0.26, 1.485, "CAFE"),
        (-0.166, 1.245, "UNITY"),
        (-0.284, 1.005, "FALLS"),
    ]
    # River and groves, then a stout green line with tangerine station marks.
    m.trail(
        [(-0.44, 2.06), (-0.33, 1.7), (-0.418, 1.43), (-0.31, 1.2), (-0.37, 0.921), (-0.269, 0.825)],
        0.058,
        0.064,
        "74bbcc",
    )
    for x, y, h in [
        (-0.421, 1.708, 0.126),
        (-0.384, 1.63, 0.099),
        (0.34, 0.891, 0.18),
        (0.416, 0.891, 0.11),
    ]:
        m.grove(x, y, h, 0.066, JADE)
    m.trail([(x, y) for x, y, _ in stops], 0.049, 0.068, PINE)
    for x, y, name in stops:
        for r, d, c in [(0.065, 0.07, IRON), (0.047, 0.072, GOLD)]:
            m.disc(np.array([-x, y, -d]), -Z, r, c, 10)
        w = 0.085 * len(name)
        m.text(name, np.array([-(x + 0.112 + w / 2), y, -0.07]), w, 0.095, PINE)
    m.text("N", np.array([-0.378, 1.858, -0.068]), 0.065, 0.074, PINE)
    m.face([(-0.378, 2.033, -0.068), (-0.429, 1.917, -0.068), (-0.327, 1.917, -0.068)], PINE, -Z)


def trailhead_kiosk(m):
    for s in SIDES:
        x = 0.92 * s
        timber(m, (x, 0.05, 0), (x, 2.78, 0), 0.171, 0.18, WOOD)
        for y, w, h, c in [
            (0.099, 0.25, 0.198, IRON),
            (0.208, 0.23, 0.038, GOLD),
            (2.464, 0.222, 0.121, PINE),
        ]:
            m.box((x, y, 0), (w, h, w), c)
        # Knee braces support both overhangs.
        for e in SIDES:
            m.beam((x, 2.372, 0.042 * e), (x, 2.691, 0.456 * e), 0.1, 0.095, TOAST)
    # Folded standing-seam canopy with a narrow gold drip edge and cedar fascia.
    for s in SIDES:
        edge = 0.727 if s < 0 else 0.75
        m.beam((0, 2.952, 0), (0, 2.661, s * edge), 2.35, 0.085, PINE)
        m.box((0, 2.627, s * (0.68 if s < 0 else 0.702)), (2.36, 0.136, 0.136), WOOD)
        m.box((0, 2.671, s * (0.71 if s < 0 else 0.729)), (2.36, 0.038, 0.082), GOLD)
        for x in np.linspace(-1.14, 1.14, 9):
            m.face(
                [
                    (x - 0.025, 2.999, 0),
                    (x + 0.025, 2.999, 0),
                    (x + 0.025, 2.708, s * (edge - 0.002)),
                    (x - 0.025, 2.708, s * (edge - 0.002)),
                ],
                JADE,
                Y + Z * s * 0.291 / edge,
            )
    m.box((0, 2.968, 0), (2.36, 0.0867694, 0.132), TEAL)
    m.box((0, 2.56, 0), (2.102, 0.164, 0.165), TOAST)
    m.box((0, 1.57, 0), (1.706, 1.785, 0.116), PINE)
    for s in SIDES:
        for j in range(3):
            m.box((s * (0.599 + 0.099 * j), 1.57, 0), (0.093, 1.66, 0.142), [WOOD, TOAST, WOOD][j])
        m.box((0.526 * s, 1.57, 0), (0.052, 1.597, 0.183), GOLD)
        m.box((0, 1.57 + s * 0.778, 0), (1.112, 0.056, 0.18), GOLD)
        m.box((0, 1.57 + s * 0.879, 0), (1.784, 0.097, 0.206), TEAL)
    m.box((0, 0.747, -0.114), (1.256, 0.064, 0.143), TOAST)
    # Set the badge into the front fascia, inside the existing roof envelope.
    m.lathe(np.array([0, 2.629, -0.72]), -Z, [(0, 0.114), (0.033, 0.134), (0.039, 0.123)], GOLD, 14)
    m.rabbit(np.array([0, 2.629, -(0.77 - 0.004 - 0.135 * 0.116 * 0.38)]), -Z, 0.116)
    schematic(m)
    # The back of the housing faces the opposite approach.
    m.rabbit(np.array([0, 1.57, 0.064]), Z, 0.401)
    for y in [1.065, 2.075]:
        m.face(
            [
                (-0.313, y - 0.009, 0.063),
                (0.313, y - 0.009, 0.063),
                (0.313, y + 0.009, 0.063),
                (-0.313, y + 0.009, 0.063),
            ],
            GOLD,
            Z,
        )


ASSETS = {
    "trailhead_kiosk": (trailhead_kiosk, 1256),
    "trail_sign": (trail_sign, 2564),
    "mile_marker": (mile_marker, 2468),
}


def build(path):
    name = path.stem
    design, limit = ASSETS[name]
    model = Paint()
    design(model)
    assert len(model.tris) < limit, (name, len(model.tris))
    doc, old = read_glb(path)
    node = next(n for n in doc["nodes"] if n["name"] == name)
    (prim,) = doc["meshes"][node["mesh"]]["primitives"]
    attrs = prim["attributes"]
    access = doc["accessors"]
    views = doc["bufferViews"]
    # Same ivory swatches as the trail pavilion and the street stops.
    palette = pavilion if design is trailhead_kiosk else design
    arrays, indices = surface(model, palette, access[attrs["POSITION"]])
    # Joined letters and adjacent brush strokes often share complete vertices.
    _, take, remap = np.unique(
        np.column_stack(list(arrays.values())), axis=0, return_index=True, return_inverse=True
    )
    arrays = {k: v[take] for k, v in arrays.items()}
    indices = remap.ravel()[indices].astype("<u2")
    if "COLOR_0" not in attrs:
        attrs["COLOR_0"] = len(access)
        access.append(
            {"bufferView": len(views), "componentType": 5121, "normalized": True, "type": "VEC4"}
        )
        views.append({"buffer": 0, "target": 34962})
    changes = {attrs[k]: v for k, v in arrays.items()}
    changes[prim["indices"]] = indices
    data = bytearray()
    for i, view in enumerate(views):
        assert access[i]["bufferView"] == i and "byteStride" not in view
        if i in changes:
            a = changes[i]
            spec = access[i]
            spec["count"] = len(a)
            if "min" in spec:
                spec.update(min=np.atleast_1d(a.min(0)).tolist(), max=np.atleast_1d(a.max(0)).tolist())
            blob = a.tobytes()
        else:
            offset = view.get("byteOffset", 0)
            blob = old[offset : offset + view["byteLength"]]
        view.update(byteOffset=len(data), byteLength=len(blob))
        data.extend(blob)
        data.extend(bytes(-len(data) % 4))
    doc["asset"]["generator"] = "Sunday Rides / Trail wayfinding"
    doc["buffers"][0]["byteLength"] = len(data)
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    return (
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(js) + len(data), len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )


def main(directory):
    for key in ASSETS:
        path = directory / (key + ".glb")
        result = build(path)
        if result != path.read_bytes():
            with NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
                tmp.write(result)
            Path(tmp.name).chmod(0o644)
            Path(tmp.name).replace(path)
        print(key, len(result), "bytes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=PROPS)
    main(parser.parse_args().directory)
