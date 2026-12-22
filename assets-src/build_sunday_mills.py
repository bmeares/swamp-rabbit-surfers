"""Textile Crescent for Sunday Rides. Run python3 assets-src/build_sunday_mills.py
[game/assets/v2/buildings]. Uses NumPy, Pillow and the mesh writer in
build_sunday_houses.py.
Only replaces the single visual primitive in each original or regenerated GLB.

The Woodside photographs (Crossgate Partners) inform the arched steel sashes
and the roof corbels. American Spinning inspires the tall bays, bracing and
rounded tank. Mills Mill inspires the recessed stair tower and triple arcade.
All dimensions are metres. Local X runs across each elevation, Y points out
towards the street (Godot -Z), Z is height.
"""

import argparse
from itertools import pairwise
from math import cos, pi, sin, tau
from pathlib import Path

import numpy as np
from build_sunday_houses import BRICK, GLASS, IVORY, LAMP, House, export, tint, white
from validate_assets import read_glb

ink, iron, steel = "2c2529", "30434d", "58777a"
lead, copper, verdigris = "52616e", "bc6940", "478581"
oat, stone, honey, clay = "ffe6bf", "d4af89", "ffbc58", "bc5540"
red, rust, jade = "a34333", "713529", "216461"
signs = (-1, 1)

# Original triangle ceilings for the full and 80 m versions.
LIMITS = {
    "main_3f": (23608, 4000),
    "main_4f": (29356, 4000),
    "wing_12m": (13592, 3000),
    "wing_24m": (26172, 3000),
    "tower": (17258, 2500),
    "smokestack": (21244, 1668),
    "water_tower": (20736, 1524),
}


