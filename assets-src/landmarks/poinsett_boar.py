"""Poinsett Plaza, Greenville SC. Run python3 assets-src/landmarks/poinsett_boar.py (numpy).

Original hand-profiled low-poly bronze. Visual references for stance and relief only:
https://greenvillelibrary.contentdm.oclc.org/digital/collection/p17168coll11/id/305/
https://commons.wikimedia.org/wiki/File:Greenville_-_Il_Porcellino.jpg

One metre per unit. Place the origin on the plinth. -Z faces the plaque, +Y is up.
The 1.42 x 1.96 casting seats the separate grate at (.13, .105, -.776).
"""

import itertools
import json
import struct
from math import cos, sin, tau
from pathlib import Path

import numpy as np

OUT = Path(__file__).resolve().parents[2] / "game/assets/v3/poinsett_boar"
X, Y, Z = np.eye(3)
NOSE = np.array([0.14, 0.77, -0.82])
OUTLET = np.array([0.13, 0.666, -0.776])
SIDE = cos(0.45) * X + sin(0.45) * Z
BACK = np.cross(SIDE, Y)


def head(x, y, depth):
    return NOSE + x * SIDE + (y - NOSE[1]) * Y + depth * BACK


def unit(v):
    return v / np.linalg.norm(v)


def pigment(hex_srgb):
    return (np.array(list(bytes.fromhex(hex_srgb))) / 255) ** 2.2


BRONZE = pigment("736351")
OXIDE = pigment("537365")
EDGE = pigment("ae9361")
GOLD = pigment("dabb80")
DARK = pigment("372820")
DEEP = pigment("191718")


