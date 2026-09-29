#!/usr/bin/env python3
"""PS2-budget trees: a cheap near tree and a cheaper LOD1 per species / age, one 512 px atlas, no seasonal copies.

Output (game/assets/v2/foliage/ps2/):
  <species>_<age>.glb        near tier, ~300-900 triangles: tapered trunk prism, a few branch stubs, leaf-clump cards
  <species>_<age>_lod1.glb   ~150-300 triangles: 4-sided trunk, fewer / bigger crossed clumps
  tree_atlas_albedo.png      512 x 512 RGBA, 4 x 4 cells of 128 px (leaf clumps per species, bark), shared by every glb
  tree_meta.json             per id: height, crown radius, triangle counts (world_builder reads heights from here, so it
                             never has to load a glb only to measure it)
The leaf art is cut from the botanical atlas (assets-src/foliage/atlas-source): leaf sprigs are composited into dense
alpha clumps with baked top-light shading, so a crown reads as a rounded mass of leaves at 20-40 m.
Wind: COLOR_0.r = sway weight (0 trunk, 0.5-1 leaves, >= 0.45 marks leaf pixels for the season tint), as the v2 foliage.
Seasons: one mesh, world_builder tints it (apply_season); the *_spring / _summer / _fall / _winter glbs are not loaded.
No Blender needed: the glb is written directly.  Run:  python3 assets-src/build_tree_ps2.py
Owner: trees round (build3).
"""
import json, math, struct
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SRC_ATLAS = ROOT / 'assets-src' / 'foliage' / 'atlas-source' / 'foliage_atlas_albedo.png'
OUT = ROOT / 'game' / 'assets' / 'v2' / 'foliage' / 'ps2'
AGES = ['young', 'medium', 'mature']

# measured from the v2 glbs (AABB): height m, crown radius m per age (young, medium, mature)
DIMS = {
    'willow_oak': ([7.6, 13.6, 20.0], [2.4, 4.6, 6.5]),
    'red_maple': ([6.1, 10.9, 16.0], [3.5, 6.2, 8.8]),
    'loblolly_pine': ([10.6, 19.0, 28.0], [2.6, 4.2, 6.2]),
    'dogwood': ([3.0, 5.2, 7.5], [2.2, 3.6, 5.1]),
    'southern_magnolia': ([4.9, 8.8, 13.0], [2.8, 4.6, 7.0]),
    'crepe_myrtle': ([2.4, 4.2, 6.2], [2.2, 3.8, 6.0]),
    'river_birch': ([10.0, 10.0, 14.0], [3.0, 3.0, 3.1]),
}
# form, crown base fraction, clump cell, bark cell, clumps (young, medium, mature), clump size / crown radius
FORM = {  # form, crown base fraction, lump cell, bark cell, near lump counts (young, medium, mature), unused
    'willow_oak': ('round', 0.26, 'willow', 'bark', (18, 26, 36), 0),
    'red_maple': ('round', 0.24, 'maple', 'bark', (18, 26, 36), 0),
    'loblolly_pine': ('pine', 0.60, 'pine_tuft', 'bark', (0, 0, 0), 0),
    'dogwood': ('flat', 0.22, 'dogwood', 'bark', (0, 0, 0), 0),
    'southern_magnolia': ('oval', 0.07, 'magnolia', 'bark', (20, 28, 38), 0),
    'crepe_myrtle': ('vase', 0.30, 'myrtle', 'smooth_bark', (0, 0, 0), 0),
    'river_birch': ('tall', 0.36, 'birch', 'birch_bark', (15, 19, 25), 0),
}
CELLS = {'willow': (0, 0), 'magnolia': (1, 0), 'pine': (2, 0), 'maple': (3, 0), 'myrtle': (0, 1), 'blossom': (1, 1),
         'birch': (2, 1), 'dogwood': (3, 1), 'bark': (0, 2), 'smooth_bark': (1, 2), 'birch_bark': (2, 2), 'pine_tuft': (3, 2)}
