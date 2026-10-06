#!/usr/bin/env python3
"""Tree points from the SC RFA aerial (z17, ~1 m/px, leaf-off winter flight) + NLCD canopy, for game/data/trees_aerial.bin.

Why not "green blobs": the flight is leaf-off (bare grey-brown crowns), only evergreens are green. So a crown is found
as a dark, high-texture blob (bare crowns are dark against lawn / pavement and fine-grained), evergreens add a green
bias. Counts come from the NLCD canopy raster the game already ships (canopy_8m: canopy % + class): each 32 m cell gets
round(canopy% x 1024 m2 / CROWN_M2) trees, taken from the aerial's crown peaks first (strongest first), then relaxed
peaks, then jittered fill. Everything a tree may not stand on is rejected here (buildings, carriageways with kerb and
sidewalk clearance, sidewalk lines, trail, water, apron) so the runtime does only cheap checks.

Output (game/data/trees_aerial.bin + .json): zlib of
  "STA1", u32 ntiles, ntiles x (i16 tx, i16 tz, u32 first, u32 count), then count records <HHB:
  x, z in 1/256 m units inside the 256 m tile (tx = floor(x / 256)), attr = evergreen bit0 | size class (0..2) bits1-2 |
  NLCD group bits3-4 (0 other, 1 evergreen / mixed, 2 developed / open, 3 riparian) | variation bits5-7.
Run:  python3 tools/fetch_aerial_z17.py && python3 tools/build_tree_points.py [--probe X Z] [--workers N]
Owner: trees round (build3).
"""
import json, math, struct, sys, time, zlib
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import cv2
import numpy as np
from pyproj import Transformer
from scipy import ndimage as ndi
from scipy.spatial import cKDTree
from shapely.geometry import Polygon, box
from shapely.ops import unary_union
from shapely.prepared import prep

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / 'game' / 'data'
TILES = ROOT / 'assets-src' / 'aerial' / 'tiles' / 'sc' / '17'
OUT = DATA / 'trees_aerial.bin'
TM = '+proj=tmerc +lat_0=34.84545 +lon_0=-82.40113 +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m +no_defs'
Z = 17
BLOCK = 512
MARGIN = 24
CROWN_M2 = 40.0          # effective canopy area per tree (crowns overlap): 32 m cell at 80 % canopy -> ~20 trees
CELL = 32
MIN_SEP = 3.6
ROAD_HW = {"motorway": 7.0, "trunk": 6.0, "primary": 5.0, "secondary": 4.5, "tertiary": 4.0, "residential": 3.0,
           "unclassified": 3.0, "living_street": 2.5, "pedestrian": 2.0, "cycleway": 1.5}  # world_builder ROAD_W / 2
ROAD_CLEAR = 3.2         # m past the carriageway half width (kerb + sidewalk + a bit): no tree on the road or its walk
MAIN_HW = 12.0           # North / South Main Street downtown (wide walks, tree wells are placed by hand)
WALK_HALF = 1.6          # sidewalk line half width incl. a little clearance
TO_LL = Transformer.from_crs(TM, 'EPSG:4326', always_xy=True)


def load_static():
    w = json.load(open(DATA / 'world.json'))
    c = w['canopy']
    raw = zlib.decompress(open(DATA / 'canopy_8m.bin', 'rb').read())
    can = np.frombuffer(raw, np.uint8).reshape(int(c['rows']), int(c['cols']), 2)
    bl = []
    with open(DATA / 'buildings.json') as f:
        for line in f:
            line = line.strip()
            if line:
                try:
                    bl.append(np.array(json.loads(line)['pts'], np.float32))
                except Exception:
                    pass
    return w, can, c, bl


class Ctx:
    pass


CTX = Ctx()