class Cast:
    def __init__(self, far):
        self.far = far
        self.xyz, self.rgb, self.tris = [], [], [[], []]

    def ring(self, points, color):
        start = len(self.xyz)
        self.xyz.extend(points)
        self.rgb.extend(np.broadcast_to(color, (len(points), 3)))
        return np.arange(start, len(self.xyz))

    def join(self, a, b, polished=False):
        """Join two ordered rings. A singleton is the tip or centre of a fan."""
        faces = self.tris[int(polished and not self.far)]
        for i in range(max(len(a), len(b))):
            if len(a) > 1:
                faces.append((a[i - 1], a[i], b[i % len(b)]))
            if len(b) > 1:
                faces.append((a[(i - 1) % len(a)], b[i], b[i - 1]))

    def loft(self, sections, colors, polished=False):
        """Connect skins from back to front, orient faces along the sweep."""
        step = np.mean(sections[-1], axis=0) - np.mean(sections[0], axis=0)
        a, b, c = sections[0][:3]
        flip = np.dot(np.cross(b - a, c - b), step) < 0
        rings = [self.ring(p, rgb) for p, rgb in zip(sections, colors, strict=True)]

        def cap(i):
            tint = np.broadcast_to(colors[i], (len(sections[i]), 3)).mean(axis=0)
            return self.ring([np.mean(sections[i], axis=0)], tint)

        rings = [cap(0), *rings, cap(-1)]
        if flip:
            rings = [r[::-1] for r in rings]
        for a, b in itertools.pairwise(rings):
            self.join(a, b, polished)

    def sweep(self, rows, color=BRONZE, sides=8, axis=X, polished=False):
        """Ellipse sections normal to a spine. Each row is centre, radii, optional tint."""
        sections, colors = [], []
        angles = np.arange(sides)[:, None] * (tau / sides)
        for i, (point, width, depth, *tint) in enumerate(rows):
            tangent = unit(np.subtract(rows[min(i + 1, len(rows) - 1)][0], rows[max(i - 1, 0)][0]))
            cross = unit(np.cross(tangent, axis))
            axis = np.cross(cross, tangent)
            sections.append(point + width * axis * np.cos(angles) + depth * cross * np.sin(angles))
            colors.append(tint[0] if tint else color)
        self.loft(sections, colors, polished)

    def bead(self, p, u, v, w, color, sides=8, polished=False):
        angles = np.arange(sides)[:, None] * (tau / sides)
        contour = np.cos(angles) * u + np.sin(angles) * v
        self.loft(
            [p + contour * 0.64 - 0.74 * w, p + contour, p + contour * 0.64 + 0.74 * w], [color] * 3, polished
        )

    def save(self, path):
        positions = np.array(self.xyz)
        faces = np.concatenate([np.array(f) for f in self.tris if f])
        a, b, c = positions[faces].transpose(1, 0, 2)
        normal = np.cross(b - a, c - a)
        assert np.min(np.linalg.norm(normal, axis=1)) > 1e-10
        normals = np.zeros_like(positions)
        for corner in faces.T:
            np.add.at(normals, corner, normal / np.sqrt(np.linalg.norm(normal, axis=1))[:, None])
        normals /= np.linalg.norm(normals, axis=1)[:, None]
        assert np.isfinite(normals).all()
        assert (positions[:, 1] >= 0).all()
        # Air and rain leave a cooler cast on upward planes. Keep the rubbed spots warm.
        x, y, z = positions.T
        age = np.clip(
            0.14
            + 0.22 * normals[:, 1]
            + 0.13 * np.sin(x * 24 + z * 14)
            + 0.12 * np.sin(33 * y - z * 26)
            + 0.08 * np.cos(42 * x - 31 * y),
            0,
            0.65,
        )
        colors = np.array(self.rgb)
        mask = (age + 0.1) * np.clip(1 - abs(colors[:, 0] - BRONZE[0]) * 7, 0, 1)
        colors += (OXIDE - colors) * mask[:, None]
        cast = np.sin(49 * x + 36 * y + 8 * z) * np.cos(32 * y - 41 * z)
        colors *= np.clip(0.94 + 0.17 * normals[:, 1] + 0.17 * cast, 0.65, 1.24)[:, None]
        rgba = np.column_stack([np.clip(colors, 0, 1), np.ones(len(colors))])
        blob = bytearray()
        views, accessors = [], []

        def add(data, kind, component, **extras):
            array = np.ascontiguousarray(data)
            views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": array.nbytes})
            blob.extend(array.tobytes())
            blob.extend(b"\0" * (-len(blob) % 4))
            accessors.append(
                dict(
                    bufferView=len(views) - 1, count=len(array), type=kind, componentType=component, **extras
                )
            )
            return len(accessors) - 1

        points = positions.astype("<f4")
        primitives, materials = [], []
        for index, triangles in enumerate(self.tris):
            if triangles:
                used, local = np.unique(np.array(triangles).ravel(), return_inverse=True)
                assert len(used) < 65535
                pos = points[used]
                attributes = {
                    "POSITION": add(pos, "VEC3", 5126, min=pos.min(0).tolist(), max=pos.max(0).tolist()),
                    "NORMAL": add(normals[used].astype("<f4"), "VEC3", 5126),
                    "COLOR_0": add(np.rint(255 * rgba[used]).astype("u1"), "VEC4", 5121, normalized=True),
                }
                indices = add(local.astype("<u2"), "SCALAR", 5123)
                primitives.append({"attributes": attributes, "indices": indices, "material": index})
                materials.append(
                    {
                        "name": ["Patinated bronze", "Hand polished bronze"][index],
                        "pbrMetallicRoughness": {
                            "metallicFactor": [0.42, 0.61][index],
                            "roughnessFactor": [0.56, 0.34][index],
                        },
                    }
                )
        doc = {
            "asset": {"version": "2.0"},
            "scene": 0,
            "scenes": [{"nodes": [0]}],
            "nodes": [{"mesh": 0, "name": path.stem}],
            "meshes": [{"primitives": primitives}],
            "materials": materials,
            "accessors": accessors,
            "bufferViews": views,
            "buffers": [{"byteLength": len(blob)}],
        }
        header = json.dumps(doc, separators=(",", ":")).encode()
        header += b" " * (-len(header) % 4)
        path.write_bytes(
            struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(blob), len(header), b"JSON")
            + header
            + struct.pack("<I4s", len(blob), b"BIN\0")
            + blob
        )
        print(path.name, len(faces), "triangles,", path.stat().st_size, "bytes")


