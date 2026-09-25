"""Mice on Main: nine tiny cast-bronze mice (about 8 cm nose to tail tip), one glb, each a
separately named node mouse_1..mouse_9 at the origin with its own pose so the game can place
each at a Mice on Main spot along Main Street. Shared 512 px texture set, no LOD1.

Poses: 1 reading, 2 curled, 3 climbing a step, 4 peeking, 5 holding a leaf, 6 running,
7 sitting up, 8 sleeping, 9 perched (front paws on a ledge edge, peering over).

Run: OCIO=assets-src/preview.ocio blender -b --python-exit-code 1 -P assets-src/build_mice_on_main.py

Blender frame: Z up, +Y = the mouse's facing (Godot -Z). Each node's origin is its ground
contact point (for 9, the ledge edge under the mouse).
"""
from pathlib import Path
import sys, math, json
import numpy as np
from mathutils import Vector, Matrix
sys.path.insert(0, str(Path(__file__).resolve().parent))
import opus_batch2_kit as B
from opus_batch2_kit import Atlas, Painter, Kit, marker, P, K, mix, decimate_obj
import bpy, bmesh

NAME = 'mice_on_main'
OUT = P.OUT / 'props'
BRONZE = (72, 64, 47)
PATINA = (48, 72, 60)
POLISH = (132, 106, 68)
TARGET = 640

atlas = Atlas(512)
atlas.grid([('rub', 1.0, 'fit'), ('polish', .05), ('book', .03), ('leaf', .03)], x0=0, y0=0, cols=2, cell=256)
for r in atlas.regions.values():
    r['inset'] = 6

POSES = {
    1: 'reading', 2: 'curled', 3: 'climbing_step', 4: 'peeking', 5: 'holding_leaf',
    6: 'running', 7: 'sitting_up', 8: 'sleeping', 9: 'perched',
}
CONTACT = {
    1: 'flat ground', 2: 'flat ground', 3: 'at the foot of a step or curb; front paws rest 2.5 cm up and 3 cm ahead',
    4: 'flat ground at a corner or planter edge (peers forward and to its right)', 5: 'flat ground', 6: 'flat ground',
    7: 'flat ground', 8: 'flat ground', 9: 'ledge edge: origin on the edge line; the mouse sits just behind it (-Y) with its front paws on the edge, peering over (+Y)',
}


# ----------------------------------------------------------------------------- painting
def pat_bronze(polish=False):
    def f(p, name, u, v, base, height, rough, occ):
        sh = u.shape
        coarse = (p.blobs(*sh, 18) + 1) / 2
        pat = np.clip((coarse - .45) * 2.6, 0, .6) * (.15 if polish else 1)
        base[:] = base * (1 - pat[..., None]) + np.array(PATINA, np.float32) * pat[..., None]
        fine = p.blobs(*sh, 2.0)
        base *= (1 + fine[..., None] * .04)
        height += fine * .5 + coarse * .6
        rough[:] = (95 + coarse * 20) if polish else (130 + coarse * 35)
    return f


def pat_rub(p, name, u, v, base, height, rough, occ):
    """u: 0 = cast bronze, 1 = rubbed bright by passers-by; v: 0 = clean, 1 = green patina (low, sheltered parts)."""
    sh = u.shape
    w = np.clip((u - .3) / .55, 0, 1) ** 1.2
    pat = np.clip(v * .75, 0, .75) * (1 - w)
    col = np.array(BRONZE, np.float32) * (1 - w[..., None]) + np.array(POLISH, np.float32) * w[..., None]
    base[:] = col * (1 - pat[..., None]) + np.array(PATINA, np.float32) * pat[..., None]
    fine = p.blobs(*sh, 2.0)
    base *= (1 + fine[..., None] * .008)
    height += fine * .15
    rough[:] = 140 - w * 60 + v * 20


def pat_book(p, name, u, v, base, height, rough, occ):
    pat_bronze()(p, name, u, v, base, height, rough, occ)
    lines = (np.mod(v * 30, 1) < .18) & (u > .1) & (u < .9)
    mix(base, lines.astype(np.float32), (40, 36, 28), .5)
    height -= lines * 1.0


