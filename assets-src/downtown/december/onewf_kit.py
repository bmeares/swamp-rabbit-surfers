"""Shared tools for the two tall buildings at Main and Washington.

ONE Greenville (one_greenville.py) and 15 S. Main (wells_fargo_center.py) are
whole buildings, not skins: walls, roofs and the first six metres of street
life. They use the December kit's wall frame, letters and finish codes
(historic.py) and add what a whole building needs: outlines with mitred
corners, roofs, openings with real reveals, rounded posts, shrubs and shop
windows with things standing in them.

Coordinates are metres in the City block's own frame: x east, z south, y up
from the block's grade. Every wall is named by its left and right end as seen
from outside. No randomness except `pick`, which only depends on its numbers.
"""
import json
import math
import os
import sys
from functools import lru_cache
from pathlib import Path

import numpy as np
from shapely import Polygon, constrained_delaunay_triangles
from shapely.geometry.polygon import orient

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))

import glb  # noqa: E402
from historic import (Face, PAINT, BRICK, STONE, WINDOW, SHOP, LAMP, NEON, METAL,  # noqa: E402,F401
                      FRET, FLUTE, OFFICE, typeface)

CATALOG = ROOT / "game/assets/v2/downtown/downtown_catalog.json"


def rgb(colour, light=1.):
    """Six hex digits and a light factor, or a list that is already a colour."""
    if not isinstance(colour, str):
        return colour
    return [min(1., int(colour[i:i+2], 16)*light/255.) for i in (0, 2, 4)]+[1.]


def blend(a, b, t):
    """A colour between two hex colours."""
    p, q = rgb(a), rgb(b)
    return "".join("%02x" % round(255*(p[i]+(q[i]-p[i])*t)) for i in range(3))


def pick(*keys):
    """A stable number from 0 to 1 for a window, a leaf or a paving stone."""
    n = 2166136261
    for k in keys:
        n = ((n ^ (int(round(k*16))+7919)) * 16777619) & 0xffffffff
        n ^= n >> 13
    return ((n*2654435761 & 0xffffffff) >> 8) / 16777216.


def lit(*keys):
    """Room number of a window that is lit at night."""
    return .10+.42*pick(*keys, 3)


def dark(*keys):
    """Room number of a window that stays dark at night."""
    return .82+.17*pick(*keys, 5)


@lru_cache(None)
def letters(words, weight, coarse=14.):
    """The house face as triangles, like the kit's `letters` but with fewer
    points on the curves: signs here are a hand or two high."""
    from fontTools.pens.basePen import BasePen
    font = typeface(weight)
    glyphs = font.getGlyphSet()

    class Outline(BasePen):
        def __init__(self):
            super().__init__(glyphs)
            self.paths = []

        def _moveTo(self, p):
            self.paths.append([p])

        def _lineTo(self, p):
            self.paths[-1].append(p)

        def _qCurveToOne(self, mid, end):
            a = self.paths[-1][-1]
            for t in (.33, .67, 1.):
                self._lineTo(tuple((1-t)**2*a[i]+2*t*(1-t)*mid[i]+t*t*end[i] for i in range(2)))
    x, out = 0., []
    for ch in words:
        name = font.getBestCmap()[ord(ch)]
        pen = Outline()
        glyphs[name].draw(pen)
        shape = Polygon()
        for path in pen.paths:
            shape = shape.symmetric_difference(Polygon(path).buffer(0))
        for tri in constrained_delaunay_triangles(shape.simplify(coarse)).geoms:
            out.append([(px+x, py) for px, py in list(orient(tri, 1.).exterior.coords)[:3]])
        x += glyphs[name].width+58
    high = font["OS/2"].sCapHeight
    return tuple(tuple((px/(x-58)-.5, py/high) for px, py in tri) for tri in out)