def init_worker():
    w, can, c, bl = load_static()
    CTX.w, CTX.can, CTX.c, CTX.bl = w, can, c, bl
    # spatial index of features by bbox for block queries
    def index(lines, pad):
        arr = []
        for i, l in enumerate(lines):
            a = np.asarray(l, np.float32)
            arr.append((a[:, 0].min() - pad, a[:, 1].min() - pad, a[:, 0].max() + pad, a[:, 1].max() + pad))
        return np.array(arr, np.float32).reshape(-1, 4)
    CTX.bl_idx = index(bl, 2)
    roads = []
    for r in w['roads']:
        cls = r['class']
        if cls not in ROAD_HW:
            continue
        hw = ROAD_HW[cls]
        if r.get('name', '') in ('North Main Street', 'South Main Street'):
            hw = MAIN_HW
        roads.append((r['pts'], hw + ROAD_CLEAR if cls not in ('pedestrian', 'cycleway') else hw + 1.4))
    CTX.roads = roads
    CTX.road_idx = index([r[0] for r in roads], 20)
    CTX.walks = w.get('sidewalks', [])
    CTX.walk_idx = index(CTX.walks, 3)
    CTX.trail = w['trail']
    CTX.trail_idx = index(CTX.trail, 6)
    CTX.river = w['river']
    CTX.river_idx = index(CTX.river, 10)
    CTX.water = w['water']
    CTX.water_idx = index(CTX.water, 1)
    CTX.aprons = w.get('aprons', [])
    CTX.apron_idx = index(CTX.aprons, 1)
    CTX.runways = w.get('runways', [])
    CTX.runway_idx = index([r['pts'] for r in CTX.runways], 40)
    CTX.tile_cache = {}


def hits(idx, x0, z0, x1, z1):
    return np.nonzero((idx[:, 2] >= x0) & (idx[:, 0] <= x1) & (idx[:, 3] >= z0) & (idx[:, 1] <= z1))[0]


def tile_img(tx, ty):
    k = (tx, ty)
    c = CTX.tile_cache
    if k in c:
        return c[k]
    p = TILES / str(ty) / f'{tx}.jpg'
    if p.exists():
        im = cv2.imread(str(p), cv2.IMREAD_COLOR)
        im = im[:, :, ::-1] if im is not None else None
    else:
        im = None
    if len(c) > 400:
        c.clear()
    c[k] = im
    return im


