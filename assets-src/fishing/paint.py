"""Brushes for the fish sheet: everything works on whole arrays, colours are sRGB 0..1."""
import numpy as np


def rgb(c):
    c = c.lstrip("#")
    return np.array([int(c[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def step(a, b, x):
    k = np.clip((x - a) / (b - a), 0, 1)
    return k * k * (3 - 2 * k)


def mix(a, b, m):
    a = np.asarray(a, float); b = np.asarray(b, float)
    return a + (b - a) * np.asarray(m, float)[..., None]


def ramp(x, stops):
    """[(x, colour), ...] with soft passages"""
    out = np.broadcast_to(rgb(stops[0][1]), x.shape + (3,)).copy()
    for (a, _), (b, c) in zip(stops, stops[1:]): out = mix(out, rgb(c), step(a, b, x))
    return out


def noise(x, y, seed=1):
    r = np.random.default_rng(seed).random((64, 64))
    i, j = np.floor(x).astype(int), np.floor(y).astype(int)
    f, g = x - i, y - j
    f, g = f * f * (3 - 2 * f), g * g * (3 - 2 * g)
    a = r[i % 64, j % 64] * (1 - f) + r[(i + 1) % 64, j % 64] * f
    b = r[i % 64, (j + 1) % 64] * (1 - f) + r[(i + 1) % 64, (j + 1) % 64] * f
    return a * (1 - g) + b * g


def spots(x, y, every, size, seed=1, jitter=.42, some=1.0, soft=.25):
    """round spots on a jittered net; size varies a little"""
    rs = np.random.default_rng(seed)
    n = 97
    jx, jy, rr, on = rs.uniform(-jitter, jitter, (n, n)), rs.uniform(-jitter, jitter, (n, n)), rs.uniform(.65, 1.25, (n, n)), rs.random((n, n)) < some
    gx, gy = x / every, y / every
    i, j = np.floor(gx).astype(int), np.floor(gy).astype(int)
    out = np.zeros_like(gx)
    for a in (-1, 0, 1):
        for b in (-1, 0, 1):
            p, q = (i + a) % n, (j + b) % n
            d = np.hypot(gx - (i + a + .5 + jx[p, q]), gy - (j + b + .5 + jy[p, q])) * every
            r = size * rr[p, q]
            out = np.maximum(out, on[p, q] * (1 - step(r * (1 - soft), r * (1 + soft), d)))
    return out


def scales(x, y, size, line=.16):
    """dark edges of rows of scales, pointing to the tail (+x)"""
    gy = y / (size * .5)
    best = np.zeros_like(gy)
    row = np.floor(gy)
    for k in (0, 1):
        r = row + k
        off = np.where(r.astype(int) % 2 == 0, 0, .5)
        gx = x / size + off
        cx = np.floor(gx)
        dx, dy = (gx - cx) * size, (gy - r) * size * .5
        d = np.hypot(dx, dy * 1.05) / size
        ring = np.exp(-((d - .80) / line) ** 2) * (d < 1.0)
        best = np.maximum(best, ring)
    return best


def seg(x, y, a, b, wide, soft=.5):
    """a brush stroke from a to b"""
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a
    k = np.clip(((x - a[0]) * d[0] + (y - a[1]) * d[1]) / max(d @ d, 1e-9), 0, 1)
    return 1 - step(wide * (1 - soft), wide * (1 + soft), np.hypot(x - a[0] - k * d[0], y - a[1] - k * d[1]))


def stroke(x, y, pts, wide, soft=.5):
    m = np.zeros_like(x)
    for a, b in zip(pts, pts[1:]): m = np.maximum(m, seg(x, y, a, b, wide, soft))
    return m


def oval(x, y, at, r, soft=.12, turn=0.0):
    dx, dy = x - at[0], y - at[1]
    c, s = np.cos(turn), np.sin(turn)
    d = np.hypot((dx * c + dy * s) / r[0], (-dx * s + dy * c) / r[1])
    return 1 - step(1 - soft, 1 + soft, d)
