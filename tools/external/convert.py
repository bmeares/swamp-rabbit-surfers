"""Convert CC0 pack models to the Swamp Rabbit Surfers asset contract (docs/ASSET_SPEC.md, docs/CHECKPOINT-external.md).

blender -b -P tools/external/convert.py -- <jobs.json> [id ...]

Per job: load the source (.blend object(s), .gltf/.glb, .fbx), yaw so the front faces Blender +Y (= Godot -Z),
scale to a real-world target, origin at ground centre, bake every face to ONE material: a flat-colour palette
(cells of the atlas) plus, for foliage leaf cards, the pack's own leaf texture in an atlas region. Outputs
game/assets/v2/external/<category>/<id>.glb + _lod1.glb + <id>_albedo/_normal/_orm(.png) (+ _emissive, _paint_mask
for cars) beside it (glb images are external URIs, as Codex's pipeline.export does), and a JSON report per asset
(assets-src/external/reports/<id>.json) that tools/external/catalog.py folds into external_catalog.json.
Categories:
  foliage  single joined mesh, vertex colour R = wind weight (0 trunk .. 1 outer leaves), alpha-masked leaf cards,
           LOD1 = trunk decimated + a thinned, enlarged subset of the leaf cards (no collapse through cards)
  wildlife armature + skinned mesh, clips renamed to wildlife.gd's names (job.clips: ours -> theirs)
  vehicles Skeleton `car_rig` with bones chassis, wheel_front_L/R, wheel_rear_L/R (local Y = +X, the axle, like
           Codex's ambient vehicles, so traffic.gd's rest * Quaternion(UP, -dist / r) spins them), paint mask + lamp
           emissive cells in the palette
  props    single static mesh
"""
import bpy, bmesh, sys, json, math, os, re, hashlib, struct, tempfile, random
from pathlib import Path
from mathutils import Vector, Matrix
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'game/assets/v2/external'
REPORTS = ROOT / 'assets-src/external/reports'
BUDGET = {'foliage': (6000, 1400), 'wildlife': (4000, 2000), 'vehicles': (8000, 2000), 'props': (2000, 800)}
LEAFY = re.compile(r'leaf|leaves|bush|grass|flower|petal|foliage|needle|green|plant|crown|canopy', re.I)
LAMP = re.compile(r'headlight|taillight|light|lamp|brake', re.I)
NOT_PAINT = re.compile(r'window|glass|black|grey|gray|light|chrome|tire|tyre|wheel|rim|metal|bumper|plate|interior|dark|siren|sign', re.I)


def lin2srgb(c):
    c = max(0.0, min(1.0, c))
    return c * 12.92 if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def srgb2lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


# ---------------------------------------------------------------- loading
def load(job):
    src = str(ROOT / job['src'])
    if src.endswith('.blend'):
        bpy.ops.wm.open_mainfile(filepath=src, load_ui=False)
        keep = set()
        names = job.get('objects')
        for o in bpy.data.objects:
            if names is None or o.name in names:
                keep.add(o)
                keep.update(o.children_recursive)
        for o in list(bpy.data.objects):
            if o not in keep or o.type not in ('MESH', 'ARMATURE') or (names is None and o.hide_render):
                bpy.data.objects.remove(o, do_unlink=True)
        for o in bpy.data.objects:  # make sure every kept object is in the scene and visible
            if o.name not in bpy.context.scene.collection.all_objects:
                bpy.context.scene.collection.objects.link(o)
            o.hide_viewport = False
            o.hide_set(False)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        if src.endswith('.fbx'):
            bpy.ops.import_scene.fbx(filepath=src)
        else:
            bpy.ops.import_scene.gltf(filepath=src)
        names = job.get('objects')
        for o in list(bpy.context.scene.objects):
            if o.type not in ('MESH', 'ARMATURE', 'EMPTY'):
                bpy.data.objects.remove(o, do_unlink=True)
            elif names and o.type == 'MESH' and not any(o.name.startswith(n) for n in names):
                bpy.data.objects.remove(o, do_unlink=True)
    for o in bpy.context.scene.objects:  # glTF empties (node roots): keep transforms, drop later
        o.select_set(False)
    bpy.context.view_layer.update()


def meshes():
    return [o for o in bpy.context.scene.objects if o.type == 'MESH']


def activate(objs, active=None):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active or objs[0]


def bake_transforms(objs):
    """Unparent (keep world transform) and apply every object's transform into its mesh."""
    for o in objs:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    for o in objs:
        if o.data.users > 1:
            o.data = o.data.copy()
    activate(objs)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


