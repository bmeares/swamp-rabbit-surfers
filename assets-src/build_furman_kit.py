"""Shared stylised-landmark kit used by build_furman_bell_tower.py and build_paris_ruin.py.

Geometry is authored per named part in bmesh; every face carries an atlas region.
Region UVs are world-scaled box projections packed into that region's atlas cell,
so painted patterns (brick courses, stucco scoring, seams) keep a real-world size.
`strip` regions map V to absolute height, which lets a tall tower read one
continuous painted and uplit gradient. Textures are painted with numpy: flat
colour blocks, soft low-frequency variation, crisp pattern lines, and a height map
that becomes the tangent-space normal map. Export goes through pipeline.P.export
(front_reference witness, external PNGs, one material, manifest entry).
"""
from pathlib import Path
import sys, math, json, hashlib, tempfile
import bpy, bmesh
from mathutils import Vector, Matrix, noise
import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import pipeline as P

# Keep exporter evidence out of the mailbox (not ours); reports go to the manifest.
P.EVIDENCE = Path(tempfile.mkdtemp(prefix='srs-opus-evidence-'))
ATLAS = 2048


# ----------------------------------------------------------------------------- atlas
class Atlas:
    """Named rectangles in a square atlas plus how faces are projected into them."""

    def __init__(self, size=ATLAS):
        self.size = size
        self.regions = {}

    def add(self, name, rect, scale=2.0, mode='box', inset=12):
        # rect: (x, y, w, h) in pixels, y from the TOP of the image.
        self.regions[name] = dict(rect=rect, scale=scale, mode=mode, inset=inset, id=len(self.regions))
        return self

    def grid(self, names_scales, x0, y0, cols, cell=256):
        for i, item in enumerate(names_scales):
            name, scale = item[0], item[1]
            mode = item[2] if len(item) > 2 else 'box'
            c, r = i % cols, i // cols
            self.add(name, (x0 + c * cell, y0 + r * cell, cell, cell), scale, mode)
        return self

    def by_id(self, i):
        for k, v in self.regions.items():
            if v['id'] == i:
                return k, v
        raise KeyError(i)

    def uv(self, name, u, v):
        """Local (u,v) in [0,1] (v up) -> atlas UV (Blender convention, v up)."""
        r = self.regions[name]
        x, y, w, h = r['rect']
        s = r['inset']
        px = x + s + u * (w - 2 * s)
        py = y + s + (1 - v) * (h - 2 * s)
        return (px / self.size, 1 - py / self.size)

    def layout(self):
        return {k: {'rect_px': list(v['rect']), 'metres_per_cell': v['scale'], 'mode': v['mode']}
                for k, v in self.regions.items()}


# ----------------------------------------------------------------------------- geometry
def newell(pts):
    n = Vector((0, 0, 0))
    for i, a in enumerate(pts):
        b = pts[(i + 1) % len(pts)]
        n.x += (a.y - b.y) * (a.z + b.z)
        n.y += (a.z - b.z) * (a.x + b.x)
        n.z += (a.x - b.x) * (a.y + b.y)
    return n.normalized() if n.length > 1e-12 else Vector((0, 0, 1))