def pat_leaf(p, name, u, v, base, height, rough, occ):
    pat_bronze()(p, name, u, v, base, height, rough, occ)
    vein = (np.abs(u - .5) < .012) | (np.abs(np.mod((v - np.abs(u - .5) * .8) * 6, 1) - .5) < .04)
    height += vein * 2.5
    mix(base, vein.astype(np.float32), (96, 84, 58), .6)


def paint():
    p = Painter(atlas, seed=2010)
    p.paint('rub', BRONZE, vary=0, pattern=pat_rub, rough=.55, metal=.94, normal=.6)
    p.paint('polish', POLISH, vary=.05, pattern=pat_bronze(True), rough=.35, metal=.96, normal=.4)
    p.paint('book', (80, 70, 50), vary=.03, pattern=pat_book, rough=.5, metal=.94, normal=.6)
    p.paint('leaf', (76, 70, 48), vary=.03, pattern=pat_leaf, rough=.5, metal=.94, normal=.8)
    p.save(OUT, NAME, emissive=False)


# ----------------------------------------------------------------------------- mouse
def R(axis, a):
    return Matrix.Rotation(a, 4, axis)


def mouse(F, c, pitch=0.0, yaw=0.0, roll=0.0, body=(.0125, .022, .0125), head_pitch=0.0, head_yaw=0.0,
          head_roll=0.0, eyes=True, front=None, rear=None, tail=None, ears_back=0.0, head_off=(0, .021, .006)):
    """Mouse on all fours in its own frame, posed by the body pitch/yaw; paws and tail in world coords."""
    c = Vector(c)
    M = R('Z', yaw) @ R('X', pitch) @ R('Y', roll)
    F.ell(c, body, rot=M.to_3x3().to_quaternion(), seg=18, rings=12)
    for s in (-1, 1):   # haunches
        F.ell(c + (M @ Vector((s * .0075, -.011, -.002))), (.0075, .011, .009), rot=M.to_3x3().to_quaternion(), seg=12, rings=8)
    F.ell(c + (M @ Vector((0, .012, .0))), (.0105, .012, .0105), rot=M.to_3x3().to_quaternion(), seg=14, rings=8)   # shoulders
    h = c + M @ Vector(head_off)
    Mh = M @ R('Z', head_yaw) @ R('X', head_pitch) @ R('Y', head_roll)
    q = Mh.to_3x3().to_quaternion()
    F.ell(h, (.0098, .0115, .0088), rot=q, seg=16, rings=10)
    F.cap(h + Mh @ Vector((0, .006, -.001)), h + Mh @ Vector((0, .0175, -.0035)), .0058, .0026, seg=12)
    F.ball(h + Mh @ Vector((0, .0185, -.0036)), .0026, seg=10, rings=6)
    for s in (-1, 1):
        ear = h + Mh @ Vector((s * .0072, -.003 - ears_back * .003, .0078))
        Me = Mh @ R('Y', s * .35) @ R('X', -.35 - ears_back)
        F.ell(ear, (.0072, .0021, .0074), rot=Me.to_3x3().to_quaternion(), seg=14, rings=8)
        if eyes:
            F.ball(h + Mh @ Vector((s * .0056, .0072, .003)), .0023, seg=8, rings=6)
        else:
            F.ell(h + Mh @ Vector((s * .0052, .0070, .0026)), (.0018, .0008, .0006), rot=q, seg=8, rings=4)
        # whisker pads
        F.ball(h + Mh @ Vector((s * .0025, .0135, -.0035)), .0021, seg=8, rings=6)
    front = front if front is not None else [c + M @ Vector((s * .006, .018, -.0115)) for s in (-1, 1)]
    rear = rear if rear is not None else [c + M @ Vector((s * .009, -.012, -.0115)) for s in (-1, 1)]
    for i, p in enumerate(front):
        s = -1 if i == 0 else 1
        sh = c + M @ Vector((s * .006, .014, -.004))
        F.cap(sh, p, .0028, .0019, seg=8)
        F.ell(p, (.0022, .003, .0014), rot=q if False else M.to_3x3().to_quaternion(), seg=8, rings=5)
    for i, p in enumerate(rear):
        s = -1 if i == 0 else 1
        hip = c + M @ Vector((s * .008, -.012, -.003))
        F.cap(hip, p, .0034, .0022, seg=8)
        F.ell(p + M @ Vector((0, .003, 0)), (.0024, .0055, .0015), rot=R('Z', yaw).to_3x3().to_quaternion(), seg=8, rings=5)
    if tail:
        pts = [c + M @ Vector((0, -.024, -.002))] + [Vector(t) for t in tail]
        n = len(pts) - 1
        for i in range(n):
            r1 = .0026 - .0012 * i / n
            r2 = .0026 - .0012 * (i + 1) / n
            F.cap(pts[i], pts[i + 1], r1, r2, seg=8)
    F.heads.append(h.copy())
    return h, Mh


