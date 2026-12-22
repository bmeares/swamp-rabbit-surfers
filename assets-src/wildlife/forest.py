"""White-tailed doe, buck and fawn and the red fox, in the Sunday Rides look.

    python3 assets-src/wildlife/forest.py OUT_FOLDER [--only red_fox ...]

NumPy and Pillow only, no Blender, no outside art. The same input gives the same bytes. Then import the game and look.
Metres, +Y nose, +X the animal's right, +Z up; turned to Godot's -Z front only when the file is written.

How it works. A body is a handful of tubes and balls that melt into each other (Flesh). Every part of the mesh is a
net of rings around one tube, and every ring point is moved out to the common melted skin, so a leg grows out of the
flank without a crease and bends well. Paint, shading normals and bone weights are functions of the place on that skin:
two parts that meet agree there, and the far model (_lod1) is the same skin with fewer rings and the same picture.
The clips are written with a few sines and holds. Feet are given as places on the ground and the legs are solved to
reach them, so nothing slides at the speeds in PACE (world/wildlife.gd moves the animals at exactly these).
"""

import argparse
import json
import os
import struct
from concurrent.futures import ProcessPoolExecutor
from io import BytesIO
from math import cos, pi, radians, sin, tau
from pathlib import Path

os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")  # many small products: more threads only wait for each other
import numpy as np
from sunday_friends import Model, Paint, atomic, common, eye, mix, norm, soft, spot

# ---------------------------------------------------------------------------------------------- soft bodies


def through(s, v, q, tame=False):
    """A smooth curve through the values v at s, read at q. tame: never beyond the values themselves."""
    s, v = np.asarray(s, float), np.asarray(v, float)
    h = np.diff(s)[:, None]
    d = np.diff(v, axis=0) / h
    m = np.vstack([d[:1], (d[:-1] * h[1:] + d[1:] * h[:-1]) / (h[1:] + h[:-1]), d[-1:]])
    if tame:
        m[1:-1] = np.where(d[:-1] * d[1:] <= 0, 0, m[1:-1])
        cap = 2.5 * np.vstack([abs(d[:1]), np.minimum(abs(d[:-1]), abs(d[1:])), abs(d[-1:])])
        m = np.clip(m, -cap, cap)
    i = np.clip(np.searchsorted(s, q, "right") - 1, 0, len(s) - 2)
    t = ((q - s[i]) / h[i, 0])[:, None]
    a, b = v[i], v[i + 1]
    return (
        a * (1 + 2 * t) * (1 - t) ** 2
        + h[i] * m[i] * t * (1 - t) ** 2
        + b * t * t * (3 - 2 * t)
        + h[i] * m[i + 1] * t * t * (t - 1)
    )


class Tube:
    """Rows of x, y, z, half width, and the two half heights of an egg-shaped section. The second half height lies on
    the side of `across` x direction: the upper side of a body that runs forward, the front of a leg that runs down."""

    def __init__(self, rows, across=(1, 0, 0), n=100):
        rows = np.array(rows, float)
        s = np.append(0, np.cumsum(np.linalg.norm(np.diff(rows[:, :3], axis=0), axis=1)))
        q = np.linspace(0, s[-1], n)
        self.c = through(s, rows[:, :3], q)
        self.r = through(s, rows[:, 3:6], q, tame=True)
        self.s = np.append(0, np.cumsum(np.linalg.norm(np.diff(self.c, axis=0), axis=1)))
        self.t = norm(np.gradient(self.c, self.s, axis=0))
        across = np.array(across, float)
        self.a = norm(across - self.t * (self.t @ across)[:, None])
        self.b = np.cross(self.a, self.t)
        self.e = self.r.min(axis=1)
        self.caps = self.e[0] * pi / 2, self.e[-1] * pi / 2
        self.long = self.s[-1] + sum(self.caps)

    def near(self, p):
        """Signed distance (negative inside) and the index of the nearest ring."""
        if len(p) > 700:  # small bites stay in the cache
            bites = [self.near(p[i : i + 500]) for i in range(0, len(p), 500)]
            return tuple(np.concatenate(b) for b in zip(*bites))
        x, y, z = (p @ f.T - (f * self.c).sum(axis=1) for f in (self.a, self.b, self.t))
        w, h, e = self.r[:, 0], np.where(y > 0, self.r[:, 1], self.r[:, 2]), self.e
        k0 = np.sqrt((x / w) ** 2 + (y / h) ** 2 + (z / e) ** 2)
        k1 = np.sqrt((x / w**2) ** 2 + (y / h**2) ** 2 + (z / e**2) ** 2)
        d = (k0 - 1) * np.where(k1 > 1e-6, k0 / np.maximum(k1, 1e-6), e)
        i = d.argmin(axis=1)
        return d[np.arange(len(p)), i], i

    def rays(self, angle, v):
        """Start, direction and first guess of the length from the core of the tube, v from end to end (0..1), round
        caps included."""
        lead = v * self.long - self.caps[0]
        s = np.clip(lead, 0, self.s[-1])
        tip = np.where(lead < 0, lead / self.caps[0], np.maximum(lead - self.s[-1], 0) / self.caps[1]) * pi / 2
        pick = lambda f: np.stack([np.interp(s, self.s, f[:, k]) for k in range(f.shape[1])], axis=1)
        c, a, b, t, r = (pick(f) for f in (self.c, self.a, self.b, self.t, self.r))
        x, y = np.sin(angle), np.cos(angle)
        h = np.where(y > 0, r[:, 1], r[:, 2])
        d = (a * (r[:, 0] * x)[:, None] + b * (h * y)[:, None]) * np.cos(tip)[:, None]
        d += t * (r.min(axis=1) * np.sin(tip))[:, None]
        long = np.linalg.norm(d, axis=1)
        return c, d / long[:, None], long

    def at(self, point):
        """How far along the tube (metres) a place lies."""
        return self.s[np.linalg.norm(self.c - np.array(point), axis=1).argmin()]


class Ball(Tube):
    """An egg: centre, radii across, along and up, and how far its nose is lifted."""

    def __init__(self, center, radii, lift=0.0, turn=0.0):
        self.c = np.array([center], float)
        w, d, h = radii
        self.r = np.array([[w, h, h]], float)
        self.e = np.array([d], float)
        self.t = np.array([[-sin(turn) * cos(lift), cos(turn) * cos(lift), sin(lift)]])
        self.a = np.array([[cos(turn), sin(turn), 0]])
        self.b = np.cross(self.a, self.t)
        self.s = np.zeros(1)


def melt(a, b, k):
    """The smaller of two distances with a soft corner of size k, and how much of it is b."""
    if k <= 0:
        return np.minimum(a, b), (b < a) * 1.0
    h = np.clip(0.5 + 0.5 * (a - b) / k, 0, 1)
    return a + (b - a) * h - k * h * (1 - h), h


class Part:
    def __init__(self, shape, k, bones, spread, limb, carry, lap):
        self.shape, self.k, self.bones, self.spread, self.limb, self.carry = shape, k, bones, spread, limb, carry
        self.lap = k * 0.55 if lap is None else lap