CELL_PX = 128
SRC_CELLS = {'willow': (0, 0), 'magnolia': (1, 0), 'pine': (2, 0), 'maple': (3, 0), 'myrtle': (0, 1), 'blossom': (1, 1),
             'bark': (0, 3), 'smooth_bark': (1, 3)}


def make_atlas():
    src = Image.open(SRC_ATLAS).convert('RGBA')
    cs = src.width // 4
    rng = np.random.default_rng(42)

    def cell(name):
        x, y = SRC_CELLS[name]
        return src.crop((x * cs, y * cs, (x + 1) * cs, (y + 1) * cs))

    def trim(im):
        a = np.array(im)[..., 3]
        ys, xs = np.nonzero(a > 40)
        return im.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))

    def clump(name, n=8, tint=None, scale=(0.78, 1.0), spots=None):
        base = trim(cell(name))
        base = base.resize((int(base.width * 0.16), int(base.height * 0.16)), Image.LANCZOS)  # leaf detail ~ 128 px cell
        canvas = Image.new('RGBA', (CELL_PX, CELL_PX), (0, 0, 0, 0))
        for i in range(n):
            ang = rng.uniform(0, 360)
            s = rng.uniform(*scale) * (1.0 if i else 1.15)
            im = base.resize((max(4, int(base.width * s)), max(4, int(base.height * s))), Image.LANCZOS).rotate(ang, expand=True, resample=Image.BICUBIC)
            cx = CELL_PX / 2 + rng.normal(0, CELL_PX * 0.12)
            cy = CELL_PX / 2 + rng.normal(0, CELL_PX * 0.12)
            canvas.alpha_composite(im, (int(cx - im.width / 2), int(cy - im.height / 2)))
        return shade(canvas, tint, spots)

    def shade(im, tint=None, spots=None, round_mask=True):
        a = np.array(im).astype(np.float32)
        h, w = a.shape[:2]
        rgb, al = a[..., :3], a[..., 3]
        yy = np.linspace(0, 1, h)[:, None]
        xx = np.linspace(-1, 1, w)[None, :]
        al = np.where(al > 110, 255.0, 0.0)
        if round_mask:
            # a round, ragged-edged clump: no square card edge shows at 20-40 m; the core is solid so it has body
            gy, gx = np.mgrid[0:h, 0:w].astype(np.float32)
            dist = np.hypot((gx - w / 2 + 0.5) / (w / 2), (gy - h / 2 + 0.5) / (h / 2))
            nz = np.array(Image.fromarray((rng.random((h, w)) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3)), np.float32) / 255.0
            edge = 0.86 + (nz - 0.5) * 0.9 * 0.5
            al = np.where(dist < edge, al, 0.0)
            al = np.where(dist < 0.55, 255.0, al)
        light = 0.72 + 0.42 * (1.0 - yy)                       # baked top light: crowns read as volumes
        light = light * (1.0 - 0.18 * np.abs(xx))
        rgb = rgb * light[..., None]
        if tint is not None:
            rgb = rgb * np.array(tint, np.float32)[None, None, :]
        # colour under the transparent / synthetic-core pixels from the nearest real leaf (no dark halos, no holes)
        real = (a[..., 3] > 110)
        col = np.where(real[..., None], rgb, 0.0)
        wgt = real.astype(np.float32)
        for r in (2, 4, 8, 16):
            cb = np.stack([np.array(Image.fromarray(np.clip(col[..., k] * 1.0, 0, 255).astype(np.uint8)).filter(ImageFilter.BoxBlur(r)), np.float32) for k in range(3)], -1)
            wb = np.array(Image.fromarray((wgt * 255).astype(np.uint8)).filter(ImageFilter.BoxBlur(r)), np.float32) / 255.0
            fill = cb / np.maximum(wb[..., None], 1e-3)
            col = np.where(real[..., None] | (wb[..., None] < 0.02), col, np.where(col.sum(-1, keepdims=True) > 0, col, fill))
            real = real | (wb > 0.02)
            wgt = real.astype(np.float32)
        out = np.dstack([np.clip(col, 0, 255).astype(np.uint8), al.astype(np.uint8)])
        return Image.fromarray(out)

    def tile(name, tint=None, lum=1.0):
        im = cell(name).convert('RGB').resize((CELL_PX, CELL_PX), Image.LANCZOS)
        a = np.array(im).astype(np.float32) * lum
        if tint is not None:
            a = a * np.array(tint, np.float32)
        return Image.fromarray(np.dstack([np.clip(a, 0, 255), np.full((CELL_PX, CELL_PX), 255)]).astype(np.uint8))

    atlas = Image.new('RGBA', (CELL_PX * 4, CELL_PX * 4), (0, 0, 0, 0))

    def put(name, im):
        x, y = CELLS[name]
        atlas.paste(im, (x * CELL_PX, y * CELL_PX))

    put('willow', clump('willow', 9, scale=(0.95, 1.25)))
    put('magnolia', clump('magnolia', 6, scale=(0.9, 1.15)))
    pine = trim(cell('pine')).resize((CELL_PX, CELL_PX), Image.LANCZOS)
    put('pine', shade(pine, round_mask=False))
    put('maple', clump('maple', 7, scale=(0.9, 1.2)))
    put('myrtle', clump('myrtle', 7, scale=(0.9, 1.2)))
    put('blossom', clump('blossom', 4, scale=(0.9, 1.1)))
    put('birch', clump('myrtle', 8, tint=(1.12, 1.1, 0.78), scale=(0.65, 0.85)))
    put('dogwood', clump('myrtle', 7, tint=(0.95, 1.05, 0.9), scale=(0.85, 1.1)))
    put('pine_tuft', clump('pine', 9, tint=(0.72, 0.86, 0.72), scale=(0.9, 1.25)))
    put('bark', tile('bark', lum=0.85))
    put('smooth_bark', tile('smooth_bark', tint=(1.12, 1.02, 0.95), lum=1.25))
    # birch bark: pale with dark horizontal lenticels
    b = np.array(tile('smooth_bark', tint=(1.15, 1.15, 1.18), lum=1.3)).astype(np.float32)
    for _ in range(38):
        y = int(rng.integers(0, CELL_PX)); x = int(rng.integers(0, CELL_PX)); w = int(rng.integers(8, 30))
        b[y:y + 2, x:x + w, :3] *= 0.35
    put('birch_bark', Image.fromarray(np.clip(b, 0, 255).astype(np.uint8)))
    OUT.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT / 'tree_atlas_albedo.png', optimize=True)
    return atlas


