"""Greenville street fixtures, in metres, Y up.

Run python3 -B assets-src/build_sunday_lanterns.py [game/assets/v2/props].
Needs NumPy and Pillow. Rebuild in place from the original or rebuilt GLBs.
Only the visible surface changes. Keep the existing swatches, LOD transition,
ground footprints and transforms, including the two imported signs' -X front.
CityPaint already supplies both Main Street lantern meshes. Main Street's
overhead loop and street board are built independently by WorldBuilder.
"""

import argparse
import json
import struct
from math import cos, pi, sin
from pathlib import Path
from tempfile import NamedTemporaryFile

import numpy as np
from build_market_days import (
    Model,
    X,
    Y,
    Z,
    angles,
    frame,
    occlusion,
    outline,
    rgb,
    unit,
)
from PIL import Image
from validate_assets import accessor, read_glb

PROPS = Path(__file__).resolve().parents[1] / "game/assets/v2/props"
BOTH = (-1, 1)
IRON, ENAMEL, RIM, INK = "213036", "354b4c", "73837b", "141d25"
COPPER, BRASS, CREAM = "95512c", "d79946", "fff1ce"
# Street prop atlas. The 16x16 swatches in each of the other three
# albedo maps are numbered from the lower left, independently per asset.
GREEN, STEEL, CHROME, LENS, RUBBER = 1, 3, 4, 10, 15


def palette(*colors):
    return np.array([rgb(c) for c in colors])


class Foundry(Model):
    def __init__(self, footprint, bounds):
        super().__init__()
        self.lo, self.hi = bounds
        # Keep even the small offsets left by the original export. The
        # hydrant has a central vertex on the bottom of its octagonal shoe.
        center = (footprint.min(0) + footprint.max(0)) / 2
        distance = np.linalg.norm(footprint - center, axis=1)
        self.hub = footprint[distance < 0.001]
        edge = footprint[distance > 0.001]
        x, _, z = (edge - center).T
        self.foot = edge[np.argsort(np.arctan2(-z, x))]
        self.center = center

    def shoe(self, profile, cell):
        """Start a plinth on the actual contact polygon, not the AABB centre."""
        if len(self.hub):
            for p, q in zip(self.foot, np.roll(self.foot, -1, 0)):
                self.face([self.hub[0], p, q], INK, -Y, cell)
        else:
            self.face(self.foot, INK, -Y, cell)
        rows = [self.center + (self.foot - self.center) * r + y * Y for y, r, _ in profile]
        colors = palette(*(c for _, _, c in profile))
        for i in range(len(self.foot)):
            j = (i + 1) % len(self.foot)
            self.patch(
                [[row[i], row[j]] for row in rows], colors[:, None], self.foot[i] - self.center, cell=cell
            )
        self.face(rows[-1], colors[-1], Y, cell)

    def turn(self, p, axis, profile, count, cell, *, close=True):
        """A spun fitting with painted shadow and highlight bands."""
        a, b, d = frame(axis)
        radial = np.array([a * cos(t) + b * sin(t) for t in angles(count)])
        rows = [p + d * z + radial * r for z, r, _ in profile]
        gradient = palette(*(c for _, _, c in profile))
        self.patch(rows, gradient[:, None], radial, True, cell)
        if close:
            self.face(rows[-1], gradient[-1], d, cell)

    def disc(self, p, normal, radius, count, color, cell):
        a, b, _ = frame(normal)
        self.face([p + radius * (cos(t) * a + sin(t) * b) for t in angles(count)], color, normal, cell)

    def band(self, front, back, normal, color, cell):
        """Skin two convex planar contours with hard edges on the corners."""
        rows = np.array([front, back])
        colors = np.broadcast_to(rgb(color), rows.shape)
        tangent = np.roll(front, -1, axis=0) - front
        normals = unit(np.cross(tangent, normal))
        for i, n in enumerate(normals):
            j = (i + 1) % len(front)
            self.face([front[i], front[j], back[j], back[i]], colors[[0, 0, 1, 1], [i, j, j, i]], n, cell)