def tail_arc(start, center, radius, a0, a1, z, n=8):
    return [Vector((center[0] + radius * math.cos(a0 + (a1 - a0) * k / n), center[1] + radius * math.sin(a0 + (a1 - a0) * k / n), z)) for k in range(1, n + 1)]


def build_mouse(i, kit):
    F = B.Body((0, 0, 0))
    F.heads = []
    extra = []    # (bmesh-part builder) for book / leaf
    if i == 1:    # reading: sitting up, open book in the front paws, head bowed
        c = (0, 0, .021)
        book_c = Vector((0, .02, .024))
        mouse(F, c, pitch=1.15, body=(.012, .02, .0125), head_pitch=-.75, head_off=(0, .019, .004),
              front=[book_c + Vector((-.009, -.004, -.004)), book_c + Vector((.009, -.004, -.004))],
              rear=[Vector((-.009, .008, .0015)), Vector((.009, .008, .0015))],
              tail=[(0, -.02, .002), (.012, -.028, .0015), (.024, -.022, .0015), (.03, -.01, .0015)])
        extra.append(('book', book_c))
    elif i == 2:  # curled: nose tucked to the tail, round back
        c = (0, 0, .0115)
        mouse(F, c, pitch=0, yaw=0, body=(.016, .019, .0115), head_pitch=-.35, head_yaw=2.2, head_off=(.006, .014, .0),
              eyes=False, ears_back=.5,
              front=[Vector((-.004, .012, .0015)), Vector((.006, .016, .0015))],
              rear=[Vector((-.011, -.006, .0015)), Vector((.011, -.004, .0015))],
              tail=tail_arc(None, (0, 0), .02, -1.6, -1.6 + 3.9, .0022, n=9))
    elif i == 3:  # climbing a step: rear paws on the ground, front paws up on the step
        c = (0, .004, .02)
        mouse(F, c, pitch=.75, body=(.012, .022, .012), head_pitch=-.2,
              front=[Vector((-.006, .03, .026)), Vector((.007, .031, .026))],
              rear=[Vector((-.009, -.01, .0015)), Vector((.009, -.008, .0015))],
              tail=[(0, -.03, .004), (-.004, -.042, .0018), (-.014, -.05, .0016), (-.022, -.052, .0016)])
    elif i == 4:  # peeking: low crouch, head raised and turned, one paw lifted
        c = (0, 0, .0105)
        mouse(F, c, pitch=.08, body=(.012, .023, .0105), head_pitch=.45, head_yaw=-.55, head_off=(0, .022, .008),
              front=[Vector((-.007, .021, .0015)), Vector((.007, .023, .009))],
              rear=[Vector((-.009, -.012, .0015)), Vector((.009, -.012, .0015))],
              tail=[(0, -.036, .002), (.008, -.046, .0016), (.018, -.05, .0016), (.028, -.048, .0016)])
    elif i == 5:  # holding a leaf overhead like an umbrella
        c = (0, 0, .021)
        mouse(F, c, pitch=1.2, body=(.012, .02, .0125), head_pitch=-1.05, head_off=(0, .019, .005),
              front=[Vector((-.005, .014, .03)), Vector((.011, .012, .05))],
              rear=[Vector((-.009, .007, .0015)), Vector((.009, .007, .0015))],
              tail=[(0, -.02, .002), (-.012, -.026, .0015), (-.022, -.018, .0015), (-.026, -.006, .0015)])
        extra.append(('leaf', Vector((.011, .012, .064))))
    elif i == 6:  # running: stretched, legs reaching, tail streaming
        c = (0, 0, .0135)
        mouse(F, c, pitch=-.05, body=(.0115, .026, .0115), head_pitch=.05, head_off=(0, .024, .005),
              front=[Vector((-.006, .036, .0015)), Vector((.007, .026, .007))],
              rear=[Vector((-.008, -.024, .007)), Vector((.009, -.012, .0015))],
              tail=[(0, -.036, .007), (.003, -.048, .01), (.0, -.06, .011), (-.004, -.07, .009)])
    elif i == 7:  # sitting up, paws at the chest, looking around
        c = (0, 0, .022)
        mouse(F, c, pitch=1.35, body=(.012, .02, .0125), head_pitch=-1.2, head_yaw=.45, head_off=(0, .02, .004),
              front=[Vector((-.004, .01, .03)), Vector((.004, .01, .03))],
              rear=[Vector((-.009, .006, .0015)), Vector((.009, .006, .0015))],
              tail=[(0, -.018, .002), (.01, -.026, .0015), (.02, -.03, .0015), (.03, -.028, .0015)])
    elif i == 8:  # sleeping: flat on its belly, chin on its paws, eyes shut
        c = (0, 0, .009)
        mouse(F, c, pitch=-.03, body=(.0135, .024, .009), head_pitch=-.25, head_off=(0, .021, .002), eyes=False,
              front=[Vector((-.005, .03, .0015)), Vector((.005, .03, .0015))],
              rear=[Vector((-.012, -.01, .0015)), Vector((.012, -.012, .0015))],
              tail=[(.004, -.034, .0016), (.016, -.036, .0016), (.022, -.026, .0016), (.022, -.012, .0016)])
    elif i == 9:  # perched on a ledge, tail hanging over the edge
        c = (0, -.012, .014)
        mouse(F, c, pitch=.55, body=(.012, .02, .012), head_pitch=-.4, head_off=(0, .02, .005),
              front=[Vector((-.004, -.001, .0015)), Vector((.004, -.001, .0015))],
              rear=[Vector((-.009, -.018, .0015)), Vector((.009, -.018, .0015))],
              tail=[(.004, -.028, .006), (.012, -.03, .004), (.016, -.024, .003)])
    obj = F.realise(f'mouse_{i}', kit.material, voxel=.00085, smooth_iters=3, smooth_factor=.5)
    add = bmesh.new()
    for kind, pc in extra:
        tmp = bmesh.new()
        if kind == 'book':
            for s in (-1, 1):   # two open pages in a shallow V plus a spine
                bmesh.ops.create_cube(tmp, size=1.0)
                m = (Matrix.Translation(pc + Vector((s * .0062, .002, .0))) @ R('Y', s * .28) @ R('X', -.55)
                     @ Matrix.Diagonal((.012, .016, .0014, 1)))
                bmesh.ops.transform(tmp, matrix=m, verts=[v for v in tmp.verts if not v.tag])
                for v in tmp.verts:
                    v.tag = True
        else:
            # leaf: curved blade on a stem
            n, m_ = 7, 5
            for layer, dz in ((0, 0.0), (1, -.0012)):
                verts = []
                for a in range(n + 1):
                    t = a / n
                    row = []
                    for b in range(m_ + 1):
                        sidx = b / m_ * 2 - 1
                        w = .0015 + .015 * math.sin(math.pi * t) ** .8
                        x = sidx * w
                        y = (t - .5) * .044
                        z = .006 * (1 - sidx * sidx) - .004 * (t - .5) ** 2 * 4 + dz
                        row.append(tmp.verts.new(pc + Vector((x, y, z))))
                    verts.append(row)
                for a in range(n):
                    for b in range(m_):
                        q = [verts[a][b], verts[a][b + 1], verts[a + 1][b + 1], verts[a + 1][b]]
                        tmp.faces.new(q if layer == 0 else list(reversed(q)))
            stem = bmesh.ops.create_cone(tmp, cap_ends=True, segments=6, radius1=.0008, radius2=.0008, depth=.012)
            bmesh.ops.transform(tmp, matrix=Matrix.Translation(pc + Vector((0, 0, -.0075))), verts=stem['verts'])
        me = bpy.data.meshes.new('_x')
        tmp.to_mesh(me)
        tmp.free()
        add.from_mesh(me)
        bpy.data.meshes.remove(me)
    # decimate the cast body, then append the crisp book/leaf geometry
    extra_tris = sum(len(f.verts) - 2 for f in add.faces)
    decimate_obj(obj, TARGET - extra_tris)
    extra_region = extra[0][0] if extra else None
    if extra:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        me = bpy.data.meshes.new('_y')
        add.to_mesh(me)
        n0 = len(bm.faces)
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        bm.faces.ensure_lookup_table()
        tag = bm.faces.layers.int.new('extra')
        for f in bm.faces[n0:]:
            f[tag] = 1
        bm.to_mesh(obj.data)
        bm.free()
    add.free()
    uv_mouse(obj, extra_region, F.heads[0])
    return obj