def uv_of(cell, u, v):
    """atlas UV (glTF: v down) inside a cell, inset 2 px."""
    cx, cy = CELLS[cell]
    ins = 2.0 / CELL_PX
    uu = (cx + ins + u * (1 - 2 * ins)) / 4.0
    vv = (cy + ins + (1 - v) * (1 - 2 * ins)) / 4.0
    return (uu, vv)


class Mesh:
    def __init__(self):
        self.p, self.n, self.uv, self.c, self.i = [], [], [], [], []

    def v(self, p, n, uv, w):
        self.p.append(p); self.n.append(n); self.uv.append(uv); self.c.append((w, 1.0, 1.0, 1.0))
        return len(self.p) - 1

    def tri(self, a, b, c):
        self.i += [a, b, c]

    def quad(self, pts, nrm, cell, w0, w1):
        """pts: bottom-left, bottom-right, top-right, top-left. w0 / w1: sway weight bottom / top."""
        ids = []
        for k, (u, vv) in enumerate([(0, 0), (1, 0), (1, 1), (0, 1)]):
            nn = nrm[k] if isinstance(nrm, list) else nrm
            ids.append(self.v(tuple(pts[k]), tuple(nn), uv_of(cell, u, vv), w0 if vv == 0 else w1))
        self.tri(ids[0], ids[1], ids[2]); self.tri(ids[0], ids[2], ids[3])

    def prism(self, a, b, ra, rb, sides, cell, w0=0.0, w1=0.0, cap=False):
        a, b = np.array(a, float), np.array(b, float)
        d = b - a
        L = np.linalg.norm(d)
        d /= L
        t = np.cross(d, [0, 0, 1.0] if abs(d[2]) < 0.9 else [1.0, 0, 0])
        t /= np.linalg.norm(t)
        s = np.cross(d, t)
        ring_a, ring_b = [], []
        for k in range(sides + 1):
            ang = k * math.tau / sides
            dirv = t * math.cos(ang) + s * math.sin(ang)
            u = k / sides
            ring_a.append(self.v(to_yup(a + dirv * ra), to_yup(dirv), uv_of(cell, u, 0.0), w0))
            ring_b.append(self.v(to_yup(b + dirv * rb), to_yup(dirv), uv_of(cell, u, min(1.0, L / 3.0)), w1))
        for k in range(sides):
            self.tri(ring_a[k], ring_a[k + 1], ring_b[k + 1]); self.tri(ring_a[k], ring_b[k + 1], ring_b[k])