class Flesh:
    """The parts in the order in which they melt together."""

    def __init__(self, rig):
        self.rig = rig
        self.parts = {}

    def add(self, name, shape, k=0.0, bones=None, spread=0.08, limb=False, carry=None, lap=None):
        """bones: one name, or a chain [first, (joint place, half width, next), ...] along the tube.
        carry: the part whose net also covers this one (a cheek is carried by the head).
        lap: how far the nets of two parts run on together where they cross."""
        self.parts[name] = Part(shape, k, bones, spread, limb, carry or name, lap)
        return shape

    def twin(self, name):
        """The same limb on the left side."""
        part = self.parts[name + ".R"]
        shape = object.__new__(type(part.shape))
        shape.__dict__.update(part.shape.__dict__)
        for key in "ctb":
            setattr(shape, key, getattr(part.shape, key) * [-1, 1, 1])
        shape.a = part.shape.a * [1, -1, -1]
        flip = lambda b: b.replace(".R", ".L") if isinstance(b, str) else b
        bones = part.bones
        if isinstance(bones, list):
            bones = [flip(bones[0])] + [
                (np.array(at) * [-1, 1, 1], width, flip(bone)) for at, width, bone in bones[1:]
            ]
        self.parts[name + ".L"] = Part(shape, part.k, flip(bones), part.spread, part.limb, name + ".L", part.lap)

    def dist(self, p, names):
        out = None
        for name in names:
            part = self.parts[name]
            d = part.shape.near(p)[0]
            out = d if out is None else melt(out, d, part.k)[0]
        return out

    def share(self, p, group, others, width=0.03):
        """How much a place belongs to one group of parts rather than to the others (0..1, soft)."""
        q = p.reshape(-1, 3)
        f = soft(0.5 + (self.dist(q, others) - self.dist(q, group)) / width, 0, 1)
        return f.reshape(p.shape[:-1])

    def close(self, p, reach=0.06):
        """Only the parts that can matter near these places."""
        some = p[:: max(1, len(p) // 400)]
        return [n for n, part in self.parts.items() if part.shape.near(some)[0].min() < part.k + reach]

    def skin(self, p, own):
        """Bone weights as a function of the place; a limb never listens to another limb."""
        total, reach = None, None
        for name, part in self.parts.items():
            if part.bones is None or (part.limb and self.parts[own].limb and name != own):
                continue
            d, i = part.shape.near(p)
            w = np.zeros((len(p), len(self.rig.names)))
            if isinstance(part.bones, str):
                w[:, self.rig.names.index(part.bones)] = 1
            else:
                s = part.shape.s[i]
                w[:, self.rig.names.index(part.bones[0])] = 1
                for at, width, bone in part.bones[1:]:
                    f = soft(s - part.shape.at(at), -width, width)[:, None]
                    w *= 1 - f
                    w[:, self.rig.names.index(bone)] += f[:, 0]
            if total is None:
                total, reach = w, d
                continue
            f = soft(0.5 + 0.5 * (reach - d) / part.spread, 0, 1)[:, None]
            total = total * (1 - f) + w * f
            reach = np.minimum(reach, d)
        return total


def march(field, o, d, s, limit=None, steps=9):
    """Walk along the rays until the field says surface, a little faster than is safe, then with measured steps."""
    f = field(o + d * s[:, None])
    step = -f
    for _ in range(steps):
        s1 = np.maximum(s + step, 0.0005)
        if limit is not None:
            s1 = np.minimum(s1, limit)
        f1 = field(o + d * s1[:, None])
        fall = np.where(abs(s1 - s) > 1e-7, (f1 - f) / np.where(s1 == s, 1, s1 - s), 1)
        step = -f1 / np.clip(fall, 0.35, 1.3)
        s, f = s1, f1
    return s


def slope(field, p, e=0.0015):
    n = [field(p + step) - field(p - step) for step in np.eye(3) * e]
    return norm(np.stack(n, axis=1) + 1e-12)


# ---------------------------------------------------------------------------------------------- the animal


class Rig:
    """Bones that all stand straight in the rest pose, so a turn of zero is the modelled shape."""

    def __init__(self):
        self.names, self.pivot, self.parent, self.legs = [], {}, {}, {}
        self.fold = 2.4  # how strongly a hind leg angles its hock when it shortens

    def bone(self, name, pivot, parent=None):
        self.names.append(name)
        self.pivot[name] = np.array(pivot, float)
        self.parent[name] = parent
        return name


class Animal(Model):
    def __init__(self, name):
        super().__init__(Paint())
        common(self.paint)
        self.name = name
        self.rig = Rig()
        self.flesh = Flesh(self.rig)
        self.normals = []
        self.far, self.scale = False, 1.0
        self.chin = None  # how much a place on the head follows the lower jaw

    # ---- skin nets

    def surface(self, part, u, v, once=True, form=None, seam=0.0):
        """Places and normals of the melted skin around one part. v runs along the tube; u runs round it, from the top
        half way round to the bottom where the picture is folded (once), else the whole way round from the seam."""
        shape = self.flesh.parts[part].shape
        angle = u * pi if once else seam + u * tau
        o, d, guess = shape.rays(angle, v)
        carried = [n for n, p in self.flesh.parts.items() if p.carry == part]
        own = lambda p: self.flesh.dist(p, carried)
        s = march(own, o, d, guess)
        p = o + d * s[:, None]
        names = self.flesh.close(p)
        rest = [n for n in names if n not in carried]
        k = max([self.flesh.parts[n].k for n in names] + [0])
        field = lambda q: self.flesh.dist(q, names)
        out = march(field, o, d, s, s + k * 0.7 + 0.004, 14)
        p = o + d * out[:, None]
        n = slope(field, p)
        # Beyond the line where the other part takes over both nets run on together for a hand's breadth, so that no
        # groove shows between them; only then this one dives under the other's skin.
        over = np.full(len(p), -1.0)
        if rest:
            away = np.stack([self.flesh.parts[r].shape.near(p)[0] for r in rest])
            laps = np.array([self.flesh.parts[r].lap for r in rest])[away.argmin(axis=0)]
            over = own(p) - away.min(axis=0) - np.where(laps > 0, np.maximum(laps, self.flesh.parts[part].lap), laps)
        deep = out - s + (0.0 if self.flesh.parts[part].limb else 0.014)
        gap = lambda q, r: np.clip(field(q + n * r) / r, 0, 1)
        shade = 0.5 * gap(p, 0.035) + 0.5 * gap(p, 0.09)
        p = p - d * np.clip(over * 0.8, 0, deep)[:, None]
        if form:
            p = form(p, u, v)
        return p, n, over, shade

    def cover(self, part, tile, sides, rows, once=True, form=None, seam=0.0, twin=False, start=0.0, lifts=False):
        """The net: `sides` faces round and rings at `rows` (0..1; 0 and 1 are the closed ends).
        once: the picture shows one half and is folded round the middle. start: use the picture from here on.
        lifts: a tail that rises; its underside is shaded by its own shape and not by the crease it rests in."""
        origin, span = self.paint.uv[tile]
        rings = []
        us, vs = [], []
        for v in rows:
            end = v in (0, 1)  # a closed end has one point per face, each with its own place in the picture
            n = sides + (0 if once or end else 1)
            rings.append(range(len(us), len(us) + n))
            us += [(i + 0.5 * end) / sides for i in range(n)]
            vs += [v] * n
        us, vs = np.array(us), np.array(vs, float)
        around = us * 2 if once else us
        at = lambda a, b: self.surface(part, a, b, once, form, seam)
        p, n, over, _ = at(around, vs)
        if form:
            e = 0.012
            du = at(around + e, vs)[0] - at(around - e, vs)[0]
            dv = at(around, np.minimum(vs + e, 1))[0] - at(around, np.maximum(vs - e, 0))[0]
            m = np.cross(du, dv)
            flat = np.linalg.norm(m, axis=1) < 1e-9
            m[flat] = n[flat]
            m = norm(m)
            n = m * np.where((m * n).sum(axis=1) < 0, -1, 1)[:, None]
        if lifts:
            shape = self.flesh.parts[part].shape
            alone = slope(lambda q: shape.near(q)[0], p)
            along = shape.t[shape.near(p)[1]]
            alone = norm(alone - along * (alone * along).sum(axis=1)[:, None])
            under = soft(1 - abs(1 - around % 2), 0.62, 0.40)[:, None]
            n = norm(n * (1 - under) + alone * under)
        w = self.flesh.skin(p, part)
        if self.chin and part == "head":
            names = self.rig.names
            jaw = w[:, names.index("head")] * self.chin(p)
            w[:, names.index("head")] -= jaw
            w[:, names.index("jaw")] += jaw
        u = np.minimum(us * 2, 2 - us * 2) if once else us
        uv = origin + span * np.stack([u, start + (1 - start) * vs], axis=1)
        faces = []
        for a, b in zip(rings, rings[1:]):
            for i in range(sides):
                q = [a[i], a[(i + 1) % len(a)], b[i], b[(i + 1) % len(b)]]
                faces += [(q[0], q[2], q[1])] if vs[a[0]] else []
                faces += [(q[1], q[2], q[3])] if vs[b[0]] < 1 else []
        faces = np.array(faces)
        faces = faces[over[faces].min(axis=1) < 0.02]
        # Wind every face with the skin's own normal.
        a, b, c = (p[faces[:, k]] for k in range(3))
        back = (np.cross(b - a, c - a) * n[faces].sum(axis=1)).sum(axis=1) < 0
        faces[back] = faces[back][:, ::-1]
        self.put(p, n, uv, w, faces)
        if twin:
            names = self.rig.names
            other = [names.index(b.replace(".R", ".L")) for b in names]
            left = np.zeros_like(w)
            for i, j in enumerate(other):
                left[:, j] += w[:, i]
            self.put(p * [-1, 1, 1], n * [-1, 1, 1], uv, left, faces[:, ::-1])

    def folds_at(self, part, rows, joints, width):
        """Rows for the net of a leg with three rings close around each joint: up to there it keeps its thickness."""
        shape = self.flesh.parts[part].shape
        for joint in joints:
            v = (shape.at(self.rig.pivot[joint]) + shape.caps[0]) / shape.long
            w = width / shape.long
            rows = [r for r in rows if abs(r - v) > 1.8 * w] + [v - w, v, v + w]
        return sorted(rows)

    def knob(self, part, tile, joint, sides, steps, seam=0.0):
        """A round end inside a joint, on both legs. A straight leg hides it. Where a leg folds right up the skin goes
        flat, and this shows instead of an edge like that of a sawn stick. It wears the paint of the leg around it."""
        shape, (origin, span) = self.flesh.parts[part].shape, self.paint.uv[tile]
        i = shape.near(self.rig.pivot[joint][None])[1][0]
        rings, u, fall = [], [], []
        for j in range(steps + 1):
            pole = j in (0, steps)  # one point per face, as at the closed ends of the nets
            count = sides + (not pole)
            rings.append(range(len(u), len(u) + count))
            u += [(k + 0.5 * pole) / sides for k in range(count)]
            fall += [pi * j / steps] * count
        u, fall = np.array(u), np.array(fall)
        x, y, z, out = np.sin(seam + u * tau), np.cos(seam + u * tau), -np.cos(fall), np.maximum(np.sin(fall), 1e-4)
        plump = 0.7  # between an egg (1) and a barrel (0)
        way = np.stack([x * out**plump, y * out**plump, z], axis=1)
        # Shaded like the leg on the side of the leg, so that the light runs on from one to the other.
        face = np.stack([x * out ** (2 - plump), y * out ** (2 - plump), plump * np.maximum(z, 0)], axis=1)
        wide, up, down = shape.r[i]
        size = np.stack([np.full(len(u), wide), np.where(way[:, 1] > 0, up, down), np.full(len(u), 0.85 * min(up, down))], 1)
        axes = np.stack([shape.a[i], shape.b[i], shape.t[i]])
        step, n = way * size @ axes, norm(face / size @ axes)
        # As large as the leg allows in rest; the far model's leg has flat sides, so there a little less.
        names = self.flesh.close(shape.c[i] + step)
        snug = 0.90 if self.far else 0.98
        while self.flesh.dist(shape.c[i] + step * snug, names).max() > -0.0008:
            snug *= 0.97
        p = shape.c[i] + step * snug
        v = (shape.s[i] + shape.caps[0] + (way * size)[:, 2] * snug) / shape.long
        faces = []
        for j, (a, b) in enumerate(zip(rings, rings[1:])):
            for k in range(sides):
                faces += [(a[k], b[k], a[k + 1])] if j > 0 else []
                faces += [(a[k + (j > 0)], b[k], b[k + 1])] if j < steps - 1 else []
        faces = np.array(faces)
        a, b, c = (p[faces[:, k]] for k in range(3))
        back = (np.cross(b - a, c - a) * n[faces].sum(axis=1)).sum(axis=1) < 0
        faces[back] = faces[back][:, ::-1]
        uv = origin + span * np.stack([u, v], axis=1)
        above = self.rig.parent[joint]
        for side, bone in ((1, above), (-1, above.replace(".R", ".L"))):
            w = np.zeros((len(p), len(self.rig.names)))
            w[:, self.rig.names.index(bone)] = 1
            self.put(p * [side, 1, 1], n * [side, 1, 1], uv, w, faces[:, ::side])

    def on_head(self, side, up):
        """The place on the right half of the head in this direction from its middle."""
        d = np.array([[sin(side) * cos(up), cos(side) * cos(up), sin(up)]])
        o = self.face(0, 0.02, 0)[None]
        names = [n for n, part in self.flesh.parts.items() if part.carry == "head"]
        s = march(lambda p: self.flesh.dist(p, names), o, d, np.full(1, 0.08), steps=20)
        return (o + d * s[:, None])[0]

    def eyes(self, angle):
        """The eye of the kit, set into the cheek, hung on a bone of its own that can close it."""
        r = self.eye_r * self.hs
        for s, side in ((1, ".R"), (-1, ".L")):
            inward = np.array([sin(angle), cos(angle), 0.05]) * r * 0.16
            at = self.eye_at - inward
            self.rig.pivot["eye" + side] = at * [s, 1, 1]
            self.solid("eye" + side, lambda: eye(self, s, at, angle, r, self.far))

    def put(self, p, n, uv, w, faces):
        used = np.unique(faces)
        index = np.full(len(p), -1)
        index[used] = np.arange(len(used)) + len(self.points)
        self.points += list(p[used])
        self.normals += list(n[used])
        self.uv += list(uv[used])
        self.weights += list(w[used])
        self.faces += [tuple(f) for f in index[faces]]

    def solid(self, bone, add):
        """A small closed shape of the kit (eye, nose, hoof) that hangs on one bone; its normals come from its faces."""
        start = len(self.points)
        add()
        name = bone if isinstance(bone, str) else None
        for i in range(start, len(self.points)):
            w = np.zeros(len(self.rig.names))
            for b, k in ({name: 1} if name else bone).items():
                w[self.rig.names.index(b)] = k
            self.weights[i] = w
        self.normals += [None] * (len(self.points) - start)

    # ---- paint

    def bake(self, tile, rect, part, fn, once=True, form=None, seam=0.0, rough=220):
        """Paint a tile of the picture: fn gets the place, the normal, the shade in the folds, and u, v."""
        if self.far:
            self.paint.tile(tile, rect, (0, 0, 0))
            return
        nu, nv = 40, 56
        u, v = np.meshgrid(np.linspace(0, 1, nu), np.linspace(0, 1, nv))
        p, n, _, shade = self.surface(part, u.ravel(), v.ravel(), once, form, seam)
        grid = np.concatenate([p, n, shade[:, None]], axis=1).reshape(nv, nu, 7)

        def color(a, b):
            x, y = a * (nu - 1), b * (nv - 1)
            i, j = np.minimum(x.astype(int), nu - 2), np.minimum(y.astype(int), nv - 2)
            x, y = (x - i)[..., None], (y - j)[..., None]
            g = grid
            g = (g[j, i] * (1 - x) + g[j, i + 1] * x) * (1 - y) + (g[j + 1, i] * (1 - x) + g[j + 1, i + 1] * x) * y
            return fn(g[..., :3], norm(g[..., 3:6]), g[..., 6], a, b)

        self.paint.tile(tile, rect, color, rough)

    # ---- file

    def save(self, folder, clips, orm):
        path = folder / (self.name + ("_lod1" if self.far else "") + ".glb")
        limit = 1800 if self.far else 6500
        assert len(self.faces) <= limit, (path.name, len(self.faces))
        data, views, acc = bytearray(), [], []

        def add(values, kind, dtype="<f4", bounds=False):
            a = np.ascontiguousarray(values, dtype)
            assert np.isfinite(a).all()
            views.append({"buffer": 0, "byteOffset": len(data), "byteLength": a.nbytes})
            data.extend(a.tobytes())
            data.extend(bytes(-len(data) % 4))
            code = {"<f4": 5126, "<u2": 5123, "u1": 5121}[dtype]
            item = {"bufferView": len(views) - 1, "componentType": code, "count": len(a), "type": kind}
            if bounds:
                item.update(min=np.atleast_1d(a.min(axis=0)).tolist(), max=np.atleast_1d(a.max(axis=0)).tolist())
            acc.append(item)
            return len(acc) - 1

        p = np.array(self.points) * self.scale
        f = np.array(self.faces)
        a, b, c = p[f].transpose(1, 0, 2)
        flat = np.zeros_like(p)
        for k in range(3):
            np.add.at(flat, f[:, k], norm(np.cross(b - a, c - a) + 1e-15))
        flat = norm(flat + 1e-12)
        n = np.array([flat[i] if v is None else v for i, v in enumerate(self.normals)])
        w = np.array(self.weights)
        order = np.argsort(-w, axis=1, kind="stable")[:, :4]
        w = np.take_along_axis(w, order, axis=1)
        w[w < 0.004] = 0
        w /= w.sum(axis=1, keepdims=True)
        order[w == 0] = 0
        names = self.rig.names
        nodes = []
        for name in names:
            parent = self.rig.parent[name]
            at = (self.rig.pivot[name] - (self.rig.pivot[parent] if parent else 0)) * self.scale
            node = {"name": name, "translation": godot(at).tolist()}
            if parent:
                nodes[names.index(parent)].setdefault("children", []).append(len(nodes))
            nodes.append(node)
        nodes.append({"name": self.name, "mesh": 0, "skin": 0})
        binds = np.tile(np.eye(4), (len(names), 1, 1))
        for i, name in enumerate(names):
            binds[i, 3, :3] = -godot(self.rig.pivot[name]) * self.scale
        mesh = {
            "attributes": {
                "POSITION": add(godot(p), "VEC3", bounds=True),
                "NORMAL": add(godot(n), "VEC3"),
                "TEXCOORD_0": add(self.uv, "VEC2"),
                "JOINTS_0": add(order, "VEC4", "u1"),
                "WEIGHTS_0": add(w, "VEC4"),
            },
            "indices": add(f.ravel(), "SCALAR", "<u2"),
            "material": 0,
        }
        bind = add(binds.reshape(-1, 16), "MAT4")
        films = []
        for clip, (times, tracks) in clips.items():
            key = add(times, "SCALAR", bounds=True)
            film = {"name": clip, "samplers": [], "channels": []}
            for (name, prop), values in tracks.items():
                film["channels"].append(
                    {"sampler": len(film["samplers"]), "target": {"node": names.index(name), "path": prop}}
                )
                kind = "VEC4" if prop == "rotation" else "VEC3"
                film["samplers"].append({"input": key, "output": add(values, kind)})
            films.append(film)
        images = [{"uri": self.name + "_albedo.png"}, {"uri": orm + "_orm.png"}]
        doc = {
            "asset": {"version": "2.0", "generator": "assets-src/wildlife/forest.py"},
            "scene": 0,
            "scenes": [{"nodes": [0, len(names)]}],
            "nodes": nodes,
            "meshes": [{"name": self.name, "primitives": [mesh]}],
            "skins": [{"joints": list(range(len(names))), "inverseBindMatrices": bind}],
            "animations": films,
            "materials": [
                {
                    "name": self.name,
                    "pbrMetallicRoughness": {
                        "baseColorTexture": {"index": 0},
                        "metallicRoughnessTexture": {"index": 1},
                    },
                }
            ],
            "images": images,
            "samplers": [{"magFilter": 9729, "minFilter": 9987}],
            "textures": [{"sampler": 0, "source": 0}, {"sampler": 0, "source": 1}],
            "accessors": acc,
            "bufferViews": views,
            "buffers": [{"byteLength": len(data)}],
        }
        header = json.dumps(doc, separators=(",", ":")).encode()
        header += b" " * (-len(header) % 4)
        body = struct.pack("<I4s", len(header), b"JSON") + header + struct.pack("<I4s", len(data), b"BIN\0") + data
        atomic(path, struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)
        size = godot(p)
        size = (size.max(axis=0) - size.min(axis=0)).round(2)
        print(path.stem, len(p), "vertices", len(f), "triangles", size, "m", len(names), "bones", list(clips))


def godot(p):
    return np.asarray(p, float)[..., [0, 2, 1]] * [1, 1, -1]


# ---------------------------------------------------------------------------------------------- motion


def turned(pitch=0.0, yaw=0.0, roll=0.0):
    """Degrees: nose up, to the left, right side down."""
    a, b, c = radians(pitch), radians(yaw), radians(roll)
    x = np.array([[1, 0, 0], [0, cos(a), -sin(a)], [0, sin(a), cos(a)]])
    z = np.array([[cos(b), -sin(b), 0], [sin(b), cos(b), 0], [0, 0, 1]])
    y = np.array([[cos(c), 0, sin(c)], [0, 1, 0], [-sin(c), 0, cos(c)]])
    return z @ x @ y


def frame(along, hinge):
    y = norm(along)
    x = norm(hinge - y * (hinge @ y))
    return np.stack([x, y, np.cross(x, y)], axis=1)


class Pose:
    """One moment: how bones are turned, shifted and sized, and where the four toes are, counted from where they stand
    in rest (right, forward, up, heel lifted in degrees)."""

    def __init__(self):
        self.turn, self.shift, self.size, self.feet, self.folds, self.aims = {}, {}, {}, {}, {}, {}
        self.shrug = 0.0  # how far the shoulder blades stand up while the ribs sink between them

    def bend(self, bone, pitch=0.0, yaw=0.0, roll=0.0):
        a = self.turn.get(bone, (0, 0, 0))
        self.turn[bone] = (a[0] + pitch, a[1] + yaw, a[2] + roll)

    def move(self, bone, x=0.0, y=0.0, z=0.0):
        self.shift[bone] = self.shift.get(bone, np.zeros(3)) + [x, y, z]

    def foot(self, leg, x=0.0, y=0.0, z=0.0, heel=0.0, hock=None):
        """hock: how steeply the bone above the foot stands (degrees), where it shall not follow from the fold."""
        self.feet[leg] = (x, y, z, heel, hock)

    def fold(self, leg, *turns, out=0.0):
        """A leg that is not standing: the pitch of each joint from the top down, and how far it points outward."""
        self.folds[leg] = turns, out * (-1 if leg.endswith(".R") else 1)

    def aim(self, bone, rest, way):
        """Point a bone in a direction of the world; rest: where it points when nothing is turned."""
        self.aims[bone] = np.array(rest, float), np.array(way, float)

    def ears(self, turn, lift, side="RL"):
        """turn: the open side to the front (+) or back (-). lift: up (+) or hanging (-)."""
        for s, k in ((".R", 1), (".L", -1)):
            if s[1] in side:
                self.bend("ear" + s, yaw=turn * k, roll=-lift * k)

    def blink(self, shut):
        for side in (".R", ".L"):
            self.size["eye" + side] = (1, 1 - 0.93 * shut)

    def body(self, rig, names=None):
        """Where the bones above the legs are: {bone: (turned how, place)}."""
        at = {}
        for name in names or [n for n in rig.names if not n.startswith(("front_", "rear_"))]:
            turn = turned(*self.turn.get(name, (0, 0, 0)))
            parent = rig.parent[name]
            step = rig.pivot[name] + self.shift.get(name, 0)
            if parent is None:
                at[name] = turn, step
            else:
                r, p = at[parent]
                now = r @ turn
                if name in self.aims:
                    rest, way = self.aims[name]
                    up = np.array([0.0, 0.0, 1.0])
                    now = frame(way, np.cross(way, up)) @ frame(rest, np.cross(rest, up)).T
                at[name] = now, p + r @ (step - rig.pivot[parent])
        return at


def bent(a, c, one, two, ahead):
    """The joint between two bones of these lengths, bent toward `ahead`."""
    d = np.linalg.norm(c - a)
    u = (c - a) / d
    x = np.clip((one**2 - two**2 + d**2) / (2 * d), -one, one)
    f = norm(ahead - u * (ahead @ u))
    return a + u * x + f * np.sqrt(max(one**2 - x**2, 0)), np.cross(f, -u)


def leg(rig, name, at, foot, shrug=0.0):
    """Reach for the toe. Deer's foreleg: shoulder, knee, fetlock. Hind leg: hip, stifle, hock, fetlock; the more it
    is folded the further back the hock goes. Fox's foreleg: shoulder, elbow, wrist, paw; the elbow goes back and the
    wrist forward. What is missing at full stretch comes from the sliding shoulder."""
    end, side = name.split(".")
    links = [n for n in rig.names if n.startswith(end + "_") and n.endswith(side)]
    rest = [rig.pivot[n] for n in links]
    toe = rig.legs[name]
    x, y, z, heel, hock = foot
    r, p = at[rig.parent[links[0]]]
    parent = rig.pivot[rig.parent[links[0]]]
    hoof = turned(-heel)

    def chain(top, fetlock, ahead, bend, hock=None):
        size = [np.linalg.norm(b - a) for a, b in zip(rest, rest[1:])]
        points = [fetlock]
        if hock is not None:
            points.insert(0, fetlock + size[2] * np.array([0, -cos(radians(hock)), sin(radians(hock))]))
        elif len(links) == 4:
            whole = np.linalg.norm(top - fetlock)
            u = (top - fetlock) / whole
            f = norm(ahead - u * (ahead @ u))
            points.insert(0, fetlock + size[2] * (u * cos(bend(whole)) + f * sin(bend(whole))))
        far = np.linalg.norm(points[0] - top)
        most = (size[0] + size[1]) * 0.9995
        if far > most:
            top = points[0] + (top - points[0]) * most / far
        knee, hinge = bent(top, points[0], size[0], size[1], -ahead if elbow else ahead)
        return [top, knee, *points], hinge

    elbow = end == "front" and len(links) == 4
    # The angle of hock or wrist to the line from fetlock to hip, straight from the rest pose.
    ahead = np.array([0.0, 1.0, 0.0])
    stand = np.linalg.norm(rest[0] - rest[-1])
    if len(links) == 4:
        u = (rest[0] - rest[-1]) / stand
        f = norm(ahead - u * (ahead @ u))
        shin = rest[2] - rest[3]
        angle = np.arctan2(shin @ f, shin @ u)
        way = -1 if elbow else 1
        bend = lambda whole: way * np.clip(way * angle + rig.fold * (whole / stand - 1), -1.75, 0.10)
    else:
        bend = None
    first, hinge0 = chain(rest[0], rest[-1], ahead, bend)
    top = p + r @ (rest[0] - parent) + [0, 0, shrug]
    points, hinge = chain(top, toe + [x, y, z] + hoof @ (rest[-1] - toe), r @ ahead, bend, hock)
    if elbow:
        tight = soft(np.linalg.norm(top - points[-1]) / stand, 0.92, 0.60)
        for q in points[:2]:
            q += r @ [0.020 * tight * np.sign(toe[0]), 0, 0]
    out = {}
    slide = r.T @ (points[0] - p) - (rest[0] - parent)
    last = r
    for i, n in enumerate(links):
        if i < len(points) - 1:
            now = frame(points[i + 1] - points[i], hinge) @ frame(first[i + 1] - first[i], hinge0).T
        else:
            now = hoof
        out[n] = last.T @ now
        last = now
    return out, slide, links[0]


def film(m, seconds, moment, fps=20, loop=True):
    """Bake a clip: moment(t) gives the pose. Every bone gets a track in every clip, so that a blend never leaves one
    behind in the pose of the clip before."""
    rig = m.rig
    count = max(2, round(seconds * fps)) + 1
    times = np.linspace(0, seconds, count)
    tracks = {(n, "rotation"): [] for n in rig.names}
    moving = ["body", "neck1"] + [n for n in rig.names if "_upper" in n]
    tracks.update({(n, "translation"): [] for n in moving})
    tracks.update({(n, "scale"): [] for n in rig.names if n.startswith(("eye", "barrel", "tail1"))})
    for k, t in enumerate(times):
        pose = moment(0.0 if loop and k == count - 1 else float(t))
        at = pose.body(rig)
        turns = {n: at[rig.parent[n]][0].T @ r if rig.parent[n] else r for n, (r, _) in at.items()}
        shifts = {n: pose.shift.get(n, np.zeros(3)) for n in moving}
        for name in rig.legs:
            if name in pose.folds:
                pitches, out = pose.folds[name]
                end, side = name.split(".")
                links = [n for n in rig.names if n.startswith(end + "_") and n.endswith(side)]
                turns.update({n: turned(a, out if n == links[0] else 0) for n, a in zip(links, pitches)})
                continue
            shrug = pose.shrug if name.startswith("front") else 0.0
            more, slide, top = leg(rig, name, at, pose.feet.get(name, (0, 0, 0, 0, None)), shrug)
            turns.update(more)
            shifts[top] = slide
        for (name, prop), values in tracks.items():
            if prop == "rotation":
                q = quaternion(turns[name])
                q[k % 2] += 2e-5  # never quite still, or the import drops the track (see above)
                q /= np.linalg.norm(q)
                values.append(-q if values and q @ values[-1] < 0 else q)
            elif prop == "translation":
                step = rig.pivot[name] - rig.pivot[rig.parent[name]] + shifts[name]
                values.append(godot(step * m.scale) + 1e-5 * (k % 2))
            else:
                wide, high = pose.size.get(name, (1, 1))
                values.append([wide + 2e-5 * (k % 2), high, 1])
    if loop:
        for values in tracks.values():
            values[-1] = values[0]
    return times, tracks


def quaternion(r):
    """Of a turn in our axes, for Godot's."""
    c = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]])
    m = c @ r @ c.T
    q = np.array([m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], 1 + np.trace(m)])
    if q[3] < 0.2:  # near half a turn: from the longest column
        i = int(np.argmax(np.diag(m)))
        j, k = (i + 1) % 3, (i + 2) % 3
        q = np.zeros(4)
        q[i] = 1 + m[i, i] - m[j, j] - m[k, k]
        q[j], q[k], q[3] = m[j, i] + m[i, j], m[k, i] + m[i, k], m[k, j] - m[j, k]
    return q / np.linalg.norm(q)


