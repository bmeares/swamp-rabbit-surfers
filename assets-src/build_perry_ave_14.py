"""14 Perry Avenue (West End, Greenville SC): a recognisable low-poly model of the real house, built in Blender.

Reference: Bennett's listing screenshots (~/Downloads/14-perry-ave/, reference only, never shipped). A three-storey
white board-and-batten modern farmhouse: a tall, steep front gable on the left bay (small attic window, triple windows
on both floors under black standing-seam shed awnings on cedar brackets), a side-gabled main roof in charcoal shingle
with one gabled dormer on the right, a small steep porch gable with a rough-cedar king post and V braces on two cedar
posts, a black glazed front door between two lanterns and a 4-lite window with the "14", a two-car carriage garage
and a second-floor cedar deck at the back on the alley. Black aluminium picket fence, stepping stones and loropetalum /
gold-privet beds in front.

Placement: the house stands on the City Downtown Design District massing dt_m1033_p0215 (9.7 x 12.6 m, its 14 Perry
Ave lot; search_index "14 Perry Avenue" = (-1031.8, 215.8) falls inside it). It ships as an authored skin through
game/data/v3_hero_facades.json (world_builder._dt_hero_add), like the downtown heroes: the glb's frame is the massing's
frame (origin = catalog position, game axes, no node transform), vertex colours only (the hero path overrides the
material with a vertex-colour StandardMaterial3D), shown to DT_NEAR. The massing keeps its box collider, so the porch
and the protruding front-gable bay stand just in front of the City footprint (door wall = footprint front) and bring
their own -convcolonly boxes; the City LOD1 massing draws the house beyond DT_NEAR.

Run (headless):
  blender -b --factory-startup --python assets-src/build_perry_ave_14.py -- [--out DIR] [--ground Y]
Writes DIR/perry_ave_14.glb (LOD0 + colliders) and DIR/perry_ave_14_lod1.glb (default DIR = game/assets/v3/heroes),
and prints the stats. --ground is the yard grade relative to the massing origin (fence, beds, stones, steps).
"""
import json
import math
import sys
from pathlib import Path

import bpy
import bmesh

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "game/assets/v2/downtown/downtown_catalog.json"
SLUG = "dt_m1033_p0215"

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
def _arg(name, default):
    return argv[argv.index(name) + 1] if name in argv else default
OUT = Path(_arg("--out", str(ROOT / "game/assets/v3/heroes")))
GROUND = float(_arg("--ground", "-0.55"))   # yard grade below the City base (y = 0 = ground floor)


def hexc(h, a=1.0):
    return (int(h[1:3], 16) / 255.0, int(h[3:5], 16) / 255.0, int(h[5:7], 16) / 255.0, a)


# sRGB-coded vertex colours (same convention as assets-src/downtown/glb.py heroes)
C = {
    "wall": hexc("#E4E2DA"), "batten": hexc("#F4F3EE"), "shadow": hexc("#B4B3AC"), "trim": hexc("#F8F8F4"),
    "roof": hexc("#111214"), "roof2": hexc("#0F1012"), "ridge": hexc("#16171A"), "soffit": hexc("#D8D6CF"),
    "metal": hexc("#26282B"), "seam": hexc("#3C3F43"), "gutter": hexc("#1E1F21"),
    "cedar": hexc("#9C6A42"), "cedar_d": hexc("#7A5232"), "cedar_g": hexc("#8E867A"),
    "glass": hexc("#2C343B"), "glass_hi": hexc("#55687A"), "sash": hexc("#1B1C1E"),
    "door": hexc("#18191B"), "lamp": hexc("#F0B85A"), "found": hexc("#9C988F"),
    "stone": hexc("#8D877D"), "stone2": hexc("#A39C90"), "mulch": hexc("#3A2A20"),
    "loro": hexc("#5B3446"), "loro2": hexc("#6E4256"), "privet": hexc("#A9B53A"), "privet2": hexc("#8E9E2E"),
    "fence": hexc("#151617"), "garage": hexc("#F1F0EB"), "garage_l": hexc("#D2D0C9"), "cushion": hexc("#9E3426"),
    "pink": hexc("#D45A8C"), "leaf": hexc("#4F7A35"), "concrete": hexc("#C9C5BC"),
}

# ---------------------------------------------------------------------------------------------------------------
# House frame. Local (x, y, z): x along the street front, left -> right as seen from Perry Ave; y into the lot (front
# = -y); z up. Units metres, z = 0 = the City massing base (catalog position y).
cat = json.loads(CATALOG.read_text())
B = next(b for b in cat["buildings"] if b["slug"] == SLUG)
P = B["position"]
ring = B["footprint"][0]
# front-left (A), front-right (Bf), rear-right (Cr), rear-left (D): the 9.7 m edge A -> Bf faces Perry Ave (west-north-west)
A, Bf, Cr, D = [(q[0] - P[0], q[1] - P[2]) for q in ring]
fw = math.dist(A, Bf)
fd = math.dist(A, D)
U = ((Bf[0] - A[0]) / fw, (Bf[1] - A[1]) / fw)      # +x in game xz
W = ((D[0] - A[0]) / fd, (D[1] - A[1]) / fd)        # +y (into the lot) in game xz
CEN = ((A[0] + Cr[0]) / 2, (A[1] + Cr[1]) / 2)

M = 0.08                    # skin stands this far outside the City massing faces (no z-fight)
HW = fw / 2 + M             # half width
F = -fd / 2 - M             # front wall (door wall, right section)
R = fd / 2 + M              # rear wall
BAY_X1 = -HW + 5.6          # left bay (front gable) right edge
BAY_C = (-HW + BAY_X1) / 2  # gable apex x
FB = F - 1.5                # bay front (protrudes past the City footprint)
EAVE = 7.0                  # front / side eave height
RIDGE = 12.0
REAR_EAVE = 8.6             # rear wall is a full three storeys (alley side)
YR = F + 5.35               # main ridge line
K = (RIDGE - EAVE) / (YR - F)              # main front slope (rise / run)
K2 = (RIDGE - REAR_EAVE) / (R - YR)        # main rear slope
KG = (RIDGE - EAVE) / (BAY_X1 - BAY_C)     # front gable slope
OV = 0.35                   # eave overhang
OR = 0.3                    # rake overhang


def to_blender(p):
    """Local -> game (massing frame) -> Blender (glTF +Y up: game x = Bx, game y = Bz, game z = -By)."""
    x, y, z = p
    gx = CEN[0] + x * U[0] + y * W[0]
    gz = CEN[1] + x * U[1] + y * W[1]
    return (gx, -gz, z)


class Geo:
    def __init__(self):
        self.verts, self.faces, self.cols = [], [], []

    def poly(self, pts, col, out=None):
        """Polygon (local coords). out: outward hint vector; the winding is flipped to face it."""
        pts = list(pts)
        if out is not None:
            nx = ny = nz = 0.0
            for i, a in enumerate(pts):
                b = pts[(i + 1) % len(pts)]
                nx += (a[1] - b[1]) * (a[2] + b[2])
                ny += (a[2] - b[2]) * (a[0] + b[0])
                nz += (a[0] - b[0]) * (a[1] + b[1])
            if nx * out[0] + ny * out[1] + nz * out[2] < 0:
                pts.reverse()
        i0 = len(self.verts)
        self.verts.extend(pts)
        self.faces.append(tuple(range(i0, i0 + len(pts))))
        self.cols.append(col)

    def box(self, x0, x1, y0, y1, z0, z1, col, skip=(), top=None):
        c = (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2
        f = {
            "-y": [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)],
            "+y": [(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)],
            "-x": [(x0, y0, z0), (x0, y1, z0), (x0, y1, z1), (x0, y0, z1)],
            "+x": [(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)],
            "+z": [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
            "-z": [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)],
        }
        for k, pts in f.items():
            if k in skip:
                continue
            axis = {"x": 0, "y": 1, "z": 2}[k[1]]
            o = [0, 0, 0]
            o[axis] = 1 if k[0] == "+" else -1
            self.poly(pts, top if (k == "+z" and top) else col, o)

    def tris(self):
        return sum(len(f) - 2 for f in self.faces)