# --- crown lumps ----------------------------------------------------------------------------------------------
# Closed low-poly lumps (jittered icosahedra, 20 triangles) instead of alpha cards: nothing reads as a sliver edge-on, and
# every crown vertex gets a "crown-centre" normal (away from the crown's centre) so the whole crown shades as one volume,
# lit on top and dark underneath, whatever the lump's own facets do.
_PHI = (1 + 5 ** 0.5) / 2
_IV = np.array([(-1, _PHI, 0), (1, _PHI, 0), (-1, -_PHI, 0), (1, -_PHI, 0), (0, -1, _PHI), (0, 1, _PHI), (0, -1, -_PHI), (0, 1, -_PHI),
                (_PHI, 0, -1), (_PHI, 0, 1), (-_PHI, 0, -1), (-_PHI, 0, 1)], float)
_IV /= np.linalg.norm(_IV, axis=1, keepdims=True)
_IF = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
       (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]


def blob(m, rng, c, rx, rz, cell, crown_c, w_lo, w_hi, yaw=0.0, pitch=0.0, jitter=0.16, local=0.2):
    """One lump at c (Z-up), radii rx (horizontal) / rz (vertical), rotated by yaw about Z and pitch about the local X."""
    cy, sy, cp, sp = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch)
    Rz = np.array([[cy, -sy, 0], [sy, cy, 0], [0, 0, 1]])
    Rx = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]])
    Rm = Rz @ Rx
    ids = []
    cc = np.array(crown_c, float)
    for d in _IV:
        d = d * (1.0 + rng.uniform(-jitter, jitter))
        p = np.array(c) + Rm @ (d * np.array([rx, rx, rz]))
        out = p - cc
        out /= (np.linalg.norm(out) + 1e-9)
        dl = _IV[len(ids)]
        n = out * (1.0 - local) + (Rm @ dl) * local
        w = w_lo + (w_hi - w_lo) * min(1.0, max(0.0, (p[2] - (c[2] - rz)) / max(2 * rz, 1e-6)))
        ids.append(m.v(to_yup(p), to_yup(n / np.linalg.norm(n)), uv_of(cell, 0.5 + 0.23 * (dl[0] * 0.8 + dl[2] * 0.7), 0.5 + 0.23 * (dl[1] * 0.8 - dl[2] * 0.7)), w))
    for a, b, cc_ in _IF:
        m.tri(ids[a], ids[b], ids[cc_])


def to_yup(p):
    """build in Z-up (x, y horizontal, z up) like the Blender source, export Y-up (glTF): (x, z, -y)."""
    return (float(p[0]), float(p[2]), -float(p[1]))