def torso(m):
    # Rising off one hip. The top of each section tilts back as the neck comes up.
    profiles = [
        (0.21, 0.23, 0.78, 0.062, 0.065, 0.04),
        (0.20, 0.25, 0.70, 0.176, 0.146, 0.048),
        (0.16, 0.305, 0.54, 0.218, 0.178, 0.062),
        (0.082, 0.367, 0.34, 0.218, 0.185, 0.066),
        (-0.006, 0.422, 0.161, 0.223, 0.207, 0.094),
        (-0.086, 0.502, -0.028, 0.234, 0.211, 0.128),
        (-0.126, 0.584, -0.172, 0.216, 0.163, 0.178),
        (-0.107, 0.711, -0.262, 0.196, 0.127, 0.177),
        (-0.074, 0.86, -0.346, 0.161, 0.096, 0.146),
        (-0.062, 0.95, -0.37, 0.098, 0.046, 0.082),
    ]
    if not m.far:
        ruff(m, np.array(profiles))
    if m.far:
        profiles = profiles[1:3] + profiles[4:7] + profiles[8:9]
    a = np.arange(8 if m.far else 16)[:, None] * tau / (8 if m.far else 16)
    rings = [
        np.array([x, y, z]) + w * np.cos(a) * X + np.sin(a) * (h * Y + d * Z) for x, y, z, w, h, d in profiles
    ]
    m.loft(rings, [BRONZE] * len(rings))
    for sign in (1, -1):
        shoulder = np.array([-0.113 + 0.146 * sign, 0.526, -0.149])
        foot = np.array([-0.154 + 0.205 * sign, 0.136, -0.436 + 0.018 * sign])
        rows = [
            (shoulder + 0.128 * Y, 0.047, 0.058),
            (shoulder, 0.096, 0.132),
            (shoulder - 0.111 * Y + 0.018 * sign * X - 0.055 * Z, 0.068, 0.081),
            (foot + 0.149 * Y + 0.113 * Z - 0.022 * sign * X, 0.047, 0.050),
            (foot + 0.092 * Y + 0.068 * Z, 0.050, 0.057),
            (foot + 0.040 * Y + 0.034 * Z, 0.043, 0.045),
            (foot, 0.054, 0.049),
        ]
        m.sweep(rows[1::2] + rows[-1:] if m.far else rows, sides=5 if m.far else 10)
        hoof(m, foot, unit(0.31 * sign * X - Z))
    # The visible rear knee extends sideways. Its cannon bone returns toward the viewer.
    # The thigh flattens into the flank. Keep its transverse sections parallel so
    # the inside of the stifle stays smooth even where the leg doubles back.
    thigh = [
        (0.125, 0.274, 0.552, 0.119, 0.126),
        (0.229, 0.294, 0.513, 0.161, 0.184),
        (0.309, 0.298, 0.465, 0.146, 0.174),
        (0.382, 0.292, 0.412, 0.117, 0.151),
        (0.439, 0.269, 0.369, 0.089, 0.106),
        (0.466, 0.247, 0.381, 0.043, 0.064),
    ]
    if m.far:
        thigh = thigh[::2]
    count = 6 if m.far else 12
    angle = np.arange(count)[:, None] * tau / count
    m.loft(
        [np.array([x, y, z]) + h * np.cos(angle) * Y + d * np.sin(angle) * Z for x, y, z, h, d in thigh],
        [BRONZE] * len(thigh),
    )
    m.sweep(
        [
            ((0.375, 0.264, 0.37), 0.072, 0.083),
            ((0.421, 0.238, 0.418), 0.088, 0.091),
            ((0.48, 0.18, 0.513), 0.069, 0.073),
            ((0.515, 0.145, 0.609), 0.053, 0.062),
        ],
        axis=Y,
        sides=5 if m.far else 10,
    )
    m.sweep(
        [
            ((0.515, 0.143, 0.633), 0.054, 0.053),
            ((0.533, 0.137, 0.436), 0.044, 0.042),
            ((0.514, 0.142, 0.282), 0.039, 0.041),
        ],
        sides=5 if m.far else 8,
    )
    hoof(m, np.array([0.514, 0.14, 0.282]), unit(0.47 * X - Z))
    m.sweep(
        [
            ((0.09, 0.25, 0.60), 0.158, 0.142),
            ((-0.058, 0.216, 0.461), 0.132, 0.132),
            ((-0.121, 0.166, 0.292), 0.078, 0.088),
            ((-0.127, 0.139, 0.205), 0.052, 0.059),
        ],
        sides=6 if m.far else 10,
    )
    hoof(m, np.array([-0.127, 0.137, 0.205]), unit(-0.91 * X - 0.39 * Z))