class Part:
    """One exported node (mesh object)."""

    def __init__(self, kit, name, sharp_deg=32, strip_height=None):
        self.kit = kit
        self.name = name
        self.bm = bmesh.new()
        self.reg = self.bm.faces.layers.int.new('region')
        self.fixed = self.bm.faces.layers.int.new('fixed_uv')
        self.uvl = self.bm.loops.layers.uv.new('UVMap')
        self.sharp_deg = sharp_deg
        self.strip_height = strip_height

    # --- low-level face
    def face(self, pts, region, want=None, uvs=None, top=None):
        pts = [Vector(p) for p in pts]
        if want is not None:
            if newell(pts).dot(Vector(want)) < 0:
                pts.reverse()
                if uvs:
                    uvs = list(reversed(uvs))
        if top and newell(pts).z > .6:
            region = top
        verts = [self.bm.verts.new(p) for p in pts]
        try:
            f = self.bm.faces.new(verts)
        except ValueError:
            return None
        f[self.reg] = self.kit.atlas.regions[region]['id']
        if uvs:
            f[self.fixed] = 1
            for loop, (u, v) in zip(f.loops, uvs):
                loop[self.uvl].uv = self.kit.atlas.uv(region, u, v)
        return f

    def merge(self, tmp, region, matrix=Matrix.Identity(4), top=None, bottom=True):
        """Copy a temporary bmesh (unit primitive) into this part with a transform."""
        tmp.normal_update()
        nm = matrix.to_3x3().inverted_safe().transposed()
        for f in tmp.faces:
            n = (nm @ f.normal).normalized()
            if not bottom and n.z < -.9:
                continue
            pts = [matrix @ v.co for v in f.verts]
            self.face(pts, region, want=n, top=top)

    # --- primitives
    def box(self, c, s, region, bevel=0.0, rot=0.0, top=None, bottom=True, tilt=None, jitter=0.0, seed=0):
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        for v in tmp.verts:
            v.co = Vector((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2]))
        if bevel > 0:
            bmesh.ops.bevel(tmp, geom=list(tmp.edges) + list(tmp.verts), offset=min(bevel, min(s) * .45),
                            segments=1, affect='EDGES', profile=.5, clamp_overlap=True)
        if jitter:
            for v in tmp.verts:
                d = noise.noise_vector(v.co * 3.1 + Vector((seed * 7.3, seed * 1.7, seed * 3.9)))
                v.co += d * jitter
        m = Matrix.Translation(Vector(c)) @ Matrix.Rotation(rot, 4, 'Z')
        if tilt is not None:
            m = m @ tilt
        self.merge(tmp, region, m, top=top, bottom=bottom)
        tmp.free()

    def obox(self, a, b, w, h, region, up=(0, 0, 1), bevel=0.0, top=None):
        """Box spanning segment a->b with width w (sideways) and height h (along `up`)."""
        a, b = Vector(a), Vector(b)
        d = b - a
        L = d.length
        x = d.normalized()
        upv = Vector(up)
        y = upv.cross(x)
        if y.length < 1e-6:
            y = Vector((0, 1, 0)).cross(x)
        y.normalize()
        z = x.cross(y).normalized()
        m = Matrix((x, y, z)).transposed().to_4x4()
        m.translation = (a + b) / 2
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        for v in tmp.verts:
            v.co = Vector((v.co.x * L, v.co.y * w, v.co.z * h))
        if bevel > 0:
            bmesh.ops.bevel(tmp, geom=list(tmp.edges) + list(tmp.verts), offset=min(bevel, min(L, w, h) * .45),
                            segments=1, affect='EDGES', profile=.5, clamp_overlap=True)
        self.merge(tmp, region, m, top=top)
        tmp.free()

    def cyl(self, c, r, h, region, seg=16, r2=None, caps=True, bottom=False, top=None):
        c = Vector(c)
        r2 = r if r2 is None else r2
        ring0 = [c + Vector((math.cos(i * math.tau / seg) * r, math.sin(i * math.tau / seg) * r, 0)) for i in range(seg)]
        ring1 = [c + Vector((math.cos(i * math.tau / seg) * r2, math.sin(i * math.tau / seg) * r2, h)) for i in range(seg)]
        for i in range(seg):
            j = (i + 1) % seg
            mid = (ring0[i] + ring0[j]) / 2
            out = Vector((mid.x - c.x, mid.y - c.y, 0))
            if r2 < 1e-6:
                self.face([ring0[i], ring0[j], ring1[i]], region, want=out)
            else:
                self.face([ring0[i], ring0[j], ring1[j], ring1[i]], region, want=out)
        if caps and r2 > 1e-6:
            self.face(ring1, top or region, want=(0, 0, 1))
        if bottom:
            self.face(ring0, region, want=(0, 0, -1))

    def rod(self, a, b, r, region, seg=8, r2=None):
        a, b = Vector(a), Vector(b)
        d = (b - a)
        z = d.normalized()
        x = z.cross(Vector((0, 0, 1)))
        if x.length < 1e-6:
            x = Vector((1, 0, 0))
        x.normalize()
        y = z.cross(x)
        r2 = r if r2 is None else r2
        ring = lambda o, rr: [o + (x * math.cos(i * math.tau / seg) + y * math.sin(i * math.tau / seg)) * rr for i in range(seg)]
        A, B = ring(a, r), ring(b, r2)
        for i in range(seg):
            j = (i + 1) % seg
            out = (A[i] + A[j]) / 2 - a
            self.face([A[i], A[j], B[j], B[i]], region, want=out)
        self.face(A, region, want=-z)
        self.face(B, region, want=z)

    def sphere(self, c, r, region, seg=12, rings=6, scale=(1, 1, 1)):
        c = Vector(c)
        pts = []
        for j in range(rings + 1):
            ph = math.pi * j / rings
            pts.append([c + Vector((math.sin(ph) * math.cos(i * math.tau / seg) * r * scale[0],
                                    math.sin(ph) * math.sin(i * math.tau / seg) * r * scale[1],
                                    math.cos(ph) * r * scale[2])) for i in range(seg)])
        for j in range(rings):
            for i in range(seg):
                k = (i + 1) % seg
                q = [pts[j][i], pts[j + 1][i], pts[j + 1][k], pts[j][k]]
                if j == 0:
                    q = [pts[j][i], pts[j + 1][i], pts[j + 1][k]]
                elif j == rings - 1:
                    q = [pts[j][i], pts[j + 1][i], pts[j][k]]
                cen = sum(q, Vector()) / len(q)
                self.face(q, region, want=cen - c)

    def prism(self, poly, z0, z1, region, top=None, bottom=False, side=None):
        """Extrude a CCW xy polygon from z0 to z1."""
        P0 = [Vector((x, y, z0)) for x, y in poly]
        P1 = [Vector((x, y, z1)) for x, y in poly]
        n = len(poly)
        cen = sum(P0, Vector()) / n
        for i in range(n):
            j = (i + 1) % n
            e = P0[j] - P0[i]
            out = Vector((e.y, -e.x, 0))
            self.face([P0[i], P0[j], P1[j], P1[i]], side or region, want=out)
        self.face(P1, top or region, want=(0, 0, 1))
        if bottom:
            self.face(P0, region, want=(0, 0, -1))

    def rock(self, c, s, region, top=None, subdiv=1, seed=0, flat_bottom=True, rot=0.0, flat_top=None, amp=1.0):
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=1.0)
        off = Vector((seed * 3.7, seed * 1.3, seed * 5.1))
        for v in tmp.verts:
            p = v.co.copy()
            d = 1 + amp * (.28 * noise.noise(p * 1.3 + off) + .12 * noise.noise(p * 3.1 + off))
            p *= d
            p = Vector((p.x * s[0], p.y * s[1], p.z * s[2]))
            if flat_bottom and p.z < -s[2] * .25:
                p.z = -s[2] * .25
            if flat_top is not None and p.z > s[2] * flat_top:
                # stylised ledge: planar top with a gentle tilt
                p.z = s[2] * flat_top + .03 * p.x + .02 * p.y + .015 * noise.noise(p * 2 + off)
            v.co = p
        m = Matrix.Translation(Vector(c) + Vector((0, 0, s[2] * .25))) @ Matrix.Rotation(rot, 4, 'Z')
        self.merge(tmp, region, m, top=top, bottom=False)
        tmp.free()

    def arch_wall(self, origin, n, width, height, thick, openings, region, reveal=None, seg=8, close_ends=False,
                  close_top=False, back_region=None):
        """Vertical wall panel with round-arched openings.

        origin: centre of the wall's bottom edge on the wall's mid-plane. n: outward normal (horizontal).
        openings: list of (uc, w, sill, spring) in wall-local metres (u across, z up from origin).
        """
        O = Vector(origin)
        n = Vector(n).normalized()
        up = Vector((0, 0, 1))
        u = up.cross(n).normalized()
        reveal = reveal or region
        back_region = back_region or region
        W2 = width / 2
        t2 = thick / 2

        def P3(uu, zz, side):
            return O + u * uu + up * zz + n * (t2 * side)

        ops = sorted(openings)
        # piers: u intervals between openings, full height
        edges = [-W2]
        for uc, w, sill, spring in ops:
            edges += [uc - w / 2, uc + w / 2]
        edges.append(W2)
        for side, reg in ((1, region), (-1, back_region)):
            want = n * side
            for k in range(0, len(edges), 2):
                a, b = edges[k], edges[k + 1]
                if b - a > 1e-4:
                    self.face([P3(a, 0, side), P3(b, 0, side), P3(b, height, side), P3(a, height, side)], reg, want=want)
            for uc, w, sill, spring in ops:
                r = w / 2
                pts = [(uc + r * math.cos(math.pi - math.pi * i / seg), spring + r * math.sin(math.pi - math.pi * i / seg))
                       for i in range(seg + 1)]
                for i in range(seg):
                    (ua, za), (ub, zb) = pts[i], pts[i + 1]
                    self.face([P3(ua, za, side), P3(ub, zb, side), P3(ub, height, side), P3(ua, height, side)], reg, want=want)
                if sill > 1e-4:
                    self.face([P3(uc - r, 0, side), P3(uc + r, 0, side), P3(uc + r, sill, side), P3(uc - r, sill, side)], reg, want=want)
        # reveals
        for uc, w, sill, spring in ops:
            r = w / 2
            for sgn in (-1, 1):
                uu = uc + sgn * r
                self.face([P3(uu, sill, 1), P3(uu, spring, 1), P3(uu, spring, -1), P3(uu, sill, -1)], reveal, want=-u * sgn)
            for i in range(seg):
                a0 = math.pi - math.pi * i / seg
                a1 = math.pi - math.pi * (i + 1) / seg
                ua, za = uc + r * math.cos(a0), spring + r * math.sin(a0)
                ub, zb = uc + r * math.cos(a1), spring + r * math.sin(a1)
                mid = Vector((0, 0, 0)) - (u * ((ua + ub) / 2 - uc) + up * ((za + zb) / 2 - spring))
                self.face([P3(ua, za, 1), P3(ub, zb, 1), P3(ub, zb, -1), P3(ua, za, -1)], reveal, want=mid)
            if sill > 1e-4:
                self.face([P3(uc - r, sill, 1), P3(uc + r, sill, 1), P3(uc + r, sill, -1), P3(uc - r, sill, -1)], reveal, want=up)
        if close_ends:
            for sgn in (-1, 1):
                self.face([P3(sgn * W2, 0, 1), P3(sgn * W2, height, 1), P3(sgn * W2, height, -1), P3(sgn * W2, 0, -1)], region, want=u * sgn)
        if close_top:
            self.face([P3(-W2, height, 1), P3(W2, height, 1), P3(W2, height, -1), P3(-W2, height, -1)], region, want=up)

    # --- finish
    def build(self):
        bm = self.bm
        bm.normal_update()
        atlas = self.kit.atlas
        for f in bm.faces:
            if f[self.fixed]:
                continue
            name, r = atlas.by_id(f[self.reg])
            nrm = f.normal
            ax = max(range(3), key=lambda i: abs(nrm[i]))
            mode = r['mode']
            if mode in ('side', 'strip') and ax == 2 and mode == 'side':
                ax = 0 if abs(nrm.x) >= abs(nrm.y) else 1
            coords = []
            for loop in f.loops:
                p = loop.vert.co
                if ax == 0:
                    uu, vv = p.y * (1 if nrm.x > 0 else -1), p.z
                elif ax == 1:
                    uu, vv = -p.x * (1 if nrm.y > 0 else -1), p.z
                else:
                    uu, vv = p.x, p.y
                coords.append([uu, vv])
            if mode == 'strip':
                H = self.strip_height
                span = r['scale']  # metres across the strip width
                if ax == 2:
                    # horizontal faces sample the strip at their height (flat colour)
                    zc = sum(l.vert.co.z for l in f.loops) / len(f.loops)
                    vv = min(max(zc / H, 0.002), .998)
                    for loop, c in zip(f.loops, coords):
                        uu = .5 + (c[0] / span) * .02
                        loop[self.uvl].uv = atlas.uv(name, min(max(uu, 0), 1), vv)
                    continue
                for loop, c in zip(f.loops, coords):
                    uu = min(max(.5 + c[0] / span, 0), 1)
                    vv = min(max(loop.vert.co.z / H, 0), 1)
                    loop[self.uvl].uv = atlas.uv(name, uu, vv)
                continue
            s = r['scale']
            us = [c[0] / s for c in coords]
            vs = [c[1] / s for c in coords]
            if mode == 'fit':
                lo_u, hi_u, lo_v, hi_v = min(us), max(us), min(vs), max(vs)
                eu, ev = max(hi_u - lo_u, 1e-6), max(hi_v - lo_v, 1e-6)
                us = [(x - lo_u) / eu for x in us]
                vs = [(y - lo_v) / ev for y in vs]
            else:
                def fit(vals):
                    lo, hi = min(vals), max(vals)
                    sh = -math.floor(lo)
                    if hi + sh <= 1.0 + 1e-6:
                        return [x + sh for x in vals]
                    if hi - lo <= 1.0:
                        return [x - lo for x in vals]
                    return [(x - lo) / (hi - lo) for x in vals]
                us, vs = fit(us), fit(vs)
            for loop, uu, vv in zip(f.loops, us, vs):
                loop[self.uvl].uv = atlas.uv(name, min(max(uu, 0), 1), min(max(vv, 0), 1))
        bmesh.ops.triangulate(bm, faces=list(bm.faces))
        # everything is authored at grade: squash anything that dips below it onto the ground plane
        for v in bm.verts:
            if v.co.z < 0:
                v.co.z = 0.0
        me = bpy.data.meshes.new(self.name)
        bm.to_mesh(me)
        bm.free()
        obj = bpy.data.objects.new(self.name, me)
        bpy.context.collection.objects.link(obj)
        for p in me.polygons:
            p.use_smooth = True
        me.set_sharp_from_angle(angle=math.radians(self.sharp_deg))
        obj.data.materials.append(self.kit.material)
        return obj