def ease(t, keys, long=None):
    """From hold to hold: [(time, value), ...]. With a length it runs round."""
    if long:
        t %= long
        keys = [(keys[-1][0] - long, keys[-1][1]), *keys, (keys[0][0] + long, keys[0][1])]
    for (a, x), (b, y) in zip(keys, keys[1:]):
        if t <= b:
            k = np.clip((t - a) / (b - a), 0, 1) if b > a else 1.0
            return np.asarray(x) + (np.asarray(y) - np.asarray(x)) * k * k * (3 - 2 * k)
    return np.asarray(keys[-1][1])


def flow(t, keys, long=None):
    """The same without stops: a smooth curve through the keys."""
    if long:
        t %= long
        keys = [(k - long, v) for k, v in keys[-2:]] + keys + [(k + long, v) for k, v in keys[:2]]
    v = np.array([np.atleast_1d(v) for _, v in keys], float)
    out = through([k for k, _ in keys], v, np.array([t]))[0]
    return out if len(out) > 1 else out[0]


def flick(t, *moments, long=0.3):
    """0, and a quick rise and fall at each of the moments."""
    return max([sin(pi * (t - at) / long) ** 2 if 0 < t - at < long else 0.0 for at in moments] + [0.0])


def step(t, long, phase, stance, travel, swing, lift, roll=(25.0, 60.0)):
    """One foot of a walk or trot: it stands for `stance` of the time and slides back under the body by `travel`, then
    swings forward. roll: how far the heel lifts before it leaves, and how far it folds in the air."""
    k = (t / long + phase) % 1
    if k < stance:
        s = k / stance
        return travel * (0.5 - s), 0.0, roll[0] * soft(s, 0.62, 1.0)
    s = (k - stance) / (1 - stance)
    fall = travel * (1 - stance) / stance  # so that it leaves and lands at the speed of the ground
    y = travel * (-0.5 + s * s * (3 - 2 * s)) - fall * (s * (1 - s) ** 2 - s * s * (1 - s))
    high = lift * sin(pi * s**swing) ** 1.2
    return y, high, float(ease(s, [(0, roll[0]), (0.32, roll[1]), (0.86, -6.0), (1.0, 0.0)]))


# ---------------------------------------------------------------------------------------------- deer

DEER = {"doe": "white_tailed_deer", "buck": "white_tailed_buck", "fawn": "white_tailed_fawn"}
CREAM = "fff0d9"
# A deer is modelled in the measure of the doe; the buck and the fawn have other proportions and another scale.
BUILD = {
    "doe": dict(scale=1.0, long=1.0, wide=1.0, deep=1.0, neck=1.0, reach=1.0, head=1.0, leg=1.0),
    "buck": dict(scale=1.07, long=1.0, wide=1.03, deep=1.04, neck=1.33, reach=1.0, head=1.02, leg=1.08),
    "fawn": dict(scale=0.57, long=0.9, wide=0.98, deep=0.9, neck=0.98, reach=0.8, head=1.3, leg=1.14),
}