def hoof(m, ankle, front):
    across = np.cross(front, Y)
    for toe in [0] if m.far else [-1, 1]:

        def centre(l, toe=toe):
            return ankle + front * l + toe * (0.019 + l * 0.134) * across

        width = 0.055 if m.far else 0.026
        m.sweep(
            [
                (centre(-0.016), width, 0.041, BRONZE),
                (centre(0.039) - 0.002 * Y, width, 0.039),
                (centre(0.102) - 0.017 * Y, width * 0.77, 0.021, BRONZE * 0.79),
            ],
            DARK,
            5 if m.far else 7,
            across,
        )
        if not m.far and ankle[2] < 0:
            m.sweep(
                [
                    (ankle - 0.042 * front + 0.049 * Y + toe * 0.027 * across, 0.013, 0.018),
                    (ankle - 0.07 * front + 0.006 * Y + toe * 0.028 * across, 0.005, 0.007),
                ],
                DARK,
                5,
                across,
            )


def face(m):
    # Stations measured backwards from the nose. Drop the crest between the brows.
    def muzzle(rows, n, polished=False):
        angles = np.arange(n)[:, None] * tau / n
        rings = [
            head(width * np.cos(angles), mid + height * np.sin(angles), depth - tilt * np.sin(angles))
            for depth, mid, width, height, tilt, _ in rows
        ]
        m.loft(rings, [row[-1] for row in rows], polished)

    skull = [
        (0.012, 0.774, 0.055, 0.046, 0.007, EDGE),
        (0.064, 0.786, 0.063, 0.057, 0.006, EDGE * 0.88),
        (0.133, 0.802, 0.079, 0.074, 0.007, BRONZE),
        (0.178, 0.823, 0.092, 0.083, -0.002, BRONZE),
        (0.225, 0.854, 0.100, 0.102, -0.009, BRONZE * 0.76),
        (0.274, 0.886, 0.118, 0.135, -0.018, BRONZE),
        (0.343, 0.893, 0.161, 0.173, -0.020, BRONZE),
        (0.409, 0.890, 0.174, 0.179, -0.021, BRONZE),
        (0.476, 0.877, 0.153, 0.158, -0.025, BRONZE),
        (0.541, 0.875, 0.087, 0.096, -0.010, BRONZE),
    ]
    muzzle(skull[::2] if m.far else skull, 8 if m.far else 16)
    jaw = [
        (0.044, 0.675, 0.036, 0.015, 0, BRONZE * 0.75),
        (0.062, 0.675, 0.053, 0.022, 0, BRONZE * 1.3),
        (0.131, 0.684, 0.068, 0.031, 0, BRONZE * 1.17),
        (0.20, 0.715, 0.083, 0.041, 0, BRONZE),
        (0.265, 0.756, 0.118, 0.073, 0.016, BRONZE),
        (0.376, 0.788, 0.139, 0.098, 0.013, BRONZE),
        (0.454, 0.803, 0.109, 0.091, 0, BRONZE),
    ]
    muzzle(jaw[::2] if m.far else jaw, 6 if m.far else 12)
    if not m.far:
        muzzle(
            [
                (0.071, 0.71, 0.031, 0.019, 0, DEEP),
                (0.145, 0.717, 0.05, 0.03, 0, DEEP),
                (0.236, 0.752, 0.084, 0.052, 0, DARK),
            ],
            10,
        )
        m.bead(OUTLET + 0.008 * Y + 0.003 * BACK, 0.014 * SIDE, 0.012 * BACK, 0.011 * Y, BRONZE, 10, True)
        m.bead(OUTLET, 0.008 * SIDE, 0.008 * BACK, 0.004 * Y, DEEP, 8)
    # Flared oval rim and dark recessed nares.
    nose = [
        (-0.006, 0.77, 0.057, 0.044, 0.009, GOLD),
        (0.003, 0.77, 0.068, 0.049, 0.010, GOLD),
        (0.017, 0.772, 0.070, 0.051, 0.010, GOLD * 0.86),
        (0.029, 0.773, 0.057, 0.046, 0.009, EDGE),
    ]
    muzzle(nose[::2] if m.far else nose, 8 if m.far else 16, True)
    for s in (-1, 1):
        if m.far:
            for point, u, v in [
                (head(s * 0.026, 0.77, -0.008), 0.014 * SIDE, 0.017 * Y - 0.003 * BACK),
                (head(s * 0.11, 0.932, 0.27), 0.018 * SIDE + s * 0.026 * BACK, 0.021 * Y),
            ]:
                m.join(m.ring([point + u, point - v, point - u, point + v], DEEP), m.ring([point], DEEP))
        else:
            p = head(s * 0.026, 0.77, -0.0065)
            u = s * 0.015 * SIDE + 0.004 * Y
            v = 0.017 * Y - s * 0.004 * SIDE - 0.003 * BACK
            angles = np.arange(10)[:, None] * tau / 10
            loop = np.cos(angles) * s * u - np.sin(angles) * v
            lip = [
                m.ring(p + loop * 1.19 + 0.002 * BACK, GOLD),
                m.ring(p + loop - 0.004 * BACK, GOLD * 0.75),
                m.ring(p + loop * 0.83 - 0.0041 * BACK, DARK),
                m.ring([p - 0.001 * BACK], DEEP),
            ]
            for a, b in itertools.pairwise(lip):
                m.join(a, b, True)
            # Cheek and sweeping brow, hooded almond eye.
            m.bead(head(s * 0.081, 0.825, 0.307), 0.079 * SIDE, 0.087 * Y, 0.089 * BACK, BRONZE, 11)
            outward = s * 0.81 * SIDE - 0.586 * BACK
            along = 0.81 * BACK + s * 0.586 * SIDE
            eye = head(s * 0.094, 0.932, 0.269)
            m.bead(eye, 0.039 * along + 0.004 * Y, 0.026 * Y, 0.014 * outward, DARK, 10)
            m.bead(
                eye + 0.009 * outward, 0.025 * along + 0.003 * Y, 0.021 * Y, 0.013 * outward, DEEP, 10, True
            )
            m.bead(
                eye + 0.020 * outward + 0.007 * Y - 0.008 * along,
                0.005 * along,
                0.005 * Y,
                0.004 * outward,
                GOLD * 1.4,
                6,
                True,
            )
            m.sweep(
                [
                    (eye - 0.046 * along + 0.009 * Y, 0.005, 0.006),
                    (eye - 0.021 * along + 0.029 * Y, 0.013, 0.015),
                    (eye + 0.015 * along + 0.036 * Y, 0.015, 0.020),
                    (eye + 0.061 * along + 0.024 * Y, 0.015, 0.022),
                    (eye + 0.088 * along + 0.016 * Y, 0.007, 0.010),
                ],
                BRONZE * 1.17,
                7,
                Y,
            )
            m.sweep(
                [
                    (eye - 0.032 * along - 0.004 * Y, 0.002, 0.004),
                    (eye - 0.016 * Y + 0.009 * outward, 0.006, 0.008),
                    (eye + 0.038 * along + 0.003 * Y, 0.004, 0.005),
                ],
                BRONZE,
                5,
                Y,
            )
        tusk = [
            (head(s * 0.061, 0.709, 0.142), 0.021, 0.022, EDGE * 0.66),
            (head(s * 0.086, 0.743, 0.128), 0.017, 0.017, EDGE),
            (head(s * 0.095, 0.776, 0.124), 0.011, 0.012, GOLD * 0.82),
            (head(s * 0.098, 0.807, 0.141), 0.002, 0.003, GOLD),
        ]
        m.sweep(tusk[::2] + tusk[-1:] if m.far else tusk, EDGE, 4 if m.far else 8, SIDE, True)
        ear(m, s)


