"""Cycles CPU evidence renders of delivered GLBs (reimported, preview context only).

OCIO=assets-src/preview.ocio blender -b --python-exit-code 1 -P assets-src/render_furman_bell_tower.py -- [view ...]
Views: day front detail detail_base night amph lod1. Output: assets-src/landmarks/renders/.
The water plane, grass and sky exist only in these previews; the game supplies terrain/water.
"""
from pathlib import Path
import sys, math, json
import bpy
from mathutils import Vector
sys.path.insert(0, str(Path(__file__).resolve().parent))
import pipeline as P

RENDERS = P.SOURCE / 'landmarks/renders'
RENDERS.mkdir(parents=True, exist_ok=True)


def flat_mat(name, rgb, rough=.9, emit=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get('Principled BSDF')
    b.inputs['Base Color'].default_value = (*rgb, 1)
    b.inputs['Roughness'].default_value = rough
    return m


def srgb(c):
    return tuple(((x / 255) ** 2.2) for x in c)


def poly_mesh(name, pts, z0, z1, mat):
    import bmesh
    bm = bmesh.new()
    b = [bm.verts.new((x, y, z0)) for x, y in pts]
    t = [bm.verts.new((x, y, z1)) for x, y in pts]
    bm.faces.new(t)
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        try:
            bm.faces.new([b[i], b[j], t[j], t[i]])
        except ValueError:
            pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(mat)
    return o


def setup(asset, stem, night=False, low=False):
    P.reset()
    name = asset + ('_lod1' if low else '')
    bpy.ops.import_scene.gltf(filepath=str(P.OUT / 'landmarks' / f'{name}.glb'))
    mat = P.material(stem + '_preview', P.OUT / 'landmarks', stem)
    mat.node_tree.nodes.get('Principled BSDF').inputs['Emission Strength'].default_value = 1.0 if night else 0.0
    for o in list(bpy.context.scene.objects):
        if o.type == 'MESH':
            if o.name.endswith('-colonly'):
                o.hide_render = True
            else:
                o.data.materials.clear()
                o.data.materials.append(mat)
    return mat


def camera(loc, target, lens=35, ortho=None):
    bpy.ops.object.camera_add(location=loc)
    cam = bpy.context.object
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens
    cam.data.clip_end = 3000
    if ortho:
        cam.data.type = 'ORTHO'
        cam.data.ortho_scale = ortho
    bpy.context.scene.camera = cam
    return cam


def lighting(night=False, sun_elev=14, sun_az=215, sky=(.58, .70, .86), horizon=(.98, .80, .58)):
    scene = bpy.context.scene
    bpy.ops.object.light_add(type='SUN')
    sun = bpy.context.object
    el, az = math.radians(sun_elev), math.radians(sun_az)
    d = Vector((math.cos(el) * math.sin(az), math.cos(el) * math.cos(az), math.sin(el)))
    sun.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
    sun.data.energy = 3.4
    sun.data.color = (1, .78, .55)
    sun.data.angle = math.radians(1.5)
    world = bpy.data.worlds.new('sky')
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    bg = nt.nodes['Background']
    grad = nt.nodes.new('ShaderNodeTexGradient')
    grad.gradient_type = 'LINEAR'
    coord = nt.nodes.new('ShaderNodeTexCoord')
    sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    nt.links.new(coord.outputs['Generated'], sep.inputs[0])
    nt.links.new(sep.outputs['Z'], ramp.inputs['Fac'])
    ramp.color_ramp.elements[0].position = .0
    ramp.color_ramp.elements[1].position = .45
    if night:
        sun.data.energy = .06
        sun.data.color = (.55, .65, 1.0)
        ramp.color_ramp.elements[0].color = (.035, .04, .075, 1)
        ramp.color_ramp.elements[1].color = (.006, .010, .03, 1)
        bg.inputs[1].default_value = 1.0
    else:
        ramp.color_ramp.elements[0].color = (*horizon, 1)
        ramp.color_ramp.elements[1].color = (*sky, 1)
        bg.inputs[1].default_value = .85
    nt.links.new(ramp.outputs['Color'], bg.inputs['Color'])
    return sun


def render(path, res=(1024, 1024), samples=64):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.threads_mode = 'FIXED'
    scene.render.threads = 32
    scene.view_settings.view_transform = 'Standard'
    scene.view_settings.look = 'None'
    scene.view_settings.exposure = 0
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    print('RENDERED', path)


# ----------------------------------------------------------------------------- Furman context
def furman_context():
    sys.path.insert(0, str(P.SOURCE))
    import build_furman_bell_tower as F
    water = flat_mat('water', srgb((58, 112, 118)), rough=.08)
    grass = flat_mat('grass', srgb((104, 140, 70)), rough=.95)
    bpy.ops.mesh.primitive_plane_add(size=900, location=(0, 0, -.35))
    bpy.context.object.data.materials.append(water)
    outline = F.peninsula_outline(1.0)
    poly = [(-F.NECK, F.SHORE_Y - .5)] + outline[1:-1] + [(F.NECK, F.SHORE_Y - .5)]
    # grow slightly so terrain meets the wall's outer face
    grown = []
    for x, y in poly:
        v = Vector((x, y - 1.0)) if False else Vector((x, y))
        c = Vector((0, -2))
        d = (v - c)
        grown.append(tuple(c + d * (1 + .18 / max(d.length, 1))))
    poly_mesh('peninsula', list(reversed(grown)) if False else grown, -.35, -.002, grass)
    poly_mesh('shore', [(-300, F.SHORE_Y - .1), (-300, -300), (300, -300), (300, F.SHORE_Y - .1)][::-1], -.35, -.002, grass)
    # a few preview-only trees for scale on the far shore
    tree = flat_mat('tree', srgb((52, 86, 50)), rough=.95)
    trunk = flat_mat('trunk', srgb((80, 60, 44)))
    import random
    rnd = random.Random(3)
    for k in range(34):
        x = rnd.uniform(-90, 90)
        y = rnd.uniform(-95, -48) if k % 3 else rnd.uniform(-60, -34)
        if abs(x - F.AMP.x) < 30 and y > -70:
            continue
        h = rnd.uniform(9, 16)
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=.3, depth=h * .5, location=(x, y, h * .25))
        bpy.context.object.data.materials.append(trunk)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=h * .3, location=(x, y, h * .62))
        o = bpy.context.object
        o.scale = (1, 1, 1.25)
        o.data.materials.append(tree)
        bpy.ops.object.shade_flat()