class Mesh:
    def __init__(self):
        self.pos, self.nrm, self.col, self.uv, self.uv2, self.idx = [], [], [], [], [], []

    @property
    def triangles(self):
        return len(self.idx)//3

    def poly(self, pts, colour, kind=PAINT, room=0., light=1., uv=None, normals=None):
        """Three or four corners, counter-clockwise from the side that is seen.
        `light` may be one number or one for each corner."""
        p, q, r = pts[:3]
        a, b, c = (q[i]-p[i] for i in range(3))
        d, e, f = (r[i]-p[i] for i in range(3))
        n = b*f-c*e, c*d-a*f, a*e-b*d
        size = math.hypot(*n)
        if size < 1e-7:
            if len(pts) < 4:
                return
            p, q, r = pts[0], pts[2], pts[3]
            a, b, c = (q[i]-p[i] for i in range(3))
            d, e, f = (r[i]-p[i] for i in range(3))
            n = b*f-c*e, c*d-a*f, a*e-b*d
            size = math.hypot(*n)
            if size < 1e-7:
                return
        n = tuple(v/size for v in n)
        start = len(self.pos)
        self.pos.extend(tuple(float(v) for v in v3) for v3 in pts)
        self.nrm.extend(normals if normals is not None else [n]*len(pts))
        if isinstance(light, (int, float)):
            self.col.extend([rgb(colour, light)]*len(pts))
        else:
            self.col.extend(rgb(colour, v) for v in light)
        self.uv.extend(uv if uv is not None else ((0, 1), (1, 1), (1, 0), (0, 0))[:len(pts)])
        self.uv2.extend([(kind/16., room)]*len(pts))
        self.idx.extend((start, start+1, start+2))
        if len(pts) == 4:
            self.idx.extend((start, start+2, start+3))

    def glb_mesh(self, name):
        return {"name": name, "pos": np.array(self.pos, np.float32), "nrm": np.array(self.nrm, np.float32),
                "col": np.array(self.col, np.float32), "uv": np.array(self.uv, np.float32),
                "uv2": np.array(self.uv2, np.float32), "idx": np.array(self.idx, np.uint32)}


