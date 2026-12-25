"""Small, Y-up joinery kit. All dimensions in metres. Each loft runs along
its local Z, with cross sections in CCW order when seen from the end."""

import json
from functools import lru_cache
from math import cos, pi, sin, tau
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
V2 = ROOT / "game/assets/v2"
REGIONS = json.loads((V2 / "vehicles/ambient_vehicle_layout.json").read_text())["regions"]
X, Y, Z = np.eye(3)
S = (-1, 1)
cream = "ffedc9"
milk = "fffae9"
gold = "f7b757"
honey = "db843c"
red = "d95747"
peach = "fe9463"
rose = "f88888"
teal = "227577"
mint = "63bcb0"
sea = "399c94"
dark = "244552"
ink = "302b3b"
iron = "405660"
brass = "bd8349"
metal = "99aaa3"
wood = "aa5939"
cedar = "cf8151"
oak = "eda965"
bark = "734134"
leaf = "508259"
lime = "9abc58"


def unit(v):
    return v / max(1e-12, np.linalg.norm(v))


def frame(z, x=None):
    z = unit(np.array(z, float))
    x = (Y if abs(z[0]) > 0.95 else X) if x is None else x
    y = unit(np.cross(z, x))
    return np.array([np.cross(y, z), y, z])


def rot(a):
    return np.array([[cos(a), 0, -sin(a)], [0, 1, 0], [sin(a), 0, cos(a)]])


@lru_cache(None)
def rgb(c):
    return (np.array(list(bytes.fromhex(c)), float) / 255) ** 2.2


def rounded(w, h, r, n):
    if not r:
        return np.array([[-w, -h], [w, -h], [w, h], [-w, h]])
    r = min(w * 0.99, h * 0.99, r)
    return np.array(
        [
            (sx * (w - r) + r * cos(a), sy * (h - r) + r * sin(a))
            for k, (sx, sy) in enumerate([(1, 1), (-1, 1), (-1, -1), (1, -1)])
            for a in [(k + i / n) * pi / 2 for i in range(n + 1)]
        ]
    )


def normalize(a):
    return a / np.maximum(1e-10, np.linalg.norm(a, axis=-1, keepdims=True))