class Wall:
    """A vertical wall plane: origin o (s = 0, z = 0), right vector r (as seen from outside), outward normal n."""
    def __init__(self, o, r, n):
        self.o, self.r, self.n = o, r, n

    def p(self, s, z, off=0.0):
        return (self.o[0] + self.r[0] * s + self.n[0] * off, self.o[1] + self.r[1] * s + self.n[1] * off, z)

    def rect(self, g, s0, s1, z0, z1, off, col):
        g.poly([self.p(s0, z0, off), self.p(s1, z0, off), self.p(s1, z1, off), self.p(s0, z1, off)], col,
               (self.n[0], self.n[1], 0))

    def slab(self, g, s0, s1, z0, z1, depth, col, base=0.0, sides=True, bottom=False):
        """A projecting solid (trim band, casing): front at base + depth, side faces back to base."""
        off = base + depth
        self.rect(g, s0, s1, z0, z1, off, col)
        n3 = (self.n[0], self.n[1], 0)
        r3 = (self.r[0], self.r[1], 0)
        if sides:
            g.poly([self.p(s0, z0, base), self.p(s0, z0, off), self.p(s0, z1, off), self.p(s0, z1, base)], col,
                   (-r3[0], -r3[1], 0))
            g.poly([self.p(s1, z0, off), self.p(s1, z0, base), self.p(s1, z1, base), self.p(s1, z1, off)], col, r3)
        g.poly([self.p(s0, z1, base), self.p(s1, z1, base), self.p(s1, z1, off), self.p(s0, z1, off)], col, (0, 0, 1))
        if bottom:
            g.poly([self.p(s0, z0, base), self.p(s1, z0, base), self.p(s1, z0, off), self.p(s0, z0, off)], col, (0, 0, -1))

    def battens(self, g, s0, s1, top, z0=0.0, step=0.48):
        """Board-and-batten: a raised white batten every `step` m, with a soft shadow line on its right."""
        n = int((s1 - s0) / step)
        if n < 1:
            return
        sp = (s1 - s0) / n
        for i in range(1, n):
            s = s0 + i * sp
            zt = min(top(s - 0.035), top(s + 0.035)) - 0.04
            if zt - z0 < 0.25:
                continue
            self.rect(g, s - 0.035, s + 0.035, z0, zt, 0.028, C["batten"])
            self.rect(g, s + 0.035, s + 0.065, z0, zt, 0.012, C["shadow"])


def window(g, w, s, z0, wd, ht, cols=1, rows=2, off=0.0, casing=0.11):
    """A black-sash window with white casing, dark glass (lighter sky reflection up top) and muntins."""
    s0, s1 = s - wd / 2, s + wd / 2
    w.slab(g, s0 - casing, s1 + casing, z0 - casing, z1 := z0 + ht + casing, 0.07, C["trim"], base=off, bottom=True)
    w.slab(g, s0 - casing - 0.04, s1 + casing + 0.04, z0 - casing - 0.07, z0 - casing, 0.10, C["trim"], base=off)  # sill
    f = off + 0.072
    w.rect(g, s0, s1, z0, z0 + ht, f, C["sash"])
    pane_w = wd / cols
    for c in range(cols):
        a0, a1 = s0 + c * pane_w + 0.05, s0 + (c + 1) * pane_w - 0.05
        w.rect(g, a0, a1, z0 + 0.05, z0 + ht * 0.62, f + 0.004, C["glass"])
        w.rect(g, a0, a1, z0 + ht * 0.62, z0 + ht - 0.05, f + 0.004, C["glass_hi"])
        if rows > 1:  # muntins (grid) on the upper sash, as on the street windows
            for r_ in range(1, rows):
                zz = z0 + ht * r_ / rows
                w.rect(g, a0, a1, zz - 0.018, zz + 0.018, f + 0.008, C["sash"])
            mid = (a0 + a1) / 2
            w.rect(g, mid - 0.016, mid + 0.016, z0 + 0.05, z0 + ht - 0.05, f + 0.008, C["sash"])


def awning(g, w, s, z_wall, wd, proj=0.78, drop=0.42):
    """Black standing-seam shed awning on two cedar knee brackets."""
    s0, s1 = s - wd / 2, s + wd / 2
    top_b, top_f = w.p(0, z_wall, 0.03), None
    a = w.p(s0, z_wall, 0.03); b = w.p(s1, z_wall, 0.03)
    c_ = w.p(s1, z_wall - drop, proj); d = w.p(s0, z_wall - drop, proj)
    g.poly([d, c_, b, a], C["metal"], (w.n[0], w.n[1], 1.6))
    n_seams = max(3, int(wd / 0.32))
    for i in range(1, n_seams):
        t = s0 + wd * i / n_seams
        sl = 0.02
        g.poly([w.p(t - sl, z_wall - drop + 0.012, proj), w.p(t + sl, z_wall - drop + 0.012, proj),
                w.p(t + sl, z_wall + 0.012, 0.03), w.p(t - sl, z_wall + 0.012, 0.03)], C["seam"], (w.n[0], w.n[1], 1.6))
    # fascia edge + cheeks
    w.rect(g, s0, s1, z_wall - drop - 0.07, z_wall - drop, proj, C["metal"])
    for ss, sign in ((s0, -1), (s1, 1)):
        g.poly([w.p(ss, z_wall - drop - 0.07, proj), w.p(ss, z_wall - drop, proj), w.p(ss, z_wall, 0.03),
                w.p(ss, z_wall - 0.07, 0.03)], C["metal"], (w.r[0] * sign, w.r[1] * sign, 0))
    # knee brackets: a horizontal arm and a diagonal brace (cedar)
    for ss in (s0 + 0.12, s1 - 0.12):
        arm_z = z_wall - drop - 0.02
        for side in (-1, 1):
            q = ss + side * 0.045
            g.poly([w.p(q, arm_z - 0.1, 0.02), w.p(q, arm_z - 0.1, proj - 0.05), w.p(q, arm_z, proj - 0.05),
                    w.p(q, arm_z, 0.02)], C["cedar"], (w.r[0] * side, w.r[1] * side, 0))
            g.poly([w.p(q, arm_z - 0.75, 0.02), w.p(q, arm_z - 0.1, proj - 0.12), w.p(q, arm_z - 0.1, proj - 0.24),
                    w.p(q, arm_z - 0.75, 0.02 + 0.1)], C["cedar_d"], (w.r[0] * side, w.r[1] * side, 0))
        w.rect(g, ss - 0.045, ss + 0.045, arm_z - 0.1, arm_z, proj - 0.05, C["cedar_d"])
        g.poly([w.p(ss - 0.045, arm_z - 0.1, 0.02), w.p(ss + 0.045, arm_z - 0.1, 0.02),
                w.p(ss + 0.045, arm_z - 0.1, proj - 0.05), w.p(ss - 0.045, arm_z - 0.1, proj - 0.05)], C["cedar_d"], (0, 0, -1))


