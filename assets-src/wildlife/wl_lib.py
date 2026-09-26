"""Shared helpers for the stylised wildlife rebuild (docs/CHECKPOINT-wildlife.md).

Geometry is built from lofts (rings along a path, superellipse sections, pole caps) so every piece is a clean
closed shell; colour is per face from a small palette atlas (base half + one shade step per swatch, like the
NPC atlas) plus optional hard-edged pattern tiles; weights are analytic (distance to a restricted set of bone
segments, per part) so each piece only follows the bones it belongs to.
"""
import bpy, bmesh, os, json, math, hashlib, struct
from mathutils import Vector, Matrix

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(REPO, "game/assets/v2/wildlife")
SRC = os.path.join(REPO, "assets-src/wildlife")
ORIG = os.path.join(SRC, "codex_original")

ATLAS = 512
GX = 8          # 8 x 4 swatches of 64 px in the top half
GY = 4
TILE = 256      # two 256 px pattern tiles in the bottom half


def hex3(h):
    h = h.lstrip("#")
    return [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]


def to_hex(c):
    return "#%02X%02X%02X" % tuple(max(0, min(255, int(round(x * 255)))) for x in c)


def shade_of(hexc, k=(0.80, 0.80, 0.88)):
    c = hex3(hexc)
    return to_hex([c[0] * k[0], c[1] * k[1], c[2] * k[2]])


