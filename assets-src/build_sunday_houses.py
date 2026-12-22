"""Sunday Rides residential kit. Python 3 + NumPy + Pillow.

Run python3 assets-src/build_sunday_houses.py [directory containing house_catalog.json
and house_*.glb]. Replaces the single visual primitive of each house, including
hand-authored distance tiers, in place. Uses the existing kit exports for collision,
markers and material links. Re-running on its own output is supported. No Blender
or live Godot import. Dimensions follow build_house_kit, build_neighborhood_houses
and build_midcentury_houses: X across the facade, Y out to the street, Z up.
"""

import argparse
import itertools
import json
import struct
from contextlib import contextmanager
from functools import lru_cache
from math import ceil, cos, hypot, pi, sin, tau
from pathlib import Path
from tempfile import NamedTemporaryFile

import build_craftsman_bungalows as bungalows
import numpy as np

# Paint uses the warm white swatch, lap boards the existing palette-specific
# paint, masonry the running bond tile. Only glazing and lamp glass may emit.
IVORY, BRICK, SIDING, GLASS, LAMP, WARM = 7, 1, 0, 11, 10, 13
white, linen, honey, ink, slate, lead = "ffffff", "efdfc8", "efac53", "292b39", "424554", "63616a"
cedar, mahogany, stone, natural = "c67a46", "623934", "d4bda0", "ffffff"
signs = (-1, 1)
# Door and joinery colours, primary then alternate. Lap boards already change
# palette via the albedo map. Reserve saturated colours for small accents.
PAINT = {
    "craftsman": ("ad402b 244639", "285866 293e49"),
    "shotgun": ("16766a 26514e", "bd4b3d 36405a"),
    "victorian": ("b73745 253954", "1f625b 583c54"),
    "ranch": ("285c65 284044", "ad3827 55383b"),
    "queen_anne": ("924452 264542", "274d68 483849"),
    "foursquare": ("90452b 364732", "d18935 24374f"),
    "mill_cottage": ("386a87 354b5e", "b13633 334c40"),
    "mill_duplex": ("306775 25445a", "325049 3f4743"),
    "tudor_cottage": ("873838 563934", "335346 50373b"),
    "cape_cod": ("b8392f 263c52", "2f645e 264342"),
    "colonial": ("8d3030 283f40", "233a51 283348"),
    "split_level": ("ca5a2e 374743", "2b6972 403636"),
    "brick_ranch_stone": ("1a6964 2a4043", "ae392e 433b3a"),
    "contemporary_1970s": ("de6431 342f38", "da9d37 2c4148"),
    "craftsman_bungalow_a": ("af432e 2f534e", "265c63 244653"),
    "craftsman_bungalow_b": ("a73631 213952", "c77b26 30434a"),
    "craftsman_bungalow_c": ("296256 31483b", "af4526 423744"),
}
MODERN = {"split_level", "contemporary_1970s", "brick_ranch_stone", "ranch"}
FANCY = {"victorian", "queen_anne"}


@lru_cache(None)
def rgb(c):
    return tuple(bytes.fromhex(c)) if isinstance(c, str) else c


def tint(c, f):
    return tuple(min(255, v * f) for v in rgb(c))


