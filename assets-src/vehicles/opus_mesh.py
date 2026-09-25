"""Small parametric mesh kit for the Opus vehicle builds (Blender bmesh; +Y front, Z up, metres).

Each primitive is built in its own temporary bmesh, normals are recalculated outward, and faces are
UV-mapped by a rule: a flat atlas swatch, or a planar projection into a painted atlas panel.
"""
import math
import bmesh
import bpy
from mathutils import Vector, Matrix
import trolley_layout as L


def sw(name):
    return lambda n, c: ('sw', name)


def by_normal(default, **dirs):
    """dirs keys: px nx py ny pz nz -> swatch, chosen when the face normal is within ~35 deg."""
    axes = {'px': Vector((1, 0, 0)), 'nx': Vector((-1, 0, 0)), 'py': Vector((0, 1, 0)), 'ny': Vector((0, -1, 0)),
            'pz': Vector((0, 0, 1)), 'nz': Vector((0, 0, -1))}
    def rule(n, c):
        for k, v in dirs.items():
            if n.dot(axes[k]) > .82:
                return v if isinstance(v, tuple) else ('sw', v)
        return ('sw', default)
    return rule


class Acc:
    def __init__(self, name):
        self.name = name
        self.v, self.f, self.uv, self.smooth = [], [], [], []

    def add(self, bm, rule, smooth=True, recalc=True):
        if recalc:
            bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.normal_update()
        bm.verts.ensure_lookup_table()
        base = len(self.v)
        self.v.extend(tuple(v.co) for v in bm.verts)
        for f in bm.faces:
            r = rule(f.normal, f.calc_center_median())
            ids = [base + v.index for v in f.verts]
            if r[0] == 'sw':
                uvs = [L.swatch_uv(r[1], k, len(ids)) for k in range(len(ids))]
            else:
                _, rect, fn = r
                uvs = [L.uv(rect, *fn(v.co)) for v in f.verts]
            self.f.append(ids)
            self.uv.append(uvs)
            self.smooth.append(smooth)
        bm.free()

    def tris(self):
        return sum(len(f) - 2 for f in self.f)

    def build(self, mat, location=(0, 0, 0), angle=35):
        loc = Vector(location)
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([tuple(Vector(p) - loc) for p in self.v], [], self.f)
        layer = me.uv_layers.new(name='UVMap')
        for poly, uvs in zip(me.polygons, self.uv):
            for li, uv in zip(poly.loop_indices, uvs):
                layer.data[li].uv = uv
        me.validate(clean_customdata=False)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.collection.objects.link(ob)
        ob.location = loc
        me.materials.append(mat)
        # triangulate for stable export, then smooth by angle (sharp edges keep crisp block shading)
        bm = bmesh.new(); bm.from_mesh(me)
        bmesh.ops.triangulate(bm, faces=list(bm.faces), quad_method='BEAUTY', ngon_method='BEAUTY')
        bm.to_mesh(me); bm.free()
        for p in me.polygons:
            p.use_smooth = True
        bpy.context.view_layer.objects.active = ob
        for o in bpy.context.selected_objects:
            o.select_set(False)
        ob.select_set(True)
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle), keep_sharp_edges=True)
        return ob


# ---------------------------------------------------------------- primitives (return temp bmesh)
def box(center, size, bevel=0.0, segs=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel > 0:
        b = min(bevel, min(size) * .45)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=b, segments=segs, affect='EDGES', profile=.5)
    bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
    return bm


def _frame(a, b):
    a, b = Vector(a), Vector(b)
    d = b - a
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    return a, d.length, q.to_matrix().to_4x4()


def cyl(a, b, r, segs=16, r2=None, caps=True):
    a0, length, rot = _frame(a, b)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=segs, radius1=r,
                          radius2=r if r2 is None else r2, depth=length)
    bmesh.ops.translate(bm, vec=Vector((0, 0, length / 2)), verts=bm.verts)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(a0) @ rot, verts=bm.verts)
    return bm


def sphere(center, scale, segs=16, rings=8):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
    return bm


def loft(rings, caps=True):
    """rings: list of equal-length closed loops of 3D points."""
    bm = bmesh.new()
    vs = [[bm.verts.new(Vector(p)) for p in ring] for ring in rings]
    n = len(rings[0])
    for i in range(len(vs) - 1):
        for k in range(n):
            bm.faces.new((vs[i][k], vs[i][(k + 1) % n], vs[i + 1][(k + 1) % n], vs[i + 1][k]))
    if caps:
        bm.faces.new(vs[0])
        bm.faces.new(list(reversed(vs[-1])))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    return bm


def lathe(profile, origin, axis='X', segs=24, sign=1):
    """Closed (r, h) profile revolved about an axis through origin; h along the axis (times sign)."""
    o = Vector(origin)
    rings = []
    for i in range(segs):
        a = i * math.tau / segs
        ring = []
        for r, h in profile:
            if axis == 'X':
                ring.append(o + Vector((h * sign, r * math.cos(a), r * math.sin(a))))
            elif axis == 'Z':
                ring.append(o + Vector((r * math.cos(a), r * math.sin(a), h * sign)))
            else:
                ring.append(o + Vector((r * math.cos(a), h * sign, r * math.sin(a))))
        rings.append(ring)
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in ring] for ring in rings]
    n = len(profile)
    for i in range(segs):
        j = (i + 1) % segs
        for k in range(n):
            bm.faces.new((vs[i][k], vs[i][(k + 1) % n], vs[j][(k + 1) % n], vs[j][k]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    return bm


def tube(points, r, segs=8, caps=True):
    """Round tube along a polyline (for arch trim and hand rails)."""
    ps = [Vector(p) for p in points]
    rings = []
    for j, p in enumerate(ps):
        t = (ps[min(j + 1, len(ps) - 1)] - ps[max(j - 1, 0)]).normalized()
        a = t.cross(Vector((0, 0, 1)))
        if a.length < 1e-3:
            a = t.cross(Vector((1, 0, 0)))
        a.normalize()
        b = t.cross(a).normalized()
        rings.append([p + (a * math.cos(k * math.tau / segs) + b * math.sin(k * math.tau / segs)) * r for k in range(segs)])
    return loft(rings, caps)
