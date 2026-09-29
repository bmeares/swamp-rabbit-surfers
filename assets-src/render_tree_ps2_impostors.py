"""Impostor sprites for the ps2 trees, rendered from the ps2 meshes themselves (so the LOD1 -> card handover matches).
Same layout as the v2 impostors (docs: 8 azimuths x 2 elevations of 256 x 512, albedo with alpha + tree-local Godot-space normals,
<id>_impostor.png / _impostor_normal.png / _impostor.json) but written next to the ps2 glbs.
blender -b -P assets-src/render_tree_ps2_impostors.py -- <id> [<id> ...]      (run several in parallel; no ids = all)
"""
import bpy, sys, math, json, struct
from pathlib import Path
from mathutils import Vector
import numpy as np
from PIL import Image
ROOT = Path(__file__).resolve().parents[1]
D = ROOT / 'game/assets/v2/foliage/ps2'
TMP = ROOT / 'build/renders_trees/impostor_frames'
TMP.mkdir(parents=True, exist_ok=True)
args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
ids = args or list(json.load(open(D / 'tree_meta.json')))


def capture_material(normal):
    mat = bpy.data.materials.new('cap')
    mat.use_nodes = True
    n = mat.node_tree.nodes
    n.clear()
    L = mat.node_tree.links
    out = n.new('ShaderNodeOutputMaterial')
    tex = n.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.load(str(D / 'tree_atlas_albedo.png'))
    tex.interpolation = 'Linear'
    em = n.new('ShaderNodeEmission')
    tr = n.new('ShaderNodeBsdfTransparent')
    cut = n.new('ShaderNodeMath')
    cut.operation = 'GREATER_THAN'
    cut.inputs[1].default_value = 0.5
    L.new(tex.outputs['Alpha'], cut.inputs[0])
    mix = n.new('ShaderNodeMixShader')
    L.new(cut.outputs[0], mix.inputs[0])
    L.new(tr.outputs[0], mix.inputs[1])
    L.new(em.outputs[0], mix.inputs[2])
    L.new(mix.outputs[0], out.inputs[0])
    if normal:
        geo = n.new('ShaderNodeNewGeometry')
        sep = n.new('ShaderNodeSeparateXYZ')
        L.new(geo.outputs['Normal'], sep.inputs[0])
        comb = n.new('ShaderNodeCombineXYZ')
        for ch, src, sign in [(0, 0, 1), (1, 2, 1), (2, 1, -1)]:  # Blender xyz -> Godot xyz, * .5 + .5
            m = n.new('ShaderNodeMath')
            m.operation = 'MULTIPLY_ADD'
            m.inputs[1].default_value = 0.5 * sign
            m.inputs[2].default_value = 0.5
            L.new(sep.outputs[src], m.inputs[0])
            L.new(m.outputs[0], comb.inputs[ch])
        L.new(comb.outputs[0], em.inputs['Color'])
    else:
        L.new(tex.outputs['Color'], em.inputs['Color'])
    return mat


for tid in ids:
    frames = {}
    meta = None
    for normal in (False, True):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(D / f'{tid}.glb'))
        meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
        pts = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
        if meta is None:
            h = max(p.z for p in pts)
            r = max(math.hypot(p.x, p.y) for p in pts)
            w = max(2 * r, h * 0.5) * 1.05
            meta = {'source_glb': f'game/assets/v2/foliage/ps2/{tid}.glb', 'tree_height_m': h, 'frame_width_m': w, 'frame_height_m': 2 * w,
                    'center_height_m': h / 2, 'atlas_size_px': [2048, 1024], 'frame_size_px': [256, 512], 'columns': 8, 'rows': 2,
                    'azimuth_degrees': [i * 45 for i in range(8)], 'elevation_degrees': [0, 30],
                    'azimuth_convention': 'Godot camera position (sin azimuth, elevation, -cos azimuth), zero sees front -Z; clockwise viewed from above',
                    'alpha_cutoff': 0.5, 'lighting': 'unlit base-colour capture of the ps2 mesh, transparent background; runtime lighting applies',
                    'generator': 'assets-src/render_tree_ps2_impostors.py'}
        mat = capture_material(normal)
        for o in meshes:
            for ca in list(o.data.color_attributes):
                o.data.color_attributes.remove(ca)
            o.data.materials.clear()
            o.data.materials.append(mat)
        sc = bpy.context.scene
        sc.render.engine = 'CYCLES'
        sc.cycles.device = 'CPU'
        sc.cycles.samples = 4
        sc.cycles.use_denoising = False
        sc.cycles.transparent_max_bounces = 64
        sc.render.film_transparent = True
        sc.render.resolution_x, sc.render.resolution_y = 256, 512
        sc.render.image_settings.file_format = 'PNG'
        sc.render.image_settings.color_mode = 'RGBA'
        sc.view_settings.view_transform = 'Standard'  # (OCIO here only offers Standard: normal frames are sRGB-decoded when packed)
        sc.world = bpy.data.worlds.new('w')
        bpy.ops.object.camera_add()
        cam = bpy.context.object
        cam.data.type = 'ORTHO'
        cam.data.ortho_scale = meta['frame_height_m']
        sc.camera = cam
        center = Vector((0, 0, meta['center_height_m']))
        for row, elev in enumerate([0, 30]):
            for view in range(8):
                a = view * math.tau / 8
                e = math.radians(elev)
                cam.location = center + Vector((math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), math.sin(e))) * meta['frame_height_m'] * 3
                cam.rotation_euler = (center - cam.location).to_track_quat('-Z', 'Y').to_euler()
                f = TMP / f'{tid}_{row}_{view}{"_n" if normal else ""}.png'
                sc.render.filepath = str(f)
                bpy.ops.render.render(write_still=True)
                frames[(normal, row, view)] = f
    for normal in (False, True):
        atlas = Image.new('RGBA', (2048, 1024), (0, 0, 0, 0))
        for row in range(2):
            for col in range(8):
                fr = Image.open(frames[(normal, row, col)]).convert('RGBA')
                if normal:  # Blender's Standard transform sRGB-encoded the normal colours: undo it
                    a = np.asarray(fr).astype(np.float64) / 255.0
                    rgb = np.where(a[..., :3] <= 0.04045, a[..., :3] / 12.92, ((a[..., :3] + 0.055) / 1.055) ** 2.4)
                    fr = Image.fromarray(np.dstack([np.clip(rgb * 255 + 0.5, 0, 255), a[..., 3:] * 255]).astype(np.uint8))
                atlas.paste(fr, (col * 256, row * 512))
        atlas.save(D / (f'{tid}_impostor' + ('_normal' if normal else '') + '.png'))
    meta['quad_center_local'] = [0, meta['center_height_m'], 0]
    (D / f'{tid}_impostor.json').write_text(json.dumps(meta, indent=2) + '\n')
    print('IMPOSTOR_DONE', tid, flush=True)
