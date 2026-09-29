"""Two-storey Craftsman bungalows for McHan St and Seawright Ln (Haynie-Sirrine). Pure Python (numpy + PIL), no Blender.

PS2 budget: <= 2.5k triangles per house, one 512 px atlas per palette (4 x 4 cells of 128 px, world-scaled), a matching
night-window emissive map. Reference: Bennett's photos of the new Craftsman houses on Seawright / McHan (sage siding, white
trim, low-pitched gable with wide overhang and exposed rafter tails, knee braces, full-width porch with a gabled entry,
tapered white square columns on brick piers, white rail, dark shingle roof).

Outputs game/assets/v2/buildings/house_craftsman_bungalow_{a,b,c}[_alt].glb (+ _albedo.png, _emissive.png) and appends
the modules to house_catalog.json (same record shape as build_neighborhood_house_catalog.py).
Run: python3 assets-src/build_craftsman_bungalows.py
"""
import json, math, struct, hashlib
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'game/assets/v2/buildings'
CELL = 128
PN = 120  # periodic pattern size; 4 px wrapped gutter each side keeps mip levels from bleeding into the next cell
G = (CELL - PN) // 2
# atlas cells: index -> (metres across u, metres across v, tile in u?)
CELLS = {
    'siding': (0, 4.0, 2.7, False), 'trim': (1, 1.0, 1.0, False), 'roof': (2, 4.0, 2.4, False), 'brick': (3, 3.2, 0.64, True),
    'door': (4, 1.0, 2.1, False), 'glass': (5, 1.0, 1.4, False), 'gable': (6, 4.0, 2.7, False), 'deck': (7, 2.0, 2.0, True),
    'found': (8, 3.2, 0.64, True), 'ceil': (9, 2.0, 2.0, True),
}
# palettes: siding, gable panel, trim, roof, brick, door
PALETTES = {
    'a': dict(siding=(182, 208, 164), gable=(204, 222, 186), trim=(240, 238, 230), roof=(66, 68, 72), brick=(128, 62, 48), door=(120, 104, 88)),
    'a_alt': dict(siding=(206, 190, 150), gable=(226, 214, 180), trim=(244, 240, 228), roof=(70, 62, 58), brick=(112, 56, 44), door=(46, 86, 92)),
    'b': dict(siding=(150, 170, 185), gable=(184, 200, 212), trim=(238, 238, 236), roof=(74, 76, 80), brick=(140, 76, 58), door=(126, 42, 36)),
    'b_alt': dict(siding=(160, 168, 138), gable=(196, 202, 172), trim=(236, 232, 218), roof=(58, 62, 60), brick=(120, 68, 52), door=(52, 66, 96)),
    'c': dict(siding=(198, 176, 140), gable=(220, 202, 168), trim=(242, 240, 232), roof=(78, 66, 58), brick=(122, 60, 46), door=(60, 92, 70)),
    'c_alt': dict(siding=(150, 160, 150), gable=(184, 192, 182), trim=(240, 240, 236), roof=(64, 66, 70), brick=(132, 70, 54), door=(150, 104, 44)),
}
# geometry variants: A front gable (photo house), B side gable with a front dormer, C narrow front gable
GEOM = {'a': dict(kind='front', W=8.6, D=9.6), 'b': dict(kind='side', W=10.8, D=8.4), 'c': dict(kind='front', W=7.4, D=9.2)}


def tile_noise(rng, n, amp):
    a = rng.normal(0, 1, (n, n))
    f = np.fft.fft2(a)
    fy = np.fft.fftfreq(n)[:, None]; fx = np.fft.fftfreq(n)[None, :]
    f *= 1.0 / (0.03 + np.hypot(fx, fy) * 8)
    a = np.real(np.fft.ifft2(f)); a /= a.std() + 1e-6
    return a * amp


