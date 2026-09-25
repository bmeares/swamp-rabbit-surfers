"""Cycles CPU previews of a delivered glb: front 3/4 day, side, rear, night (emissive on).

OCIO=assets-src/preview.ocio blender -b -P assets-src/vehicles/render_previews.py -- <glb> <out_prefix> [views] [samples]
Day views use a 12 degree warm sun per ASSET_SPEC; emission is off by day (the game only lights it at night).
"""
import sys, math
from pathlib import Path
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index('--') + 1:]
GLB, PREFIX = Path(args[0]), args[1]
VIEWS = args[2].split(',') if len(args) > 2 else ['front34', 'side', 'rear', 'night']
SAMPLES = int(args[3]) if len(args) > 3 else 48

CAMS = {  # name: (location, target, lens)
    'trolley': {
        'front34': ((7.2, 10.8, 2.3), (0, .6, 1.45), 40),
        'side': ((-17.5, .3, 1.7), (0, .05, 1.5), 50),
        'rear': ((-5.8, -10.5, 2.6), (0, -.6, 1.45), 40),
        'night': ((-6.8, 10.2, 1.9), (0, .8, 1.45), 40),
        'detail': ((3.6, 6.9, 1.8), (.3, 3.2, 1.6), 35),
        'interior': ((3.2, 1.2, 2.15), (0, .3, 1.3), 28),
    },
    'trolley_stop': {
        'front34': ((3.0, 5.0, 1.7), (0, 0, 1.45), 35),
        'side': ((-6.0, 0, 1.6), (0, 0, 1.45), 35),
        'rear': ((-2.4, -5.2, 1.7), (0, 0, 1.45), 35),
        'night': ((2.6, 4.6, 1.6), (0, 0, 1.45), 35),
    },
}


def look(cam, target):
    d = Vector(target) - cam.location
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()


def setup(night):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = SAMPLES
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = 1024, 768
    sc.view_settings.view_transform = 'Standard'
    sc.view_settings.look = 'None'
    sc.view_settings.exposure = -1.2 if night else 0.0
    w = sc.world or bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
    nt = w.node_tree; nt.nodes.clear()
    bg = nt.nodes.new('ShaderNodeBackground'); out = nt.nodes.new('ShaderNodeOutputWorld')
    grad = nt.nodes.new('ShaderNodeTexGradient'); mapn = nt.nodes.new('ShaderNodeMapping'); tc = nt.nodes.new('ShaderNodeTexCoord')
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    mapn.inputs['Rotation'].default_value = (0, -math.pi / 2, 0)
    nt.links.new(tc.outputs['Generated'], mapn.inputs[0]); nt.links.new(mapn.outputs[0], grad.inputs[0])
    nt.links.new(grad.outputs['Fac'], ramp.inputs[0]); nt.links.new(ramp.outputs[0], bg.inputs['Color'])
    nt.links.new(bg.outputs[0], out.inputs[0])
    e = ramp.color_ramp.elements
    if night:
        e[0].color = (.012, .016, .035, 1); e[1].color = (.004, .006, .016, 1); bg.inputs['Strength'].default_value = 1.0
    else:
        e[0].color = (.95, .72, .48, 1); e[1].color = (.30, .48, .78, 1); bg.inputs['Strength'].default_value = .9
    e[0].position, e[1].position = .5, .75
    sun = bpy.data.lights.new('sun', 'SUN')
    if night:
        sun.energy, sun.color, sun.angle = .12, (.55, .65, 1.0), math.radians(1)
        rot = (math.radians(90 - 35), 0, math.radians(-140))
    else:
        sun.energy, sun.color, sun.angle = 4.2, (1.0, .80, .58), math.radians(1.5)
        rot = (math.radians(90 - 12), 0, math.radians(35))
    so = bpy.data.objects.new('sun', sun); sc.collection.objects.link(so); so.rotation_euler = rot
    fill = bpy.data.lights.new('fill', 'SUN'); fill.energy = .0 if night else .6; fill.color = (.55, .7, 1.0)
    fo = bpy.data.objects.new('fill', fill); sc.collection.objects.link(fo); fo.rotation_euler = (math.radians(40), 0, math.radians(-150))
    if night:  # a distant street lamp so the body is not a black cut-out
        lamp = bpy.data.lights.new('street', 'POINT'); lamp.energy = 900; lamp.color = (1.0, .72, .42); lamp.shadow_soft_size = .3
        lo = bpy.data.objects.new('street', lamp); sc.collection.objects.link(lo); lo.location = (-7, 3, 6.5)
    bpy.ops.mesh.primitive_plane_add(size=80)
    g = bpy.context.object
    gm = bpy.data.materials.new('ground'); gm.use_nodes = True
    gb = gm.node_tree.nodes['Principled BSDF']
    gb.inputs['Base Color'].default_value = (.10, .10, .11, 1) if night else (.34, .32, .30, 1)
    gb.inputs['Roughness'].default_value = .9
    g.data.materials.append(gm)


def main():
    kind = 'trolley_stop' if 'trolley_stop' in GLB.stem else 'trolley'
    for view in VIEWS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        night = view == 'night'
        bpy.ops.import_scene.gltf(filepath=str(GLB))
        for m in bpy.data.materials:
            if m.use_nodes and 'Principled BSDF' in m.node_tree.nodes:
                m.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value = 6.0 if night else 0.0
        setup(night)
        loc, tgt, lens = CAMS[kind][view]
        cd = bpy.data.cameras.new('cam'); cd.lens = lens
        cam = bpy.data.objects.new('cam', cd); bpy.context.scene.collection.objects.link(cam)
        cam.location = loc; look(cam, tgt); bpy.context.scene.camera = cam
        bpy.context.scene.render.filepath = f'{PREFIX}_{view}.png'
        bpy.ops.render.render(write_still=True)
        print('RENDERED', bpy.context.scene.render.filepath)


main()
