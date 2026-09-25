"""Swamp Rabbit Surfers app icon: a photoreal running swamp rabbit (Sylvilagus aquaticus).

Headless Blender 5.2 (Cycles CPU).  Builds everything procedurally:
  * body: metaball blockout in a full-stretch bound pose -> voxel remesh -> smooth
  * colour/fur maps painted per vertex from the anatomy (agouti back, rufous nape
    and legs, cream belly, white tail, pale eye ring, dark ear tips)
  * fur: ~1.5M hair curves generated in numpy (combed along a flow field, lifted,
    drooping, per-hair jitter), Principled Hair (Chiang) with agouti banding
  * ears (cupped shells, pink translucent inner skin), glossy eyes, nose, whiskers
  * trail-green radial backdrop, soft green ground patch with cast shadow

Usage (from repo root):
  OCIO=assets-src/preview.ocio blender -b -P assets-src/icon/make_rabbit_icon.py -- MODE OUT.png
  MODE = clay | preview | final   (final also saves assets-src/icon/rabbit_icon.blend)
"""
import bpy, math, os, sys, time
import numpy as np
from mathutils import Vector, Matrix, Quaternion
from mathutils.bvhtree import BVHTree

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
MODE = ARGS[0] if ARGS else 'final'
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(ARGS[1]) if len(ARGS) > 1 else os.path.join(HERE, 'rabbit_render.png')
K = 0.575  # visible radius / metaball radius (stiffness 2, threshold 0.6)
RNG = np.random.default_rng(7)
T0 = time.time()


def log(*a):
    print(f'[rabbit {time.time() - T0:6.1f}s]', *a, flush=True)