def lettering(m, center):
    """Highway capitals as short strokes. Counters stay open down the block."""

    def point(index, xy):
        x, y = xy
        return center + (0.137 * (index - 1.5) + 0.0185 * (x - 3)) * Z + 0.0185 * (y - 5) * Y

    def strip(index, outer, inner, loop=False):
        m.patch([[point(index, xy) for xy in edge] for edge in (outer, inner)], CREAM, -X, loop, 9)

    strip(
        0,
        [
            (5.95, 7.6),
            (5.6, 9),
            (4.2, 10),
            (1.8, 10),
            (0, 8.3),
            (0, 6.3),
            (1.2, 5),
            (4.1, 3.65),
            (4.1, 2.5),
            (3.45, 1.8),
            (2.55, 1.8),
            (1.9, 2.4),
            (1.82, 2.95),
        ],
        [
            (4.1, 7.35),
            (3.92, 7.91),
            (3.5, 8.2),
            (2.5, 8.2),
            (1.9, 7.6),
            (1.9, 7.15),
            (2.46, 6.55),
            (5.96, 4.75),
            (6, 1.75),
            (4.35, 0),
            (1.7, 0),
            (0.14, 1.39),
            (0, 2.6),
        ],
    )
    for x, y, w, h in [(0, 8.1, 6, 1.9), (2, 0, 2, 8.1)]:
        m.face([point(1, xy) for xy in [(x, y), (x + w, y), (x + w, y + h), (x, y + h)]], CREAM, -X, 9)
    strip(
        2,
        [(0, 1.8), (1.65, 0), (4.35, 0), (6, 1.8), (6, 8.2), (4.35, 10), (1.65, 10), (0, 8.2)],
        [
            (1.9, 2.5),
            (2.55, 1.8),
            (3.45, 1.8),
            (4.1, 2.5),
            (4.1, 7.5),
            (3.45, 8.2),
            (2.55, 8.2),
            (1.9, 7.5),
        ],
        True,
    )
    strip(
        3,
        [(0, 0), (0, 3.95), (0, 10), (4.55, 10), (6.05, 8.5), (6.05, 5.45), (4.55, 3.95), (1.9, 3.95)],
        [
            (1.9, 0),
            (1.9, 3.95),
            (1.9, 8.15),
            (3.6, 8.15),
            (4.2, 7.55),
            (4.2, 6.4),
            (3.6, 5.8),
            (1.9, 5.8),
        ],
    )


def stop_sign(m):
    # Cast shoe, dark post, clamped sheet-metal octagon. The back is seen
    # nearly as often as the front, especially crossing the street on foot.
    m.shoe(
        [
            (0, 1, IRON),
            (0.12, 0.95, ENAMEL),
            (0.55, 0.72, RIM),
            (0.59, 0.78, ENAMEL),
            (0.675, 0.47, IRON),
            (2.307, 0.42, "647678"),
        ],
        21,
    )
    r = m.hi[2]
    center = Y * (m.hi[1] - r)
    t = angles(8) + pi / 8
    octagon = (np.cos(t)[:, None] * Z + np.sin(t)[:, None] * Y) / cos(pi / 8)
    front = center - 0.176 * X
    back = center - 0.139 * X
    m.band(front + octagon * r, back + octagon * r, -X, palette("afaba0", "717979")[:, None], 9)
    m.face(back + octagon * r, "9faba8", X, 9)
    # The edge of the white legend is in the sheet, with no surface overlap.
    m.patch([front + octagon * k for k in (r, r - 0.014)], "962331", -X, True, 3)
    m.patch([front + octagon * k for k in (r - 0.014, r - 0.039)], CREAM, -X, True, 9)
    paper = front + octagon * (r - 0.039)
    m.face(paper, rgb("d82829") * (1 + 0.36 * (paper[:, 1:2] - center[1])), -X, 3)
    lettering(m, center - 0.181 * X)
    for s in BOTH:
        o = center + s * 0.19 * Y
        m.disc(o + m.lo[0] * X, -X, 0.011, 6, "908c7d", 9)
        # Two straps wrap the square upright and reach the back of the panel.
        edge = np.array([z * Z * 0.068 + y * Y * 0.021 for z, y in [(1, 1), (-1, 1), (-1, -1), (1, -1)]])
        row = o + m.hi[0] * X + edge
        m.band(o + edge - 0.139 * X, row, -X, palette(IRON, RIM)[:, None], 20)
        m.face(row, "68716c", X, 20)


