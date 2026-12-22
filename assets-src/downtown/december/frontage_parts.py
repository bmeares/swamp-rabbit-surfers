"""Parts for the frontage kit: everything a Main Street front is made of.

A `Front` is a stretch of wall seen from the street: x runs left to right from
0 to `width`, y goes up from the building's base, offsets come out of the wall
(negative goes into it). It extends the December kit's `Face`, so the kit's own
helpers (`pane`, `box`, `billet`, `ring`, `text` ...) work on it as well.

Every part has its own far version: with `front.low` it draws the same shape in
a few triangles or leaves itself out. Recipes never have to ask.
"""
import math
import sys
import zlib
from functools import lru_cache
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
if str(HERE.parent) not in sys.path:
    sys.path.insert(0, str(HERE.parent))

from historic import (BOOKS, BRICK, FAN, FLUTE, FRET, LAMP, METAL, NEON, OFFICE, PAINT, SHOP, STONE,  # noqa: E402,F401
                      WINDOW, Face, letters)

# --- colours -----------------------------------------------------------------
# A calm street: brick reds and clays, creams, sage, dusty teal, a little mustard
# and plum. Shadows lean to plum. Nothing is pure grey, black or white.
COLOURS = dict(
    # bricks (BRICK finish)
    red="8d4636", rust="9b5440", clay="a96a4f", rose="9d6454", wine="733c36", tan="b68b64", buff="caa57b", umber="7a5040",
    # painted walls (PAINT finish)
    cream="f2e2c2", butter="ecd4a0", oat="dfcaa6", putty="cdb999", blush="deab93", peach="e6b98f", sage="a7b48f", olive="b9b483",
    moss="7f9270", teal="6c9a95", mist="a5bcb4", sky="9fb6bd", mustard="d8a74e", plum="6f4a60", mauve="a98593", cocoa="8a6552",
    taupe="a08c7c", white="f6ecd8",
    # stone and trim
    stone="d9c2a0", sand="e4d1b0", lime="ead9ba", trim="f7e8cb", bisque="d3b99b", recess="8f6b56",
    # joinery, iron, brass
    forest="2c4a40", pine="35594c", ink="2c3546", navy="33455e", oxblood="6e302c", walnut="5e3d2c", eggplant="4d3044", bronze="4c3630",
    black="2f292b", steel="4a4a50", brass="e2aa5e", copper="8b5d3d", cedar="a5673f", petrol="2d5f60", honey="c08a3c",
    # cloth
    red_cloth="b5402f", green_cloth="35624a", navy_cloth="2f4a66", mustard_cloth="dca03a", teal_cloth="3f8580", plum_cloth="7a4460",
    coral_cloth="d06a4a", cream_cloth="f3e3c4",
    # glass and what glows
    glaze="425463", dusk="5e5248", amber="c08347", lamp="ffdd92",
    # leaves and flowers
    leaf="5f8a48", leaf2="7ba255", leaf3="456f42", pink="ec8fa0", yellow="f6cf5c", poppy="e2573f", petal="fbf0dc", violet="a97fbf",
    terracotta="b9623f",
    # roofs
    roof="a78f79", roof_warm="b0957a", roof_rose="a07f70", roof_plum="7e6563", roof_moss="8b8b6c", tin="86949a", tile="a8573a", slate="66616b",
    unit="cdbda4", unit_dark="6a5a58",
)


def hexa(colour):
    """A name from COLOURS or six hex digits."""
    return COLOURS.get(colour, colour)


@lru_cache(maxsize=4096)
def tone(colour, light):
    """Vertex colour. Darker tones drift towards plum, so shade never turns grey."""
    c = [int(colour[i:i + 2], 16) / 255. for i in (0, 2, 4)]
    drift = max(0., 1. - light) * .22
    k = (1. + .1 * drift, 1. - drift, 1. + .35 * drift)
    return [min(1., max(0., v * light * q)) for v, q in zip(c, k)] + [1.]


def mix(a, b, t):
    a, b = hexa(a), hexa(b)
    return "".join("%02x" % round(int(a[i:i + 2], 16) * (1 - t) + int(b[i:i + 2], 16) * t) for i in (0, 2, 4))


def seed_of(*key):
    """A stable number from 0 to 1 for any key."""
    return (zlib.crc32("|".join(str(k) for k in key).encode()) % 100003) / 100003.


def arc(a, b, spring, rise, n):
    """Points of an arch from its left to its right foot."""
    w = b - a
    r = min(max(rise, .001), w / 2.)
    big = (w * w / 4. + r * r) / (2. * r)
    y = spring + r - big
    t = math.asin(min(1., w / 2. / big))
    return [(a + w / 2. + big * math.sin(-t + 2. * t * i / n), y + big * math.cos(-t + 2. * t * i / n)) for i in range(n + 1)]


class Hole:
    """An opening in a wall. `rise` is the height of the arch inside its top.

    deep=True for doors and shops: these stay real openings when the kit saves triangles,
    while windows become framed panes on the wall."""

    def __init__(self, a, b, y, h, rise=0., deep=False):
        self.a, self.b, self.y, self.h, self.rise, self.deep = a, b, y, h, min(rise, (b - a) / 2.), deep

    @property
    def x(self):
        return (self.a + self.b) / 2.

    @property
    def w(self):
        return self.b - self.a

    @property
    def spring(self):
        return self.h - self.rise