def uv_mouse(obj, extra_region, head):
    me = obj.data
    uvl = me.uv_layers.get('UVMap') or me.uv_layers.new(name='UVMap')
    tag = me.attributes.get('extra')
    crown = head + Vector((0, 0, .009))
    for poly in me.polygons:
        is_extra = tag is not None and tag.data[poly.index].value == 1
        n = poly.normal
        if is_extra:
            r = atlas.regions[extra_region]
            s = r['scale']
            ax = max(range(3), key=lambda k: abs(n[k]))
            for li in poly.loop_indices:
                p = me.vertices[me.loops[li].vertex_index].co
                uu, vv = ((p.y, p.z) if ax == 0 else (p.x, p.z) if ax == 1 else (p.x, p.y))
                uvl.data[li].uv = atlas.uv(extra_region, .5 + uu / s * .45, .5 + vv / s * .45)
        else:
            for li in poly.loop_indices:
                p = me.vertices[me.loops[li].vertex_index].co
                # rubbed amount: smooth falloff from the crown of the head (between the ears) and the nose
                w = max(0.0, 1 - (p - crown).length / .013)
                w = w * w * (3 - 2 * w)
                vv = min(max(.75 - p.z / .045, .05), .95)
                uvl.data[li].uv = atlas.uv('rub', .05 + .9 * w, vv)
        poly.use_smooth = True
    if tag is not None:
        me.attributes.remove(tag)


