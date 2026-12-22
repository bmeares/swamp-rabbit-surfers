"""Clay, chisel and mould for the bronze statues (used by statues.py; numpy only).

How a figure is made here, in the order a foundry would do it:

1. Clay. Every garment, hand and lock of hair is a lump of `Clay`: balls, limbs, lofts and slabs joined with soft
   seams, with folds pressed in (`fold`), as a signed distance field. A `shell` is a thin sheet that lies on another
   lump and is cut out along a drawn outline (a lapel, a belt, a cuff), so its edge is crisp and it follows the body.
2. Mould. Each lump is meshed on its own fine grid (surface nets), pulled onto the exact surface, and everything that
   lies hidden inside another lump is thrown away, so no triangle is spent where nobody can look.
3. Chasing. All lumps together are thinned to a triangle budget (quadric edge collapse, faces and hands are kept
   finer). Corner normals come from the clay, not from the thinned mesh: a few thousand triangles shade like the
   original. The far model is the same clay thinned further.
4. Patina. Light that reaches a spot and how the surface curves there decide its colour: green settles in the folds,
   hands and weather rub the ridges to gold. It is baked in the vertex colours that bronze.gdshader reads.

UV.x is 1 on cast bronze and 0 on stone, UV.y is the polish, both as in December's Poinsett and McBee.
Everything is a pure function of the numbers in statues.py: same input, same bytes.
"""
import json
import struct

import numpy as np

UP = np.array([0., 1., 0.])


# ---------------------------------------------------------------- small helpers
def vec(*a):
    return np.array(a, float)


def unit(a):
    a = np.asarray(a, float)
    return a / max(np.linalg.norm(a), 1e-12)


def turn(axis, deg):
    """Rotation matrix about an axis (columns are the turned axes)."""
    x, y, z = unit(axis)
    a = np.radians(deg)
    c, s = np.cos(a), np.sin(a)
    k = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) * c + s * k + (1 - c) * np.outer([x, y, z], [x, y, z])


def frame(y, z):
    """Basis whose Y runs along y and whose Z leans towards z."""
    y = unit(y)
    x = np.cross(y, z)
    if np.linalg.norm(x) < 1e-6:
        x = np.cross(y, [1., 0, .01])
    x = unit(x)
    return np.stack([x, y, np.cross(x, y)], 1)


def smin(a, b, k):
    if k <= 0:
        return np.minimum(a, b)
    h = np.maximum(k - np.abs(a - b), 0.) / k
    return np.minimum(a, b) - h * h * k * .25


def smax(a, b, k):
    return -smin(-a, -b, k)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0., 1.)
    return t * t * (3 - 2 * t)


def linear(c):
    """'#rrggbb' (sRGB) to linear light, which is what glTF vertex colours and the shader expect."""
    if isinstance(c, str):
        c = c.lstrip('#')
        c = [int(c[i:i + 2], 16) / 255. for i in (0, 2, 4)]
        return np.array([x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c])
    return np.asarray(c, float)


def noise(P, size, seed=1):
    """Soft blotches, about -1..1, `size` metres across. Seeded, so always the same."""
    perm = np.random.Generator(np.random.PCG64(seed)).permutation(512)
    val = np.random.Generator(np.random.PCG64(seed + 99)).uniform(-1, 1, 512)
    q = np.asarray(P, float) / size + 100.37
    i = np.floor(q).astype(int)
    f = q - i
    f = f * f * (3 - 2 * f)
    out = np.zeros(len(q))
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                h = perm[(perm[(perm[(i[:, 0] + a) % 512] + i[:, 1] + b) % 512] + i[:, 2] + c) % 512]
                w = (f[:, 0] if a else 1 - f[:, 0]) * (f[:, 1] if b else 1 - f[:, 1]) * (f[:, 2] if c else 1 - f[:, 2])
                out += w * val[h]
    return out


def pchip(x, y, q):
    """Monotone cubic through (x, y): no overshoot between rings."""
    x = np.asarray(x, float)
    y = np.asarray(y, float)
    if len(x) == 2:
        return np.interp(q, x, y)
    h = np.diff(x)
    d = np.diff(y) / h
    m = np.zeros(len(x))
    same = d[:-1] * d[1:] > 0
    w1 = 2 * h[1:] + h[:-1]
    w2 = h[1:] + 2 * h[:-1]
    with np.errstate(divide='ignore', invalid='ignore'):
        inner = (w1 + w2) / (w1 / d[:-1] + w2 / d[1:])
    m[1:-1] = np.where(same, inner, 0.)
    m[0], m[-1] = d[0], d[-1]
    q = np.clip(q, x[0], x[-1])
    i = np.clip(np.searchsorted(x, q, side='right') - 1, 0, len(x) - 2)
    t = (q - x[i]) / h[i]
    t2, t3 = t * t, t * t * t
    return (2 * t3 - 3 * t2 + 1) * y[i] + (t3 - 2 * t2 + t) * h[i] * m[i] + (3 * t2 - 2 * t3) * y[i + 1] + (t3 - t2) * h[i] * m[i + 1]


def spline(points, per=4):
    """Catmull-Rom through the points, `per` pieces between two of them. Returns points and their parameter 0..n-1."""
    p = np.asarray(points, float)
    n = len(p)
    if n == 2 or per == 1:
        t = np.linspace(0, n - 1, (n - 1) * per + 1)
        i = np.minimum(t.astype(int), n - 2)
        f = (t - i)[:, None]
        return p[i] * (1 - f) + p[i + 1] * f, t
    ext = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out, ts = [], []
    for j in range(n - 1):
        a, b, c, d = ext[j:j + 4]
        for i in range(per):
            t = i / per
            out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
            ts.append(j + t)
    out.append(p[-1])
    ts.append(n - 1.)
    return np.array(out), np.array(ts)


# ------------------------------------------------------------------ clay
class Ball:
    """Ellipsoid, turned by `rot`."""

    def __init__(self, at, r, rot=None):
        self.c = np.asarray(at, float)
        self.s = np.broadcast_to(np.asarray(r, float), (3,)).copy()
        self.m = np.eye(3) if rot is None else rot
        self.r = self.s.max()

    def __call__(self, P):
        q = (P - self.c) @ self.m / self.s
        k0 = np.sqrt((q * q).sum(1))
        k1 = np.sqrt(((q / self.s) ** 2).sum(1))
        return np.where(k0 < 1e-6, -self.s.min(), k0 * (k0 - 1) / np.maximum(k1, 1e-9))


class Limb:
    """Round tube along a spline with a radius at every point. `flat` = (axis, factor) squeezes the section."""

    def __init__(self, points, radii, per=4, flat=None):
        q, t = spline(points, per)
        rr = pchip(np.arange(len(points)), np.broadcast_to(np.asarray(radii, float), (len(points),)), t)
        self.q, self.rr, self.flat = q, rr, None
        if flat is not None:
            ax, f = unit(flat[0]), flat[1]
            self.flat = np.eye(3) + (1 / f - 1) * np.outer(ax, ax)
            self.f = f
            self.o = q[0]
            self.qs = (q - self.o) @ self.flat
        self.c = (q.min(0) + q.max(0)) / 2
        self.r = (np.linalg.norm(q - self.c, axis=1) + rr).max()

    def __call__(self, P):
        q = self.q
        if self.flat is not None:
            P = (P - self.o) @ self.flat
            q = self.qs
        best = np.full(len(P), 1e9)
        for a, b, ra, rb in zip(q[:-1], q[1:], self.rr[:-1], self.rr[1:]):
            ab = b - a
            w = P - a
            t = np.clip((w @ ab) / max(ab @ ab, 1e-12), 0, 1)
            w = w - t[:, None] * ab
            best = np.minimum(best, np.sqrt((w * w).sum(1)) - (ra + (rb - ra) * t))
        return best if self.flat is None else best * (.5 + .5 * self.f)