def deer(kind, far=False):
    b = BUILD[kind]
    m = Animal(DEER[kind])
    m.far, m.scale = far, b["scale"]
    rig, flesh = m.rig, m.flesh
    long, wide, deep, fat, leg = b["long"], b["wide"], b["deep"], b["neck"], b["leg"]

    # Where the head sits: up the neck from the shoulders.
    root = np.array([0, 0.27 * long, 0.86])
    head = root + np.array([0, 0.255, 0.408]) * b["reach"]
    hs = b["head"]
    face = lambda x, y, z: head + np.array([x, y, z]) * hs

    rig.bone("root", (0, 0, 0))
    rig.bone("body", (0, -0.02, 0.80), "root")
    rig.bone("barrel", (0, 0, 0.78), "body")
    rig.bone("hips", (0, -0.13 * long, 0.84), "body")
    rig.bone("chest", (0, 0.10 * long, 0.84), "body")
    rig.bone("neck1", root + [0, -0.01, 0], "chest")
    rig.bone("neck2", root * 0.52 + head * 0.48 - [0, 0.012, 0], "neck1")
    rig.bone("head", face(0, -0.045, -0.06), "neck2")
    rig.bone("jaw", face(0, 0.10, -0.045), "head")
    for s, side in ((1, ".R"), (-1, ".L")):
        rig.bone("ear" + side, face(0.075 * s, -0.022, 0.072), "head")
        rig.bone("eye" + side, face(0.09 * s, 0.075, 0.02), "head")
    rig.bone("tail1", (0, -0.43 * long, 0.875), "hips")
    rig.bone("tail2", (0, -0.50 * long, 0.775), "tail1")

    torso = [
        (0, -0.330, 0.800, 0.122, 0.124, 0.140),
        (0, -0.190, 0.804, 0.150, 0.132, 0.170),
        (0, 0.000, 0.793, 0.160, 0.129, 0.186),
        (0, 0.180, 0.797, 0.148, 0.136, 0.188),
        (0, 0.290, 0.812, 0.120, 0.120, 0.165),
    ]
    torso = [(x, y * long, z, w * wide, u, d * deep) for x, y, z, w, u, d in torso]
    body = flesh.add(
        "torso",
        Tube(torso),
        bones=["hips", ((0, -0.13 * long, 0.8), 0.1, "barrel"), ((0, 0.12 * long, 0.8), 0.1, "chest")],
    )
    bend = [
        (0, root[1] - 0.02, root[2] - 0.035, 0.106 * fat**0.6, 0.110, 0.125 * fat**0.7),
        (0, *(root * 0.72 + head * 0.28)[1:], 0.086 * fat, 0.090 * fat**0.8, 0.098 * fat),
        (0, *(root * 0.40 + head * 0.60 + [0, 0.004, 0])[1:], 0.070 * fat, 0.074 * fat**0.8, 0.078 * fat),
        (0, *(root * 0.12 + head * 0.88)[1:], 0.066 * fat**0.7, 0.068, 0.070 * fat**0.7),
    ]
    neck = Tube(bend)
    flesh.add(
        "neck",
        neck,
        0.11,
        ["neck1", (rig.pivot["neck2"], 0.08, "neck2"), (rig.pivot["head"], 0.05, "head")],
        0.10,
    )
    skull = [
        (0, 0.000, 0.000, 0.120, 0.116, 0.106),
        (0, 0.052, 0.000, 0.115, 0.108, 0.103),
        (0, 0.100, -0.022, 0.086, 0.076, 0.080),
        (0, 0.148, -0.044, 0.061, 0.053, 0.056),
        (0, 0.198, -0.055, 0.053, 0.046, 0.044),
    ]
    flesh.add("head", Tube([(*face(*r[:3]), *(np.array(r[3:]) * hs)) for r in skull]), 0.05, "head", 0.05)
    for s, side in ((1, ".R"), (-1, ".L")):
        cheek = Ball(face(0.062 * s, 0.045, -0.040), np.array([0.050, 0.060, 0.050]) * hs)
        flesh.add("cheek" + side, cheek, 0.03, None, carry="head")

    # Legs: shoulder, knee, fetlock, tip of the hoof / hip, stifle, hock, fetlock, tip.
    fy, ry = 0.245 * long, -0.275 * long
    w = lambda k: k * leg
    front = [
        (0.078, fy - 0.010, 0.800, 0.058, 0.085, 0.085),
        (0.083, fy - 0.004, 0.660, w(0.052), 0.070, 0.072),
        (0.085, fy + 0.000, 0.540, w(0.042), w(0.051), w(0.053)),
        (0.085, fy + 0.005, 0.430, w(0.034), w(0.038), w(0.040)),
        (0.084, fy + 0.010, 0.350, w(0.0345), w(0.038), w(0.036)),
        (0.084, fy + 0.009, 0.270, w(0.028), w(0.029), w(0.031)),
        (0.084, fy + 0.007, 0.170, w(0.0265), w(0.028), w(0.030)),
        (0.084, fy + 0.007, 0.100, w(0.030), w(0.031), w(0.034)),
        (0.085, fy + 0.022, 0.056, w(0.028), w(0.029), w(0.030)),
    ]
    rear = [
        (0.070, ry + 0.005, 0.800, 0.078, 0.118, 0.120),
        (0.087, ry + 0.013, 0.670, w(0.068), 0.106, 0.104),
        (0.092, ry + 0.020, 0.560, w(0.052), w(0.080), w(0.074)),
        (0.091, ry - 0.010, 0.470, w(0.038), w(0.049), w(0.047)),
        (0.088, ry - 0.060, 0.395, w(0.0325), w(0.037), w(0.040)),
        (0.086, ry - 0.077, 0.350, w(0.0325), w(0.034), w(0.038)),
        (0.085, ry - 0.070, 0.270, w(0.028), w(0.029), w(0.031)),
        (0.085, ry - 0.060, 0.170, w(0.0265), w(0.028), w(0.030)),
        (0.085, ry - 0.055, 0.100, w(0.030), w(0.031), w(0.034)),
        (0.085, ry - 0.040, 0.056, w(0.028), w(0.029), w(0.030)),
    ]
    joints = {
        "front": [(0.080, fy - 0.01, 0.76), (0.084, fy + 0.012, 0.35), (0.084, fy + 0.007, 0.10)],
        "rear": [
            (0.075, ry + 0.005, 0.78),
            (0.090, ry + 0.075, 0.56),
            (0.087, ry - 0.070, 0.375),
            (0.085, ry - 0.055, 0.10),
        ],
    }
    bones = {"front": ["upper", "lower", "hoof"], "rear": ["upper", "middle", "lower", "hoof"]}
    for end, rows in (("front", front), ("rear", rear)):
        for s, side in ((1, ".R"), (-1, ".L")):
            parent = "chest" if end == "front" else "hips"
            for at, bone in zip(joints[end], bones[end]):
                parent = rig.bone(f"{end}_{bone}{side}", np.array(at) * [s, 1, 1], parent)
            tip = joints[end][-1]
            rig.legs[end + side] = np.array([tip[0] * s, tip[1] + 0.062 * leg, 0])
        chain = [f"{end}_{bones[end][0]}.R"]
        for at, bone in zip(joints[end][1:], bones[end][1:]):
            chain.append((at, {"middle": 0.028, "lower": 0.020, "hoof": 0.02}[bone], f"{end}_{bone}.R"))
        flesh.add(end + ".R", Tube(rows), 0.055, chain, 0.085, limb=True)
        flesh.twin(end)
    tail = Tube(
        [
            (0, -0.405 * long, 0.880, 0.036, 0.024, 0.024),
            (0, -0.470 * long, 0.835, 0.046, 0.022, 0.024),
            (0, -0.510 * long, 0.760, 0.052, 0.020, 0.022),
            (0, -0.525 * long, 0.680, 0.036, 0.016, 0.017),
            (0, -0.527 * long, 0.635, 0.014, 0.011, 0.011),
        ]
    )
    flesh.add("tail", tail, 0.03, ["tail1", (rig.pivot["tail2"], 0.04, "tail2")], 0.03, limb=True)
    ear = norm(np.array([0.80, -0.16, 0.62]))
    # A spoon rather than a leaf: seen from its edge it would be a spike. Way up the ear, half width, front, back, bow.
    leaf = [
        (-0.050, 0.020, 0.018, 0.018, 0.000),
        (0.012, 0.029, 0.020, 0.026, -0.003),
        (0.065, 0.050, 0.018, 0.034, -0.006),
        (0.115, 0.055, 0.015, 0.032, -0.005),
        (0.165, 0.040, 0.011, 0.021, 0.002),
        (0.205, 0.017, 0.008, 0.009, 0.014),
    ]
    base = np.array([0.076, -0.022, 0.074])
    open_to = norm(np.array([0.42, 1.0, -0.12]))
    rows = [(*face(*(base + ear * s + open_to * bow)), w_ * hs, d * hs, e * hs) for s, w_, d, e, bow in leaf]
    flesh.add("ear.R", Tube(rows, np.cross(open_to, ear)), 0.016, "ear.R", 0.02, limb=True, lap=-0.003)
    flesh.twin("ear")

    def cup(p, u, v):
        """The front of the leaf sinks in and leaves a soft rim."""
        inside = soft(1 - abs(1 - u % 2), 0.56, 1.0) * np.sin(pi * np.clip(v * 1.28 - 0.29, 0, 1)) ** 0.8
        return p - open_to * (0.030 * hs * inside)[:, None]

    if kind == "buck":
        for name, k, rows in ANTLER:
            tube = Tube([(*face(*r[:3]), *(np.array([r[3]] * 3) * hs)) for r in rows], (0.3, 1, 0), 40)
            flesh.add(name + ".R", tube, k, "head", 0.02, limb=True, lap=-0.002)
            flesh.twin(name)

    # ---- nets
    m.face, m.kind, m.hs, m.eye_r = face, kind, hs, 0.0245 * (1.06 if kind == "fawn" else 1)
    m.eye_at = m.on_head(0.80, 0.125)

    def chin(p):
        q = (p - face(0, 0, 0)) / hs
        lips = -0.0745 + 0.015 * soft(q[:, 1], 0.25, 0.15)
        return soft(lips - q[:, 2], -0.002, 0.012) * soft(q[:, 1], 0.085, 0.165)

    m.chin = chin
    paint_deer(m, kind, cup)
    few = far
    line = lambda n, a=0.0, z=1.0: list(np.linspace(a, z, n))
    side_seam = dict(once=False, seam=-pi / 2, twin=True)
    m.cover("torso", "torso", 16 if few else 26, line(10 if few else 17))
    m.cover("neck", "neck", 10 if few else 20, line(4 if few else 10, 0.2, 0.86))
    m.cover("head", "head", 14 if few else 28, line(9 if few else 19))
    rows = m.folds_at("front.R", line(6 if few else 14, 0.13, 0.985), ["front_lower.R"], 0.021)
    m.cover("front.R", "front", 7 if few else 10, rows, **side_seam)
    rows = m.folds_at("rear.R", line(6 if few else 15, 0.12, 0.985), ["rear_middle.R", "rear_lower.R"], 0.023)
    m.cover("rear.R", "rear", 7 if few else 11, rows, **side_seam)
    for end, joint in (("front", "lower"), ("rear", "middle"), ("rear", "lower")):
        m.knob(end + ".R", end, f"{end}_{joint}.R", 6 if few else 8, 3 if few else 4, -pi / 2)
    m.cover("tail", "tail", 8 if few else 12, line(4 if few else 7, 0.12, 0.84) + ([1] if few else [0.94, 1]), lifts=True)
    tip = [0.1, 0.34, 0.58, 0.84, 1] if few else [0.1, 0.22, 0.32, 0.43, 0.55, 0.67, 0.79, 0.89, 0.96, 1]
    m.cover("ear.R", "ear", 8 if few else 14, tip, form=cup, twin=True)
    if kind == "buck":
        rows = line(6, 0.04, 0.95) + [1] if few else line(12, 0.04, 0.955) + [0.98, 0.994, 1]
        m.cover("beam.R", "antler", 5 if few else 8, rows, once=False, twin=True)
        for name, start in (("brow", 0.18), ("second", 0.46), ("third", 0.68)):
            rows = [0.1, 0.86, 1] if few else [0.1, 0.32, 0.54, 0.76, 0.89, 0.95, 0.985, 1]
            m.cover(name + ".R", "antler", 4 if few else 7, rows, once=False, twin=True, start=start)
    m.eyes(0.71)

    def nose():
        def broad(p, c, x, y, t):
            p[0] *= 0.80 + 0.26 * soft(t, 0.2, 0.75)
            return p

        at = face(0, 0.236, -0.041)
        m.nose = face(0, 0.246, -0.062)
        size = np.array([0.0305, 0.021, 0.0225]) * hs
        m.oval(at, size, 8 if few else 14, 4 if few else 7, "snout", "head", shape=broad)

    m.solid("head", nose)
    for end in ("front", "rear"):
        for s, side in ((1, ".R"), (-1, ".L")):
            x, y, _ = m.rig.pivot[end + "_hoof" + side] * [s, 1, 1]
            m.solid(end + "_hoof" + side, lambda: hoof(m, x, y, leg, s, few))
    return m


# The right antler, seen from the middle of the head: a beam that sweeps out and forward again, and three tines on it.
ANTLER = [
    (
        "beam",
        0.006,
        [
            (0.040, -0.006, 0.080, 0.023),
            (0.054, -0.030, 0.142, 0.0225),
            (0.098, -0.066, 0.216, 0.0205),
            (0.160, -0.066, 0.286, 0.0190),
            (0.200, -0.006, 0.338, 0.0175),
            (0.196, 0.076, 0.370, 0.0155),
            (0.160, 0.138, 0.392, 0.0120),
        ],
    ),
    ("brow", 0.012, [(0.056, -0.034, 0.150, 0.016), (0.066, 0.004, 0.186, 0.0145), (0.066, 0.020, 0.234, 0.0110)]),
    ("second", 0.012, [(0.138, -0.072, 0.262, 0.017), (0.152, -0.090, 0.336, 0.0155), (0.146, -0.082, 0.408, 0.0112)]),
    ("third", 0.012, [(0.202, 0.004, 0.340, 0.015), (0.222, 0.004, 0.400, 0.0138), (0.216, 0.014, 0.450, 0.0105)]),
]


def hoof(m, x, y, leg, side, few):
    """Two toes: a dark shoe that widens to the ground, with a notch in front."""

    def cleft(p, c, a, b, t):
        if b > 0.9:
            p[1] -= 0.016 * leg * soft(t, 0.1, 0.6)
        return p

    rows = [(0.016, 0.062, 0, 0), (0.017, 0.057, 0.0265, 0.0275), (0.021, 0.034, 0.0305, 0.0335)]
    rows += [(0.027, 0.008, 0.0340, 0.0400), (0.027, 0.0005, 0.0315, 0.0375), (0.027, 0.0, 0, 0)]
    if few:
        rows = [rows[1], rows[3], rows[5]]
    rows = [(x, y + dy * leg, z, w * leg, d * leg) for dy, z, w, d in rows]
    m.loft(rows, 6 if few else 12, "hoof", "x", side=side, shape=cleft)


# ---- paint

MAIN, BACK, GOLD = "a9764c", "724a31", "cf9e6b"
ROSE = "e79a7c"


def ripple(p, f=30.0):
    """A little unrest for the edges of markings, the same for every part that meets there."""
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    return 0.5 * np.sin(f * (y + 0.6 * z) + 1.3) + 0.3 * np.sin(f * 1.9 * (z - 0.4 * y) + 9 * abs(x)) + 0.2 * np.sin(f * 3.3 * y)


def folds(c, shade, much=0.42):
    """Warm shade where skin meets skin."""
    return c * (1 - much * (1 - shade)[..., None] * np.array([0.72, 0.95, 1.0]))


def paint_deer(m, kind, cup):
    main, back, gold = MAIN, BACK, GOLD
    hs, fawn = m.hs, kind == "fawn"
    hocks = m.rig.pivot["rear_lower.R"]
    throat_at, up_neck = m.face(0, -0.036, -0.176), norm(m.rig.pivot["head"] - m.rig.pivot["neck1"])

    def coat(p, n, shade, u, v):
        """Everything but head, ears and tail: brown above, white below, by the place on the body."""
        x, y, z = abs(p[..., 0]), p[..., 1], p[..., 2]
        nx, ny, nz = abs(n[..., 0]), n[..., 1], n[..., 2]
        wave = ripple(p)
        c = mix(main, gold, soft(nz, 0.35, -0.35) * 0.55)
        c = mix(c, back, soft(nz, 0.25, 0.95) * 0.62)
        c = mix(c, back, soft(x, 0.030, 0.008) * soft(nz, 0.5, 0.8) * 0.35)
        # Forelegs and shins a touch paler, darker again above the hoof.
        c = mix(c, gold, soft(z, 0.52, 0.30) * 0.35)
        c = mix(c, back, soft(z, 0.17, 0.06) * 0.40)
        if fawn:
            c = spots(c, p, n)
        belly = soft(-nz + 0.05 * wave, 0.30, 0.56) * soft(y + 0.02 * wave, 0.17, 0.08) * soft(z, 0.55, 0.60)
        c = mix(c, CREAM, belly)
        throat = p - throat_at
        along = throat @ up_neck
        along = np.where(along > 0, along * 0.45, along)  # it runs up into the chin
        patch = np.sqrt((along / (0.078 * hs)) ** 2 + (x / (0.054 * hs)) ** 2) + 0.05 * wave
        c = mix(c, CREAM, soft(patch, 1.12, 0.86) * soft(ny, 0.0, 0.3))
        return c

    names = list(m.flesh.parts)
    of_head = [k for k in names if k in ("head", "cheek.R", "cheek.L")]

    def trunk(p, n, shade, u, v):
        white = stern(p, n)
        c = mix(coat(p, n, shade, u, v), CREAM, white)
        c = mix(c, face(p, n), m.flesh.share(p, of_head, ["torso", "neck"]))
        return folds(c, 1 - (1 - shade) * (1 - 0.85 * white))

    def stern(p, n):
        """The white behind the thighs that shows when the tail goes up."""
        x, y, z = abs(p[..., 0]), p[..., 1], p[..., 2]
        wide = 0.050 + 0.018 * soft(z, 0.62, 0.80) + 0.012 * soft(z, 0.80, 0.86)
        return soft(x + 0.006 * ripple(p), wide + 0.014, wide - 0.012) * soft(-n[..., 1], 0.15, 0.5) * soft(z, 0.52,
            0.60) * soft(z, 0.872, 0.835) * soft(y, -0.30, -0.36)

    def limb(p, n, shade, u, v):
        x, y, z = p[..., 0], p[..., 1], p[..., 2]
        wave = ripple(p)
        c = coat(p, n, shade, u, v)
        inside = soft(-n[..., 0] + 0.08 * wave, 0.12, 0.55)
        c = mix(c, CREAM, inside * soft(z + 0.02 * wave, 0.36, 0.50) * 0.92)
        white = stern(p, n)
        c = mix(c, CREAM, white)
        tuft = np.sqrt(((y - hocks[1] + 0.006) / 0.036) ** 2 + ((z - hocks[2] - 0.012) / 0.040) ** 2)
        c = mix(c, back, soft(tuft, 1.2, 0.5) * soft(-n[..., 0], 0.1, 0.5) * (0.9 if kind == "buck" else 0.55))
        return folds(c, 1 - (1 - shade) * (1 - 0.85 * white))

    eye_at = (m.eye_at - m.face(0, 0, 0)) / hs
    r = m.eye_r

    def face(p, n):
        q = (p - m.face(0, 0, 0)) / hs
        x, y, z = abs(q[..., 0]), q[..., 1], q[..., 2]
        nz = n[..., 2]
        wave = ripple(q, 60)
        c = mix(main, gold, soft(z, 0.045, -0.05) * 0.6)
        # Dark crown and a soft dark bridge down to the nose.
        crown = soft(z + 0.25 * np.minimum(y, 0.09) + 0.006 * wave, 0.052, 0.110)
        c = mix(c, back, crown * (0.95 if kind == "buck" else 0.62))
        c = mix(c, back, soft(x, 0.040, 0.010) * soft(y, 0.07, 0.12) * soft(nz, 0.2, 0.7) * 0.42)
        c = mix(c, gold, spot(y, z, 0.075, -0.035, 0.075, 0.045, 0.05) * 0.75)
        # White: chin and jaw, the band behind the nose, the ring round the eye.
        low = -0.058 - 0.010 * soft(y, 0.08, 0.20) + 0.004 * wave
        c = mix(c, CREAM, soft(z, low + 0.012, low - 0.010) * soft(y, -0.060, 0.025))
        band = soft(y - 0.30 * soft(z, -0.052, -0.012) * 0.16 + 0.003 * wave, 0.166, 0.190)
        c = mix(c, CREAM, band * (1 - 0.92 * soft(x, 0.034, 0.016) * soft(nz, 0.25, 0.7)))
        d = q - eye_at
        ring = np.sqrt((d**2).sum(axis=-1) + 0.6 * d[..., 2] ** 2 * (d[..., 2] > 0)) / r
        ring = ring * (1 + 0.16 * soft(d[..., 2], 0.0, 0.03))
        c = mix(c, CREAM, soft(ring + 0.05 * wave, 1.92, 1.42) * 0.88)
        c = mix(c, ROSE, spot(y, z, eye_at[1] + 0.012, eye_at[2] - 0.068, 0.034, 0.021, 0.05) * soft(x, 0.05, 0.075) * 0.62)
        # Upper lid with lashes toward the back, brow above.
        lid = np.sqrt(d[..., 0] ** 2 + d[..., 1] ** 2 + (d[..., 2] / 1.15) ** 2) / r
        c = mix(c, "4b2f29", soft(lid, 1.40 - 0.18 * soft(d[..., 1] / r, -0.6, 0.6), 1.16) * soft(d[..., 2] / r, 0.0, 0.45))
        c = mix(c, main, soft(lid, 1.0, 0.8))
        if kind != "buck":
            # The lid runs out into one lash at the outer corner.
            a, b = -d[..., 1] / r, d[..., 2] / r
            t = np.clip((a - 0.70) / 0.95, 0, 1)
            off = np.hypot(a - 0.70 - 0.95 * t, b - 0.86 - 0.16 * t - 0.42 * t * t)
            c = mix(c, "4b2f29", soft(off, 0.25 - 0.17 * t, 0.12 - 0.10 * t) * soft(x, 0.045, 0.06))
        brow = np.hypot((x - 0.066) / 0.021, (y + 0.30 * (x - 0.066) - eye_at[1] - 0.012) / 0.0085)
        c = mix(c, "f3d3a0", soft(brow, 1.25, 0.7) * soft(z, 0.04, 0.05) * 0.85)
        return mouth(c, x, y, z, (0.150, 0.250), -0.0745, 0.0019)

    def leaf(p, n, shade, u, v):
        c = mix(main, back, soft(v, 0.35, 0.95) * 0.75)
        inner = soft(u, 0.50, 0.60)
        c = mix(c, back, spot(u, v, 0.50, 0.62, 0.10, 0.50, 0.2) * 0.85)
        fur = mix("eebd9e", CREAM, soft(abs(u - 1), 0.04, 0.36))
        for k in range(5):
            # A few long pale hairs from the root of the ear.
            lane = 0.62 + 0.085 * k
            hair = soft(abs(u - lane - 0.10 * (v - 0.2)), 0.036 - 0.034 * v, 0.0) * soft(v, 0.62 - 0.05 * (k % 2), 0.2)
            fur = mix(fur, "fff6e6", hair * 0.8)
        fur = mix(fur, "c98a6e", soft(v, 0.30, 0.14) * 0.55)
        c = folds(mix(c, fur, inner * soft(v, 0.985, 0.90)), 0.55 + 0.45 * shade)
        return mix(trunk(p, n, shade, u, v), c, soft(v, 0.24, 0.36))

    def flag(p, n, shade, u, v):
        """Brown above, white below and round the edge. The underside is painted as bright as it looks when it is up."""
        top = soft(u + 0.03 * np.sin(24 * v), 0.50, 0.62) * soft(v, 0.985, 0.93)
        hair = 0.5 + 0.5 * np.sin(46 * u * (1.25 - 0.5 * v) + 2.0 * np.sin(5 * v))
        fur = mix("fffaee", "e3c9a8", hair**3 * soft(v, 0.25, 0.8) * 0.42)
        c = mix(fur, folds(mix(main, back, soft(v, 0.2, 0.9)), 0.4 + 0.6 * shade), top)
        return mix(trunk(p, n, shade, u, v), c, np.maximum(soft(v, 0.14, 0.28), soft(u, 0.45, 0.30)))

    side_seam = dict(once=False, seam=-pi / 2)
    m.bake("torso", (0, 0, 96, 112), "torso", trunk)
    m.bake("neck", (96, 0, 52, 64), "neck", trunk)
    m.bake("head", (148, 0, 108, 144), "head", trunk)
    m.bake("front", (0, 112, 48, 110), "front.R", limb, **side_seam)
    m.bake("rear", (48, 112, 48, 110), "rear.R", limb, **side_seam)
    m.bake("ear", (96, 64, 52, 64), "ear.R", leaf, form=cup)
    m.bake("tail", (96, 128, 44, 72), "tail", flag)
    m.paint.tile("snout", (128, 224, 32, 32), lambda u, t: mix("271a1f", "6d5150",
        spot(u, t, 0.0, 0.74, 0.55, 0.2, 0.1) * 0.8), 150)
    m.paint.tile("hoof", (160, 224, 32, 32), lambda u, t: mix("5e4238", "3a2a27", soft(t, 0.05, 0.5)), 190)
    m.paint.tile("antler", (140, 144, 24, 80), lambda u, v: mix("94694a", "f0dcb4",
        soft(v + 0.03 * np.sin(20 * u + 9 * v), 0.05, 0.92)), 205)


