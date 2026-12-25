#!/usr/bin/env python3
"""b40 CANOPY: stylised opaque trees (soft clustered blob crowns, A Short Hike style) that replace the ps2 leaf-clump trees.

Why: the ps2 crowns are alpha-tested (discard) leaf clumps. On the Mobile renderer (High / Low / Basic / Deck / phones) a
discard shader turns off the tile GPUs' hidden-surface removal, and the foliage was ~half of the M1's 1080p frame
(docs/CHECKPOINT-b39-perf.md, "foliage fill"). These crowns are closed, opaque, back-face-culled meshes with no texture at
all: world/canopy.gdshader colours them from per-species / per-season uniforms (world/canopy.gd).

Output (game/assets/v2/foliage/canopy/), same ids and envelopes (height, crown radius) as the ps2 set, so world_builder's
scatter, scales and tiers are untouched:
  <species>_<age>.glb        near tier: clusters of subdivided blobs (a main puff + smaller satellite puffs) on a trunk / limbs
  <species>_<age>_lod1.glb   middle distance: the near tree's outline (each large puff, the one at the branch's end, two at
                             the edge, in the same places) in puffs of 36 and 16 faces
  <species>_<age>_impostor.png / _normal.png / .json
                             8 azimuths x 2 elevations of 256 x 512 (the ps2 / v2 layout and the ps2 frame sizes exactly, so
                             the card scaling already baked into launch caches still fits), rendered here by a small numpy
                             rasteriser (no Blender). Albedo is a GREY shade (AO x top light x variation) / 2.2: the
                             impostor shader's season tint (tint * lum * 2.2 at tint_mix 1) turns it into the species colour,
                             so canopy.gd colours near trees and far cards from one palette.
  canopy_meta.json           per id: height, crown radius, triangle counts
Vertex data: COLOR_0 = (wind weight, ambient occlusion, leaf flag, per-blob variation); TEXCOORD_0 / TEXCOORD_1.x = the blob's
pivot (tree-local, Y up). TEXCOORD_1.y groups a branch so winter thinning leaves no detached sprays.
Run:  python3 assets-src/build_tree_canopy.py [--write] [ids...]   (without --write it builds and reports only)
Owner: b40 CANOPY.
"""
import json, math, struct, sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'game' / 'assets' / 'v2' / 'foliage' / 'canopy'
PS2 = ROOT / 'game' / 'assets' / 'v2' / 'foliage' / 'ps2'
AGES = ['young', 'medium', 'mature']
# height m, crown radius m per age: identical to assets-src/build_tree_ps2.py (measured from the v2 glbs)
DIMS = {
    'willow_oak': ([7.6, 13.6, 20.0], [2.4, 4.6, 6.5]),
    'red_maple': ([6.1, 10.9, 16.0], [3.5, 6.2, 8.8]),
    'loblolly_pine': ([10.6, 19.0, 28.0], [2.6, 4.2, 6.2]),
    'dogwood': ([3.0, 5.2, 7.5], [2.2, 3.6, 5.1]),
    'southern_magnolia': ([4.9, 8.8, 13.0], [2.8, 4.6, 7.0]),
    'crepe_myrtle': ([2.4, 4.2, 6.2], [2.2, 3.8, 6.0]),
    'river_birch': ([10.0, 10.0, 14.0], [3.0, 3.0, 3.1]),
}