def srgb(*c):
    c = np.array(c, float) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def nrmz(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


# ----------------------------------------------------------------------------
# Anatomy (metres; +X forward, +Z up, camera side is -Y).  Sizes are SKIN, fur adds ~1-2 cm.
# ----------------------------------------------------------------------------
ELL = [  # name, group, centre, semi-axes, euler (deg)
    ('haunch', 'body', (-0.102, 0.0, 0.176), (0.078, 0.059, 0.068), (0, -10, 0)),
    ('torso', 'body', (-0.018, 0.0, 0.166), (0.090, 0.045, 0.050), (0, 2, 0)),
    ('chest', 'body', (0.060, 0.0, 0.152), (0.056, 0.043, 0.058), (0, 22, 0)),
    ('neck', 'body', (0.118, 0.0, 0.178), (0.040, 0.033, 0.040), (0, -30, 0)),
    ('head', 'head', (0.163, 0.0, 0.207), (0.051, 0.036, 0.044), (0, 12, 0)),
    ('muzzle', 'muzzle', (0.199, 0.0, 0.190), (0.025, 0.022, 0.023), (0, 24, 0)),
    ('padL', 'muzzle', (0.207, -0.010, 0.183), (0.012, 0.010, 0.010), (0, 10, 0)),
    ('padR', 'muzzle', (0.207, 0.010, 0.183), (0.012, 0.010, 0.010), (0, 10, 0)),
    ('bridge', 'muzzle', (0.192, 0.0, 0.203), (0.030, 0.014, 0.012), (0, 28, 0)),
    ('cheekL', 'cheek', (0.172, -0.021, 0.192), (0.026, 0.017, 0.023), (0, 12, 0)),
    ('cheekR', 'cheek', (0.172, 0.021, 0.192), (0.026, 0.017, 0.023), (0, 12, 0)),
    ('thighL', 'thigh', (-0.112, -0.036, 0.152), (0.052, 0.024, 0.052), (0, 32, 0)),
    ('thighR', 'thigh', (-0.108, 0.036, 0.157), (0.052, 0.024, 0.052), (0, 32, 0)),
    ('tail', 'tail', (-0.176, 0.0, 0.212), (0.02, 0.019, 0.021), (0, 0, 0)),
]
CHAINS = [  # name, group, [(x, y, z, r), ...] proximal -> distal
    ('hindL', 'hind', [(-0.110, -0.040, 0.145, 0.028), (-0.152, -0.044, 0.097, 0.018),
                       (-0.222, -0.044, 0.090, 0.0108)]),
    ('hindR', 'hind', [(-0.105, 0.040, 0.150, 0.028), (-0.143, 0.045, 0.104, 0.018),
                       (-0.212, 0.047, 0.101, 0.0108)]),
    # upper arm -> elbow -> thin forearm -> narrow wrist -> paw curling down (far leg ~12% thinner)
    ('foreL', 'fore', [(0.062, -0.030, 0.134, 0.0172), (0.084, -0.033, 0.094, 0.0100),
                       (0.118, -0.031, 0.080, 0.0074), (0.148, -0.030, 0.069, 0.0050),
                       (0.166, -0.029, 0.059, 0.0070), (0.175, -0.028, 0.051, 0.0060)]),
    ('foreR', 'fore', [(0.060, 0.030, 0.138, 0.0152), (0.090, 0.033, 0.104, 0.0088),
                       (0.125, 0.032, 0.094, 0.0065), (0.158, 0.032, 0.084, 0.0044),
                       (0.178, 0.030, 0.076, 0.0062), (0.189, 0.029, 0.068, 0.0053)]),
]
# long hind feet (heel -> toe tip), soles facing up/back: narrow flattened ellipsoids
FEET = [('footL', (-0.224, -0.044, 0.091), (-0.322, -0.040, 0.128), 0.0125, 0.0092),
        ('footR', (-0.214, 0.047, 0.102), (-0.307, 0.044, 0.150), 0.0125, 0.0092)]


def _bumps():
    """Elbow points, toes (short capsules, grooves carved by negative balls) on the fore paws,
    heels and toe rows on the hind feet.  Entries: name, group, centre, radius, fur flow, extra
    where extra is None (ball), ('cap', p0, p1) or ('neg',)."""
    out = []
    Y = np.array([0, 1.0, 0])
    def toes(prefix, grp, tip, d, down, n_r, spacing, length, curl, Y=Y):
        dcurl = d * np.cos(curl) + down * np.sin(curl)
        Y = Y - (Y @ dcurl) * dcurl; Y = Y / np.linalg.norm(Y)
        for k, o in enumerate((-1.5, -0.5, 0.5, 1.5)):
            p0 = tip - d * n_r * 0.6 + Y * o * spacing
            p1 = p0 + dcurl * (length - 0.0012 * abs(o))
            out.append((f'{prefix}_toe{k}', grp, (p0 + p1) / 2, n_r, dcurl, ('cap', p0, p1)))
        for k, o in enumerate((-1.0, 0.0, 1.0)):
            c = tip + dcurl * (length * 0.95) + Y * o * spacing + down * n_r * 0.1
            out.append((f'{prefix}_groove{k}', grp, c, n_r * 1.05, dcurl, ('neg',)))
    for name, grp, pts in CHAINS:
        if grp != 'fore':
            continue
        p = [np.array(q[:3]) for q in pts]
        sc = pts[1][3] / 0.0100
        out.append((name + '_elbow', 'fore', p[1] + np.array([-0.005, 0, -0.002]), 0.0082 * sc, np.array([0.3, 0, -1.0]), None))
        d = (p[5] - p[4]) / np.linalg.norm(p[5] - p[4])
        down = np.array([0, 0, 1.0]) - d * d[2]; down /= np.linalg.norm(down)
        # paws slightly pronated so the toe row faces the low three-quarter camera
        cam = np.array([0.8, -1.0, 0.08]); spread = np.cross(cam, d); spread /= np.linalg.norm(spread)
        spread = spread * np.sign(spread[1] or 1)
        toes(name, 'fore', p[5], d, -down, 0.0027 * sc, 0.0044 * sc, 0.0070 * sc, math.radians(30),
             Y=(Y + spread) / np.linalg.norm(Y + spread))
    for name, h, tp, wy, hz in FEET:
        h, tp = np.array(h), np.array(tp)
        d = (tp - h) / np.linalg.norm(tp - h)
        up = np.cross(d, Y); up = up / np.linalg.norm(up) * np.sign(up[2] or 1)
        out.append((name + '_heel', 'hind', h + up * 0.0065 - d * 0.006, 0.0105, d, None))
        toes(name, 'hind', tp, d, up, 0.0040, 0.0066, 0.0110, math.radians(12))
    return out


EAR_BASE = [(0.150, -0.016, 0.236), (0.150, 0.016, 0.236)]
EAR_AXIS = [(-0.62, -0.34, 0.71), (-0.42, 0.38, 0.82)]
EAR_OPEN = [(0.10, -1.0, 0.15), (0.10, 1.0, 0.15)]
EAR_LEN, EAR_W = 0.086, 0.031
EYE_R = 0.0095
BUMPS = _bumps()
FUR_GAIN = 0.54
GRAVITY = 0.35  # long fur sags slightly  # Direct-coloured fur multiple-scatters brighter than its input


def euler_mat(deg):
    from mathutils import Euler
    return np.array(Euler([math.radians(d) for d in deg], 'XYZ').to_matrix())


# ----------------------------------------------------------------------------
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def link(obj):
    bpy.context.scene.collection.objects.link(obj)
    return obj


def mesh_from(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    return bpy.data.meshes.new_from_object(obj.evaluated_get(dg))


def foot_quat(h, tp):
    d = (Vector(tp) - Vector(h)).normalized()
    return d.to_track_quat('X', 'Z')


def build_body():
    mb = bpy.data.metaballs.new('rabbit_mb')
    mb.resolution = mb.render_resolution = 0.0017
    mb.threshold = 0.6
    for name, grp, c, semi, rot in ELL:
        e = mb.elements.new()
        e.type = 'ELLIPSOID'
        R = max(semi) / K
        e.co = c
        e.radius = R
        e.size_x, e.size_y, e.size_z = [s / (K * R) for s in semi]
        from mathutils import Euler
        e.rotation = Euler([math.radians(d) for d in rot], 'XYZ').to_quaternion()
        e.stiffness = 2.0
    for name, h, tp, wy, hz in FEET:
        e = mb.elements.new()
        e.type = 'ELLIPSOID'
        h, tp = Vector(h), Vector(tp)
        semi = ((tp - h).length / 2 + 0.003, wy, hz)
        R = max(semi) / K
        e.co = (h + tp) / 2
        e.radius = R
        e.size_x, e.size_y, e.size_z = [v / (K * R) for v in semi]
        e.rotation = foot_quat(h, tp)
        e.stiffness = 2.0
    for name, grp, c, r, fl, ex in BUMPS:
        e = mb.elements.new()
        e.type = 'BALL'
        e.co = tuple(c)
        e.radius = r / K
        e.stiffness = 2.0
        if ex and ex[0] == 'cap':
            q0, q1 = Vector(ex[1]), Vector(ex[2])
            e.type = 'CAPSULE'
            e.size_x = (q1 - q0).length / 2
            e.rotation = (q1 - q0).to_track_quat('X', 'Z')
        elif ex and ex[0] == 'neg':
            e.use_negative = True
    for name, grp, pts in CHAINS:
        for (a, b) in zip(pts[:-1], pts[1:]):
            pa, pb = Vector(a[:3]), Vector(b[:3])
            n = max(3, int((pb - pa).length / 0.005))
            for i in range(n):
                t0, t1 = i / n, (i + 1) / n
                q0, q1 = pa.lerp(pb, t0), pa.lerp(pb, t1)
                r = (a[3] * (1 - (t0 + t1) / 2) + b[3] * (t0 + t1) / 2)
                e = mb.elements.new()
                e.type = 'CAPSULE'
                e.co = (q0 + q1) / 2
                e.radius = r / K
                e.size_x = (q1 - q0).length / 2
                e.rotation = (q1 - q0).to_track_quat('X', 'Z')
                e.stiffness = 2.0
    mbo = link(bpy.data.objects.new('rabbit_mb', mb))
    me = mesh_from(mbo)
    tmp = link(bpy.data.objects.new('tmp', me))
    rm = tmp.modifiers.new('rm', 'REMESH')
    rm.mode = 'VOXEL'
    rm.voxel_size = 0.0016
    sm = tmp.modifiers.new('sm', 'SMOOTH')
    sm.factor, sm.iterations = 0.5, 5
    me2 = mesh_from(tmp)
    bpy.data.objects.remove(tmp)
    bpy.data.objects.remove(mbo)
    body = link(bpy.data.objects.new('rabbit_body', me2))
    for p in me2.polygons:
        p.use_smooth = True
    log('body verts', len(me2.vertices))
    return body


def mesh_arrays(me):
    n = len(me.vertices)
    P = np.empty(n * 3, np.float32); me.vertices.foreach_get('co', P)
    N = np.empty(n * 3, np.float32); me.vertex_normals.foreach_get('vector', N)
    me.calc_loop_triangles()
    T = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get('vertices', T)
    return P.reshape(-1, 3).astype(np.float64), N.reshape(-1, 3).astype(np.float64), T.reshape(-1, 3)


def part_fields(P):
    """Distance of each vertex to every part surface, plus the distal flow of chains."""
    D, G, F = [], [], []
    for name, grp, c, semi, rot in ELL:
        R = euler_mat(rot)
        loc = (P - np.array(c)) @ R  # into local
        q = loc / np.array(semi)
        D.append((np.linalg.norm(q, axis=1) - 1.0) * min(semi))
        G.append(grp); F.append(None)
    for name, h, tp, wy, hz in FEET:
        R = np.array(foot_quat(h, tp).to_matrix())
        h, tp = np.array(h), np.array(tp)
        semi = (np.linalg.norm(tp - h) / 2 + 0.003, wy, hz)
        q = ((P - (h + tp) / 2) @ R) / np.array(semi)
        D.append((np.linalg.norm(q, axis=1) - 1.0) * min(semi))
        G.append('hind'); F.append(np.tile((tp - h) / np.linalg.norm(tp - h), (len(P), 1)))
    for name, grp, c, r, fl, ex in BUMPS:
        if ex and ex[0] == 'neg':
            continue
        D.append(np.linalg.norm(P - c, axis=1) - r)
        G.append(grp); F.append(np.tile(fl / np.linalg.norm(fl), (len(P), 1)))
    for name, grp, pts in CHAINS:
        best = np.full(len(P), 1e9); flow = np.zeros_like(P)
        for a, b in zip(pts[:-1], pts[1:]):
            pa, pb = np.array(a[:3]), np.array(b[:3])
            ab = pb - pa
            t = np.clip(((P - pa) @ ab) / (ab @ ab), 0, 1)
            d = np.linalg.norm(P - (pa + t[:, None] * ab), axis=1) - (a[3] * (1 - t) + b[3] * t)
            m = d < best
            best[m] = d[m]; flow[m] = ab / np.linalg.norm(ab)
        D.append(best); G.append(grp); F.append(flow)
    return np.array(D), G, F


def raycast_place(bvh, origin, target):
    o, t = Vector(origin), Vector(target)
    hit, nrm, idx, dist = bvh.ray_cast(o, (t - o).normalized())
    return np.array(hit), np.array(nrm)


def paint_body(body, eyes, nose_pt):
    me = body.data
    P, Nn, T = mesh_arrays(me)
    D, G, F = part_fields(P)
    dmin = D.min(0)
    W = np.exp(-(D - dmin) / 0.007)
    W /= W.sum(0)
    gw = {}
    for g in set(G):
        gw[g] = sum(W[i] for i in range(len(G)) if G[i] == g)
    x, y, z = P.T
    nz = Nn[:, 2]

    # --- flow directions
    flow = np.zeros_like(P)
    body_dir = nrmz(np.array([-1.0, 0.0, -0.12]))
    for i, g in enumerate(G):
        if F[i] is not None:
            f = F[i]
        elif g in ('body',):
            f = np.tile(body_dir, (len(P), 1))
            f = f + np.stack([0 * x, 0.25 * np.sign(y) * (nz < 0.5), -0.25 * (np.abs(y) > 0.02)], 1)
        elif g == 'head':
            f = np.tile(nrmz(np.array([-1.0, 0.0, 0.05])), (len(P), 1))
        elif g == 'cheek':
            f = np.tile(nrmz(np.array([-1.0, 0.0, -0.45])), (len(P), 1))
        elif g == 'muzzle':
            f = nrmz(P - nose_pt) + np.array([-0.6, 0, 0])
        elif g == 'thigh':
            f = np.tile(nrmz(np.array([-0.7, 0.0, -0.7])), (len(P), 1))
        elif g == 'tail':
            f = nrmz(P - np.array(ELL[-1][2])) + np.array([-0.3, 0, 0.3])
        flow += W[i][:, None] * nrmz(f)

    # --- colours (linear) and agouti strength
    grey_brown = srgb(158, 118, 76)
    col = np.tile(grey_brown, (len(P), 1))
    ag = np.ones(len(P))
    def put(mask, c, a):
        nonlocal col, ag
        mask = np.clip(mask, 0, 1)[:, None]
        col = col * (1 - mask) + np.array(c) * mask
        ag = ag * (1 - mask[:, 0]) + a * mask[:, 0]
    # back slightly darker along spine, sides warmer
    put(smooth(0.35, 0.95, nz) * gw['body'] * 0.75, srgb(118, 92, 66), 1.0)
    put(smooth(0.2, 0.8, nz) * smooth(-0.07, -0.12, x) * (gw['body'] + gw['thigh']) * 0.6, srgb(132, 116, 98), 1.0)
    put(smooth(0.6, -0.2, nz) * gw['body'] * 0.45, srgb(172, 132, 88), 0.9)
    # thighs: grey-brown with warm tone
    put(gw['thigh'] * 0.6, srgb(162, 120, 80), 0.9)
    # rufous nape
    dn = np.linalg.norm(P - np.array([0.122, 0.0, 0.212]), axis=1)
    put(np.exp(-(dn / 0.046) ** 2) * smooth(-0.5, 0.1, nz), srgb(192, 92, 36), 0.25)
    # legs rufous-cinnamon, hind feet paler buff
    put(gw['fore'] * smooth(0.115, 0.085, z) + gw['hind'] * 0.9, srgb(158, 102, 62), 0.6)
    put(gw['fore'] * smooth(0.062, 0.052, z) * 0.6, srgb(176, 142, 106), 0.35)
    foot = gw['hind'] * smooth(-0.20, -0.27, x)
    put(foot * 0.8, srgb(156, 116, 80), 0.55)
    put(foot * smooth(0.2, 0.7, nz) * 0.7, srgb(120, 92, 70), 0.5)
    # head: warmer brown, cheeks paler grey-buff, muzzle buff
    put(gw['head'] * 0.7, srgb(160, 116, 74), 1.0)
    put(gw['cheek'] * 0.8, srgb(166, 142, 112), 0.7)
    put(gw['muzzle'] * 0.8, srgb(160, 132, 100), 0.6)
    # cream belly, chest underside, inner legs; white chin/throat
    belly = smooth(-0.25, -0.7, nz) * (gw['body'] + gw['thigh'] * 0.6)
    put(belly * smooth(0.10, 0.04, x), srgb(226, 218, 200), 0.0)
    put(belly * smooth(0.02, 0.08, x), srgb(196, 172, 138), 0.25)
    chin = smooth(-0.35, -0.8, nz) * (gw['head'] + gw['cheek'] + gw['muzzle'] + gw['body'] * smooth(0.10, 0.13, x))
    put(chin, srgb(222, 212, 190), 0.05)
    # tail: white fluff, brown-grey crown on the front/top
    tail_top = smooth(0.1, 0.7, Nn[:, 0] * 0.6 + nz * 0.5)
    put(gw['tail'], srgb(240, 238, 232), 0.0)
    put(gw['tail'] * tail_top * 0.9, srgb(120, 102, 84), 0.9)
    # eye: dark rim then pale ring
    de = np.min([np.linalg.norm(P - e, axis=1) for e in eyes], axis=0) - EYE_R
    put(smooth(0.0072, 0.0025, de) * 0.85, srgb(214, 194, 160), 0.15)
    put(smooth(0.0025, 0.0008, de), srgb(40, 30, 24), 0.0)
    # nose pad dark pink
    dno = np.linalg.norm(P - nose_pt, axis=1)

    # --- fur length (m), lift (rad)
    L = (0.021 * gw['body'] + 0.008 * gw['head'] + 0.011 * gw['cheek'] + 0.005 * gw['muzzle']
         + 0.017 * gw['thigh'] + 0.0058 * gw['fore'] + 0.012 * gw['hind'] + 0.028 * gw['tail'])
    L = L * (1 + 0.12 * smooth(0.3, 0.9, nz) * gw['body'])  # longer along the spine
    L = L * (1 + 0.25 * smooth(-0.1, -0.5, nz) * gw['body'])  # soft belly fringe
    L = L * (1 - 0.35 * np.exp(-(dn / 0.03) ** 2))  # nape short
    L = np.where(de < 0.009, np.minimum(L, 0.0022 + 0.25 * np.maximum(de, 0)), L)
    L = np.minimum(L, 0.0015 + 0.5 * np.maximum(dno - 0.004, 0)) if True else L
    toes = np.zeros(len(P)); heel = np.zeros(len(P))
    for i, (name, grp, c, r, fl, ex) in enumerate(BUMPS):
        dd = np.linalg.norm(P - c, axis=1)
        if 'toe' in name:
            toes = np.maximum(toes, smooth(r * 2.6, r * 1.1, dd))
        if 'heel' in name:
            heel = np.maximum(heel, smooth(r * 2.0, r * 0.9, dd))
    L = L * (1 - 0.55 * toes) * (1 - 0.3 * heel)
    lift = (0.30 * gw['body'] + 0.22 * gw['head'] + 0.40 * gw['cheek'] + 0.15 * gw['muzzle']
            + 0.30 * gw['thigh'] + 0.22 * gw['fore'] + 0.46 * gw['hind'] + 1.0 * gw['tail'])
    dens = np.clip(0.014 / np.maximum(L, 1e-4), 0.6, 3.0)
    # fur parts between toes: thin the hairs in the grooves (where no single toe dominates)
    groove = np.zeros(len(P))
    tw = [smooth(r * 1.6, r * 0.8, np.linalg.norm(P - c, axis=1)) for (n_, g_, c, r, f_, x_) in BUMPS if 'toe' in n_]
    if tw:
        tw = np.sort(np.array(tw), axis=0)
        groove = np.clip(tw[-2] * 2.0, 0, 1)  # second-strongest toe also close => between two toes
    dens = dens * (1 - 0.45 * groove)
    dens = dens * smooth(0.0006, 0.0016, de) * smooth(0.0035, 0.006, dno)

    far_fore = gw['fore'] * smooth(0.0, 0.02, y) * smooth(0.13, 0.10, z)
    col = col * (1 - 0.2 * far_fore)[:, None]
    skin = col * (0.25 + 0.15 * (1 - ag))[:, None]
    skin = skin * (1 - 0.3 * groove)[:, None]
    skin = np.where((dno < 0.005)[:, None], srgb(92, 58, 54), skin)
    store(me, P, Nn, T, col, ag, L, lift, dens, flow, skin)
    return me


def store(me, P, Nn, T, col, ag, L, lift, dens, flow, skin):
    def fa(name, typ, dom, arr, key):
        a = me.attributes.get(name) or me.attributes.new(name, typ, dom)
        a.data.foreach_set(key, np.ascontiguousarray(arr, np.float32).ravel())
    fa('fur_col', 'FLOAT_COLOR', 'POINT', np.c_[col, np.ones(len(col))], 'color')
    fa('skin_col', 'FLOAT_COLOR', 'POINT', np.c_[skin, np.ones(len(col))], 'color')
    fa('agouti', 'FLOAT', 'POINT', ag, 'value')
    fa('fur_len', 'FLOAT', 'POINT', L, 'value')
    fa('fur_lift', 'FLOAT', 'POINT', lift, 'value')
    fa('fur_dens', 'FLOAT', 'POINT', dens, 'value')
    fa('fur_flow', 'FLOAT_VECTOR', 'POINT', flow, 'vector')
    me['_fur'] = True


def read_attr(me, name, width):
    a = me.attributes[name]
    key = {'FLOAT': 'value', 'FLOAT_VECTOR': 'vector', 'FLOAT_COLOR': 'color'}[a.data_type]
    arr = np.empty(len(a.data) * width, np.float32)
    a.data.foreach_get(key, arr)
    return arr.reshape(-1, width).astype(np.float64) if width > 1 else arr.astype(np.float64)


# ----------------------------------------------------------------------------
def build_ear(i):
    base, ax, op = np.array(EAR_BASE[i]), nrmz(np.array(EAR_AXIS[i])), np.array(EAR_OPEN[i], float)
    op = nrmz(op - (op @ ax) * ax)
    bw = np.cross(ax, op)
    nu, nv = 30, 14
    U = np.linspace(0, 1, nu)
    V = np.linspace(-1, 1, nv)
    uu, vv = np.meshgrid(U, V, indexing='ij')
    w = EAR_W * (0.55 + 0.45 * np.sin(np.pi * np.minimum(uu * 1.05, 1) ** 0.8)) * np.clip(1 - uu ** 5.0, 0, 1) ** 0.5 / 2
    cup = 0.55 * w * (1 - vv ** 2) * (1 - 0.6 * uu)
    bend = -op * 0.0 + np.array([0, 0, -1.0])
    bend = bend - (bend @ ax) * ax
    inner = (base + ax * (uu * EAR_LEN)[..., None] + bw * (vv * w)[..., None] - op * cup[..., None]
             + bend * (0.10 * EAR_LEN * uu ** 2)[..., None])
    thick = (0.0035 * (1 - uu) + 0.0012 * uu)
    outer = inner - op * thick[..., None] - op * (0.25 * w * (1 - vv ** 2))[..., None] * 0.3
    verts = np.concatenate([inner.reshape(-1, 3), outer.reshape(-1, 3)])
    idx = lambda s, a, b: s * nu * nv + a * nv + b
    faces, side = [], []
    for a in range(nu - 1):
        for b in range(nv - 1):
            faces.append([idx(0, a, b), idx(0, a + 1, b), idx(0, a + 1, b + 1), idx(0, a, b + 1)]); side.append(0)
            faces.append([idx(1, a, b), idx(1, a, b + 1), idx(1, a + 1, b + 1), idx(1, a + 1, b)]); side.append(1)
        for b in (0, nv - 1):
            q = [idx(0, a, b), idx(1, a, b), idx(1, a + 1, b), idx(0, a + 1, b)]
            faces.append(q if b == 0 else q[::-1]); side.append(2)
    me = bpy.data.meshes.new(f'ear_{i}')
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.validate()
    me.update()
    ob = link(bpy.data.objects.new(f'rabbit_ear_{i}', me))
    for p in me.polygons:
        p.use_smooth = True
    # make inner normals face the opening
    P, Nn, T = mesh_arrays(me)
    n = len(P)
    if (Nn[: nu * nv] @ op).mean() < 0:
        me.flip_normals()
        me.update()
        P, Nn, T = mesh_arrays(me)
    log('ear', i, 'inner.open', round(float((Nn[: nu * nv] @ op).mean()), 2))
    uflat = np.concatenate([uu.ravel(), uu.ravel()])
    vflat = np.concatenate([vv.ravel(), vv.ravel()])
    is_in = np.r_[np.ones(nu * nv), np.zeros(nu * nv)]
    rim = smooth(0.72, 0.98, np.abs(vflat))
    tip = smooth(0.72, 0.9, uflat)
    col = np.tile(srgb(124, 104, 82), (n, 1))
    col = col * (1 - rim[:, None] * 0.7) + srgb(40, 32, 26) * rim[:, None] * 0.7
    col = col * (1 - tip[:, None]) + srgb(28, 22, 18) * tip[:, None]
    fringe = is_in * smooth(0.55, 0.85, np.abs(vflat)) * (1 - tip)
    col = np.where(is_in[:, None] > 0, srgb(200, 184, 170), col)
    col = col * (1 - fringe[:, None]) + srgb(228, 220, 206) * fringe[:, None]
    ag = (1 - is_in) * (1 - tip) * 0.8
    L = np.where(is_in > 0, 0.0035, 0.0042) * (1 - 0.3 * uflat)
    dens = np.where(is_in > 0, 0.25 + 1.4 * fringe, 1.6) * (uflat > 0.04)
    lift = np.full(n, 0.22)
    flow = np.tile(ax, (n, 1))
    pink = srgb(178, 128, 118)
    pinkv = pink * (0.75 + 0.25 * smooth(0.0, 0.35, uflat))[:, None]
    pinkv = pinkv * (1 - 0.5 * smooth(0.4, 0.9, np.abs(vflat)))[:, None] + srgb(150, 128, 118) * (0.5 * smooth(0.4, 0.9, np.abs(vflat)))[:, None]
    skin = np.where(is_in[:, None] > 0, pinkv, srgb(70, 56, 46))
    skin = skin * (1 - tip[:, None]) + srgb(30, 24, 20) * tip[:, None]
    skin = skin * (1 - rim[:, None] * 0.6) + srgb(60, 44, 38) * rim[:, None] * 0.6
    store(me, P, Nn, T, col, ag, L, lift, dens, flow, skin)
    ma = me.attributes.new('fur_minang', 'FLOAT', 'POINT')
    ma.data.foreach_set('value', np.full(n, 0.06, np.float32))
    sd = me.attributes.new('ear_inner', 'FLOAT', 'POINT')
    sd.data.foreach_set('value', is_in.astype(np.float32))
    return ob


# ----------------------------------------------------------------------------
def grow_fur(objs, total):
    """Sample hair roots over all furred meshes (area x density) and build curves.

    Three populations, like real rabbit pelage:
      * tufts: hairs cloned around guide roots whose tips converge (clumping),
      * underfur: shorter, fluffier, unclumped,
      * guard hairs: longer, thicker, straighter, darker (flagged per curve).
    """
    tri_data = []
    for ob in objs:
        me = ob.data
        P, Nn, T = mesh_arrays(me)
        A = {k: read_attr(me, k, w) for k, w in (('fur_col', 4), ('agouti', 1), ('fur_len', 1),
                                                ('fur_lift', 1), ('fur_flow', 3), ('fur_dens', 1))}
        A['minang'] = read_attr(me, 'fur_minang', 1) if 'fur_minang' in me.attributes else np.full(len(P), -0.22)
        area = 0.5 * np.linalg.norm(np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]), axis=1)
        wt = area * A['fur_dens'][T].mean(1)
        tri_data.append((P, Nn, T, A, wt))
    allw = sum(t[4].sum() for t in tri_data)

    def sample(n):
        out = []
        for (P, Nn, T, A, wt) in tri_data:
            m = int(n * wt.sum() / allw)
            if m == 0:
                continue
            tri = RNG.choice(len(T), m, p=wt / wt.sum())
            r1, r2 = RNG.random(m), RNG.random(m)
            s1 = np.sqrt(r1)
            b = np.stack([1 - s1, s1 * (1 - r2), s1 * r2], 1)
            idx = T[tri]
            ip = lambda X: (X[idx] * b[..., None]).sum(1) if X.ndim == 2 else (X[idx] * b).sum(1)
            d = dict(root=ip(P), nrm=nrmz(ip(Nn)), col=ip(A['fur_col'])[:, :3], ag=ip(A['agouti']),
                     L=ip(A['fur_len']), lift=ip(A['fur_lift']), flow=ip(A['fur_flow']), mina=ip(A['minang']))
            out.append(d)
        return {k: np.concatenate([o[k] for o in out]) for k in out[0]}

    K_SEG = 5
    S = np.linspace(0, 1, K_SEG + 1)

    def frame(d, spread):
        nrm, fl = d['nrm'], d['flow']
        t = fl - (fl * nrm).sum(1, keepdims=True) * nrm
        bad = np.linalg.norm(t, axis=1) < 1e-6
        t[bad] = np.cross(nrm[bad], [0, 0, 1.0])
        t = nrmz(t)
        th = RNG.normal(0, spread, len(t))
        bt = np.cross(nrm, t)
        return nrmz(t * np.cos(th)[:, None] + bt * np.sin(th)[:, None]), bt

    def shape(root, nrm, t, L, lift, droop, wig_amt, mina):
        n = len(root)
        pts = np.empty((n, K_SEG + 1, 3))
        pts[:, 0] = root - nrm * 0.0004
        wig = RNG.normal(0, 1, (n, K_SEG, 3)) * wig_amt
        for k in range(K_SEG):
            s = (k + 0.5) / K_SEG
            ang = np.maximum(lift * (1 - s) + droop * s, mina)
            dd = t * np.cos(ang)[:, None] + nrm * np.sin(ang)[:, None] + wig[:, k]
            dd = dd + np.array([0, 0, -1.0]) * (GRAVITY * s * (L / 0.02))[:, None]
            pts[:, k + 1] = pts[:, k] + nrmz(dd) * (L / K_SEG)[:, None]
        return pts

    def radius(L, scale):
        rr = np.clip(0.000055 * (L / 0.02) ** 0.3, 0.00003, 0.00008) * scale
        return rr[:, None] * (1 - S[None, :] ** 1.5) + 0.000005

    PTS, COL, AG, RAD, GU, TU = [], [], [], [], [], []
    # --- tufts
    n_tuft, per = int(total * 0.68), 26
    g = sample(n_tuft // per)
    gt, gbt = frame(g, 0.16)
    gL = g['L'] * RNG.uniform(0.8, 1.15, len(gt))
    glift = g['lift'] + RNG.normal(0, 0.08, len(gt))
    gp = shape(g['root'], g['nrm'], gt, gL, glift, glift - RNG.uniform(0.45, 0.75, len(gt)), 0.03, g['mina'])
    rep = np.repeat(np.arange(len(gt)), per)
    m = len(rep)
    ang = RNG.uniform(0, 2 * np.pi, m)
    rad_c = (np.sqrt(RNG.random(m)) * np.clip(gL[rep] * 0.16, 0.0006, 0.0034))
    off = (gt[rep] * np.cos(ang)[:, None] + gbt[rep] * np.sin(ang)[:, None]) * rad_c[:, None]
    ls = RNG.uniform(0.8, 1.05, m)
    clump = 0.9 * S ** 1.1
    rel = gp[rep] - gp[rep][:, :1]
    pts = gp[rep][:, :1] + rel * ls[:, None, None] + off[:, None, :] * (1 - clump)[None, :, None]
    pts += RNG.normal(0, 1, pts.shape) * (gL[rep] * 0.012)[:, None, None] * S[None, :, None]
    PTS.append(pts); COL.append(g['col'][rep]); AG.append(g['ag'][rep]); RAD.append(radius(gL[rep], 1.0)); GU.append(np.zeros(m)); TU.append(RNG.random(len(gt))[rep])
    # --- underfur
    u = sample(int(total * 0.22))
    ut, _ = frame(u, 0.5)
    uL = u['L'] * RNG.uniform(0.45, 0.7, len(ut))
    ul = u['lift'] + 0.35 + RNG.normal(0, 0.15, len(ut))
    PTS.append(shape(u['root'], u['nrm'], ut, uL, ul, ul - 0.9, 0.18, u['mina']))
    COL.append(u['col'] * 0.45); AG.append(u['ag'] * 0.3); RAD.append(radius(uL, 0.8)); GU.append(np.zeros(len(ut))); TU.append(np.full(len(ut), 0.5))
    # --- guard hairs
    q = sample(int(total * 0.10))
    qt, _ = frame(q, 0.12)
    qL = q['L'] * RNG.uniform(1.15, 1.45, len(qt))
    ql = q['lift'] + 0.22
    PTS.append(shape(q['root'], q['nrm'], qt, qL, ql, ql - 0.35, 0.02, q['mina']))
    COL.append(q['col']); AG.append(q['ag']); RAD.append(radius(qL, 1.5)); GU.append(np.ones(len(qt))); TU.append(RNG.random(len(qt)))

    pts = np.concatenate(PTS); col = np.concatenate(COL); ag = np.concatenate(AG)
    rad = np.concatenate(RAD); gu = np.concatenate(GU); tu = np.concatenate(TU)
    n = len(pts)
    cv = bpy.data.hair_curves.new('rabbit_fur')
    cv.add_curves([K_SEG + 1] * n)
    cv.position_data.foreach_set('vector', pts.astype(np.float32).ravel())
    ra = cv.attributes.get('radius') or cv.attributes.new('radius', 'FLOAT', 'POINT')
    ra.data.foreach_set('value', rad.astype(np.float32).ravel())
    ca = cv.attributes.new('fur_col', 'FLOAT_COLOR', 'CURVE')
    ca.data.foreach_set('color', np.c_[col, np.ones(n)].astype(np.float32).ravel())
    aa = cv.attributes.new('agouti', 'FLOAT', 'CURVE')
    aa.data.foreach_set('value', ag.astype(np.float32))
    ta = cv.attributes.new('tuft', 'FLOAT', 'CURVE')
    ta.data.foreach_set('value', tu.astype(np.float32))
    ga = cv.attributes.new('guard', 'FLOAT', 'CURVE')
    ga.data.foreach_set('value', gu.astype(np.float32))
    ob = link(bpy.data.objects.new('rabbit_fur', cv))
    log('fur curves', n)
    return ob


def build_whiskers(nose_pt, bvh):
    pts, cols = [], []
    for side in (-1, 1):
        for j in range(11):
            oy = side * 0.012
            root, nrm = raycast_place(bvh, nose_pt + np.array([-0.010 - 0.0012 * j, side * 0.05, -0.004 + 0.0011 * (j % 5)]),
                                      nose_pt + np.array([-0.012 - 0.0012 * j, 0, -0.004 + 0.0011 * (j % 5)]))
            d = nrmz(np.array([0.15 + RNG.normal(0, 0.25), side * 1.0, RNG.normal(-0.15, 0.25)]))
            L = RNG.uniform(0.035, 0.058)
            p = [root - nrm * 0.001]
            dd = d.copy()
            for k in range(6):
                dd = nrmz(dd + np.array([-0.08, 0, -0.07]))
                p.append(p[-1] + dd * L / 6)
            pts.append(np.array(p)); cols.append(srgb(235, 232, 225) if j % 3 else srgb(40, 34, 30))
    cv = bpy.data.hair_curves.new('rabbit_whiskers')
    cv.add_curves([7] * len(pts))
    cv.position_data.foreach_set('vector', np.array(pts, np.float32).ravel())
    ra = cv.attributes.get('radius') or cv.attributes.new('radius', 'FLOAT', 'POINT')
    s = np.linspace(0, 1, 7)
    ra.data.foreach_set('value', np.tile(0.00011 * (1 - s) + 0.00001, len(pts)).astype(np.float32))
    ca = cv.attributes.new('fur_col', 'FLOAT_COLOR', 'CURVE')
    ca.data.foreach_set('color', np.c_[np.array(cols), np.ones(len(cols))].astype(np.float32).ravel())
    return link(bpy.data.objects.new('rabbit_whiskers', cv))


# ----------------------------------------------------------------------------
class NT:
    def __init__(self, mat):
        self.nt = mat.node_tree
        self.nt.nodes.clear()
        self.out = self.n('ShaderNodeOutputMaterial') if isinstance(mat, bpy.types.Material) else self.n('ShaderNodeOutputWorld')

    def n(self, typ, **kw):
        node = self.nt.nodes.new(typ)
        for k, v in kw.items():
            setattr(node, k, v)
        return node

    def l(self, a, b):
        self.nt.links.new(a, b)

    def attr(self, name, out='Color'):
        return self.n('ShaderNodeAttribute', attribute_name=name).outputs[out]

    def mix(self, f, a, b, blend='MIX'):
        m = self.n('ShaderNodeMix', data_type='RGBA', blend_type=blend)
        for sock, val in ((m.inputs[0], f), (m.inputs[6], a), (m.inputs[7], b)):
            if isinstance(val, bpy.types.NodeSocket):
                self.l(val, sock)
            else:
                sock.default_value = val if not isinstance(val, (tuple, list)) else (*val[:3], 1.0)
        return m.outputs[2]

    def math(self, op, a, b=0.0, clamp=False):
        m = self.n('ShaderNodeMath', operation=op, use_clamp=clamp)
        for sock, val in ((m.inputs[0], a), (m.inputs[1], b)):
            if isinstance(val, bpy.types.NodeSocket):
                self.l(val, sock)
            else:
                sock.default_value = val
        return m.outputs[0]

    def ramp(self, x, a, b, interp='SMOOTHSTEP'):
        m = self.n('ShaderNodeMapRange', interpolation_type=interp)
        self.l(x, m.inputs['Value'])
        m.inputs['From Min'].default_value = a
        m.inputs['From Max'].default_value = b
        return m.outputs['Result']


def mat_fur():
    mat = bpy.data.materials.new('fur')
    t = NT(mat)
    hi = t.n('ShaderNodeHairInfo')
    s, rnd = hi.outputs['Intercept'], hi.outputs['Random']
    col = t.attr('fur_col')
    ag = t.attr('agouti', 'Fac')
    rnd2 = t.math('FRACT', t.math('MULTIPLY', rnd, 7.31))
    # brightness jitter per hair
    col = t.mix(1.0, col, t.n('ShaderNodeCombineColor').outputs[0], 'MIX') if False else col
    jit = t.math('ADD', 0.82, t.math('MULTIPLY', rnd2, 0.36))
    jc = t.n('ShaderNodeCombineColor')
    for i in range(3):
        t.l(jit, jc.inputs[i])
    col = t.mix(1.0, col, jc.outputs[0], 'MULTIPLY')
    nz = t.n('ShaderNodeTexNoise')
    nz.inputs['Scale'].default_value = 90.0
    nz.inputs['Detail'].default_value = 3.0
    patch = t.math('MULTIPLY', t.ramp(nz.outputs['Fac'], 0.35, 0.7), ag)
    col = t.mix(t.math('MULTIPLY', patch, 0.5), col, t.mix(1.0, col, (0.45, 0.42, 0.40), 'MULTIPLY'))
    # agouti banding: dark slate base, light band, black tip; guard hairs dark
    rootf = t.ramp(s, 0.18, 0.5)
    col = t.mix(rootf, t.mix(1.0, col, (0.30, 0.28, 0.27), 'MULTIPLY'), col)
    tuft = t.attr('tuft', 'Fac')
    darkt = t.math('MULTIPLY', t.ramp(tuft, 0.45, 0.05), ag)
    col = t.mix(darkt, col, t.mix(1.0, col, (0.32, 0.30, 0.28), 'MULTIPLY'))
    lightt = t.math('MULTIPLY', t.ramp(tuft, 0.7, 0.98), ag)
    col = t.mix(t.math('MULTIPLY', lightt, 0.6), col, t.mix(1.0, col, (1.35, 1.25, 1.1), 'MULTIPLY'))
    band = t.math('MULTIPLY', t.math('MULTIPLY', t.ramp(s, 0.34, 0.5), t.ramp(s, 0.66, 0.56)), t.math('MULTIPLY', ag, 0.7))
    col = t.mix(band, col, t.mix(1.0, col, (1.45, 1.35, 1.2), 'MULTIPLY'))
    tipf = t.math('MULTIPLY', t.ramp(s, 0.62, 0.8), t.math('MULTIPLY', ag, t.math('ADD', 0.55, t.math('MULTIPLY', t.ramp(tuft, 0.6, 0.2), 0.45))))
    col = t.mix(tipf, col, (0.018, 0.014, 0.011))
    guard = t.math('MULTIPLY', t.math('MAXIMUM', t.attr('guard', 'Fac'), t.math('MULTIPLY', t.math('GREATER_THAN', rnd, 0.9), 0.6)), t.math('MULTIPLY', ag, 0.85))
    col = t.mix(guard, col, (0.02, 0.016, 0.013))
    col = t.mix(1.0, col, (FUR_GAIN, FUR_GAIN, FUR_GAIN), 'MULTIPLY')
    h = t.n('ShaderNodeBsdfHairPrincipled', parametrization='COLOR', model='CHIANG')
    t.l(col, h.inputs['Color'])
    h.inputs['Roughness'].default_value = 0.30
    h.inputs['Radial Roughness'].default_value = 0.55
    h.inputs['Coat'].default_value = 0.08
    h.inputs['Random Roughness'].default_value = 0.25
    h.inputs['IOR'].default_value = 1.55
    t.l(h.outputs[0], t.out.inputs['Surface'])
    return mat


def mat_whisker():
    mat = bpy.data.materials.new('whisker')
    t = NT(mat)
    h = t.n('ShaderNodeBsdfHairPrincipled', parametrization='COLOR', model='CHIANG')
    t.l(t.attr('fur_col'), h.inputs['Color'])
    h.inputs['Roughness'].default_value = 0.2
    t.l(h.outputs[0], t.out.inputs['Surface'])
    return mat


def mat_skin(name, sss=0.0):
    mat = bpy.data.materials.new(name)
    t = NT(mat)
    b = t.n('ShaderNodeBsdfPrincipled')
    t.l(t.attr('skin_col'), b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = 0.55
    if sss:
        b.inputs['Subsurface Weight'].default_value = sss
        b.inputs['Subsurface Radius'].default_value = (0.004, 0.0015, 0.001)
        b.inputs['Subsurface Scale'].default_value = 1.0
    t.l(b.outputs[0], t.out.inputs['Surface'])
    return mat


def mat_eye():
    mat = bpy.data.materials.new('eye')
    t = NT(mat)
    b = t.n('ShaderNodeBsdfPrincipled')
    # dark brown iris fading to black pupil toward the front of the globe
    tc = t.n('ShaderNodeTexCoord')
    b.inputs['Base Color'].default_value = (0.012, 0.007, 0.005, 1)
    b.inputs['Roughness'].default_value = 0.03
    b.inputs['Coat Weight'].default_value = 1.0
    b.inputs['Coat Roughness'].default_value = 0.01
    t.l(b.outputs[0], t.out.inputs['Surface'])
    return mat


def mat_plain(name, rgb, rough=0.5):
    mat = bpy.data.materials.new(name)
    t = NT(mat)
    b = t.n('ShaderNodeBsdfPrincipled')
    b.inputs['Base Color'].default_value = (*rgb, 1)
    b.inputs['Roughness'].default_value = rough
    t.l(b.outputs[0], t.out.inputs['Surface'])
    return mat


def mat_ground(center):
    mat = bpy.data.materials.new('ground')
    t = NT(mat)
    tc = t.n('ShaderNodeTexCoord')
    sep = t.n('ShaderNodeSeparateXYZ')
    vm = t.n('ShaderNodeVectorMath', operation='SUBTRACT')
    t.l(tc.outputs['Object'], vm.inputs[0])
    vm.inputs[1].default_value = center
    t.l(vm.outputs[0], sep.inputs[0])
    dx = t.math('MULTIPLY', sep.outputs['X'], 0.75)
    r = t.math('SQRT', t.math('ADD', t.math('MULTIPLY', dx, dx), t.math('MULTIPLY', sep.outputs['Y'], sep.outputs['Y'])))
    fac = t.ramp(r, 0.42, 0.10)
    noise = t.n('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 18.0
    noise.inputs['Detail'].default_value = 6.0
    t.l(tc.outputs['Object'], noise.inputs['Vector'])
    b = t.n('ShaderNodeBsdfDiffuse')
    gcol = t.mix(noise.outputs['Fac'], tuple(srgb(0x10, 0x36, 0x23)), tuple(srgb(0x17, 0x44, 0x2c)))
    t.l(gcol, b.inputs['Color'])
    tr = t.n('ShaderNodeBsdfTransparent')
    m = t.n('ShaderNodeMixShader')
    t.l(fac, m.inputs[0]); t.l(tr.outputs[0], m.inputs[1]); t.l(b.outputs[0], m.inputs[2])
    t.l(m.outputs[0], t.out.inputs['Surface'])
    return mat


def world():
    w = bpy.data.worlds.new('trail_green')
    w.use_nodes = True if hasattr(w, 'use_nodes') else None
    t = NT(w)
    tc = t.n('ShaderNodeTexCoord')
    sep = t.n('ShaderNodeSeparateXYZ')
    t.l(tc.outputs['Window'], sep.inputs[0])
    dx = t.math('SUBTRACT', sep.outputs['X'], 0.5)
    dy = t.math('SUBTRACT', sep.outputs['Y'], 0.56)
    r = t.math('SQRT', t.math('ADD', t.math('MULTIPLY', dx, dx), t.math('MULTIPLY', dy, dy)))
    f = t.ramp(r, 0.0, 0.72)
    grad = t.mix(f, tuple(srgb(0x1C, 0x5C, 0x3A)), tuple(srgb(0x0C, 0x34, 0x24)))
    bg_cam = t.n('ShaderNodeBackground')
    t.l(grad, bg_cam.inputs['Color'])
    bg_sky = t.n('ShaderNodeBackground')
    bg_sky.inputs['Color'].default_value = (0.28, 0.40, 0.52, 1)
    bg_sky.inputs['Strength'].default_value = 0.55
    lp = t.n('ShaderNodeLightPath')
    m = t.n('ShaderNodeMixShader')
    t.l(lp.outputs['Is Camera Ray'], m.inputs[0])
    t.l(bg_sky.outputs[0], m.inputs[1]); t.l(bg_cam.outputs[0], m.inputs[2])
    t.l(m.outputs[0], t.out.inputs['Surface'])
    bpy.context.scene.world = w


def add_sphere(name, loc, r, scale=(1, 1, 1), mat=None):
    me = bpy.data.meshes.new(name)
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=24, radius=r)
    bm.to_mesh(me); bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = link(bpy.data.objects.new(name, me))
    ob.location = loc
    ob.scale = scale
    if mat:
        me.materials.append(mat)
    return ob


def look_at(ob, target, up='Y'):
    d = Vector(target) - ob.location
    ob.rotation_euler = d.to_track_quat('-Z', up).to_euler()


# ----------------------------------------------------------------------------
def main():
    reset()
    sc = bpy.context.scene
    body = build_body()
    bvh = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    eyes = []
    for side in (-1, 1):
        hit, n = raycast_place(bvh, (0.180, side * 0.2, 0.214), (0.176, 0.0, 0.212))
        eyes.append(hit - n * EYE_R * 0.42)
    nose_hit, nose_n = raycast_place(bvh, (0.4, 0.0, 0.192), (0.0, 0.0, 0.192))
    nose_pt = nose_hit
    paint_body(body, eyes, nose_pt)
    body.data.materials.append(mat_skin('skin'))
    ears = [build_ear(i) for i in range(2)]
    ear_mat = mat_skin('ear_skin', sss=0.35)
    for e in ears:
        e.data.materials.append(ear_mat)
    eye_mat = mat_eye()
    for i, e in enumerate(eyes):
        add_sphere(f'rabbit_eye_{i}', tuple(e), EYE_R, (1.0, 0.85, 1.0), eye_mat)
    add_sphere('rabbit_nose', tuple(nose_pt - nose_n * 0.0016), 0.0046, (0.55, 1.25, 0.85), mat_plain('nose', tuple(srgb(92, 62, 58)), 0.3))

    if MODE != 'clay':
        total = {'preview': 600_000, 'final': 1_600_000}[MODE]
        fur = grow_fur([body] + ears, total)
        fur.data.materials.append(mat_fur())
        wh = build_whiskers(nose_pt, bvh)
        wh.data.materials.append(mat_whisker())

    # ground patch + backdrop
    gme = bpy.data.meshes.new('ground')
    gme.from_pydata([(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)], [], [(0, 1, 2, 3)])
    ground = link(bpy.data.objects.new('ground', gme))
    gme.materials.append(mat_ground((-0.03, 0.0, 0.0)))
    world()

    # lights
    key = bpy.data.lights.new('key', 'SUN')
    key.energy = 4.8
    key.color = (1.0, 0.84, 0.66)
    key.angle = math.radians(4)
    ko = link(bpy.data.objects.new('key', key))
    ko.rotation_euler = (-Vector((0.35, -0.72, 0.75))).to_track_quat('-Z', 'Y').to_euler()
    rim = bpy.data.lights.new('rim', 'AREA')
    rim.energy = 6
    rim.size = 0.6
    rim.color = (1.0, 0.93, 0.82)
    ro = link(bpy.data.objects.new('rim', rim))
    ro.location = (-0.45, 0.60, 0.62)
    look_at(ro, (0.0, 0.0, 0.18))
    fill = bpy.data.lights.new('fill', 'AREA')
    fill.energy = 12
    fill.shape = 'DISK'
    fill.size = 0.8
    fill.color = (0.75, 0.86, 1.0)
    fo = link(bpy.data.objects.new('fill', fill))
    fo.location = (0.6, -0.9, 0.12)
    look_at(fo, (0.0, 0.0, 0.16))

    # camera: low front three-quarter
    cam = bpy.data.cameras.new('cam')
    cam.lens = float(os.environ.get('RABBIT_LENS', 60))
    cam.sensor_width = 36
    co = link(bpy.data.objects.new('cam', cam))
    target = Vector([float(v) for v in os.environ.get('RABBIT_TARGET', '-0.045,0,0.158').split(',')])
    dirv = Vector((0.8, -1.0, 0.08)).normalized()
    co.location = target + dirv * 1.02
    look_at(co, target)
    co.rotation_euler = (co.rotation_euler.to_matrix() @ Matrix.Rotation(math.radians(-5.0), 3, 'Z')).to_euler()
    cam.dof.use_dof = True
    cam.dof.focus_distance = (Vector(eyes[0]) - co.location).length
    cam.dof.aperture_fstop = float(os.environ.get('RABBIT_FSTOP', 8.0))
    sc.camera = co

    for nm in os.environ.get('RABBIT_OFF', '').split(','):
        if nm and nm in bpy.data.lights:
            bpy.data.lights[nm].energy = 0.0
    r = sc.render
    r.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    res = 1024 if MODE == 'final' else 512
    r.resolution_x = r.resolution_y = res
    r.resolution_percentage = 100
    sc.cycles.samples = {'clay': 24, 'preview': 64, 'final': 384}[MODE]
    sc.cycles.samples = int(os.environ.get('RABBIT_SAMPLES', sc.cycles.samples))
    sc.cycles.use_denoising = os.environ.get('RABBIT_DENOISE', '1') == '1'
    sc.cycles.use_adaptive_sampling = True
    sc.cycles.max_bounces = 12
    sc.cycles.transparent_max_bounces = 16
    try:
        sc.cycles_curves.shape = 'THICK'
        sc.cycles_curves.subdivisions = 2
    except Exception as ex:
        log('curves settings', ex)
    r.threads_mode = 'AUTO'
    try:
        sc.view_settings.view_transform = 'Standard'
        sc.view_settings.look = 'None'
    except Exception:
        pass
    sc.view_settings.exposure = 0.0
    r.image_settings.file_format = 'PNG'
    r.image_settings.color_mode = 'RGB'
    r.image_settings.color_depth = '8'
    # RABBIT_TRANSPARENT=1: rabbit on alpha with only its cast shadow (ground becomes a shadow catcher);
    # used by make_adaptive_icons.py for the Android adaptive foreground and the composited icon.png
    transparent = os.environ.get('RABBIT_TRANSPARENT', '0') == '1'
    r.film_transparent = transparent
    if transparent:
        ground.is_shadow_catcher = True
        r.image_settings.color_mode = 'RGBA'
    r.filepath = OUT
    if MODE == 'final' and not transparent:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, 'rabbit_icon.blend'), compress=True)
        log('saved blend')
    log('render start', MODE, res)
    bpy.ops.render.render(write_still=True)
    log('render done', OUT)


main()
