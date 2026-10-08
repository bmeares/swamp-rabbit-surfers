# b40 CHAR: low-poly geometry helpers for the character kit (bmesh, rest space of the target rig).
# Every vertex carries: corner colour (sRGB authored albedo), UV.x = tint channel / 8, UV.y = baked shade,
# and deform weights by bone name. game/assets/characters/kit.gdshader reads them.
# Rig convention (Codex rigs): Blender Z up, the character faces +Y, +X is the character's right.
import bmesh, math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

CH_NONE, CH_OUTFIT, CH_SKIN, CH_HAIR, CH_ACCENT = 0, 1, 2, 3, 4


def hexcol(h):
    h = h.lstrip("#")
    return (int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0, 1.0)


class Paint:
    """A surface paint: authored sRGB colour, tint channel, shade."""
    def __init__(self, col="#FFFFFF", ch=CH_NONE, shade=1.0):
        self.col = hexcol(col) if isinstance(col, str) else col
        self.ch = ch
        self.shade = shade

    def darker(self, k):
        return Paint(self.col, self.ch, self.shade * k)


SKIN = Paint("#FFFFFF", CH_SKIN)
HAIR = Paint("#FFFFFF", CH_HAIR)


class Part:
    """One output mesh object (a named kit part)."""
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.color.new("Col")
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.dl = self.bm.verts.layers.deform.verify()
        self.groups = []
        self.smooth = True

    def gi(self, bone):
        if bone not in self.groups:
            self.groups.append(bone)
        return self.groups.index(bone)

    def vert(self, p, w):
        v = self.bm.verts.new(p)
        tot = sum(w.values()) or 1.0
        for b, x in w.items():
            if x > 0:
                v[self.dl][self.gi(b)] = x / tot
        return v

    def face(self, vs, paint, smooth=None):
        try:
            f = self.bm.faces.new(vs)
        except ValueError:
            return None
        f.smooth = self.smooth if smooth is None else smooth
        for l in f.loops:
            l[self.col] = paint.col
            l[self.uv].uv = (paint.ch / 8.0 + 0.01, 1.0 - paint.shade)  # glTF flips V: Godot reads UV.y = shade
        return f

    def tris(self):
        return sum(len(f.verts) - 2 for f in self.bm.faces)


def _frame(t, ref=None):
    ref = ref or Vector((1, 0, 0))
    if abs(t.dot(ref)) > 0.9:
        ref = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((0, 1, 0))
    x = (ref - t * ref.dot(t)).normalized()
    y = t.cross(x).normalized()
    return x, y


def tube(part, rings, sides, paints, cap0=False, cap1=False, ref=None, phase=0.5, cap_paint=None, arc=None):
    """rings: list of dict(p=Vector, rx, ry, w={bone: weight}, off=Vector (optional centre offset), fn=callable(angle)->scale)
    paints: one Paint per segment (len(rings)-1). arc=(a0, a1) makes an open strip instead of a closed loop."""
    loops = []
    n = len(rings)
    for i, r in enumerate(rings):
        if i == 0:
            t = (rings[1]["p"] - r["p"]).normalized()
        elif i == n - 1:
            t = (r["p"] - rings[i - 1]["p"]).normalized()
        else:
            t = ((rings[i + 1]["p"] - r["p"]).normalized() + (r["p"] - rings[i - 1]["p"]).normalized()).normalized()
        x, y = _frame(t, r.get("ref", ref))
        c = r["p"] + r.get("off", Vector())
        ring = []
        cnt = sides if arc is None else sides + 1
        for k in range(cnt):
            a = (2 * math.pi * (k + phase) / sides) if arc is None else arc[0] + (arc[1] - arc[0]) * k / sides
            s = r["fn"](a) if "fn" in r else 1.0
            p = c + x * (math.cos(a) * r["rx"] * s) + y * (math.sin(a) * r["ry"] * s)
            ring.append(part.vert(p, r["w"]))
        loops.append((ring, c, t))
    cnt = len(loops[0][0])
    for i in range(n - 1):
        a, b = loops[i][0], loops[i + 1][0]
        segs = cnt if arc is None else cnt - 1
        for k in range(segs):
            k2 = (k + 1) % cnt
            part.face([a[k], a[k2], b[k2], b[k]], paints[i])
    for idx, on in ((0, cap0), (n - 1, cap1)):
        if not on or arc is not None:
            continue
        ring, c, t = loops[idx]
        sgn = -1 if idx == 0 else 1
        dome = on if isinstance(on, float) else 0.0
        cv = part.vert(c + t * sgn * dome, rings[idx]["w"])
        cp = cap_paint or paints[0 if idx == 0 else -1]
        for k in range(cnt):
            k2 = (k + 1) % cnt
            if idx == 0:
                part.face([ring[k2], ring[k], cv], cp)
            else:
                part.face([ring[k], ring[k2], cv], cp)
    return loops