def mouth(c, x, y, z, span, low, thick, up=0.015, ink="54322c"):
    """A small smile: a short line down from the nose, a soft dip to each side, then up along the lips."""
    back, front = span
    t = np.clip((front - y) / (front - back), 0, 1)
    line = low + 0.0035 - 0.0055 * soft(t, 0.0, 0.16) + up * soft(t, 0.12, 1.0)
    c = mix(c, ink, soft(abs(z - line), thick * 1.7, thick * 0.6) * soft(y, back - 0.002, back + 0.004))
    drop = soft(x, thick * 1.6, thick * 0.6) * soft(z, low + 0.001, low + 0.005)
    return mix(c, ink, drop * soft(y, front - 0.03, front - 0.02))


def spots(c, p, n):
    """The fawn's coat: two rows of white drops beside the spine and loose ones down the flanks."""
    x, y, z = abs(p[..., 0]), p[..., 1], p[..., 2]
    turn = np.arctan2(x, z - 0.79) * 0.145
    for k, (lane, step, size) in enumerate([(0.034, 0.066, 0.0105), (0.082, 0.078, 0.0125), (0.130, 0.090, 0.0125),
        (0.178, 0.104, 0.0115)]):
        for i in range(12):
            at = -0.44 + step * (i + 0.5 * (k % 2)) + 0.010 * sin(5.1 * i + 2 * k)
            if at > 0.36:
                break
            high = lane + 0.012 * sin(3.7 * i + 1.9 * k)
            d = np.hypot((y - at) * 0.86, turn - high) / (size * (1 + 0.18 * sin(7.3 * i + k)))
            c = mix(c, "ffeed2", soft(d, 1.25, 0.78) * 0.96)
    return c


# ---- clips

# Metres a second at which world/wildlife.gd moves them in these clips.
PACE = {"deer": {"walk": 0.75, "run": 9.0}, "fox": {"walk": 1.2, "run": 8.0}}


def nose_to(m, pose, y, z, share=(1.0, 0.9, 0.5)):
    """Bend the neck until the tip of the nose is at this place."""
    rig = m.rig
    chain = ["root", "body", "chest", "neck1", "neck2", "head"]
    tip = m.nose - rig.pivot["head"]

    def where():
        r, p = pose.body(rig, chain)["head"]
        return (p + r @ tip)[1:]

    for _ in range(14):
        now = where()
        slopes = []
        for bone in chain[3:]:
            pose.bend(bone, 1.0)
            slopes.append(where() - now)
            pose.bend(bone, -1.0)
        j = np.array(slopes).T
        w = np.diag(np.square(share))
        change = w @ j.T @ np.linalg.solve(j @ w @ j.T + np.eye(2) * 1e-7, np.array([y, z]) - now)
        change *= min(1.0, 25.0 / (abs(change).max() + 1e-9))
        for bone, a in zip(chain[3:], change):
            pose.bend(bone, float(a))
    return pose


def breath(pose, t, long, times):
    w = sin(tau * times * t / long)
    pose.size["barrel"] = (1 + 0.016 * w, 1 + 0.020 * w)
    pose.bend("neck1", 0.5 * w)


def deer_clips(m, kind):
    rig, young = m.rig, kind == "fawn"
    links = [rig.pivot["neck1"], rig.pivot["neck2"], rig.pivot["head"], m.nose]
    neck_long = sum(np.linalg.norm(b - a) for a, b in zip(links, links[1:]))
    walk, run = (v / m.scale for v in PACE["deer"].values())

    def wag(pose, t, *at):
        """A quick double flick of the tail."""
        w = max([sin(tau * 2 * (t - a) / 0.5) * flick(t, a, long=0.5) for a in at], key=abs)
        pose.bend("tail1", -14 * abs(w), 26 * w)
        pose.bend("tail2", -10 * abs(w), 20 * w)

    def idle(t, long=6.4):
        p = Pose()
        sway = sin(tau * t / long)
        p.move("body", 0.012 * sway, 0.004 * sway, -0.006)
        p.bend("body", roll=0.8 * sway)
        breath(p, t, long, 3)
        p.bend("neck1", -13 + 2 * sin(tau * t / long + 1), 3 * sway)
        p.bend("neck2", -3, 4 * sin(tau * t / long + 0.5))
        p.bend("head", 14 + 2 * sin(tau * 2 * t / long), 9 * sin(tau * t / long + 0.9), 2 * sway)
        p.foot("rear.L", 0, 0.045, 0.002, 24)  # one hind leg rests on its tip
        p.bend("hips", roll=-1.6)
        p.ears(-26 * flick(t, 1.2, 1.55) - 6, 3 * sway, "R")
        p.ears(-30 * flick(t, 3.3, 4.9, 5.15) - 6, -3 * sway, "L")
        wag(p, t, 2.1, 4.2)
        p.blink(flick(t, 0.8, 3.0, 5.6, long=0.2))
        return p

    def look(t, long=6.4):
        p = Pose()
        side = ease(t, [(0.0, 0.0), (0.5, 0.0), (1.0, 1.0), (2.5, 1.0), (3.1, 0.15), (3.7, 0.15), (4.3, -1.0), (5.7, -1.0)], long)
        breath(p, t, long, 3)
        p.move("body", 0.008 * side, 0, -0.004)
        p.bend("chest", yaw=2 * side)
        p.bend("neck1", 3, 9 * side)
        p.bend("neck2", 2, 15 * side)
        p.bend("head", -2 + 1.5 * sin(tau * 2 * t / long), 24 * side, 4 * side)
        p.ears(12 - 40 * flick(t, 1.7, long=0.4), 6, "R")
        p.ears(12 - 40 * flick(t, 4.8, long=0.4), 6, "L")
        chew = ease(t, [(0.0, 1.0), (0.6, 1.0), (0.9, 0.0), (2.9, 0.0), (3.2, 1.0), (3.9, 1.0), (4.2, 0.0), (6.0, 0.0)], long)
        p.bend("jaw", -3.5 * chew * (0.5 + 0.5 * sin(tau * 1.875 * t)), 5 * chew * sin(tau * 1.875 * t + 1.2))
        wag(p, t, 2.6, 5.6)
        p.blink(flick(t, 0.65, 3.2, 3.5, 6.0, long=0.2))
        return p

    def graze(t, long=9.0):
        """Nose in the grass: bites, a tug, a bite further along, and now and then a chewing pause with the head half up."""
        p = Pose()
        breath(p, t, long, 4)
        up = ease(t, [(0.0, 0.0), (5.6, 0.0), (6.4, 1.0), (7.9, 1.0), (8.7, 0.0)], long)
        side = ease(t, [(0.0, -1.0), (1.4, -1.0), (2.0, 0.2), (3.4, 0.2), (4.0, 1.0), (5.4, 1.0), (6.6, 0.0), (8.0, 0.0),
            (8.8, -1.0)], long)
        tug = sum(flick(t, a, long=0.42) for a in (0.5, 1.05, 2.4, 2.95, 4.4, 4.95))
        # A fawn's neck is short for its legs: it has to spread them.
        wide = 0.075 if young else 0.012
        p.move("body", 0.006 * side, 0.030, (-0.080 if young else -0.052) + 0.012 * up)
        p.bend("body", (-9 if young else -7) + 1.5 * up)
        p.bend("chest", -5 + 1.5 * up)
        p.shrug = 0.060 - 0.010 * up
        p.foot("front.R", wide, 0.150, 0, 0)
        p.foot("front.L", -wide, -0.06 if young else -0.110, 0, 0 if young else 10)
        p.foot("rear.R", 0, -0.05, 0, 0)
        p.foot("rear.L", 0, 0.06, 0, 0)
        p.move("neck1", 0, 0.03 * (1 - up), -0.10 + 0.06 * up)  # the neck sinks between the shoulders
        p.bend("neck1", -62 + 20 * up, 4 * side)
        p.bend("neck2", -34 + 10 * up, 5 * side)
        p.bend("head", 8 + 22 * up - 4 * tug, 9 * side, 5 * tug * (1 if side > 0 else -1))
        # As far in front of the feet as the neck allows.
        ground = 0.040 + 0.030 * tug + 0.26 * up
        base = p.body(rig, ["root", "body", "chest", "neck1"])["neck1"][1]
        most = 0.955 * neck_long
        nose_to(m, p, base[1] + np.sqrt(max(most**2 - (base[2] - ground) ** 2, 0.02)) - 0.045 * tug, ground)
        chew = max(0.65 * soft(up, 0.4, 0.9), 0.0)
        p.bend("jaw", -4 * chew * (0.5 + 0.5 * sin(tau * 2 * t)) - 5 * flick(t, 0.3, 0.85, 2.2, 2.75, 4.2, 4.75, long=0.3),
            6 * chew * sin(tau * 2 * t + 1.2))
        p.ears(-4 - 34 * flick(t, 1.6, 6.9), -4, "R")
        p.ears(-4 - 34 * flick(t, 3.6, 3.9, 7.4), -4, "L")
        wag(p, t, 1.9, 5.2, 7.1)
        p.blink(flick(t, 2.05, 5.9, 7.6, long=0.2))
        return p

    def alert(t, long=4.0):
        """Tall and still, ears forward, one foreleg up; once in the loop it stamps."""
        p = Pose()
        stamp = ease(t, [(0.0, 1.0), (2.3, 1.0), (2.42, 1.45), (2.52, 0.0), (2.75, 0.0), (3.05, 1.0)], long)
        breath(p, t, long, 4)
        p.move("body", -0.010 * stamp, -0.014, 0.004)
        p.bend("body", 1.2, 0, 0.6 * stamp)
        p.bend("neck1", 9)
        p.bend("neck2", 6)
        p.bend("head", -13 + 1.0 * sin(tau * 2 * t / long) - 3 * flick(t, 2.4, long=0.35), 2.0 * sin(tau * t / long))
        p.ears(24 - 30 * flick(t, 1.2, long=0.35), 15, "R")
        p.ears(24 - 30 * flick(t, 3.4, long=0.35), 15, "L")
        p.foot("front.R", 0, 0.055 * stamp, 0.150 * stamp, 44 * min(stamp, 1))
        p.foot("rear.L", 0, -0.05, 0, 0)
        p.bend("tail1", -48 - 10 * sin(tau * t / long), 7 * sin(tau * 2 * t / long))
        p.bend("tail2", -14)
        p.blink(flick(t, 0.7, 3.2, long=0.18))
        return p

    def walking(t, long=0.86 if young else 1.16):
        p = Pose()
        q = tau * t / long
        stance = 0.63
        travel = walk * long * stance
        p.move("body", 0.010 * sin(q), 0, -0.022 + 0.008 * sin(2 * q + 0.6))
        p.bend("body", 0.5 * sin(2 * q), 1.0 * sin(q), 1.5 * sin(q + 0.3))
        p.bend("chest", 0, -2.0 * sin(q), -1.0 * sin(q))
        p.bend("hips", 0, 2.0 * sin(q), 1.0 * sin(q))
        p.bend("neck1", -7 + 2.6 * sin(2 * q + 2.2), 1.0 * sin(q))
        p.bend("neck2", -3 + 2.0 * sin(2 * q + 1.7))
        p.bend("head", 8 - 3.0 * sin(2 * q + 1.9), -1.0 * sin(q))
        for name, phase in (("rear.L", 0.0), ("front.L", 0.76), ("rear.R", 0.5), ("front.R", 0.26)):
            front = name[0] == "f"
            y, z, heel = step(t, long, phase, stance, travel, 0.85, 0.105 if front else 0.085, (18, 58) if front else (26, 48))
            p.foot(name, -0.010 if name[-1] == "R" else 0.010, y + (0.02 if front else 0.0), z, heel)
        p.bend("tail1", -4 + 3 * sin(2 * q), 7 * sin(q))
        p.bend("tail2", 0, 6 * sin(q - 0.7))
        p.ears(2, 2 + 2 * sin(2 * q))
        p.blink(0)
        return p

    def bound(t, long=0.56 if young else 0.62):
        """The white-tailed deer's way to leave: high arcs, all four legs gathered, the white flag up and waving."""
        p = Pose()
        k = (t / long) % 1
        # hind feet push 0..push, forefeet land at catch and roll off until go
        sweep = 0.94
        stand = sweep / (run * long)
        catch = 0.50
        high = flow(k, [(0.0, -0.075), (stand * 0.5, -0.085), (stand, -0.01), (0.33, 0.235), (0.44, 0.13), (catch, 0.0),
            (catch + stand * 0.5, -0.06), (catch + stand, -0.02), (0.82, 0.115), (0.93, 0.03)], 1)
        nose = flow(k, [(0.0, -7), (stand, 9), (0.28, 13), (0.42, 0), (catch + stand * 0.3, -13), (catch + stand, -14),
            (0.80, -8)], 1)
        arch = flow(k, [(0.0, 9), (stand, -8), (0.33, -9), (catch, -3), (catch + stand, 3), (0.80, 15), (0.92, 14)], 1)
        p.move("body", 0, 0, high)
        p.bend("body", nose)
        p.bend("hips", arch)
        p.bend("chest", -arch * 0.55)
        p.bend("neck1", -20 - 0.62 * nose + 0.3 * arch)
        p.bend("neck2", -6)
        p.bend("head", 22 - 0.30 * nose)
        p.ears(-46, 6 + 5 * sin(tau * k))

        def foot(land, reach, path):
            """path: places in the air, counted from the lift-off (0) to the next landing (1), above the body's own arc."""
            s = (k - land) % 1
            if s < stand:
                a = s / stand
                return reach - sweep * a, 0.0, 40 * soft(a, 0.5, 1.0)
            a = (s - stand) / (1 - stand)
            pace = sweep / stand * (1 - stand)
            ghost = 0.05
            keys = [(-ghost, (reach - sweep + pace * ghost, 0, 30)), (0, (reach - sweep, 0, 40)), *path, (1, (reach, 0, -8)),
                (1 + ghost, (reach - pace * ghost, 0, 0))]
            y, z, heel = flow(a, keys)
            return y, max(z, 0) , heel

        for name, lag in (("rear.L", 0.0), ("rear.R", 0.030)):
            air = [(0.10, (-0.66, 0.15, 70)), (0.26, (-0.58, 0.50, 82)), (0.48, (-0.26, 0.48, 66)), (0.70, (0.22, 0.30, 34)),
                (0.88, (0.50, 0.12, 4))]
            y, z, heel = foot(lag, 0.47, air)
            p.foot(name, 0, y, z, heel)
        for name, lag in (("front.R", 0.0), ("front.L", 0.045)):
            air = [(0.10, (-0.52, 0.15, 66)), (0.24, (-0.40, 0.33, 88)), (0.42, (-0.06, 0.36, 84)), (0.60, (0.26, 0.42, 74)),
                (0.80, (0.50, 0.30, 22)), (0.93, (0.53, 0.10, -8))]
            y, z, heel = foot(catch + lag, 0.45, air)
            p.foot(name, 0, y, z, heel)
        p.bend("tail1", -118 + 7 * sin(tau * k), 15 * sin(tau * k + 0.6))
        p.bend("tail2", -14 + 6 * sin(tau * k - 0.9), 13 * sin(tau * k - 0.4))
        p.size["tail1"] = (1.85, 1.35)
        p.blink(0)
        return p

    brake = min(1.0, 9.0 / run)  # a small animal at the same speed has its feet on the ground for less time

    def leap(t):
        """From standing: a crouch, one great leap, down on the forefeet and away. The game starts to move it at LEAP."""
        p = Pose()
        rolls = lambda at: [(at, (0.47, 0.0, -7)), (at + 0.06 * brake, (0.47 - run * 0.06 * brake, 0, 7)),
            (at + 0.10 * brake, (0.47 - run * 0.10 * brake, 0.02, 40))]
        gone = lambda s: run * (0 if s < 0.12 else (s - 0.12) ** 2 / 0.44 if s < 0.34 else s - 0.23)
        way = gone(t)
        high = flow(t, [(-0.1, 0), (0.0, 0), (0.12, -0.13), (0.22, -0.02), (0.34, 0.30), (0.52, 0.50), (0.70, 0.24),
            (0.80, 0.0), (0.88, -0.07), (0.96, -0.02), (1.06, 0.07), (1.2, 0)])
        nose = flow(t, [(-0.1, 0), (0.0, 0), (0.12, -3), (0.24, 17), (0.40, 18), (0.56, 3), (0.74, -13), (0.88, -14),
            (1.0, -7), (1.2, -5)])
        arch = flow(t, [(-0.1, 0), (0.0, 0), (0.12, 11), (0.28, -9), (0.50, -5), (0.78, 0), (0.94, 12), (1.2, 9)])
        p.move("body", 0, 0, high)
        p.bend("body", nose)
        p.bend("hips", arch)
        p.bend("chest", -arch * 0.5)
        p.bend("neck1", ease(t, [(0, 8), (0.12, -12), (0.4, -26), (1.0, -16)]) - 0.5 * nose)
        p.bend("neck2", ease(t, [(0, 5), (0.2, -4)]))
        p.bend("head", ease(t, [(0, -12), (0.2, 12), (1.0, 20)]) - 0.3 * nose)
        p.ears(float(ease(t, [(0, 20), (0.2, -40)])), 8)
        off = 0.12 + (0.44 * 0.62 / run) ** 0.5  # when the hind legs are stretched
        for name, lag in (("rear.L", 0.0), ("rear.R", 0.02)):
            if t < off + lag:
                p.foot(name, 0, -way, 0, float(ease(t, [(0.1, 0), (0.3, 42)])))
            else:
                a = -gone(off + lag)
                keys = [(off + lag - 0.03, (-gone(off + lag - 0.03), 0, 36)), (off + lag, (a, 0, 42)),
                    (0.40, (-0.70, 0.34, 80)), (0.55, (-0.46, 0.66, 82)), (0.72, (-0.10, 0.52, 60)), (0.88, (0.34, 0.24, 20)),
                    *rolls(0.97), (1.2, (-0.6, 0.4, 70))]
                p.foot(name, 0, *flow(t, keys))
        for name, lag in (("front.R", 0.0), ("front.L", 0.03)):
            if t < 0.14:
                p.foot(name, 0, -way, 0, float(ease(t, [(0.08, 0), (0.16, 24)])))
            else:
                keys = [(0.11, (0, 0, 10)), (0.14, (-gone(0.14), 0, 20)), (0.24, (0.04, 0.34, 76)), (0.40, (0.26, 0.64, 84)),
                    (0.56, (0.44, 0.66, 50)), (0.70, (0.52, 0.30, 8)), *rolls(0.79 + lag), (1.02, (-0.38, 0.36, 86)),
                    (1.2, (0.1, 0.4, 80))]
                p.foot(name, 0, *flow(t, keys))
        flag = float(ease(t, [(0.0, 0.35), (0.22, 1.0)]))
        p.bend("tail1", -118 * flag, 14 * sin(tau * t / 0.4) * flag)
        p.bend("tail2", -14 * flag, 12 * sin(tau * t / 0.4 - 0.8) * flag)
        p.size["tail1"] = (1 + 0.85 * flag, 1 + 0.35 * flag)
        p.blink(0)
        return p

    def lie(t, long=7.0):
        """Folded up in the grass, head high, ears at work."""
        p = Pose()
        p.move("body", 0, 0, -0.622 if young else -0.603)
        p.bend("body", 1.0, 0, 2.0)
        breath(p, t, long, 3)
        side = ease(t, [(0.0, 0.3), (1.2, 0.3), (2.0, 1.0), (3.4, 1.0), (4.4, -0.6), (5.9, -0.6), (6.8, 0.3)], long)
        p.bend("neck1", -2 + 1.5 * sin(tau * t / long), 10 * side)
        p.bend("neck2", 2, 14 * side)
        p.bend("head", 0 + 2 * sin(tau * 2 * t / long), 18 * side, 3 * side)
        p.fold("front.R", 70, -157, -39, out=6)
        p.fold("front.L", 74, -152, -39, out=12)
        p.fold("rear.R", 59, -91, 121, -30, out=15)
        p.fold("rear.L", 52, -86, 122, -30, out=8)
        p.ears(-34 * flick(t, 0.9, 3.0, 3.25), 2, "R")
        p.ears(-34 * flick(t, 2.3, 5.4), 2, "L")
        p.bend("tail1", 8)
        p.bend("tail2", 14)
        p.blink(flick(t, 1.3, 4.0, 6.3, long=0.24))
        return p

    films = {
        "idle": film(m, 6.4, idle, 15),
        "look": film(m, 6.4, look, 15),
        "graze": film(m, 9.0, graze, 15),
        "alert": film(m, 4.0, alert, 20),
        "walk": film(m, 0.86 if young else 1.16, walking, 30),
        "run": film(m, 0.56 if young else 0.62, bound, 40),
        "jump": film(m, 1.06, leap, 40, loop=False),
        "lie": film(m, 7.0, lie, 15),
    }
    return films