class Wall(Face):
    """A wall between its left and right end, seen from outside.
    x runs from the left end, y up, z out from the wall towards the viewer."""

    def __init__(self, mesh, left, right, origin):
        super().__init__(mesh, right, left, origin)

    def sub(self, x0, x1, z=0.):
        """A shorter wall on this wall, moved out by z."""
        w = Wall.__new__(Wall)
        w.mesh, w.top, w.width, w.dx, w.dz = self.mesh, self.top, x1-x0, self.dx, self.dz
        w.x, _, w.z = self.point(x0, 0, z)
        return w

    def side(self, x, z0, z1):
        """The wall that runs along this one's depth at x, seen from the right
        if z1 < z0 and from the left if z1 > z0."""
        w = Wall.__new__(Wall)
        w.mesh, w.top, w.width = self.mesh, self.top, abs(z1-z0)
        s = 1. if z1 > z0 else -1.
        w.x, _, w.z = self.point(x, 0, z0)
        w.dx, w.dz = -self.dz*s, self.dx*s
        return w

    def at(self, x, z=0.):
        """Local x and z of a spot on the wall."""
        p = self.point(x, 0, z)
        return p[0], p[2]

    def poly(self, pts, colour, kind=PAINT, room=0., light=1., mapping=None):
        self.mesh.poly([self.point(*p) for p in pts], colour, kind, room, light, mapping)

    def quad(self, x0, x1, y0, y1, z, colour, kind=PAINT, room=0., light=1., uv=None):
        """uv is (left, right, top, bottom)."""
        m = None
        if uv is not None:
            l, r, t, b = uv
            m = ((l, b), (r, b), (r, t), (l, t))
        self.poly(((x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)), colour, kind, room, light, m)

    def glass(self, x0, x1, y0, y1, z, colour, room, lights=1, frame=True, light=1.):
        """Clear modern glass from the kit's sash window: only part of the
        pattern is used, so there is no cross in the middle, and the roller
        blind comes down to a different height behind each pane."""
        if lights == 1:
            uv = (.040 if frame else .17, .47, .02, .455)
        else:
            uv = (.040 if frame else .19, .96 if frame else .81, .02, .455)
        self.quad(x0, x1, y0, y1, z, colour, WINDOW, room, light, uv)

    def reveal(self, x0, x1, y0, y1, out, inn, colour, sill=None, head=None, light=1.):
        """The four inside faces of an opening."""
        self.poly(((x0, y0, out), (x0, y0, inn), (x0, y1, inn), (x0, y1, out)), colour, light=.80*light)
        self.poly(((x1, y0, inn), (x1, y0, out), (x1, y1, out), (x1, y1, inn)), colour, light=.90*light)
        self.poly(((x0, y1, inn), (x1, y1, inn), (x1, y1, out), (x0, y1, out)), head or colour, light=.60*light)
        self.poly(((x0, y0, out), (x1, y0, out), (x1, y0, inn), (x0, y0, inn)), sill or colour, light=1.08*light)

    def bar(self, x0, x1, y0, y1, back, front, colour, kind=PAINT, ends="lrtb", light=1.):
        """A box on the wall. `ends` names the sides that can be seen."""
        self.quad(x0, x1, y0, y1, front, colour, kind, light=light)
        if "t" in ends:
            self.poly(((x0, y1, front), (x1, y1, front), (x1, y1, back), (x0, y1, back)), colour, kind, light=1.07*light)
        if "b" in ends:
            self.poly(((x0, y0, back), (x1, y0, back), (x1, y0, front), (x0, y0, front)), colour, kind, light=.62*light)
        if "l" in ends:
            self.poly(((x0, y0, back), (x0, y0, front), (x0, y1, front), (x0, y1, back)), colour, kind, light=.86*light)
        if "r" in ends:
            self.poly(((x1, y0, front), (x1, y0, back), (x1, y1, back), (x1, y1, front)), colour, kind, light=.90*light)

    def lapped(self, x0, x1, y0, y1, z, step, colour, lip=.05, light=1.):
        """Horizontal ribs, each leaning over a shadow line."""
        n = max(1, round((y1-y0)/step))
        h = (y1-y0)/n
        for i in range(n):
            y = y0+i*h
            self.poly(((x0, y, z+lip), (x1, y, z+lip), (x1, y+h, z+.004), (x0, y+h, z+.004)), colour,
                      light=((.90, .90, 1.05, 1.05) if i % 2 else (.86, .86, 1.01, 1.01)) if light == 1. else light)
            self.poly(((x0, y, z), (x1, y, z), (x1, y, z+lip), (x0, y, z+lip)), colour, light=.42*light)

    def panes(self, x0, x1, y0, y1, z, colour, room, rail=.33):
        """A framed office window with two lights and a rail above the middle."""
        t = .48-rail/(1.-rail)*.48 if rail < .5 else .0
        self.quad(x0, x1, y0, y1, z, colour, WINDOW, room, 1., (0., 1., t, 1.))

    def clear(self, x0, x1, y0, y1, z, colour, room, blind=False, light=1.):
        """Frameless glass. Most panes use the lower half of the kit's sash,
        where no roller blind can reach; `blind` takes the upper half."""
        self.quad(x0, x1, y0, y1, z, colour, WINDOW, room, light, (.54, .80, .03, .455) if blind else (.54, .80, .52, .93))

    def ribbon(self, x0, x1, y0, y1, z, colour, rooms, bars, frame, rail=.30, t=.045):
        """A wide modern window: clear glass behind thin metal bars."""
        n = len(rooms)
        for i, room in enumerate(rooms):
            self.clear(x0+(x1-x0)*i/n, x0+(x1-x0)*(i+1)/n, y0, y1, z, colour, room, pick(room, i) < .4)
        for i in range(bars+1):
            x = min(max(x0+(x1-x0)*i/bars, x0+t), x1-t)
            self.quad(x-t, x+t, y0, y1, z+.035, frame)
        y = y1-(y1-y0)*rail
        self.quad(x0, x1, y-t, y+t, z+.03, frame, light=1.03)

    def words(self, text, x, y, z, width, height, colour, kind=PAINT, weight=740, depth=0., shadow="6b4a3a"):
        """Letters in the house face, with a shadow behind when they stand out."""
        for tri in letters(text, weight, 14. if height < .5 else 5.):
            if depth:
                self.poly(tuple((x+u*width+.35*depth, y+v*height-.35*depth, z) for u, v in tri), shadow)
            self.poly(tuple((x+u*width, y+v*height, z+depth) for u, v in tri), colour, kind)


