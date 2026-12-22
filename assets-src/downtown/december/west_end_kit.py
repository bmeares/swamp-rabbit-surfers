"""Shared tools for the West End buildings of December 2026.

Adds to ../historic.py: walls with real openings, mitred cornices, turned
pieces (columns, pots, bushes, umbrellas), railings, balconies and roofs.
Same finish codes, same file format, one mesh with one surface.

Plan points are (x, z) in the frame of the City's block. Every outline runs
from left to right as seen from outside, so its outward side is known.
"""
import math
import random
import sys
from functools import lru_cache
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))

from shapely import constrained_delaunay_triangles
from shapely.affinity import translate
from shapely.geometry import Polygon
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

import glb
from historic import (BLACK, BRICK, BRONZE, COPPER, CREAM, FRET, GILT, GLAZE, LAMP, METAL, NEON, OFFICE,
                      PAINT, SHOP, SILL, STONE, WINDOW, Face, shade, typeface)
from v3_hero_facades import Mesh

OUT = ROOT / "build/round-2026-12-21/models"
IRON = "33292d"      # railings and sashes: plum black, never pure black
FRAME = "3b3033"
LEAF = "6d8a4c"
LEAF_DARK = "4b6a45"
CANVAS = "f3e3c1"
WOOD = "a8734a"


def dot(a, b):
    return sum(p * q for p, q in zip(a, b))


def unit(v):
    length = math.sqrt(sum(p * p for p in v))
    return tuple(p / length for p in v)


def mix(a, b, t):
    """Blend two hex colours."""
    return "".join(f"{round(int(a[i:i+2], 16) * (1 - t) + int(b[i:i+2], 16) * t):02x}" for i in (0, 2, 4))


class Rooms:
    """Stable room numbers. A share of them is lit at night (see court_square.gdshader), spread evenly over the fronts."""

    def __init__(self, seed, lit=.38):
        self.rng = random.Random(seed)
        self.lit = lit
        self.turn = self.rng.random()

    def __call__(self, lit=None):
        self.turn = (self.turn + .6180339887) % 1.
        warm = self.turn < (self.lit if lit is None else lit)
        return round(self.rng.uniform(.06, .54) if warm else self.rng.uniform(.83, .985), 4)


class Hole:
    """An opening in a wall. `rise` > 0 gives a segmental arch."""

    def __init__(self, a, b, lo, hi, rise=0., steps=4):
        self.a, self.b, self.lo, self.hi, self.rise, self.steps = a, b, lo, hi, rise, steps
        self.spring = hi - rise

    def head(self):
        """Points of the head from the right spring to the left spring."""
        if not self.rise:
            return [(self.b, self.hi), (self.a, self.hi)]
        half = (self.b - self.a) / 2
        radius = (half * half + self.rise ** 2) / (2 * self.rise)
        x, y = (self.a + self.b) / 2, self.hi - radius
        end = math.asin(half / radius)
        return [(x + radius * math.sin(end - 2 * end * i / self.steps),
                 y + radius * math.cos(end - 2 * end * i / self.steps)) for i in range(self.steps + 1)]

    def outline(self, inset=0.):
        if not inset:
            return [(self.a, self.lo), (self.b, self.lo)] + self.head()
        return Hole(self.a + inset, self.b - inset, self.lo + inset, self.hi - inset, self.rise, self.steps).outline()


