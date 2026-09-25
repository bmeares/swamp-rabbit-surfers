"""Paris Mountain fire tower RUIN (per codex-0115): only the concrete footings, two
rusted steel leg stubs with cross-bracing remnants, a fallen lattice section, a low
interpretive sign, a bench and a small granite outcrop at the summit overlook.
Weathered, mossy and lichened, in stylised flat colour with painted variation.

Run: OCIO=assets-src/preview.ocio blender -b --python-exit-code 1 -P assets-src/build_paris_ruin.py
Delivers game/assets/v2/landmarks/paris_mountain_fire_tower_ruin{,_lod1}.glb + maps + layout.

Blender frame: Z up, +Y front (Godot -Z). Origin = centre of the four footings at grade.
Front faces the overlook: place the asset so its -Z points at downtown Greenville.
"""
from pathlib import Path
import sys, math, json
import numpy as np
from mathutils import Vector, Matrix
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_furman_kit as K
from build_furman_kit import Atlas, Painter, Part, Kit, marker, collider, blender_to_godot, lines_mask, P
import bpy, bmesh

NAME = 'paris_mountain_fire_tower_ruin'
OUT = P.OUT / 'landmarks'
FOOT = 2.6            # half spacing of footings (5.2 m square base)
SLAB_TOP = .8         # overlook ledge top (rock flat_top .55 * 1.0 + .25 lift)
REFERENCES = [
    'https://www.randomconnections.com/fire-towers-paris-mountain-and-cleveland/',
    'https://southcarolinaparks.com/paris-mountain/trails',
]
# Approximate site of the former tower on the Fire Tower Trail (verify against trail GIS).
SITE_LATLON = (34.9420, -82.3870)
DOWNTOWN_LATLON = (34.84545, -82.40113)

atlas = Atlas(2048)
atlas.grid([
    ('concrete', 2.0), ('concrete_moss', 2.0), ('rust', 1.0), ('rust_dark', 1.0), ('granite', 3.0),
    ('granite_top', 3.0), ('sign_panel', 1.0, 'fit'), ('sign_wood', 1.0), ('bench_wood', 1.0), ('bench_stone', 1.5),
    ('ground', 6.0), ('bolt', .3), ('rubble', 1.0), ('litter', 3.0), ('sign_back', 1.0), ('laurel', 1.5), ('moss', 1.0),
], x0=0, y0=0, cols=8)


# ----------------------------------------------------------------------------- paint
def discs(p, shape, count, rmin, rmax, seed):
    rng = np.random.default_rng(seed)
    h, w = shape
    yy, xx = np.mgrid[0:h, 0:w]
    m = np.zeros(shape, np.float32)
    for _ in range(count):
        cx, cy = rng.uniform(0, w), rng.uniform(0, h)
        r = rng.uniform(rmin, rmax)
        d = np.hypot(xx - cx, yy - cy) / r
        ring = np.clip(1 - d, 0, 1)
        m = np.maximum(m, (ring > 0).astype(np.float32) * (.75 + .25 * (np.abs(d - .7) < .12)))
    return m


def lichen(p, sh, scale, cover, cluster=40):
    """Irregular crusty lichen patches: fine blobs gated by a coarse cluster field."""
    fine = p.blobs(*sh, scale) * .7 + p.blobs(*sh, scale / 2.5) * .3
    coarse = p.blobs(*sh, cluster)
    m = np.clip((fine - (1 - cover)) * 6, 0, 1) * np.clip((coarse + .2) * 3, 0, 1)
    return m


def mix(base, mask, color, k=1.0):
    base[:] = base * (1 - mask[..., None] * k) + np.array(color, np.float32) * mask[..., None] * k


def pat_concrete(top):
    def f(p, name, u, v, base, height, rough, occ):
        sh = u.shape
        speck = p.rng.normal(0, 1, sh).astype(np.float32)
        base *= (1 + speck[..., None] * .03)
        agg = (p.rng.uniform(0, 1, sh) > .985).astype(np.float32)
        mix(base, agg, (110, 106, 98), .5)
        height += speck * .3 - agg * .8
        # water-stain streaks running down from the top
        st = p.blobs(*sh, 14)
        st = np.repeat(st.mean(axis=0, keepdims=True), sh[0], 0)
        stain = np.clip(st * 1.6, 0, 1) * np.clip(v * 1.2, 0, 1) * (0 if top else 1)
        mix(base, stain, (96, 94, 86), .45)
        # lichen: pale mint rosettes and a few orange flecks
        lm = lichen(p, sh, 5, .42)
        mix(base, lm, (176, 188, 158), .7)
        mix(base, lm * np.clip(p.blobs(*sh, 3) * 2, 0, 1), (206, 214, 186), .5)
        mix(base, lichen(p, sh, 3, .24, 25), (196, 142, 68), .75)
        # moss creeping up from the ground on sides, patches on the top
        b = p.blobs(*sh, 18) * .6 + p.blobs(*sh, 6) * .4
        if top:
            moss = np.clip((b + .15) * 3, 0, 1)
        else:
            moss = np.clip((b + .5 - v * 2.6) * 3, 0, 1)
        mix(base, moss, (84, 110, 54), .92)
        mix(base, moss * np.clip(p.blobs(*sh, 5), 0, 1), (108, 134, 62), .7)
        height += moss * 2.0
        rough[:] = rough * (1 - moss) + 245 * moss
    return f


