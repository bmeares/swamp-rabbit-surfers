"""Cycles CPU evidence renders for the Opus batch-2 assets (reimported GLBs, preview context only).

OCIO=assets-src/preview.ocio blender -b --python-exit-code 1 -P assets-src/render_opus_batch2.py -- <asset> [view ...]
assets: travelers_rest_depot greenville_zoo_gate statue_vardry_mcbee mice_on_main
Output: assets-src/landmarks/renders/ (landmarks) or assets-src/props/renders/ (props).
Grass, trail, trees and sky exist only in these previews; the game supplies terrain.
"""
from pathlib import Path
import sys, math, random
import bpy
from mathutils import Vector
sys.path.insert(0, str(Path(__file__).resolve().parent))
import pipeline as P
from render_furman_bell_tower import flat_mat, srgb, poly_mesh, camera, lighting, render

CAT = {'travelers_rest_depot': 'landmarks', 'greenville_zoo_gate': 'landmarks',
       'statue_vardry_mcbee': 'props', 'mice_on_main': 'props'}


def setup(asset, night=False, low=False):
    P.reset()
    cat = CAT[asset]
    name = asset + ('_lod1' if low else '')
    bpy.ops.import_scene.gltf(filepath=str(P.OUT / cat / f'{name}.glb'))
    mat = P.material(asset + '_preview', P.OUT / cat, asset)
    b = mat.node_tree.nodes.get('Principled BSDF')
    if 'Emission Strength' in b.inputs:
        b.inputs['Emission Strength'].default_value = 1.6 if night else 0.0
    for o in list(bpy.context.scene.objects):
        if o.type == 'MESH':
            if o.name.endswith('-colonly'):
                o.hide_render = True
            else:
                o.data.materials.clear()
                o.data.materials.append(mat)
    return mat


def trees(rnd, n, xr, yr, avoid=None, hmin=8, hmax=15):
    tree = flat_mat('tree', srgb((56, 90, 52)), rough=.95)
    tree2 = flat_mat('tree2', srgb((78, 108, 58)), rough=.95)
    trunk = flat_mat('trunk', srgb((80, 60, 44)))
    for k in range(n):
        x, y = rnd.uniform(*xr), rnd.uniform(*yr)
        if avoid and avoid(x, y):
            continue
        h = rnd.uniform(hmin, hmax)
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=.25, depth=h * .5, location=(x, y, h * .25))
        bpy.context.object.data.materials.append(trunk)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=h * .28, location=(x, y, h * .64))
        o = bpy.context.object
        o.scale = (1, 1, 1.2)
        o.data.materials.append(tree if k % 3 else tree2)
        bpy.ops.object.shade_flat()


def ground(color=(104, 140, 70), size=600):
    grass = flat_mat('grass', srgb(color), rough=.95)
    bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, -.003))
    bpy.context.object.data.materials.append(grass)


def strip(pts_xy, width, color, z=.004, name='strip'):
    m = flat_mat(name, srgb(color), rough=.9)
    (x0, y0), (x1, y1) = pts_xy
    d = Vector((x1 - x0, y1 - y0, 0)).normalized()
    n = Vector((-d.y, d.x, 0)) * width / 2
    poly = [(x0 - n.x, y0 - n.y), (x1 - n.x, y1 - n.y), (x1 + n.x, y1 + n.y), (x0 + n.x, y0 + n.y)]
    poly_mesh(name, poly, -.01, z, m)


VIEWS = {
    'travelers_rest_depot': {
        'day': dict(loc=(26, 34, 11), target=(-1, -1, 2.2), lens=30),
        'front': dict(loc=(-2, 42, 5.5), target=(-1, 0, 2.5), lens=32),
        'depot': dict(loc=(-3.5, 12.5, 3.2), target=(-10, 0, 2.8), lens=28),
        'back': dict(loc=(-30, -30, 10), target=(-2, -2, 2), lens=30),
        'market': dict(loc=(15, 9, 2.4), target=(8, -4, 2.2), lens=26),
        'sign': dict(loc=(-.6, 10.8, 1.9), target=(-.6, 5.2, 1.9), lens=35),
        'night': dict(loc=(26, 34, 11), target=(-1, -1, 2.2), lens=30),
        'night_close': dict(loc=(-3.5, 12.5, 3.2), target=(-10, 0, 2.8), lens=28),
        'lod1': dict(loc=(26, 34, 11), target=(-1, -1, 2.2), lens=30),
    },
    'greenville_zoo_gate': {
        'day': dict(loc=(17, 24, 6.5), target=(0, 0, 2.6), lens=30),
        'front': dict(loc=(0, 26, 3.2), target=(0, 0, 3.0), lens=35),
        'sign': dict(loc=(2.5, 9.5, 2.4), target=(0, 1.2, 3.9), lens=30),
        'tickets': dict(loc=(-2.0, 8.5, 1.8), target=(-7.5, 1.5, 1.8), lens=28),
        'back': dict(loc=(-14, -20, 6), target=(0, 0, 2.2), lens=30),
        'night': dict(loc=(17, 24, 6.5), target=(0, 0, 2.6), lens=30),
        'night_front': dict(loc=(0, 20, 2.6), target=(0, 0, 3.0), lens=35),
        'lod1': dict(loc=(17, 24, 6.5), target=(0, 0, 2.6), lens=30),
    },
    'statue_vardry_mcbee': {
        'day': dict(loc=(2.6, 3.6, 1.6), target=(0, 0, .75), lens=40),
        'front': dict(loc=(0, 4.2, 1.1), target=(0, 0, .75), lens=45),
        'side': dict(loc=(3.9, .3, 1.2), target=(0, 0, .75), lens=45),
        'face': dict(loc=(.9, 1.5, 1.35), target=(.35, .05, 1.12), lens=50),
        'plaque': dict(loc=(1.2, 1.35, .95), target=(1.18, .5, .55), lens=45),
        'back': dict(loc=(-2.6, -3.4, 1.8), target=(0, 0, .75), lens=40),
        'lod1': dict(loc=(2.6, 3.6, 1.6), target=(0, 0, .75), lens=40),
    },
    'mice_on_main': {
        'lineup': dict(loc=(.12, .42, .26), target=(0, 0, .015), lens=50),
        'top': dict(loc=(0, .05, .6), target=(0, 0, 0), lens=45),
        'close': dict(loc=(.05, .19, .07), target=(0, 0, .02), lens=60),
        'back': dict(loc=(-.12, -.42, .26), target=(0, 0, .015), lens=50),
    },
}