def make_atlas(pal, seed):
    rng = np.random.default_rng(seed)
    im = Image.new('RGB', (4 * CELL, 4 * CELL), (128, 128, 128))
    em = Image.new('RGB', (4 * CELL, 4 * CELL), (0, 0, 0))
    def gutter(arr, wrap):
        """PN x PN pattern -> CELL x CELL cell: wrapped (tileable) or edge-replicated gutter."""
        arr = np.asarray(arr, np.uint8)
        if wrap:
            idx = (np.arange(CELL) - G) % PN
            return Image.fromarray(arr[idx][:, idx])
        return Image.fromarray(np.pad(arr, ((G, G), (G, G), (0, 0)), mode='edge'))
    def put(name, arr, emg=None, wrap=True):
        i = CELLS[name][0]
        im.paste(gutter(arr, wrap), (i % 4 * CELL, i // 4 * CELL))
        if emg is not None:
            em.paste(gutter(emg, wrap), (i % 4 * CELL, i // 4 * CELL))
    def base(col, amp=5):
        n = tile_noise(rng, PN, amp)
        return np.clip(np.array(col, float)[None, None, :] + n[:, :, None], 0, 255)
    # lap siding: 15 laps over 2.7 m (8 px each): a light top edge and dark shadow line under each lap
    for name in ('siding', 'gable'):
        a = base(pal[name])
        for y in range(PN):
            f = (y * 15 / PN) % 1.0
            k = 1.0 + 0.05 * (0.5 - f)
            if f > 0.78: k = 0.80 + 0.5 * (1 - f)
            if f < 0.12: k = 1.07
            a[y] *= k
        put(name, a)
    put('trim', base(pal['trim'], 3))
    # shingles: 15 courses over 2.4 m, staggered joints, darker at each course base
    a = base(pal['roof'], 6)
    for y in range(PN):
        f = (y * 15 / PN) % 1.0
        a[y] *= 0.80 + 0.30 * f
        if f < 0.14: a[y] *= 0.70
    for c in range(15):
        for x in range(0, PN, 10):
            xx = (x + (c % 2) * 5) % PN
            a[c * 8:c * 8 + 7, xx, :] *= 0.74
    put('roof', a)
    # brick: 8 courses over 0.64 m (15 px each), 15 bricks over 3.2 m (8 px each); mortar lines
    for name, col in (('brick', pal['brick']), ('found', tuple(int(c * 0.7) for c in pal['brick']))):
        a = base(col, 16)
        for c in range(8):
            y0 = c * 15
            a[y0:y0 + 2, :, :] = (196, 190, 176)
            for x in range(0, PN, 8):
                xx = (x + (c % 2) * 4) % PN
                a[y0:y0 + 15, xx, :] = (196, 190, 176)
        put(name, a)
    # door: painted with a glazed top and a raised lower panel
    d = Image.new('RGB', (PN, PN), pal['door']); dr = ImageDraw.Draw(d)
    dk = tuple(int(c * 0.70) for c in pal['door'])
    dr.rectangle((12, 6, PN - 13, PN - 7), outline=dk, width=3)
    dr.rectangle((22, 12, PN - 23, 52), fill=(70, 84, 100), outline=dk, width=3)
    dr.rectangle((22, 62, PN - 23, 108), outline=dk, width=3)
    put('door', np.array(d), wrap=False)
    # window glass: sky reflection gradient with a muntin grid; emissive: warm night interior
    g = np.zeros((PN, PN, 3)); e = np.zeros((PN, PN, 3))
    for y in range(PN):
        t = y / PN
        g[y] = np.array((104, 132, 160)) * (1 - t) + np.array((34, 44, 60)) * t
        e[y] = np.array((255, 205, 130)) * (0.55 + 0.45 * (1 - t))
    gi, ei = Image.fromarray(g.astype('uint8')), Image.fromarray(e.astype('uint8'))
    for image in (gi, ei):
        dr = ImageDraw.Draw(image)
        col = tuple(pal['trim']) if image is gi else (0, 0, 0)
        dr.rectangle((0, 0, PN - 1, PN - 1), outline=col, width=5)
        dr.line((PN // 2, 0, PN // 2, PN), fill=col, width=4)
        dr.line((0, 50, PN, 50), fill=col, width=4)
    put('glass', np.array(gi), np.array(ei), wrap=False)
    put('deck', base((150, 148, 142), 6))
    put('ceil', base((176, 205, 214), 4))
    return im, em


class Mesh:
    def __init__(self):
        self.pos, self.nor, self.uv, self.idx = [], [], [], []

    def _cellrect(self, name):
        i, su, sv, tu = CELLS[name]
        u0 = (i % 4 * CELL + G) / (4 * CELL); v0 = (i // 4 * CELL + G) / (4 * CELL)
        span = PN / (4 * CELL)
        return u0, v0, span, su, sv, tu

    def tri(self, a, b, c, uvs, hint=None):
        a, b, c = map(np.array, (a, b, c))
        n = np.cross(b - a, c - a)
        ln = np.linalg.norm(n)
        if ln < 1e-9:
            return
        n /= ln
        if hint is not None and np.dot(n, hint) < 0:
            b, c = c, b; uvs = [uvs[0], uvs[2], uvs[1]]; n = -n
        base = len(self.pos)
        for p, uv in zip((a, b, c), uvs):
            self.pos.append(p); self.nor.append(n); self.uv.append(uv)
        self.idx += [base, base + 1, base + 2]

    def quad(self, p0, p1, p2, p3, cell, hint=None, full=False):
        """p0->p1 along u, p0->p3 along v. Subdivided to the cell's world size (u only when the cell tiles in u)."""
        u0, v0, span, su, sv, tu = self._cellrect(cell)
        p0, p1, p2, p3 = map(np.array, (p0, p1, p2, p3))
        lu = np.linalg.norm(p1 - p0); lv = np.linalg.norm(p3 - p0)
        nu = max(1, math.ceil(lu / su - 1e-6)) if (tu and not full) else 1
        nv = max(1, math.ceil(lv / sv - 1e-6)) if not full else 1
        for i in range(nu):
            for j in range(nv):
                fu0, fu1 = i / nu, (i + 1) / nu
                fv0, fv1 = j / nv, (j + 1) / nv
                def pt(fu, fv): return p0 + (p1 - p0) * fu + (p3 - p0) * fv
                # texture extent of this piece (metres / cell metres), clipped to the cell
                du = min(1.0, lu * (fu1 - fu0) / su) if (tu and not full) else 1.0
                dv = min(1.0, lv * (fv1 - fv0) / sv) if not full else 1.0
                if not full and not tu: du = 1.0
                q = [pt(fu0, fv0), pt(fu1, fv0), pt(fu1, fv1), pt(fu0, fv1)]
                uvq = [(u0, v0 + span * (1 - 0)), (u0 + span * du, v0 + span), (u0 + span * du, v0 + span * (1 - dv)), (u0, v0 + span * (1 - dv))]
                self.tri(q[0], q[1], q[2], [uvq[0], uvq[1], uvq[2]], hint)
                self.tri(q[0], q[2], q[3], [uvq[0], uvq[2], uvq[3]], hint)

    def poly(self, pts, cell, hint=None):
        """Planar polygon (fan), planar UVs in cell metres (u along first edge), clipped to one cell."""
        pts = [np.array(p) for p in pts]
        u0, v0, span, su, sv, tu = self._cellrect(cell)
        ax = pts[1] - pts[0]; ax /= np.linalg.norm(ax)
        n = np.cross(pts[1] - pts[0], pts[2] - pts[0]); n /= np.linalg.norm(n)
        ay = np.cross(n, ax)
        uv = []
        for p in pts:
            x = np.dot(p - pts[0], ax); y = np.dot(p - pts[0], ay)
            uu = min(1.0, max(0.0, x / su)) if tu else min(1.0, max(0.0, x / (su * 2)))
            vv = min(1.0, max(0.0, y / sv))
            uv.append((u0 + span * uu, v0 + span * (1 - vv)))
        for i in range(1, len(pts) - 1):
            self.tri(pts[0], pts[i], pts[i + 1], [uv[0], uv[i], uv[i + 1]], hint)

    def box(self, c, s, cells, skip=('bot',), tilt=None):
        x, y, z = c; sx, sy, sz = s[0] / 2, s[1] / 2, s[2] / 2
        cell = cells if isinstance(cells, dict) else {k: cells for k in ('top', 'bot', 'front', 'back', 'left', 'right')}
        P = lambda a, b, d: (x + a * sx, y + b * sy, z + d * sz)
        faces = {'top': [P(-1, 1, -1), P(1, 1, -1), P(1, 1, 1), P(-1, 1, 1)], 'bot': [P(-1, -1, 1), P(1, -1, 1), P(1, -1, -1), P(-1, -1, -1)],
                 'front': [P(-1, -1, -1), P(1, -1, -1), P(1, 1, -1), P(-1, 1, -1)], 'back': [P(1, -1, 1), P(-1, -1, 1), P(-1, 1, 1), P(1, 1, 1)],
                 'left': [P(-1, -1, 1), P(-1, -1, -1), P(-1, 1, -1), P(-1, 1, 1)], 'right': [P(1, -1, -1), P(1, -1, 1), P(1, 1, 1), P(1, 1, -1)]}
        hints = {'top': (0, 1, 0), 'bot': (0, -1, 0), 'front': (0, 0, -1), 'back': (0, 0, 1), 'left': (-1, 0, 0), 'right': (1, 0, 0)}
        for k, q in faces.items():
            if k in skip: continue
            self.quad(*q, cell[k], hint=np.array(hints[k]))

    def frustum(self, cx, cz, y0, y1, w0, d0, w1, d1, cell, top=True):
        b = [(cx - w0 / 2, y0, cz - d0 / 2), (cx + w0 / 2, y0, cz - d0 / 2), (cx + w0 / 2, y0, cz + d0 / 2), (cx - w0 / 2, y0, cz + d0 / 2)]
        t = [(cx - w1 / 2, y1, cz - d1 / 2), (cx + w1 / 2, y1, cz - d1 / 2), (cx + w1 / 2, y1, cz + d1 / 2), (cx - w1 / 2, y1, cz + d1 / 2)]
        ctr = np.array((cx, (y0 + y1) / 2, cz))
        for i in range(4):
            j = (i + 1) % 4
            mid = (np.array(b[i]) + np.array(b[j]) + np.array(t[i]) + np.array(t[j])) / 4
            self.quad(b[i], b[j], t[j], t[i], cell, hint=mid - ctr)
        if top:
            self.quad(t[0], t[1], t[2], t[3], cell, hint=np.array((0, 1, 0)), full=True)

    def beam(self, a, b, w, cell):
        """Oriented square-section beam between a and b (4 side faces + ends skipped)."""
        a, b = np.array(a, float), np.array(b, float)
        d = b - a; d /= np.linalg.norm(d)
        up = np.array((0, 1, 0)) if abs(d[1]) < 0.9 else np.array((1, 0, 0))
        r = np.cross(d, up); r /= np.linalg.norm(r); u = np.cross(r, d)
        c = [(-r - u) * w / 2, (r - u) * w / 2, (r + u) * w / 2, (-r + u) * w / 2]
        for i in range(4):
            j = (i + 1) % 4
            self.quad(a + c[i], a + c[j], b + c[j], b + c[i], cell, hint=(c[i] + c[j]) / 2, full=True)


def y_on(z, z0, y0, z1, y1):
    return y0 + (y1 - y0) * (z - z0) / (z1 - z0)


def window(m, x, y_lo, z, w, h, side='front'):
    """A framed window proud of a wall at depth z (front wall faces -Z, back +Z, left -X, right +X)."""
    tw = 0.10
    if side in ('front', 'back'):
        s = -1 if side == 'front' else 1
        m.box((x, y_lo + h / 2, z + s * 0.035), (w + 2 * tw, h + 2 * tw, 0.07), 'trim', skip=('bot', 'top', 'left', 'right', 'back' if s < 0 else 'front'))
        m.quad((x - w / 2, y_lo, z + s * 0.075), (x + w / 2, y_lo, z + s * 0.075), (x + w / 2, y_lo + h, z + s * 0.075), (x - w / 2, y_lo + h, z + s * 0.075), 'glass', hint=np.array((0, 0, s)), full=True)
        m.box((x, y_lo - 0.05, z + s * 0.11), (w + 0.3, 0.08, 0.14), 'trim', skip=('bot',))  # sill
    else:  # x is the wall x, z the position along the wall
        s = -1 if side == 'left' else 1
        m.box((x + s * 0.035, y_lo + h / 2, z), (0.07, h + 2 * tw, w + 2 * tw), 'trim', skip=('bot', 'top', 'front', 'back', 'right' if s < 0 else 'left'))
        m.quad((x + s * 0.075, y_lo, z - w / 2), (x + s * 0.075, y_lo, z + w / 2), (x + s * 0.075, y_lo + h, z + w / 2), (x + s * 0.075, y_lo + h, z - w / 2), 'glass', hint=np.array((s, 0, 0)), full=True)


def build_house(g):
    """Returns (Mesh, info) for geometry variant g."""
    m = Mesh()
    kind, W, D = g['kind'], g['W'], g['D']
    hx, hz = W / 2, D / 2
    base_y, eave_y = 0.45, 0.0
    h1 = 2.72
    front = -hz
    # ---- foundation
    m.box((0, base_y / 2, 0), (W + 0.08, base_y, D + 0.08), 'found', skip=('bot', 'top'))
    if kind == 'front':
        h2 = 2.55
        eave_y = base_y + h1 + h2
        yb = base_y + h1  # belly band
        walls = [(base_y, yb), (yb, eave_y)]
    else:
        eave_y = base_y + h1 + 0.75
        yb = base_y + h1
        walls = [(base_y, eave_y)]
    # ---- walls (siding) with corner boards; front/back/left/right
    for (y0, y1) in walls:
        m.quad((-hx, y0, front), (hx, y0, front), (hx, y1, front), (-hx, y1, front), 'siding', hint=np.array((0, 0, -1)))
        m.quad((hx, y0, hz), (-hx, y0, hz), (-hx, y1, hz), (hx, y1, hz), 'siding', hint=np.array((0, 0, 1)))
        m.quad((-hx, y0, hz), (-hx, y0, front), (-hx, y1, front), (-hx, y1, hz), 'siding', hint=np.array((-1, 0, 0)))
        m.quad((hx, y0, front), (hx, y0, hz), (hx, y1, hz), (hx, y1, front), 'siding', hint=np.array((1, 0, 0)))
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box((sx * (hx + 0.03), (base_y + eave_y) / 2, sz * (hz + 0.03)), (0.16, eave_y - base_y, 0.16), 'trim', skip=('bot', 'top'))
    if kind == 'front':
        for s, z, hint in ((-1, front, (0, 0, -1)), (1, hz, (0, 0, 1))):  # belly band
            m.box((0, yb, z + s * 0.04), (W + 0.06, 0.14, 0.08), 'trim', skip=('bot',))
        for s, x in ((-1, -hx), (1, hx)):
            m.box((x + s * 0.04, yb, 0), (0.08, 0.14, D + 0.06), 'trim', skip=('bot',))
    # ---- roof
    oh, ohz = 0.62, 0.78  # eave overhang (x), rake overhang (z)
    pitch = math.radians(25 if kind == 'front' else 31)
    tail_cell = 'trim'
    if kind == 'front':
        rise = (hx + oh) * math.tan(pitch)
        ridge = eave_y - 0.10 + rise
        zf, zb = front - ohz, hz + ohz
        ey = eave_y - 0.10
        # slopes (top) and soffit
        m.quad((-hx - oh, ey, zf), (-hx - oh, ey, zb), (0, ridge, zb), (0, ridge, zf), 'roof', hint=np.array((-1, 1, 0)))
        m.quad((hx + oh, ey, zb), (hx + oh, ey, zf), (0, ridge, zf), (0, ridge, zb), 'roof', hint=np.array((1, 1, 0)))
        m.quad((-hx - oh, ey - 0.05, zf), (hx + oh, ey - 0.05, zf), (hx + oh, ey - 0.05, zb), (-hx - oh, ey - 0.05, zb), 'ceil', hint=np.array((0, -1, 0)), full=True)
        # front gable wall (lighter panel) under the overhang, back gable in siding
        m.poly([(-hx, eave_y, front), (hx, eave_y, front), (0, ridge - 0.02 - (oh) * math.tan(pitch), front)], 'gable', hint=np.array((0, 0, -1)))
        m.poly([(hx, eave_y, hz), (-hx, eave_y, hz), (0, ridge - 0.02 - (oh) * math.tan(pitch), hz)], 'siding', hint=np.array((0, 0, 1)))
        # barge boards along both rakes at the front and back, a fascia along each eave
        for z, s in ((zf, -1), (zb, 1)):
            for sx in (-1, 1):
                a = (sx * (hx + oh), ey - 0.02, z); b = (0, ridge - 0.02, z)
                m.quad((a[0], a[1] - 0.24, z), (b[0], b[1] - 0.24, z), (b[0], b[1] + 0.02, z), (a[0], a[1] + 0.02, z), 'trim', hint=np.array((0, 0, s)), full=True)
        for sx in (-1, 1):
            m.quad((sx * (hx + oh), ey - 0.22, zf), (sx * (hx + oh), ey - 0.22, zb), (sx * (hx + oh), ey + 0.02, zb), (sx * (hx + oh), ey + 0.02, zf), 'trim', hint=np.array((sx, 0, 0)), full=True)
        # exposed rafter tails under the eaves
        n = int((D + 1.2) / 0.78)
        for sx in (-1, 1):
            for i in range(n + 1):
                z = zf + 0.25 + i * (zb - zf - 0.5) / n
                m.box((sx * (hx + oh - 0.10), ey - 0.15, z), (0.30, 0.10, 0.09), 'trim', skip=('bot',))
        # purlin ends and knee braces on the front gable
        for k in (0.3, 0.62):
            for sx in (-1, 1):
                x = sx * (hx + oh) * (1 - k)
                yy = ey + rise * k * (hx + oh) / (hx + oh) - 0.08 - 0.07
                m.box((x, yy - 0.30 + 0.0, front - ohz + 0.12), (0.10, 0.10, 0.28), 'trim', skip=('bot',))
        for sx in (-1, 1):
            m.beam((sx * (hx - 0.05), eave_y - 0.95, front - 0.02), (sx * (hx + oh - 0.10), eave_y - 0.30, front - ohz + 0.10), 0.09, 'trim')
            m.beam((sx * (hx - 0.05), eave_y - 0.95, hz + 0.02), (sx * (hx + oh - 0.10), eave_y - 0.30, hz + ohz - 0.10), 0.09, 'trim')
        gable_vent_y = eave_y + 0.55
        m.box((0, gable_vent_y, front - 0.03), (0.55, 0.85, 0.06), 'trim', skip=('bot', 'top', 'left', 'right', 'back'))
        m.quad((-0.22, gable_vent_y - 0.35, front - 0.065), (0.22, gable_vent_y - 0.35, front - 0.065), (0.22, gable_vent_y + 0.35, front - 0.065), (-0.22, gable_vent_y + 0.35, front - 0.065), 'glass', hint=np.array((0, 0, -1)), full=True)
        ridge_y = ridge
    else:
        rise = (hz + ohz) * math.tan(pitch)
        ey = eave_y - 0.12
        ridge = ey + rise
        xl, xr = -hx - ohz, hx + ohz
        zf, zb = front - oh, hz + oh
        m.quad((xl, ey, zf), (xr, ey, zf), (xr, ridge, 0), (xl, ridge, 0), 'roof', hint=np.array((0, 1, -1)))
        m.quad((xr, ey, zb), (xl, ey, zb), (xl, ridge, 0), (xr, ridge, 0), 'roof', hint=np.array((0, 1, 1)))
        m.quad((xl, ey - 0.05, zf), (xr, ey - 0.05, zf), (xr, ey - 0.05, zb), (xl, ey - 0.05, zb), 'ceil', hint=np.array((0, -1, 0)), full=True)
        gy = ridge - 0.02 - (ohz) * math.tan(pitch)
        m.poly([(-hx, eave_y, front + 0.0), (-hx, eave_y, hz), (-hx, gy, 0)], 'gable', hint=np.array((-1, 0, 0)))
        m.poly([(hx, eave_y, hz), (hx, eave_y, front), (hx, gy, 0)], 'gable', hint=np.array((1, 0, 0)))
        for x, s in ((xl, -1), (xr, 1)):
            for sz in (-1, 1):
                a = (x, ey - 0.02, sz * (hz + oh)); b = (x, ridge - 0.02, 0)
                m.quad((x, a[1] - 0.24, a[2]), (x, b[1] - 0.24, b[2]), (x, b[1] + 0.02, b[2]), (x, a[1] + 0.02, a[2]), 'trim', hint=np.array((s, 0, 0)), full=True)
        for z, s in ((zf, -1), (zb, 1)):
            m.quad((xl, ey - 0.22, z), (xr, ey - 0.22, z), (xr, ey + 0.02, z), (xl, ey + 0.02, z), 'trim', hint=np.array((0, 0, s)), full=True)
        n = int((W + 1.2) / 0.78)
        for s in (-1, 1):
            for i in range(n + 1):
                x = xl + 0.25 + i * (xr - xl - 0.5) / n
                m.box((x, ey - 0.15, s * (hz + oh - 0.10)), (0.09, 0.10, 0.30), 'trim', skip=('bot',))
        for sx in (-1, 1):
            for sz in (-1, 1):
                m.beam((sx * (hx - 0.02), eave_y - 0.55, sz * (hz - 0.02)), (sx * (hx + ohz - 0.12), eave_y - 0.15, sz * (hz - 0.02)), 0.08, 'trim')
        ridge_y = ridge
    # ---- chimney (brick, on the left flank, through the roof)
    cx, cz = (-hx + 0.55, 1.4) if kind == 'front' else (-hx * 0.55, 0.0)
    top = ridge_y + 0.55
    m.box((cx, (base_y + top) / 2, cz), (0.85, top - base_y, 0.85), 'brick', skip=('bot',))
    m.box((cx, top + 0.06, cz), (1.0, 0.12, 1.0), 'trim', skip=('bot',))
    # ---- porch: full-width brick base, deck, steps, piers, tapered columns, beam, ceiling, roof
    pd = 2.55
    pf = front - pd
    m.box((0, base_y / 2, front - pd / 2), (W, base_y, pd), {'front': 'brick', 'left': 'brick', 'right': 'brick', 'back': 'brick', 'top': 'deck', 'bot': 'deck'}, skip=('bot', 'back'))
    for (w, y, z0, z1) in ((2.3, 0.30, pf, pf - 0.4), (2.5, 0.15, pf - 0.4, pf - 0.8)):
        m.box((0, y / 2, (z0 + z1) / 2), (w, y, abs(z1 - z0)), {'front': 'brick', 'left': 'brick', 'right': 'brick', 'back': 'brick', 'top': 'deck', 'bot': 'deck'}, skip=('bot', 'back'))
    stairs_z = pf - 0.8
    col_x = [-(hx - 0.40), -1.85, 1.85, hx - 0.40]
    pier_top = base_y + 0.95
    beam_y0 = 2.95
    for x in col_x:
        m.frustum(x, pf + 0.40, base_y, pier_top, 0.72, 0.72, 0.58, 0.58, 'brick')
        m.frustum(x, pf + 0.40, pier_top, beam_y0, 0.40, 0.40, 0.30, 0.30, 'trim', top=False)
        m.box((x, pier_top + 0.03, pf + 0.40), (0.62, 0.06, 0.62), 'trim', skip=('bot',))
        m.box((x, beam_y0 - 0.06, pf + 0.40), (0.44, 0.12, 0.44), 'trim', skip=('bot',))
    # beam along the front and a matching one at the wall
    m.box((0, beam_y0 + 0.16, pf + 0.40), (W + 0.10, 0.34, 0.24), 'trim', skip=('bot',))
    # railing between piers except at the steps
    for (xa, xb) in ((-(hx - 0.40) + 0.36, -1.85 - 0.36), (1.85 + 0.36, (hx - 0.40) - 0.36)):
        zr = pf + 0.40
        m.box(((xa + xb) / 2, pier_top + 0.06, zr), (xb - xa, 0.08, 0.14), 'trim', skip=('bot',))
        m.box(((xa + xb) / 2, base_y + 0.18, zr), (xb - xa, 0.07, 0.10), 'trim', skip=('bot',))
        nb = max(2, int((xb - xa) / 0.34))
        for i in range(nb + 1):
            x = xa + (xb - xa) * i / nb
            m.box((x, (base_y + 0.2 + pier_top) / 2, zr), (0.05, pier_top - base_y - 0.25, 0.05), 'trim', skip=('bot', 'top'))
    # porch ceiling and roof
    m.quad((-hx, beam_y0 + 0.02, front), (hx, beam_y0 + 0.02, front), (hx, beam_y0 + 0.02, pf + 0.28), (-hx, beam_y0 + 0.02, pf + 0.28), 'ceil', hint=np.array((0, -1, 0)), full=True)
    wall_y = 3.95 if kind == 'front' else 3.55
    front_y = beam_y0 + 0.50
    pr_zf = pf + 0.28 - 0.35
    xl, xr = -hx - 0.30, hx + 0.30
    def pr_y(z): return y_on(z, front, wall_y, pr_zf, front_y)
    m.quad((xl, front_y, pr_zf), (xr, front_y, pr_zf), (xr, wall_y, front), (xl, wall_y, front), 'roof', hint=np.array((0, 1, -0.4)))
    m.quad((xl, front_y - 0.05, pr_zf), (xr, front_y - 0.05, pr_zf), (xr, front_y - 0.05, front), (xl, front_y - 0.05, front), 'ceil', hint=np.array((0, -1, 0)), full=True)
    for sx in (-1, 1):
        m.quad((sx * (hx + 0.30), front_y - 0.20, pr_zf), (sx * (hx + 0.30), wall_y - 0.20, front), (sx * (hx + 0.30), wall_y + 0.02, front), (sx * (hx + 0.30), front_y + 0.02, pr_zf), 'trim', hint=np.array((sx, 0, 0)), full=True)
    m.quad((xl, front_y - 0.20, pr_zf), (xr, front_y - 0.20, pr_zf), (xr, front_y + 0.02, pr_zf), (xl, front_y + 0.02, pr_zf), 'trim', hint=np.array((0, 0, -1)), full=True)
    # entry gable over the steps (front-facing), its ridge running back to the wall
    gw = 2.05 + 0.35
    g_eave = front_y + 0.05
    g_ridge = g_eave + gw * math.tan(math.radians(24))
    m.quad((-gw, g_eave, pr_zf - 0.1), (-gw, g_eave - 0.0, front), (0, g_ridge, front), (0, g_ridge, pr_zf - 0.1), 'roof', hint=np.array((-1, 1, 0)))
    m.quad((gw, g_eave, front), (gw, g_eave, pr_zf - 0.1), (0, g_ridge, pr_zf - 0.1), (0, g_ridge, front), 'roof', hint=np.array((1, 1, 0)))
    m.poly([(-gw + 0.10, g_eave - 0.2, pr_zf - 0.08), (gw - 0.10, g_eave - 0.2, pr_zf - 0.08), (0, g_ridge - 0.10, pr_zf - 0.08)], 'gable', hint=np.array((0, 0, -1)))
    for sx in (-1, 1):
        m.quad((sx * gw, g_eave - 0.22, pr_zf - 0.1), (0, g_ridge - 0.22, pr_zf - 0.1), (0, g_ridge + 0.02, pr_zf - 0.1), (sx * gw, g_eave + 0.02, pr_zf - 0.1), 'trim', hint=np.array((0, 0, -1)), full=True)
        m.beam((sx * 1.65, beam_y0 + 0.30, pf + 0.30), (sx * 1.65, g_eave - 0.10, pr_zf - 0.02), 0.08, 'trim')  # short brace in the gable
    # ---- door and windows on the front
    door_y = base_y
    m.box((0, door_y + 1.12, front - 0.05), (1.34, 2.34, 0.10), 'trim', skip=('bot', 'top', 'left', 'right', 'back'))
    m.quad((-0.53, door_y, front - 0.105), (0.53, door_y, front - 0.105), (0.53, door_y + 2.10, front - 0.105), (-0.53, door_y + 2.10, front - 0.105), 'door', hint=np.array((0, 0, -1)), full=True)
    m.box((0.95, 2.55, front - 0.10), (0.16, 0.26, 0.16), 'trim', skip=('bot',))  # porch light
    wy = base_y + 0.78
    window(m, -2.85 if W > 8 else -2.5, wy, front, 1.30, 1.45)
    window(m, 2.85 if W > 8 else 2.5, wy, front, 0.80, 1.20)
    if kind == 'front':
        y2 = yb + 0.55
        window(m, -hx * 0.42, y2, front, 1.60, 1.50)
        window(m, hx * 0.45, y2, front, 0.85, 1.35)
    else:
        # front gable dormer, set back from the wall on the roof
        dz = front + 0.55
        zr0 = dz
        def main_y(z): return ey + (z - zf) * math.tan(pitch)
        dw = 2.15
        d_base = main_y(dz)
        d_eave = d_base + 1.15
        d_ridge = d_eave + dw * math.tan(math.radians(26))
        d_len = 2.3
        dzb = dz + d_len
        m.quad((-dw, d_base, dz), (dw, d_base, dz), (dw, d_eave, dz), (-dw, d_eave, dz), 'siding', hint=np.array((0, 0, -1)))
        m.poly([(-dw, d_eave, dz), (dw, d_eave, dz), (0, d_ridge - 0.22, dz)], 'gable', hint=np.array((0, 0, -1)))
        for sx in (-1, 1):
            m.poly([(sx * dw, main_y(dz), dz), (sx * dw, main_y(dzb), dzb), (sx * dw, d_eave, dzb), (sx * dw, d_eave, dz)], 'siding', hint=np.array((sx, 0, 0)))
        rz = dz - 0.55
        m.quad((-dw - 0.35, d_eave - 0.05, rz), (-dw - 0.35, d_eave - 0.05, dzb), (0, d_ridge, dzb), (0, d_ridge, rz), 'roof', hint=np.array((-1, 1, 0)))
        m.quad((dw + 0.35, d_eave - 0.05, dzb), (dw + 0.35, d_eave - 0.05, rz), (0, d_ridge, rz), (0, d_ridge, dzb), 'roof', hint=np.array((1, 1, 0)))
        for sx in (-1, 1):
            m.quad((sx * (dw + 0.35), d_eave - 0.27, rz), (0, d_ridge - 0.22, rz), (0, d_ridge + 0.02, rz), (sx * (dw + 0.35), d_eave - 0.03, rz), 'trim', hint=np.array((0, 0, -1)), full=True)
        window(m, -0.62, d_base + 0.20, dz, 0.85, 0.85)
        window(m, 0.62, d_base + 0.20, dz, 0.85, 0.85)
        for sx in (-1, 1):
            m.beam((sx * (dw - 0.05), d_eave - 0.55, dz - 0.02), (sx * (dw + 0.30), d_eave - 0.10, rz + 0.05), 0.08, 'trim')
    # ---- side and rear windows
    levels = [base_y + 0.78] + ([yb + 0.55] if kind == 'front' else [])
    for side in (-1, 1):
        for yy in levels:
            for zz in (-D * 0.22, D * 0.12, D * 0.34):
                if kind == 'front' and yy == levels[0] and side == -1 and abs(zz - 1.4) < 1.6:
                    continue
                window(m, side * hx, yy, zz, 0.95, 1.30 if yy != levels[0] else 1.20, 'left' if side < 0 else 'right')
    for x in (-W * 0.25, W * 0.25):
        for yy in levels:
            window(m, x, yy, hz, 1.0, 1.3, 'back')
    # back door + small stoop
    m.box((W * 0.05, base_y + 1.05, hz + 0.05), (1.3, 2.3, 0.10), 'trim', skip=('bot', 'top', 'left', 'right', 'front'))
    m.box((W * 0.05, 0.22, hz + 0.75), (1.9, 0.44, 1.4), {'top': 'deck', 'front': 'brick', 'back': 'brick', 'left': 'brick', 'right': 'brick', 'bot': 'deck'}, skip=('bot',))
    info = dict(W=W, D=D, top=ridge_y, eave=eave_y, porch_z=pf, stairs_z=stairs_z, base_y=base_y, beam_y=beam_y0,
                hx=hx, hz=hz, light=(0.95, 2.55, front - 0.20), pier_top=pier_top, front=front)
    return m, info


def collision(info):
    """(collision node meshes) as (name, positions, indices): body box, roof wedge box, porch floor + steps (upward surfaces)."""
    hx, hz = info['hx'], info['hz']
    def cube(lo, hi):
        x0, y0, z0 = lo; x1, y1, z1 = hi
        p = [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), (x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)]
        f = [(0, 2, 1), (0, 3, 2), (4, 5, 6), (4, 6, 7), (0, 1, 5), (0, 5, 4), (1, 2, 6), (1, 6, 5), (2, 3, 7), (2, 7, 6), (3, 0, 4), (3, 4, 7)]
        return p, [i for t in f for i in t]
    shell = cube((-hx, 0, -hz), (hx, info['eave'], hz))
    roof = cube((-hx, info['eave'], -hz), (hx, info['top'] - 0.3, hz))
    pf, sz = info['porch_z'], info['stairs_z']
    # walkable surfaces: porch deck, two steps (same heights as the other neighbourhood kits: .45 / .30 / .15)
    def flat(x0, x1, z0, z1, y):
        return [(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)], [0, 2, 1, 0, 3, 2]
    parts = [flat(-hx, hx, info['front'] - 2.55, info['front'], .45), flat(-1.15, 1.15, pf - 0.4, pf, .30), flat(-1.25, 1.25, pf - 0.8, pf - 0.4, .15)]
    P, I = [], []
    for p, i in parts:
        I += [k + len(P) for k in i]; P += p
    return [('shell-colonly', *shell), ('roof-colonly', *roof), ('porch-colonly', P, I)]


def write_glb(path, name, mesh, info, tex_name, colliders, emissive=None):
    P = np.array(mesh.pos, np.float32); N = np.array(mesh.nor, np.float32); U = np.array(mesh.uv, np.float32)
    I = np.array(mesh.idx, np.uint32)
    bins = bytearray(); views = []; accs = []
    def add(arr, target, comp, typ, extra=None):
        while len(bins) % 4: bins.append(0)
        off = len(bins); bins.extend(arr.tobytes())
        views.append({'buffer': 0, 'byteOffset': off, 'byteLength': arr.nbytes, 'target': target})
        a = {'bufferView': len(views) - 1, 'componentType': comp, 'count': int(arr.shape[0]) if arr.ndim else len(arr), 'type': typ}
        if extra: a.update(extra)
        accs.append(a); return len(accs) - 1
    meshes = []; nodes = []
    def prim(pos, nor, uv, idx, mat=None):
        at = {'POSITION': add(pos, 34962, 5126, 'VEC3', {'min': pos.min(0).tolist(), 'max': pos.max(0).tolist()})}
        if nor is not None: at['NORMAL'] = add(nor, 34962, 5126, 'VEC3')
        if uv is not None: at['TEXCOORD_0'] = add(uv, 34962, 5126, 'VEC2')
        pr = {'attributes': at, 'indices': add(idx.astype(np.uint16), 34963, 5123, 'SCALAR')}
        if mat is not None: pr['material'] = mat
        return pr
    meshes.append({'name': name, 'primitives': [prim(P, N, U, I, 0)]})
    for cname, cp, ci in colliders:
        cp = np.array(cp, np.float32); ci = np.array(ci, np.uint32)
        meshes.append({'name': cname, 'primitives': [prim(cp, None, None, ci)]})
    marks = {'entrance': [0, info['base_y'], info['front'] - 0.35], 'front_reference': [0, 0, info['stairs_z']],
             'light': list(info['light']), 'porch': [0, info['base_y'], info['front'] - 1.3], 'stairs_entry': [0, 0, info['stairs_z']]}
    for k, v in marks.items():
        nodes.append({'name': k, 'translation': [float(x) for x in v]})
    nodes.append({'name': name, 'mesh': 0})
    for i, (cname, _, _) in enumerate(colliders):
        nodes.append({'name': cname, 'mesh': i + 1})
    doc = {'asset': {'version': '2.0', 'generator': 'assets-src/build_craftsman_bungalows.py'},
           'scene': 0, 'scenes': [{'name': 'Scene', 'nodes': list(range(len(nodes)))}], 'nodes': nodes, 'meshes': meshes,
           'materials': [{'name': name, 'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}, 'metallicFactor': 0.0, 'roughnessFactor': 0.92},
                          'doubleSided': True, **({'emissiveTexture': {'index': 1}, 'emissiveFactor': [1, 1, 1]} if False else {})}],
           'textures': [{'source': 0, 'sampler': 0}], 'images': [{'uri': tex_name}],
           'samplers': [{'magFilter': 9729, 'minFilter': 9987, 'wrapS': 33071, 'wrapT': 33071}],
           'buffers': [{'byteLength': len(bins)}], 'bufferViews': views, 'accessors': accs}
    js = json.dumps(doc, separators=(',', ':')).encode(); js += b' ' * (-len(js) % 4)
    while len(bins) % 4: bins.append(0)
    blob = struct.pack('<4sII', b'glTF', 2, 12 + 8 + len(js) + 8 + len(bins)) + struct.pack('<I4s', len(js), b'JSON') + js + struct.pack('<I4s', len(bins), b'BIN\0') + bytes(bins)
    path.write_bytes(blob)
    return P


def main():
    modules = []
    for pal_key, pal in PALETTES.items():
        gk = pal_key[0]
        name = 'house_craftsman_bungalow_' + pal_key
        mesh, info = build_house(GEOM[gk])
        atlas, emis = make_atlas(pal, seed=ord(gk) * 7 + (3 if pal_key.endswith('alt') else 0))
        atlas.save(OUT / (name + '_albedo.png')); emis.save(OUT / (name + '_emissive.png'))
        col = collision(info)
        P = write_glb(OUT / (name + '.glb'), name, mesh, info, name + '_albedo.png', col)
        tris = len(mesh.idx) // 3
        lo, hi = P.min(0), P.max(0)
        cb = {}
        for cname, cp, _ in col:
            cp = np.array(cp); cb[cname] = [cp.min(0).tolist(), cp.max(0).tolist()]
        glb = OUT / (name + '.glb')
        modules.append({
            'name': name, 'path': str(glb.relative_to(ROOT)), 'sha256': hashlib.sha256(glb.read_bytes()).hexdigest(), 'triangles': tris,
            'style': 'craftsman_bungalow_' + gk, 'palette': 'alternate' if pal_key.endswith('alt') else 'primary',
            'body_footprint_m': [info['W'], info['D']], 'visual_bounds_godot_m': [lo.tolist(), hi.tolist()],
            'lot_clearance_size_m': [float(hi[0] - lo[0]), float(hi[2] - lo[2])],
            'markers_godot_m': {'entrance': [0, info['base_y'], info['front'] - 0.35], 'light': list(info['light']),
                                'porch': [0, info['base_y'], info['front'] - 1.3], 'stairs_entry': [0, 0, info['stairs_z']]},
            'collision_bounds_godot_m': cb,
            'textures': {'albedo': str((OUT / (name + '_albedo.png')).relative_to(ROOT)), 'emissive': str((OUT / (name + '_emissive.png')).relative_to(ROOT))},
            'metadata': {'style': 'craftsman_bungalow_' + gk, 'footprint_m': [info['W'], info['D']], 'entrance_x_m': [0], 'neighborhood_group': 1,
                         'features': 'Two-storey Craftsman: low-pitch gable, wide eaves, rafter tails, knee braces, gabled porch on tapered columns over brick piers'}})
        print(name, 'tris', tris, 'bounds', np.round(lo, 2).tolist(), np.round(hi, 2).tolist())
    cat = json.loads((OUT / 'house_catalog.json').read_text())
    names = {m['name'] for m in modules}
    cat['modules'] = [m for m in cat['modules'] if m['name'] not in names] + modules
    (OUT / 'house_catalog.json').write_text(json.dumps(cat, indent=2) + '\n')
    print('CRAFTSMAN_BUNGALOWS_READY', len(modules))


if __name__ == '__main__':
    main()