def plane_z(kind, x, y):
    if kind == "front":
        return EAVE + (y - F) * K
    if kind == "rear":
        return RIDGE - (y - YR) * K2
    if kind == "gable":
        return RIDGE - abs(x - BAY_C) * KG
    raise ValueError(kind)


def build_lod0(g):
    up = (0, 0, 1)
    # --- walls -------------------------------------------------------------------------------------------------
    front_r = Wall((BAY_X1, F), (1, 0), (0, -1))           # right section front (door wall), s from BAY_X1
    bay_f = Wall((-HW, FB), (1, 0), (0, -1))               # bay front, s from -HW
    bay_side = Wall((BAY_X1, FB), (0, 1), (1, 0))          # bay right flank, s from FB
    left = Wall((-HW, R), (0, -1), (-1, 0))                # left side, s = R - y
    right = Wall((HW, F), (0, 1), (1, 0))                  # right side, s = y - F
    rear = Wall((HW, R), (-1, 0), (0, 1))                  # rear (alley), s = HW - x

    zb = -1.6  # walls run below the City base into the ground (terrain varies under the lot)
    # right section front
    front_r.rect(g, 0, HW - BAY_X1, zb, EAVE, 0, C["wall"])
    front_r.battens(g, 0, HW - BAY_X1, lambda s: EAVE, zb)
    # bay front with its gable
    bw = BAY_X1 + HW
    g.poly([bay_f.p(0, zb), bay_f.p(bw, zb), bay_f.p(bw, EAVE), bay_f.p(bw / 2, RIDGE), bay_f.p(0, EAVE)], C["wall"], (0, -1, 0))
    bay_f.battens(g, 0, bw, lambda s: RIDGE - abs(s - bw / 2) * KG, zb)
    bay_side.rect(g, 0, F - FB, zb, EAVE, 0, C["wall"])
    # sides: pentagons up to the main ridge (rear eave is higher: a full third storey at the back)
    def side_top(y):
        if y <= F:
            return EAVE
        return plane_z("front", 0, y) if y <= YR else plane_z("rear", 0, y)
    lpts = [(-HW, FB, zb), (-HW, R, zb), (-HW, R, REAR_EAVE), (-HW, YR, RIDGE), (-HW, F, EAVE), (-HW, FB, EAVE)]
    g.poly(lpts, C["wall"], (-1, 0, 0))
    left.battens(g, 0, R - FB, lambda s: side_top(R - s), zb)
    rpts = [(HW, F, zb), (HW, R, zb), (HW, R, REAR_EAVE), (HW, YR, RIDGE), (HW, F, EAVE)]
    g.poly(rpts, C["wall"], (1, 0, 0))
    right.battens(g, 0, R - F, lambda s: side_top(F + s), zb)
    rear.rect(g, 0, 2 * HW, zb, REAR_EAVE, 0, C["wall"])
    rear.battens(g, 0, 2 * HW, lambda s: REAR_EAVE, zb)

    # floor-line trim bands (white, proud of the battens) + base trim
    for w_, s0, s1 in ((front_r, 0, HW - BAY_X1), (bay_f, 0, bw), (bay_side, 0, F - FB), (left, 0, R - FB),
                       (right, 0, R - F), (rear, 0, 2 * HW)):
        w_.slab(g, s0, s1, 3.32, 3.52, 0.05, C["trim"])
        w_.slab(g, s0, s1, -0.25, 0.18, 0.045, C["trim"])
    rear.slab(g, 0, 2 * HW, 6.25, 6.43, 0.05, C["trim"])
    for w_, s1 in ((left, R - FB), (right, R - F)):
        pass
    bay_f.slab(g, 0, bw, EAVE - 0.22, EAVE, 0.06, C["trim"])           # frieze at the gable base
    for w_, s1 in ((bay_f, bw), (front_r, HW - BAY_X1)):
        pass
    # corner boards
    for w_, s, top in ((bay_f, 0, EAVE), (bay_f, bw, EAVE), (front_r, HW - BAY_X1, EAVE), (left, 0, REAR_EAVE),
                       (right, R - F, REAR_EAVE), (rear, 0, REAR_EAVE), (rear, 2 * HW, REAR_EAVE)):
        w_.slab(g, max(0.0, s - 0.15) if s > 0 else 0, s if s > 0 else 0.15, -0.25, top - 0.05, 0.05, C["trim"])

    # --- foundation skirt --------------------------------------------------------------------------------------
    g.box(-HW - 0.03, HW + 0.03, F - 0.03, R + 0.03, zb - 0.3, -0.25, C["found"], skip=("+z", "-z"))
    g.box(-HW - 0.03, BAY_X1 + 0.03, FB - 0.03, F, zb - 0.3, -0.25, C["found"], skip=("+z", "-z", "+y"))

    # --- roofs -------------------------------------------------------------------------------------------------
    xl, xr = -HW - OR, HW + OR
    yv = F - OR * KG / K     # where the front-gable valleys meet the rake overhang lines
    # main front slope: left sliver (beside the gable) + right section (dormer sits on it)
    g.poly([(xl, yv, plane_z("front", 0, yv)), (BAY_C, YR, RIDGE), (xl, YR, RIDGE)], C["roof"], up)
    xe = BAY_X1 + OV * K / KG
    g.poly([(xe, F - OV, plane_z("front", 0, F - OV)), (xr, F - OV, plane_z("front", 0, F - OV)),
            (xr, YR, RIDGE), (BAY_C, YR, RIDGE)], C["roof"], up)
    # main rear slope
    g.poly([(xl, YR, RIDGE), (xr, YR, RIDGE), (xr, R + OV, plane_z("rear", 0, R + OV)),
            (xl, R + OV, plane_z("rear", 0, R + OV))], C["roof2"], up)
    # front gable (steep, ~60 deg), back to the main ridge; its valleys are the plane intersections
    yf = FB - OV
    gl, gr = -HW - OR, BAY_X1 + OR
    g.poly([(gl, yf, plane_z("gable", gl, 0)), (BAY_C, yf, RIDGE), (BAY_C, YR, RIDGE), (gl, yv, plane_z("gable", gl, 0))],
           C["roof"], (-1, 0, 0.6))
    g.poly([(BAY_C, yf, RIDGE), (gr, yf, plane_z("gable", gr, 0)), (gr, yv, plane_z("gable", gr, 0)), (BAY_C, YR, RIDGE)],
           C["roof"], (1, 0, 0.6))
    # roof thickness / fascia: white rake boards on the front gable, black gutters on the eaves
    t = 0.2
    for xa, xb in ((gl, BAY_C), (gr, BAY_C)):
        za, zb_ = plane_z("gable", xa, 0), RIDGE
        g.poly([(xa, yf, za - t), (xb, yf, zb_ - t), (xb, yf, zb_ + 0.03), (xa, yf, za + 0.03)], C["trim"], (0, -1, 0))
        # rake soffit (underside), so the deep gable reads from the pavement
        g.poly([(xa, yf, za - t), (xb, yf, zb_ - t), (xb, FB, zb_ - t - 0.1 * 0 + 0.0 - (0.0)), (xa, FB, za - t)],
               C["soffit"], (0, 0, -1))
    # main rakes (side gables) + their fascia
    for x_, sgn in ((xl, -1), (xr, 1)):
        zr0, zr1 = plane_z("rear", 0, R + OV), plane_z("front", 0, F - OV)
        pts = [(x_, R + OV, zr0), (x_, YR, RIDGE)]
        if sgn > 0:
            pts.append((x_, F - OV, zr1))
        else:
            pts.append((x_, yv, plane_z("front", 0, yv)))
        for a, b in zip(pts, pts[1:]):
            g.poly([(x_, a[1], a[2] - t), (x_, b[1], b[2] - t), (x_, b[1], b[2] + 0.03), (x_, a[1], a[2] + 0.03)],
                   C["trim"], (sgn, 0, 0))
    # eave gutters (black K-style box) and soffits
    def gutter(x0, x1, y_, z_, outward):
        g.box(x0, x1, y_ - 0.07 if outward < 0 else y_, y_ if outward < 0 else y_ + 0.07, z_ - 0.16, z_ + 0.02, C["gutter"])
    gutter(xe, xr, F - OV, plane_z("front", 0, F - OV), -1)
    g.poly([(BAY_X1, F - OV, plane_z("front", 0, F - OV) - 0.12), (xr, F - OV, plane_z("front", 0, F - OV) - 0.12),
            (xr, F, plane_z("front", 0, F - OV) - 0.12), (BAY_X1, F, plane_z("front", 0, F - OV) - 0.12)], C["soffit"], (0, 0, -1))
    gutter(xl, xr, R + OV, plane_z("rear", 0, R + OV), 1)
    g.poly([(xl, R, plane_z("rear", 0, R + OV) - 0.12), (xr, R, plane_z("rear", 0, R + OV) - 0.12),
            (xr, R + OV, plane_z("rear", 0, R + OV) - 0.12), (xl, R + OV, plane_z("rear", 0, R + OV) - 0.12)], C["soffit"], (0, 0, -1))
    # front gable side eaves: gutter along each, at the gable's low edges (over the bay walls)
    for x_ in (gl, gr):
        z_ = plane_z("gable", x_, 0)
        g.box(x_ - 0.07 if x_ < 0 else x_, x_ if x_ < 0 else x_ + 0.07, yf, yv if x_ < 0 else F, z_ - 0.16, z_ + 0.02, C["gutter"])
    # ridge caps
    g.box(xl, xr, YR - 0.09, YR + 0.09, RIDGE - 0.02, RIDGE + 0.07, C["ridge"])
    g.box(BAY_C - 0.09, BAY_C + 0.09, yf, YR, RIDGE - 0.02, RIDGE + 0.07, C["ridge"])
    # downspouts
    for (x_, y_) in ((HW + 0.05, F - 0.2), (BAY_X1 + 0.12, FB + 0.15), (-HW - 0.12, FB + 0.15), (HW + 0.05, R + 0.05),
                     (-HW - 0.12, R + 0.05)):
        top = EAVE - 0.1 if y_ < 0 else REAR_EAVE - 0.1
        g.box(x_ - 0.05, x_ + 0.05, y_ - 0.05, y_ + 0.05, GROUND - 0.2, top, C["gutter"])

    # --- dormer on the right section ---------------------------------------------------------------------------
    dc, dw = BAY_X1 + 2.2, 1.7
    dy = F + 0.55
    dz0 = plane_z("front", 0, dy)
    dz_e, dz_r = dz0 + 1.55, dz0 + 1.55 + 0.85 * (dw / 2 + 0.15) / 0.85 * 0.9
    dkg = (dz_r - dz_e) / (dw / 2 + 0.15)
    dback = F + (dz_r - EAVE) / K            # where the dormer ridge meets the main slope
    dfw = Wall((dc - dw / 2, dy), (1, 0), (0, -1))
    g.poly([dfw.p(0, dz0 - 0.2), dfw.p(dw, dz0 - 0.2), dfw.p(dw, dz_e), dfw.p(dw / 2, dz_r - 0.05), dfw.p(0, dz_e)], C["wall"], (0, -1, 0))
    dfw.battens(g, 0, dw, lambda s: dz_r - 0.05 - abs(s - dw / 2) * dkg, dz0 - 0.2, step=0.42)
    # cheeks (triangles back to the slope)
    for x_, sgn in ((dc - dw / 2, -1), (dc + dw / 2, 1)):
        yb = F + (dz_e - EAVE) / K
        g.poly([(x_, dy, dz0 - 0.2), (x_, dy, dz_e), (x_, yb, dz_e)], C["wall"], (sgn, 0, 0))
    window(g, dfw, dw / 2, dz0 + 0.18, 0.78, 1.05, cols=1, rows=2)
    # dormer roof
    dl, dr_ = dc - dw / 2 - 0.15, dc + dw / 2 + 0.15
    ydf = dy - 0.22
    for xa in (dl, dr_):
        ze = dz_e - 0.0
        yb = F + (ze - EAVE) / K
        g.poly([(xa, ydf, ze), (dc, ydf, dz_r), (dc, dback, dz_r), (xa, yb, ze)], C["roof"], (1 if xa > dc else -1, 0, 1.2))
        g.poly([(xa, ydf, ze - 0.14), (dc, ydf, dz_r - 0.14), (dc, ydf, dz_r + 0.02), (xa, ydf, ze + 0.02)], C["trim"], (0, -1, 0))
    g.box(dc - 0.06, dc + 0.06, ydf, dback, dz_r - 0.02, dz_r + 0.06, C["ridge"])

    # --- bay front: triple windows under awnings, the small side window, the attic window ------------------------
    s_c = bw / 2 - 0.3
    window(g, bay_f, s_c, 0.78, 2.2, 1.68, cols=3, rows=2)
    awning(g, bay_f, s_c, 3.15, 2.75)
    window(g, bay_f, s_c, 3.95, 2.05, 1.75, cols=3, rows=2)
    awning(g, bay_f, s_c, 6.3, 2.6)
    window(g, bay_f, bw - 0.72, 4.35, 0.58, 0.95, cols=1, rows=2)
    window(g, bay_f, bw / 2, 8.85, 0.58, 1.0, cols=1, rows=2)

    # --- porch: steep cedar-trussed gable on two rough cedar posts ----------------------------------------------
    px0, px1 = BAY_X1 + 0.05, HW + 0.08
    pc = (px0 + px1) / 2
    pfront = F - 1.85
    beam0, beam1 = 2.72, 3.22
    p_kg = 1.6
    p_apex = beam1 + (pc - px0) * p_kg
    # deck slab + steps (stone), down to the yard grade
    g.box(px0, px1, pfront, F, GROUND - 0.6, 0.12, C["stone"], top=C["stone2"])
    st_x0, st_x1 = pc - 0.95, pc + 0.75
    n_steps = max(0, int(math.ceil((0.12 - GROUND) / 0.22)) - 1)
    for i in range(n_steps):
        ztop = 0.12 - (i + 1) * (0.12 - GROUND) / (n_steps + 1)
        g.box(st_x0, st_x1, pfront - 0.32 * (i + 1), pfront - 0.32 * i, GROUND - 0.5, ztop, C["stone"], top=C["stone2"])
    # posts (cedar, weathered grey at the foot)
    for x_ in (px0 + 0.18, px1 - 0.18):
        g.box(x_ - 0.14, x_ + 0.14, pfront + 0.02, pfront + 0.3, 0.12, 0.9, C["cedar_g"])
        g.box(x_ - 0.14, x_ + 0.14, pfront + 0.02, pfront + 0.3, 0.9, beam0, C["cedar"])
        g.box(x_ - 0.16, x_ + 0.16, pfront, pfront + 0.32, beam0 - 0.12, beam0, C["cedar_d"])
    # beam (white box) and ceiling
    g.box(px0 - 0.1, px1 + 0.1, pfront - 0.12, F, beam0, beam1, C["trim"])
    g.poly([(px0, pfront, beam0 - 0.005), (px1, pfront, beam0 - 0.005), (px1, F, beam0 - 0.005), (px0, F, beam0 - 0.005)],
           C["soffit"], (0, 0, -1))
    # gable face + timber king post with V braces
    pgw = Wall((px0 - 0.1, pfront - 0.12), (1, 0), (0, -1))
    gw = px1 - px0 + 0.2
    g.poly([pgw.p(0, beam1), pgw.p(gw, beam1), pgw.p(gw / 2, p_apex)], C["batten"], (0, -1, 0))
    mid = gw / 2
    pgw.slab(g, mid - 0.09, mid + 0.09, beam1, p_apex - 0.45, 0.07, C["cedar"])
    for sgn in (-1, 1):
        a = (mid, beam1 + 0.05)
        b = (mid + sgn * 1.25, beam1 + 1.05)
        nx_, nz_ = -(b[1] - a[1]), (b[0] - a[0])
        ln = math.hypot(nx_, nz_)
        wv = 0.08 / ln
        quad = [(a[0] - nx_ * wv, a[1] - nz_ * wv), (b[0] - nx_ * wv, b[1] - nz_ * wv), (b[0] + nx_ * wv, b[1] + nz_ * wv),
                (a[0] + nx_ * wv, a[1] + nz_ * wv)]
        g.poly([pgw.p(s, z, 0.05) for s, z in quad], C["cedar_d"], (0, -1, 0))
    # porch roof (two steep planes back to the house wall) + rake boards
    pyf = pfront - 0.32
    pl, pr = px0 - 0.25, px1 + 0.25
    z_at = lambda x: p_apex - abs(x - pc) * p_kg
    for xa in (pl, pr):
        g.poly([(xa, pyf, z_at(xa)), (pc, pyf, p_apex + 0.02), (pc, F, p_apex + 0.02), (xa, F, z_at(xa))], C["roof"],
               (1 if xa > pc else -1, 0, 0.7))
        g.poly([(xa, pyf, z_at(xa) - 0.18), (pc, pyf, p_apex - 0.16), (pc, pyf, p_apex + 0.04), (xa, pyf, z_at(xa) + 0.03)],
               C["trim"], (0, -1, 0))
        g.poly([(xa, pyf, z_at(xa) - 0.18), (pc, pyf, p_apex - 0.16), (pc, pfront - 0.12, p_apex - 0.16), (xa, pfront - 0.12, z_at(xa) - 0.18)],
               C["soffit"], (0, 0, -1))
    g.box(pc - 0.07, pc + 0.07, pyf, F, p_apex - 0.01, p_apex + 0.08, C["ridge"])

    # door, side window, lanterns, house number, a red porch chair
    ds = 1.35  # door centre, s on front_r
    front_r.slab(g, ds - 0.6, ds + 0.6, 0.12, 2.42, 0.06, C["trim"])
    front_r.rect(g, ds - 0.46, ds + 0.46, 0.12, 2.3, 0.065, C["door"])
    for r_ in range(3):
        for c_ in range(2):
            a0 = ds - 0.36 + c_ * 0.37
            z0 = 1.0 + r_ * 0.42
            front_r.rect(g, a0, a0 + 0.33, z0, z0 + 0.38, 0.07, C["glass_hi"] if r_ == 2 else C["glass"])
    window(g, front_r, 3.0, 1.12, 0.68, 0.88, cols=1, rows=2)
    for s_ in (ds - 0.8, ds + 0.8):
        front_r.slab(g, s_ - 0.11, s_ + 0.11, 1.62, 2.02, 0.16, C["sash"], base=0.06, bottom=True)
        front_r.rect(g, s_ - 0.075, s_ + 0.075, 1.67, 1.97, 0.225, C["lamp"])
    # "14": strokes of black numerals right of the door
    n0, nz = ds + 0.62, 1.52
    front_r.rect(g, n0, n0 + 0.04, nz, nz + 0.22, 0.08, C["sash"])                    # 1
    front_r.rect(g, n0 + 0.12, n0 + 0.155, nz + 0.07, nz + 0.22, 0.08, C["sash"])     # 4: left stroke
    front_r.rect(g, n0 + 0.12, n0 + 0.27, nz + 0.07, nz + 0.105, 0.08, C["sash"])     # 4: bar
    front_r.rect(g, n0 + 0.215, n0 + 0.25, nz, nz + 0.22, 0.08, C["sash"])            # 4: stem
    cx = BAY_X1 + 3.0
    g.box(cx - 0.33, cx + 0.33, F - 0.75, F - 0.12, 0.12, 0.55, C["sash"])
    g.box(cx - 0.3, cx + 0.3, F - 0.72, F - 0.15, 0.45, 0.6, C["cushion"])
    g.box(cx - 0.3, cx + 0.3, F - 0.35, F - 0.15, 0.6, 1.05, C["cushion"])
    g.box(px1 - 0.55, px1 - 0.25, pfront + 0.45, pfront + 0.75, 0.12, 0.42, C["cedar_d"])
    blob(g, px1 - 0.4, pfront + 0.6, 0.42, 0.24, 0.22, C["pink"], C["leaf"])

    # --- sides and back --------------------------------------------------------------------------------------
    # left side (s = R - y): two per floor, one attic window in the gable
    for s_ in (3.2, 9.0):
        window(g, left, s_, 0.9, 0.85, 1.5)
    for s_ in (2.6, 6.2, 9.8):
        window(g, left, s_, 3.95, 0.75, 1.75)
    window(g, left, R - YR + 1.0, 8.0, 0.7, 1.1)
    window(g, left, 1.4, 6.75, 0.7, 1.05)
    # right side (s = y - F)
    for s_ in (3.0, 8.5):
        window(g, right, s_, 0.9, 0.85, 1.5)
    for s_ in (2.2, 7.4, 10.4):
        window(g, right, s_, 3.95, 0.75, 1.75)
    window(g, right, YR - F - 1.0, 8.0, 0.7, 1.1)
    window(g, right, 11.4, 6.75, 0.7, 1.05)
    # rear (s = HW - x): two-car carriage garage, a side door, big windows + a slider to the deck, attic row
    gs0, gs1 = 3.1, 8.0
    rear.slab(g, gs0 - 0.14, gs1 + 0.14, 0.0, 2.42, 0.05, C["trim"])
    rear.rect(g, gs0, gs1, GROUND - 0.1, 2.28, 0.055, C["garage"])
    for i in range(4):
        a0 = gs0 + 0.18 + i * (gs1 - gs0 - 0.36) / 4
        a1 = a0 + (gs1 - gs0 - 0.36) / 4 - 0.12
        rear.rect(g, a0, a1, 1.8, 2.12, 0.06, C["glass"])
        for zz in (0.25, 0.95):
            rear.rect(g, a0, a1, zz, zz + 0.55, 0.06, C["garage_l"])
    for s_ in (gs0 + 0.6, gs1 - 0.6, (gs0 + gs1) / 2 - 0.25, (gs0 + gs1) / 2 + 0.25):
        rear.rect(g, s_ - 0.04, s_ + 0.04, 1.0, 1.25, 0.07, C["sash"])
    rear.slab(g, 1.25, 2.25, 0.0, 2.3, 0.05, C["trim"])
    rear.rect(g, 1.35, 2.15, 0.0, 2.2, 0.055, C["door"])
    window(g, rear, 6.4, 3.95, 2.4, 1.85, cols=3, rows=2)
    rear.slab(g, 1.4, 3.3, 3.25, 5.75, 0.05, C["trim"])
    rear.rect(g, 1.5, 3.2, 3.3, 5.65, 0.055, C["sash"])
    rear.rect(g, 1.6, 2.32, 3.38, 5.55, 0.06, C["glass"])
    rear.rect(g, 2.38, 3.1, 3.38, 5.55, 0.06, C["glass_hi"])
    for s_ in (1.6, 4.6, 7.9):
        window(g, rear, s_, 6.85, 0.7, 1.05)
    # second-floor cedar deck on the right rear corner, posts to the ground, black balusters, flower boxes
    dx0, dx1, dy0, dy1 = BAY_X1 - 1.4, HW + 0.05, R, R + 2.5
    g.box(dx0, dx1, dy0, dy1, 2.98, 3.22, C["cedar"])
    for (x_, y_) in ((dx0 + 0.1, dy1 - 0.1), (dx1 - 0.12, dy1 - 0.1)):
        g.box(x_ - 0.1, x_ + 0.1, y_ - 0.1, y_ + 0.1, GROUND - 0.3, 3.0, C["cedar"])
    for (x0_, x1_, y0_, y1_) in ((dx0, dx1, dy1 - 0.08, dy1), (dx0, dx0 + 0.08, dy0, dy1), (dx1 - 0.08, dx1, dy0, dy1)):
        g.box(x0_, x1_, y0_, y1_, 4.12, 4.22, C["cedar_d"])
    for x_ in [dx0 + 0.05 + i * 0.13 for i in range(int((dx1 - dx0) / 0.13))]:
        g.poly([(x_, dy1 - 0.03, 3.22), (x_ + 0.025, dy1 - 0.03, 3.22), (x_ + 0.025, dy1 - 0.03, 4.12), (x_, dy1 - 0.03, 4.12)], C["fence"], (0, 1, 0))
        g.poly([(x_, dy1 - 0.05, 3.22), (x_ + 0.025, dy1 - 0.05, 3.22), (x_ + 0.025, dy1 - 0.05, 4.12), (x_, dy1 - 0.05, 4.12)], C["fence"], (0, -1, 0))
    for y_ in [dy0 + 0.1 + i * 0.13 for i in range(int((dy1 - dy0) / 0.13))]:
        for x_, sgn in ((dx0 + 0.04, -1), (dx1 - 0.04, 1)):
            g.poly([(x_, y_, 3.22), (x_, y_ + 0.025, 3.22), (x_, y_ + 0.025, 4.12), (x_, y_, 4.12)], C["fence"], (sgn, 0, 0))
            g.poly([(x_, y_, 3.22), (x_, y_ + 0.025, 3.22), (x_, y_ + 0.025, 4.12), (x_, y_, 4.12)], C["fence"], (-sgn, 0, 0))
    for (x_, y_) in ((dx0 + 0.6, dy1 + 0.05), (dx1 - 0.6, dy1 + 0.05)):
        g.box(x_ - 0.35, x_ + 0.35, y_ - 0.02, y_ + 0.16, 3.95, 4.15, C["cedar_d"])
        blob(g, x_, y_ + 0.07, 4.25, 0.42, 0.2, C["pink"], C["leaf"])
    # deck underside beam + soffit color
    g.box(dx0, dx1, dy1 - 0.25, dy1 - 0.05, 2.75, 2.98, C["cedar_d"])

    # --- yard: beds of loropetalum (purple) and gold privet, stepping stones, black picket fence ---------------
    bed_y0, bed_y1 = FB - 1.25, FB - 0.05
    g.poly([(-HW + 0.2, bed_y0, GROUND + 0.03), (BAY_X1 + 0.1, bed_y0, GROUND + 0.03), (BAY_X1 + 0.1, bed_y1, GROUND + 0.03),
            (-HW + 0.2, bed_y1, GROUND + 0.03)], C["mulch"], up)
    for i, x_ in enumerate([-HW + 0.6 + i * 0.95 for i in range(6)]):
        blob(g, x_ + 0.2, FB - 0.45, GROUND, 0.8, 0.7 + 0.1 * (i % 2), C["loro"] if i % 2 else C["loro2"], None)
        blob(g, x_ - 0.15, FB - 1.0, GROUND, 0.7, 0.55, C["privet"] if i % 2 == 0 else C["privet2"], None)
    rb0 = pfront - 1.2
    g.poly([(px0 + 1.5, rb0, GROUND + 0.03), (HW + 0.2, rb0, GROUND + 0.03), (HW + 0.2, pfront, GROUND + 0.03),
            (px0 + 1.5, pfront, GROUND + 0.03)], C["mulch"], up)
    for i, x_ in enumerate((px1 - 1.3, px1 - 0.55)):
        blob(g, x_, pfront - 0.35, GROUND, 0.8, 0.75, C["loro"], None)
        blob(g, x_ - 0.2, pfront - 0.95, GROUND, 0.7, 0.5, C["privet"], None)
    blob(g, px0 + 0.45, pfront - 0.4, GROUND, 0.6, 0.65, C["leaf"], None)

    # fence + stones (fence line follows the sidewalk's back edge, which closes in toward the right)
    fz = GROUND - 0.25
    fence_pts = fence_line()
    gate_x = pc - 0.1
    stones = [(pc - 0.1, pfront - 0.32 * n_steps - 0.55), (pc + 0.1, pfront - 0.32 * n_steps - 1.25),
              (gate_x - 0.15, pfront - 0.32 * n_steps - 1.95), (gate_x + 0.05, pfront - 0.32 * n_steps - 2.6)]
    for (sx, sy) in stones:
        if sy > fence_y(sx) + 0.4:
            hexagon(g, sx, sy, GROUND + 0.04, 0.3, C["concrete"])
    for (a, b) in zip(fence_pts, fence_pts[1:]):
        fence_run(g, a, b, fz, gate=(gate_x - 0.5, gate_x + 0.5))


