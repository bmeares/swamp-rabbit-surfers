"""The last four Greenville Zoo residents: Amur leopard, Masai giraffe, orangutan and red panda.

    python3 assets-src/wildlife/zoo.py OUT_FOLDER [--only=red_panda]

Needs NumPy and Pillow, nothing else. The same family as sunday_residents.py: one skin, one surface, one
NAME_coat.png, and the eight-second clip "Sunday" with breathing and blinking. Metres, +Y forward, +Z up until
the file is written; the same input always gives the same bytes. Build into a scratch folder, look at the result,
copy it to game/assets/v3/zoo by renaming, import, then run tools/check_zoo_residents.gd.

Three things are added to the December kit. A Shape knows where every point of its paint lies, so markings are
placed in metres on the finished body. Tubes keep their cross-section from twisting, so a tail can hang around a
corner. And knead() fills the creases between soft parts like clay, so nothing looks like balls stuck together.
"""

import argparse
from contextlib import contextmanager
from math import cos, pi, sin, tau
from pathlib import Path

import numpy as np
from sunday_friends import Model, Paint, atomic, blend, common, eye, glb, mix, norm, soft, spot
from sunday_residents import Resident, gradient, xyz


# ---------------------------------------------------------------- shapes


def limb(keys, n, ends=(1.0, 1.0), cap=3, lean=0.0):
    """Rows for a loft: a smooth path through keys (x, y, z, width, depth), n steps, round ends. lean > 0 sets the
    rows, and with them the paint, closer together toward the far end."""
    k = np.array(keys, float)
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(k[:, :3], axis=0), axis=1))]
    slope = np.gradient(k, s, axis=0)
    q = np.linspace(0, 1, n)
    q = s[-1] * (q + lean * q * (1 - q))
    i = np.clip(np.searchsorted(s, q, side="right") - 1, 0, len(s) - 2)
    h = (s[i + 1] - s[i])[:, None]
    f = (q - s[i])[:, None] / h
    body = (
        (2 * f**3 - 3 * f**2 + 1) * k[i]
        + (f**3 - 2 * f**2 + f) * h * slope[i]
        + (3 * f**2 - 2 * f**3) * k[i + 1]
        + (f**3 - f**2) * h * slope[i + 1]
    )
    body[:, 3:] = np.maximum(body[:, 3:], 0.002)
    rows = []
    for end, a, b in ((ends[0], 0, 1), (ends[1], -1, -2)):
        out = norm(body[a, :3] - body[b, :3]) * body[a, 3:].mean() * end
        lid = [
            np.r_[body[a, :3] + out * cos(j / cap * pi / 2), body[a, 3:] * sin(j / cap * pi / 2)]
            for j in range(cap)
        ]
        lid[0][3:] = 0
        rows.append(lid)
    return [tuple(r) for r in [*rows[0], *body, *rows[1][::-1]]]


def hem(rows, row, fall, sides, spread=0.0):
    """The shape of a coat's ragged edge: every second point of that row is let down by fall and pushed outward."""

    def form(p, c, x, y, t):
        if round(t * (rows - 1)) == row:
            w = np.arctan2(x, y)
            k = (0.5 + 0.5 * cos(w * sides / 2)) * (0.82 + 0.18 * sin(3 * w + 1))
            return p + np.array(fall) * k + (p - c) * spread * k
        return p

    return form


def ball(center, radius, steps):
    x, y, z = center
    w, d, h = radius
    turns = [pi * i / steps for i in range(steps + 1)]
    return [
        (x, y, z - h * cos(a), w * sin(a) if 0 < i < steps else 0, d * sin(a)) for i, a in enumerate(turns)
    ]


class Shape:
    """Rows plus how they are swept. at(u, t) gives the place of any point of its paint on the finished part."""

    def __init__(self, rows, axis="up", shape=None, front=None):
        self.rows = [tuple(r) for r in rows]
        self.axis = axis
        self.form = shape
        if front is not None:  # a tube: carry the direction of u = 0 along the path instead of recomputing it
            c = np.array([r[:3] for r in self.rows], float)
            along = norm(np.gradient(c, axis=0))
            b = np.array(front, float)
            sides = []
            for T in along:
                b = norm(b - T * (b @ T))
                sides.append((np.cross(b, T), b))
            size = np.array([r[3:5] for r in self.rows], float)

            def tube(point, c, x, y, t):
                k = round(t * (len(self.rows) - 1))
                p = c + sides[k][0] * x * size[k, 0] + sides[k][1] * y * size[k, 1]
                return shape(p, c, x, y, t) if shape else p

            self.axis, self.form = "up", tube
        half = 48
        net = Model(_Blank)
        net.loft(self.rows, half * 2, "", "", axis=self.axis, shape=self.form)
        points = np.array(net.points)
        self.ring = np.zeros((len(self.rows), half * 2, 3))
        i = 0
        for k, r in enumerate(self.rows):
            n = half * 2 if r[3] else 1
            self.ring[k] = points[i : i + n] if n > 1 else points[i]
            i += n
        # Both halves of a part share their paint. Measure it on the outer one, the one that is seen.
        ways = [self.ring[:, np.arange(half + 1) * way % (half * 2)] for way in (1, -1)]
        self.net = max(ways, key=lambda n: round(n[..., 0].mean(), 6))

    def at(self, u, t):
        u, t = np.broadcast_arrays(np.clip(u, 0, 1), np.clip(t, 0, 1))
        a, b = t * (self.net.shape[0] - 1), u * (self.net.shape[1] - 1)
        i, j = (
            np.minimum(a.astype(int), self.net.shape[0] - 2),
            np.minimum(b.astype(int), self.net.shape[1] - 2),
        )
        f, g = (a - i)[..., None], (b - j)[..., None]
        n = self.net
        return (n[i, j] * (1 - g) + n[i, j + 1] * g) * (1 - f) + (
            n[i + 1, j] * (1 - g) + n[i + 1, j + 1] * g
        ) * f

    def local(self, u, t, u0, t0):
        """Metres across (a) and along (b) from the mark at u0, t0, measured in the plane of the skin there."""
        e = 0.012
        o = self.at(u0, t0)
        a = norm(self.at(min(u0 + e, 1), t0) - self.at(max(u0 - e, 0), t0))
        b = self.at(u0, min(t0 + e, 1)) - self.at(u0, max(t0 - e, 0))
        b = norm(b - a * (a @ b))
        d = self.at(u, t) - o
        return d @ a, d @ b, np.linalg.norm(d, axis=-1)

    def mesh(self):
        """A coarse closed copy, for asking what lies inside."""
        ring = self.ring[:, ::6]
        n, m = ring.shape[:2]
        f = [
            (i * m + a, (i + 1) * m + a, i * m + b) if half else (i * m + b, (i + 1) * m + a, (i + 1) * m + b)
            for i in range(n - 1)
            for a, b in ((a, (a + 1) % m) for a in range(m))
            for half in (0, 1)
        ]
        p, f = ring.reshape(-1, 3), np.array(f)
        c = p[f] - p.mean(0)
        return (p, f) if (c[:, 0] * np.cross(c[:, 1], c[:, 2])).sum() > 0 else (p, f[:, ::-1])

    def near(self, *point):
        """Which paint (u, t) lies nearest to a point (x, y, z)."""
        u, t = np.linspace(0, 1, 90), np.linspace(0.01, 0.99, 120)
        for _ in range(3):
            p = self.at(u[:, None], t[None])
            i, j = np.unravel_index(np.linalg.norm(p - point, axis=-1).argmin(), p.shape[:2])
            a, b = u[i], t[j]
            u, t = (
                np.linspace(q - 3 * (w[1] - w[0]), q + 3 * (w[1] - w[0]), 40).clip(0, 1)
                for q, w in ((a, u), (b, t))
            )
        return a, b

    def on(self, *point, out=0.0):
        """The nearest place on the surface, moved out by out metres, and the direction it faces."""
        (a, b), e = self.near(*point), 0.02
        n = norm(np.cross(self.at(a + e, b) - self.at(a - e, b), self.at(a, b + e) - self.at(a, b - e)))
        o = self.at(a, b)
        n = n if n @ (o - self.net.mean((0, 1))) > 0 else -n
        return o + n * out, n

    def clear_of(self, *others, by):
        """A keep() for scatter: nowhere nearer than by to another part, so no mark is cut by a joint."""
        cloud = np.concatenate([o.ring.reshape(-1, 3) for o in others])
        return lambda p: np.linalg.norm(cloud - p, axis=1).min() > by

    def scatter(self, gap, seed, keep=lambda p: True, tries=6000):
        """Evenly strewn places (u, t), at least gap(p) metres apart, also from their mirrored twins."""
        rng = np.random.default_rng(seed)
        q = rng.random((tries, 2))
        p = self.at(q[:, 0], q[:, 1])
        gap = gap if callable(gap) else (lambda _, g=gap: g)
        out = []
        for i in range(tries):
            g = gap(p[i])
            if not keep(p[i]) or 2 * abs(p[i, 0]) < g:
                continue
            if all(np.linalg.norm(p[i] - p[j]) >= g for j in out):
                out.append(i)
        return [tuple(q[i]) for i in out]


def far_from(form, marks, by):
    """A keep() for scatter: nothing within by of these marks, so small spots fill what the large ones leave."""
    taken = np.array([form.at(u, t) for u, t in marks]).reshape(-1, 3)
    return lambda p: np.linalg.norm(taken - p, axis=1).min(initial=9) > by


class Coat:
    """Marks strewn over several parts at once and kept as places in space, so a pattern runs on across joints."""

    def __init__(self, forms, gap, seed, keep=lambda p: True, midline=(), fill=(1.0,), tries=2500):
        """gap(p): metres between marks. midline: (form, u) edges that also get marks, mirrored in themselves.
        fill: one round of strewing for each factor, so small marks can close what the large ones leave."""
        rng = np.random.default_rng(seed)
        self.marks = []  # place, across, along, size
        for form, u in midline:
            t = np.linspace(0.02, 0.98, 200)
            last = None
            for p, v in zip(form.at(u, t), t):
                if (
                    keep(p)
                    and self._seen(p, form, forms)
                    and (last is None or np.linalg.norm(p - last) > 1.12 * gap(p))
                ):
                    self._set(form, u, v, gap(p))
                    last = p
        rounds = []
        for form in forms:
            q = rng.random((tries, 2))
            p = form.at(q[:, 0], q[:, 1])
            hidden = np.zeros(tries, bool)
            for other in forms:
                if other is not form:
                    hidden |= _inside(p, *other.mesh())
            rounds.append((form, q, p, rng.uniform(0.84, 1.2, tries), np.flatnonzero(~hidden)))
        for part in fill:
            for form, q, p, wide, seen in rounds:
                for i in seen:
                    g = gap(p[i]) * wide[i] * part
                    if not keep(p[i]) or 2 * abs(p[i, 0]) < g:
                        continue
                    if all(np.linalg.norm(p[i] - o) >= 0.5 * (g + r) for o, _, _, r in self.marks):
                        self._set(form, *q[i], g)

    @staticmethod
    def _seen(p, form, forms):
        return not any(_inside(p[None], *o.mesh())[0] for o in forms if o is not form)

    def _set(self, form, u, t, size):
        e = 0.012
        o = form.at(u, t)
        a = norm(form.at(min(u + e, 1), t) - form.at(max(u - e, 0), t))
        b = form.at(u, min(t + e, 1)) - form.at(u, max(t - e, 0))
        self.marks.append((o, a, norm(b - a * (a @ b)), size))

    def each(self, p):
        """Every mark near the skin points p: its number, size, and there the metres across, along and away."""
        for k, (o, a, b, size) in enumerate(self.marks):
            d = p - o
            r = np.linalg.norm(d, axis=-1)
            if r.min() < size:
                yield k, size, d @ a, d @ b, r


class _Blank:
    uv = {"": (np.zeros(2), np.ones(2))}


# ---------------------------------------------------------------- the animal