def signal_eye(m, y, glass, tint, glint):
    """A cutaway visor and a shaded convex lens. These are passive props."""
    center = -0.309 * X + y * Y
    arc = np.linspace(-0.43, pi + 0.43, 7)
    rim = np.cos(arc)[:, None] * Z + np.sin(arc)[:, None] * Y
    root = center + 0.16 * rim + 0.014 * X
    lip = root - (0.085 + (-m.lo[0] - 0.38) * np.sin(arc)[:, None]) * X
    # Two skins under the same single-sided material, dark inside.
    m.patch([root, lip], palette(IRON, "515b54")[:, None], rim, cell=13)
    m.patch([root, lip], palette("0c121a", IRON)[:, None], -rim, cell=13)
    m.disc(center, -X, 0.156, 10, INK, 25)
    radial = np.cos(angles(10))[:, None] * Z + np.sin(angles(10))[:, None] * Y
    glass_center = center - 0.022 * X
    edge = center - 0.003 * X + 0.132 * radial
    for i in range(10):
        j = (i + 1) % 10
        m.face(
            [glass_center, edge[i], edge[j]],
            rgb(tint) * np.array([1.0, 0.66 - 0.18 * radial[i, 1], 0.66 - 0.18 * radial[j, 1]])[:, None],
            unit(-X + 0.115 * (radial[i] + radial[j])),
            glass,
        )
    m.face(
        [
            glass_center - 0.004 * X + z * Z + h * Y
            for z, h in [(-0.079, 0.038), (-0.048, 0.078), (-0.007, 0.076), (-0.056, 0.034)]
        ],
        glint,
        -X,
        5,
    )


def traffic_signal(m):
    # McBee M09, the conventional head away from the bespoke Main St loops:
    # narrow amber case, broad black backplate, cutaway cowls, dark iron.
    m.shoe([(0, 1, INK), (0.107, 0.97, IRON), (0.17, 0.71, "506560")], 13)
    m.turn(
        m.center,
        Y,
        [
            (0.135, 0.222, IRON),
            (0.29, 0.201, ENAMEL),
            (0.92, 0.147, "51635e"),
            (1.04, 0.106, IRON),
            (4.42, 0.089, "53676a"),
            (4.5, 0.067, RIM),
        ],
        7,
        13,
    )
    for y in (3.316, 4.31):
        m.box((0.027, y, 0), (0.25, 0.075, 0.13), IRON)
    center = 3.815 * Y

    def plate(w, h, r, front, back, face, side, cell):
        contour = center + outline(w, h, r, 1) @ np.stack((Z, Y))
        a, b = contour + front * X, contour + back * X
        m.band(a, b, -X, palette(side, IRON)[:, None], cell)
        m.face(a, face, -X, cell)
        m.face(b, ENAMEL, X, 13)

    plate(0.564, 1.304, 0.067, -0.107, -0.042, "1d272e", "45565b", 13)
    plate(0.389, 1.141, 0.045, -0.302, -0.106, "e8a434", "ffbc38", 15)
    for y in (3.635, 3.995):
        m.face(
            [
                -0.304 * X + (y + j * 0.008) * Y + i * 0.194 * Z
                for i, j in [(1, 1), (-1, 1), (-1, -1), (1, -1)]
            ],
            "88441f",
            -X,
            14,
        )
    for y, cell, c, shine in [
        (4.174, 24, "ff3a30", "ffd7ac"),
        (3.815, 15, "ffbe37", "fff3bb"),
        (3.456, 21, "27e99a", "acffdb"),
    ]:
        signal_eye(m, y, cell, c, shine)