def ellipsoid(part, c, r, useg, vseg, paint_fn, w, shape=None, z0=-1.0, z1=1.0):
    """UV ellipsoid (optionally a band from latitude sin z0..z1). shape(d) -> displaced unit direction-scaled point.
    paint_fn(d) -> Paint for a face with mean unit direction d. Returns (verts, faces)."""
    grid = []
    lat0, lat1 = math.asin(max(-1, min(1, z0))), math.asin(max(-1, min(1, z1)))
    full0, full1 = z0 <= -1.0, z1 >= 1.0
    rows = []
    for j in range(vseg + 1):
        lat = lat0 + (lat1 - lat0) * j / vseg
        rows.append(lat)
    pole_s = pole_n = None
    for j, lat in enumerate(rows):
        if (j == 0 and full0) or (j == vseg and full1):
            d = Vector((0, 0, math.sin(lat)))
            p = shape(d) if shape else d
            v = part.vert(c + Vector((p.x * r[0], p.y * r[1], p.z * r[2])), w(d) if callable(w) else w)
            if j == 0:
                pole_s = v
            else:
                pole_n = v
            grid.append(None)
            continue
        row = []
        for k in range(useg):
            lon = 2 * math.pi * k / useg
            d = Vector((math.cos(lat) * math.sin(lon), math.cos(lat) * math.cos(lon), math.sin(lat)))
            p = shape(d) if shape else d
            row.append(part.vert(c + Vector((p.x * r[0], p.y * r[1], p.z * r[2])), w(d) if callable(w) else w))
        grid.append(row)
    faces = []
    for j in range(vseg):
        a, b = grid[j], grid[j + 1]
        for k in range(useg):
            k2 = (k + 1) % useg
            lat = (rows[j] + rows[j + 1]) / 2
            lon = 2 * math.pi * (k + 0.5) / useg
            d = Vector((math.cos(lat) * math.sin(lon), math.cos(lat) * math.cos(lon), math.sin(lat)))
            pt = paint_fn(d)
            if pt is None:
                continue
            if a is None:
                f = part.face([pole_s, b[k2], b[k]], pt)
            elif b is None:
                f = part.face([a[k], a[k2], pole_n], pt)
            else:
                f = part.face([a[k], a[k2], b[k2], b[k]], pt)
            if f:
                faces.append(f)
    return faces


def box(part, c, size, paint, w, rot=None, taper=None):
    """Axis box (size x,y,z) at c, optional rotation Matrix and taper(top scale x,y)."""
    hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
    vs = []
    for z in (-hz, hz):
        sx, sy = (taper if (taper and z > 0) else (1, 1))
        for (x, y) in ((-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy)):
            p = Vector((x * sx, y * sy, z))
            if rot:
                p = rot @ p
            vs.append(part.vert(c + p, w))
    b, t = vs[:4], vs[4:]
    part.face([b[3], b[2], b[1], b[0]], paint)
    part.face([t[0], t[1], t[2], t[3]], paint)
    for k in range(4):
        k2 = (k + 1) % 4
        part.face([b[k], b[k2], t[k2], t[k]], paint)
    return vs


def disk(part, p, n, up, w_, h_, segs, paint, w, off=0.003, cup=0.0):
    n = n.normalized()
    x = up.cross(n).normalized()
    y = n.cross(x).normalized()
    c = part.vert(p + n * off, w)
    ring = []
    for k in range(segs):
        a = 2 * math.pi * k / segs
        q = p + n * (off - cup) + x * (math.cos(a) * w_ / 2) + y * (math.sin(a) * h_ / 2)
        ring.append(part.vert(q, w))
    for k in range(segs):
        part.face([c, ring[k], ring[(k + 1) % segs]], paint, smooth=False)
    return ring


class Surface:
    """Ray casts onto an already built part (head) to place features."""
    def __init__(self, part):
        part.bm.verts.ensure_lookup_table()
        self.tree = BVHTree.FromBMesh(part.bm)

    def hit_from(self, origin, direction):
        loc, nor, idx, dist = self.tree.ray_cast(origin, direction.normalized())
        return loc, nor

    def at(self, c, d):
        """surface point along unit direction d from centre c (cast inward from outside)."""
        d = d.normalized()
        loc, nor = self.hit_from(c + d * 0.6, -d)
        return loc, nor


def strip(part, pts, nors, width, depth, paint, w, ups=None):
    """A thick slab along pts lying on a surface (brows, mouth). width: height of the slab; depth: out of the surface."""
    rings = []
    for i, p in enumerate(pts):
        n = nors[i].normalized()
        rings.append(dict(p=p + n * depth * 0.5, rx=width / 2, ry=depth / 2, w=w, ref=Vector((0, 0, 1)), n=n))
    return tube(part, rings, 4, [paint] * (len(pts) - 1), cap0=True, cap1=True, ref=Vector((0, 0, 1)), phase=0.5)