# fence: the front run sits 0.95 m inside the sidewalk centreline, measured from world.json (6.9 -> 5.95 m in front of the
# City footprint over its width); side runs come back to the house corners.
def fence_y(x):
    u = x + (HW - M)              # metres along the City front edge from its left corner
    d = 6.9 - 0.098 * u           # sidewalk centreline distance in front of the City footprint
    return -(fd_half := (R - M)) - (d - 0.95)


def fence_line():
    xl_, xr_ = -HW - 1.4, HW + 1.3
    return [(xl_, FB + 0.2), (xl_, fence_y(xl_)), (xr_, fence_y(xr_)), (xr_, F + 0.6)]


def fence_run(g, a, b, z0, gate=None):
    dx, dy = b[0] - a[0], b[1] - a[1]
    ln = math.hypot(dx, dy)
    ux, uy = dx / ln, dy / ln
    nx, ny = uy, -ux
    h = 1.25
    zg = z0
    def seg(t0, t1):
        p0 = (a[0] + ux * t0, a[1] + uy * t0)
        p1 = (a[0] + ux * t1, a[1] + uy * t1)
        for zr in (zg + 0.38, zg + h - 0.08):  # rails
            for sgn in (-1, 1):
                o = 0.02 * sgn
                g.poly([(p0[0] + nx * o, p0[1] + ny * o, zr), (p1[0] + nx * o, p1[1] + ny * o, zr),
                        (p1[0] + nx * o, p1[1] + ny * o, zr + 0.04), (p0[0] + nx * o, p0[1] + ny * o, zr + 0.04)],
                       C["fence"], (nx * sgn, ny * sgn, 0))
        n = max(1, int((t1 - t0) / 0.13))
        for i in range(n + 1):
            t = t0 + (t1 - t0) * i / n
            q = (a[0] + ux * t, a[1] + uy * t)
            post = i % 14 == 0 or i == n
            w_ = 0.04 if post else 0.014
            top = zg + h + (0.05 if post else 0.0)
            for sgn in (-1, 1):
                o = (0.03 if post else 0.012) * sgn
                g.poly([(q[0] - ux * w_ + nx * o, q[1] - uy * w_ + ny * o, zg), (q[0] + ux * w_ + nx * o, q[1] + uy * w_ + ny * o, zg),
                        (q[0] + ux * w_ + nx * o, q[1] + uy * w_ + ny * o, top), (q[0] - ux * w_ + nx * o, q[1] - uy * w_ + ny * o, top)],
                       C["fence"], (nx * sgn, ny * sgn, 0))
            if post:
                for sgn in (-1, 1):
                    o = 0.04 * sgn
                    g.poly([(q[0] + ux * o - nx * 0.03, q[1] + uy * o - ny * 0.03, zg), (q[0] + ux * o + nx * 0.03, q[1] + uy * o + ny * 0.03, zg),
                            (q[0] + ux * o + nx * 0.03, q[1] + uy * o + ny * 0.03, top), (q[0] + ux * o - nx * 0.03, q[1] + uy * o - ny * 0.03, top)],
                           C["fence"], (ux * sgn, uy * sgn, 0))
        FENCE_COLS.append((p0, p1, zg, zg + h))
    if gate and abs(uy) < 0.5:   # the front run: leave the gate open (walkable)
        ta = (gate[0] - a[0]) / ux
        tb = (gate[1] - a[0]) / ux
        ta, tb = sorted((ta, tb))
        if 0 < ta < tb < ln:
            seg(0, ta)
            seg(tb, ln)
            return
    seg(0, ln)