class Mill(House):
    def __init__(self, path, kind, far):
        doc, _ = read_glb(path)
        visual = doc["meshes"][0]
        (prim,) = visual["primitives"]
        a = doc["accessors"][prim["attributes"]["POSITION"]]
        self.lo, self.hi = a["min"], a["max"]
        self.md = {"name": visual["name"]}
        self.kind = kind
        self.far = far
        self.bungalow = False
        self.vertices = []
        self.indices = []
        self.frame = (0, 0, 1, 0)

    def ledge(self, x, y, z, w, d, h, c, cell=IVORY):
        if self.far and (z > h / 2 + 0.001 or d < 0.25):
            self.rect(x, y + d, z, w, h, c, cell)
        else:
            self.box(x, y + d / 2, z, w, d, h, c, cell, skip="bd" if z <= h / 2 + 0.001 else "b")

    def disk(self, x, y, z, r, c, n=16):
        self.face([(x + r * sin(t * tau / n), y, z + r * cos(t * tau / n)) for t in range(n)], c)

    def arch(self, x, z, y, r, rise, deep, trim):
        # Raised voussoirs, cut a little wider at the crown. Inner faces return
        # all the way to the top of the sash.
        n = 4 if self.far else 9

        def edge(i, outer, d):
            f = 2 * i / n - 1
            return (x + f * (r + outer * 0.185), y + d, z + rise * (1 - f * f) + 0.2 * outer)

        if self.far:
            # The game batches mills in 256 m cells. Retain the keystone,
            # painted jambs and door hardware even on the 80 m tier.
            self.rect(x, y + 0.087, z + rise + 0.095, min(0.242, r * 0.32), 0.235, oat)
            self.face([edge(i, 0, 0.011) for i in range(n + 1)], iron)
            for i in range(n):
                self.face(
                    [edge(i, 0, 0.043), edge(i, 1, 0.043), edge(i + 1, 1, 0.043), edge(i + 1, 0, 0.043)], trim
                )
            return
        for i in range(n):
            key = i == n // 2
            d = deep + (0.045 if key else 0)
            a, b = edge(i, 0, d), edge(i + 1, 0, d)
            p, q = edge(i, 1, d), edge(i + 1, 1, d)
            self.face([a, p, q, b], oat if key else tint(trim, (0.92, 1, 0.84)[i % 3]))
            self.face([a, b, edge(i + 1, 0, 0), edge(i, 0, 0)], rust)
            self.face([p, edge(i, 1, 0), edge(i + 1, 1, 0), q], clay)
            if key:
                for j in (i, i + 1):
                    side = [edge(j, 0, deep), edge(j, 1, deep), edge(j, 1, d), edge(j, 0, d)]
                    self.face(side if j == i else side[::-1], stone)

    def window(self, x, y, base, w, h, seed, trim=clay):
        r = w / 2
        rise = min(0.365, w * 0.18)
        z = base + h - rise
        sash = "e9ddcc" if "3f" in self.kind else "bdc9c5"
        if self.kind.startswith("wing"):
            sash = "94aaa3"
        # Layering order is masonry, dark well, enamel steel, glazing, dividers.
        self.rect(x, y + 0.012, (base + z) / 2, w + 0.23, z - base + 0.03, ink)
        self.rect(x, y + 0.031, (base + z) / 2, w, z - base, sash)
        if not self.far:
            for s in signs:
                self.ledge(
                    x + s * (r + 0.11), y, (base + z) / 2, 0.19, 0.155, z - base, "c58763" if trim == oat else red
                )
                self.rect(x + s * (r + 0.048), y + 0.16, (base + z) / 2, 0.043, z - base, "efb982")
            head = [(x + r * f, y + 0.03, z + rise * (1 - f * f)) for f in np.linspace(-1, 1, 10)]
            self.face(head, iron)
            for i in range(9):
                a, b = head[i], head[i + 1]
                self.face(
                    [
                        (u, y + 0.067, v + d)
                        for (u, _, v), d in ((a, -0.045), (a, 0.045), (b, 0.045), (b, -0.045))
                    ],
                    sash,
                )
            for f in (-0.5, 0, 0.5):
                self.rect(x + r * f, y + 0.077, z + rise * (1 - f * f) / 2, 0.055, rise * (1 - f * f), sash)
        self.arch(x, z, y + 0.018, r, rise, 0.18, trim)
        self.ledge(x, y, base - 0.078, w + (0.27 if w < 1 else 0.57), 0.277, 0.176, oat)
        if not self.far:
            self.ledge(x, y, base - 0.208, w + (0.19 if w < 1 else 0.28), 0.147, 0.092, stone)
            self.rect(x, y + 0.022, base - 0.307, w + 0.2, 0.10, rust)
        bottom = base + 0.086
        top = z - 0.07
        cold = ("74969d", "658697", "7997a4", "54727a")[seed % 4]
        lit = seed % 5 in (0, 3)
        if lit:
            self.rect(x, y + 0.046, (bottom + top) / 2, w - 0.15, top - bottom, white, GLASS)
        else:
            self.rect(x, y + 0.046, (bottom + top) / 2, w - 0.15, top - bottom, cold, shade=0.53)
        if not self.far:
            # The dropped sash, opened vent and occasional reflected sky pane
            # break up runs of identical windows on 24 m centres.
            rows = 5 if h < 3.1 else 6
            cols = 4 if w >= 2 else 3
            step = (top - bottom) / rows
            for j in range(1, rows):
                self.rect(x, y + 0.073, bottom + j * step, w - 0.09, 0.098 if j == rows - 2 else 0.047, sash)
            for j in range(1, cols):
                self.rect(
                    x - r + j * w / cols,
                    y + 0.085,
                    (bottom + top) / 2,
                    0.075 if 2 * j == cols else 0.049,
                    top - bottom + 0.05,
                    sash,
                )
            for j in range(cols):
                k = (seed * 3 + j * 5) % 11
                if k < 3:
                    self.rect(
                        x - r + (j + 0.5) * w / cols,
                        y + 0.057,
                        top - (k + 0.5) * step,
                        w / cols - 0.088,
                        step - 0.04,
                        "94b6b5" if k != 1 else "405769",
                        shade=0.68,
                    )
            if h > 3.1:
                # Split hopper at the transom. Cast iron catches and the
                # top-hinged frame stand off from the fixed lower lights.
                for sign in signs:
                    self.ledge(x + sign * (r - 0.088), y + 0.096, top - step, 0.081, 0.053, step * 2, iron)
                    self.ledge(x + sign * r * 0.5, y + 0.157, top - step * 2, 0.152, 0.051, 0.133, copper)
                    self.ledge(x + sign * (r + 0.017), y + 0.109, base - 0.408, 0.185, 0.088, 0.282, stone)
                self.ledge(x, y + 0.114, top, 0.083 + w, 0.067, 0.065, iron)
                self.ledge(x, y + 0.107, top - step * 2, w, 0.062, 0.108, iron)
            elif seed % 7 == 1:
                self.ledge(x, y + 0.09, top - step * 2, w + 0.02, 0.126, 0.079, iron)
        else:
            for sign in signs:
                self.rect(x + sign * (r + 0.084), y + 0.114, (base + z) * 0.5, 0.162, z - base, red)
            self.rect(x, y + 0.122, base - 0.211, w + 0.26, 0.095, stone)
            self.rect(x, y + 0.108, z, 0.071 + w, 0.064, sash)
            if h > 3.1:
                self.rect(x, y + 0.109, base + (z - base) * 0.75, w + 0.02, 0.093, iron)
                for sign in signs:
                    self.rect(x + sign * r * 0.5, y + 0.129, base + (z - base) * 0.75, 0.133, 0.183, copper)
            for offset in (-0.25, 0, 0.25):
                self.rect(x + w * offset, y + 0.082, (base + z) / 2, 0.071, z - base, sash)
            for fraction in (0.25, 0.5, 0.75):
                self.rect(x, y + 0.07, base + (z - base) * fraction, w, 0.065, sash)

    def portal(self, x, y, h, d, paint):
        self.rect(x, y + 0.018, h / 2, 2.84, h, ink)
        self.rect(x, y + 0.043, h / 2, 2.57, h, paint)
        self.ledge(x, y, h + 0.095, 3.07, min(0.28, d), 0.23, oat)
        self.ledge(x, y, 0.072, 2.86, d, 0.144, stone)
        for s in signs:
            self.ledge(x + s * 1.365, y, h / 2, 0.195, 0.147, h, stone)
            u = x + s * 0.63
            self.rect(u, y + 0.058, h * 0.625, 1.04, h * 0.53, ink)
            self.rect(u, y + 0.072, h * 0.625, 0.9, h * 0.49, white, GLASS)
            for j in (-1, 0, 1):
                self.rect(u, y + 0.088, h * (0.625 + j * 0.12), 0.94, 0.052, paint)
            self.rect(u, y + 0.096, h * 0.625, 0.052, h * 0.5, paint)
            self.ledge(u, y + 0.06, h * 0.211, 1.03, 0.035, h * 0.258, tint(paint, 1.5))
            self.rect(u, y + 0.104, h * 0.211, 0.89, h * 0.21, tint(paint, 0.77))
            self.ledge(x + s * 0.165, y + 0.098, 1.13, 0.064, 0.064, 0.38, honey)
        self.rect(x, y + 0.105, h / 2, 0.049, h, ink)
        if d > 0.4:
            self.box(x, y + d * 0.48, h + 0.26, 3.16, d * 0.96, 0.104, iron, skip="b")
            self.rect(x, y + d - 0.013, h + 0.267, 3.05, 0.044, honey)
            for s in signs:
                with self.at(x + s * 1.34, y, -pi / 2):
                    self.bar((0, h - 0.53), (-d * 0.8, h + 0.21), 0.045, 0.075, iron, 0.086)
            self.ledge(x, y + 0.12, h + 0.50, 0.094, d - 0.21, 0.079, ink)
            self.box(x, y + d - 0.123, h + 0.448, 0.34, 0.246, 0.103, iron)
            self.box(x, y + d - 0.123, h + 0.35, 0.223, 0.166, 0.114, white, LAMP)

    def elevation(self, w, depth, floors, count, side):
        wing = not floors
        height = floors * 4.2 if floors else 6
        pitch = w / count
        street = side == 0
        end = side % 2 == 1
        # Set side walls back from the snap plane. The connecting cornice
        # ends at the seam, only the overhanging gutters span beyond it.
        y = depth - (0.115 if end else 0.028)
        paint = jade if floors == 4 else ("964231" if floors else "37617c")
        brick = "fff9e5" if floors == 3 else ("f7ded6" if wing else white)
        for j in range(count):
            x = (j + 0.5) * pitch - w / 2
            for k in range(max(floors, 1)):
                bottom = k * 4.2
                h = 6 if wing else 4.2
                self.rect(x, y, bottom + h * 0.5, pitch, h, brick, BRICK, shade=0.89 if not k else 1)
                seed = j + side * 17 + k * 7
                if k == 0 and ((street and not wing and abs(x) == 6) or (wing and end and j == 1)):
                    self.portal(x, y, 3.45 if not wing else 3.27, (-self.lo[2] - y) if street else 0.282, paint)
                    if wing:
                        self.rect(x, y + 0.033, 4.38, 2.65, 1.04, iron)
                        for t in range(5):
                            self.rect(x + (t - 2) * 0.5, y + 0.05, 4.38, 0.43, 0.86, white, GLASS)
                else:
                    self.window(
                        x,
                        y,
                        bottom + (0.99 if wing else 0.722),
                        pitch * 0.657,
                        4.05 if wing else 2.84,
                        seed,
                        oat if (k == floors - 1 and floors == 3) else clay,
                    )
        self.ledge(0, y, 0.228 if end else 0.235, w, 0.072, 0.456 if end else 0.47, "9e7e6b")
        self.ledge(0, y, 0.492 if end else 0.505, w - 0.04, 0.109, 0.08, stone)
        for j in range(count + 1):
            outer = j in (0, count)
            x = j * pitch - w / 2
            if outer:
                x += 0.237 if j == 0 else -0.237
            if self.far:
                self.rect(x, y + 0.105, height * 0.5, 0.355, height, rust)
                continue
            for k in range(max(floors, 1)):
                h = 6 if wing else 4.2
                self.box(x, y + 0.099, k * h + h / 2, 0.39, 0.198, h, "ebcfc1", BRICK, skip="bud")
            self.ledge(x, y, 0.329 if end else 0.345, 0.419, 0.226, 0.658 if end else 0.69, "b39380")
            self.ledge(x, y, 0.698 if end else 0.717, 0.449, 0.264, 0.104, oat)
            self.ledge(x, y, height - (0.486 if end else 0.46), 0.47, 0.242, 0.18, copper)
            self.ledge(x, y, height - (0.319 if end else 0.312), 0.59, 0.275, 0.12, oat)
            if not wing and not outer and j % 3 != 1:
                # Cast-iron tie plates between the floor beams.
                for k in range(1, floors):
                    z = k * 4.2 - 0.055
                    self.disk(x, y + 0.225, z, 0.15, ink, 8)
                    self.disk(x, y + 0.241, z, 0.064, copper, 6)
            if j % 3 == 1:
                self.box(x, y + 0.235, height * 0.48, 0.104, 0.108, height * 0.96, iron, skip="ud")
                for z in (0.86, height * 0.57, height - 0.631):
                    self.ledge(x, y + 0.26, z, 0.136, 0.042, 0.093, honey)
        self.ledge(0, y, height - 0.158, w - 0.058, 0.28, 0.22, rust)
        self.ledge(0, y, height - 0.019, w - 0.092, 0.31, 0.12, oat)
        if not self.far:
            for j in range(count * 4):
                self.ledge((j + 0.5) * pitch / 4 - w / 2, y + 0.18, height - 0.242, 0.22, 0.137, 0.185, stone)

    def gable(self, w, depth, z, rise, c):
        for s in signs:
            with self.at(angle=0 if s > 0 else pi):
                self.face(
                    [(-w, 0, z + rise), (w, 0, z + rise), (w, depth, z), (-w, depth, z)],
                    c,
                    shade=(1, 1, 0.75, 0.75),
                )
                self.box(0, depth - 0.076, z - 0.059, 2 * w, 0.152, 0.118, iron, skip="b")
                self.face([(w, depth, z), (w, 0, z + rise), (w, -depth, z)], lead)
                if not self.far:
                    for i in range(int(2 * w)):
                        x = i - w + 0.48
                        self.face(
                            [
                                (x, 0.11, z + rise - 0.001),
                                (x + 0.055, 0.11, z + rise - 0.001),
                                (x + 0.055, depth, z + 0.011),
                                (x, depth, z + 0.011),
                            ],
                            steel,
                        )

    def main(self, floors):
        h = floors * 4.2
        for i in range(4):
            with self.at(angle=i * pi / 2):
                self.elevation(16 if i % 2 else 24, 12 if i % 2 else 8, floors, 4 if i % 2 else 6, i)
        self.box(0, 0, h + 0.112, 23.994, 16.51, 0.156, lead, skip="d")
        self.gable(11.995, self.hi[2], h + 0.245, 1.135, lead if floors == 4 else steel)
        self.box(0, 0, h + 1.82, 16, 3, 1.24, iron, skip="ud")
        for s in signs:
            with self.at(angle=0 if s > 0 else pi):
                self.rect(0, 1.534, h + 1.855, 15.9, 1.025, "8db0af", shade=0.57)
                for j in range(16):
                    x = j - 7.5
                    if j % 3 == 1:
                        self.rect(x, 1.556, h + 1.855, 0.9, 0.97, white, GLASS)
                    self.ledge(x - 0.48, 1.53, h + 1.86, 0.092, 0.073, 1.14, oat)
                self.ledge(0, 1.543, h + 1.343, 16.2, 0.089, 0.115, stone)
                if not self.far:
                    self.rect(0, 1.617, h + 1.87, 16, 0.043, iron)
                    self.ledge(0, 1.55, h + 2.37, 16.25, 0.126, 0.094, oat)
                # A bracketed metal drip edge beyond the gable, offset from the
                # opposite end so neighbouring roof trims don't share a plane.
                with self.at(0, 0, pi / 2):
                    self.box(4.18, 12.09, h + 0.207, 1.01, (self.hi[0] - 12.09) * 2, 0.164, verdigris)
                    self.box(4.18, 12.155, h - 0.005, 0.18, 0.289, 0.3, stone)
        self.gable(8.35, 1.84, h + 2.485, self.hi[1] - h - 2.485, verdigris)

    def wing(self, w):
        count = w // 4
        for i in range(4):
            with self.at(angle=i * pi / 2):
                self.elevation(12 if i % 2 else w, w * 0.5 if i % 2 else 6, 0, 3 if i % 2 else count, i)
        self.box(0, 0, 6.052, w - 0.022, 12.48, 0.098, iron, skip="d")
        top = self.hi[1]
        for j in range(count):
            x = j * 4 - w / 2
            a, b = x + 0.026, x + 3.961
            roof = steel if w == 24 else verdigris
            self.face(
                [(a, -6.11, 6.11), (b, -6.11, top - 0.085), (b, 6.11, top - 0.085), (a, 6.11, 6.11)],
                roof,
                shade=(0.6, 1, 1, 0.6),
            )
            self.box(b, 0, top - 0.075, 0.164, 12.49, 0.15, iron, skip="d")
            with self.at(b, 0, -pi / 2):
                self.rect(0, 0.006, 7.014, 12.222, 1.869, "78a7ae", shade=0.56)
                for k in range(12):
                    if k % 3 == 0:
                        self.rect(k - 5.5, 0.021, 7.03, 0.94, 1.766, white, GLASS)
                    self.ledge(k - 5.94, 0, 7.03, 0.093, 0.074, 1.81, oat)
                self.rect(0, 0.093, 7.03, 12, 0.074, iron)
            for s in signs:
                self.face(
                    [(a, 6.114, 6.096), (b, 6.114, top - 0.069), (b, 6.114, 6.096)]
                    if s == 1
                    else [(b, -6.114, 6.096), (b, -6.114, top - 0.069), (a, -6.114, 6.096)],
                    red,
                    BRICK,
                    [(0.05, 0.87), (0.91, 0.42), (0.91, 0.87)]
                    if s == 1
                    else [(0.91, 0.87), (0.91, 0.42), (0.05, 0.87)],
                )
                with self.at(angle=0 if s == 1 else pi):
                    self.bar((s * (a + 0.07), 6.121), (s * (b - 0.018), top - 0.099), 6.25, 0.141, oat, 0.158)
                    self.ledge(s * (b - 0.06), 6.119, 6.947, 0.147, 0.101, 1.743, copper)
                    if self.far:
                        self.disk(s * (b - 0.736), 6.145, 6.628, 0.328, stone, 8)
                        self.disk(s * (b - 0.736), 6.173, 6.628, 0.241, iron, 8)
                    else:
                        self.disk(s * (b - 0.736), 6.13, 6.628, 0.389, stone)
                        self.disk(s * (b - 0.736), 6.151, 6.628, 0.285, iron)
                        for t in (-1, 0, 1):
                            self.rect(s * (b - 0.736), 6.176, 6.628 + t * 0.135, 0.445, 0.052, steel)
            if not self.far:
                for k in range(13):
                    y = (k - 6) * 0.93
                    self.face(
                        [(a, y, 6.132), (b, y, top - 0.059), (b, y + 0.068, top - 0.059), (a, y + 0.068, 6.132)],
                        "8eaba4",
                    )
        for s in signs:
            with self.at(angle=0 if s == 1 else pi):
                self.box(0, 6.255, 6.021, w - 0.026, (self.hi[2] - 6.255) * 2, 0.127, steel, skip="b")
                with self.at(angle=pi / 2):
                    self.box(3.52, w / 2 + 0.066, 5.623, 0.281, (self.hi[0] - w / 2 - 0.066) * 2, 0.258, iron)

    def clock(self):
        z = 18.68
        n = 12 if self.far else 40
        for j, (r, c) in enumerate([(1.492, ink), (1.415, honey), (1.334, iron), (1.217, white)]):
            self.disk(0, 3.185 + 0.027 * j, z, r, c, n)
        for i in range(12):
            a = i * tau / 12
            x, h = sin(a), cos(a)
            self.bar(
                (x * 0.886, z + h * 0.886), (x * 1.129, z + h * 1.129), 3.288, 0.116 if i % 3 == 0 else 0.068, ink
            )
        self.bar((0, z), (-0.643, z + 0.322), 3.317, 0.123, iron)
        self.bar((0, z), (0.747, z + 0.535), 3.329, 0.087, iron)
        self.disk(0, 3.347, z, 0.137, copper, 8)
        if not self.far:
            for i in range(n):
                a, b = i * tau / n, (i + 1) * tau / n
                self.face(
                    [
                        (1.492 * sin(t), y, z + 1.492 * cos(t))
                        for t, y in [(a, 2.98), (a, 3.185), (b, 3.185), (b, 2.98)]
                    ],
                    iron,
                )
            for i in range(4):
                self.disk((-1) ** i * 1.57, 3.062, z + (-1) ** (i // 2) * 1.048, 0.169, honey, 8)

    def tower(self):
        for i in range(4):
            with self.at(angle=i * pi / 2):
                for j in range(5):
                    self.rect(0, 2.96, 2.1 + j * 4.2, 5.92, 4.2, white, BRICK, shade=0.85)
                for s in signs:
                    for k in range(0 if i else 1, 4):
                        self.window(s * 1.009, 2.96, 0.799 + 4.11 * k, 1.31, 2.93, i + k * 7 + int(s), clay)
                    self.ledge(s * 2.568, 2.947, 10.352, 0.749, 0.244, 20.704, red)
                    if not self.far:
                        for j in range(5):
                            self.box(s * 2.568, 3.187, 2.1 + j * 4.2, 0.578, 0.104, 4.2, white, BRICK, skip="bud")
                        self.ledge(s * 2.568, 3.12, 0.58, 0.811, 0.198, 1.16, stone)
                        self.ledge(s * 2.568, 3.161, 1.201, 0.875, 0.215, 0.154, oat)
                        self.ledge(s * 2.568, 3.149, 16.51, 0.842, 0.19, 0.433, oat)
                        self.ledge(s * 2.568, 3.237, 18.611, 0.204, 0.084, 3.74, copper)
                        for j in range(4):
                            self.ledge(s * 2.568, 3.238, 3.987 + j * 4.11, 0.691, 0.036, 0.103, clay)
                if not i:
                    self.portal(0, 2.96, 2.816, 0.61, jade)
                    for s in signs:
                        self.ledge(s * 1.76, 2.962, 1.752, 0.391, 0.282, 3.504, oat)
                        self.ledge(s * 1.76, 2.969, 3.419, 0.523, 0.333, 0.183, stone)
                    self.ledge(0, 2.978, 3.613, 4.091, 0.423, 0.238, oat)
                self.ledge(0, 2.95, 16.251, 4.81, 0.164, 0.719, rust)
                if i % 2 == 0:
                    self.clock()
                else:
                    for j in range(3):
                        x = (j - 1) * 1.312
                        self.window(x, 2.96, 17.226, 0.867, 2.589, i + j, oat)
                        if not self.far:
                            for t in range(7):
                                self.ledge(x, 3.052, 17.38 + t * 0.3, 0.922, 0.142, 0.144, iron)
                for j in range(12):
                    x = (j - 5.5) * 0.496
                    self.ledge(x, 3.08, 20.665, 0.241, 0.363, 0.365, oat)
                    self.ledge(x, 3.023, 16.225, 0.186, 0.257, 0.224, clay)
        for z, r, h, c in [
            (0.35, 3.133, 0.7, stone),
            (16.46, 3.338, 0.19, clay),
            (16.669, 3.421, 0.235, oat),
            (16.851, 3.279, 0.131, copper),
            (20.395, 3.295, 0.249, clay),
            (20.866, 3.417, 0.245, stone),
            (21.065, 3.515, 0.18, oat),
            (21.235, self.hi[0], 0.179, iron),
        ]:
            self.box(0, 0, z, r * 2, r * 2, h, c, skip="d" if z < 1 else "")
        # Swept sheet-metal hips flare at the eaves, then narrow rapidly.
        levels = [(21.32, 3.53), (22.014, 2.534), (25.636, 0.496), (25.858, 0.322)]
        for i in range(4):
            with self.at(angle=i * pi / 2):
                for (z, r), (h, t) in pairwise(levels):
                    self.face(
                        [(-r, r, z), (-t, t, h), (t, t, h), (r, r, z)], verdigris, shade=(0.71, 0.99, 0.99, 0.71)
                    )
                    for j in range(-5, 6):
                        if self.far and abs(j) not in (2, 5):
                            continue
                        u = j * 0.195
                        self.face(
                            [
                                (u * q + dx, q + 0.027, k)
                                for dx, q, k in [(-0.041, r, z), (-0.041, t, h), (0.041, t, h), (0.041, r, z)]
                            ],
                            honey if abs(j) == 5 else "92bdb1",
                        )
                if not self.far:
                    self.bar((-1.559, 21.597), (1.559, 21.597), 3.158, 0.069, honey, 0.105)
        self.lathe(
            0,
            0,
            [
                (25.788, 0.491),
                (25.93, 0.439),
                (26.053, 0.094),
                (26.158, 0.087),
                (26.304, 0.235),
                (26.424, 0.226),
                (26.545, 0.069),
                (self.hi[1], 0.027),
            ],
            honey,
            8,
        )

    def band(self, z, r, h, c, n):
        self.lathe(
            0,
            0,
            [(z - h * 0.5, r - 0.085), (z - h * 0.394, r), (z + h * 0.394, r), (z + h * 0.5, r - 0.085)],
            c,
            n,
        )

    def stack(self):
        n = 12 if self.far else 40
        self.box(0, 0, 1.04, 4.0, 4.0, 2.08, white, BRICK, skip="d")
        self.box(0, 0, 0.286, 4.075, 4.075, 0.572, stone, skip="d")
        self.box(0, 0, 2.089, 4.15, 4.15, 0.244, oat)
        for i in range(4):
            with self.at(angle=i * pi / 2):
                self.rect(0, 2.016, 1.307, 1.536, 1.168, rust)
                self.rect(0, 2.034, 1.307, 1.245, 0.976, iron)
                if not self.far:
                    for j in range(5):
                        self.ledge(0, 2.04, 0.927 + j * 0.184, 1.28, 0.034, 0.075, lead)

        def radius(z):
            return 1.811 - (z - 2.16) * 0.025

        # Develop the running bond in strips with continuous UVs around
        # the shaft. Darken bricks near the mouth and under the collars.
        for j in range(6):
            a = 2.159 + 4 * j
            b = a + 4.0
            for i in range(n):
                u = i % (n // 4)
                uv = 0.911 / (n // 4)
                self.face(
                    [
                        (radius(z) * sin(t * tau / n), radius(z) * cos(t * tau / n), z)
                        for t, z in [(i, a), (i, b), (i + 1, b), (i + 1, a)]
                    ],
                    "fbdac6" if j == 0 else white,
                    BRICK,
                    [(0.045 + uv * k, v) for k, v in [(u, 0.84), (u, 0.04), (u + 1, 0.04), (u + 1, 0.84)]],
                    (0.86, 1, 1, 0.86),
                )
        for z in [2.476, 2.881, 6.121, 10.121, 14.121, 18.121, 22.121, 25.884]:
            self.band(z, radius(z) + 0.079, 0.186, iron if z > 3 else copper, n)
        for z, r, h, c in [
            (23.608, 1.343, 0.18, oat),
            (24.887, 1.327, 0.18, oat),
            (26.125, 1.367, 0.324, copper),
            (26.513, 1.48, 0.224, stone),
            (27.62, 1.525, 0.248, iron),
        ]:
            self.band(z, r, h, c, n)
        self.face([(0.996 * sin(t * tau / n), 0.996 * cos(t * tau / n), 26.268) for t in reversed(range(n))], ink)
        self.lathe(
            0,
            0,
            [
                (26.034, 1.199),
                (26.603, 1.39),
                (27.609, 1.427),
                (27.797, 1.47),
                (28.0, 1.44),
                (28.0, 1.032),
                (26.132, 0.96),
            ],
            rust,
            n,
        )
        repeats = 12 if self.far else 20
        for i in range(repeats):
            with self.at(angle=tau * i / repeats):
                self.ledge(0, 1.344, 27.068, 0.254, 0.128, 0.915, clay)
                y = radius(24.25) + 0.044
                self.face([(-0.19, y, 24.25), (0, y, 24.688), (0.19, y, 24.25), (0, y, 23.812)], oat)
                if not self.far:
                    self.face(
                        [
                            (-0.076, y + 0.027, 24.25),
                            (0, y + 0.027, 24.437),
                            (0.076, y + 0.027, 24.25),
                            (0, y + 0.027, 24.063),
                        ],
                        copper,
                    )
                    for z in [6.121, 10.121, 14.121, 18.121, 22.121]:
                        self.ledge(0, radius(z) + 0.061, z, 0.14, 0.062, 0.129, steel)
        if not self.far:
            for s in signs:
                self.face(
                    [
                        (s * 0.234 - 0.041, 1.905, 2.574),
                        (s * 0.234 - 0.041, 1.31, 26.125),
                        (s * 0.234 + 0.041, 1.31, 26.125),
                        (s * 0.234 + 0.041, 1.905, 2.574),
                    ],
                    iron,
                )
            for i in range(66):
                z = 2.716 + i * 0.352
                self.ledge(0, radius(z) + 0.062, z, 0.544, 0.056, 0.052, iron)

    def cotton(self):
        # A cotton boll on a round enamel maker's plaque.
        n = 12 if self.far else 24
        for j, (r, c) in enumerate([(1.148, iron), (1.065, honey), (0.971, jade)]):
            self.disk(0, 3.274 + j * 0.034, 14.948, r, c, n)
        for j in range(3):
            self.disk(
                (j - 1) * 0.347,
                3.39 + j * 0.016,
                15.212 if j == 1 else 14.992,
                0.361,
                white if j == 1 else oat,
                10,
            )
        for s in signs:
            self.face(
                [(0, 3.45, 14.314), (s * 0.542, 3.45, 14.52), (s * 0.752, 3.45, 14.884), (0, 3.45, 14.682)], honey
            )
        self.rect(0, 3.481, 14.368, 0.082, 0.33, stone)

    def tank(self):
        n = 12 if self.far else 36

        def foot(z):
            return 2.4 - 0.0524 * (z - 0.3)

        for j in range(4):
            with self.at(angle=j * pi / 2):
                self.box(2.4, 2.4, 0.221, 0.924, 0.924, 0.442, stone, skip="d")
                self.box(2.4, 2.4, 0.505, 0.764, 0.764, 0.142, iron, skip="d")

                def post(i, z):
                    t = pi / 4 + i * pi / 2
                    return (foot(z) + 0.228 * cos(t), foot(z) + 0.228 * sin(t), z)

                for k in range(4):
                    self.face([post(k, 0.567), post(k + 1, 0.567), post(k + 1, 12.61), post(k, 12.61)], iron)
                for i in range(3):
                    z = 0.75 + i * 3.8
                    for s in signs:
                        self.bar(
                            (s * foot(z), z),
                            (-s * foot(z + 3.8), z + 3.8),
                            foot(z + 1.9) + 0.086 * s,
                            0.12,
                            steel,
                            0.079,
                        )
                    self.box(0, foot(z + 3.8), z + 3.8, foot(z + 3.8) * 2 - 0.206, 0.197, 0.215, iron, skip="lr")
                    if self.far:
                        self.box(foot(z), foot(z), z, 0.457, 0.457, 0.317, copper)
                    else:
                        self.disk(0, foot(z + 1.9) + 0.142, z + 1.9, 0.162, honey, 8)
                        self.box(foot(z), foot(z), z, 0.464, 0.464, 0.364, copper)
                        self.bar((foot(z), z + 0.83), (foot(z) - 0.712, z), foot(z) + 0.04, 0.111, iron, 0.115)
                        for s in signs:
                            self.box(foot(z), foot(z), z + 0.151 * s, 0.51, 0.51, 0.073, honey)
                with self.at(angle=pi / 4):
                    self.bar((2.55, 10.937), (3.442, 12.503), 0.08, 0.186, iron, 0.16)
        self.lathe(0, 0, [(0, 0.348), (11.201, 0.348), (11.406, 1.37), (11.862, 2.391), (12.51, 3.19)], steel, n)
        self.lathe(0, 0, [(12.475, 3.209), (13.421, 3.209), (16.321, 3.209), (17.22, 3.209)], oat, n)
        for z, r, h, c in [
            (12.494, 3.519, 0.268, iron),
            (13.36, 3.292, 0.225, copper),
            (16.529, 3.292, 0.225, copper),
            (17.131, 3.37, 0.196, iron),
        ]:
            self.band(z, r, h, c, n)
        for i in range(n):
            with self.at(angle=tau * i / n):
                self.ledge(0, 3.41, 12.942, 0.076, 0.074, 0.83, iron)
                self.ledge(0, 3.198, 14.988, 0.04, 0.038, 4.138, stone)
                if not self.far:
                    for z in (12.48, 13.36, 16.529):
                        self.ledge(0, 3.257 if z > 13 else 3.482, z, 0.101, 0.069, 0.091, honey)
                if i in [n // 4, 3 * n // 4, n // 2]:
                    self.cotton()
        self.lathe(0, 0, [(13.3, 3.467), (13.387, 3.467)], iron, n)
        # Slightly asymmetric drip skirt and ladder stand-offs are the four
        # horizontal extents of the original, independently decimated LODs.
        for i in range(n):

            def eave(k, z):
                t = k * tau / n
                return (sin(t) * (self.hi[0] if sin(t) > 0 else -self.lo[0]), cos(t) * self.hi[2], z)

            self.face([eave(i, 17.158), eave(i, 17.369), eave(i + 1, 17.369), eave(i + 1, 17.158)], copper)
            self.face([eave(i, 17.369), (0, 0, 18.343), eave(i + 1, 17.369)], verdigris if i % 2 else jade)
            self.face([eave(i, 17.158), eave(i + 1, 17.158), (0, 0, 17.158)], iron)
        self.band(18.342, 0.231, 0.267, iron, 8)
        self.box(0, 0, 18.58, 0.18, 0.18, 0.32, white, LAMP)
        for s in signs:
            self.box(s * 0.329, 3.796, 6.874, 0.088, 0.099, 13.748, iron, skip="ud")
            self.box(s * 0.329, 3.811, 0.176, 0.232, (-self.lo[2] - 3.811) * 2, 0.352, iron, skip="d")
            self.box(s * 0.329, 3.478, 13.627, 0.091, 0.68, 0.111, iron)
        for i in range(35):
            z = 0.26 + 0.39 * i
            if self.far:
                self.rect(0, 3.806, z, 0.697, 0.064, iron)
            else:
                self.box(0, 3.794, z, 0.634, 0.065, 0.069, iron, skip="lr")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "directory",
        nargs="?",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "game/assets/v2/buildings",
    )
    root = parser.parse_args().directory
    for kind, limits in LIMITS.items():
        for far in (False, True):
            path = root / ("mill_" + kind + ("_lod1" if far else "") + ".glb")
            m = Mill(path, kind, far)
            if kind.startswith("main"):
                m.main(int(kind[-2]))
            elif kind.startswith("wing"):
                m.wing(int(kind[-3:-1]))
            elif kind == "tower":
                m.tower()
            elif kind == "water_tower":
                m.tank()
            else:
                m.stack()
            assert (far or len(m.indices) >= 5000) and len(m.indices) <= limits[far], (path, len(m.indices))
            export(path, m)


if __name__ == "__main__":
    main()
