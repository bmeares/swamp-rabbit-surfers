"""Openings, cornices, shaped parapets, planting and street furniture for the
three small December buildings (davenport, wells_fargo_place, perry_ave_14).

historic.py lays reliefs on a flat skin in front of the City's block. These
buildings stand alone, so their walls have true openings: a window is a hole
with brick jambs and a pane set back inside it. Cornices are swept around the
footprint with mitred corners, parapets follow a drawn outline and planting is
modelled from soft lumps. Everything still ends in one mesh and one surface
for court_square.gdshader.

Pen keeps Face's right-handed frame: x along the wall seen from the street,
y up, z out of the wall. `low` drops the openings and small parts for the far
model.
"""
import json
import math
import random
import sys
import zlib
from functools import lru_cache
from pathlib import Path

import numpy as np
from shapely import Polygon, constrained_delaunay_triangles
from shapely.geometry import box as rectangle
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

KIT = Path(__file__).resolve().parents[1]
ROOT = KIT.parents[1]
sys.path.insert(0, str(KIT))
import glb
from historic import (Face, PAINT, BRICK, STONE, WINDOW, SHOP, LAMP, METAL, FRET, FAN, BOOKS,
                      BRONZE, COPPER, GILT, SILL, BISQUE, RECESS, CREAM, GLAZE)

INK = "33293a"        # the darkest dark: plum, never black
IRON = "3a3240"       # railings, lamp posts
LEAF = "5d7a3c"
LEAF_DEEP = "3f5f3b"
LEAF_WARM = "8c9a45"
SOIL = "7a4b36"
STRAW = "9a6a50"      # pine straw on the beds
WHITE = "f7ecd8"      # painted wood
PLAIN = (.5, .5)


def rgb(colour, light=1.):
    return [min(1., int(colour[i:i+2], 16)*light/255.) for i in (0, 2, 4)] + [1.]


def mix(a, b, t):
    """Blend two hex colours."""
    p, q = rgb(a), rgb(b)
    return "".join("%02x" % round(255*(p[i]+(q[i]-p[i])*t)) for i in range(3))


class Mesh:
    def __init__(self):
        self.pos, self.nrm, self.col, self.uv, self.uv2, self.idx = [], [], [], [], [], []

    @property
    def triangles(self):
        return len(self.idx)//3

    def glb_mesh(self, name):
        return {"name": name, "pos": np.array(self.pos, np.float32), "nrm": np.array(self.nrm, np.float32),
                "col": np.array(self.col, np.float32), "uv": np.array(self.uv, np.float32),
                "uv2": np.array(self.uv2, np.float32), "idx": np.array(self.idx, np.uint32)}


def hull_mesh(name, points):
    """An invisible convex body (-convcolonly). Godot builds the hull from the points."""
    p = np.array(points, np.float32)
    n = len(p)
    idx = [k for i in range(1, n-1) for k in (0, i, i+1)]
    return {"name": name+"-convcolonly", "pos": p, "idx": np.array(idx, np.uint32), "collision_only": True}


def ccw(pts):
    area = sum(a[0]*b[1]-b[0]*a[1] for a, b in zip(pts, list(pts[1:])+[pts[0]]))
    return list(pts) if area > 0 else list(reversed(pts))


def rect(a, b, y, h):
    return [(a, y), (b, y), (b, h), (a, h)]


def arched(a, b, y, spring, rise, steps=12):
    """Opening with a half-elliptical head, counter-clockwise from the lower left."""
    c, r = (a+b)/2, (b-a)/2
    head = [(c+r*math.cos(math.pi*i/steps), spring+rise*math.sin(math.pi*i/steps)) for i in range(steps+1)]
    return [(a, y), (b, y)] + head


