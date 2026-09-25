"""Shared helpers for the Opus batch-2 assets (travelers_rest_depot, greenville_zoo_gate,
statue_vardry_mcbee, mice_on_main). Extends build_furman_kit: panels, gable and shed roofs,
lamps, benches, bike racks, sign painting, metaball sculpture -> smooth UV'd mesh objects,
prop export and the props opus_catalog.
"""
from pathlib import Path
import sys, math, json
import numpy as np
from mathutils import Vector, Matrix, noise
import bpy, bmesh

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_furman_kit as K
from build_furman_kit import Atlas, Painter, Part, Kit, marker, collider, blender_to_godot, lines_mask, P

FONT_SERIF = str(P.ROOT / 'game/ui/fonts/fraunces/Fraunces.ttf')
FONT_SANS = str(P.ROOT / 'game/ui/fonts/sourcesans3/SourceSans3.ttf')


def font(path, size, weight=None, opsz=None):
    """Variable-font loader: sets Weight (and Fraunces optical size) by axis name."""
    from PIL import ImageFont
    f = ImageFont.truetype(path, size)
    try:
        axes = f.get_variation_axes()
    except Exception:
        return f
    vals = []
    for a in axes:
        nm = a['name'].decode() if isinstance(a['name'], bytes) else a['name']
        v = a['default']
        if nm == 'Weight' and weight is not None:
            v = weight
        elif nm == 'Optical Size':
            v = opsz if opsz is not None else min(a['maximum'], max(a['minimum'], 72))
        elif nm == 'Wonky':
            v = 0
        vals.append(min(a['maximum'], max(a['minimum'], v)))
    f.set_variation_by_axes(vals)
    return f


def mix(base, mask, col, k=1.0):
    m = np.clip(mask, 0, 1)[..., None] * k
    base[:] = base * (1 - m) + np.array(col, np.float32) * m


# ----------------------------------------------------------------------------- geometry helpers
def panel(part, c, w, h, n, region, off=0.0):
    """Single quad centred at c, facing horizontal normal n (unit), w across, h up."""
    c = Vector(c)
    n = Vector(n).normalized()
    up = Vector((0, 0, 1))
    u = up.cross(n).normalized()
    c = c + n * off
    pts = [c - u * w / 2 - up * h / 2, c + u * w / 2 - up * h / 2, c + u * w / 2 + up * h / 2, c - u * w / 2 + up * h / 2]
    return part.face(pts, region, want=n)


def framed_opening(part, c, w, h, n, region, trim, frame=.08, depth=.05, sill=True, head=True, low=False):
    """Window/door: painted panel slightly proud of the wall plus a raised trim frame."""
    n = Vector(n).normalized()
    up = Vector((0, 0, 1))
    u = up.cross(n).normalized()
    c = Vector(c)
    panel(part, c, w, h, n, region, off=.012)
    if low:
        return
    d = depth
    for s in (-1, 1):   # jambs
        part.box(c + u * s * (w / 2 + frame / 2) + n * d / 2, _orient(u, n, (frame, d, h + 2 * frame)), trim)
    part.box(c + up * (h / 2 + frame / 2) + n * d / 2, _orient(u, n, (w + 2 * frame, d, frame)), trim)
    if head:
        part.box(c + up * (h / 2 + frame + .03) + n * (d / 2 + .02), _orient(u, n, (w + 2 * frame + .12, d + .05, .06)), trim)
    if sill:
        part.box(c - up * (h / 2 + frame / 2) + n * (d / 2 + .03), _orient(u, n, (w + 2 * frame + .08, d + .07, frame)), trim)


def _orient(u, n, s):
    """Return size tuple in world axes for an axis-aligned u/n (walls are axis aligned)."""
    sx = abs(u.x) * s[0] + abs(n.x) * s[1]
    sy = abs(u.y) * s[0] + abs(n.y) * s[1]
    return (max(sx, 1e-4), max(sy, 1e-4), s[2])