# --- icospheres ------------------------------------------------------------------------------------------------------
def _ico():
    p = (1 + 5 ** 0.5) / 2
    v = np.array([(-1, p, 0), (1, p, 0), (-1, -p, 0), (1, -p, 0), (0, -1, p), (0, 1, p), (0, -1, -p), (0, 1, -p),
                  (p, 0, -1), (p, 0, 1), (-p, 0, -1), (-p, 0, 1)], float)
    f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
         (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    return v / np.linalg.norm(v, axis=1, keepdims=True), f


def _subdiv(v, f):
    v = [tuple(x) for x in v]
    cache, out = {}, []

    def mid(a, b):
        k = (min(a, b), max(a, b))
        if k not in cache:
            m = (np.array(v[a]) + np.array(v[b])) / 2
            v.append(tuple(m / np.linalg.norm(m)))
            cache[k] = len(v) - 1
        return cache[k]
    for a, b, c in f:
        ab, bc, ca = mid(a, b), mid(b, c), mid(c, a)
        out += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
    return np.array(v), out


ICO0 = _ico()
ICO1 = _subdiv(*ICO0)


def puff_rings(steps, levels):
    """Staggered latitude rings with closed ends for partly occluded lobes."""
    v, f = [[0.,0.,-1.]], []
    for i in range(levels):
        z = math.sin(math.pi * ((i+1.)/(levels+1.)-.5))
        r = math.sqrt(1.-z*z)
        for j in range(steps):
            a = math.tau*(j+.5*i)/steps
            v.append([r*math.cos(a),r*math.sin(a),z])
    top = len(v)
    v.append([0.,0.,1.])
    for j in range(steps):
        k = (j+1)%steps
        f.append((0,1+k,1+j))
        for i in range(levels-1):
            a = 1 + i*steps
            f.extend([(a+j,a+k,a+j+steps),(a+k,a+k+steps,a+j+steps)])
        f.append((top-steps+j,top-steps+k,top))
    return np.asarray(v), f


INNER_LOBE = puff_rings(7,3)
MID_LOBE = puff_rings(6,3)
FAR_LOBE = puff_rings(4,2)
INNER_CORE = puff_rings(4,1)


def geodesic(f):
    """A sphere of 20 * f * f even triangles, corners shared."""
    v0, tri = ICO0
    key, v, out = {}, [], []

    def at(p):
        p = p / np.linalg.norm(p)
        k = tuple(np.round(p, 5))
        if k not in key:
            key[k] = len(v)
            v.append(p)
        return key[k]
    for a, b, c in tri:
        A, B, C = v0[a], v0[b], v0[c]
        g = {(i, j): at(A * (f - i - j) + B * i + C * j) for i in range(f + 1) for j in range(f + 1 - i)}
        for i in range(f):
            for j in range(f - i):
                out.append((g[i, j], g[i + 1, j], g[i, j + 1]))
                if i + j < f - 1:
                    out.append((g[i + 1, j], g[i + 1, j + 1], g[i, j + 1]))
    return np.array(v), out


GEO = {f: geodesic(f) for f in (3, 4, 5, 6, 7, 8)}


class Mesh:
    """Z-up build space (x, y horizontal, z up); exported Y-up."""
    def __init__(self):
        self.p, self.n, self.c, self.bc, self.i = [], [], [], [], []
        self.sprays = {}  # leaf vertex -> supporting fork index, zero on ungrouped trees
        self.blobs = []   # (centre, rx, rz) of every leaf blob, for the AO pass
        self.crease = {}  # leaf vertex -> light left in the fold between two leaf bundles
        self.roots = set()  # wood vertices belonging to root buttresses (never vertically stretched in limb_up)

    def v(self, p, n, col, bc):
        self.p.append(np.asarray(p, float)); self.n.append(np.asarray(n, float)); self.c.append(list(col)); self.bc.append(np.asarray(bc, float))
        return len(self.p) - 1

    def tri(self, a, b, c):
        self.i += [a, b, c]


def prism(m, a, b, ra, rb, sides, w0=0.0, w1=0.0, var=0.5, axis_a=None, axis_b=None):
    a, b = np.array(a, float), np.array(b, float)
    ca = a if axis_a is None else np.array(axis_a, float)
    cb = b if axis_b is None else np.array(axis_b, float)
    d = b - a
    L = np.linalg.norm(d)
    d /= L
    t = np.cross(d, [0, 0, 1.0] if abs(d[2]) < 0.9 else [1.0, 0, 0])
    t /= np.linalg.norm(t)
    s = np.cross(d, t)
    ra_, rb_ = [], []
    for k in range(sides):
        ang = k * math.tau / sides
        dv = t * math.cos(ang) + s * math.sin(ang)
        pa, pb = a + dv * ra, b + dv * rb
        ra_.append(m.v(pa, dv, [w0, 0.8, 0.0, var], ca))   # wood carries the axis of its limb: near the lens the shader thins it to that line
        rb_.append(m.v(pb, dv, [w1, 0.8, 0.0, var], cb))
    for k in range(sides):
        k1 = (k + 1) % sides
        m.tri(ra_[k], ra_[k1], rb_[k1]); m.tri(ra_[k], rb_[k1], rb_[k])
    # top cap (limb ends poke out of crowns now and then)
    cc = m.v(b + d * rb * 0.3, d, [w1, 0.8, 0.0, var], cb)
    for k in range(sides):
        m.tri(rb_[k], rb_[(k + 1) % sides], cc)


def blob(m, rng, c, rx, rz, crown, var, lod_hi, yaw=0.0, jitter=0.05, local=0.2, shape=None, like=None):
    """One closed puff: an icosphere or ring mesh squashed to rx / rz. Normals blend the
    crown's ellipsoid normal (the whole crown shades as one soft volume) with the puff's own (each puff still reads).
    like: the near tree's puff that this coarser one stands for. It draws as many random numbers, so that every puff
    after it sits where the near tree has it."""
    v, f = shape or (ICO1 if lod_hi else ICO0)
    if like:
        rng = iter(rng.uniform(-jitter, jitter, len(like[0])))
    c = np.asarray(c, float)
    cc, crx, crz = crown
    cy, sy = math.cos(yaw), math.sin(yaw)
    R = np.array([[cy, -sy, 0], [sy, cy, 0], [0, 0, 1]])
    ids = []
    for d in v:
        dd = d * (1.0 + (next(rng) if like else rng.uniform(-jitter, jitter)))
        p = c + R @ (dd * np.array([rx, rx, rz]))
        q = (p - cc) / np.array([crx * crx, crx * crx, crz * crz])  # ellipsoid gradient
        q /= (np.linalg.norm(q) + 1e-9)
        ln = R @ (d / np.array([rx, rx, rz]))
        ln /= np.linalg.norm(ln)
        n = q * (1.0 - local) + ln * local
        ids.append(m.v(p, n / np.linalg.norm(n), [0.0, 1.0, 1.0, var], c))
    for a, b, cc_ in f:
        m.tri(ids[a], ids[b], ids[cc_])
    m.blobs.append((c, rx, rz))


def leaf_mass(m, rng, lumps, crown, freq, bundles, puff=.17, local=.62, pivot=None, drop=.04):
    """December 2026: the near tier's foliage. One closed skin round several overlapping lumps [(centre, rx, rz, tint)], so no
    face is spent inside a neighbour, with rounded bundles of leaves standing out of it and soft folds between them: the edge
    against the sky is a row of small curves, not the corners of a ball. The underside hangs a little ragged (drop)."""
    dirs, faces = GEO[freq]
    big = lumps[0]
    c = np.asarray(big[0], float) if pivot is None else np.asarray(pivot, float)
    ext = np.zeros(len(dirs))
    tint = np.zeros(len(dirs)); share = np.zeros(len(dirs))
    for q, rx, rz, t in lumps:   # the way out through each lump; the farthest counts, softly blended with the next
        s = np.array([rx, rx, rz])
        o, d = (c - np.asarray(q, float)) / s, dirs / s
        a, b, k = (d * d).sum(1), (d * o).sum(1), (o * o).sum() - 1.
        disc = b * b - a * k
        out = np.where(disc > 0, (-b + np.sqrt(np.maximum(disc, 0))) / a, 0.)
        out = np.maximum(out, 0.)
        ext += out ** 9
        w = out ** 12
        tint += w * t; share += w
    ext = np.maximum(ext, 1e-9) ** (1 / 9.)
    tint /= np.maximum(share, 1e-12)
    # bundles: evenly spread, jittered, unequal caps
    seeds = np.array(fib(bundles)) + rng.normal(0, .42 / math.sqrt(bundles), (bundles, 3)) * 2.
    seeds /= np.linalg.norm(seeds, axis=1, keepdims=True)
    size = 2.35 / math.sqrt(bundles) * rng.uniform(.82, 1.22, bundles)
    ang = np.arccos(np.clip(dirs @ seeds.T, -1, 1)) / size[None]
    cap = np.sqrt(np.maximum(1. - ang * ang, 0.)) * (.80 + .20 * rng.uniform(0, 1, bundles))[None]
    pick = cap.argmax(1)
    cap = cap.max(1)
    tint += (rng.uniform(-.17, .17, bundles))[pick] * np.clip(cap * 1.5, 0, 1)
    reach = np.sqrt((ext * ext).mean())
    rad = ext * (1. - puff * .62) + reach * puff * (cap * 1.25 - .28)
    rad *= 1. + rng.uniform(-.022, .022, len(dirs))
    P = c + dirs * rad[:, None]
    P[:, 2] -= reach * drop * np.clip(-dirs[:, 2], 0, 1) * cap
    # the skin's own rounded normals, blended with the crown's
    F = np.array(faces)
    fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    N = np.zeros_like(P)
    for i in range(3):
        np.add.at(N, F[:, i], fn)
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-12
    cc, crx, crz = crown
    Q = (P - cc) / np.array([crx * crx, crx * crx, crz * crz])
    Q /= np.linalg.norm(Q, axis=1, keepdims=True) + 1e-9
    N = N * local + Q * (1. - local)
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-12
    base = len(m.p)
    for i in range(len(P)):
        k = m.v(P[i], N[i], [0., 1., 1., float(np.clip(tint[i], .02, .98))], c)
        m.crease[k] = .50 + .50 * min(1., cap[i] * 1.4)
    for a, b, d in faces:
        m.tri(base + a, base + b, base + d)
    for q, rx, rz, t in lumps:
        m.blobs.append((np.asarray(q, float), rx * .97, rz * .97))


def curve(points, widths, wind, steps):
    """A limb grows in a bow: Catmull-Rom through the given joints."""
    P = [np.asarray(p, float) for p in points]
    P = [2 * P[0] - P[1]] + P + [2 * P[-1] - P[-2]]
    out, w, a = [], [], []
    for i in range(1, len(P) - 2):
        n = steps if isinstance(steps, int) else steps[i - 1]
        for j in range(n + (1 if i == len(P) - 3 else 0)):
            t = j / n
            out.append(.5 * (2 * P[i] + (P[i + 1] - P[i - 1]) * t + (2 * P[i - 1] - 5 * P[i] + 4 * P[i + 1] - P[i + 2]) * t * t
                             + (3 * P[i] - P[i - 1] - 3 * P[i + 1] + P[i + 2]) * t ** 3))
            k = min(i, len(widths) - 1)
            w.append(widths[i - 1] + (widths[k] - widths[i - 1]) * t)
            a.append(wind[i - 1] + (wind[k] - wind[i - 1]) * t)
    return out, w, a


def cluster(m, rng, q, r, crown, lod, sats=3, flat=1.0, sat_k=0.64):
    """A puff cluster: a main puff and `sats` smaller ones on its outward side (LOD1: the same in few faces; without `sats`
    the main puff only, a bit bigger)."""
    var = rng.uniform(0, 1)
    q = np.asarray(q, float)
    if lod and not sats:
        blob(m, rng, q, r * 1.14, r * 1.0 * flat, crown, var, False, yaw=rng.uniform(0, 6.28), jitter=0.02, local=0.12, shape=MID_LOBE)
        return
    if not lod:
        # the same draws of chance as the far tier below, so both stand in the same place
        rng.uniform(0, 6.28); rng.uniform(-1, 1, len(ICO1[0]))
        lumps = [(q, r * 1.04, r * .9 * flat, var)]
        out = q - crown[0]
        out[2] *= .6
        out = out / (np.linalg.norm(out) + 1e-9)
        for s in range(min(sats, 2)):
            d = out + rng.normal(0, .55, 3)
            d[2] = abs(d[2]) * .8 + .15
            d /= np.linalg.norm(d)
            rr = r * sat_k * rng.uniform(.8, 1.1)
            rng.uniform(-.18, .18); rng.uniform(-1, 1, len(ICO1[0]))
            lumps.append((q + d * r * .72, rr, rr * .88 * flat, var))
        first = len(m.p)
        leaf_mass(m, np.random.default_rng(int(abs(q[0] * 977 + q[1] * 613 + q[2] * 91) * 10) + 5), lumps, crown, 4, 26, puff=.24)
        for i in range(first, len(m.p)):
            m.c[i][3] = var       # one shade per bunch: blossom and thinning go by it
        return
    few = {'shape': MID_LOBE, 'like': ICO1, 'jitter': 0.02, 'local': 0.12} if lod else {}
    blob(m, rng, q, r * 1.04, r * 0.9 * flat, crown, var, True, yaw=rng.uniform(0, 6.28), **few)
    out = q - crown[0]
    out[2] *= 0.6
    out = out / (np.linalg.norm(out) + 1e-9)
    for s in range(min(sats, 2)):  # two satellites, smooth (80 triangles): budget for soft near crowns
        d = out + rng.normal(0, 0.55, 3)
        d[2] = abs(d[2]) * 0.8 + 0.15
        d /= np.linalg.norm(d)
        rr = r * sat_k * rng.uniform(0.8, 1.1)
        few = {'shape': FAR_LOBE, 'like': ICO1, 'jitter': 0.02, 'local': 0.12} if lod else {}
        blob(m, rng, q + d * r * 0.72, rr, rr * 0.88 * flat, crown, (var + rng.uniform(-0.18, 0.18)) % 1.0, True, **few)


def fib(n, z_lo=-1.0, z_hi=1.0):
    """n near-even unit directions with z in [z_lo, z_hi]."""
    out = []
    for k in range(n):
        z = z_hi - (z_hi - z_lo) * (k + 0.5) / n
        rr = math.sqrt(max(0.0, 1 - z * z))
        a = k * 2.399963
        out.append(np.array([math.cos(a) * rr, math.sin(a) * rr, z]))
    return out


def _embed_root(root, child_dir, parent_r, parent_dir=None, at_end=False):
    """Keep a child fork root strictly on/inside its parent limb centerline so no blunt butt end ever hangs out."""
    r = np.asarray(root, float)
    pr = float(parent_r)
    if at_end and parent_dir is not None:
        pd = np.asarray(parent_dir, float)
        pn = np.linalg.norm(pd)
        if pn > 1e-6:
            r = r - (pd / pn) * max(pr * 1.4, 0.035)
    return r


def _curve_at(pts, widths, f):
    """Interpolated position, radius and unit tangent along a polyline at fraction f in [0, 1]."""
    k = max(0.0, min(1.0, float(f))) * (len(pts) - 1)
    i0 = int(k)
    i1 = min(i0 + 1, len(pts) - 1)
    t = k - i0
    p = pts[i0] * (1.0 - t) + pts[i1] * t
    w = widths[i0] * (1.0 - t) + widths[i1] * t
    tang = pts[i1] - pts[max(0, i0 - (1 if i0 == i1 else 0))]
    tn = np.linalg.norm(tang)
    return p, float(w), (tang / tn if tn > 1e-6 else np.array([0., 0., 1.]))


def branch_tip(m, start, tip, width, weight, sides=3, bow=0.06, curved=False, blunt=False, parent_r=None):
    """Closed by the trunk at the thick end. When blunt=True (small winter species & young ages), tapers smoothly
    to roughly a third of its thickness with a small rounded tip, and embeds its start inside its parent limb."""
    s = np.asarray(start, float)
    e = np.asarray(tip, float)
    d = e - s
    ln = np.linalg.norm(d)
    if ln < 1e-4:
        return (s + e) * 0.5, float(width)
    if not blunt:
        axis = d / ln
        u = np.cross(axis, [1., 0., 0.] if abs(axis[0]) < .93 else [0., 1., 0.])
        u /= np.linalg.norm(u)
        v = np.cross(axis, u)
        ring = []
        for j in range(3):
            a = math.tau * j / 3
            n = u * math.cos(a) + v * math.sin(a)
            ring.append(m.v(s + n * width, n, [weight, .8, 0., .4], s))
        end = m.v(e, axis, [.5, .8, 0., .4], e)
        for j in range(3):
            m.tri(ring[j], ring[(j + 1) % 3], end)
        return (s + e) * 0.5, float(width) * 0.5
    r0 = max(float(width), 0.012)
    if parent_r is not None:
        r0 = min(r0, max(float(parent_r) * 0.56, 0.008))
        s = _embed_root(s, d, parent_r)
    r1 = max(r0 * 0.35, 0.008)
    if curved and ln > 0.45:
        axis = d / ln
        up = np.array([0., 0., 1.])
        side = np.cross(axis, up)
        sn = np.linalg.norm(side)
        lift = up - axis * np.dot(up, axis) if sn > 0.1 else np.array([1., 0., 0.])
        lift /= np.linalg.norm(lift) + 1e-9
        mid = (s + e) * 0.5 + lift * (ln * bow)
        rm = (r0 + r1) * 0.52
        bough(m, [s, mid, e], [r0, rm, r1], [weight, min(0.5, weight + 0.03), min(0.5, weight + 0.05)], sides, 0.45, cap=True)
        return mid, rm
    bough(m, [s, e], [r0, r1], [weight, min(0.5, weight + 0.04)], sides, 0.45, cap=True)
    return (s + e) * 0.5, (r0 + r1) * 0.5


def bough(m, path, widths, wind, sides, shade, cap=False):
    """Build one tapered branch with continuous bark across each joint, optionally capped with a small rounded tip."""
    along = None
    last = []
    for i, pos in enumerate(path):
        axis = path[min(i+1,len(path)-1)] - path[max(0,i-1)]
        axis /= np.linalg.norm(axis) + 1e-9
        if along is None:
            along = np.cross(axis,[1.,0.,0.] if abs(axis[0]) < .93 else [0.,1.,0.])
        else:
            along -= axis * np.dot(along,axis)
        along /= np.linalg.norm(along) + 1e-9
        across = np.cross(axis,along)
        ring = []
        for j in range(sides):
            a = math.tau*j/sides
            normal = along*math.cos(a)+across*math.sin(a)
            vertex = pos + widths[i]*normal
            ring.append(m.v(vertex,normal,[wind[i],.8,0.,shade],pos))
        if last:
            for j in range(sides):
                k = (j+1)%sides
                m.tri(last[j],last[k],ring[k])
                m.tri(last[j],ring[k],ring[j])
        last = ring
    if cap and last and len(path) >= 2:
        axis = path[-1] - path[-2]
        axis /= np.linalg.norm(axis) + 1e-9
        tip_v = m.v(path[-1] + axis * max(widths[-1] * 1.35, 0.012), axis, [wind[-1], .8, 0., shade], path[-1])
        for j in range(sides):
            m.tri(last[j], last[(j + 1) % sides], tip_v)


def leaf_sprays(m, rng, center, rx, rz, yaw, tint, count):
    """Cupped leaf groups along the lit outer half of a crown. The folds
    catch the sun at grazing angles without an alpha pass or extra batch."""
    for j in range(count):
        az = yaw + math.pi * (j * .6180339887 % 1. - .49)
        el = math.asin(rng.uniform(-.79,.89))
        outward = np.array([math.cos(az)*math.cos(el), math.sin(az)*math.cos(el),math.sin(el)])
        tangent = np.array([-math.sin(az),math.cos(az),0])
        up = np.cross(outward, tangent)
        loc = center + .91 * outward * np.array([rx, rx, rz])
        k = min(.48,rx*.342)*rng.uniform(.77,1.11)
        along = (.63*outward + tangent*.74 + up*.25)*k
        across = (up*.65 - tangent*.30 + outward*.29)*k
        shade = np.clip(tint + rng.uniform(-.16,.25), .03,.97)
        coords = [(-.73,0,-.29),(-.49,-.67,.01),(.24,-.86,.07),(.94,-.44,.14),
                  (1.06,.16,.074),(.64,.73,.09),(-.18,.88,.04),(.14,.0,.319)]
        ids = []
        for x,y,h in coords:
            p = loc + along*x + across*y + outward*k*h
            n = outward + .39*x*tangent + .31*y*up + np.array([0.,0.,.16])
            ids.append(m.v(p,n/np.linalg.norm(n),[0.,1.,1.,shade],center))
        for a in range(7):
            m.tri(ids[a],ids[(a+1)%7],ids[7])


def outer_fork(m, rng, root, rise, outward, side, width, wind, reduced=False, small=False, parent_r=None, parent_dir=None, at_end=False):
    """Fans of curved lateral growth follow the rising branch at each tip.
    Small winter species & young ages (small=True) taper cleanly to ~1/3 thickness with small rounded tips and embed
    every fork root inside its parent limb so no butt end shows."""
    up = np.array([0., 0., 1.])
    length = np.linalg.norm(outward)
    if not small:
        axis = outward + side * rng.uniform(-.13, .14) + up * rise
        base = root + axis * .54
        tip = root + axis + up * (.24 * rise) + side * rng.uniform(-.28, .28)
        if reduced:
            branch_tip(m, root, tip, width * 1.14, wind)
            return
        turn = rng.choice([-1., 1.])
        line = [root, base + side * .05 * turn, tip - axis * .12, tip + up * length * .10 + side * .05 * turn]
        pts, w, a = curve(line, [width, width * .66, width * .38, max(width * .20, 0.009)], [wind, .44, .48, .5], (2, 2, 1))
        bough(m, pts, w, a, 3, .56)

        def twig_big(p, q, thick, sag, power=.47):
            mid = (p + q) * .5 + up * sag
            d = (q - p)
            bough(m, [p, mid], [max(thick, 0.011), max(thick * .66, 0.008)], [power - .02, power], 3, .5)
            branch_tip(m, mid - d * .02, q, max(thick * .68, 0.008), power)
        for j, f in enumerate((.30, .56, .80)):
            k = f * (len(pts) - 1)
            p = pts[int(k)] + (pts[min(int(k) + 1, len(pts) - 1)] - pts[int(k)]) * (k % 1.)
            out = turn * (-1 if j % 2 else 1)
            end = p + axis * rng.uniform(.30, .50) + side * (out * rng.uniform(.30, .60) * (1.1 - .3 * f)) + up * length * rng.uniform(.10, .36)
            twig_big(p, end, width * (.52 - .10 * j), -.07 * length)
            mid = p * .42 + end * .58 - up * .04 * length
            branch_tip(m, mid, mid + (end - p) * .42 - side * out * .20 + up * length * .22, width * .24, .48)
        twig_big(base, base + up * (length * .34 + rise * .34) - side * turn * .18 + axis * .1, width * .44, .02 * length)
        return
    width = max(float(width), 0.012)
    eff_rise = max(float(rise), length * 0.36)
    axis = outward * 0.84 + side * rng.uniform(-.13, .14) + up * eff_rise
    turn = rng.choice([-1., 1.])
    tip_dir = axis + up * (.26 * eff_rise)
    if parent_r is not None:
        # 3-sided parent prisms have inradius 0.50*r; stay strictly inside so no corner pokes out the flat face.
        cap_k = 0.46 if reduced else 0.56
        width = min(width, max(float(parent_r) * cap_k, 0.006))
        root = _embed_root(root, tip_dir, parent_r, parent_dir=parent_dir, at_end=at_end)
    base = root + axis * .52
    tip = root + axis + up * (.26 * eff_rise) + side * rng.uniform(-.22, .22)
    if reduced:
        w0 = width
        w1 = max(w0 * 0.33, 0.004)
        mid = base + side * (length * 0.08 * turn) + up * (length * 0.12)
        bough(m, [root, mid, tip], [w0, w0 * 0.64, w1], [wind, .47, .5], 3, .52, cap=True)
        return
    line = [root, base + side * .07 * turn + up * length * .07, tip - axis * .08, tip + up * length * .18 + side * .06 * turn]
    w_tip = max(width * 0.34, 0.009)
    pts, w, a = curve(line, [width, width * 0.72, width * 0.52, w_tip], [wind, .44, .48, .5], (1, 1, 1))
    bough(m, pts, w, a, 3, .56, cap=True)

    def twig(p, q, thick, lift_k, par_r, power=.47):
        t0 = min(max(float(thick), 0.011), max(float(par_r) * 0.52, 0.009))
        p_in = _embed_root(p, q - p, par_r)
        mid = (p_in + q) * .5 + up * lift_k
        t1 = max(t0 * 0.66, 0.009)
        t2 = max(t0 * 0.36, 0.008)
        bough(m, [p_in, mid, q], [t0, t1, t2], [power - .02, power, min(0.5, power + .02)], 3, .5, cap=True)
        return mid, t1

    for j, f in enumerate((.32, .62, .84)):
        p, pw_here, _ = _curve_at(pts, w, f)
        out = turn * (-1 if j % 2 else 1)
        end = p + axis * rng.uniform(.28, .42) + side * (out * rng.uniform(.24, .44) * (1.05 - .25 * f)) + up * length * rng.uniform(.18, .38)
        twig(p, end, width * (.56 - .10 * j), .06 * length, pw_here)
    pb, pwb, _ = _curve_at(pts, w, 0.48)
    twig(pb, pb + up * (length * .36 + eff_rise * .34) - side * turn * .18 + axis * .12, width * .48, .05 * length, pwb)


def forked_tree(species, age_i, lod, H, R, trunk_r):
    """Broadleaf street silhouette from M01/M03: flared base, rising forks
    and layered, overhanging sprays. Lead branches terminate inside their
    crowns. Keep the branch layout identical on the two opaque tiers."""
    m = Mesh()
    seed = 8129 + list(DIMS).index(species)*71 + 3*age_i
    branch = np.random.default_rng(seed)
    leaf = np.random.default_rng(seed+324)
    sprays = np.random.default_rng(seed+789)
    tips = np.random.default_rng(seed+117)
    magnolia = species == "southern_magnolia"
    oak = species == 'willow_oak'
    dogwood = species == 'dogwood'
    birch = species == 'river_birch'
    crown_start = .37 if oak else (.21 if magnolia else .27 if dogwood else .31)
    top = np.array([0,0,H*(.99+crown_start)*.5])
    crown = (top, R*.95, H*(1.-crown_start)*.5)
    # small: the slimmer young / small-species layout (both tiers, so LOD0 and LOD1 stand alike); fine: its tapered,
    # capped near-tier wood. LOD1 keeps the old 3-sided wood (its triangle budget); magnolias keep theirs (evergreen).
    small = (dogwood or birch or age_i == 0) and not magnolia
    fine = small and not lod
    n = (6,9,12)[age_i] - (2 if birch else 1 if dogwood else 0)
    n = max(n,5) + int(magnolia)
    r = trunk_r*(.80 if magnolia else .86 if small else .78)
    z0 = min((2.7,3.83,4.27)[age_i],H*(.194 if oak else .167))
    lean_k = 1.45 if small else 1.0
    lean = np.array([branch.uniform(-.112,.112),branch.uniform(-.082,.082),0.])*R*lean_k
    lean[2] = z0
    # An uninterrupted shaft at cycling height. Its foot stays on the
    # surveyed trunk centre even when the crown leans over the pavement.
    origin = np.array([0.,0.,0.])
    foot = lean*.14
    foot[2] = 2.65*r
    middle = (foot+lean)*.49
    middle[1] -= .26*r
    leader = np.array([-.48*lean[0],.02*R,H*.493])
    shoulder = np.array([.085*R*lean_k,.105*R*lean_k,H*.687])
    peak = np.array([.02*R,.05*R,H*.87])
    # Magnolias: a stout leader all the way into the evergreen crown (it read as a spike with a thread above it).
    up_w = (.56, .34, .17) if magnolia else (.46, .24, None) if small else (.435, .213, .095)
    if not lod:
        t_pts, t_w, t_a = curve([origin,foot,middle,lean,leader,shoulder,peak],
              [1.62*r,1.07*r,.973*r,.878*r,up_w[0]*r,up_w[1]*r,max(.13*r, .012) if up_w[2] is None else up_w[2]*r],
              [0.,0.,.012,.033,.13,.317,.47],(2,1,2,3,3,2))
        bough(m,t_pts,t_w,t_a,7 if small else 9,.44,cap=small)
        for j in range(5):
            t = j*math.tau/5
            wedge = np.array([2.09*math.cos(t),2.09*math.sin(t),.13])*r
            r_start_v = len(m.p)
            prism(m,wedge,foot*.63,.13*r,.68*r,4,0.,0.,.19+.15*j,axis_a=(0.,0.,wedge[2]),axis_b=foot*.63)
            m.roots.update(range(r_start_v, len(m.p)))
    else:
        t_pts, t_w = [origin,lean,leader,shoulder,peak], [1.19*r,.9*r,.56*r,.34*r,.17*r] if magnolia else [1.19*r,.878*r,.44*r,.225*r,.109*r]
        bough(m,t_pts,t_w,[0.,.033,.13,.317,.47],3,.44)
    peak_dir = t_pts[-1] - t_pts[-2]
    birth = branch.uniform(0.,math.tau)
    if not magnolia:
        # Split the top leader out to the two shoulders instead of leaving
        # a flat stub above the last pair of lateral branches.
        for side in [-1.,1.]:
            outer_fork(m,tips,peak,H*(.095 if small else .085),
                       np.array([.172*R*side,.037*R,0.]),np.array([0.,R*.29,0.]),.14*r if small else .11*r,.47,lod,fine,
                       parent_r=t_w[-1] if fine else None, parent_dir=peak_dir if fine else None, at_end=fine)
    for k in range(n):
        t = (k+.35)/n
        phi = birth+2.399963*k+branch.uniform(-.21,.21)
        length = (.596 if oak else .574)*R*math.sqrt(1.-t**2*.92)
        if magnolia: length *= 0.98-.44*t
        direction = np.array([math.cos(phi),math.sin(phi),0.])
        lateral = np.array([-math.sin(phi),math.cos(phi),0.])
        width = R*branch.uniform(.327,.412) * (.926 if age_i==2 else .994)
        if magnolia: width *= 1.15-.35*t
        z = H*(crown_start + (.825-crown_start)*t) + (.31 if oak else .21)*width
        target = direction*length*branch.uniform(.91,1.08)
        target[2] = z
        # Stagger branch collars along the shaft and vary the pitch. The
        # upper arms have their own shoulder instead of radiating from a hub.
        tier = t*1.62
        trunk = [lean,leader,shoulder]
        start = trunk[int(tier)] + (trunk[int(tier)+1]-trunk[int(tier)])*(tier%1.)
        stem_wind = .033 + .096*min(tier,1.) + .187*max(tier-1.,0.)
        # The curve rises out of the fork, flattens toward the drip line
        # and lifts again. Keep some negative space between lower boughs.
        bend_lat = branch.uniform(-.454,.454)
        bend = start+(target-start)*(.44+.05*(k%2))+lateral*bend_lat*width
        bend[2] += width*(.12 if small else (.18 if k%2==0 else -.186))
        fork = bend*.58+target*.42
        end = target*(.82 if magnolia else .88)+lateral*width*(.44 if magnolia else .55 if small else .69)
        end[2] = target[2]+(.04 if magnolia else .14 if small else -.22)*width
        rad = max((.542-.332*t)*r, 0.022 if small else 0.026)
        if not lod:
            elbow = start*.53+bend*.47+lateral*(.096 if k%2 else -.117)*width
            elbow[2] += width*(.11 if k%3 else -.03) if small else width*(.094 if k%3 else -.048)
            elbow += direction*width*(.094 if k%3 else -.087)
            r_start = rad*1.12 if small else rad*1.19
            pts, w, a = curve([start,elbow,bend,target],[r_start,rad*.86 if small else rad*.903,rad*.64 if small else rad*.709,max(r_start*.33, 0.008) if small else rad*.226],
                  [stem_wind,stem_wind+.04,stem_wind+.12,.44],(1,2,2) if small else (2,3,3))
            bough(m,pts,w,a,5 if small else 6,.27+.03*k,cap=small or magnolia)
            fi = min(3 if small else 6, len(pts)-1)
            fork = pts[fi]      # the side limb leaves the bowed one where that really is
            if small:
                sf_r0 = min(rad*.52, w[fi]*.60)
                sf_start = _embed_root(fork, end - fork, w[fi])
                pts2, w2, a2 = curve([sf_start,sf_start*.5+end*.5+direction*width*.091+np.array([0.,0.,.08*width]),end],
                      [sf_r0, sf_r0*.64, max(sf_r0*.33, 0.005)],[.25,.31,.41],(1,2))
                bough(m,pts2,w2,a2,4,.29,cap=True)
            else:
                pts2, w2, a2 = curve([fork,fork*.5+end*.5+direction*width*.091,end],
                      [rad*.529,rad*.332,rad*.131],[.25,.31,.41],(2,2))
                bough(m,pts2,w2,a2,5,.29,cap=magnolia)  # magnolias: closed ends, never an open tube under the crown
            if magnolia:
                twig = target+.28*width*direction+.14*width*lateral
                twig[2] += .26*width
                branch_tip(m,target,twig,.24*rad,.44)
            else:
                p_end_dir = pts[-1] - pts[-2]
                p2_end_dir = pts2[-1] - pts2[-2]
                p_bend, w_bend, _ = _curve_at(pts, w, 0.60) if small else (bend, rad*.709, None)
                p_elbow, w_elbow, _ = _curve_at(pts, w, 0.22) if small else (elbow, rad*.903, None)
                outer_fork(m,tips,pts[-1] if small else target,width*(.38+.24*t),direction*width*.71,lateral*width,.36*rad if small else .318*rad,.44,False,small,
                           parent_r=w[-1] if small else None, parent_dir=p_end_dir if small else None, at_end=small)
                outer_fork(m,tips,pts2[-1] if small else end,width*.36,(direction*.19+lateral*.44)*width,direction*width,.26*rad if small else .202*rad,.41,False,small,
                           parent_r=w2[-1] if small else None, parent_dir=p2_end_dir if small else None, at_end=small)
                outer_fork(m,tips,p_bend,width*.86,(direction*.56-lateral*.44)*width,lateral*width,.48*rad if small else .456*rad,stem_wind+.12,False,small,
                           parent_r=w_bend if small else None)
                branch_tip(m,fork,fork+np.array([0.,0.,.57])*width+.31*width*lateral,.26*rad if small else .198*rad,.25,sides=3,blunt=small,parent_r=w[fi] if small else None)
                offshoot = p_elbow + (.341*direction - .37*lateral)*width
                offshoot[2] += width*.86
                off_mid, off_r = branch_tip(m,p_elbow,offshoot,.38*rad if small else .359*rad,stem_wind+.04,sides=3,curved=small,blunt=small,parent_r=w_elbow if small else None)
                branch_tip(m,off_mid if small else .5*(elbow+offshoot),offshoot+lateral*.46*width,.24*rad if small else .196*rad,.28,sides=3,blunt=small,parent_r=off_r if small else None)
        else:
            # LOD1 keeps its original 3-face cones on every species: same triangle count as before (tapering to a point, they
            # never read as sawn-off ends at the middle distance).
            if fine:
                r_start = max(rad * 1.05, 0.020)
                r_end = max(r_start * 0.33, 0.007)
                pts, w, a = curve([start, bend, target], [r_start, r_start * 0.65, r_end], [stem_wind, stem_wind + .10, .44], (1, 1))
                bough(m, pts, w, a, 3, .30, cap=True)
                if not magnolia:
                    outer_fork(m, tips, pts[-1], width * (.46 + .23 * t), direction * width * .62, lateral * width, r_end * 0.46, .46, True, True,
                               parent_r=w[-1], parent_dir=pts[-1] - pts[-2], at_end=True)
                    join, jw = pts[1], w[1]
                    tip2 = end + (.18 * direction + .16 * lateral) * width + np.array([0., 0., width * 0.22])
                    j_in = _embed_root(join, tip2 - join, jw)
                    mid2 = (j_in + tip2) * 0.5 + np.array([0., 0., width * 0.14])
                    j_r0 = min(rad * 0.44, jw * 0.46)
                    bough(m, [j_in, mid2, tip2], [j_r0, j_r0 * 0.64, max(j_r0 * 0.33, 0.004)], [.30, .38, .44], 3, .32, cap=True)
            else:
                branch_tip(m,start,target,(.62-.36*t)*r,stem_wind)
                if not magnolia:
                    outer_fork(m,tips,target,width*(.40+.23*t),direction*width*.71,lateral*width,.31*rad,.5,True,False)
                    join = start*.38+target*.62
                    branch_tip(m,join,end+(.24*direction+.19*lateral)*width,.38*rad,.33)
        first = len(m.p)
        tinge = branch.uniform(.08,.87)
        high = min(width*(.697 if oak else .56 if dogwood else .95 if magnolia else .832),H*(.25 if magnolia else .192))
        if lod:
            blob(m,leaf,target,width*1.08,high*1.05,crown,tinge,False,phi,.02,.14,MID_LOBE)
            blob(m,leaf,end,width*.80,high*.78,crown,tinge+.12,False,phi,.02,.12,FAR_LOBE)
            for j in (0,1):
                q = target + ((.814 if j==1 else .553)*direction+.61*lateral*(j-1))*width
                q[2] += ((-.22 if magnolia else -.399) if j else .268)*high
                blob(m,leaf,q,width*.60,high*.53,crown,tinge+.09*(1-j),False,phi,.02,.12,FAR_LOBE)
            for i in range(first,len(m.p)):
                m.sprays[i] = k+1
                m.bc[i] = target
            continue
        lumps = [(target,width,high,tinge),(end,width*.749,high*.728,tinge+.12)]
        mag_dz = (.26, -.12, -.30)
        for j in range(3):
            q = target + ((.814 if j==1 else .553)*direction+.61*lateral*(j-1))*width
            q[2] += (mag_dz[j] if magnolia else (-.399 if j else .268))*high
            lumps.append((q,width*.534,high*(.52 if magnolia else .466),tinge+.09*(1-j)))
        leaf_mass(m,sprays,lumps,crown,4,(24,30,32)[age_i],pivot=target*.68+end*.32,
                  puff=.18 if magnolia else .23, drop=.06 if magnolia else .04)
        # Wind and winter thinning act on the group, never leaving an
        # individual outer lobe hanging in the air without a twig.
        for i in range(first,len(m.p)):
            m.sprays[i] = k+1
            m.bc[i] = target
    # Rounded cap and an occluded core bind the upper canopy. Magnolias keep a full lower core so their
    # dense evergreen skirt never reads hollow or flat-cut underneath; broadleafs stay open below for forks.
    first = len(m.p)
    if lod:
        if magnolia:
            blob(m,leaf,np.array([0,0,H*.54]),R*.60,H*.31,crown,.45,False,birth,.02,.10,INNER_CORE)
        else:
            blob(m,leaf,np.array([0,0,H*.694]),R*.565,H*.231,crown,.45,False,birth,.025,.10,INNER_CORE)
    else:
        core_lumps = [(np.array([0,0,H*.694]),R*.53,H*.225,.45),(np.array([.084*R,-.07*R,H*.866]),R*.44,H*.12,.587)]
        if magnolia:
            core_lumps.append((np.array([-.04*R,.04*R,H*.43]),R*.56,H*.24,.40))
        leaf_mass(m,sprays,core_lumps,
                  crown,4,30,puff=.22,pivot=np.array([0,0,H*(.62 if magnolia else .76)]))
    for i in range(first,len(m.p)):
        m.sprays[i] = 29
        m.bc[i] = np.array([0.,0.,H*.796])
    return m,crown


def build_tree(species, age_i, lod, trunk_k=1.0):
    H = DIMS[species][0][age_i]
    R = DIMS[species][1][age_i]
    rng = np.random.default_rng(4000 + list(DIMS).index(species) * 31 + age_i * 7)
    m = Mesh()
    age = AGES[age_i]
    trunk_r = max(0.14, {'young': 0.17, 'medium': 0.3, 'mature': 0.48}[age] * (0.6 if species == 'crepe_myrtle' else (0.8 if species == 'dogwood' else 1.0))) * trunk_k
    sides = 4 if lod else 6

    def limbs(z0, pts, k=0.4):
        for p in pts:
            prism(m, (0, 0, z0), tuple(np.asarray(p) * np.array([0.85, 0.85, 1.0])), trunk_r * k, trunk_r * k * 0.35, 4, 0.05, 0.3)

    if species in ('willow_oak', 'red_maple', 'river_birch', 'dogwood', 'southern_magnolia'):
        return forked_tree(species, age_i, lod, H, R, trunk_r)
    if species == 'loblolly_pine':                     # tall bare trunk, flat-topped irregular puffs
        lo = H * 0.58
        zc = H * 0.8
        crown = (np.array([0, 0, zc]), R * 0.9, H * 0.2)
        lean = np.array([rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), 0.0])
        prism(m, (0, 0, 0), tuple(lean + [0, 0, lo]), trunk_r * 1.15, trunk_r * 0.8, sides, 0.0, 0.05)
        prism(m, tuple(lean + [0, 0, lo]), (0, 0, H * 0.95), trunk_r * 0.8, trunk_r * 0.2, sides, 0.05, 0.2)
        n = (5, 7, 9)[age_i]
        pts = []
        for j in range(n):
            a = j * 2.39996 + rng.uniform(-0.3, 0.3)
            rr = R * 0.62 * math.sqrt((j + 0.6) / n)
            z = H * 0.9 - (H * 0.26) * (rr / R) - rng.uniform(0, H * 0.06)
            pts.append(np.array([math.cos(a) * rr, math.sin(a) * rr, z]))
        pts.append(np.array([0, 0, H * 0.88]))
        if not lod:
            limbs(lo + H * 0.05, pts[:-1], 0.45)
        blob(m, rng, np.array([0, 0, zc]), R * 0.45, H * 0.1, crown, rng.uniform(0, 1), True,
             **({'shape': MID_LOBE, 'like': ICO1} if lod else {}))
        for p in pts:
            r = R * 0.42 * rng.uniform(0.85, 1.1)
            cluster(m, rng, p, r, crown, lod, sats=3, flat=0.55, sat_k=0.6)
        return m, crown
    if species == 'crepe_myrtle':                      # several smooth stems in a vase, a mop of puffs on each
        zc = H * 0.74
        crown = (np.array([0, 0, zc]), R * 0.9, H * 0.28)
        # The far tier stands on the near tier's stems (it used to have three of its own, elsewhere).
        placed = build_tree(species, age_i, 0, trunk_k)[0].stems if lod else []
        m.stems = []
        wood = np.random.default_rng(611 + age_i)

        def bunch(first, group, pivot):     # leaves of one stem live, thin out and fall together (UV2.y, as on the forked trees)
            for i in range(first, len(m.p)):
                m.sprays[i] = group
                m.bc[i] = np.asarray(pivot, float)

        first = len(m.p)
        blob(m, rng, np.array([0, 0, zc]), R * 0.55, H * 0.2, crown, rng.uniform(0, 1), not lod, shape=MID_LOBE if lod else None)
        bunch(first, 29, (0, 0, zc))
        for s in range(len(placed) or (3, 4, 5)[age_i]):
            a, size = placed[s] if lod else (s * math.tau / (3, 4, 5)[age_i] + rng.uniform(-0.25, 0.25), 0.)
            d = np.array([math.cos(a), math.sin(a), 0.0])
            side = np.array([-d[1], d[0], 0.])
            top = d * R * 0.45 + np.array([0, 0, H * 0.74])
            mid = d * R * 0.12 + np.array([0, 0, H * 0.32])
            # December 2026: the stem grows on through its leaves and forks, so a bare tree in winter is a vase of fine twigs, not
            # a handful of stubs (with a clump or two left floating).
            low = d * R * .06 + np.array([0, 0, H * .14]) + side * trunk_r * .45
            head = top * .94 + side * wood.uniform(-.06, .06) * R
            upper = mid * .42 + head * .58 - d * R * .05 + side * wood.uniform(-.06, .06) * R
            if lod:  # LOD1: the old two-piece stem (its triangle budget)
                prism(m, d * trunk_r * .3, tuple(mid), trunk_r * 1.1, trunk_r * .8, 3, 0.0, 0.05)
                branch_tip(m, mid, head, trunk_r * .8, .05)
            else:
                pts, w, wa = curve([d * trunk_r * .3, low, mid, upper, head],
                                   [trunk_r * 1.22, trunk_r * .96, trunk_r * .74, trunk_r * .52, max(trunk_r * .34, 0.008)], [0., .01, .05, .12, .24], (1, 1, 2, 1))
                bough(m, pts, w, wa, 5, .5, cap=True)
                # Graceful upper V-fork embedded inside the stem, tapering to ~1/3 thickness.
                fi = len(pts) // 2 + 1
                fork_p, fork_pw = pts[fi], w[fi]
                fork_dir = d * .7 + side * (1.0 if s % 2 == 0 else -1.0) * .55
                fork_dir /= np.linalg.norm(fork_dir) + 1e-9
                fork_end = fork_p + fork_dir * R * .34 + np.array([0., 0., H * .22])
                fp_in = _embed_root(fork_p, fork_end - fork_p, fork_pw)
                fr0 = min(trunk_r * .52, fork_pw * .76)
                bough(m, [fp_in, (fp_in + fork_end) * .5 + np.array([0., 0., H * .05]), fork_end],
                      [fr0, fr0 * .64, max(fr0 * .33, 0.005)], [.12, .18, .26], 3, .52, cap=True)
            for t, turn, far, rise in ((.42, -.90, .38, .19), (.58, .82, .40, .18), (.80, -.18, .32, .17)) + (() if lod else ((.70, 2.2, .28, .16),)):
                root, rw_here, _ = _curve_at(pts, w, t) if not lod else (mid + (head - mid) * t, None, None)
                turn += wood.uniform(-.2, .2)
                way = d * math.cos(turn) + side * math.sin(turn)
                outer_fork(m, wood, root, H * rise, way * R * far, np.cross([0., 0., 1.], way), trunk_r * (.52 - .20 * t), .16, bool(lod), not lod, parent_r=rw_here)
            first = len(m.p)
            if lod:
                blob(m, rng, top, size * 1.14, size, crown, rng.uniform(0, 1), False, yaw=rng.uniform(0, 6.28), shape=MID_LOBE)
            else:
                size = R * 0.46 * rng.uniform(0.9, 1.1)
                cluster(m, rng, top, size, crown, lod, sats=3)
            m.stems.append((a, size))
            bunch(first, s + 1, top)
        first = len(m.p)
        cluster(m, rng, np.array([0, 0, H * 0.86]), R * 0.4, crown, lod, sats=0 if lod else 2)
        bunch(first, 28, (0, 0, H * .86))
        return m, crown
    raise ValueError(species)