def build_tree(species, age_i, lod):
    H = DIMS[species][0][age_i]
    R = DIMS[species][1][age_i]
    form, base_f, ccell, bcell, counts, csz = FORM[species]
    rng = np.random.default_rng(2000 + list(DIMS).index(species) * 31 + age_i * 7 + (500 if lod else 0))
    m = Mesh()
    age = AGES[age_i]
    trunk_r = max(0.09, {'young': 0.10, 'medium': 0.20, 'mature': 0.34}[age] * (0.5 if species in ('crepe_myrtle', 'dogwood') else 1.0))
    sides = 4 if lod else 6
    nl = 0.4 if lod else 1.0                       # LOD1: half the lumps, each a bit bigger
    big = 1.28 if lod else 1.0
    base = H * base_f
    zc = base + (H - base) * 0.5

    def tree_limbs(top_z, n, reach, rise):
        for j in range(n):
            a = j * 2.39996 + rng.uniform(-0.3, 0.3)
            d = np.array([math.cos(a), math.sin(a), 0.0])
            z0 = top_z * rng.uniform(0.7, 1.0)
            e = d * reach * rng.uniform(0.7, 1.0) + np.array([0, 0, z0 + rise])
            m.prism((0, 0, z0), tuple(e), trunk_r * 0.55, trunk_r * 0.16, 4, bcell, 0.05, 0.25)
        return

    if form == 'pine':
        ztop = H
        crown_lo = H * 0.60
        cc = (0, 0, H * 0.8)
        lean = np.array([rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), 0.0])
        m.prism((0, 0, 0), tuple(lean + [0, 0, crown_lo]), trunk_r * 1.2, trunk_r * 0.8, sides, bcell, 0.0, 0.05)     # bare straight trunk
        m.prism(tuple(lean + [0, 0, crown_lo]), (0, 0, H * 0.97), trunk_r * 0.8, trunk_r * 0.15, sides, bcell, 0.05, 0.2)
        n = max(6, int((13 + age_i * 4) * (0.5 if lod else 1.0)))
        for j in range(n):
            a = rng.uniform(0, math.tau)
            r = R * math.sqrt(rng.uniform(0.02, 1.0)) * 0.82
            zt = H * 0.955 - H * 0.05 * (r / R)                        # flat top, edges a little lower
            z = rng.uniform(crown_lo + H * 0.05, zt) if j >= 2 else zt - rng.uniform(0, H * 0.03)
            c = np.array([math.cos(a) * r, math.sin(a) * r, z])
            rr = R * 0.5 * rng.uniform(0.85, 1.2) * big
            if not lod and j % 2 == 0 and r > R * 0.3:                # a limb from the trunk to the tuft
                m.prism((0, 0, max(crown_lo - H * 0.02, z - H * 0.08)), tuple(c * 0.9), trunk_r * 0.4, trunk_r * 0.12, 4, bcell, 0.05, 0.2)
            blob(m, rng, c, rr * 1.3, rr * 0.62, ccell, cc, 0.6, 0.95, yaw=rng.uniform(0, math.tau), pitch=rng.uniform(-0.25, 0.25), jitter=0.22)
        return m
    if form == 'vase':                                             # crepe myrtle: several pale smooth stems, a mop crown
        stems = 3 if lod else (4 if age_i < 2 else 5)
        cc = (0, 0, H * 0.72)
        for s in range(stems):
            a = s * math.tau / stems + rng.uniform(-0.25, 0.25)
            d = np.array([math.cos(a), math.sin(a), 0.0])
            top = d * R * 0.42 + np.array([0, 0, H * 0.78])
            mid = d * R * 0.14 + np.array([0, 0, H * 0.34])
            m.prism((0, 0, 0), tuple(mid), trunk_r * 1.2, trunk_r * 0.9, sides, bcell, 0.0, 0.05)
            m.prism(tuple(mid), tuple(top), trunk_r * 0.9, trunk_r * 0.45, sides, bcell, 0.05, 0.2)
            k = 2 if lod else (3 if age_i < 2 else 4)
            for q in range(k):
                c = top + np.array([rng.normal(0, R * 0.16), rng.normal(0, R * 0.16), rng.uniform(-0.1, 0.2) * H])
                rr = R * 0.36 * rng.uniform(0.85, 1.15) * big
                blob(m, rng, c, rr, rr * 0.8, ccell, cc, 0.6, 1.0, yaw=rng.uniform(0, 6.28), jitter=0.2)
        return m
    if form == 'flat':                                             # dogwood: small, low, layered horizontal tiers of sloped blobs
        cc = (0, 0, zc)
        m.prism((0, 0, 0), (0, 0, base + (H - base) * 0.35), trunk_r * 1.2, trunk_r * 0.8, sides, bcell, 0.0, 0.05)
        m.prism((0, 0, base + (H - base) * 0.35), (0, 0, H * 0.86), trunk_r * 0.8, trunk_r * 0.2, sides, bcell, 0.05, 0.2)
        tiers = [(0.18, 1.0, 6), (0.52, 0.72, 5), (0.86, 0.42, 3)]
        for ti, (tf, rf, k) in enumerate(tiers):
            k = max(2, int(k * (0.6 if lod else 1.3) * (0.8 + 0.15 * age_i)))
            z = base + (H - base) * tf
            for q in range(k):
                a = q * math.tau / k + ti * 0.7 + rng.uniform(-0.2, 0.2)
                r = R * rf * 0.62
                c = np.array([math.cos(a) * r, math.sin(a) * r, z + rng.uniform(-0.04, 0.04) * H])
                rr = R * rf * 0.46 * big
                if not lod and q == 0 and ti < 2:
                    m.prism((0, 0, z - H * 0.06), tuple(c * 0.9), trunk_r * 0.4, trunk_r * 0.12, 4, bcell, 0.05, 0.25)
                blob(m, rng, c, rr * 1.15, rr * 0.5, ccell, cc, 0.6, 0.95, yaw=a, pitch=0.28, jitter=0.18)   # pitched outward: sloped tier
            blob(m, rng, np.array([0, 0, z + H * 0.03]), R * rf * 0.4 * big, R * rf * 0.24, ccell, cc, 0.6, 0.95, jitter=0.15)
        return m
    n = int(counts[age_i] * nl)
    if form == 'oval':                                             # southern magnolia: dense, dark, pyramidal-oval to near the ground
        cc = (0, 0, zc)
        m.prism((0, 0, 0), (0, 0, H * 0.5), trunk_r * 1.2, trunk_r * 0.6, sides, bcell, 0.0, 0.05)
        for j in range(n):
            t = rng.uniform(0.0, 1.0)
            prof = R * (1.0 - 0.82 * t) * (0.55 + 0.45 * math.sqrt(rng.uniform(0.15, 1.0)))
            a = rng.uniform(0, math.tau)
            c = np.array([math.cos(a) * prof * 0.85, math.sin(a) * prof * 0.85, base + (H - base) * (0.06 + 0.86 * t)])
            rr = R * 0.31 * (1.0 - 0.4 * t) * rng.uniform(0.9, 1.15) * big + R * 0.05
            blob(m, rng, c, rr, rr * 0.95, ccell, cc, 0.6, 0.95, yaw=rng.uniform(0, 6.28), jitter=0.14)
        return m
    if form == 'tall':                                             # river birch: narrow, tall, white trunk
        cc = (0, 0, zc)
        m.prism((0, 0, 0), (0, 0, H * 0.7), trunk_r * 1.1, trunk_r * 0.5, sides, bcell, 0.0, 0.1)
        for j in range(n):
            t = rng.uniform(0.05, 1.0)
            a = rng.uniform(0, math.tau)
            r = R * 0.75 * math.sin(math.pi * (0.15 + 0.8 * t)) * rng.uniform(0.4, 1.0)
            c = np.array([math.cos(a) * r, math.sin(a) * r, base + (H - base) * t])
            rr = R * 0.45 * rng.uniform(0.85, 1.15) * big
            blob(m, rng, c, rr, rr * 1.15, ccell, cc, 0.6, 0.95, yaw=rng.uniform(0, 6.28))
        return m
    # willow oak / red maple: broad rounded spreading crown on a short trunk with visible limbs
    cc = (0, 0, zc)
    tt = base + (H - base) * 0.3
    m.prism((0, 0, 0), (0, 0, tt * 0.55), trunk_r * 1.3, trunk_r * 1.0, sides, bcell, 0.0, 0.03)
    m.prism((0, 0, tt * 0.55), (0, 0, tt), trunk_r * 1.0, trunk_r * 0.75, sides, bcell, 0.03, 0.08)
    if not lod:
        tree_limbs(tt, 4 + 2 * age_i, R * 0.62, (H - base) * 0.22)
    else:
        for j in range(3):
            a = j * 2.1 + rng.uniform(-0.3, 0.3)
            e = np.array([math.cos(a) * R * 0.5, math.sin(a) * R * 0.5, tt + (H - base) * 0.2])
            m.prism((0, 0, tt * 0.9), tuple(e), trunk_r * 0.5, trunk_r * 0.2, 4, bcell, 0.05, 0.25)
    pts = []
    tries = 0
    while len(pts) < n and tries < n * 60:
        tries += 1
        v = rng.normal(size=3)
        v /= np.linalg.norm(v)
        r = rng.uniform(0.5, 1.0) ** 0.7
        p = np.array([v[0] * R * 0.78 * r, v[1] * R * 0.78 * r, zc + v[2] * (H - base) * 0.42 * r])
        if p[2] < base + (H - base) * 0.08:
            continue
        pts.append(p)
    for p in pts:
        rr = R * 0.34 * rng.uniform(0.85, 1.15) * big
        blob(m, rng, p, rr * 1.1, rr * 0.82, ccell, cc, 0.5, 1.0, yaw=rng.uniform(0, 6.28), jitter=0.17)
    return m