def gable_roof(part, x0, x1, y0, y1, z_eave, z_ridge, over_x, over_y, thick, region, under, fascia, low=False):
    """Ridge along X. Slabs extend over_y past y0/y1 (along slope) and over_x past x0/x1."""
    yc = (y0 + y1) / 2
    half = (y1 - y0) / 2
    slope = (z_ridge - z_eave) / half
    xa, xb = x0 - over_x, x1 + over_x
    ye0, ye1 = y0 - over_y, y1 + over_y
    ze = z_eave - over_y * slope
    for s in (-1, 1):
        yo = ye1 if s > 0 else ye0
        # top
        A = Vector((xa, yc, z_ridge + thick)); B = Vector((xb, yc, z_ridge + thick))
        C = Vector((xb, yo, ze + thick)); D = Vector((xa, yo, ze + thick))
        part.face([A, B, C, D], region, want=(0, s * slope, 1))
        # underside (soffit)
        A2 = Vector((xa, yc, z_ridge)); B2 = Vector((xb, yc, z_ridge))
        C2 = Vector((xb, yo, ze)); D2 = Vector((xa, yo, ze))
        part.face([A2, B2, C2, D2], under, want=(0, -s * slope, -1))
        # fascia (eave edge) and rake edges
        part.face([D, C, C2, D2], fascia, want=(0, s, 0))
        part.face([A, D, D2, A2], fascia, want=(-1, 0, 0))
        part.face([B, C, C2, B2], fascia, want=(1, 0, 0))
    if not low:
        # ridge cap
        part.obox((xa - .02, yc, z_ridge + thick + .02), (xb + .02, yc, z_ridge + thick + .02), .34, .07, fascia)
    return slope


def gable_end(part, x, y0, y1, z_eave, z_ridge, region, nx):
    yc = (y0 + y1) / 2
    part.face([(x, y0, z_eave), (x, y1, z_eave), (x, yc, z_ridge)], region, want=(nx, 0, 0))


def shed_roof(part, x0, x1, y0, y1, z_low, z_high, over, thick, region, under, fascia):
    """Mono-pitch: high edge at y0 (back), low edge at y1 (front)."""
    slope = (z_high - z_low) / (y1 - y0)
    xa, xb = x0 - over, x1 + over
    ya, yb = y0 - over, y1 + over
    za, zb = z_high + over * slope, z_low - over * slope
    T = [Vector((xa, ya, za + thick)), Vector((xb, ya, za + thick)), Vector((xb, yb, zb + thick)), Vector((xa, yb, zb + thick))]
    Bm = [Vector((xa, ya, za)), Vector((xb, ya, za)), Vector((xb, yb, zb)), Vector((xa, yb, zb))]
    part.face(T, region, want=(0, slope, 1))
    part.face(Bm, under, want=(0, -slope, -1))
    for i in range(4):
        j = (i + 1) % 4
        m = (T[i] + T[j]) / 2
        cen = sum(T, Vector()) / 4
        d = m - cen
        d.z = 0
        part.face([T[i], T[j], Bm[j], Bm[i]], fascia, want=d)


def bench(part, c, yaw, wood, iron, low=False, length=1.8):
    """Park bench: two cast end frames, three seat slats, two back slats. Front = +Y rotated by yaw."""
    R = Matrix.Rotation(yaw, 4, 'Z')
    C = Vector(c)

    def P3(x, y, z):
        return C + (R @ Vector((x, y, z)))
    L = length
    if low:
        part.box(P3(0, 0, .44), (L, .45, .06), wood, rot=yaw)
        part.box(P3(0, -.24, .7), (L, .05, .3), wood, rot=yaw)
        for s in (-1, 1):
            part.box(P3(s * (L / 2 - .12), 0, .22), (.06, .45, .44), iron, rot=yaw)
        return
    for k, yy in enumerate((.16, .02, -.12)):
        part.box(P3(0, yy, .44), (L, .12, .045), wood, rot=yaw, bevel=.01)
    for k, zz in enumerate((.62, .78)):
        part.box(P3(0, -.24, zz), (L, .03, .12), wood, rot=yaw, bevel=.008, tilt=None)
    for s in (-1, 1):
        x = s * (L / 2 - .12)
        part.obox(P3(x, .2, 0), P3(x, .12, .42), .05, .05, iron)
        part.obox(P3(x, -.18, 0), P3(x, -.22, .42), .05, .05, iron)
        part.obox(P3(x, -.22, .42), P3(x, -.27, .88), .05, .05, iron)
        part.obox(P3(x, .24, .41), P3(x, -.22, .41), .05, .045, iron)
        part.obox(P3(x, .22, .62), P3(x, -.12, .62), .045, .04, iron)   # armrest
        part.obox(P3(x, .2, .42), P3(x, .22, .62), .04, .04, iron)