def depot_context():
    ground()
    # the Swamp Rabbit Trail along the front and a gravel lot behind
    strip([(-120, 11.3), (120, 11.3)], 3.6, (70, 72, 76), name='trail')
    strip([(-120, 9.2), (120, 9.2)], .3, (230, 226, 210), z=.006, name='edge1')
    strip([(-30, -16), (30, -16)], 9, (150, 140, 124), name='lot')
    rnd = random.Random(8)
    trees(rnd, 40, (-70, 70), (-60, -20), avoid=lambda x, y: x < 0 and y > -48)
    trees(rnd, 18, (-70, 70), (18, 50), hmin=9, hmax=14, avoid=lambda x, y: x > -15 and y < 50)


def zoo_context():
    ground()
    # Cleveland Park Drive and sidewalk in front
    strip([(-120, 19), (120, 19)], 8, (66, 68, 72), name='road')
    strip([(-120, 14.2), (120, 14.2)], 1.8, (190, 186, 176), name='walk')
    rnd = random.Random(11)
    trees(rnd, 40, (-60, 60), (-50, -9), hmin=10, hmax=18, avoid=lambda x, y: x < 8 and y > -32)
    trees(rnd, 8, (-60, 60), (24, 50), avoid=lambda x, y: x > -10 and y < 50)


def statue_context():
    ground((150, 148, 140), 60)   # sidewalk
    strip([(-30, 3.2), (30, 3.2)], .2, (120, 118, 110), z=.006, name='curb')


def mice_context():
    m = flat_mat('granite', srgb((150, 146, 140)), rough=.8)
    bpy.ops.mesh.primitive_plane_add(size=6, location=(0, 0, 0))
    bpy.context.object.data.materials.append(m)


def run(asset, view):
    night = view.startswith('night')
    setup(asset, night=night, low=view == 'lod1')
    {'travelers_rest_depot': depot_context, 'greenville_zoo_gate': zoo_context,
     'statue_vardry_mcbee': statue_context, 'mice_on_main': mice_context}[asset]()
    if asset == 'mice_on_main':
        # spread the nine co-located mice into a 3x3 lineup for the evidence render only
        for o in bpy.context.scene.objects:
            if o.name.startswith('mouse_') and o.type in ('MESH', 'EMPTY'):
                i = int(o.name.split('_')[1].split('.')[0]) - 1
                if o.parent is None:
                    o.location = ((1 - i % 3) * .085, (1 - i // 3) * .085, 0)
    lighting(night=night, sun_elev=16 if 'mice' not in asset else 30, sun_az=235)
    if night:
        bpy.ops.object.light_add(type='SUN')
        m = bpy.context.object
        m.data.energy = .1
        m.data.color = (.6, .7, 1)
        m.rotation_euler = (math.radians(40), 0, math.radians(120))
    if night:
        # preview of the optional OmniLights the game may place at light_* / lamp_* markers
        for o in list(bpy.context.scene.objects):
            if o.type == 'EMPTY' and (o.name.startswith('light_') or o.name.startswith('lamp_')):
                bpy.ops.object.light_add(type='POINT', location=o.matrix_world.translation)
                L = bpy.context.object
                L.data.energy = 90 if o.name.startswith('light_') else 140
                L.data.color = (1, .72, .45)
                L.data.shadow_soft_size = .15
        for o in list(bpy.context.scene.objects):
            if o.type == 'EMPTY' and o.name.startswith('uplight_'):
                bpy.ops.object.light_add(type='SPOT', location=o.matrix_world.translation)
                L = bpy.context.object
                from mathutils import Matrix
                L.matrix_world = o.matrix_world @ Matrix.Rotation(math.radians(90), 4, 'X')
                L.data.energy = 260
                L.data.spot_size = math.radians(40)
                L.data.color = (1, .8, .55)
    v = VIEWS[asset][view]
    cam = camera(v['loc'], v['target'], v['lens'])
    cam.data.clip_start = .005 if asset == 'mice_on_main' else .1
    out = P.SOURCE / CAT[asset] / 'renders'
    out.mkdir(parents=True, exist_ok=True)
    render(out / f'{asset}_{view}.png', samples=48)


if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:]
    asset = args[0]
    for view in (args[1:] or list(VIEWS[asset])):
        run(asset, view)