class Front(Face):
    def __init__(self, mesh, a, b, origin, *, low=False, ground=None, mitre=(0., 0.), butt=(False, False), key="", thrift=0):
        super().__init__(mesh, a, b, origin)
        self.low = low
        self.thrift = thrift  # 0 to 3: how much small detail to leave out. The kit raises it to keep a big block affordable
        self.butt = butt      # ends where a neighbour at least as high goes on: its wall closes the parapet
        self.ground = ground or (lambda x: -99.)
        self.mitre = mitre
        self.key = key
        self.shades = []      # (top y, reach, strength): soft shadow under cornices and awnings
        self.solids = []      # (x0, x1, out, height): things on the pavement, for the installer
        self.doors = []       # (x, y): door sills
        self.panes = []       # far model: windows wait here until `finish` joins them to strips
        self.join = 1         # far model: how many windows become one strip
        self._plain = {}

    # light and basic faces ----------------------------------------------------
    def air(self, x, y, o):
        """Baked light: darker near the pavement and under whatever sticks out."""
        l = 1.
        up = y - self.ground(x)
        if up < 1.5 and o < .5:
            t = min(1., max(0., up / 1.5))
            l *= .80 + .20 * t * (2. - t)
        for top, reach, strength in self.shades:
            d = top - y
            if -.02 <= d < reach and o < .3:
                l *= 1. - strength * (1. - max(0., d) / reach)
        return l

    def poly(self, pts, colour, kind=PAINT, room=0., light=1., mapping=None, normals=None):
        """A flat convex polygon, anticlockwise from outside. `light` may be one value per corner."""
        v = [self.point(*p) for p in pts]
        if normals is None:
            p, q, r = v[0], v[1], v[2]
            ax, ay, az = q[0] - p[0], q[1] - p[1], q[2] - p[2]
            bx, by, bz = r[0] - p[0], r[1] - p[1], r[2] - p[2]
            n = (by * az - bz * ay, bz * ax - bx * az, bx * ay - by * ax)
            n = (-n[0], -n[1], -n[2])
            size = math.hypot(*n)
            if size < 1e-8:
                if len(pts) < 4:
                    return
                s = v[3]
                bx, by, bz = s[0] - p[0], s[1] - p[1], s[2] - p[2]
                ax, ay, az = r[0] - p[0], r[1] - p[1], r[2] - p[2]
                n = (ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx)
                size = math.hypot(*n)
                if size < 1e-8:
                    return
            ns = [tuple(c / size for c in n)] * len(pts)
        else:
            ns = [self.turn(*n) for n in normals]
        m = self.mesh
        start = len(m.pos)
        lights = light if isinstance(light, (tuple, list)) else (light,) * len(pts)
        colour = hexa(colour)
        m.pos.extend(v)
        m.nrm.extend(ns)
        if kind == LAMP or self.low:
            m.col.extend(tone(colour, round(l, 2)) for l in lights)
        else:
            m.col.extend(tone(colour, round(l * self.air(*p), 2)) for p, l in zip(pts, lights))
        m.uv.extend(mapping if mapping is not None else ((0., 1.), (1., 1.), (1., 0.), (0., 0.), (0., 0.), (0., 0.), (0., 0.), (0., 0.))[:len(pts)]
                    if len(pts) <= 4 else [(.5, .5)] * len(pts))
        m.uv2.extend([(kind / 16., room)] * len(pts))
        for i in range(1, len(pts) - 1):
            m.idx.extend((start, start + i, start + i + 1))

    def turn(self, nx, ny, no):
        """A direction in the wall's frame as a unit direction in the model."""
        x, z = nx * self.dx - no * self.dz, nx * self.dz + no * self.dx
        size = math.hypot(x, ny, z) or 1.
        return x / size, ny / size, z / size

    def _end(self, x, o):
        """x of a wall end at offset o: corners of the building are mitred."""
        if x <= 1e-4 and self.mitre[0]:
            return x - o * self.mitre[0]
        if x >= self.width - 1e-4 and self.mitre[1]:
            return x + o * self.mitre[1]
        return x

    def _open(self, x):
        """True where a part ends free and needs its end closed."""
        return not ((x <= 1e-4 and self.mitre[0]) or (x >= self.width - 1e-4 and self.mitre[1]))

    def flat(self, h):
        """True where a window is only a framed pane on the wall."""
        return self.thrift > 2 and not h.deep

    def finish(self):
        """Far model: draws the windows, each strip as wide as the windows it stands for."""
        rows = {}
        for a, b, y, h, z, colour, kind, room in self.panes:
            rows.setdefault((round(y, 1), round(h, 1), kind), []).append((a, b, y, h, z, colour, room))
        for (_, _, kind), row in sorted(rows.items()):
            row.sort()
            n = max(1, self.join // 2) if kind in (SHOP, BOOKS) else self.join
            for i in range(0, len(row), n):
                part = row[i:i + n]
                wide = sum(q[1] - q[0] for q in part)
                mid = (part[0][0] + part[-1][1]) / 2.
                _, _, y, h, z, colour, room = part[len(part) // 2]
                self.poly(((mid - wide / 2., y, z), (mid + wide / 2., y, z), (mid + wide / 2., h, z), (mid - wide / 2., h, z)), colour, kind, room)
        self.panes = []

    def _butt(self, x):
        return self.butt[0] if x < self.width / 2. else self.butt[1]

    def u(self, x):
        """Wall texture coordinate: the paint darkens a front a little towards both its ends."""
        return .5 * min(1., max(0., min(x, self.width - x)) / 3.) if x < self.width / 2. else 1. - .5 * min(1., max(0., self.width - x) / 3.)

    def sheet(self, a, b, y, h, z, colour, kind=PAINT, room=0., light=1., uv=None):
        """A plain rectangle parallel to the wall."""
        if b - a < 1e-4 or h - y < 1e-4:
            return
        if self.low and kind in (WINDOW, SHOP, BOOKS, OFFICE):
            self.panes.append((a, b, y, h, z, colour, kind, room))
            return
        if uv is None:
            uv = ((self.u(a), 1.), (self.u(b), 1.), (self.u(b), 0.), (self.u(a), 0.)) if kind in (PAINT, BRICK, STONE) else None
        self.poly(((self._end(a, z), y, z), (self._end(b, z), y, z), (self._end(b, z), h, z), (self._end(a, z), h, z)), colour, kind, room, light, uv)

    def block(self, a, b, y, h, back, front, colour, kind=PAINT, *, ends=True, over=True, under=True, light=1.):
        """A box on the wall. Its back is never drawn. At the building's corners it is mitred."""
        if self.low and (b - a < .3 or h - y < .3) and front < .5:
            return
        self.sheet(a, b, y, h, front, colour, kind, light=light)
        e = self._end
        if over:
            self.poly(((e(a, front), h, front), (e(b, front), h, front), (e(b, back), h, back), (e(a, back), h, back)), colour, light=1.06 * light)
        if under and not self.low:
            self.poly(((e(a, back), y, back), (e(b, back), y, back), (e(b, front), y, front), (e(a, front), y, front)), colour, light=.62 * light)
        if ends and not self.low:
            if self._open(a):
                self.poly(((a, y, back), (a, y, front), (a, h, front), (a, h, back)), colour, light=.86 * light)
            if self._open(b):
                self.poly(((b, y, front), (b, y, back), (b, h, back), (b, h, front)), colour, light=.86 * light)

    def moulding(self, a, b, profile, colour, kind=PAINT, *, caps=True, crease=50., light=1.):
        """Runs a profile along the wall. profile: (offset, y) from the wall at the bottom,
        round the outside, back to the wall at the top. Gentle bends are shaded round."""
        if self.low:
            out = max(range(len(profile)), key=lambda i: profile[i][0])
            if profile[out][0] < .2:
                return
            profile = [profile[0], profile[out], profile[-1]]
        seg = []
        for (o0, y0), (o1, y1) in zip(profile, profile[1:]):
            n = math.hypot(o1 - o0, y1 - y0)
            if n > 1e-5:
                seg.append(((o0, y0), (o1, y1), ((y1 - y0) / n, -(o1 - o0) / n)))
        near = math.cos(math.radians(crease))
        for i, (p, q, n) in enumerate(seg):
            n0 = n1 = n
            if i and seg[i - 1][2][0] * n[0] + seg[i - 1][2][1] * n[1] > near:
                n0 = (n[0] + seg[i - 1][2][0], n[1] + seg[i - 1][2][1])
            if i + 1 < len(seg) and seg[i + 1][2][0] * n[0] + seg[i + 1][2][1] * n[1] > near:
                n1 = (n[0] + seg[i + 1][2][0], n[1] + seg[i + 1][2][1])

            def lit(v):
                up = v[1] / (math.hypot(*v) or 1.)
                return light * (1. + .06 * max(0., up) - .38 * max(0., -up))
            e = self._end
            self.poly(((e(a, p[0]), p[1], p[0]), (e(b, p[0]), p[1], p[0]), (e(b, q[0]), q[1], q[0]), (e(a, q[0]), q[1], q[0])), colour, kind,
                      light=(lit(n0), lit(n0), lit(n1), lit(n1)), normals=((0., n0[1], n0[0]), (0., n0[1], n0[0]), (0., n1[1], n1[0]), (0., n1[1], n1[0])),
                      mapping=((self.u(a), 1.), (self.u(b), 1.), (self.u(b), 0.), (self.u(a), 0.)))
        if caps and not self.low:
            root = min(profile[0][0], profile[-1][0])
            for x, side in ((a, -1), (b, 1)):
                if not self._open(x):
                    continue
                # A fan from the inner top corner.
                pts = [(x, profile[-1][1], root)] + [(x, v, o) for o, v in profile[:-1]] + ([(x, profile[-1][1], profile[-1][0])] if profile[-1][0] - root > .004 else [])
                self.poly(pts if side < 0 else [pts[0]] + pts[:0:-1], colour, light=.86 * light, mapping=[(.5, .5)] * len(pts))

    def ledge(self, a, b, y, h, out, colour, back=0., light=1.):
        """A chunky sill, lintel or string course with soft edges. Ten triangles."""
        if self.low:
            return
        c = min(.045, (h - y) * .3, out * .4)
        p = [(0., y), (out, y + c), (out, h - c), (back, h)]
        self.moulding(a, b, p, colour, caps=False, crease=10., light=light)
        for x, side in ((a, -1), (b, 1)) if self.thrift < 2 or out > .13 else ():
            if self._open(x):
                pts = tuple((x, yy, o) for o, yy in ((0., y), (out, y + c), (out, h - c), (0., h)))
                self.poly(pts if side < 0 else pts[::-1], colour, light=.86 * light)

    def panel(self, a, b, y, h, z, dz, colour, inner=None, bevel=.05, kind=PAINT, light=1.):
        """A raised (dz > 0) or sunk (dz < 0) field with sloping edges."""
        inner = inner or colour
        if self.low:
            self.sheet(a, b, y, h, z + max(dz, 0.) + .01, inner, kind, light=light)
            return
        o, i = (a, b, y, h), (a + bevel, b - bevel, y + bevel, h - bevel)
        w = z + dz
        up, down, side = (1.05, .74, .9) if dz > 0 else (.74, 1.05, .86)
        self.poly(((o[0], o[2], z), (o[1], o[2], z), (i[1], i[2], w), (i[0], i[2], w)), colour, light=down * light)
        self.poly(((i[0], i[3], w), (i[1], i[3], w), (o[1], o[3], z), (o[0], o[3], z)), colour, light=up * light)
        self.poly(((o[0], o[2], z), (i[0], i[2], w), (i[0], i[3], w), (o[0], o[3], z)), colour, light=side * light)
        self.poly(((i[1], i[2], w), (o[1], o[2], z), (o[1], o[3], z), (i[1], i[3], w)), colour, light=side * light)
        self.sheet(i[0], i[1], i[2], i[3], w, inner, kind, light=light)

    # walls ---------------------------------------------------------------------
    def wall(self, y0, y1, holes, colour, kind=PAINT, *, x0=0., x1=None, z=0., light=1.):
        """A wall with real holes in it. Give every Hole that parts will fill later."""
        x1 = self.width if x1 is None else x1
        if self.low:
            self.sheet(x0, x1, y0, y1, z, colour, kind, light=light)
            return
        holes = [h for h in holes if h.b > x0 + .01 and h.a < x1 - .01 and h.h > y0 + .01 and h.y < y1 - .01 and not self.flat(h)]
        ys = sorted({y0, y1, *[min(max(v, y0), y1) for h in holes for v in (h.y, h.h)]})
        bands = []
        for lo, hi in zip(ys, ys[1:]):
            if hi - lo < 1e-4:
                continue
            mid = (lo + hi) / 2.
            solid, x = [], x0
            for a, b in sorted((max(h.a, x0), min(h.b, x1)) for h in holes if h.y < mid < h.h):
                if a > x + 1e-4:
                    solid.append((x, a))
                x = max(x, b)
            if x < x1 - 1e-4:
                solid.append((x, x1))
            if bands and bands[-1][2] == solid:
                bands[-1][1] = hi
            else:
                bands.append([lo, hi, solid])
        for lo, hi, solid in bands:
            # A few millimetres of overlap keep the seams closed.
            lo_, hi_ = max(y0, lo - .004), min(y1, hi + .004)
            for a, b in solid:
                self.sheet(a, b, lo_, hi_, z, colour, kind, light=light)
        for h in holes:
            if h.rise > .01:
                pts = arc(h.a, h.b, h.spring, h.rise, self.steps(h))
                m = len(pts) // 2
                for i in range(len(pts) - 1):
                    c = (h.a, h.h) if i < m else (h.b, h.h)
                    tri = (c, pts[i], pts[i + 1])
                    self.poly([(x, y, z) for x, y in tri], colour, kind, light=light, mapping=[(self.u(x), .5) for x, _ in tri])

    @staticmethod
    def steps(h):
        """Segments of an arch."""
        return (8 if h.w > 1.6 else 6) if h.rise > .32 * h.w else 5 if h.w > 2. else 4

    def reveal(self, h, depth, colour, *, sill=False, light=1., z=0.):
        """The inside faces of a hole."""
        if self.low or self.flat(h):
            return
        a, b, y, t, d = h.a, h.b, h.y, h.spring, -depth
        self.poly(((a, y, z), (a, y, d), (a, t, d), (a, t, z)), colour, light=.80 * light)
        self.poly(((b, y, d), (b, y, z), (b, t, z), (b, t, d)), colour, light=.88 * light)
        if h.rise > .01:
            pts = arc(a, b, h.spring, h.rise, self.steps(h))
            for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
                self.poly(((x0, y0, d), (x1, y1, d), (x1, y1, z), (x0, y0, z)), colour, light=.62 * light)
        else:
            self.poly(((a, t, d), (b, t, d), (b, t, z), (a, t, z)), colour, light=.58 * light)
        if sill:
            self.poly(((a, y, z), (b, y, z), (b, y, d), (a, y, d)), colour, light=1.02 * light)

    # windows --------------------------------------------------------------------
    def room(self, *key, lit=.42):
        """Room number for the paint: about `lit` of the rooms have light at night."""
        r = seed_of(self.key, *key)
        return round(.04 + r / lit * .52 if r < lit else .84 + (r - lit) / (1. - lit) * .15, 3)

    def pane(self, a, b, y, h, z, colour, kind=PAINT, room=0., uv=None, light=1.):
        self.sheet(a, b, y, h, z, colour, kind, room, light, uv)

    def glass(self, h, depth, room, colour="glaze", kind=WINDOW, plain=False):
        """The pane of a hole, arched where the hole is. plain: no cream sash, for steel windows with `bars`."""
        def uv(x, y):
            u, v = (x - h.a) / h.w, (h.h - y) / (h.h - h.y)
            return (.09 + .37 * u, .09 + .36 * v) if plain else (u, v)
        if self.low:
            self.sheet(h.a, h.b, h.y, h.h, .05, colour, kind, room)
            return
        if self.flat(h):
            depth = -.02
        if plain and self.thrift > 1 and h.rise < .01:
            self._plain[id(h)] = (depth, room, colour, kind)      # `bars` draws the panes on a dark frame
            return
        if h.rise > .01:
            pts = [(h.a, h.y), (h.b, h.y)] + arc(h.a, h.b, h.spring, h.rise, self.steps(h))[::-1]
            self.poly([(x, y, -depth) for x, y in pts], colour, kind, room, mapping=[uv(x, y) for x, y in pts])
        else:
            self.sheet(h.a, h.b, h.y, h.h, -depth, colour, kind, room, uv=(uv(h.a, h.y), uv(h.b, h.y), uv(h.b, h.h), uv(h.a, h.h)))

    def bars(self, h, depth, across, up, colour="black", width=.055, border=.07):
        """A dark steel frame with `across` by `up` lights. Always comes after glass(plain=True)."""
        if self.low:
            return
        if id(h) in self._plain:
            depth, room, tint, kind = self._plain.pop(id(h))
            across, up, e = min(across, 2 if h.w < 2.6 else 3), min(up, 2) if self.thrift < 3 else 1, border
            self.sheet(h.a, h.b, h.y, h.h, -depth, colour)
            for i in range(across):
                for j in range(up):
                    u0, u1, v0, v1 = i / across, (i + 1) / across, j / up, (j + 1) / up
                    lo, hi = h.a + e / 2. + (h.w - e) * u0 + e / 2., h.a + e / 2. + (h.w - e) * u1 - e / 2.
                    y0, y1 = h.y + e / 2. + (h.h - h.y - e) * v0 + e / 2., h.y + e / 2. + (h.h - h.y - e) * v1 - e / 2.
                    self.sheet(lo, hi, y0, y1, -depth + .012, tint, kind, room, uv=((.09 + .37 * u0, .45 - .36 * v0), (.09 + .37 * u1, .45 - .36 * v0), (.09 + .37 * u1, .45 - .36 * v1), (.09 + .37 * u0, .45 - .36 * v1)))
            return
        z = -depth + .035
        a, b, y, t = h.a, h.b, h.y, h.h if h.rise < .01 else h.spring
        for p in ((a, a + border, y, t), (b - border, b, y, t), (a, b, y, y + border)) + (((a, b, t - border, t),) if h.rise < .01 else ()):
            self.sheet(*p, z, colour)
        for i in range(1, across):
            x = a + (b - a) * i / across
            top = t
            if h.rise > .01:
                pts = arc(h.a, h.b, h.spring, h.rise, 16)
                top = float(np.interp(x, [p[0] for p in pts], [p[1] for p in pts]))
            self.sheet(x - width / 2., x + width / 2., y, top, z, colour)
        for i in range(1, up):
            v = y + (t - y) * i / up
            self.sheet(a, b, v - width / 2., v + width / 2., z + .004, colour)

    def sill(self, a, b, y, out, colour, back=0., h=.18):
        """A window sill. Two plain faces when the block has to save."""
        if self.low:
            return
        if self.thrift > 1:
            self.poly(((a, y - h, out), (b, y - h, out), (b, y, out), (a, y, out)), colour)
            self.poly(((a, y, out), (b, y, out), (b, y, 0.), (a, y, 0.)), colour, light=1.06)
        else:
            self.ledge(a, b, y - h, y, out, colour, back)

    def arch_band(self, h, thick, out, colour, *, key=True, ears=0., start=0.):
        """A moulded band over an arch: hood mould, brick arch or frame. `ears` turn it out at the foot."""
        if self.low:
            return
        n = self.steps(h)
        inner = arc(h.a, h.b, h.spring, h.rise, n)
        k = (h.w / 2. + thick) / (h.w / 2.)
        cx = h.x
        outer = arc(h.a - thick, h.b + thick, h.spring, min(h.rise + thick, h.w / 2. + thick) if h.rise > .32 * h.w else h.rise * k + thick * .75, n)
        for i in range(n):
            a, b, c, d = inner[i], inner[i + 1], outer[i + 1], outer[i]
            self.poly(((a[0], a[1], out), (b[0], b[1], out), (c[0], c[1], out), (d[0], d[1], out)), colour, light=1. - .05 * (i % 2))
            if self.thrift < 1 or h.w > 1.6:
                self.poly(((d[0], d[1], out), (c[0], c[1], out), (c[0], c[1], start), (d[0], d[1], start)), colour, light=1.05)
            self.poly(((a[0], a[1], start), (b[0], b[1], start), (b[0], b[1], out), (a[0], a[1], out)), colour, light=.64)
        for x, s in ((h.a, -1), (h.b, 1)):
            lo, hi = (x - thick - ears, x) if s < 0 else (x, x + thick + ears)
            y0, y1, o = h.spring - (.2 if ears else .1), h.spring + .015, out + .02
            self.sheet(lo, hi, y0, y1, o, colour)
            self.poly(((lo, y0, start), (hi, y0, start), (hi, y0, o), (lo, y0, o)), colour, light=.62)
            if self.thrift < 2:
                p = ((lo, y0, start), (lo, y0, o), (lo, y1, o), (lo, y1, start)) if s < 0 else ((hi, y0, o), (hi, y0, start), (hi, y1, start), (hi, y1, o))
                self.poly(p, colour, light=.86)
                if ears:
                    self.poly(((lo, y1, o), (hi, y1, o), (hi, y1, start), (lo, y1, start)), colour, light=1.06)
        if key:
            t = h.h
            self.poly(((cx - .1, t - .06, out + .07), (cx + .1, t - .06, out + .07), (cx + .15, t + thick + .1, out + .07), (cx - .15, t + thick + .1, out + .07)), colour, light=1.05)
            for s in (-1, 1):
                p = ((cx + s * .1, t - .06, 0.), (cx + s * .1, t - .06, out + .07), (cx + s * .15, t + thick + .1, out + .07), (cx + s * .15, t + thick + .1, 0.))
                self.poly(p if s < 0 else p[::-1], colour, light=.86)
            self.poly(((cx - .15, t + thick + .1, out + .07), (cx + .15, t + thick + .1, out + .07), (cx + .15, t + thick + .1, 0.), (cx - .15, t + thick + .1, 0.)), colour, light=1.06)

    def shutters(self, h, colour, width=None):
        """Louvred shutters, folded open against the wall."""
        if self.low:
            return
        w = width or min(.46, h.w * .42)
        t = h.spring if h.rise > .01 else h.h
        for a, b in ((h.a - w - .05, h.a - .05), (h.b + .05, h.b + w + .05)):
            self.block(a, b, h.y, t, 0., .05, colour, under=False)
            for lo, hi in ((h.y + .1, (h.y + t) / 2. - .05), ((h.y + t) / 2. + .05, t - .1)):
                n = round((hi - lo) / .13)
                self.poly(((a + .07, lo, .056), (b - .07, lo, .056), (b - .07, hi, .056), (a + .07, hi, .056)), colour, FLUTE,
                          mapping=((0., .5), (0., .5), (n, .5), (n, .5)), light=1.05)

    # growing things --------------------------------------------------------------
    def blob(self, x, y, o, rx, ry, ro, colour, key, sides=6, rings=2):
        """A rounded leafy ball with soft light: bright on top, plum in its shade."""
        if self.low:
            return
        if self.thrift > 1:
            sides, rings = min(sides, 6), 1
        colour = hexa(colour)
        rows = []
        for j in range(rings + 1):
            t = -.42 + 1.12 * j / rings            # latitude, from just under the belly up
            row = []
            for i in range(sides):
                a = math.tau * (i + .5 * (j % 2)) / sides
                k = 1. + .17 * (seed_of(key, i, j) - .5)
                nx, ny, no = math.cos(t) * math.cos(a), math.sin(t), math.cos(t) * math.sin(a)
                row.append(((x + rx * k * nx, y + ry * k * ny, o + ro * k * no), (nx, ny + .15, no), .74 + .36 * max(0., min(1., ny * .7 + .45))))
            rows.append(row)
        top = ((x, y + ry * (1. + .08 * seed_of(key, "t")), o), (0., 1., 0.), 1.12)

        def face(*v):
            self.poly([p for p, _, _ in v], colour, light=[l for _, _, l in v], normals=[n for _, n, _ in v], mapping=[(.5, .5)] * len(v))
        for lo, hi in zip(rows, rows[1:]):
            shift = 0 if rows.index(lo) % 2 == 0 else 1
            for i in range(sides):
                k = (i + 1) % sides
                if shift == 0:
                    face(lo[i], hi[i], lo[k])
                    face(lo[k], hi[i], hi[k])
                else:
                    face(lo[i], hi[k], lo[k])
                    face(lo[i], hi[i], hi[k])
        last = rows[-1]
        for i in range(sides):
            face(last[i], top, last[(i + 1) % sides])

    def flower(self, x, y, o, size, colour, tilt=.6):
        """One big soft blossom that looks up and out."""
        if self.low:
            return
        c, s = math.cos(tilt), math.sin(tilt)
        pts = []
        for i in range(5):
            a = math.tau * i / 5 + .3
            u, v = size * math.cos(a), size * math.sin(a)
            pts.append((x + u, y + v * c, o - v * s))
        self.poly(pts, colour, light=1.08, normals=[(0., .7, .7)] * 5, mapping=[(.5, .5)] * 5)
        if self.thrift > 2:
            return
        k = size * .34
        self.poly([(x + k * math.cos(a), y + k * math.sin(a) * c + .012 * s, o - k * math.sin(a) * s + .012 * c + .004) for a in (.5, 2.6, 4.7)],
                  "yellow" if hexa(colour) != hexa("yellow") else "cedar", normals=[(0., .7, .7)] * 3, mapping=[(.5, .5)] * 3)

    def flower_box(self, a, b, y, colour="cedar", key="", out=.34, blooms=("pink", "yellow", "poppy", "petal")):
        """A window box: trough, a bumpy hedge of leaves, a few large flowers."""
        if self.low:
            return
        self.moulding(a, b, [(.02, y - .24), (out - .06, y - .24), (out, y - .02), (out - .04, y)], colour, crease=5.)
        n = max(2, int(round((b - a) / (.34 + .13 * self.thrift))))
        crest = []
        for i in range(n + 1):
            x = a + .03 + (b - a - .06) * i / n
            k = seed_of(self.key, key, i)
            crest.append((x, y + .10 + .15 * k * (.35 if i in (0, n) else 1.), out * .52 + .06 * (k - .5)))
        green = ("leaf", "leaf2", "leaf3")
        for i in range(n):
            (x0, y0, o0), (x1, y1, o1) = crest[i], crest[i + 1]
            g = green[int(seed_of(self.key, key, "g", i) * 3)]
            self.poly(((x0, y - .05, out + .05), (x1, y - .05, out + .05), (x1, y1, o1), (x0, y0, o0)), g, light=(.78, .78, 1.1, 1.1),
                      normals=[(0., .3, 1.), (0., .3, 1.), (0., 1., .5), (0., 1., .5)])
            self.poly(((x0, y0, o0), (x1, y1, o1), (x1, y - .02, .02), (x0, y - .02, .02)), g, light=(1.1, 1.1, .8, .8))
        count = max(2, int((b - a) / (.27 + .08 * self.thrift)))
        for i in range(count):
            t = (i + .5) / count
            k = seed_of(self.key, key, "f", i)
            self.flower(a + (b - a) * t, y + .05 + .13 * k, out * .74 + .06 * (1. - k), .085 + .02 * k, blooms[int(seed_of(self.key, key, "c", i) * len(blooms))], tilt=.45)

    def planter(self, x, kind="pot", size=1., key="", out=.42, colour=None, blooms=("pink", "yellow", "poppy", "petal")):
        """Something green at the door. pot, tub, box or topiary."""
        if self.low:
            return
        y = self.ground(x)
        k = size
        if kind == "box":
            w, d, h = 1.05 * k, .44 * k, .5 * k
            c = colour or "cedar"
            self.moulding(x - w / 2, x + w / 2, [(out - d / 2, y - .1), (out + d / 2 - .04, y - .1), (out + d / 2, y + h), (out + d / 2 - .06, y + h + .02), (out - d / 2, y + h - .03)], c, crease=5.)
            for i, (dx, r, up) in enumerate(((-.3, .25, .10), (.02, .31, .17), (.31, .24, .09))):
                self.blob(x + dx * w, y + h + up * k, out, r * k, r * 1.05 * k, .24 * k, ("leaf2", "leaf", "leaf3")[i], (self.key, key, i), sides=5, rings=1)
            n, ytop, r = 5, y + h + .24 * k, w * .42
        else:
            c = colour or "terracotta"
            r0, r1, h = (.17, .25, .46) if kind != "tub" else (.27, .31, .44)
            self.tube(x, out, y - .05, y + h * k, r0 * k, r1 * k, c, 6)
            self.tube(x, out, y + h * k - .1 * k, y + h * k, r1 * k * 1.13, r1 * k * 1.13, c, 6, cap="4a3a34")
            if kind == "topiary":
                self.tube(x, out, y + h * k, y + 1.02 * k, .035, .035, "walnut", 4)
                self.blob(x, y + 1.2 * k, out, .34 * k, .36 * k, .34 * k, "leaf3", (self.key, key))
                self.blob(x, y + 1.66 * k, out, .22 * k, .24 * k, .22 * k, "leaf", (self.key, key, 2), sides=6, rings=1)
                n = 0
            else:
                self.blob(x, y + h * k + .16 * k, out, .36 * k, .36 * k, .33 * k, "leaf", (self.key, key))
                n, ytop, r = 4, y + h * k + .27 * k, .27 * k
        for i in range(n if self.thrift < 3 else 0):
            a = -.9 + 4.9 * i / max(1, n)
            q = seed_of(self.key, key, "b", i)
            self.flower(x + r * math.cos(a) * (.6 + .5 * q), ytop + .1 * q * k, out + .27 * k * abs(math.sin(a)) + .03, .085 * k, blooms[int(q * 97) % len(blooms)])
        self.solids.append((x - .35 * k, x + .35 * k, out + .35 * k, 1.0))

    def tube(self, x, o, y0, y1, r0, r1, colour, sides=6, cap=None, kind=PAINT, light=1.):
        """An upright round thing: pot, post, column, drum."""
        if self.low and r0 < .3:
            return
        ring = [(math.cos(math.tau * i / sides), math.sin(math.tau * i / sides)) for i in range(sides)]
        for i in range(sides):
            c, s = ring[i]
            c1, s1 = ring[(i + 1) % sides]
            self.poly(((x + r0 * c, y0, o + r0 * s), (x + r1 * c, y1, o + r1 * s), (x + r1 * c1, y1, o + r1 * s1), (x + r0 * c1, y0, o + r0 * s1)), colour, kind,
                      light=(.86 * light, 1.04 * light, 1.04 * light, .86 * light), normals=((c, 0., s), (c, 0., s), (c1, 0., s1), (c1, 0., s1)),
                      mapping=((i, 1.), (i, 0.), (i + 1, 0.), (i + 1, 1.)))
        if cap:
            self.poly([(x + r1 * c, y1, o + r1 * s) for c, s in ring][::-1], cap, light=1.)

    def vine(self, a, b, y0, y1, key="", amount=26, colour=None):
        """Ivy on a wall: tilted leaf clumps, dense below, thinning upwards."""
        if self.low:
            return
        big = 1.
        if self.thrift > 1:
            amount, big = int(amount * .55), 1.35
        for i in range(amount):
            t = seed_of(self.key, key, i, "y") ** 1.5
            spread = 1. - .55 * t
            x = (a + b) / 2. + (b - a) / 2. * spread * (2. * seed_of(self.key, key, i, "x") - 1.)
            y = y0 + (y1 - y0) * t
            s = (.20 + .17 * seed_of(self.key, key, i, "s")) * big
            c = colour or ("leaf", "leaf3", "leaf2")[int(seed_of(self.key, key, i, "c") * 3)]
            pts = [(x + s * math.cos(q) * (1. + .3 * seed_of(key, i, q)), y + s * math.sin(q), .05 + .10 * (1. - math.sin(q)) + .04 * seed_of(i, key)) for q in (.4, 1.6, 2.9, 4.1, 5.3)]
            self.poly(pts, c, light=[1.1 if p[1] > y else .78 for p in pts], normals=[(0., .45, 1.)] * 5, mapping=[(.5, .5)] * 5)

    # light ----------------------------------------------------------------------
    def lantern(self, x, y, size=1., out=.34, colour="bronze"):
        """A wall lantern with a warm body and a pointed cap."""
        if self.low:
            return
        w, h = .115 * size, .34 * size
        self.sheet(x - .06, x + .06, y + h * .5, y + h + .2, .02, colour)
        self.poly(((x, y + h + .05, 0.), (x, y + h + .05, out), (x, y + h + .11, out), (x, y + h + .11, 0.)), colour)
        self.poly(((x - .025, y + h + .11, out), (x + .025, y + h + .11, out), (x + .025, y + h + .11, 0.), (x - .025, y + h + .11, 0.)), colour, light=1.1)
        k, e = .72, 1.45
        for i in range(4):
            c0, s0 = ((-1, 1), (1, 1), (1, -1), (-1, -1))[i]
            c1, s1 = ((1, 1), (1, -1), (-1, -1), (-1, 1))[i]
            self.poly(((x + c0 * w * k, y, out + s0 * w * k), (x + c1 * w * k, y, out + s1 * w * k), (x + c1 * w, y + h, out + s1 * w), (x + c0 * w, y + h, out + s0 * w)), "lamp", LAMP)
            self.poly(((x + c0 * w * e, y + h, out + s0 * w * e), (x + c1 * w * e, y + h, out + s1 * w * e), (x, y + h * 1.55, out)), colour, light=1.05)
        self.poly(((x - w * e, y + h, out - w * e), (x + w * e, y + h, out - w * e), (x + w * e, y + h, out + w * e), (x - w * e, y + h, out + w * e)), colour, light=.6)
        self.sheet(x - w * .8, x + w * .8, y - .05, y, out + w * .8, colour)

    def gooseneck(self, x, y, out=.55, colour="forest"):
        """A barn lamp over a sign."""
        if self.low:
            return
        pts = [(0., y), (.22, y + .20), (.42, y + .19), (out, y + .02)]
        for (o0, y0), (o1, y1) in zip(pts, pts[1:]):
            self.poly(((x - .018, y0, o0), (x + .018, y0, o0), (x + .018, y1, o1), (x - .018, y1, o1)), colour)
            self.poly(((x, y0 - .02, o0), (x, y0 + .02, o0), (x, y1 + .02, o1), (x, y1 - .02, o1)), colour)
        self.cone(x, y + .04, out, .035, .17, -.15, colour, 6)
        self.poly([(x + .14 * math.cos(math.tau * i / 6), y - .095, out + .14 * math.sin(math.tau * i / 6)) for i in range(6)], "lamp", LAMP)

    def cone(self, x, y, o, r0, r1, dy, colour, sides=6, kind=PAINT):
        """From radius r0 at height y to radius r1 at y + dy."""
        for i in range(sides):
            a, b = math.tau * i / sides, math.tau * (i + 1) / sides
            p = ((x + r0 * math.cos(a), y, o + r0 * math.sin(a)), (x + r0 * math.cos(b), y, o + r0 * math.sin(b)),
                 (x + r1 * math.cos(b), y + dy, o + r1 * math.sin(b)), (x + r1 * math.cos(a), y + dy, o + r1 * math.sin(a)))
            n = [(math.cos(q), .45, math.sin(q)) for q in (a, b, b, a)]
            if dy > 0:
                p, n = p[::-1], n[::-1]
            self.poly(p if r0 > 1e-4 else (p[0], *p[2:]) if dy <= 0 else p[:3], colour, kind, normals=n if r0 > 1e-4 else n[:3])

    def string_lights(self, a, b, sag=.35, n=9):
        """Warm bulbs on a wire between two points (x, y, offset)."""
        if self.low:
            return
        last = a
        for i in range(1, n + 1):
            t = i / n
            p = tuple(a[k] + (b[k] - a[k]) * t - (sag * 4. * t * (1. - t) if k == 1 else 0.) for k in range(3))
            self.poly((last, p, (p[0], p[1] + .02, p[2]), (last[0], last[1] + .02, last[2])), "black")
            if i < n:
                s = .055
                x, y, o = p[0], p[1] - .07, p[2]
                ring = [(x + s, y, o), (x, y, o + s), (x - s, y, o), (x, y, o - s)]
                for j in range(4):
                    self.poly((ring[j], (x, y + s * 1.2, o), ring[(j + 1) % 4]), "lamp", LAMP)
                    self.poly((ring[j], ring[(j + 1) % 4], (x, y - s * 1.3, o)), "lamp", LAMP)
            last = p

    # cloth and canopies ------------------------------------------------------------
    def awning(self, a, b, y, cloth, *, second="cream_cloth", out=1.15, drop=.82, kind="stripe", stripe=.5, closed=True):
        """Canvas over a shop window. stripe: scalloped stripes. shed: one plain cloth with a pale hem.
        dome: a round hood. y is where it meets the wall."""
        prof = [(.05, y), (out * .58, y - drop * .40), (out, y - drop)]
        if kind == "dome":
            prof = [(.05, y + .1), (out * .55, y - drop * .05), (out * .9, y - drop * .42), (out, y - drop)]
        if self.low:
            tint = mix(cloth, second, .38) if kind == "stripe" else cloth
            self.poly(((a, y - drop, out), (b, y - drop, out), (b, y, .05), (a, y, .05)), tint, light=1.03)
            self.sheet(a, b, y - drop - .18, y - drop, out, tint, light=.9)
            return
        nn = []
        for i, p in enumerate(prof):
            q = prof[max(0, i - 1)]
            r = prof[min(len(prof) - 1, i + 1)]
            nn.append((0., r[0] - q[0], q[1] - r[1]))
        n = max(3, int(round((b - a) / stripe))) | 1 if kind != "shed" else 1
        for i in range(n):
            lo, hi = a + (b - a) * i / n, a + (b - a) * (i + 1) / n
            c = cloth if i % 2 == 0 else second
            for (p, u), (q, v), l0, l1 in zip(zip(prof, nn), zip(prof[1:], nn[1:]), (1., 1.04, 1.02), (1.04, 1.02, .98)):
                self.poly(((lo, q[1], q[0]), (hi, q[1], q[0]), (hi, p[1], p[0]), (lo, p[1], p[0])), c, light=(l1, l1, l0, l0), normals=(v, v, u, u))
            o, h = prof[-1]
            if kind == "shed":
                self.sheet(lo, hi, h - .2, h + .01, o, c, light=.94)
                self.sheet(lo, hi, h - .2, h - .13, o + .008, second)
            else:
                s = (hi - lo) * .24
                self.poly(((lo, h - .13, o), (lo + s, h - .235, o), (hi - s, h - .235, o), (hi, h - .13, o), (hi, h + .005, o), (lo, h + .005, o)), c, light=.95)
        if closed:
            for x, s in ((a, -1), (b, 1)):
                pts = [(x, prof[-1][1], .05)] + [(x, q[1], q[0]) for q in prof[::-1]]
                self.poly(pts if s < 0 else pts[::-1], cloth, light=.84)

    def canopy(self, a, b, y, *, out=1.35, thick=.17, colour="bronze", rim="brass", rods=True, lamps=True):
        """A flat steel canopy on tie rods with small lamps under it."""
        if self.low:
            self.poly(((a, y, out), (b, y, out), (b, y + thick, 0.), (a, y + thick, 0.)), colour)
            return
        self.block(a, b, y, y + thick, 0., out, colour)
        self.sheet(a, b, y + thick * .32, y + thick * .62, out + .008, rim)
        n = max(2, int(round((b - a) / 2.6)) + 1)
        for i in range(n):
            x = a + .25 + (b - a - .5) * i / (n - 1)
            if rods:
                self.poly(((x - .016, y + thick, out - .18), (x + .016, y + thick, out - .18), (x + .016, y + 1.15, .02), (x - .016, y + 1.15, .02)), colour)
                self.poly(((x, y + thick - .02, out - .18), (x, y + thick + .02, out - .18), (x, y + 1.17, .02), (x, y + 1.13, .02)), colour)
                self.sheet(x - .06, x + .06, y + 1.08, y + 1.22, .03, colour)
        if lamps:
            for i in range(2 * n - 1):
                x = a + .3 + (b - a - .6) * i / (2 * n - 2)
                self.poly(((x - .09, y - .004, out * .55 - .09), (x + .09, y - .004, out * .55 - .09), (x + .09, y - .004, out * .55 + .09), (x - .09, y - .004, out * .55 + .09)), "lamp", LAMP)

    # signs -------------------------------------------------------------------------
    def fascia(self, a, b, y, h, colour, words="", ink="trim", line="brass", z=.02, glow=False, size=None, dz=.07):
        """A sign board. Words stay generic: BOOKS, COFFEE, FLOWERS, BAKERY, TOYS ..."""
        self.panel(a, b, y, h, z, dz, colour, bevel=.045)
        if self.low:
            return
        w = z + dz + .006
        if line:
            for lo, hi in ((y + .075, y + .1), (h - .1, h - .075)):
                self.sheet(a + .1, b - .1, lo, hi, w, line)
        if words:
            tall = size or (h - y) * .44
            tall = min(tall, (b - a) * .82 / (.785 * len(words) * .82))      # a long name gets smaller letters, not squeezed ones
            wide = min((b - a) * .82, tall * .74 * len(words) * 1.06)
            self.write(words, (a + b) / 2., (y + h) / 2. - tall / 2., w + .006, wide, tall, ink, NEON if glow else PAINT)

    def write(self, words, x, y, z, width, height, colour, kind=PAINT, weight=760):
        if self.low:
            return
        for tri in letters(words, weight):
            self.poly(tuple((x + u * width, y + v * height, z) for u, v in tri), colour, kind, light=1.04, mapping=((.5, .5),) * 3)

    def _flag(self, x, half, o0, o1):
        """The two faces of something that sticks out from the wall: mapping of (s, y) for each side."""
        wide = o1 - o0
        return ((lambda s, y, lift=0.: (x + half + lift, y, o1 - s)), (lambda s, y, lift=0.: (x - half - lift, y, o0 + s))), wide

    def blade(self, x, y, picture, board="forest", ink="trim", *, size=.95, shape="oval", line="brass", out=.16):
        """A hanging sign across the pavement, read by everyone who rides along the street.
        picture: a word, or bicycle, rabbit, cup, flower, loaf, book, note, scissors."""
        if self.low:
            return
        w = size * (1.18 if shape in ("oval", "plank") else 1.)
        h = size * {"oval": .8, "round": 1., "shield": 1.08, "plank": .46, "arch": .9}[shape]
        o0, o1 = out, out + w
        sides, _ = self._flag(x, .035, o0, o1)
        cy = y - h / 2. - .16
        outline = blade_outline(shape, w, h)
        # iron arm with a curl
        self.block(x - .022, x + .022, y - .02, y + .03, 0., o1 + .06, "black")
        self.block(x - .06, x + .06, y - .3, y + .16, 0., .03, "black")
        self.poly(((x, y - .28, .02), (x, y - .24, .02), (x, y - .01, .34), (x, y - .05, .34)), "black")
        for o in (o0 + w * .2, o1 - w * .2):
            self.poly(((x, y - .17, o - .012), (x, y - .17, o + .012), (x, y, o + .012), (x, y, o - .012)), "black")
        n = len(outline)
        for i in range(n):
            (s0, v0), (s1, v1) = outline[i], outline[(i + 1) % n]
            a, b = sides[0](s0, cy + v0), sides[0](s1, cy + v1)
            if self.thrift < 2:
                self.poly((a, (a[0] - .07, a[1], a[2]), (b[0] - .07, b[1], b[2]), b), line or board, light=.9 + .1 * (v0 + v1 > 0))
        shrink = lambda k: [(w / 2. + (s - w / 2.) * k, v * k) for s, v in outline]  # noqa: E731
        for side in sides:
            if line:
                self.poly([side(s, cy + v) for s, v in outline], line)
            self.poly([side(s, cy + v, .006 if line else 0.) for s, v in (shrink(.9) if line else outline)], board)
            if picture in PICTURES:
                k = min(w, h * 1.12) * .40
                for c, pts in PICTURES[picture]():
                    self.poly([side(w / 2. + px * k, cy + py * k, .012) for px, py in pts], ink if c == "ink" else c, light=1.05)
            else:
                tall = min(h * .34, w * .8 / max(1., .72 * len(picture)))
                wide = min(w * .76, tall * .74 * len(picture) * 1.05)
                for tri in letters(picture, 780):
                    self.poly([side(w / 2. + u * wide, cy - tall / 2. + v * tall, .012) for u, v in tri], ink, light=1.05)

    # doors and shopfronts -------------------------------------------------------------
    def door(self, x, w, y, h, z, colour, *, key="", leaves=1, glass=True, handle="brass"):
        """A panelled door with a glazed upper part, brass foot plate and pull."""
        if self.low:
            self.sheet(x - w / 2., x + w / 2., y, y + h, z, colour)
            return
        lw = w / leaves
        for i in range(leaves):
            a, b = x - w / 2. + i * lw + .012, x - w / 2. + (i + 1) * lw - .012
            self.sheet(a, b, y, y + h, z, colour, light=(.86, .86, 1., 1.))
            if glass:
                self.pane(a + .13, b - .13, y + .78, y + h - .15, z + .012, "56616a", WINDOW, self.room("door", key, lit=.99), uv=((.12, .42), (.44, .42), (.44, .1), (.12, .1)))
                self.sheet(a + .13, b - .13, y + .3, y + .66, z + .012, colour, light=1.25)
            else:
                self.panel(a + .13, b - .13, y + .3, y + h * .46, z, -.02, colour, bevel=.04)
                self.panel(a + .13, b - .13, y + h * .52, y + h - .15, z, -.02, colour, bevel=.04)
            self.sheet(a + .03, b - .03, y + .03, y + .2, z + .01, handle)
            s = (b - .09) if (i == 0) else (a + .09)
            self.sheet(s - .026, s + .026, y + .82, y + 1.34, z + .05, handle)

    def shopfront(self, a, b, y0, top, wood, *, door=.5, leaves=1, riser=.55, display=SHOP, key="", inset=.16, deep=.95, tile="c9a27e", riser_colour=None,
                  trim="brass", posts=True, leaf=None, lamp=True, handle="brass"):
        """The glazed front of a shop between two piers, with a recessed entrance.

        y0 is the shop floor. The low panels under the glass take up the slope of the pavement.
        `door` is the place of the entrance from 0 (left) to 1 (right), or None for windows only.
        The caller cuts the hole (a, b, foot, top) with `shop_hole`."""
        foot = min(self.ground(a), self.ground(b), self.ground((a + b) / 2.)) - .6
        riser_colour = riser_colour or wood
        leaf = leaf or wood
        high = max(self.ground(a), self.ground(b), self.ground((a + b) / 2.))
        sill = min(max(y0 + riser, high + .34), top - 1.2)
        dw = 1.12 if leaves == 1 else 1.76
        mouth = dw + .62
        spans, gap = [(a, b)], None
        if door is not None and b - a > mouth + .1:
            c = a + mouth / 2. + (b - a - mouth) * door
            if c - mouth / 2. - a < .55:
                c = a + mouth / 2.
            if b - c - mouth / 2. < .55:
                c = b - mouth / 2.
            gap = (c - mouth / 2., c + mouth / 2.)
            spans = [s for s in ((a, gap[0]), (gap[1], b)) if s[1] - s[0] > .3]
        elif door is not None:
            gap = (a, b)
            c = (a + b) / 2.
            dw = min(dw, b - a - .16)
            spans = []
        seed = self.room("shop", key, lit=.99)
        if self.low:
            self.sheet(a, b, foot, sill, .02, riser_colour)
            for s in spans or [(a, b)] if self.join < 3 else [(a, b)]:
                self.sheet(*s, sill, top, .03, "glaze", display, seed)
            if gap and self.join > 5:
                self.doors.append((c, y0))
            elif gap:
                self.sheet(c - dw / 2., c + dw / 2., y0, y0 + 2.25, .05, leaf)
                self.doors.append((c, y0))
            return
        z = -inset
        for x, s in ((a, 1), (b, -1)):
            p = ((x, foot, 0.), (x, foot, z), (x, top, z), (x, top, 0.))
            self.poly(p if s > 0 else p[::-1], wood, light=.7)
        self.poly(((a, top, z), (b, top, z), (b, top, 0.), (a, top, 0.)), wood, light=.55)
        for k, (lo, hi) in enumerate(spans):
            wide = hi - lo
            # low panels
            n = max(1, int(round(wide / 1.25)))
            self.sheet(lo, hi, foot, sill, z + .06, riser_colour)
            for i in range(n):
                p, q = lo + .1 + (wide - .2) * i / n + .05, lo + .1 + (wide - .2) * (i + 1) / n - .05
                bottom = max(self.ground(p), self.ground(q)) + .12
                if sill - bottom > .24 and self.thrift > 1:
                    self.sheet(p, q, bottom, sill - .12, z + .066, mix(riser_colour, "trim", .16))
                elif sill - bottom > .24:
                    self.panel(p, q, bottom, sill - .12, z + .06, -.035, riser_colour, mix(riser_colour, "trim", .14), bevel=.045)
            self.ledge(lo, hi, sill - .07, sill + .05, z + .17, trim if trim else wood, back=z)
            m = max(1, int(round(wide / 3.)))
            for i in range(m):
                p, q = lo + wide * i / m, lo + wide * (i + 1) / m
                self.sheet(p + .05, q - .05, sill + .04, top - .03, z, "dusk" if (i + k) % 2 else "glaze", display, seed, uv=((0., 1.), (1., 1.), (1., 0.), (0., 0.)))
                if i:
                    self.post(p, .11, sill, top, z, z + .12, wood)
        bar = sill + (top - sill) * .74
        for lo, hi in spans:
            self.block(lo, hi, bar - .045, bar + .045, z, z + .09, wood, ends=False)
        if posts:
            for x in sorted({round(v, 3) for s in spans for v in s} | ({round(gap[0], 3), round(gap[1], 3)} if gap else set())):
                s = min(max(x, a + .075), b - .075)
                self.post(s, .15, foot, top, z, .035, wood)
        if gap:
            lo, hi = gap
            back = -deep
            p0, p1 = c - dw / 2., c + dw / 2.
            for x0, z0, x1, z1 in ((lo, z, p0, back), (p1, back, hi, z)):
                self.poly(((x0, y0 - .05, z0), (x1, y0 - .05, z1), (x1, sill, z1), (x0, sill, z0)), riser_colour, light=.74)
                self.poly(((x0, sill, z0), (x1, sill, z1), (x1, top, z1), (x0, top, z0)), "dusk", display, seed, mapping=((.02, .98), (.48, .98), (.48, .02), (.02, .02)))
            self.poly(((lo, y0, .03), (hi, y0, .03), (p1, y0, back), (p0, y0, back)), tile, light=(1., 1., .8, .8))
            self.sheet(lo, hi, foot, y0, .03, mix(tile, "recess", .4))
            self.poly(((p0, top - .01, back), (p1, top - .01, back), (hi, top - .01, z), (lo, top - .01, z)), wood, light=.6)
            leaf_top = min(2.3, top - y0 - .3)
            self.door(c, dw, y0, leaf_top, back, leaf, key=key, leaves=leaves, handle=handle)
            self.sheet(p0, p1, y0 + leaf_top, y0 + leaf_top + .1, back + .03, wood)
            self.sheet(p0, p1, y0 + leaf_top + .1, top, back, "dusk", WINDOW, seed, uv=((.08, .46), (.46, .46), (.46, .08), (.08, .08)))
            if lamp and self.thrift < 2:
                self.drop_lamp((lo + hi) / 2., top - .32, -.5)
            self.step(lo - .06, hi + .06, y0, .3)
            self.doors.append((c, y0))

    def step(self, a, b, y, out, colour="stone"):
        """A door stone. It reaches down into the pavement wherever that is lower than the floor."""
        if self.low:
            return
        if y - min(self.ground(a), self.ground(b)) > .035:
            foot = min(self.ground(a), self.ground(b)) - .3
            self.moulding(a, b, [(.0, foot), (out, foot), (out, y - .05), (out - .04, y - .004), (0., y - .004)], colour, crease=5.)
            if y - min(self.ground(a), self.ground(b)) > .24:
                self.moulding(a - .12, b + .12, [(.0, foot), (out + .3, foot), (out + .3, y - .2), (out + .26, y - .16), (0., y - .16)], colour, crease=5.)

    def post(self, x, w, y, h, back, front, colour, kind=PAINT):
        """An upright: front and two sides."""
        if self.low:
            return
        self.block(x - w / 2., x + w / 2., y, h, back, front, colour, kind, over=False, under=False)

    def drop_lamp(self, x, y, o, size=.09):
        """A small hanging globe."""
        if self.low:
            return
        ring = [(x + size, y, o), (x, y, o + size), (x - size, y, o), (x, y, o - size)]
        for j in range(4):
            self.poly((ring[j], (x, y + size, o), ring[(j + 1) % 4]), "lamp", LAMP)
            self.poly((ring[j], ring[(j + 1) % 4], (x, y - size, o)), "lamp", LAMP)
        self.sheet(x - .01, x + .01, y + size, y + .32, o, "black")

    def shop_hole(self, a, b, top):
        """The hole a shopfront needs: from below the pavement to its head."""
        return Hole(a, b, min(self.ground(a), self.ground(b), self.ground((a + b) / 2.)) - .7, top, deep=True)

    # crowns --------------------------------------------------------------------------
    def bracket(self, x, w, y0, y1, out, colour):
        """A chunky console that carries a cornice."""
        if self.low:
            return
        h = y1 - y0
        prof = [(0., y0), (.13, y0 + h * .10), (out * .52, y0 + h * .56), (out, y0 + h * .72), (out, y1)] if self.thrift < 2 else [(.05, y0), (out, y0 + h * .62), (out, y1)]
        a, b = x - w / 2., x + w / 2.
        for (o0, v0), (o1, v1) in zip(prof, prof[1:]):
            n = math.hypot(o1 - o0, v1 - v0)
            down = max(0., (o1 - o0) / n)
            self.poly(((a, v0, o0), (b, v0, o0), (b, v1, o1), (a, v1, o1)), colour, light=1. - .34 * down)
        for s, xx in ((-1, a), (1, b)):
            # A fan from the upper inner corner keeps the hollow of the console.
            p = [(xx, y1, 0.)] + [(xx, v, o) for o, v in prof]
            self.poly(p if s < 0 else [p[0]] + p[:0:-1], colour, light=.84, mapping=[(.5, .5)] * len(p))

    def dentils(self, a, b, y, h, back, front, colour, pitch=.62, solid=True):
        """A row of small blocks under a cornice. solid=False paints them (two triangles)."""
        if self.low:
            return
        n = max(2, int(round((b - a) / (pitch * (1. + .25 * self.thrift)))))
        if not solid or self.thrift > 1:
            k = n / 9.
            # The paint draws light and dark bars around this tone: light ones match the wall, dark ones are gaps.
            self.sheet(a, b, y, h, front - .03, colour, FRET, 1., .68, uv=((0., 1.), (k, 1.), (k, 0.), (0., 0.)))
            return
        for i in range(n):
            x = a + (b - a) * (i + .5) / n
            w = (b - a) / n * .52
            self.sheet(x - w / 2., x + w / 2., y, h, front, colour)
            self.poly(((x - w / 2., y, back), (x + w / 2., y, back), (x + w / 2., y, front), (x - w / 2., y, front)), colour, light=.6)
            self.poly(((x - w / 2., y, back), (x - w / 2., y, front), (x - w / 2., h, front), (x - w / 2., h, back)), colour, light=.84)
            self.poly(((x + w / 2., y, front), (x + w / 2., y, back), (x + w / 2., h, back), (x + w / 2., h, front)), colour, light=.84)

    def coping(self, a, b, y, colour, *, thick=.32, over=.07, h=.15):
        """The cap on a parapet: a soft bar over the wall, seen from the street and from the air."""
        if self.low:
            e = self._end
            if self.join < 3:
                self.poly(((e(a, over), y + h, over), (e(b, over), y + h, over), (e(b, -thick), y + h, -thick), (e(a, -thick), y + h, -thick)), colour)
            self.sheet(a, b, y - .05, y + h, over, colour)
            return
        t = -thick - .05
        if self.thrift > 1:
            e = self._end
            self.sheet(a, b, y, y + h, over, colour)
            self.poly(((e(a, over), y + h, over), (e(b, over), y + h, over), (e(b, t), y + h, t), (e(a, t), y + h, t)), colour, light=1.06)
            self.poly(((e(b, t), y, t), (e(a, t), y, t), (e(a, t), y + h, t), (e(b, t), y + h, t)), colour, light=.88)
            for x, s in ((a, -1), (b, 1)):
                if self._open(x):
                    x -= s * .003 if self._butt(x) else -s * .003
                    pts = ((x, y, t), (x, y, over), (x, y + h, over), (x, y + h, t))
                    self.poly(pts if s < 0 else pts[::-1], colour, light=.88)
            return
        self.moulding(a, b, [(0., y - .01), (over, y + .01), (over, y + h - .05), (over - .05, y + h), (t + .05, y + h), (t, y + h - .05), (t, y)], colour, caps=False, crease=55.)
        for x, s in ((a, -1), (b, 1)):
            if self._open(x):
                # A few millimetres in or out keep the end off the plane of the wall round the corner.
                x -= s * .003 if self._butt(x) else -s * .003
                pts = ((x, y, t), (x, y, over), (x, y + h - .05, over), (x, y + h, over - .05), (x, y + h, t + .05), (x, y + h - .05, t))
                self.poly(pts if s < 0 else pts[::-1], colour, light=.88)

    def parapet_back(self, a, b, deck, top, colour, thick=.32):
        """The roof side of a front and its free ends, from the roof deck to under the coping."""
        e = self._end
        if self.low:
            return             # the wall itself is seen from behind
        if top - deck > .02:
            lo = deck - .05
            self.poly(((e(b, -thick), lo, -thick), (e(a, -thick), lo, -thick), (e(a, -thick), top, -thick), (e(b, -thick), top, -thick)), colour, light=.82)
            for x, s in ((a, -1), (b, 1)):
                if self._open(x) and not self._butt(x):
                    x += s * .003
                    p = ((x, lo, -thick), (x, lo, 0.), (x, top, 0.), (x, top, -thick))
                    self.poly(p if s < 0 else p[::-1], colour, light=.88)

    # balconies and railings -----------------------------------------------------------
    def railing(self, a, b, y, out, colour="black", h=1., pitch=.17, sides=True, back=0.):
        """Iron rails with real gaps. High up, or when the block has to save, the bars are painted on."""
        if self.low:
            self.sheet(a, b, y, y + h * .85, out, colour, FRET, 1., uv=((0., 1.), ((b - a) / 9. / pitch, 1.), ((b - a) / 9. / pitch, 0.), (0., 0.)))
            return
        runs = [((a, out), (b, out))]
        if sides:
            runs += [((a, back), (a, out)), ((b, out), (b, back))]
        for (x0, o0), (x1, o1) in runs:
            length = math.hypot(x1 - x0, o1 - o0)
            if length < .05:
                continue
            for lo, hi in ((y + h - .06, y + h), (y + .06, y + .1)):
                self.poly(((x0, lo, o0), (x1, lo, o1), (x1, hi, o1), (x0, hi, o0)), colour)
            self.poly(((x0, y + h, o0 - .03 * (o0 == o1)), (x1, y + h, o1 - .03 * (o0 == o1)), (x1, y + h, o1 + .03), (x0, y + h, o0 + .03)), colour, light=1.1)
            n = max(1, int(round(length / (pitch * (1. + .3 * self.thrift)))))
            for i in range(0, n + 1):
                t = i / n
                x, o = x0 + (x1 - x0) * t, o0 + (o1 - o0) * t
                k = .012 if i % n else .03
                if o0 == o1:
                    self.poly(((x - k, y, o), (x + k, y, o), (x + k, y + h, o), (x - k, y + h, o)), colour)
                else:
                    self.poly(((x, y, o - k), (x, y, o + k), (x, y + h, o + k), (x, y + h, o - k)), colour)

    def balcony(self, a, b, y, out=1.05, *, slab="stone", rail="black", h=1., plants="", key="", brackets=True):
        """A small balcony: slab with a rounded edge, consoles, railing, a box of flowers."""
        cheap = self.thrift > 1 or y - self.ground((a + b) / 2.) > 9.5
        if self.low:
            self.sheet(a, b, y - .2, y + h * .9, out, mix(rail, slab, .35))
            if self.join < 3:
                self.poly(((a, y, out), (b, y, out), (b, y, 0.), (a, y, 0.)), slab)
            return
        if cheap:
            self.block(a, b, y - .2, y, 0., out, slab)
            bars = lambda n: ((0., 1.), (n / 9., 1.), (n / 9., 0.), (0., 0.))  # noqa: E731
            o, p, q = out - .05, a + .05, b - .05
            tint = mix(rail, "bisque", .25)
            self.poly(((p, y, o), (q, y, o), (q, y + h, o), (p, y + h, o)), tint, FRET, 1., mapping=bars((q - p) / .2))
            for x in (p, q):
                self.poly(((x, y, 0.), (x, y, o), (x, y + h, o), (x, y + h, 0.))[::1 if x == p else -1], tint, FRET, 1., mapping=bars(o / .2))
            self.poly(((p, y + h, o + .04), (q, y + h, o + .04), (q, y + h, o - .04), (p, y + h, o - .04)), rail, light=1.1)
            self.poly(((p, y + h - .07, o + .04), (q, y + h - .07, o + .04), (q, y + h, o + .04), (p, y + h, o + .04)), rail)
        else:
            self.moulding(a, b, [(0., y - .2), (out - .05, y - .17), (out + .03, y - .11), (out + .03, y - .03), (out - .02, y), (0., y)], slab, crease=30.)
            self.railing(a + .06, b - .06, y, out - .06, rail, h)
        if brackets and self.thrift < 2:
            for x in (a + .25, b - .25):
                self.bracket(x, .13, y - .62, y - .17, out * .72, rail if rail != "black" else "bronze")
        if plants and (self.thrift < 3 or plants == "always"):
            w = min(.8, (b - a) * .36)
            spots = (a + .14 + w / 2., b - .14 - w / 2.) if b - a > 2.4 and not cheap else (a + .14 + w / 2. if seed_of(self.key, key, "side") < .5 else b - .14 - w / 2.,)
            for i, x in enumerate(spots):
                self.rail_box(x, w, y + h - .1, out - .06, (key, i))

    def rail_box(self, x, w, y, o, key):
        """Flowers hung over a rail: the flower box, moved outwards."""
        shift = Front.__new__(Front)
        shift.__dict__.update(self.__dict__)
        shift.x, shift.z = self.x - o * self.dz, self.z + o * self.dx
        shift.mitre = (0., 0.)
        shift.shades = []
        shift.flower_box(x - w / 2., x + w / 2., y, key=key, out=.27)

    # street furniture ----------------------------------------------------------------
    def bench(self, x, w=1.5, colour="cedar", out=.42):
        if self.low:
            return
        y = self.ground(x)
        for s in (-1, 1):
            self.block(x + s * (w / 2. - .16) - .035, x + s * (w / 2. - .16) + .035, y - .05, y + .44, out - .2, out + .2, "bronze", over=False)
        self.block(x - w / 2., x + w / 2., y + .42, y + .49, out - .22, out + .24, colour)
        self.moulding(x - w / 2., x + w / 2., [(out - .24, y + .58), (out - .20, y + .58), (out - .28, y + .9), (out - .32, y + .9)], colour, crease=5.)
        self.solids.append((x - w / 2., x + w / 2., out + .25, .9))

    def cafe_set(self, x, out, cloth="green_cloth", second="cream_cloth", key="", umbrella=True):
        """A round table, two chairs and, if you like, an umbrella."""
        if self.low:
            if umbrella:
                y = self.ground(x)
                self.cone(x, y + 2.75, out, .02, 1.12, -.5, mix(cloth, second, .3), 5)
            return
        y = self.ground(x)
        self.tube(x, out, y, y + .7, .05, .05, "bronze", 4)
        self.tube(x, out, y + .7, y + .75, .42, .42, "cedar", 8, cap="d9a878")
        for s in (-1, 1):
            cx = x + s * .72
            self.block(cx - .19, cx + .19, y + .4, y + .46, out - .19, out + .19, "petrol")
            for dx in (-.16, .16):
                for do in (-.16, .16):
                    self.sheet(cx + dx - .018, cx + dx + .018, y, y + .41, out + do, "bronze")
            q = cx + s * .19
            p = ((q, y + .5, out - .19), (q, y + .5, out + .19), (q + s * .08, y + .92, out + .17), (q + s * .08, y + .92, out - .17))
            self.poly(p if s < 0 else p[::-1], "petrol")
        if umbrella:
            self.tube(x, out, y + .75, y + 2.72, .03, .03, "walnut", 4)
            for i in range(8):
                a, b = math.tau * (i + .5) / 8, math.tau * (i + 1.5) / 8
                r, lo, hi = 1.18, y + 2.22, y + 2.78
                p, q = (x + r * math.cos(a), lo, out + r * math.sin(a)), (x + r * math.cos(b), lo, out + r * math.sin(b))
                c = cloth if i % 2 else second
                self.poly((p, (x, hi, out), q), c, normals=((math.cos(a), 1.1, math.sin(a)), (0., 1., 0.), (math.cos(b), 1.1, math.sin(b))), light=(1., 1.08, 1.))
                self.poly((p, q, (q[0], lo - .15, q[2]), (p[0], lo - .15, p[2])), c, light=.92)
        self.solids.append((x - .95, x + .95, out + .5, 1.))

    def bicycle(self, x, out=.38, colour="teal_cloth", basket="pink"):
        """A bicycle that leans on the wall, as large as life, with flowers in its basket."""
        if self.low:
            return
        y = self.ground(x) + .345
        k = .80
        n = 9 if self.thrift < 2 else 7

        def at(px, py):
            return x + px * k, y + (py + .32) * k * .985, out - (py + .32) * .14
        for wx in (-.66, .66):
            for q in _hoop(wx, -.32, .34, .425, n):
                self.poly([at(*p) for p in q], "black")
        for a in ((-.66, -.32, -.2, .3), (-.2, .3, .44, .34), (-.66, -.32, -.04, -.34), (-.04, -.34, -.24, .44), (-.04, -.34, .44, .34), (.66, -.32, .40, .56)):
            self.poly([at(*p) for p in _bar(*a, .085)], colour)
        for a, c in (((-.42, .47, -.1, .47, .11), "cedar"), ((.24, .62, .5, .56, .08), "black"), ((-.86, .16, -.5, .16, .05), "black")):
            self.poly([at(*p) for p in _bar(*a)], c)
        bx, by, bo = at(.66, .42)
        self.moulding(bx - .16, bx + .16, [(bo - .1, by - .16), (bo + .1, by - .16), (bo + .14, by + .08), (bo - .12, by + .08)], "honey", crease=5.)
        for i, dx in enumerate((-.09, .02, .11)):
            self.flower(bx + dx, by + .12 + .03 * (i % 2), bo + .03, .085, (basket, "yellow", "petal")[i])
        self.solids.append((x - .8, x + .8, out + .1, 1.))

    def a_board(self, x, out=1.05, picture="cup", board="forest", ink="trim"):
        """A small folding board on the pavement, for people who come along the street."""
        if self.low:
            return
        y, h, w = self.ground(x), .98, .62
        for s in (-1, 1):
            def at(o, v, lift=0.):
                return x + s * (.21 - .19 * v / h + lift), y + v, out + (o if s < 0 else -o)
            q = [(-w / 2., 0.), (w / 2., 0.), (w / 2., h), (-w / 2., h)]
            self.poly([at(*p) for p in q], "cedar")
            self.poly([at(o * .84, .16 + (v / h) * (h - .24), .01) for o, v in q], board)
            if picture in PICTURES:
                for c, pts in PICTURES[picture]():
                    self.poly([at(px * .2, .54 + py * .2, .018) for px, py in pts], ink if c == "ink" else c)
        self.solids.append((x - .25, x + .25, out + .32, 1.))

    def cat(self, x, y, o, colour="c98a4f", face=1, key="cat"):
        """A cat that watches the street."""
        if self.low:
            return
        dark = mix(colour, "walnut", .45)
        self.blob(x, y + .13, o, .13, .19, .17, colour, (self.key, key), sides=6, rings=2)
        hx = x + .05 * face
        self.blob(hx, y + .37, o + .07, .105, .10, .10, colour, (self.key, key, "head"), sides=6, rings=1)
        for s in (-1, 1):
            self.poly(((hx + s * .09, y + .40, o + .06), (hx + s * .025, y + .44, o + .06), (hx + s * .075, y + .52, o + .05))[::s], colour, normals=[(0., .3, 1.)] * 3)
            self.poly([(hx + s * .04 + q, y + .385 + v, o + .175) for q, v in ((-.014, -.018), (.014, -.018), (.014, .018), (-.014, .018))], "black", normals=[(0., 0., 1.)] * 4)
        tail = [(x - .10 * face, y + .05, o + .08), (x - .24 * face, y + .04, o + .11), (x - .30 * face, y + .16, o + .09)]
        for (x0, y0, o0), (x1, y1, o1) in zip(tail, tail[1:]):
            self.poly(((x0, y0 - .03, o0), (x1, y1 - .03, o1), (x1, y1 + .03, o1), (x0, y0 + .03, o0)), dark, normals=[(0., .5, 1.)] * 4)

    def on_glass(self, x, y, size, picture, z=-.13, ink="brass"):
        """A picture painted in gold on a shop window."""
        if self.low or picture not in PICTURES:
            return
        for c, pts in PICTURES[picture]():
            self.poly([(x + px * size, y + py * size, z) for px, py in pts], ink if c in ("ink", "brass") else c, light=1.05)

    def barber_pole(self, x, y, out=.2):
        """A small striped pole."""
        if self.low:
            return
        for i, c in enumerate(("cream", "red_cloth", "cream", "navy_cloth", "cream", "red_cloth")):
            self.tube(x, out, y + .13 * i, y + .13 * (i + 1), .075, .075, c, 6)
        for v in (y - .06, y + .78):
            self.tube(x, out, v, v + .06, .1, .1, "brass", 6, cap="brass")
            self.sheet(x - .03, x + .03, v, v + .06, .1, "brass")

    def pipe(self, x, y0, y1, colour="bronze", r=.06):
        """A rain pipe with a hopper."""
        if self.low:
            return
        self.block(x - r, x + r, y0, y1 - .3, .02, .02 + 2 * r, colour, over=False, under=False)
        self.moulding(x - .16, x + .16, [(.1, y1 - .42), (.26, y1 - .16), (.26, y1)], colour, crease=5., caps=self.thrift < 2)
        for y in np.arange(y0 + 1.6, y1 - 1., 2.8 + self.thrift):
            self.sheet(x - r - .03, x + r + .03, y, y + .07, .025 + 2 * r, colour, light=.85)


# --- pictures for hanging signs ---------------------------------------------------------
# Each returns [(colour, polygon)] in a square of about -1..1, anticlockwise.

def _disc(x, y, r, n=9, squash=1.):
    return [(x + r * math.cos(math.tau * i / n), y + r * squash * math.sin(math.tau * i / n)) for i in range(n)]


def _hoop(x, y, r0, r1, n=10, a0=0., a1=math.tau):
    out = []
    for i in range(n):
        a, b = a0 + (a1 - a0) * i / n, a0 + (a1 - a0) * (i + 1) / n
        out.append([(x + r0 * math.cos(a), y + r0 * math.sin(a)), (x + r1 * math.cos(a), y + r1 * math.sin(a)),
                    (x + r1 * math.cos(b), y + r1 * math.sin(b)), (x + r0 * math.cos(b), y + r0 * math.sin(b))])
    return out


def _bar(x0, y0, x1, y1, t=.1):
    d = math.hypot(x1 - x0, y1 - y0)
    nx, ny = -(y1 - y0) / d * t / 2., (x1 - x0) / d * t / 2.
    return [(x0 - nx, y0 - ny), (x1 - nx, y1 - ny), (x1 + nx, y1 + ny), (x0 + nx, y0 + ny)]


def _bicycle():
    out = [("ink", p) for x in (-.62, .62) for p in _hoop(x, -.32, .31, .43, 9)]
    for a in ((-.62, -.32, -.2, .3), (-.2, .3, .42, .3), (-.62, -.32, -.02, -.32), (-.02, -.32, -.24, .42), (-.02, -.32, .42, .3), (.62, -.32, .36, .52)):
        out.append(("ink", _bar(*a, .11)))
    out += [("poppy", _bar(-.42, .46, -.08, .46, .13)), ("ink", _bar(.2, .56, .5, .52, .1))]
    return out


def _rabbit():
    ear = [(-.09, 0.), (.09, 0.), (.15, .42), (.06, .74), (-.06, .74), (-.15, .42)]

    def at(pts, x, y, turn):
        c, s = math.cos(turn), math.sin(turn)
        return [(x + px * c - py * s, y + px * s + py * c) for px, py in pts]
    return [("ink", at(ear, -.17, .12, .14)), ("ink", at(ear, .17, .12, -.14)), ("pink", at([(px * .5, py * .8 + .06) for px, py in ear], -.17, .12, .14)),
            ("pink", at([(px * .5, py * .8 + .06) for px, py in ear], .17, .12, -.14)), ("ink", _disc(0., -.2, .5, 11, .84)),
            ("black", _disc(-.19, -.13, .065, 6)), ("black", _disc(.19, -.13, .065, 6)), ("pink", [(-.07, -.26), (0., -.34), (.07, -.26)]),
            ("pink", _disc(-.32, -.32, .085, 6, .7)), ("pink", _disc(.32, -.32, .085, 6, .7))]


def _cup():
    out = [("ink", [(-.42, -.42), (.3, -.42), (.46, .2), (-.58, .2)]), ("ink", [(-.68, -.62), (.56, -.62), (.66, -.5), (-.78, -.5)])]
    out += [("ink", p) for p in _hoop(.46, -.1, .15, .27, 6, -1.7, 1.5)]
    out += [("brass", _bar(-.3 + .24 * i, .34, -.22 + .24 * i, .66, .09)) for i in range(3)]
    return out


def _flower():
    out = [("pink" if i % 2 else "ink", _disc(.42 * math.cos(math.tau * i / 6 + .3), .1 + .42 * math.sin(math.tau * i / 6 + .3), .26, 7)) for i in range(6)]
    return [("leaf2", _bar(0., -.9, 0., -.2, .1)), ("leaf2", [(0., -.7), (.42, -.62), (.5, -.4), (.1, -.5)])] + out + [("yellow", _disc(0., .1, .24, 8))]


def _loaf():
    out = [("honey", [(-.8, -.4), (.8, -.4), (.86, -.05), (.62, .26), (.2, .36), (-.2, .36), (-.62, .26), (-.86, -.05)])]
    return out + [("ink", _bar(-.42 + .38 * i, -.08, -.3 + .38 * i, .24, .1)) for i in range(3)]


def _book():
    return [("ink", [(-.8, -.42), (-.03, -.56), (-.03, .36), (-.8, .5)]), ("ink", [(.03, -.56), (.8, -.42), (.8, .5), (.03, .36)]),
            ("poppy", [(-.8, -.56), (-.03, -.70), (-.03, -.6), (-.8, -.46)]), ("poppy", [(.03, -.70), (.8, -.56), (.8, -.46), (.03, -.6)])]


def _note():
    return [("ink", _disc(-.38, -.42, .24, 8, .8)), ("ink", _disc(.42, -.3, .24, 8, .8)), ("ink", _bar(-.19, -.42, -.19, .5, .1)), ("ink", _bar(.61, -.3, .61, .62, .1)),
            ("ink", [(-.24, .36), (.66, .48), (.66, .68), (-.24, .56)])]


def _scissors():
    return [("ink", p) for x in (-.3, .3) for p in _hoop(x, -.5, .14, .26, 7)] + [("ink", _bar(-.24, -.26, .3, .72, .12)), ("ink", _bar(.24, -.26, -.3, .72, .12))]


PICTURES = dict(bicycle=_bicycle, rabbit=_rabbit, cup=_cup, flower=_flower, loaf=_loaf, book=_book, note=_note, scissors=_scissors)


def blade_outline(shape, w, h):
    """Points (s, y) of a sign board, y from -h/2 to h/2, anticlockwise."""
    if shape in ("oval", "round"):
        return [(w / 2. + w / 2. * math.cos(math.tau * (i + .5) / 10), h / 2. * math.sin(math.tau * (i + .5) / 10)) for i in range(10)]
    if shape == "shield":
        return [(w * .5, -h / 2.), (w * .86, -h * .26), (w, h * .02), (w, h * .5), (0., h * .5), (0., h * .02), (w * .14, -h * .26)]
    if shape == "arch":
        return [(0., -h / 2.), (w, -h / 2.), (w, h * .12), (w * .86, h * .37), (w * .5, h * .5), (w * .14, h * .37), (0., h * .12)]
    c = min(.06, h * .2)
    return [(c, -h / 2.), (w - c, -h / 2.), (w, -h / 2. + c), (w, h / 2. - c), (w - c, h / 2.), (c, h / 2.), (0., h / 2. - c), (0., -h / 2. + c)]