# ---------------------------------------------------------------------------------------------- red fox

RUST, EMBER, HONEY, SOOT = "cf6a35", "a4492b", "eda562", "38272b"


def fox(far=False):
    m = Animal("red_fox")
    m.far, m.kind, m.hs = far, "fox", 1.0
    m.paint.tile("eye", (0, 224, 48, 32), lambda u, t: mix("231622", "b9732e", soft(t, 0.60, 0.08)), 130)
    rig, flesh = m.rig, m.flesh
    head = np.array([0, 0.268, 0.468])
    m.face = face = lambda x, y, z: head + np.array([x, y, z])

    rig.bone("root", (0, 0, 0))
    rig.bone("body", (0, -0.01, 0.33), "root")
    rig.bone("barrel", (0, -0.01, 0.325), "body")
    rig.bone("hips", (0, -0.075, 0.335), "body")
    rig.bone("chest", (0, 0.05, 0.335), "body")
    rig.bone("neck1", (0, 0.135, 0.355), "chest")
    rig.bone("neck2", (0, 0.195, 0.402), "neck1")
    rig.bone("head", face(0, -0.036, -0.036), "neck2")
    rig.bone("jaw", face(0, 0.055, -0.040), "head")
    for s, side in ((1, ".R"), (-1, ".L")):
        rig.bone("ear" + side, face(0.052 * s, -0.016, 0.060), "head")
        rig.bone("eye" + side, face(0.05 * s, 0.06, 0.01), "head")

    torso = [
        (0, -0.165, 0.325, 0.064, 0.060, 0.066),
        (0, -0.075, 0.325, 0.070, 0.063, 0.072),
        (0, 0.040, 0.322, 0.075, 0.066, 0.082),
        (0, 0.135, 0.328, 0.069, 0.066, 0.082),
    ]
    joints = [((0, -0.075, 0.33), 0.05, "barrel"), ((0, 0.05, 0.33), 0.05, "chest")]
    flesh.add("torso", Tube(torso), bones=["hips", *joints])
    neck = [
        (0, 0.110, 0.340, 0.072, 0.068, 0.080),
        (0, 0.158, 0.374, 0.074, 0.064, 0.082),
        (0, 0.205, 0.410, 0.074, 0.062, 0.078),
        (0, 0.244, 0.444, 0.070, 0.062, 0.066),
    ]
    joints = [(rig.pivot["neck2"], 0.035, "neck2"), (rig.pivot["head"], 0.026, "head")]
    flesh.add("neck", Tube(neck), 0.05, ["neck1", *joints], 0.045)
    skull = [
        (0, 0.000, 0.000, 0.090, 0.079, 0.076),
        (0, 0.040, -0.002, 0.085, 0.073, 0.073),
        (0, 0.078, -0.020, 0.056, 0.048, 0.052),
        (0, 0.118, -0.035, 0.034, 0.029, 0.031),
        (0, 0.152, -0.041, 0.023, 0.021, 0.021),
    ]
    flesh.add("head", Tube([(*face(*r[:3]), *r[3:]) for r in skull]), 0.024, "head", 0.03)
    for s, side in ((1, ".R"), (-1, ".L")):
        # The ruff: a tuft that points out, down and back.
        ruff = [(0.046, 0.030, -0.024, 0.038), (0.076, 0.006, -0.036, 0.029), (0.104, -0.018, -0.050, 0.012)]
        tuft = Tube([(*face(x * s, y, z), r, r, r) for x, y, z, r in ruff], (0, 1, 0), 30)
        flesh.add("cheek" + side, tuft, 0.026, None, carry="head")

    # Legs: shoulder, elbow, wrist, paw / hip, stifle, hock, paw.
    front = [
        (0.043, 0.132, 0.330, 0.040, 0.050, 0.050),
        (0.048, 0.116, 0.268, 0.034, 0.044, 0.042),
        (0.050, 0.106, 0.215, 0.027, 0.033, 0.033),
        (0.050, 0.113, 0.160, 0.0225, 0.026, 0.026),
        (0.050, 0.120, 0.108, 0.0215, 0.024, 0.024),
        (0.050, 0.123, 0.068, 0.0215, 0.023, 0.024),
        (0.050, 0.132, 0.038, 0.0255, 0.026, 0.025),
        (0.051, 0.151, 0.024, 0.0290, 0.024, 0.024),
        (0.051, 0.172, 0.019, 0.0240, 0.019, 0.019),
    ]
    rear = [
        (0.040, -0.152, 0.328, 0.048, 0.064, 0.062),
        (0.049, -0.140, 0.270, 0.044, 0.062, 0.060),
        (0.053, -0.126, 0.218, 0.034, 0.050, 0.048),
        (0.053, -0.152, 0.170, 0.0245, 0.031, 0.031),
        (0.052, -0.184, 0.126, 0.0205, 0.0235, 0.025),
        (0.051, -0.184, 0.080, 0.0200, 0.0215, 0.023),
        (0.050, -0.172, 0.040, 0.0245, 0.025, 0.025),
        (0.051, -0.152, 0.024, 0.0280, 0.024, 0.024),
        (0.051, -0.132, 0.019, 0.0235, 0.019, 0.019),
    ]
    places = {
        "front": [(0.046, 0.138, 0.320), (0.050, 0.098, 0.220), (0.050, 0.121, 0.108), (0.050, 0.127, 0.042)],
        "rear": [(0.044, -0.150, 0.318), (0.053, -0.104, 0.218), (0.052, -0.190, 0.124), (0.050, -0.176, 0.042)],
    }
    links = ["upper", "middle", "lower", "paw"]
    for end, rows in (("front", front), ("rear", rear)):
        for s, side in ((1, ".R"), (-1, ".L")):
            parent = "chest" if end == "front" else "hips"
            for at, bone in zip(places[end], links):
                parent = rig.bone(f"{end}_{bone}{side}", np.array(at) * [s, 1, 1], parent)
            rig.legs[end + side] = np.array([0.051 * s, rows[-1][1] + 0.018, 0])
        chain = [f"{end}_upper.R"]
        for at, bone, wide in zip(places[end][1:], links[1:], (0.020, 0.016, 0.014)):
            chain.append((at, wide, f"{end}_{bone}.R"))
        flesh.add(end + ".R", Tube(rows), 0.030, chain, 0.045, limb=True)
        flesh.twin(end)

    brush = [
        (0, -0.190, 0.348, 0.026, 0.024, 0.024),
        (0, -0.250, 0.326, 0.036, 0.034, 0.035),
        (0, -0.330, 0.286, 0.056, 0.053, 0.055),
        (0, -0.425, 0.248, 0.072, 0.068, 0.071),
        (0, -0.525, 0.226, 0.077, 0.073, 0.076),
        (0, -0.615, 0.221, 0.067, 0.064, 0.066),
        (0, -0.685, 0.227, 0.045, 0.043, 0.044),
        (0, -0.735, 0.236, 0.020, 0.019, 0.019),
    ]
    parent, chain = "hips", []
    for i, at in enumerate([(0, -0.205, 0.345), (0, -0.320, 0.290), (0, -0.440, 0.240), (0, -0.570, 0.218)]):
        parent = rig.bone(f"tail{i + 1}", at, parent)
        chain.append((np.array(at), 0.05, parent) if i else parent)
    flesh.add("tail", Tube(brush), 0.022, chain, 0.022, limb=True)

    ear = norm(np.array([0.30, -0.10, 0.95]))
    # A scoop rather than a plate: a rider mostly sees the fox from the side. Way up the ear, half width, back, front.
    leaf = [
        (-0.030, 0.030, 0.026, 0.018),
        (0.012, 0.040, 0.034, 0.018),
        (0.048, 0.036, 0.029, 0.014),
        (0.084, 0.0255, 0.019, 0.010),
        (0.112, 0.0135, 0.010, 0.006),
        (0.126, 0.006, 0.005, 0.004),
    ]
    base, open_to = np.array([0.050, -0.014, 0.058]), norm(np.array([0.38, 1.0, -0.05]))
    rows = [(*face(*(base + ear * a)), w, d, e) for a, w, d, e in leaf]
    flesh.add("ear.R", Tube(rows, np.cross(open_to, ear)), 0.012, "ear.R", 0.015, limb=True, lap=-0.002)
    flesh.twin("ear")

    def cup(p, u, v):
        inside = soft(1 - abs(1 - u % 2), 0.56, 1.0) * np.sin(pi * np.clip(v * 1.45 - 0.47, 0, 1)) ** 0.8
        return p - open_to * (0.027 * inside * soft(v, 1.0, 0.75))[:, None]

    def sole(p, u, v):
        """A paw stands flat."""
        return np.stack([p[:, 0], p[:, 1], np.maximum(p[:, 2], 0)], axis=1)

    def chin(p):
        q = p - head
        return soft(-0.050 + 0.006 * soft(q[:, 1], 0.17, 0.09) - q[:, 2], -0.002, 0.007) * soft(q[:, 1], 0.045, 0.095)

    m.eye_r, m.chin = 0.0178, chin
    m.eye_at = m.on_head(0.74, 0.14)
    paint_fox(m, cup, sole)
    few = far
    line = lambda n, a=0.0, z=1.0: list(np.linspace(a, z, n))
    side_seam = dict(once=False, seam=-pi / 2, twin=True, form=sole)
    m.cover("torso", "torso", 16 if few else 22, line(9 if few else 15))
    m.cover("neck", "neck", 12 if few else 18, line(5 if few else 9, 0.2, 0.86))
    m.cover("head", "head", 14 if few else 28, line(9 if few else 21))
    rows = [0.13, 0.26, 0.52, 0.86, 0.95, 1] if few else line(9, 0.13, 0.76) + [0.82, 0.87, 0.915, 0.955, 0.985, 1]
    for end in ("front", "rear"):
        folds = [f"{end}_middle.R", f"{end}_lower.R"]
        m.cover(end + ".R", end, 7 if few else 10, m.folds_at(end + ".R", rows, folds, 0.016), **side_seam)
        for joint in folds:
            m.knob(end + ".R", end, joint, 6 if few else 8, 3 if few else 4, -pi / 2)
    m.cover("tail", "tail", 8 if few else 16, line(7 if few else 14, 0.08, 0.92) + [1])
    tip = [0.1, 0.36, 0.64, 0.88, 1] if few else [0.1, 0.22, 0.34, 0.47, 0.6, 0.73, 0.85, 0.94, 1]
    m.cover("ear.R", "ear", 8 if few else 14, tip, form=cup, twin=True)
    m.eyes(0.62)

    m.nose = face(0, 0.176, -0.042)
    m.solid("head", lambda: m.oval(face(0, 0.171, -0.031), (0.0150, 0.0110, 0.0115), 8 if few else 14, 4 if few else 7,
        "snout", "head"))
    return m