def ring(points):
    """Corners in the order left to right as seen from outside."""
    p = [tuple(map(float, q[:2])) for q in points]
    if p[0] == p[-1]:
        p = p[:-1]
    area = sum(p[i][0]*p[(i+1) % len(p)][1]-p[(i+1) % len(p)][0]*p[i][1] for i in range(len(p)))
    return p if area < 0 else p[::-1]


def offsets(pts, closed, square=True):
    """For each corner the direction that keeps mitred edges parallel."""
    n = len(pts)
    norm = []
    for i in range(n if closed else n-1):
        a, b = pts[i], pts[(i+1) % n]
        size = math.dist(a, b)
        norm.append((-(b[1]-a[1])/size, (b[0]-a[0])/size))
    out = []
    for i in range(n):
        if closed:
            p, q = norm[i-1], norm[i]
        else:
            p, q = norm[max(0, i-1)], norm[min(i, n-2)]
        k = 1.+p[0]*q[0]+p[1]*q[1]
        k = max(k, .34)
        out.append(((p[0]+q[0])/k, (p[1]+q[1])/k))
    return out


def sweep(mesh, pts, profile, colours, origin, closed=True, kind=PAINT, caps=(), lights=None):
    """Run a profile of (out, y) points around an outline. The profile is
    traced from below, around the outside and back over the top."""
    n = len(pts)
    off = offsets(pts, closed)
    ox, oz = origin[0], origin[2]

    def at(i, j):
        o, y = profile[j]
        return pts[i][0]-ox+off[i][0]*o, y, pts[i][1]-oz+off[i][1]*o

    for j in range(len(profile)-1):
        (o0, y0), (o1, y1) = profile[j], profile[j+1]
        colour = colours if isinstance(colours, str) else colours[j]
        if colour is None:
            continue
        if lights is not None:
            light = lights[j]
        else:
            size = math.hypot(o1-o0, y1-y0) or 1.
            up, front = (o0-o1)/size, (y1-y0)/size
            light = 1.06*max(0, up)+1.*max(0, front)+.62*max(0, -up)+.80*max(0, -front)
            light = min(1.08, light/(abs(up)+abs(front)))
        for i in range(n if closed else n-1):
            k = (i+1) % n
            mesh.poly((at(i, j), at(k, j), at(k, j+1), at(i, j+1)), colour, kind, light=light)
    for end in caps:
        i, k = (0, 1) if end == "l" else (n-1, n-2)
        away = (pts[i][0]-pts[k][0], pts[i][1]-pts[k][1])
        colour = colours if isinstance(colours, str) else next(c for c in colours if c)
        for tri in constrained_delaunay_triangles(Polygon(profile).buffer(0)).geoms:
            v = [(pts[i][0]-ox+off[i][0]*o, y, pts[i][1]-oz+off[i][1]*o) for o, y in list(tri.exterior.coords)[:3]]
            a, b = np.subtract(v[1], v[0]), np.subtract(v[2], v[0])
            face = np.cross(a, b)
            if face[0]*away[0]+face[2]*away[1] < 0:
                v = v[::-1]
            mesh.poly(v, colour, light=.88)