def fit(m, crown, H, R):
    """Height exactly H, horizontal extent at most 2R (the ps2 envelope); the blob centres move with the vertices."""
    P = np.array(m.p)
    B = np.array(m.bc)
    z0, z1 = P[:, 2].min(), P[:, 2].max()
    kz = H / max(z1 - z0, 1e-6)
    w = max(P[:, 0].max() - P[:, 0].min(), P[:, 1].max() - P[:, 1].min())
    k = min(1.0, 2.0 * R / max(w, 1e-6))
    sc = np.array([k, k, kz])
    sh = np.array([0, 0, -z0])
    m.p = list((P + sh) * sc)
    m.bc = list((B + sh) * sc)
    # normals: the inverse-transpose of the non-uniform scale
    N = np.array(m.n) / sc
    m.n = list(N / np.linalg.norm(N, axis=1, keepdims=True))
    m.blobs = [((c + sh) * sc, rx * k, rz * kz) for c, rx, rz in m.blobs]
    cc, crx, crz = crown
    return ((cc + sh) * sc, crx * k, crz * kz)


# --- b41 TREES2: limbed-up street trees ------------------------------------------------------------------------------
# The City's street trees over sidewalks (world_builder _inventory_trees) whose crowns hang below 2.6 m over the walk, as a
# city arborist prunes them: the lower limbs removed, a longer clear trunk, the crown raised. Per id, the lowest leaf at
# planting scale 1 (m): the 99th-100th percentile of what the kept street trees need (tools/probe_b41_trees2.gd: max over
# the walks a crown reaches of (2.6 - (foot - walk surface)) / planting scale), x 1.065 for canopy.gdshader's +-6 % height
# variety, + 5 cm. The crown keeps its shape and width; where the tree is tall enough the crown is shortened (top kept, as
# real limbing does) by at most LIMB_SQUASH, else the tree grows by the lift (young trees: a standard on a clear stem).
# Young trees grow by the lift: their crowns also grow by LIMB_GROW (a nursery standard, not a lollipop), and every clear
# trunk thickens with its stretch (LIMB_TRUNK).
LIMBED = {'dogwood_young': 4.56, 'dogwood_medium': 3.80, 'crepe_myrtle_young': 4.05, 'crepe_myrtle_medium': 3.72,
          'red_maple_young': 4.47, 'red_maple_medium': 5.30, 'southern_magnolia_young': 4.15, 'southern_magnolia_medium': 3.54,
          'southern_magnolia_mature': 3.55, 'willow_oak_young': 4.83}