class Pal:
    """keys: (base hex, shade hex, roughness, shade threshold on vertex normal z)."""

    def __init__(self):
        self.keys = []
        self.tiles = {}   # tile index -> painter(np array TILE x TILE x 3, top-down rows)

    def sw(self, base, shade=None, rough=0.86, thr=-0.45):
        k = (base.upper(), (shade or shade_of(base)).upper(), rough, thr)
        if k not in self.keys:
            self.keys.append(k)
            assert len(self.keys) <= GX * GY, "palette full"
        return self.keys.index(k)

    def uv(self, idx, shade):
        cx, cy = idx % GX, idx // GX
        u = (cx + (0.75 if shade else 0.25)) / GX
        v = 1.0 - (cy + 0.5) / (GY * 2)
        return (u, v)

    def tile_uv(self, ti, s, t):
        s = min(max(s, 0.0), 1.0)
        t = min(max(t, 0.0), 1.0)
        u = (ti * TILE + 3 + s * (TILE - 6)) / ATLAS
        v = (3 + t * (TILE - 6)) / ATLAS  # bottom half (blender v up)
        return (u, v)

    def images(self, alb_path, orm_path):
        import numpy as np
        px = np.zeros((ATLAS, ATLAS, 4), dtype=np.float32)
        px[..., 3] = 1.0
        orm = np.zeros((ATLAS, ATLAS, 4), dtype=np.float32)
        orm[..., 0] = 1.0
        orm[..., 1] = 0.86
        orm[..., 3] = 1.0
        cell = ATLAS // GX
        for i, (b, s, r, _t) in enumerate(self.keys):
            cx, cy = i % GX, i // GX
            y0, x0 = cy * cell, cx * cell  # top-down
            px[y0:y0 + cell, x0:x0 + cell // 2, :3] = hex3(b)
            px[y0:y0 + cell, x0 + cell // 2:x0 + cell, :3] = hex3(s)
            orm[y0:y0 + cell, x0:x0 + cell, 1] = r
        for ti, paint in self.tiles.items():
            a = np.zeros((TILE, TILE, 3), dtype=np.float32)
            paint(a)
            px[ATLAS - TILE:ATLAS, ti * TILE:(ti + 1) * TILE, :3] = a
        out = []
        for arr, path, cs in ((px, alb_path, "sRGB"), (orm, orm_path, "Non-Color")):
            img = bpy.data.images.new(os.path.basename(path), ATLAS, ATLAS, alpha=False)
            img.colorspace_settings.name = cs
            img.pixels.foreach_set(arr[::-1].ravel())
            img.filepath_raw = path
            img.file_format = "PNG"
            img.save()
            out.append(img)
        return out


# ------------------------------------------------------------------------------------------------ geometry
class Part:
    def __init__(self):
        self.v, self.w, self.f, self.fs = [], [], [], []

    def add_v(self, p, w):
        self.v.append(Vector(p))
        self.w.append(dict(w))
        return len(self.v) - 1

    def add_f(self, idx, sw):
        self.f.append(tuple(idx))
        self.fs.append(sw)

    def extend(self, o):
        base = len(self.v)
        self.v += [Vector(x) for x in o.v]
        self.w += [dict(x) for x in o.w]
        self.f += [tuple(i + base for i in f) for f in o.f]
        self.fs += list(o.fs)
        return self

    def tris(self):
        return sum(len(f) - 2 for f in self.f)

    def mirrored(self, swap=(".L", ".R")):
        """X-mirrored copy with bone names swapped (.L <-> .R, _L <-> _R)."""
        o = Part()

        def ren(n):
            for a, b in ((".L", ".R"), ("_L", "_R")):
                if a in n:
                    return n.replace(a, b)
                if b in n:
                    return n.replace(b, a)
            return n
        o.v = [Vector((-p.x, p.y, p.z)) for p in self.v]
        o.w = [{ren(k): x for k, x in w.items()} for w in self.w]
        o.f = [tuple(reversed(f)) for f in self.f]
        o.fs = [mirror_sw(s) for s in self.fs]
        return o


def mirror_sw(s):
    if isinstance(s, tuple) and s[0] == "tile":
        proj = s[2]
        return ("tile", s[1], lambda p, _pr=proj: _pr(Vector((-p.x, p.y, p.z))))
    return s


def se(c, e):
    return math.copysign(abs(c) ** (2.0 / e), c)


def loft(P, pts, rx, ry, n, wts, sw, up=Vector((0, 0, 1)), e=2.0, pole0=True, pole1=True, cap=(0.6, 0.6), off=None, rot=0.0):
    """Rings along pts. Section axes: A = t x up (side), B = A x t (up). rx along A, ry along B.
    wts(p, k) -> {bone: w}; sw(k, a) -> swatch (k = ring segment, -1 / R-1 caps; a = mid angle, 0 = +A, pi/2 = +B).
    pole0/pole1: True (auto cap), None (open) or a Vector. off(k, a) -> (dA, dB) extra section offset.
    rot: section start angle."""
    R = len(pts)
    pts = [Vector(p) for p in pts]
    rings, frames = [], []
    for k in range(R):
        t = (pts[min(k + 1, R - 1)] - pts[max(k - 1, 0)]).normalized()
        u = up(k) if callable(up) else up
        A = t.cross(u)
        if A.length < 1e-6:
            A = t.cross(Vector((0, 1, 0)))
        A.normalize()
        B = A.cross(t).normalized()
        frames.append((A, B, t))
        row = []
        for i in range(n):
            a = rot + 2 * math.pi * i / n
            x, y = se(math.cos(a), e) * rx[k], se(math.sin(a), e) * ry[k]
            if off:
                dx, dy = off(k, a)
                x += dx
                y += dy
            row.append(pts[k] + A * x + B * y)
        rings.append(row)
    wf = wts if callable(wts) else (lambda p, k, _w=wts: _w)
    swf = sw if callable(sw) else (lambda k, a, _s=sw: _s)
    ids = [[P.add_v(p, wf(p, k)) for p in row] for k, row in enumerate(rings)]
    for k in range(R - 1):
        for i in range(n):
            i2 = (i + 1) % n
            am = rot + 2 * math.pi * (i + 0.5) / n
            P.add_f((ids[k][i], ids[k][i2], ids[k + 1][i2], ids[k + 1][i]), swf(k, am))
    if pole0 is not None:
        p0 = pole0 if isinstance(pole0, Vector) else pts[0] - frames[0][2] * min(rx[0], ry[0]) * cap[0] * (1.0 if pole0 is True else float(pole0))
        i0 = P.add_v(p0, wf(p0, 0))
        for i in range(n):
            am = rot + 2 * math.pi * (i + 0.5) / n
            P.add_f((i0, ids[0][(i + 1) % n], ids[0][i]), swf(-1, am))
    if pole1 is not None:
        p1 = pole1 if isinstance(pole1, Vector) else pts[-1] + frames[-1][2] * min(rx[-1], ry[-1]) * cap[1]
        i1 = P.add_v(p1, wf(p1, R - 1))
        for i in range(n):
            am = rot + 2 * math.pi * (i + 0.5) / n
            P.add_f((ids[-1][i], ids[-1][(i + 1) % n], i1), swf(R - 1, am))
    return ids


def ellip(P, c, axis, L, rx, ry, nv, n, wts, sw, up=Vector((0, 0, 1)), e=2.0, prof=None, off=None):
    """Ellipsoid-like loft along axis (half length L). prof(s) -> (kx, ky, dA, dB) with s in -1..1 (back..front)."""
    axis = Vector(axis).normalized()
    c = Vector(c)
    pts, rxs, rys, ss = [], [], [], []
    u0 = up if not callable(up) else up(0)
    A = axis.cross(u0).normalized()
    B = A.cross(axis).normalized()
    for j in range(1, nv):
        el = -math.pi / 2 + math.pi * j / nv
        s = math.sin(el)
        r = math.cos(el) ** (2.0 / e) if e != 2.0 else math.cos(el)
        kx, ky, dA, dB = prof(s) if prof else (1, 1, 0, 0)
        pts.append(c + axis * s * L + A * dA + B * dB)
        rxs.append(r * rx * kx)
        rys.append(r * ry * ky)
        ss.append(s)
    k0 = prof(-1) if prof else (1, 1, 0, 0)
    k1 = prof(1) if prof else (1, 1, 0, 0)
    p0 = c - axis * L + A * k0[2] + B * k0[3]
    p1 = c + axis * L + A * k1[2] + B * k1[3]
    return loft(P, pts, rxs, rys, n, wts, sw, up=up, e=e, pole0=p0, pole1=p1, off=off)


def bezier(pts, m):
    """Catmull-Rom through pts, m samples total (endpoints included)."""
    P = [Vector(p) for p in pts]
    out = []
    segs = len(P) - 1
    for j in range(m):
        t = j / (m - 1) * segs
        i = min(int(t), segs - 1)
        u = t - i
        p0 = P[max(i - 1, 0)]
        p1 = P[i]
        p2 = P[i + 1]
        p3 = P[min(i + 2, segs)]
        out.append(0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (-p0 + 3 * p1 - 3 * p2 + p3) * u * u * u))
    return out


# ------------------------------------------------------------------------------------------------ weights
class Bones:
    def __init__(self, arm):
        self.b = {bn.name: (Vector(bn.head_local), Vector(bn.tail_local)) for bn in arm.data.bones}

    def h(self, n):
        return self.b[n][0].copy()

    def t(self, n):
        return self.b[n][1].copy()

    def lerp(self, n, x):
        a, b = self.b[n]
        return a.lerp(b, x)

    def seg(self, names, power=8.0, cut=3):
        """weights by inverse distance to the named bone segments (only those bones)."""
        segs = [(nm,) + self.b[nm] for nm in names]

        def f(p, k=None):
            ws = []
            for nm, a, b in segs:
                ab = b - a
                t = 0.0 if ab.length_squared < 1e-12 else max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
                d = (p - (a + ab * t)).length
                ws.append((nm, 1.0 / (d ** power + 1e-14)))
            ws.sort(key=lambda x: -x[1])
            ws = ws[:cut]
            tot = sum(x for _, x in ws)
            return {nm: x / tot for nm, x in ws if x / tot > 0.01}
        return f


def rigid(name):
    return lambda p, k=None: {name: 1.0}


def blend_t(a, b, t0, t1, key):
    """weights a -> b by smoothstep of key(p) between t0 and t1."""
    def f(p, k=None):
        x = key(p)
        s = 0.0 if x <= t0 else 1.0 if x >= t1 else (lambda u: u * u * (3 - 2 * u))((x - t0) / (t1 - t0))
        if s <= 0.0:
            return {a: 1.0}
        if s >= 1.0:
            return {b: 1.0}
        return {a: 1.0 - s, b: s}
    return f


def chain_w(bone_ts, blend=0.12):
    """per-ring weights along a loft: bone_ts = [(bone, t_end), ...] in ring-parameter units 0..1.
    returns fn(t) -> dict, blending across each boundary over +-blend."""
    def f(t):
        out = {}
        prev_end = 0.0
        for i, (bn, te) in enumerate(bone_ts):
            lo = prev_end
            hi = te
            wlo = 1.0 if i == 0 else sm((t - (lo - blend)) / (2 * blend))
            whi = 1.0 if i == len(bone_ts) - 1 else 1.0 - sm((t - (hi - blend)) / (2 * blend))
            w = wlo * whi
            if w > 1e-3:
                out[bn] = w
            prev_end = te
        tot = sum(out.values())
        return {k: v / tot for k, v in out.items()}
    return f


def sm(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


# ------------------------------------------------------------------------------------------------ blender objects
def fix_winding(me):
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    seen, flips = set(), []
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        isl, stack = [], [f0]
        seen.add(f0.index)
        while stack:
            f = stack.pop()
            isl.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        stack.append(g)
        cen = sum((v.co for f in isl for v in f.verts), Vector()) / sum(len(f.verts) for f in isl)
        vol = 0.0
        for f in isl:
            vs = [v.co - cen for v in f.verts]
            for i in range(1, len(vs) - 1):
                vol += vs[0].dot(vs[i].cross(vs[i + 1]))
        if vol < 0:
            flips.extend(f.index for f in isl)
    bm.free()
    if flips:
        fl = set(flips)
        for poly in me.polygons:
            if poly.index in fl:
                poly.flip()
        me.update()


def make_obj(name, part, arm, pal, mat, bones_all, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in part.v], [], part.f)
    me.update()
    fix_winding(me)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for p in me.polygons:
        p.use_smooth = smooth
    me.materials.append(mat)
    uvl = me.uv_layers.new(name="UVMap")
    for poly, sw in zip(me.polygons, part.fs):
        if isinstance(sw, tuple) and sw[0] == "tile":
            for li in poly.loop_indices:
                vi = me.loops[li].vertex_index
                uvl.data[li].uv = pal.tile_uv(sw[1], *sw[2](part.v[vi]))
            continue
        if isinstance(sw, tuple) and sw[0] == "card":  # butterfly wing card: the painted top view spans u 0..1 over x -h..h
            h = sw[2]
            for li in poly.loop_indices:
                p = part.v[me.loops[li].vertex_index]
                uvl.data[li].uv = (0.5 + p.x / (2 * h), 0.5 + p.y / (2 * h))
            continue
        if isinstance(sw, tuple) and sw[0] == "body":
            for li in poly.loop_indices:
                uvl.data[li].uv = (12 / 512, 1 - 12 / 512)
            continue
        thr = pal.keys[sw][3]
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            n = me.vertices[vi].normal
            uvl.data[li].uv = pal.uv(sw, n.z < thr)
    if arm is not None:
        groups = {}
        for i, w in enumerate(part.w):
            items = sorted(((k, v) for k, v in w.items() if v > 1e-4), key=lambda kv: -kv[1])[:4]
            tot = sum(v for _, v in items)
            for k, v in items:
                groups.setdefault(k, []).append((i, v / tot))
        for bname in bones_all:
            vg = ob.vertex_groups.new(name=bname)
            for i, v in groups.get(bname, []):
                vg.add([i], v, "REPLACE")
        unknown = set(groups) - set(bones_all)
        assert not unknown, "weights to unknown bones %s" % unknown
        ob.parent = arm
        mod = ob.modifiers.new("Armature", "ARMATURE")
        mod.object = arm
    return ob


def make_material(name, albedo_img, orm_img, cull=True, alpha_clip=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = cull
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = albedo_img
    t.interpolation = "Linear"
    nt.links.new(t.outputs[0], bsdf.inputs["Base Color"])
    if alpha_clip:
        rnd = nt.nodes.new("ShaderNodeMath")
        rnd.operation = "ROUND"
        nt.links.new(t.outputs[1], rnd.inputs[0])
        nt.links.new(rnd.outputs[0], bsdf.inputs["Alpha"])
    o = nt.nodes.new("ShaderNodeTexImage")
    o.image = orm_img
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(o.outputs[0], sep.inputs[0])
    nt.links.new(sep.outputs[1], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs[2], bsdf.inputs["Metallic"])
    return m


def load_rig(glb):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 24
    bpy.ops.import_scene.gltf(filepath=glb)
    arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    keep = {}
    for o in list(bpy.data.objects):
        if o.type == "MESH":
            if o.name.endswith("-colonly"):
                keep[o.name] = o
                continue
            me = o.data
            bpy.data.objects.remove(o)
            if me.users == 0:
                bpy.data.meshes.remove(me)
    for m in list(bpy.data.materials):
        if m.users == 0:
            bpy.data.materials.remove(m)
    for im in list(bpy.data.images):
        bpy.data.images.remove(im)
    if arm:
        arm.data.pose_position = "REST"
    return arm, keep


def export(path, vcol=False):
    bpy.context.scene.frame_set(1)
    for o in bpy.data.objects:
        if o.type == "ARMATURE":
            o.data.pose_position = "POSE"
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_animations=True, export_animation_mode="ACTIONS",
                              export_force_sampling=True, export_optimize_animation_size=False, export_keep_originals=True,
                              export_vertex_color="NONE", export_all_vertex_colors=False,
                              export_skins=True, export_influence_nb=4, export_def_bones=False, export_yup=True,
                              export_apply=False, export_tangents=False, export_extras=True, export_reset_pose_bones=True,
                              export_rest_position_armature=True, export_anim_slide_to_zero=False, export_frame_range=False,
                              export_materials="EXPORT", export_image_format="AUTO")
    strip_embedded_images(path)


def strip_embedded_images(path):
    b = open(path, "rb").read()
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    off = 20 + jl
    bl = struct.unpack("<I", b[off:off + 4])[0]
    bin_ = b[off + 8:off + 8 + bl]
    drop = set()
    for im in j.get("images", []):
        if "uri" in im and "bufferView" in im:
            drop.add(im.pop("bufferView"))
            im.pop("mimeType", None)
    if not drop:
        return
    remap, views, out = {}, [], bytearray()
    for i, v in enumerate(j["bufferViews"]):
        if i in drop:
            continue
        while len(out) % 4:
            out += b"\0"
        data = bin_[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        v = dict(v)
        v["byteOffset"] = len(out)
        out += data
        remap[i] = len(views)
        views.append(v)
    j["bufferViews"] = views
    for a in j.get("accessors", []):
        if "bufferView" in a:
            a["bufferView"] = remap[a["bufferView"]]
    while len(out) % 4:
        out += b"\0"
    j["buffers"][0]["byteLength"] = len(out)
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(out)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(out), 0x004E4942) + bytes(out))


def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


# ------------------------------------------------------------------------------------------------ pattern painting (numpy, top-down rows)
def yz_up(pts):
    """per-ring up hint for a path in the YZ plane: the tangent turned +90 deg (B = back side of a rising neck,
    top side of a forward-running one); A is then +X."""
    P = [Vector(p) for p in pts]

    def f(k):
        t = (P[min(k + 1, len(P) - 1)] - P[max(k - 1, 0)]).normalized()
        return Vector((0.0, -t.z, t.y))
    return f


def grid01(n=TILE):
    import numpy as np
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    return (x + 0.5) / n, 1.0 - (y + 0.5) / n  # s right, t up


def fill(a, mask, hexc):
    a[mask] = hex3(hexc)