def pat_rust(p, name, u, v, base, height, rough, occ):
    sh = u.shape
    b = p.blobs(*sh, 10)
    mix(base, np.clip(b * 2, 0, 1), (176, 94, 44), .6)
    mix(base, np.clip(-b * 2, 0, 1), (74, 38, 24), .6)
    flake = (p.blobs(*sh, 3) > .55).astype(np.float32)
    mix(base, flake, (60, 34, 24), .7)
    height += b * 1.5 + flake * 1.2
    st = p.blobs(*sh, 8)
    st = np.repeat(st.mean(axis=0, keepdims=True), sh[0], 0)
    base *= (1 + st[..., None] * .12)


def pat_granite(top):
    def f(p, name, u, v, base, height, rough, occ):
        sh = u.shape
        speck = p.rng.normal(0, 1, sh).astype(np.float32)
        base *= (1 + speck[..., None] * .045)
        dark = (p.rng.uniform(0, 1, sh) > .97).astype(np.float32)
        mix(base, dark, (70, 68, 66), .6)
        tone = p.blobs(*sh, 50)
        base *= (1 + tone[..., None] * .07)
        lm = lichen(p, sh, 6, .40 if top else .34)
        mix(base, lm, (176, 190, 164), .65)
        mix(base, lichen(p, sh, 3, .22, 30), (204, 168, 88), .55)
        crack = np.clip(1 - np.abs(p.blobs(*sh, 45)) * 28, 0, 1)
        mix(base, crack, (74, 72, 68), .5)
        height -= crack * 1.5
        if top:
            b = p.blobs(*sh, 20) * .6 + p.blobs(*sh, 6) * .4
            moss = np.clip((b - .12) * 3, 0, 1)
            mix(base, moss, (80, 108, 52), .9)
            height += moss * 2
            rough[:] = rough * (1 - moss) + 245 * moss
        height += speck * .4 + tone * 3
    return f


def pat_ground(p, name, u, v, base, height, rough, occ):
    """Leaf litter: mottled warm patches, fine specks and pine-needle strokes (no dots)."""
    sh = u.shape
    b = p.blobs(*sh, 30)
    base *= (1 + b[..., None] * .10)
    for col, sc, cover in (((146, 94, 52), 5, .30), ((112, 70, 42), 4, .28), ((166, 126, 70), 3, .18), ((92, 88, 60), 6, .2)):
        mix(base, lichen(p, sh, sc, cover, 20), col, .75)
    speck = p.rng.uniform(0, 1, sh)
    mix(base, (speck > .985).astype(np.float32), (160, 150, 136), .7)
    mix(base, (speck < .012).astype(np.float32), (58, 44, 32), .7)
    # needles: short thin strokes at random angles
    from PIL import Image, ImageDraw
    im = Image.new('L', (sh[1], sh[0]), 0)
    d = ImageDraw.Draw(im)
    rng = np.random.default_rng(5)
    for _ in range(260):
        x, y = rng.uniform(0, sh[1]), rng.uniform(0, sh[0])
        a = rng.uniform(0, math.pi)
        L = rng.uniform(4, 9)
        d.line([(x, y), (x + math.cos(a) * L, y + math.sin(a) * L)], fill=255, width=1)
    needles = np.asarray(im, np.float32) / 255
    mix(base, needles, (150, 110, 62), .8)
    height += b + needles * .8


def pat_laurel(p, name, u, v, base, height, rough, occ):
    sh = u.shape
    b = p.blobs(*sh, 7) * .6 + p.blobs(*sh, 3) * .4
    base *= (1 + b[..., None] * .25)
    leaf = np.clip((p.blobs(*sh, 4) - .35) * 4, 0, 1)
    mix(base, leaf, (92, 124, 62), .6)
    if name == 'laurel':
        flower = (p.rng.uniform(0, 1, sh) > .996).astype(np.float32)
        mix(base, flower, (236, 214, 220), .9)
    height += b * 3
    occ += b * 25