def bike_rack_hoop(part, c, yaw, region, h=.85, w=.7, seg=6):
    """Inverted-U hoop, axis along local X."""
    R = Matrix.Rotation(yaw, 4, 'Z')
    C = Vector(c)
    r = w / 2
    pts = [Vector((-r, 0, 0)), Vector((-r, 0, h - r))]
    for i in range(1, seg):
        a = math.pi - math.pi * i / seg
        pts.append(Vector((r * math.cos(a), 0, h - r + r * math.sin(a))))
    pts += [Vector((r, 0, h - r)), Vector((r, 0, 0))]
    pts = [C + R @ p for p in pts]
    for a, b in zip(pts, pts[1:]):
        part.rod(a, b, .03, region, seg=6)


def lantern(part, c, glass, iron, low=False, kind='barn', n=(0, 1, 0)):
    """Wall-mounted gooseneck barn light. c is the lamp shade centre. n: wall normal (arm comes from -n)."""
    c = Vector(c)
    n = Vector(n).normalized()
    if kind == 'barn':
        part.cyl(c + Vector((0, 0, -.02)), .19, .12, iron, seg=8 if low else 14, r2=.05)
        part.cyl(c + Vector((0, 0, -.05)), .15, .03, glass, seg=8 if low else 12)
        if not low:
            wall = c - n * .45
            part.rod(c + Vector((0, 0, .09)), c + Vector((0, 0, .2)) - n * .08, .018, iron, seg=6)
            part.rod(c + Vector((0, 0, .2)) - n * .08, wall + Vector((0, 0, .2)), .018, iron, seg=6)
            part.box(wall + Vector((0, 0, .2)) + n * .01, (.12 if abs(n.y) > .5 else .03, .03 if abs(n.y) > .5 else .12, .16), iron)
    elif kind == 'pendant':
        part.cyl(c + Vector((0, 0, -.02)), .24, .16, iron, seg=8 if low else 14, r2=.04)
        part.cyl(c + Vector((0, 0, -.05)), .18, .03, glass, seg=8 if low else 12)
        if not low:
            part.rod(c + Vector((0, 0, .14)), c + Vector((0, 0, 1.2)), .01, iron, seg=4)


def lamp_post(part, c, glass, iron, h=3.6, low=False):
    c = Vector(c)
    part.cyl(c, .16, .35, iron, seg=8 if low else 12, r2=.1)
    part.cyl(c + Vector((0, 0, .35)), .055, h - .35 - .5, iron, seg=6 if low else 10, caps=False)
    top = c + Vector((0, 0, h - .5))
    part.cyl(top, .12, .08, iron, seg=6 if low else 10)
    if low:
        part.box(top + Vector((0, 0, .26)), (.26, .26, .38), glass)
    else:
        part.cyl(top + Vector((0, 0, .08)), .13, .36, glass, seg=10, r2=.16, caps=False)
        part.cyl(top + Vector((0, 0, .44)), .22, .12, iron, seg=10, r2=.04)
        part.cyl(top + Vector((0, 0, .56)), .03, .06, iron, seg=6)
    return top + Vector((0, 0, .26))


# ----------------------------------------------------------------------------- sign painting
def paint_image(p, name, draw, bg=(0, 0, 0), ss=3):
    """Render a PIL drawing at ss x resolution into region `name`; draw(d, W, H, ss) paints."""
    from PIL import Image, ImageDraw
    sl, w, h = p.region(name)
    W, H = w * ss, h * ss
    im = Image.new('RGB', (W, H), bg)
    d = ImageDraw.Draw(im)
    draw(im, d, W, H, ss)
    im = im.resize((w, h), Image.LANCZOS)
    return np.asarray(im, np.float32)


def fit_text(d, xy, text, path, size, weight, max_w, fill, anchor='mm', opsz=None):
    """Draw text, shrinking the font until it fits max_w pixels."""
    while size > 8:
        f = font(path, int(size), weight, opsz)
        l, t, r, b = d.textbbox((0, 0), text, font=f, anchor='lt')
        if r - l <= max_w:
            break
        size *= .94
    d.text(xy, text, font=f, anchor=anchor, fill=fill)
    return f