def fire_hydrant(m):
    # Coffee Street M12: raised outlet, flared foot, bell bonnet and cap
    # tether. The game's enamel swatches are all red, including the gloss.
    cherry, lip, wine, steel = "c52321", "f45a38", "731528", "292735"
    c = m.center
    m.shoe([(0, 1, "481325"), (0.072, 0.99, wine), (0.096, 0.94, lip), (0.108, 0.64, "9e1d2c")], 4)
    m.turn(
        c,
        Y,
        [
            (0.099, 0.144, wine),
            (0.15, 0.155, cherry),
            (0.49, 0.155, "c22e29"),
            (0.529, 0.153, wine),
            (0.542, 0.209, "99212b"),
            (0.59, 0.21, lip),
            (0.596, 0.168, "93232e"),
            (0.659, 0.15, cherry),
            (0.715, 0.112, "f5452e"),
            (0.741, 0.058, lip),
        ],
        8,
        4,
    )
    m.turn(c, Y, [(0.74, 0.057, wine), (m.hi[1], 0.047, lip)], 5, 4)
    # Large pumper outlet with twin side caps and polygonal operating nuts.
    origin = c + 0.384 * Y
    for axis, reach, r, n in [
        (Z, m.hi[2] - c[2], 0.11, 8),
        (X, m.hi[0] - c[0], 0.083, 6),
        (-X, c[0] - m.lo[0], 0.083, 6),
    ]:
        m.turn(
            origin,
            axis,
            [
                (0.102, r * 0.82, wine),
                (reach - 0.068, r, steel),
                (reach - 0.041, r * 0.91, lip),
                (reach - 0.034, r * 0.79, cherry),
            ],
            n,
            4,
        )
        m.turn(origin, axis, [(reach - 0.034, r * 0.49, wine), (reach, r * 0.43, steel)], 5, 4)
    # Sunlit bolt heads. Leave their underside in the shadow of the flange.
    for t in angles(6):
        u = cos(t) * X + sin(t) * Z
        m.turn(c + 0.174 * u, Y, [(0.571, 0.019, wine), (0.613, 0.015, steel)], 4, 4)
    # Cap tether drapes round the far side. Alternate hammered highlights
    # in the sweep instead of modelling dozens of tiny overlapping links.
    ts = np.linspace(-1, 1, 11)
    path = np.array(
        [
            c + X * 0.196 * sin(t * pi / 2) - Z * 0.19 * cos(t * pi / 2) + Y * (0.224 + 0.147 * t * t)
            for t in ts
        ]
    )
    side = unit(np.cross(np.gradient(path, axis=0), Y))
    up = unit(np.cross(side, np.gradient(path, axis=0)))
    radial = np.array([side * cos(t) + up * sin(t) for t in angles(3)]).transpose(1, 0, 2)
    m.patch(
        path[:, None] + 0.011 * radial,
        palette(*([steel, "87362d"] * 5 + [steel]))[:, None],
        radial,
        cell=4,
        normals=radial,
    )
    drop = c + 0.413 * Y - 0.159 * Z
    m.face(
        [
            drop + X * x + Y * y
            for x, y in [
                (0, 0.09),
                (0.051, 0.006),
                (0.048, -0.033),
                (0, -0.06),
                (-0.048, -0.033),
                (-0.051, 0.006),
            ]
        ],
        wine,
        -Z,
        4,
    )
    m.face(
        [
            drop - 0.002 * Z + X * x + Y * y
            for x, y in [(0, 0.061), (0.037, -0.003), (0.024, -0.036), (-0.012, -0.04), (-0.037, -0.01)]
        ],
        lip,
        -Z,
        4,
    )


