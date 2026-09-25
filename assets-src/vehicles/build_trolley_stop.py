"""Downtown trolley stop sign (Opus, 2026-09-25): navy post, flag blade TROLLEY STOP, route plate, lantern.

OCIO=assets-src/preview.ocio blender -b -P assets-src/vehicles/build_trolley_stop.py -- lod0|lod1
Shares the trolley atlas (trolley_*.png). Blender +Y (Godot -Z) faces the kerb/road.
Markers: sign (blade centre), light (lantern), board_point (where riders wait, kerb side).
"""
from pathlib import Path
import sys, math, json
import bpy
from mathutils import Vector
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import trolley_layout as L
import build_trolley as T
from opus_mesh import Acc, sw, by_normal, box, cyl, sphere, lathe

D = T.D
SEG = 16 if D else 6


def build():
    acc = Acc('trolley_stop')
    acc.add(cyl((0, 0, 0), (0, 0, .06), .20, SEG), sw('concrete'))
    base = [(0, .06), (.09, .06), (.09, .12), (.07, .16), (.075, .30), (.055, .36), (0, .36)] if D else [(0, .06), (.08, .06), (.06, .34), (0, .34)]
    acc.add(lathe(base, (0, 0, 0), 'Z', SEG), sw('navy'))
    acc.add(cyl((0, 0, .36), (0, 0, 2.62), .042, SEG), sw('navy'))
    if D:
        for z in (1.25, 1.95):
            acc.add(cyl((0, 0, z), (0, 0, z + .03), .052, SEG), sw('gold'))
    # lantern at the top: cap, glowing globe, finial
    acc.add(cyl((0, 0, 2.62), (0, 0, 2.66), .07, SEG), sw('navy'))
    acc.add(sphere((0, 0, 2.76), (.085, .085, .11), SEG, 8 if D else 4), sw('lamp'))
    acc.add(cyl((0, 0, 2.86), (0, 0, 2.90), .11, SEG, r2=.05), sw('navy'))
    acc.add(sphere((0, 0, 2.94), (.03, .03, .03), 8, 4), sw('brass'))
    # flag blade, double sided; back face mirrored so it reads correctly from both directions
    x0, x1, z0, z1, t = .08, .54, 2.05, 2.47, .022
    rect = L.PANELS['stop_blade']
    def rule(n, c):
        if abs(n.y) > .9:
            front = n.y > 0
            return ('pl', rect, lambda co, f=front: (((co.x - x0) / (x1 - x0)) if not f else 1 - (co.x - x0) / (x1 - x0), (co.z - z0) / (z1 - z0)))
        return ('sw', 'gold')
    acc.add(box(((x0 + x1) / 2, 0, (z0 + z1) / 2), (x1 - x0, t, z1 - z0)), rule, smooth=False)
    for z in (z0 + .05, z1 - .05):
        acc.add(box((.06, 0, z), (.07, .04, .03)), sw('navy'), smooth=False)
    # route plate on the road-facing side of the post
    px0, px1, pz0, pz1 = -.15, .15, 1.34, 1.70
    prect = L.PANELS['stop_info']
    def prule(n, c):
        if n.y > .9:
            return ('pl', prect, lambda co: (1 - (co.x - px0) / (px1 - px0), (co.z - pz0) / (pz1 - pz0)))
        return ('sw', 'navy')
    acc.add(box((0, .055, (pz0 + pz1) / 2), (px1 - px0, .015, pz1 - pz0)), prule, smooth=False)
    return acc


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = T.mat()
    acc = build()
    tris = acc.tris()
    acc.build(m)
    T.empty('sign', (.31, 0, 2.26))
    T.empty('light', (0, 0, 2.76))
    T.empty('board_point', (0, 1.2, 0))
    pts = [o.matrix_world @ v.co for o in bpy.context.scene.objects if o.type == 'MESH' for v in o.data.vertices]
    fr = T.empty('front_reference', (0, max(p.y for p in pts), 0)); fr['meaning'] = 'Blender +Y / Godot -Z visual extent'
    name = 'trolley_stop' if D else 'trolley_stop_lod1'
    print('COUNTS', tris)
    T.export(name, {'lod': 0 if D else 1, 'triangles': tris})


if __name__ == '__main__':
    main()