def pat_planks(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    Z = v * s
    idx = np.floor(Z / .12)
    j = lines_mask(Z, .12, .012)
    grain = np.sin(u * 180 + p.blobs(*u.shape, 20) * 3) * .03
    tone = ((idx * 13 % 7) / 6 - .5) * .12
    base *= (1 + (tone + grain)[..., None])
    base *= (1 - j[..., None] * .35)
    height -= j * 1.5


def pat_sign(p, name, u, v, base, height, rough, occ):
    from PIL import Image, ImageDraw, ImageFont
    sl, w, h = p.region(name)
    W, Hh = w * 4, h * 4
    im = Image.new('RGB', (W, Hh), (236, 226, 198))
    d = ImageDraw.Draw(im)
    serif = str(P.ROOT / 'game/ui/fonts/fraunces/Fraunces.ttf')
    sans = str(P.ROOT / 'game/ui/fonts/sourcesans3/SourceSans3.ttf')
    d.rectangle([0, 0, W, 150], fill=(62, 84, 58))
    d.text((40, 75), 'FIRE TOWER SITE', font=ImageFont.truetype(serif, 92), anchor='lm', fill=(240, 230, 200))
    d.text((40, 200), 'Paris Mountain State Park', font=ImageFont.truetype(sans, 50), anchor='lm', fill=(62, 84, 58))
    # illustration: the standing tower, in a framed vignette
    x0, y0, x1, y1 = 40, 260, 430, 960
    d.rectangle([x0, y0, x1, y1], fill=(214, 222, 208), outline=(62, 84, 58), width=6)
    cx = (x0 + x1) // 2
    top, bot = 380, 900
    d.rectangle([cx - 60, top - 60, cx + 60, top], fill=(96, 70, 52))
    d.polygon([(cx - 75, top - 60), (cx + 75, top - 60), (cx, top - 110)], fill=(70, 52, 40))
    for s in (-1, 1):
        d.line([(cx + s * 50, top), (cx + s * 140, bot)], fill=(70, 60, 54), width=10)
    for k in range(5):
        ya = top + (bot - top) * k / 5
        yb = top + (bot - top) * (k + 1) / 5
        xa = 50 + 90 * k / 5
        xb = 50 + 90 * (k + 1) / 5
        d.line([(cx - xa, ya), (cx + xb, yb)], fill=(70, 60, 54), width=5)
        d.line([(cx + xa, ya), (cx - xb, yb)], fill=(70, 60, 54), width=5)
        d.line([(cx - xb, yb), (cx + xb, yb)], fill=(70, 60, 54), width=5)
    d.line([(x0 + 10, bot), (x1 - 10, bot)], fill=(90, 110, 70), width=10)
    # body text blocks
    f = ImageFont.truetype(sans, 34)
    lines = ['A steel lookout once stood on these', 'four footings. Wardens watched the',
             'Blue Ridge foothills for smoke and', 'phoned in fires to the ranger station.',
             '', 'Only the footings and a few rusted', 'members remain. Look south: downtown',
             'Greenville lies about 11 km away.']
    for i, t in enumerate(lines):
        d.text((470, 300 + i * 56), t, font=f, anchor='lm', fill=(60, 56, 48))
    d.rectangle([470, 780, W - 40, 960], outline=(62, 84, 58), width=4)
    d.text((500, 870), 'Please stay on the trail', font=ImageFont.truetype(sans, 40), anchor='lm', fill=(62, 84, 58))
    im = im.resize((w, h), Image.LANCZOS)
    a = np.asarray(im, np.float32)
    # sun-faded, weathered: soften, warm the whites, add blotches
    b = p.blobs(h, w, 20)
    a = a * (1 + b[..., None] * .05)
    a = a * .92 + np.array([236, 222, 190], np.float32) * .08
    base[:] = a


def paint():
    p = Painter(atlas, seed=1935)
    p.paint('concrete', (150, 146, 136), vary=.06, pattern=pat_concrete(False), rough=.92, normal=1.0)
    p.paint('concrete_moss', (150, 146, 136), vary=.06, pattern=pat_concrete(True), rough=.92, normal=1.0)
    p.paint('rust', (134, 70, 38), vary=.08, pattern=pat_rust, rough=.82, metal=.35, normal=1.2)
    p.paint('rust_dark', (86, 46, 30), vary=.08, pattern=pat_rust, rough=.85, metal=.3)
    p.paint('granite', (128, 126, 120), vary=.05, pattern=pat_granite(False), rough=.88, normal=1.0)
    p.paint('granite_top', (132, 128, 120), vary=.05, pattern=pat_granite(True), rough=.9, normal=1.0)
    p.paint('sign_panel', (236, 226, 198), vary=0, pattern=pat_sign, rough=.55)
    p.paint('sign_wood', (104, 78, 54), vary=.06, pattern=pat_planks, rough=.85)
    p.paint('bench_wood', (126, 104, 80), vary=.06, pattern=pat_planks, rough=.85)
    p.paint('bench_stone', (160, 154, 142), vary=.05, pattern=pat_concrete(False), rough=.9)
    p.paint('ground', (112, 96, 72), vary=.08, pattern=pat_ground, rough=.97, normal=.8)
    p.paint('bolt', (70, 44, 30), vary=.1, rough=.7, metal=.5)
    p.paint('rubble', (142, 138, 128), vary=.08, pattern=pat_concrete(False), rough=.92)
    p.paint('litter', (122, 84, 50), vary=.1, pattern=pat_ground, rough=.97)
    p.paint('sign_back', (86, 70, 52), vary=.05, pattern=pat_planks, rough=.85)
    p.paint('laurel', (58, 86, 50), vary=.08, pattern=pat_laurel, rough=.9, normal=.8)
    p.paint('moss', (84, 112, 54), vary=.12, pattern=pat_laurel, rough=.98)
    p.save(OUT, NAME, emissive=False)


# ----------------------------------------------------------------------------- geometry
def frustum(part, c, b0, b1, h, region, top_region, lean=(0, 0), cut=None, rot=0.0):
    """Tapered concrete pier with an optional broken corner (cut = corner index)."""
    x, y = c
    R = Matrix.Rotation(rot, 3, 'Z')
    q = [(1, 1), (-1, 1), (-1, -1), (1, -1)]
    B = [Vector((x, y, 0)) + R @ Vector((sx * b0, sy * b0, 0)) for sx, sy in q]
    T = [Vector((x + lean[0], y + lean[1], h)) + R @ Vector((sx * b1, sy * b1, 0)) for sx, sy in q]
    if cut is not None:
        i = cut
        a, b = T[(i - 1) % 4], T[(i + 1) % 4]
        corner = T[i]
        p1 = corner.lerp(a, .38) - Vector((0, 0, .0))
        p2 = corner.lerp(b, .45)
        low = corner - Vector((0, 0, h * .38))
        ring = []
        for k in range(4):
            if k == i:
                ring += [p1, p2]
            else:
                ring.append(T[k])
        # sides
        for k in range(4):
            j = (k + 1) % 4
            out = (B[k] + B[j]) / 2 - Vector((x, y, 0))
            out.z = 0
            tk = low if k == i else T[k]
            tj = low if j == i else T[j]
            part.face([B[k], B[j], tj, tk], region, want=out)
        # top (n-gon without the corner) plus broken facets
        top_ring = [T[k] if k != i else None for k in range(4)]
        pts = []
        for k in range(4):
            if k == i:
                pts += [p2 if False else p1, p2]
            else:
                pts.append(T[k])
        # order: ... T[i-1], p1, p2, T[i+1] ...
        order = []
        for k in range(4):
            if k == i:
                order += [corner.lerp(T[(i - 1) % 4], .38), corner.lerp(T[(i + 1) % 4], .45)]
            else:
                order.append(T[k])
        part.face(order, top_region, want=(0, 0, 1))
        pa, pb = corner.lerp(T[(i - 1) % 4], .38), corner.lerp(T[(i + 1) % 4], .45)
        part.face([pa, low, pb], 'rubble', want=(corner - Vector((x, y, h))) + Vector((0, 0, .6)))
        # side faces adjacent to the cut need to reach the new top edge
        prev, nxt = (i - 1) % 4, (i + 1) % 4
        part.face([T[prev], pa, low], region, want=((B[prev] + B[i]) / 2 - Vector((x, y, 0))))
        part.face([low, pb, T[nxt]], region, want=((B[i] + B[nxt]) / 2 - Vector((x, y, 0))))
    else:
        for k in range(4):
            j = (k + 1) % 4
            out = (B[k] + B[j]) / 2 - Vector((x, y, 0))
            out.z = 0
            part.face([B[k], B[j], T[j], T[k]], region, want=out)
        part.face(T, top_region, want=(0, 0, 1))
    return Vector((x + lean[0], y + lean[1], h))


def angle_iron(part, a, b, leg, t, region, face_dir, tear=None, low=False):
    """L-section member from a to b. face_dir: horizontal vector the L opens toward.
    tear: per-vertex extra length at the b end (torn, jagged)."""
    a, b = Vector(a), Vector(b)
    z = (b - a).normalized()
    fx = Vector(face_dir)
    fx = (fx - z * fx.dot(z)).normalized()
    fy = z.cross(fx).normalized()
    if low:
        part.obox(a, b, leg * .7, leg * .7, region, up=fy)
        return
    prof = [(0, 0), (leg, 0), (leg, t), (t, t), (t, leg), (0, leg)]
    tear = tear or [0] * 6
    A = [a + fx * px + fy * py for px, py in prof]
    B = [b + fx * px + fy * py + z * tear[i] for i, (px, py) in enumerate(prof)]
    c = a + fx * leg * .35 + fy * leg * .35
    for i in range(6):
        j = (i + 1) % 6
        mid = (A[i] + A[j]) / 2
        out = mid - c
        out = out - z * out.dot(z)
        # the inner corner faces point toward the L opening
        if i in (2, 3):
            out = fx + fy
        part.face([A[i], A[j], B[j], B[i]], region, want=out)
    part.face(A, region, want=-z)
    part.face(B, region, want=z)


def flat_bar(part, a, b, w, t, region, normal=(0, 0, 1)):
    part.obox(a, b, w, t, region, up=normal)


def bolt_heads(part, c, n, count=2, spread=.08, low=False):
    if low:
        return
    c = Vector(c)
    n = Vector(n).normalized()
    side = n.cross(Vector((0, 0, 1)))
    if side.length < 1e-3:
        side = Vector((1, 0, 0))
    side.normalize()
    for k in range(count):
        p = c + side * spread * (k - (count - 1) / 2)
        part.rod(p, p + n * .03, .022, 'bolt', seg=6)


def build(low=False):
    P.reset()
    kit = Kit(atlas, NAME, OUT)
    name = NAME + ('_lod1' if low else '')
    rs = 2 if low else 3  # rock subdivisions (ico: 2 -> 80 faces, 3 -> 320)
    # --- clearing
    C = Part(kit, 'clearing', sharp_deg=60)
    import random
    rnd = random.Random(7)
    n = 18 if low else 44
    rings = 2 if low else 5
    edge = []
    for i in range(n):
        t = i * math.tau / n
        r = 9.0 + 1.6 * math.sin(t * 3 + 1) + rnd.uniform(-.7, .7)
        if math.sin(t) > .6:
            r += 1.2
        edge.append(r)
    ctr = Vector((0, -.5, .02))
    def cp(i, k):
        t = (i % n) * math.tau / n
        f = k / rings
        return ctr + Vector((math.cos(t), math.sin(t), 0)) * edge[i % n] * f
    for i in range(n):
        C.face([ctr, cp(i, 1), cp(i + 1, 1)], 'ground', want=(0, 0, 1))
        for k in range(1, rings):
            C.face([cp(i, k), cp(i, k + 1), cp(i + 1, k + 1), cp(i + 1, k)], 'ground', want=(0, 0, 1))
    if not low:
        # darker leaf-litter drifts against footings and rocks
        for cx, cy, r in ((-3.4, -3.2, 1.6), (3.3, 2.9, 1.4), (-4.9, 2.2, 1.8), (2.2, 6.4, 2.0), (4.8, -4.0, 1.3)):
            pts = [Vector((cx + r * (1 + .25 * math.sin(k * 2.3)) * math.cos(k * math.tau / 12),
                           cy + r * (1 + .25 * math.cos(k * 1.7)) * math.sin(k * math.tau / 12), .03)) for k in range(12)]
            C.face(pts, 'litter', want=(0, 0, 1))
    # --- footings
    F = Part(kit, 'footings', sharp_deg=30)
    specs = [((FOOT, FOOT), .78, None), ((-FOOT, FOOT), .62, 0), ((-FOOT, -FOOT), .95, None), ((FOOT, -FOOT), .70, 2)]
    tops = []
    for i, ((x, y), h, cut) in enumerate(specs):
        lean = (-x * .012, -y * .012)
        tops.append(frustum(F, (x, y), .62, .44, h, 'concrete', 'concrete_moss', lean=lean,
                            cut=None if low else cut, rot=math.radians(4 * (i - 1.5))))
        F.box((x, y, .06), (1.62, 1.62, .12), 'concrete', top='concrete_moss', bottom=False, rot=math.radians(4 * (i - 1.5)),
              bevel=0 if low else .03)
        if not low:
            # corroded base plate and anchor bolts
            tp = tops[-1]
            F.box((tp.x, tp.y, tp.z + .015), (.40, .40, .03), 'rust_dark', rot=math.radians(4 * (i - 1.5)))
            for sx in (-1, 1):
                for sy in (-1, 1):
                    F.cyl((tp.x + sx * .14, tp.y + sy * .14, tp.z + .03), .025, .09, 'bolt', seg=6)
    # stair landing pad and rubble
    F.box((.9, -4.0, .1), (1.4, .9, .2), 'concrete', top='concrete_moss', bottom=False, rot=.05)
    if not low:
        for k in range(14):
            ang = rnd.uniform(0, math.tau)
            r = rnd.uniform(3.2, 6.5)
            s = rnd.uniform(.12, .32)
            F.box((r * math.cos(ang), r * math.sin(ang), s * .3), (s * 1.3, s, s * .7), 'rubble', bevel=.02,
                  rot=rnd.uniform(0, 3), jitter=.02, seed=k, bottom=False)
    # --- leg stubs: legs lean inward (~1:7); the tall one keeps its X-brace gusset and a torn girt
    L = Part(kit, 'leg_stubs', sharp_deg=50)
    def leg_dir(tp):
        return (Vector((-tp.x, -tp.y, 0)).normalized() * .14 + Vector((0, 0, 1))).normalized()
    def outward(tp):
        return Vector((tp.x, tp.y, 0)).normalized()
    # tall stub, back-left footing: 2.5 m, slightly buckled at the top, torn end
    tp = tops[2]
    d = leg_dir(tp)
    a = tp + Vector((0, 0, .03))
    k1 = a + d * 2.1
    k2 = k1 + (d + Vector((.10, -.06, 0))).normalized() * .45
    angle_iron(L, a, k1, .17, .024, 'rust', outward(tp), low=low)
    angle_iron(L, k1, k2, .17, .024, 'rust', outward(tp), tear=[.05, -.07, .02, .08, -.03, .06], low=low)
    # face toward the right-back footing (tops[3]) carries the X bracing
    nb = tops[3]
    face_u = (Vector((nb.x, nb.y, 0)) - Vector((tp.x, tp.y, 0))).normalized()
    for h0, h1, keep in ((.35, 1.55, .95), (1.55, .35, .62)):
        p0 = a + d * h0
        target = nb + Vector((0, 0, .03)) + leg_dir(nb) * h1
        seg_len = keep
        dirv = (target - p0).normalized()
        e = p0 + dirv * seg_len
        flat_bar(L, p0, e, .075, .014, 'rust', normal=face_u.cross(Vector((0, 0, 1))))
        if not low:
            L.box(p0 + dirv * .06, (.26 if abs(face_u.x) > .5 else .03, .26 if abs(face_u.y) > .5 else .03, .24), 'rust_dark')
            bolt_heads(L, p0 + dirv * .06 + face_u.cross(Vector((0, 0, 1))) * .02, face_u.cross(Vector((0, 0, 1))), 2)
    # drooping snapped half of the upper diagonal hangs from its bolt
    if not low:
        p0 = a + d * 1.55
        flat_bar(L, p0 + face_u * .05, p0 + face_u * .35 + Vector((0, 0, -.75)), .075, .014, 'rust_dark',
                 normal=face_u.cross(Vector((0, 0, 1))))
    # horizontal girt stub toward the front-left footing
    g = a + d * 1.95
    toward = (Vector((tops[1].x, tops[1].y, 0)) - Vector((tp.x, tp.y, 0))).normalized()
    angle_iron(L, g, g + toward * .75 + Vector((0, 0, -.05)), .11, .018, 'rust', Vector((0, 0, -1)),
               tear=[.05, -.03, .02, .06, 0, .03], low=low)
    # short stub on the front-right footing, sheared on a slant, with one brace stub
    tp2 = tops[0]
    d2 = leg_dir(tp2)
    b0 = tp2 + Vector((0, 0, .03))
    angle_iron(L, b0, b0 + d2 * 1.15, .17, .024, 'rust', outward(tp2), tear=[.2, .06, .09, .02, -.06, .14], low=low)
    if not low:
        m = b0 + d2 * .55
        flat_bar(L, m, m + (Vector((-1, 0, .75))).normalized() * .5, .075, .014, 'rust', normal=Vector((0, 1, 0)))
        L.box(m + Vector((-.05, 0, .02)), (.24, .03, .22), 'rust_dark')
        bolt_heads(L, m + Vector((0, .02, 0)), (0, 1, 0), 2)
        # sheared-off leg roots on the two bare footings
        for tpx in (tops[1], tops[3]):
            s0 = tpx + Vector((0, 0, .03))
            angle_iron(L, s0, s0 + leg_dir(tpx) * .24, .17, .024, 'rust_dark', outward(tpx), tear=[.05, 0, .02, .04, 0, .06])
    # --- fallen lattice section (a 4.6 m panel of the lower tower face), one end propped on a boulder
    S = Part(kit, 'fallen_section', sharp_deg=50)
    c0 = Vector((-5.9, -3.0, .12))
    c1 = Vector((-4.3, 1.8, .78))
    ax = (c1 - c0).normalized()
    side = Vector((0, 0, 1)).cross(ax).normalized()
    wa, wb = .78, .58
    up = ax.cross(side).normalized()
    if up.z < 0:
        up = -up
    chords = [(c0 + side * wa, c1 + side * wb), (c0 - side * wa, c1 - side * wb)]
    for (p, q), sgn in zip(chords, (1, -1)):
        angle_iron(S, p, q, .17, .024, 'rust', side * sgn, tear=[.12, -.05, .06, .14, .0, .09], low=low)
    nseg = 2 if low else 4
    lift = up * .09
    for k in range(nseg + 1):
        t0 = k / nseg
        pa = chords[0][0].lerp(chords[0][1], t0) + lift
        pb = chords[1][0].lerp(chords[1][1], t0) + lift
        if k in (0, nseg) or not low:
            angle_iron(S, pa, pb, .10, .016, 'rust', up, low=low)
        if k < nseg:
            t1 = (k + 1) / nseg
            qa = chords[0][0].lerp(chords[0][1], t1) + lift * 1.3
            qb = chords[1][0].lerp(chords[1][1], t1) + lift * 1.3
            flat_bar(S, pa, qb, .075, .014, 'rust', normal=up)
            if not (low or k == 2):
                flat_bar(S, pb + lift * .25, qa + lift * .25, .075, .014, 'rust_dark', normal=up)
            if not low:
                mid = (pa + qb) / 2 + lift * .2
                S.box(mid, (.16, .16, .03), 'rust_dark')
    if not low:
        # the snapped brace sticking up from the broken end, and loose members in the leaves
        flat_bar(S, chords[0][1] + lift, chords[0][1] + lift + (ax * .3 + up * .9).normalized() * .7, .075, .014, 'rust', normal=side)
        flat_bar(S, Vector((-7.0, .9, .03)), Vector((-5.8, 1.9, .03)), .075, .014, 'rust_dark')
        angle_iron(S, Vector((-2.8, -5.9, .02)), Vector((-1.2, -6.4, .09)), .13, .02, 'rust_dark', Vector((0, 0, 1)),
                   tear=[.05, 0, .03, .06, 0, .02])
        flat_bar(S, Vector((5.0, -1.4, .03)), Vector((5.8, -.4, .05)), .075, .014, 'rust')
        angle_iron(S, Vector((1.6, 3.9, .02)), Vector((2.7, 4.6, .03)), .12, .018, 'rust_dark', Vector((0, 0, 1)))
    # --- outcrop: stepped granite ledges at the front (+Y, toward downtown), boulders round the clearing
    O = Part(kit, 'outcrop', sharp_deg=0)
    O.rock((.4, 8.4, 0), (3.4, 2.2, 1.0), 'granite', top='granite_top', subdiv=rs, seed=1, rot=.2, flat_top=.55, amp=.7)
    O.rock((-2.9, 7.5, 0), (1.9, 1.5, .8), 'granite', top='granite_top', subdiv=rs, seed=2, rot=1.1, flat_top=.6, amp=.8)
    O.rock((3.7, 7.1, 0), (1.5, 1.2, .7), 'granite', top='granite_top', subdiv=rs, seed=3, rot=.4, flat_top=.5, amp=.8)
    O.rock((1.4, 10.4, 0), (2.4, 1.4, .55), 'granite', top='granite_top', subdiv=max(2, rs - 1), seed=9, rot=-.3, flat_top=.5)
    O.rock((-4.6, 2.2, 0), (.75, .65, .95), 'granite', top='granite_top', subdiv=max(2, rs - 1), seed=4)   # props fallen section
    O.rock((5.8, 3.6, 0), (1.2, 1.0, .75), 'granite', top='granite_top', subdiv=rs, seed=5, rot=2.0)
    if not low:
        O.rock((-1.8, 10.2, 0), (1.0, .8, .5), 'granite', top='granite_top', subdiv=2, seed=6)
        O.rock((-5.8, -4.6, 0), (.9, .8, .6), 'granite', top='granite_top', subdiv=2, seed=8)
        O.rock((6.4, -3.2, 0), (1.0, .8, .55), 'granite', top='granite_top', subdiv=2, seed=10, flat_top=.5)
        for k in range(14):
            ang = rnd.uniform(0, math.tau)
            r = rnd.uniform(4.5, 8.8)
            s = rnd.uniform(.16, .36)
            O.rock((r * math.cos(ang), r * math.sin(ang), 0), (s * 1.3, s, s * .7), 'granite', top='granite_top',
                   subdiv=1, seed=20 + k)
    # --- mountain laurel and moss mounds hugging rocks and footings
    Sh = Part(kit, 'shrubs', sharp_deg=70)
    spots = [(-4.6, 8.8, 1.1), (5.2, 8.0, .9), (-6.6, 4.8, 1.2), (7.2, 1.8, 1.0), (-7.6, -2.0, .9), (6.8, -5.6, 1.1),
             (-3.6, -7.4, .8), (4.2, 9.8, .7)]
    for i, (x, y, r) in enumerate(spots if not low else spots[:4]):
        Sh.rock((x, y, 0), (r * 1.2, r, r * .75), 'laurel', subdiv=2 if not low else 1, seed=40 + i, amp=1.4)
    if not low:
        for i, (x, y) in enumerate([(FOOT + .7, FOOT - .2), (-FOOT - .6, -FOOT + .5), (-FOOT + .3, FOOT + .7), (FOOT - .5, -FOOT - .7)]):
            Sh.rock((x, y, 0), (.45, .35, .18), 'moss', subdiv=2, seed=60 + i, amp=.8)
    # --- interpretive sign facing the arriving trail (-Y)
    G = Part(kit, 'interpretive_sign', sharp_deg=40)
    sx, sy = 3.6, -5.2
    for dx in (-.42, .42):
        G.box((sx + dx, sy, .42), (.1, .1, .84), 'sign_wood', bevel=0 if low else .012)
    tilt = math.radians(-35)
    Rm = Matrix.Rotation(tilt, 4, 'X')   # panel leans back, reading side faces -Y and up
    ctr = Vector((sx, sy + .02, .98))
    hw, hh = .55, .36
    corners = [Vector((-hw, 0, -hh)), Vector((hw, 0, -hh)), Vector((hw, 0, hh)), Vector((-hw, 0, hh))]
    P3 = [ctr + (Rm @ c.to_4d()).to_3d() for c in corners]
    nrm = (Rm @ Vector((0, -1, 0, 0))).to_3d()
    G.face([p + nrm * .03 for p in P3], 'sign_panel', want=nrm, uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
    G.box(ctr, (1.18, .05, .80), 'sign_back', tilt=Matrix.Rotation(tilt, 4, 'X'), bevel=0 if low else .01)
    # --- bench facing the view
    B = Part(kit, 'bench', sharp_deg=40)
    bx, by = -1.4, 5.3
    for dx in (-.72, .72):
        B.box((bx + dx, by, .2), (.32, .42, .4), 'bench_stone', bevel=0 if low else .02, bottom=False, top='concrete_moss')
    for k in range(1 if low else 3):
        B.box((bx, by - .15 + k * .15, .44), (1.9, .13 if not low else .45, .06), 'bench_wood', bevel=0 if low else .01)
    # markers
    marker('viewpoint', (.4, 8.4, SLAB_TOP + 1.6))
    marker('sign', (ctr.x, ctr.y, ctr.z))
    marker('seat', (bx, by, .47))
    marker('entrance', (0, -9.6, 0))
    marker('tower_centre', (0, 0, 0))
    for part in (C, F, L, S, O, Sh, G, B):
        part.build()
    # colliders
    for i, (x, y) in enumerate([(FOOT, FOOT), (-FOOT, FOOT), (-FOOT, -FOOT), (FOOT, -FOOT)]):
        collider(f'footing_{i}-colonly', (x, y, .45), (1.1, 1.1, .9))
    collider('overlook_slab-colonly', (.4, 8.4, SLAB_TOP / 2), (5.6, 3.4, SLAB_TOP), rot=.2)
    collider('bench-colonly', (bx, by, .235), (1.9, .45, .47))
    meta = metadata(low)
    return K.export(name, meta, NAME)


def bearing_to_downtown():
    lat, lon = SITE_LATLON
    dz = (DOWNTOWN_LATLON[0] - lat) * 111000
    dx = (DOWNTOWN_LATLON[1] - lon) * 111000 * math.cos(math.radians(lat))
    return (math.degrees(math.atan2(dx, dz)) % 360), math.hypot(dx, dz)


def metadata(low):
    b, dist = bearing_to_downtown()
    return {
        'family': NAME, 'lod': int(low), 'footprint_m': [22, 23],
        'origin': 'Centre of the four footings at grade.',
        'entrance_godot_m': blender_to_godot((0, -9.6, 0)),
        'viewpoint_godot_m': blender_to_godot((.4, 8.4, SLAB_TOP + 1.6)),
        'viewpoint_facing': 'marker basis -Z (asset front). Rotate the asset so -Z points to bearing %.1f deg (downtown).' % b,
        'double_sided': False,
        'reference_status': ('Per codex-0115: the Fire Tower Trail ends at remains of the former lookout, not a standing tower. '
                             'Footing spacing, leg members, fallen section, sign and bench are modelled interpretations.'),
        'references': REFERENCES,
        'collision': 'Four footing boxes, overlook slab, bench. Steel remnants and small rocks visual only.',
        'emission': 'None (unlit ruin).',
        'nodes': ['clearing', 'footings', 'leg_stubs', 'fallen_section', 'outcrop', 'shrubs', 'interpretive_sign', 'bench'],
        'layout': f'game/assets/v2/landmarks/{NAME}_layout.json',
    }


def write_layout(reports):
    b, dist = bearing_to_downtown()
    lat, lon = SITE_LATLON
    gx = (lon - DOWNTOWN_LATLON[1]) * 111000 * math.cos(math.radians(lat))
    gz = -(lat - DOWNTOWN_LATLON[0]) * 111000
    doc = {
        'name': NAME,
        'units': 'metres, Godot axes (Y up, -Z front); origin = centre of the four footings',
        'size': atlas.size, 'regions': atlas.layout(), 'origin': 'top-left',
        'site': {'lat_lon_approx': list(SITE_LATLON), 'godot_world_m_approx': [round(gx, 1), None, round(gz, 1)],
                 'note': 'Approximate former lookout site on the Fire Tower Trail; not in game/data/landmarks.json. Verify against trail GIS before placement.'},
        'placement': {'heading_note': 'Rotate so asset -Z faces downtown Greenville.',
                      'bearing_to_downtown_deg': round(b, 1), 'distance_to_downtown_m': round(dist)},
        'entrance': {'godot_m': blender_to_godot((0, -9.6, 0)), 'note': 'Fire Tower Trail arrival; sign faces this way.'},
        'viewpoint': {'godot_m': blender_to_godot((.4, 8.4, SLAB_TOP + 1.6)), 'eye_height_m': 1.6, 'stand_on': 'overlook_slab-colonly',
                      'facing': 'marker -Z = asset front = downtown', 'use': 'Paris Mountain vista camera'},
        'terrain_flat_pad_godot_m': {'shape': 'circle', 'centre': [0, 0, 0], 'radius': 10.5, 'y': 0,
                                     'blend_m': 6, 'note': 'Summit clearing; let terrain fall away beyond the outcrop (-Z) for the overlook.'},
        'clearing_radius_m': 9,
        'markers': K.node_positions(['viewpoint', 'sign', 'seat', 'entrance', 'tower_centre']),
        'lod1': f'game/assets/v2/landmarks/{NAME}_lod1.glb',
        'triangles': {'lod0': reports[0]['triangles'], 'lod1': reports[1]['triangles']},
    }
    path = OUT / f'{NAME}_layout.json'
    path.write_text(json.dumps(doc, indent=2) + '\n')
    return path


if __name__ == '__main__':
    paint()
    reports = [build(False), build(True)]
    layout = write_layout(reports)
    K.write_catalog(K.catalog_entry(NAME, reports, layout))
    print('PARIS_DONE', reports[0]['triangles'], reports[1]['triangles'])