def sample_rgb(x0, z0, n):
    """RGB float32 (n x n, 1 m px, north row first, pixel centres at x0 + i + .5, z0 + j + .5)."""
    step = 16
    m = int(math.ceil(n / step)) + 2
    gx = x0 + np.arange(m) * step
    gz = z0 + np.arange(m) * step
    X, Zz = np.meshgrid(gx, gz)
    lon, lat = TO_LL.transform(X, -Zz)
    U = (lon + 180.0) / 360.0 * (2 ** Z) * 256.0
    V = (1.0 - np.arcsinh(np.tan(np.radians(lat))) / math.pi) / 2.0 * (2 ** Z) * 256.0
    c = (np.arange(n) + 0.5) / step
    cc, rr = np.meshgrid(c, c)
    Up = ndi.map_coordinates(U, [rr, cc], order=1)
    Vp = ndi.map_coordinates(V, [rr, cc], order=1)
    tx0, tx1 = int(Up.min() // 256), int(Up.max() // 256)
    ty0, ty1 = int(Vp.min() // 256), int(Vp.max() // 256)
    canvas = np.zeros(((ty1 - ty0 + 1) * 256, (tx1 - tx0 + 1) * 256, 3), np.uint8)
    have = False
    for ty in range(ty0, ty1 + 1):
        for tx in range(tx0, tx1 + 1):
            im = tile_img(tx, ty)
            if im is not None:
                canvas[(ty - ty0) * 256:(ty - ty0 + 1) * 256, (tx - tx0) * 256:(tx - tx0 + 1) * 256] = im
                have = True
    if not have:
        return None
    out = cv2.remap(canvas, (Up - tx0 * 256 - 0.5).astype(np.float32), (Vp - ty0 * 256 - 0.5).astype(np.float32),
                    cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
    return out.astype(np.float32) / 255.0


def mask_block(x0, z0, n):
    """uint8 n x n: 1 where a tree may not stand (1 m px)."""
    m = np.zeros((n, n), np.uint8)
    x1, z1 = x0 + n, z0 + n
    def P(pts):
        a = np.asarray(pts, np.float32)
        return np.round((a - [x0, z0])).astype(np.int32)
    for i in hits(CTX.bl_idx, x0, z0, x1, z1):
        cv2.fillPoly(m, [P(CTX.bl[i])], 1)
        cv2.polylines(m, [P(CTX.bl[i])], True, 1, 3)  # +1 m
    for i in hits(CTX.road_idx, x0, z0, x1, z1):
        pts, half = CTX.roads[i]
        cv2.polylines(m, [P(pts)], False, 1, max(1, int(round(half * 2))))
    for i in hits(CTX.walk_idx, x0, z0, x1, z1):
        cv2.polylines(m, [P(CTX.walks[i])], False, 1, max(1, int(round(WALK_HALF * 2))))
    for i in hits(CTX.trail_idx, x0, z0, x1, z1):
        cv2.polylines(m, [P(CTX.trail[i])], False, 1, 9)
    for i in hits(CTX.river_idx, x0, z0, x1, z1):
        cv2.polylines(m, [P(CTX.river[i])], False, 1, 14)
    for i in hits(CTX.water_idx, x0, z0, x1, z1):
        cv2.fillPoly(m, [P(CTX.water[i])], 1)
    for i in hits(CTX.apron_idx, x0, z0, x1, z1):
        cv2.fillPoly(m, [P(CTX.aprons[i])], 1)
    for i in hits(CTX.runway_idx, x0, z0, x1, z1):
        r = CTX.runways[i]
        cv2.polylines(m, [P(r['pts'])], False, 1, int(r['width'] + 30))
    return m


def canopy_block(x0, z0, n):
    """canopy % (float) and class (uint8) at 1 m px for the block, bilinear from the 8 m raster."""
    c = CTX.c
    ox, oz, px = float(c['top_left_x_m']), float(c['top_left_z_m']), float(c['px_m'])
    i0 = int(math.floor((x0 - ox) / px)) - 1
    j0 = int(math.floor((z0 - oz) / px)) - 1
    i1 = int(math.ceil((x0 + n - ox) / px)) + 1
    j1 = int(math.ceil((z0 + n - oz) / px)) + 1
    can = CTX.can
    H, W = can.shape[:2]
    ii = np.clip(np.arange(i0, i1 + 1), 0, W - 1)
    jj = np.clip(np.arange(j0, j1 + 1), 0, H - 1)
    sub = can[np.ix_(jj, ii)]
    cov = sub[..., 0].astype(np.float32)
    cls = sub[..., 1]
    # sample at 1 m px centres
    xs = (x0 + np.arange(n) + 0.5 - ox) / px - 0.5 - i0
    zs = (z0 + np.arange(n) + 0.5 - oz) / px - 0.5 - j0
    mx, mz = np.meshgrid(xs.astype(np.float32), zs.astype(np.float32))
    covf = cv2.remap(cov, mx, mz, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
    clsf = cv2.remap(cls, np.round(mx).astype(np.float32), np.round(mz).astype(np.float32), cv2.INTER_NEAREST, borderMode=cv2.BORDER_REPLICATE)
    return covf, clsf


def _sm(a, s):
    return cv2.GaussianBlur(a, (0, 0), s)


def feats(rgb):
    """Per-pixel multi-scale appearance features (colour, texture, blob contrast) of the leaf-off RGB."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    L = 0.3 * r + 0.59 * g + 0.11 * b
    F = [L, r - L, g - L, b - L]
    for s in (1.0, 2.0, 4.0):
        m2 = _sm(L, s)
        F.append(np.sqrt(np.maximum(_sm(L * L, s) - m2 * m2, 0)))
    F.append(_sm(L, 1.5) - _sm(L, 4.0))
    F.append(_sm(L, 4.0) - _sm(L, 10.0))
    F.append(_sm(L, 10.0) - _sm(L, 25.0))
    F.append(_sm(np.abs(cv2.Laplacian(_sm(L, 1.0), cv2.CV_32F)), 2.0))
    F.append(_sm(g - 0.5 * (r + b), 3.0))
    F.append(_sm(b - 0.5 * (r + g), 3.0))
    F.append(_sm(np.max(rgb, -1) - np.min(rgb, -1), 3.0))
    F.append(cv2.erode(_sm(L, 1.0), np.ones((5, 5), np.uint8)) - _sm(L, 1.0))
    F.append(_sm(L, 3.0))
    F.append(_sm(L, 8.0))
    return np.stack(F, -1).astype(np.float32)


def design(F):
    return np.concatenate([F, F ** 2, np.ones(F.shape[:-1] + (1,), np.float32)], -1)


MODEL = ROOT / 'assets-src' / 'aerial' / 'tree_models.npz'


def train_models(nblocks=110):
    """Ridge regressions from 32 m cell means of the appearance features to (a) NLCD canopy fraction, (b) evergreen fraction
    (NLCD class 42 = 1, 43 = 0.5) over cells with canopy >= 40 %. Applied per pixel they give a crown likelihood and an evergreen
    likelihood at 1 m: the sub-30 m detail NLCD lacks. Held-out cell R2 is printed (0.67 on the first fit)."""
    import random
    init_worker()
    bl = blocks_for_focus()
    random.seed(11)
    random.shuffle(bl)
    X, Yc, Ye, Wc = [], [], [], []
    c = 32
    for bx, bz in bl[:nblocks]:
        n = BLOCK + 2 * MARGIN
        x0, z0 = bx * BLOCK - MARGIN, bz * BLOCK - MARGIN
        rgb = sample_rgb(x0, z0, n)
        if rgb is None:
            continue
        F = feats(rgb)[MARGIN:-MARGIN, MARGIN:-MARGIN]
        cov, cls = canopy_block(x0, z0, n)
        cov = cov[MARGIN:-MARGIN, MARGIN:-MARGIN]
        cls = cls[MARGIN:-MARGIN, MARGIN:-MARGIN]
        evp = np.where(cls == 42, 1.0, np.where(cls == 43, 0.5, 0.0)).astype(np.float32)
        k = BLOCK // c
        X.append(F.reshape(k, c, k, c, -1).mean((1, 3)).reshape(-1, F.shape[-1]))
        Yc.append(cov.reshape(k, c, k, c).mean((1, 3)).reshape(-1) / 100.0)
        Ye.append(evp.reshape(k, c, k, c).mean((1, 3)).reshape(-1))
    X = np.concatenate(X); Yc = np.concatenate(Yc); Ye = np.concatenate(Ye)
    mu, sd = X.mean(0), X.std(0) + 1e-6
    D = design((X - mu) / sd)
    n = len(D)
    idx = np.random.default_rng(0).permutation(n)
    tr, te = idx[:int(n * .8)], idx[int(n * .8):]
    out = {}
    for name, Y, sel in (('canopy', Yc, np.ones(n, bool)), ('evergreen', Ye, Yc >= 0.4)):
        a = np.intersect1d(tr, np.nonzero(sel)[0]); t = np.intersect1d(te, np.nonzero(sel)[0])
        w = np.linalg.solve(D[a].T @ D[a] + 3.0 * np.eye(D.shape[1]), D[a].T @ Y[a])
        pred = D[t] @ w
        print(name, 'cells', len(a), 'held-out R2 %.3f corr %.3f' % (1 - ((pred - Y[t]) ** 2).sum() / ((Y[t] - Y[t].mean()) ** 2).sum(), np.corrcoef(pred, Y[t])[0, 1]))
        w = np.linalg.solve(D[sel].T @ D[sel] + 3.0 * np.eye(D.shape[1]), D[sel].T @ Y[sel])
        out['w_' + name] = w
    np.savez(MODEL, mu=mu, sd=sd, **out)


_M = None


def crown_score(rgb):
    """Per-pixel crown likelihood P (regression on the appearance features, ~0..1) and evergreen likelihood."""
    global _M
    if _M is None:
        _M = dict(np.load(MODEL))
    m = _M
    D = design((feats(rgb) - m['mu']) / m['sd'])
    P = (D @ m['w_canopy']).astype(np.float32)
    E = (D @ m['w_evergreen']).astype(np.float32)
    return P, E


def peaks(S, size):
    mx = ndi.maximum_filter(S, size=size, mode='nearest')
    return (S >= mx) & (S > 0)


def group_of(cls):
    """NLCD class -> 2-bit group the game picks species with: 0 other (41 deciduous ...), 1 evergreen / mixed forest,
    2 developed / open (yards, streets, parks, pasture), 3 riparian."""
    cls = int(cls)
    if cls in (42, 43):
        return 1
    if cls in (21, 22, 23, 24, 81, 71, 52, 31, 11):
        return 2
    if cls == 90:
        return 3
    return 0


def species_bits(ever_v, scale_idx, group, rnd):
    return (1 if ever_v else 0) | (scale_idx << 1) | (group << 3) | (rnd << 5)


def process_block(args):
    bx, bz = args
    n = BLOCK + 2 * MARGIN
    x0, z0 = bx * BLOCK - MARGIN, bz * BLOCK - MARGIN
    rgb = sample_rgb(x0, z0, n)
    if rgb is None:
        return (bx, bz, np.zeros((0, 3), np.float32))
    mask = mask_block(x0, z0, n)
    cov, cls = canopy_block(x0, z0, n)
    P, E = crown_score(rgb)
    ever = cv2.GaussianBlur(E, (0, 0), 2.5)
    S = cv2.GaussianBlur(P, (0, 0), 2.0) * (mask == 0)
    S = S + np.random.default_rng((bx * 7919 + bz) & 0x7fffffff).random(S.shape).astype(np.float32) * 1e-4  # break ties
    # scale index: response at sigma 1.4 vs 4.5 (crown width): small crowns vs big
    Pp = np.clip(P, 0.02, None)
    s_small = cv2.GaussianBlur(Pp, (0, 0), 1.4)
    s_big = cv2.GaussianBlur(Pp, (0, 0), 4.5)
    pk9 = peaks(S, 9) & (mask == 0)
    pk5 = peaks(S, 5) & (mask == 0) & ~pk9
    out = []
    rng = np.random.default_rng((bx * 1000003 + bz * 7 + 13) & 0x7fffffff)
    # per-cell budget from the canopy raster
    cx0 = bx * BLOCK
    cz0 = bz * BLOCK
    for cj in range(BLOCK // CELL):
        for ci in range(BLOCK // CELL):
            x_a, z_a = cx0 + ci * CELL, cz0 + cj * CELL
            sl = (slice(z_a - z0, z_a - z0 + CELL), slice(x_a - x0, x_a - x0 + CELL))
            cv = cov[sl]
            covm = float(cv.mean()) / 100.0
            free_frac = float((mask[sl] == 0).mean())
            if covm < 0.08 or free_frac < 0.05:
                continue
            # canopy % is over the cell including road / roof area that cannot hold trunks: the trees still stand
            # at the edges, so scale by sqrt(free) rather than the raw free fraction
            want = int(round(covm * CELL * CELL / CROWN_M2 * min(1.0, free_frac ** 0.5 + 0.15)))
            if want <= 0:
                continue
            cands = []
            for pk, bonus in ((pk9[sl], 1.0), (pk5[sl], 0.0)):
                ys, xs = np.nonzero(pk)
                for y, x in zip(ys, xs):
                    cands.append((float(S[sl][y, x]) + bonus, x, y))
            cands.sort(reverse=True)
            kept = []
            grid = {}
            def near(x, y):
                gx, gy = int(x // MIN_SEP), int(y // MIN_SEP)
                for dx in (-1, 0, 1):
                    for dy in (-1, 0, 1):
                        for (px_, py_) in grid.get((gx + dx, gy + dy), ()):
                            if (px_ - x) ** 2 + (py_ - y) ** 2 < MIN_SEP ** 2:
                                return True
                return False
            def add(x, y):
                kept.append((x, y))
                grid.setdefault((int(x // MIN_SEP), int(y // MIN_SEP)), []).append((x, y))
            for sc, x, y in cands:
                if len(kept) >= want:
                    break
                if sc < 0.15 and len(kept) >= 2:  # nothing tree-like left here: jittered fill takes over
                    break
                if not near(x + 0.5, y + 0.5):
                    add(x + 0.5, y + 0.5)
            tries = 0
            mk = mask[sl]
            while len(kept) < want and tries < want * 12:
                tries += 1
                x, y = rng.random() * CELL, rng.random() * CELL
                if mk[int(y), int(x)] or near(x, y):
                    continue
                if rng.random() > 0.35 + covm * 0.65:
                    continue
                add(x, y)
            for x, y in kept:
                gx = int(np.clip(x, 0, CELL - 1)); gy = int(np.clip(y, 0, CELL - 1))
                ev = float(ever[sl][gy, gx])
                sz = float(s_small[sl][gy, gx]), float(s_big[sl][gy, gx])
                out.append((x_a + x, z_a + y, ev, sz[1] / max(sz[0], 1e-3), int(cls[sl][gy, gx])))
    if not out:
        return (bx, bz, np.zeros((0, 5), np.float32))
    arr = np.array(out, np.float32)
    # evergreen flag: the top EV_SHARE[group] of the block's aerial evergreen likelihood within each NLCD group; size class
    # (young / medium / mature 25 / 40 / 35 %) from the block's crown-width ratio quantiles
    grp = np.array([group_of(c) for c in arr[:, 4]])
    flag = np.zeros(len(arr), np.float32)
    for g_, share in EV_SHARE.items():
        m = grp == g_
        if m.sum() >= 8:
            flag[m] = (arr[m, 2] >= np.quantile(arr[m, 2], 1.0 - share)).astype(np.float32)
    arr[:, 2] = flag
    q1, q2 = np.quantile(arr[:, 3], [0.25, 0.65])
    arr[:, 3] = np.where(arr[:, 3] < q1, 0.0, np.where(arr[:, 3] < q2, 1.0, 2.0))
    return (bx, bz, arr)


def blocks_for_focus():
    f = json.load(open(DATA / 'focus.json'))
    polys = [Polygon(s['outer']) for s in f['polygons']]
    u = prep(unary_union(polys).buffer(20))
    xs = [p[0] for s in f['polygons'] for p in s['outer']]
    zs = [p[1] for s in f['polygons'] for p in s['outer']]
    out = []
    for bz in range(int(math.floor(min(zs) / BLOCK)), int(math.floor(max(zs) / BLOCK)) + 1):
        for bx in range(int(math.floor(min(xs) / BLOCK)), int(math.floor(max(xs) / BLOCK)) + 1):
            if u.intersects(box(bx * BLOCK, bz * BLOCK, (bx + 1) * BLOCK, (bz + 1) * BLOCK)):
                out.append((bx, bz))
    return out


EV_SHARE = {0: 0.05, 1: 0.6, 2: 0.12, 3: 0.05}  # share of trees flagged evergreen per NLCD group (aerial rank decides which)
EV_THR = 0.5


def size_class(ratio):
    return int(ratio)


def pack(results, focus_filter=True):
    """results: list of (bx, bz, array[x, z, ever, scale ratio, cls]) -> compressed bytes + stats."""
    allp = []
    for bx, bz, a in results:
        if len(a):
            allp.append(a)
    P = np.concatenate(allp) if allp else np.zeros((0, 5), np.float32)
    if focus_filter:  # the game's FOCUS boundary (world_builder._free_spot rejects everything outside it)
        import shapely
        f = json.load(open(DATA / 'focus.json'))
        polys = []
        for sh in f['polygons']:
            pg = Polygon(sh['outer'], [h for h in sh.get('holes', [])])
            polys.append(pg)
        inside = shapely.contains_xy(unary_union(polys), P[:, 0], P[:, 1])
        print('inside focus', int(inside.sum()), 'of', len(P))
        P = P[inside]
    tx = np.floor(P[:, 0] / 256).astype(np.int32)
    tz = np.floor(P[:, 1] / 256).astype(np.int32)
    order = np.lexsort((tz, tx))
    P, tx, tz = P[order], tx[order], tz[order]
    rng = np.random.default_rng(1234)
    recs = bytearray()
    idx = []
    i = 0
    n = len(P)
    cnt = 0
    while i < n:
        j = i
        while j < n and tx[j] == tx[i] and tz[j] == tz[i]:
            j += 1
        idx.append((int(tx[i]), int(tz[i]), cnt, j - i))
        for k in range(i, j):
            x, z, ev, ratio, cls = P[k]
            lx = int(np.clip(round((x - tx[k] * 256) * 256), 0, 65535))
            lz = int(np.clip(round((z - tz[k] * 256) * 256), 0, 65535))
            evg = 1 if (ev > EV_THR) else 0
            recs += struct.pack('<HHB', lx, lz, species_bits(evg, size_class(ratio), group_of(cls), int(rng.integers(0, 8))))
        cnt += j - i
        i = j
    head = bytearray(b'STA1') + struct.pack('<I', len(idx))
    for t in idx:
        head += struct.pack('<hhII', *t)
    body = bytes(head + recs)
    return body, n


if __name__ == '__main__':
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require("game/data/trees_aerial.bin")  # b36: real data build only with --write (docs/TESTING.md)
    args = sys.argv[1:]
    workers = 24
    if '--workers' in args:
        workers = int(args[args.index('--workers') + 1])
    t0 = time.time()
    if '--train' in args:
        train_models()
        sys.exit(0)
    if '--probe' in args:
        i = args.index('--probe')
        x, z = float(args[i + 1]), float(args[i + 2])
        bx, bz = int(math.floor(x / BLOCK)), int(math.floor(z / BLOCK))
        init_worker()
        r = process_block((bx, bz))
        n = BLOCK + 2 * MARGIN
        x0, z0 = bx * BLOCK - MARGIN, bz * BLOCK - MARGIN
        rgb = sample_rgb(x0, z0, n)
        img = (rgb[MARGIN:-MARGIN, MARGIN:-MARGIN, ::-1] * 255).astype(np.uint8).copy()
        img = cv2.resize(img, None, fx=2, fy=2, interpolation=cv2.INTER_CUBIC)
        for row in r[2]:
            cv2.circle(img, (int((row[0] - bx * BLOCK) * 2), int((row[1] - bz * BLOCK) * 2)), 3,
                       (0, 255, 255) if row[2] > EV_THR else (0, 0, 255), -1)
        outp = Path(args[i + 3]) if len(args) > i + 3 else Path('/tmp/probe.png')
        cv2.imwrite(str(outp), img)
        print('trees in block', len(r[2]), 'per km2', len(r[2]) / (BLOCK * BLOCK / 1e6), round(time.time() - t0, 1), 's')
        sys.exit(0)
    bl = blocks_for_focus()
    print('blocks', len(bl), flush=True)
    res = []
    with ProcessPoolExecutor(workers, initializer=init_worker) as ex:
        for k, r in enumerate(ex.map(process_block, bl, chunksize=2)):
            res.append(r)
            if k % 40 == 0:
                print(k, sum(len(a[2]) for a in res), round(time.time() - t0), 's', flush=True)
    body, n = pack(res)
    OUT.write_bytes(zlib.compress(body, 9))
    meta = {'file': 'res://data/trees_aerial.bin', 'format': 'zlib(STA1, u32 ntiles, ntiles x <hhII tx tz first count, records <HHB x z (1/256 m in the 256 m tile) attr)',
            'attr': 'bit0 evergreen (leaf-off aerial green bias), bits1-2 size class 0..2, bits3-4 NLCD group (0 other, 1 evergreen/mixed, 2 developed/open, 3 riparian), bits5-7 variation', 'count': int(n), 'bytes': len(body),
            'source': 'SC RFA orthoimagery (z17, leaf-off) crown detection + NLCD 2021 canopy counts (tools/build_tree_points.py)'}
    json.dump(meta, open(DATA / 'trees_aerial.json', 'w'), indent=1)
    print('trees', n, 'bin bytes', OUT.stat().st_size, round(time.time() - t0), 's')