LIMB_GROW = {'young': 1.2, 'medium': 1.0, 'mature': 1.0}


def limb_trunk(lb, L_t, sp=''):  # trunk radius factor for a clear trunk stretched from lb to L_t
    cap = 1.28 if sp == 'crepe_myrtle' else 1.55
    return min(cap, max(1.0, (L_t / lb) ** 0.30))
LIMB_SQUASH = 0.7
# = world_builder CARD_FAMILY: far cards are shared per family, so only the families' card ids get an impostor
LIMB_CARD_FAMILY = {'dogwood': 'red_maple', 'crepe_myrtle': 'red_maple'}


def lowest_leaf(meshes):
    return min(np.array(m.p)[np.array(m.c)[:, 2] > 0.5][:, 2].min() for m in meshes)


def limb_up(meshes, crown, H, L_t, g=1.0):
    """Raise every mesh's crown so its lowest leaf sits at L_t (one map for LOD0 and LOD1: no pop between them); a crown
    that grows (the tree is too short to shorten it) is also scaled by g round the trunk."""
    lb = lowest_leaf(meshes)
    T = H - lb
    if H - L_t >= LIMB_SQUASH * T:
        Tn, g = H - L_t, 1.0
    else:
        Tn = T * g
    k = Tn / T
    s2 = L_t / lb
    z_lo = min(0.35, lb * 0.45)

    def zmap(z):
        return np.where(z >= lb - 1e-6, L_t + (z - lb) * k, z * s2)

    def sxy_smooth(z):
        if abs(g - 1.0) < 1e-6:
            return np.ones_like(z)
        u = np.clip((z - z_lo) / max(lb - z_lo, 1e-4), 0.0, 1.0)
        return 1.0 + (g - 1.0) * (u * u * (3.0 - 2.0 * u))

    for m in meshes:
        P = np.array(m.p); B = np.array(m.bc); N = np.array(m.n); C = np.array(m.c)
        wood = C[:, 2] < 0.5
        root_mask = np.zeros(len(P), dtype=bool)
        if m.roots:
            root_mask[list(m.roots)] = True
        up = P[:, 2] >= lb - 1e-6
        B_old_z = B[:, 2].copy()
        s_xy = np.where(wood, sxy_smooth(B_old_z), np.where(up, g, 1.0))
        s_xy = np.where(root_mask, 1.0, s_xy)
        N[:, 2] /= np.where(root_mask, 1.0, np.where(up | wood, k, s2))
        N[:, :2] /= s_xy[:, None]
        B_new_z = np.where(root_mask, B_old_z, zmap(B_old_z))
        # Map wood vertices relative to their centerline so no limb ring tears vertically, and keep root buttresses grounded.
        P[:, 2] = np.where(root_mask, P[:, 2], np.where(wood, B_new_z + (P[:, 2] - B_old_z) * k, zmap(P[:, 2])))
        B[:, 2] = B_new_z
        P[:, :2] *= s_xy[:, None]
        B[:, :2] *= s_xy[:, None]
        m.p = list(P); m.bc = list(B)
        m.n = list(N / np.linalg.norm(N, axis=1, keepdims=True))
        m.blobs = [(np.array([c[0] * g, c[1] * g, float(zmap(np.array(c[2])))]), rx * g, rz * k) for c, rx, rz in m.blobs]
    cc, crx, crz = crown
    return (np.array([cc[0] * g, cc[1] * g, float(zmap(np.array(cc[2])))]), crx * g, crz * k), L_t + Tn, lb, g


