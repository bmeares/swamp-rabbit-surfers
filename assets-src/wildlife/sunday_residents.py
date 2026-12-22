"""Six Sunday Rides residents. Run with Python, NumPy and Pillow, alongside
sunday_friends.py, passing a scratch game/assets/v3/zoo as the only argument.
Import the scratch game and run tools/check_zoo_residents.gd before shipping.
Dimensions are metres, +Y forward, +Z up. All paint is generated in UV space.
"""

import argparse
import json
import struct
from io import BytesIO
from math import cos, pi, sin, tau
from pathlib import Path

import numpy as np
from PIL import Image
from sunday_friends import (
    Model,
    Paint,
    atomic,
    blend,
    common,
    eye,
    mix,
    norm,
    soft,
    spot,
)


def gradient(a, b):
    return lambda u, t: mix(a, b, t)


def xyz(p):
    return np.asarray(p)[..., [0, 2, 1]] * [1, 1, -1]


def rotation(x=0, y=0, z=0):
    a, b, c = cos(x / 2), cos(y / 2), cos(z / 2)
    d, e, f = sin(x / 2), sin(y / 2), sin(z / 2)
    return [d * b * c - a * e * f, a * b * f - d * e * c, -a * e * c - d * b * f, a * b * c + d * e * f]


class Resident(Model):
    def __init__(self, body, face, detail, **tiles):
        super().__init__(Paint())
        common(self.paint)
        for n, fn in enumerate([body, face, detail]):
            self.paint.tile(["body", "face", "detail"][n], (128 * (n % 2), 112 * (n // 2), 128, 112), fn)
        assert len(tiles) <= 16
        for i, (tile, fn) in enumerate(tiles.items()):
            self.paint.tile(tile, (128 + i % 4 * 32, 112 + i // 4 * 36, 32, 36), fn)
        self.joints = {}
        self.tracks = []
        self.bone("root", (0, 0, 0), None)

    def bone(self, name, pivot, parent="root", move=None):
        self.joints[name] = (xyz(pivot), parent)
        if move:
            self.tracks.append((name, "rotation", lambda t: rotation(*move(t))))
        return name

    def breathe(self, name, amount=0.035):
        self.tracks.append(
            (name, "scale", lambda t: [1 + amount * 0.45 * sin(2 * t), 1 + amount * sin(2 * t), 1])
        )

    def eyes(self, center, angle, radius):
        # Separate lids compress each iris and both catchlights about their centre.
        for side in [-1, 1]:
            key = self.bone("blink" + str(side), np.array(center) * [side, 1, 1], "head")
            self.tracks.append((key, "scale", lambda t: [1, 1 - 0.95 * max(0, cos(2 * t - 0.65)) ** 180, 1]))
            start = len(self.points)
            eye(self, side, center, angle, radius)
            self.weights[start:] = [key] * (len(self.points) - start)

    def cord(self, rows, tile, bone, side=1, sides=10, axis="curve"):
        # A tapered sweep. Start and end poles close the tube.
        rows = list(rows)
        points = [np.array(r[:3]) for r in rows]
        ends = [points[i] + norm(points[i] - points[j]) * rows[i][3] * 0.65 for i, j in [(0, 1), (-1, -2)]]
        self.loft([(*ends[0], 0, 0), *rows, (*ends[1], 0, 0)], sides, tile, bone, side=side, axis=axis)

    def line(self, points, r, tile, bone, side=1):
        self.cord([(*p, r, r) for p in points], tile, bone, side, 6, "smile")

    def save(self, path):
        """One skin and surface. The eight-second clip only animates local joints,
        leaving terrain, interaction, position and heading to the zoo script."""
        data = bytearray()
        views = []
        acc = []

        def add(values, kind, dtype="<f4", bounds=False):
            a = np.asarray(values, dtype)
            assert np.isfinite(a).all()
            views.append({"buffer": 0, "byteOffset": len(data), "byteLength": a.nbytes})
            data.extend(a.tobytes())
            data.extend(bytes(-len(data) % 4))
            item = {
                "bufferView": len(views) - 1,
                "componentType": {"<f4": 5126, "<u2": 5123, "u1": 5121}[dtype],
                "count": len(a),
                "type": kind,
            }
            if bounds:
                item.update(
                    min=np.atleast_1d(a.min(axis=0)).tolist(), max=np.atleast_1d(a.max(axis=0)).tolist()
                )
            acc.append(item)
            return len(acc) - 1

        nodes = []
        names = list(self.joints)
        binds = []
        for name, (origin, parent) in self.joints.items():
            node = {
                "name": name,
                "translation": (origin - self.joints[parent][0] if parent else origin).tolist(),
            }
            if parent:
                nodes[names.index(parent)].setdefault("children", []).append(len(nodes))
            nodes.append(node)
            matrix = np.eye(4)
            matrix[3, :3] = -origin
            binds.append(matrix)
        nodes.append({"name": path.stem, "mesh": 0, "skin": 0})
        joints = np.zeros((len(self.points), 4), np.uint8)
        weights = np.zeros_like(joints, dtype=float)
        for i, links in enumerate(self.weights):
            if isinstance(links, str):
                links = {links: 1}
            for k, (name, w) in enumerate(links.items()):
                joints[i, k] = names.index(name)
                weights[i, k] = w
        assert np.allclose(weights.sum(axis=1), 1) and weights.min() >= 0
        p = xyz(self.points)
        faces = np.array(self.faces)
        a, b, c = p[faces].transpose(1, 0, 2)
        normal = np.zeros_like(p)
        for corner in faces.T:
            np.add.at(normal, corner, norm(np.cross(b - a, c - a)))
        attributes = {
            "POSITION": add(p, "VEC3", bounds=True),
            "NORMAL": add(norm(normal), "VEC3"),
            "TEXCOORD_0": add(self.uv, "VEC2"),
            "JOINTS_0": add(joints, "VEC4", "u1"),
            "WEIGHTS_0": add(weights, "VEC4"),
        }
        primitive = {
            "attributes": attributes,
            "indices": add(faces.flatten(), "SCALAR", "<u2"),
            "material": 0,
        }
        samples = np.linspace(0, tau, 129)
        time = add(samples * 8 / tau, "SCALAR", bounds=True)
        channels = []
        samplers = []
        for name, prop, fn in self.tracks:
            channels.append({"sampler": len(samplers), "target": {"node": names.index(name), "path": prop}})
            vals = [fn(t) for t in samples]
            assert np.allclose(vals[0], vals[-1])
            samplers.append({"input": time, "output": add(vals, "VEC4" if prop == "rotation" else "VEC3")})
        paint = path.with_name(path.stem + "_coat.png")
        out = BytesIO()
        Image.fromarray(self.paint.color).save(out, format="PNG")
        atomic(paint, out.getvalue())
        doc = {
            "asset": {"version": "2.0", "generator": "Sunday Rides"},
            "scene": 0,
            "scenes": [{"nodes": [0, len(names)]}],
            "nodes": nodes,
            "meshes": [{"primitives": [primitive]}],
            "skins": [{"joints": list(range(len(names))), "inverseBindMatrices": add(binds, "MAT4")}],
            "animations": [{"name": "Sunday", "samplers": samplers, "channels": channels}],
            "materials": [
                {
                    "name": path.stem,
                    "pbrMetallicRoughness": {
                        "baseColorTexture": {"index": 0},
                        "metallicFactor": 0,
                        "roughnessFactor": 0.84,
                    },
                }
            ],
            "images": [{"uri": paint.name}],
            "textures": [{"source": 0}],
            "accessors": acc,
            "bufferViews": views,
            "buffers": [{"byteLength": len(data)}],
        }
        header = json.dumps(doc, separators=(",", ":")).encode()
        header += b" " * (-len(header) % 4)
        payload = (
            struct.pack("<I4s", len(header), b"JSON") + header + struct.pack("<I4s", len(data), b"BIN") + data
        )
        atomic(path, struct.pack("<4sII", b"glTF", 2, len(payload) + 12) + payload)
        print(path.stem, len(p), "vertices", len(faces), "triangles")


def giant_anteater():
    def saddle(u, t):
        c = mix("948579", "cbbda6", soft(u, 0.08, 0.76))
        edge = 0.85 - u - 0.70 * t
        c = mix(c, "ffebcb", soft(abs(edge), 0.195, 0.168))
        return mix(c, "3f3637", soft(abs(edge), 0.145, 0.123))

    def snout(u, t):
        c = mix("e6d3b9", "9d8777", soft(u, 0.12, 0.8))
        return mix(c, "4b3938", spot(u, t, 0.52, 0.34, 0.065, 0.32) * 0.82)

    def plume(u, t):
        wav = t + 0.02 * np.sin(36 * u + 8 * t)
        c = mix("897569", "463c40", soft(wav, 0.05, 0.85))
        return mix(c, "c0a58b", (0.5 + 0.5 * np.cos(54 * u + 6 * t)) ** 4 * 0.22)

    m = Resident(
        saddle,
        snout,
        plume,
        boots=gradient("453b3c", "68514a"),
        sock=gradient("f4dab5", "fff2d3"),
        ear="795748",
        inner="d39974",
        claw="e5c398",
        tip="362932",
    )
    m.bone("chest", (0, 0, 0.53))
    m.breathe("chest", 0.022)
    m.loft(
        [
            (0, 0.8, 0.83, 0, 0),
            (0, 0.62, 0.87, 0.29, 0.34),
            (0, 0.4, 0.89, 0.383, 0.455),
            (0, 0.14, 0.855, 0.411, 0.454),
            (0, -0.21, 0.81, 0.425, 0.414),
            (0, -0.51, 0.81, 0.378, 0.358),
            (0, -0.71, 0.81, 0.263, 0.254),
            (0, -0.82, 0.81, 0, 0),
        ],
        24,
        "body",
        "chest",
        axis="back",
    )
    m.bone(
        "head",
        (0, 0.55, 0.92),
        "chest",
        lambda t: (-0.068 + 0.11 * sin(2 * t) + 0.045 * cos(8 * t), 0, 0.15 * sin(t)),
    )
    m.loft(
        [
            (0, 0.42, 0.98, 0, 0),
            (0, 0.54, 0.99, 0.202, 0.208),
            (0, 0.72, 0.946, 0.245, 0.247),
            (0, 0.87, 0.883, 0.213, 0.216),
            (0, 1.02, 0.792, 0.154, 0.15),
            (0, 1.22, 0.678, 0.113, 0.111),
            (0, 1.45, 0.525, 0.09, 0.095),
            (0, 1.6, 0.408, 0.08, 0.078),
            (0, 1.66, 0.38, 0, 0),
        ],
        18,
        "face",
        "head",
        axis="front",
    )
    m.oval((0, 1.61, 0.423), (0.09, 0.08, 0.071), 14, 7, "tip", "head")
    m.eyes((0.186, 0.937, 0.92), 1.08, 0.052)
    m.bone("fan", (0, -0.52, 0.88), "root", lambda t: (0.05 * sin(2 * t), 0, 0.19 * sin(t)))
    m.loft(
        [
            (0, -0.44, 0.83, 0, 0),
            (0, -0.68, 0.91, 0.145, 0.179),
            (0, -0.92, 0.894, 0.208, 0.3),
            (0, -1.15, 0.746, 0.242, 0.408),
            (0, -1.46, 0.577, 0.264, 0.456),
            (0, -1.74, 0.444, 0.247, 0.379),
            (0, -2.01, 0.291, 0.171, 0.232),
            (0, -2.26, 0.147, 0, 0),
        ],
        20,
        "detail",
        "fan",
        axis="back",
    )
    for s in [-1, 1]:
        m.oval((0.21, 0.643, 1.08), (0.083, 0.069, 0.106), 12, 7, "ear", "head", s)
        m.oval((0.237, 0.693, 1.084), (0.056, 0.025, 0.072), 10, 6, "inner", "head", s)
        m.oval((0.042, 1.668, 0.44), (0.019, 0.019, 0.019), 8, 5, "ink", "head", s)
        m.line([(0.08, 1.60, 0.386), (0.09, 1.49, 0.477), (0.099, 1.415, 0.516)], 0.009, "ink", "head", s)
        for rear in [False, True]:
            y = -0.44 if rear else 0.39
            leg = m.bone(
                ("rump" if rear else "wrist") + str(s),
                (0.235 * s, y, 0.705),
                "root",
                lambda t, d=s if rear else -s: (0.185 * d * sin(4 * t),),
            )
            m.loft(
                [
                    (0.25, y, 0.024, 0, 0),
                    (0.25, y, 0.075, 0.108, 0.145),
                    (0.25, y - 0.05, 0.245, 0.115, 0.122),
                    (0.244, y - 0.086, 0.413, 0.14, 0.164),
                    (0.24, y, 0.615, 0.164, 0.192),
                    (0.212, y, 0.86, 0.165, 0.199),
                    (0.21, y, 0.99, 0, 0),
                ],
                14,
                "boots" if rear else "sock",
                leg,
                side=s,
            )
            m.oval((0.25, y + 0.046, 0.098), (0.129, 0.178, 0.105), 12, 6, "boots", leg, s)
            if not rear:
                m.oval((0.247, y - 0.068, 0.32), (0.126, 0.14, 0.071), 12, 6, "boots", leg, s)
                for x in [0.212, 0.285]:
                    m.cord(
                        [
                            (x, y + 0.151, 0.102, 0.03, 0.036),
                            (x, y + 0.206, 0.064, 0.026, 0.03),
                            (x, y + 0.223, 0.028, 0.012, 0.016),
                        ],
                        "claw",
                        leg,
                        s,
                        8,
                    )
    return m


def chilean_flamingo():
    def plumage(u, t):
        c = mix("f69586", "ffe1cf", soft(t, 0.32, 0.94))
        return mix(c, "fc7469", spot(u, t, 0.51, 0.51, 0.18, 0.26, 0.05) * 0.57)

    def wing(u, t):
        c = mix("e95149", "ffc4ae", soft(u, 0.66, 0.1))
        for layer in range(3):
            ends = t + 0.13 * np.sin(pi * u) - 0.045 * np.cos(27 * u + layer * 2) + 0.23 * u - layer * 0.133
            c = mix(c, ["ff9f8d", "fc776d", "eb5249"][layer], soft(ends, 0.58, 0.608))
        return mix(c, "552f3b", soft(t + u * 0.12, 0.86, 0.89))

    m = Resident(
        plumage,
        gradient("ff9a89", "ffe7da"),
        wing,
        coral="e85753",
        leg=gradient("9e9284", "b8b59f"),
        neck=gradient("ef806f", "ffcfbc"),
        bill="ffcbac",
        tip=gradient("241e2b", "523241"),
        foot="e9806e",
        iris="ffbd62",
    )
    m.bone("breast", (0, 0, 1.18), move=lambda t: (0.031 * sin(2 * t), 0.035 * sin(t)))
    m.oval((0, 0, 1.28), (0.326, 0.606, 0.34), 20, 12, "body", "breast")
    m.bone(
        "neck",
        (0, 0.36, 1.33),
        "breast",
        lambda t: (
            0.09 * sin(2 * t) - 0.18 * max(0, cos(t)) ** 4,
            0.13 * sin(t) + 0.21 * max(0, cos(t)) ** 4,
            -0.25 * sin(t),
        ),
    )
    m.bone(
        "head",
        (0, 0.35, 2.13),
        "neck",
        lambda t: (
            -0.38 * max(0, cos(t)) ** 4 + 0.09 * cos(3 * t),
            0.12 * sin(t),
            0.42 * sin(t + 0.6) - 2.33 * max(0, cos(t)) ** 4,
        ),
    )
    m.loft(
        [
            (0, 0.18, 1.18, 0, 0, "breast"),
            (0, 0.375, 1.29, 0.195, 0.21, "breast"),
            (0, 0.533, 1.437, 0.123, 0.132, blend("breast", "neck", 0.68)),
            (0, 0.594, 1.595, 0.097, 0.112),
            (0, 0.517, 1.723, 0.085, 0.091),
            (0, 0.337, 1.87, 0.078, 0.078),
            (0, 0.274, 2, 0.078, 0.078),
            (0, 0.297, 2.101, 0.091, 0.093),
            (0, 0.41, 2.173, 0.108, 0.118, blend("neck", "head", 0.65)),
            (0, 0.498, 2.19, 0, 0, "head"),
        ],
        14,
        "neck",
        "neck",
        axis="curve",
    )
    m.oval((0, 0.459, 2.175), (0.17, 0.205, 0.176), 20, 12, "face", "head")
    m.loft(
        [
            (0, 0.53, 2.149, 0, 0),
            (0, 0.597, 2.156, 0.117, 0.104),
            (0, 0.702, 2.15, 0.102, 0.095),
            (0, 0.762, 2.111, 0.095, 0.089),
            (0, 0.789, 2.084, 0, 0),
        ],
        14,
        "bill",
        "head",
        axis="curve",
    )
    m.loft(
        [
            (0, 0.671, 2.16, 0, 0),
            (0, 0.728, 2.138, 0.105, 0.1),
            (0, 0.782, 2.086, 0.09, 0.095),
            (0, 0.817, 1.992, 0.073, 0.068),
            (0, 0.826, 1.925, 0.045, 0.039),
            (0, 0.819, 1.88, 0, 0),
        ],
        14,
        "tip",
        "head",
        axis="curve",
    )
    for s in [-1, 1]:
        m.oval((0.134, 0.545, 2.196), (0.046, 0.069, 0.071), 14, 8, "iris", "head", s)
        m.loft(
            [
                (0.188, 0.434, 1.304, 0, 0),
                (0.238, 0.294, 1.328, 0.091, 0.179),
                (0.27, 0.092, 1.327, 0.123, 0.24),
                (0.26, -0.143, 1.343, 0.116, 0.226),
                (0.205, -0.389, 1.386, 0.094, 0.168),
                (0.117, -0.621, 1.401, 0.061, 0.101),
                (0.06, -0.805, 1.413, 0, 0),
            ],
            18,
            "detail",
            "breast",
            side=s,
            axis="back",
        )
    m.eyes((0.151, 0.566, 2.198), 1.02, 0.052)
    # Green-grey shanks, coral hocks. One leg is tucked up into the flank.
    m.cord(
        [
            (-0.035, 0, 0.01, 0.035, 0.038),
            (-0.047, -0.065, 0.606, 0.028, 0.028),
            (-0.11, 0.08, 1.21, 0.041, 0.04),
        ],
        "leg",
        "root",
    )
    m.oval((-0.047, -0.065, 0.606), (0.047, 0.046, 0.086), 12, 6, "coral", "root")
    m.bone("tuck", (0.13, 0.03, 1.17), "breast", lambda t: (0.062 * sin(3 * t + 0.5),))
    m.cord(
        [
            (0.115, 0.044, 1.195, 0.04, 0.037),
            (0.16, -0.18, 0.825, 0.031, 0.031),
            (0.166, -0.175, 0.786, 0.027, 0.027),
            (0.205, 0.27, 0.931, 0.026, 0.028),
        ],
        "leg",
        "tuck",
    )
    m.oval((0.163, -0.176, 0.81), (0.052, 0.07, 0.057), 10, 7, "coral", "tuck")
    for x in [0.163, 0.208, 0.253]:
        m.cord(
            [
                (0.207, 0.25, 0.928, 0.021, 0.023),
                (x, 0.362, 0.956, 0.019, 0.019),
                (x, 0.401, 1.01, 0.013, 0.013),
            ],
            "foot",
            "tuck",
            sides=8,
        )
    return m


def gibbon():
    def bib(u, t):
        c = mix("594139", "9e7047", soft(t, 0.25, 1))
        return mix(c, "d6a773", spot(u, t, 0.04, 0.68, 0.38, 0.47, 0.06) * 0.77)

    def mask(u, t):
        c = mix("9c6742", "ffc27e", soft(t, 0.3, 1))
        return mix(c, "ffe2ab", spot(u, t, 0, 0.5, 0.465, 0.467, 0.78))

    m = Resident(
        bib,
        mask,
        gradient("30202a", "633e35"),
        cream=gradient("ffc779", "fff1cc"),
        arm=gradient("75432f", "c5884e"),
        finger="f6dba7",
        lip="976049",
        curl="ebaa62",
        ear="573335",
    )
    # Both hands stay on the suspended bar while the hips and legs follow.
    m.bone("swing", (0, 0, 3.12), move=lambda t: (0.22 * sin(3 * t), 0.145 * cos(2 * t)))
    m.bone(
        "head",
        (0, 0.054, 2.29),
        "swing",
        lambda t: (0.12 * sin(3 * t + 0.52), -0.1 * cos(2 * t), 0.31 * sin(t)),
    )
    m.loft(
        [
            (0, -0.015, 1.53, 0, 0),
            (0, -0.07, 1.643, 0.188, 0.174),
            (0, -0.063, 1.775, 0.247, 0.206),
            (0, -0.035, 2.002, 0.224, 0.2),
            (0, 0, 2.19, 0.31, 0.244),
            (0, 0.009, 2.28, 0.257, 0.191),
            (0, 0, 2.398, 0, 0),
        ],
        18,
        "body",
        "swing",
    )
    m.oval((0, 0.134, 2.438), (0.347, 0.291, 0.35), 22, 14, "face", "head")
    m.oval((0, 0.322, 2.432), (0.262, 0.156, 0.246), 18, 12, "detail", "head")
    m.oval((0, 0.439, 2.362), (0.158, 0.068, 0.098), 16, 9, "lip", "head")
    m.line(
        [
            (-0.075, 0.488, 2.357),
            (-0.046, 0.503, 2.341),
            (0, 0.506, 2.335),
            (0.046, 0.503, 2.341),
            (0.075, 0.488, 2.357),
        ],
        0.009,
        "ink",
        "head",
    )
    m.eyes((0.111, 0.455, 2.487), 0.33, 0.066)
    for i in range(3):
        x = (i - 1) * 0.083
        m.loft(
            [
                (x, 0.15, 2.62, 0, 0),
                (x, 0.15, 2.716, 0.09, 0.101),
                (x + 0.022, 0.12, 2.786, 0.057, 0.068),
                (x + 0.076, 0.044, 2.875 - abs(x) * 0.72, 0, 0),
            ],
            10,
            "curl",
            "head",
        )
    for s in [-1, 1]:
        m.oval((0.031, 0.503, 2.407), (0.017, 0.012, 0.012), 8, 5, "ink", "head", s)
        m.oval((0.313, 0.116, 2.434), (0.077, 0.072, 0.102), 10, 7, "arm", "head", s)
        m.oval((0.332, 0.17, 2.434), (0.049, 0.024, 0.066), 10, 5, "ear", "head", s)
        m.line(
            [(0.053, 0.444, 2.585), (0.13, 0.416, 2.602), (0.199, 0.381, 2.572)], 0.016, "cream", "head", s
        )
        m.loft(
            [
                (0.209, 0, 2.065, 0, 0),
                (0.294, -0.008, 2.205, 0.131, 0.125),
                (0.421, -0.041, 2.367, 0.116, 0.12),
                (0.553, -0.033, 2.585, 0.094, 0.099),
                (0.549, -0.025, 2.79, 0.094, 0.101, blend("swing", "root", 0.4)),
                (0.5, 0, 3.017, 0.067, 0.07, "root"),
                (0.501, 0, 3.089, 0, 0, "root"),
            ],
            14,
            "arm",
            "swing",
            side=s,
        )
        m.oval((0.5, -0.023, 3.082), (0.099, 0.076, 0.098), 12, 7, "cream", "root", s)
        for x in [0.441, 0.485, 0.529, 0.573]:
            m.cord(
                [
                    (x, -0.064, 3.087, 0.024, 0.032),
                    (x, -0.041, 3.181, 0.025, 0.029),
                    (x, 0.021, 3.193, 0.024, 0.025),
                    (x, 0.076, 3.152, 0.02, 0.022),
                ],
                "finger",
                "root",
                s,
                8,
            )
        leg = m.bone(
            "knee" + str(s), (0.145 * s, -0.07, 1.72), "swing", lambda t, d=s: (d * 0.26 * sin(3 * t - 0.59),)
        )
        m.cord(
            [
                (0.146, -0.086, 1.721, 0.119, 0.116),
                (0.236, 0.048, 1.531, 0.114, 0.112),
                (0.256, 0.14, 1.389, 0.095, 0.094),
                (0.219, 0.044, 1.25, 0.079, 0.087),
                (0.166, -0.061, 1.158, 0.067, 0.071),
            ],
            "body",
            leg,
            s,
            12,
        )
        m.oval((0.171, 0.025, 1.112), (0.092, 0.162, 0.078), 12, 7, "cream", leg, s)
        for x in [0.113, 0.169, 0.225]:
            m.oval((x, 0.148, 1.106), (0.035, 0.065, 0.048), 8, 5, "finger", leg, s)
    return m


def lion():
    def cheek(u, t):
        c = mix("d87638", "ffbd59", soft(t, 0.27, 0.82))
        c = mix(c, "ffe0a0", spot(u, t, 0, 0.32, 0.36, 0.24))
        return mix(c, "f28c52", spot(u, t, 0.282, 0.425, 0.085, 0.072, 0.08))

    def ruff(u, t):
        c = mix("632934", "cf5e28", soft(t, 0.03, 0.95))
        return mix(c, "ed8437", (0.5 + 0.5 * np.cos(38 * u + 5 * t)) ** 5 * 0.25)

    m = Resident(
        gradient("cf6b2c", "efa047"),
        cheek,
        ruff,
        ear="753a38",
        fur=gradient("ba4d29", "f48c39"),
        cream=gradient("efb773", "fff2c9"),
        paw=gradient("d68139", "ffbf60"),
        tip=gradient("502331", "a24427"),
        brow="ffdb83",
    )
    m.bone("chest", (0, 0.1, 0.12))
    m.breathe("chest", 0.05)
    m.oval((0, -0.203, 0.411), (0.56, 1.133, 0.435), 22, 13, "body", "chest")
    m.bone(
        "head",
        (0, 0.598, 0.649),
        "chest",
        lambda t: (-0.085 + 0.052 * sin(2 * t), 0.074 * sin(t), 0.092 * cos(t)),
    )
    # The overlapping outer locks break the outline of the dark bib.
    m.oval((0, 0.642, 0.878), (0.757, 0.505, 0.717), 28, 16, "detail", "head")
    for i in range(15):
        a = i * tau / 15
        x = 0.63 * sin(a)
        z = 0.886 + 0.59 * cos(a)
        m.loft(
            [
                (x * 1.15, 0.714, z - 0.279, 0, 0),
                (x * 1.08, 0.688, z - 0.136, 0.152, 0.192),
                (x, 0.653, z + 0.032, 0.19, 0.216),
                (x * 0.98, 0.644, z + 0.159, 0.145, 0.179),
                (x * 0.956, 0.643, z + 0.244, 0, 0),
            ],
            12,
            "detail",
            "head",
        )
    m.oval((0, 0.979, 0.924), (0.525, 0.402, 0.496), 24, 14, "face", "head")
    m.oval((0, 1.324, 0.695), (0.226, 0.129, 0.106), 16, 8, "cream", "head")
    for s in [-1, 1]:
        ear = m.bone(
            "ear" + str(s), (0.394 * s, 1, 1.302), "head", lambda t, d=s: (0.36 * max(0, cos(t + d)) ** 50,)
        )
        m.oval((0.39, 0.985, 1.352), (0.157, 0.116, 0.163), 14, 8, "body", ear, s)
        m.oval((0.397, 1.066, 1.36), (0.108, 0.053, 0.107), 12, 7, "ear", ear, s)
        m.oval((0.128, 1.324, 0.817), (0.202, 0.141, 0.157), 16, 10, "cream", "head", s)
        m.line(
            [
                (0.119, 1.371, 1.006),
                (0.157, 1.367, 0.983),
                (0.212, 1.347, 0.971),
                (0.274, 1.321, 0.98),
                (0.33, 1.28, 1.019),
            ],
            0.018,
            "ink",
            "head",
            s,
        )
        m.line(
            [(0.119, 1.335, 1.147), (0.196, 1.314, 1.164), (0.268, 1.283, 1.143)], 0.018, "brow", "head", s
        )
        m.line(
            [
                (0, 1.441, 0.866),
                (0, 1.442, 0.779),
                (0.062, 1.451, 0.746),
                (0.126, 1.452, 0.74),
                (0.191, 1.448, 0.773),
            ],
            0.01,
            "ink",
            "head",
            s,
        )
        for x, y, z in [(0.179, 1.46, 0.85), (0.23, 1.439, 0.819), (0.163, 1.462, 0.796)]:
            m.oval((x, y, z), (0.013, 0.01, 0.011), 6, 4, "ear", "head", s)
        m.oval((0.423, -0.822, 0.386), (0.273, 0.529, 0.387), 16, 10, "body", "root", s)
        m.oval((0.556, -0.487, 0.172), (0.196, 0.399, 0.174), 14, 8, "paw", "root", s)
        m.oval((0.411, 0.901, 0.205), (0.207, 0.612, 0.199), 16, 10, "body", "root", s)
        m.oval((0.387, 1.463, 0.166), (0.243, 0.268, 0.169), 16, 9, "paw", "root", s)
        for x in [0.25, 0.387, 0.524]:
            m.oval((x, 1.625, 0.114), (0.088, 0.124, 0.107), 12, 7, "cream", "root", s)
    m.loft(
        [
            (0, 1.44, 0.826, 0, 0),
            (0, 1.441, 0.866, 0.077, 0.055),
            (0, 1.436, 0.929, 0.136, 0.077),
            (0, 1.431, 0.962, 0.102, 0.061),
            (0, 1.423, 0.981, 0, 0),
        ],
        16,
        "ink",
        "head",
    )
    m.bone("tip", (0.801, -1.203, 0.153), move=lambda t: (0.17 + 0.16 * sin(3 * t), 0, 0.11 * cos(2 * t)))
    m.cord(
        [
            (0, -1.113, 0.315, 0.079, 0.078),
            (0.268, -1.402, 0.216, 0.071, 0.077),
            (0.571, -1.385, 0.169, 0.067, 0.066),
            (0.804, -1.217, 0.145, 0.056, 0.062),
            (0.9, -0.92, 0.132, 0.061, 0.058, "tip"),
            (0.947, -0.652, 0.177, 0.077, 0.068, "tip"),
        ],
        "body",
        "root",
        axis="curve",
    )
    m.loft(
        [
            (0.92, -0.82, 0.124, 0, 0),
            (0.959, -0.67, 0.176, 0.10, 0.104),
            (0.968, -0.493, 0.205, 0.14, 0.125),
            (0.943, -0.359, 0.26, 0.088, 0.09),
            (0.903, -0.238, 0.355, 0, 0),
        ],
        14,
        "tip",
        "tip",
        axis="front",
    )
    return m


def american_alligator():
    def bands(u, t):
        c = mix("496354", "9d9e55", soft(u, 0.2, 0.68))
        bar = np.cos(t * 39 + 1.7 * np.sin(u * 10)) * 0.5 + 0.5
        c = mix(c, "30483f", soft(bar, 0.63, 0.91) * soft(u, 0.7, 0.4) * 0.81)
        return mix(c, "ffe196", soft(u, 0.617, 0.671))

    def jaw(u, t):
        c = mix("517153", "a9b554", soft(u, 0.82, 0.15))
        return mix(c, "d1ca75", spot(u, t, 0.26, 0.745, 0.11, 0.036))

    m = Resident(
        bands,
        jaw,
        gradient("63714d", "354d42"),
        belly=gradient("d6a862", "fff0af"),
        ridge=gradient("4d724c", "85934d"),
        leg=gradient("59694b", "84904f"),
        tooth="fff3ce",
        iris="ffbc55",
        palm="465543",
        mouth="5b3832",
        green="7d9857",
    )
    m.bone("chest", (0, 0, 0.125))
    m.breathe("chest", 0.035)
    m.bone("tail", (0, -0.71, 0.312), move=lambda t: (0, 0, 0.084 * sin(t)))
    m.bone("tip", (0.161, -1.663, 0.211), "tail", lambda t: (0, 0, 0.145 * sin(t - 0.66)))
    m.loft(
        [
            (0, 1, 0.412, 0, 0),
            (0, 0.791, 0.374, 0.408, 0.284),
            (0, 0.422, 0.397, 0.478, 0.326),
            (0, 0, 0.39, 0.545, 0.358),
            (0, -0.354, 0.374, 0.51, 0.337),
            (0, -0.702, 0.34, 0.415, 0.292, blend("chest", "tail", 0.5)),
            (0, -1.056, 0.292, 0.327, 0.253, "tail"),
            (0.057, -1.414, 0.241, 0.254, 0.193, "tail"),
            (0.161, -1.663, 0.211, 0.18, 0.153, "tip"),
            (0.34, -1.924, 0.161, 0.138, 0.129, "tip"),
            (0.592, -2.069, 0.126, 0.107, 0.089, "tip"),
            (0.912, -2.161, 0.104, 0.056, 0.053, "tip"),
            (1.115, -2.113, 0.112, 0, 0, "tip"),
        ],
        22,
        "body",
        "chest",
        axis="back",
    )
    # Two rows of keels converge into a single fin down the curved tail.
    for x, y, z, w, joint in [
        (0, 0.566, 0.642, 0.15, "chest"),
        (0, 0.31, 0.713, 0.159, "chest"),
        (0, 0.035, 0.731, 0.157, "chest"),
        (0, -0.235, 0.705, 0.146, "chest"),
        (0, -0.51, 0.659, 0.13, "chest"),
        (0, -0.78, 0.58, 0.115, "tail"),
        (0, -1.04, 0.517, 0.093, "tail"),
        (0.036, -1.31, 0.432, 0.072, "tail"),
        (0.105, -1.546, 0.398, 0, "tail"),
        (0.22, -1.765, 0.315, 0, "tip"),
        (0.38, -1.955, 0.263, 0, "tip"),
        (0.566, -2.066, 0.204, 0, "tip"),
    ]:
        for dx in [-w, w] if w else [0]:
            x0 = x + dx
            size = 0.09 if w else 0.056
            m.loft(
                [
                    (x0, y, z - 0.096, 0, 0),
                    (x0, y, z - 0.047, size, 0.159),
                    (x0, y - 0.024, z + 0.013, size * 0.818, 0.116),
                    (x0, y - 0.08, z + size * 1.47, 0, 0),
                ],
                10,
                "detail",
                joint,
            )
    m.bone("head", (0, 0.612, 0.391), "chest", lambda t: (0.052 * sin(2 * t) + 0.064, 0, 0.093 * sin(t)))
    m.bone("jaw", (0, 0.749, 0.28), "head", lambda t: (-0.113 * max(0, cos(t)) ** 4,))
    m.loft(
        [
            (0, 0.551, 0.398, 0, 0),
            (0, 0.763, 0.476, 0.398, 0.256),
            (0, 1.056, 0.493, 0.463, 0.262),
            (0, 1.241, 0.459, 0.434, 0.192),
            (0, 1.466, 0.422, 0.397, 0.135),
            (0, 1.765, 0.436, 0.386, 0.134),
            (0, 1.938, 0.446, 0.306, 0.128),
            (0, 2.02, 0.446, 0, 0),
        ],
        22,
        "face",
        "head",
        axis="front",
    )
    m.oval((0, 1.412, 0.303), (0.407, 0.602, 0.078), 24, 8, "mouth", "jaw")
    m.loft(
        [
            (0, 0.632, 0.312, 0, 0),
            (0, 0.89, 0.281, 0.386, 0.149),
            (0, 1.172, 0.243, 0.432, 0.138),
            (0, 1.516, 0.219, 0.39, 0.105),
            (0, 1.789, 0.239, 0.356, 0.094),
            (0, 1.926, 0.258, 0.253, 0.085),
            (0, 1.975, 0.285, 0, 0),
        ],
        18,
        "belly",
        "jaw",
        axis="front",
    )
    for s in [-1, 1]:
        m.oval((0.278, 1.099, 0.675), (0.196, 0.215, 0.209), 16, 9, "ridge", "head", s)
        m.oval((0.339, 1.23, 0.702), (0.132, 0.091, 0.138), 14, 8, "iris", "head", s)
        m.oval((0.168, 1.811, 0.542), (0.093, 0.157, 0.083), 12, 7, "green", "head", s)
        m.oval((0.171, 1.882, 0.595), (0.045, 0.057, 0.027), 10, 6, "palm", "head", s)
        for x, y, z in [(0.36, 1.595, 0.403), (0.275, 1.911, 0.425), (0.129, 1.978, 0.432)]:
            m.loft(
                [
                    (x, y, z - 0.133, 0, 0),
                    (x, y, z - 0.071, 0.033, 0.041),
                    (x, y, z, 0.048, 0.048),
                    (x, y, z + 0.052, 0, 0),
                ],
                10,
                "tooth",
                "head",
                side=s,
            )
        for y in [0.59, -0.642]:
            m.cord(
                [
                    (0.314, y, 0.43, 0.165, 0.185),
                    (0.538, y - 0.134, 0.346, 0.158, 0.147),
                    (0.701, y - 0.183, 0.269, 0.133, 0.122),
                    (0.733, y, 0.136, 0.1, 0.11),
                ],
                "leg",
                "root",
                s,
                12,
            )
            m.oval((0.75, y + 0.036, 0.072), (0.147, 0.183, 0.08), 12, 6, "palm", "root", s)
            for i in [-1, 0, 1]:
                m.cord(
                    [
                        (0.745 + 0.064 * i, y + 0.121, 0.074, 0.054, 0.05),
                        (0.777 + 0.124 * i, y + 0.253 - 0.045 * abs(i), 0.045, 0.036, 0.042),
                        (0.796 + 0.139 * i, y + 0.304 - 0.045 * abs(i), 0.012, 0.013, 0.019),
                    ],
                    "leg",
                    "root",
                    s,
                    8,
                )
    m.eyes((0.363, 1.285, 0.705), 0.473, 0.093)
    return m


def aldabra_tortoise():
    def shell(u, t):
        # Staggered costal and marginal plates with concentric growth rings.
        r = np.full_like(t, 10.0)
        for k, (cy, n) in enumerate([(0.217, 9), (0.461, 6), (0.72, 4), (0.954, 2)]):
            x = abs((u * n + k * 0.5 + 0.5) % 1 - 0.5) * 2
            y = abs(t - cy) * 5.25
            r = np.minimum(r, np.maximum(x, 0.5 * x + y))
        c = mix("aa885c", "674838", soft(r, 0.12, 1.0))
        c = mix(c, "e4b57b", 0.28 * (0.5 + 0.5 * np.cos(23 * r)) ** 3)
        c = mix(c, "47352e", soft(r, 0.908, 0.994))
        return mix(c, "c6a46b", soft(t, 0.153, 0.109))

    def skin(u, t):
        c = mix("89765c", "d7b17a", soft(t, 0.08, 0.69))
        return mix(c, "886849", 0.55 * spot(u, t, 0.356, 0.648, 0.154, 0.105))

    m = Resident(
        shell,
        skin,
        gradient("635342", "b79662"),
        neck=gradient("80694c", "cfad75"),
        toes="eddeaf",
        scale=gradient("90754d", "c6a46f"),
        rim="694c3c",
        lip="ebc489",
        nostril="674639",
    )
    m.loft(
        [
            (0, 0, 0.21, 0, 0),
            (0, 0, 0.269, 0.612, 0.785),
            (0, 0, 0.34, 0.706, 0.899),
            (0, 0, 0.391, 0.679, 0.884),
            (0, 0, 0.48, 0.679, 0.879),
            (0, 0, 0.576, 0.649, 0.864),
            (0, 0, 0.741, 0.576, 0.768),
            (0, 0, 0.886, 0.452, 0.622),
            (0, 0, 0.972, 0.351, 0.485),
            (0, 0, 1.025, 0.212, 0.332),
            (0, 0, 1.04, 0, 0),
        ],
        36,
        "body",
        "root",
    )
    m.oval((0, 0, 0.283), (0.675, 0.862, 0.152), 24, 8, "rim", "root")
    m.bone("neck", (0, 0.59, 0.287), move=lambda t: (0.162 * sin(t), 0, 0.17 * cos(t)))
    m.bone("head", (0, 0.953, 0.479), "neck", lambda t: (0.113 * cos(2 * t), 0.093 * cos(t), 0.146 * cos(t)))
    m.loft(
        [
            (0, 0.451, 0.315, 0, 0),
            (0, 0.573, 0.31, 0.206, 0.189, "root"),
            (0, 0.806, 0.334, 0.167, 0.151),
            (0, 0.923, 0.424, 0.144, 0.129),
            (0, 1.009, 0.542, 0.148, 0.158),
            (0, 1.078, 0.609, 0, 0, "head"),
        ],
        16,
        "neck",
        "neck",
        axis="curve",
    )
    m.oval((0, 1.102, 0.557), (0.223, 0.253, 0.21), 20, 12, "face", "head")
    m.oval((0, 1.23, 0.493), (0.172, 0.16, 0.093), 16, 8, "lip", "head")
    m.eyes((0.161, 1.249, 0.592), 0.89, 0.06)
    for s in [-1, 1]:
        m.oval((0.043, 1.353, 0.547), (0.016, 0.012, 0.015), 8, 4, "nostril", "head", s)
        m.line(
            [(0, 1.391, 0.484), (0.075, 1.373, 0.488), (0.123, 1.344, 0.501), (0.155, 1.301, 0.517)],
            0.008,
            "ink",
            "head",
            s,
        )
        for y in [-0.506, 0.495]:
            leg = m.bone(
                ("toe" if y > 0 else "heel") + str(s),
                (0.429 * s, y, 0.371),
                move=lambda t, d=s if y > 0 else -s: (0.256 * d * sin(2 * t), 0.094 * d * cos(2 * t)),
            )
            m.loft(
                [
                    (0.546, y + 0.053, 0, 0, 0),
                    (0.548, y + 0.04, 0.019, 0.154, 0.171),
                    (0.544, y + 0.034, 0.115, 0.154, 0.172),
                    (0.501, y, 0.241, 0.144, 0.156),
                    (0.421, y - 0.046, 0.389, 0.156, 0.176),
                    (0.337, y, 0.511, 0, 0),
                ],
                14,
                "detail",
                leg,
                side=s,
            )
            for i in [-1, 0, 1]:
                m.oval(
                    (0.542 + i * 0.085, y + 0.184 - 0.024 * abs(i), 0.051),
                    (0.041, 0.052, 0.05),
                    8,
                    5,
                    "toes",
                    leg,
                    s,
                )
            for i in range(5):
                a = i * 0.704
                m.oval(
                    (0.522 + 0.139 * sin(a), y + 0.159 * cos(a), 0.167 + 0.052 * (i % 2)),
                    (0.045, 0.046, 0.06),
                    8,
                    5,
                    "scale",
                    leg,
                    s,
                )
    return m


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("out", type=Path)
    out = cli.parse_args().out
    out.mkdir(exist_ok=True, parents=True)
    for build in [american_alligator, chilean_flamingo, gibbon, giant_anteater, lion, aldabra_tortoise]:
        build().save(out / (build.__name__ + ".glb"))