def text_mask(p, name, draw, ss=3):
    """Greyscale mask for raised lettering/art in region `name`."""
    from PIL import Image, ImageDraw
    sl, w, h = p.region(name)
    W, H = w * ss, h * ss
    im = Image.new('L', (W, H), 0)
    d = ImageDraw.Draw(im)
    draw(im, d, W, H, ss)
    im = im.resize((w, h), Image.LANCZOS)
    return np.asarray(im, np.float32) / 255


# ----------------------------------------------------------------------------- sculpture
class Sculpt:
    """Metaball sculpture: add elements, then realise as a smooth, welded, UV'd mesh object."""

    def __init__(self, name, resolution=.02, threshold=.6):
        self.mb = bpy.data.metaballs.new(name + '_mb')
        self.mb.resolution = resolution
        self.mb.render_resolution = resolution
        self.mb.threshold = threshold
        self.obj = bpy.data.objects.new(name + '_mb', self.mb)
        bpy.context.collection.objects.link(self.obj)
        self.name = name

    def ball(self, c, r, stiff=2.0, neg=False):
        e = self.mb.elements.new()
        e.type = 'BALL'
        e.co = c
        e.radius = r
        e.stiffness = stiff
        e.use_negative = neg
        return e

    def ell(self, c, r, s, rot=None, stiff=2.0, neg=False):
        e = self.mb.elements.new()
        e.type = 'ELLIPSOID'
        e.co = c
        e.radius = r
        e.size_x, e.size_y, e.size_z = s
        if rot is not None:
            e.rotation = rot
        e.stiffness = stiff
        e.use_negative = neg
        return e

    def cap(self, a, b, r, stiff=2.0, neg=False):
        """Capsule between points a and b with radius r."""
        a, b = Vector(a), Vector(b)
        d = b - a
        e = self.mb.elements.new()
        e.type = 'CAPSULE'
        e.co = (a + b) / 2
        e.radius = r
        e.size_x = max(d.length / 2, 1e-4)
        e.rotation = Vector((1, 0, 0)).rotation_difference(d.normalized()) if d.length > 1e-6 else Matrix.Identity(3).to_quaternion()
        e.stiffness = stiff
        e.use_negative = neg
        return e

    def box(self, c, s, rot=None, r=.02, stiff=2.0, neg=False):
        e = self.mb.elements.new()
        e.type = 'CUBE'
        e.co = c
        e.radius = r
        e.size_x, e.size_y, e.size_z = s
        if rot is not None:
            e.rotation = rot
        e.stiffness = stiff
        e.use_negative = neg
        return e

    def realise(self):
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(self.obj.evaluated_get(dg))
        bpy.data.objects.remove(self.obj, do_unlink=True)
        bm = bmesh.new()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        return bm


def smooth_bm(bm, iters=2, factor=.5):
    for _ in range(iters):
        bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=factor, use_axis_x=True, use_axis_y=True, use_axis_z=True)


def decimate_obj(obj, target):
    obj.data.calc_loop_triangles()
    n = len(obj.data.loop_triangles)
    if n <= target:
        return n
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    m = obj.modifiers.new('dec', 'DECIMATE')
    m.ratio = target / n
    m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=m.name)
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def bm_to_object(bm, name, material):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(material)
    return o


def region_uv_noseam(obj, atlas, region_of, scale_override=None):
    """Planar-per-face projection clamped inside region cells (no wrapping) — for bronze sculpture
    where the texture is near uniform. Each face samples its own small patch; shading stays smooth."""
    me = obj.data
    uvl = me.uv_layers.get('UVMap') or me.uv_layers.new(name='UVMap')
    for poly in me.polygons:
        name = region_of(poly.center, poly.normal)
        r = atlas.regions[name]
        s = scale_override or r['scale']
        n = poly.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        coords = []
        for li in poly.loop_indices:
            p = me.vertices[me.loops[li].vertex_index].co
            if ax == 0:
                coords.append((p.y, p.z))
            elif ax == 1:
                coords.append((p.x, p.z))
            else:
                coords.append((p.x, p.y))
        cu = sum(c[0] for c in coords) / len(coords)
        cv = sum(c[1] for c in coords) / len(coords)
        # patch centre determined by the face centre (world-scaled), kept away from the cell edge
        bu = .1 + .8 * ((cu / s) % 1.0)
        bv = .1 + .8 * ((cv / s) % 1.0)
        for li, (x, y) in zip(poly.loop_indices, coords):
            uu = min(max(bu + (x - cu) / s, .02), .98)
            vv = min(max(bv + (y - cv) / s, .02), .98)
            uvl.data[li].uv = atlas.uv(name, uu, vv)
    for p in me.polygons:
        p.use_smooth = True