def build_limbed_meshes(sp, ai, L_t):
    """LOD0 + LOD1 of the base tree, fitted, with the trunk thickened for the stretch it will get."""
    H, R = DIMS[sp][0][ai], DIMS[sp][1][ai]
    probe = []
    for lod in (0, 1):
        m, c = build_tree(sp, ai, lod)
        fit(m, c, H, R)
        probe.append(m)
    tk = limb_trunk(lowest_leaf(probe), L_t, sp)
    ms, crown = [], None
    for lod in (0, 1):
        m, c = build_tree(sp, ai, lod, tk)
        c = fit(m, c, H, R)
        ms.append(m)
        crown = c if lod == 0 else crown
    return ms, crown


def build_limbed(write, cards=True):
    meta = json.load(open(OUT / 'canopy_meta.json')) if (OUT / 'canopy_meta.json').exists() else {}
    for tid, L_t in LIMBED.items():
        sp, age = tid.rsplit('_', 1)
        ai = AGES.index(age)
        H, R = DIMS[sp][0][ai], DIMS[sp][1][ai]
        ms, crown = build_limbed_meshes(sp, ai, L_t)
        crown, Hn, lb, g = limb_up(ms, crown, H, L_t, LIMB_GROW[age])
        lid = f'{sp}_limbed_{age}'
        e = {'height_m': round(Hn, 3), 'crown_radius_m': round(R * g, 3), 'limbed_from': tid, 'crown_base_m': L_t}
        for lod, m in enumerate(ms):
            bake_vertex(m, crown, Hn)
            nm = lid + ('_lod1' if lod else '')
            e['tris_lod1' if lod else 'tris'] = len(m.i) // 3
            if write:
                write_glb(OUT / f'{nm}.glb', m, nm)
        # the far card: the family's first age (medium, mature, young) that has a limbed variant, as world_builder _card_id
        fam = LIMB_CARD_FAMILY.get(sp, sp)
        card_age = next((a for a in ('medium', 'mature', 'young') if f'{fam}_{a}' in LIMBED), None)
        if fam == sp and age == card_age:
            frame = json.load(open(PS2 / f'{tid}_impostor.json'))
            fh = max(frame['frame_height_m'], Hn * 1.15)
            fj = dict(frame)
            fj.update({'tree_height_m': Hn, 'frame_height_m': fh, 'frame_width_m': fh / 2, 'center_height_m': Hn / 2,
                       'quad_center_local': [0, Hn / 2, 0], 'source_glb': f'game/assets/v2/foliage/canopy/{lid}.glb',
                       'generator': 'assets-src/build_tree_canopy.py (b41 limbed-up)',
                       'lighting': 'grey shade (AO x top light x variation) / 2.2, no colour: world/canopy.gd sets season_tint = the '
                                   'species leaf colour at tint_mix 1 (world/impostor.gdshader: tint * lum * 2.2); tree-local normals'})
            e['impostor'] = True
            if write and cards:
                a, n = render_impostor(ms[0], fj, lid)
                for img, suf in ((a, ''), (n, '_normal')):
                    png = OUT / f'{lid}_impostor{suf}.png'
                    img.save(png, optimize=True)
                    imp = Path(str(png) + '.import')
                    if not imp.exists():  # PolISH2's halved atlases: the same import params (size_limit 1024) as the base set
                        base = (OUT / f'{tid}_impostor{suf}.png.import').read_text()
                        imp.write_text('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n' + base[base.index('[params]'):])
                (OUT / f'{lid}_impostor.json').write_text(json.dumps(fj, indent=2) + '\n')
        meta[lid] = e
        print(lid, e, 'lowest leaf was', round(lb, 2), flush=True)
    if write:
        json.dump(meta, open(OUT / 'canopy_meta.json', 'w'), indent=1)


