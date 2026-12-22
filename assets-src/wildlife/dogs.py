"""Six dogs in the December style: hound, shiba, husky, Boykin spaniel, golden retriever, Pembroke corgi.

    python3 assets-src/wildlife/dogs.py OUT_FOLDER [--only dog_corgi ...]

NumPy and Pillow only, no other sources; the same input gives the same bytes. For every breed it writes NAME.glb,
NAME_lod1.glb and NAME_albedo.png, and one dog_orm.png for all of them. Then install the files and import the game.

One builder, one skeleton, one set of clips. A breed is a table of measures (BREEDS) and a coat (COATS).
* Shapes are distance fields: ellipsoids and rods that melt into each other. A regular net is wrapped round each part
  (Wrap), ears, tails and long hair are swept along a line (Sweep). Where two parts meet, both nets bulge a little and
  share one shading, so a leg grows out of the body instead of being stuck into it.
* Paint is a function of the place on the dog in 3D, not of the picture: a saddle runs from the back over the haunch
  without a seam, and both levels of detail use the same picture.
* Clips are written for the feet: a paw is on the ground or it is not, the legs follow by inverse kinematics. walk is
  made for 1.2 m/s and trot for 2.4 m/s with every breed, so the game plays them at speed / 1.2 and speed / 2.4.
  Every clip has the same tracks and none of them rests: the importer drops tracks that do, and the bone would keep the
  pose of the clip before.

Measures are millimetres: x to the side (L is +x), up, forward. Godot gets metres, +Y up, the nose to -Z.
"""

import argparse
import json
import struct
from io import BytesIO
from math import cos, pi, radians, sin, sqrt
from pathlib import Path
from types import SimpleNamespace

import numpy as np
from PIL import Image
from sunday_friends import atomic, mix, norm, soft, spot

X = np.array([1.0, 0, 0])


def at(x, up, fwd):
    return np.array([x, up, -fwd], float) / 1000


def turn(pitch=0, yaw=0, roll=0):
    """Degrees. pitch > 0 lifts the nose, yaw > 0 turns it to -x, roll > 0 lifts the +x side."""
    a, b, c = radians(pitch), radians(yaw), radians(roll)
    rx = np.array([[1, 0, 0], [0, cos(a), -sin(a)], [0, sin(a), cos(a)]])
    ry = np.array([[cos(b), 0, sin(b)], [0, 1, 0], [-sin(b), 0, cos(b)]])
    rz = np.array([[cos(c), -sin(c), 0], [sin(c), cos(c), 0], [0, 0, 1]])
    return ry @ rx @ rz


# --- shapes as distance fields ------------------------------------------------------------------------------------


def ball(center, radii, spin=None):
    c, r = at(*center), np.array(radii, float) / 1000

    def field(p):
        q = p - c if spin is None else (p - c) @ spin
        a = np.sqrt(((q / r) ** 2).sum(-1))
        b = np.sqrt(((q / r**2) ** 2).sum(-1))
        return np.where(a < 0.4, (a - 1) * r.min(), a * (a - 1) / np.maximum(b, 1e-9))

    return field


def rod(a, b, ra, rb):
    a, b = at(*a), at(*b)
    ab = b - a

    def field(p):
        h = np.clip((p - a) @ ab / (ab @ ab), 0, 1)
        return np.linalg.norm(p - a - h[..., None] * ab, axis=-1) - (ra + (rb - ra) * h) / 1000

    return field


def join(k, *fields):
    """Union with a soft seam of k millimetres."""
    k = k / 1000

    def field(p):
        d = fields[0](p)
        for other in fields[1:]:
            e = other(p)
            h = np.maximum(k - np.abs(d - e), 0) / k
            d = np.minimum(d, e) - h * h * k / 4
        return d

    return field


def both(field):
    """The +x half, mirrored."""
    return lambda p: field(np.concatenate([np.abs(p[..., :1]), p[..., 1:]], -1))


def sole(field, k=9):
    """Cut flat at the ground, with a rounded edge."""
    k = k / 1000

    def cut(p):
        d, g = field(p), -p[..., 1]
        h = np.maximum(k - np.abs(d - g), 0) / k
        return np.maximum(d, g) + h * h * k / 4

    return cut


def slope(field, p, e=5e-4):
    steps = np.eye(3) * e
    return norm(np.stack([field(p + s) - field(p - s) for s in steps], -1) + 1e-12)


def land(field, p, lift=0.0):
    """Points near a skin, laid onto it."""
    for _ in range(12):
        p = p - slope(field, p) * (field(p) - lift)[:, None]
    return p


def noise(a, b):
    """Smooth random numbers from 0 to 1, a new one with every whole step of a and b."""
    i, j = np.floor(a), np.floor(b)
    x, y = a - i, b - j
    x, y = x * x * (3 - 2 * x), y * y * (3 - 2 * y)

    def dot(m, n):
        v = np.sin(m * 127.1 + n * 311.7) * 43758.5453
        return v - np.floor(v)

    low, high = dot(i, j) * (1 - x) + dot(i + 1, j) * x, dot(i, j + 1) * (1 - x) + dot(i + 1, j + 1) * x
    return low * (1 - y) + high * y


def shoot(field, start, way, reach=0.25):
    """The outermost point of a field on a ray."""
    way = norm(np.asarray(way, float))
    t = np.linspace(reach, 0, 500)
    d = field(start + way * t[:, None])
    k = int(np.argmax(d < 0))
    hi, lo = t[k - 1], t[k]
    for _ in range(20):
        m = (hi + lo) / 2
        hi, lo = (hi, m) if field((start + way * m)[None])[0] < 0 else (m, lo)
    return start + way * lo


def spline(points, n):
    """n points on a smooth line through all of them, evenly far apart."""
    p = np.asarray(points, float)
    q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for i in range(len(p) - 1):
        t = np.linspace(0, 1, 40, endpoint=i == len(p) - 2)[:, None]
        a, b, c, d = q[i : i + 4]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * b - a - 3 * c + d) * t**3))
    out = np.vstack(out)
    way = np.r_[0, np.cumsum(np.linalg.norm(np.diff(out[:, :3], axis=0), axis=1))]
    even = np.linspace(0, way[-1], n)
    return np.stack([np.interp(even, way, column) for column in out.T], -1)


# --- nets ---------------------------------------------------------------------------------------------------------


