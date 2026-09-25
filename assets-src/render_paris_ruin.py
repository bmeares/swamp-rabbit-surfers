"""Cycles CPU evidence renders of the delivered Paris Mountain fire tower ruin GLBs.

OCIO=assets-src/preview.ocio blender -b --python-exit-code 1 -P assets-src/render_paris_ruin.py -- [view ...]
Views: day front detail dusk vista sign lod1. Ground, forest and haze are preview-only context.
"""
from pathlib import Path
import sys, math, random
import bpy
from mathutils import Vector
sys.path.insert(0, str(Path(__file__).resolve().parent))
import render_furman_bell_tower as R
from render_furman_bell_tower import P, flat_mat, srgb, camera, lighting, render, setup, RENDERS

NAME = 'paris_mountain_fire_tower_ruin'


def context():
    ground = flat_mat('forest_floor', srgb((96, 84, 60)), rough=.97)
    import bmesh
    bm = bmesh.new()
    # summit plateau, then the slope falls away to the front (+Y) and sides
    N = 120
    grid = {}
    for i in range(N + 1):
        for j in range(N + 1):
            x = -120 + 240 * i / N
            y = -120 + 240 * j / N
            r = math.hypot(x, y - 2)
            z = -.005 if r < 11 else -.005 - ((r - 11) ** 1.35) * .09 * (1.6 if y > 8 else 1.0)
            if y > 11:
                z = min(z, -.005 - (y - 11) * .75)
            grid[i, j] = bm.verts.new((x, y, z))
    for i in range(N):
        for j in range(N):
            bm.faces.new([grid[i, j], grid[i + 1, j], grid[i + 1, j + 1], grid[i, j + 1]])
    me = bpy.data.meshes.new('ground')
    bm.to_mesh(me)
    o = bpy.data.objects.new('ground', me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(ground)
    rnd = random.Random(11)
    pine = flat_mat('pine', srgb((46, 74, 52)), rough=.95)
    oak = flat_mat('oak', srgb((84, 104, 52)), rough=.95)
    trunk = flat_mat('trunk', srgb((74, 58, 44)))
    for k in range(70):
        a = rnd.uniform(0, math.tau)
        r = rnd.uniform(12, 38)
        x, y = r * math.cos(a), r * math.sin(a) + 2
        if (y > 6 and abs(x) < 16) or math.hypot(x + 7.5, y + 7) < 6 or math.hypot(x - 13, y + 12) < 6:
            continue       # keep the overlook and preview cameras open
        z = -.005 - ((max(r - 11, 0)) ** 1.35) * .09 * (1.6 if y > 8 else 1.0)
        h = rnd.uniform(10, 18)
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=.25, depth=h * .6, location=(x, y, z + h * .3))
        bpy.context.object.data.materials.append(trunk)
        if k % 2:
            bpy.ops.mesh.primitive_cone_add(vertices=7, radius1=h * .22, depth=h * .7, location=(x, y, z + h * .62))
            bpy.context.object.data.materials.append(pine)
        else:
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=h * .28, location=(x, y, z + h * .7))
            bpy.context.object.data.materials.append(oak)
        bpy.ops.object.shade_flat()
    # layered blue haze ridges far to the front (atmospheric perspective) and a hint of downtown
    for k, (d, top, c) in enumerate([(300, -70, (104, 128, 150)), (520, -45, (138, 158, 178)), (900, -30, (168, 184, 198))]):
        bpy.ops.mesh.primitive_plane_add(size=1, location=(0, d, top - 300))
        pl = bpy.context.object
        pl.rotation_euler = (math.radians(90), 0, 0)
        pl.scale = (3000, 600, 1)
        for vtx in pl.data.vertices:
            if vtx.co.y > 0:
                vtx.co.y += .02 * math.sin(vtx.co.x * 9 + k)
        pl.data.materials.append(flat_mat(f'haze{k}', srgb(c), rough=1))
    city = flat_mat('city', srgb((150, 166, 184)), rough=1)
    rnd2 = random.Random(5)
    for k in range(14):
        w = rnd2.uniform(8, 20)
        h = rnd2.uniform(15, 60) if k % 4 else rnd2.uniform(60, 95)
        bpy.ops.mesh.primitive_cube_add(size=1, location=(-70 + k * 11 + rnd2.uniform(-3, 3), 890, -30 + h / 2 - 20))
        o = bpy.context.object
        o.scale = (w, 10, h)
        o.data.materials.append(city)


VIEWS = {
    'day': dict(loc=(13, -12, 7.5), target=(0, 1, .9), lens=30),
    'front': dict(loc=(0, 17, 3.2), target=(0, 0, 1.0), lens=32),
    'detail': dict(loc=(-4.6, -5.4, 2.4), target=(-2.4, -2.4, 1.3), lens=32),
    'dusk': dict(loc=(-7.5, -7.0, 3.6), target=(0, 2, 1.0), lens=28),
    'vista': dict(loc=(.4, 8.4, 2.4), target=(.4, 60, -9), lens=24),
    'sign': dict(loc=(3.2, -7.2, 1.5), target=(3.6, -5.2, .9), lens=40),
    'lod1': dict(loc=(13, -12, 7.5), target=(0, 1, .9), lens=30),
}


def view(v):
    setup(NAME, NAME, night=False, low=v == 'lod1')
    context()
    if v == 'dusk':
        lighting(sun_elev=5, sun_az=250, sky=(.42, .48, .70), horizon=(1.0, .62, .40))
    else:
        lighting(sun_elev=16, sun_az=220)
    c = VIEWS[v]
    camera(c['loc'], c['target'], c['lens'])
    render(RENDERS / f'{NAME}_{v}.png')


if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ['day', 'front', 'detail', 'dusk']
    for v in args:
        view(v)