class Pen(Face):
    def __init__(self, mesh, a, b, origin, low=False):
        super().__init__(mesh, a, b, origin)
        self.low = low
        self.lift = 0.
        self.holes = []

    @classmethod
    def at(cls, mesh, x, z, angle=0., low=False, y=0.):
        """A free-standing frame. `angle` turns the x axis from +X towards +Z."""
        pen = cls.__new__(cls)
        pen.mesh, pen.top, pen.width = mesh, 40., 1.
        pen.x, pen.z = x, z
        pen.dx, pen.dz = math.cos(angle), math.sin(angle)
        pen.low, pen.lift, pen.holes = low, y, []
        return pen

    def turn(self, x, z=0., y=0., back=False):
        """A frame at a point of this wall with its x axis pointing outwards (or inwards)."""
        px, _, pz = self.point(x, 0, z)
        pen = Pen.at(self.mesh, px, pz, 0., self.low, self.lift+y)
        s = -1. if back else 1.
        pen.dx, pen.dz = -self.dz*s, self.dx*s
        return pen

    def point(self, x, y, offset):
        px, py, pz = Face.point(self, x, y, offset)
        return px, py+self.lift, pz

    # --- surfaces ---------------------------------------------------------------------------------------------
    def face(self, pts, colour, kind=PAINT, room=0., light=1., mapping=None, normals=None):
        """A planar fan. `light` may be one number or one per corner; `colour` one hex or one per corner."""
        verts = [self.point(*p) for p in pts]
        n = [0., 0., 0.]
        for p, q in zip(verts, verts[1:]+verts[:1]):
            n[0] += (p[1]-q[1])*(p[2]+q[2])
            n[1] += (p[2]-q[2])*(p[0]+q[0])
            n[2] += (p[0]-q[0])*(p[1]+q[1])
        length = math.hypot(*n)
        if length < 1e-7:
            return
        k = len(pts)
        lights = [light]*k if isinstance(light, (int, float)) else light
        tints = [colour]*k if isinstance(colour, str) else colour
        m = self.mesh
        start = len(m.pos)
        m.pos.extend(verts)
        m.nrm.extend(normals if normals is not None else [tuple(v/length for v in n)]*k)
        m.col.extend(rgb(c, l) for c, l in zip(tints, lights))
        m.uv.extend(mapping if mapping is not None else (((0, 1), (1, 1), (1, 0), (0, 0))[:k] if k < 5 else [PLAIN]*k))
        m.uv2.extend([(kind/16., room)]*k)
        for i in range(1, k-1):
            m.idx.extend((start, start+i, start+i+1))

    def region(self, shape, z, colour, kind=PAINT, room=0., light=1., back=False):
        """A flat area of any outline, holes included. `light` may be a function of (x, y)."""
        polys = [shape] if isinstance(shape, Polygon) else [g for g in getattr(shape, "geoms", []) if isinstance(g, Polygon)]
        m = self.mesh
        nx, nz = (self.dz, -self.dx) if back else (-self.dz, self.dx)
        for poly in polys:
            if poly.area < 1e-6:
                continue
            seen = {}
            for tri in constrained_delaunay_triangles(poly).geoms:
                pts = list(orient(tri, sign=-1. if back else 1.).exterior.coords)[:3]
                for x, y in pts:
                    key = (round(x, 5), round(y, 5))
                    if key not in seen:
                        seen[key] = len(m.pos)
                        m.pos.append(self.point(x, y, z))
                        m.nrm.append((nx, 0., nz))
                        l = light(x, y) if callable(light) else light
                        c = colour(x, y) if callable(colour) else colour
                        m.col.append(rgb(c, l))
                        m.uv.append(PLAIN)
                        m.uv2.append((kind/16., room))
                    m.idx.append(seen[key])

    def cut(self, pts):
        """Remember an opening for wall()."""
        if not self.low:
            self.holes.append(Polygon(pts))

    def wall(self, outline, colour, kind=BRICK, z=0., light=1., cuts=(), room=0.):
        """The wall itself, minus every opening cut so far, split at the heights in `cuts` for soft shading."""
        shape = Polygon(outline)
        if self.holes:
            shape = shape.difference(unary_union(self.holes))
        x0, y0, x1, y1 = shape.bounds
        levels = [y0-1.] + sorted(c for c in cuts if y0+.02 < c < y1-.02) + [y1+1.]
        if self.low:
            levels = [y0-1., y1+1.]
        for lo, hi in zip(levels, levels[1:]):
            self.region(shape.intersection(rectangle(x0-1., lo, x1+1., hi)), z, colour, kind, room, light)
        self.holes = []

    def jambs(self, pts, front, back, colour, kind=PAINT, light=.8, skip_floor=True, room=0.):
        """The thickness of an opening: quads around its outline, facing into the hole."""
        pts = ccw(pts)
        for p, q in zip(pts, pts[1:]+pts[:1]):
            dx, dy = q[0]-p[0], q[1]-p[1]
            size = math.hypot(dx, dy)
            if size < 1e-4 or (skip_floor and dx/size > .95):
                continue
            head = -dx/size > .5
            self.face(((p[0], p[1], front), (q[0], q[1], front), (q[0], q[1], back), (p[0], p[1], back)),
                      colour, kind, room, light*(.86 if head else 1.), mapping=[PLAIN]*4)

    def solid(self, pts, back, front, colour, kind=PAINT, room=0., light=1., both=False, skip=None, edge=None,
              edge_kind=PAINT):
        """A flat shape with thickness. `skip(nx, ny)` leaves out sides that nobody can see."""
        pts = ccw(pts)
        self.region(Polygon(pts), front, colour, kind, room, light)
        if both:
            self.region(Polygon(pts), back, colour, kind, room, light, back=True)
        for p, q in zip(pts, pts[1:]+pts[:1]):
            dx, dy = q[0]-p[0], q[1]-p[1]
            size = math.hypot(dx, dy)
            if size < 1e-5:
                continue
            nx, ny = dy/size, -dx/size
            if skip and skip(nx, ny):
                continue
            tone = 1.06 if ny > .5 else .7 if ny < -.5 else .88
            self.face(((q[0], q[1], front), (p[0], p[1], front), (p[0], p[1], back), (q[0], q[1], back)),
                      edge or colour, edge_kind, room, tone*light, mapping=[PLAIN]*4)

    def bar(self, a, b, y, h, back, front, colour, kind=PAINT, light=1., top=True, bottom=True, ends=True, rear=False):
        """A plain box with only the sides that are needed."""
        self.face(((a, y, front), (b, y, front), (b, h, front), (a, h, front)), colour, kind, light=light)
        if top:
            self.face(((a, h, front), (b, h, front), (b, h, back), (a, h, back)), colour, light=1.06*light)
        if bottom:
            self.face(((a, y, back), (b, y, back), (b, y, front), (a, y, front)), colour, light=.68*light)
        if ends:
            self.face(((a, y, back), (a, y, front), (a, h, front), (a, h, back)), colour, light=.88*light)
            self.face(((b, y, front), (b, y, back), (b, h, back), (b, h, front)), colour, light=.88*light)
        if rear:
            self.face(((b, y, back), (a, y, back), (a, h, back), (b, h, back)), colour, kind, light=.92*light)

    def block(self, a, b, y, h, back, front, colour, bevel=.035, kind=PAINT, light=1., rear=False, bottom=False):
        """A soft-edged box: chamfers along the top and the front corners catch the low sun."""
        v = bevel
        self.face(((a+v, y, front), (b-v, y, front), (b-v, h-v, front), (a+v, h-v, front)), colour, kind, light=light)
        self.face(((a+v, h-v, front), (b-v, h-v, front), (b-v, h, front-v), (a+v, h, front-v)), colour, light=1.08*light)
        self.face(((a+v, h, front-v), (b-v, h, front-v), (b-v, h, back), (a+v, h, back)), colour, light=1.04*light)
        for s, x in ((1, a), (-1, b)):
            def p(u, yy, z):
                return (x+s*u, yy, z)
            def q(*c):
                self.face(c if s > 0 else tuple(reversed(c)), colour, light=.93*light)
            q(p(0, y, front-v), p(v, y, front), p(v, h-v, front), p(0, h-v, front-v))
            q(p(0, h-v, front-v), p(v, h-v, front), p(v, h, front-v))
            q(p(0, y, back), p(0, y, front-v), p(0, h-v, front-v), p(0, h-v, back))
            q(p(0, h-v, back), p(0, h-v, front-v), p(v, h, front-v), p(v, h, back))
        if rear:
            self.face(((b, y, back), (a, y, back), (a, h-v, back), (b, h-v, back)), colour, kind, light=.9*light)
            self.face(((b, h-v, back), (a, h-v, back), (a+v, h, back), (b-v, h, back)), colour, light=.95*light)
        if bottom:
            self.face(((a, y, back), (b, y, back), (b, y, front), (a, y, front)), colour, light=.66*light)

    def tube(self, p, q, radius, colour, sides=6, kind=PAINT, light=1.):
        """A round rod with smooth shading (radius may taper)."""
        a, b = np.array(p, float), np.array(q, float)
        axis = b-a
        axis /= np.linalg.norm(axis)
        u = np.cross(axis, (0, 0, 1) if abs(axis[2]) < .9 else (0, 1, 0))
        u /= np.linalg.norm(u)
        v = np.cross(axis, u)
        r0, r1 = radius if isinstance(radius, tuple) else (radius, radius)
        m = self.mesh
        start = len(m.pos)
        for i in range(sides):
            t = math.tau*i/sides
            n = math.cos(t)*u + math.sin(t)*v
            world = (n[0]*self.dx-n[2]*self.dz, n[1], n[0]*self.dz+n[2]*self.dx)
            for c, r in ((a, r0), (b, r1)):
                m.pos.append(self.point(*(c+n*r)))
                m.nrm.append(tuple(world))
                m.col.append(rgb(colour, light))
                m.uv.append(PLAIN)
                m.uv2.append((kind/16., 0.))
        for i in range(sides):
            j = (i+1) % sides
            a0, b0, a1, b1 = start+2*i, start+2*i+1, start+2*j, start+2*j+1
            m.idx.extend((a0, a1, b1, a0, b1, b0))

    def lathe(self, x, z, profile, colour, sides=12, kind=PAINT, close=True):
        """Turned shapes (pots, finials): profile rows are (y, radius[, colour])."""
        rows = [(r[0], r[1], r[2] if len(r) > 2 else colour) for r in profile]
        for (y, r, c), (h, s, _) in zip(rows, rows[1:]):
            slope = math.atan2(r-s, h-y) if h != y else (math.pi/2 if r > s else -math.pi/2)
            for i in range(sides):
                a, b = math.tau*i/sides, math.tau*(i+1)/sides
                def pt(t, rr, yy):
                    return (x+rr*math.cos(t), yy, z-rr*math.sin(t))
                def nn(t):
                    ox, oz = math.cos(t)*math.cos(slope), -math.sin(t)*math.cos(slope)
                    return (ox*self.dx-oz*self.dz, math.sin(slope), ox*self.dz+oz*self.dx)
                pts, nor = [pt(a, r, y), pt(b, r, y), pt(b, s, h), pt(a, s, h)], [nn(a), nn(b), nn(b), nn(a)]
                if r < 1e-4:
                    pts, nor = pts[1:], nor[1:]
                elif s < 1e-4:
                    pts, nor = pts[:3], nor[:3]
                self.face(pts, c, kind, mapping=[PLAIN]*len(pts), normals=nor)


# --- sweeps and parapets --------------------------------------------------------------------------------------
def mitres(ring, closed=True):
    """Outward corner vectors of a ring whose exterior lies to the right of each edge."""
    n = len(ring)
    out = []
    for i in range(n):
        dirs = []
        for a, b in ((i-1, i), (i, i+1)):
            if not closed and (a < 0 or b > n-1):
                continue
            p, q = ring[a % n], ring[b % n]
            l = math.dist(p, q)
            dirs.append(((q[1]-p[1])/l, -(q[0]-p[0])/l))
        if len(dirs) == 1:
            out.append(dirs[0])
        else:
            (ax, az), (bx, bz) = dirs
            k = 1.+ax*bx+az*bz
            out.append(((ax+bx)/k, (az+bz)/k))
    return out


def grow(ring, distance):
    """The ring moved outwards (or inwards when negative)."""
    return [(x+m[0]*distance, z+m[1]*distance) for (x, z), m in zip(ring, mitres(ring))]