def fit(m, H, R):
    """Match the v2 trees' envelope: height exactly H (Y up), horizontal extent at most 2R (crown cards stick out of the shell
    they are centred in, so the raw build is up to ~25 % wider and a little taller)."""
    P = np.array(m.p, np.float64)
    y0, y1 = P[:, 1].min(), P[:, 1].max()
    P[:, 1] = (P[:, 1] - y0) * (H / max(y1 - y0, 1e-6))
    w = max(P[:, 0].max() - P[:, 0].min(), P[:, 2].max() - P[:, 2].min())
    k = min(1.0, 2.0 * R / max(w, 1e-6))
    P[:, 0] *= k
    P[:, 2] *= k
    m.p = [tuple(q) for q in P]


def write_glb(path, m, name):
    P = np.array(m.p, np.float32)
    N = np.array(m.n, np.float32)
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-6)
    UV = np.array(m.uv, np.float32)
    C = np.array(m.c, np.float32)
    I = np.array(m.i, np.uint16)
    blobs = [P.tobytes(), N.tobytes(), UV.tobytes(), C.tobytes(), I.tobytes()]
    views, accessors, off = [], [], 0
    specs = [(34962, 5126, 'VEC3', len(P), P.min(0).tolist(), P.max(0).tolist()), (34962, 5126, 'VEC3', len(N), None, None),
             (34962, 5126, 'VEC2', len(UV), None, None), (34962, 5126, 'VEC4', len(C), None, None), (34963, 5123, 'SCALAR', len(I), None, None)]
    binary = b''
    for k, (b, sp) in enumerate(zip(blobs, specs)):
        pad = (-len(binary)) % 4
        binary += b'\0' * pad
        views.append({'buffer': 0, 'byteOffset': len(binary), 'byteLength': len(b), 'target': sp[0]})
        binary += b
        acc = {'bufferView': k, 'componentType': sp[1], 'count': sp[3], 'type': sp[2]}
        if sp[4] is not None:
            acc['min'], acc['max'] = sp[4], sp[5]
        accessors.append(acc)
    binary += b'\0' * ((-len(binary)) % 4)
    j = {'asset': {'version': '2.0', 'generator': 'assets-src/build_tree_ps2.py'},
         'scene': 0, 'scenes': [{'nodes': [0]}], 'nodes': [{'mesh': 0, 'name': name}],
         'meshes': [{'name': name, 'primitives': [{'attributes': {'POSITION': 0, 'NORMAL': 1, 'TEXCOORD_0': 2, 'COLOR_0': 3}, 'indices': 4, 'material': 0}]}],
         'materials': [{'name': 'tree_atlas', 'doubleSided': True, 'alphaMode': 'MASK', 'alphaCutoff': 0.5,
                        'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}, 'metallicFactor': 0.0, 'roughnessFactor': 0.9}}],
         'textures': [{'source': 0, 'sampler': 0}], 'images': [{'uri': 'tree_atlas_albedo.png'}],
         'samplers': [{'magFilter': 9729, 'minFilter': 9987, 'wrapS': 33071, 'wrapT': 33071}],
         'bufferViews': views, 'accessors': accessors, 'buffers': [{'byteLength': len(binary)}]}
    jb = json.dumps(j, separators=(',', ':')).encode()
    jb += b' ' * ((-len(jb)) % 4)
    total = 12 + 8 + len(jb) + 8 + len(binary)
    with open(path, 'wb') as f:
        f.write(struct.pack('<4sII', b'glTF', 2, total))
        f.write(struct.pack('<I4s', len(jb), b'JSON')); f.write(jb)
        f.write(struct.pack('<I4s', len(binary), b'BIN\0')); f.write(binary)


def main():
    make_atlas()
    meta = {}
    for sp in DIMS:
        for ai, age in enumerate(AGES):
            e = {'height_m': DIMS[sp][0][ai], 'crown_radius_m': DIMS[sp][1][ai]}
            for lod in (0, 1):
                m = build_tree(sp, ai, lod)
                fit(m, DIMS[sp][0][ai], DIMS[sp][1][ai])
                nm = f'{sp}_{age}' + ('_lod1' if lod else '')
                write_glb(OUT / f'{nm}.glb', m, nm)
                e['tris_lod1' if lod else 'tris'] = len(m.i) // 3
            meta[f'{sp}_{age}'] = e
    json.dump(meta, open(OUT / 'tree_meta.json', 'w'), indent=1)
    for k, v in meta.items():
        print(k, v)


def manifest():
    """Add / refresh this script's own entries (foliage/ps2/*) in assets-src/asset_manifest.json (read-modify-write, other keys untouched)."""
    import hashlib
    mp = ROOT / 'assets-src' / 'asset_manifest.json'
    man = json.load(open(mp))
    meta = json.load(open(OUT / 'tree_meta.json'))
    atlas = OUT / 'tree_atlas_albedo.png'
    for tid, e in meta.items():
        for lod in ('', '_lod1'):
            f = OUT / f'{tid}{lod}.glb'
            man[f'foliage/ps2/{tid}{lod}'] = {
                'asset': str(f.relative_to(ROOT)), 'bytes': f.stat().st_size, 'sha256': hashlib.sha256(f.read_bytes()).hexdigest(),
                'source': 'assets-src/build_tree_ps2.py',
                'collision_triangles': 0,
                'metadata': {'species': tid.rsplit('_', 1)[0], 'age': tid.rsplit('_', 1)[1], 'lod': 1 if lod else 0,
                             'triangles': e['tris_lod1' if lod else 'tris'], 'nominal_height_m': e['height_m'],
                             'crown_radius_m': e['crown_radius_m'], 'atlas': 'Shared 512x512 tree_atlas_albedo.png (leaf clumps + bark), no ORM / normal',
                             'wind': 'COLOR_0.r sway weight (0 trunk, >= 0.45 leaves); disable vertex_color_use_as_albedo in Godot',
                             'seasons': 'one mesh; world_builder.apply_season tints it (no _spring/_summer/_fall/_winter copies)'},
                'textures': {'albedo': {'file': str(atlas.relative_to(ROOT)), 'bytes': atlas.stat().st_size, 'size': [512, 512]}}}
    json.dump(man, open(mp, "w"), indent=2, ensure_ascii=False)
    print('manifest entries', len(meta) * 2)


if __name__ == '__main__':
    import sys
    main()
    if '--manifest' in sys.argv:
        manifest()