class Zoo(Resident):
    def __init__(self, **tiles):
        """tiles: name = (rect in 256ths of the atlas, paint(u, t)). y 224 and x < 128 belong to common()."""
        Model.__init__(self, Paint())
        common(self.paint)
        for name, (rect, fn) in tiles.items():
            self.paint.tile(name, rect, fn)
        self.joints = {}
        self.tracks = []
        self.parts = []
        self.clay = 0.0  # radius of the fillet knead() gives the parts built from now on
        self.bone("root", (0, 0, 0), None)

    def loft(self, rows, sides, tile, bone, **kw):
        v, f = len(self.points), len(self.faces)
        super().loft(rows, sides, tile, bone, **kw)
        self.parts.append((v, len(self.points), f, len(self.faces), self.clay))

    def add(self, shape, sides, tile, bone, side=1):
        """A Shape. bone: a name, or skin(p) -> {bone: weight} asked at every point."""
        v = len(self.points)
        self.loft(shape.rows, sides, tile, "", side=side, axis=shape.axis, shape=shape.form)
        for i in range(v, len(self.points)):
            self.weights[i] = bone(np.array(self.points[i])) if callable(bone) else bone

    @contextmanager
    def frame(self, at=(0, 0, 0), yaw=0.0, pitch=0.0, roll=0.0, scale=1.0):
        """Build in a part's own axes, then set it in place: points and joints alike. yaw > 0 turns to -X."""
        v, known = len(self.points), set(self.joints)
        yield
        r = turn(yaw, pitch, roll) * scale
        self.points[v:] = [r @ np.array(p) + at for p in self.points[v:]]
        for name in self.joints.keys() - known:
            g, parent = self.joints[name]
            self.joints[name] = (xyz(r @ np.array([g[0], -g[2], g[1]]) + at), parent)

    def watch(self, seat, blink, bone="head", lashes=()):
        """A pair of eyes in their Seat, on their own joints. blink(t): 1 open, 0 closed. A closed eye sinks out of
        sight, and the lid that the Seat painted below it shows. lashes: (across, up, length) in eye radii."""

        def lids(t):
            b = min(max(blink(t), 0), 1)
            w = 0.04 + 0.96 * float(soft(b, 0.0, 0.3))
            return [w, max(b, 0.04), w]

        r = seat.radius
        for side in (-1, 1):
            key = self.bone("blink%d" % side, seat.center * [side, 1, 1], bone)
            self.tracks.append((key, "scale", lids))
            v = len(self.points)
            eye(self, side, seat.center, seat.angle, r)
            for a, b, size in lashes:
                foot = seat.center + r * (seat.across * a + seat.out * 0.40 * (1 - 0.5 * a * a) + [0, 0, b])
                tip = foot + r * size * norm(seat.across * a * 0.9 + seat.out * 0.9 + [0, 0, 0.75])
                mid = (foot + tip) / 2 - [0, 0, 0.10 * r * size]
                rows = limb(
                    [(*foot, 0.10 * r, 0.10 * r), (*mid, 0.085 * r, 0.085 * r), (*tip, 0.02 * r, 0.02 * r)],
                    4,
                    cap=1,
                )
                self.add(Shape(rows, front=(0, 0, 1)), 4, "ink", key, side)
            self.weights[v:] = [key] * (len(self.points) - v)

    def gaze(self, lid, line, cover, low=None, high=None, pupil=0.62):
        """Repaint the cocoa eye: an iris from low to high around a wide pupil, the lid over its top part."""

        def paint(u, t):
            x, z = np.sin(pi * u) * np.sin(pi * t), -np.cos(pi * t)
            c = mix("20141c", "7a4028", soft(t, 0.5, 0.08))
            if low:
                r = np.hypot(x, z)
                c = mix(c, mix(low, high, soft(z, 0.6, -0.7)), soft(r, pupil - 0.05, pupil + 0.05))
                c = mix(c, "2b1a1c", soft(r, 0.93, 0.99))
            edge = z + 0.16 * x * x - (1 - 2 * cover)
            c = mix(c, line, soft(edge, -0.12, -0.05))
            return mix(c, lid, soft(edge, 0.03, 0.09))

        self.paint.tile("eye", (0, 224, 48, 32), paint, 130)

    def toes(self, at, size, bone, yaw=0.0, pitch=0.0, side=1, count=4, tile="toe"):
        """A fan of round toes at the end of a limb of that half width. They point to +Y, or down with pitch < 0."""
        with self.frame((at[0] * side, at[1], at[2]), yaw * side, pitch):
            clay, self.clay = self.clay, size * 0.16
            for k in range(count):
                x = (k - (count - 1) / 2) * size * 1.86 / count
                y = size * (0.10 - 0.42 * (x / size) ** 2)
                self.oval((x, y, 0), (size * 1.06 / count, size * 0.50, size * 0.44), 8, 5, tile, bone, side)
            self.clay = clay

    def lash(self, points, r, tile, bone, side=1, sides=6):
        """A thin drawn line: mouth, brow, eyelash. Points are (x, y, z)."""
        n = len(points)
        self.add(
            Shape(limb([(*p, r, r) for p in points], max(n * 2 - 1, 4), cap=2), front=(0, 1, 0.01)),
            sides,
            tile,
            bone,
            side,
        )

    def lock(self, points, r, tile, bone, side=1, flat=0.8, sides=8, front=(0, 1, 0.01)):
        """A thick point of hair. Its first place lies inside the body, so that with clay it grows out of the coat."""
        size = [(0, 1.0), (0.3, 1.0), (0.55, 0.80), (0.78, 0.48), (1, 0.10)]
        path = np.array(points, float)
        keys = []
        for f, w in size:  # a quadratic curve through the three places
            q = path[0] * (1 - f) * (1 - 2 * f) + path[1] * 4 * f * (1 - f) + path[2] * f * (2 * f - 1)
            keys.append((*q, r * w, r * w * flat))
        root, tip = path[0] - norm(path[1] - path[0]) * r * 0.4, path[2] + norm(path[2] - path[1]) * r * 0.15
        self.add(Shape([(*root, 0, 0), *keys, (*tip, 0, 0)], front=front), sides, tile, bone, side)

    def leaf(self, base, tip, w, tile, bone, front=(0, 0, 1), side=1):
        """A thin pointed leaf, cupped along its middle."""
        a, b = np.array(base, float), np.array(tip, float)
        q = [0, 0.12, 0.35, 0.62, 0.86, 1]
        wide = [0, 0.55, 1, 0.85, 0.4, 0]
        sag = norm(np.array(front, float)) * np.linalg.norm(b - a) * 0.12
        rows = [
            (*(a + (b - a) * f - sag * (4 * (f - 0.5) ** 2)), w * g, w * 0.1 * (g > 0))
            for f, g in zip(q, wide)
        ]
        self.add(Shape(rows, front=front), 6, tile, bone, side)

    def resize(self, k):
        """The finished animal, k times as large."""
        self.points = [np.array(p) * k for p in self.points]
        self.joints = {name: (at * k, parent) for name, (at, parent) in self.joints.items()}
        self.parts = [(*q[:4], q[4] * k) for q in self.parts]
        return self

    # Parts with clay melt into each other where they meet.
    def knead(self):
        """A smooth union: every point of a soft part sees the other soft parts as distance fields, moves out into
        the fillet between them, and takes the normal of the joined surface."""
        p, f = np.array(self.points, float), np.array(self.faces)
        n = _normals(p, f)
        out, smooth = p.copy(), n.copy()
        parts = [q for q in self.parts if q[4] > 0]
        for v0, v1, f0, f1, clay in parts:
            a = p[v0:v1]
            d, grad, free = np.zeros(len(a)), n[v0:v1].copy(), np.ones(len(a), bool)
            for w0, w1, g0, g1, other in parts:
                k = min(clay, other)
                if (
                    w0 == v0
                    or (p[w0:w1].min(0) - k > a.max(0)).any()
                    or (p[w0:w1].max(0) + k < a.min(0)).any()
                ):
                    continue
                dist, foot = _nearest(a, p, f[g0:g1])
                inside = _inside(a, p, f[g0:g1])
                free &= ~inside
                sd = np.where(inside, -dist, dist)
                away = (a - foot) / np.maximum(dist, 1e-9)[:, None] * np.where(inside, -1, 1)[:, None]
                h = np.clip(0.5 + 0.5 * (sd - d) / k, 0, 1)
                d = sd + (d - sd) * h - k * h * (1 - h)
                grad = away + (grad - away) * h[:, None]
                grad /= np.maximum(np.linalg.norm(grad, axis=1), 1e-9)[:, None]
            out[v0:v1][free] = a[free] - grad[free] * d[free, None]
            smooth[v0:v1] = grad
        self.points = list(out)
        self.smooth = smooth

    def save(self, path):
        if any(q[4] > 0 for q in self.parts):
            self.knead()
        super().save(path)
        doc, data = glb(path)
        view = doc["bufferViews"][1]
        data = bytearray(data)
        new = xyz(self.smooth).astype("<f4").tobytes() if any(q[4] > 0 for q in self.parts) else b""
        if new:
            data[view["byteOffset"] : view["byteOffset"] + len(new)] = new
        raw = path.read_bytes()
        atomic(path, raw[: len(raw) - len(data)] + bytes(data))


def turn(yaw=0.0, pitch=0.0, roll=0.0):
    """Model axes: pitch > 0 looks up, yaw > 0 looks to -X, roll > 0 tips the head to +X."""
    a, b, c = cos(yaw), cos(pitch), cos(roll)
    d, e, f = sin(yaw), sin(pitch), sin(roll)
    z = np.array([[a, -d, 0], [d, a, 0], [0, 0, 1]])
    x = np.array([[1, 0, 0], [0, b, -e], [0, e, b]])
    y = np.array([[c, 0, f], [0, 1, 0], [-f, 0, c]])
    return z @ x @ y


def pulse(t, at, width):
    """One soft bump of the clip, whole also where the eight seconds begin again."""
    d = (t - at + pi) % tau - pi
    return float(np.exp(-((d / width) ** 2)))


def _normals(p, f):
    n = np.zeros_like(p)
    a, b, c = p[f].transpose(1, 0, 2)
    for corner in f.T:
        np.add.at(n, corner, norm(np.cross(b - a, c - a)))
    return norm(n)


def _nearest(q, p, f):
    """Distance and foot point from each q to a closed mesh (Ericson, closest point on triangle)."""
    a, b, c = (p[f[:, i]][None] for i in range(3))
    best = np.full(len(q), np.inf)
    foot = np.zeros_like(q)
    for s in range(0, len(q), 256):
        r = q[s : s + 256, None]
        ab, ac, ap = b - a, c - a, r - a
        d1, d2 = (ab * ap).sum(-1), (ac * ap).sum(-1)
        bp, cp = r - b, r - c
        d3, d4 = (ab * bp).sum(-1), (ac * bp).sum(-1)
        d5, d6 = (ab * cp).sum(-1), (ac * cp).sum(-1)
        va, vb, vc = d3 * d6 - d5 * d4, d5 * d2 - d1 * d6, d1 * d4 - d3 * d2
        total = va + vb + vc
        with np.errstate(divide="ignore", invalid="ignore"):
            v, w = vb / total, vc / total
            t1 = np.clip(d1 / (d1 - d3), 0, 1)
            t2 = np.clip(d2 / (d2 - d6), 0, 1)
            t3 = np.clip((d4 - d3) / ((d4 - d3) + (d5 - d6)), 0, 1)
        v, w, t1, t2, t3 = (np.nan_to_num(x) for x in (v, w, t1, t2, t3))
        on = [
            a + ab * np.clip(v, 0, 1)[..., None] + ac * np.clip(w, 0, 1)[..., None],
            a + ab * t1[..., None],
            a + ac * t2[..., None],
            b + (c - b) * t3[..., None],
        ]
        inner = (va >= 0) & (vb >= 0) & (vc >= 0)
        d = np.stack([np.linalg.norm(r - o, axis=-1) for o in on], -1)
        d[..., 0] = np.where(inner, d[..., 0], np.inf)
        d[..., 1:] = np.where(inner[..., None], np.inf, d[..., 1:])
        pick = d.reshape(d.shape[0], -1).argmin(1)
        tri, which = np.divmod(pick, 4)
        rows = np.arange(d.shape[0])
        best[s : s + 256] = d[rows, tri, which]
        spots = np.stack(np.broadcast_arrays(*on), 2)
        foot[s : s + 256] = spots[rows, tri, which]
    return best, foot