def sweep(mesh, ring, origin, rows, closed=True):
    """Run a moulding along the walls. Rows go from the lower wall line outwards and up:
    (out, y, colour, light[, kind]) describe the strip from this point to the next."""
    m = mitres(ring, closed)
    n = len(ring)
    for i in range(n if closed else n-1):
        j = (i+1) % n
        pen = Pen(mesh, ring[i], ring[j], origin)
        def pt(k, row):
            return (ring[k][0]+m[k][0]*row[0]-origin[0], row[1], ring[k][1]+m[k][1]*row[0]-origin[2])
        flat = Pen.at(mesh, 0., 0.)
        for row, following in zip(rows, rows[1:]):
            flat.face((pt(j, row), pt(i, row), pt(i, following), pt(j, following)), row[2],
                      row[4] if len(row) > 4 else PAINT, light=row[3],
                      mapping=None if len(row) > 4 else [PLAIN]*4)
    return pen


def swoop(x0, y0, x1, y1, steps=5):
    """The S of a Mission parapet between two levels: a convex shoulder running into a hollow curve."""
    pts = []
    for i in range(steps+1):
        t = i/steps
        # quarter ellipse: leaves the upper level steeply and lands flat on the lower one
        if y0 > y1:
            pts.append((x0+(x1-x0)*(1-math.cos(t*math.pi/2)), y0+(y1-y0)*math.sin(t*math.pi/2)))
        else:
            pts.append((x0+(x1-x0)*math.sin(t*math.pi/2), y0+(y1-y0)*(1-math.cos(t*math.pi/2))))
    return pts


def crest(f, top, base, back, front, colour, cap, kind=BRICK, thick=.11, lip=.07, light=1., ends=True, rear=None,
          under=True):
    """A free-standing wall top drawn by its outline, with coping stones laid over it.

    `rear` is the height from which the back of the wall can be seen (None: all of it, False: never)."""
    def area(y0, extra=0.):
        shape = Polygon(ccw([(top[0][0], base), (top[-1][0], base)]+[(x, y+extra) for x, y in reversed(top)])).buffer(0)
        if y0 is not None:
            x0, _, x1, y1 = shape.bounds
            shape = shape.intersection(rectangle(x0-1, y0, x1+1, y1+1))
        return shape
    holes, f.holes = f.holes, []
    face = area(None, thick if f.low else 0.)
    if holes:
        face = face.difference(unary_union(holes))
    f.region(face, front, colour, kind, light=light)
    if rear is not False:
        f.region(area(rear, thick if f.low else 0.), back, colour, kind, light=.9*light, back=True)
    if f.low:
        for p, q in zip(top, top[1:]):
            f.face(((p[0], p[1]+thick, front), (q[0], q[1]+thick, front), (q[0], q[1]+thick, back), (p[0], p[1]+thick, back)),
                   cap, light=1.04, mapping=[PLAIN]*4)
        return
    if ends:
        for x, s in ((top[0][0], -1), (top[-1][0], 1)):
            y = top[0][1] if s < 0 else top[-1][1]
            c = ((x, base, back), (x, base, front), (x, y, front), (x, y, back))
            f.face(c if s < 0 else tuple(reversed(c)), colour, kind, light=.9*light, mapping=[PLAIN]*4)
    # the upper edge of the coping, joined so that it stays closed around curves
    outer = []
    for i, r in enumerate(top):
        v = []
        for s, e in ((top[i-1] if i else None, r), (r, top[i+1] if i+1 < len(top) else None)):
            if s is not None and e is not None and math.dist(s, e) > 1e-4:
                l = math.dist(s, e)
                v.append((-(e[1]-s[1])/l, (e[0]-s[0])/l))
        if len(v) == 1:
            outer.append((r[0]+v[0][0]*thick, r[1]+v[0][1]*thick))
        else:
            k = max(.35, 1.+v[0][0]*v[1][0]+v[0][1]*v[1][1])
            outer.append((r[0]+(v[0][0]+v[1][0])/k*thick, r[1]+(v[0][1]+v[1][1])/k*thick))
    zb, zf = back-lip, front+lip
    for p, q, P, Q in zip(top, top[1:], outer, outer[1:]):
        if math.dist(p, q) < 1e-4:
            continue
        level = abs(q[0]-p[0]) > abs(q[1]-p[1])
        f.face(((P[0], P[1], zf), (Q[0], Q[1], zf), (Q[0], Q[1], zb), (P[0], P[1], zb)), cap, light=1.06 if level else .97, mapping=[PLAIN]*4)
        f.face(((p[0], p[1], zf), (q[0], q[1], zf), (Q[0], Q[1], zf), (P[0], P[1], zf)), cap, mapping=[PLAIN]*4)
        if under:
            f.face(((p[0], p[1], front), (q[0], q[1], front), (q[0], q[1], zf), (p[0], p[1], zf)), cap, light=.7, mapping=[PLAIN]*4)
    if ends:
        for i, s in ((0, -1), (-1, 1)):
            p, P = top[i], outer[i]
            c = ((p[0], p[1], zb), (p[0], p[1], zf), (P[0], P[1], zf), (P[0], P[1], zb))
            f.face(c if s < 0 else tuple(reversed(c)), cap, light=.9, mapping=[PLAIN]*4)


def ground_tone(ground, top, foot=.17, eaves=.10):
    """Walls darken softly towards the pavement and under the cornice."""
    def light(x, y):
        g = ground(x) if callable(ground) else ground
        a = max(0., 1.-(y-g)/2.4)
        b = max(0., 1.-(top-y)/1.5)
        return 1.-foot*min(1., a)**1.6-eaves*b
    return light


# --- windows --------------------------------------------------------------------------------------------------
def room(seed, *key):
    """A stable light for one room. About a third of them are on at night, one by one from dusk."""
    h = random.Random("%s|%s" % (seed, "|".join(str(k) for k in key))).random()
    return .06+h*1.35 if h < .34 else .80+(h-.34)*.29


def glass(f, a, b, y, h, z, seed, split=True, tint=GLAZE, kind=WINDOW):
    """Two sashes one above the other. The two halves skip the shader's middle bar: one-over-one."""
    if split:
        c = (a+b)/2
        f.face(((a, y, z), (c, y, z), (c, h, z), (a, h, z)), tint, kind, seed, mapping=((0, 1), (.465, 1), (.465, 0), (0, 0)))
        f.face(((c, y, z), (b, y, z), (b, h, z), (c, h, z)), tint, kind, seed, mapping=((.535, 1), (1, 1), (1, 0), (.535, 0)))
    else:
        f.face(((a, y, z), (b, y, z), (b, h, z), (a, h, z)), tint, kind, seed)


def eared(f, a, b, h, stone, t=.36, ear=.27, drop=.24, z=.07, flat=False, splits=()):
    """A limestone lintel with ears that reach down beside the opening. Several openings share one stone."""
    openings = [(a, b)] if not splits else list(splits)
    a, b = openings[0][0], openings[-1][1]
    if f.low:
        f.face(((a-ear, h, .02), (b+ear, h, .02), (b+ear, h+t, .02), (a-ear, h+t, .02)), stone)
        return
    z = .03 if flat else z
    f.face(((a-ear, h, z), (b+ear, h, z), (b+ear, h+t, z), (a-ear, h+t, z)), stone, mapping=[PLAIN]*4)
    ears = [(a-ear, a)]+[(q[1], r[0]) for q, r in zip(openings, openings[1:])]+[(b, b+ear)]
    for p, q in ears:
        f.face(((p, h-drop, z), (q, h-drop, z), (q, h, z), (p, h, z)), stone, mapping=[PLAIN]*4)
        if not flat and h < 7.:
            f.face(((p, h-drop, 0), (q, h-drop, 0), (q, h-drop, z), (p, h-drop, z)), stone, light=.7)
    if flat:
        return
    for p, q in openings:
        f.face(((p, h, 0), (q, h, 0), (q, h, z), (p, h, z)), stone, light=.7)
    f.face(((a-ear, h-drop, 0), (a-ear, h-drop, z), (a-ear, h+t, z), (a-ear, h+t, 0)), stone, light=.88)
    f.face(((b+ear, h-drop, z), (b+ear, h-drop, 0), (b+ear, h+t, 0), (b+ear, h+t, z)), stone, light=.88)


BLINDS = ("f0e4cd", "f0e4cd", "e8d3ad", "d9c7a6", "c9cfc0")


