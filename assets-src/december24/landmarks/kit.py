"""Landmark kit: whole buildings in the downtown paint (game/world/court_square.gdshader).

Built on the December street kit (`Front` in downtown/december/frontage_parts.py). Everything here is
written in street coordinates: x to the right and d towards you when you face the entrance from the
street, y up. In the game that is (-x, y, -d). `python3 build.py NAME` writes the models.

A model is drawn twice by the same code: near, and with `low` for everything beyond FEATURE_NEAR.
"""
import json
import math
import struct
import sys
from functools import lru_cache
from pathlib import Path

import numpy as np
import shapely
from shapely.geometry.polygon import orient

ROOT = Path(__file__).resolve().parents[3]
for p in (ROOT / "assets-src/downtown", ROOT / "assets-src/downtown/december"):
    if str(p) not in sys.path:
        sys.path.insert(0, str(p))

from frontage_parts import (BOOKS, BRICK, COLOURS, FAN, FLUTE, FRET, LAMP, METAL, NEON, OFFICE, PAINT, SHOP, STONE,  # noqa: E402,F401
                            WINDOW, Front, Hole, arc, hexa, mix, seed_of, tone)

CLOCK = 14
OLD = ROOT / "build/round-2026-12-24/landmarks/old"      # the models as they were before this round
GAME = ROOT / "game/assets/v2/landmarks"
LEAVES = ("leaf", "leaf2", "leaf3")


class Mesh:
    def __init__(self):
        self.pos, self.nrm, self.col, self.uv, self.uv2, self.idx = [], [], [], [], [], []

    @property
    def triangles(self):
        return len(self.idx) // 3


class _Part:
    def __init__(self, model, name):
        self.model, self.mesh = model, model.parts.setdefault(name, Mesh())

    def __enter__(self):
        self.was, self.model.mesh = self.model.mesh, self.mesh

    def __exit__(self, *_):
        self.model.mesh = self.was


class Free(Front):
    """A frame for things that stand free: local (x, y, offset) are x, height and distance towards you."""

    def air(self, x, y, o):
        up = y - self.base
        return 1. if up > .9 else .80 + .2 * max(0., up) / .9