def _inside(q, p, f):
    a, b, c = (p[f[:, i]] for i in range(3))
    out = np.zeros(len(q), bool)
    for s in range(0, len(q), 512):
        r = q[s : s + 512, None]
        x, y, z = a - r, b - r, c - r
        lx, ly, lz = (np.linalg.norm(v, axis=-1) for v in (x, y, z))
        top = (x * np.cross(y, z)).sum(-1)
        low = lx * ly * lz + (x * y).sum(-1) * lz + (y * z).sum(-1) * lx + (z * x).sum(-1) * ly
        out[s : s + 512] = np.arctan2(top, low).sum(-1) / tau > 0.5
    return out


# ---------------------------------------------------------------- paint


def dab(a, b, x, y, r, stretch=1.0, lean=0.0, fade=0.5):
    """A soft blot at (x, y), stretched along the direction lean."""
    c, s = cos(lean), sin(lean)
    p, q = (a - x) * c + (b - y) * s, (b - y) * c - (a - x) * s
    return soft((p / (r * stretch)) ** 2 + (q / r) ** 2, 1, fade * fade)


class Seat:
    """The place of an eye on a skull, found once: for the paint under it and for the dome upon it."""

    def __init__(self, skull, point, radius, sink=0.2, ahead=0.0):
        """ahead: turned that far from the skin toward the front, for eyes on the side of a head."""
        self.at, self.out = skull.on(*point)
        self.out = norm(self.out * (1 - ahead) + np.array([0, 1, 0]) * ahead)
        self.radius = radius
        self.angle = float(np.arctan2(self.out[0], self.out[1]))
        self.across = np.array([cos(self.angle), -sin(self.angle), 0])
        self.center = self.at - self.out * radius * sink

    def paint(self, c, p, lid, line):
        """On the skin at p: a thin dark rim, and for the blink a lid with its lashes."""
        w, h = self.radius * 0.92, self.radius * 1.04
        d = p - self.at
        front = d @ self.out > -self.radius * 1.2
        a, b = d @ self.across, d[..., 2]
        r = (a / w) ** 2 + (b / h) ** 2
        new = mix(c, line, soft(r, 1.40, 1.0) * 0.38)
        new = mix(new, lid, soft(r, 0.90, 0.72))
        arc = np.abs(b + 0.36 * h - 0.42 * h * (a / w) ** 2)
        new = mix(new, line, soft(arc, 0.15 * h, 0.08 * h) * soft(r, 1.1, 0.9))
        return np.where(front[..., None], new, c)


def hair(u, t, n, seed=0.0):
    """Long wavy strokes along a part, n of them across its paint: 0 in the gaps, 1 on the locks."""
    s = n * u + 0.45 * np.sin(5 * t + seed) + 0.22 * np.sin(13 * t + 7 * u + seed)
    broad = 0.5 + 0.5 * np.cos(tau * s)
    fine = 0.5 + 0.5 * np.cos(tau * (2.3 * s + 0.3 * np.sin(9 * t + seed)))
    return 0.65 * broad**0.8 + 0.35 * fine


def strands(c, u, t, n, rows, light, dark, seed=0.0, amount=0.5):
    """Fur laid down with a brush: n columns of short overlapping strokes, each pointed at its lower end (t up)."""
    pick = lambda i, j: np.modf(np.abs(np.sin(i * 12.9898 + j * 78.233 + seed) * 4375.85453))[0]
    for layer in range(3):
        s = n * u + 0.5 * layer + 0.22 * np.sin(5 * t + seed + layer)
        i = np.floor(s)
        v = rows * t + pick(i, layer) + 0.37 * layer
        j = np.floor(v)
        g = v - j
        wide = 0.52 * (1 - g**2.2) ** 0.8
        shape = soft(np.abs(s - i - 0.5), wide + 0.06, wide - 0.14) * soft(g, 0.0, 0.3)
        tone = pick(i + 7 * j, layer + 3)
        c = mix(c, light, shape * soft(tone, 0.45, 0.95) * amount)
        c = mix(c, dark, shape * soft(tone, 0.55, 0.05) * amount)
    return c


def stroke(x, y, points, w, fade=0.35):
    """A brush stroke of half width w through points."""
    d = np.full(np.shape(x), 9.0)
    for a, b in zip(points, points[1:]):
        a, b = np.array(a), np.array(b)
        k = np.clip(((x - a[0]) * (b - a)[0] + (y - a[1]) * (b - a)[1]) / ((b - a) @ (b - a)), 0, 1)
        d = np.minimum(d, np.hypot(x - a[0] - k * (b - a)[0], y - a[1] - k * (b - a)[1]))
    return soft(d / w, 1, fade)


def spots(c, form, u, t, marks, size, stretch=1.25, ink="38251f"):
    for k, (u0, t0) in enumerate(marks):
        a, b, _ = form.local(u, t, u0, t0)
        c = mix(c, ink, dab(a, b, 0, 0, size * (0.9 + 0.2 * sin(k * 2.2)), stretch, k * 1.1, 0.4))
    return c


# ---------------------------------------------------------------- Amur leopard