def blind(f, a, b, y, h, z, seed):
    """Many sashes have a blind or a curtain drawn part of the way: it keeps the panes from reading as holes."""
    r = random.Random("blind|%.6f" % seed)
    if seed < .5 and r.random() < .5:
        return                              # lit rooms mostly leave their curtains open
    if r.random() < .30:
        return
    drop = r.choice((.30, .36, .50, .50, .64))
    c = BLINDS[r.randrange(len(BLINDS))]
    m = .055*(b-a)+.012
    f.face(((a+m, h-(h-y)*drop, z), (b-m, h-(h-y)*drop, z), (b-m, h-.05*(h-y), z), (a+m, h-.05*(h-y), z)), c,
           light=[.96, .96, .80, .80])


def window(f, x, y, w, h, seed, *, deep=.16, stone=SILL, jamb="7d4536", head="ears", sill=True, split=True, cheap=False,
           t=.36, ear=.27, drop=.24, shades=True, tint=GLAZE):
    """Opening from y to h (h is the height of the window head, not its size)."""
    a, b = x-w/2, x+w/2
    if f.low:
        f.face(((a-.04, y-.05, .02), (b+.04, y-.05, .02), (b+.04, h, .02), (a-.04, h, .02)), GLAZE, WINDOW, seed)
        if head and not cheap:
            f.face(((a-.24, h, .025), (b+.24, h, .025), (b+.24, h+t, .025), (a-.24, h+t, .025)), stone)
        return
    if cheap:
        # Upper windows away from any path are flat but still framed (1). Those no street can see are plainer still (2).
        glass(f, a, b, y, h, .022, seed, False, tint)
        if sill and cheap < 2:
            f.bar(a-.12, b+.12, y-.17, y-.02, 0., .10, stone, ends=False, bottom=False)
        if cheap > 1:
            if head:
                f.face(((a-.22, h+.02, .03), (b+.22, h+.02, .03), (b+.22, h+t, .03), (a-.22, h+t, .03)), stone)
            return
        f.face(((a-.06, y-.04, .012), (b+.06, y-.04, .012), (b+.06, h+.03, .012), (a-.06, h+.03, .012)), mix(jamb, "33293a", .4))
        if shades:
            blind(f, a, b, y, h, .03, seed)
        if head:
            eared(f, a, b, h+.02, stone, t, ear, drop, flat=True)
        return
    f.cut(rect(a, b, y, h))
    f.jambs(rect(a, b, y, h), 0., -deep, jamb, light=.92)
    glass(f, a, b, y, h, -deep, seed, split, tint)
    if shades:
        blind(f, a, b, y, h, -deep+.012, seed)
    if sill:
        f.bar(a-.13, b+.13, y-.14, y+.015, -deep, .10, stone, ends=y < 6., top=y < 6.)
    if head == "ears":
        eared(f, a, b, h, stone, t, ear, drop)
    elif head == "flat":
        f.bar(a-.16, b+.16, h, h+t, 0., .06, stone, top=False)


def dentils(f, a, b, y, h, back, front, colour, pitch=.42, width=.19, painted=False):
    """Teeth under the cornice, real near the street and drawn by the shader elsewhere."""
    n = max(1, round((b-a)/pitch))
    if painted or f.low:
        k = n/9.
        f.face(((a, y, back), (b, y, back), (b, h, back), (a, h, back)), mix(colour, "8f6b56", .25), FRET, .95,
               mapping=((0, 1), (k, 1), (k, 0), (0, 0)))
        return
    for i in range(n):
        c = a+(i+.5)*(b-a)/n
        f.bar(c-width/2, c+width/2, y, h, back, front, colour, top=False)