class Net:
    """A closed skin over (u, q): u once round, q from end to end. fold: left and right share the picture."""

    def __init__(self, fold, crowd=0.0):
        self.fold, self.crowd = fold, crowd      # crowd > 0: more columns near u = 0

    def angle(self, u):
        return 2 * pi * u - self.crowd * np.sin(2 * pi * u)

    def frame(self, line, front, out=X):
        """u = 0 looks to `front`, u = 1/4 to `out`. Without front: a line in the middle plane, u = 0 is its upper side."""
        self.line = line
        t = norm(np.gradient(line, axis=0))
        if front is None:
            self.top, self.side = norm(np.cross(X, t)), np.broadcast_to(X, t.shape)
            return
        front = np.asarray(front, float)
        self.top = norm(front - (t @ front)[:, None] * t)
        self.side = np.cross(t, self.top)
        self.side = self.side * np.sign(self.side[len(line) // 2] @ np.asarray(out, float))

    def pick(self, table, s):
        return np.stack([np.interp(s, np.arange(len(table)), c) for c in table.T], -1)


class Wrap(Net):
    def __init__(self, field, line, front=None, *, fold=True, reach=0.2, crowd=0.0, level=False):
        super().__init__(fold, crowd)
        self.field, self.reach = field, reach
        self.frame(spline([at(*p) for p in line], 400), front)
        if level:                                # level slices, for legs that bend
            self.top, self.side = (np.broadcast_to(np.asarray(v, float), self.line.shape) for v in (front, X))
        d = field(self.line)
        inside = np.flatnonzero(d < 0)
        a, b = inside[0], inside[-1]
        lo = a - 1 + d[a - 1] / (d[a - 1] - d[a]) if a else 0.0
        hi = b + d[b] / (d[b] - d[b + 1]) if b < len(d) - 1 else len(d) - 1.0
        # Rows are spread by the way along the skin, so that ends are round and bulges get their share.
        self.stops = np.linspace(lo, hi, 260)
        s = np.repeat(self.stops[:, None], 24, 1)
        p = self.ring(np.broadcast_to(np.arange(24) / 24, s.shape), s)
        step = np.linalg.norm(np.diff(p, axis=0), axis=-1)
        way = np.r_[0, np.cumsum(step.mean(1) * 0.6 + step.max(1) * 0.4)]
        self.way = way / way[-1]

    def ring(self, u, s):
        a = self.angle(u)[..., None]
        c = self.pick(self.line, s)
        way = norm(self.pick(self.top, s) * np.cos(a) + self.pick(self.side, s) * np.sin(a))
        t = np.linspace(0, self.reach, 90)
        shape = c.shape[:-1]
        c, way = c.reshape(-1, 3), way.reshape(-1, 3)
        out = np.empty(len(c))
        for i in range(0, len(c), 4096):
            ci, wi = c[i : i + 4096], way[i : i + 4096]
            d = self.field(ci[:, None] + wi[:, None] * t[None, :, None])
            k = np.argmax(d > 0, axis=1)
            lo, hi = t[np.maximum(k - 1, 0)], t[k]
            for _ in range(13):
                m = (lo + hi) / 2
                far = self.field(ci + wi * m[:, None]) > 0
                hi, lo = np.where(far, m, hi), np.where(far, lo, m)
            out[i : i + 4096] = np.where(k == 0, 0, (lo + hi) / 2)
        return (c + way * out[:, None]).reshape(*shape, 3)

    def point(self, u, q):
        s, q = np.interp(q, self.way, self.stops), np.asarray(q)
        return np.where(((q > 0) & (q < 1))[..., None], self.ring(u, s), self.pick(self.line, s))

    def q_at(self, place):
        """How far along the skin a joint is."""
        s = np.argmin(np.linalg.norm(self.line - at(*place), axis=1))
        return float(np.interp(s, self.stops, self.way))

    def normal(self, u, q, p):
        return slope(self.field, p)


class Sweep(Net):
    """Rows of (x, up, forward, half width, half thickness). shape(p, u, q, across, out) may bend it.
    locks (how many, how long, how much of that is even, from where on they get shorter): hair hangs on the side of u = 0."""

    def __init__(self, rows, front=None, out=X, *, fold=True, shape=None, locks=None, lens=False):
        super().__init__(fold)
        self.lens = lens                         # rises softly out of a body it lies on
        rows = np.asarray(rows, float)
        self.rows = spline(np.c_[rows[:, 0], rows[:, 1], -rows[:, 2], rows[:, 3:]] / 1000, 300)
        self.frame(self.rows[:, :3], front, out)
        self.shape, self.locks = shape, locks
        self.way_sign = np.cross(self.top[150], self.side[150]) @ (self.rows[151, :3] - self.rows[149, :3])

    def point(self, u, q, combed=1.0):
        q = np.asarray(q, float)
        e = q - 0.12 * np.sin(2 * pi * q)        # rows stand closer at the ends, which close as half circles
        s = e * (len(self.rows) - 1)
        c = self.pick(self.rows, s)
        a = self.angle(u)[..., None]
        close = np.sqrt(np.clip(1 - np.clip((0.07 - e) / 0.07, 0, 1) ** 2, 0, 1))
        close *= np.sqrt(np.clip(1 - np.clip((e - 0.9) / 0.1, 0, 1) ** 2, 0, 1))
        across, out = norm(self.pick(self.top, s)), norm(self.pick(self.side, s))
        wide = c[..., 3] * close
        if self.locks:
            many, deep, even = self.locks[:3]
            tip = 0.5 - 0.5 * np.cos(2 * pi * ((q * many) % 1) ** 1.5)
            hang = deep / 1000 * (even + (1 - even) * tip * combed) * soft(q, 0, 0.14) * soft(q, 1, self.locks[3])
            hang = hang * np.clip(np.cos(a[..., 0]), 0, 1)
            wide = wide + hang
        high = np.cos(a)
        high = np.where(high > 0, high**2, high) if self.lens else high
        p = c[..., :3] + across * high * wide[..., None] + out * np.sin(a) * (c[..., 4] * close)[..., None]
        if self.locks:                           # and leans towards the end of the line
            p = p + np.cross(across, out) * np.sign(self.way_sign) * (hang * 0.45)[..., None]
        return p if self.shape is None else self.shape(p, u, q, across, out)

    def normal(self, u, q, p):
        # Locks show in the outline and in the paint; the light sees them only a little.
        e = 2e-3
        qq = np.clip(q, 2 * e, 1 - 2 * e)
        du = self.point(u + e, qq, 0.3) - self.point(u - e, qq, 0.3)
        dq = self.point(u, qq + e, 0.3) - self.point(u, qq - e, 0.3)
        n = norm(np.cross(du, dq) + 1e-15)
        middle = self.pick(self.rows, qq * (len(self.rows) - 1))[..., :3]
        if ((self.point(u, qq) - middle) * n).sum() < 0:
            n = -n
        for end, near in ((0.0, 0.1), (1.0, 0.9)):
            tip = norm(self.point(np.zeros(1), np.array([end])) - self.pick(self.rows, np.array([near * (len(self.rows) - 1)]))[..., :3])
            n = np.where((np.abs(q - end) < 1e-6)[..., None], tip, n)
        return n


def meet(p, n, others):
    """Where this skin runs into another one, both bulge towards each other and share the shading."""
    for field, k in others:
        k = k / 1000
        d = field(p)
        h = np.clip(1 - np.abs(d) / k, 0, 1)[..., None]
        n = norm(n * (1 - h / 2) + slope(field, p) * h / 2)
        p = p + n * h * h * k / 4
    return p, n


# --- the picture --------------------------------------------------------------------------------------------------
SIZE = 512
GUTTER = 5
TILES = {
    "head": (0, 0, 222, 214),
    "body": (222, 0, 290, 214),
    "fore": (0, 214, 122, 178),
    "hind": (122, 214, 150, 178),
    "ear": (272, 214, 112, 146),
    "tail": (384, 214, 128, 110),
    "jaw": (384, 324, 64, 56),
    "tongue": (448, 324, 40, 56),
    "collar": (272, 360, 112, 32),
    "eye": (0, 392, 96, 96),
    "nose": (96, 392, 72, 72),
    "tag": (168, 392, 48, 48),
    "fringe": (216, 392, 296, 120),
    "shine": (488, 324, 24, 24),
    "ink": (488, 348, 24, 24),
}
LYING = {"body", "tail", "fringe"}      # long parts: q runs to the right


def uv(tile, a, b):
    """a goes round a part, b along it."""
    x, y, w, h = TILES[tile]
    if tile in LYING:
        a, b = b, a
    return np.stack([x + GUTTER + np.asarray(a) * (w - 2 * GUTTER), y + GUTTER + np.asarray(b) * (h - 2 * GUTTER)], -1) / SIZE


def texels(tile):
    x, y, w, h = TILES[tile]
    b, a = np.mgrid[:h, :w] + 0.5
    a, b = np.clip((a - GUTTER) / (w - 2 * GUTTER), 0, 1), np.clip((b - GUTTER) / (h - 2 * GUTTER), 0, 1)
    return (b, a) if tile in LYING else (a, b)


# --- the breeds ---------------------------------------------------------------------------------------------------
# ribs, rump, breast: (middle), (half sizes). neck: base, top, their radii. head: up, forward of its middle.
# skull, cheek, muzzle, pads (under the nose), chin, nose: [(x, up, forward of the head's middle),] half sizes.
# eye: degrees to the side, up, radius[, slant]. ear rows: x, up, forward, half width, half thickness from the root on.
# fore, hind: the joints from the shoulder or hip down to the ball of the foot, all of the +x side. haunch, trouser,
# elbow: hair and flesh on the legs. fringe, plume: long hair in the middle plane and under the tail.
# rest_tail: how far a curled tail goes down when the dog sits. walk, trot: seconds for one round of the clips.


def breed(**table):
    extra = dict(ruff=[], trouser=None, elbow=None, fringe=None, locks=None, plume=None, fine={}, pupil=0.42, rim="46291f", lid=0.20, narrow=0.82, rest_tail=None)
    return SimpleNamespace(**(extra | table))


HOUND = breed(
    ribs=((0, 262, 84), (86, 92, 124)),
    rump=((0, 266, -114), (78, 80, 94)),
    loin=80,
    breast=((0, 256, 158), (60, 72, 50)),
    neck=((0, 306, 120), (0, 408, 180), 74, 64),
    head=(464, 208),
    skull=(97, 88, 95),
    cheek=((46, -26, 36), (48, 43, 48)),
    muzzle=((0, -25, 86), (43, 33, 63)),
    pads=((13, -37, 111), (29, 22, 34)),
    chin=((0, -56, 86), (33, 13, 50)),
    nose=((0, -8, 150), (19, 14, 13)),
    eye=(28, 7, 21),
    ear="drop",
    ears=[(60, 54, -12, 15, 10), (81, 45, -10, 26, 11), (98, 18, -6, 36, 10), (105, -20, 1, 42, 9), (102, -60, 8, 41, 9), (95, -96, 14, 33, 8), (89, -122, 18, 21, 6)],
    fore=((56, 292, 108), (60, 176, 90), (60, 60, 100), (60, 0, 118)),
    hind=((54, 286, -120), (63, 192, -82), (60, 90, -166), (60, 28, -142), (60, 0, -128)),
    legs=(34, 31, 26, 25),
    haunch=(42, 76, 66),
    paw=(32, 26, 44),
    tail=[(0, 304, -178, 24), (0, 340, -222, 23), (0, 388, -252, 21), (0, 440, -264, 19), (0, 486, -258, 15), (0, 516, -246, 10)],
    collar=(58, 10),
    dye=("c8402f", "a02c25"),
    iris=("1f1512", "7a4326", "b5713c"),
    nose_ink=("2f2224", "4d3a3b", "150e10"),
    walk=0.42,
    trot=0.33,
)
SHIBA = breed(
    ribs=((0, 262, 76), (84, 94, 112)),
    rump=((0, 266, -102), (76, 80, 84)),
    loin=78,
    breast=((0, 262, 145), (60, 74, 48)),
    neck=((0, 306, 106), (0, 398, 154), 80, 74),
    head=(456, 182),
    skull=(100, 88, 92),
    cheek=((58, -30, 24), (48, 43, 46)),
    muzzle=((0, -29, 86), (35, 29, 56)),
    pads=((11, -39, 108), (25, 19, 30)),
    chin=((0, -56, 86), (28, 11, 44)),
    nose=((0, -13, 143), (16, 12, 11)),
    eye=(28, 5, 18.5, 9),
    ear="up",
    ears=[(50, 50, -6, 36, 15), (56, 72, -6, 37, 14), (62, 96, -3, 30, 11), (68, 120, 2, 19, 8), (72, 137, 6, 10, 5)],
    fore=((52, 285, 98), (55, 173, 80), (56, 58, 90), (56, 0, 106)),
    hind=((50, 280, -106), (59, 188, -70), (56, 90, -151), (56, 28, -128), (56, 0, -114)),
    legs=(33, 30, 25, 24),
    haunch=(41, 76, 62),
    trouser=(30, 17),
    paw=(29, 24, 39),
    tail=[(0, 310, -162, 28), (0, 360, -200, 35), (0, 416, -198, 41), (4, 446, -158, 42), (12, 432, -114, 38), (20, 398, -100, 29), (24, 378, -114, 16)],
    rest_tail=8,
    collar=(54, 10),
    dye=("2e8f88", "1f6b68"),
    iris=("20120d", "6d3b20", "a5662f"),
    nose_ink=("2f2224", "4d3a3b", "150e10"),
    walk=0.43,
    trot=0.34,
)
HUSKY = breed(
    ribs=((0, 366, 126), (108, 116, 150)),
    rump=((0, 370, -148), (94, 98, 114)),
    loin=97,
    breast=((0, 366, 220), (80, 94, 62)),
    neck=((0, 424, 166), (0, 540, 236), 100, 90),
    head=(610, 274),
    skull=(116, 102, 106),
    cheek=((66, -34, 30), (56, 50, 54)),
    muzzle=((0, -32, 104), (44, 37, 70)),
    pads=((14, -46, 132), (31, 24, 37)),
    chin=((0, -68, 104), (34, 14, 54)),
    nose=((0, -13, 175), (20, 15, 13)),
    eye=(27, 6, 21.5, 7),
    ear="up",
    ears=[(58, 58, -8, 41, 17), (65, 84, -9, 42, 15), (73, 116, -8, 34, 12), (80, 147, -5, 22, 8), (84, 168, -2, 11, 5)],
    fore=((66, 406, 156), (72, 246, 131), (72, 84, 145), (72, 0, 165)),
    hind=((64, 394, -156), (77, 266, -104), (72, 128, -220), (72, 38, -188), (72, 0, -170)),
    legs=(43, 38, 32, 30),
    haunch=(52, 102, 84),
    trouser=(42, 22),
    paw=(38, 31, 52),
    tail=[(0, 422, -234, 32), (0, 486, -290, 45), (0, 566, -312, 55), (0, 636, -284, 57), (0, 674, -228, 49), (0, 674, -178, 34), (0, 658, -146, 16)],
    rest_tail=18,
    collar=(78, 11),
    dye=("e8a531", "c07f1f"),
    iris=("1b2733", "5f9ec4", "b9e2f2"),
    pupil=0.36,
    rim="2f2a30",
    nose_ink=("2f2a30", "544a50", "151216"),
    walk=0.52,
    trot=0.40,
)
BOYKIN = breed(
    ribs=((0, 286, 94), (90, 98, 128)),
    rump=((0, 290, -122), (80, 84, 96)),
    loin=84,
    breast=((0, 280, 168), (66, 80, 52)),
    neck=((0, 330, 126), (0, 430, 186), 78, 68),
    head=(490, 216),
    skull=(99, 92, 96),
    cheek=((46, -28, 36), (47, 44, 48)),
    muzzle=((0, -28, 90), (45, 35, 65)),
    pads=((14, -41, 116), (31, 24, 35)),
    chin=((0, -60, 90), (35, 13, 51)),
    nose=((0, -9, 156), (21, 15, 13)),
    eye=(28, 6, 21.5),
    ear="wave",
    ears=[(60, 50, -14, 17, 12), (82, 43, -11, 29, 13), (102, 16, -6, 39, 13), (111, -26, 1, 45, 13), (110, -70, 7, 45, 13), (104, -108, 13, 37, 12), (97, -136, 17, 23, 9)],
    fore=((58, 314, 116), (62, 190, 96), (62, 64, 106), (62, 0, 124)),
    hind=((56, 306, -126), (66, 206, -86), (62, 98, -176), (62, 30, -151), (62, 0, -136)),
    legs=(37, 34, 29, 27),
    haunch=(43, 82, 68),
    trouser=(33, 18),
    elbow=((62, 150, 80), (17, 56, 22)),
    paw=(33, 27, 45),
    tail=[(0, 328, -186, 23), (0, 352, -236, 23), (0, 388, -278, 21), (0, 430, -306, 17), (0, 464, -320, 10)],
    plume=(4, 38, 0.74, 0.45),
    fringe=[(0, 340, 162, 3, 26), (0, 308, 188, 10, 42), (0, 260, 202, 22, 52), (0, 212, 172, 27, 50), (0, 196, 116, 25, 42), (0, 198, 44, 23, 36), (0, 206, -34, 20, 30), (0, 216, -88, 12, 22)],
    locks=(7, 17, 0.2, 0.86),
    collar=(62, 10),
    dye=("3f57a6", "2c3e80"),
    iris=("22130c", "a96f27", "e9b24f"),
    pupil=0.40,
    rim="3a1c13",
    nose_ink=("5a3027", "83503f", "33170f"),
    walk=0.45,
    trot=0.35,
)
GOLDEN = breed(
    ribs=((0, 354, 120), (102, 110, 146)),
    rump=((0, 356, -146), (92, 94, 110)),
    loin=95,
    breast=((0, 344, 214), (76, 92, 58)),
    neck=((0, 406, 160), (0, 518, 230), 90, 80),
    head=(586, 270),
    skull=(114, 102, 107),
    cheek=((56, -30, 36), (54, 50, 54)),
    muzzle=((0, -30, 108), (54, 42, 72)),
    pads=((17, -46, 138), (37, 27, 40)),
    chin=((0, -69, 108), (41, 15, 57)),
    nose=((0, -9, 182), (24, 17, 15)),
    eye=(27, 7, 22),
    ear="drop",
    ears=[(70, 64, -22, 17, 12), (93, 56, -16, 33, 13), (112, 28, -7, 42, 12), (119, -8, 4, 41, 11), (114, -42, 14, 32, 10), (106, -68, 22, 19, 8)],
    fore=((66, 390, 150), (70, 238, 126), (70, 80, 138), (70, 0, 160)),
    hind=((64, 380, -152), (75, 256, -102), (70, 122, -212), (70, 36, -182), (70, 0, -164)),
    legs=(43, 38, 33, 31),
    haunch=(51, 98, 82),
    trouser=(46, 24),
    elbow=((70, 182, 104), (20, 74, 28)),
    paw=(38, 31, 52),
    tail=[(0, 404, -230, 28), (0, 414, -294, 27), (0, 432, -354, 24), (0, 460, -406, 20), (0, 492, -444, 14), (0, 512, -462, 9)],
    plume=(5, 84, 0.78, 0.45),
    fine={"tail": ((12, 15), (8, 8))},
    fringe=[(0, 420, 196, 4, 30), (0, 384, 226, 14, 52), (0, 326, 246, 28, 62), (0, 272, 216, 34, 58), (0, 250, 150, 31, 48), (0, 251, 66, 29, 42), (0, 260, -30, 26, 36), (0, 272, -102, 14, 26)],
    locks=(7, 22, 0.2, 0.86),
    collar=(74, 11),
    dye=("4b9a6a", "33744d"),
    iris=("20140f", "6f4022", "a86b38"),
    nose_ink=("332526", "57423f", "171011"),
    walk=0.52,
    trot=0.40,
)
CORGI = breed(
    ribs=((0, 196, 110), (90, 90, 136)),
    rump=((0, 202, -138), (86, 86, 98)),
    loin=84,
    breast=((0, 198, 188), (68, 76, 54)),
    neck=((0, 244, 146), (0, 332, 200), 80, 72),
    head=(388, 232),
    skull=(104, 87, 93),
    cheek=((54, -30, 30), (48, 43, 47)),
    muzzle=((0, -31, 90), (40, 32, 61)),
    pads=((12, -43, 113), (28, 21, 33)),
    chin=((0, -60, 90), (31, 12, 48)),
    nose=((0, -13, 152), (18, 13, 12)),
    eye=(29, 5, 20.5),
    ear="up",
    ears=[(58, 44, -8, 43, 17), (68, 72, -8, 47, 15), (80, 108, -7, 42, 12), (91, 143, -4, 30, 9), (97, 164, -2, 17, 6)],
    fore=((56, 198, 132), (62, 120, 118), (62, 46, 122), (62, 0, 137)),
    hind=((56, 192, -142), (67, 130, -110), (62, 66, -184), (62, 25, -164), (62, 0, -150)),
    legs=(35, 32, 28, 27),
    haunch=(43, 64, 62),
    trouser=(40, 22),
    paw=(33, 26, 43),
    tail=[(0, 248, -214, 24), (0, 264, -238, 25), (0, 282, -258, 22), (0, 296, -270, 13)],
    rest_tail=1,
    collar=(50, 9),
    dye=("8a5cb0", "68428c"),
    iris=("20140f", "6f3f22", "a96a38"),
    nose_ink=("2f2224", "4d3a3b", "150e10"),
    walk=0.31,
    trot=0.27,
)
BREEDS = {"dog": HOUND, "dog_shiba": SHIBA, "dog_husky": HUSKY, "dog_boykin": BOYKIN, "dog_golden": GOLDEN, "dog_corgi": CORGI}


# --- the coats ----------------------------------------------------------------------------------------------------
# s: part, x (to the side), up, f (forward), hu and hf (from the middle of the head), n, u, q, fur, hair; all along the
# texels. `curve` draws the edge of a marking through a few points.


def curve(v, *points):
    x, y = zip(*points)
    return np.interp(v, x, y)


def inside_ear(s):
    """The hollow side of an upright ear."""
    a = 2 * pi * s.u
    return soft(np.sin(a), 0.1, 0.5) * soft(np.abs(np.cos(a)), 0.86, 0.62) * soft(s.q, 0.96, 0.80)


def mouth(s, lip):
    if s.part == "jaw":
        return mix(lip, "7a3236", soft(s.n[:, 1], 0.1, 0.45))
    return mix("f0918c", "d96b6e", soft(s.x, 6, 1) * soft(s.n[:, 1], 0, 0.5))


def hound(s):
    white, tan, black = "fff1da", "c67f45", "3b2c2b"
    if s.part in ("jaw", "tongue"):
        return mouth(s, white)
    if s.part == "ear":
        c = mix("b0693b", "824527", soft(s.q + s.fur * 0.04, 0.1, 0.9))
        c = mix(c, tan, soft(s.q, 0.16, 0.04))
        return mix(c, "d9a27c", soft(s.n[:, 0], 0.0, -0.5) * 0.75)
    if s.part == "tail":
        return mix(mix(black, "4a3430", s.q), white, soft(s.q + s.fur * 0.02, 0.60, 0.70))
    if s.part == "head":
        c = mix(tan, "a35d30", soft(s.hu, 20, 88) * 0.7 + soft(s.hf, 10, -80) * 0.4)
        c = mix(c, "dfa066", spot(s.x, s.hu, 60, -6, 34, 32, 0.0) * 0.6)
        pale = soft(s.snout + s.fur * 2, -8, 5)
        wide = curve(s.hu, (4, 24), (22, 13), (48, 8), (70, 5))
        pale = np.maximum(pale, soft(s.x + s.fur, wide + 4, wide - 4) * soft(s.hf, 10, 40) * soft(s.hu, 74, 56))
        pale = np.maximum(pale, soft(s.hu + s.fur * 3, -44, -58))
        c = mix(blush(s, c), white, pale)
        return face(s, brows(s, c, "f3c78c"))
    c = mix(tan, "ab6636", soft(s.up, 200, 330) * 0.5)
    line = curve(s.f, (-220, 272), (-150, 318), (-90, 312), (-40, 266), (30, 262), (70, 300), (120, 330), (170, 350)) + s.fur * 4
    saddle = soft(s.up, line - 9, line + 13) * soft(s.up + 0.6 * (s.f - 150), 366, 340)
    c = mix(c, black, saddle)
    if s.part == "body":
        low = 212 + s.fur * 4 + 14 * np.sin(s.f * 0.022 + 2.0)
        front = s.f - 0.5 * (s.up - 260) - 0.7 * s.x
        pale = np.maximum(soft(s.up, low + 9, low - 9), soft(front + s.fur * 4, 148, 168) * soft(-s.n[:, 2], -0.1, 0.25))
        return mix(c, white, pale)
    return mix(c, white, soft(s.up + s.fur * 5, *((198, 174) if s.part == "fore" else (124, 100))))


def shiba(s):
    cream, red, deep = "fdecd2", "d98a4b", "bf6d38"
    if s.part in ("jaw", "tongue"):
        return mouth(s, cream)
    if s.part == "ear":
        c = mix(red, deep, soft(s.q, 0.3, 1.0))
        return mix(c, mix("f2c9a6", "e8ab8c", soft(s.q, 0.3, 0.8)), inside_ear(s))
    if s.part == "tail":
        return mix(mix(red, deep, 0.4 * s.q), cream, soft(np.cos(2 * pi * s.u) + s.fur * 0.12, 0.0, 0.5))
    if s.part == "head":
        c = mix(red, deep, soft(s.hu, 10, 84) * 0.75 + soft(s.hf, 0, -70) * 0.3)
        # Urajiro: cheeks, sides of the muzzle and throat are cream, the bridge of the nose stays red.
        line = curve(s.x, (0, -20), (14, -14), (24, -4), (44, -6), (62, 6), (80, 4), (100, -14)) - 0.35 * np.maximum(20 - s.hf, 0)
        pale = soft(s.hu + s.fur * 3, line + 9, line - 7)
        bridge = soft(s.x, 21, 11) * soft(s.hu, -24, -14)
        c = mix(blush(s, c), cream, pale * (1 - bridge))
        c = mix(c, "e7a25f", bridge * soft(s.hf, 60, 110) * 0.6)
        return face(s, brows(s, c, cream, 1.15))
    c = mix(red, deep, soft(s.up, 220, 350) * 0.7)
    pale = soft(s.up + s.fur * 4 + 8 * np.sin(s.f * 0.03), 224, 200)
    front = s.f - 0.35 * (s.up - 260) - 0.75 * s.x - 6
    pale = np.maximum(pale, soft(front + s.fur * 4, 120, 142) * soft(-s.n[:, 2], -0.1, 0.25))
    if s.part == "body":
        return mix(c, cream, pale)
    inner = soft(s.n[:, 0], 0.1, -0.45)
    foot = soft(s.up + s.fur * 5, *((106, 72) if s.part == "fore" else (88, 60)))
    behind = soft(s.n[:, 2], 0.45, 0.8) * soft(s.up, 280, 240) * (s.part == "hind")
    return mix(c, cream, np.maximum.reduce([inner, foot, behind]))


def husky(s):
    white, coal, gray = "faf4ea", "4d4850", "8a8488"
    if s.part in ("jaw", "tongue"):
        return mouth(s, white)
    if s.part == "ear":
        c = mix(coal, "37333b", soft(s.q, 0.2, 1.0))
        return mix(c, mix("f1e2d6", "dcb9ae", soft(s.q, 0.3, 0.8)), inside_ear(s))
    if s.part == "tail":
        c = mix(coal, "5d575e", 0.5 + 0.5 * s.hair)
        c = mix(c, white, soft(np.cos(2 * pi * s.u) + s.fur * 0.12, -0.05, 0.45))
        return mix(c, coal, soft(s.q, 0.90, 0.98) * 0.0)
    if s.part == "head":
        # The mask: a dark cap that comes down to a point between the eyes, white brows, cheeks and muzzle.
        line = curve(s.x, (0, 26), (10, 34), (24, 56), (40, 56), (56, 32), (72, 4), (92, -20), (120, -44)) - 0.55 * np.maximum(16 - s.hf, 0)
        v = s.hu + s.fur * 3 - line
        c = mix(white, gray, soft(v, -8, 4))
        c = mix(c, coal, soft(v, 2, 16))
        wide = curve(s.hu, (-14, 2), (10, 5), (40, 11))
        c = mix(c, mix(gray, coal, soft(s.hu, 0, 40)), soft(s.x, wide + 5, wide - 3) * soft(s.hu, -16, 4) * soft(s.hf, 20, 50) * 0.9)
        return face(s, blush(s, c, 0.4))
    c = mix(coal, "3d3940", soft(s.up, 414, 484) * 0.6)
    c = mix(c, "68626b", soft(s.hair, 0.0, 1.0) * 0.35)
    line = curve(s.f, (-260, 326), (-150, 340), (-60, 352), (30, 346), (90, 372), (150, 430), (200, 452), (260, 462)) + s.fur * 6
    v = s.up - line
    dark, edge = soft(v, 4, 26), soft(v, -16, 8)
    if s.part == "body":
        front = soft(s.f - 0.5 * (s.up - 364) - 0.75 * s.x + s.fur * 5, 230, 200)
        dark, edge = dark * front, edge * front
    return mix(mix(white, gray, edge), c, dark)


def boykin(s):
    liver, deep, light = "7f462a", "5c3120", "a5653a"
    if s.part in ("jaw", "tongue"):
        return mouth(s, "8b5234")
    if s.part == "ear":
        wave = np.sin(s.q * 34 + 2.2 * np.sin(2 * pi * s.u) + 1.2 * np.cos(4 * pi * s.u))
        c = mix(mix("6c3a24", "8a4f2f", soft(s.q, 0.3, 1.0)), light, soft(wave, 0.1, 1.0) * (0.2 + 0.35 * s.q))
        return mix(c, deep, soft(wave, -0.2, -1.0) * 0.45 + soft(s.n[:, 0], 0.0, -0.6) * 0.3)
    if s.part == "head":
        c = mix(liver, deep, soft(s.hf, 10, -80) * 0.5)
        c = mix(c, light, spot(s.x, s.hu, 58, -14, 34, 28, 0.0) * 0.35 + soft(s.snout, -8, 14) * 0.38)
        knot = soft(s.hu, 34, 80) * soft(s.hf, 62, 20)
        c = mix(c, light, knot * (0.42 + 0.4 * np.sin(s.hf * 0.16 + 1.6 * np.sin(s.x * 0.09))))
        c = mix(c, "b06a45", spot(s.x, s.hu, 62, -22, 20, 14, 0.0) * soft(s.hf, 10, 40) * 0.45)
        return face(s, brows(s, c, "a9683c", 1.0), "2f140f")
    c = mix(liver, deep, soft(s.up, 250, 390) * 0.35)
    long = 0.35 + 0.65 * soft(s.rise, 5, 22) if s.part == "fringe" else 0.8 if s.part == "tail" else 0.35
    c = mix(c, light, long * 0.38 * np.ones(len(s.q)))
    return mix(mix(c, light, soft(s.hair, 0.0, 1.0) * 0.42), deep, soft(s.hair, 0.0, -1.0) * 0.42)


def golden(s):
    gold, deep, pale = "d99b53", "b87632", "f7dcaa"
    if s.part in ("jaw", "tongue"):
        return mouth(s, "f3d6a2")
    if s.part == "ear":
        c = mix("cf9350", "b87a3c", soft(s.q, 0.05, 0.9))
        c = mix(c, gold, soft(s.q, 0.16, 0.04))
        c = mix(c, "e2b06d", soft(np.sin(s.q * 16 + 1.6 * np.cos(2 * pi * s.u)), 0.2, 1.0) * 0.3)
        return mix(c, "e9bd88", soft(s.n[:, 0], 0.0, -0.5) * 0.6)
    if s.part == "head":
        c = mix(gold, deep, soft(s.hu, 26, 96) * 0.45 + soft(s.hf, 0, -90) * 0.35)
        c = mix(c, "f3d29a", soft(s.snout + s.fur * 2, -10, 12) * 0.75)
        c = mix(c, "f3d29a", spot(s.x, s.hu, 64, -30, 44, 34, 0.0) * 0.6 + soft(s.hu, -48, -70) * 0.6)
        return face(s, brows(s, blush(s, c), "f6dba6"))
    c = mix(gold, deep, soft(s.up, 360, 460) * 0.5)
    chest = soft(s.x, 74, 22) * soft(s.f + 0.6 * (350 - s.up), 130, 190)
    if s.part == "fringe":
        c = mix(c, pale, np.maximum.reduce([soft(s.up, 330, 244), chest, soft(s.rise, 6, 24)]) * 0.8)
    elif s.part == "tail":
        c = mix(gold, pale, soft(np.cos(2 * pi * s.u), -0.1, 0.8) * 0.85)
    elif s.part == "body":
        c = mix(c, pale, np.maximum(soft(s.up, 330, 244), chest) * 0.8)
    else:
        behind = soft(s.n[:, 2], 0.2, 0.8) * soft(s.up, 380, 310) * soft(s.up, 90, 150)
        c = mix(c, pale, np.maximum(behind * 0.85, soft(s.n[:, 0], 0.0, -0.6) * 0.5))
        c = mix(c, "f0cd92", soft(s.up, 110, 30) * 0.7)
    return mix(mix(c, "fdebc4", soft(s.hair, 0.0, 1.0) * 0.15), deep, soft(s.hair, 0.0, -1.0) * 0.13)


def corgi(s):
    white, red, deep = "fff5e3", "dc9450", "c2763b"
    if s.part in ("jaw", "tongue"):
        return mouth(s, white)
    if s.part == "ear":
        c = mix(red, deep, soft(s.q, 0.2, 1.0) * 0.8)
        return mix(c, mix("f7d3b8", "eaaa94", soft(s.q, 0.25, 0.75)), inside_ear(s))
    if s.part == "tail":
        return mix(red, "f3cf9c", soft(np.cos(2 * pi * s.u), 0.2, 0.9) * 0.6)
    if s.part == "head":
        c = mix(red, deep, soft(s.hu, 20, 86) * 0.55 + soft(s.hf, 0, -80) * 0.3)
        c = mix(c, "ecb173", spot(s.x, s.hu, 62, 0, 34, 30, 0.0) * 0.5)
        pale = soft(s.snout + s.fur * 2, -8, 6)
        wide = curve(s.hu, (0, 26), (20, 15), (50, 10), (76, 5))
        pale = np.maximum(pale, soft(s.x + s.fur, wide + 4, wide - 4) * soft(s.hf, 0, 34) * soft(s.hu, 84, 66))
        pale = np.maximum(pale, soft(s.hu + s.fur * 3 + 0.3 * np.maximum(s.hf, 0), -22, -40))
        c = mix(blush(s, c), white, pale)
        return face(s, brows(s, c, "f8d5a0"))
    c = mix(red, deep, soft(s.up, 200, 285) * 0.55)
    pants = soft(-s.f - 0.15 * s.x, 178, 214) * soft(s.up + 0.4 * s.x, 256, 212) * 0.8        # fluffy trousers
    if s.part == "body":
        # A white ring round the neck and a white bib; the back stays red.
        ring = 0.86 * (s.f - 146) + 0.5 * (s.up - 244)
        pale = np.maximum(soft(ring + s.fur * 4, 16, 34), soft(s.up + s.fur * 4 + 6 * np.sin(s.f * 0.028), 168, 144))
        front = s.f - 0.2 * (s.up - 200) - 0.6 * s.x
        pale = np.maximum(pale, soft(front + s.fur * 4, 140, 164))
        c = mix(c, white, pale)
        return mix(c, "f8dcb0", pants)
    c = mix(c, "f8dcb0", pants)
    foot = soft(s.up + s.fur * 5, *((168, 138) if s.part == "fore" else (84, 58)))
    return mix(c, white, np.maximum(foot, soft(s.n[:, 0], 0.0, -0.5)))


def blush(s, c, much=0.55):
    return mix(c, "ea9f80", spot(s.x, s.hu, 64, -22, 21, 14, 0.0) * soft(s.hf, 10, 40) * much)


def brows(s, c, color, size=1.0):
    k = s.dog.b.skull[0] / 97
    return mix(c, color, spot(s.x, s.hu, 34 * k, 42 * k, 13 * k * size, 6.5 * k * size, 0.2) * soft(s.hf, 0, 30) * 0.95)


def face(s, c, ink="4a2c2a"):
    """On every coat: dark lids, the line under the nose, lips that run along the chin and end in a smile, whisker dots."""
    b, dog = s.dog.b, s.dog
    r, (right, up, out) = b.eye[2] / 1000, dog.eye_frame
    d = s.p - dog.eye_at
    lids = np.hypot(d @ right / (r * 1.03), d @ up / (r * 1.19))
    c = mix(c, b.rim, soft(lids, 1.42, 1.02) * soft(d @ out, -1.6 * r, -r) * b.lid)
    n, m, chin = b.nose, b.pads, b.chin
    k = b.muzzle[1][0] / 43
    seam, half = dog.chin(s.p) * 1000, chin[0][2] + 3
    lips = soft(np.abs(seam - 0.6), 2.4, 1.0) * soft(s.hf, half - 3, half + 3)
    under = soft(np.abs(s.x), 2.2, 0.9) * soft(s.hu, n[0][1] - n[1][1] * 0.4, n[0][1] - n[1][1] * 0.7) * soft(seam, -1, 1) * soft(s.hf, 60, 90)
    # The corner starts where the lips end and goes up into the cheek.
    line = []
    for f in (half + 18, half + 9, half):
        near = np.flatnonzero((np.abs(seam - 0.6) < 1.6) & (np.abs(s.hf - f) < 2.5) & (s.x > chin[1][0] * 0.55))
        line += [(s.x[near].mean(), s.hu[near].mean(), f)] if len(near) else []
    x, high, f = line[-1]
    line += [(x + 7 * k, high + 5 * k, f - 7), (x + 15 * k, high + 15 * k, f - 15), (x + 20 * k, high + 28 * k, f - 21)]
    corner = land(dog.head, np.array([at(*dog.on_head(p)) for p in spline(line, 50)]))
    smile = np.linalg.norm(s.p[:, None] - corner, axis=-1).min(1) * 1000
    c = mix(c, ink, np.maximum.reduce([lips, under, soft(smile, 2.7, 1.1)]) * 0.9)
    for x, high in ((m[0][0] * 1.0, 5), (m[0][0] * 1.5, 9), (m[0][0] * 1.45, -3)):
        c = mix(c, "8a5a48", soft(np.hypot(s.x - x, s.hu - m[0][1] - high * k), 2.1, 0.9) * soft(s.hf, m[0][2] - 4, m[0][2] + 8) * 0.6)
    return c


COATS = {"dog": hound, "dog_shiba": shiba, "dog_husky": husky, "dog_boykin": boykin, "dog_golden": golden, "dog_corgi": corgi}

# Columns and rows of each part: near model, far model.
FINE = {
    "head": ((28, 24), (14, 12)),
    "body": ((24, 22), (14, 11)),
    "fore": ((14, 14), (8, 8)),
    "hind": ((14, 16), (8, 10)),
    "ear": ((12, 10), (8, 5)),
    "tail": ((12, 12), (8, 7)),
    "fringe": ((8, 21), (6, 7)),
    "jaw": ((10, 9), (6, 5)),
    "tongue": ((8, 6), (6, 3)),
}
TAIL_JOINTS = (0.05, 0.38, 0.68)


class Dog:
    def __init__(self, name):
        self.name, self.b = name, BREEDS[name]
        self.shapes()
        self.bones()

    def on_head(self, p):
        return (p[0], p[1] + self.b.head[0], p[2] + self.b.head[1])

    def shapes(self):
        b, up = self.b, self.on_head
        self.skull = join(34, ball(up((0, 0, 0)), b.skull), both(ball(up(b.cheek[0]), b.cheek[1])))
        self.muzzle = join(12, ball(up(b.muzzle[0]), b.muzzle[1]), both(ball(up(b.pads[0]), b.pads[1])))
        self.head = join(30, self.skull, self.muzzle)
        self.chin = ball(up(b.chin[0]), b.chin[1])
        trunk = join(60, ball(*b.ribs), ball(*b.rump), rod(b.ribs[0], b.rump[0], b.loin, b.loin))
        self.trunk = join(50, join(36, trunk, ball(*b.breast)), rod(*b.neck))

        def leg(joints, radii, *flesh):
            foot = joints[-1]
            w, h, l = b.paw
            paw = [ball((foot[0], h * 0.86, foot[2] - l * 0.12), (w, h, l * 0.95))]
            for x, f in ((-0.7, 0.36), (-0.25, 0.6), (0.25, 0.6), (0.7, 0.36)):
                paw.append(ball((foot[0] + w * x, h * 0.62, foot[2] + l * f), (w * 0.31, h * 0.66, l * 0.42)))
            bones = [rod(joints[i], joints[i + 1], radii[i], radii[i + 1]) for i in range(len(joints) - 2)]
            return sole(join(16, join(22, *flesh, *bones), join(4, *paw)))

        r = b.legs
        self.fore = leg(b.fore, r[:3], *([ball(*b.elbow)] if b.elbow else []))
        hip, knee = np.array(b.hind[0]), np.array(b.hind[1])
        thigh = hip * 0.62 + knee * 0.38 + [2, 0, 0]
        flesh = [ball(thigh, b.haunch)]
        if b.trouser:                 # long hair down the back of the thigh, nearly to the hock
            high, low = thigh + [-3, 4, -b.haunch[2] * 0.60], knee * 0.42 + np.array(b.hind[2]) * 0.58 + [0, 6, -r[3] * 0.72]
            flesh.append(rod(high, low, *b.trouser))
        self.hind = leg(b.hind, (r[0] * 1.1, r[1] * 1.05, r[3], r[3]), *flesh)

        s, e, w, t = b.fore
        h, k, a, j, g = b.hind
        front = b.muzzle[0][2] + b.muzzle[1][2]
        self.nets = {
            "head": Wrap(self.head, [up((0, 0, -b.skull[2] - 50)), up((0, 0, -30)), up((0, -6, 34)), up(b.muzzle[0]), up((0, b.muzzle[0][1] + 2, front + 60))]),
            "body": Wrap(
                self.trunk,
                [
                    (0, b.rump[0][1] + 6, b.rump[0][2] - b.rump[1][2] - 50),
                    (0, b.rump[0][1] + 2, b.rump[0][2] - 20),
                    (0, b.ribs[0][1] + 4, b.ribs[0][2] - 70),
                    (0, b.ribs[0][1] + 14, b.ribs[0][2] + 6),
                    b.neck[0],
                    b.neck[1],
                    up((0, 20, 14)),
                ],
            ),
            "fore": Wrap(self.fore, [(s[0], s[1] + 90, s[2]), s, e, w, (t[0], -40, t[2] - 14)], (0, 0, -1), fold=False, reach=0.13, crowd=0.3, level=True),
            "hind": Wrap(
                self.hind,
                [(h[0], h[1] + 130, h[2] - 6), tuple(thigh), tuple(knee * 0.7 + np.array(a) * 0.3 + [0, 0, -4]), a, j, (t[0], -40, g[2] - 12)],
                (0, 0, -1),
                fold=False,
                reach=0.16,
                crowd=0.3,
                level=True,
            ),
            "ear": self.ear(),
            "tail": Sweep([(*p[:4], p[3] * 0.86) for p in b.tail], locks=b.plume),
            "jaw": Wrap(self.chin, [up((0, b.chin[0][1], b.chin[0][2] + f)) for f in (-b.chin[1][2] - 40, -10, 10, b.chin[1][2] + 40)]),
        }
        c, wide = b.chin[0][1] + b.chin[1][1] * 0.55, b.chin[1][0] / 31
        rows = [(c - 4, 40, 15, 5), (c + 1, 76, 19, 5), (c, front - 32, 20, 5), (c - 9, front - 8, 19, 5), (c - 27, front, 17, 5), (c - 38, front + 1, 12, 4)]
        self.nets["tongue"] = Sweep([(*up((0, u, f)), w * wide, thick) for u, f, w, thick in rows], X, (0, 1, 0))
        if b.fringe:
            self.nets["fringe"] = Sweep(b.fringe, locks=b.locks, lens=True)
        tail = [rod(p[:3], q[:3], p[3], q[3]) for p, q in zip(b.tail, b.tail[1:])]
        self.whole = [self.head, self.trunk, both(self.fore), both(self.hind), both(self.ear_field), join(8, *tail)]

    def ear(self):
        kind, up = self.b.ear, self.on_head
        rows = [(*up(r[:3]), *r[3:]) for r in self.b.ears]
        self.ear_pivots = rows[1][:3], rows[len(rows) // 2][:3]
        if kind == "up":
            self.ear_field = join(10, *[ball(r[:3], (r[3], 20, r[4] + 3)) for r in rows])

            def hollow(p, u, q, across, out):
                a = 2 * pi * np.asarray(u)
                deep = np.clip(np.sin(a), 0, 1) * np.sin(pi * np.clip(q, 0, 1) ** 0.8)
                return p - out * (deep * rows[2][4] * 1.5 / 1000)[..., None]

            return Sweep(rows, (1, 0, 0.3), (0.3, 0, -1), fold=False, shape=hollow)
        self.ear_field = join(10, *[ball(r[:3], (r[4] + 2, 24, r[3])) for r in rows[1:]])

        def hang(p, u, q, across, out):
            a, q = 2 * pi * np.asarray(u), np.clip(q, 0, 1)
            p = p - out * (np.cos(a) ** 2 * 0.010 * np.sin(pi * q))[..., None]        # the edges turn in
            if kind == "wave":
                ripple = np.sin(q * 17 + 0.9 * np.cos(a)) * soft(q, 0.1, 0.4)
                p = p + out * (ripple * 0.0045)[..., None] + across * (np.cos(a) * np.sin(q * 20 + 0.8) * 0.004 * soft(q, 0.1, 0.4))[..., None]
            return p

        return Sweep(rows, (0, 0.12, -1), fold=False, shape=hang)

    # --- the skeleton: every bone lies straight at rest, so clips turn them in the dog's own directions ---
    def bones(self):
        b, up = self.b, self.on_head
        j = {}

        def bone(name, place, parent):
            j[name] = (at(*place), parent)

        ribs, rump = b.ribs[0], b.rump[0]
        bone("root", (0, 0, 0), None)
        bone("body", (0, (ribs[1] + rump[1]) / 2 + 6, (ribs[2] + rump[2]) / 2), "root")
        bone("hips", (0, rump[1] + 10, rump[2] + 42), "body")
        bone("chest", (0, ribs[1] + 10, ribs[2] - 66), "body")
        bone("breath", (0, ribs[1] - 6, ribs[2]), "chest")
        bone("neck", b.neck[0], "chest")
        bone("head", up((0, -b.skull[1] * 0.5, -b.skull[2] * 0.42)), "neck")
        bone("jaw", up((0, b.chin[0][1] + 14, b.chin[0][2] - b.chin[1][2] + 4)), "head")
        bone("tongue", up((0, b.chin[0][1] + 8, b.chin[0][2] - 14)), "jaw")
        self.see()
        bone("eyes", (0, self.eye_at[1] * 1000, -self.eye_at[2] * 1000 - 14), "head")
        bone("joy", up((0, 0, 0)), "head")
        middle, _, back = self.throat()
        ring = shoot(self.trunk, middle, back, 0.2) * 1000
        bone("leash_attach", (0, ring[1] + 4, -ring[2]), "neck")
        for s, side in ((1, "L"), (-1, "R")):
            flip = np.array([s, 1, 1])
            bone("ear." + side, self.ear_pivots[0] * flip, "head")
            bone("ear_tip." + side, self.ear_pivots[1] * flip, "ear." + side)
            for stem, chain, where, parent in (("front_", ("", "_lower", "_paw"), b.fore, "chest"), ("rear_", ("", "_lower", "_hock", "_paw"), b.hind, "hips")):
                for part, place in zip(chain, where):
                    bone(stem + side + part, np.array(place) * flip, parent)
                    parent = stem + side + part
        rows = self.nets["tail"].rows
        parent = "hips"
        for i, share in enumerate(TAIL_JOINTS):
            c = rows[int(share * (len(rows) - 1))] * 1000
            bone("tail%d" % i, (c[0], c[1], -c[2]), parent)
            parent = "tail%d" % i
        self.joints = j

    def throat(self):
        """The middle of the collar, the way of the neck and its back."""
        low, high = at(*self.b.neck[0]), at(*self.b.neck[1])
        way = norm(high - low)
        back = np.cross(X, way)
        return low + way * self.b.collar[0] / 1000, way, back * np.sign(back[2])

    def see(self):
        """Where the +x eye sits, and its own right, up and out."""
        side, high = self.b.eye[:2]
        middle = at(*self.on_head((0, 0, 0)))
        way = turn(yaw=-side) @ np.array([0, sin(radians(high)), -cos(radians(high))])
        self.eye_at = shoot(self.head, middle, way)
        out = slope(self.head, self.eye_at[None])[0]
        out = norm(out * [0.62, 0.35, 0.62] + [0, 0.02, -0.42])
        right = norm(X - (X @ out) * out)
        high = np.cross(out, right)
        high = high * np.sign(high[1])
        a = radians(self.b.eye[3] if len(self.b.eye) > 3 else 0)      # slanted: the outer corner stands higher
        self.eye_frame = right * cos(a) + high * sin(a), high * cos(a) - right * sin(a), out

    # --- which bone moves what ---
    def weigh(self, part, p, q, side="L"):
        b, one = self.b, np.ones(len(p))
        if part == "head":
            return {"head": one}
        if part in ("body", "fringe"):
            f = -p[:, 2] * 1000
            low, high = at(*b.neck[0]), at(*b.neck[1])
            t = (p - low) @ (high - low) / ((high - low) @ (high - low))
            neck, head = soft(t, -0.25, 0.5), soft(t, 0.8, 1.3)
            hips = soft(f, b.rump[0][2] + 92, b.rump[0][2] + 6)
            chest = soft(f, b.ribs[0][2] - 100, b.ribs[0][2] - 14)
            rest = 1 - neck
            air = 0.55 * soft(np.abs(f - b.ribs[0][2]), 105, 30)
            return {
                "hips": rest * hips, "body": rest * (1 - hips) * (1 - chest), "chest": rest * chest * (1 - air),
                "breath": rest * chest * air, "neck": neck * (1 - head), "head": neck * head,
            }
        if part in ("fore", "hind"):
            chain = ("", "_lower", "_paw") if part == "fore" else ("", "_lower", "_hock", "_paw")
            stem = ("front_" if part == "fore" else "rear_") + side
            left, out = one, {}
            for i, joint in enumerate((b.fore if part == "fore" else b.hind)[1 : len(chain)]):
                m, w = self.nets[part].q_at(joint), 0.05 if i else 0.075
                w = soft(q, m - w, m + w)
                out[stem + chain[i]] = left * (1 - w)
                left = left * w
            return out | {stem + chain[-1]: left}
        if part == "ear":
            w = soft(q, 0.3, 0.75)
            return {"ear." + side: 1 - w, "ear_tip." + side: w}
        if part == "tail":
            one, two = TAIL_JOINTS[1:]
            a, c = soft(q, one - 0.12, one + 0.12), soft(q, two - 0.12, two + 0.12)
            return {"tail0": 1 - a, "tail1": a * (1 - c), "tail2": a * c}
        return {part: one}

    # --- the net of triangles ---
    def build(self, far):
        m = Mesh()
        body, head, tail = self.trunk, self.head, self.whole[5]
        self.wrap(m, "head", far, [(body, 22), (both(self.ear_field), 14)])
        self.wrap(m, "body", far, [(both(self.fore), 26), (both(self.hind), 30), (head, 22), (tail, 16)])
        self.wrap(m, "tail", far, [(body, 16)])
        self.wrap(m, "jaw", far, [])
        self.wrap(m, "tongue", far, [])
        if self.b.fringe:
            self.wrap(m, "fringe", far, [(body, 24)])
        for part, near in (("fore", [(body, 26)]), ("hind", [(body, 30)]), ("ear", [(head, 14)])):
            for side in "LR":
                self.wrap(m, part, far, near, side)
        self.eyes(m, far)
        self.nose(m, far)
        self.collar(m, far)
        return m

    def wrap(self, m, part, far, others, side="L"):
        net, (sides, rows) = self.nets[part], self.b.fine.get(part, FINE[part])[far]
        columns = sides if net.fold else sides + 1
        q, u = np.mgrid[: rows + 1, :columns]
        q, u = (q / rows).ravel(), (u / sides).ravel()
        p = net.point(u, q)
        n = net.normal(u, q, p)
        p, n = meet(p, n, others)
        n = self.blend(part, p, n, q)
        if far:                       # fewer corners cut less off the round
            p = p + n * 0.0012
        a = np.minimum(2 * u, 2 - 2 * u) if net.fold else u
        m.add(p, n, uv(part, a, q), self.weigh(part, p, q, side), grid(rows, columns, net.fold), side == "R")

    def blend(self, part, p, n, q):
        """The long hair grows out of the body without an edge: at its root, and all over the breast, it is lit like the body."""
        if part != "fringe":
            return n
        w = np.clip(1 - np.abs(self.trunk(p)) / (0.030 + 0.080 * soft(q, 0.46, 0.26)), 0, 1)[..., None]
        return norm(n * (1 - w) + slope(self.trunk, p) * w)

    def eyes(self, m, far):
        r = self.b.eye[2] / 1000
        right, up, out = self.eye_frame
        c = self.eye_at - out * r * 0.16
        sides, rings = (8, 2) if far else (14, 4)

        def dome(x, y, lift=0.0):
            z = np.sqrt(np.clip(1 - x * x - y * y, 0, 1))
            p = c + right * x[:, None] * r * 1.03 + up * y[:, None] * r * 1.19 + out * (z * r * 0.62 + lift)[:, None]
            return p, norm(right * x[:, None] + up * y[:, None] + out * (z[:, None] * 0.9 + 0.12))

        k, i = np.mgrid[: rings + 1, :sides]
        f, t = (k / rings * pi / 2).ravel(), (i / sides * 2 * pi).ravel()
        x, y = np.sin(f) * np.cos(t), np.sin(f) * np.sin(t)
        p, n = dome(x, y)
        spots = [(-0.27, 0.36, 0.25)] if far else [(-0.27, 0.36, 0.25), (0.33, -0.28, 0.11)]
        for flip in (False, True):
            m.add(p, n, uv("eye", 0.5 + (-0.5 if flip else 0.5) * x, 0.5 - 0.5 * y), {"eyes": np.ones(len(p))}, grid(rings, sides, True), flip)
            for a, b, size in spots:          # the light is on the same side in both eyes
                a = -a if flip else a
                e = 5 if far else 10
                t = np.arange(e) / e * 2 * pi
                sx, sy = np.r_[a, a + size * np.cos(t)], np.r_[b, b + size * np.sin(t)]
                sp, sn = dome(sx, sy, 0.0007)
                fan = np.stack([np.zeros(e, int), 1 + np.arange(e), 1 + (np.arange(e) + 1) % e], -1)
                m.add(sp, sn, uv("shine", 0.5 + 0 * sx, 0.5 + 0 * sy), {"eyes": np.ones(len(sp))}, fan, flip)
            if far:
                continue
            # Eyes shut for joy: an arc that lies on the face, tiny inside the head until `happy` wants it.
            t = np.linspace(-1, 1, 9)
            width = np.sqrt(np.clip(1 - (t * 0.93) ** 2, 0, 1)) ** 0.7
            lines = []
            for w in (-1, 0, 1):
                high = (1 - t * t) * 0.78 - 0.42 + w * 0.14 * width
                q = c + right * (t * (1.02 + 0.03 * w))[:, None] * r + up * high[:, None] * r + out * 0.02
                lines.append(land(self.head, q, 0.0028 if w == 0 else 0.0006))
            p2 = np.concatenate(lines)
            m.add(p2, slope(self.head, p2), uv("ink", 0.5 + 0 * p2[:, 0], 0.5 + 0 * p2[:, 0]), {"joy": np.ones(len(p2))}, grid(2, 9, False), flip)

    def nose(self, m, far):
        c, r = at(*self.on_head(self.b.nose[0])), np.array(self.b.nose[1]) / 1000
        sides, rings = (8, 3) if far else (14, 5)
        k, i = np.mgrid[: rings + 1, :sides]
        f, t = (k / rings * 2.1).ravel(), (i / sides * 2 * pi).ravel()
        x, y, z = np.sin(f) * np.cos(t), np.sin(f) * np.sin(t), np.cos(f)
        wide = 1 + 0.2 * y - 0.1 * y * y
        tip = turn(pitch=12)
        p = c + (np.stack([x * wide, y * np.where(y > 0, 0.82, 1.0), -z], -1) * r) @ tip.T
        n = norm((np.stack([x, y, -z], -1) / r) @ tip.T)
        s = np.where(f > pi / 2, 1 / np.maximum(np.sin(f), 1e-6), 1)
        m.add(p, n, uv("nose", 0.5 + 0.5 * np.clip(x * s, -1, 1), 0.5 - 0.5 * np.clip(y * s, -1, 1)), {"head": np.ones(len(p))}, grid(rings, sides, True))

    def collar(self, m, far):
        """A band round the neck, a round tag in front."""
        middle, way, back = self.throat()
        wide = self.b.collar[1] / 1000
        sides = 12 if far else 22
        t = np.arange(sides) / sides * 2 * pi
        d = back * np.cos(t)[:, None] + X * np.sin(t)[:, None]
        p, n, a, b = [], [], [], []
        for k, (h, lift, tilt) in enumerate([(-1, 1.0, -1.2), (-0.72, 5.6, -0.45), (0.72, 5.6, 0.45), (1, 1.0, 1.2)]):
            c = middle + way * h * wide
            r = np.array([np.linalg.norm(shoot(self.trunk, c, e, 0.16) - c) for e in d]) + (0.006 if far else 0)
            p.append(c + d * (r + lift / 1000)[:, None])
            n.append(norm(d + way * tilt))
            a.append(np.minimum(t / pi, 2 - t / pi))
            b.append(np.full(sides, k / 3))
        p, n = np.concatenate(p), np.concatenate(n)
        m.add(p, n, uv("collar", np.concatenate(a), np.concatenate(b)), {"neck": np.ones(len(p))}, grid(3, sides, True))
        # The tag hangs in front, under the chin.
        e = 7 if far else 14
        front, r = shoot(self.trunk, middle, -back, 0.16), 0.0135
        hang = norm(-way * 0.5 + [0, -1, 0])
        out = norm(np.cross(X, hang))
        out = out * np.sign(out @ -back)
        c = front + out * 0.0085 + hang * (wide + r * 0.72)
        t = np.arange(e) / e * 2 * pi
        ring = X * np.cos(t)[:, None] - hang * np.sin(t)[:, None]
        rim = c + ring * r
        p = np.concatenate([[c + out * 0.0024], rim + out * 0.0014, rim - out * 0.0014])
        n = np.concatenate([[out], norm(ring * 0.5 + out), norm(ring - out * 0.4)])
        a = np.r_[0.5, 0.5 + 0.44 * np.cos(t), 0.5 + 0.5 * np.cos(t)]
        b = np.r_[0.5, 0.5 - 0.44 * np.sin(t), 0.5 - 0.5 * np.sin(t)]
        i, j = np.arange(e), (np.arange(e) + 1) % e
        faces = np.concatenate([np.stack([0 * i, 1 + i, 1 + j], -1), np.stack([1 + i, 1 + e + i, 1 + e + j], -1), np.stack([1 + i, 1 + e + j, 1 + j], -1)])
        m.add(p, n, uv("tag", a, b), {"neck": np.ones(len(p))}, faces)

    # --- the paint ---
    def paint(self):
        """Albedo. Every texel knows its place on the dog, and the coat is asked for its color there."""
        self.albedo = np.full((SIZE, SIZE, 3), 120.0)
        for part, net in self.nets.items():
            a, b = texels(part)
            u, q = (a / 2 if net.fold else a).ravel(), b.ravel()
            p = net.point(u, q)
            self.put(part, self.tint(part, p, self.blend(part, p, net.normal(u, q, p), q), u, q).reshape(*a.shape, 3))
        for part in ("collar", "eye", "nose", "tag", "shine", "ink"):
            self.put(part, getattr(self, "draw_" + part)(*texels(part)))
        return np.clip(self.albedo + 0.5, 0, 255).astype(np.uint8)

    def put(self, tile, color):
        x, y, w, h = TILES[tile]
        self.albedo[y : y + h, x : x + w] = color

    def tint(self, part, p, n, u, q):
        s = SimpleNamespace(part=part, p=p, n=n, u=u, q=q, dog=self)
        s.x, s.up, s.f = np.abs(p[:, 0]) * 1000, p[:, 1] * 1000, -p[:, 2] * 1000
        s.hu, s.hf = s.up - self.b.head[0], s.f - self.b.head[1]
        if part == "head":
            s.snout = (self.skull(p) - self.muzzle(p)) * 1000      # > 0 on the muzzle
        # Slow ripples: the edge of a marking is fur, not a line. hair: combed waves, back and down.
        if part == "fringe":
            s.rise = self.trunk(p) * 1000                          # how far it stands out of the body
        s.fur = (np.sin(s.f * 0.13 + s.up * 0.05) + np.sin(s.up * 0.17 - s.f * 0.07 + 1.3) + np.sin(s.x * 0.20 + s.f * 0.08 + 0.7)) / 3
        s.hair = 0 if part in ("jaw", "tongue") else self.combed(part, s)
        if part == "fringe":
            s.hair = np.clip(s.hair * soft(s.rise, 2, 14) + 0.5 * soft(s.rise, 2, 18), -1, 1)      # the sun bleaches its ends
        c = COATS[self.name](s)
        if part in ("jaw", "tongue"):
            return c
        if part == "head":
            deep, low = self.chin(p) * 1000, soft(n[:, 1], 0.1, -0.35)      # the inside of the mouth
            c = mix(mix(c, "4a2c2a", soft(deep, -3, -6) * low), "7a3236", soft(deep, -9, -15) * low)
        # Soft shade where parts meet, under the belly, between the legs and in the folds.
        shade = np.zeros(len(p))
        for reach, weight in ((0.010, 0.30), (0.026, 0.32), (0.055, 0.30)):
            for i, field in enumerate(self.whole):
                move = 0.12 if part == "body" and i in (2, 3) else 0.3 if part in ("fore", "hind") and i < 4 else 1.0      # legs swing
                free = np.clip(1 - field(p + n * reach) / reach, 0, 1) * move
                best = free if i == 0 else np.maximum(best, free)
            shade += weight * best
        if part in ("fore", "hind"):
            foot, (w, h, l) = getattr(self.b, part)[-1], self.b.paw
            side = (s.x - foot[0]) / w
            toes = np.max([soft(np.abs(side - k), 0.085, 0.02) for k in (-0.475, 0, 0.475)], axis=0)
            shade += toes * soft(s.up, h * 1.3, h * 0.9) * soft(s.f - foot[2], l * 0.1, l * 0.45) * 0.9
        shade = np.clip(shade, 0, 1) * {"head": 0.62, "fringe": 0.35, "ear": 0.8}.get(part, 0.9)
        c = c * (1 - shade[:, None] * np.array([0.38, 0.47, 0.50]))
        return c * (1 + (soft(n[:, 1], 0.2, 1.0) - soft(n[:, 1], -0.2, -1.0))[:, None] * 0.05)

    def combed(self, part, s):
        """Soft locks, light and dark from 1 to -1: long along the hair, narrow across it."""

        def locks(along, across):
            return np.clip((0.7 * noise(along / 85, across / 22) + 0.3 * noise(along / 50 + 9.3, across / 9) - 0.5) * 3.2, -1, 1)

        round_ = 2 * pi * s.u
        if part == "body":        # back and down along the sides, down the chest
            chest = soft(-s.n[:, 2], 0.35, 0.8)
            return locks(0.94 * s.f + 0.34 * s.up, 0.94 * s.up - 0.34 * s.f) * (1 - chest) + locks(s.up, s.x + 0.1 * s.up) * chest
        if part in ("fore", "hind"):
            return locks(s.up, round_ * 26)
        if part == "head":
            return locks(s.hf, round_ * 60)
        length = np.linalg.norm(np.diff(self.nets[part].rows[:, :3], axis=0), axis=1).sum() * 1000
        if part in ("tail", "ear"):
            return locks(s.q * length, round_ * 22 + 30 * s.q)
        return locks(round_ * 24, s.q * length + 24 * np.cos(round_))

    def draw_collar(self, a, b):
        c = mix(self.b.dye[0], self.b.dye[1], soft(np.abs(b - 0.5), 0.2, 0.5))
        stitch = soft(np.abs(((a * 26) % 1) - 0.5), 0.36, 0.26) * (soft(np.abs(b - 0.24), 0.06, 0.03) + soft(np.abs(b - 0.76), 0.06, 0.03))
        return mix(c, "fff0d2", stitch * 0.75)

    def draw_eye(self, a, b):
        x, y = a * 2 - 1, b * 2 - 1
        rim, r = np.hypot(x, y), np.hypot(x, y) / 0.91
        dark, light, glow = self.b.iris
        c = mix(dark, light, soft(r, 0.94, 0.80) * soft(r, self.b.pupil - 0.06, self.b.pupil + 0.06) * (0.35 + 0.65 * soft(y, -0.75, 0.35)))
        c = mix(c, glow, spot(x, y, 0.0, 0.60, 0.52, 0.24, 0.1) * 0.8 * soft(r, self.b.pupil - 0.04, self.b.pupil + 0.1))
        return mix(mix(c, dark, soft(r, 0.86, 0.96)), self.b.rim, soft(rim, 0.90, 0.97) * 0.85)

    def draw_nose(self, a, b):
        x, y = np.abs(a * 2 - 1), b * 2 - 1
        c = mix(self.b.nose_ink[0], self.b.nose_ink[1], soft(y, 0.3, -0.9) * 0.8)
        c = mix(c, self.b.nose_ink[2], spot(x, y, 0.42, 0.20, 0.25, 0.20, 0.3) * 0.9)
        c = mix(c, self.b.nose_ink[2], soft(x, 0.075, 0.03) * soft(y, 0.25, 0.5) * 0.8)
        return mix(c, "e9cdbf", spot(a * 2 - 1, y, -0.20, -0.52, 0.30, 0.15, 0.1) * 0.62)

    def draw_tag(self, a, b):
        x, y = np.abs(a * 2 - 1), b * 2 - 1
        c = mix("f2c65a", "c58a2f", soft(np.hypot(x, y), 0.62, 0.98))
        if self.name == "dog_boykin":        # the crescent of the South Carolina flag
            moon = soft(np.hypot(a * 2 - 1, y), 0.50, 0.44) * soft(np.hypot(a * 2 - 1.12, y + 0.20), 0.36, 0.42)
            return mix(c, "7d5a1e", moon * 0.9)
        heart = soft(np.hypot(x - 0.17, y + 0.10), 0.25, 0.20)
        heart = np.maximum(heart, soft(x + np.abs(y - 0.10) * 0.95, 0.42, 0.36) * soft(y, -0.12, -0.02))
        return mix(c, "a8622c", heart * 0.85)

    def draw_shine(self, a, b):
        return mix("fffaec", "fffaec", a)

    def draw_ink(self, a, b):
        return mix("35211f", "35211f", a)


def grid(rows, columns, closed):
    """Two triangles for each field of a net, one at a pole."""
    faces = []
    for k in range(rows):
        for i in range(columns if closed else columns - 1):
            a, b = k * columns + i, k * columns + (i + 1) % columns
            c, d = a + columns, b + columns
            faces += [(a, c, b), (b, c, d)] if (k + i) % 2 else [(a, c, d), (a, d, b)]
    return np.array(faces)


class Mesh:
    def __init__(self):
        self.p, self.n, self.uv, self.w, self.f, self.count = [], [], [], [], [], 0

    def add(self, p, n, uvs, weights, faces, flip=False):
        a, b, c = p[faces].transpose(1, 0, 2)
        cross = np.cross(b - a, c - a)
        size = np.linalg.norm(cross, axis=1)
        faces, cross = faces[size > 1e-10], cross[size > 1e-10]
        if (cross * n[faces].sum(1)).sum() < 0:
            faces = faces[:, ::-1]
        if flip:
            p, n, faces = p * [-1, 1, 1], n * [-1, 1, 1], faces[:, ::-1]
        self.p.append(p)
        self.n.append(n)
        self.uv.append(uvs)
        self.w += [(weights, len(p))]
        self.f.append(faces + self.count)
        self.count += len(p)

    def done(self, names):
        """Points, normals, uv, joints, weights, triangles. Corners nobody uses are left out."""
        p, n, t, f = (np.concatenate(v) for v in (self.p, self.n, self.uv, self.f))
        w = np.zeros((self.count, len(names)))
        k = 0
        for weights, size in self.w:
            for name, value in weights.items():
                w[k : k + size, names.index(name)] += value
            k += size
        used = np.unique(f)
        new = np.zeros(self.count, int)
        new[used] = np.arange(len(used))
        w = w[used]
        joints = np.argsort(-w, axis=1, kind="stable")[:, :4]
        weights = np.take_along_axis(w, joints, 1)
        joints = np.where(weights > 0, joints, 0)
        return p[used], norm(n[used]), t[used], joints, weights / weights.sum(1, keepdims=True), new[f]


# --- moving -------------------------------------------------------------------------------------------------------
# A clip is a function of the time that sets up a Pose. What a dog does with its head and tail is written as moves and
# holds (glide), the rest are a few waves.
LEGS = ("front_L", "front_R", "rear_L", "rear_R")
WAG = 2 * pi / 17        # seconds: the game's own wag while she strokes a dog (dog_joy.gd) has the same beat


def wave(t, period, late=0.0):
    return sin(2 * pi * (t / period - late))


def glide(t, *keys):
    """Rests on a value and moves softly to the next one: (second, value) ..."""
    for (a, v), (b, w) in zip(keys, keys[1:]):
        if t <= b:
            s = min(max((t - a) / (b - a), 0), 1)
            return v + (w - v) * s * s * (3 - 2 * s)
    return keys[-1][1]


def while_(t, start, end, edge=0.2):
    """1 between start and end, with soft edges."""
    return glide(t, (start - edge / 2, 0), (start + edge / 2, 1)) * glide(t, (end - edge / 2, 1), (end + edge / 2, 0))


def burst(t, start, end, rate):
    """A wag that comes and goes: rate per second."""
    return sin(2 * pi * rate * (t - start)) * while_(t, start, end, 0.4)


def blink(t, *moments):
    return 1 - 0.93 * max(max(0.0, 1 - max(0.0, abs(t - m) - 0.03) / 0.07) for m in moments)


class Pose:
    """turns: degrees (pitch, yaw, roll) against the parent bone; aims: the same against the ground; moves: millimetres;
    sizes; feet: where the ball of each foot is (x to its own side, up, forward), pitch and yaw of the paw.
    hocks: pitch of the metatarsus where it does not simply follow the thigh. knees: how far they point outwards."""

    def __init__(self, dog):
        b = dog.b
        self.turns, self.aims, self.moves, self.sizes, self.hocks, self.knees = {}, {}, {}, {}, {}, {}
        self.feet = {leg: [*(b.fore if leg[0] == "f" else b.hind)[-1], 0.0, 0.0] for leg in LEGS}

    def pair(self, bone, pitch=0, yaw=0, roll=0):
        """Both ears or both legs, mirrored; yaw and roll as for the +x side."""
        self.turns[bone % "L"], self.turns[bone % "R"] = (pitch, yaw, roll), (pitch, -yaw, -roll)


def bend(start, end, first, second, pole):
    """Where the joint between two bones is, bent towards pole, and how much the leg is too short."""
    d = end - start
    far = np.linalg.norm(d)
    reach, way = min(far, (first + second) * 0.9995), d / far
    along = (first**2 - second**2 + reach**2) / (2 * reach)
    side = norm(pole - (pole @ way) * way)
    return start + way * along + side * np.sqrt(max(first**2 - along**2, 0)), far - reach


def lay(rest, now, hinge_rest, hinge):
    """The turn that brings a bone from its place at rest to now, without a twist."""

    def frame(v, h):
        v = v / np.linalg.norm(v)
        h = norm(h - (h @ v) * v)
        return np.stack([h, v, np.cross(h, v)], 1)

    return frame(now, hinge) @ frame(rest, hinge_rest).T


def hinge(way, pole):
    h = norm(np.cross(way, pole))
    return h * (1 if h[0] >= 0 else -1)


class Mover:
    """Turns the poses of a dog into tracks."""

    def __init__(self, dog):
        self.dog, self.b, self.joints = dog, dog.b, dog.joints
        self.leg = dog.b.hind[0][1] / 286      # sizes that go with the length of the legs, 1 for the hound
        self.short = 0.0                       # by how much a leg was ever too short
        self.drops, self.lows = {}, {}
        self.rolls = {kind: self.roll(kind) for kind in ("fore", "hind")}
        for name, seconds in (("walk", self.b.walk), ("trot", self.b.trot)):
            self.drops[name] = self.crouch(name, seconds)

    def roll(self, kind):
        """For every pitch of a paw from -90 to 30 degrees: how far its ball goes up, so that no toe is under the ground."""
        q, u = (a.ravel() for a in np.mgrid[0.6:1:40j, 0:1:48j])
        p = self.dog.nets[kind].point(u, q)
        paw = self.dog.weigh(kind, p, q, "L")[("front" if kind == "fore" else "rear") + "_L_paw"] > 0.9
        sole = p[paw] - at(*getattr(self.b, kind)[-1])
        return [max(0.0, -(sole @ turn(pitch).T)[:, 1].min() * 1000) for pitch in range(-90, 31, 3)]

    def tilt(self, foot, leg, pitch):
        foot[1] += np.interp(pitch, range(-90, 31, 3), self.rolls["fore" if leg[0] == "f" else "hind"])
        foot[3] = pitch

    def crouch(self, name, seconds):
        """How far the body comes down for this gait, so that no leg is too short."""
        for drop in range(0, 90, 2):
            self.drops[name], self.short = drop, 0.0
            for i in range(24):
                pose = Pose(self.dog)
                getattr(self, name)(pose, seconds * i / 24)
                self.solve(pose)
            if self.short < 0.0006:
                break
        return drop

    # --- from a pose to bones ---
    def trunk(self, pose):
        turned, stands = {"root": np.eye(3)}, {"root": np.zeros(3)}
        for name, (place, parent) in self.joints.items():
            if parent is None or name.startswith(("front_", "rear_")):
                continue
            up = turned[parent]
            stands[name] = stands[parent] + up @ (place - self.joints[parent][0] + at(*pose.moves.get(name, (0, 0, 0))))
            turned[name] = turn(*pose.aims[name]) if name in pose.aims else up @ turn(*pose.turns.get(name, (0, 0, 0)))
        return turned, stands

    def solve(self, pose):
        turned, stands = self.trunk(pose)
        for leg in LEGS:
            kind, side = leg.split("_")
            flip = np.array([1.0 if side == "L" else -1.0, 1, 1])
            x, up, fwd, pitch, yaw = pose.feet[leg]
            foot, paw = at(x, up, fwd) * flip, turn(pitch, yaw * flip[0])
            if kind == "front":
                s, e, w, t = (at(*j) * flip for j in self.b.fore)
                root = self.start(leg, pose, turned, stands)
                wrist = foot - paw @ (t - w)
                pole = np.array([pose.knees.get(leg, 0.0) * flip[0], 0, 1.0])
                elbow, short = bend(root, wrist, np.linalg.norm(e - s), np.linalg.norm(w - e), pole)
                now, rest = hinge(wrist - root, pole), hinge(w - s, np.array([0, 0, 1.0]))
                turned[leg], turned[leg + "_lower"] = lay(e - s, elbow - root, rest, now), lay(w - e, wrist - elbow, rest, now)
            else:
                h, k, a, j, t = (at(*j) * flip for j in self.b.hind)
                root = self.start(leg, pose, turned, stands)
                heel = foot - paw @ (t - j)
                pole = np.array([pose.knees.get(leg, 0.0) * flip[0], 0, -1.0])
                straight = np.array([0, 0, -1.0])
                if leg in pose.hocks:
                    hock = turn(pose.hocks[leg], yaw * flip[0])
                    ankle = heel - hock @ (j - a)
                    knee, short = bend(root, ankle, np.linalg.norm(k - h), np.linalg.norm(a - k), pole)
                    now, rest = hinge(ankle - root, pole), hinge(a - h, straight)
                    turned[leg], turned[leg + "_lower"] = lay(k - h, knee - root, rest, now), lay(a - k, ankle - knee, rest, now)
                    turned[leg + "_hock"] = hock
                else:         # thigh and metatarsus stay parallel, as they do in a walking dog
                    one, two = (k - h) + (j - a), a - k
                    knee, short = bend(root, heel, np.linalg.norm(one), np.linalg.norm(two), pole)
                    now, rest = hinge(heel - root, pole), hinge(j - h, straight)
                    turned[leg] = turned[leg + "_hock"] = lay(one, knee - root, rest, now)
                    turned[leg + "_lower"] = lay(two, heel - knee, rest, now)
            turned[leg + "_paw"] = paw
            self.short = max(self.short, short)
        return turned, stands

    def start(self, leg, pose, turned, stands):
        parent = self.joints[leg][1]
        return stands[parent] + turned[parent] @ (self.joints[leg][0] - self.joints[parent][0] + at(*pose.moves.get(leg, (0, 0, 0))))

    def settle(self, pose, hips, shoulders, forward):
        """Pitch and place the body so that the hip joints are `hips` and the shoulder joints `shoulders` above the
        ground (or as high as 64 degrees allow), the shoulders at `forward`."""
        sway = pose.moves.get("body", (0, 0, 0))
        _, yaw, roll = pose.turns.get("body", (0, 0, 0))

        def ends(pitch):
            pose.turns["body"], pose.moves["body"] = (pitch, yaw, roll), (0, 0, 0)
            turned, stands = self.trunk(pose)
            f, r = (sum(self.start(k % s, pose, turned, stands) for s in "LR") / 2 * 1000 for k in ("front_%s", "rear_%s"))
            return f, r

        low, high = -40.0, 64.0
        for _ in range(24):
            middle = (low + high) / 2
            f, r = ends(middle)
            low, high = (middle, high) if f[1] - r[1] < shoulders - hips else (low, middle)
        f, r = ends(middle)
        pose.moves["body"] = (sway[0], hips - r[1] + sway[1], forward + f[2] + sway[2])
        return forward + f[2] - r[2]             # how far forward the hips are

    def record(self, seconds, rate, scene):
        """The tracks of a clip. The first and the last moment are the same."""
        times = np.linspace(0, seconds, max(2, round(seconds * rate)) + 1)
        names = [n for n in self.joints if n not in STILL]
        turns, moves, sizes = {n: [] for n in names}, {n: [] for n in MOVING}, {n: [] for n in SIZED}
        for t in times:
            pose = Pose(self.dog)
            scene(pose, 0.0 if t == times[-1] else float(t))
            turned, _ = self.solve(pose)
            for n in names:
                turns[n].append(turned[self.joints[n][1]].T @ turned[n])
            for n in MOVING:
                place, parent = self.joints[n]
                moves[n].append(place - self.joints[parent][0] + at(*pose.moves.get(n, (0, 0, 0))))
            for n in SIZED:
                sizes[n].append(np.broadcast_to(np.asarray(pose.sizes.get(n, HIDDEN.get(n, 1.0)), float), 3))
        tracks = []
        for n in names:
            q = quaternions(np.array(turns[n]))
            if np.abs(q[:, :3]).max() < 0.0015:
                q = quaternions(np.array(turns[n]) @ turn(0.25))
            tracks.append((n, "rotation", q))
        for n in MOVING:
            v = np.array(moves[n])
            rest = self.joints[n][0] - self.joints[self.joints[n][1]][0]
            tracks.append((n, "translation", v + (0.0003 if np.abs(v - rest).max() < 0.0002 else 0)))
        for n in SIZED:
            v = np.array(sizes[n])
            tracks.append((n, "scale", v + (0.002 if np.abs(v - HIDDEN.get(n, 1.0)).max() < 0.0015 else 0)))
        return times, tracks

    # --- the clips ---
    def clips(self):
        b = self.b
        return {
            "idle": self.record(6.0, 15, self.idle),
            "walk": self.record(b.walk, 30, self.walk),
            "trot": self.record(b.trot, 30, self.trot),
            "sit": self.record(8.0, 15, self.sit),
            "eat": self.record(4.0, 15, self.eat),
            "happy": self.record(8 * WAG, 30, self.happy),
            "lie": self.record(8.0, 15, self.lie),
        }

    def step(self, pose, leg, phase, duty, reach, lift, closer):
        """One foot: on the ground for `duty` of the time, going back as fast as the ground, then forward through the air."""
        foot = pose.feet[leg]
        front = leg[0] == "f"
        if phase < duty:
            s = phase / duty
            place, high = 1 - 2 * s, 0.0
            pitch = 9 * max(0, 1 - s / 0.16) - (34 if front else 26) * max(0, (s - 0.74) / 0.26) ** 1.5
        else:
            s = (phase - duty) / (1 - duty)
            m = -2 * (1 - duty) / duty * 0.7
            place = -(2 * s**3 - 3 * s**2 + 1) + (s**3 - 2 * s**2 + s) * m + (3 * s**2 - 2 * s**3) + (s**3 - s**2) * m
            high = lift * sin(pi * s**0.85) ** 1.2
            pitch = glide(s, (0, -34), (0.34, -82), (0.85, 14), (1, 9)) if front else glide(s, (0, -26), (0.34, -52), (0.85, 14), (1, 9))
        foot[0] *= closer
        foot[1] += high
        foot[2] += place * reach - (6 if front else 0) * self.leg
        self.tilt(foot, leg, pitch)
        if front:             # the shoulder blade swings with the leg
            pose.moves[leg] = (0, -7 * self.leg * abs(place), 0.30 * place * reach)

    def ears(self, pose, lift=0.0, back=0.0, turn_l=0.0, turn_r=0.0):
        """lift: hanging ears fly up and out, upright ears lean out. back: laid back. turn_l, turn_r: one ear listens."""
        if self.b.ear == "up":
            for side, s, listen in (("L", 1, turn_l), ("R", -1, turn_r)):
                pose.turns["ear." + side] = (back * 0.8, s * (back * 0.9 - listen), -s * (lift * 0.4 + back * 0.35))
                pose.turns["ear_tip." + side] = (back * 0.25 + lift * 0.3, 0, 0)
        else:
            for side, s, listen in (("L", 1, turn_l), ("R", -1, turn_r)):
                pose.turns["ear." + side] = (-back * 0.5, 0, s * (lift + listen * 0.5))
                pose.turns["ear_tip." + side] = (-back * 0.4, 0, s * (lift * 0.7 + listen * 0.3))

    def tail(self, pose, wag, pitch=0.0, late=0.0, share=(1.0, 0.7, 0.55), curl=0.0):
        """wag(late) gives degrees to the side; every part of the tail comes a little later than the one before."""
        for i in range(3):
            pose.turns["tail%d" % i] = (pitch if i == 0 else curl, wag(late + 0.07 * i) * share[i], 0)

    def low_tail(self, pose, wag, clip):
        """The tail lies behind a sitting or lying dog and sweeps over the ground; a curled one stays curled."""
        if clip not in self.lows:
            self.lows[clip] = self.tail_down(pose)
        down = self.lows[clip]
        for i in range(3):
            pose.turns["tail%d" % i] = (down if i == 0 else -down * 0.12, 0, 0)
        for i, share in enumerate((1.0, 0.45, 0.4)):
            pose.turns["tail%d" % i] = (*pose.turns["tail%d" % i][:1], wag(0.06 * i) * share, 0)

    def tail_down(self, pose):
        """How far a tail comes down until it touches the ground; a curled one only a little."""
        rows = self.dog.nets["tail"].rows[60::20]
        bones = ["tail%d" % (np.array(TAIL_JOINTS) <= s).nonzero()[0][-1] for s in np.linspace(0.2, 1, len(rows))]
        thick = rows[:, 3] + (self.b.plume[1] * 0.0006 if self.b.plume else 0)
        for down in range(self.b.rest_tail or 84, -80, -2):
            for i in range(3):
                pose.turns["tail%d" % i] = (down if i == 0 else -down * 0.12, 0, 0)
            turned, stands = self.trunk(pose)
            high = [(stands[n] + turned[n] @ (r[:3] - self.joints[n][0]))[1] for n, r in zip(bones, rows)]
            if (np.array(high) - thick).min() > 0:
                break
        return down

    def pant(self, pose, open_, t, rate=3.4):
        """Mouth open, tongue out, quick breath. open_: 0 to 1."""
        quick = sin(2 * pi * rate * t) * open_
        pose.turns["jaw"] = (-15 * open_ - 1.8 * quick, 0, 0)
        pose.sizes["tongue"] = max(0.012, open_)
        return quick

    def gait(self, pose, t, period, duty, starts, lift, drop, speed):
        reach = speed * period * duty / 2
        for leg, start in starts.items():
            self.step(pose, leg, (t / period - start) % 1, duty, reach, lift, self.b.narrow)
        pose.moves["body"] = (0, -drop, 0)

    def walk(self, pose, t):
        T, k = self.b.walk, self.leg
        self.gait(pose, t, T, 0.60, {"rear_L": 0.0, "front_L": 0.25, "rear_R": 0.5, "front_R": 0.75}, 30 * k, self.drops["walk"], 1200)
        c = lambda late, n=1: cos(2 * pi * n * (t / T - late))
        pose.turns["body"] = (1.3 * c(0.05, 2), 0, 0)
        pose.moves["body"] = (3.5 * k * c(0.30), pose.moves["body"][1] + 1.5 * k * c(0.18, 2), 0)
        pose.turns["hips"] = (0, 4.5 * c(0.02), 3.0 * c(0.30))
        pose.turns["chest"] = (0, 3.5 * c(0.27), 2.2 * c(0.55))
        pose.aims["neck"] = (-7 + 2.2 * c(0.09, 2), 1.6 * c(0.30), 0)
        pose.aims["head"] = (-1 + 2.6 * c(0.14, 2), 2.0 * c(0.36), 1.2 * c(0.6))
        self.ears(pose, lift=5 + 4 * c(0.26, 2), back=4 + 3 * c(0.2, 2))
        self.tail(pose, lambda late: 17 * c(0.10 + late), curl=2 * c(0.3, 2))
        pose.sizes["eyes"] = 1.0

    def trot(self, pose, t):
        T, k = self.b.trot, self.leg
        self.gait(pose, t, T, 0.40, {"front_L": 0.0, "rear_R": 0.02, "front_R": 0.5, "rear_L": 0.52}, 46 * k, self.drops["trot"], 2400)
        c = lambda late, n=1: cos(2 * pi * n * (t / T - late))
        bounce = -c(0.20, 2)                     # lowest in the middle of each step, highest in the air
        pose.moves["body"] = (0, pose.moves["body"][1] + 13 * k * bounce, 0)
        pose.turns["body"] = (1.6 * c(0.05, 2), 0, 0)
        pose.turns["hips"] = (0, 4 * c(0.52), 2.5 * c(0.72))
        pose.turns["chest"] = (0, 3 * c(0.0), 2 * c(0.2))
        pose.aims["neck"] = (-2 + 2.5 * c(0.32, 2), 0, 0)
        pose.aims["head"] = (3 + 2.5 * c(0.38, 2), 0, 1.6 * c(0.25))
        self.ears(pose, lift=17 - 15 * c(0.33, 2), back=9 + 6 * c(0.3, 2))
        self.tail(pose, lambda late: 13 * c(0.10 + late), pitch=-4 + 5 * c(0.34, 2), curl=6 * c(0.42, 2))
        self.pant(pose, 0.75, 0)
        pose.turns["tongue"] = (4 * c(0.4, 2), 0, 0)

    def breathe(self, pose, t, period, much=1.0):
        a = 0.5 - 0.5 * cos(2 * pi * t / period)
        pose.sizes["breath"] = (1 + 0.030 * much * a, 1 + 0.022 * much * a, 1 + 0.010 * much * a)
        return a

    def idle(self, pose, t):
        k = self.leg
        air = self.breathe(pose, t, 3.0)
        shift = glide(t, (0, -1), (2.6, -1), (3.3, 1), (5.3, 1), (6, -1))
        pose.moves["body"] = (7 * k * shift, -3 * k + 1.5 * air, 0)
        pose.turns["body"] = (0, 0, -1.0 * shift)
        pose.turns["hips"] = (0, 1.5 * shift, 2.2 * shift)
        pose.turns["chest"] = (0.4 * air, 0, 0)
        yaw = glide(t, (0, 0), (0.9, 0), (1.35, 30), (2.45, 30), (2.9, -18), (3.8, -18), (4.25, 0), (6, 0))
        nose = glide(t, (0, 0), (4.3, 0), (4.6, 15), (5.35, 15), (5.75, 0), (6, 0))
        sniff = 1.6 * sin(2 * pi * 5 * t) * while_(t, 4.6, 5.35)
        pose.aims["neck"] = (0.35 * nose + 0.5 * air, 0.35 * yaw, 0)
        pose.aims["head"] = (1 + nose + sniff, yaw, glide(t, (0, 0), (1.6, 0), (1.9, 8), (2.4, 8), (2.75, 0), (6, 0)))
        self.ears(pose, lift=2, turn_l=16 * while_(t, 1.0, 1.35, 0.12), turn_r=16 * while_(t, 3.3, 3.6, 0.12) + 12 * while_(t, 4.9, 5.1, 0.1))
        self.tail(pose, lambda late: 13 * sin(2 * pi * (1.5 * t - late)))
        pose.sizes["eyes"] = (1, blink(t, 0.8, 2.7, 4.2), 1)

    def sit(self, pose, t):
        b, k = self.b, self.leg
        air = self.breathe(pose, t, 2.0)
        open_ = glide(t, (0, 1), (1.6, 1), (1.85, 0), (5.9, 0), (6.2, 1), (8, 1))
        quick = self.pant(pose, open_, t, 3.5)
        wag = lambda late: 26 * burst(t - late, 0.3, 1.7, 3.2) + 32 * burst(t - late, 4.1, 5.9, 3.4) + 20 * burst(t - late, 6.6, 7.7, 3.0)
        self.seated(pose, 1.2 * air + 0.8 * quick)
        pose.turns["hips"] = (pose.turns["hips"][0], 0.10 * wag(0), 0)
        yaw = glide(t, (0, 0), (1.9, 0), (2.3, -36), (3.3, -36), (3.8, 40), (5.7, 40), (6.2, 0), (8, 0))
        nose = glide(t, (0, 2), (1.9, 2), (2.3, -3), (3.3, -3), (3.8, 17), (5.7, 17), (6.2, 2), (8, 2))
        tilt = glide(t, (0, 0), (4.2, 0), (4.5, 13), (5.3, 13), (5.6, 0), (8, 0))
        pose.aims["neck"] = (15 + 0.3 * nose, 0.4 * yaw, 0)
        pose.aims["head"] = (nose + 0.7 * quick, yaw, tilt)
        self.ears(pose, lift=2 + quick, turn_l=18 * while_(t, 4.25, 4.55, 0.12), turn_r=18 * while_(t, 2.5, 2.85, 0.12))
        self.low_tail(pose, wag, "sit")
        pose.sizes["eyes"] = (1, blink(t, 1.0, 2.0, 3.6, 6.0, 7.2), 1)

    def seated(self, pose, breath=0.0):
        """Bottom on the ground, front legs nearly straight, hocks flat, knees a little out."""
        b, k = self.b, self.leg
        front = b.fore[-1][2] - 34 * k
        pose.turns["hips"], pose.turns["chest"] = (10, 0, 0), (-8, 0, 0)
        pose.moves["body"] = (0, breath, 0)
        hips = self.settle(pose, b.rump[1][1] * 1.13, b.fore[0][1] - 5 * k, front - 8 * k)
        for leg in LEGS:
            foot = pose.feet[leg]
            if leg[0] == "f":
                foot[2], foot[4] = front, -5
            else:
                foot[0], foot[2], foot[4] = foot[0] + 24 * k, hips + 86 * k, -20
                pose.hocks[leg], pose.knees[leg] = 68, 0.55

    def eat(self, pose, t):
        """Sniffs, nibbles, looks up once and licks its nose."""
        b, k = self.b, self.leg
        self.breathe(pose, t, 2.0)
        up = glide(t, (0, 0), (2.5, 0), (2.9, 1), (3.4, 1), (3.9, 0), (4, 0))
        chew = sin(2 * pi * 3.5 * t) * (1 - while_(t, 2.55, 2.9)) * (1 - while_(t, 3.5, 3.95))
        low = 1 - 0.75 * up
        pose.turns["chest"] = (-7 * low, 0, 0)
        for leg in ("front_L", "front_R"):
            pose.feet[leg][2] += (16 if leg[-1] == "L" else -10) * k
            pose.knees[leg] = 0.25
        pose.moves["body"] = (0, 0, 3 * k * sin(2 * pi * t / 2) * low)
        self.settle(pose, b.hind[0][1] - 4 * k, b.fore[0][1] - 44 * k * low, b.fore[0][2] + 6 * k * low)
        down = self.reach_down(pose, 34)
        pose.aims["neck"] = (-down * low, 5 * sin(2 * pi * t / 2) * low, 0)
        pose.aims["head"] = (-0.62 * down * low + 2.5 * chew + 6 * up, 7 * sin(2 * pi * t / 2 - 0.6) * low + 14 * up, 0)
        pose.turns["jaw"] = (-5 - 5 * chew if up < 0.5 else -7 - 5 * chew, 0, 0)
        pose.sizes["tongue"] = max(0.012, while_(t, 3.0, 3.35, 0.2))
        self.ears(pose, lift=3 + 2 * chew, back=-6 * low)
        self.tail(pose, lambda late: 14 * sin(2 * pi * (1.5 * t - late)))
        pose.sizes["eyes"] = (1, blink(t, 1.2, 2.6, 3.6), 1)

    def reach_down(self, pose, height):
        """How far the neck bends until the nose is `height` above the ground."""
        nose = at(*self.dog.on_head(self.b.nose[0])) - self.joints["head"][0]
        for down in range(20, 104, 2):
            pose.aims["neck"], pose.aims["head"] = (-down, 0, 0), (-0.62 * down, 0, 0)
            turned, stands = self.trunk(pose)
            if (stands["head"] + turned["head"] @ nose)[1] * 1000 < height:
                break
        return down

    def happy(self, pose, t):
        """For stroking: the whole body wags, the front paws dance, eyes shut for joy."""
        b, k, beat = self.b, self.leg, t / WAG
        self.breathe(pose, t, WAG * 2)
        w = lambda late=0.0: sin(2 * pi * (beat - late))
        joy = glide(beat, (0, 0), (2.1, 0), (2.35, 1), (6.7, 1), (6.95, 0), (8, 0))
        tap = {"front_L": max(while_(beat, 0.15, 0.85, 0.3), while_(beat, 2.15, 2.85, 0.3), while_(beat, 5.15, 5.85, 0.3)),
               "front_R": max(while_(beat, 1.15, 1.85, 0.3), while_(beat, 3.15, 3.85, 0.3), while_(beat, 6.15, 6.85, 0.3))}
        for leg, up in tap.items():
            pose.feet[leg][1] += 38 * k * up
            pose.feet[leg][2] += 10 * k * up
            self.tilt(pose.feet[leg], leg, -52 * up)
        lean = tap["front_R"] - tap["front_L"]            # the weight goes over the other paw
        for leg, s in (("rear_L", 1), ("rear_R", -1)):    # the hind feet stand wide and follow a little
            pose.feet[leg][0] += 10 * k
            self.tilt(pose.feet[leg], leg, -9 * max(0, s * w(0.05)))
        pose.moves["body"] = (9 * k * lean, -9 * k + 3 * k * sin(4 * pi * beat), 0)
        pose.turns["body"] = (2, -3 * w(), 2.0 * lean)
        pose.turns["hips"] = (-2, 12 * w(), 4 * w(0.1))
        pose.turns["chest"] = (0, -5 * w(), 0)
        pose.aims["neck"] = (6, -2 * w(0.1), 0)
        pose.aims["head"] = (9 + 5 * joy + 1.8 * sin(4 * pi * beat), 5 * sin(pi * beat / 2), 8 * sin(pi * beat / 2 - 0.5))
        self.ears(pose, lift=6 + 5 * sin(4 * pi * beat - 0.8), back=16 + 8 * joy)
        self.tail(pose, lambda late: 30 * sin(2 * pi * (beat - late)), pitch=-3, share=(1.0, 0.8, 0.7))
        self.pant(pose, 1.0, beat / 2, 2)
        shut = joy > 0.5
        pose.sizes["joy"] = 1.0 if shut else 0.012
        pose.sizes["eyes"] = 0.02 if shut else (1, max(0.08, 1 - 2 * joy) * blink(beat, 7.6), 1)

    def lie(self, pose, t):
        """Down like a sphinx, slow breath, a short doze; the tail taps when it wakes up."""
        b, k = self.b, self.leg
        air = self.breathe(pose, t, 4.0, 1.3)
        s, e, w, ball_ = (np.array(j, float) for j in b.fore)
        slide = 46 * k + 0.10 * (b.ribs[0][2] - b.rump[0][2])
        shoulders = s[1] - (b.ribs[0][1] - b.ribs[1][1]) - 3
        hips_up = b.hind[0][1] - (b.rump[0][1] - b.rump[1][1]) - 3
        pose.moves["body"] = (0, 1.5 * air, 0)
        for leg in ("front_L", "front_R"):
            pose.moves[leg] = (3 * k, 0, slide)
        hips = self.settle(pose, hips_up, shoulders, s[2] + slide)
        # Elbow on the ground, forearm flat, the paw at its end.
        elbow = s[2] + slide - sqrt(max(np.linalg.norm(e - s) ** 2 - (shoulders - b.legs[1]) ** 2, 100))
        paw = turn(16) @ (at(*ball_) - at(*w)) * 1000
        wrist = elbow + sqrt(np.linalg.norm(w - e) ** 2 - (-paw[1] - b.legs[1]) ** 2)
        for leg in LEGS:
            foot = pose.feet[leg]
            if leg[0] == "f":
                foot[2], foot[3], foot[4] = wrist - paw[2] - 3, 16, 3
                pose.knees[leg] = 0.35
            else:
                foot[0], foot[2], foot[4] = foot[0] + 26 * k, hips + 30 * k, -14
                pose.hocks[leg], pose.knees[leg] = 70, 0.8
        sleepy = glide(t, (0, 0), (1.6, 0.15), (3.6, 1), (4.7, 1), (5.0, 0), (8, 0))
        yaw = glide(t, (0, 6), (4.8, 6), (5.2, -24), (6.6, -24), (7.2, 6), (8, 6))
        pose.aims["neck"] = (4 - 9 * sleepy + 0.6 * air, 0.4 * yaw, 0)
        pose.aims["head"] = (1 - 11 * sleepy + 0.8 * air + 4 * while_(t, 5.0, 6.6, 0.4), yaw, 0)
        self.ears(pose, lift=1, back=5 * sleepy, turn_l=16 * while_(t, 4.75, 5.1, 0.14), turn_r=14 * while_(t, 6.2, 6.45, 0.12))
        wag = lambda late: 24 * (burst(t - late, 5.1, 6.7, 2.2) + 0.7 * burst(t - late, 0.5, 1.2, 1.8))
        self.low_tail(pose, wag, "lie")
        shut = 1 - 0.93 * glide(sleepy, (0.3, 0), (0.95, 1))
        pose.sizes["eyes"] = (1, min(shut, blink(t, 0.9, 5.3, 7.4)), 1)


STILL = {"root", "leash_attach", "breath", "eyes", "joy"}
MOVING = ("body", "front_L", "front_R")
SIZED = ("breath", "eyes", "joy", "tongue")
HIDDEN = {"tongue": 0.01, "joy": 0.01}      # so small at rest that nobody sees them


def quaternions(r):
    w = np.sqrt(np.maximum(1 + r[:, 0, 0] + r[:, 1, 1] + r[:, 2, 2], 1e-9)) / 2
    q = np.stack([r[:, 2, 1] - r[:, 1, 2], r[:, 0, 2] - r[:, 2, 0], r[:, 1, 0] - r[:, 0, 1], 4 * w * w], -1) / (4 * w[:, None])
    q = q / np.linalg.norm(q, axis=1, keepdims=True)
    for i in range(1, len(q)):
        if q[i] @ q[i - 1] < 0:
            q[i] = -q[i]
    return q


# --- the file -----------------------------------------------------------------------------------------------------


def save(path, dog, far, clips):
    names = list(dog.joints)
    p, n, t, joints, weights, faces = dog.build(far).done(names)
    data, views, accessors = bytearray(), [], []

    def add(values, kind, dtype="<f4", bounds=False):
        a = np.ascontiguousarray(values, dtype)
        assert np.isfinite(a).all()
        views.append({"buffer": 0, "byteOffset": len(data), "byteLength": a.nbytes})
        data.extend(a.tobytes())
        data.extend(bytes(-len(data) % 4))
        item = {"bufferView": len(views) - 1, "componentType": {"<f4": 5126, "<u2": 5123, "u1": 5121}[dtype], "count": len(a), "type": kind}
        if bounds:
            item.update(min=np.atleast_1d(a.min(0)).tolist(), max=np.atleast_1d(a.max(0)).tolist())
        accessors.append(item)
        return len(accessors) - 1

    nodes, binds = [], []
    for name, (origin, parent) in dog.joints.items():
        node = {"name": name, "translation": (origin - dog.joints[parent][0] if parent else origin).round(6).tolist()}
        if name in HIDDEN:
            node["scale"] = [HIDDEN[name]] * 3
        if parent:
            nodes[names.index(parent)].setdefault("children", []).append(len(nodes))
        nodes.append(node)
        bind = np.eye(4)
        bind[3, :3] = -origin
        binds.append(bind)
    nodes.append({"name": "Coat", "mesh": 0, "skin": 0})
    nodes.append({"name": "front_reference", "translation": [0, 0, float(p[:, 2].min().round(4))]})
    attributes = {
        "POSITION": add(p, "VEC3", bounds=True), "NORMAL": add(n, "VEC3"), "TEXCOORD_0": add(t, "VEC2"),
        "JOINTS_0": add(joints, "VEC4", "u1"), "WEIGHTS_0": add(weights, "VEC4"),
    }
    primitive = {"attributes": attributes, "indices": add(faces.ravel(), "SCALAR", "<u2"), "material": 0}
    animations = []
    for name, (times, tracks) in clips.items():
        time, samplers, channels = add(times, "SCALAR", bounds=True), [], []
        ends = add([times[0], times[-1]], "SCALAR", bounds=True)
        for bone, what, values in tracks:
            still = np.ptp(values, axis=0).max() < 1e-6
            channels.append({"sampler": len(samplers), "target": {"node": names.index(bone), "path": what}})
            samplers.append({"input": ends if still else time, "output": add(values[[0, -1]] if still else values, "VEC4" if what == "rotation" else "VEC3")})
        animations.append({"name": name, "samplers": samplers, "channels": channels})
    doc = {
        "asset": {"version": "2.0", "generator": "assets-src/wildlife/dogs.py"},
        "scene": 0,
        "scenes": [{"nodes": [0, len(names), len(names) + 1]}],
        "nodes": nodes,
        "meshes": [{"name": dog.name, "primitives": [primitive]}],
        "skins": [{"joints": list(range(len(names))), "inverseBindMatrices": add(np.array(binds), "MAT4")}],
        "materials": [{"name": dog.name, "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicRoughnessTexture": {"index": 1}}}],
        "images": [{"name": dog.name + "_albedo.png", "uri": dog.name + "_albedo.png"}, {"name": "dog_orm.png", "uri": "dog_orm.png"}],
        "samplers": [{"magFilter": 9729, "minFilter": 9987}],
        "textures": [{"sampler": 0, "source": 0}, {"sampler": 0, "source": 1}],
        "accessors": accessors,
        "bufferViews": views,
        "buffers": [{"byteLength": len(data)}],
    }
    if animations:
        doc["animations"] = animations
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    body = struct.pack("<I4s", len(header), b"JSON") + header + struct.pack("<I4s", len(data), b"BIN") + data
    atomic(path, struct.pack("<4sII", b"glTF", 2, len(body) + 12) + body)
    print(f"{path.name}: {len(p)} corners, {len(faces)} triangles, {len(names)} bones, {len(body) // 1024} kB", {k: round(float(v[0][-1]), 2) for k, v in clips.items()})


def picture(path, pixels):
    out = BytesIO()
    Image.fromarray(pixels).save(out, format="PNG")
    atomic(path, out.getvalue())


def surface():
    """Occlusion, roughness, metal: one picture for all dogs, they share the layout."""
    orm = np.empty((SIZE, SIZE, 3), np.uint8)
    orm[:] = (255, 225, 0)
    for tile, rough in {"eye": 120, "nose": 150, "tongue": 170, "collar": 190, "tag": 140, "shine": 200}.items():
        x, y, w, h = TILES[tile]
        orm[y : y + h, x : x + w, 1] = rough
    return orm


def from_afar(dog):
    """The six colors of the plain dog in the distance (DOG in game/crowd/crowd_lod.gdshader): back, sides, belly, face, ears, legs."""
    low, face = dog.b.ribs[0][1] / 1000, -(dog.b.head[1] + 50) / 1000
    row = []
    for parts, there in (
        (["body"], lambda p, n: n[:, 1] > 0.6),
        (["body"], lambda p, n: (np.abs(n[:, 0]) > 0.7) & (p[:, 1] > low)),
        (["body"], lambda p, n: (n[:, 1] < -0.3) | (n[:, 2] < -0.8)),
        (["head"], lambda p, n: p[:, 2] < face),
        (["ear"], lambda p, n: n[:, 0] > 0.2),
        (["fore", "hind"], lambda p, n: p[:, 1] < low * 0.6),
    ):
        seen = []
        for part in parts:
            a, b = texels(part)
            u, q = (a / 2 if dog.nets[part].fold else a).ravel(), b.ravel()
            p = dog.nets[part].point(u, q)
            n = dog.nets[part].normal(u, q, p)
            c = np.clip(dog.tint(part, p, n, u, q)[there(p, n)] / 255, 0, 1)
            seen.append(np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4))
        row.append("vec3(%.3f, %.3f, %.3f)" % tuple(np.concatenate(seen).mean(0)))
    return ", ".join(row)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--only", nargs="*", choices=list(BREEDS))
    parser.add_argument("--far", action="store_true", help="only print the colors for the dogs in the distance")
    args = parser.parse_args()
    if args.far:
        return print(*(f"{from_afar(Dog(name))},  // {name}" for name in args.only or BREEDS), sep="\n")
    args.folder.mkdir(parents=True, exist_ok=True)
    picture(args.folder / "dog_orm.png", surface())
    for name in args.only or BREEDS:
        dog = Dog(name)
        mover = Mover(dog)
        clips = mover.clips()
        print(name, "drops", mover.drops, "too short by", round(mover.short * 1000, 1), "mm")
        for far in (False, True):
            save(args.folder / f"{name}{'_lod1' if far else ''}.glb", dog, far, clips)
        picture(args.folder / f"{name}_albedo.png", dog.paint())


if __name__ == "__main__":
    main()