def flat(mesh, shape, y, colour, origin, kind=PAINT, light=1., down=False):
    """A level surface from a polygon in world x and z."""
    ox, oz = origin[0], origin[2]
    for part in (shape.geoms if hasattr(shape, "geoms") else [shape]):
        if part.is_empty or part.area < 1e-3 or part.geom_type != "Polygon":
            continue
        for tri in constrained_delaunay_triangles(part).geoms:
            t = list(orient(tri, 1. if down else -1.).exterior.coords)[:3]
            uv = [((x-ox)*.25, (z-oz)*.25) for x, z in t]
            mesh.poly([(x-ox, y, z-oz) for x, z in t], colour, kind, light=light, uv=uv)


def block(mesh, corners, y0, y1, colour, origin, top=None, bevel=.12, kind=PAINT, light=1., under=False):
    """A chunky solid with a softened upper edge: roof units, planters, steps."""
    r = ring(corners)
    prof = [(0., y0), (0., y1-bevel), (-bevel, y1)] if bevel else [(0., y0), (0., y1)]
    cols = [colour]*(len(prof)-1)
    lights = [light, 1.05*light][:len(prof)-1]
    sweep(mesh, r, prof, cols, origin, kind=kind, lights=lights)
    off = offsets(r, True)
    cap = Polygon([(p[0]-o[0]*bevel, p[1]-o[1]*bevel) for p, o in zip(r, off)])
    flat(mesh, cap, y1, top or colour, origin, light=1.06*light)
    if under:
        flat(mesh, Polygon(r), y0, colour, origin, light=.55*light, down=True)


def rect(x, z, w, d, turn=0.):
    """Four corners around a centre, turned about the vertical."""
    c, s = math.cos(turn), math.sin(turn)
    return [(x+u*c-v*s, z+u*s+v*c) for u, v in ((-w/2, -d/2), (w/2, -d/2), (w/2, d/2), (-w/2, d/2))]


def lathe(mesh, x, z, profile, colours, origin, sides=10, kind=PAINT, smooth=True, turn=0., light=1., room=0.):
    """A round thing standing at world x, z: (radius, y) points from below."""
    ox, oz = origin[0], origin[2]
    cx, cz = x-ox, z-oz
    n = len(profile)
    slope = []
    for j in range(n-1):
        (r0, y0), (r1, y1) = profile[j], profile[j+1]
        size = math.hypot(r1-r0, y1-y0) or 1.
        slope.append(((y1-y0)/size, (r0-r1)/size))
    vert = []
    for j in range(n):
        near = [slope[k] for k in (j-1, j) if 0 <= k < n-1]
        a = sum(s[0] for s in near)
        b = sum(s[1] for s in near)
        size = math.hypot(a, b) or 1.
        vert.append((a/size, b/size))
    for i in range(sides):
        a, b = turn+math.tau*i/sides, turn+math.tau*(i+1)/sides
        for j in range(n-1):
            (r0, y0), (r1, y1) = profile[j], profile[j+1]
            colour = colours if isinstance(colours, str) else colours[j]

            def p(t, r, y):
                return cx+math.sin(t)*r, y, cz+math.cos(t)*r

            def nn(t, s):
                return math.sin(t)*s[0], s[1], math.cos(t)*s[0]
            sharp = [slope[j], slope[j]]
            for e, k in ((0, j), (1, j+1)):
                if smooth and vert[k][0]*slope[j][0]+vert[k][1]*slope[j][1] > .80:
                    sharp[e] = vert[k]
            pts = [p(a, r0, y0), p(b, r0, y0), p(b, r1, y1), p(a, r1, y1)]
            nor = [nn(a, sharp[0]), nn(b, sharp[0]), nn(b, sharp[1]), nn(a, sharp[1])]
            shade = light*(.93+.07*slope[j][0]+.10*slope[j][1])
            if r0 < 1e-4:
                pts, nor = [pts[0], pts[2], pts[3]], [nor[0], nor[2], nor[3]]
            elif r1 < 1e-4:
                pts, nor = pts[:3], nor[:3]
            mesh.poly(pts, colour, kind, room, shade, normals=nor if smooth else None)


