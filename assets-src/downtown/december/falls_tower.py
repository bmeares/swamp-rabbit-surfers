#!/usr/bin/env python3
"""Falls Tower, Camperdown, behind the falls and the Liberty Bridge (City slug dt_p0051_m0087).

Plan coordinates: u runs along the front from Main Street (0) to the east side (50.8), v from the plaza (0) to the
falls (50.3), y is metres above the model origin. The origin is the City block's own (51.057, 2.922, -87.309), so
world = origin + the model's coordinates. The three plans and heights are the City block's (lidar), within 0.3 m.
The grid of every front is read from photographs, for looking only: refs-falls V04 V09 V12 W01 W02 W03 W05 D11 and
the drone stills 073d9a5170 953aedd291 c19e98972c cd14cc346b. No photograph shows the plaza side: it repeats the front.
"""
import math
import random
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import glb
from historic import (Face, PAINT, BRICK, STONE, WINDOW, SHOP, LAMP, NEON, METAL, FRET, BOOKS, BRONZE, BLACK, COPPER,
                      GILT, SILL, CREAM, GLAZE, shade, lantern)

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "build/round-2026-12-21/models/falls_tower"
A, U, V = np.array((-14.37, -32.26)), np.array((.9297, .3685)), np.array((-.3685, .9297))

# levels
FOOT, BASE, MID, TOP = -3.0, 26.11, 51.43, 73.76     # street skirt, roof of the brick base, terrace, main roof
CAP = 26.42                 # top of the pale ledge on the brick base
BAND = (49.12, 52.50)       # white band with the name: also the parapet of the ninth-floor terrace
FRIEZE, CORNICE = 71.45, 74.80
CROWN = 75.60               # the grey centre bay stands just above the white cornice
PLAZA = 10.6                # the terrace of Camperdown, behind and beside the tower
# colours: quiet and warm, never a pure grey or black
IVORY, PORCELAIN, LINEN = "fefaf2", "fffef9", "e6d9c4"
LAVENDER, LILAC, DUSK = "c3c0d2", "a9a5bd", "75718c"
BRICKS, BRICK_DARK, STONES = "cb8773", "a4655a", "ecdcc0"
STEEL, STEEL2, TUBE = "463a45", "66514f", "6e5552"
ROOF, PAVER = "dfcda6", "d3c4a8"
LEAF, LEAF2, PINE = "6f9a4a", "8fb257", "3f6b4c"


def plan(u, v):
    return tuple(A + u*U + v*V)


class Mesh:
    def __init__(self):
        self.pos, self.nrm, self.col, self.uv, self.uv2, self.idx = [], [], [], [], [], []
        self.glass = {}         # every pane by wall: the far model takes its colours and lights from them

    def __len__(self):
        return len(self.idx)//3

    def pack(self, name):
        return dict(name=name, pos=np.array(self.pos, np.float32), nrm=np.array(self.nrm, np.float32),
                    col=np.array(self.col, np.float32), uv=np.array(self.uv, np.float32),
                    uv2=np.array(self.uv2, np.float32), idx=np.array(self.idx, np.uint32))


def mix(a, b, t):
    t = min(1, max(0, t))
    return "".join("%02x" % round(int(a[i:i+2], 16)*(1-t) + int(b[i:i+2], 16)*t) for i in (0, 2, 4))


class Wall(Face):
    """A wall seen from outside, from plan point `left` to `right`; bays are given in plan metres (u or v)."""

    def __init__(self, mesh, left, right):
        super().__init__(mesh, plan(*right), plan(*left), (0, 0, 0))
        self.axis = 0 if abs(right[0]-left[0]) > abs(right[1]-left[1]) else 1
        self.l, self.r = left[self.axis], right[self.axis]

    def at(self, s):
        return (s - self.l) / (self.r - self.l) * self.width

    def span(self, s, t):
        a, b = self.at(s), self.at(t)
        return (a, b) if a < b else (b, a)

    def fade(self, a, b, y, h, z, low, high, kind=PAINT, room=0., uv=(0, 0, 1, 1)):
        """A pane whose colour runs from `low` at the bottom to `high` at the top. uv = left, top, right, bottom."""
        start = len(self.mesh.pos)
        self.pane(a, b, y, h, z, low, kind, room)
        m = self.mesh
        if len(m.pos) == start:
            return
        m.col[start+2] = m.col[start+3] = shade(high, 1.)
        m.uv[start:start+4] = [(uv[0], uv[3]), (uv[2], uv[3]), (uv[2], uv[1]), (uv[0], uv[1])]

    def bar(self, a, b, y, h, back, front, colour, kind=PAINT, top=True, bottom=True):
        """A horizontal box between two piers: no ends."""
        self.pane(a, b, y, h, front, colour, kind)
        if top:
            self.poly(((a, h, front), (b, h, front), (b, h, back), (a, h, back)), colour, light=1.05)
        if bottom:
            self.poly(((a, y, back), (b, y, back), (b, y, front), (a, y, front)), colour, light=.7)

    def pier(self, a, b, y, h, back, front, colour, kind=PAINT, soft=.0, left=True, right=True, top=False):
        """A vertical box. `soft` cuts its front corners at 45 degrees. A side that another wall closes is left out."""
        c = soft
        self.pane(a+c, b-c, y, h, front, colour, kind)
        if c:
            self.poly(((a, y, front-c), (a+c, y, front), (a+c, h, front), (a, h, front-c)), colour, light=.95)
            self.poly(((b-c, y, front), (b, y, front-c), (b, h, front-c), (b-c, h, front)), colour, light=.95)
        if left:
            self.poly(((a, y, back), (a, y, front-c), (a, h, front-c), (a, h, back)), colour, light=.86)
        if right:
            self.poly(((b, y, front-c), (b, y, back), (b, h, back), (b, h, front-c)), colour, light=.86)
        if top:
            self.poly(((a, h, front), (b, h, front), (b, h, back), (a, h, back)), colour, light=1.05)

    def slab(self, a, b, y, h, back, front, colour, kind=PAINT):
        """A closed box that stands free of the wall: canopy, deck, table."""
        self.box(a, b, y, h, back, front, colour, kind, reverse=True)

    def flame(self, x, y, width, height, z, colour):
        """An uplight at the foot of a pier: wide at the lamp, thin at the top. The colour of the pier by day."""
        steps = ((1., 0.), (.56, .17), (.26, .46), (0., 1.))
        for (a, y0), (b, y1) in zip(steps, steps[1:]):
            pts = [(x-a*width/2, y+y0*height, z), (x+a*width/2, y+y0*height, z), (x+b*width/2, y+y1*height, z), (x-b*width/2, y+y1*height, z)]
            self.poly(pts if b else pts[:3], colour, NEON)

    def tube(self, points, radius, colour, sides=5, kind=METAL):
        for p, q in zip(points, points[1:]):
            self.billet(p, q, radius, colour, sides, kind)


def raw(mesh, verts, colour, kind=PAINT, light=1., room=0., mapping=None):
    p, q, r = (np.array(v, float) for v in verts[:3])
    n = np.cross(q-p, r-p)
    if np.linalg.norm(n) < 1e-7 and len(verts) == 4:
        n = np.cross(r-p, np.array(verts[3])-p)
    length = np.linalg.norm(n)
    if length < 1e-7:
        return
    start = len(mesh.pos)
    mesh.pos.extend(tuple(map(float, v)) for v in verts)
    mesh.nrm.extend([tuple(map(float, n/length))]*len(verts))
    mesh.col.extend([shade(colour, light)]*len(verts))
    mesh.uv.extend(mapping or ((0, 1), (1, 1), (1, 0), (0, 0))[:len(verts)])
    mesh.uv2.extend([(kind/16., room)]*len(verts))
    mesh.idx.extend([start, start+1, start+2])
    if len(verts) == 4:
        mesh.idx.extend([start, start+2, start+3])


def ring(mesh, corners, profile, colour, kind=PAINT, skip=()):
    """A mitred moulding round a closed plan. corners: (u, v) so that every edge runs from the left end of a wall to
    its right end, seen from outside. profile: (y, out) from the lowest line round the front to the roof."""
    n = len(corners)
    pts = [np.array(plan(*c)) for c in corners]
    dirs = [(pts[(i+1) % n]-pts[i])/np.linalg.norm(pts[(i+1) % n]-pts[i]) for i in range(n)]
    outs = [np.array((-d[1], d[0])) for d in dirs]

    def offset(i, o):
        p, q = outs[i-1], outs[i]
        return pts[i] + (p+q)*(o/(1+float(p@q)))
    for i in range(n):
        if i in skip:
            continue
        j = (i+1) % n
        for (y, z), (h, o) in zip(profile, profile[1:]):
            a, b, c, d = offset(i, z), offset(j, z), offset(j, o), offset(i, o)
            flat = abs(h-y) < 1e-6
            light = (1.05 if o < z else .68) if flat else (1. if o <= z else .86)
            raw(mesh, ((a[0], y, a[1]), (b[0], y, b[1]), (c[0], h, c[1]), (d[0], h, d[1])), colour, kind, light)


def slab(mesh, corners, y, colour, light=1.05):
    """A flat roof over a convex plan, facing up."""
    v = [(x, y, z) for x, z in (plan(*c) for c in corners)]
    for i in range(1, len(v)-1):
        up = np.cross(np.subtract(v[i], v[0]), np.subtract(v[i+1], v[0]))[1] > 0
        raw(mesh, (v[0], v[i], v[i+1]) if up else (v[0], v[i+1], v[i]), colour, light=light)


def block(mesh, u0, u1, v0, v1, y, h, colour, kind=PAINT, top=None):
    """A free-standing box square to the tower: rooftop units, the penthouse."""
    c = [(u0, v1), (u1, v1), (u1, v0), (u0, v0)]
    for i in range(4):
        (a, b), (p, q) = plan(*c[i]), plan(*c[(i+1) % 4])
        raw(mesh, ((a, y, b), (p, y, q), (p, h, q), (a, h, b)), colour, kind, (1., .93, .97, .9)[i])
    slab(mesh, c, h, top or colour)


