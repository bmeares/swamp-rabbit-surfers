"""Impostor atlases for the external trees, same framing and JSON as Codex's assets-src/render_tree_impostors.py +
pack_tree_impostors.py (8 azimuths x 2 elevations, 256 x 512 frames, 2048 x 1024 atlas, unlit alpha-cut base colour
and a tree-local Godot-space normal pass), so world_builder._impostor() / impostor.gdshader read them unchanged.
OCIO=assets-src/preview.ocio blender -b -P tools/external/impostors.py -- <id> [id ...]"""
import bpy, sys, json, math, struct, hashlib, tempfile
from pathlib import Path
from mathutils import Vector
import numpy as np
ROOT = Path(__file__).resolve().parents[2]
FOL = ROOT / 'game/assets/v2/external/foliage'
names = sys.argv[sys.argv.index('--') + 1:]
tmp = Path(tempfile.mkdtemp(prefix='ext-imp-'))


def capture(name, meta, normal):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    path = FOL / (name + '.glb')
    bpy.ops.import_scene.gltf(filepath=str(path))
    ms = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    pts = [o.matrix_world @ v.co for o in ms for v in o.data.vertices]
    if meta is None:
        height = max(p.z for p in pts); radius = max(math.hypot(p.x, p.y) for p in pts)
        width = max(2 * radius, height * .5) * 1.05
        meta = {'source_glb': str(path.relative_to(ROOT)), 'tree_height_m': height, 'frame_width_m': width, 'frame_height_m': 2 * width,
                'center_height_m': height / 2, 'atlas_size_px': [2048, 1024], 'frame_size_px': [256, 512], 'columns': 8, 'rows': 2,
                'azimuth_degrees': [i * 45 for i in range(8)], 'elevation_degrees': [0, 30],
                'azimuth_convention': 'Godot camera position (sin azimuth, elevation, -cos azimuth), zero sees front -Z; clockwise viewed from above',
                'alpha_cutoff': .5, 'lighting': 'Cycles unlit base-color capture with transparent background; no baked sun/shadows; runtime lighting applies'}
    raw = path.read_bytes(); doc = json.loads(raw[20:20 + struct.unpack_from('<I', raw, 12)[0]])
    mat = bpy.data.materials.new('capture'); mat.use_nodes = True; nodes = mat.node_tree.nodes; nodes.clear(); links = mat.node_tree.links
    out = nodes.new('ShaderNodeOutputMaterial'); tex = nodes.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.load(str(path.parent / doc['images'][0]['uri'])); tex.interpolation = 'Closest'
    em = nodes.new('ShaderNodeEmission'); links.new(tex.outputs['Color'], em.inputs['Color'])
    tr = nodes.new('ShaderNodeBsdfTransparent'); cut = nodes.new('ShaderNodeMath'); cut.operation = 'GREATER_THAN'; cut.inputs[1].default_value = .5
    links.new(tex.outputs['Alpha'], cut.inputs[0]); mix = nodes.new('ShaderNodeMixShader')
    links.new(cut.outputs[0], mix.inputs[0]); links.new(tr.outputs[0], mix.inputs[1]); links.new(em.outputs[0], mix.inputs[2]); links.new(mix.outputs[0], out.inputs[0])
    if normal:
        geo = nodes.new('ShaderNodeNewGeometry'); sep = nodes.new('ShaderNodeSeparateXYZ'); links.new(geo.outputs['Normal'], sep.inputs[0])
        comb = nodes.new('ShaderNodeCombineXYZ')
        for ch, src, sign in [(0, 0, 1), (1, 2, 1), (2, 1, -1)]:
            m = nodes.new('ShaderNodeMath'); m.operation = 'MULTIPLY_ADD'; m.inputs[1].default_value = .5 * sign; m.inputs[2].default_value = .5
            links.new(sep.outputs[src], m.inputs[0]); links.new(m.outputs[0], comb.inputs[ch])
        links.new(comb.outputs[0], em.inputs['Color'])
    for o in ms:
        o.data.materials.clear(); o.data.materials.append(mat)
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 8; sc.cycles.use_denoising = False
    sc.cycles.transparent_max_bounces = 128; sc.render.film_transparent = True
    sc.render.resolution_x = 256; sc.render.resolution_y = 512; sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGBA'
    sc.view_settings.view_transform = 'Raw' if normal else 'Standard'; sc.view_settings.look = 'None'
    sc.world = bpy.data.worlds.new('w'); sc.world.use_nodes = True
    bpy.ops.object.camera_add(); cam = bpy.context.object; cam.data.type = 'ORTHO'; cam.data.ortho_scale = meta['frame_height_m']; sc.camera = cam
    c = Vector((0, 0, meta['center_height_m']))
    frames = {}
    for row, elev in enumerate([0, 30]):
        for view in range(8):
            a = view * math.tau / 8; e = math.radians(elev)
            cam.location = c + Vector((math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), math.sin(e))) * meta['frame_height_m'] * 3
            cam.rotation_euler = (c - cam.location).to_track_quat('-Z', 'Y').to_euler()
            f = tmp / f'{name}_{row}_{view}{"_n" if normal else ""}.png'
            sc.render.filepath = str(f); bpy.ops.render.render(write_still=True)
            frames[(row, view)] = f
    return meta, frames


def pack(frames, out):
    atlas = np.zeros((1024, 2048, 4), np.float32)
    for (row, col), f in frames.items():
        im = bpy.data.images.load(str(f)); a = np.empty(256 * 512 * 4, np.float32); im.pixels.foreach_get(a)
        a = a.reshape(512, 256, 4)[::-1]  # blender rows bottom-up -> top-down
        atlas[row * 512:(row + 1) * 512, col * 256:(col + 1) * 256] = a
        bpy.data.images.remove(im)
    img = bpy.data.images.new(out.stem, 2048, 1024, alpha=True)
    img.pixels.foreach_set(atlas[::-1].ravel()); img.filepath_raw = str(out); img.file_format = 'PNG'; img.save()
    return hashlib.sha256(out.read_bytes()).hexdigest()


for name in names:
    meta, fr = capture(name, None, False)
    _, frn = capture(name, meta, True)
    maps = {'albedo': {'file': name + '_impostor.png', 'sha256': pack(fr, FOL / (name + '_impostor.png'))},
            'normal': {'file': name + '_impostor_normal.png', 'sha256': pack(frn, FOL / (name + '_impostor_normal.png'))}}
    meta.update(textures=maps, normal_space='Tree-local Godot XYZ encoded RGB = normal*.5+.5; load as linear/non-color, not sRGB.',
                quad_center_local=[0, meta['center_height_m'], 0],
                root_pixel_y=[256 + meta['center_height_m'] / meta['frame_height_m'] * 512 * math.cos(math.radians(e)) for e in [0, 30]],
                frame_uv='u=(column+frame_u)/8; v=(row+frame_v)/2 with top-left image origin', runtime='Alpha scissor .5 (as Codex impostors)')
    (FOL / (name + '_impostor.json')).write_text(json.dumps(meta, indent=2) + '\n')
    print('IMPOSTOR_DONE', name, flush=True)