# ----------------------------------------------------------------------------- props catalog
def props_catalog_entry(name, reports, layout_path=None):
    a = reports[0]
    b = reports[1] if len(reports) > 1 else None
    e = {'name': name, 'path': a['asset'], 'sha256': a['sha256'], 'triangles': a['triangles'],
         'lod1': ({'path': b['asset'], 'sha256': b['sha256'], 'triangles': b['triangles']} if b else None),
         'textures': a['textures'], 'metadata': a['metadata']}
    if layout_path:
        e['layout'] = str(Path(layout_path).relative_to(P.ROOT))
    return e


def write_props_catalog(entry):
    path = P.OUT / 'props/opus_catalog.json'
    cat = json.loads(path.read_text()) if path.exists() else {'schema_version': 1, 'modules': []}
    cat['modules'] = [m for m in cat['modules'] if m['name'] != entry['name']] + [entry]
    cat['modules'].sort(key=lambda m: m['name'])
    path.write_text(json.dumps(cat, indent=2) + '\n')
    return path


# ----------------------------------------------------------------------------- tiled part
def _clip(poly, axis, value, keep_greater):
    """Sutherland-Hodgman clip of a list of (Vector3, (u, v)) against u/v = value."""
    out = []
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        ia = (a[1][axis] >= value) if keep_greater else (a[1][axis] <= value)
        ib = (b[1][axis] >= value) if keep_greater else (b[1][axis] <= value)
        if ia:
            out.append(a)
        if ia != ib:
            t = (value - a[1][axis]) / (b[1][axis] - a[1][axis])
            p = a[0].lerp(b[0], t)
            uv = (a[1][0] + (b[1][0] - a[1][0]) * t, a[1][1] + (b[1][1] - a[1][1]) * t)
            out.append((p, uv))
    return out


class TPart(Part):
    """Part whose large box-projected faces are split on a world grid of the region scale, so
    painted patterns keep their real-world size instead of being stretched over the face.
    `only` (set of region names) limits tiling to strongly patterned regions (used for LOD1)."""
    only = None

    def face(self, pts, region, want=None, uvs=None, top=None):
        pts = [Vector(p) for p in pts]
        if uvs is None and len(pts) >= 3:
            n = K.newell(pts)
            if want is not None and n.dot(Vector(want)) < 0:
                n = -n
            reg = top if (top and n.z > .6) else region
            r = self.kit.atlas.regions[reg]
            if r['mode'] == 'box' and (self.only is None or reg in self.only):
                s = r['scale']
                ax = max(range(3), key=lambda i: abs(n[i]))
                if ax == 0:
                    uv = [(p.y, p.z) for p in pts]
                elif ax == 1:
                    uv = [(p.x, p.z) for p in pts]
                else:
                    uv = [(p.x, p.y) for p in pts]
                lo = [min(c[i] for c in uv) for i in range(2)]
                hi = [max(c[i] for c in uv) for i in range(2)]
                if hi[0] - lo[0] > s * 1.001 or hi[1] - lo[1] > s * 1.001:
                    poly = list(zip(pts, uv))
                    i0, i1 = math.floor(lo[0] / s), math.ceil(hi[0] / s)
                    j0, j1 = math.floor(lo[1] / s), math.ceil(hi[1] / s)
                    last = None
                    for i in range(i0, i1):
                        col = _clip(_clip(poly, 0, i * s, True), 0, (i + 1) * s, False)
                        if len(col) < 3:
                            continue
                        for j in range(j0, j1):
                            cell = _clip(_clip(col, 1, j * s, True), 1, (j + 1) * s, False)
                            if len(cell) < 3:
                                continue
                            q = [c[0] for c in cell]
                            # drop near-duplicate points produced by clipping at vertices
                            qq = []
                            for p in q:
                                if not qq or (p - qq[-1]).length > 1e-6:
                                    qq.append(p)
                            if len(qq) > 2 and (qq[0] - qq[-1]).length < 1e-6:
                                qq.pop()
                            if len(qq) >= 3:
                                last = Part.face(self, qq, region, want=n, top=top)
                    return last
        return Part.face(self, pts, region, want=want, uvs=uvs, top=top)