class Loft:
    """Stack of oval sections [y, half width, half depth, z offset, x offset, twist degrees] in the frame (at, rot).
    `power` 2 is an ellipse, larger is boxier. `lip` rounds the two ends. `pleats` = (count, depth at the bottom, depth
    at the top, turn): soft upright waves, for a skirt."""

    def __init__(self, rings, at=(0, 0, 0), rot=None, power=2., lip=.02, pleats=None):
        self.pleats = pleats
        g = np.array([list(r) + [0.] * (6 - len(r)) for r in rings], float)
        self.y0, self.y1 = g[0, 0], g[-1, 0]
        self.t = np.linspace(self.y0, self.y1, 240)
        self.k = [pchip(g[:, 0], g[:, i], self.t) for i in range(1, 6)]
        self.dk = [np.gradient(k, self.t) for k in self.k]
        self.at = np.asarray(at, float)
        self.m = np.eye(3) if rot is None else rot
        self.p, self.lip = power, lip
        ym = (self.y0 + self.y1) / 2
        self.c = self.at + self.m @ vec(self.k[3].mean(), ym, self.k[2].mean())
        ext = np.sqrt((np.abs(self.k[0]) + np.abs(self.k[3] - self.k[3].mean())) ** 2 + (self.k[1] + np.abs(self.k[2] - self.k[2].mean())) ** 2 + (self.t - ym) ** 2)
        self.r = ext.max() * 1.05

    def __call__(self, P):
        q = (P - self.at) @ self.m
        y = np.clip(q[:, 1], self.y0, self.y1)
        a, b, cz, cx, tw = (np.interp(y, self.t, k) for k in self.k)
        da, db, dz, dx, _ = (np.interp(y, self.t, k) for k in self.dk)
        x, z = q[:, 0] - cx, q[:, 2] - cz
        if np.any(self.k[4]):
            th = np.radians(tw)
            c, s = np.cos(th), np.sin(th)
            x, z = c * x - s * z, s * x + c * z
        p = self.p
        u, w = np.abs(x) / a, np.abs(z) / b
        k0 = np.maximum((u ** p + w ** p) ** (1 / p), 1e-5)
        gu = (u / k0) ** (p - 1)
        gw = (w / k0) ** (p - 1)
        gx, gz = gu / a * np.sign(x), gw / b * np.sign(z)
        gy = -(gu * u * da / a + gw * w * db / b) - gx * dx - gz * dz
        if self.pleats:
            n, d0, d1, ph = self.pleats
            f = (y - self.y0) / (self.y1 - self.y0)
            th = n * np.arctan2(w * np.sign(z), u * np.sign(x)) + ph + 1.1 * np.sin(f * 2.4)
            depth = d0 + (d1 - d0) * f
            wave = 1 + depth * (np.cos(th) + .28 * np.cos(2 * th))
            side = (k0 / wave - 1) / np.sqrt(gx * gx + gz * gz + gy * gy + (depth * n * np.sin(th)) ** 2 * (gx * gx + gz * gz) + 1e-9)
        else:
            side = (k0 - 1) / np.sqrt(gx * gx + gz * gz + gy * gy + 1e-9)
        side = np.maximum(side, -np.minimum(a, b))
        return smax(smax(side, q[:, 1] - self.y1, self.lip), self.y0 - q[:, 1], self.lip)


class Slab:
    """Box with rounded edges."""

    def __init__(self, at, half, rot=None, edge=.01):
        self.c = np.asarray(at, float)
        self.h = np.asarray(half, float)
        self.m = np.eye(3) if rot is None else rot
        self.e = edge
        self.r = np.linalg.norm(self.h)

    def __call__(self, P):
        q = np.abs((P - self.c) @ self.m) - self.h + self.e
        out = np.maximum(q, 0)
        return np.sqrt((out * out).sum(1)) + np.minimum(q.max(1), 0) - self.e


class Clay:
    """A lump: every add is joined to what is there with a soft seam `k` (metres)."""

    def __init__(self, k=.03):
        self.k = k
        self.ops = []
        self.lo = np.full(3, 1e9)
        self.hi = np.full(3, -1e9)

    @property
    def c(self):
        return (self.lo + self.hi) / 2

    @property
    def r(self):
        return float(np.linalg.norm(self.hi - self.lo) / 2)

    def _grow(self, c, r):
        self.lo = np.minimum(self.lo, c - r)
        self.hi = np.maximum(self.hi, c + r)

    def add(self, prim, k=None):
        if self.ops and self.ops[-1][0] == 'fold':
            self.ops.append(('again',))
        self.ops.append(('add', prim, self.k if k is None else k))
        self._grow(prim.c, prim.r)
        return self

    def ball(self, at, r, rot=None, k=None):
        return self.add(Ball(at, r, rot), k)

    def limb(self, pts, radii, k=None, per=4, flat=None):
        return self.add(Limb(pts, radii, per, flat), k)

    def loft(self, rings, at=(0, 0, 0), rot=None, k=None, power=2., lip=.02, pleats=None):
        return self.add(Loft(rings, at, rot, power, lip, pleats), k)

    def slab(self, at, half, rot=None, edge=.01, k=None):
        return self.add(Slab(at, half, rot, edge), k)

    def cut(self, prim, k=.02):
        """Take a shape away."""
        self.ops.append(('cut', prim, k))
        return self

    def plane(self, at, n, k=.01):
        """Cut everything beyond a plane (n points at what goes away)."""
        n = unit(n)
        self.ops.append(('plane', (n, float(n @ np.asarray(at, float))), k))
        return self

    def fold(self, pts, w, h, per=4, ends=True):
        """A ridge (h > 0) or a valley (h < 0) along a curve; w is its half width. It fades out at its ends."""
        q, t = spline(pts, per)
        s = t / t[-1]
        amp = np.sin(np.pi * np.clip(s * .92 + .04, 0, 1)) ** .6 if ends else np.ones(len(s))
        c = (q.min(0) + q.max(0)) / 2
        self.ops.append(('fold', (q, amp * h, w), c, np.linalg.norm(q - c, axis=1).max() + 2.6 * w))
        return self

    def __call__(self, P):
        P = np.asarray(P, float)
        d = None
        press = None
        for op in self.ops:
            if op[0] == 'add':
                prim, k = op[1], op[2]
                if d is None:
                    d = prim(P)
                    continue
                far = np.sqrt(((P - prim.c) ** 2).sum(1)) - prim.r
                m = far < d + k
                if m.any():
                    d = d.copy() if d.base is not None else d
                    d[m] = smin(d[m], prim(P[m]), k)
            elif op[0] == 'fold':
                q, amp, w = op[1]
                m = ((P - op[2]) ** 2).sum(1) < op[3] ** 2
                if not m.any():
                    continue
                S = P[m]
                best = np.full(len(S), 1e9)
                a_at = np.zeros(len(S))
                for a, b, ha, hb in zip(q[:-1], q[1:], amp[:-1], amp[1:]):
                    ab = b - a
                    v = S - a
                    t = np.clip((v @ ab) / max(ab @ ab, 1e-12), 0, 1)
                    v = v - t[:, None] * ab
                    e = (v * v).sum(1)
                    n = e < best
                    best = np.where(n, e, best)
                    a_at = np.where(n, ha + (hb - ha) * t, a_at)
                if press is None:
                    press = np.zeros(len(P))
                press[m] += a_at * np.exp(-best / (w * w))
            elif op[0] == 'again':
                if press is not None:
                    d = d - press
                    press = None
            elif op[0] == 'cut':
                if press is not None:
                    d, press = d - press, None
                d = smax(d, -op[1](P), op[2])
            elif op[0] == 'plane':
                if press is not None:
                    d, press = d - press, None
                n, o = op[1]
                d = smax(d, P @ n - o, op[2])
        return d if press is None else d - press


class Posed:
    """A lump modelled in its own frame (a head, a hand), put in place."""

    def __init__(self, clay, at=(0, 0, 0), rot=None, size=1.):
        self.clay, self.at, self.m, self.size = clay, np.asarray(at, float), np.eye(3) if rot is None else rot, size
        c = np.array([[(clay.lo, clay.hi)[i][0], (clay.lo, clay.hi)[j][1], (clay.lo, clay.hi)[k][2]] for i in (0, 1) for j in (0, 1) for k in (0, 1)])
        c = c * size @ self.m.T + self.at
        self.lo, self.hi = c.min(0), c.max(0)

    def __call__(self, P):
        return self.clay((np.asarray(P, float) - self.at) @ self.m / self.size) * self.size

    def out(self, p):
        return np.asarray(p, float) * self.size @ self.m.T + self.at


def front(f, x, y, z0=-.6, z1=.3, n=(0, 0, 1)):
    """First point of the surface that a ray meets, coming from the front (or along n) at (x, y)."""
    n = unit(n)
    t = np.linspace(z0, z1, 181)
    P = np.array([x, y, 0.]) + t[:, None] * n
    d = f(P)
    k = np.nonzero(d < 0)[0]
    if not len(k):
        return P[int(np.argmin(d))]
    a, b = t[max(k[0] - 1, 0)], t[k[0]]
    for _ in range(22):
        m = (a + b) / 2
        if f((np.array([x, y, 0.]) + m * n)[None])[0] < 0:
            b = m
        else:
            a = m
    return np.array([x, y, 0.]) + b * n


def scalp(f, y, phi, out=0.):
    """Point of a head at height y, phi degrees round from the face (0) over his right side (90) to the back (180)."""
    a = np.radians(phi)
    n = np.array([np.sin(a), 0., -np.cos(a)])
    t = np.linspace(.6, 0., 121)
    d = f(np.array([0., y, 0.]) + t[:, None] * n)
    k = np.nonzero(d < 0)[0]
    if not len(k):
        return np.array([0., y, 0.]) + n * out
    a0, a1 = t[max(k[0] - 1, 0)], t[k[0]]
    for _ in range(18):
        m = (a0 + a1) / 2
        if f((np.array([0., y, 0.]) + m * n)[None])[0] < 0:
            a1 = m
        else:
            a0 = m
    return np.array([0., y, 0.]) + n * (a1 + out)