# ---------------------------------------------------------------- materials -> per-face colours
def mat_info(mat):
    info = {'name': mat.name if mat else 'none', 'color': (0.8, 0.8, 0.8, 1.0), 'image': None, 'vcol': None,
            'rough': 0.9, 'metal': 0.0, 'alpha_img': False, 'emit': (0, 0, 0)}
    if mat is None:
        return info
    info['color'] = tuple(mat.diffuse_color)
    if not mat.use_nodes or not mat.node_tree:
        return info
    bsdf = next((n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if bsdf is None:
        bsdf = next((n for n in mat.node_tree.nodes if 'Color' in n.inputs or 'Base Color' in n.inputs), None)
        if bsdf is None:
            return info
    base = bsdf.inputs.get('Base Color') or bsdf.inputs.get('Color')
    info['color'] = tuple(base.default_value)
    for k, key in (('rough', 'Roughness'), ('metal', 'Metallic')):
        if key in bsdf.inputs and not bsdf.inputs[key].is_linked:
            info[k] = float(bsdf.inputs[key].default_value)
    if 'Emission Color' in bsdf.inputs and 'Emission Strength' in bsdf.inputs:
        e = bsdf.inputs['Emission Color'].default_value
        s = bsdf.inputs['Emission Strength'].default_value
        if s > 0 and max(e[:3]) > 0.05:
            info['emit'] = tuple(e[:3])

    def upstream(sock, depth=0):
        if depth > 6 or not sock.is_linked:
            return None
        n = sock.links[0].from_node
        if n.type == 'TEX_IMAGE' and n.image:
            return ('image', n.image)
        if n.type in ('VERTEX_COLOR', 'ATTRIBUTE'):
            return ('vcol', getattr(n, 'layer_name', '') or getattr(n, 'attribute_name', ''))
        for i in n.inputs:
            r = upstream(i, depth + 1)
            if r:
                return r
        return None
    if base.is_linked and base.links[0].from_node.type == 'MIX':  # glTF importer: baseColorFactor x COLOR_0 multiply
        for i in base.links[0].from_node.inputs:
            if i.type == 'RGBA' and not i.is_linked and i.enabled:
                info['color'] = tuple(i.default_value)
                break
    r = upstream(base)
    if r and r[0] == 'image':
        info['image'] = r[1]
        a = bsdf.inputs.get('Alpha')
        info['alpha_img'] = bool(a and a.is_linked)
    elif r and r[0] == 'vcol':
        info['vcol'] = r[1] or True
    return info


_px_cache = {}


def image_pixels(img):
    if img.name not in _px_cache:
        w, h = img.size
        a = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(a)
        _px_cache[img.name] = a.reshape(h, w, 4)
    return _px_cache[img.name]


def face_colours(obj, infos):
    """sRGB rgb per polygon (flat faces), sampled from material colour x vertex colour or the texture at the UV centroid."""
    me = obj.data
    uv = me.uv_layers.active.data if me.uv_layers.active else None
    vc = me.color_attributes.active_color if len(me.color_attributes) else None
    out = []
    for p in me.polygons:
        inf = infos[obj.material_slots[p.material_index].material.name] if obj.material_slots and obj.material_slots[p.material_index].material else infos['none']
        if inf['image'] is not None and inf.get('use_mean'):
            px = image_pixels(inf['image'])
            rgb = tuple(float(x) for x in px[..., :3].reshape(-1, 3).mean(0))
        elif inf['image'] is not None and uv is not None:
            u = sum(uv[i].uv[0] for i in p.loop_indices) / max(1, p.loop_total)
            v = sum(uv[i].uv[1] for i in p.loop_indices) / max(1, p.loop_total)
            px = image_pixels(inf['image'])
            h, w = px.shape[:2]
            c = px[int((v % 1.0) * h) % h, int((u % 1.0) * w) % w]
            if inf['image'].colorspace_settings.name != 'sRGB' and inf['image'].is_float:
                rgb = tuple(lin2srgb(x) for x in c[:3])
            else:
                rgb = tuple(float(x) for x in c[:3])
            # texture x base colour factor (Kenney / KayKit: white)
            rgb = tuple(rgb[i] * lin2srgb(inf['color'][i]) for i in range(3)) if max(inf['color'][:3]) < 0.99 else rgb
        else:
            col = list(inf['color'][:3])
            if inf['vcol'] and vc is not None:
                if vc.domain == 'CORNER':
                    cs = [vc.data[i].color for i in p.loop_indices]
                else:
                    cs = [vc.data[me.loops[i].vertex_index].color for i in p.loop_indices]
                avg = [sum(c[k] for c in cs) / len(cs) for k in range(3)]
                col = [col[k] * avg[k] for k in range(3)]
            rgb = tuple(lin2srgb(x) for x in col)
        out.append(rgb)
    return out


# ---------------------------------------------------------------- palette / atlas
class Atlas:
    def __init__(self, keep_images, size):
        self.size = size
        self.keep = keep_images  # list of bpy images kept as regions (leaf cards)
        self.cells = {}          # key -> (index, rgb, rough, metal, emit, paint)
        if keep_images:
            self.pal_rows, self.cell = 128, 16          # bottom 128 px: 16 px cells
            top = size - self.pal_rows
            wcol = size // len(keep_images)
            self.regions = {img.name: (i * wcol, self.pal_rows, wcol, top) for i, img in enumerate(keep_images)}
        else:
            self.pal_rows, self.cell = size, 32
            self.regions = {}
        self.per_row = size // self.cell

    def cell_of(self, rgb, rough=0.9, metal=0.0, emit=(0, 0, 0), paint=0.0):
        q = tuple(round(x * 63) for x in rgb) + (round(rough * 8), round(metal * 4), tuple(round(x * 16) for x in emit), paint)
        if q not in self.cells:
            n = len(self.cells)
            if n >= self.per_row * (self.pal_rows // self.cell):
                # palette full: nearest existing colour
                best = min(self.cells.items(), key=lambda kv: sum((kv[1][1][i] - rgb[i]) ** 2 for i in range(3)))
                return best[1][0]
            self.cells[q] = (n, rgb, rough, metal, emit, paint)
        return self.cells[q][0]

    def cell_uv(self, n):
        cx = (n % self.per_row) * self.cell + self.cell / 2
        cy = (n // self.per_row) * self.cell + self.cell / 2
        return (cx / self.size, cy / self.size)

    def region_uv(self, name, u, v):
        x0, y0, w, h = self.regions[name]
        # half-texel inset so bilinear / mips stay inside the region
        u = min(max(u, 0.002), 0.998)
        v = min(max(v, 0.002), 0.998)
        return ((x0 + u * w) / self.size, (y0 + v * h) / self.size)

    def write(self, stem, folder, need_emissive=False, need_paint=False):
        S = self.size
        alb = np.zeros((S, S, 4), np.float32)
        orm = np.zeros((S, S, 4), np.float32)
        orm[..., 0] = 1.0; orm[..., 1] = 0.9; orm[..., 3] = 1.0
        emi = np.zeros((S, S, 4), np.float32); emi[..., 3] = 1.0
        pm = np.zeros((S, S, 4), np.float32); pm[..., 3] = 1.0
        alb[..., 3] = 1.0
        for img in self.keep:
            x0, y0, w, h = self.regions[img.name]
            c = img.copy()
            c.scale(w, h)
            a = np.empty(w * h * 4, np.float32)
            c.pixels.foreach_get(a)
            a = a.reshape(h, w, 4)
            bpy.data.images.remove(c)
            # colour bleed into transparent texels (no dark fringes in mips)
            m = a[..., 3] > 0.5
            if m.any():
                mean = a[m][:, :3].mean(0)
                a[~m, :3] = mean
            alb[y0:y0 + h, x0:x0 + w] = a
            orm[y0:y0 + h, x0:x0 + w, 1] = 0.85
        # palette cells, then the whole palette band's unused cells in the last colour (no black mip bleed)
        for q, (n, rgb, rough, metal, emit, paint) in self.cells.items():
            x = (n % self.per_row) * self.cell
            y = (n // self.per_row) * self.cell
            alb[y:y + self.cell, x:x + self.cell, :3] = rgb
            orm[y:y + self.cell, x:x + self.cell, 1] = rough
            orm[y:y + self.cell, x:x + self.cell, 2] = metal
            emi[y:y + self.cell, x:x + self.cell, :3] = emit
            pm[y:y + self.cell, x:x + self.cell, :3] = paint
        maps = {'albedo': alb, 'normal': None, 'orm': orm}
        if need_emissive:
            maps['emissive'] = emi
        if need_paint:
            maps['paint_mask'] = pm
        nrm = np.zeros((S, S, 4), np.float32); nrm[..., 0] = 0.5; nrm[..., 1] = 0.5; nrm[..., 2] = 1.0; nrm[..., 3] = 1.0
        maps['normal'] = nrm
        files = {}
        for k, arr in maps.items():
            img = bpy.data.images.new(stem + '_' + k, S, S, alpha=True)
            img.colorspace_settings.name = 'sRGB' if k in ('albedo', 'emissive') else 'Non-Color'
            img.pixels.foreach_set(arr.astype(np.float32).ravel())
            p = folder / f'{stem}_{k}.png'
            img.filepath_raw = str(p)
            img.file_format = 'PNG'
            img.save()
            bpy.data.images.remove(img)
            files[k] = p
        return files


# ---------------------------------------------------------------- geometry helpers
def world_bounds(objs, evaluated=True):
    dg = bpy.context.evaluated_depsgraph_get()
    lo = Vector((1e9, 1e9, 1e9)); hi = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        e = o.evaluated_get(dg) if evaluated else o
        m = e.to_mesh()
        for v in m.vertices:
            w = e.matrix_world @ v.co
            lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
        e.to_mesh_clear()
    return lo, hi


def tris(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    e = obj.evaluated_get(dg)
    m = e.to_mesh(); m.calc_loop_triangles(); n = len(m.loop_triangles); e.to_mesh_clear()
    return n


def join(objs, name):
    activate(objs, objs[0])
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name; o.data.name = name
    return o


def decimate(obj, target):
    t = tris(obj)
    if t <= target:
        return
    m = obj.modifiers.new('dec', 'DECIMATE')
    m.decimate_type = 'COLLAPSE'
    m.ratio = max(0.02, target / t * 0.97)
    m.use_collapse_triangulate = True
    activate([obj])
    bpy.ops.object.modifier_move_to_index(modifier=m.name, index=0)
    bpy.ops.object.modifier_apply(modifier=m.name)


def triangulate(obj):
    activate([obj])
    m = obj.modifiers.new('tri', 'TRIANGULATE')
    bpy.ops.object.modifier_apply(modifier=m.name)


def target_scale(job, lo, hi):
    size = hi - lo
    t = job.get('target', {})
    if 'height' in t: return t['height'] / size.z
    if 'length' in t: return t['length'] / size.y
    if 'width' in t: return t['width'] / size.x
    if 'max' in t: return t['max'] / max(size)
    return t.get('scale', 1.0)


# ---------------------------------------------------------------- palette bake of one mesh object
def bake_palette(obj, atlas, infos, kind, paint_names=(), paint_rgb=None, leaf_mats=()):
    """Per face: kept leaf image -> region UV; everything else -> a flat palette cell. Returns (paint cell rgb)."""
    cols = face_colours(obj, infos)
    me = obj.data
    if not me.uv_layers:
        me.uv_layers.new(name='UVMap')
    src_uv = me.uv_layers.active
    uvd = src_uv.data
    leaf_faces = []
    for p, rgb in zip(me.polygons, cols):
        mat = obj.material_slots[p.material_index].material if obj.material_slots else None
        inf = infos[mat.name] if mat else infos['none']
        if inf['image'] is not None and inf['image'].name in atlas.regions:
            cu = sum(uvd[i].uv[0] for i in p.loop_indices) / max(1, p.loop_total)
            cv = sum(uvd[i].uv[1] for i in p.loop_indices) / max(1, p.loop_total)
            fu, fv = math.floor(cu), math.floor(cv)
            for i in p.loop_indices:
                uvd[i].uv = atlas.region_uv(inf['image'].name, uvd[i].uv[0] - fu, uvd[i].uv[1] - fv)
            leaf_faces.append(p.index)
            continue
        emit = (0, 0, 0)
        paint = 0.0
        name = inf['name']
        if kind == 'vehicles':
            if LAMP.search(name) and not re.search(r'traffic', name, re.I):
                emit = tuple(min(1.0, x * 1.0) for x in rgb)
            if name in paint_names or (paint_rgb is not None and max(abs(rgb[i] - paint_rgb[i]) for i in range(3)) < 0.03):
                paint = 1.0
        n = atlas.cell_of(rgb, inf['rough'], inf['metal'] if inf['metal'] > 0.5 else 0.0, emit, paint)
        c = atlas.cell_uv(n)
        for i in p.loop_indices:
            uvd[i].uv = c
        if kind == 'foliage' and (name in leaf_mats):
            leaf_faces.append(p.index)
    # single material
    obj.data.materials.clear()
    return leaf_faces


def set_wind(obj, leaf_faces, height):
    """Vertex colour R = wind weight: trunk 0 at the base .. 0.2 at the top, leaves 0.5 .. 1 by height."""
    me = obj.data
    la = me.attributes.get('leaf')
    if la is not None:
        leaf_faces = [i for i, d in enumerate(la.data) if d.value]
    for a in list(me.color_attributes):
        me.color_attributes.remove(a)
    ca = me.color_attributes.new(name='Wind', type='FLOAT_COLOR', domain='CORNER')
    leaf = set(leaf_faces)
    for p in me.polygons:
        for li in p.loop_indices:
            z = me.vertices[me.loops[li].vertex_index].co.z
            h = max(0.0, min(1.0, z / max(height, 0.01)))
            w = 0.5 + 0.5 * h if p.index in leaf else 0.2 * h * h
            ca.data[li].color = (w, 0.0, 0.0, 1.0)
    me.color_attributes.active_color = ca


def strip_vcol(obj):
    for a in list(obj.data.color_attributes):
        obj.data.color_attributes.remove(a)


# ---------------------------------------------------------------- export (Codex pipeline style: external PNG URIs)
def export(folder, name, stem, objs, maps, masked=False, double=False, animations=False, emissive=False, extras=None):
    folder.mkdir(parents=True, exist_ok=True)
    activate(objs)
    for o in list(bpy.context.scene.objects):
        o.select_set(o in objs or any(o in x.children_recursive for x in objs))
    for x in objs:
        for c in x.children_recursive:
            c.select_set(True)
    path = folder / (name + '.glb')
    with tempfile.TemporaryDirectory(prefix='gltf-') as temp:
        temp = Path(temp); inter = temp / (name + '.gltf')
        bpy.ops.export_scene.gltf(filepath=str(inter), export_format='GLTF_SEPARATE', use_selection=True,
            export_yup=True, export_apply=True, export_tangents=False, export_extras=True,
            export_animations=animations, export_animation_mode='ACTIONS', export_force_sampling=True,
            export_frame_range=False, export_anim_single_armature=True, export_skins=True, export_leaf_bone=False,
            export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_keep_originals=True,
            export_cameras=False, export_lights=False, export_materials='PLACEHOLDER')
        doc = json.loads(inter.read_text())
        assert len(doc['buffers']) == 1
        binary = (temp / doc['buffers'][0]['uri']).read_bytes(); doc['buffers'][0].pop('uri')
        sfx = ['albedo', 'normal', 'orm'] + (['emissive'] if emissive else [])
        doc['images'] = [{'uri': f'{stem}_{s}.png'} for s in sfx]
        doc['samplers'] = [{'magFilter': 9729, 'minFilter': 9987, 'wrapS': 33071, 'wrapT': 33071}]
        doc['textures'] = [{'source': i, 'sampler': 0} for i in range(len(sfx))]
        mat = {'name': stem, 'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}, 'metallicRoughnessTexture': {'index': 2},
               'metallicFactor': 1, 'roughnessFactor': 1}, 'normalTexture': {'index': 1}, 'occlusionTexture': {'index': 2},
               'doubleSided': bool(masked or double)}
        if masked:
            mat.update(alphaMode='MASK', alphaCutoff=0.5)
        if emissive:
            mat.update(emissiveTexture={'index': 3}, emissiveFactor=[1, 1, 1])
        doc['materials'] = [mat]
        for m in doc['meshes']:
            for pr in m['primitives']:
                pr['material'] = 0
        doc.pop('extensionsUsed', None); doc.pop('extensionsRequired', None)
        if extras:
            doc.setdefault('extras', {}).update(extras)
        enc = json.dumps(doc, separators=(',', ':')).encode(); enc += b' ' * ((-len(enc)) % 4)
        binary += b'\0' * ((-len(binary)) % 4)
        total = 12 + 8 + len(enc) + 8 + len(binary)
        path.write_bytes(struct.pack('<4sII', b'glTF', 2, total) + struct.pack('<I4s', len(enc), b'JSON') + enc +
                         struct.pack('<I4s', len(binary), b'BIN\0') + binary)
    return path


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def png_size(p):
    h = Path(p).read_bytes()[:24]
    return list(struct.unpack('>II', h[16:24]))


# ---------------------------------------------------------------- leaf-card thinning LOD1
def leaf_ids(obj):
    la = obj.data.attributes.get('leaf')
    return {i for i, d in enumerate(la.data) if d.value} if la is not None else set()


def reduce_foliage(obj, target, seed=7):
    """Leaf cards (loose islands, face attribute `leaf`) thinned to fit, the survivors scaled up about their centre;
    trunk / branches (leaf = 0) collapse-decimated on their own (no collapse through the cards)."""
    if tris(obj) <= target:
        return
    me = obj.data
    bm = bmesh.new(); bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    leaf = leaf_ids(obj)
    seen = set(); islands = []
    for f in bm.faces:
        if f.index not in leaf or f.index in seen:
            continue
        stack = [f]; isl = []; seen.add(f.index)
        while stack:
            g = stack.pop(); isl.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index in leaf and h.index not in seen:
                        seen.add(h.index); stack.append(h)
        islands.append(isl)
    leaf_tris = sum(len(f.verts) - 2 for isl in islands for f in isl)
    wood_tris = sum(len(f.verts) - 2 for f in bm.faces if f.index not in leaf)
    wood_budget = min(wood_tris, max(120, int(target * 0.3)))
    leaf_budget = max(80, target - wood_budget)
    keep = min(1.0, leaf_budget / max(1, leaf_tris))
    grow = min(1.7, 1.0 / math.sqrt(max(keep, 0.05))) if keep < 1 else 1.0
    rnd = random.Random(seed)
    kill = []
    if len(islands) >= 6:
        for isl in islands:
            if rnd.random() > keep:
                kill.extend(isl)
            else:
                vs = {v for f in isl for v in f.verts}
                c = sum((v.co for v in vs), Vector()) / len(vs)
                for v in vs:
                    v.co = c + (v.co - c) * grow
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    bm.to_mesh(me); bm.free()
    # wood: split off, decimate, rejoin
    if wood_tris > wood_budget:
        wood = obj.copy(); wood.data = obj.data.copy(); bpy.context.scene.collection.objects.link(wood)
        for o, drop_leaf in ((obj, False), (wood, True)):
            bm = bmesh.new(); bm.from_mesh(o.data); bm.faces.ensure_lookup_table()
            li = leaf_ids(o)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if (f.index in li) == drop_leaf], context='FACES')
            bm.to_mesh(o.data); bm.free()
        decimate(wood, wood_budget)
        activate([obj, wood], obj); bpy.ops.object.join()
    # leaves: if cards are few big islands (flat low-poly crowns), decimate the whole mesh as a fallback
    if tris(obj) > target * 1.15:
        decimate(obj, target)


# ---------------------------------------------------------------- jobs
def run(job):
    cat = job['category']
    folder = OUT / cat
    folder.mkdir(parents=True, exist_ok=True)
    load(job)
    infos = {'none': mat_info(None)}
    for m in bpy.data.materials:
        infos[m.name] = mat_info(m)
    report = {'id': job['id'], 'category': cat, 'pack': job['pack'], 'src': job['src'], 'replaces': job.get('replaces', ''),
              'source_url': job.get('source_url', ''), 'licence': job.get('licence', 'CC0 1.0'), 'kind': job.get('kind', '')}
    if cat == 'wildlife' and not job.get('static'):
        return run_animal(job, folder, infos, report)
    objs = [o for o in meshes()]
    # empties from glTF imports: bake world transforms into meshes, drop empties
    bake_transforms(objs)
    for o in list(bpy.context.scene.objects):
        if o.type != 'MESH':
            bpy.data.objects.remove(o, do_unlink=True)
    objs = meshes()
    # yaw (front -> +Y), scale, ground-centre
    lo, hi = world_bounds(objs, evaluated=False)
    s = target_scale(job, lo, hi)
    yaw = math.radians(job.get('yaw', 180.0 if cat in ('vehicles',) else 0.0))
    c = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    M = Matrix.Rotation(yaw, 4, 'Z') @ Matrix.Scale(s, 4) @ Matrix.Translation(-c)
    for o in objs:
        o.data.transform(M)
        o.matrix_world = Matrix.Identity(4)
    lo, hi = world_bounds(objs, evaluated=False)
    size = hi - lo
    report['size_m'] = [round(size.x, 3), round(size.z, 3), round(size.y, 3)]  # Godot x (width), y (height), z (length)
    if cat == 'vehicles':
        return run_car(job, folder, infos, report, objs)
    keep_imgs = []
    leaf_mats = set()
    if cat == 'foliage':
        for n, inf in infos.items():
            used = any(sl.material and sl.material.name == n for o in objs for sl in o.material_slots)
            if not used:
                continue
            if inf['image'] is not None and (inf['alpha_img'] or LEAFY.search(n) or LEAFY.search(inf['image'].name)):
                if inf['image'] not in keep_imgs:
                    keep_imgs.append(inf['image'])
                leaf_mats.add(n)
            elif LEAFY.search(n) or (inf['image'] is None and inf['color'][1] > inf['color'][0] * 1.05 and inf['color'][1] > inf['color'][2]):
                leaf_mats.add(n)
            if inf['image'] is not None and inf['image'] not in keep_imgs and max(inf['image'].size) > 256:
                inf['use_mean'] = True  # bark photo textures: one flat colour (no per-face speckle)
    atlas = Atlas(keep_imgs, 1024 if keep_imgs else 512)
    obj = join(objs, job['id'])
    triangulate(obj)
    if cat == 'foliage':
        la = obj.data.attributes.new('leaf', 'INT', 'FACE')
        for p in obj.data.polygons:
            m = obj.material_slots[p.material_index].material if obj.material_slots else None
            la.data[p.index].value = 1 if (m and m.name in leaf_mats) else 0
    b0, b1 = BUDGET[cat]
    stem = job['id']
    height = size.z
    results = {}
    base = tris(obj)
    for lod in (0, 1):
        if lod == 1 and base < 400:
            break  # tiny props / groundcover: LOD0 only
        work = obj.copy(); work.data = obj.data.copy(); bpy.context.scene.collection.objects.link(work)
        tgt = b0 if lod == 0 else min(b1, max(60, base // 3))
        if cat == 'foliage':
            reduce_foliage(work, tgt)
        else:
            decimate(work, tgt)
        leaf_faces = bake_palette(work, atlas, infos, cat, leaf_mats=leaf_mats)
        if cat == 'foliage':
            set_wind(work, leaf_faces, height)
        else:
            strip_vcol(work)
        results[lod] = (stem + ('_lod1' if lod else ''), work)
    obj.hide_set(True)
    maps = atlas.write(stem, folder)
    for lod, (name, work) in results.items():
        others = [o for o in bpy.context.scene.objects if o is not work]
        for o in others:
            o.hide_set(True)
        p = export(folder, name, stem, [work], maps, masked=bool(keep_imgs), double=(cat == 'foliage'))
        for o in others:
            o.hide_set(False)
        key = 'lod0' if lod == 0 else 'lod1'
        report[key] = {'asset': str(p.relative_to(ROOT)), 'sha256': sha(p), 'triangles': tris(work), 'bytes': p.stat().st_size}
    report['textures'] = {k: {'file': str(v.relative_to(ROOT)), 'sha256': sha(v), 'size': png_size(v)} for k, v in maps.items()}
    report['palette_cells'] = len(atlas.cells)
    report['leaf_textures'] = [i.name for i in keep_imgs]
    report['height_m'] = round(height, 3)
    REPORTS.mkdir(parents=True, exist_ok=True)
    (REPORTS / f"{job['id']}.json").write_text(json.dumps(report, indent=1))
    print('EXT_DONE', json.dumps({k: report[k] for k in ('id', 'size_m')}), report['lod0']['triangles'], report.get('lod1', {}).get('triangles'))


def run_car(job, folder, infos, report, objs):
    # wheel pieces: objects named *wheel* (split into loose parts), classified by quadrant (front +Y, left -X)
    wheel_objs = [o for o in objs if re.search(job.get('wheel_re', r'wheel|tire|tyre'), o.name, re.I)]
    body = [o for o in objs if o not in wheel_objs]
    pieces = []
    for w in wheel_objs:
        activate([w])
        bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.mesh.separate(type='LOOSE'); bpy.ops.object.mode_set(mode='OBJECT')
        pieces.extend(bpy.context.selected_objects)
    lo, hi = world_bounds(body + pieces, evaluated=False)
    quad = {}
    for p in pieces:
        a, b = world_bounds([p], evaluated=False)
        c = (a + b) / 2
        key = ('front' if c.y > 0 else 'rear') + '_' + ('L' if c.x < 0 else 'R')
        quad.setdefault(key, []).append(p)
    report['wheel_quadrants'] = {k: len(v) for k, v in quad.items()}
    wheels = {}
    for k, ps in quad.items():
        a, b = world_bounds(ps, evaluated=False)
        wheels[k] = ((a + b) / 2, (b.z - a.z) / 2)
    rig = None
    if len(wheels) == 4:
        arm = bpy.data.armatures.new('car_rig'); rig = bpy.data.objects.new('car_rig', arm)
        bpy.context.scene.collection.objects.link(rig)
        activate([rig]); bpy.ops.object.mode_set(mode='EDIT')
        ch = arm.edit_bones.new('chassis'); ch.head = (0, 0, 0.5); ch.tail = (0, 0.6, 0.5)
        for k, (c, r) in wheels.items():
            b = arm.edit_bones.new('wheel_' + k); b.head = c; b.tail = c + Vector((0.2, 0, 0)); b.roll = 0.0; b.parent = ch
        bpy.ops.object.mode_set(mode='OBJECT')
    # vertex groups before the join
    for o in body:
        g = o.vertex_groups.new(name='chassis'); g.add(range(len(o.data.vertices)), 1.0, 'REPLACE')
    for k, ps in quad.items():
        for o in ps:
            g = o.vertex_groups.new(name='wheel_' + k); g.add(range(len(o.data.vertices)), 1.0, 'REPLACE')
    obj = join(body + pieces, job['id'])
    triangulate(obj)
    # paint: the largest-area body material that is not glass / tyre / lamp / trim (or the job's paint)
    area = {}
    for p in obj.data.polygons:
        mat = obj.material_slots[p.material_index].material if obj.material_slots else None
        if mat and ('chassis' in [obj.vertex_groups[g.group].name for g in obj.data.vertices[p.vertices[0]].groups]):
            area[mat.name] = area.get(mat.name, 0) + p.area
    paint_names = set(job.get('paint_materials', []))
    paint_rgb = None
    if not paint_names:
        cand = [(a, n) for n, a in area.items() if not NOT_PAINT.search(n)]
        if cand and infos[max(cand)[1]]['image'] is None:
            paint_names = {max(cand)[1]}
        else:  # textured palette (Kenney / KayKit): the most-covered saturated swatch on the chassis
            cols = face_colours(obj, infos)
            hist = {}
            for p, rgb in zip(obj.data.polygons, cols):
                if 'chassis' not in [obj.vertex_groups[g.group].name for g in obj.data.vertices[p.vertices[0]].groups]:
                    continue
                mx, mn = max(rgb), min(rgb)
                if mx < 0.2 or (mx - mn) < 0.12:
                    continue
                q = tuple(round(x, 2) for x in rgb)
                hist[q] = hist.get(q, 0) + p.area
            if job.get('paint_rgb'):
                paint_rgb = tuple(job['paint_rgb'])
            elif hist:
                paint_rgb = max(hist.items(), key=lambda kv: kv[1])[0]
    atlas = Atlas([], 512)
    b0, b1 = BUDGET['vehicles']
    stem = job['id']
    results = {}
    for lod in (0, 1):
        work = obj.copy(); work.data = obj.data.copy(); bpy.context.scene.collection.objects.link(work)
        if lod == 0 and tris(work) > b0:
            decimate(work, b0)
        if lod == 1:
            decimate(work, min(b1, max(300, tris(obj) // 2)))
        bake_palette(work, atlas, infos, 'vehicles', paint_names=paint_names, paint_rgb=paint_rgb)
        strip_vcol(work)
        results[lod] = work
    paint_default = None
    for q, (n, rgb, rough, metal, emit, paint) in atlas.cells.items():
        if paint:
            paint_default = [round(x * 255) for x in rgb]
            break
    emissive = any(max(v[4]) > 0 for v in atlas.cells.values())
    maps = atlas.write(stem, folder, need_emissive=True, need_paint=True)
    for lod, work in results.items():
        name = stem + ('_lod1' if lod else '')
        exp = [work]
        if rig:
            r = rig if lod == 0 else rig.copy()
            if lod == 1:
                r.data = rig.data; bpy.context.scene.collection.objects.link(r); r.name = 'car_rig_lod1'
            work.parent = r
            md = work.modifiers.new('arm', 'ARMATURE'); md.object = r
            exp = [r]
        others = [o for o in bpy.context.scene.objects if o not in exp and o is not work]
        for o in others:
            o.hide_set(True)
        p = export(folder, name, stem, exp, maps, double=True, emissive=True)
        for o in others:
            o.hide_set(False)
        report['lod0' if lod == 0 else 'lod1'] = {'asset': str(p.relative_to(ROOT)), 'sha256': sha(p), 'triangles': tris(work), 'bytes': p.stat().st_size}
    report['textures'] = {k: {'file': str(v.relative_to(ROOT)), 'sha256': sha(v), 'size': png_size(v)} for k, v in maps.items()}
    rads = [r for c, r in wheels.values()]
    report['metadata'] = {'rig': 'car_rig: chassis; wheel_front_L/R, wheel_rear_L/R (skinned, rigid)' if rig else 'static (no wheels found)',
                          'wheel_axes': 'Wheel bones local Y = +X (axle), spin -distance/radius about local Y (traffic.gd)',
                          'wheel_radius_m': round(sum(rads) / len(rads), 3) if rads else 0.33,
                          'wheel_centres_m': {k: [round(c.x, 3), round(c.z, 3), round(-c.y, 3)] for k, (c, r) in wheels.items()},
                          'paint_default_srgb': paint_default or [190, 196, 202], 'paint_mask': f'{stem}_paint_mask.png',
                          'emissive': f'{stem}_emissive.png' if emissive else '', 'size_m': report['size_m'],
                          'paint_source': sorted(paint_names) or (list(paint_rgb) if paint_rgb else [])}
    REPORTS.mkdir(parents=True, exist_ok=True)
    (REPORTS / f"{job['id']}.json").write_text(json.dumps(report, indent=1))
    print('EXT_DONE', job['id'], report['size_m'], report['lod0']['triangles'], report['lod1']['triangles'], report['wheel_quadrants'], paint_names or paint_rgb)


def run_animal(job, folder, infos, report):
    arms = [o for o in bpy.context.scene.objects if o.type == 'ARMATURE']
    assert arms, 'no armature'
    arm = arms[0]
    # the armature's own parents (glTF empties): fold their transform into the armature object
    mw = arm.matrix_world.copy(); arm.parent = None; arm.matrix_world = mw
    ms = [o for o in meshes() if o.find_armature() == arm or o.parent == arm or (o.parent and o.parent.type == 'EMPTY')]
    for o in list(bpy.context.scene.objects):
        if o.type == 'EMPTY':
            for c in o.children:
                w = c.matrix_world.copy(); c.parent = None; c.matrix_world = w
            bpy.data.objects.remove(o, do_unlink=True)
        elif o.type == 'MESH' and o not in ms:
            bpy.data.objects.remove(o, do_unlink=True)
    ms = meshes()
    for o in ms:
        if o.parent != arm:
            w = o.matrix_world.copy(); o.parent = arm; o.matrix_world = w
        if not any(m.type == 'ARMATURE' for m in o.modifiers):
            md = o.modifiers.new('arm', 'ARMATURE'); md.object = arm
    # rest pose bounds
    if arm.animation_data:
        arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    bpy.context.view_layer.update()
    lo, hi = world_bounds(ms)
    s = target_scale(job, lo, hi)
    # which end is the head: the taller end of the longer horizontal axis (quadrupeds), unless the job says
    yaw = job.get('yaw')
    if yaw is None:
        dg = bpy.context.evaluated_depsgraph_get()
        pts = []
        for o in ms:
            e = o.evaluated_get(dg); m = e.to_mesh(); pts += [e.matrix_world @ v.co for v in m.vertices]; e.to_mesh_clear()
        axis = 1 if (hi.y - lo.y) >= (hi.x - lo.x) else 0
        L = hi[axis] - lo[axis]
        a = [p.z for p in pts if p[axis] > hi[axis] - 0.25 * L]
        b = [p.z for p in pts if p[axis] < lo[axis] + 0.25 * L]
        pos_is_head = max(a) > max(b)
        # rotate so the head end points +Y
        yaw = {(1, True): 0.0, (1, False): 180.0, (0, True): 90.0, (0, False): -90.0}[(axis, pos_is_head)]
    report['yaw_deg'] = yaw
    c = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    M = Matrix.Rotation(math.radians(yaw), 4, 'Z') @ Matrix.Scale(s, 4) @ Matrix.Translation(-c)
    arm.matrix_world = M @ arm.matrix_world
    bpy.context.view_layer.update()
    lo, hi = world_bounds(ms)
    size = hi - lo
    report['size_m'] = [round(size.x, 3), round(size.z, 3), round(size.y, 3)]
    obj = join(ms, job['id']) if len(ms) > 1 else ms[0]
    obj.name = job['id']
    for m in list(obj.modifiers):
        if m.type == 'ARMATURE':
            m.object = arm
    # clips: ours <- theirs (by suffix match on the pack's action names)
    acts = {a.name.split('|')[-1]: a for a in bpy.data.actions}
    clips = job.get('clips', {})
    made = {}
    for ours, theirs in clips.items():
        src = acts.get(theirs)
        if src is None:
            continue
        a = src.copy(); a.name = ours; a.use_fake_user = True
        made[ours] = theirs
    for a in list(bpy.data.actions):
        if a.name not in made:
            bpy.data.actions.remove(a)
    report['clips'] = made
    report['clips_missing'] = [k for k in clips if k not in made]
    atlas = Atlas([], 512)
    stem = job['id']
    b0, b1 = BUDGET['wildlife']
    triangulate(obj)
    if tris(obj) > b0:
        decimate(obj, b0)
    base_t = tris(obj)
    works = {}
    for lod in (0, 1):
        if lod == 1 and base_t <= b1 * 0.8 and not job.get('force_lod1'):
            break
        w = obj.copy() if lod else obj
        if lod:
            w.data = obj.data.copy(); bpy.context.scene.collection.objects.link(w); w.parent = arm
            decimate(w, min(b1, base_t // 2))
        works[lod] = w
    # bake after decimation, per face
    for lod, w in works.items():
        bake_palette(w, atlas, infos, 'wildlife')
        strip_vcol(w)
    maps = atlas.write(stem, folder)
    for lod, w in works.items():
        hide = [x for x in works.values() if x is not w]
        for x in hide:
            x.parent = None; x.hide_set(True)
        p = export(folder, stem + ('_lod1' if lod else ''), stem, [arm], maps, double=True, animations=True)
        for x in hide:
            x.hide_set(False); x.parent = arm
        report['lod0' if lod == 0 else 'lod1'] = {'asset': str(p.relative_to(ROOT)), 'sha256': sha(p), 'triangles': tris(w), 'bytes': p.stat().st_size}
    report['textures'] = {k: {'file': str(v.relative_to(ROOT)), 'sha256': sha(v), 'size': png_size(v)} for k, v in maps.items()}
    REPORTS.mkdir(parents=True, exist_ok=True)
    (REPORTS / f"{job['id']}.json").write_text(json.dumps(report, indent=1))
    print('EXT_DONE', job['id'], report['size_m'], report['lod0']['triangles'], report.get('lod1', {}).get('triangles'), made, report['clips_missing'], 'yaw', yaw)


if __name__ == '__main__':
    a = sys.argv[sys.argv.index('--') + 1:]
    jobs = json.loads(Path(a[0]).read_text())
    want = set(a[1:])
    for j in jobs:
        if want and j['id'] not in want:
            continue
        try:
            _px_cache.clear()
            run(j)
        except Exception as e:
            import traceback; traceback.print_exc()
            print('EXT_FAIL', j['id'], e)