def paint_fox(m, cup, sole):
    head = m.face(0, 0, 0)

    def coat(p, n, shade, u, v):
        x, y, z = abs(p[..., 0]), p[..., 1], p[..., 2]
        ny, nz = n[..., 1], n[..., 2]
        wave = ripple(p, 75)
        c = mix(RUST, HONEY, soft(nz, 0.25, -0.35) * 0.55)
        c = mix(c, EMBER, soft(nz, 0.15, 0.95) * 0.60)
        belly = soft(-nz + 0.07 * wave, 0.45, 0.72) * soft(y, 0.16, 0.10) * soft(x + 0.004 * wave, 0.056, 0.044)
        # The bib: broad under the chin, running out between the forelegs.
        wide = 0.016 + 0.046 * soft(z, 0.27, 0.42)
        bib = soft(x + 0.007 * wave, wide + 0.010, wide - 0.008) * soft(ny - 0.35 * nz, 0.10, 0.42) * soft(y, 0.09, 0.13)
        return mix(c, CREAM, np.maximum(belly, bib))

    names = list(m.flesh.parts)
    of_head = [k for k in names if k in ("head", "cheek.R", "cheek.L")]

    def trunk(p, n, shade, u, v):
        c = coat(p, n, shade, u, v)
        c = mix(c, face(p, n), m.flesh.share(p, of_head, ["torso", "neck"], 0.02))
        return folds(c, shade, 0.36)

    def limb(p, n, shade, u, v):
        x, y, z = p[..., 0], p[..., 1], p[..., 2]
        wave = ripple(p, 75)
        c = coat(p, n, shade, u, v)
        c = mix(c, HONEY, soft(-n[..., 0], 0.1, 0.6) * 0.5)
        top = np.where(y > 0, 0.178, 0.132) + 0.016 * n[..., 1] * np.where(y > 0, 1, 1.6)
        sock = mix(SOOT, "5b413f", soft(n[..., 2], 0.2, 0.9) * soft(z, 0.08, 0.05) * 0.7)
        c = mix(c, sock, soft(z + 0.007 * wave, top + 0.022, top - 0.018))
        toes = p[..., 1] - np.where(y > 0, 0.151, -0.152)
        for k in (-1, 1):
            line = abs(x - 0.051 - 0.0088 * k)
            c = mix(c, "21171b", soft(line, 0.0030, 0.0012) * soft(toes, 0.012, 0.022) * soft(z, 0.036, 0.030))
        return folds(c, shade, 0.30)

    def face(p, n):
        q = p - head
        x, y, z = abs(q[..., 0]), q[..., 1], q[..., 2]
        nz = n[..., 2]
        wave = ripple(q, 110)
        c = mix(RUST, HONEY, soft(z, 0.030, -0.02) * 0.45)
        c = mix(c, EMBER, soft(z + 0.20 * np.minimum(y, 0.07), 0.030, 0.082) * 0.62)
        c = mix(c, EMBER, soft(x, 0.026, 0.006) * soft(y, 0.05, 0.10) * soft(nz, 0.2, 0.7) * 0.5)
        # White from the lips over the cheek into the tip of the ruff.
        line = -0.036 + 0.022 * soft(y, 0.105, 0.045) - 0.018 * soft(y, 0.035, -0.02) + 0.0035 * wave
        c = mix(c, CREAM, soft(z, line + 0.006, line - 0.006) * soft(y - 0.25 * (x - 0.06), -0.040, -0.022))
        d = q - eye_at
        # A dark line runs from the inner corner of the eye down the muzzle.
        t = np.clip((y - eye_at[1] - 0.010) / 0.052, 0, 1)
        tear = np.hypot(z - (eye_at[2] - 0.008) + 0.022 * t, np.minimum(y - eye_at[1] - 0.010,
            0) + np.maximum(y - eye_at[1] - 0.062, 0))
        c = mix(c, "6a3427", soft(tear, 0.0085, 0.0025) * soft(x, 0.010, 0.018) * 0.62)
        ring = np.sqrt((d**2).sum(axis=-1)) / r
        c = mix(c, HONEY, soft(ring + 0.05 * wave, 1.75, 1.35) * 0.75)
        lid = np.sqrt(d[..., 0] ** 2 + d[..., 1] ** 2 + (d[..., 2] / 1.15) ** 2) / r
        c = mix(c, "3a2226", soft(lid, 1.34, 1.14) * soft(d[..., 2] / r - 0.35 * d[..., 1] / r, -0.35, 0.10))
        a, b = -d[..., 1] / r, d[..., 2] / r
        t = np.clip((a - 0.62) / 0.85, 0, 1)
        off = np.hypot(a - 0.62 - 0.85 * t, b - 0.72 - 0.34 * t)
        c = mix(c, "3a2226", soft(off, 0.26 - 0.16 * t, 0.12 - 0.08 * t) * soft(x, 0.03, 0.04))
        brow = np.hypot((x - 0.040) / 0.014, (y + 0.35 * (x - 0.040) - eye_at[1] - 0.006) / 0.0060)
        c = mix(c, "f6cf98", soft(brow, 1.25, 0.7) * soft(z, 0.028, 0.036) * 0.85)
        c = mix(c, ROSE, spot(y, z, eye_at[1] + 0.006, eye_at[2] - 0.046, 0.024, 0.015, 0.05) * soft(x, 0.03, 0.05) * 0.55)
        for i, (ay, az) in enumerate([(0.122, -0.040), (0.132, -0.045), (0.112, -0.046)]):  # roots of the whiskers
            c = mix(c, "7a4a3c", soft(np.hypot(y - ay, z - az), 0.0022, 0.0010) * 0.8)
        return mouth(c, x, y, z, (0.095, 0.186), -0.0545, 0.0015, up=0.010)

    r = m.eye_r
    eye_at = m.eye_at - head

    def leaf(p, n, shade, u, v):
        c = mix(RUST, SOOT, soft(v + 0.03 * np.sin(19 * u), 0.36, 0.52))
        inner = soft(u, 0.50, 0.60)
        fur = mix("e9ab84", CREAM, soft(abs(u - 1), 0.02, 0.30))
        for k in range(4):
            lane = 0.64 + 0.095 * k
            hair = soft(abs(u - lane - 0.10 * (v - 0.2)), 0.038 - 0.036 * v, 0.0) * soft(v, 0.66 - 0.06 * (k % 2), 0.2)
            fur = mix(fur, "fff6e6", hair * 0.8)
        fur = mix(fur, "b9785c", soft(v, 0.32, 0.14) * 0.5)
        c = folds(mix(c, fur, inner * soft(v, 0.965, 0.86)), 0.5 + 0.5 * shade)
        return mix(trunk(p, n, shade, u, v), c, soft(v, 0.22, 0.32))

    def brush(p, n, shade, u, v):
        u = 1 - u  # from the top round to the underside
        wave = 0.5 * np.sin(31 * u) + 0.3 * np.sin(57 * u + 1) + 0.2 * np.sin(13 * u + 2)
        c = mix(HONEY, RUST, soft(u, 0.95, 0.45))
        c = mix(c, EMBER, soft(u, 0.55, 0.05) * 0.75)
        c = mix(c, "5a3029", soft(v + 0.02 * wave, 0.42, 0.74) * soft(u, 0.75, 0.1) * 0.62)
        lock = np.sin(38 * u + 7 * np.sin(9 * v)) * np.sin(21 * v + 5 * u)
        c = c * (1 + 0.045 * lock[..., None])
        c = mix(c, CREAM, soft(v + 0.022 * wave, 0.775, 0.815))
        return mix(trunk(p, n, shade, u, v), folds(c, 0.5 + 0.5 * shade), soft(v, 0.07, 0.17))

    side_seam = dict(once=False, seam=-pi / 2, form=sole)
    m.bake("torso", (0, 0, 96, 112), "torso", trunk)
    m.bake("neck", (96, 0, 52, 64), "neck", trunk)
    m.bake("head", (148, 0, 108, 144), "head", trunk)
    m.bake("front", (0, 112, 48, 110), "front.R", limb, **side_seam)
    m.bake("rear", (48, 112, 48, 110), "rear.R", limb, **side_seam)
    m.bake("ear", (96, 64, 52, 64), "ear.R", leaf, form=cup)
    m.bake("tail", (96, 128, 68, 92), "tail", brush)
    m.paint.tile("snout", (128, 224, 32, 32), lambda u, t: mix("271a1f", "6d5150",
        spot(u, t, 0.0, 0.74, 0.55, 0.2, 0.1) * 0.8), 150)


# The mouse pounce: the fox is off the ground between these seconds, and the game moves it this far meanwhile.
POUNCE = (0.92, 1.62, 2.1)