FENCE_COLS = []


def blob(g, x, y, z, w, h, col, col2):
    """A low-poly shrub / planting: a squashed octagonal dome (8 + 8 + 1 faces)."""
    r1, r2 = w / 2, w / 2 * 0.62
    ring1 = [(x + r1 * math.cos(a), y + r1 * math.sin(a), z + h * 0.45) for a in [i * math.pi / 4 + 0.2 for i in range(8)]]
    ring2 = [(x + r2 * math.cos(a), y + r2 * math.sin(a), z + h) for a in [i * math.pi / 4 + 0.6 for i in range(8)]]
    base = [(x + r2 * math.cos(a), y + r2 * math.sin(a), z - 0.25) for a in [i * math.pi / 4 + 0.2 for i in range(8)]]
    for i in range(8):
        j = (i + 1) % 8
        o = (math.cos(i * math.pi / 4 + math.pi / 8), math.sin(i * math.pi / 4 + math.pi / 8), 0.0)
        g.poly([base[i], base[j], ring1[j], ring1[i]], col2 or tuple(c * 0.82 for c in col[:3]) + (1.0,), o)
        g.poly([ring1[i], ring1[j], ring2[j], ring2[i]], col, (o[0], o[1], 0.8))
    top = tuple(min(1.0, c * 1.18) for c in col[:3]) + (1.0,)   # sunlit crown
    g.poly(ring2, top, (0, 0, 1))