class Model:
    def __init__(self, name, low=False):
        self.name, self.low, self.mesh, self.fronts, self.join = name, low, Mesh(), [], 1
        self.solids = []        # collision triangles by node name
        self.colliders = {}
        self.parts = {}         # further meshes by node name, for things the game moves or hides on their own

    def part(self, name):
        """What is drawn inside `with m.part(name):` becomes the mesh of that node."""
        return _Part(self, name)

    # frames ------------------------------------------------------------------------------
    def front(self, x0, d0, x1, d1, key="", mitre=(0., 0.), ground=0., butt=(False, False)):
        """A wall from its left to its right end, as you see it from outside."""
        f = Front(self.mesh, (-x1, -d1), (-x0, -d0), (0., 0., 0.), low=self.low, mitre=mitre, butt=butt,
                  ground=(lambda x: ground), key=f"{self.name}|{key}")
        f.join = self.join
        self.fronts.append(f)
        return f

    def box(self, x0, x1, d0, d1, key="", mitre=1., ground=0.):
        """The four walls of a rectangle: front, right, back, left."""
        m = (mitre, mitre)
        return [self.front(*p, key=f"{key}{i}", mitre=m, ground=ground) for i, p in enumerate(
            ((x0, d1, x1, d1), (x1, d1, x1, d0), (x1, d0, x0, d0), (x0, d0, x0, d1)))]

    def at(self, x=0., d=0., turn=0., base=0.):
        """A free frame at a place. turn: anticlockwise from above, in radians."""
        c, s = math.cos(turn), math.sin(turn)
        f = Free(self.mesh, (-(x + c), -(d + s)), (-x, -d), (0., 0., 0.), low=self.low, ground=lambda _: base, key=f"{self.name}|{x:.2f}|{d:.2f}")
        f.base = base
        f.join = 1
        self.fronts.append(f)
        return f

    def finish(self):
        for f in self.fronts:
            f.finish()
        self.fronts = []

    # flat things ---------------------------------------------------------------------------
    def tri(self, pts, colour, kind=PAINT, light=1., up=True, room=0., uv=None):
        """One triangle, (x, y, d) corners. up: turn it to look up (True), down (False) or leave it (None)."""
        v = [np.array((-x, y, -d)) for x, y, d in pts]
        n = np.cross(v[1] - v[0], v[2] - v[0])
        size = np.linalg.norm(n)
        if size < 1e-9:
            return
        n = n / size
        lights = list(light) if isinstance(light, (tuple, list)) else [light] * 3
        uv = list(uv or [(.5, .5)] * 3)
        if up is not None and (n[1] < 0.) == up:
            v, lights, uv, n = v[::-1], lights[::-1], uv[::-1], -n
        m, at = self.mesh, len(self.mesh.pos)
        m.pos.extend(tuple(p) for p in v)
        m.nrm.extend([tuple(n)] * 3)
        m.col.extend(tone(hexa(colour), round(k, 2)) for k in lights)
        m.uv.extend(uv)
        m.uv2.extend([(kind / 16., room)] * 3)
        m.idx.extend((at, at + 1, at + 2))

    def flat(self, x0, x1, d0, d1, y, colour, light=1.):
        self.tri(((x0, y, d0), (x1, y, d0), (x1, y, d1)), colour, light=light)
        self.tri(((x0, y, d0), (x1, y, d1), (x0, y, d1)), colour, light=light)

    def area(self, poly, y, colour, light=1., up=True):
        """A flat polygon with holes, shapely in (x, d)."""
        for p in getattr(poly, "geoms", [poly]):
            if p.geom_type != "Polygon" or p.area < .01:
                continue
            for t in shapely.constrained_delaunay_triangles(orient(p, 1.)).geoms:
                self.tri([(x, y, d) for x, d in list(t.exterior.coords)[:3]], colour, light=light, up=up)

    # round things ----------------------------------------------------------------------------
    def lathe(self, x, d, profile, colour, n=24, a0=0., a1=math.tau, kind=PAINT, light=1., crease=40., flutes=0):
        """Turns a profile of (radius, y), from the bottom round the outside to the top, smoothly.
        Angles start at the front and go to the right."""
        if self.low:
            n = max(5, int(n * .4)) if a1 - a0 > 1. else max(2, n // 3)
            profile = thin(profile)
        seg = []
        for (r0, y0), (r1, y1) in zip(profile, profile[1:]):
            size = math.hypot(r1 - r0, y1 - y0)
            if size > 1e-5:
                seg.append(((r0, y0), (r1, y1), ((y1 - y0) / size, (r0 - r1) / size)))
        near = math.cos(math.radians(crease))
        f = self.at(x, d)
        for i, (p, q, m) in enumerate(seg):
            m0 = m1 = m
            if i and sum(a * b for a, b in zip(seg[i - 1][2], m)) > near:
                m0 = tuple(a + b for a, b in zip(seg[i - 1][2], m))
            if i + 1 < len(seg) and sum(a * b for a, b in zip(seg[i + 1][2], m)) > near:
                m1 = tuple(a + b for a, b in zip(seg[i + 1][2], m))
            for k in range(n):
                a, b = a0 + (a1 - a0) * k / n, a0 + (a1 - a0) * (k + 1) / n
                sa, ca, sb, cb = math.sin(a), math.cos(a), math.sin(b), math.cos(b)
                pts = [(p[0] * sa, p[1], p[0] * ca), (p[0] * sb, p[1], p[0] * cb), (q[0] * sb, q[1], q[0] * cb), (q[0] * sa, q[1], q[0] * ca)]
                ns = [(m0[0] * sa, m0[1], m0[0] * ca), (m0[0] * sb, m0[1], m0[0] * cb), (m1[0] * sb, m1[1], m1[0] * cb), (m1[0] * sa, m1[1], m1[0] * ca)]
                fl = flutes / n
                uv = [(k * fl, 1.), ((k + 1) * fl, 1.), ((k + 1) * fl, 0.), (k * fl, 0.)] if flutes else [(.5, .5)] * 4
                ls = [light * (1. + .07 * max(0., v[1]) - .34 * max(0., -v[1])) for v in ns]
                if q[0] < 1e-4:
                    pts, ns, uv, ls = pts[:3], ns[:3], uv[:3], ls[:3]
                elif p[0] < 1e-4:
                    pts, ns, uv, ls = pts[1:], ns[1:], uv[1:], ls[1:]
                f.poly(pts, colour, kind, light=ls, normals=ns, mapping=uv)

    def facets(self, x, d, r, n, a0, a1, key=""):
        """Flat walls round an arc, one Front each: bricks need flat walls. Yields (middle angle, front)."""
        for k in range(n):
            a, b = a0 + (a1 - a0) * k / n, a0 + (a1 - a0) * (k + 1) / n
            f = self.front(x + r * math.sin(a), d + r * math.cos(a), x + r * math.sin(b), d + r * math.cos(b), key=f"{key}{k}")
            f.u = lambda _: .5
            f.mitre = (0., 0.)
            yield (a + b) / 2., f

    # words --------------------------------------------------------------------------------------
    def words(self, f, text, x, y, z, height, colour, *, width=None, font="sans", kind=PAINT, deep=0., side=None, curve=None, weight=740):
        """Raised letters. y: the foot of the capitals. curve: radius of a round wall (x is then along the arc)."""
        if self.low and height < .7:
            return 0.
        faces, rims, w, cap = glyphs(text, font, weight, self.low or height < .5)
        k = height / cap
        kx = k if width is None else width / w

        def put(px, py, o):
            u = x + (px - w / 2.) * kx
            if curve:
                return (curve + z + o) * math.sin(u / curve), y + py * k, (curve + z + o) * math.cos(u / curve)
            return u, y + py * k, z + o
        for t in faces:
            f.poly([put(*p, deep) for p in t], colour, kind, light=1.03, mapping=((.5, .5),) * 3)
        if deep and not self.low:
            side = side or mix(colour, "eggplant", .6)
            for a, b in rims:
                f.poly([put(*a, 0.), put(*b, 0.), put(*b, deep), put(*a, deep)], side, light=.9, mapping=[(.5, .5)] * 4)
        return w * kx

    # ground ---------------------------------------------------------------------------------------
    def paving(self, x0, x1, d0, d1, colour="e6d5b8", border="b8765a", slab=2.4, keep=None, y=.014):
        """Big soft slabs of slightly different warmth with a brick edge. keep: polygon the paving fills."""
        self.flat(x0, x1, d0, d1, 0., mix(colour, "recess", .28))
        if self.low:
            return
        e = .62
        for a, b, c, d in ((x0, x1, d1 - e, d1), (x0, x1, d0, d0 + e), (x0, x0 + e, d0 + e, d1 - e), (x1 - e, x1, d0 + e, d1 - e)):
            long = b - a > d - c
            n = max(1, round(((b - a) if long else (d - c)) / 3.4))
            for i in range(n):
                k = .95 + .1 * seed_of(self.name, a, c, i)
                if long:
                    self.flat(a + (b - a) * i / n + .012, a + (b - a) * (i + 1) / n - .012, c, d, y, border, k)
                else:
                    self.flat(a, b, c + (d - c) * i / n + .012, c + (d - c) * (i + 1) / n - .012, y, border, k)
        nx, nd = max(1, round((x1 - x0 - 2 * e) / slab)), max(1, round((d1 - d0 - 2 * e) / slab))
        sx, sd = (x1 - x0 - 2 * e) / nx, (d1 - d0 - 2 * e) / nd
        for i in range(nx):
            for j in range(nd):
                a, c = x0 + e + i * sx, d0 + e + j * sd
                if keep is not None and keep.contains(shapely.box(a, c, a + sx, c + sd)):
                    continue            # under the building
                t = seed_of(self.name, "slab", i, j)
                self.flat(a + .016, a + sx - .016, c + .016, c + sd - .016, y, mix(colour, "blush", .16 * t), .955 + .075 * seed_of(self.name, i, j))

    def bed(self, x, d, w, depth, *, key="", curb="stone", blooms=("pink", "yellow", "petal"), high=1., grasses=True, wall=.36, lush=1., turn=0.):
        """A planted bed with a soft stone curb: clipped shrubs behind, grasses and flowers in front. turn: as in `at`."""
        f = self.at(x, d, turn)
        if self.low:
            f.block(-w / 2, w / 2, 0., wall + .45 * high, -depth / 2, depth / 2, "leaf")
            return
        r = .16
        for a, b, t in ((-w / 2, w / 2, 0.), (-w / 2, w / 2, math.pi), (-depth / 2, depth / 2, math.pi / 2), (-depth / 2, depth / 2, -math.pi / 2)):
            g = self.at(x, d, t + turn)
            o = depth / 2 if abs(math.sin(t)) < .5 else w / 2
            g.mitre = (0., 0.)
            for p, q in ((0., wall),):
                g.moulding(a, b, [(o, p), (o, q - .05), (o - .05, q), (o - r - .05, q), (o - r - .08, q - .12)], curb, caps=False, crease=60.)
        a, b, c = w / 2 - r, depth / 2 - r, wall - .06
        f.poly(((-a, c, b), (a, c, b), (a, c, -b), (-a, c, -b)), "5a3f38")
        n = max(2, round(w * lush / .92))
        for i in range(n):
            s = seed_of(self.name, key, x, i)
            px = -w / 2 + r + .3 + (w - 2 * r - .6) * i / max(1, n - 1)
            k = (.44 + .16 * s) * high
            self.bush(f, px, wall + k * .5, -depth * .16, min(.62 / lush, w / n * .62), k, min(.56, depth * .3), LEAVES[int(s * 97) % 3], (key, i), *((9, 4) if lush > .7 else (8, 3)))
        m = max(3, round(w * lush / .36))
        for i in range(m):
            s = seed_of(self.name, key, x, "f", i)
            px = -w / 2 + r + .14 + (w - 2 * r - .28) * i / max(1, m - 1)
            o = depth * (.24 + .06 * (s - .5))
            if grasses and i % 5 == 2:
                self.grass(f, px, wall - .06, o, .62 + .2 * s, (key, i))
            else:
                if i % 2:
                    f.blob(px, wall + .12, o - .03, .23, .22, .2, LEAVES[i % 3], (key, "l", i), sides=6, rings=1)
                f.flower(px, wall + .25 + .13 * s, o + .06, .105 + .03 * s, blooms[int(s * 991) % len(blooms)], tilt=.8)

    def bush(self, f, x, y, o, rx, ry, ro, colour, key, sides=9, rings=4):
        """A clipped shrub: a round, soft shape with gentle lumps, plum in its shade."""
        if self.low:
            return
        colour = hexa(colour)

        def at(i, j):
            t = -.55 + (math.pi / 2 + .55) * j / rings
            a = math.tau * (i + .5 * (j % 2)) / sides
            k = 1. + .07 * (seed_of(key, i % sides, j) - .5) if j < rings else 1.
            c, s = math.cos(t), math.sin(t)
            n = (c * math.cos(a), s, c * math.sin(a))
            return (x + rx * k * n[0], y + ry * k * n[1], o + ro * k * n[2]), (n[0], n[1] + .1, n[2]), .70 + .42 * max(0., min(1., n[1] * .75 + .42)), None

        def face(*v):
            f.poly([p[0] for p in v], colour, light=[p[2] for p in v], normals=[p[1] for p in v], mapping=[(.5, .5)] * 3)
        for j in range(rings):
            for i in range(sides):
                a, b = at(i, j), at(i + 1, j)
                if j == rings - 1:
                    face(a, at(0, rings), b)
                elif j % 2 == 0:
                    c, d = at(i, j + 1), at(i + 1, j + 1)
                    face(a, c, b)
                    face(b, c, d)
                else:
                    c, d = at(i + 1, j + 1), at(i, j + 1)
                    face(a, c, b)
                    face(a, d, c)

    def grass(self, f, x, y, o, h, key, colour="b9b06a"):
        """A tuft of fountain grass."""
        if self.low:
            return
        for i in range(9):
            a, s = math.tau * i / 9 + seed_of(key, i), seed_of(key, i, "h")
            r, t = h * (.42 + .18 * s), .035
            c, q = math.cos(a), math.sin(a)
            top = (x + r * c, y + h * (.8 + .25 * s), o + r * q)
            mid = (x + r * .42 * c, y + h * .62, o + r * .42 * q)
            p, p1 = (x - t * q, y, o + t * c), (x + t * q, y, o - t * c)
            m, m1 = (mid[0] - t * q, mid[1], mid[2] + t * c), (mid[0] + t * q, mid[1], mid[2] - t * c)
            n = [(c * .4, 1., q * .4)] * 4
            f.poly((p, p1, m1, m), colour, light=(.72, .72, 1., 1.), normals=n, mapping=[(.5, .5)] * 4)
            f.poly((m, m1, top), colour, light=(1., 1., 1.14), normals=n[:3], mapping=[(.5, .5)] * 3)

    def steps(self, x0, x1, d, y, run, n, colour="stone", nose="trim"):
        """A flight that goes down towards you from (d, y) over `run` metres."""
        f = self.at(0., d)
        if self.low:
            f.poly(((x0, 0., run), (x1, 0., run), (x1, y, 0.), (x0, y, 0.)), colour)
            return
        for i in range(n):
            t, b = y * (n - i) / n, y * (n - i - 1) / n
            o0, o1 = run * i / n, run * (i + 1) / n
            f.poly(((x0, b, o1), (x1, b, o1), (x1, t - .05, o1), (x0, t - .05, o1)), colour, light=.86, mapping=[(.5, .5)] * 4)
            f.moulding(x0, x1, [(o1, t - .06), (o1 + .035, t - .035), (o1 + .02, t), (o0, t)], nose, caps=False, crease=70.)

    def cheek(self, x, w, d, y, run, colour="stone", cap="trim", lip=.34):
        """A low wall beside a flight or a ramp that follows it down and ends in a block."""
        f = self.at(x, d)
        h = lip
        a, b = -w / 2, w / 2
        top = lambda o: y * (1. - o / run) + h if run else y + h  # noqa: E731
        for s, xx in ((-1, a), (1, b)):
            p = ((xx, -.02, 0.), (xx, -.02, run), (xx, top(run), run), (xx, top(0.), 0.))
            f.poly(p if s < 0 else p[::-1], colour, light=.9, mapping=[(.5, .5)] * 4)
        f.poly(((a, 0., run), (b, 0., run), (b, top(run), run), (a, top(run), run)), colour, mapping=[(.5, .5)] * 4)
        e = .05
        f.poly(((a - e, top(run) + .07, run + e), (b + e, top(run) + .07, run + e), (b + e, top(0.) + .07, -e), (a - e, top(0.) + .07, -e)), cap, light=1.05)
        if self.low:
            return
        f.poly(((a - e, top(run) - .03, run + e), (b + e, top(run) - .03, run + e), (b + e, top(run) + .07, run + e), (a - e, top(run) + .07, run + e)), cap)
        for s, xx in ((-1, a - e), (1, b + e)):
            p = ((xx, top(0.) - .03, -e), (xx, top(run) - .03, run + e), (xx, top(run) + .07, run + e), (xx, top(0.) + .07, -e))
            f.poly(p if s < 0 else p[::-1], cap, light=.9)

    def rail(self, pts, colour="bronze", h=.98, pitch=.36, r=.028, top="brass", fill=None):
        """A handrail through (x, y, d) points: round posts and rails you can see from the bike."""
        if self.low:
            return
        f = self.at()
        for p, q in zip(pts, pts[1:]):
            size = math.dist(p, q)
            up = lambda v, k: (v[0], v[1] + k, v[2])  # noqa: E731
            rod(f, up(p, h), up(q, h), r * 1.35, top, 6)
            rod(f, up(p, .16), up(q, .16), r * .8, colour, 4)
            n = max(1, round(size / pitch))
            for i in range(n + 1):
                t = i / n
                v = tuple(p[k] + (q[k] - p[k]) * t for k in range(3))
                big = i % 4 == 0 or i == n
                c = colour if big or not fill else fill[i % len(fill)]
                rod(f, up(v, 0.), up(v, h), r if big else r * .62, c, 5 if big else 4)

    def lamp(self, x, d, h=1.02):
        """A path light: a thick little post with a glowing head."""
        if self.low:
            return
        self.lathe(x, d, [(.13, 0.), (.13, .07), (.075, .12), (.07, h - .3)], "forest", 9)
        self.lathe(x, d, [(.095, h - .3), (.10, h - .08)], "lamp", 9, kind=LAMP)
        self.lathe(x, d, [(.15, h - .09), (.15, h - .05), (.07, h + .02), (0., h + .04)], "forest", 9)

    # roofs ------------------------------------------------------------------------------------------
    def deck(self, x0, x1, d0, d1, y, colour="roof_warm", cell=5.):
        """A warm roof in broad fields, so that it is not one bare sheet from the air."""
        if self.low:
            self.flat(x0, x1, d0, d1, y, colour)
            return
        nx, nd = max(1, round((x1 - x0) / cell)), max(1, round((d1 - d0) / cell))
        for i in range(nx):
            for j in range(nd):
                k = .96 + .075 * seed_of(self.name, "deck", i, j)
                self.flat(x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx, d0 + (d1 - d0) * j / nd, d0 + (d1 - d0) * (j + 1) / nd, y, colour, k)
        f = self.at()
        for i in range(1, nx):
            x = x0 + (x1 - x0) * i / nx
            f.poly(((x - .07, y + .02, d1), (x + .07, y + .02, d1), (x + .07, y + .02, d0), (x - .07, y + .02, d0)), colour, light=.86)

    def unit(self, x, d, w, dp, y, h, kind="air"):
        """Something chunky on a roof: air (machine), stair (little house) or light (skylight)."""
        if kind == "light":
            f = self.at()
            for g in self.box(x - w / 2, x + w / 2, d - dp / 2, d + dp / 2, key=f"sky{x}{d}", ground=-9.):
                g.moulding(0., g.width, [(0., y - .05), (0., y + .34), (.08, y + .40), (0., y + .46)], "trim", crease=30.) if not self.low else g.sheet(0., g.width, y, y + .45, 0., "trim")
            lo, hi, r = y + .45, y + h, (0. if w > dp else 0.)
            a, b, c, e = x - w / 2, x + w / 2, d - dp / 2, d + dp / 2
            n = 1 if self.low else max(1, round(w / 1.6))
            for i in range(n):
                p, q = a + (b - a) * i / n, a + (b - a) * (i + 1) / n
                room = f.room("sky", x, i, lit=.6)
                u = ((.09, .46), (.46, .46), (.46, .09), (.09, .09))
                f.poly(((p + .04, lo, e), (q - .04, lo, e), (q - .04, hi, d), (p + .04, hi, d)), "glaze", WINDOW, room, mapping=u)
                f.poly(((q - .04, lo, c), (p + .04, lo, c), (p + .04, hi, d), (q - .04, hi, d)), "glaze", WINDOW, room, mapping=u)
            if not self.low:
                for i in range(n + 1):
                    p = a + (b - a) * i / n
                    rod(f, (p, lo, e), (p, hi, d), .05, "trim", 4)
                    rod(f, (p, lo, c), (p, hi, d), .05, "trim", 4)
                rod(f, (a, hi, d), (b, hi, d), .07, "trim", 5)
            f.poly(((a, lo, c), (a, lo, e), (a, hi, d)), "trim", light=.9)
            f.poly(((b, lo, e), (b, lo, c), (b, hi, d)), "trim", light=.9)
            return
        for i, g in enumerate(self.box(x - w / 2, x + w / 2, d - dp / 2, d + dp / 2, key=f"unit{x}{d}", ground=y)):
            if self.low:
                g.sheet(0., g.width, y - .05, y + h, 0., "unit")
                continue
            g.moulding(0., g.width, [(0., y - .05), (0., y + h - .12), (-.03, y + h - .04), (-.12, y + h)], "unit", crease=70., caps=False)
            k = (h - .44) / .17
            g.poly(((.18, y + .2, .016), (g.width - .18, y + .2, .016), (g.width - .18, y + h - .24, .016), (.18, y + h - .24, .016)), "unit_dark" if i % 2 else "unit",
                   FLUTE, mapping=((0., .5), (0., .5), (k, .5), (k, .5)))
        e = 0. if self.low else .12
        self.flat(x - w / 2 + e, x + w / 2 - e, d - dp / 2 + e, d + dp / 2 - e, y + h, "unit", 1.05)
        if not self.low:
            r = min(w, dp) * .32
            for u in (-w * .24, w * .24) if w > dp * 1.35 else (0.,):
                self.lathe(x + u, d, [(r, y + h), (r, y + h + .09), (r - .07, y + h + .11), (r - .1, y + h + .03), (0., y + h + .03)], "unit_dark", 14)

    # collision ----------------------------------------------------------------------------------------
    def solid(self, name, poly, y0, y1):
        """A collision prism over a shapely polygon in (x, d)."""
        out = self.colliders.setdefault(name, [])
        p = orient(poly, 1.)
        for t in shapely.constrained_delaunay_triangles(p).geoms:
            c = list(t.exterior.coords)[:3]
            out.append([(x, y1, d) for x, d in c])
            out.append([(x, y0, d) for x, d in c[::-1]])
        for ring in (p.exterior, *p.interiors):
            c = list(ring.coords)
            for (xa, da), (xb, db) in zip(c, c[1:]):
                out.append([(xa, y0, da), (xb, y0, db), (xb, y1, db)])
                out.append([(xa, y0, da), (xb, y1, db), (xa, y1, da)])

    def soup(self, name, tris):
        self.colliders.setdefault(name, []).extend(tris)


def thin(profile):
    """The outline of a profile without its small steps, for the far model."""
    if len(profile) < 4:
        return profile
    line = shapely.LineString(profile).simplify(.2)
    return list(line.coords)


def rod(f, p, q, r, colour, sides=6, kind=PAINT, r1=None):
    """A round bar between two (x, y, offset) points with smooth light."""
    if f.low and r < .16:
        return
    p, q = np.array(p, float), np.array(q, float)
    axis = q - p
    size = np.linalg.norm(axis)
    if size < 1e-6:
        return
    axis /= size
    u = np.cross(axis, (0., 0., 1.) if abs(axis[2]) < .9 else (0., 1., 0.))
    u /= np.linalg.norm(u)
    v = np.cross(axis, u)
    r1 = r if r1 is None else r1
    ring = [math.cos(math.tau * i / sides) * u + math.sin(math.tau * i / sides) * v for i in range(sides)]
    for i in range(sides):
        a, b = ring[i], ring[(i + 1) % sides]
        f.poly([tuple(p + a * r), tuple(p + b * r), tuple(q + b * r1), tuple(q + a * r1)], colour, kind,
               normals=[tuple(a), tuple(b), tuple(b), tuple(a)], mapping=[(.5, .5)] * 4,
               light=[1. + .08 * max(0., n[1]) - .24 * max(0., -n[1]) for n in (a, b, b, a)])


def window(f, h, *, depth=.26, across=2, up=2, frame="black", kind=WINDOW, room=None, reveal="recess", sill=None, plain=True, glass="glaze", bars=.06, border=.09, lit=.42):
    """Fills a Hole: shadowed reveal, glass, a frame with real bars and a sill."""
    room = f.room("w", round(h.a, 1), round(h.y, 1), lit=lit) if room is None else room
    if kind == "mixed":       # where light burns at night you see lamps and furniture by day
        kind = SHOP if room < .5 else WINDOW
    f.reveal(h, depth, reveal, sill=True)
    if kind in (SHOP, BOOKS):
        n = 1 if f.low else max(1, round(h.w / 2.9))
        for i in range(n):
            f.sheet(h.a + h.w * i / n, h.a + h.w * (i + 1) / n, h.y, h.h, .05 if f.low else -depth, "dusk", kind, room, uv=((0., 1.), (1., 1.), (1., 0.), (0., 0.)))
        f.bars(h, depth, n if kind == BOOKS else max(n, across), 1 if kind == BOOKS else up, frame, width=.11 if kind == BOOKS else bars, border=border)
    else:
        f.glass(h, depth, room, glass, kind, plain=plain)
        f.bars(h, depth, across, up, frame, width=bars, border=border)
    if sill:
        f.sill(h.a - .1, h.b + .1, h.y + .02, .13, sill, back=-depth + .04)


# --- letters -------------------------------------------------------------------------------------------

FONTS = dict(sans="sourcesans3/SourceSans3.ttf", serif="fraunces/Fraunces.ttf")


@lru_cache(maxsize=8)
def _font(name, weight):
    from fontTools.ttLib import TTFont
    f = TTFont(ROOT / "game/ui/fonts" / FONTS[name])
    return f, f.getBestCmap(), f.getGlyphSet(location={"wght": weight})


@lru_cache(maxsize=64)
def glyphs(text, name, weight, rough=False):
    """(face triangles, outline edges, width, cap height) in font units."""
    from fontTools.pens.basePen import BasePen
    font, cmap, gs = _font(name, weight)

    class Pen(BasePen):
        def __init__(self):
            super().__init__(gs)
            self.poly = shapely.Polygon()

        def _moveTo(self, p):
            self.line = [p]

        def _lineTo(self, p):
            self.line.append(p)

        def _qCurveToOne(self, m, e):
            s = self.line[-1]
            for t in (.34, .67, 1.):
                self.line.append(tuple((1 - t) ** 2 * s[i] + 2 * t * (1 - t) * m[i] + t * t * e[i] for i in range(2)))

        def _curveToOne(self, a, b, e):
            s = self.line[-1]
            for t in (.25, .5, .75, 1.):
                self.line.append(tuple((1 - t) ** 3 * s[i] + 3 * t * (1 - t) ** 2 * a[i] + 3 * t * t * (1 - t) * b[i] + t ** 3 * e[i] for i in range(2)))

        def _closePath(self):
            if len(self.line) > 2:
                self.poly = self.poly.symmetric_difference(shapely.Polygon(self.line).buffer(0))
    faces, rims, x = [], [], 0.
    for ch in text:
        g = gs[cmap[ord(ch)]]
        pen = Pen()
        g.draw(pen)
        shape = pen.poly.simplify(14. if rough else 7.)
        for part in getattr(shape, "geoms", [shape]):
            if part.is_empty or part.geom_type != "Polygon":
                continue
            part = orient(part, 1.)
            for t in shapely.constrained_delaunay_triangles(part).geoms:
                faces.append([(px + x, py) for px, py in list(orient(t, 1.).exterior.coords)[:3]])
            for ring in (part.exterior, *part.interiors):
                c = [(px + x, py) for px, py in ring.coords]
                rims += list(zip(c, c[1:]))
        x += g.width + font["head"].unitsPerEm * .025
    return faces, rims, x - font["head"].unitsPerEm * .025, font["OS/2"].sCapHeight


# --- files ------------------------------------------------------------------------------------------------

def read(path):
    b = Path(path).read_bytes()
    n = struct.unpack_from("<I", b, 12)[0]
    return json.loads(b[20:20 + n]), b[28 + n:]


def _accessor(doc, blob, i):
    a = doc["accessors"][i]
    v = doc["bufferViews"][a["bufferView"]]
    kind = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}[a["componentType"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    return np.frombuffer(blob, kind, a["count"] * n, at).reshape(a["count"], n)


def write(path, model, old=None, drop=(), moved=None):
    """Writes the model. old: the glb it replaces; its markers and its colliders stay, except colliders
    this model brings itself (same node name) and those in `drop`. moved: new places of markers."""
    doc = dict(asset=dict(version="2.0", generator="assets-src/december24/landmarks"), scene=0, scenes=[dict(nodes=[])], nodes=[], meshes=[],
               materials=[dict(name="court_square", doubleSided=True, pbrMetallicRoughness=dict(metallicFactor=0., roughnessFactor=.85))],
               accessors=[], bufferViews=[], buffers=[])
    data = bytearray()
    above, below = {}, {}       # node name -> its parent's name, parent's name -> indices of its children

    def add(a, kind, **kw):
        a = np.ascontiguousarray(a.astype(kind))
        comp = {"<f4": 5126, "u1": 5121, "<u2": 5123, "<u4": 5125}[kind]
        doc["bufferViews"].append(dict(buffer=0, byteOffset=len(data), byteLength=a.nbytes, target=34963 if a.ndim == 1 else 34962))
        data.extend(a.tobytes())
        data.extend(bytes(-len(data) % 4))
        doc["accessors"].append(dict(bufferView=len(doc["bufferViews"]) - 1, componentType=comp, count=len(a), type="SCALAR" if a.ndim == 1 else f"VEC{a.shape[1]}", **kw))
        return len(doc["accessors"]) - 1

    def node(name, mesh=None, **kw):
        n = dict(name=name, **kw)
        if mesh is not None:
            doc["meshes"].append(mesh)
            n["mesh"] = len(doc["meshes"]) - 1
        doc["nodes"].append(n)
        up = above.get(name)
        if up is None:
            doc["scenes"][0]["nodes"].append(len(doc["nodes"]) - 1)
        else:
            below.setdefault(up, []).append(len(doc["nodes"]) - 1)

    def hull(name, tris):
        p = np.array([[(-x, y, -d) for x, y, d in t] for t in tris], float).reshape(-1, 3).round(5)
        u, inv = np.unique(p, axis=0, return_inverse=True)
        i = inv.ravel().reshape(-1, 3)
        i = i[(i[:, 0] != i[:, 1]) & (i[:, 1] != i[:, 2]) & (i[:, 0] != i[:, 2])]
        node(name, dict(name=name, primitives=[dict(attributes=dict(POSITION=add(u, "<f4", min=u.min(0).tolist(), max=u.max(0).tolist())), indices=add(i.ravel(), "<u4"))]))
    done = []

    def paint(m):
        pos, nrm = np.array(m.pos, "<f4"), np.array(m.nrm, "<f4")
        col = np.rint(np.clip(np.array(m.col), 0, 1) * 255).astype("u1")
        uv, uv2 = np.array(m.uv, "<f4"), np.array(m.uv2, "<f4")
        key = np.c_[(pos * 10000).round(), (nrm * 1000).round(), col, (uv * 10000).round(), (uv2 * 10000).round()].astype(np.int64)
        _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
        order = np.argsort(first)
        rank = np.argsort(order)
        ids = rank[inv.ravel()[np.array(m.idx)]]
        s = first[order]
        pos = pos[s]
        done.append((len(ids) // 3, len(pos), pos.min(0), pos.max(0)))
        return dict(attributes=dict(POSITION=add(pos, "<f4", min=pos.min(0).astype(float).tolist(), max=pos.max(0).astype(float).tolist()), NORMAL=add(nrm[s], "<f4"),
                                    COLOR_0=add(col[s], "u1", normalized=True), TEXCOORD_0=add(uv[s], "<f4"), TEXCOORD_1=add(uv2[s], "<f4")),
                    indices=add(ids, "<u2" if len(pos) < 65536 else "<u4"), material=0)
    meshes = {model.name: model.mesh, **model.parts}
    if old:
        was, blob = read(old)
        far = model.name + "_lod1"              # some far versions name their mesh so
        if model.name not in (names := {n["name"] for n in was["nodes"]}) and far in names:
            meshes = {far if k == model.name else k: v for k, v in meshes.items()}
        above.update({was["nodes"][c]["name"]: n["name"] for n in was["nodes"] for c in n.get("children", ())})
        for n in was["nodes"]:
            name = n["name"]
            if "mesh" in n and not name.endswith("-colonly"):
                if name in drop:
                    continue
                node(name, dict(name=name, primitives=[paint(meshes.pop(name))]), **{k: v for k, v in n.items() if k in ("translation", "rotation", "scale")})
            elif "mesh" in n:
                if name in model.colliders or name in drop:
                    continue
                q = was["meshes"][n["mesh"]]["primitives"][0]
                p = _accessor(was, blob, q["attributes"]["POSITION"])
                ix = _accessor(was, blob, q["indices"]).ravel()
                node(name, dict(name=name, primitives=[dict(attributes=dict(POSITION=add(p, "<f4", min=p.min(0).astype(float).tolist(), max=p.max(0).astype(float).tolist())),
                                                               indices=add(ix, "<u4"))]), **{k: v for k, v in n.items() if k in ("translation", "rotation", "scale")})
            else:
                kw = {k: v for k, v in n.items() if k in ("translation", "rotation", "scale", "extras")}
                if moved and name in moved:
                    x, y, d = moved[name]
                    kw["translation"] = [-x, y, -d]
                node(name, **kw)
        for name, tris in model.colliders.items():
            hull(name, tris)
    for name, mesh in meshes.items():       # what the old model did not have
        if mesh.idx:
            node(name, dict(name=name, primitives=[paint(mesh)]))
    for n in doc["nodes"]:
        if n["name"] in below:
            n["children"] = below[n["name"]]
    doc["buffers"] = [dict(byteLength=len(data))]
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    out = struct.pack("<4sIIII", b"glTF", 2, 28 + len(js) + len(data), len(js), 0x4E4F534A) + js + struct.pack("<II", len(data), 0x004E4942) + bytes(data)
    Path(path).write_bytes(out)
    return sum(d[0] for d in done), sum(d[1] for d in done), len(out), np.min([d[2] for d in done], 0), np.max([d[3] for d in done], 0)
