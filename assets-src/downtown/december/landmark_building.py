#!/usr/bin/env python3
"""The Daniel, 301 North Main Street: the tallest tower downtown (1966, 305 ft).

A slim slab of white Georgia marble and honey coloured precast, a blank core
behind it and a six storey garage. Everything is measured in metres in the
frame of the City's block dt_p0283_m1028 (x east, y up, z south; zero is the
block's catalogue position). Heights and rhythm come from photographs taken at
College and Main, straightened with the City's corners; see REPORT.md.

    python3 assets-src/downtown/december/landmark_building.py [OUT_DIR]

writes landmark_building.glb (near) and landmark_building_lod1.glb (far, the
same code with low=True). Same input, same bytes.
"""
import math
import random
import sys
from pathlib import Path

import numpy as np
from shapely import Polygon, constrained_delaunay_triangles

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
import glb                                                          # noqa: E402
import historic as kit                                              # noqa: E402
from historic import (PAINT, STONE, SHOP, WINDOW, LAMP, METAL, FLUTE, BOOKS,  # noqa: E402
                      OFFICE, BRONZE, CREAM, shade)


class Mesh:
    """One surface: position, normal, sRGB tint, UV, UV2 (finish / 16, room)."""

    def __init__(self):
        self.pos, self.nrm, self.col, self.uv, self.uv2, self.idx = ([] for _ in range(6))
        self.marks = [("", 0)]

    def add(self, verts, normals, colours, kind=PAINT, room=0., uv=None, faces=None):
        n = len(self.pos)
        self.pos.extend(verts)
        self.nrm.extend(normals)
        self.col.extend(colours)
        self.uv.extend(uv if uv is not None else [(.5, .5)] * len(verts))
        self.uv2.extend([(kind / 16., room)] * len(verts))
        for f in faces:
            self.idx.extend(n + i for i in f)

    def mark(self, name):
        self.marks.append((name, len(self.idx) // 3))

    def arrays(self, name):
        return {"name": name, "pos": np.array(self.pos, np.float32), "nrm": np.array(self.nrm, np.float32),
                "col": np.array(self.col, np.float32), "uv": np.array(self.uv, np.float32),
                "uv2": np.array(self.uv2, np.float32), "idx": np.array(self.idx, np.uint32)}

    def table(self):
        return ", ".join("%s %d" % (b[0], b[1] - a[1]) for a, b in zip(self.marks, self.marks[1:]))


def normal(p, q, r):
    n = np.cross(np.subtract(q, p), np.subtract(r, p))
    size = np.linalg.norm(n)
    return None if size < 1e-9 else tuple(n / size)


class Wall(kit.Face):
    """A wall seen from the street: x from its left end, y up, offset outwards.

    `tone` paints soft shading by height, so walls grow a little deeper and
    warmer towards the pavement. `light` may hold one value per corner."""

    def __init__(self, mesh, left, right, tone=None):
        super().__init__(mesh, right, left, (0., 0., 0.))
        self.tone = tone

    def poly(self, pts, colour, kind=PAINT, room=0., light=1., mapping=None):
        verts = [self.point(*p) for p in pts]
        n = normal(*verts[:3]) or (normal(verts[0], *verts[2:4]) if len(verts) > 3 else None)
        if n is None:
            return
        light = list(light) if isinstance(light, (tuple, list)) else [light] * len(pts)
        if self.tone is not None and kind in (PAINT, STONE, METAL, FLUTE):
            light = [v * self.tone(p[1]) for v, p in zip(light, verts)]
        self.mesh.add(verts, [n] * len(pts), [shade(colour, round(v, 3)) for v in light], kind, room,
                      list(mapping if mapping is not None else kit.CORNERS[:len(pts)]),
                      [(0, 1, 2), (0, 2, 3)] if len(pts) == 4 else [(0, 1, 2)])

    def pane(self, a, b, y, h, z, colour, kind=PAINT, room=0., light=1.):
        self.poly(((a, y, z), (b, y, z), (b, h, z), (a, h, z)), colour, kind, room, light)

    def flat(self, a, b, y, z0, z1, colour, light=1., up=True, kind=PAINT):
        """A level surface between two offsets: a ledge from above or a soffit."""
        if up:
            self.poly(((a, y, z1), (b, y, z1), (b, y, z0), (a, y, z0)), colour, kind, light=light)
        else:
            self.poly(((a, y, z0), (b, y, z0), (b, y, z1), (a, y, z1)), colour, kind, light=light)

    def side(self, x, y, h, z0, z1, colour, right=True, light=.9, kind=PAINT):
        """The flank of a pier: right=True looks towards larger x."""
        if right:
            self.poly(((x, y, z1), (x, y, z0), (x, h, z0), (x, h, z1)), colour, kind, light=light)
        else:
            self.poly(((x, y, z0), (x, y, z1), (x, h, z1), (x, h, z0)), colour, kind, light=light)

    def pier(self, a, b, y, h, z0, z1, colour, light=1., left=True, right=True, flank=.9, kind=PAINT):
        self.poly(((a, y, z1), (b, y, z1), (b, h, z1), (a, h, z1)), colour, kind, light=light)
        lo, hi = (light[0], light[2]) if isinstance(light, (tuple, list)) else (light, light)
        edge = (lo * flank, lo * flank, hi * flank, hi * flank)
        if right:
            self.side(b, y, h, z0, z1, colour, True, edge, kind)
        if left:
            self.side(a, y, h, z0, z1, colour, False, edge, kind)

    def block(self, a, b, y, h, z0, z1, colour, light=1., bottom=False, top=1.08, kind=PAINT):
        """A free standing box: five faces, or six with its underside."""
        self.pier(a, b, y, h, z0, z1, colour, light, kind=kind, flank=.9)
        self.poly(((b, y, z0), (a, y, z0), (a, h, z0), (b, h, z0)), colour, kind, light=.88)
        self.flat(a, b, h, z0, z1, colour, top)
        if bottom:
            self.flat(a, b, y, z0, z1, colour, .62, up=False)


def ground(mesh, ring, y, colour, light=1., kind=PAINT, room=0.):
    """A level roof or floor inside a ring of (x, z)."""
    for t in constrained_delaunay_triangles(Polygon(ring)).geoms:
        pts = [(x, y, z) for x, z in t.exterior.coords[:3]]
        if normal(*pts)[1] < 0:
            pts.reverse()
        mesh.add(pts, [(0., 1., 0.)] * 3, [shade(colour, light)] * 3, kind, room, faces=[(0, 1, 2)])


GOLD = (1 + 5 ** .5) / 2
ICO = np.array([(-1, GOLD, 0), (1, GOLD, 0), (-1, -GOLD, 0), (1, -GOLD, 0), (0, -1, GOLD), (0, 1, GOLD), (0, -1, -GOLD),
                (0, 1, -GOLD), (GOLD, 0, -1), (GOLD, 0, 1), (-GOLD, 0, -1), (-GOLD, 0, 1)]) / math.hypot(1, GOLD)
ICO_FACES = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
             (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]


def bush(mesh, x, y, z, size, tall, colour, turn=0., n=7):
    """A clipped, slightly lumpy dome. Its corners are shared, so the light rolls over it."""
    pts, norms = [], []
    for j, (up, r) in enumerate(((-.38, .90), (.26, 1.), (.76, .68))):
        for i in range(n):
            t = turn + math.tau * (i + .5 * (j % 2)) / n
            lump = 1. + .075 * math.sin(3.1 * i + 2.3 * j + 5. * turn)
            pts.append((x + size * r * lump * math.cos(t), y + tall * up * (.5 + .5 * lump), z + size * r * lump * math.sin(t)))
            flat = math.sqrt(1. - up * up)
            norms.append((flat * math.cos(t), up, flat * math.sin(t)))
    pts.append((x, y + tall * 1.02, z))
    norms.append((0., 1., 0.))
    faces = [(j * n + i, (j + 1) * n + (i + k) % n, j * n + (i + 1) % n) for j, k in ((0, 0), (1, 1)) for i in range(n)]
    faces += [((j + 1) * n + i, (j + 1) * n + (i + 1) % n, j * n + (i + q) % n) for j, q in ((0, 1), (1, 0)) for i in range(n)]
    faces += [(2 * n + i, 3 * n, 2 * n + (i + 1) % n) for i in range(n)]
    good = []
    for a, b, c in faces:                                # every face looks away from the middle
        out = np.cross(np.subtract(pts[b], pts[a]), np.subtract(pts[c], pts[a]))
        mid = np.mean([pts[a], pts[b], pts[c]], axis=0) - (x, y, z)
        good.append((a, b, c) if float(out @ mid) > 0 else (a, c, b))
    mesh.add(pts, norms, [shade(colour, .72 + .32 * (v[1] + .4) / 1.4) for v in norms], faces=good)


def shrub(mesh, x, y, z, size, tall, colour, turn=0.):
    """A small round form for far corners and pots: twelve shared corners."""
    c, s = math.cos(turn), math.sin(turn)
    pts = [(p[0] * c - p[2] * s, p[1], p[0] * s + p[2] * c) for p in ICO]
    mesh.add([(x + p[0] * size, y + p[1] * tall, z + p[2] * size) for p in pts], pts,
             [shade(colour, .74 + .30 * (p[1] + 1) / 2) for p in pts], faces=ICO_FACES)


def flowers(mesh, spots, colours, size=.17):
    """Little tufts of winter pansies: four leaning petals round a point."""
    for i, (x, y, z) in enumerate(spots):
        t = i * 1.7
        rim = [(x + size * math.cos(t + k * math.pi / 2), y - .02, z + size * math.sin(t + k * math.pi / 2)) for k in range(4)]
        verts = rim + [(x, y + size * .85, z)]
        norms = [(math.cos(t + k * math.pi / 2) * .8, .6, math.sin(t + k * math.pi / 2) * .8) for k in range(4)] + [(0., 1., 0.)]
        c = colours[i % len(colours)]
        mesh.add(verts, norms, [shade(c, .80)] * 4 + [shade(c, 1.06)], faces=[(k, 4, (k + 1) % 4) for k in range(4)])


def body(name, ring, y, h):
    """An invisible solid (-colonly) for things that stand outside the City's hull."""
    if Polygon(ring).exterior.is_ccw:                      # x east, z south: this order faces outwards
        ring = ring[::-1]
    n = len(ring)
    pts = [(x, v, z) for v in (y, h) for x, z in ring]
    idx = [k for i in range(n) for k in (i, (i + 1) % n, n + (i + 1) % n, i, n + (i + 1) % n, n + i)]
    idx += [k for i in range(1, n - 1) for k in (n, n + i, n + i + 1)]
    return {"name": name + "-colonly", "pos": np.array(pts, np.float32), "idx": np.array(idx, np.uint32), "collision_only": True}


def box_body(name, w, a, b, y, h, z0, z1):
    return body(name, [w.point(x, 0., z)[::2] for x, z in ((a, z0), (b, z0), (b, z1), (a, z1))], y, h)


# ------------------------------------------------------------------ palette
MARBLE = "fff4e2"      # white Georgia marble in warm light
MARBLE_LOW = "f7e5cd"
TAN = ("d6b184", "cda878", "ddbb90", "d1ac7d")   # precast fins, never two alike in a row
TAN_SILL = "e9cb9e"
TAN_CROWN = "cea97b"
HONEY = ("e9c798", "e4c090", "edcea2", "e7c494")  # the blank core
SHADOW = "6a5460"      # plum recess between the marble panels
SHADE_TAN = "a98262"
GLASS = "2a3543"       # deep set office glass; lit rooms use OFFICE
PODIUM = ("f5dfbf", "f0d6b1", "f8e4c5")
ROOF = "dcc19c"
ROOF_LIGHT = "e6d0ae"
PLUM = "57465c"
PLATE = "3b2f40"
BROWNISH = "7d5b52"
TEAL = "1f6a6e"        # ribbed tiles of the lobby bar
TEAL_GLASS = "4d8783"  # shades in the tall ground floor windows
WOOD = "b1703f"
WOOD_DARK = "8c5330"
BRASS = "e8b25c"
TERRACOTTA = "b0523c"
CONCRETE = "d9c8b2"
LEAF = ("6f8a4a", "7f9a52", "5d7a48", "8aa257")
BLOOMS = ("e0785a", "f7e3b8", "e9b44c", "c65f6e", "f7e3b8")

# ---------------------------------------------------- the City's own corners
NW, NE, SE, SW = (38.25, -4.78), (55.84, 4.47), (34.83, 44.48), (17.24, 35.23)
CORE = ((21.23, -.88), (32.03, 4.84), (21.78, 24.31), (10.95, 18.55))         # NW NE SE SW
POD_E, POD_N, POD_W, POD_S = (40.53, -22.22), (-19.18, -53.63), (-55.19, 14.75), (4.48, 46.16)
STREET = 6.6           # the City's level ground round the tower
TOP = 99.70

# ------------------------------------------- the slab, read from the photograph
ROWS = 18
FIRST = 20.58          # underside of the lowest precast row
PITCH = 3.991          # one storey
UNIT = 2.75            # precast window unit; the marble band above is 1.24 m
CROWN = FIRST + ROWS * PITCH - .72
PANEL_TOP, PANEL_LOW = 19.35, 14.05
LINTEL = 13.3
FIN = -.10             # front of the fins, inside the City's wall line
BACK = -.52


def tower_tone(y):
    t = min(1., max(0., (y - STREET) / 93.))
    return (.945 + .075 * t) * (1. - .15 * math.exp(-max(0., y - STREET) / 1.2))


class Bay:
    """A stretch of slab wall. Ends at true corners follow the offset, so the
    planes of two faces always meet."""

    def __init__(self, wall, x0, x1, first, count, pitch, corners, name):
        self.w, self.x0, self.x1, self.first, self.count, self.pitch = wall, x0, x1, first, count, pitch
        self.left, self.right = corners
        self.name = name
        # beside the core nobody can see the flanks that look towards it
        self.flank_left = name != "wnw" or self.left
        self.flank_right = name != "wnw" or self.right

    def lo(self, z):
        return self.x0 - (z if self.left else 0.)

    def hi(self, z):
        return self.x1 + (z if self.right else 0.)

    def strip(self, y, h, z, colour, kind=PAINT, room=0., light=1., top=None):
        """A band along the whole stretch; `top` leans its upper edge."""
        u = z if top is None else top
        self.w.poly(((self.lo(z), y, z), (self.hi(z), y, z), (self.hi(u), h, u), (self.lo(u), h, u)),
                    colour, kind, room, light)

    def ledge(self, y, z0, z1, colour, light=1., up=True):
        a, b, c, d = self.lo(z0), self.hi(z0), self.lo(z1), self.hi(z1)
        pts = ((c, y, z1), (d, y, z1), (b, y, z0), (a, y, z0)) if up else ((a, y, z0), (b, y, z0), (d, y, z1), (c, y, z1))
        self.w.poly(pts, colour, light=light)

    def lines(self):
        """Fin axes with the span of each fin; the corner fins reach the corner."""
        for k in range(self.first, self.first + self.count + 1):
            x = k * self.pitch
            half = .205 * self.pitch
            a, b = x - half, x + half
            end_l = self.left and k == self.first
            end_r = self.right and k == self.first + self.count
            yield k, x, a, b, end_l, end_r


def lit_windows(bays):
    """Which offices still have a light on. Whole runs of rooms on some floors,
    single desks on others, as in the 2013 night photograph."""
    rng = random.Random(1966)
    busy = {16: .55, 14: .17, 11: .38, 9: .15, 7: .42, 5: .20, 3: .44, 1: .26}
    out = []
    for bay in bays:
        for row in range(ROWS):
            share = busy.get(row, .035)
            k = 0
            while k < bay.count:
                run = rng.randint(2, 5) if share > .15 else 1
                if rng.random() < share * .62:
                    for j in range(k, min(bay.count, k + run)):
                        out.append((bay, row, bay.first + j, round(rng.uniform(.74, .985), 4)))
                k += run
    return out


def slab(m, low):
    walls = {n: Wall(m, a, b, tower_tone) for n, a, b in
             (("ssw", SW, SE), ("ese", SE, NE), ("nne", NE, NW), ("wnw", NW, SW))}
    short, long_ = walls["ssw"].width, walls["ese"].width
    # The real walls hold 15 and 36 windows. Twelve and thirty keep the bays of
    # the colonnade (three by four, six by five) and read as well from a bicycle.
    ps, pl = short / 12, long_ / 30
    bays = [Bay(walls["ssw"], 0, short, 0, 12, ps, (True, True), "ssw"),
            Bay(walls["ese"], 0, long_, 0, 30, pl, (True, True), "ese"),
            Bay(walls["nne"], 0, short, 0, 12, ps, (True, True), "nne"),
            Bay(walls["wnw"], 0, 7 * pl, 0, 7, pl, (True, False), "wnw"),
            Bay(walls["wnw"], 23 * pl, long_, 23, 7, pl, (False, True), "wnw")]
    lit = lit_windows(bays)
    (slab_far if low else slab_near)(m, bays, lit)
    m.mark("rows")
    (crown_far if low else crown)(m, bays)
    m.mark("crown")
    base(m, bays, low)
    m.mark("marble base")
    return walls, bays


def slab_near(m, bays, lit):
    rng = random.Random(305)
    for b in bays:
        w = b.w
        # dark recess lines between the marble panels, one line per fin: they
        # stand inside the fins and only show where the fins stop.
        for k, x, a, c, el, er in b.lines() if b.name != "wnw" else ():
            d = .165 * b.pitch
            p, q = (x + .33, x + d * 2) if el else (x - d * 2, x - .33) if er else (x - d, x + d)
            w.poly(((p, FIRST - .9, -.18), (q, FIRST - .9, -.18), (q, CROWN, -.18), (p, CROWN, -.18)), SHADOW,
                   light=(.95, .95, 1.1, 1.1))
        for r in range(ROWS):
            y = FIRST + r * PITCH
            h = y + UNIT
            nxt = y + PITCH if r < ROWS - 1 else CROWN
            full = b.name != "wnw" or r < 4              # the side over the garage roof is simpler high up
            b.strip(y + .15 if full else y, h - .24, BACK, GLASS, METAL, light=rng.uniform(.9, 1.1))
            b.strip(h - .26, h, -.31, TAN[1], light=.93)
            if full:
                b.strip(y, y + .19, -.19, TAN_SILL)
                b.ledge(y + .19, BACK, -.19, TAN_SILL, 1.05)
                b.ledge(y, -.22, FIN, TAN[0], .60, up=False)
                b.ledge(h, -.26, FIN, TAN_SILL, 1.07)
            b.strip(h, nxt, -.24, MARBLE, light=(1.02, 1.02, .94, .94), top=-.20)
            for k, x, a, c, el, er in b.lines():
                tint = rng.choice(TAN)
                v = rng.uniform(.975, 1.03)
                a = -FIN if el else a
                c = (b.x1 + FIN) if er else c
                w.pier(a, c, y, h, BACK, FIN, tint, (v * .96, v * .96, v * 1.03, v * 1.03),
                       full and not el and b.flank_left, full and not er and b.flank_right, .93)
    for b, r, k, seed in lit:
        y = FIRST + r * PITCH
        x = (k + .5) * b.pitch
        half = b.pitch * .295 + .02
        b.w.pane(x - half, x + half, y + .19, y + UNIT - .26, BACK + .03, GLASS, OFFICE, seed)


def slab_far(m, bays, lit):
    for b in bays:
        w = b.w
        b.strip(FIRST, CROWN, FIN - .05, TAN[0], light=(.96, .96, 1.03, 1.03))
        for k in range(b.first, b.first + b.count):
            x = (k + .5) * b.pitch
            d = .27 * b.pitch
            w.poly(((x - d, FIRST, FIN - .02), (x + d, FIRST, FIN - .02), (x + d, CROWN, FIN - .02), (x - d, CROWN, FIN - .02)),
                   GLASS, METAL)
        for r in range(ROWS):
            h = FIRST + r * PITCH + UNIT
            b.strip(h, FIRST + (r + 1) * PITCH if r < ROWS - 1 else CROWN, FIN, "e2d1ba")
    for b, r, k, seed in lit:
        y = FIRST + r * PITCH
        x = (k + .5) * b.pitch
        d = .29 * b.pitch
        b.w.pane(x - d, x + d, y + .19, y + UNIT - .2, FIN + .02, GLASS, OFFICE, seed)


def crown(m, bays):
    """Two storeys of close ribs, a white post on each corner, a fine rail on top."""
    rng = random.Random(1967)
    top = TOP + .22
    for b in bays:
        w = b.w
        b.ledge(CROWN, -.42, .0, TAN_CROWN, .58, up=False)
        b.strip(CROWN, top, -.42, TAN_CROWN, light=(.66, .66, .80, .80))
        for i in range(2 * b.count + 1):
            x = b.x0 + i * b.pitch / 2
            if (b.left and i == 0) or (b.right and i == 2 * b.count):
                continue
            v = rng.uniform(.97, 1.03)
            side = b.name != "wnw"
            w.pier(x - .115, x + .115, CROWN, top, -.42, .0, TAN_CROWN, (v * .95, v * .95, v * 1.05, v * 1.05), side, side, .92)
        if b.name == "ssw":                     # five groups of dark louvres
            for g in range(5):
                a = 1.75 + g * 3.5
                w.pane(a, a + 2.45, CROWN + 1.0, CROWN + 4.6, -.39, PLUM)
        b.strip(top, top + .09, .03, TAN_SILL)
        b.ledge(top + .09, -.46, .03, TAN_SILL, 1.06)
        b.ledge(top, -.42, .03, TAN_CROWN, .62, up=False)
        b.w.poly(((b.hi(-.46), TOP - .28, -.46), (b.lo(-.46), TOP - .28, -.46), (b.lo(-.46), top + .09, -.46), (b.hi(-.46), top + .09, -.46)),
                 TAN_CROWN, light=.86)
        if b.left:
            w.pier(.0, .40, CROWN, top + .16, -.4, .05, MARBLE, 1., False, True)
            w.flat(-.05, .40, top + .16, -.4, .05, MARBLE, 1.05)
        if b.right:
            w.pier(b.x1 - .40, b.x1, CROWN, top + .16, -.4, .05, MARBLE, 1., True, False)
            w.flat(b.x1 - .40, b.x1 + .05, top + .16, -.4, .05, MARBLE, 1.05)


def crown_far(m, bays):
    top = TOP + .31
    for b in bays:
        w = b.w
        b.strip(CROWN, top, .0, TAN_CROWN, light=(.95, .95, 1.03, 1.03))
        b.ledge(top, -.46, .0, TAN_SILL, 1.05)
        b.w.poly(((b.hi(-.46), TOP - .28, -.46), (b.lo(-.46), TOP - .28, -.46), (b.lo(-.46), top, -.46), (b.hi(-.46), top, -.46)),
                 TAN_CROWN, light=.86)
        for i in range(b.count):
            x = b.x0 + (i + .5) * b.pitch
            w.poly(((x - .16, CROWN, .02), (x + .16, CROWN, .02), (x + .16, top - .1, .02), (x - .16, top - .1, .02)), SHADE_TAN)
        if b.name == "ssw":
            for g in range(5):
                a = 1.75 + g * 3.5
                w.pane(a, a + 2.45, CROWN + 1.0, CROWN + 4.6, .04, PLUM)


def base(m, bays, low):
    """The marble skirt: it swells out below the lowest row and parts into tall
    hanging panels with slot windows between them."""
    rng = random.Random(20)
    line = [(FIRST, -.24), (FIRST - .45, -.22), (FIRST - .80, -.13), (FIRST - 1.06, .02), (PANEL_TOP, .18)]
    if low:
        line = [line[0], line[2], line[-1]]
    for b in bays:
        w = b.w
        # one smooth sheet: the corners are shared so the light rolls over it
        verts, norms, cols = [], [], []
        for i, (y, z) in enumerate(line):
            p, q = line[max(0, i - 1)], line[min(len(line) - 1, i + 1)]
            up, out = q[1] - p[1], p[0] - q[0]
            size = math.hypot(up, out)
            for x in (b.lo(z), b.hi(z)):
                verts.append(w.point(x, y, z))
                norms.append((-w.dz * out / size, up / size, w.dx * out / size))
                cols.append(shade(MARBLE, (.90, .97, 1.01, 1.04, 1.02)[i if not low else (0, 2, 4)[i]] * tower_tone(y)))
        m.add(verts, norms, cols, faces=[f for i in range(len(line) - 1) for f in ((2 * i, 2 * i + 2, 2 * i + 1), (2 * i + 1, 2 * i + 2, 2 * i + 3))])
        lintel = -.25
        if low:
            b.strip(LINTEL, PANEL_TOP, .18, MARBLE)
            for k in range(b.first, b.first + b.count):
                x = (k + .5) * b.pitch
                w.poly(((x - .2, PANEL_LOW + .5, .2), (x + .2, PANEL_LOW + .5, .2), (x + .2, PANEL_TOP - .1, .2), (x - .2, PANEL_TOP - .1, .2)), GLASS, METAL)
            continue
        b.ledge(PANEL_TOP, -.36, .18, MARBLE_LOW, .60, up=False)
        b.strip(PANEL_LOW + .55, PANEL_TOP, -.34, GLASS, METAL)
        b.strip(LINTEL, PANEL_LOW + .62, lintel, MARBLE_LOW, light=(1., 1., .92, .92))
        b.ledge(PANEL_LOW + .62, -.34, lintel, MARBLE_LOW, 1.03)
        for k, x, a, c, el, er in b.lines():
            v = rng.uniform(.965, 1.02)
            a = -.18 if el else x - .36 * b.pitch
            c = b.x1 + .18 if er else x + .36 * b.pitch
            w.pier(a, c, PANEL_LOW, PANEL_TOP, -.34, .18, MARBLE, (v * .97, v * .97, v, v), not el, not er, .90)
            if b.name != "wnw":
                w.flat(a, c, PANEL_LOW, lintel, .18, MARBLE_LOW, .66, up=False)
        for k in range(b.first, b.first + b.count):
            if rng.random() < .16:
                x = (k + .5) * b.pitch
                w.pane(x - b.pitch * .14, x + b.pitch * .14, PANEL_LOW + .62, PANEL_TOP - .02, -.31, GLASS, OFFICE, round(rng.uniform(.75, .95), 4))


def core(m, low):
    """The blank stair and lift tower: big honey panels, joints wide enough to
    read, one deeper joint where the crown begins."""
    rng = random.Random(7)
    nw, ne, se, sw = CORE
    walls = [Wall(m, sw, se, tower_tone), Wall(m, nw, sw, tower_tone), Wall(m, ne, nw, tower_tone)]
    tiers = [(20.9, CROWN - .14), (CROWN + .16, 99.5)]
    for w, n in zip(walls, (5, 9, 5)):
        if low:
            w.pane(0, w.width, 20.9, 99.5, 0., HONEY[0])
            for i in range(1, n, 2 if n > 5 else 1):
                x = w.width * i / n
                w.poly(((x - .12, 21, .02), (x + .12, 21, .02), (x + .12, 99.4, .02), (x - .12, 99.4, .02)), SHADE_TAN, light=1.12)
            w.pane(0, w.width, CROWN - .15, CROWN + .15, .03, SHADE_TAN)
        else:
            w.pane(.06, w.width - .06, 20.9, 99.4, -.10, SHADE_TAN)
            for y, h in tiers:
                for i in range(n):
                    a, b = w.width * i / n + (.09 if i else 0.), w.width * (i + 1) / n - (.09 if i < n - 1 else 0.)
                    v = rng.uniform(.975, 1.025)
                    w.pier(a, b, y, h, -.10, .0, rng.choice(HONEY), (v * .97, v * .97, v * 1.02, v * 1.02), i > 0, i < n - 1, .8)
                    if h > 99:
                        w.flat(a, b, h, -.10, .0, HONEY[2], 1.05)
        w.flat(0 if low else -.02, w.width, 99.5, -.42, 0., HONEY[2], 1.06)
        w.poly(((w.width, 98.9, -.42), (0, 98.9, -.42), (0, 99.5, -.42), (w.width, 99.5, -.42)), HONEY[1], light=.86)
    ground(m, CORE, 98.98, ROOF)
    # the shadow slot between core and slab, closed 3.3 m in
    for a, b in (((24.30, 21.87), (23.34, 21.35)), ((30.50, 7.72), (31.46, 8.24))):
        s = Wall(m, b, a)
        s.poly(((0, 15., 0), (s.width, 15., 0), (s.width, 99.2, 0), (0, 99.2, 0)), SHADE_TAN, light=.66)
    for p, q in (((21.78, 24.31), (23.34, 21.35)), ((30.50, 7.72), (32.03, 4.84))):   # the core's own flank inside the slot
        s = Wall(m, p, q)
        s.poly(((0, 15., 0), (s.width, 15., 0), (s.width, 99.5, 0), (0, 99.5, 0)), HONEY[1], light=.80)
    w = Wall(m, NW, SW)
    for a, b in ((7 * w.width / 30, 14.9), (30., 23 * w.width / 30)):
        w.poly(((a, 15., -.30), (b, 15., -.30), (b, 99.8, -.30), (a, 99.8, -.30)), SHADE_TAN, light=.70)


# ------------------------------------------------------------- street level
FACE = -.25            # front of the marble columns
PANE = -1.15           # glass line behind them
FLOOR = STREET + .05
RAIL = (8.8, 10.46)    # transoms, from the 2025 plaza photograph


def P(e, s):
    """The site's own axes: e towards Main Street, s towards College Street."""
    return .8848 * e - .4660 * s, .4660 * e + .8848 * s


def glow(w, pts, colour, seed):
    """A wall inside a lit room: dim behind glass by day, warm at night."""
    w.poly(pts, colour, WINDOW, seed, mapping=[(.3, .62)] * len(pts))


# Seeds of a painted room. Below zero the shader keeps part of the light on all day.
CREAM_ROOM, WOOD_ROOM = -.0777, -.0723
DIM_ROOM = .0765        # dark by day, lit at night


def window_bay(m, w, a, b, rng, low, floor=FLOOR):
    """One bay of the tall ground floor: black frames, sky glass on top, a teal
    shade in the middle and a warm room below."""
    third = (b - a) / 3
    if low:
        w.pane(a, b, RAIL[1], LINTEL, PANE, GLASS, OFFICE, .35)
        w.pane(a, b, RAIL[0], RAIL[1], PANE, TEAL_GLASS, METAL)
        w.pane(a, b, floor - .6, RAIL[0], PANE, "6b5a4c", SHOP, .3)
        return
    for i in range(3):
        l, r = a + i * third, a + (i + 1) * third
        w.pane(l, r, RAIL[1], LINTEL, PANE, GLASS, OFFICE, round(rng.uniform(.2, .55), 3))
        w.pane(l, r, RAIL[0], RAIL[1], PANE, TEAL_GLASS, METAL, light=rng.uniform(.88, 1.04))
        w.pane(l, r, floor, RAIL[0], PANE, "6b5a4c", SHOP, round(rng.uniform(.1, .7), 3))
    for i in range(1, 3):
        w.pier(a + i * third - .07, a + i * third + .07, floor, LINTEL, PANE, PANE + .16, kit.BLACK)
    for y in RAIL:
        w.pane(a, b, y - .06, y + .06, PANE + .11, kit.BLACK)
        if y == RAIL[0]:
            w.flat(a, b, y - .06, PANE, PANE + .11, kit.BLACK, .6, up=False)
    w.pane(a, b, floor - .7, floor + .16, PANE + .12, kit.BRONZE)


def colonnade(m, walls, low):
    rng = random.Random(301)
    for name, n in (("ssw", 3), ("ese", 6), ("nne", 3)):
        w = walls[name]
        pitch = w.width / n
        ends = (1.15, w.width - 1.15)
        w.flat(ends[0] if name != "ese" else -FACE, ends[1] if name != "ese" else w.width + FACE, LINTEL, PANE, FACE, MARBLE_LOW, .72, up=False)
        for k in range(n + 1):
            x = k * pitch
            a = -FACE if k == 0 else x - .45
            b = w.width + FACE if k == n else x + .45 if k else 1.15
            if k == n:
                a = w.width - 1.15
            w.pier(a, b, STREET - 1., LINTEL, PANE, FACE, MARBLE, 1., k > 0, k < n, .9)
        for k in range(n):
            a = ends[0] if k == 0 else k * pitch + .45
            b = ends[1] if k == n - 1 else (k + 1) * pitch - .45
            if name == "ese" and k in (2, 3):
                if low:
                    w.pane(a, b, FLOOR - .6, LINTEL, PANE, "d8b48a", SHOP, .12)
                    w.pane(a, b, 9.35, 9.95, PANE + .2, MARBLE)
                continue
            window_bay(m, w, a, b, rng, low)
            if not low:
                for x in (a + (b - a) * .27, a + (b - a) * .73):     # small lamps in the soffit
                    w.poly(((x - .16, LINTEL - .02, PANE + .3), (x + .16, LINTEL - .02, PANE + .3), (x + .16, LINTEL - .02, PANE + .62), (x - .16, LINTEL - .02, PANE + .62)), CREAM, LAMP)


def lobby(m, w):
    """The two entrance bays stand open to the 2025 lobby: cream marble, two
    brass arches full of bottles, a teal ribbed bar with small lamps, brass
    frames hanging from a lit ceiling, plum chairs."""
    pitch = w.width / 6
    a, b = 2 * pitch + .45, 4 * pitch - .45
    mid, deep = 3 * pitch, -6.7
    top = LINTEL - .06
    # room
    w.flat(a - .45, b + .45, FLOOR, deep, PANE + .1, WOOD, .92)
    w.flat(a - .45, b + .45, FLOOR + .01, -2.6, -2.1, MARBLE, 1.)
    w.flat(mid - 5.2, mid + 5.2, FLOOR + .015, -4.1, -2.75, PLUM, 1.05)
    w.flat(a - .45, b + .45, top, deep, PANE, MARBLE_LOW, .9, up=False)
    for z0, z1, l, r in ((-5.6, -5.42, mid - 5.4, mid + 5.4), (-2.2, -2.02, mid - 5.4, mid + 5.4)):
        w.poly(((l, top - .03, z0), (r, top - .03, z0), (r, top - .03, z1), (l, top - .03, z1)), CREAM, LAMP)
    for x in (mid - 5.4, mid + 5.22):
        w.poly(((x, top - .03, -5.6), (x + .18, top - .03, -5.6), (x + .18, top - .03, -2.02), (x, top - .03, -2.02)), CREAM, LAMP)
    half = 4.55
    glow(w, ((mid - half, FLOOR, deep), (mid + half, FLOOR, deep), (mid + half, top, deep), (mid - half, top, deep)), MARBLE, CREAM_ROOM)
    for side in (-1, 1):
        l, r = sorted((mid + side * half, side * (b + .45 - mid) + mid))
        w.poly(((l, FLOOR + 2.7, deep), (r, FLOOR + 2.7, deep), (r, FLOOR + 4.6, deep), (l, FLOOR + 4.6, deep)), WOOD_DARK, FLUTE)
        w.pane(l, r, FLOOR + 4.6, top, deep, GLASS, OFFICE, .8)
        glow(w, ((l, FLOOR, deep), (r, FLOOR, deep), (r, FLOOR + 2.7, deep), (l, FLOOR + 2.7, deep)), "f6dcae", CREAM_ROOM)
        for x in (l + .25, r - .45):
            w.pier(x, x + .2, FLOOR, FLOOR + 2.7, deep, deep + .5, BRASS, kind=METAL)
        w.pane(l + .25, r - .25, FLOOR + 2.55, FLOOR + 2.8, deep + .5, BRASS, METAL)
        # wood panelled end walls with thin brass lines
        x = mid + side * (b + .45 - mid)
        for z0, z1 in ((deep, PANE),):
            pts = ((x, FLOOR, z1), (x, FLOOR, z0), (x, top, z0), (x, top, z1)) if side < 0 else ((x, FLOOR, z0), (x, FLOOR, z1), (x, top, z1), (x, top, z0))
            glow(w, pts, "d08a4c", WOOD_ROOM)
    # arches
    for x in (mid - 1.72, mid + 1.72):
        r, spring, foot = 1.28, FLOOR + 3.1, FLOOR + 1.0
        w.poly(((x - r, foot, deep + .05), (x + r, foot, deep + .05), (x + r, spring, deep + .05), (x - r, spring, deep + .05)), "5a7f80", BOOKS, .2)
        w.ring(x, spring, 0., r, deep + .05, "3f6d70", 8, 0., math.pi, METAL)
        w.ring(x, spring, r, r + .22, deep + .3, BRASS, 8, 0., math.pi, METAL)
        for c in (x - r - .22, x + r):
            w.pier(c, c + .22, foot, spring, deep, deep + .3, BRASS, kind=METAL)
    # bar
    y = FLOOR + 1.04
    w.block(mid - 4.1, mid + 4.1, FLOOR, y, -5.3, -4.55, TEAL, kind=FLUTE)
    w.block(mid - 4.3, mid + 4.3, y, y + .12, -5.4, -4.4, WOOD, bottom=True)
    w.pane(mid - 4.1, mid + 4.1, FLOOR + .18, FLOOR + .25, -4.42, BRASS, METAL)
    for i in range(5):
        x = mid + (i - 2) * 1.75
        w.billet((x, y + .12, -4.9), (x, y + .5, -4.9), .035, BRASS, 3)
        w.billet((x, y + .42, -4.9), (x, y + .66, -4.9), (.2, .05), kit.BLACK, 5)
        w.poly(((x - .12, y + .41, -4.78), (x + .12, y + .41, -4.78), (x + .12, y + .35, -4.9), (x - .12, y + .35, -4.9)), CREAM, LAMP)
        x += .87
        if i < 4:
            w.pier(x - .27, x + .27, FLOOR + .62, FLOOR + 1.02, -4.1, -3.72, MARBLE_LOW, .96)
            w.flat(x - .27, x + .27, FLOOR + .84, -4.1, -3.72, "e4d2bd")
            w.pane(x - .05, x + .05, FLOOR, FLOOR + .62, -3.9, kit.BLACK)
    # brass frames under the ceiling
    rng = random.Random(25)
    for i in range(8):
        x = mid + (i - 3.5) * 1.4 + rng.uniform(-.25, .25)
        z = -3.75 + rng.uniform(-.9, 1.0)
        w2, h2 = rng.uniform(.75, 1.15), rng.uniform(.9, 1.35)
        yy = 11.2 + rng.uniform(-.35, .5)
        t = .075
        for l, r, d, u in ((x - w2, x + w2, yy, yy + t), (x - w2, x + w2, yy + h2 - t, yy + h2), (x - w2, x - w2 + t, yy, yy + h2), (x + w2 - t, x + w2, yy, yy + h2)):
            w.pane(l, r, d, u, z, BRASS, METAL)
    # chairs
    for x, z, tint, wide in ((mid - 3.6, -3.4, "8a5236", 1.1), (mid + 2.0, -3.4, "6a4a63", .5), (mid + 3.6, -3.3, "6a4a63", .5), (mid - .9, -3.4, TEAL, .5)):
        w.block(x - wide, x + wide, FLOOR + .15, FLOOR + .48, z - .45, z + .4, tint)
        w.block(x - wide, x + wide, FLOOR + .48, FLOOR + .92, z - .5, z - .28, tint)
    # the doors in the glass line
    for i, words in ((0, "THE DANIEL"), (1, "301")):
        l, r = (2 + i) * pitch + .45, (3 + i) * pitch - .45
        c = (l + r) / 2
        w.block(l, r, 9.35, 9.98, PANE - .2, PANE + .75, MARBLE, bottom=True)
        wide = 1.75 if i == 0 else .72
        w.pane(c - wide, c + wide, 9.42, 9.91, PANE + .76, PLATE)
        w.text(words, c, 9.51, PANE + .78, 2.9 if i == 0 else .95, .31, CREAM, LAMP)
        for x in (l + .07, c - 1.55, c, c + 1.55, r - .07):
            w.pier(x - .07, x + .07, FLOOR, 9.35, PANE - .05, PANE + .1, kit.BLACK)
        for x in (c - .22, c + .22):
            w.pane(x - .035, x + .035, FLOOR + .75, FLOOR + 1.75, PANE + .16, BRASS, METAL)
        w.pane(l, r, 9.1, 9.35, PANE + .1, kit.BLACK)
        for x in (l + (r - l) / 3, r - (r - l) / 3):
            w.pier(x - .07, x + .07, 9.98, LINTEL, PANE - .05, PANE + .1, kit.BLACK)
        w.pane(l, r, 11.5, 11.62, PANE + .06, kit.BLACK)


def link(m, low):
    """The low glass wing between tower and garage; only its two ends show."""
    for left, right in ((P(25.5, 22.8), P(31.7, 22.8)), (P(31.7, -20.4), P(25.5, -20.4))):
        w = Wall(m, left, right, tower_tone)
        n = w.width
        w.pane(0, n, 12.7, 15.35, .05, MARBLE)
        w.flat(0, n, 12.7, -.5, .05, MARBLE_LOW, .66, up=False)
        w.flat(0, n, 15.35, -.4, .05, MARBLE, 1.05)
        w.poly(((n, 15., -.4), (0, 15., -.4), (0, 15.35, -.4), (n, 15.35, -.4)), MARBLE_LOW, light=.86)
        for i in range(3):
            l, r = i * n / 3, (i + 1) * n / 3
            w.pane(l, r, 9.2, 12.7, -.45, GLASS, OFFICE, .3 + .1 * i)
            w.pane(l, r, STREET - .6, 9.2, -.45, "6b5a4c", SHOP, (.4, .15, .55)[i])
            if not low:
                w.pier(max(.0, l - .08), l + .08, STREET - .6, 12.7, -.45, -.25, kit.BLACK)
        if not low:
            w.pane(0, n, 9.1, 9.3, -.28, kit.BLACK)
    ground(m, (P(25.4, 22.8), P(31.8, 22.8), P(31.8, -20.4), P(25.4, -20.4)), 15.02, ROOF)


# ------------------------------------------------------------------- garage
ROOF_Y = 21.1
RIM = 21.55
BANDS = ((19.25, RIM), (16.15, 17.55), (13.05, 14.45), (9.95, 11.35), (6.6, 8.2))


def garage_tone(y):
    return (.93 + .07 * min(1., max(0., y / 21.))) * (1. - .10 * math.exp(-max(0., y) / 2.5))


def decks(w, a, b, seed, low, bands=5, step=7.2, sides=True):
    """Open parking decks: cream spandrels, deep shadow between, square piers."""
    n = max(1, round((b - a) / step))
    lowest = BANDS[bands - 1][0]
    dice = random.Random(seed)
    lamps = [[round(dice.uniform(.03, .2), 4) if dice.random() < .13 else 0. for _ in range(bands - 1)] for _ in range(n)]
    ends = [(a + (b - a) * k / n, a + (b - a) * (k + 1) / n) for k in range(n)]
    if low:
        w.pane(a, b, lowest, BANDS[0][0], -.06, GLASS, METAL, light=.9)
        for y, h in BANDS[:bands]:
            w.pane(a, b, y, h, 0., PODIUM[0])
        for k, ((l, r), row) in enumerate(zip(ends, lamps)):
            if k % 2:
                w.pane(l - .3, l + .3, lowest, BANDS[0][0], .02, PODIUM[1])
            for i, lit in enumerate(row):
                if lit:
                    room(w, l + .3, r - .3, BANDS[i + 1][1], BANDS[i][0], -.02, lit)
        return
    for (l, r), row in zip(ends, lamps):
        for i, lit in enumerate(row):
            y, h = BANDS[i + 1][1] - .1, BANDS[i][0] + .1
            if lit:
                room(w, l, r, y, h, -.7, lit)
            else:
                w.pane(l, r, y, h, -.7, GLASS, OFFICE, round(dice.uniform(.1, .4), 4))
    for i, (y, h) in enumerate(BANDS[:bands]):
        w.pane(a, b, y, h, 0., PODIUM[i % 3])
        if i:
            w.flat(a, b, h, -.7, 0., PODIUM[2], 1.04)
        if i < bands - 1:
            w.flat(a, b, y, -.7, 0., PODIUM[1], .60, up=False)
    for k in range(n + 1):
        x = min(b - .3, max(a + .3, a + (b - a) * k / n))
        w.pier(x - .3, x + .3, lowest, BANDS[0][0], -.7, .10, PODIUM[(k + 1) % 3], 1., sides or k == 0, sides or k == n, .86)


def room(w, a, b, y, h, z, seed):
    """An opening with a lamp somewhere behind it: shadow by day, warm at night."""
    glow(w, ((a, y, z), (b, y, z), (b, h, z), (a, h, z)), "4b4350", seed)


FOOT = "dcbf9a"


def foot(w, holes, low, line=-.12, ends=(True, True)):
    """The plinth under the decks. `holes` are real openings, from left to right:
    lower deck windows, a way in for cars, a stair door. `ends`: true corners, where
    two set back walls meet a little earlier."""
    x, end = -line if ends[0] else 0., w.width + (line if ends[1] else 0.)

    def lit(y):
        return .86 + .12 * (y + 3.) / 9.6

    def wall(a, b, y, h):
        w.pane(a, b, y, h, line, FOOT, light=(lit(y), lit(y), lit(h), lit(h)))
    if low:
        wall(x, end, -3., 6.6)
        for kind, a, b, y, h, seed in holes:
            if kind == "deck" and seed:
                room(w, a, b, y, h, line + .05, seed)
            elif kind == "drive":
                glow(w, ((a, y - .4, line + .05), (b, y - .4, line + .05), (b, h, line + .05), (a, h, line + .05)), "e8c492", CREAM_ROOM)
        return
    for kind, a, b, y, h, seed in holes:
        wall(x, a, -3., 6.6)
        wall(a, b, h, 6.6)
        wall(a, b, -3., y)
        deep = {"deck": -.85, "drive": -2.9, "door": -.42}[kind]
        w.side(a, y, h, deep, line, PODIUM[1], True, .80)
        w.side(b, y, h, deep, line, PODIUM[1], False, .80)
        w.flat(a, b, h, deep, line, PODIUM[1], .62, up=False)
        w.flat(a, b, y, deep, line, PODIUM[2], .98)
        c = (a + b) / 2
        if kind == "deck":
            room(w, a, b, y, h, deep, seed) if seed else w.pane(a, b, y, h, deep, GLASS, OFFICE, .3)
        elif kind == "door":
            w.pane(a, b, y, h, deep, "2f6165", METAL)
            w.pane(a + .25, b - .25, y + 1.2, h - .25, deep + .02, "6b5a4c", SHOP, .3)
            w.pane(b - .24, b - .17, y + .9, y + 1.25, deep + .04, BRASS, METAL)
            w.block(a - .5, b + .5, h + .25, h + .43, line, .75, PODIUM[2], bottom=True)
            sconce(w, a - .42, y + 1.55, line)
        else:
            glow(w, ((a, y, deep), (b, y, deep), (b, h, deep), (a, h, deep)), "f0cb98", CREAM_ROOM)
            w.pane(a, b, y, y + .55, deep + .03, "3f6d70", METAL)
            w.poly(((a + .8, h - .03, -1.7), (b - .8, h - .03, -1.7), (b - .8, h - .03, -1.45), (a + .8, h - .03, -1.45)), CREAM, LAMP)
            for l, r in ((a - .45, a), (b, b + .45)):
                w.pier(l, r, y - 1., h + .5, line, .16, MARBLE_LOW)
            w.block(a - .45, b + .45, h, h + .5, line, .24, MARBLE, bottom=True)
            for i in range(6):                            # a striped bar across the way in
                q = a + .3 + (b - a - .6) * i / 6
                w.pane(q, q + (b - a - .6) / 6, y + 1.0, y + 1.16, -.6, (TERRACOTTA, "f7e6c8")[i % 2])
            w.ring(c, h + .92, 0., .50, line + .06, PLATE, 10)
            w.text("P", c, h + .66, line + .09, .36, .52, CREAM, LAMP)
            for q in (a - .95, b + .95):
                sconce(w, q, h - .75, line)
        x = b
    wall(x, end, -3., 6.6)


def sconce(w, x, y, z=0.):
    """A small wall lamp: warm glass under a bronze cap."""
    w.pier(x - .11, x + .11, y, y + .44, z, z + .21, CREAM, kind=LAMP)
    w.pier(x - .17, x + .17, y + .44, y + .53, z, z + .28, BRONZE)
    w.flat(x - .17, x + .17, y + .44, z, z + .28, BRONZE, .8, up=False)


def fig(w, a, b, y0, y1, seed, z=0., high=3):
    """Creeping fig, the evergreen that climbs so many walls here: puffy clumps in a
    long low bank whose top rises and falls. y0, y1: pavement at its two ends."""
    dice = random.Random(seed)
    n = max(3, round((b - a) / 1.02))
    spots = []
    for i in range(n):
        t = (i + .5) / n
        stack = 1 + round((high - 1) * max(0., math.sin(math.pi * t)) * dice.uniform(.35, 1.))
        for j in range(stack):
            spots.append((a + (b - a) * t + dice.uniform(-.2, .2) + .3 * (j % 2), y0 + (y1 - y0) * t + .26 + .80 * j, dice.uniform(.66, .88) * (1. - .07 * j)))
    n = 5
    for k, (cx, cy, r) in enumerate(spots):
        turn, z = dice.random(), max(z, .0) if cy > 6.2 else z       # above the plinth it lies on the panels
        rim = [(math.cos(turn + math.tau * i / n), math.sin(turn + math.tau * i / n)) for i in range(n)]
        verts = [w.point(cx, cy, z + .24 + .03 * (k % 3))] + [w.point(cx + r * c * dice.uniform(.88, 1.14), cy + r * q * dice.uniform(.82, 1.05), z + .02) for c, q in rim]
        norms = [(-w.dz, 0., w.dx)] + [(.8 * c * w.dx - .6 * w.dz, .8 * q, .8 * c * w.dz + .6 * w.dx) for c, q in rim]
        colour = LEAF[(k + seed) % 3]
        w.mesh.add(verts, norms, [shade(colour, .98)] + [shade(colour, .84 + .20 * q) for _, q in rim], faces=[(0, 1 + i, 1 + (i + 1) % n) for i in range(n)])


def panels(w, a, b, y, rng, low, step=3.0):
    """Tall blank precast panels with real joints."""
    if low:
        w.pane(a, b, y, RIM, 0., PODIUM[1])
        return
    n = max(1, round((b - a) / step))
    w.pane(a, b, y, RIM - .02, -.10, "c4a283")
    for k in range(n):
        l, r = a + (b - a) * k / n + (.08 if k else 0.), a + (b - a) * (k + 1) / n - (.08 if k < n - 1 else 0.)
        v = rng.uniform(.975, 1.02)
        w.pier(l, r, y, RIM, -.10, 0., rng.choice(PODIUM), (v * .96, v * .96, v, v), flank=.8)


# Openings in the garage's foot: kind, ends, sill, head, lamp. The streets fall away
# to the west, so the plinth is one metre high at the plaza and six at Townes Street.
HOLES = {
    "ssw": (("deck", 1.2, 7.0, 5.0, 6.35, .11), ("drive", 9.6, 15.8, 2.98, 5.75, 0), ("deck", 18.4, 24.6, 5.0, 6.35, 0.), ("door", 28.2, 29.7, 3.6, 5.85, 0)),
    "nne": (("door", 17.6, 19.1, 3.62, 5.8, 0), ("deck", 27.6, 34.0, 4.8, 6.3, .06), ("deck", 35.4, 41.8, 4.8, 6.3, 0.), ("deck", 43.2, 49.6, 4.8, 6.3, .15),
            ("drive", 53.6, 59.8, .74, 3.7, 0)),
    "wnw": (("deck", 30.0, 38.6, 4.8, 6.3, .09), ("deck", 60.0, 68.6, 4.8, 6.3, .17)),
    "court": (),
}


def garage(m, low):
    rng = random.Random(64)
    ssw, wnw, nne = (Wall(m, a, b, garage_tone) for a, b in ((POD_W, POD_S), (POD_N, POD_W), (POD_E, POD_N)))
    plaza = Wall(m, P(25.5, 38.8), P(25.5, 22.8), garage_tone)
    court = Wall(m, P(25.5, -20.4), P(25.5, -38.5), garage_tone)
    # College Street: decks at the Townes end, blank panels towards the plaza
    decks(ssw, 0, 40.2, 641, low)
    panels(ssw, 40.2, ssw.width, 6.6, rng, low)
    decks(wnw, 0, wnw.width, 642, low, sides=False)
    decks(nne, 15.2, nne.width, 643, low)
    panels(nne, 0, 15.2, 6.6, rng, low)
    panels(plaza, 0, plaza.width, 10.2, rng, low)
    panels(court, 0, court.width, 6.6, rng, low)
    # the ground storey: a warm plinth with openings, dark shop glass on the plaza
    for name, w in (("ssw", ssw), ("wnw", wnw), ("nne", nne), ("court", court)):
        foot(w, HOLES[name], low, ends=(name != "court", name != "ssw"))
        if not low:
            w.flat(0, w.width, 6.6, -.12, 0., PODIUM[1], .6, up=False)
    if not low:
        for w, a, b, y0, y1, seed in ((ssw, 43.0, 51.5, 4.05, 4.5, 3), (ssw, 58.6, 65.4, 4.9, 5.3, 5), (nne, 20.4, 25.2, 3.3, 2.8, 8),
                                      (nne, 61.8, 66.8, .3, .1, 6)):
            fig(w, a, b, y0, y1, seed, -.10)
        for x, y in ((40.2, 6.9), (55.0, 7.2)):
            sconce(ssw, x, y, 0.)
        for x, y in ((11.6, 7.3), (26.4, 5.1)):
            sconce(nne, x, y, 0. if y > 6.6 else -.12)
    n = plaza.width
    plaza.pane(0, n, STREET - 1.5, 10.2, -.55, "6b5a4c", SHOP, .35) if low else None
    if not low:
        for i in range(5):
            plaza.pane(i * n / 5, (i + 1) * n / 5, STREET - 1.5, 9.5, -.6, "6b5a4c", SHOP, round(rng.uniform(.1, .65), 3))
            plaza.pier(max(0, i * n / 5 - .09), i * n / 5 + .09, STREET - 1.5, 9.5, -.6, -.4, kit.BLACK)
        plaza.pane(0, n, 9.5, 10.2, -.35, TEAL_GLASS, METAL)
        plaza.flat(0, n, 10.2, -.6, 0., PODIUM[1], .6, up=False)
    m.mark("garage walls")
    # rim and deck
    for w in (ssw, wnw, nne, plaza, court):
        w.flat(0, w.width, RIM, -.45, 0., PODIUM[2], 1.05)
        if not low:
            w.poly(((w.width, ROOF_Y - .1, -.45), (0, ROOF_Y - .1, -.45), (0, RIM, -.45), (w.width, RIM, -.45)), PODIUM[1], light=.84)
    ring = (P(25.3, -38.3), P(-41.8, -38.3), P(-41.8, 38.6), P(25.3, 38.6))
    ground(m, ring, ROOF_Y - .02, ROOF)
    # the low annexe on Townes Street
    corners = ((-21.89, -54.39), (-29.95, -39.0), (-25.95, -36.88), (-17.9, -52.28))
    for k, (a, b) in enumerate(zip(corners, corners[1:] + corners[:1])):
        w = Wall(m, a, b, garage_tone)
        if k != 2:                                   # that side leans on the garage
            w.pane(0, w.width, -3., 4.37, 0., PODIUM[0])
        w.flat(0, w.width, 4.37, -.3, 0., PODIUM[2], 1.05)
    ground(m, corners, 4.14, ROOF)
    m.mark("garage roof")


# ------------------------------------------------------------- roof plant
UNIT_TINTS = ("d8c3ab", "cdb5a0", "e2d0b8")


def fan(w, x, y, z, r, colour="6d5b66"):
    """A round fan on top of a unit: a raised rim and a dark well."""
    n = 7
    pts = [(x + r * math.cos(math.tau * i / n), z + r * math.sin(math.tau * i / n)) for i in range(n)]
    for i in range(n):
        (a, c), (b, d) = pts[i], pts[(i + 1) % n]
        w.poly(((b, y, d), (a, y, c), (a, y + .28, c), (b, y + .28, d)), UNIT_TINTS[2], light=.9 + .1 * math.cos(math.tau * i / n))
    for i in range(1, n - 1):
        w.poly(((pts[0][0], y + .2, pts[0][1]), (pts[i + 1][0], y + .2, pts[i + 1][1]), (pts[i][0], y + .2, pts[i][1])), colour)


def unit(w, a, b, y, h, z0, z1, tint, fans=1, low=False):
    w.block(a, b, y, h, z0, z1, tint)
    if low:
        return
    w.pane(a + .15, b - .15, y + .3, h - .3, z1 + .02, "8a7480")
    r = min((b - a) / (2 * max(1, fans)), (z1 - z0) / 2) * .72
    for i in range(fans):
        fan(w, a + (b - a) * (i + .5) / fans, h, (z0 + z1) / 2, r)


def plant(m, low):
    """Chunky machines: many small ones in the aerial photographs, a few here."""
    core_roof = Wall(m, P(18.4, 11.3), P(30.6, 11.3))
    y = 98.98
    unit(core_roof, 1.5, 5.6, y, y + 2.5, -7.6, -2.6, UNIT_TINTS[0], 1, low)
    unit(core_roof, 6.7, 10.9, y, y + 1.7, -5.8, -2.8, UNIT_TINTS[1], 2, low)
    if not low:
        unit(core_roof, 2.2, 9.6, y, y + 1.3, -12.4, -9.8, UNIT_TINTS[2], 0)
    core_roof.block(7.6, 11.0, y, y + 2.6, -19.2, -15.4, HONEY[1])
    slab_roof = Wall(m, SW, SE)
    y = TOP - .28
    slab_roof.block(7.6, 11.6, y, y + 1.9, -14.4, -10.2, HONEY[2])
    unit(slab_roof, 12.4, 15.2, y, y + 1.1, -29.0, -26.6, UNIT_TINTS[1], 1, low)
    if not low:
        unit(slab_roof, 5.0, 7.4, y, y + .9, -36.4, -34.0, UNIT_TINTS[0], 0)
    # the lattice mast near the north west corner
    x, z = 3.4, -43.0
    if low:
        slab_roof.pier(x - .14, x + .14, y, y + 8., z - .14, z + .14, "b89a90")
        return
    feet = [(x + .75 * math.cos(t), z + .75 * math.sin(t)) for t in (math.pi / 2, math.pi * 7 / 6, math.pi * 11 / 6)]
    head = [(x + .2 * math.cos(t), z + .2 * math.sin(t)) for t in (math.pi / 2, math.pi * 7 / 6, math.pi * 11 / 6)]
    for i in range(3):
        a, b, c, d = feet[i], feet[(i + 1) % 3], head[i], head[(i + 1) % 3]
        slab_roof.billet((a[0], y, a[1]), (c[0], y + 7.6, c[1]), (.085, .06), "c98a72", 3)
        for k in range(4):
            t, u = k / 4, (k + 1) / 4
            p = [a[j] + (c[j] - a[j]) * t for j in (0, 1)]
            q = [b[j] + (d[j] - b[j]) * u for j in (0, 1)]
            if k % 2:
                p, q = [b[j] + (d[j] - b[j]) * t for j in (0, 1)], [a[j] + (c[j] - a[j]) * u for j in (0, 1)]
            slab_roof.poly(((p[0], y + 7.6 * t, p[1]), (q[0], y + 7.6 * u - .1, q[1]), (q[0], y + 7.6 * u, q[1]), (p[0], y + 7.6 * t + .1, p[1])), "b8836f")
    slab_roof.block(x - .13, x + .13, y + 7.6, y + 7.95, z - .13, z + .13, CREAM, kind=LAMP)


def garage_plant(m, low):
    rng = random.Random(12)
    w = Wall(m, P(-42., 38.8), P(25.5, 38.8))            # x = e + 42, z = s - 38.8
    y = ROOF_Y - .02
    # the penthouse beside the core (the City has it in two steps)
    w.block(44.4, 49.0, y, 25.95, -40.8, -28.6, "e6d2b4")
    w.block(49.0, 52.7, y, 25.82, -43.6, -32.0, "dcc6a6")
    for i, (x, z) in enumerate(((7., -37.), (12., -58.), (21., -62.), (29., -70.), (29., -16.), (39.5, -13.), (23., -13.5))):
        if low and i in (1, 3, 6):
            continue
        unit(w, x, x + 2.9, y, y + 1.35, z - 1.9, z, UNIT_TINTS[i % 3], 1 if i % 2 else 0, low)
    if low:
        return
    w.pane(45.2, 48.2, y + .4, y + 3.4, -28.58, "9a8290")
    w.pane(49.6, 50.8, y, y + 2.2, -31.98, BROWNISH)
    # broad roofing sheets in a second tint, and the curved walkway of pads
    for i in range(5):
        x = 3. + i * 13.6
        w.flat(x, min(66.8, x + 6.4), y + .015, -76.6, -.6, ROOF_LIGHT)
    for i in range(10):
        t = i / 9
        x = 21. + 33. * (t ** .8)
        z = -86.6 + 11.5 + 38. * t ** 1.55
        w.flat(x - .9, x + .9, y + .03, z - .65, z + .65, "b08f7c", 1. + rng.uniform(-.05, .05))


# ----------------------------------------------------------------- the plaza
def planter(m, w, a, b, z0, z1, rng, bench=None, floor=STREET, high=.62, apart=.9, gap=1.75, sides=7):
    """A cast stone box with a clipped hedge and a few round bushes; `bench`
    is a stretch of warm timber slats set into its front."""
    y = floor - .5
    h = floor + high
    w.block(a, b, y, h, z0, z1, CONCRETE)
    w.flat(a + .16, b - .16, h + .012, z0 + .16, z1 - .16, "7a5444")
    n = max(2, round((b - a) / gap))
    for i in range(n):
        x = a + .5 + (b - a - 1.) * (i + .5 * rng.random() + .25) / n
        size = rng.uniform(.58, .82)
        px, _, pz = w.point(x, 0., (z0 + z1) / 2 + rng.uniform(-.12, .12))
        bush(m, px, h + size * .30, pz, size, size * rng.uniform(.82, 1.02), rng.choice(LEAF), rng.random() * 3, sides)
    count = int((b - a - .5) / apart)
    spots = []
    for i in range(count):
        px, _, pz = w.point(a + .35 + (b - a - .7) * (i + rng.uniform(.2, .8)) / count, 0., z1 - rng.uniform(.26, .42))
        spots.append((px, h + .05, pz))
    flowers(m, spots, BLOOMS)
    if bench:
        p, q = bench
        w.block(p, q, floor + .10, floor + .5, z1 - .02, z1 + .52, WOOD, bottom=True, top=1.12)
        w.pane(p, q, floor + .27, floor + .30, z1 + .53, WOOD_DARK)


def lounge(w, x, z, turn, y=STREET):
    """A slatted steel lounge chair, terracotta red as in the 2025 photographs."""
    c, s = math.cos(turn), math.sin(turn)

    def at(u, v, d):
        return x + u * c - d * s, y + v, z + u * s + d * c
    prof = [(-.05, .95, -.42), (.0, .42, -.22), (.0, .40, .30)]
    for (_, v0, d0), (_, v1, d1) in zip(prof, prof[1:]):
        w.poly((at(-.3, v1, d1), at(.3, v1, d1), at(.3, v0, d0), at(-.3, v0, d0)), TERRACOTTA)
    for u in (-.36, .36):
        for p, q in (((.0, .34), (.62, .34)), ((.62, .34), (.62, -.36)), ((.62, -.36), (.0, -.36))):
            (v0, d0), (v1, d1) = p, q
            w.poly((at(u - .03, v0, d0), at(u + .03, v0, d0), at(u + .03, v1, d1), at(u - .03, v1, d1)), "9c4636")


def bollard(w, x, z, y=STREET):
    w.pier(x - .07, x + .07, y - .3, y + .95, z - .07, z + .07, kit.BLACK)
    w.pier(x - .055, x + .055, y + .95, y + 1.2, z - .055, z + .055, CREAM, kind=LAMP)
    w.flat(x - .07, x + .07, y + 1.2, z - .07, z + .07, kit.BLACK)


PLANTERS = (("ssw", -2.2, 4.4, 5.4, 6.9, (-.9, 2.6)), ("ssw", 7.0, 13.4, 5.4, 6.9, (8.2, 12.2)), ("ssw", 16.2, 21.6, 5.4, 6.9, (17.0, 20.6)),
            ("ese", 1.6, 12.6, 1.5, 2.6, None), ("ese", 32.6, 43.6, 1.5, 2.6, None))


def plaza(m, walls):
    """The small terrace at College and Main: planters with timber benches, two
    red chairs at a round white table, lamp posts at knee height. Main Street has
    long low planters either side of the two doors."""
    rng = random.Random(2025)
    for name, a, b, z0, z1, bench in PLANTERS:
        planter(m, walls[name], a, b, z0, z1, rng, bench, **({} if bench else {"apart": 1.3, "gap": 2.2}))
    w = walls["ssw"]
    for x in (5.0, 6.4, 14.1, 15.5):
        bollard(w, x, 6.3)
    for x in (14.6, 30.6):
        bollard(walls["ese"], x, 2.0)
    lounge(w, 9.0, 3.3, -.5)
    lounge(w, 11.6, 3.2, .6)
    table(w, 10.3, 3.0, STREET, .52, .45)


def table(w, x, z, y, r, h, n=7):
    """A small round table on one foot."""
    ring = [(x + r * math.cos(math.tau * i / n), z + r * math.sin(math.tau * i / n)) for i in range(n)]
    for i in range(1, n - 1):
        w.poly(tuple((ring[k][0], y + h, ring[k][1]) for k in (0, i + 1, i)), MARBLE)
    for i in range(n):
        p, q = ring[i], ring[(i + 1) % n]
        w.poly(((q[0], y + h - .08, q[1]), (p[0], y + h - .08, p[1]), (p[0], y + h, p[1]), (q[0], y + h, q[1])), MARBLE_LOW, light=.9)
    w.pier(x - .3 * r, x + .3 * r, y, y + h - .07, z - .3 * r, z + .3 * r, MARBLE_LOW, .85)


def bodies():
    """The furniture stands in front of the City's footprint, so it brings its own bodies."""
    walls = {"ssw": Wall(Mesh(), SW, SE), "ese": Wall(Mesh(), SE, NE)}
    out = [box_body("planter_%d" % i, walls[n], a, b, STREET - .5, STREET + .62, z0, z1 + (.5 if bench else 0.))
           for i, (n, a, b, z0, z1, bench) in enumerate(PLANTERS)]
    return out + [box_body("chairs", walls["ssw"], 8.6, 12.0, STREET - .3, STREET + .8, 2.6, 3.6)]


def build(low):
    m = Mesh()
    walls, bays = slab(m, low)
    colonnade(m, walls, low)
    link(m, low)
    m.mark("street level")
    if not low:
        lobby(m, walls["ese"])
        m.mark("lobby")
    core(m, low)
    ground(m, (NW, NE, SE, SW), TOP - .28, ROOF)
    m.mark("core and roofs")
    garage(m, low)
    plant(m, low)
    garage_plant(m, low)
    m.mark("roof plant")
    if not low:
        plaza(m, walls)
        m.mark("plaza")
    return m


def main():
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "build/round-2026-12-21/models/landmark_building"
    out.mkdir(parents=True, exist_ok=True)
    for low, name in ((False, "landmark_building.glb"), (True, "landmark_building_lod1.glb")):
        m = build(low)
        size = glb.write(str(out / name), [m.arrays("landmark_building")] + ([] if low else bodies()), material_name="december_tower")
        print("%s: %d triangles, %d bytes (%s)" % (name, len(m.idx) // 3, size, m.table()))


if __name__ == "__main__":
    main()