def hexagon(g, x, y, z, r, col):
    g.poly([(x + r * math.cos(a), y + r * 0.8 * math.sin(a), z) for a in [i * math.pi / 3 + 0.3 for i in range(6)]], col, (0, 0, 1))


def build_cols():
    """Convex collider boxes (local coords): the bay and porch stand in front of the City massing's own box collider."""
    px0, px1 = BAY_X1 + 0.05, HW + 0.08
    pfront = F - 1.85
    cols = {
        "bay": (-HW, BAY_X1, FB, F + 0.2, -2.0, EAVE),
        "porch_deck": (px0, px1, pfront, F + 0.1, GROUND - 1.0, 0.12),
        "porch_post_l": (px0 + 0.04, px0 + 0.32, pfront + 0.02, pfront + 0.3, 0.1, 2.75),
        "porch_post_r": (px1 - 0.32, px1 - 0.04, pfront + 0.02, pfront + 0.3, 0.1, 2.75),
        "porch_roof": (px0 - 0.25, px1 + 0.25, pfront - 0.32, F, 2.72, 4.5),
        "rear_deck": (BAY_X1 - 1.4, HW + 0.05, R, R + 2.5, 2.98, 4.22),
    }
    pc = (px0 + px1) / 2
    n_steps = max(0, int(math.ceil((0.12 - GROUND) / 0.22)) - 1)
    for i in range(n_steps):
        ztop = 0.12 - (i + 1) * (0.12 - GROUND) / (n_steps + 1)
        cols[f"porch_step{i}"] = (pc - 0.95, pc + 0.75, pfront - 0.32 * (i + 1), pfront - 0.32 * i, GROUND - 1.0, ztop)
    for i, (p0, p1, z0, z1) in enumerate(FENCE_COLS):
        cols[f"fence{i}"] = ("seg", p0, p1, z0 - 0.3, z1)
    return cols