def amur_leopard():
    """Lying along the edge of its rock, one front paw and the long tail over the side (x > 0.31 is air)."""
    GOLD, SAND, CREAM, INK, HEART = "cb9750", "dfb377", "f9deb0", "38251f", "bb8145"

    torso = Shape(
        limb(
            [
                (0.02, 0.49, 0.35, 0.165, 0.2),
                (0.01, 0.36, 0.33, 0.236, 0.268),
                (0, 0.16, 0.30, 0.262, 0.287),
                (0, -0.09, 0.275, 0.252, 0.262),
                (0, -0.33, 0.275, 0.252, 0.26),
                (0, -0.53, 0.285, 0.255, 0.27),
                (0, -0.69, 0.275, 0.205, 0.218),
            ],
            13,
            (0.7, 0.8),
        ),
        axis="back",
    )
    neck = Shape(
        limb(
            [(0.0, 0.30, 0.37, 0.2, 0.21), (0.03, 0.46, 0.50, 0.185, 0.2), (0.07, 0.60, 0.62, 0.165, 0.18)],
            6,
        ),
        front=(0, 1, 0),
    )

    def brow(p, c, x, y, t):
        # A broad bridge between the eyes, the cheeks low and wide.
        p[1] += max(y, 0) ** 8 * 0.045 * np.exp(-(((t - 0.36) / 0.17) ** 2))
        return p

    skull = Shape(
        [
            (0, 0.035, -0.225, 0, 0),
            (0, 0.035, -0.217, 0.072, 0.074),
            (0, 0.034, -0.192, 0.130, 0.125),
            (0, 0.030, -0.152, 0.188, 0.168),
            (0, 0.022, -0.098, 0.234, 0.203),
            (0, 0.012, -0.036, 0.256, 0.221),
            (0, 0.003, 0.030, 0.257, 0.225),
            (0, -0.006, 0.092, 0.241, 0.213),
            (0, -0.014, 0.145, 0.206, 0.184),
            (0, -0.020, 0.185, 0.155, 0.142),
            (0, -0.024, 0.210, 0.093, 0.088),
            (0, -0.025, 0.219, 0, 0),
        ],
        shape=brow,
    )
    arm = Shape(  # over the edge
        limb(
            [
                (0.08, 0.31, 0.32, 0.12, 0.15),
                (0.235, 0.37, 0.235, 0.112, 0.125),
                (0.355, 0.43, 0.075, 0.088, 0.094),
                (0.41, 0.465, -0.10, 0.074, 0.079),
                (0.415, 0.485, -0.27, 0.064, 0.068),
                (0.415, 0.51, -0.39, 0.084, 0.076),
                (0.415, 0.535, -0.455, 0.084, 0.070),
            ],
            14,
            (1.0, 0.55),
        ),
        front=(0, 1, 0),
    )
    fore = Shape(  # on the rock, under the chin
        limb(
            [
                (0.08, 0.28, 0.27, 0.12, 0.14),
                (0.19, 0.38, 0.13, 0.102, 0.105),
                (0.175, 0.60, 0.082, 0.076, 0.074),
                (0.155, 0.76, 0.070, 0.078, 0.066),
                (0.145, 0.88, 0.060, 0.088, 0.060),
            ],
            12,
            (1.0, 0.55),
        ),
        front=(0, 0, 1),
    )
    haunch = Shape(
        limb(
            [
                (0.10, -0.58, 0.36, 0.11, 0.13),
                (0.165, -0.50, 0.28, 0.145, 0.19),
                (0.195, -0.38, 0.19, 0.125, 0.155),
                (0.205, -0.29, 0.13, 0.09, 0.11),
            ],
            8,
        ),
        front=(0, -0.6, 1),
    )
    shank = Shape(
        limb(
            [
                (0.205, -0.64, 0.078, 0.066, 0.064),
                (0.23, -0.44, 0.064, 0.064, 0.060),
                (0.252, -0.25, 0.058, 0.080, 0.057),
            ],
            7,
            (1.0, 0.6),
        ),
        front=(0, 0, 1),
    )
    tail = Shape(
        limb(
            [
                (0.0, -0.64, 0.33, 0.115, 0.115),
                (0.04, -0.81, 0.285, 0.094, 0.094),
                (0.17, -0.93, 0.195, 0.085, 0.085),
                (0.315, -0.95, 0.09, 0.082, 0.082),
                (0.41, -0.92, -0.07, 0.082, 0.082),
                (0.43, -0.89, -0.27, 0.083, 0.083),
                (0.425, -0.86, -0.47, 0.084, 0.084),
                (0.41, -0.80, -0.64, 0.082, 0.082),
                (0.395, -0.70, -0.735, 0.074, 0.074),
                (0.385, -0.59, -0.725, 0.062, 0.062),
            ],
            22,
        ),
        front=(0, 0, 1),
    )

    def fur(p):
        """One coat for all parts, so no joint shows: gold along the back, sand on the side, cream below."""
        z = p[..., 2]
        return mix(CREAM, mix(SAND, GOLD, soft(z, 0.26, 0.56)), soft(z, 0.03, 0.17))

    def rosettes(c, form, u, t, marks, size):
        for k, (u0, t0) in enumerate(marks):
            a, b, d = form.local(u, t, u0, t0)
            r = size * (0.95 + 0.10 * sin(k * 2.4))
            near = d < r * 2
            a, b = np.where(near, a, 9), np.where(near, b, 9)
            c = mix(c, HEART, dab(a, b, 0, 0, r, 1.05, k, 0.5) * 0.85)
            n = 3 + k % 3
            for j in range(n):  # a thick ring of three to five strokes that nearly close
                w = tau * (j + 0.10 * sin(k * 5.1 + j * 2.7)) / n + k * 1.3
                for e in (-1, 0, 1):
                    v = w + e * tau / n * 0.27
                    s = r * (0.34 + 0.04 * sin(k * 1.9 + j * 4.3)) * (1 - 0.18 * abs(e))
                    c = mix(c, INK, dab(a, b, r * cos(v), r * sin(v), s, 1.35, v + pi / 2, 0.6))
        return c

    joints = torso.clear_of(arm, haunch, neck, tail, by=0.066)
    flank = torso.scatter(0.158, 23, lambda p: 0.13 < p[2] and joints(p) and p[0] > 0.085)
    seams = torso.clear_of(arm, haunch, neck, tail, fore, by=0.03)
    solid = far_from(torso, flank, 0.107)
    under = torso.scatter(0.082, 3, lambda p: seams(p) and solid(p) and p[0] > 0.05)

    def body(u, t):
        c = rosettes(fur(torso.at(u, t)), torso, u, t, flank, 0.057)
        for k in range(9):  # the double row of long spots down the spine
            a, b, _ = torso.local(u, t, 0.0, 0.16 + k * 0.088)
            c = mix(c, INK, dab(np.abs(a), b, 0.026, 0, 0.018, 1.9, pi / 2, 0.45))
        return spots(c, torso, u, t, under, 0.021)

    clear = arm.clear_of(torso, neck, by=0.028)
    dots = arm.scatter(0.080, 21, lambda p: p[2] > -0.38 and clear(p))

    def leg(u, t):
        c = mix(mix(SAND, GOLD, soft(t, 0.35, 0.05)), CREAM, soft(u, 0.75, 1.0) * 0.5)
        return spots(c, arm, u, t, dots, 0.024)

    apart = haunch.clear_of(torso, shank, by=0.058)
    hip = haunch.scatter(
        0.16, 5, lambda p: apart(p) and p[1] < -0.41
    )  # none on the round knee, it would tear
    seam2, solid2 = haunch.clear_of(torso, shank, by=0.028), far_from(haunch, hip, 0.1)
    knee = haunch.scatter(0.075, 6, lambda p: seam2(p) and solid2(p))

    def thigh(u, t):
        return spots(rosettes(fur(haunch.at(u, t)), haunch, u, t, hip, 0.05), haunch, u, t, knee, 0.02)

    def ringed(u, t):
        c = mix(mix(GOLD, SAND, soft(u, 0.1, 0.6)), CREAM, soft(u, 0.62, 0.86) * soft(t, 0.25, 0.5))
        for k, s in enumerate(np.linspace(0.1, 0.89, 11)):
            wide = 0.013 + 0.011 * s
            band = soft(abs(t - s - 0.007 * np.sin(u * 9 + k)), wide, wide * 0.5)
            gap = 1 - soft(u, 0.55 + 0.35 * s, 0.72 + 0.35 * s) * (s < 0.85)
            broken = 1 - 0.95 * (s < 0.55) * spot(u, t, 0.40 + 0.12 * sin(k * 3), s, 0.13, 0.06, 0.6)
            c = mix(c, INK, band * gap * broken)
        return mix(c, INK, soft(t, 0.93, 0.955))

    def face(u, t):
        p = skull.at(u, t)
        x, y, z = p[..., 0], p[..., 1], p[..., 2]
        front = soft(y, 0.0, 0.08)
        c = mix(SAND, GOLD, soft(z, 0.0, 0.16))
        c = mix(c, CREAM, soft(z - 0.32 * x, -0.06, -0.13))
        c = mix(c, CREAM, spot(x, z, 0.0, -0.05, 0.085, 0.07, 0.3))
        c = mix(c, "f6d79c", spot(x, z, 0.105, 0.113, 0.05, 0.025, 0.2) * front * 0.85)
        c = mix(c, "e8936a", spot(x, z, 0.182, -0.062, 0.056, 0.04, 0.02) * front * 0.62)
        c = seat.paint(c, p, "d3a566", INK)
        c = mix(c, INK, dab(x, z, 0.066, -0.018, 0.011, 2.4, 0.9, 0.4) * front * 0.75)
        for a, b, r in [
            (0.0, 0.118, 0.012), (0.036, 0.142, 0.013), (0.032, 0.09, 0.010), (0.074, 0.16, 0.014),
            (0.0, 0.165, 0.014), (0.045, 0.186, 0.014), (0.118, 0.162, 0.013), (0.16, 0.128, 0.014),
            (0.197, 0.082, 0.014), (0.0, 0.207, 0.014), (0.092, 0.198, 0.013),
        ]:  # fmt: skip
            c = mix(c, INK, dab(x, z, a, b, r, 1.35, 0.9, 0.45) * soft(y, -0.02, 0.06))
        return spots(spots(c, skull, u, t, temple, 0.0135, 1.5), skull, u, t, nape, 0.016)

    def pad(u, t):
        c = mix("ecca98", "ffeed0", soft(t, 0.1, 0.55))
        for a, b in [(0.36, 0.56), (0.47, 0.64), (0.45, 0.46), (0.58, 0.55), (0.56, 0.4)]:
            c = mix(c, "6e4a3a", spot(u, t, a, b, 0.034, 0.052, 0.4) * 0.85)
        return c

    def ear(u, t):
        c = mix(GOLD, mix("d58f68", "f0c08c", soft(t, 0.2, 0.75)), spot(u, t, 0.0, 0.46, 0.33, 0.36, 0.3))
        c = mix(c, INK, soft(u, 0.5, 0.6))
        return mix(c, "f6e4c4", spot(u, t, 1.0, 0.5, 0.2, 0.17, 0.4))

    ruff = neck.scatter(0.088, 9, neck.clear_of(torso, by=0.045))
    seat = Seat(skull, (0.117, 0.22, 0.03), 0.05)
    temple = [
        (0.212, 0.13, 0.0),
        (0.23, 0.10, -0.05),
        (0.21, 0.09, -0.098),
        (0.176, 0.10, -0.126),
        (0.238, 0.08, 0.045),
    ]
    temple = [skull.near(*q) for q in temple]
    away = far_from(skull, temple, 0.07)
    nape = skull.scatter(0.075, 4, lambda p: p[1] < -0.05 and p[2] > -0.1 and away(p))
    m = Zoo(
        body=((0, 0, 104, 170), body),
        face=((104, 0, 152, 116), face),
        tail=((104, 116, 56, 108), ringed),
        leg=((160, 116, 56, 108), leg),
        haunch=((0, 170, 60, 54), thigh),
        neck=((60, 170, 44, 54), lambda u, t: spots(fur(neck.at(u, t)), neck, u, t, ruff, 0.023, 1.7)),
        pad=((216, 116, 40, 48), pad),
        ear=((216, 164, 40, 40), ear),
        toe=(
            (128, 224, 32, 32),
            lambda u, t: mix(
                mix("efcf9b", SAND, soft(u, 0.1, 0.4)), "a67a48", spot(u, t, 0.52, 0.5, 0.16, 0.5, 0.2) * 0.8
            ),
        ),
    )
    m.gaze(GOLD, INK, 0.2, "5f9c86", "b9d6a0")
    m.bone("chest", (0, 0, 0.02))
    m.breathe("chest", 0.03)
    m.bone(
        "head",
        (0.04, 0.48, 0.52),
        "chest",
        # A long look at the visitor, a lazy glance along the wall, and back.
        lambda t: (0.03 * sin(2 * t + 0.4), 0.03 * sin(t), -0.05 + 0.10 * sin(t) + 0.05 * sin(2 * t)),
    )
    m.clay = 0.08
    m.add(torso, 18, "body", "chest")
    m.add(neck, 14, "neck", lambda p: blend("chest", "head", float(soft(p[2], 0.42, 0.66))))
    m.add(haunch, 14, "haunch", "root")
    m.add(haunch, 10, "haunch", "root", -1)
    m.add(shank, 10, "leg", "root")
    m.add(shank, 8, "leg", "root", -1)
    m.add(fore, 12, "leg", "root", -1)
    m.bone("arm", (0.33, 0.41, 0.10), "chest", lambda t: (0.035 * sin(2 * t + 1.1), 0.02 * sin(t), 0))
    m.add(arm, 12, "leg", lambda p: blend("chest", "arm", float(soft(p[0], 0.24, 0.40))))
    m.toes((0.143, 0.925, 0.046), 0.092, "root", yaw=0.1, side=-1)
    m.toes((0.255, -0.200, 0.045), 0.084, "root", yaw=-0.1)
    m.toes((0.415, 0.560, -0.490), 0.090, "arm", pitch=-1.1)

    names = ["tail0", "tail1", "tail2", "tail3"]
    pivots = [(0.33, -0.95, 0.075), (0.43, -0.90, -0.2), (0.425, -0.86, -0.46), (0.40, -0.76, -0.69)]
    for k, name in enumerate(names):  # a pendulum with a lazy lag and a flick at the end
        amp, lag = [0.09, 0.13, 0.17, 0.26][k], 0.55 * k
        m.bone(
            name,
            pivots[k],
            names[k - 1] if k else "chest",
            lambda t, a=amp, g=lag, k=k: (
                a * sin(2 * t - g) + (0.22 * max(0, cos(t - 2.2 - 0.25 * k)) ** 24 if k > 1 else 0),
                0.35 * a * sin(t - g),
                0,
            ),
        )

    def hang(p):
        if p[2] > 0.15 and p[0] < 0.3:
            return blend("chest", "tail0", float(soft(p[0], 0.18, 0.34)))
        for k, z in enumerate((-0.2, -0.46, -0.68)):
            if p[2] > z - 0.06:
                return blend(names[k], names[k + 1], float(soft(-p[2], -z - 0.07, -z + 0.07)))
        return names[3]

    m.clay = 0.08
    m.add(tail, 10, "tail", hang)

    with m.frame((0.09, 0.68, 0.70), yaw=-0.95, pitch=-0.1):
        m.clay = 0.04
        m.add(skull, 26, "face", "head")
        for s in (-1, 1):
            m.clay = 0.028
            m.oval((0.056, 0.235, -0.082), (0.077, 0.064, 0.056), 14, 8, "pad", "head", s)
            ear = m.bone(
                "ear%d" % s,
                (0.165 * s, -0.03, 0.165),
                "head",
                lambda t, d=s: (0.30 * max(0, cos(t + 0.8 * d)) ** 40, 0.12 * d * sin(2 * t), 0),
            )
            m.oval((0.178, -0.03, 0.196), (0.07, 0.036, 0.07), 14, 8, "ear", ear, s, _cup(0.016))
            m.clay = 0.0
            m.lash(
                [(0, 0.298, -0.066), (0.012, 0.299, -0.1), (0.045, 0.302, -0.113), (0.082, 0.288, -0.1)],
                0.0052, "ink", "head", s,
            )  # fmt: skip
        m.loft(
            [
                (0, 0.292, -0.062, 0, 0),
                (0, 0.298, -0.054, 0.020, 0.014),
                (0, 0.299, -0.036, 0.036, 0.020),
                (0, 0.292, -0.022, 0.030, 0.018),
                (0, 0.284, -0.014, 0, 0),
            ],
            14,
            "nose",
            "head",
        )
        m.watch(seat, lambda t: 1 - 1.02 * pulse(t, 0.9, 0.17))
    return m


# ---------------------------------------------------------------- Masai giraffe