def shrub(mesh, x, z, y, r, h, colour, origin, key=0, sides=6, spots=None, full=True, blooms=3):
    """A clipped little bush, no two quite the same."""
    a = pick(key, 1)
    w = .92+.16*pick(key, 2)
    top = blend(colour, "d6cf6a", .22)
    if full:
        lathe(mesh, x, z, [(r*.70*w, y), (r*w, y+h*.42), (r*.70, y+h*.82), (0., y+h)],
              [blend(colour, "2f4a45", .30), colour, top], origin, sides, turn=a*2.)
    else:
        lathe(mesh, x, z, [(r*.86*w, y), (r*.92*w, y+h*.45), (0., y+h)], [blend(colour, "2f4a45", .22), top], origin, sides, turn=a*2.)
    if spots:
        for i in range(blooms):
            t = math.tau*(i+.3*pick(key, i, 9))/blooms+a
            v = y+h*(.58+.20*pick(key, i, 4))
            rr = r*(.90-.30*(v-y-h*.4)/h)
            bloom(mesh, x+math.sin(t)*rr, v, z+math.cos(t)*rr, .085+.03*pick(key, i, 6), spots, origin, t)


def bloom(mesh, x, y, z, r, colour, origin, turn=0.):
    """One flower: a small tilted diamond that reads from any side."""
    ox, oz = origin[0], origin[2]
    x, z = x-ox, z-oz
    s, c = math.sin(turn), math.cos(turn)
    top = (x+s*r*.5, y+r*.9, z+c*r*.5)
    ring_ = [(x+math.sin(turn+k)*r+s*r*.4, y, z+math.cos(turn+k)*r+c*r*.4) for k in (0., math.pi/2, math.pi, 3*math.pi/2)]
    for i in range(4):
        mesh.poly((ring_[i], ring_[(i+1) % 4], top), colour, light=1.05-.06*i)


def rod(mesh, p, q, r, colour, origin, sides=5, kind=PAINT):
    """A thin bar between two world points."""
    p = np.array((p[0]-origin[0], p[1], p[2]-origin[2]), float)
    q = np.array((q[0]-origin[0], q[1], q[2]-origin[2]), float)
    r0, r1 = r if isinstance(r, tuple) else (r, r)
    d = q-p
    d /= np.linalg.norm(d)
    u = np.cross(d, (0, 1, 0) if abs(d[1]) < .9 else (1, 0, 0))
    u /= np.linalg.norm(u)
    v = np.cross(d, u)
    ringv = [math.cos(math.tau*i/sides)*u+math.sin(math.tau*i/sides)*v for i in range(sides)]
    for i in range(sides):
        a, b = ringv[i], ringv[(i+1) % sides]
        mesh.poly((p+a*r0, p+b*r0, q+b*r1, q+a*r1), colour, kind, light=.9+.1*float(a[1]),
                  normals=[tuple(a), tuple(b), tuple(b), tuple(a)])


def world(wall, origin, x, z):
    """World x, z of a spot along and out from a wall."""
    p = wall.point(x, 0, z)
    return p[0]+origin[0], p[2]+origin[2]


def building(slug):
    for b in json.loads(CATALOG.read_text())["buildings"]:
        if b["slug"] == slug:
            return b
    raise SystemExit("no City block "+slug)


def save(mesh, name, path):
    """Write beside the target and rename, so a viewer never reads half a file."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_suffix(".part")
    size = glb.write(str(temp), [mesh.glb_mesh(name)], material_name="v3_hero_original_vertex_colour")
    os.replace(temp, path)
    v = np.array(mesh.pos)
    print("%s  %d triangles  %d bytes  box %s .. %s" % (path.name, mesh.triangles, size, v.min(0).round(2), v.max(0).round(2)))
    return mesh.triangles, size