class Model(Mesh):
    def __init__(self, low=False):
        super().__init__()
        self.low = low

    @property
    def triangles(self):
        return len(self.idx) // 3

    def add(self, verts, normals, colours, faces, kind=PAINT, room=0., uvs=None):
        start = len(self.pos)
        self.pos.extend(verts)
        self.nrm.extend(normals)
        self.col.extend(colours)
        self.uv.extend(uvs if uvs is not None else [(.5, .5)] * len(verts))
        self.uv2.extend([(kind / 16., room)] * len(verts))
        self.idx.extend(start + i for face in faces for i in face)

    def flat(self, pts, colour, kind=PAINT, room=0., light=1., facing=None, uvs=None):
        """A flat convex polygon. `facing` turns it to the wanted side; `light` is one number or one per corner."""
        pts = list(pts)
        lights = list(light) if isinstance(light, (tuple, list)) else [light] * len(pts)
        uvs = list(uvs) if uvs is not None else None
        a, b, c = pts[0], pts[1], pts[2]
        u, v = [q - p for p, q in zip(a, b)], [q - p for p, q in zip(a, c)]
        n = (u[1]*v[2] - u[2]*v[1], u[2]*v[0] - u[0]*v[2], u[0]*v[1] - u[1]*v[0])
        if dot(n, n) < 1e-14:
            return
        n = unit(n)
        if facing is not None and dot(n, facing) < 0:
            pts.reverse(); lights.reverse()
            if uvs: uvs.reverse()
            n = tuple(-p for p in n)
        self.add(pts, [n] * len(pts), [shade(colour, k) for k in lights],
                 [(0, i, i + 1) for i in range(1, len(pts) - 1)], kind, room, uvs)

    def deck(self, outline, y, colour, light=1., up=True, holes=(), kind=PAINT):
        """A level floor, roof or ceiling from plan points."""
        area = outline if isinstance(outline, Polygon) else Polygon(outline)
        if holes:
            area = area.difference(unary_union([Polygon(h) for h in holes]))
        for part in getattr(area, "geoms", [area]):
            tris = [orient(t, sign=-1. if up else 1.).exterior.coords[:3] for t in constrained_delaunay_triangles(part).geoms]
            index = {}
            for t in tris:
                for p in t:
                    index.setdefault(p, len(index))
            self.add([(x, y, z) for x, z in index], [(0, 1 if up else -1, 0)] * len(index),
                     [shade(colour, light)] * len(index), [[index[p] for p in t] for t in tris], kind)

    def sweep(self, path, profile, colour, closed=False, kind=PAINT, lights=None, caps=False):
        """Carry a profile [(out, y), ...] along a plan path with mitred corners.

        The profile runs from the lower edge at the wall over the outside to
        the top. `lights` shades each of its strips."""
        path = [p for i, p in enumerate(path) if i == 0 or math.dist(p, path[i-1]) > 1e-6]
        count = len(path)
        span = count if closed else count - 1
        sides = []
        for i in range(span):
            (ax, az), (bx, bz) = path[i], path[(i + 1) % count]
            length = math.hypot(bx - ax, bz - az)
            sides.append((-(bz - az) / length, (bx - ax) / length))
        corners = []
        for i in range(count):
            before = sides[i-1] if closed or i else sides[0]
            after = sides[i % span] if closed or i < span else sides[-1]
            k = 1 + before[0]*after[0] + before[1]*after[1]
            k = max(k, .35)
            corners.append(((before[0] + after[0]) / k, (before[1] + after[1]) / k))

        def at(i, j):
            i %= count
            out, y = profile[j]
            return path[i][0] + corners[i][0] * out, y, path[i][1] + corners[i][1] * out
        for i in range(span):
            nx, nz = sides[i]
            for j in range(len(profile) - 1):
                (o0, y0), (o1, y1) = profile[j], profile[j + 1]
                length = math.hypot(o1 - o0, y1 - y0)
                if length < 1e-6:
                    continue
                out, up = (y1 - y0) / length, (o0 - o1) / length
                normal = (nx * out, up, nz * out)
                tone = lights[j] if lights else (1.05 if up > .5 else .68 if up < -.5 else 1.)
                self.flat((at(i, j), at(i+1, j), at(i+1, j+1), at(i, j+1)), colour, kind, light=tone, facing=normal)
        if caps and not closed:
            for i, sign in ((0, -1), (count - 1, 1)):
                side = sides[0] if i == 0 else sides[-1]
                along = (side[1] * sign, 0., -side[0] * sign)
                self.flat([at(i, j) for j in range(len(profile))], colour, kind, light=.9, facing=along)

    def lathe(self, x, z, profile, colour, sides=8, smooth=True, kind=PAINT, room=0., squash=(1., 1.), turn=0., phase=0.):
        """Turn a profile [(radius, y, light), ...] from bottom to top around a standing axis."""
        rows = []
        for j, (r, y, light) in enumerate(profile):
            before = profile[max(j - 1, 0)]
            after = profile[min(j + 1, len(profile) - 1)]
            out, up = after[1] - before[1], before[0] - after[0]
            length = math.hypot(out, up) or 1.
            rows.append((r, y, light, out / length, up / length))
        ct, st = math.cos(turn), math.sin(turn)

        def ring(row, steps):
            r, y, light, out, up = row
            pts, normals = [], []
            for i in range(steps):
                a = -math.tau * (i + phase) / sides
                px, pz = math.cos(a) * r * squash[0], math.sin(a) * r * squash[1]
                nx, nz = math.cos(a) / squash[0], math.sin(a) / squash[1]
                k = math.hypot(nx, nz)
                nx, nz = nx / k * out, nz / k * out
                pts.append((x + px*ct - pz*st, y, z + px*st + pz*ct))
                normals.append(unit((nx*ct - nz*st, up, nx*st + nz*ct)))
            return pts, normals, [shade(colour, light)] * steps
        if not smooth:
            for lower, upper in zip(rows, rows[1:]):
                a, b = ring(lower, sides)[0], ring(upper, sides)[0]
                middle = (lower[2] + upper[2]) / 2
                for i in range(sides):
                    j = (i + 1) % sides
                    pts = [a[i], a[j], b[j], b[i]] if lower[0] > 1e-6 and upper[0] > 1e-6 else (
                        [a[i], a[j], b[i]] if lower[0] > 1e-6 else [a[i], b[j], b[i]])
                    a_mid = -math.tau * (i + .5 + phase) / sides
                    fx, fz = math.cos(a_mid) * (upper[1] - lower[1]), math.sin(a_mid) * (upper[1] - lower[1])
                    facing = (fx*ct - fz*st, lower[0] - upper[0], fx*st + fz*ct)
                    self.flat(pts, colour, kind, room, middle, facing)
            return
        verts, normals, colours, faces = [], [], [], []
        starts = []
        for row in rows:
            starts.append(len(verts))
            pts, nrm, col = ring(row, sides if row[0] > 1e-6 else 1)
            if row[0] <= 1e-6:
                nrm = [(0, 1 if row is rows[-1] else -1, 0)]
            verts += pts; normals += nrm; colours += col
        for j in range(len(rows) - 1):
            a, b = starts[j], starts[j + 1]
            for i in range(sides):
                k = (i + 1) % sides
                if rows[j][0] <= 1e-6:
                    faces.append((a, b + k, b + i))
                elif rows[j+1][0] <= 1e-6:
                    faces.append((a + i, a + k, b))
                else:
                    faces += [(a + i, a + k, b + k), (a + i, b + k, b + i)]
        self.add(verts, normals, colours, faces, kind, room)

    def tube(self, p, q, radius, colour, sides=5, kind=PAINT, light=1.):
        """A round bar between two points, softly shaded."""
        r0, r1 = radius if isinstance(radius, tuple) else (radius, radius)
        axis = unit([b - a for a, b in zip(p, q)])
        side = (0, 0, 1) if abs(axis[2]) < .9 else (0, 1, 0)
        u = unit((axis[1]*side[2] - axis[2]*side[1], axis[2]*side[0] - axis[0]*side[2], axis[0]*side[1] - axis[1]*side[0]))
        v = (axis[1]*u[2] - axis[2]*u[1], axis[2]*u[0] - axis[0]*u[2], axis[0]*u[1] - axis[1]*u[0])
        verts, normals = [], []
        for end, r in ((p, r0), (q, r1)):
            for i in range(sides):
                a = math.tau * i / sides
                n = tuple(math.cos(a) * s + math.sin(a) * t for s, t in zip(u, v))
                verts.append(tuple(e + r * k for e, k in zip(end, n)))
                normals.append(n)
        faces = []
        for i in range(sides):
            j = (i + 1) % sides
            faces += [(i, j, sides + j), (i, sides + j, sides + i)]
        self.add(verts, normals, [shade(colour, light)] * len(verts), faces, kind)

    def bush(self, x, y, z, radius, height, colour=LEAF, sides=6, squash=(1., 1.), turn=0., phase=0., rough=.09):
        """A round clipped plant, dark below and light on top. Never quite regular."""
        start, first = len(self.pos), len(self.idx)
        self.lathe(x, z, [(radius * .7, y, .56), (radius, y + height * .38, .88), (radius * .7, y + height * .8, 1.12),
                          (0., y + height, 1.22)], colour, sides, squash=squash, turn=turn, phase=phase)
        rng = random.Random(round((x * 31.7 + z * 17.3 + y * 7.1) * 100))
        for i in range(start, len(self.pos)):
            px, py, pz = self.pos[i]
            k = 1 + rng.uniform(-rough, rough)
            self.pos[i] = (x + (px - x) * k, py + (rng.uniform(-rough, rough) * height * .5 if py > y + .01 else 0.), z + (pz - z) * k)
        self.leaves = first + sides * 6, len(self.idx), x, y + height * .4, z       # the upper two thirds carry flowers

    def flowers(self, colours, rng, count=5, size=.075):
        """Bright dabs on the skin of the bush made last."""
        first, last, x, y, z = self.leaves
        faces = [self.idx[i:i+3] for i in range(first, last, 3)]
        for _ in range(count):
            a, b, c = (self.pos[k] for k in rng.choice(faces))
            s, t = sorted((rng.uniform(.12, .88), rng.uniform(.12, .88)))
            centre = [p*s + q*(t-s) + r*(1-t) for p, q, r in zip(a, b, c)]
            u, v = [q - p for p, q in zip(a, b)], [q - p for p, q in zip(a, c)]
            out = unit((u[1]*v[2] - u[2]*v[1], u[2]*v[0] - u[0]*v[2], u[0]*v[1] - u[1]*v[0]))
            if dot(out, (centre[0] - x, centre[1] - y, centre[2] - z)) < 0:
                out = tuple(-k for k in out)
            centre = [k + n * .02 for k, n in zip(centre, out)]
            u = unit((-out[2], 0, out[0]) if abs(out[1]) < .999 else (1, 0, 0))
            v = (out[1]*u[2] - out[2]*u[1], out[2]*u[0] - out[0]*u[2], out[0]*u[1] - out[1]*u[0])
            turn, colour = rng.uniform(0, 1.5), rng.choice(colours)
            pts = [tuple(k + size * (math.cos(turn + w) * p + math.sin(turn + w) * q) for k, p, q in zip(centre, u, v))
                   for w in (0, math.tau/4, math.tau/2, math.tau*3/4)]
            self.flat(pts, colour, light=1.08, facing=out)

    def pot(self, x, y, z, radius, height, colour="b5714c", plant=None, plant_size=None, sides=7, phase=0.):
        """A tapered pot with a rim, and a plant when wanted."""
        self.lathe(x, z, [(radius * .7, y, .7), (radius, y + height * .78, .98), (radius * 1.14, y + height, 1.06),
                          (radius * .6, y + height * .97, .5)], colour, sides, smooth=False, phase=phase)
        if plant:
            r, h = plant_size or (radius * 1.5, height * 1.5)
            self.bush(x, y + height * .9, z, r, h, plant, 6, phase=phase + .3)

    def write(self, name, suffix=""):
        folder = OUT / name
        folder.mkdir(parents=True, exist_ok=True)
        path = folder / f"{name}{suffix}.glb"
        size = glb.write(path, [self.glb_mesh(name)], material_name="downtown_block")
        print(f"{path.relative_to(ROOT)}: {self.triangles} triangles, {len(self.pos)} corners, {size} bytes")
        return path