def masai_giraffe():
    """Standing square, head at the height of the deck, chewing and thinking of nothing."""
    TAN, PALE, LIVER, HEART, INK, MANE = "e9c185", "f6dfb4", "6d3a21", "4f2818", "33211d", "8a4826"

    torso = Shape(
        limb(
            [
                (0, 0.66, 2.50, 0.265, 0.36),
                (0, 0.42, 2.50, 0.395, 0.505),
                (0, 0.10, 2.46, 0.465, 0.525),
                (0, -0.26, 2.39, 0.485, 0.495),
                (0, -0.62, 2.33, 0.450, 0.440),
                (0, -0.90, 2.29, 0.355, 0.370),
            ],
            11,
            (0.6, 0.6),
        ),
        axis="back",
    )
    neck = Shape(
        limb(
            [
                (0, 0.40, 2.62, 0.33, 0.44),
                (0, 0.66, 2.98, 0.262, 0.335),
                (0, 0.88, 3.45, 0.212, 0.255),
                (0, 1.07, 3.98, 0.184, 0.212),
                (0, 1.22, 4.48, 0.172, 0.190),
                (0, 1.32, 4.88, 0.178, 0.190),
            ],
            14,
            (0.5, 0.8),
            lean=0.4,
        ),
        front=(0, 1, 0),
    )
    skull = Shape(
        [
            (0, 0.615, -0.130, 0, 0),
            (0, 0.605, -0.128, 0.085, 0.062),
            (0, 0.565, -0.120, 0.142, 0.104),
            (0, 0.490, -0.100, 0.170, 0.132),
            (0, 0.390, -0.070, 0.168, 0.140),
            (0, 0.280, -0.030, 0.166, 0.150),
            (0, 0.170, 0.008, 0.190, 0.178),
            (0, 0.060, 0.034, 0.224, 0.210),
            (0, -0.050, 0.050, 0.240, 0.226),
            (0, -0.150, 0.050, 0.224, 0.216),
            (0, -0.235, 0.040, 0.170, 0.172),
            (0, -0.285, 0.030, 0.095, 0.100),
            (0, -0.300, 0.026, 0, 0),
        ],
        axis="back",
    )
    jaw = Shape(
        limb(
            [
                (0, 0.02, -0.115, 0.115, 0.080),
                (0, 0.20, -0.150, 0.118, 0.082),
                (0, 0.38, -0.195, 0.112, 0.072),
                (0, 0.52, -0.218, 0.100, 0.056),
            ],
            7,
            (0.6, 0.7),
        ),
        axis="front",
    )
    fore = Shape(
        limb(
            [
                (0.215, 0.42, 2.36, 0.150, 0.250),
                (0.265, 0.43, 1.86, 0.138, 0.172),
                (0.275, 0.44, 1.32, 0.106, 0.118),
                (0.275, 0.45, 1.12, 0.116, 0.130),
                (0.275, 0.435, 0.90, 0.092, 0.100),
                (0.275, 0.43, 0.42, 0.082, 0.088),
                (0.275, 0.44, 0.22, 0.096, 0.104),
                (0.275, 0.455, 0.10, 0.108, 0.120),
            ],
            15,
            (0.6, 0.2),
            2,
        ),
        front=(0, 1, 0),
    )
    hind = Shape(
        limb(
            [
                (0.190, -0.68, 2.30, 0.190, 0.310),
                (0.255, -0.74, 1.84, 0.160, 0.215),
                (0.270, -0.86, 1.36, 0.108, 0.130),
                (0.270, -0.90, 1.16, 0.108, 0.128),
                (0.270, -0.87, 0.90, 0.090, 0.100),
                (0.270, -0.83, 0.42, 0.082, 0.088),
                (0.270, -0.82, 0.22, 0.096, 0.104),
                (0.270, -0.80, 0.10, 0.108, 0.120),
            ],
            15,
            (0.6, 0.2),
            2,
        ),
        front=(0, 1, 0),
    )
    tail = Shape(
        limb(
            [
                (0, -1.00, 2.50, 0.060, 0.060),
                (0, -1.13, 2.36, 0.048, 0.048),
                (0, -1.17, 2.05, 0.036, 0.036),
                (0, -1.17, 1.72, 0.030, 0.030),
                (0, -1.165, 1.52, 0.060, 0.060),
                (0, -1.16, 1.32, 0.072, 0.072),
                (0, -1.155, 1.12, 0.030, 0.030),
            ],
            15,
            (0.5, 1.4),
        ),
        front=(0, -1, 0),
    )

    def spread(p):  # how far apart: large on the body, smaller up the neck and down to the hooves
        return 0.17 + 0.19 * float(soft(p[2], 0.7, 2.2)) - 0.15 * float(soft(p[2], 2.9, 4.9))

    coat = Coat(
        [torso, neck, fore, hind],
        spread,
        4,
        lambda p: 0.17 < p[2] and not (p[2] < 2.02 and abs(p[0]) < 0.12),
        midline=[(neck, 0.0), (torso, 0.0)],
        fill=(1.0, 0.62),
    )

    def patched(form):
        """The Masai pattern: every mark grows a jagged vine leaf until it nearly touches the next one."""

        def paint(u, t):
            p = form.at(u, t)
            first, second = np.full(np.shape(u), 9.0), np.full(np.shape(u), 9.0)
            for k, size, a, b, d in coat.each(p):
                w = np.arctan2(b, a) + k * 2.4
                n = 5 + k % 3
                lobe = (0.5 + 0.5 * np.cos(n * w + 0.9 * np.sin(w + k) + 0.5 * np.sin(2 * w + 3 * k))) ** 0.7
                uneven = 1 + 0.16 * np.sin(w + 1.7 * k) + 0.08 * np.sin(3 * w + k)
                q = d / (size * uneven * (0.44 + 0.27 * lobe + 0.04 * np.cos(3 * n * w + 2.3 * k)))
                nearer = q < first
                second = np.where(nearer, first, np.minimum(second, q))
                first = np.where(nearer, q, first)
            c = mix(PALE, TAN, soft(p[..., 2], 1.95, 2.35))
            c = mix(c, LIVER, soft(first, 1.10, 0.90) * soft(second - first, 0.03, 0.17))
            return mix(c, HEART, soft(first, 0.75, 0.15) * 0.6)

        return paint

    seat = Seat(skull, (0.196, 0.135, 0.080), 0.064, 0.12, 0.30)
    freckles = skull.scatter(
        0.085, 12, lambda p: -0.22 < p[1] < 0.30 and -0.12 < p[2] < 0.12 and abs(p[0]) > 0.1
    )
    freckles = [f for f in freckles if np.linalg.norm(skull.at(*f) - seat.at) > 0.105]

    def face(u, t):
        p = skull.at(u, t)
        y, z = p[..., 1], p[..., 2]
        c = mix(TAN, "c98a52", soft(z, 0.10, 0.24) * soft(y, 0.42, 0.20) * 0.8)  # brown bridge and forehead
        c = mix(c, PALE, soft(z, 0.02, -0.10) * soft(y, -0.2, 0.0) * 0.9)
        c = mix(c, "f3dcb6", soft(y, 0.36, 0.50) * 0.9)  # velvet lips
        c = mix(c, PALE, dab(np.linalg.norm(p - seat.at, axis=-1), 0, 0, 0, 0.115, 1, 0, 0.5) * 0.9)
        c = spots(c, skull, u, t, freckles, 0.021, 1.2, "a5653a")
        a, b, _ = skull.local(u, t, *skull.near(0.115, 0.555, -0.055))
        c = mix(c, "6d4433", dab(a, b, 0, 0, 0.018, 1.9, 0.9, 0.5))  # nostril
        a, b, _ = skull.local(u, t, *skull.near(0.17, 0.33, -0.09))
        c = mix(c, "ec9a72", dab(a, b, 0, 0, 0.055, 1.3, 0, 0.05) * 0.5)
        return seat.paint(c, p, "cf9a63", INK)

    def chin(u, t):
        return mix("f3dcb6", PALE, soft(t, 0.8, 0.3))

    def ear(u, t):
        c = mix(TAN, mix("e59a72", "f8c79c", soft(t, 0.2, 0.8)), spot(u, t, 0.0, 0.5, 0.36, 0.46, 0.3))
        return mix(c, "b0713f", soft(u, 0.5, 0.7) * 0.8)

    def hoof(u, t):
        c = mix("4a332b", "6a4a3c", soft(t, 0.2, 0.9))
        return mix(c, "2c1d1b", soft(u, 0.10, 0.04) * 0.9)

    def rope(u, t):
        return mix(
            mix(TAN, LIVER, soft(t, 0.15, 0.5) * 0.35), INK, soft(t + 0.012 * np.sin(u * 40), 0.60, 0.66)
        )

    m = Zoo(
        body=((0, 0, 96, 100), patched(torso)),
        face=((96, 0, 112, 112), face),
        fore=((208, 0, 48, 112), patched(fore)),
        neck=((0, 100, 64, 124), patched(neck)),
        hind=((208, 112, 48, 112), patched(hind)),
        jaw=((64, 112, 48, 48), chin),
        ear=((112, 112, 48, 48), ear),
        hoof=((160, 112, 48, 40), hoof),
        mane=((64, 160, 32, 64), lambda u, t: mix(MANE, "6b3820", (1 - hair(t, u, 13)) * 0.6)),
        horn=(
            (96, 160, 32, 64),
            lambda u, t: mix(mix(TAN, "c98a52", t), INK, soft(t + 0.01 * np.sin(u * 30), 0.52, 0.60)),
        ),
        rope=((128, 160, 32, 64), rope),
    )
    m.gaze("cf9a63", INK, 0.17, "4a2b22", "8b5a3a", 0.72)
    m.bone("chest", (0, 0.0, 2.35))
    m.breathe("chest", 0.018)
    m.bone("neck0", (0, 0.45, 2.75), "chest", lambda t: (0.012 * sin(t + 0.6), 0.010 * sin(t), 0.02 * sin(t)))
    m.bone(
        "neck1",
        (0, 0.98, 3.75),
        "neck0",
        lambda t: (0.022 * sin(t - 0.2), 0.012 * sin(t - 0.6), 0.03 * sin(t - 0.5)),
    )

    def rise(p):
        z = p[2] - 0.30 * (p[1] - 0.9)
        if z < 3.2:
            return blend("chest", "neck0", float(soft(z, 2.55, 3.05)))
        if z < 4.35:
            return blend("neck0", "neck1", float(soft(z, 3.45, 4.05)))
        return blend("neck1", "head", float(soft(z, 4.55, 4.85)))

    m.clay = 0.14
    m.add(torso, 20, "body", "chest")
    m.add(neck, 18, "neck", rise)
    for form, name in ((fore, "fore"), (hind, "hind")):
        for s in (-1, 1):
            m.clay = 0.14
            m.add(form, 10, name, lambda p: blend("root", "chest", float(soft(p[2], 1.7, 2.3))), s)
            x, y, _ = form.rows[-1][:3]
            m.clay = 0.02
            rows = [
                (x, y + 0.02, -0.0005, 0, 0),
                (x, y + 0.02, 0.0, 0.122, 0.138),
                (x, y + 0.012, 0.05, 0.126, 0.142),
                (x, y, 0.12, 0.112, 0.124),
                (x, y, 0.15, 0, 0),
            ]
            m.loft(rows, 10, "hoof", "root", side=s)

    chew = lambda t: float(soft(t, 0.1, 0.6) * soft(t, 4.75, 4.3) + soft(t, 5.35, 5.7) * soft(t, 6.25, 6.1))
    m.bone(
        "head",
        (0, 1.30, 4.92),
        "neck1",
        lambda t: (
            0.03 * sin(t + 1.0) + 0.012 * chew(t) * sin(8 * t) - 0.05 * pulse(t, 5.0, 0.22),
            0.03 * sin(t + 0.4),
            0.10 * sin(t - 0.9) + 0.012 * chew(t) * sin(8 * t + 0.6),
        ),
    )
    with m.frame((0, 1.49, 5.03), pitch=-0.30, scale=1.17):
        m.clay = 0.07
        m.add(skull, 22, "face", "head")
        m.clay = 0.0
        m.bone(
            "jaw",
            (0, 0.0, -0.10),
            "head",
            lambda t: (-0.02 - 0.045 * chew(t) * (1 - cos(8 * t)) / 2, 0.0, 0.075 * chew(t) * sin(8 * t)),
        )
        m.add(jaw, 14, "jaw", "jaw")
        for s in (-1, 1):
            e = m.bone(
                "ear%d" % s,
                (0.185 * s, -0.14, 0.13),
                "head",
                lambda t, s=s: (
                    0.05 * sin(2 * t + s),
                    s
                    * (
                        0.10 * sin(t + s)
                        + 0.55 * (pulse(t, 2.2 + 0.5 * s, 0.09) + 0.7 * pulse(t, 2.5 + 0.5 * s, 0.09))
                    ),
                    s * 0.30 * pulse(t, 4.6 - 0.8 * s, 0.13),
                ),
            )
            m.clay = 0.02
            blade = limb(
                [
                    (0.165, -0.14, 0.125, 0.030, 0.030),
                    (0.235, -0.145, 0.150, 0.072, 0.026),
                    (0.335, -0.150, 0.175, 0.088, 0.024),
                    (0.435, -0.155, 0.190, 0.055, 0.018),
                    (0.485, -0.158, 0.194, 0.018, 0.012),
                ],
                8,
                (0.6, 1.2),
                2,
            )
            m.add(Shape(blade, front=(0, 1, 0), shape=_cup(0.012)), 12, "ear", e, s)
            horn = limb(
                [
                    (0.082, -0.075, 0.22, 0.050, 0.050),
                    (0.092, -0.105, 0.33, 0.038, 0.038),
                    (0.098, -0.125, 0.42, 0.040, 0.040),
                    (0.100, -0.132, 0.475, 0.056, 0.056),
                ],
                7,
                (0.4, 0.8),
            )
            m.clay = 0.035
            m.add(Shape(horn, front=(0, 1, 0)), 10, "horn", "head", s)
            m.clay = 0.0
            line = [
                (0, 0.60, -0.190),
                (0.055, 0.590, -0.186),
                (0.110, 0.535, -0.170),
                (0.146, 0.450, -0.132),
                (0.160, 0.385, -0.086),
            ]
            m.lash([tuple(skull.on(*q, out=0.001)[0]) for q in line], 0.0062, "ink", "head", s)
        m.watch(
            seat,
            lambda t: 1 - 1.02 * (pulse(t, 1.3, 0.13) + pulse(t, 5.1, 0.15)),
            lashes=[
                (-0.75, 0.70, 0.55),
                (-0.30, 1.0, 0.72),
                (0.2, 1.04, 0.85),
                (0.66, 0.84, 0.95),
                (0.95, 0.5, 0.85),
            ],
        )

    crest = [
        (0, 1.215, 5.13, 0.022, 0.060),
        (0, 1.13, 4.80, 0.030, 0.075),
        (0, 0.99, 4.20, 0.034, 0.085),
        (0, 0.76, 3.60, 0.036, 0.095),
        (0, 0.42, 3.13, 0.036, 0.085),
        (0, 0.14, 2.96, 0.026, 0.045),
    ]
    m.clay = 0.0
    m.add(Shape(limb(crest, 12), front=(0, -1, 0.2)), 8, "mane", rise)

    names = ["tail0", "tail1", "tail2"]
    for k, (name, at) in enumerate(zip(names, [(0, -1.03, 2.48), (0, -1.17, 2.05), (0, -1.17, 1.66)])):
        amp, lag = [0.10, 0.14, 0.24][k], 0.7 * k
        m.bone(
            name,
            at,
            names[k - 1] if k else "chest",
            lambda t, a=amp, g=lag: (
                0.25 * a * sin(2 * t - g),
                a * sin(2 * t - g)
                + 1.6 * a * (pulse(t, 3.4 + 0.25 * g, 0.22) - pulse(t, 3.95 + 0.25 * g, 0.22)),
                0,
            ),
        )

    def hang(p):
        if p[2] > 2.2:
            return blend("chest", "tail0", float(soft(p[2], 2.50, 2.38)))
        if p[2] > 1.85:
            return blend("tail0", "tail1", float(soft(p[2], 2.15, 1.95)))
        return blend("tail1", "tail2", float(soft(p[2], 1.78, 1.58)))

    m.clay = 0.05
    m.add(tail, 8, "rope", hang)
    return m.resize(1.06)  # a tall bull: his face comes up to the people on the feeding deck