def bake_vertex(m, crown, H):
    """COLOR_0: r wind weight, g ambient occlusion, (b leaf flag, a variation already set)."""
    P = np.array(m.p)
    N = np.array(m.n)
    C = np.array(m.c, float)
    leaf = C[:, 2] > 0.5
    cc, crx, crz = crown
    # occlusion by the other puffs: rays along 10 directions round the normal, 3 steps each
    bc = np.array([b[0] for b in m.blobs])
    brx = np.array([b[1] for b in m.blobs])
    brz = np.array([b[2] for b in m.blobs])
    dirs = np.array(fib(10, 0.15, 0.98))
    occ = np.zeros(len(P))
    step = np.array([0.35, 0.8, 1.6]) * max(crx, crz) * 0.32
    for i in np.nonzero(leaf)[0]:
        n = N[i]
        t = np.cross(n, [0, 0, 1.0] if abs(n[2]) < 0.9 else [1.0, 0, 0]); t /= np.linalg.norm(t)
        s = np.cross(n, t)
        D = dirs[:, 0:1] * t + dirs[:, 1:2] * s + dirs[:, 2:3] * n            # 10 x 3
        Q = P[i] + D[:, None, :] * step[None, :, None]                         # 10 x 3 x 3
        rel = (Q[:, :, None, :] - bc[None, None, :, :]) / np.stack([brx, brx, brz], 1)[None, None]
        inside = (rel ** 2).sum(-1) < 0.92                                     # 10 x 3 x nb
        hit = inside.any(-1).any(-1)
        occ[i] = hit.mean()
    e = np.sqrt((((P - cc) / np.array([crx, crx, crz])) ** 2).sum(1))          # 0 centre .. 1 crown surface
    inner = np.clip((e - 0.3) / 0.75, 0, 1)
    under = 0.5 + 0.5 * N[:, 2]
    fold = np.ones(len(P))
    for i, k in m.crease.items():
        fold[i] = k
    ao_leaf = fold * (1.0 - 0.55 * occ) * (0.5 + 0.5 * inner) * (0.78 + 0.22 * under)
    # bark: dark inside / under the crown, a little at the root
    zrel = P[:, 2] / H
    in_crown = e < 1.05
    ao_bark = np.where(in_crown, 0.5, 0.85) * (0.8 + 0.2 * np.clip(zrel * 6, 0, 1))
    C[:, 1] = np.clip(np.where(leaf, ao_leaf, ao_bark), 0.18, 1.0)
    # wind: leaves 0.45 at the crown base .. 1 at the top / rim; bark keeps its prism weights
    lo = cc[2] - crz
    hfrac = np.clip((P[:, 2] - lo) / max(2 * crz, 1e-6), 0, 1)
    C[:, 0] = np.where(leaf, 0.45 + 0.4 * hfrac + 0.15 * np.clip(e, 0, 1), C[:, 0])
    m.c = [list(x) for x in C]


def to_yup(a):
    a = np.asarray(a, float)
    return np.stack([a[..., 0], a[..., 2], -a[..., 1]], -1)


def write_glb(path, m, name):
    P = to_yup(np.array(m.p)).astype(np.float32)
    N = to_yup(np.array(m.n)).astype(np.float32)
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-6)
    C = np.array(m.c, np.float32)
    B = to_yup(np.array(m.bc)).astype(np.float32)
    UV = B[:, 0:2].copy()
    # UV2.y identifies a group of leaves growing from one branch. Leave
    # it at zero on conifers and shrubs, which thin by individual lobe.
    groups = np.zeros(len(B), np.float32)
    for i, branch in m.sprays.items():
        groups[i] = .01 + .98*((branch*.61803398875)%1.)
    UV2 = np.stack([B[:, 2], groups], 1).astype(np.float32)
    I = np.array(m.i, np.uint16 if len(P) < 65535 else np.uint32)
    blobs = [P.tobytes(), N.tobytes(), C.tobytes(), UV.tobytes(), UV2.tobytes(), I.tobytes()]
    specs = [(34962, 5126, 'VEC3', len(P), P.min(0).tolist(), P.max(0).tolist()), (34962, 5126, 'VEC3', len(N), None, None),
             (34962, 5126, 'VEC4', len(C), None, None), (34962, 5126, 'VEC2', len(UV), None, None), (34962, 5126, 'VEC2', len(UV2), None, None),
             (34963, 5123 if I.dtype == np.uint16 else 5125, 'SCALAR', len(I), None, None)]
    views, accessors, binary = [], [], b''
    for k, (b, sp) in enumerate(zip(blobs, specs)):
        binary += b'\0' * ((-len(binary)) % 4)
        views.append({'buffer': 0, 'byteOffset': len(binary), 'byteLength': len(b), 'target': sp[0]})
        binary += b
        acc = {'bufferView': k, 'componentType': sp[1], 'count': sp[3], 'type': sp[2]}
        if sp[4] is not None:
            acc['min'], acc['max'] = sp[4], sp[5]
        accessors.append(acc)
    binary += b'\0' * ((-len(binary)) % 4)
    j = {'asset': {'version': '2.0', 'generator': 'assets-src/build_tree_canopy.py'},
         'scene': 0, 'scenes': [{'nodes': [0]}], 'nodes': [{'mesh': 0, 'name': name}],
         'meshes': [{'name': name, 'primitives': [{'attributes': {'POSITION': 0, 'NORMAL': 1, 'COLOR_0': 2, 'TEXCOORD_0': 3, 'TEXCOORD_1': 4},
                                                    'indices': 5, 'material': 0}]}],
         'materials': [{'name': 'canopy', 'pbrMetallicRoughness': {'baseColorFactor': [0.3, 0.5, 0.25, 1.0], 'metallicFactor': 0.0, 'roughnessFactor': 0.9}}],
         'bufferViews': views, 'accessors': accessors, 'buffers': [{'byteLength': len(binary)}]}
    jb = json.dumps(j, separators=(',', ':')).encode()
    jb += b' ' * ((-len(jb)) % 4)
    with open(path, 'wb') as f:
        f.write(struct.pack('<4sII', b'glTF', 2, 12 + 8 + len(jb) + 8 + len(binary)))
        f.write(struct.pack('<I4s', len(jb), b'JSON')); f.write(jb)
        f.write(struct.pack('<I4s', len(binary), b'BIN\0')); f.write(binary)


# --- impostors -------------------------------------------------------------------------------------------------------
SS = 2  # supersampling


DECIDUOUS = {'willow_oak', 'red_maple', 'dogwood', 'crepe_myrtle', 'river_birch'}


def _winter_twig_mesh(m, frame):
    """Build a bare-wood-only copy of near mesh m for winter impostor cards: drops all leaves, ensures fine limbs
    and outer twigs stay >= ~1.4 imported texels wide so alpha_cut=0.5 keeps an airy, legible branch crown at 190-700 m."""
    P = np.array(m.p, float)
    N = np.array(m.n, float)
    C = np.array(m.c, float)
    B = np.array(m.bc, float)
    I = np.array(m.i, int).reshape(-1, 3)
    wood_v = C[:, 2] < 0.5
    wood_tri = wood_v[I].all(axis=1)
    I_w = I[wood_tri]
    fw = float(frame['frame_width_m'])
    # Imported atlas is 1024x512 (128x256 per frame); floor radius at ~0.78 imported texel so outer twigs survive mip 1-2.
    min_r = fw / 128.0 * 0.78
    P_out = P.copy()
    rad_vec = P - B
    rad_len = np.linalg.norm(rad_vec, axis=1)
    thin_mask = wood_v & (rad_len > 1e-5) & (rad_len < min_r)
    scale = np.ones(len(P))
    scale[thin_mask] = min_r / rad_len[thin_mask]
    # Also gently thicken mid-limbs slightly so forks read continuously across distance.
    mid_mask = wood_v & (rad_len >= min_r) & (rad_len < min_r * 2.2)
    scale[mid_mask] = 1.20
    P_out[wood_v] = B[wood_v] + rad_vec[wood_v] * scale[wood_v, None]
    out = Mesh()
    out.p = list(P_out)
    out.n = list(N)
    out.c = [list(c) for c in C]
    out.bc = list(B)
    out.i = list(I_w.reshape(-1))
    # Add short connected bare twig forks directly at outer wood tips (never detached from limbs).
    wood_centers = B[wood_v]
    z_hi = float(wood_centers[:, 2].max()) if len(wood_centers) else 1.0
    rng = np.random.default_rng(int(fw * 1000) + len(I_w))
    twig_r = min_r * 0.80
    seen_c = []
    # Prefer outermost upper wood vertices as connected twig roots
    order = np.argsort(-(wood_centers[:, 0] ** 2 + wood_centers[:, 1] ** 2 + (wood_centers[:, 2] * 0.6) ** 2))
    for idx_w in order:
        c = wood_centers[idx_w]
        if c[2] < z_hi * 0.36:
            continue
        if any(np.linalg.norm(c - prev) < max(fw * 0.08, 0.45) for prev in seen_c):
            continue
        seen_c.append(c)
        if len(seen_c) > 36:
            break
        out_dir = np.array([c[0], c[1], 0.0])
        on = np.linalg.norm(out_dir)
        out_dir = out_dir / on if on > 0.1 else np.array([1.0, 0.0, 0.0])
        side = np.array([-out_dir[1], out_dir[0], 0.0])
        for j in (-1, 1):
            ang = j * 0.52 + rng.uniform(-0.18, 0.18)
            d = out_dir * math.cos(ang) + side * math.sin(ang) + np.array([0.0, 0.0, rng.uniform(0.45, 0.95)])
            d /= np.linalg.norm(d) + 1e-9
            L = max(fw * rng.uniform(0.06, 0.10), min_r * 4.5)
            p1 = c + d * L
            pm = (c + p1) * 0.5 + np.array([0.0, 0.0, L * 0.10])
            bough(out, [c, pm, p1], [twig_r, twig_r * 0.82, twig_r * 0.60], [0.4, 0.45, 0.5], 3, 0.45, cap=True)
    return out