def bush(mesh, x, y, z, r, colour, n=6, squash=.9, turn=0., whole=False, kind=PAINT):
    """A round clipped shrub, shaded smoothly: a dome (3n triangles), or a whole ball (5n)."""
    rings = ([(.72, -.72)] if whole else []) + [(1., -.08), (.70, .64), (0., .92)]
    base = len(mesh.pos)
    tint = lambda up: shade(colour, .80+.17*(up+.72))
    for k, (rad, up) in enumerate(rings):
        for i in range(n if rad else 1):
            t = math.tau*(i+turn+.5*(k % 2))/n
            d = (math.cos(t)*rad, up, -math.sin(t)*rad)
            size = math.sqrt(sum(c*c for c in d))
            mesh.pos.append((float(x+d[0]*r), float(y+up*r*squash), float(z+d[2]*r)))
            mesh.nrm.append(tuple(float(c/size) for c in d))
            mesh.col.append(tint(up))
            mesh.uv.append((i/n, 1-k/len(rings)))
            mesh.uv2.append((kind/16., 0.))
    for k in range(len(rings)-1):
        for i in range(n):
            j = (i+1) % n
            lo, lo2 = base+k*n+i, base+k*n+j
            if k == len(rings)-2:
                mesh.idx.extend((lo, lo2, base+(k+1)*n))
                continue
            hi, hi2 = lo+n, lo2+n
            mesh.idx.extend((lo, lo2, hi, lo2, hi2, hi) if (k % 2) == 0 else (lo, lo2, hi2, lo, hi2, hi))


# ------------------------------------------------------------------------------------------------ glass
def glaze(target, seed):
    """The vertex colour that makes the paint's glass (court_square.gdshader, finish 4) come out as `target` by day,
    seen from the park with some sky in it. Lit rooms and dark ones then match until the lights go on."""
    out = ""
    for i, sky in zip((0, 2, 4), (.085, .145, .215)):
        c = int(target[i:i+2], 16)/255.
        c = c/12.92 if c <= .04045 else ((c+.055)/1.055)**2.4
        c = (c/(.63+.54*seed) - .27*sky)/(.73*.44)
        out += "%02x" % round(255*math.sqrt(min(1., max(0., c))))
    return out


def sheen(x, y):
    """Where the sky lies on the glass: a few broad diagonal strokes over the whole front, as a painter puts them."""
    t = (x*.8 + y*.62)/47.
    t -= math.floor(t)
    return sum(k*max(0., 1.-abs(t-c)/w) for k, c, w in ((.9, .30, .11), (.55, .47, .05), (.6, .86, .10)))


class Glass:
    """All the panes of one wall. Every pane has its own seed: a lit room at night, or a dark one."""

    def __init__(self, wall, name):
        self.w = wall
        self.made = wall.mesh.glass.setdefault(name, [])
        self.r = random.Random("falls tower " + name)

    def pane(self, a, b, y, h, z, colour, lit, lines="left", top=.317, bottom=.977):
        self.made.append((a, b, y, h, colour, lit))
        seed = self.r.uniform(.12, .56) if lit else self.r.uniform(.82, .97)
        tones = []
        for yy in (y, h):
            up = min(1, max(0, (yy-18)/56.))
            tones.append(glaze(mix(mix(colour, "5b97b6", .04+.40*up), "6696b1", .75*sheen((a+b)/2, yy)), seed))
        # The paint draws a mullion at .5, one across at .48 and the sill at the bottom edge.
        u = {"left": (.5, .745), "two": (.036, .93), "fin": (.21, .79), "pair": (.20, .80), "none": (.53, .78)}[lines]
        self.w.fade(a, b, y, h, z, tones[0], tones[1], WINDOW, seed, (u[0], top, u[1], bottom))

    def row(self, a, b, n, y, h, z, colour, lit, single=False, fins=False, **more):
        """n panes side by side, drawn two by two. lit: chance of a light in each."""
        lines = "left" if single else "fin" if fins else "two"
        if not single:
            odd = n % 2
            n = n//2 + odd
            if odd:         # an odd pane first, then the pairs
                w = (b-a)/(2*n-1)
                self.pane(a, a+w, y, h, z, colour() if callable(colour) else colour, self.r.random() < lit, "left", **more)
                a, n = a+w, n-1
        for i in range(n):
            tint = colour() if callable(colour) else colour
            self.pane(a+(b-a)*i/n, a+(b-a)*(i+1)/n, y, h, z, tint, self.r.random() < lit, lines, **more)


def mean(panes, a, b, y, h):
    """The mean colour of the near panes in this part of a wall, and whether most of it is lit."""
    rgb, area, light = np.zeros(3), 1e-9, 0.
    for p, q, lo, hi, colour, lit in panes:
        part = max(0., min(b, q)-max(a, p)) * max(0., min(h, hi)-max(y, lo))
        rgb += part*np.array([int(colour[i:i+2], 16) for i in (0, 2, 4)])
        area += part
        light += part*bool(lit)
    return "".join("%02x" % round(c) for c in rgb/area), light > .5*area


# ------------------------------------------------------------------------------------------------ plans and grids
RING_BASE = [(0, 0), (50.8, 0), (50.8, 48.40), (0, 50.30)]
RING_MID = [(3.05, 0), (50.8, 0), (50.8, 48.40), (3.05, 50.19)]
RING_TOP = [(5.59, 7.89), (50.8, 7.89), (50.8, 39.20), (5.59, 40.94)]
C0, C1 = 23.21, 33.24                 # the grey centre strip, along the front and the plaza side
D0, D1 = 19.40, 29.40                 # and along Main Street and the east side

FRONT_MID = [("glass", 3.40, 5.40, 2), ("white", 5.40, 6.95), ("glass", 6.95, 14.35, 6), ("thin", 14.35, 15.35),
             ("glass", 15.35, C0, 6), ("grey", C0, 25.15), ("glass", 25.15, 31.30, 5), ("grey", 31.30, C1),
             ("glass", C1, 40.72, 6), ("thin", 40.72, 41.72), ("glass", 41.72, 49.25, 6), ("corner", 49.25, 50.80)]
SIDE_MID = [("corner", 0, 1.55), ("glass", 1.55, 9.55, 6), ("thin", 9.55, 10.55), ("glass", 10.55, D0, 7), ("grey", D0, 21.34),
            ("glass", 21.34, 27.46, 5), ("grey", 27.46, D1), ("glass", D1, 38.10, 7), ("thin", 38.10, 39.10)]
WEST_MID = SIDE_MID + [("glass", 39.10, 44.60, 4), ("white", 44.60, 46.15), ("glass", 46.15, 49.85, 3)]
EAST_MID = SIDE_MID + [("glass", 39.10, 46.85, 6), ("corner", 46.85, 48.40)]
FLOORS, SPANDREL = 7, .78

FRONT_TOP = [("corner", 5.59, 7.20), ("bay", 7.20, 14.42, 6), ("thin", 14.42, 15.50), ("bay", 15.50, C0, 6), ("centre", C0, C1),
             ("bay", C1, 40.92, 6), ("thin", 40.92, 42.00), ("bay", 42.00, 49.20, 6), ("corner", 49.20, 50.80)]
SIDE_TOP = [("corner", 7.89, 9.45), ("bay", 9.45, D0, 8), ("loggia", D0, D1), ("bay", D1, 39.38, 8), ("corner", 39.38, 40.94)]
EAST_TOP = SIDE_TOP[:3] + [("bay", D1, 37.64, 7), ("corner", 37.64, 39.20)]
ROWS = [(51.62, 54.76)] + [(55.44+3.3*k, 58.12+3.3*k) for k in range(5)]
BLUE, BLUE2 = "2a749f", "3a86a8"        # office glass: tall panes, and the short ones at every floor
BLINDS = ["3c8d90", "4ba399", "2c7388", "215a78", "5caf9f", "337f94", "1f4c6b"]

FRONT_BASE = [0, 1.6, 5.3, 7.5, 14.6, 16.0, 23.1, 25.1, 31.1, 32.9, 40.3, 41.7, 49.2, 50.8]
WEST_BASE = [0, 1.7, 9.4, 10.8, 19.4, 21.3, 27.6, 29.5, 37.9, 39.4, 48.7, 50.3]
EAST_BASE = [0, 1.7, 9.4, 10.8, 19.4, 21.3, 27.6, 29.5, 37.9, 39.4, 46.7, 48.4]


def walls(m, corners):
    a, b, c, d = corners    # rear left (Main Street side), rear right, front right, front left
    return dict(front=Wall(m, d, c), west=Wall(m, a, d), east=Wall(m, c, b), rear=Wall(m, b, a))


def outside(corners):
    """The same corners in the order `ring` wants: along the front from left to right, then on round the building."""
    a, b, c, d = corners
    return [d, c, b, a]