# ---------------------------------------------------------------- orangutan


def orangutan():
    """Sitting with an elbow on the knee and the chin on the fist, a leafy twig in the other hand."""
    RUST, DARK, LIGHT, SKIN, FAIR, INK = "9c4520", "642b18", "cf7739", "7a5344", "cfa58b", "2d1a19"

    base = limb(
        [
            (0, -0.03, 0.12, 0.360, 0.330),
            (0, 0.00, 0.32, 0.388, 0.352),
            (0, 0.02, 0.56, 0.352, 0.320),
            (0, 0.04, 0.78, 0.325, 0.280),
            (0, 0.05, 0.95, 0.300, 0.245),
            (0, 0.06, 1.06, 0.220, 0.190),
        ],
        11,
        (0.36, 0.6),
    )[3:]
    base = [(0, -0.03, 0.03, 0, 0), (0, -0.03, 0.015, 0.385, 0.350), *base]
    torso = Shape(base, front=(0, 1, 0), shape=hem(len(base), 1, (0, 0, -0.012), 18, 0.17))
    skull = Shape(
        [
            (0, 0.012, -0.235, 0, 0),
            (0, 0.012, -0.225, 0.088, 0.086),
            (0, 0.012, -0.192, 0.158, 0.145),
            (0, 0.008, -0.138, 0.212, 0.188),
            (0, 0.000, -0.068, 0.244, 0.214),
            (0, -0.006, 0.010, 0.254, 0.226),
            (0, -0.012, 0.090, 0.243, 0.219),
            (0, -0.020, 0.156, 0.208, 0.190),
            (0, -0.028, 0.206, 0.152, 0.142),
            (0, -0.034, 0.234, 0.085, 0.080),
            (0, -0.035, 0.243, 0, 0),
        ]
    )

    def nose(p, c, x, y, t):
        p[1] += max(y, 0) * 0.016 * np.exp(-((p[0] / 0.042) ** 2) - ((p[2] + 0.050) / 0.026) ** 2)
        return p

    muzzle = Shape(ball((0, 0.200, -0.098), (0.152, 0.122, 0.108), 10), shape=nose)
    upper = Shape(  # shoulder to elbow; the right elbow rests on the knee
        limb(
            [
                (0.215, 0.01, 0.93, 0.125, 0.135),
                (0.335, 0.15, 0.77, 0.120, 0.124),
                (0.405, 0.33, 0.580, 0.106, 0.108),
            ],
            7,
            (0.7, 0.8),
        ),
        front=(0, 1, 0),
    )
    fist_arm = Shape(
        limb(
            [
                (0.400, 0.345, 0.590, 0.098, 0.098),
                (0.300, 0.395, 0.725, 0.092, 0.094),
                (0.190, 0.422, 0.850, 0.064, 0.066),
                (0.145, 0.428, 0.900, 0.046, 0.048),
            ],
            7,
            (0.7, 0.3),
        ),
        front=(0, 1, 0),
    )
    reach = Shape(
        limb(
            [
                (0.215, 0.01, 0.93, 0.125, 0.135),
                (0.375, 0.10, 0.77, 0.118, 0.124),
                (0.480, 0.23, 0.595, 0.104, 0.106),
            ],
            7,
            (0.7, 0.8),
        ),
        front=(0, 1, 0),
    )
    twig_arm = Shape(
        limb(
            [
                (0.478, 0.24, 0.595, 0.096, 0.096),
                (0.430, 0.40, 0.602, 0.090, 0.092),
                (0.352, 0.545, 0.648, 0.052, 0.054),
            ],
            7,
            (0.7, 0.3),
        ),
        front=(0, 0, 1),
    )
    thigh = Shape(
        limb(
            [
                (0.150, 0.06, 0.20, 0.170, 0.175),
                (0.300, 0.26, 0.29, 0.148, 0.156),
                (0.400, 0.42, 0.355, 0.124, 0.126),
            ],
            7,
            (0.5, 0.8),
        ),
        front=(0, 0, 1),
    )
    shin = Shape(
        limb(
            [
                (0.375, 0.462, 0.290, 0.076, 0.078),
                (0.322, 0.552, 0.205, 0.084, 0.086),
                (0.238, 0.635, 0.105, 0.058, 0.060),
            ],
            7,
            (0.7, 0.4),
        ),
        front=(0, 1, 0),
    )
    beard = [
        (0, 0.03, -0.12, 0, 0),
        (0, 0.040, -0.222, 0.212, 0.200),
        (0, 0.022, -0.150, 0.238, 0.206),
        (0, 0.000, -0.070, 0.252, 0.202),
        (0, -0.008, 0.005, 0.248, 0.188),
    ]
    beard = Shape(beard, shape=hem(5, 1, (0, 0.012, -0.105), 20, 0.10))

    def fur(form, n, rows, seed, up=False):
        """Long red hair, sunlit on the shoulders and the crown. up: it falls back toward the elbow."""

        def paint(u, t):
            z = form.at(u, t)[..., 2]
            c = mix(mix(DARK, RUST, soft(z, -0.25, 0.35)), LIGHT, soft(z, 0.60, 1.20) * 0.38)
            return strands(c, u, 1 - t if up else t, n, rows, LIGHT, DARK, seed, 0.46)

        return paint

    seat = Seat(skull, (0.086, 0.21, 0.046), 0.044, 0.08, 0.2)

    def face(u, t):
        p = skull.at(u, t)
        x, y, z = p[..., 0], p[..., 1], p[..., 2]
        c = mix(RUST, LIGHT, soft(z, -0.05, 0.22) * 0.42)
        c = strands(c, u, 1 - t, 15, 5, LIGHT, DARK, 0.7, 0.46)
        jag = 0.05 * np.sin(np.arctan2(z - 0.02, x) * 23) + 0.03 * np.sin(np.arctan2(z - 0.02, x) * 41)
        ring = np.minimum(
            ((x - 0.075) / 0.118) ** 2 + ((z - 0.040) / 0.100) ** 2,
            (x / 0.175) ** 2 + ((z + 0.105) / 0.120) ** 2,
        )
        skin = soft(ring + jag, 1.06, 0.92) * soft(y, 0.02, 0.08)
        s = mix(SKIN, "966a57", soft(z, -0.12, 0.05) * 0.6)
        s = mix(s, FAIR, dab(x, z, 0.088, 0.040, 0.066, 1.12, 0.1, 0.35) * 0.95)
        s = mix(s, "b48770", spot(x, z, 0.0, -0.07, 0.17, 0.12, 0.3))
        s = mix(s, "e39a78", dab(x, z, 0.142, -0.036, 0.040, 1.2, 0, 0.05) * 0.55)
        c = mix(c, s, skin)
        c = mix(
            c, "e39650", dab(x, z, 0.092, 0.143, 0.016, 2.6, -0.12, 0.45) * soft(y, 0.0, 0.08) * 0.9
        )  # brow
        return seat.paint(c, p, "a87d68", INK)

    def snout(u, t):
        p = muzzle.at(u, t)
        x, y, z = p[..., 0], p[..., 1], p[..., 2]
        c = mix("a67a66", FAIR, soft(z, -0.17, -0.05))
        c = mix(c, "b48770", soft(y, 0.262, 0.205))
        c = mix(c, INK, dab(x, z, 0.019, -0.058, 0.0085, 1.45, 0.6, 0.4) * soft(y, 0.24, 0.28))
        return c

    def ruff(u, t):
        z = beard.at(u, t)[..., 2]
        c = mix(mix(RUST, LIGHT, soft(z, -0.05, 0.22) * 0.42), LIGHT, soft(z, -0.16, -0.32) * 0.6)
        return strands(c, u, 1 - t, 15, 2, LIGHT, DARK, 3.3, 0.46)

    def lock(u, t):
        c = mix(RUST, LIGHT, soft(t, 0.30, 0.95) * 0.5)
        return strands(c, u, t, 3, 2, LIGHT, DARK, 2.0, 0.35)

    def palm(u, t):
        return mix(SKIN, "87604f", soft(u, 0.7, 0.1) * 0.7)

    def leaf(u, t):
        return mix(mix("6f9a45", "4c7a3c", soft(t, 0.8, 0.1)), "a9c465", soft(abs(u - 0.5), 0.42, 0.5))

    m = Zoo(
        torso=((0, 0, 96, 112), fur(torso, 14, 6, 0.3, True)),
        face=((96, 0, 112, 112), face),
        upper=((208, 0, 48, 56), fur(upper, 6, 3, 1.1)),
        reach=((208, 56, 48, 56), fur(reach, 6, 3, 2.1)),
        fist_arm=((0, 112, 48, 56), fur(fist_arm, 5, 3, 3.1, True)),
        twig_arm=((48, 112, 48, 56), fur(twig_arm, 5, 3, 4.1)),
        thigh=((0, 168, 48, 56), fur(thigh, 6, 3, 5.1)),
        shin=((48, 168, 48, 56), fur(shin, 5, 3, 6.1)),
        snout=((96, 112, 80, 64), snout),
        lock=((176, 112, 40, 56), lock),
        palm=((96, 176, 40, 24), palm),
        beard=((96, 200, 40, 24), ruff),
        leaf=((136, 176, 40, 48), leaf),
        twig=((216, 112, 40, 48), gradient("7b5a3c", "9a7550")),
        toe=((216, 160, 40, 32), gradient("7a5647", "8f6857")),
        lip=((216, 192, 40, 32), INK),
    )
    m.gaze("a87d68", INK, 0.19, "4a2b20", "8a5530", 0.74)
    m.bone("chest", (0, 0.0, 0.25))
    m.breathe("chest", 0.022)
    m.clay = 0.09
    m.add(torso, 18, "torso", "chest")
    m.add(upper, 12, "upper", "chest")
    m.add(reach, 12, "reach", "chest", -1)
    m.add(fist_arm, 11, "fist_arm", lambda p: blend("chest", "root", float(soft(p[2], 0.62, 0.80))))
    for s in (-1, 1):
        m.add(thigh, 12, "thigh", "root", s)
        m.add(shin, 11, "shin", "root", s)

    lift = lambda t: float(soft(t, 1.0, 2.0) * soft(t, 4.6, 3.6))
    m.bone(
        "elbow",
        (-0.480, 0.24, 0.59),
        "chest",
        lambda t: (0.05 * sin(t) + 0.26 * lift(t) + 0.02 * lift(t) * sin(8 * t), 0.0, -0.10 * lift(t)),
    )
    m.bone(
        "wrist",
        (-0.345, 0.56, 0.655),
        "elbow",
        lambda t: (0.06 * sin(2 * t), 0.10 * sin(2 * t + 1) + 0.15 * lift(t), 0),
    )
    m.add(twig_arm, 11, "twig_arm", "elbow", -1)

    def hand(at, bone, side, yaw, pitch, roll, curl):
        """A loose fist: the back of the hand, four fingers bent over, the thumb along the side."""
        with m.frame((at[0] * side, at[1], at[2]), yaw * side, pitch, roll * side):
            m.clay = 0.03
            m.oval((0, 0, 0), (0.070, 0.056, 0.070), 10, 6, "palm", bone, side)
            m.clay = 0.0
            for k in range(4):
                x = (k - 1.5) * 0.034
                m.oval(
                    (x, 0.044, curl - 0.004 * abs(k - 1.5)), (0.019, 0.026, 0.047), 7, 4, "toe", bone, side
                )
            m.oval((-0.066, 0.026, 0.016), (0.019, 0.023, 0.045), 7, 4, "toe", bone, side)

    hand((0.078, 0.440, 0.965), "root", 1, 0.25, 0.25, -0.55, 0.012)
    hand((0.318, 0.595, 0.690), "wrist", -1, 0.5, 0.0, 0.2, 0.0)
    for s in (-1, 1):
        b = m.bone(
            "foot%d" % s,
            (0.23 * s, 0.62, 0.09),
            "root",
            lambda t, s=s: (
                0.10 * sin(2 * t + s) * (0.4 + 0.6 * (s > 0)) + 0.16 * (s > 0) * pulse(t, 5.2, 0.25),
                0.03 * sin(t + s),
                0,
            ),
        )
        with m.frame((0.185 * s, 0.70, 0.085), 0.55 * s, 0.35, -0.35 * s):
            m.clay = 0.04
            m.oval((0, 0, 0), (0.062, 0.118, 0.052), 10, 6, "palm", b, s)
            m.clay = 0.0
            for k in range(4):
                x = (k - 1.5) * 0.031
                m.oval((x, 0.122 - 0.012 * abs(k - 1.2), 0.012), (0.018, 0.046, 0.024), 7, 4, "toe", b, s)
            m.oval((-0.070, 0.036, 0.018), (0.022, 0.050, 0.024), 7, 4, "toe", b, s)

    # The head turns on the fist, so the chin never leaves it.
    m.bone(
        "head",
        (0.09, 0.41, 1.02),
        "root",
        lambda t: (
            0.022 * sin(t + 0.8) + 0.010 * sin(2 * t),
            0.030 * sin(t),
            0.045 * sin(t - 0.4) + 0.05 * lift(t),
        ),
    )
    with m.frame((0.0, 0.200, 1.250), yaw=0.05, roll=0.13):
        m.clay = 0.05
        m.add(skull, 23, "face", "head")
        m.add(muzzle, 19, "snout", "head")
        m.clay = 0.0
        for s in (-1, 1):
            line = [
                (0, 0.32, -0.128),
                (0.045, 0.31, -0.131),
                (0.090, 0.29, -0.124),
                (0.122, 0.25, -0.104),
                (0.138, 0.22, -0.082),
            ]
            m.lash([tuple(muzzle.on(*q, out=0.001)[0]) for q in line], 0.0048, "lip", "head", s)
            m.oval((0.250, -0.01, 0.030), (0.022, 0.030, 0.042), 8, 5, "palm", "head", s)
        m.add(beard, 20, "beard", "head")
        m.clay = 0.05
        for path, r in [
            ([(0.00, -0.08, 0.17), (0.00, -0.04, 0.262), (0.03, 0.060, 0.325)], 0.058),
            ([(-0.07, -0.08, 0.14), (-0.105, -0.05, 0.225), (-0.165, 0.00, 0.270)], 0.046),
        ]:
            m.lock(path, r, "lock", "head")
        m.clay = 0.0
        m.watch(seat, lambda t: 1 - 1.02 * (pulse(t, 0.6, 0.14) + pulse(t, 3.1, 0.26) + pulse(t, 5.6, 0.14)))

    m.clay = 0.05  # long hair hanging from the arms
    for path, r, bone, side in [
        ([(0.395, 0.29, 0.61), (0.462, 0.27, 0.50), (0.482, 0.23, 0.36)], 0.068, "chest", 1),
        ([(0.330, 0.16, 0.76), (0.430, 0.12, 0.65), (0.462, 0.08, 0.50)], 0.066, "chest", 1),
        ([(0.470, 0.20, 0.61), (0.535, 0.16, 0.49), (0.548, 0.12, 0.34)], 0.070, "chest", -1),
        ([(0.370, 0.09, 0.77), (0.470, 0.05, 0.66), (0.500, 0.01, 0.50)], 0.066, "chest", -1),
        ([(0.455, 0.31, 0.60), (0.472, 0.30, 0.49), (0.462, 0.27, 0.37)], 0.060, "elbow", -1),
    ]:
        m.lock(path, r, "lock", bone, side, sides=7)
    m.clay = 0.0

    stick = [(-0.335, 0.60, 0.52), (-0.318, 0.625, 0.70), (-0.285, 0.655, 0.90), (-0.235, 0.665, 1.06)]
    rows = limb([(*q, r, r) for q, r in zip(stick, (0.013, 0.012, 0.010, 0.006))], 7, cap=2)
    m.add(Shape(rows, front=(0, 1, 0)), 6, "twig", "wrist")
    for base, tip, up in [
        ((-0.300, 0.645, 0.82), (-0.420, 0.700, 0.93), (0.3, 1, 0)),
        ((-0.292, 0.650, 0.87), (-0.165, 0.730, 0.93), (0, 1, 0.3)),
        ((-0.270, 0.660, 0.96), (-0.385, 0.690, 1.09), (0.3, 1, 0)),
        ((-0.258, 0.662, 1.00), (-0.130, 0.720, 1.07), (0, 1, 0.3)),
        ((-0.236, 0.665, 1.05), (-0.225, 0.690, 1.21), (0, 1, 0)),
    ]:
        m.leaf(base, tip, 0.042, "leaf", "wrist", up)
    return m.resize(0.87)  # still half a head larger than life, as he is seen from outside the glass