def shade_of(m, winter_wood=False):
    """The grey the canopy shader's albedo would have before the species colour: variation x AO x top light (leaves),
    or bark shading scaled to 1.0 range for winter bare-wood impostors (tinted by BARK[sp] in canopy.gd)."""
    C = np.array(m.c)
    N = to_yup(np.array(m.n))
    up = N[:, 1]
    leaf = C[:, 2] > 0.5
    ao = C[:, 1]
    var = C[:, 3]
    if winter_wood:
        return (0.72 + 0.28 * ao) * (0.86 + 0.28 * (up * 0.5 + 0.5))
    s_leaf = (0.9 + 0.2 * var) * (1.0 + 0.35 * (up * 0.5 + 0.5) - 0.175) * (1.0 - 0.75 * (1.0 - ao))  # = canopy.gdshader
    s_bark = 0.3 * (0.6 + 0.4 * ao)
    return np.where(leaf, s_leaf, s_bark)


def render_impostor(m, frame, tid, winter_wood=False):
    """Rasterise 8 x 2 orthographic frames exactly as world/impostor.gdshader displays them: column u along the billboard's
    right = (-d.z, 0, d.x) (d = flat direction to the camera, az 0 = camera on -Z), rows top = center_h + frame_h / 2."""
    if winter_wood:
        m = _winter_twig_mesh(m, frame)
    fw, fh, ch = frame['frame_width_m'], frame['frame_height_m'], frame['center_height_m']
    W, Hh = 256 * SS, 512 * SS
    P = to_yup(np.array(m.p))
    N = to_yup(np.array(m.n))
    S = shade_of(m, winter_wood=winter_wood)
    I = np.array(m.i).reshape(-1, 3)
    alb = np.zeros((1024, 2048, 4), np.uint8)
    nrm = np.zeros((1024, 2048, 4), np.uint8)
    for row, el in enumerate([0.0, 30.0]):
        e = math.radians(el)
        for col in range(8):
            a = col * math.tau / 8
            d = np.array([math.sin(a), 0.0, -math.cos(a)])                   # flat direction to the camera
            right = np.array([-d[2], 0.0, d[0]])
            view = np.array([d[0] * math.cos(e), math.sin(e), d[2] * math.cos(e)])  # towards the camera
            upv = np.array([-d[0] * math.sin(e), math.cos(e), -d[2] * math.sin(e)])
            rel = P - np.array([0, ch, 0])
            sx = (rel @ right / fw + 0.5) * W
            sy = (0.5 - rel @ upv / fh) * Hh
            sz = rel @ view
            zb = np.full((Hh, W), -1e9)
            cb = np.zeros((Hh, W)); nb = np.zeros((Hh, W, 3)); ab = np.zeros((Hh, W), bool)
            for t in I:
                x, y, z = sx[t], sy[t], sz[t]
                x0, x1 = int(max(0, math.floor(x.min()))), int(min(W - 1, math.ceil(x.max())))
                y0, y1 = int(max(0, math.floor(y.min()))), int(min(Hh - 1, math.ceil(y.max())))
                if x1 < x0 or y1 < y0:
                    continue
                den = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
                if abs(den) < 1e-9:
                    continue
                gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
                w0 = ((y[1] - y[2]) * (gx - x[2]) + (x[2] - x[1]) * (gy - y[2])) / den
                w1 = ((y[2] - y[0]) * (gx - x[2]) + (x[0] - x[2]) * (gy - y[2])) / den
                w2 = 1 - w0 - w1
                inside = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
                if not inside.any():
                    continue
                zz = w0 * z[0] + w1 * z[1] + w2 * z[2]
                sub = zb[y0:y1 + 1, x0:x1 + 1]
                upd = inside & (zz > sub)
                if not upd.any():
                    continue
                sub[upd] = zz[upd]
                cb[y0:y1 + 1, x0:x1 + 1][upd] = (w0 * S[t[0]] + w1 * S[t[1]] + w2 * S[t[2]])[upd]
                nn = w0[..., None] * N[t[0]] + w1[..., None] * N[t[1]] + w2[..., None] * N[t[2]]
                nb[y0:y1 + 1, x0:x1 + 1][upd] = nn[upd]
                ab[y0:y1 + 1, x0:x1 + 1][upd] = True
            # downsample: coverage -> alpha, colour / normal averaged over covered samples
            cov = ab.reshape(512, SS, 256, SS).mean((1, 3))
            cs = (cb * ab).reshape(512, SS, 256, SS).sum((1, 3)) / np.maximum(ab.reshape(512, SS, 256, SS).sum((1, 3)), 1)
            ns = (nb * ab[..., None]).reshape(512, SS, 256, SS, 3).sum((1, 3))
            ns /= np.maximum(np.linalg.norm(ns, axis=-1, keepdims=True), 1e-6)
            cs = _dilate(cs, cov)
            ns = _dilate(ns, cov)
            lin = np.clip(cs / 2.2, 0, 1)
            srgb = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * lin ** (1 / 2.4) - 0.055)
            ys, xs = row * 512, col * 256
            g = (srgb * 255 + 0.5).astype(np.uint8)
            alb[ys:ys + 512, xs:xs + 256, 0] = g
            alb[ys:ys + 512, xs:xs + 256, 1] = g
            alb[ys:ys + 512, xs:xs + 256, 2] = g
            cov_out = np.clip(cov * 1.35, 0.0, 1.0) if winter_wood else cov
            alb[ys:ys + 512, xs:xs + 256, 3] = (cov_out * 255 + 0.5).astype(np.uint8)
            nrm[ys:ys + 512, xs:xs + 256, :3] = np.clip((ns * 0.5 + 0.5) * 255 + 0.5, 0, 255).astype(np.uint8)
            nrm[ys:ys + 512, xs:xs + 256, 3] = alb[ys:ys + 512, xs:xs + 256, 3]
    return Image.fromarray(alb, 'RGBA'), Image.fromarray(nrm, 'RGBA')


def write_winter_cards():
    """Render bare-crown winter impostor atlases (same 8x2 layout & framing) for deciduous canopy cards only."""
    for sp in DECIDUOUS:
        for ai, age in enumerate(AGES):
            tid = f'{sp}_{age}'
            base_js = OUT / f'{tid}_impostor.json'
            if not base_js.exists():
                continue
            fj = json.load(open(base_js))
            m, crown = build_tree(sp, ai, 0)
            crown = fit(m, crown, DIMS[sp][0][ai], DIMS[sp][1][ai])
            bake_vertex(m, crown, DIMS[sp][0][ai])
            a, n = render_impostor(m, fj, tid, winter_wood=True)
            for img, suf in ((a, ''), (n, '_normal')):
                png = OUT / f'{tid}_winter_impostor{suf}.png'
                img.save(png, optimize=True)
                imp = Path(str(png) + '.import')
                if not imp.exists() and (OUT / f'{tid}_impostor{suf}.png.import').exists():
                    base = (OUT / f'{tid}_impostor{suf}.png.import').read_text()
                    imp.write_text('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n' + base[base.index('[params]'):])
            wfj = dict(fj)
            wfj['lighting'] = 'winter bare wood grey shade / 2.2, no leaves: world/canopy.gd sets season_tint = species bark colour'
            (OUT / f'{tid}_winter_impostor.json').write_text(json.dumps(wfj, indent=2) + '\n')
            print('winter_card', tid, flush=True)
    for tid, L_t in LIMBED.items():
        sp, age = tid.rsplit('_', 1)
        if sp not in DECIDUOUS:
            continue
        lid = f'{sp}_limbed_{age}'
        base_js = OUT / f'{lid}_impostor.json'
        if not base_js.exists():
            continue
        ai = AGES.index(age)
        H, R = DIMS[sp][0][ai], DIMS[sp][1][ai]
        ms, crown = build_limbed_meshes(sp, ai, L_t)
        crown, Hn, _, _ = limb_up(ms, crown, H, L_t, LIMB_GROW[age])
        bake_vertex(ms[0], crown, Hn)
        fj = json.load(open(base_js))
        a, n = render_impostor(ms[0], fj, lid, winter_wood=True)
        for img, suf in ((a, ''), (n, '_normal')):
            png = OUT / f'{lid}_winter_impostor{suf}.png'
            img.save(png, optimize=True)
            imp = Path(str(png) + '.import')
            if not imp.exists() and (OUT / f'{lid}_impostor{suf}.png.import').exists():
                base = (OUT / f'{lid}_impostor{suf}.png.import').read_text()
                imp.write_text('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n' + base[base.index('[params]'):])
        wfj = dict(fj)
        wfj['lighting'] = 'winter bare wood grey shade / 2.2, no leaves: world/canopy.gd sets season_tint = species bark colour'
        (OUT / f'{lid}_winter_impostor.json').write_text(json.dumps(wfj, indent=2) + '\n')
        print('winter_card', lid, flush=True)


def _dilate(a, cov, it=6):
    """Spread covered texels' values into the empty border (no dark halos once the mips average them in)."""
    a = a.copy()
    known = cov > 0
    for _ in range(it):
        acc = np.zeros_like(a); cnt = np.zeros(cov.shape)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            sh = np.roll(np.roll(a, dy, 0), dx, 1)
            kn = np.roll(np.roll(known, dy, 0), dx, 1)
            acc += sh * (kn[..., None] if a.ndim == 3 else kn)
            cnt += kn
        fill = (~known) & (cnt > 0)
        if a.ndim == 3:
            a[fill] = acc[fill] / cnt[fill][:, None]
        else:
            a[fill] = acc[fill] / cnt[fill]
        known = known | fill
    return a


# --- shrubs (the Quaternius shrub_round / shrub_hedge / shrub_flowering envelopes: foundation plantings, park edges) ---------
SHRUBS = {'shrub_round': (1.74, 1.67, 1.1), 'shrub_hedge': (2.5, 0.95, 1.6), 'shrub_flowering': (2.46, 0.97, 1.6)}  # x, y, height