def bracket(m, distant):
    # The lamp at right in refs-downtown M09 has two graceful bows meeting
    # at a narrow socket, with a single short vertical stay between the bows.
    steps = np.linspace(0, 1, 4 if distant else 8)
    top = 8.355 + 0.805 * (1.84 * steps - 0.84 * steps**2)
    # Meet the interpolated upper tube at either tessellation level.
    joint = np.interp(1.79 / 2.09, steps, top)
    bottom = 7.68 + (joint - 7.68) * (1.52 * steps - 0.52 * steps**2)

    def rise(t, lower):
        return np.interp(t, steps, bottom if lower else top)

    for lower in (False, True):
        path = np.array([Y * rise(t, lower) - Z * (1.79 if lower else 2.09) * t for t in steps])
        direction = unit(np.gradient(path, axis=0))
        a = angles(3 if distant else 7)
        radial = np.cos(a)[:, None] * X + np.sin(a)[:, None] * np.cross(direction, X)[:, None]
        radius = (0.045 if lower else 0.064) * (1 - 0.28 * steps)
        if distant:
            radius *= 1.23
        m.patch(
            path[:, None] + radial * radius[:, None, None], "7c938b", radial, True, STEEL, normals=radial
        )
    stay = -0.677 * Z
    low = stay + Y * rise(0.677 / 1.79, True)
    high = stay + Y * rise(0.677 / 2.09, False)
    if distant:
        m.face([low - 0.029 * Z, low + 0.029 * Z, high + 0.029 * Z, high - 0.029 * Z], RIM, X, STEEL)
        m.face([low - 0.029 * X, low + 0.029 * X, high + 0.029 * X, high - 0.029 * X], RIM, -Z, STEEL)
        return
    m.turn(low, Y, [(0, 0.029, ENAMEL), (high[1] - low[1], 0.023, RIM)], 5, STEEL, close=False)
    for y in (7.68, 8.355):
        m.turn(
            Y * y,
            Y,
            [
                (-0.122, 0.079, IRON),
                (-0.063, 0.124, ENAMEL),
                (0.067, 0.124, "7c8c84"),
                (0.101, 0.085, IRON),
            ],
            9,
            STEEL,
            close=False,
        )
        for side in BOTH:
            m.turn(Y * y, side * X, [(0.115, 0.034, COPPER), (0.133, 0.03, BRASS)], 6, CHROME)
    m.turn(
        9.155 * Y,
        -Z,
        [(1.721, 0.06, IRON), (1.765, 0.086, RIM), (1.89, 0.087, ENAMEL), (2.114, 0.068, IRON)],
        8,
        STEEL,
        close=False,
    )


def lamp_head(m, distant):
    mid = -2.45 * Z
    width = 0.46
    depth = 2 * (-m.lo[2] - 2.45)
    shape = outline(width, depth, 0.168, 1 if distant else 3) @ np.stack((X, -Z))
    shape[:, 0] *= 1 - 0.25 * (shape[:, 2] + 0.27)
    shape[:, 0] *= width / np.ptp(shape[:, 0])
    if distant:
        base = mid + shape + 9.034 * Y
        top = mid + 0.853 * shape + m.hi[1] * Y
        m.band(top, base, Y, palette("96aaa2", IRON)[:, None], STEEL)
        m.face(top, RIM, Y, STEEL)
        m.face(base, IRON, -Y, STEEL)
    else:
        rows = [
            mid + k * shape + Y * y
            for k, y in [
                (0.81, 9.034),
                (0.885, 9.055),
                (1, 9.098),
                (0.986, 9.153),
                (0.878, 9.22),
                (0.58, m.hi[1]),
            ]
        ]
        m.patch(
            rows, palette(IRON, "305153", "8a9683", "707e77", "7a948f", RIM)[:, None], shape, True, STEEL
        )
        m.face(rows[-1], RIM, Y, STEEL)
        m.face(rows[0], "101617", -Y, RUBBER)
        # Rolled seam, reflector wells and two brass latches.
        m.patch(
            [mid + shape + Y * y for y in (9.105, 9.127)],
            palette("684225", "ffc878")[:, None],
            shape,
            True,
            CHROME,
        )
        for side in BOTH:
            m.turn(mid + 9.116 * Y, side * X, [(0.207, 0.032, COPPER), (0.237, 0.022, BRASS)], 6, CHROME)
    # Eight separate pools on both tiers. No emissive paint on the ironwork.
    for x in BOTH:
        for z in (2.17, 2.35, 2.53, 2.71):
            p = x * 0.092 * X + 9.034 * Y - z * Z
            if distant:
                m.face(
                    [
                        p + i * 0.059 * X + j * 0.064 * Z - 0.003 * Y
                        for i, j in [(1, 1), (1, -1), (-1, -1), (-1, 1)]
                    ],
                    "fff3bf",
                    -Y,
                    LENS,
                )
            else:
                m.turn(p, -Y, [(-0.003, 0.082, IRON), (0.01, 0.071, BRASS)], 8, CHROME)
                m.turn(p, -Y, [(0.01, 0.062, "ffc452"), (0.03, 0.052, "fff5b9")], 8, LENS)