def build():
    P.reset()
    kit = Kit(atlas, NAME, OUT)
    tris = {}
    for i in range(1, 10):
        o = build_mouse(i, kit)
        o['pose'] = POSES[i]
        o['contact'] = CONTACT[i]
        o.data.calc_loop_triangles()
        tris[f'mouse_{i}'] = len(o.data.loop_triangles)
        print('MOUSE_TRIS', o.name, POSES[i], tris[o.name])
    meta = {
        'family': 'downtown bronze heroes', 'lod': 0,
        'representation': ('Original modeled studies of small bronze mice in nine poses, inspired by the Mice on Main '
                           'public-art hunt; not scans or reproductions of the installed sculptures.'),
        'materials': 'Original procedural cast bronze with patina (bronze_atlas colours) and rubbed-bright heads.',
        'size_m': 'about 0.08 nose to tail tip (body about 0.05)',
        'nodes': {f'mouse_{i}': {'pose': POSES[i], 'contact': CONTACT[i], 'triangles': tris[f'mouse_{i}']} for i in range(1, 10)},
        'origin': 'Every mouse node sits at the glb origin: its ground contact point; +Y (Godot -Z) is where it faces.',
        'placement': ('Instance one node per Mice on Main spot along Main Street (Hyatt to the Westin Poinsett, per the '
                      'hunt); hide the other eight. No per-spot coordinates are asserted here.'),
        'collision': 'None (too small to collide).',
        'double_sided': True,
        'lod1': None,
    }
    return P.export('props', NAME, meta, texture_stem=NAME)


if __name__ == '__main__':
    paint()
    rep = build()
    B.write_props_catalog(B.props_catalog_entry(NAME, [rep]))
    print('MICE_DONE', rep['triangles'])