class Wall(Face):
    """A wall from its left to its right corner as seen from the street."""

    def __init__(self, model, left, right):
        super().__init__(model, right, left, (0., 0., 0.))
        self.low = model.low
        self.out = (-self.dz, 0., self.dx)

    def turn(self, n):
        """A direction (along, up, out) of this wall in model space."""
        return n[0]*self.dx - n[2]*self.dz, n[1], n[0]*self.dz + n[2]*self.dx

    def plan(self, x, z=0.):
        px, _, pz = self.point(x, 0., z)
        return px, pz

    def shape(self, pts, colour, kind=PAINT, room=0., light=1., facing=(0, 0, 1), uvs=None):
        self.mesh.flat([self.point(*p) for p in pts], colour, kind, room, light, self.turn(facing), uvs)

    def rect(self, a, b, y, h, z, colour, kind=PAINT, light=1., room=0., uvs=None):
        """An upright rectangle. `light` may be (bottom, top)."""
        if b - a < 1e-5 or h - y < 1e-5:
            return
        if isinstance(light, tuple) and len(light) == 2:
            light = (light[0], light[0], light[1], light[1])
        self.shape(((a, y, z), (b, y, z), (b, h, z), (a, h, z)), colour, kind, room, light, uvs=uvs)

    def level(self, a, b, y, back, front, colour, up=True, light=None, kind=PAINT):
        """A level rectangle: a sill, a soffit, a slab top."""
        self.shape(((a, y, back), (b, y, back), (b, y, front), (a, y, front)), colour, kind,
                   light=light if light is not None else (1.05 if up else .66), facing=(0, 1 if up else -1, 0))

    def cheek(self, x, y, h, back, front, colour, side, light=.86, kind=PAINT):
        """An upright rectangle across the wall. `side` is +1 when it looks to the right."""
        self.shape(((x, y, back), (x, y, front), (x, h, front), (x, h, back)), colour, kind, light=light, facing=(side, 0, 0))

    def slab(self, a, b, y, h, back, front, colour, kind=PAINT, faces="ftblr", light=1.):
        """A box. faces: f front, k back, t top, b bottom, l left, r right."""
        if "f" in faces: self.rect(a, b, y, h, front, colour, kind, light)
        if "k" in faces:
            self.shape(((a, y, back), (b, y, back), (b, h, back), (a, h, back)), colour, kind, light=light * .9, facing=(0, 0, -1))
        if "t" in faces: self.level(a, b, h, back, front, colour, True, light * 1.06)
        if "b" in faces: self.level(a, b, y, back, front, colour, False, light * .66)
        if "l" in faces: self.cheek(a, y, h, back, front, colour, -1, light * .88, kind)
        if "r" in faces: self.cheek(b, y, h, back, front, colour, 1, light * .88, kind)

    def pierced(self, a, b, y, h, holes, z, colour, kind=BRICK, light=1.):
        """A wall sheet with openings cut out."""
        area = Polygon([(a, y), (b, y), (b, h), (a, h)])
        if holes:
            area = area.difference(unary_union([Polygon(o.outline()) for o in holes]))
        normal = self.turn((0, 0, 1))
        for part in getattr(area, "geoms", [area]):
            tris = [orient(t, sign=1.).exterior.coords[:3] for t in constrained_delaunay_triangles(part).geoms]
            index = {}
            for t in tris:
                for p in t:
                    index.setdefault(p, len(index))
            tone = [light(*p) if callable(light) else light for p in index]
            self.mesh.add([self.point(p[0], p[1], z) for p in index], [normal] * len(index),
                          [shade(colour, k) for k in tone], [[index[p] for p in t] for t in tris], kind)

    def reveal(self, hole, front, back, colour, kind=PAINT, sill=True, sill_colour=None):
        """The inner sides of an opening."""
        self.cheek(hole.a, hole.lo, hole.spring, back, front, colour, 1, .8, kind)
        self.cheek(hole.b, hole.lo, hole.spring, back, front, colour, -1, .8, kind)
        if sill:
            self.level(hole.a, hole.b, hole.lo, back, front, sill_colour or colour, True, 1.02)
        head = hole.head()
        for (ax, ay), (bx, by) in zip(head, head[1:]):
            self.shape(((ax, ay, front), (bx, by, front), (bx, by, back), (ax, ay, back)), colour, kind, light=.62,
                       facing=(ay - by, -(ax - bx), 0))

    def sheet(self, hole, z, colour, kind=PAINT, room=0., light=1., inset=0., crop=(.07, .93, .05, .95)):
        """Fill an opening, with the finish stretched over it."""
        pts = hole.outline(inset)
        lo, hi = min(p[1] for p in pts), max(p[1] for p in pts)
        a, b = min(p[0] for p in pts), max(p[0] for p in pts)
        uvs = [(crop[0] + (crop[1]-crop[0]) * (x-a) / (b-a), crop[3] - (crop[3]-crop[2]) * (y-lo) / (hi-lo)) for x, y in pts]
        self.shape([(x, y, z) for x, y in pts], colour, kind, room, light, uvs=uvs)

    def glass(self, a, b, y, h, z, seed, crop=(.07, .93, .05, .95), kind=WINDOW, colour=GLAZE):
        u0, u1, v0, v1 = crop
        self.rect(a, b, y, h, z, colour, kind, room=seed, uvs=((u0, v1), (u1, v1), (u1, v0), (u0, v0)))

    def sashes(self, hole, z, seed, lights=1, bars=True, frame=.07, colour=FRAME, split=.47):
        """Dark sash windows side by side: a clear lower sash, a barred upper one."""
        self.sheet(hole, z, colour)
        a, b = hole.a, hole.b
        step = (b - a) / lights
        middle = hole.lo + (hole.hi - hole.lo) * (1 - split)
        for i in range(lights):
            left, right = a + i*step + (frame if i == 0 else frame * .6), a + (i+1)*step - (frame if i == lights - 1 else frame * .6)
            # Curtains hang on the outer sides of a group only.
            u = (.07, .47) if i == 0 and lights > 1 else (.53, .93) if i == lights - 1 else (.3, .48)
            self.glass(left, right, hole.lo + frame, middle - frame * .45, z + .03, seed, (*u, .52, .95))
            if hole.rise:
                top = Hole(left, right, middle + frame * .45, hole.hi - frame, hole.rise * .86, hole.steps)
                self.sheet(top, z + .012, GLAZE, WINDOW, seed, crop=(*u, .05, .45))
            else:
                self.glass(left, right, middle + frame * .45, hole.hi - frame, z + .012, seed, (*u, .05, .45))
            if bars:
                x = (left + right) / 2
                self.rect(x - .017, x + .017, middle, hole.hi - frame, z + .03, colour)
                y = (middle + (hole.spring if hole.rise else hole.hi)) / 2
                self.rect(left, right, y - .017, y + .017, z + .03, colour)

    def french(self, hole, z, seed, lights=2, frame=.09, colour=FRAME, rail=True):
        """Tall glazed doors in dark frames."""
        self.sheet(hole, z, colour)
        step = (hole.b - hole.a) / lights
        for i in range(lights):
            left, right = hole.a + i*step + (frame if i == 0 else frame * .5), hole.a + (i+1)*step - (frame if i == lights - 1 else frame * .5)
            u = (.07, .47) if i == 0 else (.53, .93) if i == lights - 1 else (.3, .48)
            self.glass(left, right, hole.lo + frame * 1.7, hole.hi - frame, z + .02, seed, (*u, .06, .46))
        if rail:
            y = hole.lo + (hole.hi - hole.lo) * .72
            self.rect(hole.a + frame, hole.b - frame, y - .025, y + .025, z + .035, colour)

    def surround(self, hole, width, back, front, colour, foot=False, keystone=False):
        """A stone frame around an opening."""
        a, b, lo, hi = hole.a, hole.b, hole.lo, hole.hi
        self.slab(a - width, a, lo, hi, back, front, colour, faces="flr")
        self.slab(b, b + width, lo, hi, back, front, colour, faces="flr")
        self.slab(a - width - .05, b + width + .05, hi, hi + width * 1.05, back, front + .05, colour)
        if foot:
            self.slab(a - width - .05, b + width + .05, lo - .16, lo, back, front + .07, colour)

    def fence(self, points, y, height, spacing=.21, colour=IRON, bar=.036, posts=True, low_rail=.09):
        """An iron railing along plan points (x, z) of this wall."""
        rail = .05
        for i, (p, q) in enumerate(zip(points, points[1:])):
            length = math.dist(p, q)
            ux, uz = (q[0]-p[0])/length, (q[1]-p[1])/length
            face = (-uz, 0, ux)
            if face[2] < 0 or (face[2] == 0 and face[0] < 0):
                face = tuple(-v for v in face)
            def upright(s0, s1, y0, y1, tone=1.):
                a, b = (p[0]+ux*s0, p[1]+uz*s0), (p[0]+ux*s1, p[1]+uz*s1)
                self.shape(((a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1])), colour, METAL, light=tone, facing=face)
            if self.low:
                upright(0, length, y + height - .09, y + height)
                upright(0, length, y + low_rail, y + height - .09, .9)
                continue
            upright(0, length, y + height - .055, y + height, 1.12)
            w = rail / 2
            self.shape(((p[0]-uz*w, y+height, p[1]+ux*w), (q[0]-uz*w, y+height, q[1]+ux*w), (q[0]+uz*w, y+height, q[1]-ux*w), (p[0]+uz*w, y+height, p[1]-ux*w)),
                       colour, METAL, light=1.3, facing=(0, 1, 0))
            upright(0, length, y + height - .2, y + height - .165)
            upright(0, length, y + low_rail, y + low_rail + .04)
            count = max(1, round(length / spacing))
            for k in range(1, count):
                s = length * k / count
                upright(s - bar/2, s + bar/2, y + low_rail, y + height - .055)
            if posts:
                for s in ((0., length) if i == 0 else (length,)):
                    x, z = p[0] + ux*s, p[1] + uz*s
                    self.slab(x - .032, x + .032, y, y + height + .03, z - .032, z + .032, colour, METAL, "fklr")

    def balcony(self, a, b, y, depth, colour, thick=.28, height=1.02, spacing=.21, start=0., side_rails=True, lip=True):
        """A pale slab with an iron railing."""
        if self.low:
            self.slab(a, b, y - thick, y, start, start + depth, colour)
        else:
            step = thick * .42 if lip else 0.
            self.slab(a, b, y - thick + step, y, start, start + depth, colour)
            if lip:
                self.slab(a + .09, b - .09, y - thick, y - thick + step, start, start + depth - .09, colour, light=.93, faces="fblr")
        inner = start + depth - .07
        path = [(a + .06, inner), (b - .06, inner)]
        if side_rails:
            path = [(a + .06, start)] + path + [(b - .06, start)]
        self.fence(path, y, height, spacing)

    def awning(self, a, b, y, drop, reach, colours, stripes=8, start=.05, kind=PAINT):
        """A canvas awning with a soft bow and a scalloped edge."""
        steps = 1 if self.low else 3
        def curve(t):
            return start + reach * math.sin(t * math.pi / 2) ** 1.15, y - drop * (1 - math.cos(t * math.pi / 2)) ** .9
        rows = [curve(i / steps) for i in range(steps + 1)]
        if self.low:
            stripes = 1
        for s in range(stripes):
            left, right = a + (b-a) * s / stripes, a + (b-a) * (s+1) / stripes
            colour = colours[s % len(colours)]
            for i in range(steps):
                (z0, y0), (z1, y1) = rows[i], rows[i+1]
                self.shape(((left, y0, z0), (right, y0, z0), (right, y1, z1), (left, y1, z1)), colour, kind,
                           light=1.1 - .07 * i, facing=(0, 1, .4))
            z, low = rows[-1]
            if self.low:
                self.rect(left, right, low - .2, low, z, colour)
                continue
            centre = (left + right) / 2
            self.shape(((left, low, z), (left, low - .13, z + .015), (centre - (right-left)*.24, low - .235, z + .02),
                        (centre + (right-left)*.24, low - .235, z + .02), (right, low - .13, z + .015), (right, low, z)), colour, kind, light=.98)
        for x, side in ((a, -1), (b, 1)):
            pts = [(x, yy, zz) for zz, yy in rows] + [(x, rows[-1][1], start)]
            self.shape(pts, colours[0], kind, light=.8, facing=(side, 0, 0))

    def tin_awning(self, a, b, y, drop, reach, colour="4a4150", start=.03):
        """A small metal roof with standing seams over a door."""
        z1, y1 = start + reach, y - drop
        self.shape(((a, y, start), (b, y, start), (b, y1, z1), (a, y1, z1)), colour, METAL, light=(1.2, 1.2, 1.05, 1.05), facing=(0, 1, .4))
        if self.low:
            return
        self.slab(a, b, y1 - .11, y1, z1 - .05, z1 + .015, colour, METAL, "fb", 1.12)
        for x, side in ((a, -1), (b, 1)):
            self.shape(((x, y, start), (x, y1 - .1, z1), (x, y1 - .1, start)), colour, METAL, light=.8, facing=(side, 0, 0))
        count = max(2, round((b - a) / .42))
        for i in range(count + 1):
            x = a + .025 + (b - a - .05) * i / count
            self.shape(((x - .022, y + .035, start), (x + .022, y + .035, start), (x + .022, y1 + .035, z1), (x - .022, y1 + .035, z1)), colour, METAL,
                       light=1.5, facing=(0, 1, .4))

    def sconce(self, x, y, z=0., scale=1., colour=IRON, bracket=True):
        """A small wall lantern: dark frame, warm panes, a little roof."""
        if self.low:
            return
        w, h = .1 * scale, .31 * scale
        back, front = z + .05 * scale, z + .05 * scale + w * 2
        if bracket:
            self.slab(x - w*.35, x + w*.35, y + h*.3, y + h*.6, z, back, colour, METAL, "tblr")
        else:
            back = z
        self.slab(x - w, x + w, y, y + h, back, front, colour, METAL, "fblr")
        rim = .022 * scale
        self.rect(x - w + rim, x + w - rim, y + rim * 1.5, y + h - rim, front + .004, "ffdf9a", LAMP)
        for side in (-1, 1):
            self.cheek(x + side * (w + .004), y + rim * 1.5, y + h - rim, back + rim, front - rim, "ffdf9a", side, 1., LAMP)
        eave, middle, top = w * 1.4, (back + front) / 2, (x, y + h * 1.42, (back + front) / 2)
        ring = [(x - eave, y + h, middle + eave), (x + eave, y + h, middle + eave), (x + eave, y + h, middle - eave), (x - eave, y + h, middle - eave)]
        for i, facing in ((0, (0, 1, 1)), (1, (1, 1, 0)), (3, (-1, 1, 0))):
            self.shape((ring[i], ring[(i + 1) % 4], top), colour, METAL, light=1.25, facing=facing)

    def lettering(self, words, x, y, z, width, height, colour, kind=PAINT, weight=740, loose=14):
        """Letters of the game's own typeface with their curves cut into a few straight strokes.

        `loose` is how far an outline may stray, in thousandths of the letter size."""
        for tri in simple_letters(words, weight, loose):
            self.shape([(x + u*width, y + v*height, z) for u, v in tri], colour, kind)

    def window_box(self, a, b, y, z, rng, blossoms, colour="7b5443", leaves=LEAF, depth=.26, box=True, height=.44):
        """A long flower box with one low uneven mound of leaves. Without the box: plants behind a parapet."""
        if box:
            self.slab(a, b, y - .22, y, z, z + depth, colour, faces="fb")
        half = (b - a) / 2
        px, pz = self.plan(a + half, z + depth * .5)
        self.mesh.bush(px, y - .1, pz, half * 1.04, height, leaves, 6, squash=(1., depth * .72 / half), turn=math.atan2(self.dz, self.dx), phase=.5, rough=.13)
        self.mesh.flowers(blossoms, rng, 4, .085)

    def odd_bricks(self, world, rng, a, b, y, h, holes, colours, count, z=.006):
        """Single bricks and short runs from another kiln, laid exactly on the joints that the shader draws.

        `world` is the place of the model in the game: the brick pattern lives in world space."""
        if self.low:
            return
        wide, tall = .28, .102
        base = (world[0] + self.x) * self.dx + (world[2] + self.z) * self.dz
        placed = 0
        for _ in range(count * 6):
            if placed >= count:
                break
            row = math.floor((world[1] + rng.uniform(y + .1, h - .25)) / tall)
            y0 = row * tall - world[1]
            shift = .5 * (row % 2)
            run = rng.choice((1, 1, 1, 2, 2, 3))
            column = math.floor((base + rng.uniform(a + .05, b - .3 * run)) / wide + shift)
            x0 = (column - shift) * wide - base
            x1 = x0 + run * wide
            if x0 < a + .02 or x1 > b - .02 or y0 < y + .02 or y0 + tall > h - .02:
                continue
            if any(x1 > o.a - .06 and x0 < o.b + .06 and y0 + tall > o.lo - .14 and y0 < o.hi + .3 for o in holes):
                continue
            self.rect(x0, x1, y0, y0 + tall, z, rng.choice(colours), BRICK)
            placed += 1


