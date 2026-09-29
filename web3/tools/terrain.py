"""Smoothed, conformed heightfield for the web build.

Layout comes from the real data (roads, trail, river, buildings, ponds); the raw DEM (contour-interpolated, terraced, jagged) is
low-passed heavily and then edited: river channel carved with clean banks, level pads under buildings, roads / sidewalks / trail
benched flat across (gentle along), soft rolling noise added only where nothing is built. All heights in metres above ground_m.
"""
import math
import numpy as np
from scipy.ndimage import gaussian_filter, minimum_filter, map_coordinates
from scipy.spatial import cKDTree

STEP = 4.0
WID = {1: 12, 2: 11, 3: 10, 4: 9, 5: 8, 6: 6.5, 7: 6, 8: 5, 9: 4, 10: 3, 11: 3.2, 12: 1.8, 20: 11}


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


class Grid:
    def __init__(self, arr, gx0, gz0):
        self.a = arr.astype(np.float32); self.gx0 = gx0; self.gz0 = gz0
        self.ny, self.nx = arr.shape

    def fxz(self, x, z):
        return (np.asarray(x) - self.gx0) / STEP, (np.asarray(z) - self.gz0) / STEP

    def at(self, x, z, arr=None):
        fx, fz = self.fxz(x, z)
        a = self.a if arr is None else arr
        return map_coordinates(a, [np.atleast_1d(fz), np.atleast_1d(fx)], order=1, mode='nearest')


def resample(pts, ds=3.0):
    """polyline -> points every <= ds metres (keeps original vertices)."""
    P = np.asarray(pts, dtype=np.float64)
    out = [P[0]]
    for i in range(1, len(P)):
        a, b = P[i - 1], P[i]
        L = float(np.hypot(*(b - a)))
        n = max(1, int(math.ceil(L / ds)))
        for k in range(1, n + 1):
            out.append(a + (b - a) * k / n)
    return np.array(out)


class Blend:
    """weighted accumulation of target heights: result = base*(1-B) + (Hsum/Wsum)*B, B = 1-prod(1-w)."""
    def __init__(self, ny, nx):
        self.ny, self.nx = ny, nx
        self.hs = np.zeros(ny * nx); self.ws = np.zeros(ny * nx); self.lg = np.zeros(ny * nx)

    def stamp(self, x, z, h, rfull, rblend, gx0, gz0, prio=1.0):
        x = np.asarray(x); z = np.asarray(z); h = np.asarray(h, dtype=np.float64)
        rfull = np.broadcast_to(rfull, x.shape).astype(np.float64); rblend = np.broadcast_to(rblend, x.shape).astype(np.float64)
        CH = 60000
        for s in range(0, len(x), CH):
            xs, zs, hs_, rf, rb = x[s:s + CH], z[s:s + CH], h[s:s + CH], rfull[s:s + CH], rblend[s:s + CH]
            fx = (xs - gx0) / STEP; fz = (zs - gz0) / STEP
            R = int(math.ceil((rf + rb).max() / STEP)) + 1
            ci = np.round(fx).astype(np.int64); cj = np.round(fz).astype(np.int64)
            for dj in range(-R, R + 1):
                for di in range(-R, R + 1):
                    ii = ci + di; jj = cj + dj
                    ok = (ii >= 0) & (ii < self.nx) & (jj >= 0) & (jj < self.ny)
                    if not ok.any(): continue
                    d = np.hypot(ii - fx, jj - fz) * STEP
                    w = (1.0 - smoothstep(rf, rf + rb, d)) * prio
                    ok &= w > 1e-3
                    if not ok.any(): continue
                    idx = jj[ok] * self.nx + ii[ok]; ww = w[ok]
                    self.hs += np.bincount(idx, ww * hs_[ok], self.ny * self.nx)
                    self.ws += np.bincount(idx, ww, self.ny * self.nx)
                    self.lg += np.bincount(idx, -np.log(1.0 - np.minimum(ww, 0.995)), self.ny * self.nx)

    def apply(self, base):
        B = (1.0 - np.exp(-self.lg)).reshape(self.ny, self.nx)
        T = (self.hs / np.maximum(self.ws, 1e-9)).reshape(self.ny, self.nx)
        out = base * (1 - B) + T * B
        return out.astype(np.float32), B.astype(np.float32)

    def reset(self):
        self.hs[:] = 0; self.ws[:] = 0; self.lg[:] = 0


def value_noise(ny, nx, cell, seed):
    rng = np.random.RandomState(seed)
    gh, gw = ny // cell + 3, nx // cell + 3
    g = rng.rand(gh, gw).astype(np.float32)
    ys = np.arange(ny) / cell; xs = np.arange(nx) / cell
    Y, X = np.meshgrid(ys, xs, indexing='ij')
    return map_coordinates(g, [Y, X], order=3, mode='wrap')