# ---------------------------------------------------------------- red panda


def red_panda():
    """Draped over a limb of its own small tree, legs dangling, nodding off and starting up again."""
    RUST, DEEP, GLOW, CREAM, SOOT, INK = "bd5a2c", "8f3d21", "d9783f", "ffeccd", "432a25", "2f1c1b"

    def doze(t):  # 0 awake, 1 asleep: sinks slowly, wakes with a start
        return float(soft(t, 0.7, 3.2) * soft(t, 5.65, 5.2))

    torso = Shape(
        limb(
            [
                (0.010, 0.27, 1.440, 0.172, 0.160),
                (0, 0.12, 1.425, 0.192, 0.178),
                (0, -0.07, 1.420, 0.205, 0.186),
                (0, -0.26, 1.434, 0.224, 0.212),
                (0, -0.41, 1.412, 0.184, 0.178),
            ],
            11,
            (0.8, 0.85),
        ),
        axis="back",
    )

    def cheeks(p, c, x, y, t):
        p[1] += max(y, 0) ** 7 * 0.032 * np.exp(-(((t - 0.38) / 0.16) ** 2))
        ruff = abs(x) ** 3 * np.exp(-(((t - 0.42) / 0.15) ** 2))
        p[0] += np.sign(x) * 0.044 * ruff
        p[1] += 0.012 * ruff
        p[2] -= 0.016 * ruff
        return p

    skull = Shape(
        [
            (0, 0.028, -0.168, 0, 0),
            (0, 0.028, -0.161, 0.066, 0.064),
            (0, 0.028, -0.139, 0.124, 0.112),
            (0, 0.024, -0.104, 0.178, 0.149),
            (0, 0.017, -0.058, 0.212, 0.174),
            (0, 0.008, -0.006, 0.220, 0.183),
            (0, -0.002, 0.048, 0.207, 0.176),
            (0, -0.010, 0.094, 0.174, 0.152),
            (0, -0.016, 0.129, 0.124, 0.114),
            (0, -0.020, 0.151, 0.067, 0.065),
            (0, -0.021, 0.158, 0, 0),
        ],
        shape=cheeks,
    )
    arm = Shape(
        limb(
            [
                (0.09, 0.13, 1.44, 0.075, 0.095),
                (0.175, 0.145, 1.31, 0.068, 0.080),
                (0.206, 0.155, 1.13, 0.055, 0.061),
                (0.206, 0.165, 1.00, 0.051, 0.055),
                (0.206, 0.180, 0.93, 0.061, 0.066),
            ],
            9,
            (0.9, 0.75),
        ),
        front=(0, 1, 0),
    )
    leg = Shape(
        limb(
            [
                (0.09, -0.29, 1.43, 0.095, 0.125),
                (0.190, -0.28, 1.30, 0.080, 0.100),
                (0.220, -0.25, 1.11, 0.057, 0.066),
                (0.220, -0.24, 0.98, 0.052, 0.057),
                (0.219, -0.225, 0.905, 0.063, 0.068),
            ],
            9,
            (0.9, 0.75),
        ),
        front=(0, 1, 0),
    )
    tail = Shape(
        limb(
            [
                (0.0, -0.40, 1.44, 0.090, 0.090),
                (0.05, -0.56, 1.440, 0.095, 0.095),
                (0.15, -0.665, 1.34, 0.106, 0.106),
                (0.232, -0.70, 1.14, 0.117, 0.117),
                (0.255, -0.69, 0.92, 0.121, 0.121),
                (0.245, -0.66, 0.71, 0.108, 0.108),
                (0.222, -0.62, 0.55, 0.070, 0.070),
            ],
            20,
            (0.8, 1.3),
        ),
        front=(0, 0, 1),
    )
    bough = Shape(
        limb(
            [
                (0, -1.16, 1.06, 0.16, 0.16),
                (0, -0.80, 1.115, 0.135, 0.13),
                (0, -0.35, 1.13, 0.118, 0.112),
                (0, 0.10, 1.145, 0.108, 0.103),
                (0.01, 0.44, 1.165, 0.092, 0.09),
                (0.04, 0.70, 1.15, 0.074, 0.072),
            ],
            11,
            (0.5, 0.2),
            2,
        ),
        front=(0, 0, 1),
    )
    trunk = Shape(  # it goes on below y = 0, for the slope
        limb(
            [
                (0, -1.20, -0.60, 0.27, 0.27),
                (0, -1.20, 0.0, 0.245, 0.245),
                (0.01, -1.19, 0.25, 0.195, 0.19),
                (0.02, -1.17, 0.70, 0.17, 0.165),
                (0.0, -1.18, 1.10, 0.175, 0.17),
                (-0.03, -1.22, 1.45, 0.14, 0.135),
                (-0.05, -1.25, 1.66, 0.125, 0.12),
            ],
            11,
            (0.1, 0.12),
            2,
        ),
        front=(0, 1, 0),
    )

    def coat(p):
        """Rust above, dark belly and legs, the border high on the shoulder and the hip."""
        y, z = p[..., 1], p[..., 2]
        c = mix(RUST, GLOW, soft(z, 1.36, 1.50) * soft(z, 1.62, 1.54) * 0.7)
        c = mix(c, DEEP, soft(z, 1.55, 1.64) * 0.6)
        edge = 1.300 + 0.050 * (np.exp(-(((y - 0.14) / 0.08) ** 2)) + np.exp(-(((y + 0.28) / 0.10) ** 2)))
        edge = edge + 0.012 * np.sin(y * 75) + 0.006 * np.sin(y * 171)
        return mix(c, SOOT, soft(z, edge + 0.018, edge - 0.018))

    def body(u, t):
        return mix(coat(torso.at(u, t)), DEEP, (1 - hair(t, u, 15, 1.0)) * 0.2)

    def limb_paint(form):
        return lambda u, t: mix(coat(form.at(u, t)), "6a4437", soft(u, 0.6, 0.1) * soft(t, 0.35, 0.6) * 0.45)

    def rings(u, t):
        jag = 0.010 * np.sin(u * 23 + 1) + 0.006 * np.sin(u * 51)
        c = mix(DEEP, RUST, soft(t, 0.0, 0.25))
        for k in range(6):
            s = 0.24 + 0.118 * k
            band = soft(abs(t + jag - s), 0.034, 0.022)
            c = mix(c, mix("f6cd95", "e8ab70", soft(u, 0.3, 0.9)), band)
        c = mix(c, SOOT, soft(t + jag, 0.905, 0.925))
        return mix(c, DEEP, (1 - hair(u, t, 11, 2.0)) * 0.2)

    def face(u, t):
        p = skull.at(u, t)
        x, y, z = p[..., 0], p[..., 1], p[..., 2]
        front = soft(y, -0.02, 0.06)
        c = mix(RUST, DEEP, soft(z, 0.07, 0.16) * 0.45 + soft(y, 0.0, -0.12) * 0.3)
        c = mix(c, GLOW, spot(x, z, 0.0, 0.085, 0.075, 0.075, 0.0) * front * 0.7)
        c = mix(c, SOOT, soft(z, -0.118, -0.150) * soft(x, 0.16, 0.12))
        jag = 0.008 * np.sin(z * 190) + 0.005 * np.sin(z * 95 + 1)
        top = 0.004 + 0.20 * (x - 0.13) + 0.004 * np.sin(x * 210)
        cheek = soft(x, 0.092, 0.108) * soft(y, -0.022 + jag, 0.004 + jag) * soft(z, top + 0.012, top - 0.008)
        c = mix(c, CREAM, cheek)
        c = mix(c, CREAM, spot(x, z, 0.0, -0.062, 0.079, 0.064, 0.62) * front)
        c = mix(c, CREAM, spot(x, z, 0.0, -0.005, 0.030, 0.045, 0.1) * front * 0.8)
        c = mix(c, CREAM, dab(x, z, 0.094, 0.074, 0.021, 1.9, 0.22, 0.5) * front)
        tears = stroke(x, z, [(0.084, -0.01), (0.092, -0.07), (0.084, -0.14)], 0.021, 0.5)
        c = mix(c, "a5461f", tears * front)
        c = mix(c, "f0956c", spot(x, z, 0.168, -0.052, 0.036, 0.025, 0.0) * front * 0.6)
        return seat.paint(c, p, "a84e27", INK)

    def ear(u, t):
        c = mix(CREAM, "7b3a28", spot(u, t, 0.0, 0.40, 0.27, 0.32, 0.35))
        c = mix(c, CREAM, spot(u, t, 0.0, 0.17, 0.2, 0.2, 0.1) * 0.9)
        return mix(c, DEEP, soft(u, 0.42, 0.55))

    def bark(u, t):
        c = mix("9a7552", "6a4a38", soft(u, 0.1, 0.8))
        c = mix(c, "4f352b", (1 - hair(u, t * 1.4, 7, 0.6)) ** 3 * 0.75)
        c = mix(c, "b48d63", hair(u, t * 1.4, 7, 0.6) ** 4 * 0.3)
        return mix(c, "dcb47f", soft(t, 0.955, 0.968))

    seat = Seat(skull, (0.087, 0.18, 0.006), 0.041)

    def leaf(u, t):
        return mix(mix("6f9a45", "4c7a3c", soft(t, 0.8, 0.1)), "a9c465", soft(abs(u - 0.5), 0.42, 0.5))

    m = Zoo(
        body=((0, 0, 96, 104), body),
        face=((96, 0, 160, 124), face),
        tail=((0, 104, 72, 120), rings),
        arm=((72, 104, 24, 60), limb_paint(arm)),
        leg=((72, 164, 24, 60), limb_paint(leg)),
        bark=((96, 124, 88, 100), bark),
        ear=((184, 124, 72, 52), ear),
        leaf=((184, 176, 72, 48), leaf),
        toe=((128, 224, 32, 32), "38231f"),
        pad=((160, 224, 32, 32), gradient("fbe3bd", "fff1d6")),
    )
    m.gaze("a84e27", INK, 0.16, "5a3423", "8a5432", 0.7)
    m.bone("chest", (0, -0.08, 1.24))
    m.breathe("chest", 0.045)
    m.clay = 0.07
    m.add(torso, 18, "body", "chest")
    for k, (form, name, y) in enumerate([(arm, "arm", 0.14), (leg, "leg", -0.28)]):
        for s in (-1, 1):
            b = m.bone(
                name + str(s),
                (0.16 * s, y, 1.33),
                "chest",
                lambda t, g=k * 1.9 + s * 0.8, s=s: (0.05 * sin(t + g), -0.02 * s + 0.03 * sin(2 * t + g), 0),
            )
            m.clay = 0.06
            m.add(form, 10, name, lambda p, b=b: blend("chest", b, float(soft(p[2], 1.37, 1.25))), s)
            x, y, z = form.rows[-3][:3]
            m.clay = 0.012
            for a in (-1, 0, 1):
                m.oval(
                    (x + 0.034 * a, y + 0.030 - 0.010 * abs(a), z - 0.030),
                    (0.020, 0.027, 0.033),
                    7,
                    5,
                    "toe",
                    b,
                    s,
                )

    names = ["tail0", "tail1", "tail2"]
    pivots = [(0.08, -0.61, 1.41), (0.232, -0.70, 1.10), (0.25, -0.675, 0.80)]
    for k, name in enumerate(names):
        amp, lag = [0.05, 0.10, 0.17][k], 0.6 * k
        m.bone(
            name,
            pivots[k],
            names[k - 1] if k else "chest",
            lambda t, a=amp, g=lag: (a * sin(2 * t - g) + 0.3 * a * sin(t - g), 0.4 * a * sin(t - g + 1), 0),
        )

    def hang(p):
        if p[1] > -0.60 and p[2] > 1.3:
            return blend("chest", "tail0", float(soft(p[1], -0.44, -0.60)))
        if p[2] > 0.94:
            return blend("tail0", "tail1", float(soft(p[2], 1.20, 1.0)))
        return blend("tail1", "tail2", float(soft(p[2], 0.88, 0.70)))

    m.clay = 0.07
    m.add(tail, 14, "tail", hang)

    m.bone(
        "head",
        (0, 0.24, 1.42),
        "chest",
        lambda t: (
            0.07 - 0.15 * doze(t) + 0.06 * pulse(t, 5.85, 0.22),
            0.06 * doze(t) + 0.02 * sin(t),
            0.05 * sin(t + 0.5),
        ),
    )
    with m.frame((0.03, 0.44, 1.452), yaw=-0.32, roll=0.06):
        m.clay = 0.09
        m.add(skull, 28, "face", "head")
        for s in (-1, 1):
            m.clay = 0.02
            m.oval((0.027, 0.198, -0.062), (0.042, 0.036, 0.031), 12, 6, "pad", "head", s)
            twitch = [0.5 * (s > 0), 0.35 * (s < 0)]
            e = m.bone(
                "ear%d" % s,
                (0.13 * s, -0.01, 0.10),
                "head",
                lambda t, w=twitch: (
                    w[0] * (pulse(t, 4.1, 0.08) + 0.8 * pulse(t, 4.38, 0.08)) + w[1] * pulse(t, 1.6, 0.09),
                    0,
                    0,
                ),
            )
            rows = [
                (0.125, -0.01, 0.050, 0, 0),
                (0.134, -0.01, 0.070, 0.054, 0.034),
                (0.147, -0.01, 0.100, 0.075, 0.038),
                (0.162, -0.01, 0.136, 0.075, 0.035),
                (0.176, -0.01, 0.170, 0.058, 0.028),
                (0.186, -0.01, 0.196, 0.034, 0.019),
                (0.192, -0.01, 0.210, 0, 0),
            ]
            m.loft(rows, 14, "ear", e, side=s, shape=_cup(0.018))
            m.clay = 0.0
            m.lash(
                [(0, 0.236, -0.056), (0.008, 0.236, -0.072), (0.026, 0.235, -0.081), (0.049, 0.223, -0.073)],
                0.0038, "ink", "head", s,
            )  # fmt: skip
        m.loft(
            [
                (0, 0.226, -0.058, 0, 0),
                (0, 0.232, -0.051, 0.014, 0.011),
                (0, 0.233, -0.038, 0.025, 0.015),
                (0, 0.227, -0.027, 0.021, 0.013),
                (0, 0.219, -0.021, 0, 0),
            ],
            12,
            "ink",
            "head",
        )
        m.watch(seat, lambda t: 1 - 1.02 * float(soft(doze(t), 0.2, 0.85)))

    m.clay = 0.09
    m.add(bough, 12, "bark", "root")
    m.add(trunk, 12, "bark", "root")
    m.clay = 0.0
    twig = [(-0.05, -1.24, 1.60), (-0.12, -1.18, 1.80), (-0.14, -1.05, 1.95)]
    stem = [(0.03, 0.64, 1.12), (0.10, 0.78, 1.06), (0.16, 0.90, 1.05)]
    for path, size, up in [(twig, (0.04, 0.028, 0.016), (0, 1, 0)), (stem, (0.03, 0.02, 0.012), (0, 0, 1))]:
        rows = limb([(*p, r, r) for p, r in zip(path, size)], 6, cap=2)
        m.add(Shape(rows, front=up), 7, "bark", "root")
    for base, tip, up in [
        ((-0.12, -1.17, 1.80), (-0.33, -1.08, 1.90), (0, 0, 1)),
        ((-0.12, -1.15, 1.83), (0.08, -1.00, 1.96), (0, 0, 1)),
        ((-0.14, -1.06, 1.94), (-0.20, -0.82, 2.02), (0, 0, 1)),
        ((-0.14, -1.06, 1.94), (-0.05, -1.10, 2.18), (0, 1, 0)),
        ((0.12, 0.82, 1.05), (0.32, 0.78, 1.05), (0, 0, 1)),
        ((0.16, 0.90, 1.05), (0.24, 1.10, 1.01), (0, 0, 1)),
        ((0.15, 0.88, 1.05), (0.02, 1.04, 1.03), (0, 0, 1)),
    ]:
        m.leaf(base, tip, 0.062, "leaf", "root", up)
    return m.resize(0.96)  # larger than life, as the old one was: he has to be found from the path


def _cup(depth):
    """An ear: the front of the oval pushed in, thin at the rim."""

    def form(point, c, x, y, t):
        if y > 0:
            point[1] -= y**3 * depth * 2.2 * sin(pi * t)
        return point

    return form


# ---------------------------------------------------------------- build

RESIDENTS = {
    "amur_leopard": amur_leopard,
    "masai_giraffe": masai_giraffe,
    "orangutan": orangutan,
    "red_panda": red_panda,
}

if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    cli.add_argument("out", type=Path)
    cli.add_argument("--only", choices=RESIDENTS)
    args = cli.parse_args()
    args.out.mkdir(exist_ok=True, parents=True)
    for name in [args.only] if args.only else RESIDENTS:
        RESIDENTS[name]().save(args.out / (name + ".glb"))
