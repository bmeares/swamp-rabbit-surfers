"""Sunday Rides • Reedy River Flying Club. Metres, X right, Y forward, Z up.

python3 assets-src/build_sunday_airplane.py [path/to/airplane.glb]
Needs NumPy, fontTools and Shapely >= 2.1. Either the original or rebuilt
trainer supplies the rig, bind matrices, atlas bindings and markers.
"""

import argparse
import json
import struct
from itertools import pairwise
from math import cos, pi, sin, tau
from pathlib import Path
from tempfile import NamedTemporaryFile

import numpy as np
import shapely as shp
from build_sunday_civic import ROOT, glyph, rgb
from validate_assets import accessor, read_glb

IVORY, OAT = "fff6df", "e6c99e"
PETROL, DEEP = "33877f", "1e5d60"
INK, RUBBER, STEEL = "182637", "24232b", "aeb4ae"
RED, HONEY, FIRE = "ee5133", "ffb833", "ff3822"
SKY, GLASS, HAZE = "8ddaf9", "356886", "c4edef"
LEATHER, SADDLE = "a54b2d", "ea8950"
BOTH = (-1, 1)
X, Y, Z = np.eye(3)


def unit(v):
    return v / np.linalg.norm(v, axis=-1, keepdims=True)


class Plane:
    """Index rigid parts by bone. Smooth only across intentional loft seams."""

    def __init__(self):
        self.vertices = []
        self.indices = []
        self.part = "airframe"
        self.group = 0

    def face(self, points, color, flip=False, smooth=False):
        p = list(reversed(points)) if flip else points
        if not smooth:
            self.group += 1
        off = len(self.vertices)
        for i, xyz in enumerate(p):
            c = color[-1 - i if flip else i] if isinstance(color, list) else color
            self.vertices.append((*xyz, *rgb(c), self.group, self.part))
        for i in range(2, len(p)):
            self.indices.append((off, off + i - 1, off + i))

    def loft(self, rows, color, flip=False, closed=True, caps=False):
        """Ring tangent crossed with progression gives the outer normal."""
        self.group += 1
        for j, (a, b) in enumerate(pairwise(rows)):
            for i in range(len(a) if closed else len(a) - 1):
                k = (i + 1) % len(a)
                c = color(i, j) if callable(color) else color
                if c:
                    self.face([a[i], a[k], b[k], b[i]], c, flip, True)
        if caps:
            for end in (0, -1):
                c = caps if isinstance(caps, str) else color
                self.face(rows[end], c, flip != (end == 0))

    def lathe(self, origin, axis, profile, color, n=16, caps=True):
        axis = unit(np.asarray(axis))
        u = unit(np.cross(axis, X if abs(axis[0]) < 0.8 else Z))
        v = np.cross(axis, u)
        ring = np.array([cos(i * tau / n) * u + sin(i * tau / n) * v for i in range(n)])
        rows = [origin + axis * t + ring * r for t, r in profile]
        self.loft(rows, color, caps=caps)

    def rod(self, a, b, r, c, n=10, r2=None):
        delta = np.subtract(b, a)
        self.lathe(a, delta, [(0, r), (np.linalg.norm(delta), r2 or r)], c, n)

    def stroke(self, points, r, c, n=8):
        for a, b in pairwise(points):
            self.rod(a, b, r, c, n)

    def lens(self, center, radii, c, n=16, m=8):
        rows = []
        for a in np.linspace(-1.51, 1.51, m + 1):
            rows.append(
                [
                    np.add(center, np.multiply(radii, (cos(a) * cos(t), cos(a) * sin(t), sin(a))))
                    for t in np.arange(n) * tau / n
                ]
            )
        self.loft(rows, c, caps=c)

    def cushion(self, x, y, z, w, d, h, r, c):
        # Rolled corners, with continuous highlights along the piping.
        rows = []
        for a in [-1.45, -0.8, 0, 0.8, 1.45]:
            k = r * cos(a)
            rows.append(
                [
                    (
                        x + sx * (w / 2 - r) + k * cos(t),
                        y + sy * (d / 2 - r) + k * sin(t),
                        z + np.sign(a) * (h / 2 - r) + r * sin(a),
                    )
                    for i, (sx, sy) in enumerate([(1, 1), (-1, 1), (-1, -1), (1, -1)])
                    for t in np.linspace(i * pi / 2, (i + 1) * pi / 2, 4)
                ]
            )
        self.loft(rows, c, caps=c)

    def lettering(self, text, project, w, h, c, serif=False):
        letters = [glyph(char, serif) for char in text]
        total = sum(g[0] for g in letters)
        cursor = -total / 2
        for advance, faces, _ in letters:
            for pts, _ in faces:
                self.face([project((cursor + u) * w / total, v * h / 670) for u, v in pts], c)
            cursor += advance

    def arrays(self, joints):
        # Transform once into glTF space. Average unit face normals independently
        # of the paint boundaries, then split at colour and hard normal seams.
        a = np.array([v[:-1] for v in self.vertices])
        joint = np.array([joints[v[-1]] for v in self.vertices])
        xyz = a[:, [0, 2, 1]] * [1, 1, -1]
        ids = np.array(self.indices)
        pts = xyz[ids]
        normal = unit(np.cross(pts[:, 1] - pts[:, 0], pts[:, 2] - pts[:, 0]))
        _, group = np.unique(np.c_[xyz.round(7), a[:, 6]], axis=0, return_inverse=True)
        group = group.ravel()
        n = np.zeros((group.max() + 1, 3))
        np.add.at(n, group[ids.ravel()], np.repeat(normal, 3, axis=0))
        n = unit(n)[group]
        assert np.isfinite(n).all()
        t = np.cross(n, Y)
        t[np.abs(n[:, 1]) > 0.999999] = X
        # Pearl swatch of the shared vehicle atlas, with baked warm bounce.
        shade = 1 + np.minimum(n[:, 1:2], 0) * [0.16, 0.21, 0.24]
        colors = np.rint(255 * ((a[:, 3:6] + 12) / 267) ** 1.86 * shade)
        attrs = np.c_[xyz.round(8), n.round(6), unit(t).round(6), colors, joint]
        _, first, inv = np.unique(attrs, axis=0, return_index=True, return_inverse=True)
        order = np.argsort(first)
        verts = attrs[first[order]]
        return verts, np.argsort(order)[inv.ravel()[ids.ravel()]]