# ----------------------------------------------------------------------------- cast body (union of primitives)
class Body:
    """Closed primitives (ellipsoids, tapered capsules, boxes) unioned by voxel remesh and lightly
    smoothed: the same cast-bronze construction the downtown bronze heroes use."""

    def __init__(self, origin=(0, 0, 0)):
        self.bm = bmesh.new()
        self.o = Vector(origin)
        self.pre = Matrix.Identity(4)

    def scaled_about(self, pivot, k, offset=(0, 0, 0)):
        """Subsequent primitives are scaled by k about pivot (figure frame) then moved by offset;
        call with k=1 to reset."""
        pv = self.o + Vector(pivot)
        self.pre = Matrix.Translation(pv + Vector(offset)) @ Matrix.Diagonal((k, k, k, 1)) @ Matrix.Translation(-pv)

    def _add(self, tmp, m):
        bmesh.ops.transform(tmp, matrix=self.pre @ m, verts=tmp.verts)
        me = bpy.data.meshes.new('_t')
        tmp.to_mesh(me)
        tmp.free()
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)

    def ell(self, c, R, rot=None, seg=20, rings=12):
        tmp = bmesh.new()
        bmesh.ops.create_uvsphere(tmp, u_segments=seg, v_segments=rings, radius=1.0)
        m = Matrix.Translation(self.o + Vector(c))
        if rot is not None:
            m = m @ (rot.to_matrix().to_4x4() if hasattr(rot, 'to_matrix') else rot)
        m = m @ Matrix.Diagonal((R[0], R[1], R[2], 1))
        self._add(tmp, m)

    def ball(self, c, r, seg=16, rings=10):
        self.ell(c, (r, r, r), seg=seg, rings=rings)

    def cap(self, a, b, r1, r2=None, seg=16):
        a, b = self.o + Vector(a), self.o + Vector(b)
        r2 = r1 if r2 is None else r2
        d = b - a
        L = d.length
        if L < 1e-6:
            return
        tmp = bmesh.new()
        bmesh.ops.create_cone(tmp, cap_ends=True, cap_tris=False, segments=seg, radius1=r1, radius2=r2, depth=L)
        q = Vector((0, 0, 1)).rotation_difference(d.normalized())
        m = Matrix.Translation((a + b) / 2) @ q.to_matrix().to_4x4()
        self._add(tmp, m)
        self.ell(a - self.o, (r1, r1, r1), seg=seg, rings=max(6, seg // 2))
        self.ell(b - self.o, (r2, r2, r2), seg=seg, rings=max(6, seg // 2))

    def box(self, c, s, rot=None):
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        m = Matrix.Translation(self.o + Vector(c))
        if rot is not None:
            m = m @ rot.to_matrix().to_4x4()
        m = m @ Matrix.Diagonal((s[0], s[1], s[2], 1))
        self._add(tmp, m)

    def realise(self, name, material, voxel=.006, smooth_iters=6, smooth_factor=.5):
        me = bpy.data.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        obj = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        for o in bpy.context.selected_objects:
            o.select_set(False)
        obj.select_set(True)
        m = obj.modifiers.new('cast_union', 'REMESH')
        m.mode = 'VOXEL'
        m.voxel_size = voxel
        m.use_smooth_shade = True
        bpy.ops.object.modifier_apply(modifier=m.name)
        if smooth_iters:
            m = obj.modifiers.new('cast_polish', 'SMOOTH')
            m.factor = smooth_factor
            m.iterations = smooth_iters
            bpy.ops.object.modifier_apply(modifier=m.name)
        obj.data.materials.clear()
        obj.data.materials.append(material)
        return obj