def ear(m, s):
    # Dished shell with a turned lip. One ear twists toward the square.
    origin = head(s * 0.139, 1.067, 0.395)
    u = s * 0.92 * SIDE + 0.39 * BACK
    normal = 0.39 * s * SIDE - 0.92 * BACK
    outline = [
        (-0.079, -0.069),
        (-0.064, 0.024),
        (-0.024, 0.067),
        (0.032, 0.113),
        (0.06, 0.12),
        (0.082, 0.098),
        (0.087, 0.047),
        (0.08, 0.006),
        (0.06, -0.047),
        (0.014, -0.078),
        (-0.035, -0.092),
    ]
    if m.far:
        outline = outline[::2]
    boundary = np.array(
        [
            x * u + y * Y + (0.079 * x + (0.20 if s > 0 else -0.17) * y) * normal + (s < 0) * 0.11 * y * Y
            for x, y in outline
        ]
    )
    if s < 0:
        boundary = boundary[::-1]
    # Rim order is clockwise in the (u, Y) plane, viewed along the head's +depth.
    rings = [m.ring([origin - 0.045 * normal], BRONZE)]
    for scale, projection, color in (
        [(1, 0, BRONZE)]
        if m.far
        else [
            (0.65, -0.032, BRONZE),
            (1, 0.001, BRONZE),
            (0.89, 0.018, BRONZE * 1.72),
            (0.72, 0.011, BRONZE),
            (0.54, -0.011, DARK),
        ]
    ):
        rings.append(m.ring(origin + boundary * scale + projection * normal, color))
    rings.append(m.ring([origin - 0.026 * normal], DARK))
    for a, b in itertools.pairwise(rings):
        m.join(a, b)