# --- planting -------------------------------------------------------------------------------------------------
@lru_cache(maxsize=4)
def ico(detail):
    p = (1+5**.5)/2
    v = [(-1, p, 0), (1, p, 0), (-1, -p, 0), (1, -p, 0), (0, -1, p), (0, 1, p), (0, -1, -p), (0, 1, -p),
         (p, 0, -1), (p, 0, 1), (-p, 0, -1), (-p, 0, 1)]
    v = [tuple(np.array(q)/np.linalg.norm(q)) for q in v]
    t = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
         (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    for _ in range(detail):
        mid, out = {}, []
        def half(a, b):
            k = (min(a, b), max(a, b))
            if k not in mid:
                q = np.array(v[a])+np.array(v[b])
                v.append(tuple(q/np.linalg.norm(q)))
                mid[k] = len(v)-1
            return mid[k]
        for a, b, c in t:
            ab, bc, ca = half(a, b), half(b, c), half(c, a)
            out += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        t = out
    return np.array(v), np.array(t)


def clump(mesh, centre, radii, colour, seed, detail=1, lump=.13, low=.62, high=1.12, sun=None, floor=None):
    """One soft cushion of leaves: shaded from plum shadow below to a warm crown."""
    v, tris = ico(detail)
    rng = random.Random("clump|%s" % (seed,))
    waves = [(np.array([rng.gauss(0, 1) for _ in range(3)])*2.1, rng.uniform(0, math.tau)) for _ in range(4)]
    r = np.array(radii if not isinstance(radii, (int, float)) else (radii,)*3, float)
    bump = 1.+lump*sum(np.cos(v@k+p) for k, p in waves)/2.
    pos = np.array(centre)+v*r*bump[:, None]
    if floor is not None:
        pos[:, 1] = np.maximum(pos[:, 1], floor)
    nor = np.zeros_like(pos)
    a, b, c = pos[tris[:, 0]], pos[tris[:, 1]], pos[tris[:, 2]]
    fn = np.cross(b-a, c-a)
    for k in range(3):
        np.add.at(nor, tris[:, k], fn)
    size = np.linalg.norm(nor, axis=1)
    nor = np.where(size[:, None] > 1e-9, nor/np.maximum(size, 1e-9)[:, None], v)
    start = len(mesh.pos)
    warm = sun or mix(colour, "e8c869", .30)
    deep = mix(colour, "33293a", .34)
    for i in range(len(v)):
        t = v[i][1]*.5+.5
        tone = low+(high-low)*t+rng.uniform(-.045, .045)
        tint = mix(deep, colour, min(1., t*1.7)) if t < .59 else mix(colour, warm, (t-.59)*2.2*rng.uniform(.6, 1.))
        mesh.pos.append(tuple(pos[i]))
        mesh.nrm.append(tuple(nor[i]))
        mesh.col.append(rgb(tint, tone))
        mesh.uv.append(PLAIN)
        mesh.uv2.append((PAINT/16., 0.))
    mesh.idx.extend(int(start+k) for k in tris.ravel())


def leaf_tints(colour, sun=None):
    return mix(colour, "33293a", .34), colour, sun or mix(colour, "e8c869", .30)


def leaf(tints, t, rng):
    """Plum shadow below, the leaf's own colour, a warm crown."""
    deep, mid, warm = tints
    return mix(deep, mid, min(1., t*1.7)) if t < .59 else mix(mid, warm, min(1., (t-.59)*2.2*rng.uniform(.6, 1.)))


def skin(mesh, pos, tris, tones, tints):
    """Emit a smooth-shaded closed skin."""
    nor = np.zeros_like(pos)
    a, b, c = pos[tris[:, 0]], pos[tris[:, 1]], pos[tris[:, 2]]
    fn = np.cross(b-a, c-a)
    for k in range(3):
        np.add.at(nor, tris[:, k], fn)
    nor /= np.maximum(np.linalg.norm(nor, axis=1), 1e-9)[:, None]
    start = len(mesh.pos)
    for p, n, l, c in zip(pos, nor, tones, tints):
        mesh.pos.append(tuple(p))
        mesh.nrm.append(tuple(n))
        mesh.col.append(rgb(c, l))
        mesh.uv.append(PLAIN)
        mesh.uv2.append((PAINT/16., 0.))
    mesh.idx.extend(int(start+k) for k in tris.ravel())


def grid(sides, rings):
    """Triangles of a turned skin whose odd rings are shifted by half a step and which closes in one top corner."""
    tris = []
    for i in range(rings):
        for j in range(sides):
            k = (j+1) % sides
            p, q = i*sides+j, i*sides+k
            if i == rings-1:
                tris.append((p, q, rings*sides))
            else:
                u, v = (i+1)*sides+j, (i+1)*sides+k
                tris += [(p, q, u), (q, v, u)] if i % 2 == 0 else [(p, q, v), (p, v, u)]
    return tris


def dome(mesh, centre, radii, colour, seed, lump=.09, sides=9, rings=3, low=.60, high=1.12, sun=None, sink=.30):
    """A cushion without the underside nobody sees. centre is its middle, `sink` how far it reaches below."""
    rng = random.Random("dome|%s" % (seed,))
    waves = [(np.array([rng.gauss(0, 1) for _ in range(3)])*2.2, rng.uniform(0, math.tau)) for _ in range(4)]
    r = np.array(radii if not isinstance(radii, (int, float)) else (radii,)*3, float)
    tints, pos, tones, cols = leaf_tints(colour, sun), [], [], []
    turn = rng.uniform(0, math.tau)
    for i in range(rings+1):
        e = -sink+(math.pi/2+sink)*i/rings
        for j in range(sides if i < rings else 1):
            a = turn+math.tau*(j+.5*(i % 2))/sides
            n = np.array((math.cos(e)*math.cos(a), math.sin(e), -math.cos(e)*math.sin(a)))
            pos.append(np.array(centre)+n*r*(1.+lump*sum(math.cos(float(n@k)+p) for k, p in waves)/2.))
            h = i/rings
            tones.append(low+(high-low)*h+rng.uniform(-.045, .045))
            cols.append(leaf(tints, h, rng))
    skin(mesh, np.array(pos), np.array(grid(sides, rings)), tones, cols)


def crown(mesh, lobes, colour, seed, sides=13, rings=5, low=.58, high=1.12, sun=None):
    """One skin over several cushions (centre, radii): their union seen from its middle, so no triangle hides inside."""
    rng = random.Random("crown|%s" % (seed,))
    c = np.array([l[0] for l in lobes], float)
    r = np.array([l[1] for l in lobes], float)
    mid = c.mean(0)
    turn = rng.uniform(0, math.tau)
    v = []
    for i in range(rings+1):
        e = -.72+(math.pi/2+.72)*(i/rings)**.92
        for j in range(sides if i < rings else 1):
            a = turn+math.tau*(j+.5*(i % 2))/sides
            v.append((math.cos(e)*math.cos(a), math.sin(e), -math.cos(e)*math.sin(a)))
    v.append((0., -1., 0.))
    v = np.array(v)
    reach = np.zeros(len(v))
    for p, q in zip(c, r):
        o, d = (mid-p)/q, v/q
        A, B, C = (d*d).sum(1), (d@o), float(o@o)-1.
        disc = B*B-A*C
        reach = np.maximum(reach, np.where(disc > 0, (-B+np.sqrt(np.maximum(disc, 0)))/A, 0.))
    pos = mid+v*np.where(reach > 0, reach, .8*np.median(reach))[:, None]
    # flat underside, a little hollow
    pos[-1] = (mid[0], pos[:sides, 1].mean()+.12*(pos[:, 1].max()-pos[:sides, 1].mean()), mid[2])
    tris = grid(sides, rings)+[((j+1) % sides, j, len(v)-1) for j in range(sides)]
    lo, hi = pos[:, 1].min(), pos[:, 1].max()
    t = (pos[:, 1]-lo)/(hi-lo)
    near = reach/np.max(reach)
    tones = low+(high-low)*(.75*t+.25*near)+np.array([rng.uniform(-.045, .045) for _ in v])
    tints = leaf_tints(colour, sun)
    cols = [leaf(tints, min(1., .8*a+.2*b), rng) for a, b in zip(t, near)]
    tones[-1] = low*.9
    skin(mesh, pos, np.array(tris), tones, cols)


def world(pen, x, y, z):
    return pen.point(x, y, z)


def shrub(pen, x, z, y, size, colour, seed, squash=.86, soft=.09, sides=9):
    """A clipped round shrub sitting on the ground."""
    r = size/2
    px, py, pz = pen.point(x, y+r*squash*.62, z)
    dome(pen.mesh, (px, py, pz), (r, r*squash*1.15, r), colour, seed, soft, 6 if pen.low else sides, 2 if pen.low else 3, sink=.62)


def blossoms(pen, spots, colours, seed, size=.085, y=0., tilt=.45):
    """Round flowers like felt buttons. Spots are (x, z[, y[, outward normal]])."""
    if pen.low:
        return
    rng = random.Random("blossom|%s" % (seed,))
    for s in spots:
        centre = np.array((s[0], y+(s[2] if len(s) > 2 else 0.), s[1]))+np.array([rng.uniform(-.03, .03) for _ in range(3)])
        n = np.array(s[3] if len(s) > 3 else (rng.uniform(-.25, .25), 1., tilt+rng.uniform(-.2, .2)), float)
        n /= np.linalg.norm(n)
        u = np.cross(n, (0, 0, 1) if abs(n[2]) < .8 else (1, 0, 0))
        u /= np.linalg.norm(u)
        v = np.cross(n, u)
        r = size*rng.uniform(.8, 1.2)
        c = colours[rng.randrange(len(colours))]
        rim = [centre+r*(math.cos(math.tau*i/5)*u+math.sin(math.tau*i/5)*v) for i in range(5)]
        def out(d):
            d = d/np.linalg.norm(d)
            return (d[0]*pen.dx-d[2]*pen.dz, d[1], d[0]*pen.dz+d[2]*pen.dx)
        for i in range(5):
            a, b = rim[i], rim[(i+1) % 5]
            pen.face((tuple(centre+n*r*.55), tuple(a), tuple(b)), [mix(c, "e9a94e", .35), c, c], mapping=[PLAIN]*3,
                     normals=[out(n), out(n+(a-centre)/r*.8), out(n+(b-centre)/r*.8)])


def tree(mesh, base, height, spread, colour, seed, low=False, trunk="7b5847", lobes=8, sun=None, trunk_at=.42, flowers=None,
         stems=1, sides=13, rings=5, blooms=24):
    """A round-crowned street tree: forked trunk and a crown of overlapping cushions, wide below and domed above."""
    rng = random.Random("tree|%s" % (seed,))
    x, y, z = base
    pen = Pen.at(mesh, x, z, 0., low, y)
    top = height*(1-trunk_at)
    foot = height*trunk_at
    fork = foot*.78
    if stems > 1 and not low:
        for i in range(stems):
            a = math.tau*i/stems+.4
            d, e = .06*spread, .26*spread
            pen.tube((d*.6*math.cos(a), -.2, d*.6*math.sin(a)), (e*.55*math.cos(a), fork, e*.55*math.sin(a)), (height*.017, height*.012), trunk, 5, light=.95)
            pen.tube((e*.55*math.cos(a), fork-.04, e*.55*math.sin(a)), (e*1.2*math.cos(a), foot+top*.35, e*1.2*math.sin(a)), (height*.012, height*.007), trunk, 4, light=.9)
    else:
        pen.tube((0, -.3, 0), (0, fork, 0), (height*.036, height*.023), trunk, 5 if low else 7, light=.95)
        if not low:
            for i in range(3):
                a = rng.uniform(0, .8)+math.tau*i/3
                pen.tube((0, fork-.05, 0), (spread*.27*math.cos(a), foot+top*.38, spread*.27*math.sin(a)), (height*.020, height*.011), trunk, 5, light=.9)
    lumps = [((x, y+foot+top*.60, z), (spread*.31, top*.40, spread*.31))]
    turn = rng.uniform(0, math.tau)
    for i in range(lobes):
        a = turn+math.tau*i/lobes+rng.uniform(-.12, .12)
        r = spread*rng.uniform(.19, .235)
        lumps.append(((x+spread*.29*math.cos(a), y+foot+top*(.33+.11*(i % 2)+rng.uniform(-.03, .03)), z+spread*.29*math.sin(a)), (r, r*.84, r)))
    for i in range(max(3, lobes//2)):
        a = turn+.4+math.tau*i/max(3, lobes//2)
        r = spread*rng.uniform(.17, .21)
        lumps.append(((x+spread*.17*math.cos(a), y+foot+top*(.74+rng.uniform(-.03, .05)), z+spread*.17*math.sin(a)), (r, r*.86, r)))
    crown(mesh, lumps, colour, seed, 7 if low else sides, 3 if low else rings, sun=sun)
    if low:
        return
    if flowers:
        spots = []
        for i in range(blooms):
            (px, py, pz), (r, h, _) = lumps[1+rng.randrange(len(lumps)-1)]
            a, u = rng.uniform(0, math.tau), rng.uniform(.25, .95)
            q = math.sqrt(1-u*u)
            ox, oz = px-x+r*q*math.cos(a), pz-z+r*q*math.sin(a)
            spots.append((ox, oz, py-y+h*u, (q*math.cos(a), u, q*math.sin(a))))
        blossoms(pen, spots, flowers, seed, .11)


# --- ground and roofs -----------------------------------------------------------------------------------------
@lru_cache(maxsize=1)
def _heights():
    data = ROOT/"game/data"
    info = json.loads((data/"heightmap_4m.json").read_text())
    grid = np.frombuffer(zlib.decompress((data/"heightmap_4m.bin").read_bytes()), "<f2")
    return info, grid.reshape(info["rows"], info["cols"])


def terrain(x, z):
    """Height of the game's ground at a point of the world, on the same triangles that the game draws."""
    info, grid = _heights()
    u, v = (x-info["top_left_x_m"])/info["px_m"], (z-info["top_left_z_m"])/info["px_m"]
    i, j = int(u), int(v)
    fu, fv = u-i, v-j
    nw, ne, sw, se = (float(grid[j+b, i+a]) for a, b in ((0, 0), (1, 0), (0, 1), (1, 1)))
    return nw*(1-fu)+ne*(fu-fv)+se*fv if fu >= fv else nw*(1-fv)+sw*(fv-fu)+se*fu


def membrane(mesh, area, y, colour, warm, cool, size, seed, waves=5):
    """A flat roof whose colour drifts softly, as patched and sun-bleached roofs do. `area` is in model x, z."""
    rng = random.Random("membrane|%s" % (seed,))
    drift = [(rng.uniform(.12, .34), rng.uniform(.12, .34), rng.uniform(0, 6.3)) for _ in range(waves)]
    def tint(x, z):
        v = sum(math.sin(a*x+b*z+c) for a, b, c in drift)/waves
        return mix(colour, warm if v > 0 else cool, min(1., abs(v)*1.5))
    f = Pen.at(mesh, 0, 0)
    x0, z0, x1, z1 = area.bounds
    for i in range(math.ceil((x1-x0)/size)):
        for j in range(math.ceil((z1-z0)/size)):
            cell = area.intersection(rectangle(x0+i*size, z0+j*size, x0+(i+1)*size, z0+(j+1)*size))
            for g in ([cell] if isinstance(cell, Polygon) else getattr(cell, "geoms", [])):
                if not isinstance(g, Polygon) or g.area < 1e-4:
                    continue
                for tri in constrained_delaunay_triangles(g).geoms:
                    q = list(reversed(list(orient(tri, 1.).exterior.coords)[:3]))
                    f.face([(a, y, b) for a, b in q], [tint(a, b) for a, b in q], mapping=[PLAIN]*3)


# --- things people use ----------------------------------------------------------------------------------------
def lamp(f, x, y, z, s=1., hang=0., plain=False):
    """A square carriage lantern with a warm core. `hang` is the length of its chain."""
    w = .13*s
    f.bar(x-w, x+w, y-.24*s, y+.16*s, z-w, z+w, "ffd98c", LAMP, top=False, bottom=f.low, rear=not plain)
    if f.low:
        return
    def eave(r, h):
        return [(x-r, h, z+r), (x+r, h, z+r), (x+r, h, z-r), (x-r, h, z-r)]
    if plain:
        f.face(list(reversed(eave(w*1.2, y-.25*s))), IRON)
        lo = eave(1.55*w, y+.15*s)
        for i in range(4):
            f.face((lo[i], lo[(i+1) % 4], (x, y+.42*s, z)), IRON, light=1.1, mapping=[PLAIN]*3)
        f.face(((x-.03*s, y+.02*s, z-w), (x-.03*s, y+.08*s, z-w), (x-.03*s, y+.08*s, 0.), (x-.03*s, y+.02*s, 0.)), IRON)
        return
    p = .022*s
    for i in (-1, 1):
        for k in (-1, 1):
            # one face across each corner
            c, d, lo, hi = x+i*(w+p*.3), z+k*(w+p*.3), y-.27*s, y+.17*s
            q = ((c-i*2*p, lo, d+k*p*.6), (c+i*p*.6, lo, d-k*2*p), (c+i*p*.6, hi, d-k*2*p), (c-i*2*p, hi, d+k*p*.6))
            f.face(q if i*k > 0 else tuple(reversed(q)), IRON)
    f.face(list(reversed(eave(w*1.15, y-.25*s))), IRON)
    rows = [eave(1.5*w, y+.15*s), eave(.22*w, y+.40*s)] if s < 1.2 else [eave(1.5*w, y+.15*s), eave(1.5*w, y+.20*s), eave(.22*w, y+.40*s)]
    f.face(list(reversed(rows[0])), IRON, light=.8)
    for lo, hi in zip(rows, rows[1:]):
        for i in range(4):
            j = (i+1) % 4
            f.face((lo[i], lo[j], hi[j], hi[i]), IRON, light=1.15)
    if hang:
        f.bar(x-.016, x+.016, y+.38*s, y+.38*s+hang, z-.016, z+.016, IRON, top=False, bottom=False, rear=True)
    else:
        f.bar(x-.026*s, x+.026*s, y+.02*s, y+.07*s, 0., z-w, IRON)


def railing(f, a, b, y, h, z, colour=IRON, pitch=.17, posts=True, thick=.045, rail=.06, light=False):
    """Iron rail with pickets thin enough to look through."""
    f.bar(a, b, h-rail, h, z-.035, z+.035, colour, rear=not light, ends=False, bottom=not light)
    if f.low:
        return
    if light:
        f.face(((a, y+.05, z), (b, y+.05, z), (b, y+.10, z), (a, y+.10, z)), colour)
    else:
        f.bar(a, b, y+.05, y+.10, z-.02, z+.02, colour, ends=False, top=False, bottom=False, rear=True)
    n = max(1, round((b-a)/pitch))
    for i in range(1, n):
        x = a+(b-a)*i/n
        f.face(((x-thick/2, y+.08, z), (x+thick/2, y+.08, z), (x+thick/2, h-.03, z), (x-thick/2, h-.03, z)), colour)
    if posts:
        for x in (a, b):
            f.bar(x-.045, x+.045, y-.02, h+.07, z-.045, z+.045, colour, rear=True, bottom=False)


def bench(pen, x, z, y, length=1.7, wood="a5683f", iron=IRON, facing=1):
    """Two seat planks and two back planks on cast-iron ends."""
    s = facing
    a, b = x-length/2, x+length/2
    def plank(p, q, r, t):                       # a board seen from the front, from above and from behind
        z0, z1 = z+s*r, z+s*t
        pen.face(((a, y+p, z1), (b, y+p, z1), (b, y+q, z1), (a, y+q, z1)), wood, mapping=[PLAIN]*4)
        pen.face(((a, y+q, z1), (b, y+q, z1), (b, y+q, z0), (a, y+q, z0)), wood, light=1.08, mapping=[PLAIN]*4)
        pen.face(((b, y+p, z0), (a, y+p, z0), (a, y+q, z0), (b, y+q, z0)), wood, light=.9, mapping=[PLAIN]*4)
    plank(.42, .48, -.21, .0)
    plank(.42, .48, .03, .24)
    plank(.57, .72, -.30, -.25)
    plank(.76, .91, -.34, -.29)
    for c in (a+.16, b-.16):
        for d in (-.03, .03):
            for q in (((.24, 0.), (.17, 0.), (.15, .42), (.22, .42)), ((-.28, 0.), (-.20, 0.), (-.20, .42), (-.27, .42)), ((-.24, .40), (-.18, .40), (-.29, .93), (-.35, .93))):
                pen.face([(c+d, y+v, z+s*u) for u, v in q], iron, mapping=[PLAIN]*4)


def frame(f, a, b, y, h, z, colour, t=.07):
    """Four flat strips around a pane."""
    for r in ((a, b, y, y+t), (a, b, h-t, h), (a, a+t, y+t, h-t), (b-t, b, y+t, h-t)):
        f.face(((r[0], r[2], z), (r[1], r[2], z), (r[1], r[3], z), (r[0], r[3], z)), colour, mapping=[PLAIN]*4)


def shop_glass(f, a, b, y, h, z, seed, mullion=True, kind=SHOP, tint="c3d6cd"):
    """The shader's lit shop behind plain plate glass: at most the middle bar, no small panes."""
    u, v = (.285, .715) if mullion else (.53, .73)
    f.face(((a, y, z), (b, y, z), (b, h, z), (a, h, z)), tint, kind, seed, mapping=((u, .975), (v, .975), (v, .285), (u, .285)))


def awning(f, a, b, top, drop, out, colour, hem="efe0c3", stripe=None, valance=.26, cheeks=True):
    """A shed awning of heavy cloth: sloping top, side cheeks and a hanging valance with a pale hem."""
    lo = top-drop
    n = 1 if not stripe or f.low else max(3, round((b-a)/.62)) | 1
    for i in range(n):
        p, q = a+(b-a)*i/n, a+(b-a)*(i+1)/n
        c = stripe if i % 2 else colour
        f.face(((p, lo, out), (q, lo, out), (q, top, .04), (p, top, .04)), c, light=[.98, .98, 1.08, 1.08], mapping=[PLAIN]*4)
        f.face(((p, lo-valance, out), (q, lo-valance, out), (q, lo, out), (p, lo, out)), c, light=.9, mapping=[PLAIN]*4)
    if f.low:
        return
    f.face(((a, lo-valance-.05, out+.004), (b, lo-valance-.05, out+.004), (b, lo-valance+.01, out+.004), (a, lo-valance+.01, out+.004)), hem)
    if cheeks:
        for x, s in ((a, -1), (b, 1)):
            pts = ((x, lo-valance, .04), (x, lo-valance, out), (x, lo, out), (x, top, .04))
            f.face(pts if s < 0 else tuple(reversed(pts)), colour, light=.82, mapping=[PLAIN]*4)


def picture(f, kind, z, back=False):
    """What a shop sells, cut out of painted board: no words, no names. Fits a circle of 0.3 m."""
    def flat(pts, colour, dz=0.):
        f.region(Polygon(pts), z+(-dz if back else dz), colour, back=back)
    def disc(x, y, r, colour, dz=0., n=7, rx=None):
        flat([(x+(rx or r)*math.cos(math.tau*(i+.5)/n), y+r*math.sin(math.tau*(i+.5)/n)) for i in range(n)], colour, dz)
    if kind == "cup":
        flat([(-.17, .09), (-.12, -.13), (.09, -.13), (.14, .09)], "f7ecd8")
        flat([(.12, .06), (.23, .05), (.23, -.05), (.10, -.06), (.11, -.02), (.18, -.01), (.18, .02), (.125, .025)], "f7ecd8")
        flat([(-.21, -.16), (.17, -.16), (.13, -.20), (-.17, -.20)], "e2aa5e")
        for x in (-.07, .04):
            flat([(x-.02, .13), (x+.02, .13), (x+.045, .19), (x+.01, .25), (x-.025, .19)], "e7d3b2")
    elif kind == "cone":
        flat([(0., -.26), (.12, .0), (-.12, .0)], "d9a05f")
        disc(-.06, .06, .10, "f3b7ae", .004)
        disc(.07, .06, .10, "cfe0c0", .006)
        disc(.0, .17, .10, "fbeed4", .008)
    elif kind == "book":
        flat([(-.24, -.14), (0., -.19), (0., .13), (-.24, .18)], "f3e3c2")
        flat([(0., -.19), (.24, -.14), (.24, .18), (0., .13)], "dfc79e")
        flat([(-.27, -.17), (0., -.22), (.27, -.17), (.27, -.13), (0., -.18), (-.27, -.13)], "8f4a43", .004)
    elif kind == "flower":
        flat([(-.02, -.26), (.02, -.26), (.02, .0), (-.02, .0)], "6f8a4c")
        flat([(.0, -.18), (.14, -.12), (.03, -.10)], "6f8a4c")
        for i in range(5):
            a = math.tau*i/5+.31
            disc(.115*math.cos(a), .06+.115*math.sin(a), .085, "e98f7c", .004, 6)
        disc(0., .06, .065, "f2c14e", .008, 6)
    elif kind == "loaf":
        flat([(-.25, -.10), (.25, -.10), (.24, .05), (.17, .12), (0., .145), (-.17, .12), (-.24, .05)], "c98a4b")
        for x in (-.13, 0., .13):
            flat([(x-.04, -.03), (x-.01, -.04), (x+.05, .08), (x+.02, .09)], "f3dcae", .004)
    elif kind == "wheel":
        for i in range(10):
            a, b = math.tau*i/10, math.tau*(i+1)/10
            flat([(.17*math.cos(a), .17*math.sin(a)), (.23*math.cos(a), .23*math.sin(a)), (.23*math.cos(b), .23*math.sin(b)),
                  (.17*math.cos(b), .17*math.sin(b))], "f3e3c2")
        for i in range(3):
            a = math.pi*i/3+.2
            c, s = math.cos(a), math.sin(a)
            flat([(-.18*c+.012*s, -.18*s-.012*c), (.18*c+.012*s, .18*s-.012*c), (.18*c-.012*s, .18*s+.012*c), (-.18*c-.012*s, -.18*s+.012*c)], "e2aa5e")


def hanging_sign(f, x, y, kind, board="4a5d5c", out=.95, r=.40):
    """A round picture sign on an iron arm, turned towards the people who come along the street."""
    if f.low:
        return
    t = f.turn(x)
    c = out-r
    t.bar(0., out+.04, y+r+.13, y+r+.17, -.02, .02, IRON, rear=True, ends=False)
    for d in (-.2, .2):
        t.face(((c+d-.012, y+r*.86, 0.), (c+d+.012, y+r*.86, 0.), (c+d+.012, y+r+.14, 0.), (c+d-.012, y+r+.14, 0.)), IRON)
    rim = [(c+r*math.cos(math.tau*(i+.5)/10), y+r*math.sin(math.tau*(i+.5)/10)) for i in range(10)]
    for z, back in ((.028, False), (-.028, True)):
        t.region(Polygon(rim), z, board, back=back)
        s = Pen.at(f.mesh, 0, 0)
        s.x, _, s.z = t.point(c, 0, 0)
        s.dx, s.dz, s.lift = t.dx, t.dz, t.lift+y
        picture(s, kind, z+(-.008 if back else .008), back)
    for p, q in zip(rim, rim[1:]+rim[:1]):
        t.face(((p[0], p[1], .028), (p[0], p[1], -.028), (q[0], q[1], -.028), (q[0], q[1], .028)), GILT, mapping=[PLAIN]*4)


def bowl(pen, x, z, y, s=1., kind="cone", key=0, clay="d9cdb8", flowers=None):
    """The big round planters of Main Street: pale concrete, an evergreen in the middle, something soft around it."""
    if pen.low:
        px, py, pz = pen.point(x, y+.5*s, z)
        dome(pen.mesh, (px, py+.45*s, pz), (.55*s, 1.1*s, .55*s), LEAF, ("bowl", key), .06, 6, 2, sink=1.)
        return
    pen.lathe(x, z, [(y-.15, .42*s), (y+.60*s, .60*s), (y+.76*s, .62*s)], clay, 8)
    if kind == "cone":
        dome(pen.mesh, pen.point(x, y+1.02*s, z), (.36*s, 1.10*s, .36*s), LEAF_DEEP, ("cone", key), .07, 7, 3, sink=.42)
    else:
        dome(pen.mesh, pen.point(x, y+.98*s, z), (.44*s, .52*s, .44*s), LEAF, ("round", key), .10, 7, 3, sink=.5)
    dome(pen.mesh, pen.point(x, y+.72*s, z), (.60*s, .24*s, .60*s), "7f9a4c", ("fringe", key), .14, 8, 2, sink=.05)
    if flowers:
        rng = random.Random("bowl %s" % (key,))
        spots = []
        for i in range(5):
            a = math.tau*(i+rng.uniform(-.2, .2))/5
            spots.append((x+.50*s*math.cos(a), z+.50*s*math.sin(a), y+.88*s, (math.cos(a)*.7, 1., math.sin(a)*.7)))
        blossoms(pen, spots, flowers, ("bowl", key), .095*s)


def pot_plant(pen, x, z, y, s=1., clay="b9705a", leaf=LEAF, key=0, sun=None):
    """A flower pot with one soft cushion in it."""
    pen.lathe(x, z, [(y, .13*s), (y+.26*s, .18*s)], clay, 6)
    dome(pen.mesh, pen.point(x, y+.38*s, z), (.27*s, .25*s, .27*s), leaf, ("pp", key), .14, 6, 2, sink=.5, sun=sun)


def chair(pen, x, z, y, angle, colour=IRON):
    """A light café chair; it looks along its own +z."""
    c = Pen.at(pen.mesh, 0, 0)
    c.x, _, c.z = pen.point(x, 0, z)
    ca, sa = math.cos(angle), math.sin(angle)
    c.dx, c.dz, c.lift, c.low = pen.dx*ca-pen.dz*sa, pen.dz*ca+pen.dx*sa, pen.lift+y, pen.low
    c.bar(-.21, .21, .43, .47, -.20, .22, colour, bottom=False)
    c.face(((-.21, .60, -.24), (.21, .60, -.24), (.21, .90, -.27), (-.21, .90, -.27)), colour)
    for a in (-.19, .19):
        c.face(((a-.022, 0., -.23), (a+.022, 0., -.23), (a+.022, .62, -.235), (a-.022, .62, -.235)), colour)
        c.face(((a-.022, 0., .22), (a+.022, 0., .22), (a+.022, .43, .20), (a-.022, .43, .20)), colour)


def cafe_table(pen, x, z, y, turn=0., seats=2, colour=IRON, top="d9c4a0"):
    """A round table with its chairs pulled up and one cup on it."""
    if pen.low:
        return
    n = 8
    ring = [(x+.36*math.cos(math.tau*(i+.5)/n), z-.36*math.sin(math.tau*(i+.5)/n)) for i in range(n)]
    pen.face([(a, y+.74, b) for a, b in ring], top, mapping=[PLAIN]*n)
    for p, q in zip(ring, ring[1:]+ring[:1]):
        pen.face(((p[0], y+.68, p[1]), (q[0], y+.68, q[1]), (q[0], y+.74, q[1]), (p[0], y+.74, p[1])), colour, mapping=[PLAIN]*4)
    pen.tube((x, y, z), (x, y+.7, z), (.09, .035), colour, 4)
    pen.tube((x+.12, y+.74, z+.08), (x+.12, y+.84, z+.08), (.035, .055), "f7ecd8", 5)
    for i in range(seats):
        a = turn+math.tau*i/seats
        chair(pen, x+.62*math.sin(a), z+.62*math.cos(a), y, math.pi-a)


def umbrella(pen, x, z, y, colour="d9714a", r=1.25, height=2.55):
    """A market umbrella."""
    n = 8
    def rim(i, k, h):
        a = math.tau*(i+.5)/n
        return (x+r*k*math.cos(a), y+h, z-r*k*math.sin(a))
    for i in range(n):
        c = colour if i % 2 else mix(colour, "f3dcae", .16)
        pen.face((rim(i, 1, height-.42), rim(i+1, 1, height-.42), (x, y+height, z)), c, light=[.95, .95, 1.1], mapping=[PLAIN]*3)
        if not pen.low:
            pen.face((rim(i, 1, height-.60), rim(i+1, 1, height-.60), rim(i+1, 1, height-.42), rim(i, 1, height-.42)), c, light=.9, mapping=[PLAIN]*4)
    pen.tube((x, y, z), (x, y+height+.1, z), .03, "b98a5a", 4)


def bicycle(pen, x, z, y, angle=0., colour="c9584a", lean=.10, basket=True):
    """A town bicycle with a basket: two rings, a few tubes, a saddle."""
    c = Pen.at(pen.mesh, 0, 0)
    c.x, _, c.z = pen.point(x, 0, z)
    ca, sa = math.cos(angle), math.sin(angle)
    c.dx, c.dz, c.lift = pen.dx*ca-pen.dz*sa, pen.dz*ca+pen.dx*sa, pen.lift+y
    def p(u, v, w=0.):
        return (u, v, w-lean*v)
    R = .34
    for cx in (-.52, .52):
        n = 11
        for i in range(n):
            a, b = math.tau*i/n, math.tau*(i+1)/n
            q = [p(cx+r*math.cos(t), R+r*math.sin(t)) for r, t in ((R, a), (R, b), (R-.055, b), (R-.055, a))]
            c.face(q, INK, mapping=[PLAIN]*4)
        for i in range(3):
            a = math.pi*i/3+.3
            u, v = .30*math.cos(a), .30*math.sin(a)
            c.face((p(cx-u-.006, R-v), p(cx-u+.006, R-v), p(cx+u+.006, R+v), p(cx+u-.006, R+v)), "cdbfae", mapping=[PLAIN]*4)
    for a, b, r in ((( -.52, R), (-.05, R-.04), .018), ((-.52, R), (-.20, .80), .016), ((-.05, R-.04), (-.20, .80), .022),
                    ((-.05, R-.04), (.36, .78), .024), ((-.18, .74), (.34, .84), .022), ((.52, R), (.33, .98), .02)):
        c.tube(p(*a), p(*b), r, colour, 3)
    c.bar(-.32, -.08, .84, .89, -.09-lean*.86, .09-lean*.86, "7a4b36", rear=True, bottom=False, ends=False)
    c.tube(p(.30, .99, -.27), p(.30, .99, .27), .016, IRON, 3)
    if basket:
        c.bar(.40, .68, .70, .93, -.15-lean*.8, .15-lean*.8, "c99a5e", rear=True, bottom=False, top=False)
        dome(c.mesh, c.point(.54, .93, -lean*.8), (.15, .14, .15), "e9a0a0", ("basket", round(x, 2)), .12, 6, 2, sink=.2)


def lights(mesh, p, q, sag=.9, n=9, wire=IRON, every=1):
    """A garland of warm bulbs between two points (model x, y, z)."""
    f = Pen.at(mesh, 0, 0)
    pts = []
    for i in range(n+1):
        t = i/n
        pts.append(tuple(p[k]+(q[k]-p[k])*t-(4*sag*t*(1-t) if k == 1 else 0.) for k in range(3)))
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        f.face((a, b, (b[0], b[1]+.022, b[2]), (a[0], a[1]+.022, a[2])), wire, mapping=[PLAIN]*4)
        if i and i % every == 0:
            x, y, z = a
            r = .062
            f.face(((x-r, y-.09, z), (x, y-.18, z), (x+r, y-.09, z), (x, y, z)), "ffe0a0", LAMP, mapping=[PLAIN]*4)
            f.face(((x, y-.09, z-r), (x, y-.18, z), (x, y-.09, z+r), (x, y, z)), "ffe0a0", LAMP, mapping=[PLAIN]*4)


def fan(pen, x, z, y, r=.8, h=.4, shell="cbbca6", blade="6f5f61"):
    """The round top of a cooling unit."""
    n = 8
    def at(i, k, v):
        a = math.tau*(i+.5)/n
        return (x+r*k*math.cos(a), v, z-r*k*math.sin(a))
    for i in range(n):
        pen.face((at(i, 1, y), at(i+1, 1, y), at(i+1, 1, y+h), at(i, 1, y+h)), shell, mapping=[PLAIN]*4)
        pen.face((at(i, 1, y+h), at(i+1, 1, y+h), at(i+1, .84, y+h), at(i, .84, y+h)), shell, light=1.08, mapping=[PLAIN]*4)
    pen.face([at(i, .84, y+h-.06) for i in range(n)], blade, mapping=[PLAIN]*n)
    pen.face([at(i, .24, y+h-.03) for i in range(n)], shell, mapping=[PLAIN]*n)


def save(path, name, mesh, hulls=()):
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    return glb.write(path, [mesh.glb_mesh(name)]+list(hulls))
