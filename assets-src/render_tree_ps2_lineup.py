"""Lineup stills of the ps2 trees: all species mature at 30 m, and a 3 m close-up of two. EEVEE, Standard view transform.
blender -b -P assets-src/render_tree_ps2_lineup.py -- [--cycles] [--lod1]
"""
import bpy, sys, math
from pathlib import Path
from mathutils import Vector
ROOT = Path(__file__).resolve().parents[1]
D = ROOT / 'game/assets/v2/foliage/ps2'
OUT = ROOT / 'build/renders_trees'
OUT.mkdir(parents=True, exist_ok=True)
args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
lod = '--lod1' in args
SP = ['loblolly_pine', 'willow_oak', 'red_maple', 'southern_magnolia', 'dogwood', 'crepe_myrtle', 'river_birch']


def setup(engine):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    try:
        sc.render.engine = engine
    except TypeError:
        sc.render.engine = 'BLENDER_EEVEE'
    sc.view_settings.view_transform = 'Standard'
    return sc


def material():
    m = bpy.data.materials.new('tree')
    m.use_nodes = True
    n = m.node_tree.nodes
    n.clear()
    out = n.new('ShaderNodeOutputMaterial')
    bsdf = n.new('ShaderNodeBsdfPrincipled')
    tex = n.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.load(str(D / 'tree_atlas_albedo.png'))
    tex.interpolation = 'Closest'
    bsdf.inputs['Roughness'].default_value = 0.9
    m.node_tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    m.node_tree.links.new(tex.outputs['Alpha'], bsdf.inputs['Alpha'])
    m.node_tree.links.new(bsdf.outputs[0], out.inputs[0])
    m.blend_method = 'CLIP' if hasattr(m, 'blend_method') else None
    return m


def scene_common(sc, xs, cam_d, look_h, res):
    mat = material()
    for i, sp in enumerate(SP if xs is None else xs):
        pass
    sc.render.resolution_x, sc.render.resolution_y = res
    w = bpy.data.worlds.new('w')
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes['Background']
    bg.inputs[0].default_value = (0.42, 0.62, 0.9, 1)
    bg.inputs[1].default_value = 1.1
    bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, -0.01))
    g = bpy.context.object
    gm = bpy.data.materials.new('ground')
    gm.diffuse_color = (0.30, 0.38, 0.17, 1)
    gm.use_nodes = True
    gm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.30, 0.38, 0.17, 1)
    g.data.materials.append(gm)
    bpy.ops.object.light_add(type='SUN')
    s = bpy.context.object
    s.rotation_euler = (math.radians(50), 0, math.radians(35))
    s.data.energy = 4.0
    return mat


def place(species, x, mat, ages=('mature',), lod_=False):
    objs = []
    for a in ages:
        bpy.ops.import_scene.gltf(filepath=str(D / f'{species}_{a}{"_lod1" if lod_ else ""}.glb'))
        for o in list(bpy.context.selected_objects):
            if o.type == 'MESH':
                o.data.materials.clear()
                o.data.materials.append(mat)
                for ca in list(o.data.color_attributes):
                    o.data.color_attributes.remove(ca)
                o.location.x += x
                objs.append(o)
    return objs


def camera(loc, target, lens):
    bpy.ops.object.camera_add(location=loc)
    c = bpy.context.object
    c.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    c.data.lens = lens
    bpy.context.scene.camera = c


def render(sc, path):
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


engine = 'CYCLES' if '--cycles' in args else 'BLENDER_EEVEE'
sc = setup(engine)
if engine == 'CYCLES':
    sc.cycles.samples = 24
    sc.cycles.device = 'CPU'
mat = scene_common(sc, None, 30, 8, (2000, 1100))
for i, sp in enumerate(SP):  # front row of four at 30 m, a staggered back row of three behind (all mature)
    x, y = ((i - 1.5) * 14.0, 0.0) if i < 4 else ((i - 5) * 14.0, 20.0)
    for o in place(sp, x, mat, lod_=lod):
        o.location.y += y
camera((0, -30.0, 3.0), (0, 8.0, 13.0), 15)
render(sc, OUT / ('b3_lineup_lod1.png' if lod else 'b3_lineup.png'))

# close-ups: 3 m from two trees (crown edge and trunk)
sc = setup(engine)
if engine == 'CYCLES':
    sc.cycles.samples = 24
    sc.cycles.device = 'CPU'
mat = scene_common(sc, None, 3, 2, (1600, 1000))
place('willow_oak', -2.6, mat, ages=('medium',), lod_=lod)
place('crepe_myrtle', 2.6, mat, ages=('medium',), lod_=lod)
camera((0, -3.0, 1.7), (0, 0, 3.6), 16)  # 3 m from the trunk line, the crowns overhead
render(sc, OUT / ('b3_closeup_lod1.png' if lod else 'b3_closeup.png'))