def dome(f, az, el, out=0., centre=(0, .05, .01)):
    """Point of a head in the direction (az round from the face, el up from the ears), degrees."""
    a, b = np.radians(az), np.radians(el)
    n = np.array([np.sin(a) * np.cos(b), np.sin(b), -np.cos(a) * np.cos(b)])
    c = np.asarray(centre, float)
    lo, hi = 0., .6
    for _ in range(24):
        m = (lo + hi) / 2
        if f((c + m * n)[None])[0] < 0:
            lo = m
        else:
            hi = m
    return c + n * (lo + out)


def outline(P, poly, origin=(0, 0, 0), right=(1, 0, 0), up=(0, 1, 0)):
    """Signed distance to a drawn outline, seen along the third axis (negative inside)."""
    poly = np.asarray(poly, float)
    q = P - np.asarray(origin, float)
    u, v = q @ np.asarray(right, float), q @ np.asarray(up, float)
    d = np.full(len(P), 1e9)
    inside = np.zeros(len(P), bool)
    for i in range(len(poly)):
        a, b = poly[i], poly[(i + 1) % len(poly)]
        e = b - a
        wu, wv = u - a[0], v - a[1]
        t = np.clip((wu * e[0] + wv * e[1]) / max(e @ e, 1e-12), 0, 1)
        du, dv = wu - e[0] * t, wv - e[1] * t
        d = np.minimum(d, du * du + dv * dv)
        cond = (a[1] > v) != (b[1] > v)
        if cond.any() and abs(b[1] - a[1]) > 1e-12:
            inside ^= cond & (u < (b[0] - a[0]) * (v - a[1]) / (b[1] - a[1]) + a[0])
    d = np.sqrt(d)
    return np.where(inside, -d, d)


def shell(base, region, out=.01, inn=.016, k=.004):
    """A sheet lying on `base`, `out` thick, cut along `region` (a function, negative inside)."""
    def f(P):
        d = base(P)
        return smax(smax(d - out, -(d + inn), k), region(P), k)
    return f


def opening(base, region, depth=.035, k=.006):
    """`base` with a drawn shape taken out of its skin, `depth` deep."""
    def f(P):
        d = base(P)
        return smax(d, -np.maximum(region(P), -(d + depth)), k)
    return f


def drawn(poly, zmax=.03, lift=0.):
    """Region for shells and openings: an outline seen from the front, on the front half only."""
    return lambda P: np.maximum(outline(P, poly), P[:, 2] - zmax)


def both(poly):
    """The outline and its mirror image."""
    return [[(x, y) for x, y in poly], [(-x, y) for x, y in poly]]