class Mesh:
    def __init__(self, low=False):
        self.low = low
        self.pts = []
        self.idx = []
        self.bone = 0
        self.count = 0

    def add(self, p, n, faces, c, uv=None, light=1):
        p = np.array(p, float).reshape(-1, 3)
        n = np.broadcast_to(n, p.shape)
        uv = np.full((len(p), 2), 0.05) if uv is None else np.array(uv).reshape(-1, 2)
        if c in REGIONS:
            uv = (
                np.array(REGIONS[c])
                + (0.5 + 0 * uv if np.all(uv == 0.05) else 0.06 + 0.88 * np.clip(uv, 0, 1))
            ) / 4
            c = "ffffff"
        elif c == "lit":
            c = "fff1db"
            uv[:] = (0.625, 0.625)
        shade = np.minimum(1.0, 0.965 + 0.065 * n[:, 1]) * np.asarray(light).reshape(-1)
        self.pts.append(np.column_stack([p, n, shade[:, None] * rgb(c), uv, np.full(len(p), self.bone)]))
        self.idx.extend(np.array(faces).reshape(-1) + self.count)
        self.count += len(p)

    def face(self, pts, c, uv=None):
        p = np.array(pts, float)
        self.add(
            p,
            unit(np.cross(p[1] - p[0], p[-1] - p[0])),
            [(0, i - 1, i) for i in range(2, len(p))],
            c,
            uv,
        )

    def loft(self, rows, c, caps=True, smooth=True, closed=True, uv=None, light=1):
        a = np.array(rows, float)
        h, w, _ = a.shape
        r = np.roll(a, -1, axis=1) - a
        if not closed:
            r[:, -1] = r[:, -2]
        along = normalize(r)
        across = normalize(np.diff(a, axis=0))
        across = np.concatenate([across[:1], normalize(across[1:] + across[:-1]), across[-1:]])
        ns = normalize(np.cross(along, across))
        stop = w if closed else w - 1
        if smooth:
            prev = np.roll(ns, 1, axis=1)
            if not closed:
                prev[:, 0] = ns[:, 0]
            ns = normalize(ns + prev)
            ids = [
                (
                    j * w + i,
                    j * w + (i + 1) % w,
                    (j + 1) * w + (i + 1) % w,
                    j * w + i,
                    (j + 1) * w + (i + 1) % w,
                    (j + 1) * w + i,
                )
                for j in range(h - 1)
                for i in range(stop)
            ]
            self.add(a, ns.reshape(-1, 3), ids, c, uv, light)
        else:
            for j in range(h - 1):
                for i in range(stop):
                    b = (i + 1) % w
                    self.face([a[j, i], a[j, b], a[j + 1, b], a[j + 1, i]], c)
        if caps:
            self.face(a[0, ::-1], c)
            self.face(a[-1], c)

    def box(self, p, size, c, b=0, R=None):
        w, h, d = np.array(size) / 2
        R = np.eye(3) if R is None else R
        b = min(b, 0.88 * w, 0.88 * h, 0.88 * d)
        if not b:
            self.loft(
                [np.column_stack([rounded(w, h, 0, 1), [z] * 4]) @ R + p for z in [-d, d]],
                c,
                smooth=False,
            )
            return
        # Eight planar corner cuts and twelve rolled edges. Preserve flat broad faces.
        for ax in range(3):
            for sign in S:
                u = (ax + 1) % 3
                v = (ax + 2) % 3
                hw = np.array([w, h, d])
                ring = rounded(hw[u] - b, hw[v] - b, 0, 1)
                points = np.column_stack([ring, np.full(4, sign * hw[ax])])
                points = np.roll(points, ax + 1, axis=1)
                if sign < 0:
                    points = points[::-1]
                self.face(points @ R + p, c)
        for i in range(3):
            j = (i + 1) % 3
            k = (i + 2) % 3
            for g in S:
                for f in S:
                    q = np.array([w, h, d])
                    a, b1 = np.eye(3)[j] * g, np.eye(3)[k] * f
                    corner = a * q + b1 * q
                    e = np.eye(3)[i] * (q[i] - b)
                    row = np.array([corner - a * b, corner - b1 * b])
                    start = row - e
                    end = row + e
                    if g * f > 0:
                        start, end = end, start
                    self.add(
                        np.array([*start, *end]) @ R + p,
                        np.array([b1, a, b1, a]) @ R,
                        [0, 1, 3, 0, 3, 2],
                        c,
                    )

        for sx in S:
            for sy in S:
                for sz in S:
                    signs = np.array([sx, sy, sz])
                    angles = np.diag(signs)
                    points = signs * (np.array([w, h, d]) - b) + b * angles
                    face = [0, 1, 2] if sx * sy * sz > 0 else [2, 1, 0]
                    self.add(points @ R + p, angles @ R, face, c)

    def lathe(self, p, profile, c, n=16, axis=Y, caps=True, phase=0, smooth=True):
        R = frame(axis)
        angles = np.arange(n) * tau / n + phase
        a = np.array([np.cos(angles), np.sin(angles)]).T
        self.loft([np.column_stack([a * r, np.full(n, z)]) @ R + p for z, r in profile], c, caps, smooth)

    def cyl(self, a, b, r, c, n=12, r2=None, caps=True, phase=0, smooth=True):
        d = np.subtract(b, a)
        self.lathe(
            a, [(0, r), (np.linalg.norm(d), r if r2 is None else r2)], c, n, d, caps, phase, smooth
        )

    def ball(self, p, r, c, n=12, h=7, R=None):
        R = np.eye(3) if R is None else R
        theta = np.arange(n) * tau / n
        a = np.array(
            [
                [cos(t) * cos(b), sin(t), -cos(t) * sin(b)]
                for t in np.linspace(-pi / 2, pi / 2, h + 1)
                for b in theta
            ]
        )
        ids = []
        for j in range(h):
            for i in range(n):
                k = j * n + i
                l = j * n + (i + 1) % n
                if j:
                    ids.append((k, l, l + n))
                if j < h - 1:
                    ids.append((k, l + n, k + n))
        self.add(a * r @ R + p, normalize(a / r) @ R, ids, c)

    def tube(self, path, r, c, n=8, guide=None):
        path = np.array(path, float)
        rows = []
        for i, o in enumerate(path):
            t = path[min(i + 1, len(path) - 1)] - path[max(0, i - 1)]
            R = frame(t, guide)
            guide = R[0]
            rows.append([o + r * (R[0] * cos(a) + R[1] * sin(a)) for a in np.arange(n) * tau / n])
        self.loft(rows, c)

    def beam(self, a, b, w, h, c, bevel=0, x=None):
        d = np.subtract(b, a)
        self.box(a + d * 0.5, (w, h, np.linalg.norm(d)), c, bevel, frame(d, x))

    def panel(self, p, w, h, d, r, c, axis=-Z, n=3, x=X):
        R = frame(axis, x)
        ring = rounded(w / 2, h / 2, r, n)
        self.loft([np.column_stack([ring, np.full(len(ring), z)]) @ R + p for z in (-d / 2, d / 2)], c)

    def transform(self, i, R, p=(0, 0, 0)):
        for a in self.pts[i:]:
            a[:, :3] = a[:, :3] @ R + p
            a[:, 3:6] = a[:, 3:6] @ R