def fox_clips(m):
    rig = m.rig
    walk, run = PACE["fox"].values()

    def tail(pose, up, side=0.0, curl=0.0, wave=0.0, phase=0.0):
        """up: how far the brush is lifted; side: where it swings; curl: from bone to bone more; wave: runs along it."""
        for i in range(4):
            pose.bend(f"tail{i + 1}", -up * (1.0 if i == 0 else 0.25) - curl,
                side * (0.6 + 0.3 * i) + wave * sin(phase - 0.8 * i))

    def idle(t, long=5.6):
        p = Pose()
        a = tau * t / long
        breath(p, t, long, 4)
        p.move("body", 0.006 * sin(a), 0.002 * sin(a), -0.003)
        p.bend("body", 0, 0, 0.8 * sin(a))
        p.bend("neck1", -3 + 1.5 * sin(a + 1), 3 * sin(a + 0.4))
        p.bend("neck2", 0, 5 * sin(a + 0.6))
        sniff = ease(t, [(0.0, 0.0), (3.3, 0.0), (3.7, 1.0), (4.6, 1.0), (5.1, 0.0)], long)
        p.bend("head", 1 + 7 * sniff + 1.6 * sniff * sin(tau * 5 * t), 9 * sin(a + 0.9) * (1 - 0.6 * sniff), 3 * sin(a))
        p.ears(8 - 34 * flick(t, 1.1, 1.4, long=0.24), 3, "R")
        p.ears(8 - 34 * flick(t, 2.6, long=0.26), 3, "L")
        tail(p, 3, 0, 0, 7, 2 * a)
        p.blink(flick(t, 0.6, 2.9, 5.0, long=0.18))
        return p

    def look(t, long=6.0):
        """Listens with one forepaw in the air; the head tilts when it hears something."""
        p = Pose()
        breath(p, t, long, 4)
        side = ease(t, [(0.0, 0.0), (0.4, 0.0), (0.75, 1.0), (2.1, 1.0), (2.5, -0.2), (3.0, -0.2), (3.4, -1.0), (4.9, -1.0),
            (5.4, 0.0)], long)
        tilt = ease(t, [(0.0, 0.0), (1.2, 0.0), (1.45, 1.0), (1.95, 1.0), (2.2, 0.0), (3.9, 0.0), (4.15, -1.0), (4.7, -1.0),
            (5.0, 0.0)], long)
        p.move("body", -0.008, -0.004, -0.004)
        p.bend("body", 1.0, 0, 0.8)
        p.bend("neck1", 9, 7 * side)
        p.bend("neck2", 5, 12 * side)
        p.bend("head", -10 + 2 * sin(tau * 2 * t / long), 22 * side, 15 * tilt)
        p.foot("front.R", 0.0, 0.020 + 0.004 * sin(tau * 2 * t / long), 0.082 + 0.006 * sin(tau * t / long), 52)
        p.ears(16 - 24 * soft(side, 0.2, 0.9) * (1 - abs(tilt)), 7, "L")
        p.ears(16 - 24 * soft(-side, 0.2, 0.9) * (1 - abs(tilt)), 7, "R")
        tail(p, 6, -3 * side, -1, 4, tau * 2 * t / long)
        p.blink(flick(t, 0.5, 2.5, 5.2, long=0.18))
        return p

    def trot(t, long=0.48):
        p = Pose()
        q = tau * t / long
        stance = 0.54
        travel = walk * long * stance
        p.move("body", 0, 0, -0.010 + 0.009 * sin(2 * q - 0.5))
        p.bend("body", 0.8 * sin(2 * q + 1.0), 1.5 * sin(q), 1.2 * sin(q))
        p.bend("hips", 0, 3.0 * sin(q))
        p.bend("chest", 0, -3.0 * sin(q))
        p.bend("neck1", -14 + 1.5 * sin(2 * q + 0.8), 1.2 * sin(q))
        p.bend("neck2", -4)
        p.bend("head", 14 - 1.6 * sin(2 * q + 0.3))
        for name, phase in (("rear.L", 0.0), ("front.R", 0.03), ("rear.R", 0.5), ("front.L", 0.53)):
            front = name[0] == "f"
            y, z, heel = step(t, long, phase, stance, travel, 0.85, 0.062 if front else 0.050, (30, 74) if front else (30, 58))
            p.foot(name, -0.012 if name[-1] == "R" else 0.012, y, z, heel)
        p.ears(6 + 3 * sin(2 * q), 2 + 3 * sin(2 * q + 0.8))
        tail(p, 15, 0, -2, 5, q)
        p.bend("tail1", 2.0 * sin(2 * q - 0.6))
        p.blink(0)
        return p

    def gallop(t, long=0.38):
        p = Pose()
        k = (t / long) % 1
        sweep = 0.40
        stand = sweep / (run * long)
        catch = 0.47
        high = flow(k, [(0.0, -0.030), (stand * 0.6, -0.040), (stand + 0.03, -0.005), (0.32, 0.048), (0.42, 0.022),
            (catch + 0.06, -0.026), (catch + stand, -0.022), (0.76, 0.016), (0.90, 0.004)], 1)
        nose = flow(k, [(0.0, -7), (stand, 7), (0.30, 9), (0.44, -1), (catch + stand * 0.5, -9), (0.74, -9), (0.90, -9)], 1)
        arch = flow(k, [(0.0, 15), (stand, -10), (0.32, -13), (catch, -5), (catch + stand, 6), (0.78, 20), (0.92, 21)], 1)
        p.move("body", 0, 0, high)
        p.bend("body", nose)
        p.bend("hips", arch)
        p.bend("chest", -0.6 * arch)
        p.bend("neck1", -20 - 0.5 * nose + 0.35 * arch)
        p.bend("neck2", -6)
        p.bend("head", 25 - 0.4 * nose + 0.1 * arch)
        p.ears(-34, -8 + 4 * sin(tau * k))

        def foot(land, reach, path):
            s = (k - land) % 1
            if s < stand:
                a = s / stand
                return reach - sweep * a, 0.0, 34 * soft(a, 0.4, 1.0)
            a = (s - stand) / (1 - stand)
            pace = sweep / stand * (1 - stand)
            e = 0.05
            keys = [(-e, (reach - sweep + pace * e, 0, 24)), (0, (reach - sweep, 0, 34)), *path, (1, (reach, 0, -6)),
                (1 + e, (reach - pace * e, 0, 0))]
            y, z, heel = flow(a, keys)
            return y, max(z, 0), heel

        for name, lag in (("rear.L", 0.0), ("rear.R", 0.055)):
            air = [(0.10, (-0.27, 0.050, 62)), (0.26, (-0.25, 0.135, 78)), (0.48, (-0.11, 0.140, 60)),
                (0.70, (0.12, 0.085, 26)), (0.88, (0.23, 0.035, 4))]
            p.foot(name, 0, *foot(lag, 0.215, air))
        for name, lag in (("front.R", 0.0), ("front.L", 0.070)):
            air = [(0.10, (-0.23, 0.040, 62)), (0.24, (-0.17, 0.070, 88)), (0.42, (-0.02, 0.078, 88)),
                (0.62, (0.15, 0.092, 60)), (0.82, (0.235, 0.070, 12)), (0.93, (0.23, 0.026, -6))]
            p.foot(name, 0, *foot(catch + lag, 0.195, air))
        tail(p, 20 + 5 * sin(tau * k + 2.4), 0, -2, 3, tau * k)
        p.bend("tail2", 6 * sin(tau * k + 1.2))
        p.bend("tail3", 7 * sin(tau * k + 0.2))
        p.blink(0)
        return p

    def sniff(t, long=6.4):
        """Nose along the ground from side to side; then something rustles and the ears come up."""
        p = Pose()
        breath(p, t, long, 5)
        up = ease(t, [(0.0, 0.0), (4.2, 0.0), (4.55, 1.0), (5.5, 1.0), (6.1, 0.0)], long)
        side = ease(t, [(0.0, 0.0), (0.9, -1.0), (1.4, -1.0), (2.5, 1.0), (3.1, 1.0), (4.2, 0.0), (6.0, 0.0)], long)
        puff = sin(tau * 5 * t) * (1 - up)
        p.move("body", 0.008 * side, 0.020, -0.034 + 0.012 * up)
        p.shrug = 0.040 - 0.018 * up
        p.bend("body", -7 + 3 * up, 2 * side)
        p.bend("chest", -5 + 3 * up, 3 * side)
        p.foot("front.R", 0.004, 0.045)
        p.foot("front.L", -0.004, -0.040, 0, 6)
        p.foot("rear.L", 0, 0.030)
        p.move("neck1", 0, 0.012 * (1 - up), -0.030 * (1 - up))
        p.bend("neck1", -52 + 30 * up, 6 * side)
        p.bend("neck2", -26 + 18 * up, 9 * side)
        p.bend("head", 24 - 2 * up, 12 * side, 6 * side)
        nose_to(m, p, 0.415 + 0.030 * abs(side) + 0.004 * puff + 0.03 * up, 0.030 + 0.003 * puff + 0.150 * up)
        p.ears(4 + 14 * up - 30 * flick(t, 1.8, long=0.24), -4 + 12 * up, "R")
        p.ears(4 + 14 * up - 30 * flick(t, 3.3, long=0.24), -4 + 12 * up, "L")
        tail(p, 8 + 4 * up, -5 * side, -1, 4, tau * 3 * t / long)
        p.blink(flick(t, 1.2, 3.5, long=0.18))
        return p

    def pounce(t):
        """Listens, crouches, wiggles; up in a high arc and down nose first; digs with the brush in the air; looks up."""
        p = Pose()
        off, land, _ = POUNCE
        air = np.clip((t - off) / (land - off), 0, 1)
        high = flow(t, [(-0.2, 0), (0.0, -0.004), (0.30, -0.098), (0.70, -0.102), (0.82, -0.05), (off, 0.045), (1.08, 0.36),
            (1.25, 0.50), (1.42, 0.40), (land, 0.075), (1.74, -0.030), (1.90, -0.052), (2.35, -0.050), (2.62, -0.010),
            (2.9, 0), (3.1, 0)])
        nose = flow(t, [(-0.2, 0), (0.0, 0), (0.30, -4), (0.70, -3), (0.82, 14), (off, 36), (1.08, 34), (1.25, 8),
            (1.42, -34), (land, -56), (1.74, -34), (1.90, -12), (2.35, -9), (2.62, -1), (2.9, 0), (3.1, 0)])
        ahead = flow(t, [(-0.2, 0), (0.0, 0), (0.30, -0.030), (0.70, -0.036), (0.82, 0.01), (off, 0.085), (1.08, 0.06),
            (1.42, 0.0), (land, -0.03), (1.90, 0.020), (2.62, 0.004), (2.9, 0), (3.1, 0)])
        wiggle = float(ease(t, [(0.0, 0), (0.34, 1), (0.66, 1), (0.76, 0)])) * sin(tau * 3.6 * (t - 0.3))
        dig = float(ease(t, [(1.80, 0), (1.92, 1), (2.22, 1), (2.36, 0)]))
        p.move("body", 0.004 * wiggle, ahead, high)
        p.shrug = float(ease(t, [(0.0, 0), (0.30, 0.060), (0.68, 0.060), (0.84, 0), (1.70, 0), (1.90, 0.040), (2.35, 0.040),
            (2.62, 0)]))
        p.bend("body", nose)
        p.bend("hips", float(flow(t, [(-0.2, 0), (0, 0), (0.30, 9), (0.70, 10), (off, -14), (1.15, -8), (1.42, 16),
            (land, 14), (1.80, -4), (2.35, -6), (2.7, 0), (3.1, 0)])), 5 * wiggle, 3 * wiggle)
        down = float(ease(t, [(1.30, 0), (land, 1), (2.32, 1), (2.60, 0)]))
        p.bend("neck1", float(flow(t, [(-0.2, 0), (0, 4), (0.30, -16), (0.70, -18), (off, -26), (1.10, -34), (1.42, -30),
            (land, -20), (1.90, -52), (2.32, -52), (2.60, 6), (2.9, 2), (3.1, 0)])))
        p.bend("neck2", float(flow(t, [(-0.2, 0), (0, 2), (0.30, -4), (0.70, -6), (off, -14), (1.42, -10), (land, -4),
            (1.90, -26), (2.32, -26), (2.60, 4), (2.9, 0), (3.1, 0)])))
        p.bend("head", float(flow(t, [(-0.2, 0), (0, -6), (0.30, 16), (0.70, 14), (off, -8), (1.10, 2), (1.42, 10), (land, 6),
            (1.90, 16), (2.32, 16), (2.60, -8), (2.9, 0), (3.1, 0)])), 7 * dig * sin(tau * 3 * t), 0)
        if down > 0:
            low = Pose()
            low.turn, low.shift = dict(p.turn), dict(p.shift)
            nose_to(m, low, 0.36 + 0.02 * dig * sin(tau * 3 * t), 0.024)
            for bone in ("neck1", "neck2", "head"):
                a, b = np.array(p.turn[bone]), np.array(low.turn[bone])
                p.turn[bone] = tuple(a + (b - a) * down)
        shake = float(ease(t, [(2.40, 0), (2.50, 1), (2.70, 1), (2.85, 0)]))
        p.bend("head", 0, 0, 15 * shake * sin(tau * 6 * t))
        p.ears(float(ease(t, [(0, 14), (0.8, 16), (off, -10), (land, 0), (2.3, 0),
            (2.6, 14)])) - 16 * shake * sin(tau * 6 * t + 1), float(ease(t,
            [(0, 8), (0.8, 8), (off, -4), (2.3, -4), (2.6, 6)])))
        for name in ("rear.L", "rear.R"):
            lag = 0.02 if name[-1] == "R" else 0.0
            if t < off:
                p.foot(name, 0, 0, 0, float(ease(t, [(0.70, 0), (off, 44)])))
            else:
                keys = [(0.85, (0, 0, 40)), (off, (0.0, 0.0, 46)), (1.02, (-0.10, 0.20, 72)), (1.20, (-0.12, 0.42, 80)),
                    (1.42, (-0.10, 0.46, 60)), (land, (-0.06, 0.28, 40)), (1.76 + lag, (0.09, 0.0, 0)),
                    (1.95, (0.09, 0.0, 0))]
                y, z, heel = flow(t, keys) if t < 1.76 + lag else (float(ease(t,
                    [(2.45 + 4 * lag, 0.09), (2.68 + 4 * lag, 0.0)])), 0.030 * flick(t, 2.45 + 4 * lag, long=0.23), 0)
                p.foot(name, 0, y, max(z, 0), heel)
        for name in ("front.R", "front.L"):
            lag = 0.015 if name[-1] == "L" else 0.0
            if t < 0.74:
                p.foot(name, 0, 0, 0, 0)
            elif t < land:
                keys = [(0.70, (0, 0, 0)), (0.74, (0, 0, 8)), (off, (0.05, 0.20, 66)), (1.08, (0.06, 0.46, 84)),
                    (1.25, (0.08, 0.48, 76)), (1.42, (0.11, 0.27, 34)), (land, (0.055, 0.0, 0)), (1.70, (0.055, 0, 0))]
                p.foot(name, 0, *np.maximum(flow(t, keys), [-9, 0, -20]))
            else:
                scratch = dig * max(sin(tau * 4 * t + (pi if lag else 0)), 0)
                back = float(ease(t, [(2.38 + 6 * lag, 0.055), (2.60 + 6 * lag, 0.0)]))
                p.foot(name, 0, back - 0.035 * scratch, 0.030 * scratch + 0.030 * flick(t, 2.38 + 6 * lag, long=0.22),
                    26 * scratch)
        up = flow(t, [(-0.2, 3), (0, 3), (0.3, 12), (0.7, 14), (0.82, 24), (off, 34), (1.15, 26), (1.42, 34), (land, 52),
            (1.80, 66), (2.30, 60), (2.62, 12), (2.9, 3), (3.1, 3)])
        tail(p, up, 0, -2, 5 + 9 * dig, tau * 2.6 * t)
        p.bend("tail4", 0, 8 * abs(wiggle) * sin(tau * 4 * t))
        p.blink(max(flick(t, 2.5, long=0.2), 0.8 * float(ease(t, [(land - 0.12, 0), (land, 1), (1.85, 1), (2.0, 0)]))))
        return p

    def sit(t, long=6.4):
        """Upright, the brush round its feet, watching."""
        p = Pose()
        breath(p, t, long, 4)
        side = ease(t, [(0.0, 0.2), (1.0, 0.2), (1.5, 1.0), (2.9, 1.0), (3.6, -0.7), (5.2, -0.7), (6.0, 0.2)], long)
        tilt = ease(t, [(0.0, 0.0), (4.0, 0.0), (4.3, 1.0), (5.0, 1.0), (5.3, 0.0)], long)
        p.move("body", 0, -0.018, -0.128)
        p.bend("body", 40)
        p.bend("chest", 6)
        p.bend("neck1", -14, 7 * side)
        p.bend("neck2", -8, 11 * side)
        p.bend("head", -22 + 2 * sin(tau * 2 * t / long), 19 * side, 13 * tilt)
        for name in ("front.R", "front.L"):
            p.foot(name, -0.012 if name[-1] == "R" else 0.012, -0.050)
        for name in ("rear.R", "rear.L"):
            p.foot(name, 0.022 if name[-1] == "R" else -0.022, 0.135, hock=4)  # on its heels
        p.ears(12 - 30 * flick(t, 0.7, 5.6, long=0.25), 5, "R")
        p.ears(12 - 30 * flick(t, 3.2, long=0.25), 5, "L")
        # The brush lies on the ground, round the left side to the forefeet; its tip taps.
        tap = 0.22 * sin(tau * 2 * t / long) + 0.35 * flick(t, 2.0, 4.6, long=0.5)
        ends = [rig.pivot[f"tail{i}"] for i in range(1, 5)] + [np.array([0, -0.735, 0.236])]
        ways = [(-0.82, -0.46, -0.33), (-0.70, 0.70, 0.0), (-0.08, 1.0, 0.0), (0.44 - tap, 0.90, 0.02)]
        for i, way in enumerate(ways):
            p.aim(f"tail{i + 1}", ends[i + 1] - ends[i], way)
        p.blink(flick(t, 1.2, 3.4, 5.5, long=0.18))
        return p

    return {
        "idle": film(m, 5.6, idle, 15),
        "look": film(m, 6.0, look, 15),
        "walk": film(m, 0.48, trot, 40),
        "run": film(m, 0.38, gallop, 60),
        "graze": film(m, 6.4, sniff, 20),
        "jump": film(m, 2.9, pounce, 30, loop=False),
        "sit": film(m, 6.4, sit, 15),
    }


def make(folder, name):
    kind = {v: k for k, v in DEER.items()}.get(name)
    for far in (False, True):
        m = deer(kind, far) if kind else fox(far)
        m.save(folder, deer_clips(m, kind) if kind else fox_clips(m), DEER["doe"] if kind else name)
        if not far:
            m.paint.save(folder, name)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    cli.add_argument("folder", type=Path)
    cli.add_argument("--only", nargs="*", default=[*DEER.values(), "red_fox"])
    args = cli.parse_args()
    args.folder.mkdir(parents=True, exist_ok=True)
    with ProcessPoolExecutor() as pool:
        list(pool.map(make, [args.folder] * len(args.only), args.only))