def offset(path, distance, closed=True):
    """Move an outline out (or in, when negative) with straight corners."""
    count = len(path)
    out = []
    for i in range(count):
        a, b, c = path[i-1], path[i], path[(i+1) % count]
        n = []
        for p, q in ((a, b), (b, c)):
            length = math.dist(p, q)
            n.append((-(q[1]-p[1])/length, (q[0]-p[0])/length))
        k = max(1 + n[0][0]*n[1][0] + n[0][1]*n[1][1], .35)
        out.append((b[0] + (n[0][0]+n[1][0]) / k * distance, b[1] + (n[0][1]+n[1][1]) / k * distance))
    return out


@lru_cache(maxsize=16)
def simple_letters(words, weight, loose):
    """Triangles of a word: -.5 to .5 across, 0 at the feet and 1 at the head of a capital, like historic.letters."""
    from fontTools.pens.recordingPen import DecomposingRecordingPen
    font = typeface(weight)
    glyphs, names = font.getGlyphSet(), font.getBestCmap()
    x, shapes = 0., []
    for ch in words:
        pen = DecomposingRecordingPen(glyphs)
        glyphs[names[ord(ch)]].draw(pen)
        solid, counters, path = [], [], []
        for what, points in pen.value:
            if what == "moveTo":
                path = [points[0]]
            elif what == "lineTo":
                path.append(points[0])
            elif what == "qCurveTo":
                # TrueType: several control points with implied corners between them.
                controls, end = list(points[:-1]), points[-1]
                while controls:
                    mid = controls.pop(0)
                    stop = end if not controls else tuple((p + q) / 2 for p, q in zip(mid, controls[0]))
                    a = path[-1]
                    path += [tuple((1-t)**2*a[i] + 2*t*(1-t)*mid[i] + t*t*stop[i] for i in (0, 1)) for t in (.5, 1.)]
            elif what in ("closePath", "endPath") and len(path) > 2:
                ring = Polygon(path)
                (counters if ring.exterior.is_ccw else solid).append(ring.buffer(0))      # TrueType: filled outlines run clockwise
        area = unary_union(solid).difference(unary_union(counters)) if solid else Polygon()
        if not area.is_empty:
            shapes.append(translate(area.simplify(loose), x))
        x += glyphs[names[ord(ch)]].width + 58
    left, right, tall = shapes[0].bounds[0], shapes[-1].bounds[2], font["OS/2"].sCapHeight
    out = []
    for shape in shapes:
        for part in getattr(shape, "geoms", [shape]):
            for t in constrained_delaunay_triangles(part).geoms:
                out.append(tuple(((px - left) / (right - left) - .5, py / tall) for px, py in orient(t).exterior.coords[:3]))
    return tuple(out)