def build_shrub(kind, lod):
    sx, sy, H = SHRUBS[kind]
    rng = np.random.default_rng(7000 + list(SHRUBS).index(kind) * 13)
    m = Mesh()
    crown = (np.array([0, 0, H * 0.42]), max(sx, sy) * 0.5, H * 0.55)
    if kind == 'shrub_round':
        blob(m, rng, np.array([0, 0, H * 0.42]), sx * 0.42, H * 0.5, crown, rng.uniform(0, 1), not lod)
        for d in fib(5 if lod else 7, -0.1, 0.9):
            q = np.array([0, 0, H * 0.42]) + d * np.array([sx * 0.3, sy * 0.3, H * 0.32])
            blob(m, rng, q, sx * 0.24, H * 0.26, crown, rng.uniform(0, 1), not lod, yaw=rng.uniform(0, 6.28))
    else:
        n = 3 if lod else 4
        for i in range(n):
            x = (i - (n - 1) / 2) * sx * 0.78 / (n - 1)
            blob(m, rng, np.array([x, 0, H * 0.45]), sx * 0.27, H * 0.44, crown, rng.uniform(0, 1), not lod, yaw=rng.uniform(0, 6.28))
            if not lod:
                blob(m, rng, np.array([x + rng.uniform(-0.1, 0.1), rng.uniform(-0.08, 0.08), H * 0.8]), sx * 0.17, H * 0.2, crown, rng.uniform(0, 1), True)
    return m, crown


def fit_box(m, crown, sx, sy, H):
    P = np.array(m.p); B = np.array(m.bc)
    lo, hi = P.min(0), P.max(0)
    sc = np.array([sx / (hi[0] - lo[0]), sy / (hi[1] - lo[1]), H / (hi[2] - lo[2])])
    sh = np.array([-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2]])
    m.p = list((P + sh) * sc); m.bc = list((B + sh) * sc)
    N = np.array(m.n) / sc
    m.n = list(N / np.linalg.norm(N, axis=1, keepdims=True))
    m.blobs = [((c + sh) * sc, rx * sc[0], rz * sc[2]) for c, rx, rz in m.blobs]
    cc, crx, crz = crown
    return ((cc + sh) * sc, crx * sc[0], crz * sc[2])


def build_shrubs(write):
    for kind, (sx, sy, H) in SHRUBS.items():
        for lod in (0, 1):
            if lod and kind == 'shrub_hedge':
                continue  # no _lod1 source for the hedge
            m, crown = build_shrub(kind, lod)
            crown = fit_box(m, crown, sx, sy, H)
            bake_vertex(m, crown, H)
            # Sink the rounded underside into the turf so shrubs never read as floating balloons on slopes.
            m.p = [[p[0], p[1], p[2] - 0.22] for p in m.p]
            m.bc = [[b[0], b[1], b[2] - 0.22] for b in m.bc]
            C = np.array(m.c); C[:, 0] *= 0.5; m.c = [list(x) for x in C]   # shrubs sway half as much
            nm = kind + ('_lod1' if lod else '')
            if write:
                write_glb(OUT / f'{nm}.glb', m, nm)
            print(nm, len(m.i) // 3, 'tris', flush=True)


# --- preview (design iteration only; the game shades with world/canopy.gdshader) ---------------------------------------
PREVIEW_LEAF = {'summer': {'willow_oak': '#4F7A35', 'red_maple': '#4E7D34', 'loblolly_pine': '#2F5532', 'dogwood': '#507E37',
                           'southern_magnolia': '#2C4E2A', 'crepe_myrtle': '#5B8A3A', 'river_birch': '#6B9142'},
                'fall': {'willow_oak': '#B0702E', 'red_maple': '#C8331E', 'loblolly_pine': '#2F5532', 'dogwood': '#9E2A2A',
                         'southern_magnolia': '#2C4E2A', 'crepe_myrtle': '#D8642A', 'river_birch': '#D9B23A'}}
BARK = {'willow_oak': '#5A4A3E', 'red_maple': '#6A6058', 'loblolly_pine': '#6E4A36', 'dogwood': '#5C4E44',
        'southern_magnolia': '#6C6A62', 'crepe_myrtle': '#B48C74', 'river_birch': '#D8D0C4'}


def _lin(h):
    c = np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)]) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def preview(path, season='summer', ages=(1, 2)):
    """A lineup lit by a low warm sun + sky fill, every species at the given ages, side by side (1 px = 4 cm)."""
    tiles = []
    for sp in DIMS:
        for ai in ages:
            m, crown = build_tree(sp, ai, 0)
            crown = fit(m, crown, DIMS[sp][0][ai], DIMS[sp][1][ai])
            bake_vertex(m, crown, DIMS[sp][0][ai])
            H, R = DIMS[sp][0][ai], DIMS[sp][1][ai]
            fw = max(2 * R, H * 0.5) * 1.1
            P = to_yup(np.array(m.p)); N = to_yup(np.array(m.n)); C = np.array(m.c)
            S = shade_of(m)
            L = np.array([0.5, 0.6, -0.62]); L /= np.linalg.norm(L)
            lam = np.clip(N @ L, 0, 1)
            sky = 0.35 + 0.25 * (N[:, 1] * 0.5 + 0.5)
            leaf = C[:, 2] > 0.5
            col = np.where(leaf[:, None], _lin(PREVIEW_LEAF[season][sp])[None] * 2.2, _lin(BARK[sp])[None] / 0.32 * 0.9) * S[:, None]
            rgb = col * (lam[:, None] * np.array([1.0, 0.93, 0.8]) * 1.1 + sky[:, None] * np.array([0.75, 0.85, 1.0]) * C[:, 1:2])
            px = 25.0
            W, Hp = int(fw * px), int(H * 1.08 * px)
            img = np.zeros((Hp, W, 3)); zb = np.full((Hp, W), -1e9); cov = np.zeros((Hp, W), bool)
            e = math.radians(8); d = np.array([0.0, 0, -1.0])
            right = np.array([-d[2], 0, d[0]]); view = np.array([0, math.sin(e), -math.cos(e)]); upv = np.array([0, math.cos(e), math.sin(e)])
            sx = (P @ right / fw + 0.5) * W; sy = Hp - 2 - (P @ upv) * px; sz = P @ view
            for t in np.array(m.i).reshape(-1, 3):
                x, y, z = sx[t], sy[t], sz[t]
                x0, x1 = int(max(0, x.min())), int(min(W - 1, x.max() + 1)); y0, y1 = int(max(0, y.min())), int(min(Hp - 1, y.max() + 1))
                den = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
                if x1 < x0 or y1 < y0 or abs(den) < 1e-9: continue
                gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
                w0 = ((y[1] - y[2]) * (gx - x[2]) + (x[2] - x[1]) * (gy - y[2])) / den
                w1 = ((y[2] - y[0]) * (gx - x[2]) + (x[0] - x[2]) * (gy - y[2])) / den
                w2 = 1 - w0 - w1
                ins = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
                zz = w0 * z[0] + w1 * z[1] + w2 * z[2]
                sub = zb[y0:y1 + 1, x0:x1 + 1]; upd = ins & (zz > sub)
                sub[upd] = zz[upd]
                c = w0[..., None] * rgb[t[0]] + w1[..., None] * rgb[t[1]] + w2[..., None] * rgb[t[2]]
                img[y0:y1 + 1, x0:x1 + 1][upd] = c[upd]; cov[y0:y1 + 1, x0:x1 + 1][upd] = True
            bg = _lin('#BFD8EE')
            img = np.where(cov[..., None], img, bg)
            img = np.where(img <= 0.0031308, img * 12.92, 1.055 * np.clip(img, 0, None) ** (1 / 2.4) - 0.055)
            tiles.append((np.clip(img * 255, 0, 255).astype(np.uint8)))
    Hmax = max(t.shape[0] for t in tiles)
    row = np.concatenate([np.concatenate([np.full((Hmax - t.shape[0], t.shape[1], 3), (191, 216, 238), np.uint8), t], 0) for t in tiles], 1)
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(row).save(path)
    print('preview', path, row.shape)


def main():
    global OUT
    write = '--write' in sys.argv
    near_only = '--near' in sys.argv       # leaves the cards and the middle tier of the full trees as they are
    lod1_only = '--lod1' in sys.argv       # rebuilds only the middle-tier _lod1.glb files (normal / shading updates)
    for a in sys.argv:
        if a.startswith('--out='):
            OUT = Path(a.split('=', 1)[1])
    for a in sys.argv:
        if a.startswith('--preview='):
            for season in ('summer', 'fall'):
                preview(a.split('=', 1)[1].replace('.png', f'_{season}.png'), season)
            return
    only = [a for a in sys.argv[1:] if not a.startswith('--')]
    if write:
        OUT.mkdir(parents=True, exist_ok=True)
    if '--winter-cards' in sys.argv:
        write_winter_cards()
        return
    if only == ['limbed']:  # b41 TREES2: the limbed-up street-tree variants only (python3 ... --write limbed)
        build_limbed(write, not near_only and not lod1_only)
        return
    if (not only or 'shrubs' in only) and not lod1_only:
        build_shrubs(write)
    meta = json.load(open(OUT / 'canopy_meta.json')) if (OUT / 'canopy_meta.json').exists() else {}
    for sp in DIMS:
        for ai, age in enumerate(AGES):
            tid = f'{sp}_{age}'
            if only and tid not in only or only == ['shrubs']:
                continue
            e = dict(meta.get(tid, {}))
            e.update({'height_m': DIMS[sp][0][ai], 'crown_radius_m': DIMS[sp][1][ai]})
            near = None
            if near_only and tid in meta:
                e['tris_lod1'] = meta[tid]['tris_lod1']
            for lod in ((0,) if near_only else (1,) if lod1_only else (0, 1)):
                m, crown = build_tree(sp, ai, lod)
                crown = fit(m, crown, DIMS[sp][0][ai], DIMS[sp][1][ai])
                bake_vertex(m, crown, DIMS[sp][0][ai])
                nm = tid + ('_lod1' if lod else '')
                e['tris_lod1' if lod else 'tris'] = len(m.i) // 3
                if write:
                    write_glb(OUT / f'{nm}.glb', m, nm)
                if lod == 0:
                    near = m
            frame = json.load(open(PS2 / f'{tid}_impostor.json'))
            if write and not near_only and not lod1_only:
                a, n = render_impostor(near, frame, tid)
                a.save(OUT / f'{tid}_impostor.png', optimize=True)
                n.save(OUT / f'{tid}_impostor_normal.png', optimize=True)
                fj = dict(frame)
                fj.update({'source_glb': f'game/assets/v2/foliage/canopy/{tid}.glb', 'generator': 'assets-src/build_tree_canopy.py',
                           'lighting': 'grey shade (AO x top light x variation) / 2.2, no colour: world/canopy.gd sets season_tint = the species '
                                       'leaf colour at tint_mix 1 (world/impostor.gdshader: tint * lum * 2.2); tree-local normals'})
                (OUT / f'{tid}_impostor.json').write_text(json.dumps(fj, indent=2) + '\n')
            meta[tid] = e
            print(tid, e, flush=True)
    if write:
        json.dump(meta, open(OUT / 'canopy_meta.json', 'w'), indent=1)
    if not only:
        build_limbed(write, not near_only and not lod1_only)


if __name__ == '__main__':
    main()