def lamp_post_cobra(m, distant=False):
    if distant:
        m.shoe(
            [
                (0, 1, IRON),
                (0.14, 0.86, "61706b"),
                (0.64, 0.61, ENAMEL),
                (0.78, 0.465, RIM),
                (8.485, 0.287, "80938e"),
            ],
            STEEL,
        )
    else:
        m.shoe([(0, 1, IRON), (0.076, 1, "495c59"), (0.1, 0.938, RIM)], STEEL)
        for sx in BOTH:
            for sz in BOTH:
                m.turn(
                    0.166 * (sx * X + sz * Z),
                    Y,
                    [(0.095, 0.026, INK), (0.145, 0.026, BRASS), (0.151, 0.02, "ffcd7f")],
                    6,
                    CHROME,
                )
        m.turn(
            m.center,
            Y,
            [
                (0.095, 0.21, INK),
                (0.151, 0.212, ENAMEL),
                (0.174, 0.19, "6c7e76"),
                (0.643, 0.154, "40605c"),
                (0.676, 0.165, RIM),
                (0.727, 0.165, ENAMEL),
                (0.776, 0.134, IRON),
                (7.53, 0.086, "83968a"),
                (8.444, 0.086, IRON),
                (8.512, 0.042, "819390"),
            ],
            12,
            STEEL,
        )
        m.turn(
            m.center,
            Y,
            [(0.656, 0.162, COPPER), (0.677, 0.169, BRASS), (0.691, 0.166, "ffca79")],
            12,
            CHROME,
            close=False,
        )
        origin = 0.403 * Y
        contour = origin + outline(0.15, 0.313, 0.036, 1) @ np.stack((-X, Y))
        m.band(contour - 0.204 * Z, contour - 0.136 * Z, -Z, palette(ENAMEL, IRON)[:, None], STEEL)
        m.face(contour - 0.204 * Z, "2d5749", -Z, GREEN)
        for y in (-0.116, 0.116):
            m.turn(origin + y * Y, -Z, [(0.204, 0.016, COPPER), (0.215, 0.012, BRASS)], 6, CHROME)
        # A tiny cast arch on the service door, in the style of the bridge
        # and river device seen on Greenville street murals.
        for h in (0, 0.03):
            pts = [
                origin + x * X + (h - 0.04 + 0.022 * cos(x * 53)) * Y - 0.206 * Z
                for x in np.linspace(-0.052, 0.052, 6)
            ]
            m.patch([pts, np.array(pts) + 0.012 * Y], BRASS, -Z, cell=CHROME)
    bracket(m, distant)
    lamp_head(m, distant)


ASSETS = {
    "lamp_post_cobra": (lamp_post_cobra, 1550),
    "lamp_post_cobra_lod1": (lambda m: lamp_post_cobra(m, True), 120),
    "fire_hydrant": (fire_hydrant, 510),
    "traffic_signal": (traffic_signal, 340),
    "stop_sign": (stop_sign, 190),
}