def build_lod1(g):
    """~150-tri silhouette: walls, roofs, porch gable (for a landmark-style LOD; the hero path uses the City LOD1)."""
    zb = -1.6
    g.box(-HW, HW, F, R, zb, EAVE, C["wall"], skip=("+z", "-z", "+x", "-x"))
    g.poly([(-HW, FB, zb), (-HW, R, zb), (-HW, R, REAR_EAVE), (-HW, YR, RIDGE), (-HW, F, EAVE), (-HW, FB, EAVE)], C["wall"], (-1, 0, 0))
    g.poly([(HW, F, zb), (HW, R, zb), (HW, R, REAR_EAVE), (HW, YR, RIDGE), (HW, F, EAVE)], C["wall"], (1, 0, 0))
    g.poly([(-HW, R, EAVE), (HW, R, EAVE), (HW, R, REAR_EAVE), (-HW, R, REAR_EAVE)], C["wall"], (0, 1, 0))
    bw = BAY_X1 + HW
    g.poly([(-HW, FB, zb), (BAY_X1, FB, zb), (BAY_X1, FB, EAVE), (BAY_C, FB, RIDGE), (-HW, FB, EAVE)], C["wall"], (0, -1, 0))
    g.poly([(BAY_X1, FB, zb), (BAY_X1, F, zb), (BAY_X1, F, EAVE), (BAY_X1, FB, EAVE)], C["wall"], (1, 0, 0))
    xl, xr = -HW - OR, HW + OR
    yv = F - OR * KG / K
    g.poly([(xl, yv, plane_z("front", 0, yv)), (BAY_C, YR, RIDGE), (xl, YR, RIDGE)], C["roof"], (0, 0, 1))
    xe = BAY_X1 + OV * K / KG
    g.poly([(xe, F - OV, plane_z("front", 0, F - OV)), (xr, F - OV, plane_z("front", 0, F - OV)), (xr, YR, RIDGE), (BAY_C, YR, RIDGE)], C["roof"], (0, 0, 1))
    g.poly([(xl, YR, RIDGE), (xr, YR, RIDGE), (xr, R + OV, plane_z("rear", 0, R + OV)), (xl, R + OV, plane_z("rear", 0, R + OV))], C["roof"], (0, 0, 1))
    yf = FB - OV
    gl, gr = -HW - OR, BAY_X1 + OR
    g.poly([(gl, yf, plane_z("gable", gl, 0)), (BAY_C, yf, RIDGE), (BAY_C, YR, RIDGE), (gl, yv, plane_z("gable", gl, 0))], C["roof"], (-1, 0, 0.6))
    g.poly([(BAY_C, yf, RIDGE), (gr, yf, plane_z("gable", gr, 0)), (gr, yv, plane_z("gable", gr, 0)), (BAY_C, YR, RIDGE)], C["roof"], (1, 0, 0.6))
    # window bands as dark quads
    for z0, z1 in ((0.8, 2.45), (3.95, 5.7)):
        g.poly([(-HW + 1.1, FB - 0.02, z0), (-HW + 3.4, FB - 0.02, z0), (-HW + 3.4, FB - 0.02, z1), (-HW + 1.1, FB - 0.02, z1)], C["glass"], (0, -1, 0))
        g.poly([(-HW + 0.95, FB - 0.4, z1 + 0.35), (-HW + 3.55, FB - 0.4, z1 + 0.35), (-HW + 3.55, FB - 0.02, z1 + 0.65), (-HW + 0.95, FB - 0.02, z1 + 0.65)], C["metal"], (0, -1, 1))
    px0, px1 = BAY_X1 + 0.05, HW + 0.08
    pc = (px0 + px1) / 2
    pf = F - 1.85
    p_apex = 3.22 + (pc - px0) * 1.6
    g.box(px0, px1, pf, F, 2.72, 3.22, C["trim"], skip=("+y",))
    g.poly([(px0, pf, 3.22), (px1, pf, 3.22), (pc, pf, p_apex)], C["batten"], (0, -1, 0))
    for xa in (px0 - 0.2, px1 + 0.2):
        g.poly([(xa, pf - 0.3, p_apex - abs(xa - pc) * 1.6), (pc, pf - 0.3, p_apex), (pc, F, p_apex), (xa, F, p_apex - abs(xa - pc) * 1.6)], C["roof"], (1 if xa > pc else -1, 0, 0.7))
    for x_ in (px0 + 0.18, px1 - 0.18):
        g.box(x_ - 0.14, x_ + 0.14, pf, pf + 0.28, 0.0, 2.72, C["cedar"], skip=("+z", "-z"))
    g.poly([(BAY_X1 + 0.9, F - 0.02, 0.1), (BAY_X1 + 1.8, F - 0.02, 0.1), (BAY_X1 + 1.8, F - 0.02, 2.3), (BAY_X1 + 0.9, F - 0.02, 2.3)], C["door"], (0, -1, 0))