# ------------------------------------------------------------------------------------------------ the blue-green middle
def middle(m):
    y0, y1 = CAP, BAND[0]
    pitch = (y1-y0)/FLOORS
    glass = -.30
    grids = dict(front=FRONT_MID, rear=FRONT_MID, west=WEST_MID, east=EAST_MID)
    # Some offices stay late: most of one floor, half of another, a desk lamp here and there.
    late = {6: .60, 4: .36, 1: .16}
    for name, w in walls(m, RING_MID).items():
        g = Glass(w, name)
        for bay in grids[name]:
            kind = bay[0]
            a, b = w.span(bay[1], bay[2])
            left, right = a > 1, b < w.width-1
            if kind == "glass":
                for k in range(FLOORS):
                    y = y0 + k*pitch
                    lit = .74 if g.r.random() < late.get(k, .05) else 0
                    if name in ("east", "rear"):
                        g.row(a, b, bay[3], y, y+pitch, glass, BLUE, lit)
                        continue
                    g.row(a, b, bay[3], y, y+pitch-SPANDREL, glass, BLUE, lit, fins=True, top=.52, bottom=.969)
                    g.row(a, b, bay[3], y+pitch-SPANDREL, y+pitch, glass, BLUE2, 0, fins=True, top=.60, bottom=.984)
                if name in ("front", "west"):       # white fins between every two panes
                    n = bay[3]
                    first = (b-a)/n if n % 2 else 0
                    step = 2*(b-a)/n
                    for i in range(n//2 + 1):
                        x = a+first+i*step
                        if a+.3 < x < b-.3:
                            w.pier(x-.045, x+.045, y0, y1, glass, glass+.13, PORCELAIN)
            elif kind == "grey":
                w.pier(a, b, y0-.2, BAND[1]+.35, glass, .42, LAVENDER, soft=.10, top=True)
                w.flame((a+b)/2, y0+.1, 1.25, 9.2, .425, LAVENDER)
            else:
                w.pier(a - (0 if left else .12), b + (0 if right else .12), y0-.2, y1+.05, glass, .12, IVORY,
                       soft=.09, left=left, right=right)
                w.flame((a+b)/2, y0+.36, .66*(b-a), 8.4, .127, IVORY)
            if kind in ("white", "thin", "corner"):     # a small foot and the panel joints
                w.box(a-(.03 if left else .15), b+(.03 if right else .15), y0-.02, y0+.34, .1, .2, PORCELAIN)
                for k in range(1, FLOORS, 2):
                    w.pane(a+.09, b-.09, y0+k*pitch-.022, y0+k*pitch+.022, .124, LINEN)


def white_band(m):
    y, h = BAND
    for name, w in walls(m, RING_MID).items():
        a, b = w.span(C0, C1) if name in ("front", "rear") else w.span(D0, D1)
        for lo, hi in ((0, a), (b, w.width)):
            p, q = lo - (.22 if lo == 0 else 0), hi + (.22 if hi == w.width else 0)
            w.pane(p, q, y, h-.40, .22, PORCELAIN)
            w.poly(((p, y, -.3), (q, y, -.3), (q, y, .22), (p, y, .22)), PORCELAIN, light=.66)
            w.pane(p+.12, q-.12, h-.56, h-.46, .235, PORCELAIN, NEON)      # a thin line of light under the coping
        if name in ("front", "rear"):           # the thin pier shows its head through the band
            for s in (14.85,):
                x = w.at(s)
                w.box(x-.5, x+.5, y-.02, h+.26, .2, .40, PORCELAIN)
        # between the grey posts: a lower grey sill and a glass balustrade for the terrace
        p, q = a+1.94, b-1.94
        w.bar(p, q, y, h-1.30, -.3, .20, LAVENDER)
        w.fade(p, q, h-1.30, h-.06, .10, "8fbcc2", "cfe6e2")
        w.bar(p, q, h-.06, h+.05, .04, .17, PORCELAIN)
        for i in range(1, 4):
            x = p+(q-p)*i/4
            w.pane(x-.03, x+.03, h-1.30, h-.06, .12, DUSK, METAL)
    corners = outside(RING_MID)
    ring(m, corners, [(h-.40, .22), (h-.40, .36), (h-.28, .48), (h-.08, .48), (h, .40), (h, -.35), (MID, -.35)], PORCELAIN)


def balcony(w, a, b):
    """The steel balcony that hangs from the grey strip on four pairs of tubes."""
    y, out, wall, thick = 37.95, 3.0, .42, .74
    w.poly(((a, y-.3, wall), (b, y-.3, wall), (b, y-.3, out), (a, y-.3, out)), STEEL, light=.8)
    w.poly(((a, y-.1, out), (b, y-.1, out), (b, y-.1, wall), (a, y-.1, wall)), STEEL2)
    w.pane(a, b, y-thick, y, out, STEEL)
    w.box(a-.05, b+.05, y, y+.10, out-.16, out+.06, STEEL2)
    w.box(a-.05, b+.05, y-thick-.06, y-thick+.05, out-.16, out+.05, STEEL2)
    for x, s in ((a, -1), (b, 1)):
        e = [(x, y-thick, wall), (x, y-thick, out), (x, y, out), (x, y, wall)]
        w.poly(e if s < 0 else e[::-1], STEEL, light=.86)
    n = 8
    for i in range(1, n):       # joists under the grating
        x = a+(b-a)*i/n
        w.pane(x-.06, x+.06, y-thick, y-.3, out-.3, "332a34")
        w.poly(((x-.06, y-thick, wall), (x+.06, y-thick, wall), (x+.06, y-thick, out), (x-.06, y-thick, out)), "332a34")
    # a light rail, and the tubes: up to the grey piers and down to them again
    w.box(a+.05, b-.05, y+1.02, y+1.09, out-.12, out-.05, STEEL)
    for i in range(0, n+1):
        x = a+.08+(b-a-.16)*i/n
        w.pane(x-.035, x+.035, y+.1, y+1.02, out-.09, STEEL)
    for x in (a+.20, b-.20):
        inner = x + (.62 if x < (a+b)/2 else -.62)
        for c, r in ((x, .11), (inner, .08)):
            w.tube([(c, y+.05, out-.12), (c, y+4.3, wall)], r, TUBE, 5)
            w.tube([(c, y-thick, out-.2), (c, y-4.6, wall)], r, TUBE, 5)
        for yy in (y+4.3, y-4.6):
            w.box(min(x, inner)-.2, max(x, inner)+.2, yy-.2, yy+.2, wall-.02, wall+.09, STEEL2)
        w.pane(x-.6, x+.6, y-thick-.18, y-thick-.10, wall+.02, CREAM, NEON)


def sign(w, a, b):
    y, h = BAND
    size = 1.62
    words = "FALLS TOWER"
    length = min(b-a-2.2, 13.6)
    x = (a+b)/2
    w.text(words, x, y+.62, .34, length, size, "1f2650", NEON)


STROKES = {     # a coarse alphabet for the far model: four corners a stroke, in a unit box
    "F": [(0, 0, .26, 1), (.26, .78, .95, 1), (.26, .42, .8, .62)],
    "L": [(0, 0, .26, 1), (.26, 0, .95, .22)],
    "T": [(0, .78, 1, 1), (.37, 0, .63, .78)],
    "E": [(0, 0, .26, 1), (.26, .78, .95, 1), (.26, .4, .85, .6), (.26, 0, .95, .22)],
    "O": [(0, 0, .26, 1), (.74, 0, 1, 1), (.26, .78, .74, 1), (.26, 0, .74, .22)],
    "S": [(.02, .78, .96, 1), (.04, 0, .98, .22), ((.72, .22), (1, .22), (.28, .78), (0, .78))],
    "R": [(0, 0, .26, 1), (.26, .78, .94, 1), (.26, .4, .7, .58), ((.74, 0), (1, 0), (.94, .78), (.68, .78))],
    "A": [((0, 0), (.27, 0), (.62, 1), (.38, 1)), ((.73, 0), (1, 0), (.62, 1), (.38, 1)), ((.2, .2), (.8, .2), (.72, .42), (.28, .42))],
    "W": [((.14, 0), (.34, 0), (.14, 1), (-.08, 1)), ((.14, 0), (.34, 0), (.58, .8), (.42, .8)),
          ((.66, 0), (.86, 0), (.58, .8), (.42, .8)), ((.66, 0), (.86, 0), (1.08, 1), (.86, 1))],
}


def blockletters(w, words, x, y, z, width, size):
    step = width/len(words)
    for i, c in enumerate(words):
        lo, wide = x-width/2+i*step+.09*step, .82*step
        for q in STROKES.get(c, ()):
            if not isinstance(q[0], tuple):
                q = ((q[0], q[1]), (q[2], q[1]), (q[2], q[3]), (q[0], q[3]))
            w.poly(tuple((lo+px*wide, y+py*size, z) for px, py in q), "1f2650", NEON)


# ------------------------------------------------------------------------------------------------ the white top
def top(m):
    glass = -.32
    grids = dict(front=FRONT_TOP, rear=FRONT_TOP, west=SIDE_TOP, east=EAST_TOP)
    for name, w in walls(m, RING_TOP).items():
        g = Glass(w, "top " + name)
        for bay in grids[name]:
            kind = bay[0]
            a, b = w.span(bay[1], bay[2])
            left, right = a > 1, b < w.width-1
            if kind == "bay":
                edge = MID
                split = [(a, (a+b)/2-.42, bay[3]//2), ((a+b)/2+.42, b, bay[3]-bay[3]//2)] if bay[3] > 6 else [(a, b, bay[3])]
                if len(split) > 1:
                    w.pier(split[0][1], split[1][0], MID, FRIEZE, glass, .10, IVORY, soft=.05)
                for k, (y, h) in enumerate(ROWS):
                    w.bar(a, b, edge, y, glass, .04, IVORY, bottom=k > 0)
                    edge = h
                    for p, q, n in split:
                        cloth = [g.r.choice(BLINDS)]

                        def tint():
                            if g.r.random() < .24:
                                cloth[0] = g.r.choice(BLINDS)
                            return cloth[0]
                        g.row(p, q, n, y, h, glass, tint, .8 if g.r.random() < .13 else 0, top=.22, bottom=.955)
                w.bar(a, b, edge, FRIEZE, glass, .04, IVORY, top=False)
            elif kind in ("corner", "thin"):
                e = .12
                w.pier(a - (0 if left else e), b + (0 if right else e), MID, FRIEZE, glass, e, IVORY,
                       soft=.08, left=left, right=right)
                w.flame((a+b)/2, MID+.5, .5*(b-a), 6.2, e+.005, IVORY)
            elif kind == "loggia":
                loggias(w, a, b, g)
            else:
                centre_bay(m, name)
        for a, b in ((0, w.span(C0, C1)[0]), (w.span(C0, C1)[1], w.width)) if name in ("front", "rear") else ((0, w.width),):
            p, q = a-(.12 if a == 0 else 0), b+(.12 if b == w.width else 0)
            w.pane(p, q, FRIEZE, CORNICE-.9, .12, IVORY)
            w.pane(p+.05, q-.05, CORNICE-1.17, CORNICE-1.03, .135, PORCELAIN, NEON)
            w.pane(p, q, FRIEZE-.03, FRIEZE+.05, .135, LINEN)
    corners = outside(RING_TOP)
    ring(m, corners, [(CORNICE-.98, .12), (CORNICE-.98, .24), (CORNICE-.80, .30), (CORNICE-.66, .60), (CORNICE-.52, .80),
                      (CORNICE-.10, .80), (CORNICE, .70), (CORNICE, -.45), (TOP, -.45)], PORCELAIN)


def loggias(w, a, b, g):
    """Main Street and east sides: two columns of five balconies cut into a lavender frame."""
    side, mid = 1.55, .55
    back = -1.75
    w.pane(a, b, MID, ROWS[1][0]-.1, .06, LAVENDER)
    w.pane(a, b, ROWS[-1][1]+.08, FRIEZE, .06, LAVENDER)
    c = (a+b)/2
    lo, hi = ROWS[1][0]-.1, ROWS[-1][1]+.08
    for p, q in ((a, a+side), (c-mid/2, c+mid/2), (b-side, b)):
        w.pier(p, q, lo, hi, -.35, .10 if q-p > 1 else .06, LAVENDER, soft=.05)
    for p, q in ((a+side, c-mid/2), (c+mid/2, b-side)):
        for k in range(1, 6):
            y, h = ROWS[k][0]-.1, ROWS[k][1]+.08
            lit = g.r.random() < .3
            g.pane(p+.02, c-mid/2-1.5 if q < c else q-1.5, y+.02, h-.05, back, "46707c", lit, "none")
            w.pane(c-mid/2-1.5 if q < c else q-1.5, q, y, h, back, LINEN)
            w.poly(((p, y, .02), (q, y, .02), (q, y, back), (p, y, back)), PAVER, light=.95)
            w.poly(((p, h, back), (q, h, back), (q, h, .02), (p, h, .02)), LINEN, light=.72)
            w.poly(((p, y, back), (p, y, 0), (p, h, 0), (p, h, back)), LAVENDER, light=.8)
            w.poly(((q, y, 0), (q, y, back), (q, h, back), (q, h, 0)), LAVENDER, light=.8)
            w.bar(p, q, y-.12, y+.10, -.2, .12, IVORY)
            w.fade(p, q, y+.10, y+1.02, .03, "7fa9b5", "b9d6d6")
            w.bar(p, q, y+1.02, y+1.10, -.02, .08, STEEL2, bottom=False)
            if g.r.random() < .55:          # a pot plant by the rail
                x = g.r.uniform(p+.5, q-.6)
                px, _, pz = w.point(x, 0, -.5)
                bush(w.mesh, px, y+1.02, pz, g.r.uniform(.34, .5), g.r.choice([LEAF, LEAF2, PINE]), 5)


def centre_bay(m, name):
    """The grey bay in the middle of the falls side and the plaza side: one tall window, a head above the cornice."""
    front = name == "front"
    k = (39.20-40.94)/(50.8-5.59)
    line = (lambda u: 40.94+(u-5.59)*k) if front else (lambda u: 7.89)
    out = 1.34 if front else -1.53
    ends = [(C0, line(C0)+out), (C1, line(C1)+out)]
    w = Wall(m, ends[0], ends[1]) if front else Wall(m, ends[1], ends[0])
    W = w.width
    side = 1.95
    glass = -.25
    y0, y1 = ROWS[1][0]-.05, ROWS[-1][1]+.05
    for p, q in ((0, side), (W-side, W)):
        w.pier(p, q, MID, CROWN-.55, glass, .05, LAVENDER, soft=.10, left=p > 1, right=q < W-1)
        w.flame((p+q)/2, MID+.5, .8, 7.2, .055, LAVENDER)
    w.pane(side, W-side, MID, y0, 0, LAVENDER)
    w.pane(side, W-side, y1, CROWN-.55, 0, LAVENDER)
    w.poly(((side, y0, 0), (W-side, y0, 0), (W-side, y0, glass), (side, y0, glass)), LAVENDER, light=1.05)
    w.poly(((side, y1, glass), (W-side, y1, glass), (W-side, y1, 0), (side, y1, 0)), LAVENDER, light=.7)
    g = Glass(w, "centre " + name)
    n = 5
    cloth = ["28698a"]

    def tint():
        if g.r.random() < .3:
            cloth[0] = g.r.choice(BLINDS[2:4]+BLINDS[5:]+BLINDS[:1])
        return cloth[0]
    for i in range(n):
        g.row(side, W-side, 5, y0+(y1-y0)*i/n, y0+(y1-y0)*(i+1)/n, glass, tint, .55 if i == 1 else 0)
    # the two short returns, and the head
    deep = 2.3
    for s in (0, 1):
        p = ends[s]
        inner = (p[0], line(p[0]) - (.12 if front else -.12))
        left = (s == 0) == front
        f = Wall(m, inner, p) if left else Wall(m, p, inner)
        f.pane(0, f.width, MID, CORNICE-.4, .05, LAVENDER)
    plan_ = [ends[0], ends[1], (C1, ends[1][1]-math.copysign(deep, out)), (C0, ends[0][1]-math.copysign(deep, out))]
    if not front:
        plan_ = [plan_[1], plan_[0], plan_[3], plan_[2]]
    ring(m, plan_, [(CORNICE-.5, .05), (CROWN-.55, .05)], LAVENDER, skip=(0,))
    w.pane(-.05, W+.05, CROWN-1.62, CROWN-1.5, .065, LAVENDER, NEON)
    w.pane(0, W, CROWN-2.0, CROWN-1.92, .06, LILAC)
    ring(m, plan_, [(CROWN-.62, .05), (CROWN-.62, .16), (CROWN-.40, .50), (CROWN-.08, .55), (CROWN, .46)], LILAC)
    x = .46
    s = 1 if front else -1
    lid = [(C0-x, ends[0][1]+s*x), (C1+x, ends[1][1]+s*x), (C1+x, plan_[2][1]-s*x), (C0-x, plan_[2][1]-s*x)]
    slab(m, lid, CROWN, LAVENDER)


# ------------------------------------------------------------------------------------------------ the brick base
def base(m):
    head, sill = 23.72, 16.62
    glass = -.38
    grids = dict(front=FRONT_BASE, rear=FRONT_BASE, west=WEST_BASE, east=EAST_BASE)
    for name, w in walls(m, RING_BASE).items():
        g = Glass(w, "base " + name)
        marks = grids[name]
        ground_ = dict(front=0., west=5., rear=8., east=FOOT)[name]
        for i in range(0, len(marks), 2):
            a, b = w.span(marks[i], marks[i+1])
            left, right = a > 1, b < w.width-1
            p, q = a - (0 if left else .18), b + (0 if right else .18)
            w.pier(p, q, ground_, 24.95, glass, .18, BRICKS, BRICK, soft=0, left=left, right=right)
            # the pale block at the head of every pier
            w.pier(p-.08*left, q+.08*right, 24.22, 24.98, .1, .34, STONES)
            w.poly(((p-.08*left, 24.22, .1), (q+.08*right, 24.22, .1), (q+.08*right, 24.22, .34), (p-.08*left, 24.22, .34)), STONES, light=.66)
            w.pane((a+b)/2-.32*(b-a), (a+b)/2+.32*(b-a), 23.2, 23.55, .185, BRICK_DARK, BRICK)
        for i in range(1, len(marks)-1, 2):
            a, b = w.span(marks[i], marks[i+1])
            w.pane(a, b, head, 24.95, .0, BRICKS, BRICK)
            w.poly(((a, head, glass), (b, head, glass), (b, head, .0), (a, head, .0)), BRICKS, light=.62)
            n = max(2, round((b-a)/1.24))
            rows = 3
            busy = g.r.random() < .45
            for k in range(rows):
                g.row(a, b, n, sill+(head-sill)*k/rows, sill+(head-sill)*(k+1)/rows, glass, "2f7f92", .55 if busy and k < 2 else .0)
            w.bar(a, b, sill-.34, sill, glass, .10, STONES)
            w.box(a, b, head-.16, head, glass, glass+.16, LINEN, ends=False)
            for x in (a+.07, b-.07):
                w.pane(x-.07, x+.07, sill, head, glass+.10, LINEN)
        street = dict(front=front_street, west=west_street, rear=rear_street, east=east_street)[name]
        street(w, g, marks)
        w.pane(-.1, w.width+.1, 24.98-.16, 24.98-.05, .19, STONES, NEON)
    corners = outside(RING_BASE)
    ring(m, corners, [(24.95, .15), (24.95, .30), (25.12, .38), (25.95, .38), (26.10, .54), (CAP-.08, .54), (CAP, .46),
                      (CAP, -.32), (BASE, -.32)], STONES)


def ground(name, x):
    """The pavement or lawn against each wall, measured in the running game (metres above the model origin)."""
    if name == "west":
        return 5.55 + .0132*x
    if name == "front":
        return float(np.interp(x, (4, 10, 14, 18, 22, 26, 30, 38, 42, 46, 50), (2.3, 2.4, 2., 1.6, .9, .5, .3, .2, .4, .4, .1)))
    return PLAZA if name == "rear" else 16.


def feet(w, name, marks):
    """Limestone feet under the brick piers, and a lamp on every one of them."""
    for i in range(0, len(marks), 2):
        a, b = w.span(marks[i], marks[i+1])
        left, right = a > 1, b < w.width-1
        y = ground(name, (marks[i]+marks[i+1])/2)
        if name == "front" and i == 0:
            y = 6.17                    # the Main Street corner stands on the bridge's own pavement
        p, q = a - (.05 if left else .26), b + (.05 if right else .26)
        w.pier(p, q, FOOT, y+1.62, 0, .26, STONES, STONE)
        w.pier(p-.05, q+.05, y+1.62, y+1.80, 0, .34, CREAM, top=True)
        sconce(w, (a+b)/2, y+3.05, .18)


def sconce(w, x, y, z):
    w.pier(x-.13, x+.13, y-.20, y+.20, z, z+.30, "ffdf9c", LAMP)
    w.pier(x-.18, x+.18, y+.20, y+.29, z, z+.36, STEEL, top=True)
    w.pier(x-.16, x+.16, y-.28, y-.20, z, z+.33, STEEL)


def canopy(w, a, b, y, out, rods=True):
    """A flat black steel canopy with a warm soffit."""
    w.pane(a, b, y, y+.30, out, STEEL)
    w.poly(((a, y+.30, out), (b, y+.30, out), (b, y+.30, 0), (a, y+.30, 0)), STEEL2)
    w.poly(((a, y, 0), (b, y, 0), (b, y, out), (a, y, out)), STEEL, light=.8)
    w.poly(((a, y, 0), (a, y, out), (a, y+.30, out), (a, y+.30, 0)), STEEL, light=.9)
    w.poly(((b, y, out), (b, y, 0), (b, y+.30, 0), (b, y+.30, out)), STEEL, light=.9)
    w.pane(a-.03, b+.03, y+.30, y+.37, out+.03, COPPER)
    n = max(2, round((b-a)/1.9))
    for i in range(n):
        x = a+(i+.5)*(b-a)/n
        w.poly(((x-.16, y-.01, out*.42), (x+.16, y-.01, out*.42), (x+.16, y-.01, out*.42+.32), (x-.16, y-.01, out*.42+.32)), "ffe7b4", LAMP)
    if rods:
        for x in (a+.5, b-.5):
            w.tube([(x, y+.32, out-.25), (x, y+1.75, .08)], .035, STEEL2, 4)


def awning(w, a, b, y, out, drop, cloth, tape):
    """Canvas in broad stripes, round at the front, with a scalloped edge."""
    n = max(3, round((b-a)/.62)) | 1
    prof = [(y, .05), (y-.30*drop, .62*out), (y-drop, out)]
    for i in range(n):
        p, q = a+(b-a)*i/n, a+(b-a)*(i+1)/n
        c = tape if i % 2 else cloth
        for (h, z), (l, o) in zip(prof, prof[1:]):
            w.poly(((p, l, o), (q, l, o), (q, h, z), (p, h, z)), c, light=1.03 if z < .1 else .97)
        l, o, m = y-drop, out, (p+q)/2
        w.pane(p, q, l-.16, l, o, c)
        w.poly(((p, l-.16, o), (p+.3*(q-p), l-.33, o), (q-.3*(q-p), l-.33, o), (q, l-.16, o)), c, light=.94)
    for x in (a, b):
        w.poly(((x, y-drop, .05), (x, y-drop, out), (x, y-.30*drop, .62*out), (x, y, .05)), cloth, light=.8)


def shopfront(w, a, b, y, h, trim, seed, door=.5, kind=SHOP, deep=-.30):
    """Two displays and a recessed door in a painted timber frame. y is the pavement, h the head."""
    dw = 1.75
    x = a + (b-a-dw)*door
    parts = [(p, q) for p, q in ((a, x), (x+dw, b)) if q-p > .6]
    w.pane(a, b, y-1., y+.06, .0, STONES)
    for k, (p, q) in enumerate(parts):
        n = max(1, round((q-p)/3.0))
        for i in range(n):
            s, t = p+(q-p)*i/n, p+(q-p)*(i+1)/n
            w.pane(s+.05, t-.05, y+.62, h, deep, GLAZE, kind if k == 0 else SHOP, (seed*7+i*.31+k*.17) % 1)
            w.pier(s, s+.11, y+.62, h, deep, deep+.16, trim)
        w.pier(q-.11, q, y+.62, h, deep, deep+.16, trim)
        w.pane(p, q, y, y+.52, .03, trim)                          # stall riser with a sunk panel
        w.pane(p+.16, q-.16, y+.12, y+.42, .045, mix(trim, CREAM, .16))
        w.bar(p-.03, q+.03, y+.52, y+.62, deep, .10, COPPER, bottom=False)
    # the door stands back in its own porch
    back = deep-.75
    w.poly(((x, y+.03, .05), (x+dw, y+.03, .05), (x+dw, y+.03, back), (x, y+.03, back)), "d8c7a8")
    for s, t in ((x, 1), (x+dw, -1)):
        e = [(s, y, back), (s, y, .0), (s, h, .0), (s, h, back)]
        w.poly(e if t > 0 else e[::-1], trim, light=.8)
    w.poly(((x, h, back), (x+dw, h, back), (x+dw, h, 0), (x, h, 0)), trim, light=.6)
    w.pane(x+.30, x+dw-.30, y+.30, h-.72, back, GLAZE, SHOP, (seed*3) % 1)
    w.pane(x, x+dw, h-.62, h, back, "ffe2a6", WINDOW, .3)
    w.box(x, x+.30, y, h-.62, back, back+.08, trim)
    w.box(x+dw-.30, x+dw, y, h-.62, back, back+.08, trim)
    w.box(x+.30, x+dw-.30, y+.03, y+.30, back, back+.08, trim)
    w.box(x, x+dw, h-.74, h-.62, back, back+.10, trim)
    w.box(x+dw-.52, x+dw-.44, y+.85, y+1.55, back+.06, back+.16, GILT)


def windows(w, g, a, b, y, h, lit=.25, tint="2f7f92", panes=None, box=None):
    """A second-floor window: deep reveal, timber frame, stone sill, sometimes a flower box."""
    z = -.38
    n = panes or max(2, round((b-a)/1.24))
    busy = g.r.random() < lit*1.6
    rows = 2
    for k in range(rows):
        g.row(a, b, n, y+(h-y)*k/rows, y+(h-y)*(k+1)/rows, z, tint, .6 if busy else 0)
    w.poly(((a, h, z), (b, h, z), (b, h, 0), (a, h, 0)), BRICK_DARK, light=.8)
    w.bar(a, b, y-.22, y, z, .16, STONES)
    w.box(a, b, h-.14, h, z, z+.14, LINEN, ends=False)
    for x in (a+.06, b-.06):
        w.pane(x-.06, x+.06, y, h, z+.08, LINEN)
    if box:
        m = (a+b)/2
        half = min(1.9, (b-a)/2-.5)
        w.box(m-half, m+half, y-.02, y+.36, .1, .50, STEEL2)
        for i in range(5):
            x = m+half*(i-2)*.42
            px, _, pz = w.point(x, 0, .32)
            bush(w.mesh, px, y+.42, pz, .36, box[i % len(box)] if i % 2 else LEAF, 5, .8, .3*i)


def planter(w, x, y, z, half, plants, tree=False):
    """A stone trough or a square tub against the wall, with round shrubs."""
    w.box(x-half, x+half, y-.4, y+.55, z-.36, z+.36, STONES, reverse=True)
    w.box(x-half-.05, x+half+.05, y+.55, y+.64, z-.41, z+.41, CREAM, reverse=True)
    if tree:
        px, _, pz = w.point(x, 0, z)
        w.tube([(x, y+.6, z), (x, y+1.55, z)], .06, "7b5a41", 4, PAINT)
        bush(w.mesh, px, y+2.0, pz, .60, PINE, 7, .95, whole=True)
        bush(w.mesh, px, y+2.82, pz, .42, LEAF, 6, .95, whole=True)
        return
    n = max(2, round(half*2/.55))
    for i in range(n):
        px, _, pz = w.point(x-half+(i+.5)*2*half/n, 0, z)
        bush(w.mesh, px, y+.78, pz, .33+.05*(i % 2), plants[i % len(plants)], 5, .9, .4*i)


def loggia(w, g, a, b, floor, head):
    """An open terrace inside the brick frame: a rail, a warm ceiling, lamps, dark glass at the back."""
    back = -3.1
    w.poly(((a, floor, .1), (b, floor, .1), (b, floor, back), (a, floor, back)), PAVER)
    w.poly(((a, head, back), (b, head, back), (b, head, 0), (a, head, 0)), "e2c79c", light=.86)
    for x, s in ((a, 1), (b, -1)):
        e = [(x, floor, back), (x, floor, 0), (x, head, 0), (x, head, back)]
        w.poly(e if s > 0 else e[::-1], BRICKS, light=.74)
    n = max(2, round((b-a)/2.3))
    for i in range(n):
        g.pane(a+(b-a)*i/n+.06, a+(b-a)*(i+1)/n-.06, floor+.1, head-.5, back, "3b6478", i % 2 == 0, "pair")
    w.pane(a, b, head-.5, head, back+.02, "c9ab82")
    w.bar(a, b, floor-.58, floor+.02, -.2, .22, STONES)
    w.fade(a, b, floor+.02, floor+1.0, .08, "86b0b8", "c4dcd8")
    w.bar(a, b, floor+1.0, floor+1.09, .03, .14, STEEL2)
    for i in range(1, n):
        x = a+(b-a)*i/n
        w.pane(x-.03, x+.03, floor+.02, floor+1.0, .10, STEEL2)
    for i in range(3):                              # three paper lamps, one by one table
        x = a+(b-a)*(i+.5)/3
        px, py, pz = w.point(x, head-1.05, -1.3)
        w.pane(x-.012, x+.012, head-.8, head, -1.3, STEEL)
        bush(w.mesh, px, head-1.05, pz, .27, "ffe6b0", 6, .9, whole=True, kind=LAMP)
    for i in range(2):                              # cafe tables with a round top
        x = a+(b-a)*(i+.5)/2
        w.box(x-.52, x+.52, floor+.72, floor+.79, -1.75, -.85, CREAM, reverse=True)
        w.pane(x-.05, x+.05, floor, floor+.72, -1.3, STEEL)


def shutter(w, a, b, y, out):
    """The black louvred shade over a loggia."""
    w.bar(a, b, y, y+.20, 0, out, STEEL)
    for i in range(5):
        z = out*(i+.6)/5.6
        w.pane(a, b, y-.13, y+.02, z, STEEL2 if i % 2 else STEEL)
    w.pane(a, b, y+.20, y+.26, out+.02, COPPER)


def front_street(w, g, marks):
    """The park side: shops on the lawn, a glazed floor at Main Street level, open terraces at plaza level."""
    feet(w, "front", marks)
    looks = [None, ("2f5d50", SILL), ("6b3f55", "f3dcc0"), None, None, None]
    for k, i in enumerate(range(1, len(marks)-1, 2)):
        a, b = w.span(marks[i], marks[i+1])
        y = ground("front", (marks[i]+marks[i+1])/2)
        if k in (1, 2):
            y = (2.42, 1.92)[k-1]       # floors level with the upper end of the sloping lawn, the doors there
        w.pane(a, b, FOOT, y+.02, 0, STONES, STONE)
        if k == 0:          # beside the landing of the Main Street stair (6.2)
            w.pane(a, b, y, 6.2, 0, STONES, STONE)
            shopfront(w, a, b, 6.2, 9.7, "3f5f6d", .21, .5)
            w.bar(a, b, 9.7, 10.05, -.38, .12, STONES)
            canopy(w, a, b, 9.25, 1.5, False)
        elif k < 4:
            trim, tape = looks[k] or ("4d5a68", SILL)
            if k == 3:
                windows(w, g, a, b, y+1.1, 4.7, .9)
                w.pane(a, b, y, y+.88, 0, STONES, STONE)
            else:
                shopfront(w, a, b, y, 4.75, trim, .13+.29*k, .22 if k == 1 else .05)
                awning(w, a-.1, b+.1, 5.15, 1.75, .82, trim, tape)
            w.pane(a, b, 4.7, 5.15, .02, BRICKS, BRICK)
            w.bar(a, b, 5.12, 6.34, -.2, .13, STONES, STONE)
            windows(w, g, a, b, 6.56, 9.80, .8)
            w.pane(a, b, 9.80, 10.05, 0, BRICKS, BRICK)
        else:
            w.pane(a, b, y, 10.2, 0, STONES, STONE)
            for q in (0, 1):
                p = a+(b-a)*(.08+.46*q)
                w.pane(p, p+.38*(b-a), y+1.3, 4.6, .03, DUSK, FRET, .95)
            w.bar(a, b, 10.2, 10.9, -.2, .16, STONES)
            windows(w, g, a, b, 11.35, 15.75, .5)
            w.pane(a, b, 10.9, 11.15, 0, BRICKS, BRICK)
            w.pane(a, b, 15.75, 16.28, 0, BRICKS, BRICK)
            continue
        loggia(w, g, a, b, 10.62, 15.72)
        w.pane(a, b, 15.72, 16.28, 0, STONES)
        shutter(w, a-.1, b+.1, 15.86, 1.5)


def west_street(w, g, marks):
    """Main Street: a florist, a bookshop, the lobby, a bicycle shop and an ice-cream corner. No real names."""
    feet(w, "west", marks)
    w.pane(0, w.width, FOOT, 5.4, 0, STONES)
    shops = [("2f5d50", .24, SHOP), ("7a3d3f", .76, BOOKS), None, ("2f5872", .5, SHOP), ("8a4f63", .5, SHOP)]
    for k, i in enumerate(range(1, len(marks)-1, 2)):
        a, b = w.span(marks[i], marks[i+1])
        y = ground("west", (marks[i]+marks[i+1])/2)
        if shops[k] is None:
            lobby(w, g, a, b, y)
            continue
        trim, door, kind = shops[k]
        shopfront(w, a, b, y, y+3.45, trim, .19+.17*k, door, kind)
        w.bar(a, b, y+3.45, y+4.15, -.3, .10, trim)                          # the fascia
        w.pane(a+.2, b-.2, y+3.58, y+4.02, .115, mix(trim, CREAM, .13))
        w.box(a, b, y+4.15, y+4.28, 0, .22, COPPER, ends=False)
        w.pane(a, b, y+4.15, 10.55, 0, BRICKS, BRICK)
        w.bar(a, b, 10.42, 10.98, -.2, .16, STONES)
        if k == 4:
            awning(w, a-.1, b+.1, y+3.72, 1.7, .72, "d98a86", "fff3df")
            loggia(w, g, a, b, 10.98, 15.72)
            w.pane(a, b, 15.72, 16.28, 0, STONES)
            shutter(w, a-.1, b+.1, 15.86, 1.5)
        else:
            canopy(w, a+.05, b-.05, y+3.30, 1.75)
            windows(w, g, a, b, 11.35, 15.75, .5, box=["e58c93", "f3c65f", "fff0dd"] if k != 1 else ["b78bd0", "e58c93"])
            w.pane(a, b, 10.98, 11.15, 0, BRICKS, BRICK)
            w.pane(a, b, 15.75, 16.28, 0, BRICKS, BRICK)
        stories(w, k, a, b, y)


def lobby(w, g, a, b, y):
    """The door of the tower itself: a tall limestone frame, brass letters on a black canopy, two clipped trees."""
    head = 15.2
    z = -.42
    for p, q in ((a, a+.55), (b-.55, b)):
        w.pier(p, q, y-.3, head+.2, z, .30, STONES, STONE, .06)
    w.bar(a, b, head, 16.28, z, .30, STONES, STONE)
    p, q = a+.55, b-.55
    w.pane(p, q, y-1, y+.05, 0, STONES)
    n = 4
    for i in range(n):
        s, t = p+(q-p)*i/n, p+(q-p)*(i+1)/n
        w.pane(s+.05, t-.05, y+.05, y+3.55, z, GLAZE, SHOP, .17+.2*i)
        for k in range(2):
            lo = 10.45+k*2.4
            g.pane(s, t, lo, min(head, lo+2.4), z, "3b6478", True, "left")
        w.box(s-.05, s+.05, y, head, z, z+.16, COPPER)
    w.box(q-.05, q+.05, y, head, z, z+.16, COPPER)
    w.bar(p, q, y+3.55, 10.45, z, z+.2, STEEL)
    for i in (1, 2, 3):                 # brass door pulls
        x = p+(q-p)*i/n
        w.box(x-.20, x-.13, y+.95, y+1.75, z+.1, z+.26, GILT), w.box(x+.13, x+.20, y+.95, y+1.75, z+.1, z+.26, GILT)
    canopy(w, a-.35, b+.35, 9.75, 2.5)
    w.text("FALLS TOWER", (a+b)/2, 10.16, 2.42, 4.3, .52, "f7d58c", NEON)
    for x in (a-.05, b+.05):
        planter(w, x, y, 1.0, .42, None, tree=True)


def stories(w, k, a, b, y):
    """The small things a rider sees in passing on Main Street."""
    m = w.mesh

    def at(x, z):
        px, _, pz = w.point(x, 0, z)
        return px, pz
    if k == 0:          # the florist: three steps of buckets
        x0 = b-3.3
        for j, (h, z) in enumerate(((.5, .40), (.22, .78))):
            w.box(x0, x0+2.9, y-.2, y+h, z-.19, z+.19, "9a7a58")
            for i in range(5):
                px, pz = at(x0+.32+i*.56, z)
                c = [["f2b84b", "e4727c", "fff1de", "b78bd0", "ee8f5a"], ["fff1de", "e4727c", "8fb257", "f2b84b", "d95f6c"]][j][i]
                w.box(x0+.18+i*.56, x0+.46+i*.56, y+h, y+h+.24, z-.13, z+.13, ["7fa9b5", "e6d5b9"][(i+j) % 2])
                bush(m, px, y+h+.40, pz, .24, c, 5, 1., .2*i)
    elif k == 1:        # the bookshop: a bench, and a cat asleep on it
        x = a+2.1
        for s in (-.72, .72):
            w.box(x+s-.05, x+s+.05, y-.1, y+.42, .42, .86, STEEL)
        w.box(x-1.0, x+1.0, y+.42, y+.50, .36, .92, "a5764f", reverse=True)
        w.box(x-1.0, x+1.0, y+.62, y+.95, .34, .40, "a5764f", reverse=True)
        px, pz = at(x+.45, .66)
        bush(m, px, y+.62, pz, .25, "e9a25b", 6, .72)
        qx, qz = at(x+.72, .70)
        bush(m, qx, y+.66, qz, .15, "f2b877", 5, .9)
        for s in (-.07, .07):
            w.poly(((x+.72+s-.05, y+.76, .72), (x+.72+s+.05, y+.76, .72), (x+.72+s, y+.88, .72)), "e9a25b")
    elif k == 3:        # the bicycle shop: a wheel sign on a bracket, and tyres by the door
        x = (a+b)/2
        blade(w, x-2.9, y+4.9, "bike")
    elif k == 4:        # ice cream at the corner: a cone as tall as a child
        blade(w, (a+b)/2+3.1, y+4.75, "cone")
        for s in (-2.6, 2.4):
            table(w, (a+b)/2+s, y, 1.25)
    if k in (0, 3):
        planter(w, a+1.0 if k == 0 else b-1.5, y, .52, .8, [LEAF, "e58c93", PINE])


def table(w, x, y, z):
    """A round cafe table and two stools."""
    px, _, pz = w.point(x, 0, z)
    n = 7
    ringpts = [(px+.42*math.cos(math.tau*i/n), y+.74, pz-.42*math.sin(math.tau*i/n)) for i in range(n)]
    for i in range(n):
        raw(w.mesh, ((px, y+.75, pz), ringpts[i], ringpts[(i+1) % n]), CREAM)
    w.tube([(x, y, z), (x, y+.74, z)], .05, STEEL, 4)
    for s in (-.78, .78):
        w.box(x+s-.19, x+s+.19, y+.42, y+.48, z-.19, z+.19, "d98a86", reverse=True)
        w.tube([(x+s, y, z), (x+s, y+.42, z)], .04, STEEL, 4)


def blade(w, x, y, what):
    """A hanging shop sign seen from both ends of the street: its board stands across the wall."""
    m = w.mesh

    def at(z, h):
        return w.point(x, y+h, z)

    def quad(pts, colour, off=0.):
        for s in (-1, 1):
            v = [w.point(x+s*(.035+off), y+h, z) for z, h in pts]
            for i in range(1, len(v)-1):
                raw(m, (v[0], v[i], v[i+1]), colour)
    w.box(x-.03, x+.03, y+.72, y+.78, 0, 1.55, STEEL)
    n = 12
    disc = [(.85+.66*math.cos(math.tau*i/n), .66*math.sin(math.tau*i/n)) for i in range(n)]
    quad(disc, "fff3df" if what == "cone" else "2f5872")
    for i in range(n):
        p, q = disc[i], disc[(i+1) % n]
        a, b, c, d = w.point(x-.06, y+p[1], p[0]), w.point(x+.06, y+p[1], p[0]), w.point(x+.06, y+q[1], q[0]), w.point(x-.06, y+q[1], q[0])
        raw(m, (a, b, c, d), GILT)
    if what == "cone":
        quad([(.85, -.52), (1.07, .02), (.63, .02)], "c98a4c", .01)
        for z, h, c in ((.70, .13, "e58c93"), (.99, .13, "9fd0b0"), (.85, .34, "f3d58a")):
            quad([(z+.19*math.cos(math.tau*i/7), h+.19*math.sin(math.tau*i/7)) for i in range(7)], c, .02)
    else:
        for z in (.55, 1.15):
            for i in range(9):
                t, u_ = math.tau*i/9, math.tau*(i+1)/9
                quad([(z+.22*math.cos(t), -.14+.22*math.sin(t)), (z+.22*math.cos(u_), -.14+.22*math.sin(u_)),
                      (z+.165*math.cos(u_), -.14+.165*math.sin(u_)), (z+.165*math.cos(t), -.14+.165*math.sin(t))], CREAM, .01)
        for (p, q) in (((.55, -.14), (.76, .20)), ((.76, .20), (1.06, .20)), ((1.06, .20), (.84, -.14)), ((.84, -.14), (.55, -.14)), ((.84, -.14), (.72, .28)), ((1.15, -.14), (1.04, .34))):
            d = np.array(q)-p
            o = np.array((-d[1], d[0]))/np.linalg.norm(d)*.025
            quad([tuple(np.array(p)-o), tuple(np.array(q)-o), tuple(np.array(q)+o), tuple(np.array(p)+o)], GILT, .02)


def rear_street(w, g, marks):
    """The plaza side: shops on the terrace of Camperdown (10.6), a limestone wall down to the service lane."""
    w.pane(0, w.width, FOOT, 10.0, 0, STONES, STONE)
    feet(w, "rear", marks)
    trims = ["2f5872", "2f5d50", "7a3d3f", "4d5a68", "8a4f63", "35606a"]
    for k, i in enumerate(range(1, len(marks)-1, 2)):
        a, b = w.span(marks[i], marks[i+1])
        shopfront(w, a, b, PLAZA, 14.35, trims[k], .11+.23*k, (.24, .5, .76)[k % 3])
        w.bar(a, b, 14.35, 15.0, -.3, .10, trims[k])
        w.pane(a, b, 15.0, 16.28, 0, BRICKS, BRICK)
        if k % 2:
            awning(w, a-.1, b+.1, 14.62, 1.5, .70, trims[k], SILL)
        else:
            canopy(w, a+.05, b-.05, 14.2, 1.5)
        w.bar(a, b, 9.98, PLAZA, -.2, .85, STONES)
        w.pane(a, b, 15.35, 15.95, .02, BRICK_DARK, BRICK)
        for j in (.2, .8) if k in (1, 2, 4) else (.5,):
            planter(w, a+(b-a)*j, PLAZA-.1, .55, .62, [LEAF, PINE, LEAF2])


def east_street(w, g, marks):
    """The side of the neighbours: their roof covers this wall up to 17.6."""
    w.pane(0, w.width, FOOT, 16.28, 0, BRICKS, BRICK)


# ------------------------------------------------------------------------------------------------ roofs
def roofs(m, far=False):
    """Cream roofs. On the highest one, as the drone still 953aedd291 shows it: a white box right behind the grey bay,
    a silver duct bent down beside it, and two groups of air units. The gardens come from falls_tower_roof.gd."""
    slab(m, RING_BASE, BASE, PAVER)
    slab(m, RING_MID, MID, PAVER)
    slab(m, RING_TOP, TOP, ROOF)
    block(m, 24.0, 32.4, 33.7, 38.7, TOP, TOP+2.75, "f3e6cd", top=ROOF)
    if far:
        for u in AIR:
            block(m, u-4., u+4., 15.2, 24.4, TOP, TOP+1.5, SILVER, top=LILAC)
        return
    block(m, 23.75, 32.65, 33.45, 38.95, TOP+2.75, TOP+2.98, PORCELAIN, top=ROOF)
    for (u0, v0), (u1, v1) in (((8., 31.2), (45.5, 32.2)), ((27.6, 32.2), (28.6, 33.4)), ((35.8, 10.), (36.8, 31.2)), ((8., 10.), (9., 31.2))):
        slab(m, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], TOP+.04, "efd595")      # the yellow walking mats
    for u in AIR:           # each group stands like a horseshoe, open to the plaza side
        for du, dv, turn in ((-3., -3.4, 1), (-3., .1, 1), (-1.65, 3.5, 0), (1.65, 3.5, 0), (3., .1, 1), (3., -3.4, 1)):
            air(m, u+du, 20.+dv, turn)
    pipe(m, [(24.1, 35.9, 1.45), (20.9, 35.9, 1.45), (19.9, 35.6, 1.2), (19.5, 35.4, .0)], .62)
    pipe(m, [(32.3, 35.2, 1.3), (37.2, 35.2, 1.3), (38.0, 34.4, 1.3), (38.0, 25.6, 1.3), (39.9, 23.6, 1.1)], .5)


AIR = (14.4, 42.6)          # where the two groups of air units stand along the front
SILVER = "bfbccb"


def air(m, u, v, turn):
    """One chunky air unit: a rounded silver box on a dark foot, with a round fan on top."""
    a, b = (.98, 1.42) if turn else (1.42, .98)
    block(m, u-a-.07, u+a+.07, v-b-.07, v+b+.07, TOP, TOP+.25, DUSK)
    block(m, u-a, u+a, v-b, v+b, TOP+.25, TOP+1.72, SILVER, top="d3d0dc")
    ring_ = [plan(u+.76*math.cos(math.tau*i/8), v+.76*math.sin(math.tau*i/8)) for i in range(8)]
    for i in range(1, 7):
        raw(m, tuple((x, TOP+1.78, z) for x, z in (ring_[0], ring_[i+1], ring_[i])), "5d5a70")


def pipe(m, points, radius, sides=7):
    """A round silver duct through (u, v, metres above the main roof), shaded smoothly."""
    pts = [np.array((plan(u, v)[0], TOP+y, plan(u, v)[1])) for u, v, y in points]
    start = len(m.pos)
    for k, p in enumerate(pts):
        d = pts[min(k+1, len(pts)-1)] - pts[max(k-1, 0)]
        d /= np.linalg.norm(d)
        side = np.cross(d, (0, 1, 0)) if abs(d[1]) < .9 else np.array((U[0], 0, U[1]))
        side /= np.linalg.norm(side)
        up = np.cross(side, d)
        for i in range(sides):
            t = math.tau*i/sides
            n = side*math.cos(t)+up*math.sin(t)
            m.pos.append(tuple(map(float, p+n*radius)))
            m.nrm.append(tuple(map(float, n)))
            m.col.append(shade(SILVER, .86+.14*float(n[1])))
            m.uv.append((i/sides, k/(len(pts)-1)))
            m.uv2.append((METAL/16., 0.))
    for k in range(len(pts)-1):
        for i in range(sides):
            a, b = start+k*sides+i, start+k*sides+(i+1) % sides
            m.idx.extend((a, a+sides, b, b, a+sides, b+sides))


# ------------------------------------------------------------------------------------------------ the far model
def tiles(w, name, panes, bays, rows, z, up=.45):
    """The windows of a far wall: one closed sheet of glass behind the strips. bays: (a, b, tiles) and rows: (y, h) are
    what the strips leave open; the tiles themselves meet behind the strips, so no gap shows from any side."""
    r = random.Random("falls tower far " + name)
    edge = [bays[0][0]-.05] + [(p[1]+q[0])/2 for p, q in zip(bays, bays[1:])] + [bays[-1][1]+.05]
    if z < 0:
        edge[0], edge[-1] = min(edge[0], max(.3, edge[0]-.7)), max(edge[-1], min(w.width-.3, edge[-1]+.7))
    for k, (y, h) in enumerate(rows):
        top = rows[k+1][0] if k+1 < len(rows) else h+up
        for i, (a, b, n) in enumerate(bays):
            for j in range(n):
                p, q = a+(b-a)*j/n, a+(b-a)*(j+1)/n
                u, t = ((.20, .80),) if n == 1 else ((.20, .65), (.35, .80)), 0
                u0, u1 = u[j]           # the drawn line falls where the near model has its white fin
                colour, lit = mean(panes, p, q, y, h)
                seed = r.uniform(.12, .56) if lit else r.uniform(.82, .97)
                lo, hi = edge[i] if j == 0 else p, edge[i+1] if j == n-1 else q
                tones = []
                for yy in (y, top):
                    high = min(1, max(0, (yy-18)/56.))
                    shine = sum(sheen(p+(q-p)*s, yy) for s in (.17, .5, .83))/3
                    tones.append(glaze(mix(mix(colour, "5b97b6", .04+.40*high), "6696b1", .75*shine), seed))
                at = lambda x: u0+(u1-u0)*(x-p)/(q-p)
                head = .985-(.985-.50)*(top-y)/(h-y)
                w.fade(lo, hi, y, top, z, tones[0], tones[1], WINDOW, seed, (at(lo), head, at(hi), .985))


def glow(w, x, y, width, height, z, colour):
    w.poly(((x-width/2, y, z), (x+width/2, y, z), (x, y+height, z)), colour, NEON)


TREES = ((9.5, 47.2, 1.25), (44.0, 45.8, 1.2))         # as in falls_tower_roof.gd


def far(near):
    """The same tower beyond 150 m, in at most 1,500 triangles: the near model's planes, colours and lights, no fuss.
    Strips lie at least .3 m before the glass, so that they do not flicker where the depth buffer has only 24 bits."""
    m = Mesh()
    far_base(m, near)
    far_middle(m, near)
    far_top(m, near)
    roofs(m, True)
    for u, v, r in TREES:           # the little trees of the ninth-floor terrace show over its wall
        x, z = plan(u, v)
        bush(m, x, MID+2.9, z, r, LEAF, 4, 1.05)
    return m


def far_base(m, near):
    grids = dict(front=FRONT_BASE, rear=FRONT_BASE, west=WEST_BASE, east=EAST_BASE)
    z, sill, head = -.38, 16.62, 23.72
    for name, w in walls(m, RING_BASE).items():
        marks, panes, W = grids[name], near.glass["base " + name], w.width
        bays = [w.span(marks[i], marks[i+1]) for i in range(1, len(marks)-1, 2)]
        west_first = bays if bays[0][0] < bays[-1][0] else bays[::-1]
        wide = 2 if name == "front" else 1
        rows = [(sill, 20.2), (20.2, head)] if name in ("front", "west") else [(sill, head)]
        tiles(w, "base " + name, panes, [(a, b, wide if b-a > 4 else 1) for a, b in west_first], rows, z, 1.)
        w.pane(-.1, W+.1, head, 24.95, 0, BRICKS, BRICK)
        w.pane(-.1, W+.1, 16.0, sill, .08, STONES)
        for i in range(0, len(marks), 2):                       # the brick piers, and their limestone feet
            a, b = w.span(marks[i], marks[i+1])
            p, q = a-(0 if a > 1 else .18), b+(0 if b < W-1 else .18)
            w.pane(p, q, FOOT if name != "east" else 16.6, 24.95, .18, BRICKS, BRICK)
            if name in ("front", "west"):
                y = 6.17 if name == "front" and i == 0 else ground(name, (marks[i]+marks[i+1])/2)
                w.pane(p, q, FOOT, y+1.75, .42, STONES, STONE)
                x = (a+b)/2
                if name == "west":
                    continue
                w.poly(((x-.24, y+2.8, .45), (x+.24, y+2.8, .45), (x, y+3.35, .45)), "ffdf9c", LAMP)
        w.pane(-.1, W+.1, 24.72, 24.95, .5, STONES, NEON)
        if name == "front":
            (a0, b0), (a1, b1), (a2, b2), (a3, b3), (a4, b4), (a5, b5) = bays
            tiles(w, "loggias", panes, [(a, b, 1) for a, b in bays], [(11.0, 15.75)], z, .4)
            tiles(w, "second floor", panes, [(a, b, 1) for a, b in bays[1:4]], [(6.56, 9.80)], z, .4)
            tiles(w, "street", panes, [(a3, b3, 1)], [(1.7, 4.7)], z, .4)
            w.pane(a0, b0, 6.6, 9.7, z, GLAZE, SHOP, .47)
            for (a, b), y, trim, seed in (((a1, b1), 2.42, "2f5d50", .94), ((a2, b2), 1.92, "6b3f55", .97)):
                w.pane(a, b, y+.4, 5.0, z, GLAZE, SHOP, seed)
                w.poly(((a-.1, 4.2, 1.75), (b+.1, 4.2, 1.75), (b+.1, 5.15, .05), (a-.1, 5.15, .05)), mix(trim, SILL, .42))
            w.pane(a0-1, b3+1, 15.7, 16.1, .1, STEEL)                               # the black shades
            w.pane(a0-1, b3+1, 9.75, 11.6, .1, mix(STONES, "a5c8ca", .55))          # floor and glass rail of the terraces
            w.pane(a4-1, b5+1, 9.9, 11.35, .1, mix(STONES, BRICKS, .4))
            w.pane(a0, b0, FOOT, 6.6, 0, STONES, STONE)
            w.pane(a1-1, b3+1, 4.7, 6.56, 0, mix(STONES, BRICKS, .25), STONE)
            w.poly(((a1-1, FOOT, 0), (b3+1, FOOT, 0), (b3+1, 1.5, 0), (a1-1, 3.1, 0)), STONES, STONE)
            w.pane(a4-1, b5+1, FOOT, 9.95, 0, mix(STONES, DUSK, .14), STONE)
        elif name == "west":
            order = west_first
            tiles(w, "second floor", panes, [(a, b, 1) for a, b in order], [(11.2, 15.75)], z, .4)
            w.pane(-.1, W+.1, 9.4, 11.2, .0, mix(BRICKS, STONES, .35), BRICK)
            w.pane(-.1, W+.1, FOOT, 6.3, .0, STONES)
            for k, (a, b) in enumerate(bays):
                y = ground(name, (marks[2*k+1]+marks[2*k+2])/2)
                if k == 2:                      # the lobby is one tall window
                    w.pane(a+.5, b-.5, y, 15.2, .15, "35566a", WINDOW, .35)
                    continue
                w.pane(a, b, y+.4, y+3.6, .1, GLAZE, SHOP, (.19+.17*k)*7 % 1)
                w.pane(a, b, y+3.45, y+4.15, .4, ("2f5d50", "7a3d3f", None, "2f5872", mix("d98a86", "fff3df", .5))[k])
                if k == 0:
                    w.pane(-.1, W+.1, 8.6, 9.5, -.05, BRICKS, BRICK)
        elif name == "rear":
            w.pane(-.1, W+.1, FOOT, PLAZA+.45, .3, STONES, STONE)
            w.pane(-.1, W+.1, 14.3, 16.1, .05, mix(BRICKS, "3f5a5e", .4), BRICK)
            w.pane(.3, W-.3, PLAZA+.4, 14.5, z, GLAZE, SHOP, .2)
        else:
            w.pane(-.1, W+.1, FOOT, 16.1, 0, BRICKS, BRICK)
    ring(m, outside(RING_BASE), [(24.95, .20), (25.15, .54), (CAP, .54), (CAP, -.32)], STONES)


def far_middle(m, near):
    grids = dict(front=FRONT_MID, rear=FRONT_MID, west=WEST_MID, east=EAST_MID)
    y0, y1 = CAP, BAND[0]
    y, h = BAND
    rows = [(y0+(y1-y0)*k/FLOORS, y0+(y1-y0)*(k+1)/FLOORS) for k in range(FLOORS)]
    for name, w in walls(m, RING_MID).items():
        W, bays = w.width, []
        for bay in grids[name]:
            kind, (a, b) = bay[0], w.span(bay[1], bay[2])
            if kind == "glass":
                bays.append((a, b, 2 if name == "front" and b-a > 4 else 1))
            elif kind == "grey":
                w.pane(a, b, y0-.3, h+.35, .42, LAVENDER)
            else:
                w.pane(a-(0 if a > 1 else .12), b+(0 if b < W-1 else .12), y0-.3, y1+.05, .12, IVORY)
            if kind != "glass" and name in ("front", "west"):
                glow(w, (a+b)/2, y0+.1, .58*(b-a), 8.8, .8 if kind == "grey" else .5, LAVENDER if kind == "grey" else IVORY)
        tiles(w, name, near.glass[name], sorted(bays), rows, -.30, .7)
        a, b = w.span(C0, C1) if name in ("front", "rear") else w.span(D0, D1)
        for p, q in ((-.22, a), (b, W+.22)):
            w.pane(p, q, y, h-.3, .22, PORCELAIN)
        for p, q in ((0, a), (b, W)) if name in ("front", "west") else ((0, W),):
            w.pane(p, q, h-.62, h-.45, .55, PORCELAIN, NEON)
        w.pane(a+1.9, b-1.9, y, h-1.3 if name in ("front", "west") else h, .20, LAVENDER)
        if name in ("front", "west"):
            w.pane(a+1.9, b-1.9, h-1.3, h, .10, "afd1d4")
        if name in ("front", "west"):
            far_balcony(w, a+.5, b-.5)
            p, q = w.span(C1, 50.8) if name == "front" else w.span(0, D0)
            blockletters(w, "FALLS TOWER", (p+q)/2, y+.62, .55, min(q-p-2.2, 13.6), 1.62)
    ring(m, outside(RING_MID), [(h-.36, .46), (h, .46), (h, -.35), (MID, -.35)], PORCELAIN)


def far_balcony(w, a, b):
    y, out, wall, thick = 37.95, 3.0, .42, .74
    w.box(a, b, y-thick, y, wall, out, STEEL)
    for x in (a+.4, b-.4):
        w.poly(((x-.2, y, out-.1), (x+.2, y, out-.1), (x+.2, y+4.3, wall), (x-.2, y+4.3, wall)), STEEL2)
        w.poly(((x-.2, y-5.2, wall), (x+.2, y-5.2, wall), (x+.2, y-.6, out-.1), (x-.2, y-.6, out-.1)), STEEL2)


def far_top(m, near):
    grids = dict(front=FRONT_TOP, rear=FRONT_TOP, west=SIDE_TOP, east=EAST_TOP)
    for name, w in walls(m, RING_TOP).items():
        W, bays, panes, front = w.width, [], near.glass["top " + name], name in ("front", "rear")
        for bay in grids[name]:
            kind, (a, b) = bay[0], w.span(bay[1], bay[2])
            if kind == "bay":
                n = 2 if name == "front" else 1
                c = (a+b)/2
                split = name == "west"
                bays += [(a, c-.42, 1), (c+.42, b, 1)] if split else [(a, b, n)]
                if split:
                    w.pane(c-.42, c+.42, MID, FRIEZE, .10, IVORY)
            elif kind == "loggia":
                c, lo = (a+b)/2, ROWS[1][0]-.1
                w.pane(a, b, MID, lo, .10, LAVENDER)
                for p, q in ((a, a+1.55), (c-.275, c+.275), (b-1.55, b)):
                    w.pane(p, q, lo, FRIEZE, .12, LAVENDER)
                for k in range(1, 6):
                    y, h = ROWS[k][0]-.1, ROWS[k][1]+.08
                    _, lit = mean(panes, a, b, y, h)
                    w.pane(a, b, y, h+.5, -.55, "4c6a7a", WINDOW, .35 if lit else .9)
                    if name == "west":
                        w.pane(a, b, y+.1, y+1.05, .02, "9fc2ca")
            elif kind != "centre":
                w.pane(a-(0 if a > 1 else .12), b+(0 if b < W-1 else .12), MID, FRIEZE, .12, IVORY)
                if name in ("front", "west"):
                    glow(w, (a+b)/2, MID+.5, .5*(b-a), 6.4, .45, IVORY)
        bays.sort()
        if front:           # the grey bay stands in the middle: two sheets of glass
            c = w.span(C0, C1)
            groups = [[p for p in bays if p[1] < c[0]+1], [p for p in bays if p[0] > c[1]-1]]
        else:
            c = w.span(D0, D1)
            groups = [[p for p in bays if p[1] < c[0]+1], [p for p in bays if p[0] > c[1]-1]]
        for i, g in enumerate(groups):
            tiles(w, "top %s %d" % (name, i), panes, g, ROWS, -.45, .5)
        for k in range(1, 6):
            w.pane(-.05, W+.05, ROWS[k-1][1], ROWS[k][0], .04, IVORY)
        w.pane(-.12, W+.12, ROWS[-1][1], CORNICE-.7, .12, IVORY)
        w.pane(0, W, CORNICE-1.22, CORNICE-1.02, .45, PORCELAIN, NEON)
        if front:
            far_centre(m, name, near)
    ring(m, outside(RING_TOP), [(CORNICE-.98, .12), (CORNICE-.5, .80), (CORNICE, .80), (CORNICE, -.45), (TOP, -.45)], PORCELAIN)


def far_centre(m, name, near):
    front, k = name == "front", (39.20-40.94)/(50.8-5.59)
    line = (lambda u: 40.94+(u-5.59)*k) if front else (lambda u: 7.89)
    out = 1.34 if front else -1.53
    ends = [(C0, line(C0)+out), (C1, line(C1)+out)]
    w = Wall(m, ends[0], ends[1]) if front else Wall(m, ends[1], ends[0])
    W, side = w.width, 1.95
    y0, y1 = ROWS[1][0]-.05, ROWS[-1][1]+.05
    w.pane(-.05, W+.05, MID, CROWN-.5, .05, LAVENDER)
    if front:
        for x in (side/2, W-side/2):
            glow(w, x, MID+.5, .8, 7.4, .45, LAVENDER)
    tiles(w, "centre " + name, near.glass["centre " + name], [(side, W-side, 1)],
          [(y0+(y1-y0)*i/5, y0+(y1-y0)*(i+1)/5) for i in range(5)], .35, 0.)
    s = 1 if front else -1
    for i in (0, 1):            # the short returns
        p, inner = ends[i], (ends[i][0], line(ends[i][0]) - s*.6)
        f = Wall(m, inner, p) if (i == 0) == front else Wall(m, p, inner)
        f.pane(-.0, f.width+.1, MID, CORNICE-.4, .05, LAVENDER)
    box = [ends[0], ends[1], (C1, ends[1][1]-s*2.3), (C0, ends[0][1]-s*2.3)]
    if not front:
        box = [box[1], box[0], box[3], box[2]]
    ring(m, box, [(CORNICE-.5, .05), (CROWN-.5, .05)], LAVENDER, skip=(0,))
    ring(m, box, [(CROWN-.5, .5), (CROWN, .5)], LILAC)
    w.pane(-.05, W+.05, CROWN-1.66, CROWN-1.46, .45, LAVENDER, NEON)
    x = .5
    slab(m, [(C0-x, ends[0][1]+s*x), (C1+x, ends[1][1]+s*x), (C1+x, box[2 if front else 3][1]-s*x), (C0-x, box[3 if front else 2][1]-s*x)], CROWN, LAVENDER)


def hull():
    """Plain boxes for riders, gliders and landings: the three tiers, closed below."""
    m = Mesh()
    for corners, y, h in ((RING_BASE, FOOT, BASE), (RING_MID, BASE-.5, MID), (RING_TOP, MID-.5, TOP)):
        for w in walls(m, corners).values():
            w.pane(0, w.width, y, h, 0, IVORY)
        slab(m, corners, h, IVORY)
    k = (39.20-40.94)/(50.8-5.59)
    for v0, v1, u in ((lambda u: 40.94+(u-5.59)*k+1.34, 38., 0), (lambda u: 6.36, 9., 0)):
        c = [(C0, v0(C0)), (C1, v0(C1)), (C1, v1), (C0, v1)]
        for i in range(4):
            (a, b), (p, q) = plan(*c[i]), plan(*c[(i+1) % 4])
            raw(m, ((a, MID-.5, b), (p, MID-.5, q), (p, CROWN, q), (a, CROWN, b)), IVORY)
        slab(m, c, CROWN, IVORY)
    return m


def build():
    m = Mesh()
    base(m)
    middle(m)
    white_band(m)
    mid = walls(m, RING_MID)
    for name in ("front", "west"):
        a, b = mid[name].span(C0, C1) if name == "front" else mid[name].span(D0, D1)
        balcony(mid[name], a+.5, b-.5)
    a, b = mid["front"].span(C1, 50.8)
    sign(mid["front"], a, b)
    a, b = mid["west"].span(0, D0)
    sign(mid["west"], a, b)
    top(m)
    roofs(m)
    return m


def save(path, meshes):
    OUT.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    glb.write(tmp, meshes, "falls_tower")
    tmp.replace(path)


def main():
    body = hull().pack("falls_tower_hull-colonly")
    body["collision_only"] = True
    m = build()
    save(OUT / "falls_tower.glb", [m.pack("falls_tower"), body])
    print("falls_tower", len(m), "triangles")
    low = far(m)
    save(OUT / "falls_tower_lod1.glb", [low.pack("falls_tower")])
    print("falls_tower_lod1", len(low), "triangles")


if __name__ == "__main__":
    main()