class House:
    def __init__(self, md, far):
        self.md = md
        self.kind = md["style"]
        self.alt = md["name"].endswith("_alt")
        self.door, self.trim = PAINT[self.kind][self.alt].split()
        self.bungalow = self.kind.startswith("craftsman_bungalow")
        self.far = far
        self.width, self.depth = md["body_footprint_m"]
        self.front = self.depth / 2
        self.lo, self.hi = md["visual_bounds_godot_m"]
        self.vertices = []
        self.indices = []
        self.frame = (0, 0, 1, 0)

    @contextmanager
    def at(self, x=0, y=0, angle=0):
        # Give each elevation, wing and turret facet its own local frontage.
        ox, oy, u, v = self.frame
        c, s = cos(angle), sin(angle)
        self.frame = (ox + x * u - y * v, oy + x * v + y * u, c * u - s * v, s * u + c * v)
        yield
        self.frame = (ox, oy, u, v)

    def face(self, pts, color=white, cell=IVORY, uv=None, shade=None):
        """Convex face, CCW from outside. Store a separate UV seam for each board."""
        off = len(self.vertices)
        ox, oy, u, v = self.frame
        col = rgb(color)
        if self.bungalow:
            cell = {IVORY: 1, GLASS: 5, WARM: 5, LAMP: 1, BRICK: 3}.get(cell, cell)
        for i, (x, y, z) in enumerate(pts):
            a, b = uv[i] if uv else (0.5, 0.5)
            self.vertices.append(
                (
                    ox + x * u - y * v,
                    z,
                    -(oy + x * v + y * u),
                    (cell % 4 + a) / 4,
                    (cell // 4 + b) / 4,
                    *(tint(col, shade[i]) if shade else col),
                )
            )
        for i in range(2, len(pts)):
            self.indices.append((off, off + i - 1, off + i))

    def rect(self, x, y, z, w, h, c=white, cell=IVORY, shade=1):
        a, b = x - w / 2, x + w / 2
        l, t = z - h / 2, z + h / 2
        # Keep enough gutter for distant window mips.
        if cell in (GLASS, WARM):
            u, r, v, s = 0.11, 0.89, 0.12, 0.88
            if cell == GLASS and not self.bungalow:
                # The light in the original pane stops 60% down its UV tile.
                # Choose a dark or lit room per opening to keep a stripe from
                # cutting across the middle of the lower sash at dusk.
                bright = h < 1 or int(abs(x * 3 + z * 5 + y * 2)) % 3 != 0
                v, s = (0.18, 0.575) if bright else (0.642, 0.941)
        elif cell == BRICK:
            u, r, v, s = 0.04, 0.04 + min(0.92, w / 3.4), 0.04, 0.04 + min(0.92, h / 3.4)
        else:
            u, r, v, s = 0.14, 0.86, 0.12, 0.88
        self.face(
            [(a, y, l), (a, y, t), (b, y, t), (b, y, l)],
            c,
            cell,
            [(u, s), (u, v), (r, v), (r, s)],
            (shade, 1, 1, shade),
        )

    def box(self, x, y, z, w, d, h, c=white, cell=IVORY, skip=""):
        """'fblrud' are the front/back, left/right, upper/lower faces to omit."""
        a, b = x - w / 2, x + w / 2
        p, q = y - d / 2, y + d / 2
        l, t = z - h / 2, z + h / 2
        if "f" not in skip:
            self.rect(x, q, z, w, h, c, cell)
        if "b" not in skip:
            with self.at(x, p, pi):
                self.rect(0, 0, z, w, h, c, cell)
        if "r" not in skip:
            with self.at(b, y, -pi / 2):
                self.rect(0, 0, z, d, h, c, cell)
        if "l" not in skip:
            with self.at(a, y, pi / 2):
                self.rect(0, 0, z, d, h, c, cell)
        if "u" not in skip:
            self.face([(a, p, t), (b, p, t), (b, q, t), (a, q, t)], c, cell)
        if "d" not in skip:
            self.face([(a, q, l), (b, q, l), (b, p, l), (a, p, l)], tint(c, 0.89), cell)

    def bar(self, a, b, y, w, c, d=0):
        """Cut a flat or square-section member in the plane of the facade."""
        x, z = a
        u, v = b
        k = w * 0.5 / hypot(x - u, z - v)
        dx, dz = (z - v) * k, (u - x) * k
        pts = [(x - dx, y, z - dz), (x + dx, y, z + dz), (u + dx, y, v + dz), (u - dx, y, v - dz)]
        self.face(pts, c)
        if d and not self.far:
            back = [(xx, y - d, zz) for xx, _, zz in pts]
            self.face(back[::-1], c)
            for i in range(4):
                j = (i + 1) % 4
                self.face([pts[i], back[i], back[j], pts[j]], c)

    def lathe(self, x, y, profile, c, n=8):
        ring = [(sin(i * tau / n), cos(i * tau / n)) for i in range(n)]
        for (z, r), (t, s) in itertools.pairwise(profile):
            for i, (u, v) in enumerate(ring):
                a, b = ring[i - 1]
                self.face(
                    [
                        (x + a * r, y + b * r, z),
                        (x + a * s, y + b * s, t),
                        (x + u * s, y + v * s, t),
                        (x + u * r, y + v * r, z),
                    ],
                    c,
                )

    def fan(self, x, y, z, r, c=white):
        """Semi-circular fanlight or painted sunrise fretwork."""
        arc = [(x + r * cos(i * pi / 12), z + r * sin(i * pi / 12)) for i in range(13)]
        self.face([(u, y, v) for u, v in reversed(arc)], self.trim)
        for a, b in itertools.pairwise(arc):
            self.bar(a, b, y + 0.015, 0.065, c)
        for i in range(2, 12, 2):
            self.bar((x, z), arc[i], y + 0.01, 0.041, c)
        self.rect(x, y + 0.021, z, 2 * r + 0.08, 0.065, c)

    def window(self, x, y, z, w=1.15, h=1.59, shutters=False, detail=True):
        """Dark reveal, sash, divided lights, drawn linen and a projecting stool."""
        modern = self.kind in MODERN
        outer = linen if modern else white
        sash = self.trim if modern else white
        seed = int(abs(x * 3 + z * 5 + y * 2))
        half = w / 2
        self.rect(x, y + 0.042, z, w + 0.27, h + 0.27, outer)
        if not self.far:
            self.rect(x, y + 0.053, z, w + 0.07, h + 0.08, ink)
        self.rect(x, y + 0.065, z, w, h, natural, GLASS, 0.82)
        if not self.far or detail:
            # A cool patch of sky across the top sash and a narrow diagonal reflection
            # below the meeting rail. Leave the emissive glass visible through the middle.
            top = z + h * 0.5
            self.face(
                [
                    (x - half, y + 0.069, top - 0.142 * h),
                    (x - half, y + 0.069, top),
                    (x + half, y + 0.069, top),
                    (x + half, y + 0.069, top - 0.129 * h),
                ],
                "658592",
                shade=(0.64, 0.93, 1, 0.73),
            )
            if w > 1.12:
                self.face(
                    [
                        (x - half * 0.64, y + 0.068, z - h * 0.5),
                        (x - half * 0.29, y + 0.068, z),
                        (x - half * 0.19, y + 0.068, z),
                        (x - half * 0.54, y + 0.068, z - h * 0.5),
                    ],
                    "62808a",
                    shade=(1, 0.61, 0.61, 1),
                )
        if self.far:
            if shutters:
                for s in signs:
                    self.rect(x + s * (half + 0.32), y + 0.05, z, 0.36, h + 0.2, self.trim)
            if detail:
                self.rect(x, y + 0.126, z + h / 2 + 0.145, w + 0.368, 0.105, outer)
                self.rect(x, y + 0.126, z - h / 2 - 0.117, w + 0.375, 0.105, outer)
            if seed % 5 != 0 and w > 0.72:
                for s in signs if seed % 3 == 0 or modern else [1 if seed % 2 else -1]:
                    self.rect(x + s * w * 0.42, y + 0.074, z, w * 0.16, h, "dabc90", WARM)
            if not detail:
                self.rect(x, y + 0.085, z + 0.057 * h, w, 0.065, sash)
                return
        # One warm fold, two drawn curtains or a half-shade. Never emit on masonry.
        if not self.far and seed % 5 != 0 and w > 0.72:
            for s in signs if seed % 3 == 0 or modern else [1 if seed % 2 else -1]:
                a = x + s * half
                b = a - s * w * (0.17 if w < 2 else 0.11)
                t, l = z + h / 2, z - h / 2
                for j in range(4):
                    p, q = a + (b - a) * j / 4, a + (b - a) * (j + 1) / 4
                    pts = [(p, y + 0.074, l), (p, y + 0.074, t), (q, y + 0.074, t), (q, y + 0.074, l)]
                    self.face(
                        pts if s < 0 else pts[::-1],
                        ("9b826c", "e0ad81", "c89877", "ffdaa5")[j],
                        WARM,
                        shade=(0.8, 1, 1, 0.8),
                    )
        if seed % 5 == 1:
            self.rect(x, y + 0.078, z + h * 0.413, w, h * 0.174, "d8b792", WARM)
        cut = z + h * (0.215 if modern else 0.052)
        self.rect(x, y + 0.093, cut, w + 0.03, 0.059, sash)
        if modern:
            for s in signs:
                self.rect(x + s * w * 0.285, y + 0.095, z, 0.062, h, sash)
        elif self.kind == "craftsman" or self.bungalow:
            for s in signs:
                self.rect(x + s * w / 6, y + 0.095, (z + h / 2 + cut) / 2, 0.039, z + h / 2 - cut, sash)
        else:
            self.rect(x, y + 0.095, z, 0.043, h, sash)
            if detail and self.kind not in FANCY and h > 1.1:
                for s in signs:
                    self.rect(x, y + 0.094, z + s * 0.249 * h, w, 0.036, sash)
        if self.far:
            return
        if detail:
            for s in signs:
                self.box(x + s * (half + 0.084), y + 0.073, z, 0.109, 0.146, h + 0.14, outer, skip="bud")
            self.box(x, y + 0.071, z + h / 2 + 0.093, w + 0.31, 0.145, 0.11, outer, skip="b")
            self.box(
                x, y + 0.079, z + h / 2 + 0.167, w + 0.4, 0.165, 0.062, self.trim if modern else linen, skip="b"
            )
        self.box(x, y + 0.105, z - h / 2 - 0.087, w + 0.38, 0.215, 0.095, outer, skip="b")
        if shutters:
            for s in signs:
                xx = x + s * (half + 0.35)
                self.box(xx, y + 0.061, z, 0.38, 0.095, h + 0.23, self.trim, skip="b")
                for k in signs:
                    zz = z + k * h * 0.26
                    self.rect(xx, y + 0.117, zz, 0.276, h * 0.44, tint(self.trim, 0.67))
                    for j in range(5):
                        self.rect(xx, y + 0.122, zz + (j - 2) * h * 0.082, 0.27, 0.048, tint(self.trim, 1.15))

    def entry(self, x, y, light, second=False):
        col = self.door if not second else ("c65037" if not self.alt else "425a83")
        arched = self.kind == "tudor_cottage"
        self.rect(x, y + 0.068, 1.62, 1.38, 2.34, white if not arched else stone)
        self.rect(x, y + 0.095, 1.59, 1.15, 2.28, ink)
        self.rect(x, y + 0.12, 1.58, 1.065, 2.26, col, IVORY, 0.81)
        if arched:
            self.fan(x, y + 0.16, 2.47, 0.55, stone)
        if self.far:
            self.rect(x, y + 0.146, 2.133, 0.768, 0.836, natural, GLASS)
            lx, lz, ly = light
            self.rect(lx, -ly - 0.01, lz, 0.22, 0.364, ink)
            self.rect(lx, -ly, lz, 0.156, 0.271, white, LAMP)
            for s in signs:
                self.rect(x + s * 0.13, y + 0.157, 2.136, 0.047, 0.84, col)
                for k in range(2):
                    self.rect(x + s * 0.225, y + 0.134, 0.812 + k * 0.535, 0.38, 0.467, tint(col, 0.55))
                    self.rect(x + s * 0.225, y + 0.146, 0.826 + k * 0.535, 0.311, 0.375, tint(col, 1.18))
            self.rect(x, y + 0.157, 2.29, 0.79, 0.061, col)
            self.rect(x - 0.46, y + 0.167, 1.46, 0.088, 0.12, honey)
            return
        for s in signs:
            self.box(
                x + s * 0.632, y + 0.087, 1.605, 0.125, 0.178, 2.31, white if not arched else stone, skip="bud"
            )
            if not arched:
                self.box(x + s * 0.632, y + 0.116, 2.695, 0.18, 0.19, 0.106, linen, skip="b")
        if not arched:
            self.box(x, y + 0.113, 2.791, 1.46, 0.215, 0.12, white, skip="b")
            self.box(x, y + 0.138, 2.877, 1.56, 0.25, 0.065, linen, skip="b")
        self.box(x, y + 0.175, 0.483, 1.17, 0.32, 0.063, stone, skip="bd")
        for s in signs:
            xx = x + s * 0.224
            for k in range(2):
                zz = 0.812 + k * 0.535
                self.rect(xx, y + 0.132, zz, 0.38, 0.467, tint(col, 0.49))
                self.rect(xx, y + 0.14, zz + 0.023, 0.305, 0.365, tint(col, 1.15))
                self.rect(xx, y + 0.147, zz - 0.195, 0.35, 0.027, tint(col, 1.42))
        self.rect(x, y + 0.134, 2.133, 0.872, 0.925, tint(col, 0.52))
        self.rect(x, y + 0.146, 2.133, 0.768, 0.836, natural, GLASS)
        self.rect(x, y + 0.157, 2.29, 0.79, 0.055, col)
        for s in signs:
            self.rect(x + s * 0.13, y + 0.157, 2.136, 0.045, 0.84, col)
        self.box(x, y + 0.15, 1.628, 0.62, 0.073, 0.046, tint(col, 1.24), skip="b")
        self.box(x - 0.465, y + 0.155, 1.44, 0.079, 0.046, 0.295, ink, skip="b")
        self.box(x - 0.465, y + 0.207, 1.46, 0.085, 0.078, 0.09, honey, skip="b")
        lx, lz, ly = light
        ly = -ly - 0.048
        self.box(lx, (ly + y) / 2, lz + 0.07, 0.068, ly - y, 0.065, ink)
        self.box(lx, ly, lz, 0.156, 0.145, 0.271, white, LAMP)
        for zz, w in ((lz - 0.154, 0.19), (lz + 0.15, 0.225), (lz + 0.209, 0.115)):
            self.box(lx, ly, zz, w, w, 0.05, ink)
        for s in signs:
            self.box(lx + s * 0.08, ly + 0.073, lz, 0.024, 0.024, 0.27, ink, skip="ud")

    def wall(self, w, y, low, high, brick=False):
        if brick:
            cols = ceil(w / 3.25)
            rows = ceil((high - low) / 3.25)
            for i in range(cols):
                for j in range(rows):
                    h = (high - low) / rows
                    self.rect(
                        w * ((i + 0.5) / cols - 0.5),
                        y,
                        low + (j + 0.5) * h,
                        w / cols,
                        h,
                        "ffe8db",
                        BRICK,
                        0.78 if not j else 0.96,
                    )
        elif self.far:
            # Godot picks a tier by the centre of the instance group. A house
            # at its edge can pass close to the camera in the distant tier.
            count = round((high - low) / 0.23)
            h = (high - low) / count
            for i in range(count):
                self.rect(0, y, low + (i + 0.5) * h, w, h, "fafafa", SIDING, 0.84)
            for s in signs:
                self.rect(s * (w / 2 - 0.062), y + 0.023, (low + high) / 2, 0.124, high - low, white)
        else:
            count = round((high - low) / 0.192)
            for i in range(count):
                h = (high - low) / count
                self.rect(0, y, low + (i + 0.5) * h, w, h, tint(white, 1 - 0.022 * (i % 3)), SIDING, 0.84)
        if not self.far:
            self.box(0, y + 0.018, low + 0.049, w + 0.06, 0.08, 0.098, stone if brick else linen, skip="bd")
            for s in signs:
                if not brick:
                    self.box(
                        s * (w / 2 - 0.046),
                        y + 0.03,
                        (low + high) / 2,
                        0.135,
                        0.082,
                        high - low,
                        white,
                        skip="bud",
                    )

    def shell(self, w, d, h, base=0.45, brick=False):
        for i in range(4):
            with self.at(angle=i * pi / 2):
                span, depth = (d, w) if i % 2 else (w, d)
                self.wall(span, depth / 2, 0, base, True)
                self.wall(span, depth / 2, base, h, brick)

    def rake(self, x, y, eave, top, side):
        # Two step bargeboard with a painted drip edge.
        a = (side * x, eave - 0.13)
        b = (0, top - 0.13)
        self.bar(a, b, y, 0.193, white, 0.12)
        if not self.far:
            self.bar((a[0], eave - 0.054), (0, top - 0.054), y + 0.012, 0.066, self.trim)
            self.bar((side * (x - 0.16), eave - 0.176), (0, top - 0.234), y + 0.013, 0.043, linen)

    def gable(self, w, front, rear, eave, top, span, style="", back=True):
        # The gable fills the actual rake up to the shingle, including the overhang.
        for s in signs:
            pts = [(0, rear, top), (s * span, rear, eave), (s * span, front, eave), (0, front, top)]
            self.face(pts if s > 0 else pts[::-1], slate, shade=[0.87, 1, 1, 0.87])
            self.box(
                s * (span - 0.063),
                0.5 * (front + rear),
                eave - 0.103,
                0.126,
                front - rear,
                0.21,
                white,
                skip="u",
            )
            if not self.far:
                self.box(
                    s * (span - 0.042),
                    0.5 * (front + rear),
                    eave - 0.017,
                    0.084,
                    front - rear,
                    0.069,
                    self.trim,
                    skip="fb",
                )
                for j in range(1, 9):
                    a = j / 9
                    x = s * span * a
                    h = top - (top - eave) * a + 0.006
                    self.face(
                        [
                            (x - 0.019, rear, h),
                            (x + 0.019, rear, h),
                            (x + 0.019, front, h),
                            (x - 0.019, front, h),
                        ],
                        lead,
                    )
        # A continuous painted soffit ties the gable panel to the wall plate.
        self.face(
            [
                (-span, front, eave - 0.118),
                (span, front, eave - 0.118),
                (span, rear, eave - 0.118),
                (-span, rear, eave - 0.118),
            ],
            "c9d4d5",
        )
        if not self.far and back:
            for s in signs:
                for j in range(ceil((front - rear - 0.58) / 0.74)):
                    self.box(
                        s * (span - 0.289),
                        rear + 0.382 + 0.732 * j,
                        eave - 0.199,
                        0.48,
                        0.096,
                        0.113,
                        linen,
                        skip="ulr",
                    )
        for sign in signs if back else (1,):
            with self.at(angle=pi if sign < 0 else 0):
                depth = front if sign > 0 else -rear
                y = depth - min(0.32, (front - rear) / 4)
                for s in signs:
                    self.rake(span - 0.088, depth - 0.015, eave + 0.018, top, s)
                self.face(
                    [(-span, y, eave - 0.13), (0, y, top - 0.047), (span, y, eave - 0.13)],
                    "f9f4e6",
                    SIDING,
                    shade=(0.93, 0.74, 0.93),
                )
                self.box(0, y - 0.04, eave - 0.09, w + 0.05, 0.12, 0.193, white, skip="b")
                self.rect(0, y + 0.037, eave - 0.141, w + 0.06, 0.061, self.trim)
                if sign < 0 or not style:
                    if w >= 5 and top - eave > 1 and not self.far:
                        # Small louvered attic vents on the quieter end elevations.
                        z = eave + (top - eave) * 0.385
                        self.box(0, y + 0.073, z, 0.923, 0.133, 0.75, white, skip="b")
                        self.rect(0, y + 0.155, z, 0.749, 0.588, self.trim)
                        for j in range(5):
                            self.rect(0, y + 0.17, z + (j - 2) * 0.107, 0.749, 0.054, linen)
                    continue
                rise = top - eave
                if style == "timber":
                    for j in range(-2, 3):
                        x = j * w * 0.15
                        height = rise * (1 - abs(x) / span) - 0.15
                        self.box(x, y + 0.043, eave + height / 2, 0.14, 0.09, height, self.trim, skip="bud")
                    for s in signs:
                        self.bar(
                            (s * w * 0.3, eave + 0.02),
                            (s * w * 0.15, eave + rise * 0.53),
                            y + 0.1,
                            0.14,
                            self.trim,
                            0.082,
                        )
                    self.rect(0, y + 0.058, eave, w, 0.18, self.trim)
                elif style == "shingle":
                    if not self.far:
                        for row in range(1, round(rise / 0.216) - 1):
                            z = eave + 0.21 * row
                            count = int((1 - (z - eave + 0.21) / rise) * span / 0.15)
                            for j in range(count):
                                x = (j - (count - 1) * 0.5) * 0.30
                                pts = [
                                    (x + dx, y + 0.009, z + dz)
                                    for dx, dz in [
                                        (-0.149, 0.2),
                                        (0.149, 0.2),
                                        (0.149, 0.045),
                                        (0.085, -0.018),
                                        (-0.085, -0.018),
                                        (-0.149, 0.045),
                                    ]
                                ]
                                self.face(pts, tint(self.trim, 1.28 + 0.16 * ((j + row) % 3)))
                    self.window(0, y, eave + 0.76, 0.72, 1.01)
                elif style == "fan":
                    self.fan(0, y + 0.049, eave + 0.083, min(0.65, 0.6 * rise))
                    if not self.far:
                        for s in signs:
                            self.bar(
                                (s * 0.7, eave + 0.055),
                                (s * (span - 0.9), eave + 0.06),
                                y + 0.057,
                                0.083,
                                white,
                            )
                else:
                    for j in (-1, 0, 1):
                        self.window(j * 0.778, y, eave + 0.874, 0.505, 0.652, detail=False)
                    for s in signs:
                        self.bar(
                            (s * 1.192, eave + 0.015),
                            (s * span * 0.574, eave + rise * 0.41),
                            y + 0.081,
                            0.11,
                            self.trim,
                            0.08,
                        )
                    self.box(0, y + 0.074, top - 0.428, 0.14, 0.121, 0.685, self.trim, skip="bud")

    def hip(self, w, eave, top, span, depth):
        r = w * 0.25
        for i in range(4):
            with self.at(angle=i * pi / 2):
                side = i % 2
                a, b = (depth, span) if side else (span, depth)
                roof = [(-a, b, eave), (a, b, eave)]
                roof += [(0, r, top)] if side else [(r, 0, top), (-r, 0, top)]
                self.face(roof[::-1], slate, shade=[0.8] * (len(roof) - 2) + [1, 1])
                self.box(0, b - 0.329, eave - 0.145, a * 2 - 0.035, 0.646, 0.235, linen, skip="bu")
                self.box(0, b - 0.07, eave - 0.045, a * 2, 0.139, 0.10, self.trim, skip="bu")
                if self.far:
                    continue
                for j in range(1, 9):
                    t = j / 9
                    x = a * (1 - t) + (0 if side else r * t)
                    y = b * (1 - t) + (r * t if side else 0)
                    z = eave + t * (top - eave) + 0.009
                    self.face(
                        [(-x, y + 0.031, z), (-x, y - 0.031, z), (x, y - 0.031, z), (x, y + 0.031, z)], lead
                    )
                for j in range(round(a * 2 / 0.69)):
                    self.box(-a + 0.42 + j * 0.69, b - 0.355, eave - 0.282, 0.106, 0.55, 0.09, white, skip="ub")
        self.box(0, 0, top - 0.03, r * 2, 0.19, 0.06, slate, skip="d")

    def stack(self, x, y, base, top, w=0.86):
        self.box(x, y, (base + top - 0.23) / 2, w, w, top - 0.23 - base, natural, BRICK, "ud")
        self.box(x, y, top - 0.198, w + 0.18, w + 0.18, 0.143, stone)
        self.box(x, y, top - 0.067, w * 0.7, w * 0.7, 0.134, mahogany)
        if not self.far:
            self.box(x, y, top - 0.37, w + 0.087, w + 0.087, 0.079, mahogany)
            self.box(x, y, top - 0.123, w + 0.075, w + 0.075, 0.04, linen)
            self.rect(x, y + w / 2 + 0.005, top - 0.7, w * 0.72, 0.062, cedar)

    def verandah_roof(self, cx, y, w, height=3.6, low=3.12):
        a, b = cx - w / 2 - 0.3, cx + w / 2 + 0.3
        f = y + 2.5
        self.face([(a, y, height), (b, y, height), (b, f, low), (a, f, low)], slate)
        self.face(
            [(a, f, low - 0.16), (b, f, low - 0.16), (b, y, height - 0.16), (a, y, height - 0.16)], "bbd7dc"
        )
        for x in (a, b):
            self.face([(x, y, height), (x, f, low), (x, f, low - 0.17), (x, y, height - 0.17)], white)
        self.box(cx, f - 0.055, low - 0.079, b - a, 0.11, 0.175, white, skip="bu")
        self.rect(cx, f + 0.007, low - 0.03, b - a, 0.07, self.trim)
        if not self.far:
            for i in range(1, round(w / 0.43)):
                x = a + (b - a) * i / round(w / 0.43)
                self.face(
                    [
                        (x - 0.014, y, height + 0.009),
                        (x + 0.014, y, height + 0.009),
                        (x + 0.014, f, low + 0.009),
                        (x - 0.014, f, low + 0.009),
                    ],
                    lead,
                )

    def rail(self, a, b, y):
        if b - a < 0.12:
            return
        cx = (a + b) / 2
        if self.far:
            self.rect(cx, y, 1.343, b - a, 0.115)
            self.rect(cx, y + 0.005, 1.402, b - a, 0.059, self.trim)
            self.rect(cx, y + 0.005, 0.592, b - a, 0.085, linen)
            for j in range(1, ceil((b - a) / 0.23)):
                self.rect(a + (b - a) * j / ceil((b - a) / 0.23), y, 0.955, 0.066, 0.8, linen)
            return
        self.box(cx, y, 0.612, b - a, 0.09, 0.086, linen, skip="lr")
        self.box(cx, y, 1.329, b - a, 0.124, 0.1, white, skip="lr")
        self.box(cx, y, 1.40, b - a, 0.149, 0.055, self.trim, skip="lr")
        n = ceil((b - a) / 0.182)
        for j in range(1, n):
            x = a + (b - a) * j / n
            self.box(x, y, 0.962, 0.055, 0.055, 0.65, white, skip="ud")
            if self.kind in FANCY:
                self.face(
                    [
                        (x - 0.026, y + 0.031, 0.877),
                        (x - 0.066, y + 0.031, 1.04),
                        (x, y + 0.031, 1.19),
                        (x + 0.066, y + 0.031, 1.04),
                        (x + 0.026, y + 0.031, 0.877),
                    ],
                    white,
                )

    def post(self, x, y, fancy):
        pier = self.kind in ("craftsman", "foursquare")
        if self.far:
            if self.kind not in MODERN:
                for s in signs:
                    self.bar((x, 2.44), (x + s * 0.5, 2.968), y + 0.046, 0.114, self.trim)
            self.box(x, y, 2.865, 0.37, 0.375, 0.156, white, skip="ud")
            self.rect(x, y + 0.124, 2.754, 0.263, 0.079, self.trim)
            if pier:
                self.box(x, y, 0.91, 0.54, 0.54, 0.92, natural, BRICK, "d")
                self.box(x, y, 1.364, 0.588, 0.588, 0.123, stone, skip="d")
                for i in range(4):
                    with self.at(x, y, i * pi / 2):
                        self.face(
                            [
                                (-0.194, 0.194, 1.392),
                                (-0.125, 0.125, 2.81),
                                (0.125, 0.125, 2.81),
                                (0.194, 0.194, 1.392),
                            ]
                        )
            else:
                self.box(x, y, 1.71, 0.199, 0.199, 2.52, white, skip="ud")
                self.box(x, y, 0.574, 0.309, 0.309, 0.248, linen, skip="d")
                self.rect(x, y + 0.118, 0.742, 0.338, 0.081, self.trim)
            return
        if pier:
            self.box(x, y, 0.889, 0.54, 0.54, 0.877, natural, BRICK, "ud")
            self.box(x, y, 1.336, 0.596, 0.596, 0.127, stone)
            self.box(x, y, 1.435, 0.451, 0.451, 0.075, self.trim)
            for i in range(4):
                with self.at(x, y, i * pi / 2):
                    self.face(
                        [
                            (-0.194, 0.194, 1.47),
                            (-0.125, 0.125, 2.83),
                            (0.125, 0.125, 2.83),
                            (0.194, 0.194, 1.47),
                        ],
                        white,
                        shade=[0.89, 1, 1, 0.89],
                    )
        else:
            self.box(x, y, 0.578, 0.319, 0.319, 0.256, linen, skip="d")
            self.box(x, y, 0.753, 0.344, 0.344, 0.093, self.trim)
            if fancy:
                self.lathe(
                    x,
                    y,
                    [
                        (0.79, 0.123),
                        (1.33, 0.109),
                        (1.43, 0.145),
                        (1.53, 0.144),
                        (1.62, 0.096),
                        (2.47, 0.083),
                        (2.62, 0.133),
                        (2.87, 0.12),
                    ],
                    white,
                )
                self.lathe(x, y, [(1.415, 0.153), (1.50, 0.153)], self.trim)
            else:
                self.box(x, y, 1.82, 0.195, 0.195, 2.07, white, skip="ud")
        for z, w, h, c in [
            (2.793, 0.295, 0.07, self.trim),
            (2.86, 0.346, 0.084, linen),
            (2.931, 0.422, 0.079, white),
        ]:
            self.box(x, y, z, w, w, h, c)
        if self.kind not in MODERN:
            for s in signs:
                a, b = (x + s * 0.07, 2.44), (x + s * 0.56, 2.968)
                if fancy:
                    pts = [
                        (x + s * (0.572 - 0.496 * cos(i * pi / 12)), 2.425 + 0.531 * sin(i * pi / 12))
                        for i in range(7)
                    ]
                    for a, b in itertools.pairwise(pts):
                        self.bar(a, b, y + 0.054, 0.073, white, 0.116)
                    self.bar((x + s * 0.1, 2.49), (x + s * 0.51, 2.95), y + 0.049, 0.051, self.trim, 0.1)
                else:
                    self.bar(a, b, y + 0.046, 0.104, self.trim, 0.093)

    def basket(self, x, y, z):
        # Draping fern with geraniums, tucked behind the fascia clear of the swing.
        for s in signs:
            self.bar((x, z + 0.63), (x + s * 0.195, z), y, 0.021, ink)
        if self.far:
            self.lathe(x, y, [(z - 0.181, 0.08), (z, 0.24)], cedar, 6)
            self.lathe(x, y, [(z, 0.215), (z + 0.096, 0.335), (z + 0.18, 0.064)], "628835", 6)
            for j in (-1, 0, 1):
                self.rect(x + j * 0.149, y + 0.294, z + 0.15, 0.138, 0.107, "ff9969")
            return
        self.lathe(x, y, [(z - 0.188, 0.064), (z - 0.087, 0.19), (z, 0.23)], "ad592e")
        self.lathe(x, y, [(z - 0.043, 0.241), (z + 0.016, 0.237)], "e3985b")
        self.lathe(
            x, y, [(z - 0.024, 0.216), (z + 0.078, 0.285), (z + 0.148, 0.205), (z + 0.18, 0.023)], "527437"
        )
        for i in range(13):
            with self.at(x, y, 2.4 * i):
                h = z + 0.11 + 0.038 * (i % 3)
                self.face(
                    [(-0.088, 0.04, z), (-0.091, 0.235, h), (0.091, 0.235, h), (0.088, 0.04, z)], "9eb447"
                )
                self.face([(-0.091, 0.235, h), (0, 0.35, z - 0.06 * (i % 4)), (0.091, 0.235, h)], "598437")
                if i % 3:
                    self.lathe(
                        0,
                        0.169,
                        [(h - 0.016, 0.021), (h + 0.019, 0.071), (h + 0.08, 0.057), (h + 0.101, 0.017)],
                        "fb6769" if i % 3 == 1 else "ffb554",
                        6,
                    )
                    self.lathe(0, 0.17, [(h + 0.075, 0.032), (h + 0.109, 0.018)], "ffe675", 5)

    def porch(self, cx, w, y, entries, covered=True, side=False):
        a, b = cx - w / 2, cx + w / 2
        f = y + 2.2
        self.box(cx, y + 1.1, 0.196, w, 2.2, 0.392, natural, BRICK, "duf")
        count = ceil(w / 3.34)
        for j in range(count):
            self.rect(a + w * (j + 0.5) / count, f, 0.196, w / count, 0.392, natural, BRICK, 0.72)
        self.box(cx, y + 1.1, 0.418, w, 2.2, 0.064, stone, skip="bdu" if not self.far else "bd")
        if not self.far:
            for j in range(ceil(w / 0.157)):
                ww = w / ceil(w / 0.157)
                x = a + (j + 0.5) * ww
                self.face(
                    [
                        (x - ww * 0.5, y, 0.45),
                        (x + ww * 0.5, y, 0.45),
                        (x + ww * 0.5, f, 0.45),
                        (x - ww * 0.5, f, 0.45),
                    ],
                    tint("dc9f6d", 1 - 0.04 * (j % 3)),
                )
        for e in entries:
            for j in range(3):
                z = 0.45 - j * 0.15
                self.box(e, f + j * 0.4 + 0.2, (z - 0.052) / 2, 1.751, 0.392, z - 0.052, natural, BRICK, "bud")
                self.box(e, f + j * 0.4 + 0.2, z - 0.026, 1.8, 0.4, 0.052, linen, skip="bd")
        fancy = self.kind in FANCY
        if covered:
            if self.kind in ("craftsman", "shotgun"):
                self.gable(w, f + 0.46, y - 0.12, 3.15, 4.09, w / 2 + 0.48, "fan", False)
            else:
                self.verandah_roof(cx, y, w, 3.55 if self.kind in ("ranch", "victorian") else 3.6)
            self.box(cx, f - 0.153, 3.025, w + 0.182, 0.211, 0.15, linen)
            if not self.far and self.kind not in ("craftsman", "shotgun"):
                self.box(cx, f + 0.034, 3.018, w + 0.332, 0.368, 0.105, white, skip="bu")
                for j in range(ceil(w / 0.482)):
                    self.box(a + 0.166 + j * 0.482, f + 0.134, 2.954, 0.122, 0.298, 0.083, linen, skip="u")
            self.rect(cx, f - 0.042, 2.962, w + 0.19, 0.055, self.trim)
        posts = [a + 0.303, b - 0.303]
        for e in entries:
            for s in signs:
                xx = e + s * (1.402 if self.kind == "craftsman" else 1.18)
                if a + 0.86 < xx < b - 0.86:
                    posts.append(xx)
        if self.kind == "queen_anne":
            posts.append(-4.46)
        if self.kind == "mill_duplex":
            posts.append(0)
        posts.sort()
        for x in posts:
            if covered:
                self.post(x, f - 0.153, fancy)
            else:
                self.box(x, f - 0.153, 0.945, 0.17, 0.17, 0.99)
                self.box(x, f - 0.153, 1.463, 0.236, 0.236, 0.074, self.trim)
        if not side and self.kind not in MODERN:
            # Return the railing toward the house on stoops and open porch ends.
            for s in signs:
                if self.kind == "queen_anne":
                    continue
                with self.at((a + 0.303 if s < 0 else b - 0.303), y, -s * pi / 2):
                    self.box(-s * 0.13, 0, 0.941, 0.138, 0.154, 0.979, white, skip="d")
                    self.rail(-2.001 if s > 0 else 0.143, -0.143 if s > 0 else 2.001, 0)
        for j, (l, r) in enumerate(itertools.pairwise(posts)):
            if any(l < e < r for e in entries):
                continue
            self.rail(l, r, f - 0.153)
            if (
                covered
                and not side
                and r - l > 1.66
                and self.kind not in MODERN
                and (fancy or j == 0 or self.kind in ("craftsman", "mill_duplex"))
            ):
                self.basket((l + r) / 2, f - 0.07, 2.34)

    def dormer(self, x, y, w, base, eave, top):
        # Carry the cheeks down through the roof plane and back into the ridge.
        with self.at(x, y):
            self.box(0, -1.33, (base + eave) / 2, w, 2.66, eave - base, natural, SIDING, "ud")
            self.gable(w, 0.267, -2.64, eave, top, w / 2 + 0.217, back=False)
            n = 2 if w > 2 else 1
            for i in range(n):
                self.window((i - 0.5 * (n - 1)) * 1.035, 0, eave - 0.722, 0.83, 1.02, detail=False)

    def turret(self):
        # The wrap terminates behind the turret. Only exposed facets need windows.
        x, y = 4.3, 5.3
        r = 1.85
        for i in range(8):
            with self.at(x, y, -(i + 0.5) * pi / 4):
                width = 2 * r * sin(pi / 8)
                depth = r * cos(pi / 8)
                self.rect(0, depth, 4.17, width, 8.34, natural, SIDING, 0.82)
                if i in (0, 1, 2, 3, 7):
                    for z, h in [(2.12, 1.77), (5.52, 1.91), (7.53, 0.74)]:
                        self.window(0, depth, z, 0.774, h, detail=False)
                self.box(width * 0.5 - 0.03, depth, 4.242, 0.104, 0.11, 7.688, white, skip="ud")
                for z, c, w in [
                    (0.387, stone, 0.19),
                    (3.603, white, 0.18),
                    (4.02, self.trim, 0.093),
                    (6.88, white, 0.176),
                    (8.16, self.trim, 0.16),
                    (8.309, white, 0.151),
                ]:
                    if self.far:
                        self.rect(0, depth + 0.103, z, width + 0.129, w, c)
                    else:
                        self.box(0, depth, z, width + 0.129, 0.206, w, c, skip="lrb")
                a, b = (2.13 * sin(pi / 8), 2.13 * cos(pi / 8))
                self.face([(-a, b, 8.388), (0, 0, 11.634), (a, b, 8.388)], slate if i % 2 else "495263")
                self.face([(-a, b, 8.388), (a, b, 8.388), (0, 0, 8.388)], linen)
                if not self.far:
                    self.face(
                        [(-a + 0.015, b, 8.388), (0.006, 0.005, 11.634), (-a + 0.065, b + 0.01, 8.388)], lead
                    )
        self.lathe(
            x, y, [(11.402, 0.14), (11.685, 0.074), (11.788, 0.137), (11.907, 0.095), (12.12, 0.018)], honey
        )

    def queen(self):
        self.turret()
        with self.at(-2.3):
            self.gable(3.9, 6.965, 3.88, 7.39, 10.1, 2.35, "shingle", False)
        self.box(-6.05, 2, 0.212, 2.1, 8, 0.424, natural, BRICK, "ud")
        self.box(-6.05, 2, 0.435, 2.1, 8, 0.03, cedar, skip="d")
        with self.at(-5, 2, pi / 2):
            self.verandah_roof(0, -0.107, 7.4)
            self.box(0, 2.03, 3.008, 8, 0.2, 0.154, linen)
            for x in (-3.67, -1.17, 1.33, 3.83):
                self.post(x, 1.946, True)
            self.rail(-3.67, 3.83, 1.946)

    def bay(self):
        with self.at(2.9, 6):
            self.box(0, 0.51, 4.937, 2.35, 1.078, 2.607, natural, SIDING)
            self.window(0, 1.05, 4.983, 1.39, 1.73)
            for s in signs:
                with self.at(s * 1.175, 0.526, -s * pi / 2):
                    self.window(0, 0, 4.983, 0.519, 1.73, detail=False)
                    self.box(-0.438, 0.011, 4.959, 0.125, 0.125, 2.437, white, skip="ud")
            for z, c in ((3.701, white), (3.884, self.trim), (6.165, white)):
                self.box(0, 0.55, z, 2.547, 1.228, 0.13, c)
            self.gable(2.57, 1.58, -0.69, 6.294, 8.58, 1.71, "shingle", False)

    def facades(self):
        k = self.kind
        w, d = self.width, self.depth
        f = d / 2
        # Front bay centres are laid out around entrances, lanterns and projections.
        bays = {
            "craftsman": [(-2.395, 1.755), (2.395, 1.755)],
            "shotgun": [(1.175, 1.052)],
            "mill_cottage": [(-2.36, 1.33), (2.36, 1.33)],
            "mill_duplex": [(-4.81, 1.026), (-1.071, 1.01), (0.97, 1.01), (4.87, 0.97)],
            "cape_cod": [(-3.01, 1.454), (3.01, 1.454)],
            "tudor_cottage": [(-3.43, 1.278), (-1.72, 1.06), (1.971, 1.095), (3.65, 1.125)],
            "colonial": [(x, 1.075) for x in (-4.63, -2.31, 2.31, 4.63)],
            "foursquare": [(x, 1.345) for x in (-3.63, -1.866, 1.912, 3.684)],
            "queen_anne": [(-3.594, 1.26), (-1.767, 1.069), (1.843, 0.934)],
            "victorian": [(-3.301, 1.473), (2.911, 1.29)],
            "ranch": [(-6.521, 1.61), (-0.2, 2.656), (3.237, 1.89), (6.337, 1.84)],
            "split_level": [(-6.3, 1.487), (-3.237, 3.042)],
            "brick_ranch_stone": [(-2.66, 1.349), (3.263, 2.812), (7.544, 2.819)],
            "contemporary_1970s": [(-6.11, 2.4), (1.15, 3.1), (5.4, 3.1)],
        }
        shutters = k in ("mill_cottage", "shotgun", "cape_cod", "victorian", "colonial")
        tall = k in ("colonial", "queen_anne", "victorian", "foursquare")
        for x, width in bays[k]:
            self.window(x, f, 2.02, width, 2.3 if k == "contemporary_1970s" else 1.591, shutters)
        if tall:
            xs = {
                "queen_anne": [-3.421, -1.234, 1.119],
                "victorian": [-3.299, -0.492],
                "colonial": [-4.63, -2.31, 0, 2.31, 4.63],
                "foursquare": [-3.54, -1.207, 1.207, 3.54],
            }
            for x in xs[k]:
                self.window(x, f, 5.422, 1.153, 1.751, shutters)
        if k == "split_level":
            for x in (2.461, 5.97):
                self.window(x, f, 3.37, 1.94, 1.624)
                self.window(x, f, 0.969, 1.957, 0.723, detail=False)
        if k == "mill_duplex":
            self.box(0, f + 0.064, 1.96, 0.169, 0.133, 3.02, white)
        for i in range(1, 4):
            side = i != 2
            span = d if side else w
            depth = w / 2 if side else f
            if k == "brick_ranch_stone" and i == 1:
                depth = 4
            with self.at(angle=i * pi / 2):
                count = max(2, round(span / 3.64))
                for j in range(count):
                    x = span * ((j + 0.5) / count - 0.5)
                    if k == "brick_ranch_stone" and not side and x > 3:
                        continue
                    if k == "queen_anne" and i == 3 and x < -2.27:
                        continue
                    if k == "colonial" and i == 3 and abs(x) < 1:
                        self.rect(x, depth + 0.04, 1.58, 1.221, 2.26, self.trim)
                        self.rect(x, depth + 0.076, 2.13, 0.797, 0.798, white, GLASS)
                    elif k == "split_level" and ((side and i == 3) or (not side and x < 0)):
                        self.window(x, depth, 3.39, 1.398, 1.57, detail=False)
                        self.window(x, depth, 1, 1.372, 0.66, detail=False)
                    else:
                        self.window(x, depth, 2.02, 1.11 if k not in MODERN else 1.881, 1.525, detail=False)
                    if tall:
                        self.window(x, depth, 5.469, 1.11, 1.63, detail=False)
                    if k == "contemporary_1970s" and not side:
                        self.window(x, depth, 4.16, 2.31, 0.812, detail=False)

    def fieldstone(self, x, y, z, w, h):
        self.box(x, y + 0.048, z, w, 0.09, h, "867360", skip="b")
        if self.far:
            return
        rows = ceil(h / 0.22)
        for j in range(rows):
            a = x - w / 2
            n = 0
            while a < x + w / 2 - 0.03:
                length = min(0.285 + ((j * 5 + n * 3) % 7) * 0.081, x + w / 2 - a)
                self.rect(
                    a + length / 2,
                    y + 0.1,
                    z + h * ((j + 0.5) / rows - 0.5),
                    length - 0.015,
                    h / rows - 0.015,
                    ("d6ba96", "bc987d", "e6c7a5", "bdb098", "ceb99b")[(j * 7 + n) % 5],
                )
                a += length
                n += 1

    def carport(self):
        self.box(-7, 0, 0.045, 6, 10, 0.09, stone, skip="d")
        for x in (-9.6, -4.3):
            for y in signs:
                self.box(x, 4.4 * y, 1.598, 0.16, 0.16, 3.196, self.trim, skip="ud")
                self.box(x, 4.4 * y, 0.25, 0.266, 0.266, 0.5, linen)
        self.face([(-10.25, -5.3, 3.35), (-3.75, -5.3, 3.55), (-3.75, 5.3, 3.55), (-10.25, 5.3, 3.35)], slate)
        self.box(-7, 0, 3.217, 6.5, 10.6, 0.17, linen)
        for s in signs:
            with self.at(angle=0 if s > 0 else pi):
                self.bar((-10.24 * s, 3.25), (-3.75 * s, 3.45), 5.3, 0.243, self.trim)
                for i in range(6):
                    self.bar(
                        (-9.638 * s, 2.217 + i * 0.133),
                        (-9.155 * s, 2.615 + i * 0.133),
                        4.45,
                        0.06,
                        self.trim,
                        0.08,
                    )
        self.fieldstone(0, 5, 1.684, 3.107, 3.368)
        self.fieldstone(6.7, 5, 0.526, 6.5, 1.052)

    def contemporary(self):
        for i in range(4):
            with self.at(angle=i * pi / 2):
                span, depth = (12, 8) if i % 2 else (16, 6)
                self.wall(span, depth, 0, 0.447, True)
                count = round(span / 0.316) if not self.far else 1
                for j in range(count):
                    x, u = span * (j / count - 0.5), span * ((j + 1) / count - 0.5)

                    def level(p, i=i, depth=depth):
                        return 4.6 - 0.11667 * (p * sin(i * pi / 2) + depth * cos(i * pi / 2))

                    self.face(
                        [(x, depth, 0.45), (x, depth, level(x)), (u, depth, level(u)), (u, depth, 0.45)],
                        "fdfbf6",
                        SIDING,
                        shade=[0.68, 0.8, 1, 0.88],
                    )
        self.face([(-8.6, -6.685, 5.49), (8.6, -6.685, 5.49), (8.6, 6.685, 3.95), (-8.6, 6.685, 3.95)], slate)
        self.face([(-8.6, 6.685, 3.74), (8.6, 6.685, 3.74), (8.6, -6.685, 5.28), (-8.6, -6.685, 5.28)], cedar)
        for s in signs:
            self.box(0, s * 6.594, 3.843 if s > 0 else 5.381, 17.2, 0.182, 0.25, self.trim)
            with self.at(s * 8.6, 0, -s * pi / 2):
                self.bar((-s * 6.612, 3.846), (s * 6.612, 5.383), 0, 0.235, self.trim)
        self.stack(5, -2, 3.12, self.hi[1])

    def flower_box(self, x, y, z, length):
        # Bracketed sill and a trough of impatiens.
        if self.far:
            self.box(x, y + 0.147, z, length, 0.292, 0.22, self.trim, skip="bd")
            self.box(x, y + 0.167, z + 0.166, length, 0.279, 0.149, "63883e", skip="bd")
            for i in range(round(length / 0.24)):
                self.rect(
                    x - length / 2 + 0.12 + i * 0.24,
                    y + 0.318,
                    z + 0.242,
                    0.151,
                    0.116,
                    ("ff8351", "ffdf74")[i % 2],
                )
            return
        self.box(x, y + 0.147, z, length, 0.292, 0.223, self.trim, skip="b")
        self.box(x, y + 0.149, z + 0.116, length + 0.076, 0.316, 0.062, linen)
        for s in signs:
            self.box(x + s * length * 0.323, y + 0.094, z - 0.175, 0.106, 0.193, 0.179, self.trim, skip="bu")
        n = round(length / 0.198)
        for i in range(n):
            with self.at(x + length * ((i + 0.5) / n - 0.5), y + 0.183, 2.399 * i):
                h = z + 0.223 + (i * 3 % 5) * 0.018
                self.lathe(
                    0,
                    0,
                    [(z + 0.124, 0.08), (z + 0.197, 0.164), (h + 0.062, 0.031)],
                    "729443" if i % 2 else "486539",
                    6,
                )
                self.lathe(
                    0.053,
                    0.085,
                    [(h, 0.029), (h + 0.072, 0.098), (h + 0.138, 0.022)],
                    ("fa7478", "ffcf78", "de4757")[i % 3],
                    6,
                )
                for s in signs:
                    self.face(
                        [
                            (0, 0, h),
                            (s * 0.1, 0.105, h + 0.053),
                            (s * 0.2, 0.206, h - 0.1),
                            (s * 0.156, 0.09, h - 0.072),
                        ],
                        "8cab48",
                    )

    def finishes(self):
        k = self.kind
        w, d = self.width, self.depth
        # Planted sills clear of both the approach and the optional swing.
        if k == "cape_cod":
            for s in signs:
                self.flower_box(s * 3.01, d / 2, 1.016, 1.565)
        elif k == "tudor_cottage":
            self.flower_box(-3.43, d / 2, 1.018, 1.388)
        elif k == "ranch":
            self.flower_box(3.237, d / 2, 1.018, 1.892)
        elif k == "colonial":
            for s in signs:
                self.flower_box(s * 4.63, d / 2, 1.016, 1.149)
        elif k == "split_level":
            self.flower_box(-3.31, d / 2, 1.018, 2.569)
        if self.far:
            return
        # Where masonry turns into clapboard, use a sloped drip cap and belt course.
        if k in FANCY or k in ("colonial", "foursquare", "split_level"):
            span = w if k != "split_level" else 8
            with self.at(4 if k == "split_level" else 0):
                z = 1.75 if k == "split_level" else 3.674
                for i in range(4):
                    a, b = (d, span / 2) if i % 2 else (span, d / 2)
                    with self.at(angle=i * pi / 2):
                        self.box(0, b + 0.056, z, a + 0.212, 0.147, 0.126, white, skip="blr")
                        self.box(0, b + 0.077, z - 0.078, a + 0.206, 0.094, 0.054, self.trim, skip="blr")
        if k in ("colonial", "cape_cod"):
            high = 7.05 if k == "colonial" else 3.75
            for s in signs:
                self.box(0, s * (d / 2 + 0.186), high - 0.096, w + 0.353, 0.399, 0.165, white, skip="u")
                for j in range(round(w / 0.317)):
                    self.box(
                        -w / 2 + 0.165 + j * 0.317,
                        s * (d / 2 + 0.113),
                        high - 0.228,
                        0.128,
                        0.218,
                        0.152,
                        linen,
                        skip="u",
                    )
        if k in MODERN:
            # Deep mahogany and honey-coloured planted stops at the modern entrance.
            x = self.md["markers_godot_m"]["entrance"][0]
            for j in range(5):
                self.box(x - 1.273 + j * 0.094, d / 2 + 0.134, 1.89, 0.062, 0.148, 2.88, cedar, skip="b")
        if k == "contemporary_1970s":
            for j in range(16):
                self.box(j - 7.5, d / 2 + 0.268, 3.696, 0.128, 0.664, 0.197, cedar, skip="ub")
        # Architectural copper leaders at the back corners. The shoe meets grade.
        for s in signs:
            x = w / 2 if k != "brick_ranch_stone" or s > 0 else 4
            top = {
                "queen_anne": 7.45,
                "victorian": 7.25,
                "colonial": 7.05,
                "foursquare": 7.05,
                "contemporary_1970s": 5.29,
                "split_level": 3.83 if s < 0 else 5.13,
            }.get(k, 3.705)
            with self.at(s * x, -d / 2 + 0.213, -s * pi / 2):
                self.box(0, 0.115, top * 0.5, 0.097, 0.09, top - 0.291, linen, skip="ud")
                self.box(0, 0.211, top - 0.134, 0.115, 0.343, 0.112, self.trim, skip="b")
                self.box(0, 0.165, 0.139, 0.097, 0.218, 0.122, self.trim)
                for height in (0.67, top - 0.65):
                    self.box(0, 0.111, height, 0.13, 0.114, 0.06, self.trim, skip="b")

    def build(self):
        k = self.kind
        if self.bungalow:
            self.mchan()
            return
        w, d = self.width, self.depth
        f = d / 2
        top = self.hi[1]
        if k == "split_level":
            for s in signs:
                with self.at(s * 4):
                    h = 3.85 if s < 0 else 5.15
                    self.shell(8, d, h, 0.45 if s < 0 else 1.75, s < 0)
                    with self.at(angle=pi / 2):
                        self.gable(d, 4.555, -4.555, h + 0.12, h + 1.27, self.hi[2])
            self.stack(-4.8, -2.3, 3.4, top)
        elif k == "contemporary_1970s":
            self.contemporary()
        elif k == "brick_ranch_stone":
            with self.at(3):
                self.shell(14, d, 3.75, brick=True)
                self.hip(14, 3.87, 5.37, self.hi[0] - 3, self.hi[2])
            self.stack(8, -2, 3.25, top, 1.15)
            self.fieldstone(8, -1.425, 5.528, 1.15, 1.325)
            self.carport()
        else:
            h = {
                "craftsman": 4.05,
                "shotgun": 3.95,
                "ranch": 3.95,
                "victorian": 7.25,
                "queen_anne": 7.45,
                "foursquare": 7.05,
                "colonial": 7.05,
                "cape_cod": 3.75,
                "mill_cottage": 3.75,
                "mill_duplex": 3.75,
                "tudor_cottage": 3.95,
            }[k]
            self.shell(w, d, h, 3.434 if k == "colonial" else 0.45, k in ("ranch", "tudor_cottage"))
            if k in ("ranch", "mill_cottage", "mill_duplex", "foursquare"):
                self.hip(
                    w, h + 0.12, min(top, h + (0.12 + 2 if k == "foursquare" else 1.77)), self.hi[0], self.hi[2]
                )
            elif k in ("colonial", "cape_cod"):
                with self.at(angle=pi / 2):
                    self.gable(d, -self.lo[0], self.lo[0], h + 0.12, top, self.hi[2])
            else:
                style = {
                    "craftsman": "brace",
                    "shotgun": "fan",
                    "tudor_cottage": "timber",
                    "victorian": "shingle",
                }.get(k, "")
                self.gable(
                    w,
                    self.hi[2],
                    -self.hi[2],
                    h + 0.12,
                    h + 3.22 if k == "queen_anne" else (5.72 if k == "shotgun" else top),
                    5.55 if k == "queen_anne" else self.hi[0],
                    style,
                )
            if k == "tudor_cottage":
                self.stack(4, 1, 2.8, 7.7375)
                with self.at(-2.45):
                    self.gable(4.3, 5.475, 2.441, 3.83, 6.98, 2.587, "timber", False)
            elif k == "queen_anne":
                self.queen()
            elif k == "victorian":
                self.bay()
            elif k == "foursquare":
                self.dormer(0, 4.0, 2.9, 7.35, 8.92, top)
            elif k == "cape_cod":
                for s in signs:
                    self.dormer(s * 2.7, 3.8, 1.674, 4.039, 5.75, 6.6)
            elif k == "colonial":
                with self.at(6, 0, -pi / 2):
                    self.porch(0, 5, 0, [0], side=True)
                self.gable(3.6, 7.585, 5.09, 3.361, 4.2, 2.077, "fan", False)
            if k != "tudor_cottage":
                self.stack(
                    -w * 0.30,
                    -d * (0.25 if k in ("craftsman", "victorian", "shotgun", "ranch") else 0.23),
                    h - 0.45,
                    min(top, h + (2.748 if k in ("cape_cod", "colonial") else 1.9375)),
                )
        self.finishes()
        self.facades()
        entries = []
        for suffix in ("", "_2"):
            marks = self.md["markers_godot_m"]
            if "entrance" + suffix not in marks:
                break
            x = round(marks["entrance" + suffix][0], 4)
            entries.append(x)
            self.entry(x, f + (0.113 if k == "brick_ranch_stone" else 0), marks["light" + suffix], bool(suffix))
        wide = k in (
            "queen_anne",
            "victorian",
            "craftsman",
            "shotgun",
            "mill_cottage",
            "mill_duplex",
            "foursquare",
        )
        wporch = w if wide else (4.2 if k == "ranch" else 3.6)
        self.porch(
            -1.05 if k == "queen_anne" else (0 if wide else entries[0]),
            wporch + (2.1 if k == "queen_anne" else 0),
            f,
            entries,
            k not in ("cape_cod", "tudor_cottage"),
        )

    def mchan(self):
        """Retain the distinctive Seawright Lane shells, including their tiny atlas."""
        mesh, _ = bungalows.build_house(bungalows.GEOM[self.kind[-1]])
        f = self.front
        y = f + 2.15
        old = np.array(mesh.pos)
        for a, b, c in np.array(mesh.idx).reshape(-1, 3):
            p = old[[a, b, c]]
            # Replace the thin front door, white wall lamp and back door.
            u, h, v = p.mean(0)
            if abs(u) < 0.73 and -f - 0.16 <= v < -f and 0.45 < h < 2.83:
                continue
            if abs(u - 0.95) < 0.13 and -f - 0.195 < v < -f and abs(h - 2.55) < 0.2:
                continue
            off = len(self.vertices)
            for i in (a, b, c):
                x, z, d = mesh.pos[i]
                self.vertices.append((x, z, d, *mesh.uv[i], 255, 255, 255))
            self.indices.append((off, off + 1, off + 2))
        self.entry(0, f, self.md["markers_godot_m"]["light"])
        with self.at(angle=pi):
            self.rect(-self.width * 0.05, f + 0.12, 1.507, 1.051, 2.07, self.door)
            self.rect(-self.width * 0.05, f + 0.14, 1.926, 0.719, 0.862, white, GLASS)
        self.fan(0, f + 2.72, 3.53, 0.55)
        self.rect(0, f + 2.723, 3.37, 4.72, 0.12, self.trim)
        self.rect(0, f + 2.63, 3.452, self.width + 0.596, 0.072, self.trim)
        for i in range(2):
            self.box(0, f + 2.904 + i * 0.4, 0.292 - i * 0.15, 2.3 + i * 0.2, 0.092, 0.052, linen, skip="b")
        for s in signs:
            for x in (s * 1.85, s * (self.width / 2 - 0.4)):
                self.box(x, y, 1.529, 0.46, 0.46, 0.092, self.trim, skip="ud")
                self.box(x, y, 2.785, 0.386, 0.386, 0.08, self.trim, skip="ud")
                self.bar((x, 2.338), (x - s * 0.652, 2.991), y + 0.086, 0.115, self.trim, 0.13)
            x = s * self.width * (0.42 if s < 0 else 0.45) / 2
            self.box(x, f + 0.098, 5.254, 1.94 if s < 0 else 1.216, 0.19, 0.096, self.trim, skip="b")
        self.basket(-self.width * 0.36, y + 0.122, 2.333)
        if self.kind.endswith("_b"):
            self.fan(0, f - 0.49, 7.548, 0.47)
        else:
            self.box(0, f + 0.104, 6.27, 0.814, 0.139, 1.06, self.trim, skip="b")
            for j in range(7):
                self.box(0, f + 0.196, 5.924 + 0.112 * j, 0.663, 0.114, 0.053, linen, skip="b")


def arrays(m):
    # Accumulate per-face attributes, then weld exact duplicates (including UV seams).
    v = np.array(m.vertices)
    ids = np.asarray(m.indices)
    xyz = v[:, :3]
    uv = v[:, 3:5]
    col = v[:, 5:]
    a, b, c = xyz[ids].transpose(1, 0, 2)
    normal = np.cross(b - a, c - a)

    def unit(x):
        length = np.linalg.norm(x, axis=1)
        assert np.min(length) > 1e-10, (m.kind, "zero area", np.argmin(length))
        return x / length[:, None]

    n = np.empty_like(xyz)
    n[ids] = unit(normal)[:, None, :]
    tangents = unit(np.cross(n, np.eye(3)[np.argmin(np.abs(n), axis=1)]))
    # Use increasing world X (Y on side elevations) and downward V on vertical faces.
    vertical = np.abs(n[:, 1]) < 0.01
    tangents[vertical] = np.cross(n[vertical], [0, 1, 0])
    # Subtle cool ground bounce and darker soffits work with or without SSAO.
    shade = 1 - np.clip((0.77 - xyz[:, 1:2]) / 0.77, 0, 1) * np.array([0.35, 0.29, 0.17])
    shade *= 1 - np.clip(-n[:, 1:2], 0, 1) * np.array([0.17, 0.14, 0.09])
    colors = np.rint(255 * ((col + 14) / 269.0) ** 2.4 * shade)
    buf = np.c_[xyz, n, uv, tangents, colors].round(7)
    # First occurrence order is independent of the paint choice.
    _, ix, inv = np.unique(buf, axis=0, return_index=True, return_inverse=True)
    order = np.argsort(ix)
    buf = buf[ix[order]]
    ids = np.argsort(order)[inv.ravel()[ids]]
    assert len(buf) < 65536
    xyz = buf[:, :3]
    bounds = np.array([xyz.min(0), xyz.max(0)])
    assert np.allclose(bounds, [m.lo, m.hi], atol=0.000001, rtol=0), (m.kind, bounds, m.lo, m.hi)
    return {
        "POSITION": xyz,
        "NORMAL": buf[:, 3:6],
        "TEXCOORD_0": buf[:, 6:8],
        "TANGENT": np.c_[buf[:, 8:11], np.ones(len(buf))],
        "COLOR_0": np.c_[buf[:, 11:], np.full(len(buf), 255)],
    }, ids.ravel()


def export(path, m):
    from validate_assets import read_glb

    doc, old = read_glb(path)
    attrs, indices = arrays(m)
    # Repack only referenced accessors. Retain original collision bytes, all material
    # records, alias paths and attachment nodes, discarding obsolete LOD buffers.
    views = []
    access = []
    data = bytearray()

    def pack(a, blob):
        index = len(access)
        a["bufferView"] = len(views)
        access.append(a)
        views.append({"buffer": 0, "byteOffset": len(data), "byteLength": len(blob)})
        data.extend(blob)
        data.extend(bytes(-len(data) % 4))
        return index

    def copy(index):
        a = doc["accessors"][index].copy()
        view = doc["bufferViews"][a["bufferView"]]
        assert "byteStride" not in view
        start = view.get("byteOffset", 0)
        return pack(a, old[start : start + view["byteLength"]])

    def add(arr, dtype="<f4", **extra):
        a = arr.astype(dtype)
        kind = "SCALAR" if a.ndim == 1 else "VEC" + str(a.shape[1])
        return pack(
            dict(count=len(a), type=kind, componentType={"<u2": 5123, "u1": 5121, "<f4": 5126}[dtype], **extra),
            a.tobytes(),
        )

    for mesh in doc["meshes"]:
        (prim,) = mesh["primitives"]
        if mesh["name"].endswith("-colonly"):
            prim["attributes"] = {k: copy(v) for k, v in prim["attributes"].items()}
            prim["indices"] = copy(prim["indices"])
        else:
            assert mesh["name"] == m.md["name"]
            p = attrs["POSITION"].astype("<f4")
            prim["attributes"] = {
                "POSITION": add(p, min=p.min(0).tolist(), max=p.max(0).tolist()),
                "NORMAL": add(attrs["NORMAL"]),
                "TEXCOORD_0": add(attrs["TEXCOORD_0"]),
                "TANGENT": add(attrs["TANGENT"]),
                "COLOR_0": add(attrs["COLOR_0"], "u1", normalized=True),
            }
            prim["indices"] = add(indices, "<u2")
    doc.update(bufferViews=views, accessors=access, buffers=[{"byteLength": len(data)}])
    doc["asset"]["generator"] = "Sunday Rides / Greenville neighborhoods"
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    glb = (
        struct.pack("<4sIII4s", b"glTF", 2, len(js) + len(data) + 28, len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )
    if path.read_bytes() != glb:
        with NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
            tmp.write(glb)
        Path(tmp.name).chmod(0o644)
        Path(tmp.name).replace(path)
    print(path.stem, len(indices) // 3, len(p))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "directory",
        type=Path,
        nargs="?",
        default=Path(__file__).resolve().parents[1] / "game/assets/v2/buildings",
    )
    directory = parser.parse_args().directory
    for md in json.loads((directory / "house_catalog.json").read_text())["modules"]:
        if md["style"] not in PAINT:
            continue
        for suffix in ["", "_lod1"] if md.get("lod1") else [""]:
            m = House(md, bool(suffix))
            m.build()
            export(directory / (md["name"] + suffix + ".glb"), m)


if __name__ == "__main__":
    main()
