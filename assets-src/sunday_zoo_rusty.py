"""Rusty, an original folded-steel interpretation of the public artwork in Unity Park.

The bent haunch, arched chest, large cupped ears, four toes and twin incisors
are the landmarks of the pose. The rust is generated, never photo projected.
"""

from math import cos, pi, sin, tau

import numpy as np
from PIL import Image
from sunday_zoo_mesh import FRONT, GLB, RUSTY, UP, Mesh, png, unit

# Use the existing 4-by-4 UV grid. Each steel cell is a different sheet.
COLORS = [
    (171, 86, 51),
    (161, 76, 46),
    (176, 92, 54),
    (165, 82, 48),
    (188, 108, 66),
    (115, 50, 35),
    (138, 62, 42),
    (69, 37, 33),
    (192, 102, 58),
    (178, 91, 49),
    (201, 120, 75),
    (65, 39, 33),
    (199, 164, 124),
    (153, 114, 86),
    (232, 203, 162),
    (255, 230, 180),
]
PLINTH = 0.09832487255334854


def steel(out):
    rng = np.random.default_rng(506)
    maps = [Image.new("RGB", (1024, 1024)) for _ in range(3)]
    for i, color in enumerate(COLORS):

        def noise(x, y):
            return np.array(
                Image.fromarray(rng.normal(0, 1, (y, x)).astype("f")).resize(
                    (256, 256), Image.Resampling.BICUBIC
                )
            )

        scale = noise(6, 6) * 4 + noise(24, 24) * 4 + noise(82, 82) * 5 + noise(195, 195) * 5
        if i < 12:
            scale += noise(60, 6) * 4 + noise(110, 9) * 2
        else:
            scale *= 0.65
        patina = scale[:, :, None]
        albedo = np.clip(color + patina * (1, 0.84, 0.55), 0, 255)
        dy, dx = np.gradient(scale)
        normal = np.stack([-dx, dy, np.full_like(dx, 128)], axis=-1) + [128, 128, 127]
        orm = np.full_like(albedo, [245, 177, 65] if i < 12 else [255, 213, 0])
        if i in (8, 10):
            orm[:] = [255, 145, 83]
        if i == 9:
            orm[:] = [245, 207, 32]
        orm[:, :, 1] -= scale * 1.25
        for im, data in zip(maps, (albedo, normal, orm)):
            im.paste(Image.fromarray(data.astype("uint8")), (256 * (i % 4), 256 * (i // 4)))
    for im, key in zip(maps, ["albedo", "normal", "orm"]):
        # Preserve source atlas dimensions. Game import filters this to 512 / 256.
        png(out / f"{RUSTY}_{key}.png", im.resize((4096, 4096), Image.Resampling.NEAREST))


class Sculpture(Mesh):
    def __init__(self):
        super().__init__({i: ((i % 4 + 0.07) / 4, (i // 4 + 0.07) / 4, 0.215, 0.215) for i in range(16)})
        self.welds = {}
        self.rng = np.random.default_rng(58)

    def plate(self, pts, key=None, want=None, weld=True):
        if key is None:
            key = int(self.rng.integers(4))
        uv = self.rng.random((1, 2)) * 0.23 + np.array([[0, 0], [0.75, 0.08], [0.38, 0.78]])
        self.face(pts, key, uv, want)
        if weld and key != 14:
            for a, b in zip(pts, [*pts[1:], pts[0]]):
                self.welds[tuple(sorted([tuple(a), tuple(b)]))] = key

    def bridge(self, lo, hi, key=None, flip=False):
        for i in range(len(lo)):
            a, b, c, d = lo[i - 1], lo[i], hi[i], hi[i - 1]
            if flip:
                a, b, c, d = b, a, d, c
            faces = ([a, b, c], [c, d, a]) if i % 2 else ([a, b, d], [d, b, c])
            for tri in faces:
                self.plate(tri, key)

    def section(self, profile, n=8, key=None, tilt=0):
        """Height, X, Z, half width, half depth, clocking of the folded panels."""
        rings = []
        for y, x, z, w, d, clock in profile:
            angles = ((j + clock) * tau / n for j in range(n))
            ring = [np.array([x + w * sin(t), y + tilt * w * sin(t), z + d * cos(t)]) for t in angles]
            if rings:
                self.bridge(rings[-1], ring, key)
            rings.append(ring)
        for ring, side in [(rings[0], -1), (rings[-1], 1)]:
            for i in range(n):
                self.plate([np.mean(ring, axis=0), ring[i - 1], ring[i]], key, UP * side, False)

    def ear(self, s):
        # Each ear is a shallow asymmetric horn. Fold the lip around a darker bowl.
        roots = np.array([s * 0.25, 3.06, 0.33])
        length = np.array([s * 0.90, 0.404 if s > 0 else 0.57, -0.29 if s > 0 else -0.45])
        up = unit(np.cross(FRONT, length)) * s
        normal = unit(np.cross(length, up)) * s
        outline = [
            (0.00, -0.09),
            (0.14, -0.08),
            (0.34, -0.195),
            (0.56, -0.279),
            (0.77, -0.261),
            (0.93, -0.168),
            (1, -0.02),
            (0.96, 0.131),
            (0.84, 0.22),
            (0.66, 0.261),
            (0.43, 0.248),
            (0.23, 0.15),
            (0, 0.08),
        ]

        def lip(r, f):
            return [
                roots
                + length * (0.61 + (u - 0.61) * r)
                + up * (v * r)
                + normal * (f + 0.10 * sin(pi * u) * r)
                for u, v in outline
            ]

        skin = [lip(1, 0), lip(0.94, 0.037), lip(0.79, 0.018), lip(0.62, -0.11), lip(0.41, -0.172)]
        for a, b, key in zip(skin, skin[1:], [8, 4, 6, 5]):
            self.bridge(a, b, key, s < 0)
        back = lip(0.86, -0.118)
        self.bridge(skin[0], back, 1, s > 0)
        heel = lip(0.44, -0.201)
        self.bridge(back, heel, None, s > 0)
        for ring, f, direction, key in [(skin[-1], -0.166, 1, 5), (heel, -0.204, -1, 1)]:
            for i in range(len(ring)):
                self.plate(
                    [ring[i - 1], ring[i], roots + length * 0.61 + normal * f], key, direction * normal
                )

    def face_details(self, s):
        # A recessed, dark triangular opening under a folded brow.
        p = np.array([s * 0.289, 2.968 + 0.022 * s, 0.616])
        across = unit(np.array([s * 0.78, 0.03, -0.63]))
        out = unit(np.cross(across, UP)) * s

        def outline(r, z):
            return [
                p + across * (x * r) + UP * (y * r) + out * z
                for x, y in [
                    (-0.17, 0.026),
                    (-0.104, -0.063),
                    (0.007, -0.075),
                    (0.126, -0.041),
                    (0.152, 0.036),
                    (0.016, 0.094),
                ]
            ]

        outer, bezel, inner = outline(1.16, -0.045), outline(0.958, 0.045), outline(0.752, 0.03)
        self.bridge(outer, bezel, 1, s < 0)
        self.bridge(bezel, inner, 6, s < 0)
        for i in range(len(inner)):
            self.plate([inner[i - 1], inner[i], p + out * 0.023], 7, out, False)
        self.rod(
            p + out * 0.028 + UP * 0.021 + across * 0.018,
            p + out * 0.033 + UP * 0.021 + across * 0.018,
            0.012,
            10,
            8,
        )
        self.section(
            [
                (2.454, 0.048 * s, 0.917, 0.043, 0.031, 0.5),
                (2.466, 0.048 * s, 0.917, 0.047, 0.041, 0.5),
                (2.592, 0.048 * s, 0.926, 0.047, 0.047, 0.5),
            ],
            6,
            14,
        )

    def pose(self):
        # The belly and shoulder are one continuous loft with a sharply raked back.
        self.section(
            [
                (0.79, 0, -0.47, 0.246, 0.28, 0),
                (0.94, 0, -0.36, 0.41, 0.49, 0.5),
                (1.19, 0, -0.245, 0.51, 0.665, 0),
                (1.53, 0, -0.108, 0.495, 0.70, 0.5),
                (1.88, 0, 0.037, 0.463, 0.614, 0),
                (2.13, 0, 0.116, 0.378, 0.492, 0.5),
                (2.363, 0, 0.234, 0.241, 0.289, 0),
                (2.55, 0, 0.276, 0.222, 0.258, 0.5),
                (2.736, 0, 0.354, 0.273, 0.262, 0),
            ],
            10,
        )
        self.section(
            [
                (2.477, 0, 0.537, 0.168, 0.21, 0.5),
                (2.601, 0, 0.478, 0.35, 0.354, 0),
                (2.802, 0, 0.446, 0.432, 0.418, 0.5),
                (2.988, 0, 0.401, 0.398, 0.367, 0),
                (3.16, 0, 0.367, 0.306, 0.246, 0.5),
                (3.222, 0, 0.337, 0.127, 0.113, 0),
            ],
            10,
            tilt=0.078,
        )
        self.section(
            [
                (2.53, 0, 0.782, 0.173, 0.166, 0),
                (2.615, 0, 0.795, 0.275, 0.214, 0.5),
                (2.71, 0, 0.77, 0.295, 0.235, 0),
                (2.803, 0, 0.721, 0.258, 0.208, 0.5),
                (2.938, 0, 0.673, 0.105, 0.118, 0),
            ],
            8,
            tilt=0.075,
        )
        self.section(
            [
                (2.689, 0, 1.013, 0.034, 0.026, 0),
                (2.781, 0, 0.996, 0.114, 0.059, 0.5),
                (2.807, 0, 0.977, 0.087, 0.05, 0),
            ],
            6,
            7,
        )
        self.section(
            [
                (1.11, 0, -0.848, 0.08, 0.084, 0),
                (1.31, 0, -0.928, 0.174, 0.21, 0.5),
                (1.512, 0, -0.879, 0.125, 0.139, 0),
                (1.59, 0, -0.82, 0.061, 0.068, 0.5),
            ],
            7,
            4,
        )
        for s in (-1, 1):
            self.ear(s)
            self.face_details(s)
            self.section(
                [
                    (0.201, 0.25 * s, 0.705, 0.094, 0.088, 0),
                    (0.321, 0.262 * s, 0.724, 0.083, 0.092, 0.5),
                    (0.456, 0.267 * s, 0.713, 0.111, 0.113, 0),
                    (0.585, 0.264 * s, 0.672, 0.072, 0.089, 0.5),
                    (1.225, 0.316 * s, 0.409, 0.121, 0.136, 0),
                    (1.448, 0.336 * s, 0.33, 0.161, 0.208, 0.5),
                    (1.788, 0.317 * s, 0.255, 0.202, 0.271, 0),
                    (2.057, 0.262 * s, 0.206, 0.128, 0.163, 0.5),
                ],
                7,
            )
            self.section(
                [
                    (0.207, 0.713 * s, -0.309, 0.109, 0.106, 0),
                    (0.41, 0.676 * s, -0.39, 0.095, 0.093, 0.5),
                    (0.559, 0.648 * s, -0.44, 0.068, 0.082, 0),
                    (0.844, 0.598 * s, -0.512, 0.149, 0.192, 0.5),
                    (1.115, 0.56 * s, -0.494, 0.253, 0.322, 0),
                    (1.476, 0.504 * s, -0.473, 0.24, 0.279, 0.5),
                    (1.594, 0.417 * s, -0.429, 0.109, 0.154, 0),
                ],
                7,
            )
            for x, z, yaw in [(0.253, 0.723, 0.072), (0.712, -0.274, 0.32)]:
                self.section(
                    [
                        (0.10, x * s, z, 0.139, 0.14, 0.5),
                        (0.224, x * s, z, 0.163, 0.184, 0),
                        (0.326, x * s, z - 0.033, 0.087, 0.101, 0.5),
                    ],
                    7,
                )
                for toe in (-1.5, -0.5, 0.5, 1.5):
                    r = 0.086 - 0.008 * abs(toe)
                    tip = 0.207 - abs(toe) * 0.04
                    tx = x + 0.126 * toe + tip * yaw
                    self.section(
                        [
                            (PLINTH, tx * s, z + tip, r, 0.14, 0),
                            (0.195, tx * s, z + tip - 0.005, r * 1.04, 0.148, 0),
                            (0.25, (x + 0.113 * toe + tip * yaw) * s, z + tip - 0.04, r * 0.94, 0.126, 0),
                            (0.286, (x + 0.062 * toe) * s, z + 0.059, r * 0.65, 0.086, 0.5),
                        ],
                        5,
                    )
        scale = (3.695 - PLINTH) / (max(v[1] for v in self.vertices) - PLINTH)

        def rescale(v):
            return np.asarray(v) * [1, scale, 1] + UP * PLINTH * (1 - scale)

        self.vertices = [rescale(v) for v in self.vertices]
        for (a, b), key in self.welds.items():
            a, b = rescale(a), rescale(b)
            dist = np.linalg.norm(a - b)
            if dist < 0.064:
                continue
            self.rod(a, b, min(0.0038, 0.012 * dist), 6 if key in (5, 7) else 9, 9, cap=False)
        # Match the exact top witness after adding the narrow welds.
        high = max(v[1] for v in self.vertices)
        for v in self.vertices:
            v[1] = PLINTH + (v[1] - PLINTH) * (3.7 - PLINTH) / (high - PLINTH)
        # A turned concrete lip and a narrow exposed aggregate band.
        for y, r, h, r2, k in [
            (0, 1.24, 0.012, 1.25, 13),
            (0.012, 1.25, 0.058, 1.25, 12),
            (0.07, 1.25, 0.012, 1.245, 13),
            (0.082, 1.245, PLINTH - 0.082, 1.225, 12),
        ]:
            self.rod(UP * y, UP * (y + h), r, k, 96, r2, False)
        for i in range(96):

            def point(j):
                return np.array([sin(j * tau / 96), 0, cos(j * tau / 96)])

            a, b = point(i), point(i + 1)
            c = UP * PLINTH
            self.face(
                [c, c + a * 1.183, c + b * 1.183],
                12,
                [(0.5, 0.5), a[[0, 2]] * 0.48 + 0.5, b[[0, 2]] * 0.48 + 0.5],
            )
            self.face([c + a * 1.183, c + a * 1.225, c + b * 1.225, c + b * 1.183], 13)
            self.face([UP * 0, b * 1.24, a * 1.24], 13)


def build(src, out):
    glb = GLB(src / f"{RUSTY}.glb")
    rabbit = Sculpture()
    rabbit.pose()
    glb.replace(RUSTY, rabbit)
    glb.write(out / f"{RUSTY}.glb")
    steel(out)