# ------------------------------------------------------------------ mould
def _grid(f, lo, hi, h, block=6):
    lo = np.asarray(lo, float) - 2 * h
    n = np.ceil((np.asarray(hi, float) + 2 * h - lo) / h).astype(int) + 1
    nb = -(-n // block)
    c = np.stack(np.meshgrid(*[np.arange(k) for k in nb], indexing='ij'), -1).reshape(-1, 3)
    cd = f(lo + (c * block + (block - 1) / 2) * h)
    reach = h * block * .5 * 3 ** .5
    near = np.abs(cd) < reach * 1.35 + .012
    G = np.empty(nb * block)
    G[:] = np.repeat(np.repeat(np.repeat(cd.reshape(nb), block, 0), block, 1), block, 2)
    o = np.stack(np.meshgrid(*[np.arange(block)] * 3, indexing='ij'), -1).reshape(-1, 3)
    cells = c[near]
    if len(cells):
        idx = (cells[:, None] * block + o[None]).reshape(-1, 3)
        val = np.empty(len(idx))
        for i in range(0, len(idx), 400000):
            val[i:i + 400000] = f(lo + idx[i:i + 400000] * h)
        G[idx[:, 0], idx[:, 1], idx[:, 2]] = val
    return G, lo


def _nets(G, lo, h):
    S = G < 0
    cnt = np.zeros([k - 1 for k in G.shape], np.int8)
    corners = [(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
    X, Y, Z = G.shape
    cut = lambda A, i, j, k: A[i:X - 1 + i, j:Y - 1 + j, k:Z - 1 + k]
    for c in corners:
        cnt += cut(S, *c)
    mixed = (cnt > 0) & (cnt < 8)
    cell = np.stack(np.nonzero(mixed), 1)
    idx = np.full(mixed.shape, -1, np.int64)
    idx[mixed] = np.arange(len(cell))
    pos = np.zeros((len(cell), 3))
    num = np.zeros(len(cell))
    for ax in range(3):
        for a in (0, 1):
            for b in (0, 1):
                o0 = [a, b]
                o0.insert(ax, 0)
                o1 = [a, b]
                o1.insert(ax, 1)
                g0 = G[tuple((cell + o0).T)]
                g1 = G[tuple((cell + o1).T)]
                hit = (g0 < 0) != (g1 < 0)
                t = np.where(hit, g0 / np.where(hit, g0 - g1, 1), 0)
                p = np.array(o0, float) + np.eye(3)[ax] * t[:, None]
                pos[hit] += p[hit]
                num[hit] += 1
    V = lo + (cell + pos / num[:, None]) * h
    quads = []
    for ax in range(3):
        s0 = S.take(range(0, S.shape[ax] - 1), ax)
        s1 = S.take(range(1, S.shape[ax]), ax)
        e = np.stack(np.nonzero(s0 != s1), 1)
        b, c = (ax + 1) % 3, (ax + 2) % 3
        ok = (e[:, b] > 0) & (e[:, c] > 0) & (e[:, b] < S.shape[b] - 1) & (e[:, c] < S.shape[c] - 1)
        e = e[ok]
        inside = S[tuple(e.T)]
        q = []
        for db, dc in ((-1, -1), (0, -1), (0, 0), (-1, 0)):
            k = e.copy()
            k[:, b] += db
            k[:, c] += dc
            q.append(idx[tuple(k.T)])
        q = np.stack(q, 1)
        q[~inside] = q[~inside][:, ::-1]
        quads.append(q)
    Q = np.vstack(quads)
    d0 = ((V[Q[:, 0]] - V[Q[:, 2]]) ** 2).sum(1)
    d1 = ((V[Q[:, 1]] - V[Q[:, 3]]) ** 2).sum(1)
    a = d0 <= d1
    F = np.where(a[:, None], Q[:, [0, 1, 2]], Q[:, [0, 1, 3]])
    F2 = np.where(a[:, None], Q[:, [0, 2, 3]], Q[:, [1, 2, 3]])
    return V, np.vstack([F, F2])


def gradient(f, P, e):
    g = np.empty((len(P), 3))
    for i in range(3):
        o = np.zeros(3)
        o[i] = e
        g[:, i] = f(P + o) - f(P - o)
    return g / (2 * e)


def cast(f, lo, hi, h):
    """Mesh of the surface f = 0 with its corners exactly on it."""
    G, lo = _grid(f, lo, hi, h)
    V, F = _nets(G, lo, h)
    start = V.copy()
    for _ in range(3):
        d = f(V)
        g = gradient(f, V, h * .3)
        V = V - (np.clip(d, -h, h) / np.maximum((g * g).sum(1), .2))[:, None] * g
    off = V - start
    far = np.linalg.norm(off, axis=1)
    V = start + off * np.minimum(1, h * .8 / np.maximum(far, 1e-9))[:, None]
    return V, F


# ------------------------------------------------------------------ chasing
def thin(V, F, W, target, even=6e-4):
    """Quadric edge collapse in rounds of independent edges. W: importance per vertex. Returns V, F, source index."""
    n = len(V)
    V = V.copy()
    F = F.copy()
    tri = V[F]
    cr = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    ar = np.linalg.norm(cr, axis=1)
    N = cr / np.maximum(ar, 1e-15)[:, None]
    w = ar * .5 * W[F].mean(1)
    off = -(N * tri[:, 0]).sum(1)
    QA = np.zeros((n, 3, 3))
    QB = np.zeros((n, 3))
    QC = np.zeros(n)

    def put(ids, A, B, C):
        for i in range(3):
            QB[:, i] += np.bincount(ids, B[:, i], n)
            for j in range(3):
                QA[:, i, j] += np.bincount(ids, A[:, i, j], n)
        QC[:] += np.bincount(ids, C, n)

    fa = N[:, :, None] * N[:, None, :] * w[:, None, None]
    fb = N * (off * w)[:, None]
    fc = off * off * w
    iso = np.eye(3)[None] * (w * even)[:, None, None]
    for c in range(3):
        put(F[:, c], fa, fb, fc)
        p = V[F[:, c]]
        put(F[:, c], iso, -p * (w * even)[:, None], (p * p).sum(1) * w * even)
    # open rims (they end inside another lump) keep their place
    e = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]])
    fi = np.tile(np.arange(len(F)), 3)
    key = np.minimum(e[:, 0], e[:, 1]) * n + np.maximum(e[:, 0], e[:, 1])
    _, inv, cnt = np.unique(key, return_inverse=True, return_counts=True)
    rim = cnt[inv] == 1
    if rim.any():
        a, b = V[e[rim, 0]], V[e[rim, 1]]
        d = b - a
        m = np.cross(d, N[fi[rim]])
        L = np.linalg.norm(m, axis=1)
        m /= np.maximum(L, 1e-12)[:, None]
        o = -(m * a).sum(1)
        ww = L * L * 1.5 * W[e[rim, 0]]
        A = m[:, :, None] * m[:, None, :] * ww[:, None, None]
        for c in range(2):
            put(e[rim, c], A, m * (o * ww)[:, None], o * o * ww)
    ver = np.zeros(n, np.int64)                     # how often the surroundings of a corner have changed
    bad_key, bad_ver = np.empty(0, np.int64), np.empty(0, np.int64)
    idle = 0
    while len(F) > target and idle < 4:
        e = np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), axis=1)
        key, first, cnt = np.unique(e[:, 0] * n + e[:, 1], return_index=True, return_counts=True)
        E = e[first]
        u, v = E[:, 0], E[:, 1]
        rimv = np.zeros(n, bool)
        rimv[E[cnt == 1].ravel()] = True
        knot = np.zeros(n, bool)
        knot[E[cnt > 2].ravel()] = True
        A = QA[u] + QA[v]
        B = QB[u] + QB[v]
        C = QC[u] + QC[v]
        mid = (V[u] + V[v]) / 2
        eps = 2e-3 * (A[:, 0, 0] + A[:, 1, 1] + A[:, 2, 2]) + 1e-15
        x = np.linalg.solve(A + eps[:, None, None] * np.eye(3), (-B + eps[:, None] * mid)[..., None])[..., 0]
        L = np.linalg.norm(V[u] - V[v], axis=1)
        wild = np.linalg.norm(x - mid, axis=1) > L
        x[wild] = mid[wild]
        cost = np.einsum('ni,nij,nj->n', x, A, x) + 2 * (B * x).sum(1) + C
        cost = np.maximum(cost, 0) + 1e-14 * L
        cost[knot[u] | knot[v]] = np.inf
        cost[rimv[u] & rimv[v] & (cnt != 1)] = np.inf
        # edges that could not go and whose surroundings are still the same
        if len(bad_key):
            o = np.argsort(bad_key, kind='stable')
            bad_key, bad_ver = bad_key[o], bad_ver[o]
            last = np.searchsorted(bad_key, key, side='right') - 1
            hit = (last >= 0) & (bad_key[np.maximum(last, 0)] == key) & (bad_ver[np.maximum(last, 0)] == ver[u] + ver[v])
            cost[hit] = np.inf
        order = np.argsort(cost, kind='stable')
        rank = np.empty(len(E), np.int64)
        rank[order] = np.arange(len(E))
        cand = (rank < (max(int(.18 * len(E)), 60) if idle == 0 else len(E))) & np.isfinite(cost)
        big = len(E) + 5
        # cheapest edges first, none next to another one: a few passes come close to picking them one by one
        chosen = []
        for _ in range(10):
            if not cand.any():
                break
            vm = np.full(n, big)
            np.minimum.at(vm, u[cand], rank[cand])
            np.minimum.at(vm, v[cand], rank[cand])
            vm2 = vm.copy()
            np.minimum.at(vm2, u, vm[v])
            np.minimum.at(vm2, v, vm[u])
            s = np.nonzero(cand & (vm2[u] == rank) & (vm2[v] == rank))[0]
            if not len(s):
                break
            chosen.append(s)
            m = np.zeros(n, bool)
            m[u[s]] = m[v[s]] = True
            near = m.copy()
            near[u[m[v]]] = True
            near[v[m[u]]] = True
            cand &= ~(near[u] | near[v])
        sel = np.concatenate(chosen) if chosen else np.empty(0, np.int64)
        fail = []
        if len(sel):
            # link condition: the two ends share exactly the corners of the faces on the edge
            nb = np.concatenate([np.stack([u, v], 1), np.stack([v, u], 1)])
            nb = nb[np.lexsort((nb[:, 1], nb[:, 0]))]
            start = np.searchsorted(nb[:, 0], np.arange(n + 1))
            deg = start[u[sel] + 1] - start[u[sel]]
            own = np.repeat(np.arange(len(sel)), deg)
            at = np.arange(deg.sum()) - np.repeat(np.cumsum(deg) - deg, deg) + np.repeat(start[u[sel]], deg)
            wv, vv = nb[at, 1], v[sel][own]
            kk = np.minimum(wv, vv) * n + np.maximum(wv, vv)
            pos = np.minimum(np.searchsorted(key, kk), len(key) - 1)
            bad = np.bincount(own, key[pos] == kk, len(sel)) != cnt[sel]
            fail.append(sel[bad])
            sel = sel[~bad]
        if len(sel):
            sel = sel[np.argsort(rank[sel])][:max(1, -(-(len(F) - target) // 2))]
            owner = np.full(n, -1)
            owner[u[sel]] = np.arange(len(sel))
            owner[v[sel]] = np.arange(len(sel))
            of = owner[F].max(1)
            touched = np.nonzero(of >= 0)[0]
            V2 = V.copy()
            V2[u[sel]] = x[sel]
            V2[v[sel]] = x[sel]
            T = F[touched]
            stays = (owner[T] == of[touched][:, None]).sum(1) == 1
            T, own = T[stays], of[touched][stays]
            a0, a1 = V[T], V2[T]
            c0 = np.cross(a0[:, 1] - a0[:, 0], a0[:, 2] - a0[:, 0])
            c1 = np.cross(a1[:, 1] - a1[:, 0], a1[:, 2] - a1[:, 0])
            l0, l1 = np.linalg.norm(c0, axis=1), np.linalg.norm(c1, axis=1)
            cosang = (c0 * c1).sum(1) / np.maximum(l0 * l1, 1e-18)
            per = sum(((a1[:, i] - a1[:, (i + 1) % 3]) ** 2).sum(1) for i in range(3))
            per0 = sum(((a0[:, i] - a0[:, (i + 1) % 3]) ** 2).sum(1) for i in range(3))
            q1 = 3.4641 * l1 / np.maximum(per, 1e-18)
            q0 = 3.4641 * l0 / np.maximum(per0, 1e-18)
            wrong = (cosang < .3) | ((q1 < .08) & (q1 < q0))
            badsel = np.zeros(len(sel), bool)
            badsel[own[wrong]] = True
            fail.append(sel[badsel])
            sel = sel[~badsel]
        if fail:
            f = np.concatenate(fail)
            bad_key = np.concatenate([bad_key, key[f]])
            bad_ver = np.concatenate([bad_ver, ver[u[f]] + ver[v[f]]])
        if not len(sel):
            idle = 0 if fail and len(np.concatenate(fail)) else idle + 1
            continue
        idle = 0
        uu, vv = u[sel], v[sel]
        V[uu] = x[sel]
        QA[uu] += QA[vv]
        QB[uu] += QB[vv]
        QC[uu] += QC[vv]
        re = np.arange(n)
        re[vv] = uu
        m = np.zeros(n, bool)
        m[uu] = True
        F = re[F]
        F = F[(F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])]
        ver[np.unique(F[m[F].any(1)])] += 1
    alive = np.arange(n)
    used = np.unique(F)
    new = np.full(n, -1)
    new[used] = np.arange(len(used))
    return V[used], new[F], alive[used]


# ------------------------------------------------------------------ the figure
class Part:
    def __init__(self, name, f, lo, hi, colour, h=.01, weight=1., shine=.83, small=False, grit=0., touch=(), green=1., soft=.006, hides=True):
        self.name, self.f, self.lo, self.hi, self.h = name, f, np.asarray(lo, float), np.asarray(hi, float), h
        self.colour, self.weight, self.shine, self.small = colour, weight, shine, small
        self.touch, self.green, self.soft, self.hides = touch, green, soft, hides


class Figure:
    """Lumps of clay that are cast together."""

    def __init__(self):
        self.parts = []
        self.solid = []     # further things that keep light away (seat, ground): functions

    def add(self, name, clay, colour, box=None, **kw):
        lo, hi = box if box is not None else (clay.lo, clay.hi)
        self.parts.append(Part(name, clay, lo, hi, colour, **kw))
        return clay

    def cast(self, target, low=False, finish=None, log=None):
        parts = [p for p in self.parts if not (low and p.small)]
        Vs, Fs, Ws, ids = [], [], [], []
        base = 0
        for i, p in enumerate(parts):
            V, F = cast(p.f, p.lo, p.hi, p.h * (1.7 if low else 1.))
            if not len(F):
                raise SystemExit('nothing to cast in ' + p.name)
            deep = np.zeros(len(V), bool)
            for j, q in enumerate(parts):
                if i == j or not q.hides:
                    continue
                m = ((V > q.lo - .01) & (V < q.hi + .01)).all(1)
                if m.any():
                    deep[m] |= q.f(V[m]) < -(.012 if low else .006)
            F = F[~deep[F].all(1)]
            used = np.unique(F)
            new = np.full(len(V), -1)
            new[used] = np.arange(len(used))
            V, F = V[used], new[F]
            w = p.weight(V) if callable(p.weight) else np.full(len(V), float(p.weight))
            Vs.append(V)
            Fs.append(F + base)
            Ws.append(w)
            ids.append(np.full(len(V), i))
            base += len(V)
        V, F, W, part = np.vstack(Vs), np.vstack(Fs), np.concatenate(Ws), np.concatenate(ids)
        raw = len(F)
        before = np.bincount(part[F[:, 0]], minlength=len(parts))
        V, F, src = thin(V, F, W, target)
        part = part[src]
        if log and '--parts' in __import__('sys').argv:
            for p, a, b in zip(parts, before, np.bincount(part[F[:, 0]], minlength=len(parts))):
                log('    %-18s %6d -> %5d' % (p.name, a, b))
        N = np.zeros_like(V)
        for i, p in enumerate(parts):
            m = part == i
            if not m.any():
                continue
            P = V[m]
            for _ in range(2):
                g = gradient(p.f, P, .002)
                P = P - (np.clip(p.f(P), -.006, .006) / np.maximum((g * g).sum(1), .3))[:, None] * g
            V[m] = P
            g = gradient(p.f, P, p.soft * (2 if low else 1))
            N[m] = g / np.maximum(np.linalg.norm(g, axis=1), 1e-9)[:, None]
        # where the clay's normal and the thinned faces disagree wholly (knife edges), trust the faces
        fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        vn = np.zeros_like(V)
        for c in range(3):
            np.add.at(vn, F[:, c], fn)
        vn /= np.maximum(np.linalg.norm(vn, axis=1), 1e-12)[:, None]
        dot = (vn * N).sum(1)
        mix = step(.25, .75, dot)[:, None]
        N = N * mix + vn * (1 - mix)
        N /= np.maximum(np.linalg.norm(N, axis=1), 1e-9)[:, None]
        light = self.light(V, N, parts)
        curve = self.curve(V, parts)
        C = np.zeros_like(V)
        U = np.zeros((len(V), 2))
        for i, p in enumerate(parts):
            m = part == i
            if m.any():
                C[m] = (finish or patina)(p, V[m], N[m], light[m], curve[m])
                U[m] = (1., p.shine)
        if log:
            log('  clay %d faces in %d lumps, cast %d' % (raw, len(parts), len(F)))
        return dict(pos=V, nrm=N, col=C, uv=U, idx=F)

    def field(self, P, parts):
        d = np.full(len(P), .4)
        for p in parts:
            m = ((P > p.lo - .02) & (P < p.hi + .02)).all(1)
            if m.any():
                d[m] = np.minimum(d[m], p.f(P[m]))
            o = np.maximum(np.maximum(p.lo - P, P - p.hi), 0)
            d = np.where(m, d, np.minimum(d, np.sqrt((o * o).sum(1)) + .02))
        for s in self.solid:
            d = np.minimum(d, s(P))
        return d

    def light(self, V, N, parts):
        """Share of open sky a spot sees, from a few steps along its normal."""
        occ = np.zeros(len(V))
        for r, w in ((.014, .22), (.032, .26), (.065, .24), (.12, .17), (.2, .11)):
            occ += w * np.clip((r - self.field(V + N * r, parts)) / r, 0, 1)
        return 1 - occ

    def curve(self, V, parts, e=.02):
        """Ridge (> 0) or valley (< 0), about -1..1."""
        s = -6 * self.field(V, parts)
        for i in range(3):
            for g in (-e, e):
                o = np.zeros(3)
                o[i] = g
                s = s + self.field(V + o, parts)
        return np.clip(s / (e * 2.), -1.5, 1.5)


GREEN = linear('5f8a78')
GOLD = linear('d8a760')


def patina(p, V, N, light, curve, green=.5, gold=.3, dark=.55, verdigris=GREEN, worn=GOLD):
    base = np.broadcast_to(linear(p.colour), V.shape).copy()
    shade = np.clip(1 - light, 0, 1)
    wob = .5 + .5 * np.sin(V[:, 0] * 23 + 2.1 * np.sin(V[:, 1] * 17)) * np.sin(V[:, 1] * 19 + V[:, 2] * 27)
    base *= (1 - dark * step(.12, .8, shade))[:, None]
    g = np.clip(step(.16, .62, shade) * (.75 + .5 * wob) + np.clip(-curve, 0, 1) * .5, 0, 1) * green * p.green
    base = base * (1 - g[:, None]) + verdigris * (.9 - .35 * shade[:, None]) * g[:, None]
    r = np.clip(curve - .12, 0, 1) * np.clip(light, 0, 1) * gold
    base = base * (1 - r[:, None]) + worn * r[:, None]
    return rub(p, V, light, base, worn)


def rub(p, V, light, base, worn=GOLD):
    """Places that many hands have polished: (point, radius, amount)."""
    for at, rad, amount in p.touch:
        t = (amount * step(1., .3, np.linalg.norm(V - np.asarray(at), axis=1) / rad) * (.55 + .45 * light))[:, None]
        base = base * (1 - t) + worn * t
    return base


# ------------------------------------------------------------------ stone, brass and little things
class _Frame:
    def __init__(self, yard, at, m):
        self.yard, self.a, self.b = yard, at, m

    def __enter__(self):
        self.keep = self.yard.at, self.yard.m
        self.yard.at, self.yard.m = self.keep[1] @ self.a + self.keep[0], self.keep[1] @ self.b
        return self.yard

    def __exit__(self, *_):
        self.yard.at, self.yard.m = self.keep


class Yard:
    """Plain geometry with its own corners: bases, bricks, slats, letters, flowers."""

    def __init__(self):
        self.p, self.n, self.c, self.u, self.f = [], [], [], [], []
        self.count = 0
        self.at = np.zeros(3)
        self.m = np.eye(3)

    def put(self, P, N, F, colour, cast=0., shine=0.):
        P = np.asarray(P, float)
        N = np.asarray(N, float)
        F = np.asarray(F, int).reshape(-1, 3)
        P = P @ self.m.T + self.at
        N = N @ self.m.T
        fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
        back = (fn * N[F].sum(1)).sum(1) < 0
        F = F.copy()
        F[back] = F[back][:, ::-1]
        keep = np.linalg.norm(fn, axis=1) > 1e-10
        col = linear(colour)
        col = np.broadcast_to(col, P.shape) if col.ndim == 1 else col
        self.p.append(P)
        self.n.append(N)
        self.c.append(col)
        self.u.append(np.tile([float(cast), float(shine)], (len(P), 1)))
        self.f.append(F[keep] + self.count)
        self.count += len(P)
        return self

    def within(self, at, m=None):
        """`with yard.within(at, rot):` puts everything that follows in that frame."""
        return _Frame(self, np.asarray(at, float), np.eye(3) if m is None else m)

    @property
    def faces(self):
        return sum(len(f) for f in self.f)

    def mesh(self):
        return dict(pos=np.vstack(self.p), nrm=np.vstack(self.n), col=np.vstack(self.c), uv=np.vstack(self.u), idx=np.vstack(self.f))

    # a flat face, corners in order
    def face(self, pts, n, colour, cast=0., shine=0.):
        k = len(pts)
        return self.put(pts, np.tile(unit(n), (k, 1)), [(0, i, i + 1) for i in range(1, k - 1)], colour, cast, shine)

    def block(self, at, size, colour, rot=None, edge=.012, cast=0., shine=0., skip='', top=None):
        """Box with softened edges: broad faces are flat, edges catch the light. skip: faces nobody sees, of xXyYzZ."""
        h = np.asarray(size, float) / 2
        e = np.minimum(edge, h * .45)
        m = np.eye(3) if rot is None else rot
        P, N, ids = [], [], {}
        for ax in range(3):
            for s in (-1, 1):
                b, c = (ax + 1) % 3, (ax + 2) % 3
                for i in (-1, 1):
                    for j in (-1, 1):
                        q = np.zeros(3)
                        q[ax], q[b], q[c] = s * h[ax], i * (h[b] - e[b]), j * (h[c] - e[c])
                        k = np.zeros(3, int)
                        k[ax], k[b], k[c] = s, i, j
                        ids[(ax, *k)] = len(P)
                        P.append(q)
                        nn = np.zeros(3)
                        nn[ax] = s
                        N.append(nn)
        gone = {('xyz'.index(ch.lower()), 1 if ch.isupper() else -1) for ch in skip}
        F = []
        for ax in range(3):
            b, c = (ax + 1) % 3, (ax + 2) % 3
            for s in (-1, 1):
                k = lambda i, j: ids[(ax, *[{ax: s, b: i, c: j}[t] for t in range(3)])]
                if (ax, s) not in gone:
                    F += [(k(-1, -1), k(1, -1), k(1, 1)), (k(-1, -1), k(1, 1), k(-1, 1))]
            # edges along ax
            for i in (-1, 1):
                for j in (-1, 1):
                    if (b, i) in gone or (c, j) in gone:
                        continue
                    K = lambda t: {ax: t, b: i, c: j}
                    g = lambda f, t: ids[(f, *[K(t)[r] for r in range(3)])]
                    F += [(g(b, -1), g(b, 1), g(c, 1)), (g(b, -1), g(c, 1), g(c, -1))]
        for i in (-1, 1):
            for j in (-1, 1):
                for k in (-1, 1):
                    if (0, i) in gone or (1, j) in gone or (2, k) in gone:
                        continue
                    F.append((ids[(0, i, j, k)], ids[(1, i, j, k)], ids[(2, i, j, k)]))
        P, N = np.array(P) @ m.T + np.asarray(at, float), np.array(N) @ m.T
        col = linear(colour)
        if top is not None:
            col = np.tile(col, (len(P), 1))
            col[N[:, 1] > .9] = linear(top)
        used = np.unique(F)
        new = np.full(len(P), -1)
        new[used] = np.arange(len(used))
        return self.put(P[used], N[used], new[np.array(F)], col[used] if col.ndim == 2 else col, cast, shine)

    def prism(self, poly, y0, y1, colour, top=None, edge=.015, cast=0., shine=0., floor=False, smooth=False):
        """Upright block over an outline (x, z), counted either way round, with a softened top edge."""
        q = np.asarray(poly, float)
        a = (q[:, 0] * np.roll(q[:, 1], -1) - np.roll(q[:, 0], -1) * q[:, 1]).sum()
        if a > 0:
            q = q[::-1]
        k = len(q)
        d = np.roll(q, -1, 0) - q
        nn = np.stack([-d[:, 1], d[:, 0]], 1)
        nn /= np.linalg.norm(nn, axis=1)[:, None]
        prev = np.roll(nn, 1, 0)
        s = prev + nn
        s /= np.maximum((s * nn).sum(1), .3)[:, None]
        inn = q - s * edge
        lift = lambda p2, y: np.stack([p2[:, 0], np.full(len(p2), y), p2[:, 1]], 1)
        flat = np.stack([nn[:, 0], np.zeros(k), nn[:, 1]], 1)
        colour_top = colour if top is None else top
        if smooth:
            vn = np.stack([s[:, 0], np.zeros(k), s[:, 1]], 1)
            vn /= np.linalg.norm(vn, axis=1)[:, None]
            P = np.vstack([lift(q, y0), lift(q, y1 - edge), lift(inn, y1)])
            N = np.vstack([vn, vn, np.tile(UP, (k, 1))])
            F = []
            for i in range(k):
                j = (i + 1) % k
                F += [(i, j, k + j), (i, k + j, k + i), (k + i, k + j, 2 * k + j), (k + i, 2 * k + j, 2 * k + i)]
            col = np.vstack([np.tile(linear(colour), (2 * k, 1)), np.tile(linear(colour_top), (k, 1))])
            self.put(P, N, F, col, cast, shine)
        else:
            for i in range(k):
                j = (i + 1) % k
                P = np.vstack([lift(q[[i, j]], y0), lift(q[[i, j]], y1 - edge), lift(inn[[i, j]], y1)])
                N = np.vstack([np.tile(flat[i], (4, 1)), np.tile(UP, (2, 1))])
                col = np.vstack([np.tile(linear(colour), (4, 1)), np.tile(linear(colour_top), (2, 1))])
                self.put(P, N, [(0, 1, 3), (0, 3, 2), (2, 3, 5), (2, 5, 4)], col, cast, shine)
        self.put(lift(inn, y1), np.tile(UP, (k, 1)), ears(inn), colour_top, cast, shine)
        return self

    def egg(self, at, r, colour, rot=None, n=8, rings=4, cast=1., shine=.83, half=None):
        """Low ball. half: a direction; only the side towards it is kept."""
        m = np.eye(3) if rot is None else rot
        r = np.broadcast_to(np.asarray(r, float), (3,))
        P = [vec(0, 1, 0)]
        for i in range(1, rings):
            a = np.pi * i / rings
            for j in range(n):
                b = 2 * np.pi * (j + .5 * (i % 2)) / n
                P.append(vec(np.sin(a) * np.cos(b), np.cos(a), np.sin(a) * np.sin(b)))
        P.append(vec(0, -1, 0))
        P = np.array(P)
        F = []
        for j in range(n):
            F.append((0, 1 + j, 1 + (j + 1) % n))
            F.append((len(P) - 1, 1 + (rings - 2) * n + j, 1 + (rings - 2) * n + (j + 1) % n))
        for i in range(rings - 2):
            for j in range(n):
                a, b = 1 + i * n + j, 1 + i * n + (j + 1) % n
                c, d = a + n, b + n
                if i % 2 == 0:
                    F += [(a, b, c), (b, d, c)]
                else:
                    F += [(a, b, d), (a, d, c)]
        N = P / r
        N /= np.linalg.norm(N, axis=1)[:, None]
        Q = (P * r) @ m.T
        N = N @ m.T
        F = np.array(F)
        if half is not None:
            h = unit(half)
            F = F[(Q[F] @ h).max(1) > 1e-6]
        used = np.unique(F)
        new = np.full(len(Q), -1)
        new[used] = np.arange(len(used))
        return self.put(Q[used] + np.asarray(at, float), N[used], new[F], colour, cast, shine)

    def tube(self, pts, radii, colour, n=6, per=3, cast=1., shine=.83, flat=1., up=(0, 0, 1), caps=True):
        q, t = spline(pts, per)
        r = pchip(np.arange(len(pts)), np.broadcast_to(np.asarray(radii, float), (len(pts),)), t)
        P, N = [], []
        z = np.asarray(up, float)
        for i in range(len(q)):
            a = unit(q[min(i + 1, len(q) - 1)] - q[max(i - 1, 0)])
            x = np.cross(a, z)
            if np.linalg.norm(x) < 1e-4:
                x = np.cross(a, [1., .1, 0])
            x = unit(x)
            z = np.cross(x, a)
            for j in range(n):
                b = 2 * np.pi * j / n
                P.append(q[i] + x * np.cos(b) * r[i] + z * np.sin(b) * r[i] * flat)
                N.append(unit(x * np.cos(b) * flat + z * np.sin(b)))
        F = []
        for i in range(len(q) - 1):
            for j in range(n):
                a, b = i * n + j, i * n + (j + 1) % n
                F += [(a, b, b + n), (a, b + n, a + n)]
        self.put(P, N, F, colour, cast, shine)
        if caps:
            for i, s in ((0, -1), (len(q) - 1, 1)):
                if r[i] > .004:
                    a = unit(q[min(i + 1, len(q) - 1)] - q[max(i - 1, 0)]) * s
                    self.put(np.array(P[i * n:i * n + n]), np.tile(a, (n, 1)), [(0, j, j + 1) for j in range(1, n - 1)], colour, cast, shine)
        return self

    def drum(self, y0, y1, r, colour, top=None, n=32, edge=.02, cast=0., shine=0., hole=0., at=(0, 0), swell=0.):
        """Round step with a softened rim. hole: inner radius, when only a ring of its top shows."""
        a = np.arange(n) * 2 * np.pi / n
        ring = np.stack([np.cos(a), np.sin(a)], 1)
        o = np.asarray(at, float)
        P = lambda rad, y: np.stack([ring[:, 0] * rad + o[0], np.full(n, y), ring[:, 1] * rad + o[1]], 1)
        side = np.stack([ring[:, 0], np.zeros(n), ring[:, 1]], 1)
        ups = np.tile(UP, (n, 1))
        ct = linear(colour if top is None else top)
        q = np.vstack([P(r + swell, y0), P(r, y1 - edge), P(r - edge, y1), P(hole, y1) if hole else P(0, y1)[:1]])
        nn = np.vstack([side, side, ups, ups if hole else ups[:1]])
        col = np.vstack([np.tile(linear(colour), (2 * n, 1)), np.tile(ct, (n + (n if hole else 1), 1))])
        F = []
        for i in range(n):
            j = (i + 1) % n
            F += [(i, j, n + j), (i, n + j, n + i), (n + i, n + j, 2 * n + j), (n + i, 2 * n + j, 2 * n + i)]
            F += [(2 * n + i, 2 * n + j, 3 * n + j), (2 * n + i, 3 * n + j, 3 * n + i)] if hole else [(2 * n + i, 2 * n + j, 3 * n)]
        return self.put(q, nn, F, col, cast, shine)


def pillow(yard, corners, n, colour, bulge=.35, cast=0., shine=0.):
    """One brick face: two triangles whose corner normals lean outwards, so it shades like a soft-edged brick."""
    c = np.asarray(corners, float)
    mid = c.mean(0)
    N = np.array([unit(unit(n) + bulge * unit(p - mid)) for p in c])
    return yard.put(c, N, [(0, 1, 2), (0, 2, 3)], colour, cast, shine)


def blossom(yard, at, n, r, petal, heart='f2c14e', petals=5, spin=0.):
    """A flat flower with round petals and a raised heart, facing n."""
    m = frame(unit(n), (0, .2, 1))
    k = petals * 2
    a = np.arange(k) * 2 * np.pi / k + spin
    rad = np.where(np.arange(k) % 2 == 0, r, r * .66)
    P = np.vstack([[0, 0, 0], np.stack([np.cos(a) * rad, np.where(np.arange(k) % 2 == 0, r * .22, r * .05), np.sin(a) * rad], 1)]) @ m.T + np.asarray(at, float)
    N = np.array([unit(m[:, 1] + .45 * unit(p - P[0])) if i else m[:, 1] for i, p in enumerate(P)])
    c = linear(petal)
    col = np.vstack([c * .62, np.where((np.arange(k) % 2 == 0)[:, None], c * 1.08, c * .8)])
    yard.put(P, N, [(0, 1 + i, 1 + (i + 1) % k) for i in range(k)], col)
    b = np.arange(5) * 2 * np.pi / 5 + spin
    q = np.stack([np.cos(b) * r * .3, np.full(5, r * .2), np.sin(b) * r * .3], 1) @ m.T + np.asarray(at, float)
    nn = np.array([unit(m[:, 1] + .6 * unit(p - q.mean(0))) for p in q])
    return yard.put(q, nn, [(0, 1, 2), (0, 2, 3), (0, 3, 4)], heart)


def cushion(yard, at, r, h, colour, tip, seed=1, n=9):
    """A round clump of small leaves: dark at the foot, light on top, a little uneven."""
    g = np.random.Generator(np.random.PCG64(seed))
    P, N, C = [], [], []
    c0, c1 = linear(colour), linear(tip)
    for rad, y, s in ((1.04, .08, .62), (.80, .68, 1.05)):
        for j in range(n):
            a = 2 * np.pi * (j + .5 * (len(P) // n % 2)) / n
            w = g.uniform(.84, 1.14)
            q = vec(np.cos(a) * r * rad * w, y * h * g.uniform(.86, 1.14), np.sin(a) * r * rad * w)
            P.append(q)
            N.append(unit(vec(q[0] / r, .25 + 1.1 * y, q[2] / r)))
            t = np.clip(y + g.uniform(-.22, .25), 0, 1)
            C.append((c0 * (1 - t) + c1 * t) * s)
    P.append(vec(0, h, 0))
    N.append(UP)
    C.append(c1 * 1.1)
    F = []
    for j in range(n):
        a, b = j, (j + 1) % n
        F += [(a, b, a + n), (b, b + n, a + n), (a + n, b + n, 2 * n)]
    return yard.put(np.array(P) + np.asarray(at, float), np.array(N), F, np.array(C))


def wall(yard, y0, y1, r, colour, n=32, inward=False):
    """A plain round wall, for mortar and other things behind something nicer."""
    a = np.arange(n) * 2 * np.pi / n
    d = np.stack([np.cos(a), np.zeros(n), np.sin(a)], 1)
    P = np.vstack([d * r + UP * y0, d * r + UP * y1])
    F = []
    for i in range(n):
        j = (i + 1) % n
        F += [(i, j, n + j), (i, n + j, n + i)]
    return yard.put(P, np.vstack([d, d]) * (-1 if inward else 1), F, colour)


def plank(yard, a, b, w, t, up, colours, stops, edge=.008, cast=1., shine=.6, under=False):
    """A slat from a to b: w wide, t thick, soft edges, with colours along its length (stops 0..1)."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    y = unit(up)
    x = unit(b - a)
    y = unit(y - (y @ x) * x)
    z = np.cross(x, y)
    h, d, e = w / 2, t / 2, edge
    prof = [(-h, -d + e, -1, 0), (-h, d - e, -1, 0), (-h + e, d, 0, 1), (h - e, d, 0, 1), (h, d - e, 1, 0), (h, -d + e, 1, 0)]
    P, N, C = [], [], []
    for s, c in zip(stops, colours):
        o = a + (b - a) * s
        for u, v, nu, nv in prof:
            P.append(o + z * u + y * v)
            N.append(z * nu + y * nv)
            C.append(linear(c))
    k = len(prof)
    F = []
    for i in range(len(stops) - 1):
        for j in range(k if under else k - 1):
            p, q = i * k + j, i * k + (j + 1) % k
            F += [(p, q, q + k), (p, q + k, p + k)]
    yard.put(np.array(P), np.array(N), F, np.array(C), cast, shine)
    for i, s in ((0, -1), (len(stops) - 1, 1)):
        yard.put(np.array(P[i * k:i * k + k]), np.tile(x * s, (k, 1)), [(0, j, j + 1) for j in range(1, k - 1)], np.array(C[i * k:i * k + k]) * .8, cast, shine)
    return yard


def ears(poly):
    """Triangles of a simple outline (ear clipping; convex outlines give a fan)."""
    q = np.asarray(poly, float)
    k = len(q)
    order = list(range(k))
    if (q[:, 0] * np.roll(q[:, 1], -1) - np.roll(q[:, 0], -1) * q[:, 1]).sum() < 0:
        order.reverse()
    cr = lambda a, b, c: (q[b, 0] - q[a, 0]) * (q[c, 1] - q[a, 1]) - (q[b, 1] - q[a, 1]) * (q[c, 0] - q[a, 0])
    F = []
    while len(order) > 3:
        best = None
        for i in range(len(order)):
            a, b, c = order[i - 1], order[i], order[(i + 1) % len(order)]
            if cr(a, b, c) <= 1e-12:
                continue
            if any(cr(a, b, o) >= -1e-12 and cr(b, c, o) >= -1e-12 and cr(c, a, o) >= -1e-12 for o in order if o not in (a, b, c)):
                continue
            e = max(((q[a] - q[c]) ** 2).sum(), ((q[a] - q[b]) ** 2).sum(), ((q[b] - q[c]) ** 2).sum())
            if best is None or e < best[0] - 1e-12:
                best = (e, i)
        if best is None:
            break
        i = best[1]
        F.append((order[i - 1], order[i], order[(i + 1) % len(order)]))
        order.pop(i)
    F.append(tuple(order[:3]))
    return F


def plaque(yard, at, w, h, lines, rot=None, face='312d29', rim='c79855', stud='ad8353'):
    """December's plate: a brass frame, a dark field, raised letters, four studs. lines: (text, share of the width,
    height in metres, y offset). It is read from -Z of the frame (at, rot)."""
    with yard.within(at, rot):
        yard.block((0, 0, 0), (w + .045, h + .045, .036), rim, edge=.009, shine=.7, skip='Z')
        yard.block((0, 0, -.022), (w, h, .02), face, edge=.004, shine=.3, skip='Z')
        for text, share, tall, dy in lines:
            lettering(yard, text, (0, dy, -.0345), w * share, tall)
        for s in (-1, 1):
            for j in (-1, 1):
                yard.egg((s * (w / 2 - .03), j * (h / 2 - .028), -.032), (.0105, .0105, .006), stud, n=6, rings=2, half=(0, 0, -1), cast=0.)


# Raised cast letters as December drew them: strokes on a 7 by 10 grid.
CAPS = {
    'A': [[0, 0, 3.5, 10, 7, 0], [1.3, 3.6, 5.7, 3.6]],
    'B': [[0, 0, 0, 10, 5, 10, 6.5, 9, 6.5, 6, 5.25, 5, 0, 5], [5.25, 5, 7, 4, 7, 1, 5.75, 0, 0, 0]],
    'C': [[7, 8.4, 5.5, 10, 1.6, 10, 0, 8.2, 0, 1.8, 1.6, 0, 5.5, 0, 7, 1.6]],
    'D': [[0, 0, 0, 10, 4.6, 10, 7, 7.7, 7, 2.3, 4.6, 0, 0, 0]],
    'E': [[7, 10, 0, 10, 0, 0, 7, 0], [0, 5, 6, 5]],
    'G': [[7, 8.4, 5.5, 10, 1.6, 10, 0, 8.2, 0, 1.8, 1.6, 0, 5.5, 0, 7, 1.6, 7, 4.7, 4, 4.7]],
    'H': [[0, 0, 0, 10], [7, 0, 7, 10], [0, 5, 7, 5]],
    'I': [[1, 10, 6, 10], [3.5, 10, 3.5, 0], [1, 0, 6, 0]],
    'J': [[6, 10, 6, 1.8, 4.5, 0, 1.6, 0, 0, 1.7]],
    'K': [[0, 0, 0, 10], [6.8, 10, 0, 4.2], [2.4, 6.2, 7, 0]],
    'L': [[0, 10, 0, 0, 6.6, 0]],
    'M': [[0, 0, 0, 10, 3.5, 4, 7, 10, 7, 0]],
    'N': [[0, 0, 0, 10, 7, 0, 7, 10]],
    'O': [[2, 0, 0, 2, 0, 8, 2, 10, 5, 10, 7, 8, 7, 2, 5, 0, 2, 0]],
    'R': [[0, 0, 0, 10, 5, 10, 7, 8.5, 7, 6.5, 5, 5, 0, 5], [3.6, 5, 7, 0]],
    'S': [[7, 9, 5.5, 10, 1.5, 10, 0, 8.4, 0, 6.6, 7, 3.4, 7, 1.6, 5.5, 0, 1.5, 0, 0, 1]],
    'T': [[0, 10, 7, 10], [3.5, 10, 3.5, 0]],
    'W': [[0, 10, 1.5, 0, 3.5, 7, 5.5, 0, 7, 10]],
    'X': [[0, 10, 7, 0], [7, 10, 0, 0]],
    'Y': [[0, 10, 3.5, 5, 7, 10], [3.5, 5, 3.5, 0]],
    '1': [[1.6, 8, 3.8, 10, 3.8, 0], [1.4, 0, 6.2, 0]],
    '7': [[0, 10, 7, 10, 2.6, 0]],
    '9': [[7, 6, 5.4, 4.8, 1.6, 4.8, 0, 6.3, 0, 8.5, 1.6, 10, 5.4, 10, 7, 8.5, 7, 3, 5, 0, 1.4, 0]],
    '-': [[1.2, 5, 5.8, 5]],
}
WIDE = {'I': .8, '-': .8, ' ': .6, 'M': 1.12, 'W': 1.12, '1': .85}


def _stroke(yard, P, d, h, bold, closed, colour):
    """One mitred ribbon: two triangles between two points."""
    side = np.stack([-d[:, 1], d[:, 0], np.zeros(len(d))], 1)
    k = len(P)
    L, R = [], []
    for i in range(k):
        if closed and i in (0, k - 1):
            a0, a1 = side[-1], side[0]
        else:
            a0, a1 = side[max(i - 1, 0)], side[min(i, len(side) - 1)]
        m = a0 + a1
        m = m / max(m @ a1, .5)
        end = np.zeros(3)
        if not closed and i == 0:
            end = -d[0] * h * .044
        if not closed and i == k - 1:
            end = d[-1] * h * .044
        L.append(P[i] + end + m * h * bold)
        R.append(P[i] + end - m * h * bold)
    F = []
    for i in range(k - 1):
        F += [(i, i + 1, k + i + 1), (i, k + i + 1, k + i)]
    yard.put(np.array(L + R), np.tile([0, 0, -1.], (2 * k, 1)), F, colour, 0., .89)


def lettering(yard, line, at, w, h, colour='eaca8a', bold=.061, gap=.5):
    """A line of raised letters on a plate in the plane z = at.z that is read from -Z (reading runs from +X to -X)."""
    adv = [WIDE.get(ch, 1.) for ch in line]
    total = sum(adv) + gap * .0
    unit_w = w / total
    x = at[0] + w / 2
    for ch, a in zip(line, adv):
        pitch = unit_w * a
        if ch != ' ':
            for s in CAPS[ch]:
                q = np.array(s, float).reshape(-1, 2)
                P = np.stack([x - pitch / 2 + (3.5 - q[:, 0]) * pitch * .094, at[1] + (q[:, 1] / 10 - .5) * h, np.full(len(q), at[2])], 1)
                d = np.diff(P, axis=0)
                d /= np.linalg.norm(d, axis=1)[:, None]
                closed = np.allclose(P[0], P[-1])
                cut = [i for i in range(1, len(P) - 1) if d[i - 1] @ d[i] < .15]
                if closed and cut:
                    closed = False
                ends = [0] + cut + [len(P) - 1]
                for i0, i1 in zip(ends[:-1], ends[1:]):
                    _stroke(yard, P[i0:i1 + 1], d[i0:i1], h, bold, closed, colour)
        x -= pitch


def join(*meshes):
    out = {k: [] for k in ('pos', 'nrm', 'col', 'uv', 'idx')}
    n = 0
    for m in meshes:
        for k in ('pos', 'nrm', 'col', 'uv'):
            out[k].append(m[k])
        out['idx'].append(m['idx'] + n)
        n += len(m['pos'])
    return {k: np.vstack(a) for k, a in out.items()}


def move(mesh, at=(0, 0, 0), rot=None):
    m = np.eye(3) if rot is None else rot
    out = dict(mesh)
    out['pos'] = mesh['pos'] @ m.T + np.asarray(at, float)
    out['nrm'] = mesh['nrm'] @ m.T
    return out


# ------------------------------------------------------------------ hulls and the file
def hull_box(at, size, rot=None):
    h = np.asarray(size, float) / 2
    P = np.array([[x, y, z] for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float) * h
    P = P @ (np.eye(3) if rot is None else rot).T + np.asarray(at, float)
    F = [(0, 1, 3), (0, 3, 2), (4, 6, 7), (4, 7, 5), (0, 4, 5), (0, 5, 1), (2, 3, 7), (2, 7, 6), (0, 2, 6), (0, 6, 4), (1, 5, 7), (1, 7, 3)]
    return P, np.array(F)


def hull_prism(poly, y0, y1):
    q = np.asarray(poly, float)
    if (q[:, 0] * np.roll(q[:, 1], -1) - np.roll(q[:, 0], -1) * q[:, 1]).sum() > 0:
        q = q[::-1]
    k = len(q)
    P = np.vstack([np.stack([q[:, 0], np.full(k, y), q[:, 1]], 1) for y in (y0, y1)])
    F = []
    for i in range(k):
        j = (i + 1) % k
        F += [(i, j, k + j), (i, k + j, k + i)]
    F += [(k, k + i, k + i + 1) for i in range(1, k - 1)] + [(0, i + 1, i) for i in range(1, k - 1)]
    F = np.array(F)
    c = P.mean(0)
    fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    back = (fn * (P[F].mean(1) - c)).sum(1) < 0
    F[back] = F[back][:, ::-1]
    return P, F


def write_glb(path, name, mesh, hulls=(), marks=None, material='bronze'):
    """One visible mesh with one surface, a `front_reference` and other empty marks, and hulls named *-colonly."""
    blob = bytearray()
    views, accs, gm, nodes = [], [], [], []

    def add(a, target, comp, typ, span=False, norm=False):
        a = np.ascontiguousarray(a)
        while len(blob) % 4:
            blob.append(0)
        views.append({'buffer': 0, 'byteOffset': len(blob), 'byteLength': a.nbytes, 'target': target})
        blob.extend(a.tobytes())
        acc = {'bufferView': len(views) - 1, 'componentType': comp, 'count': int(len(a)), 'type': typ}
        if norm:
            acc['normalized'] = True
        if span:
            acc['min'], acc['max'] = a.min(0).astype(float).tolist(), a.max(0).astype(float).tolist()
        accs.append(acc)
        return len(accs) - 1

    pos = np.round(mesh['pos'], 5).astype('<f4')
    nrm = mesh['nrm'] / np.maximum(np.linalg.norm(mesh['nrm'], axis=1), 1e-9)[:, None]
    col = np.clip(np.c_[mesh['col'], np.ones(len(pos))], 0, 1)
    idx = mesh['idx'].reshape(-1)
    att = {'POSITION': add(pos, 34962, 5126, 'VEC3', True), 'NORMAL': add(np.round(nrm, 4).astype('<f4'), 34962, 5126, 'VEC3'),
           'COLOR_0': add(np.round(col * 65535).astype('<u2'), 34962, 5123, 'VEC4', norm=True),
           'TEXCOORD_0': add(np.round(mesh['uv'], 3).astype('<f4'), 34962, 5126, 'VEC2')}
    small = len(pos) < 65536
    gm.append({'name': name, 'primitives': [{'attributes': att, 'indices': add(idx.astype('<u2' if small else '<u4')[:, None], 34963, 5123 if small else 5125, 'SCALAR'), 'material': 0, 'mode': 4}]})
    marks = dict(marks or {})
    marks['front_reference'] = [0., 0., float(pos[:, 2].min())]
    for k in sorted(marks):
        nodes.append({'name': k, 'translation': [round(float(x), 5) for x in marks[k]]})
    nodes.append({'name': name, 'mesh': 0})
    for i, (P, F) in enumerate(hulls):
        P = np.round(P, 4).astype('<f4')
        tri = P[F]
        fn = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
        fn = fn / np.maximum(np.linalg.norm(fn, axis=1), 1e-9)[:, None]
        att = {'POSITION': add(tri.reshape(-1, 3), 34962, 5126, 'VEC3', True), 'NORMAL': add(np.repeat(fn, 3, 0).astype('<f4'), 34962, 5126, 'VEC3'),
               'TEXCOORD_0': add(np.zeros((len(tri) * 3, 2), '<f4'), 34962, 5126, 'VEC2')}
        gm.append({'name': 'hull%d' % i, 'primitives': [{'attributes': att, 'indices': add(np.arange(len(tri) * 3).astype('<u2')[:, None], 34963, 5123, 'SCALAR'), 'mode': 4}]})
        nodes.append({'name': 'hull%d-colonly' % i, 'mesh': len(gm) - 1})
    doc = {'asset': {'version': '2.0', 'generator': 'assets-src/downtown/december/statues.py'}, 'scene': 0,
           'scenes': [{'nodes': list(range(len(nodes)))}], 'nodes': nodes, 'meshes': gm,
           'materials': [{'name': material, 'doubleSided': True, 'pbrMetallicRoughness': {'baseColorFactor': [1, 1, 1, 1], 'metallicFactor': .3, 'roughnessFactor': .55}}],
           'accessors': accs, 'bufferViews': views, 'buffers': [{'byteLength': len(blob) + (-len(blob)) % 4}]}
    while len(blob) % 4:
        blob.append(0)
    js = json.dumps(doc, separators=(',', ':')).encode()
    js += b' ' * ((-len(js)) % 4)
    out = struct.pack('<III', 0x46546C67, 2, 28 + len(js) + len(blob)) + struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(blob), 0x004E4942) + bytes(blob)
    with open(path, 'wb') as fh:
        fh.write(out)
    return len(out)