def export(path, g):
    doc, data = read_glb(path)
    (skin,) = doc["skins"]
    (mesh,) = doc["meshes"]
    (p,) = mesh["primitives"]
    assert mesh["name"] == "airplane" and p["material"] == 0
    table = {doc["nodes"][i]["name"]: j for j, i in enumerate(skin["joints"])}
    rest = np.array(accessor(doc, data, skin["inverseBindMatrices"]))
    v, indices = g.arrays(table)
    pos = v[:, :3].astype("<f4")
    bounds = doc["accessors"][p["attributes"]["POSITION"]]
    assert np.array_equal([pos.min(0), pos.max(0)], [bounds["min"], bounds["max"]]), (
        pos.min(0),
        pos.max(0),
    )
    assert set(v[:, 12]) == set(table.values())
    assert 20000 <= len(indices) // 3 <= 41422
    assert len(v) < 65536
    buf = bytearray()
    doc["bufferViews"] = []
    doc["accessors"] = []

    def add(a, dtype="<f4", **params):
        blob = np.asarray(a, dtype=dtype).tobytes()
        idx = len(doc["accessors"])
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(buf), "byteLength": len(blob)})
        buf.extend(blob)
        buf.extend(bytes(-len(buf) % 4))
        kind = "SCALAR" if a.ndim == 1 else "MAT4" if a.shape[1] == 16 else f"VEC{a.shape[1]}"
        component = {"<f4": 5126, "u1": 5121, "<u2": 5123}[dtype]
        doc["accessors"].append(
            dict(bufferView=idx, type=kind, count=len(a), componentType=component, **params)
        )
        return idx

    blank = np.zeros((len(v), 3))
    ones = np.ones(len(v))
    p["attributes"] = {
        "POSITION": add(pos, min=bounds["min"], max=bounds["max"]),
        "NORMAL": add(v[:, 3:6]),
        "TEXCOORD_0": add(np.tile([0.875, 0.375], (len(v), 1))),
        "TANGENT": add(np.c_[v[:, 6:9], ones]),
        "JOINTS_0": add(np.c_[v[:, 12], blank], "u1"),
        "WEIGHTS_0": add(np.c_[ones, blank]),
        "COLOR_0": add(np.c_[v[:, 9:12], ones * 255], "u1", normalized=True),
    }
    p["indices"] = add(indices, "<u2")
    skin["inverseBindMatrices"] = add(rest)
    doc["buffers"] = [{"byteLength": len(buf)}]
    doc["asset"]["generator"] = "Sunday Rides / Reedy River Flying Club"
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    out = (
        struct.pack("<4sIII4s", b"glTF", 2, len(js) + len(buf) + 28, len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(buf), b"BIN\0")
        + buf
    )
    if out != path.read_bytes():
        with NamedTemporaryFile(dir=path.parent, delete=False) as f:
            f.write(out)
        tmp = Path(f.name)
        tmp.chmod(0o644)
        tmp.replace(path)
    print(path, len(indices) // 3, "triangles", len(v), "vertices", len(out), "bytes")


def roundel(g, project, border=IVORY):
    """The club badge. A leaping hare silhouettes against a ridgeline at sunset."""

    def ellipse(x, y, rx, ry, a=0, n=24):
        return shp.Polygon(
            [
                (
                    x + rx * cos(t) * cos(a) - ry * sin(t) * sin(a),
                    y + ry * sin(t) * cos(a) + rx * cos(t) * sin(a),
                )
                for t in np.arange(n) * tau / n
            ]
        )

    def fill(poly, c):
        for triangle in shp.orient_polygons(
            shp.constrained_delaunay_triangles(shp.set_precision(poly, 0.00001))
        ).geoms:
            g.face([project(x, y) for x, y in list(triangle.exterior.coords)[:3]], c)

    rim = ellipse(0, 0, 1, 1, n=40)
    sky = ellipse(0, 0, 0.905, 0.905, n=40)
    hare = shp.union_all(
        [
            ellipse(-0.08, 0.04, 0.385, 0.205, 0.27),
            ellipse(0.32, 0.235, 0.176, 0.17),
            ellipse(0.45, 0.203, 0.119, 0.081, -0.1),
            ellipse(0.076, 0.443, 0.267, 0.063, -0.41),
            ellipse(0.19, 0.488, 0.221, 0.059, -0.96),
            ellipse(0.384, -0.01, 0.271, 0.061, 0.06),
            ellipse(-0.422, -0.148, 0.265, 0.072, 0.26),
            ellipse(-0.568, 0.007, 0.092, 0.092),
        ]
    )
    eye = ellipse(0.377, 0.261, 0.025, 0.025, n=10)
    ridge = shp.Polygon(
        [
            (-1, -1),
            (-1, -0.12),
            (-0.76, -0.04),
            (-0.38, -0.35),
            (-0.13, -0.245),
            (0.1, -0.35),
            (0.58, -0.11),
            (0.72, -0.21),
            (1, 0.05),
            (1, -1),
        ]
    )
    horizon = shp.box(-1, -1, 1, 0.065)
    fill(rim - sky, border)
    fill(hare - eye, IVORY)
    fill(eye, INK)
    fill(sky - hare - horizon - ridge, HONEY)
    fill(sky.intersection(horizon) - hare - ridge, RED)
    fill(sky.intersection(ridge) - hare, DEEP)


# Distance forward, half-beam, keel, lower edge of the racing stripe,
# stripe height, window sill, crown. Deep footwell under the pilot's
# pedals for the existing seated chibi rig (shoe contact at 0.616 m).
STATIONS = [
    (-3.96, 0.055, 1.36, 1.41, 0.05, 1.475, 1.52),
    (-3.65, 0.129, 1.31, 1.40, 0.09, 1.51, 1.59),
    (-3.10, 0.194, 1.21, 1.372, 0.122, 1.535, 1.67),
    (-2.30, 0.307, 1.04, 1.30, 0.157, 1.525, 1.71),
    (-1.50, 0.42, 0.891, 1.213, 0.181, 1.50, 1.755),
    (-1.02, 0.49, 0.795, 1.16, 0.20, 1.475, 1.76),
    (-0.42, 0.592, 0.65, 1.066, 0.25, 1.475, 2.146),
    (0.04, 0.638, 0.555, 0.997, 0.277, 1.475, 2.16),
    (0.32, 0.659, 0.509, 0.963, 0.294, 1.475, 2.16),
    (0.85, 0.666, 0.49, 0.939, 0.31, 1.475, 2.16),
    (1.49, 0.666, 0.49, 0.939, 0.31, 1.475, 2.153),
    (1.70, 0.657, 0.515, 0.964, 0.296, 1.475, 2.01),
    (1.92, 0.633, 0.63, 1.019, 0.26, 1.475, 1.86),
    (2.08, 0.613, 0.76, 1.06, 0.245, 1.475, 1.764),
    (2.26, 0.59, 0.864, 1.098, 0.232, 1.474, 1.76),
    (2.57, 0.562, 0.935, 1.136, 0.216, 1.475, 1.751),
    (3.29, 0.515, 1.006, 1.192, 0.179, 1.488, 1.727),
    (3.6, 0.493, 1.06, 1.23, 0.152, 1.48, 1.703),
    (3.76, 0.457, 1.113, 1.266, 0.112, 1.479, 1.668),
    (3.84, 0.389, 1.173, 1.307, 0.082, 1.474, 1.627),
    (3.86, 0.332, 1.21, 1.34, 0.048, 1.473, 1.61),
]


def glazing(a, b, c, d):
    """Map highlights to a raked, four-cornered pane."""

    def at(u, v):
        return (a * (1 - u) + b * u) * (1 - v) + (d * (1 - u) + c * u) * v

    return at


def fuselage_side(g, s):
    # These stripes are changes of pigment within the skin. Carry the gold
    # piping through each shared cross-section, even around the cowl.
    shell = []
    for y, w, b, a, h, r, t in STATIONS:
        pts = [
            (0, b),
            (0.45, b),
            (0.68, b + 0.025 * (a - b)),
            (0.81, b + 0.09 * (a - b)),
            (0.91, b + 0.23 * (a - b)),
            (0.973, b + 0.5 * (a - b)),
            (0.992, b + 0.74 * (a - b)),
        ]
        pts += [(1, a + h * u) for u in (0, 0.64, 0.74, 0.94, 1)]
        pts.extend(
            [
                (1, r),
                (0.965, r + 0.40 * (t - r)),
                (0.87, r + 0.755 * (t - r)),
                (0.68, r + 0.92 * (t - r)),
                (0.38, r + 0.98 * (t - r)),
                (0, t),
            ]
        )
        shell.append([(s * x * w, y, z) for x, z in pts])

    def paint(i, j):
        if i >= 12 and 5 <= j < 13:
            return None
        if i < 7:
            return DEEP if i < 3 else PETROL
        if i < 11:
            return [PETROL, HONEY, RED, IVORY][i - 7]
        return IVORY

    g.loft(shell, paint, s > 0, False)
    g.face(shell[0], IVORY, s < 0)
    g.face(shell[-1], PETROL, s > 0)
    # Sculpted side ledge. The quarter panel rises into the cabin roof.
    ledge = [row[12] for row in shell[5:14]]
    rear = (s * 0.525, -0.42, 2.145)
    post = (s * 0.548, 0.32, 2.146)
    bow = (s * 0.548, 1.49, 2.146)
    # Raked front and rear posts. Crosswise deck glass meets the
    # actual fuselage crown at both ends.
    for j, (x, y, z), front in [(5, rear, False), (13, bow, True)]:
        row = shell[j][12:]
        upper = [(x * u, y, z + 0.024 * (1 - u * u)) for u in [1, 0.95, 0.85, 0.68, 0.38, 0]]
        g.loft(
            [row, upper],
            lambda i, _, front=front: IVORY if i == 0 else GLASS if not front else None,
            (s > 0) == front,
            False,
        )
        g.rod(row[0], upper[0], 0.046, IVORY, 12)
        g.rod(row[1], upper[1], 0.021, INK, 10)
        if front:
            lo, hi = np.array(row), np.array(upper)
            for a, b in pairwise(range(1, len(row))):
                for f1, f2, c in [
                    (0, 0.052, INK),
                    (0.052, 0.104, GLASS),
                    (0.845, 0.945, SKY),
                    (0.945, 1, INK),
                ]:
                    q = lo * (1 - f1) + hi * f1
                    r = lo * (1 - f2) + hi * f2
                    g.face([q[a], q[b], r[b], r[a]], c, s > 0)
            reflection = glazing(lo[1], lo[-1], hi[-1], hi[1])
            for lo, hi in [(0.07, 0.149), (0.194, 0.221)]:
                g.face(
                    [
                        reflection(lo, 0.12),
                        reflection(hi, 0.12),
                        reflection(hi + 0.343, 0.844),
                        reflection(lo + 0.343, 0.844),
                    ],
                    [GLASS, GLASS, SKY, SKY],
                    s > 0,
                )
    g.stroke(ledge, 0.026, IVORY, 10)
    g.rod(rear, bow, 0.065, IVORY)
    # Rear quarter glass. Broad door opening with dark gasket,
    # sky strip and a highlight at the latch side.
    a, b, c, d = map(np.array, [ledge[0], (s * 0.659, 0.32, 1.475), post, rear])
    for u, v in [(0, 0.415), (0.415, 1)]:
        p = a * (1 - u) + b * u
        q = a * (1 - v) + b * v
        top = d * (1 - u) + c * u
        end = d * (1 - v) + c * v
        g.loft(
            [[p, q], [p * 0.66 + top * 0.34, q * 0.66 + end * 0.34], [top, end]],
            lambda i, j: [DEEP, DEEP, GLASS, GLASS] if j == 0 else [GLASS, GLASS, SKY, SKY],
            s < 0,
            False,
        )
    g.rod(b, c, 0.052, IVORY)
    g.rod((s * 0.611, -0.30, 1.475), (s * 0.54, -0.12, 2.146), 0.026, IVORY)
    a, b, c, d = map(np.array, [(s * 0.659, 0.32, 1.475), ledge[-1], bow, post])
    for u, v, col in [(0, 0.05, INK), (0.05, 0.098, GLASS), (0.83, 0.928, SKY), (0.928, 1, INK)]:
        g.face(
            [a * (1 - u) + d * u, b * (1 - u) + c * u, b * (1 - v) + c * v, a * (1 - v) + d * v],
            col,
            s < 0,
        )

    # Sky and double streaks along the glass edges leave the centre
    # optically clear in the single opaque atlas draw.
    door = glazing(a, b, c, d)
    for lo, hi, col in [(0.025, 0.064, SKY), (0.078, 0.093, HAZE)]:
        g.face(
            [door(lo, 0.098), door(hi, 0.098), door(hi + 0.156, 0.83), door(lo + 0.156, 0.83)],
            col,
            s < 0,
        )
    g.face([door(0.78, 0.83), door(1, 0.47), door(1, 0.83)], [SKY, GLASS, SKY], s < 0)
    g.rod(a, d, 0.027, INK)
    g.rod((s * 0.679, 0.47, 1.382), (s * 0.68, 0.68, 1.382), 0.026, DEEP)
    g.rod((s * 0.697, 0.49, 1.389), (s * 0.697, 0.669, 1.389), 0.018, HONEY)
    g.stroke(
        [
            (s * 0.665, 0.32, 1.474),
            (s * 0.665, 0.32, 0.91),
            (s * 0.643, 0.393, 0.747),
            (s * 0.651, 1.55, 0.747),
            (s * 0.66, 1.633, 0.945),
            (s * 0.666, 1.633, 1.47),
        ],
        0.008,
        DEEP,
    )
    for z in [1.32, 0.96]:
        g.rod((s * 0.675, 1.626, z), (s * 0.675, 1.626, z + 0.085), 0.016, OAT)

    # Tapered tail stripe and lettering follow the boom's planform.
    def mark(u, v):
        y = -1.956 + s * u
        x = np.interp(y, *np.array(STATIONS).T[:2]) + 0.007
        return s * x, y, 1.190 - 0.091 * (y + 1.956) + v

    g.lettering("KGMU", mark, 1.104, 0.103, IVORY)
    g.lettering(
        "Reedy River", lambda u, v: (s * 0.674, 0.952 + s * u, 0.959 + v), 0.791, 0.074, IVORY, True
    )


def fuselage(g):
    for s in BOTH:
        fuselage_side(g, s)
    g.cushion(0, 0.531, 2.152, 1.223, 2.108, 0.168, 0.082, IVORY)
    g.rod((0, 2.08, 1.764), (0, 1.49, 2.17), 0.016, PETROL)
    g.rod((0, -1.02, 1.76), (0, -0.42, 2.17), 0.018, IVORY)


def wing(g, s, name):
    """A cambered section with a closed hinge face on each moving surface."""
    tail = name == "tail"
    stripe = 1.18 if tail else 4.27
    end = 1.86 if tail else 5.5
    bands = [stripe, stripe + 0.065, stripe + 0.109, stripe + 0.214]
    colors = [IVORY, HONEY, IVORY, RED, PETROL]

    def height(x):
        return 1.44 if tail else 2.214 + 0.0184 * x

    def lead(x):
        return -2.55 - 0.17 * x if tail else 2.014 - 0.113 * max(x - 2.3, 0)

    def hinge(x):
        return -3.42 if tail else 0.625 + 0.0065 * x

    def foil(x, shrink=1):
        y = lead(x)
        rear = hinge(x) + 0.014
        yc = (y + rear) / 2
        length = (y - rear) * shrink
        curve = [
            (0, 0),
            (0.009, 0.39),
            (0.031, 0.62),
            (0.07, 0.78),
            (0.139, 0.932),
            (0.225, 0.99),
            (0.33, 1),
            (0.45, 0.958),
            (0.625, 0.82),
            (0.80, 0.58),
            (1, 0.315),
        ]
        profile = curve + [(u, -k * 0.77) for u, k in curve[:0:-1]]
        depth = (0.068 if tail else 0.113 - 0.004 * x) * shrink
        return [(s * x, yc + (0.5 - u) * length, height(x) + depth * k) for u, k in profile]

    def treatment(x):
        return colors[sum(x > b for b in bands)]

    def fixed(i, j):
        mid = (xx[j] + xx[j + 1]) / 2
        if mid < stripe and i in (0, 1, 2, 17, 18, 19):
            return PETROL
        if mid < stripe and i in (3, 16):
            return HONEY
        if i == 10:
            return DEEP
        return treatment(mid)

    xx = (
        ([0.067, 0.25, 0.52, 0.94] if tail else [0, 0.57, 0.86, 1.25, 1.72, 2.30, 2.97, 3.63, 4.03])
        + bands
        + [end - 0.184, end - 0.1, end - 0.04, end]
    )
    rows = [foil(x) for x in xx[:-3]] + [
        foil(end - 0.1, 0.973),
        foil(end - 0.04, 0.892),
        foil(end, 0.695),
    ]
    g.loft(rows, fixed, s < 0)
    g.face(rows[-1], PETROL, s < 0)
    if tail:
        g.face(rows[0], IVORY, s > 0)
    spans = [(0.166, 1.69, "elevator")] if tail else [(0.682, 2.933, "flap"), (2.96, 5.321, "aileron")]
    for start, stop, bone in spans:
        g.part = bone if tail else bone + ("_L" if s < 0 else "_R")
        stations = sorted(
            [x for x in bands if start < x < stop]
            + [start, start + 0.046, (start + stop) / 2, stop - 0.045, stop]
        )

        def control(x):
            h = height(x)
            y = hinge(x) - 0.012
            w = 0.508 - 0.076 * x if tail else 0.503 - 0.046 * max(x - 2.3, 0)
            d = 0.026 if tail else 0.037
            return [
                (s * x, y - w * t, h + d * z)
                for t, z in [
                    (0, 0),
                    (0.021, 0.65),
                    (0.065, 0.97),
                    (0.24, 0.96),
                    (0.52, 0.73),
                    (0.94, 0.37),
                    (1, 0.15),
                    (1, -0.14),
                    (0.95, -0.32),
                    (0.24, -0.77),
                    (0.06, -0.88),
                    (0.018, -0.578),
                ]
            ]

        def control_color(i, j, stations=stations):
            mid = (stations[j] + stations[j + 1]) / 2
            if i in (0, 11):
                return DEEP
            if mid > stripe:
                return treatment(mid)
            return PETROL if i in (4, 5, 6, 7, 8) else IVORY

        g.loft([control(x) for x in stations], control_color, s < 0, caps=DEEP)
        g.part = "airframe"
        for x in [start + 0.104, stop - 0.14]:
            g.rod(
                (s * x, hinge(x) + 0.04, height(x) - 0.019),
                (s * x, hinge(x) - 0.066, height(x) - 0.022),
                0.019,
                DEEP,
            )
    if tail:
        return

    # Asymmetric club and home field insignia for the overhead view.
    def upper(x, y):
        row = np.asarray(foil(abs(x))[:11])
        return x, y, np.interp(y, row[::-1, 1], row[::-1, 2]) + 0.006

    if s < 0:
        roundel(g, lambda u, v: upper(-3.544 + 0.395 * u, 1.258 + 0.395 * v), PETROL)
    else:
        g.lettering("KGMU", lambda u, v: upper(3.117 + u, 0.918 + v), 1.933, 0.423, PETROL)
    # Wing tank fillers and navigation light housings on the rounded tips.
    g.lathe((s * 1.21, 1.44, height(1.21) + 0.108), Z, [(-0.009, 0.085), (0.008, 0.078)], DEEP, 20)
    g.lathe((s * 1.21, 1.44, height(1.21) + 0.118), Z, [(-0.003, 0.057), (0.009, 0.054)], OAT, 20)
    g.lens((s * 5.432, 1.614, 2.325), (0.065, 0.164, 0.068), DEEP)
    g.lens((s * 5.443, 1.69, 2.344), (0.056, 0.126, 0.058), FIRE if s < 0 else "50ffa1")
    # The main lift strut carries a brass cuff and red collar.
    a = np.array([s * 0.579, 0.52, 0.804])
    b = np.array([s * 3.507, 1.023, height(3.507) - 0.032])
    for lo, hi, r, c in [
        (0, 0.112, 0.059, PETROL),
        (0.112, 0.135, 0.061, HONEY),
        (0.135, 0.84, 0.043, IVORY),
        (0.84, 0.88, 0.046, RED),
        (0.88, 1, 0.052, IVORY),
    ]:
        g.rod(a + (b - a) * lo, a + (b - a) * hi, r, c, 12)
    g.lens(a, (0.136, 0.153, 0.095), PETROL)
    g.lens(b, (0.134, 0.167, 0.093), IVORY)
    g.rod((s * 0.614, 0.889, 0.806), (s * 0.891, 0.921, 0.542), 0.03, DEEP)
    g.cushion(s * 0.875, 0.917, 0.535, 0.325, 0.218, 0.057, 0.026, IVORY)
    g.cushion(s * 0.875, 0.917, 0.567, 0.297, 0.205, 0.022, 0.01, RUBBER)


def fin(g):
    # The high point is the crown of the red anti-collision lens.
    rows = []
    for z, front, rear, w in [
        (1.465, -2.013, -3.827, 0.109),
        (1.69, -2.319, -3.83, 0.105),
        (1.78, -2.585, -3.83, 0.095),
        (1.90, -2.733, -3.83, 0.082),
        (2.474, -3.025, -3.83, 0.082),
        (2.538, -3.061, -3.83, 0.082),
        (2.571, -3.079, -3.83, 0.082),
        (2.657, -3.128, -3.83, 0.082),
        (2.681, -3.17, -3.83, 0.078),
        (2.692, -3.221, -3.83, 0.061),
    ]:
        rows.append(
            [
                (w * x, front + (rear - front) * y, z)
                for x, y in [
                    (0, 0),
                    (-0.68, 0.023),
                    (-0.937, 0.069),
                    (-1, 0.128),
                    (-1, 0.884),
                    (-0.66, 1),
                    (0.66, 1),
                    (1, 0.884),
                    (1, 0.128),
                    (0.937, 0.069),
                    (0.68, 0.023),
                ]
            ]
        )
    paint = [IVORY, IVORY, PETROL, PETROL, PETROL, HONEY, RED, RED, RED]
    g.loft(rows, lambda i, j: paint[j], caps=RED)
    for s in BOTH:
        roundel(g, lambda u, v, s=s: (s * 0.086, -3.425 + 0.288 * u, 2.212 + 0.288 * v))
    g.lathe((0, -3.54, 2.679), Z, [(0, 0.073), (0.025, 0.065)], DEEP)
    g.lens((0, -3.54, 2.724), (0.051, 0.056, (2.7758285999298096 - 2.724) / sin(1.51)), FIRE)
    g.part = "rudder"
    rows = []
    for z, y in [
        (1.403, -4.099),
        (1.507, -4.14),
        (1.86, -4.133),
        (2.47, -4.068),
        (2.54, -4.053),
        (2.577, -4.044),
        (2.631, -4.025),
        (2.673, -3.986),
        (2.685, -3.93),
    ]:
        rows.append(
            [
                (x, -3.844 + (y + 3.844) * f, z)
                for x, f in [
                    (0, 0),
                    (-0.044, 0.032),
                    (-0.06, 0.205),
                    (-0.031, 0.946),
                    (-0.021, 1),
                    (0.021, 1),
                    (0.031, 0.946),
                    (0.06, 0.205),
                    (0.044, 0.032),
                ]
            ]
        )
    g.loft(
        rows,
        lambda i, j: HONEY if j == 4 else RED if j > 4 else DEEP if i in [0, 8] else PETROL,
        caps=RED,
    )
    g.lens((0, -4.095, 1.676), (0.046, 0.041, 0.046), IVORY)
    g.part = "airframe"
    for s in BOTH:
        g.rod((s * 0.068, -3.63, 1.726), (s * 0.59, -4.043, 1.769), 0.009, STEEL)
        g.lens((s * 0.59, -4.043, 1.769), (0.019, 0.037, 0.019), RED, 10, 4)


def wheel(g, x, y, r, bone):
    g.part = bone
    s = -1 if x < 0 else 1 if x > 0 else 0
    c = np.array([x, y, r])
    if s:
        # Spring gear blade, tapered from the inboard fairing to the axle.
        g.rod((s * 0.44, 0.25, 1.04), c + 0.056 * Z, 0.075, IVORY, 16, 0.047)
        g.rod((s * 0.794, 0.183, 0.658), c + 0.05 * Z, 0.053, PETROL, 14, 0.046)
    else:
        g.rod((0, y, 1.038), (0, y, 0.583), 0.074, PETROL, 16, 0.06)
        g.rod((0, y, 0.644), (0, y, 0.375), 0.042, STEEL, 16)
        for side in BOTH:
            g.rod((0, y, 0.433), c + side * 0.091 * X, 0.026, DEEP)
    # Turned tyres and two-tone spun aluminium hubcaps.
    tread = [
        (-0.326, 0.497),
        (-0.337, 0.703),
        (-0.315, 0.856),
        (-0.254, 0.937),
        (-0.18, 0.985),
        (-0.106, 1),
        (0.106, 1),
        (0.18, 0.985),
        (0.254, 0.937),
        (0.315, 0.856),
        (0.337, 0.703),
        (0.326, 0.497),
    ]
    g.lathe(c, X, [(d * r, q * r) for d, q in tread], RUBBER, 32)
    for side in BOTH:
        axis = side * X
        g.lathe(c, axis, [(0.29 * r, 0.572 * r), (0.36 * r, 0.57 * r), (0.389 * r, 0.456 * r)], OAT, 24)
        g.lathe(c, axis, [(0.38 * r, 0.398 * r), (0.407 * r, 0.369 * r)], DEEP, 20)
        g.lathe(c, axis, [(0.395 * r, 0.235 * r), (0.431 * r, 0.203 * r)], HONEY, 16)
    # Streamlined, arched wheel pants with an integral painted belt.
    rows = []
    for u, k in [
        (-2.06, 0.065),
        (-1.794, 0.323),
        (-1.27, 0.714),
        (-0.68, 0.95),
        (-0.18, 1),
        (0.36, 0.98),
        (0.853, 0.827),
        (1.115, 0.55),
        (1.223, 0.237),
        (1.245, 0.105),
    ]:
        ring = [
            (0, -0.04),
            (0.632, -0.03),
            (0.898, 0.003),
            (1, 0.096),
            (1, 0.233),
            (0.997, 0.292),
            (0.952, 0.417),
            (0.848, 0.59),
            (0.68, 0.744),
            (0.5, 0.82),
            (0.26, 0.867),
            (0, 0.89),
        ]
        ring += [(-u, v) for u, v in ring[-2:0:-1]]
        rows.append([c + r * np.array([0.476 * k * a, u, 0.439 - 0.058 * u + k * b]) for a, b in ring])

    def belt(i, j):
        k = min(i, len(rows[0]) - 1 - i)
        return PETROL if k < 4 else HONEY if k == 4 else RED if k == 5 else IVORY

    g.loft(rows, belt, True, caps=PETROL)
    g.part = "airframe"


def motor(g):
    for s in BOTH:
        # Rolled cowling intakes with recessed grille and lip.
        g.lens((s * 0.264, 3.837, 1.448), (0.163, 0.05, 0.116), HONEY, 18, 10)
        g.lens((s * 0.264, 3.866, 1.448), (0.141, 0.044, 0.092), INK, 18, 10)
        for z in [1.413, 1.464]:
            g.rod((s * 0.182, 3.91, z), (s * 0.36, 3.901, z), 0.009, STEEL)
        for i in range(4):
            y = 2.415 + i * 0.115
            x = np.interp(y, *np.array(STATIONS).T[:2])
            g.rod((s * (x - 0.016), y, 1.512), (s * (x + 0.009), y - 0.058, 1.378), 0.017, DEEP)
        g.rod((s * 0.262, 2.72, 1.075), (s * 0.272, 2.577, 0.803), 0.043, STEEL)
        g.rod((s * 0.272, 2.577, 0.803), (s * 0.273, 2.556, 0.782), 0.037, INK)
        g.lens((s * 0.239, 3.834, 1.236), (0.082, 0.071, 0.071), DEEP)
        g.lens((s * 0.239, 3.862, 1.236), (0.066, 0.062, 0.057), "ffef95")
    g.lathe((0, 3.838, 1.43), Y, [(0, 0.178), (0.086, 0.178)], INK, 32)
    g.part = "prop"
    spinner = [
        (3.909, 0.213),
        (3.934, 0.216),
        (3.966, 0.211),
        (4.01, 0.201),
        (4.069, 0.171),
        (4.119, 0.131),
        (4.161, 0.072),
        (4.179981231689453, 0.012),
    ]
    g.lathe(
        (0, 0, 1.43), Y, spinner, lambda i, j: DEEP if j == 0 else HONEY if j == 1 else RED, 32, caps=RED
    )
    for s in BOTH:
        rows = []
        for r, w, skew in [
            (0.103, 0.039, 0),
            (0.212, 0.069, 0.008),
            (0.448, 0.092, 0.035),
            (0.708, 0.084, 0.036),
            (0.836, 0.072, 0.016),
            (0.875, 0.07, 0.010),
            (0.94, 0.064, -0.002),
            (0.979, 0.057, -0.009),
            (1.002, 0.04, -0.014),
            (1.015, 0.015, -0.016),
        ]:
            row = []
            for t in np.arange(16) * tau / 16:
                a = w * cos(t)
                v = skew + a
                row.append(
                    (
                        s * (0.82 * r - 0.57236 * v),
                        4.015 + 0.022 * sin(t) + a * (0.645 - 0.58 * r),
                        1.43 + s * (0.57236 * r + 0.82 * v),
                    )
                )
            rows.append(row)
        g.loft(
            rows,
            lambda i, j: RUBBER if j < 4 else IVORY if j in (4, 6) else HONEY if j == 5 else RED,
            True,
            caps=RED,
        )
    g.part = "airframe"


def inside(g):
    g.cushion(0, 1.625, 1.309, 1.156, 0.332, 0.36, 0.073, DEEP)
    g.cushion(0, 1.641, 1.485, 1.202, 0.432, 0.089, 0.04, INK)
    for s in BOTH:
        x = s * 0.269
        g.cushion(x, 0.893, 0.911, 0.481, 0.426, 0.146, 0.071, SADDLE)
        g.cushion(x, 0.637, 1.253, 0.459, 0.143, 0.738, 0.071, LEATHER)
        g.cushion(x, 0.697, 1.318, 0.38, 0.061, 0.534, 0.03, SADDLE)
        g.cushion(x, 0.639, 1.691, 0.356, 0.152, 0.211, 0.075, SADDLE)
        for i in [-1, 0, 1]:
            g.rod((x + i * 0.086, 0.73, 1.145), (x + i * 0.086, 0.73, 1.523), 0.008, LEATHER)
        g.cushion(x, 0.648, 1.61, 0.315, 0.124, 0.055, 0.025, OAT)
        for i in [-1, 0, 1]:
            a = np.array([x + i * 0.125, 1.47, 1.403])
            g.rod(a, a - 0.028 * Y, 0.057, IVORY, 16)
            g.rod(a - 0.028 * Y, a - 0.033 * Y, 0.048, INK, 16)
            g.rod(a - 0.038 * Y, a - 0.038 * Y + 0.03 * Z + 0.014 * X, 0.006, HONEY)
        g.rod((x, 1.56, 1.251), (x, 1.293, 1.251), 0.018, STEEL)
        g.stroke(
            [
                (x + 0.13 * i, 1.293, z)
                for i, z in [
                    (-1, 1.366),
                    (-0.91, 1.278),
                    (-0.6, 1.249),
                    (0.6, 1.249),
                    (0.91, 1.278),
                    (1, 1.366),
                ]
            ],
            0.017,
            INK,
        )
    g.cushion(0, -0.094, 1.149, 0.928, 0.275, 0.58, 0.106, LEATHER)
    g.cushion(0, 0.665, 2.084, 1.048, 1.695, 0.08, 0.039, OAT)
    g.rod((0, 0.366, 2.219), (0, 0.221, 2.589), 0.023, IVORY, 12, 0.011)
    g.lens((0, 0.366, 2.232), (0.065, 0.13, 0.039), PETROL)
    g.lens((0, 0.221, 2.589), (0.017, 0.029, 0.018), RED, 10, 4)


def build(path):
    g = Plane()
    fuselage(g)
    fin(g)
    for s, side in [(-1, "L"), (1, "R")]:
        wing(g, s, "wing")
        wing(g, s, "tail")
        wheel(g, s * 1.12, 0.12, 0.25, "gear_" + side)
    wheel(g, 0, 2.70, 0.21, "gear_nose")
    motor(g)
    inside(g)
    export(path, g)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "path", type=Path, nargs="?", default=ROOT / "game/assets/v2/vehicles/airplane.glb"
    )
    build(parser.parse_args().path)