FURMAN_VIEWS = {
    'day': dict(loc=(46, 62, 14), target=(-2, -6, 10), lens=30),
    'front': dict(loc=(0, 66, 9), target=(0, 0, 12.5), lens=40),
    'detail': dict(loc=(7.5, 13.5, 23.5), target=(0, 0, 21.3), lens=35),
    'detail_base': dict(loc=(7.5, 12.0, 2.4), target=(0, 1.0, 3.2), lens=26),
    'night_close': dict(loc=(14, 40, 6), target=(0, 0, 12.5), lens=40),
    'night': dict(loc=(46, 62, 14), target=(-2, -6, 10), lens=30),
    'amph': dict(loc=(-44, -86, 16), target=(-14, -30, 6), lens=32),
    'top': dict(loc=(0, -18, 160), target=(0, -17.9, 0), lens=30),
    'lod1': dict(loc=(46, 62, 14), target=(-2, -6, 10), lens=30),
}


def furman(view):
    night = view.startswith('night')
    setup('furman_bell_tower', 'furman_bell_tower', night=night, low=view == 'lod1')
    furman_context()
    lighting(night=night, sun_elev=16, sun_az=235)
    if night:
        # moonlit fill so the non-emissive walk still reads
        bpy.ops.object.light_add(type='SUN')
        m = bpy.context.object
        m.data.energy = .08
        m.data.color = (.6, .7, 1)
        m.rotation_euler = (math.radians(40), 0, math.radians(120))
    v = FURMAN_VIEWS[view]
    camera(v['loc'], v['target'], v['lens'])
    render(RENDERS / f'furman_bell_tower_{view}.png')


if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ['day', 'front', 'detail', 'night']
    for view in args:
        furman(view)