# ---------------------------------------------------------------------------------------------------------------
def make_object(name, g, mat):
    me = bpy.data.meshes.new(name)
    verts = [to_blender(v) for v in g.verts]
    me.from_pydata(verts, [], g.faces)
    me.update()
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for poly, col in zip(me.polygons, g.cols):
        for li in poly.loop_indices:
            attr.data[li].color = col
    me.color_attributes.active_color = attr
    for p in me.polygons:
        p.use_smooth = False
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def make_col_object(name, spec):
    me = bpy.data.meshes.new(name)
    if spec[0] == "seg":
        _, p0, p1, z0, z1 = spec
        dx, dy = p1[0] - p0[0], p1[1] - p0[1]
        ln = math.hypot(dx, dy)
        nx, ny = dy / ln * 0.06, -dx / ln * 0.06
        base = [(p0[0] - nx, p0[1] - ny), (p1[0] - nx, p1[1] - ny), (p1[0] + nx, p1[1] + ny), (p0[0] + nx, p0[1] + ny)]
        v = [(x, y, z0) for x, y in base] + [(x, y, z1) for x, y in base]
    else:
        x0, x1, y0, y1, z0, z1 = spec
        v = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    me.from_pydata([to_blender(p) for p in v], [], faces)
    me.update()
    ob = bpy.data.objects.new(name + "-convcolonly", me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def vertex_colour_material(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    ca = nt.nodes.new("ShaderNodeVertexColor")
    ca.layer_name = "Col"
    nt.links.new(ca.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    return mat


def export(path, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    kw = dict(filepath=str(path), export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
              export_materials="EXPORT", export_normals=True, export_texcoords=False, export_cameras=False,
              export_lights=False, export_animations=False)
    try:
        bpy.ops.export_scene.gltf(**kw, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    except TypeError:
        bpy.ops.export_scene.gltf(**kw, export_colors=True)
    return path.stat().st_size


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    OUT.mkdir(parents=True, exist_ok=True)
    mat = vertex_colour_material("perry_ave_14_vertex_colour")
    g0 = Geo()
    build_lod0(g0)
    ob0 = make_object("perry_ave_14", g0, mat)
    cols = [make_col_object("perry_ave_14_" + k, v) for k, v in build_cols().items()]
    size0 = export(OUT / "perry_ave_14.glb", [ob0] + cols)
    g1 = Geo()
    build_lod1(g1)
    ob1 = make_object("perry_ave_14_lod1", g1, mat)
    size1 = export(OUT / "perry_ave_14_lod1.glb", [ob1])
    stats = {"lod0_tris": g0.tris(), "lod1_tris": g1.tris(), "colliders": len(cols), "lod0_bytes": size0, "lod1_bytes": size1,
             "ground": GROUND, "front_w": round(fw, 2), "depth": round(fd, 2), "out": str(OUT)}
    print("PERRY14", json.dumps(stats))
    if OUT.resolve() == (ROOT / "game/assets/v3/heroes").resolve():
        register(g0.tris(), size0)


def register(tris, size):
    """Upsert the skin into game/data/v3_hero_facades.json (assets-src/downtown/v3_hero_facades.py keeps entries
    that carry a "builder" of their own when it regenerates the file)."""
    path = ROOT / "game/data/v3_hero_facades.json"
    man = json.loads(path.read_text())
    entry = {"id": "perry_ave_14", "massing_slug": SLUG, "model": "res://assets/v3/heroes/perry_ave_14.glb",
             "style": "farmhouse", "reference": "Bennett's listing screenshots ~/Downloads/14-perry-ave (reference only)",
             "anchor_xz": [-1031.8, 215.8], "position": P, "height_m": RIDGE, "area_m2": B["footprint_area_m2"],
             "anchor_in_footprint": True, "anchor_to_centroid_m": round(math.dist([-1031.8, 215.8], [P[0], P[2]]), 2),
             "triangles": tris, "bytes": size, "lod1": "res://assets/v3/heroes/perry_ave_14_lod1.glb",
             "builder": "assets-src/build_perry_ave_14.py", "address": "14 Perry Avenue",
             "note": "front gable bay and porch stand in front of the City footprint with their own -convcolonly boxes"}
    man["entries"] = [e for e in man["entries"] if e.get("id") != entry["id"]] + [entry]
    path.write_text(json.dumps(man, indent=2) + "\n")
    print("registered", path)


main()