def streams(m, albedo, lamp):
    vertices = np.asarray(m.vertices)
    p, n, paint = vertices[:, :3], vertices[:, 3:6], vertices[:, 6:9]
    p = p.astype("<f4")
    idx = np.array(m.tris)
    assert np.array_equal([p.min(0), p.max(0)], [m.lo, m.hi])
    # Project individual faces onto their broadest plane. Supply real UV
    # area and tangents even though the old colour chips are almost flat.
    a, b, c = p[idx].transpose(1, 0, 2)
    normal = np.cross(b - a, c - a)
    assert ((normal * n[idx].mean(1)).sum(1) > 1e-10).all()
    axes = np.argmax(abs(normal), axis=1)
    pairs, remap = np.unique(np.c_[idx.ravel(), np.repeat(axes, 3)], axis=0, return_inverse=True)
    ids, axis = pairs.T
    u, v = np.eye(3)[(axis + 1) % 3], np.eye(3)[(axis + 2) % 3]
    center = (m.lo + m.hi) / 2
    sites = p - center
    local = np.stack([(sites[ids] * basis).sum(1) for basis in (u, v)], 1)
    normal = n[ids]
    # Very coarse curved surfaces sometimes roll a vertex normal through
    # the projection axis. Use the complementary basis at that pole.
    tangent = u - normal * (normal * u).sum(1, keepdims=True)
    tangent = unit(
        np.where(np.linalg.norm(tangent, axis=1, keepdims=True) < 0.01, np.cross(v, normal), tangent)
    )
    handed = np.where((np.cross(normal, tangent) * v).sum(1) < 0, -1, 1)

    grid = 4 if lamp else 16
    cell = vertices[:, 9].astype(int)
    tile = np.c_[cell % grid, cell // grid]
    if not lamp:
        tile[:, 1] = grid - 1 - tile[:, 1]
    uv = (tile[ids] + 0.5 + local * (0.32 / max(m.hi - m.lo))) / grid
    # Godot multiplies *linear* vertex albedo by the imported sRGB texture.
    # Compensate each real colour chip, including the legacy red-only hydrant.
    with Image.open(albedo) as image:
        x, y = ((tile + 0.5) * image.size / grid).astype(int).T
        base = np.asarray(image.convert("RGB"))[y, x].astype(float)
        assert np.all(base > 0)
    color = np.clip((paint + 14) / (base + 14), 0, 1) ** 2.4
    scale = min(3, 4.6 / np.linalg.norm(sites, axis=1).max())
    color *= 0.35 + 0.65 * occlusion(sites * scale, n, idx)
    color *= 1 - np.clip(1 - p[:, 1:2] / 0.27, 0, 1) * [0.42, 0.35, 0.25]
    if lamp:
        color[cell == LENS] = 1
    assert len(ids) < 65536
    return {
        "POSITION": p[ids],
        "NORMAL": normal.astype("<f4"),
        "TEXCOORD_0": uv.astype("<f4"),
        "TANGENT": np.c_[tangent, handed].astype("<f4"),
        "COLOR_0": np.c_[np.rint(color[ids] * 255), np.full(len(ids), 255)].astype("u1"),
    }, remap.ravel().astype("<u2")


def build(path):
    doc, old = read_glb(path)
    (prim,) = doc["meshes"][0]["primitives"]
    attrs = prim["attributes"]
    access = doc["accessors"]
    views = doc["bufferViews"]
    xyz = np.array(accessor(doc, old, attrs["POSITION"]))
    spec = access[attrs["POSITION"]]
    m = Foundry(np.unique(xyz[xyz[:, 1] == 0], axis=0), np.array([spec["min"], spec["max"]]))
    create, limit = ASSETS[path.stem]
    create(m)
    assert len(m.tris) <= limit
    arrays, indices = streams(m, path.parent / doc["images"][0]["uri"], path.stem.startswith("lamp_"))
    # Original lamp files already carry a tangent stream. The three small
    # props lack one. Add any new streams at the end to leave indices stable.
    for name in ("TANGENT", "COLOR_0"):
        if name in attrs:
            continue
        attrs[name] = len(access)
        extra = {"normalized": True} if name == "COLOR_0" else {}
        access.append(
            dict(bufferView=len(views), type="VEC4", componentType=5121 if extra else 5126, **extra)
        )
        views.append({"buffer": 0, "target": 34962})
    updates = {attrs[k]: v for k, v in arrays.items()}
    updates[prim["indices"]] = indices
    data = bytearray()
    for i, view in enumerate(views):
        assert access[i]["bufferView"] == i and "byteStride" not in view
        if i in updates:
            access[i]["count"] = len(updates[i])
            blob = updates[i].tobytes()
        else:
            offset = view.get("byteOffset", 0)
            blob = old[offset : offset + view["byteLength"]]
        view.update(byteOffset=len(data), byteLength=len(blob))
        data.extend(blob)
        data.extend(bytes(-len(data) % 4))
    doc["asset"]["generator"] = "Sunday Rides / Street fixtures"
    doc["buffers"][0]["byteLength"] = len(data)
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    return (
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(data), len(header), b"JSON")
        + header
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )


def main(directory):
    for name in ASSETS:
        path = directory / (name + ".glb")
        result = build(path)
        if path.read_bytes() != result:
            with NamedTemporaryFile(dir=path.parent, delete=False) as temp:
                temp.write(result)
            Path(temp.name).chmod(0o644)
            Path(temp.name).replace(path)
        print(name, len(result), "bytes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", nargs="?", type=Path, default=PROPS)
    main(parser.parse_args().directory)