def marker(name, p, yaw=0.0):
    o = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(o)
    o.location = p
    o.rotation_euler = (0, 0, yaw)
    return o


def collider(name, c, s, rot=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    m = Matrix.Translation(Vector(c)) @ Matrix.Rotation(rot, 4, 'Z') @ Matrix.Diagonal((s[0], s[1], s[2], 1))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def blender_to_godot(p):
    """Blender (x, y, z) Z-up +Y-front -> Godot (x, y, z) Y-up -Z-front."""
    return [round(p[0], 4), round(p[2], 4), round(-p[1], 4)]


class Kit:
    def __init__(self, atlas, stem, folder):
        self.atlas = atlas
        self.stem = stem
        self.folder = Path(folder)
        self.material = P.material(stem, self.folder)


# ----------------------------------------------------------------------------- painting
class Painter:
    """Paints albedo/height/orm/emissive for each atlas region."""

    def __init__(self, atlas, seed=1):
        n = atlas.size
        self.atlas = atlas
        self.alb = np.zeros((n, n, 3), np.float32) + 128
        self.hgt = np.zeros((n, n), np.float32)
        self.orm = np.zeros((n, n, 3), np.float32)
        self.orm[..., 0] = 255
        self.orm[..., 1] = 200
        self.emi = np.zeros((n, n, 3), np.float32)
        self.rng = np.random.default_rng(seed)
        self.normal_strength = {}

    def blobs(self, h, w, scale, seed=None):
        """Soft value noise in [-1,1], feature size ~scale px."""
        rng = np.random.default_rng(seed) if seed is not None else self.rng
        gh, gw = max(2, int(h / scale) + 2), max(2, int(w / scale) + 2)
        g = rng.uniform(-1, 1, (gh, gw)).astype(np.float32)
        im = Image.fromarray(((g + 1) * 127.5).astype(np.uint8)).resize((w + 2 * int(scale), h + 2 * int(scale)), Image.BICUBIC)
        a = np.asarray(im, np.float32)[int(scale):int(scale) + h, int(scale):int(scale) + w] / 127.5 - 1
        return a

    def region(self, name):
        x, y, w, h = self.atlas.regions[name]['rect']
        return np.s_[y:y + h, x:x + w], w, h

    def local(self, name):
        """Metric coordinates inside the region: X metres right, Z metres up (0 at bottom)."""
        r = self.atlas.regions[name]
        x, y, w, h = r['rect']
        s = r['inset']
        yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
        u = (xx - s) / (w - 2 * s)
        v = 1 - (yy - s) / (h - 2 * s)
        return u, v

    def paint(self, name, color, vary=.05, vary_scale=40, rough=.8, metal=0.0, ao=1.0,
              pattern=None, emissive=None, streak=0.0, normal=1.0):
        sl, w, h = self.region(name)
        u, v = self.local(name)
        col = np.array(color, np.float32)
        base = np.broadcast_to(col, (h, w, 3)).copy()
        if vary:
            b = self.blobs(h, w, vary_scale) * .7 + self.blobs(h, w, vary_scale / 3) * .3
            base *= (1 + b[..., None] * vary)
        if streak:
            s = self.blobs(h, w, 12)
            s = np.asarray(Image.fromarray(((s + 1) * 127.5).astype(np.uint8)).resize((w, h // 8 + 1)).resize((w, h), Image.BICUBIC), np.float32) / 127.5 - 1
            base *= (1 + s[..., None] * streak)
        height = np.zeros((h, w), np.float32)
        rgh = np.full((h, w), rough * 255, np.float32)
        occ = np.full((h, w), ao * 255, np.float32)
        if pattern is not None:
            pattern(self, name, u, v, base, height, rgh, occ)
        self.alb[sl] = base
        self.hgt[sl] = height
        self.orm[sl][..., 0] = occ
        self.orm[sl][..., 1] = rgh
        self.orm[sl][..., 2] = metal * 255
        self.normal_strength[name] = normal
        if emissive is not None:
            if callable(emissive):
                self.emi[sl] = emissive(u, v, base)
            else:
                self.emi[sl] = np.array(emissive, np.float32)

    def save(self, folder, stem, emissive=True):
        folder = Path(folder)
        n = self.atlas.size
        alb = np.clip(self.alb, 0, 255).astype(np.uint8)
        Image.fromarray(alb, 'RGB').save(folder / f'{stem}_albedo.png', optimize=True)
        # normal from height, per-region strength (height units ~ pixels)
        nm = np.zeros((n, n, 3), np.float32)
        nm[..., 2] = 1
        for name in self.atlas.regions:
            sl, w, h = self.region(name)
            hh = self.hgt[sl] * self.normal_strength.get(name, 1.0)
            dy, dx = np.gradient(hh)
            vec = np.stack((-dx, dy, np.ones_like(dx)), -1)
            vec /= np.linalg.norm(vec, axis=-1, keepdims=True)
            nm[sl] = vec
        Image.fromarray(np.clip((nm * .5 + .5) * 255, 0, 255).astype(np.uint8), 'RGB').save(folder / f'{stem}_normal.png', optimize=True)
        Image.fromarray(np.clip(self.orm, 0, 255).astype(np.uint8), 'RGB').save(folder / f'{stem}_orm.png', optimize=True)
        e = folder / f'{stem}_emissive.png'
        if emissive:
            Image.fromarray(np.clip(self.emi, 0, 255).astype(np.uint8), 'RGB').save(e, optimize=True)
        elif e.exists():
            e.unlink()


# pattern helpers ---------------------------------------------------------------
def lines_mask(coord, period, width):
    """1 near multiples of period (coord in metres), width in metres."""
    m = np.mod(coord, period)
    return ((m < width / 2) | (m > period - width / 2)).astype(np.float32)


def export(name, metadata, stem):
    return P.export('landmarks', name, metadata, texture_stem=stem)


def catalog_entry(name, reports, layout_path):
    a, b = reports
    return {'name': name, 'path': a['asset'], 'sha256': a['sha256'], 'triangles': a['triangles'],
            'lod1': {'path': b['asset'], 'sha256': b['sha256'], 'triangles': b['triangles']},
            'layout': str(Path(layout_path).relative_to(P.ROOT)),
            'textures': a['textures'], 'metadata': a['metadata']}


def write_catalog(entry):
    path = P.OUT / 'landmarks/opus_catalog.json'
    cat = json.loads(path.read_text()) if path.exists() else {'schema_version': 1, 'modules': []}
    cat['modules'] = [m for m in cat['modules'] if m['name'] != entry['name']] + [entry]
    cat['modules'].sort(key=lambda m: m['name'])
    path.write_text(json.dumps(cat, indent=2) + '\n')
    return path


def node_positions(names_prefixes):
    out = {}
    for o in bpy.context.scene.objects:
        if o.type == 'EMPTY' and o.name != 'front_reference' and any(o.name == p or o.name.startswith(p) for p in names_prefixes):
            out[o.name] = blender_to_godot(o.location)
    return dict(sorted(out.items()))