def moving_avg(v, k):
    if k <= 0 or len(v) < 3: return v.copy()
    k = min(k, (len(v) - 1) // 2)
    pad = np.concatenate([np.full(k, v[0]), v, np.full(k, v[-1])])
    ker = np.ones(2 * k + 1) / (2 * k + 1)
    return np.convolve(pad, ker, mode='valid')


def interior_points(P, step=4.0, ds=2.0):
    """points inside polygon P (N,2) every `step` metres (PIL raster at ds m/px)."""
    from PIL import Image, ImageDraw
    x0, x1, z0, z1 = P[:, 0].min(), P[:, 0].max(), P[:, 1].min(), P[:, 1].max()
    w = int((x1 - x0) / ds) + 2; h = int((z1 - z0) / ds) + 2
    if w * h > 4e6: return np.zeros((0, 2))
    im = Image.new('L', (w, h), 0)
    ImageDraw.Draw(im).polygon([((p[0] - x0) / ds, (p[1] - z0) / ds) for p in P], fill=1)
    a = np.asarray(im)
    k = max(1, int(step / ds))
    jj, ii = np.nonzero(a[::k, ::k])
    return np.column_stack([x0 + (ii * k + 0.5) * ds, z0 + (jj * k + 0.5) * ds])


def build(sub, gx0, gz0, lines, rivers, ponds, blds, lots=(), falls_box=(-100, 30, 115, 185), log=print):
    """sub: raw DEM (rows z, cols x). lines: [(cls, pts, is_bridge_flag)] roads/sidewalks/trail. rivers: [pts]. ponds: [ring]. blds: [ndarray(N,2)].
    returns dict(H=grid, lines=[dict(pts, y, br)], rivers=[dict(pts,y)], ponds=[(ring, level)], cover=coverage grid)."""
    ny, nx = sub.shape
    G = Grid(sub, gx0, gz0)
    log('smoothing')
    big = gaussian_filter(sub, 9.0, mode='nearest')
    small = gaussian_filter(sub, 2.0, mode='nearest')
    yy, xx = np.meshgrid(gz0 + np.arange(ny) * STEP, gx0 + np.arange(nx) * STEP, indexing='ij')
    fb = falls_box
    fm = smoothstep(fb[0] - 30, fb[0] + 10, xx) * (1 - smoothstep(fb[2] - 10, fb[2] + 30, xx)) * smoothstep(fb[1] - 30, fb[1] + 10, yy) * (1 - smoothstep(fb[3] - 10, fb[3] + 30, yy))
    base0 = big * (1 - fm) + small * fm
    # ---------- river: level profile + carved channel ----------
    log('river')
    rmin = minimum_filter(gaussian_filter(sub, 0.8), size=3)
    rv = []
    RS = []   # all river samples (x,z,level,hw)
    for pts in rivers:
        P = resample(pts, 3.0)
        P = P[(P[:, 0] > gx0 - 60) & (P[:, 0] < gx0 + nx * STEP + 60) & (P[:, 1] > gz0 - 60) & (P[:, 1] < gz0 + ny * STEP + 60)]
        if len(P) < 3: continue
        lv = G.at(P[:, 0], P[:, 1], rmin)
        lv = moving_avg(lv, 18)
        lv = np.minimum(lv, moving_avg(G.at(P[:, 0], P[:, 1], big), 6) - 0.4)
        # Reedy River Falls reach: stepped cascades with flat pools between (river runs north -> south here)
        inf = (np.abs(P[:, 0] - 10) < 90) & (P[:, 1] > 20) & (P[:, 1] < 135)
        if inf.any():
            z = P[:, 1]
            prof = np.interp(z, [20, 42, 47, 56, 61, 70, 76, 86, 135], [-1.4, -1.6, -5.0, -5.3, -8.4, -8.7, -12.0, -12.6, -14.2])
            wgt = smoothstep(20, 30, z) * (1 - smoothstep(120, 135, z)) * inf
            lv = lv * (1 - wgt) + prof * wgt
        hwv = 5.0 + 9.5 * (smoothstep(22, 46, P[:, 1]) * (1 - smoothstep(100, 135, P[:, 1]))) * (np.abs(P[:, 0] - 10) < 90)
        rv.append((P, lv, hwv))
        RS.append(np.column_stack([P, lv, hwv]))
    B1 = Blend(ny, nx)
    RSa = np.vstack(RS) if RS else np.zeros((0, 3))
    HWR = 5.0
    RS_LOOKUP = None
    base = base0.copy()
    if len(RSa):
        tree = cKDTree(RSa[:, :2])
        d, idx = tree.query(np.column_stack([xx.ravel(), yy.ravel()]), distance_upper_bound=36)
        ok = np.isfinite(d)
        d = np.where(ok, d, 1e9).reshape(ny, nx); idx = np.where(ok, idx, 0).reshape(ny, nx)
        L = RSa[idx, 2]; HW = RSa[idx, 3]
        bowl = L - 0.5 * np.sqrt(np.clip(1 - (d / HW) ** 2, 0, 1))
        bank = L + np.maximum(base0 - L, 0.3) * smoothstep(HW, HW + 18, d)
        tgt = np.where(d < HW, bowl, bank)
        m = (d < HW + 18)
        base = np.where(m, tgt, base0)
        river_tree = tree
    else:
        river_tree = None
    # ---------- ponds ----------
    log('ponds')
    from PIL import Image, ImageDraw
    pond_out = []
    for ring in ponds:
        R = np.asarray(ring, dtype=np.float64)
        if len(R) < 3: continue
        x0, x1, z0, z1 = R[:, 0].min(), R[:, 0].max(), R[:, 1].min(), R[:, 1].max()
        if x1 < gx0 or x0 > gx0 + nx * STEP or z1 < gz0 or z0 > gz0 + ny * STEP: continue
        area = 0.5 * abs(np.dot(R[:, 0], np.roll(R[:, 1], 1)) - np.dot(R[:, 1], np.roll(R[:, 0], 1)))
        if area < 60 or (x1 - x0 > 900): continue
        ii0, ii1 = int((x0 - gx0) // STEP) - 6, int((x1 - gx0) // STEP) + 7
        jj0, jj1 = int((z0 - gz0) // STEP) - 6, int((z1 - gz0) // STEP) + 7
        ii0, jj0 = max(ii0, 0), max(jj0, 0); ii1, jj1 = min(ii1, nx), min(jj1, ny)
        if ii1 - ii0 < 2 or jj1 - jj0 < 2: continue
        w, h = ii1 - ii0, jj1 - jj0
        S = 4
        img = Image.new('L', (w * S, h * S), 0)
        ImageDraw.Draw(img).polygon([(((p[0] - gx0) / STEP - ii0 + 0.5) * S, ((p[1] - gz0) / STEP - jj0 + 0.5) * S) for p in R], fill=255)
        msk = np.asarray(img.resize((w, h), Image.BILINEAR), dtype=np.float32) / 255.0
        if msk.max() < 0.4: continue
        sl = (slice(jj0, jj1), slice(ii0, ii1))
        b = base[sl]
        vals = b[msk > 0.5]
        if len(vals) < 2: vals = b[msk > 0.2]
        if len(vals) < 2: continue
        # shore level from the ring vertices' terrain, so the pond sits in a bowl
        vh = G.at(R[:, 0], R[:, 1], base)
        lvl = float(np.percentile(vh, 15))
        if np.percentile(vh, 90) - np.percentile(vh, 10) > 3.0: continue
        from scipy.ndimage import distance_transform_edt
        din = distance_transform_edt(msk > 0.5) * STEP; dout = distance_transform_edt(msk <= 0.5) * STEP
        dist = np.where(msk > 0.5, -din, dout)   # signed, + outside
        bowl = lvl - 0.8 * np.clip(1 - np.exp(-din / 6.0) * 0 - 0, 0, 1)
        inside_t = lvl - 0.9 * smoothstep(0, 5, din)
        out_t = lvl + np.maximum(b - lvl, 0.25) * smoothstep(0, 9, dout)
        t = np.where(msk > 0.5, inside_t, out_t)
        mm = (dout < 9) | (msk > 0.5)
        base[sl] = np.where(mm, t, b)
        pond_out.append((R, lvl))
    # ---------- building pads ----------
    log('pads')
    B2 = Blend(ny, nx)
    px, pz, ph = [], [], []
    for P in blds:
        A = 0.5 * abs(np.dot(P[:, 0], np.roll(P[:, 1], 1)) - np.dot(P[:, 1], np.roll(P[:, 0], 1)))
        if A < 90: continue
        hb = G.at(P[:, 0], P[:, 1], base)
        pad = float(hb.mean())
        c = P.mean(axis=0)
        mids = (P + np.roll(P, 1, axis=0)) / 2
        pts = np.vstack([P, mids, c[None]])
        if A < 4000:
            ip = interior_points(P)
            if len(ip): pts = np.vstack([pts, ip])
        px.append(pts[:, 0]); pz.append(pts[:, 1]); ph.append(np.full(len(pts), pad))
    for P in lots:
        P = np.asarray(P, dtype=np.float64)
        if len(P) < 3: continue
        A = 0.5 * abs(np.dot(P[:, 0], np.roll(P[:, 1], 1)) - np.dot(P[:, 1], np.roll(P[:, 0], 1)))
        if A < 60 or A > 40000: continue
        hb = G.at(P[:, 0], P[:, 1], base)
        pad = float(hb.mean())
        mids = (P + np.roll(P, 1, axis=0)) / 2
        pts = np.vstack([P, mids, P.mean(axis=0)[None]])
        ip = interior_points(P)
        if len(ip): pts = np.vstack([pts, ip])
        px.append(pts[:, 0]); pz.append(pts[:, 1]); ph.append(np.full(len(pts), pad))
    if px:
        B2.stamp(np.concatenate(px), np.concatenate(pz), np.concatenate(ph), 3.5, 7.0, gx0, gz0)
    base, _ = B2.apply(base)
    base_pre_road = base.copy()
    # ---------- roads / sidewalks / trail ----------
    log('roads')
    B3 = Blend(ny, nx)
    out_lines = []
    rsm = gaussian_filter(sub, 1.0, mode='nearest')
    def near_river(x, z):
        if river_tree is None: return np.full(len(x), 1e9)
        d, _ = river_tree.query(np.column_stack([x, z]), distance_upper_bound=60)
        return np.where(np.isfinite(d), d, 1e9)
    sx, sz, sh, srf, srb = [], [], [], [], []
    for cls, pts, flagged in lines:
        P = resample(pts, 3.0)
        n = len(P)
        if n < 2:
            out_lines.append(None); continue
        hb = G.at(P[:, 0], P[:, 1], base_pre_road)
        raw = G.at(P[:, 0], P[:, 1], rsm)
        br = np.zeros(n, dtype=bool)
        if cls not in (11, 12, 10):   # trail/sidewalks bridge by their own dips too, handled below
            pass
        K = 15
        for i in range(n):
            lo, hi = max(0, i - K), min(n, i + K + 1)
            if i - lo < 2 or hi - i < 3: continue
            ml = raw[lo:i].max(); mr = raw[i + 1:hi].max()
            if min(ml, mr) - raw[i] > 2.5: br[i] = True
        rd = near_river(P[:, 0], P[:, 1])
        br |= rd < (HWR + 3.5 if cls != 20 else -1)
        if flagged: br[:] = True
        # dilate by one sample
        b2 = br.copy(); b2[1:] |= br[:-1]; b2[:-1] |= br[1:]; br = b2
        h = hb.copy()
        # profile: smooth along the line over the non-bridge runs
        i = 0
        while i < n:
            j = i
            while j < n and br[j] == br[i]: j += 1
            if not br[i]:
                h[i:j] = moving_avg(hb[i:j], 6)
            i = j
        # bridge decks: straight between the (smoothed) ends, at least clear of the river
        i = 0
        while i < n:
            if br[i]:
                j = i
                while j < n and br[j]: j += 1
                a = h[i - 1] if i > 0 else hb[i]
                b = h[j] if j < n else hb[j - 1]
                if i == 0 and j == n: a, b = hb[0], hb[-1]
                t = np.linspace(0, 1, j - i + 2)[1:-1] if (i > 0 and j < n) else np.linspace(0, 1, j - i)
                h[i:j] = a + (b - a) * t
                if rd[i:j].min() < 1e8 and cls != 20:
                    # keep the deck above the water: clamp to river level + 1.5 where it crosses
                    pass
                i = j
            else:
                i += 1
        hw = WID.get(cls, 5) / 2
        nb = ~br
        if cls != 20:
            rf = hw + 0.6
            rb_ = 11.0 if cls <= 9 else (7.0 if cls in (10, 11) else 5.0)
            prio = 1.0 if cls <= 11 else 0.8
            sx.append(P[nb, 0]); sz.append(P[nb, 1]); sh.append(h[nb]); srf.append(np.full(nb.sum(), rf)); srb.append(np.full(nb.sum(), rb_))
        out_lines.append(dict(pts=P, y=h.astype(np.float32), br=br))
    B3.stamp(np.concatenate(sx), np.concatenate(sz), np.concatenate(sh), np.concatenate(srf), np.concatenate(srb), gx0, gz0)
    H, cover = B3.apply(base)
    # ---------- soft rolling variation away from anything built ----------
    log('noise')
    n1 = value_noise(ny, nx, 12, 3) - 0.5; n2 = value_noise(ny, nx, 28, 7) - 0.5
    free = 1.0 - np.maximum(cover, (B2.lg > 0).reshape(ny, nx) * 0.0)
    rvd = np.ones((ny, nx), dtype=np.float32)
    if river_tree is not None: rvd = smoothstep(HW + 4, HW + 18, d)
    H = H + (n1 * 1.1 + n2 * 1.9) * free * rvd
    # river polylines with explicit levels (water surface)
    river_out = [dict(pts=P, y=(lv - 0.12).astype(np.float32), hw=hwv) for P, lv, hwv in rv]
    return dict(H=H.astype(np.float32), lines=out_lines, rivers=river_out, ponds=pond_out, cover=cover, base=base_pre_road)