def lock(m, root, middle, tip, lateral, height, tint):
    # A scooped crest with a sharp ridge and a wide root sunk into the coat.
    side = unit(lateral)
    up = unit(np.cross(side, tip - root))
    if np.dot(up, height) < 0:
        side = -side
    w = np.linalg.norm(lateral)
    rings = []
    for point, scale, c in [(root, 0.77, 0.78), (middle, 1, 1), (tip, 0.055, 1.24)]:
        ring = [
            point + scale * (w * side * x + height * y)
            for x, y in [(-1, 0), (-0.33, 0.87), (0.20, 1), (1, 0), (0, -0.69)]
        ]
        rings.append(m.ring(ring, tint * c))
    m.join(rings[0], rings[1])
    m.join(rings[1], rings[2])
    m.join(rings[2], m.ring([tip + 0.004 * unit(tip - middle)], tint))


def ruff(m, rows):
    # Sample the actual shoulder surface so the strands fan out along the curve.
    def skin(t, a, depth):
        i = int(t)
        x, y, z, w, h, d = rows[i] * (1 + i - t) + rows[i + 1] * (t - i)
        n = unit(np.array([sin(a), cos(a) * h / w, cos(a) * d / w]))
        return np.array([x + w * sin(a), y + h * cos(a), z + d * cos(a)]) + depth * n, n

    for s in (-1, 1):
        for j in range(6):
            for i in range(9 - j // 2):
                t = 8.71 - 0.52 * i - 0.11 * j + 0.08 * sin(4 * i + j * s)
                angle = s * (0.11 + 0.30 * j + 0.047 * sin(i * 3 + j))
                p, _ = skin(t, angle, -0.023)
                q, n = skin(t - 0.32, angle + s * (0.042 + 0.024 * j), 0.006)
                r, _ = skin(
                    t - 0.85 + 0.14 * cos(i * 3 + j),
                    angle + s * (0.154 + 0.073 * j),
                    0.004 + 0.009 * cos(i * 3 + j),
                )
                lock(
                    m,
                    p,
                    q,
                    r,
                    unit(np.cross(n, r - p)) * (0.032 + 0.002 * j),
                    n * (0.026 - 0.002 * j),
                    BRONZE * (0.98 + 0.14 * sin(i * 7 + j * 3 + s)),
                )


def mane(m):
    for s in [-1, 0, 1] if not m.far else [0]:
        for i in range(3):
            d = 0.295 + 0.046 * i - 0.013 * abs(s)
            h = 1.015 + 0.023 * sin(i * 0.95) - 0.012 * abs(s)
            lock(
                m,
                head(0.036 * s, h, d),
                head(0.039 * s, h + 0.041, d + 0.052),
                head(0.052 * s + 0.009 * sin(4 * i), h + 0.049 - 0.009 * i, d + 0.101),
                0.034 * SIDE,
                0.023 * Y,
                BRONZE,
            )
    if m.far:
        return
    for s in (-1, 1):
        for i in range(5):
            d = 0.261 + i * 0.039
            for j in range(2):
                x = 0.121 + 0.037 * sin(i * 0.63) - 0.019 * j
                y = 0.879 - 0.064 * j + 0.011 * sin(i * 2 + s)
                lock(
                    m,
                    head(s * (x - 0.035), y + 0.018, d),
                    head(s * (x + 0.005), y - 0.031, d + 0.021),
                    head(s * (x + 0.012), y - 0.088, d + 0.063),
                    0.028 * BACK + 0.015 * Y,
                    0.022 * s * SIDE,
                    BRONZE * (0.87 + 0.25 * cos(i + j)),
                )
    m.sweep(
        [
            ((0.188, 0.344, 0.676), 0.038, 0.033),
            ((0.235, 0.298, 0.769), 0.026, 0.021),
            ((0.215, 0.211, 0.80), 0.019, 0.019),
            ((0.162, 0.14, 0.806), 0.021, 0.017),
            ((0.096, 0.126, 0.782), 0.026, 0.021),
            ((0.042, 0.115, 0.737), 0.006, 0.004),
        ],
        sides=7,
    )


def base(m):
    # Shallow crowned casting, rounded off to fit the clipped corners of the stone.
    a = np.arange(12 if m.far else 32)[:, None] * tau / (12 if m.far else 32)
    oval = np.cos(a) * X + np.sin(a) * Z
    profile = np.sign(oval) * abs(oval) ** 0.61 * np.array([0.71, 1, 0.98])
    rows = [
        (1, 0, OXIDE * 0.6),
        (0.983, 0.042, OXIDE * 0.75),
        (0.907, 0.088, OXIDE),
        (0.831, 0.102, OXIDE * 0.84),
        (0.62, 0.102, OXIDE * 0.66),
    ]
    if m.far:
        rows = [rows[0], rows[3]]
    cast, tints = [], []
    for r, h, color in rows:
        # Vary the relief between the leaves, keeping the bottom and grate seat level.
        direction = a[:, 0]
        texture = np.sin(9 * direction) + 0.62 * np.cos(13 * direction)
        relief = 0.005 * texture if 0 < h < 0.10 else np.zeros(len(a))
        cast.append(profile * r + (h + relief[:, None]) * Y)
        tints.append(color * (1 + 0.175 * texture[:, None]))
    m.loft(cast, tints)
    if m.far:
        return

    # Fit each leaf to the slope of the faceted base, including at the corners.
    boundary = profile[:, [0, 2]]
    edge = np.roll(boundary, -1, axis=0) - boundary

    def surface(p):
        x, z = p[[0, 2]]
        r = max(
            (x * edge[:, 1] - z * edge[:, 0]) / (boundary[:, 0] * edge[:, 1] - boundary[:, 1] * edge[:, 0])
        )
        if r > 0.946:
            x, z, r = x * 0.946 / r, z * 0.946 / r, 0.946
        return np.array([x, np.interp(r, [0.831, 0.907, 0.983, 1], [0.102, 0.088, 0.042, 0]), z])

    # Cast sprays of leaves and acorns. Reserve the entire water landing.
    for i in range(23):
        angle = (i + 0.11 * sin(i * 2.2)) * tau / 23
        d = angle * 32 / tau
        index = int(d)
        tangent = unit(profile[(index + 1) % 32] - profile[index - 1])
        p = profile[index] * (1 + index - d) + profile[(index + 1) % 32] * (d - index)
        if p[2] < -0.81 and -0.18 < p[0] < 0.47:
            continue
        pos = surface(p * (0.814 + 0.013 * sin(3 * i)))
        for j in (-1, 1):
            along = unit((0.8 + 0.26 * cos(i * 2)) * tangent + j * 0.72 * unit(p))
            across = unit(np.cross(Y, along))
            root = surface(pos - 0.068 * tangent)
            centre = surface(root + along * 0.071)
            tip = surface(root + along * 0.147)
            ridge = centre + 0.034 * Y
            color = OXIDE * 0.85 + BRONZE * (0.24 + 0.24 * cos(angle * 6))
            leaf = m.ring(
                [root, surface(centre - 0.036 * across), tip, surface(centre + 0.036 * across)], color
            )
            m.join(leaf, m.ring([ridge], color * 1.34))
            m.join(m.ring([centre - 0.016 * Y], OXIDE), leaf)
        m.sweep(
            [
                (surface(pos - 0.099 * tangent), 0.008, 0.009),
                (pos + 0.007 * Y, 0.009, 0.01),
                (surface(pos + 0.105 * tangent), 0.005, 0.005),
            ],
            OXIDE * 0.84,
            4,
            Y,
        )
        if i % 2:
            m.bead(surface(pos + 0.05 * tangent) + 0.013 * Y, 0.017 * X, 0.025 * Y, 0.021 * Z, EDGE * 0.78, 6)
    # A small bronze frog crouches on the wet margin by the near forefoot.
    p = np.array([0.397, 0.123, -0.552])
    m.bead(p, 0.043 * X, 0.034 * Y, 0.064 * Z, OXIDE, 8)
    m.bead(p + 0.019 * Y - 0.046 * Z, 0.044 * X, 0.026 * Y, 0.033 * Z, BRONZE, 8)
    for s in (-1, 1):
        m.bead(p + 0.027 * s * X + 0.039 * Y - 0.052 * Z, 0.012 * X, 0.013 * Y, 0.011 * Z, EDGE, 6)
        m.bead(p + 0.046 * s * X + 0.018 * Z, 0.019 * X, 0.02 * Y, 0.042 * Z, OXIDE, 6)


def build(out=OUT):
    out.mkdir(exist_ok=True, parents=True)
    for far in [False, True]:
        m = Cast(far)
        torso(m)
        face(m)
        mane(m)
        base(m)
        m.save(out / ("porcellino_far.glb" if far else "porcellino.glb"))


if __name__ == "__main__":
    build()
