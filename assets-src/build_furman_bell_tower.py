"""Furman University Bell Tower on its Furman Lake peninsula, Lakeside Amphitheater
shell and lakeside walk. Stylised (Firewatch / Sable / A Short Hike): cream scored
stucco, crisp white trim, patinated copper roof and gilt finial, brick lake wall.

Run: OCIO=assets-src/preview.ocio blender -b --python-exit-code 1 -P assets-src/build_furman_bell_tower.py

Blender authoring frame: Z up, +Y = asset front (exports to Godot -Z). Origin is the
tower's ground centre (the landmark's lat/lon), not the footprint centre; the layout
JSON gives the footprint bounds. Front (+Y) is the peninsula tip / open lake; the
shore, lakeside walk and amphitheater lie behind (-Y).
"""
from pathlib import Path
import sys, math, json
import numpy as np
from mathutils import Vector, Matrix
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_furman_kit as K
from build_furman_kit import Atlas, Painter, Part, Kit, marker, collider, blender_to_godot, lines_mask, P
import bpy, bmesh

NAME = 'furman_bell_tower'
OUT = P.OUT / 'landmarks'
H = 27.5            # strip height for the tower's continuous paint
TOWER_TOP = 26.82   # 88 ft
REFERENCES = [
    'https://greenville360.com/history/furmanbelltower/',
    'https://www.scpictureproject.org/greenville-county/furman-bell-tower.html',
    'https://www.furman.edu/news/history-of-the-bell-tower/',
    'https://www.furman.edu/academics/music/facilities/lakeside-amphitheater/',
]

# ----------------------------------------------------------------------------- atlas
atlas = Atlas(2048)
atlas.add('tower', (0, 0, 512, 2048), scale=6.8, mode='strip', inset=6)
atlas.add('tower_trim', (512, 0, 256, 2048), scale=6.8, mode='strip', inset=6)
atlas.grid([
    ('stone', 1.6), ('copper', 2.0, 'side'), ('copper_dark', 1.0), ('interior', 2.0), ('belfry_inner', 2.0),
    ('bronze', 1.0), ('gilt', .6), ('door', 1.0, 'fit'), ('brick', 2.0), ('coping', 2.0),
    ('paving', 4.0), ('amph_white', 3.0), ('stage_wood', 3.0), ('seat_stone', 2.0), ('lawn', 4.0),
    ('iron', 1.0), ('lamp_glass', .5), ('fixture', .5), ('lens', .3), ('bench_wood', 1.0),
    ('hedge', 1.5), ('ceiling', 2.0), ('amph_trim', 3.0), ('curb', 2.0), ('plaque', 1.0, 'fit'),
], x0=768, y0=0, cols=5)


def uplight(u, v, base, trim=False):
    """Warm night wash from eight ground uplights at +-1.5 m on each face."""
    x = (u - .5) * 6.8
    z = np.maximum(v * H, 0)
    e = np.zeros_like(x)
    for xi in (-1.5, 1.5):
        sig = .30 + .15 * z
        e += 1.25 * np.exp(-((x - xi) / sig) ** 2) * np.exp(-z / 11.0) * np.clip(z / .4, 0, 1)
    e += .07 * np.exp(-z / 16.0)
    if trim:
        e = e.mean(axis=1, keepdims=True) * np.ones_like(e) * 1.3
    e = np.clip(e, 0, 1.2)
    warm = np.array([1.0, .80, .56], np.float32)
    return base * warm * (e[..., None] * .85)


def pat_tower(p, name, u, v, base, height, rough, occ):
    x = (u - .5) * 6.8
    z = v * H
    course = np.floor(z / .5)
    hl = lines_mask(z, .5, .022)
    vl = lines_mask(x + (course % 2) * .5, 1.0, .02) * (z > .6)
    joint = np.maximum(hl, vl)
    base *= (1 - joint[..., None] * .07)
    height -= joint * 1.2
    # warm dust band at the foot and a faint cool shadow tone above each cornice
    grime = np.clip(1 - z / 1.3, 0, 1) * .10
    base *= (1 - grime[..., None] * np.array([.6, .9, 1.3]))
    tone = p.blobs(*u.shape, 60) * .025
    base *= (1 + tone[..., None])
    occ -= joint * 30


def pat_trim(p, name, u, v, base, height, rough, occ):
    z = v * H
    base *= (1 - np.clip(1 - z / 1.0, 0, 1)[..., None] * .08)


def pat_stone(p, name, u, v, base, height, rough, occ):
    X, Z = u * 1.6, v * 1.6
    row = np.floor(Z / .35)
    j = np.maximum(lines_mask(Z, .35, .03), lines_mask(X + (row % 2) * .45, .9, .03))
    speck = p.rng.normal(0, 1, u.shape).astype(np.float32)
    base *= (1 + speck[..., None] * .025)
    blk = ((row * 7 + np.floor((X + (row % 2) * .45) / .9) * 13) % 5 - 2) * .02
    base *= (1 + blk[..., None])
    base *= (1 - j[..., None] * .22)
    height -= j * 2
    occ -= j * 50


def pat_copper(p, name, u, v, base, height, rough, occ):
    X = u * 2.0
    seam = lines_mask(X, .42, .035)
    base[:] = base * (1 - seam[..., None] * 0) + seam[..., None] * (np.array([140, 200, 176]) - base) * .8
    height += seam * 2.5
    streak = p.blobs(*u.shape, 30)
    streak = np.repeat(streak[:, ::1].mean(axis=0, keepdims=True), u.shape[0], 0) * .6 + streak * .4
    base *= (1 + streak[..., None] * np.array([.05, .08, .07]))


def pat_brick(p, name, u, v, base, height, rough, occ):
    X, Z = u * 2.0, v * 2.0
    row = np.floor(Z / .075)
    bx = X + (row % 2) * .11
    col = np.floor(bx / .22)
    mortar = np.maximum(lines_mask(Z, .075, .011), lines_mask(bx, .22, .011))
    tone = (((row * 17 + col * 31) % 11) / 10 - .5) * .16
    base *= (1 + tone[..., None])
    mcol = np.array([198, 186, 168], np.float32)
    base[:] = base * (1 - mortar[..., None]) + mcol * mortar[..., None]
    height -= mortar * 1.5
    occ -= mortar * 40


def pat_paving(p, name, u, v, base, height, rough, occ):
    X, Z = u * 4.0, v * 4.0
    j = np.maximum(lines_mask(X, .6, .018), lines_mask(Z, .6, .018))
    tone = (((np.floor(X / .6) * 7 + np.floor(Z / .6) * 11) % 7) / 6 - .5) * .06
    base *= (1 + tone[..., None])
    base *= (1 - j[..., None] * .18)
    height -= j * 1.5


def pat_scored(period):
    def f(p, name, u, v, base, height, rough, occ):
        s = p.atlas.regions[name]['scale']
        Z = v * s
        j = lines_mask(Z, period, .02)
        base *= (1 - j[..., None] * .06)
        height -= j
    return f


def pat_planks(width, dark=.18):
    def f(p, name, u, v, base, height, rough, occ):
        s = p.atlas.regions[name]['scale']
        Z = v * s
        X = u * s
        idx = np.floor(Z / width)
        j = lines_mask(Z, width, .012)
        ends = lines_mask(X + (idx % 3) * .7, 2.1, .01)
        tone = ((idx * 13 % 7) / 6 - .5) * .12
        base *= (1 + tone[..., None])
        base *= (1 - np.maximum(j, ends)[..., None] * dark)
        height -= np.maximum(j, ends) * 1.2
    return f


def pat_door(p, name, u, v, base, height, rough, occ):
    j = np.zeros_like(u)
    for a in (.08, .5, .92):
        j = np.maximum(j, (np.abs(u - a) < .025).astype(np.float32))
    for b in (.06, .38, .70, .94):
        j = np.maximum(j, (np.abs(v - b) < .02).astype(np.float32))
    base *= (1 - j[..., None] * .35)
    height += j * 2
    hinge = ((np.abs(u - .47) < .02) & (np.abs(v - .45) < .04)) | ((np.abs(u - .53) < .02) & (np.abs(v - .45) < .04))
    base[hinge] = [200, 170, 90]


def pat_hedge(p, name, u, v, base, height, rough, occ):
    b = p.blobs(*u.shape, 9) * .6 + p.blobs(*u.shape, 4) * .4
    base *= (1 + b[..., None] * .22)
    height += b * 3
    occ += b * 30


def pat_lawn(p, name, u, v, base, height, rough, occ):
    b = p.blobs(*u.shape, 18)
    base *= (1 + b[..., None] * np.array([.10, .07, .12]))


def pat_ceiling(p, name, u, v, base, height, rough, occ):
    X, Z = u * 2.0, v * 2.0
    j = np.maximum(lines_mask(X, .75, .08), lines_mask(Z, .75, .08))
    base *= (1 - (1 - j[..., None]) * .10)
    height += j * 2


def pat_plaque(p, name, u, v, base, height, rough, occ):
    from PIL import Image, ImageDraw, ImageFont
    sl, w, h = p.region(name)
    im = Image.new('RGB', (w, h), (58, 50, 40))
    d = ImageDraw.Draw(im)
    font = ImageFont.truetype(str(P.ROOT / 'game/ui/fonts/fraunces/Fraunces.ttf'), 30)
    small = ImageFont.truetype(str(P.ROOT / 'game/ui/fonts/sourcesans3/SourceSans3.ttf'), 17)
    d.rectangle([10, 10, w - 11, h - 11], outline=(198, 164, 96), width=4)
    d.text((w // 2, 70), 'FURMAN', font=font, anchor='mm', fill=(214, 182, 110))
    d.text((w // 2, 110), 'BELL TOWER', font=font, anchor='mm', fill=(214, 182, 110))
    d.text((w // 2, 160), '1854  -  1965', font=small, anchor='mm', fill=(200, 170, 104))
    base[:] = np.asarray(im, np.float32)


def paint():
    p = Painter(atlas, seed=1854)
    p.paint('tower', (236, 224, 196), vary=.02, pattern=pat_tower, rough=.85,
            emissive=lambda u, v, b: uplight(u, v, b))
    p.paint('tower_trim', (247, 243, 233), vary=.015, pattern=pat_trim, rough=.8,
            emissive=lambda u, v, b: uplight(u, v, b, trim=True))
    p.paint('stone', (178, 172, 160), vary=.04, pattern=pat_stone, rough=.9, normal=1.2)
    p.paint('copper', (92, 160, 134), vary=.06, pattern=pat_copper, rough=.55, metal=.25,
            emissive=(6, 9, 7))
    p.paint('copper_dark', (62, 118, 98), vary=.05, rough=.5, metal=.3)
    p.paint('interior', (40, 36, 38), vary=.03, rough=.95, ao=.6)
    p.paint('belfry_inner', (70, 56, 46), vary=.06, rough=.9, ao=.7, emissive=(118, 74, 36))
    p.paint('bronze', (122, 86, 48), vary=.08, rough=.42, metal=.85, emissive=(40, 24, 10))
    p.paint('gilt', (216, 176, 90), vary=.05, rough=.32, metal=.9, emissive=(40, 30, 14))
    p.paint('door', (92, 58, 40), vary=.05, pattern=pat_door, rough=.6)
    p.paint('brick', (152, 72, 52), vary=.05, pattern=pat_brick, rough=.9, normal=1.3)
    p.paint('coping', (190, 186, 178), vary=.04, pattern=pat_scored(.9), rough=.85)
    p.paint('paving', (206, 192, 168), vary=.05, pattern=pat_paving, rough=.9)
    p.paint('amph_white', (240, 236, 226), vary=.02, pattern=pat_scored(.6), rough=.85, emissive=(20, 16, 10))
    p.paint('stage_wood', (160, 118, 80), vary=.04, pattern=pat_planks(.16), rough=.7)
    p.paint('seat_stone', (198, 190, 174), vary=.04, pattern=pat_scored(.45), rough=.9)
    p.paint('lawn', (98, 138, 66), vary=.08, pattern=pat_lawn, rough=.95)
    p.paint('iron', (34, 40, 38), vary=.03, rough=.5, metal=.6)
    p.paint('lamp_glass', (255, 238, 196), vary=0, rough=.2, emissive=(255, 200, 128))
    p.paint('fixture', (58, 52, 46), vary=.04, rough=.5, metal=.5)
    p.paint('lens', (255, 242, 214), vary=0, rough=.2, emissive=(255, 214, 150))
    p.paint('bench_wood', (134, 92, 58), vary=.05, pattern=pat_planks(.12, .3), rough=.7)
    p.paint('hedge', (60, 96, 54), vary=.06, pattern=pat_hedge, rough=.95, normal=.8)
    p.paint('ceiling', (226, 214, 190), vary=.02, pattern=pat_ceiling, rough=.9, emissive=(64, 46, 26))
    p.paint('amph_trim', (250, 247, 240), vary=.01, rough=.8, emissive=(24, 19, 12))
    p.paint('curb', (170, 166, 158), vary=.04, pattern=pat_scored(1.2), rough=.9)
    p.paint('plaque', (58, 50, 40), vary=0, pattern=pat_plaque, rough=.4, metal=.6)
    p.save(OUT, NAME, emissive=True)


# ----------------------------------------------------------------------------- geometry helpers
def archivolt(part, origin, n, uc, spring, r, band, proud, region, seg):
    """Crisp trim ring around an arch, standing `proud` in front of the wall plane."""
    O = Vector(origin)
    n = Vector(n).normalized()
    up = Vector((0, 0, 1))
    u = up.cross(n).normalized()
    def pt(a, rr, d):
        return O + u * (uc + rr * math.cos(a)) + up * (spring + rr * math.sin(a)) + n * d
    for i in range(seg):
        a0 = math.pi - math.pi * i / seg
        a1 = math.pi - math.pi * (i + 1) / seg
        part.face([pt(a0, r, proud), pt(a1, r, proud), pt(a1, r + band, proud), pt(a0, r + band, proud)], region, want=n)
        part.face([pt(a0, r + band, 0), pt(a0, r + band, proud), pt(a1, r + band, proud), pt(a1, r + band, 0)], region,
                  want=(u * math.cos((a0 + a1) / 2) + up * math.sin((a0 + a1) / 2)))
        part.face([pt(a0, r, 0), pt(a0, r, proud), pt(a1, r, proud), pt(a1, r, 0)], region,
                  want=-(u * math.cos((a0 + a1) / 2) + up * math.sin((a0 + a1) / 2)))


def faces4():
    """(outward normal, along-axis) for the four tower faces."""
    return [(Vector((0, 1, 0)), Vector((-1, 0, 0))), (Vector((0, -1, 0)), Vector((1, 0, 0))),
            (Vector((1, 0, 0)), Vector((0, 1, 0))), (Vector((-1, 0, 0)), Vector((0, -1, 0)))]


def column(part, c, z0, z1, r, low, region='tower_trim'):
    x, y = c
    if low:
        part.cyl((x, y, z0), r, z1 - z0, region, seg=6)
        return
    part.box((x, y, z0 + .12), (r * 2.6, r * 2.6, .24), region, bevel=.025, bottom=False)
    part.cyl((x, y, z0 + .24), r * 1.12, .08, region, seg=16, r2=r)
    part.cyl((x, y, z0 + .32), r, z1 - z0 - .62, region, seg=16, r2=r * .88)
    part.cyl((x, y, z1 - .30), r * .88, .12, region, seg=16, r2=r * 1.15)
    part.box((x, y, z1 - .09), (r * 2.7, r * 2.7, .18), region, bevel=.02)


def bell(part, c, r, low):
    x, y, z = c
    seg = 8 if low else 14
    part.cyl((x, y, z), r, r * .25, 'bronze', seg=seg, r2=r * .86, caps=False, bottom=True)
    part.cyl((x, y, z + r * .25), r * .86, r * .95, 'bronze', seg=seg, r2=r * .58, caps=False)
    part.cyl((x, y, z + r * 1.2), r * .58, r * .22, 'bronze', seg=seg, r2=r * .05, caps=False)
    part.box((x, y, z + r * 1.45), (r * .3, r * .3, r * .3), 'fixture')


# ----------------------------------------------------------------------------- tower
def build_tower(kit, low):
    T = Part(kit, 'tower', strip_height=H, sharp_deg=35)
    seg = 4 if low else 9
    bev = 0 if low else .03
    # Plinth and steps
    T.box((0, 0, .075), (8.0, 8.0, .15), 'stone', bevel=bev, bottom=False)
    T.box((0, 0, .325), (7.3, 7.3, .35), 'stone', bevel=bev, bottom=False)
    z0 = .5
    # --- colonnaded loggia 0.5 .. 5.1
    LH, LT, LZ = 3.1, .6, 4.6
    ops = [(-1.8, 1.2, 0, 2.9), (0, 1.2, 0, 2.9), (1.8, 1.2, 0, 2.9)]
    for n, u in faces4():
        front = abs(n.y) > .5
        width = 2 * LH if front else 2 * (LH - LT)
        T.arch_wall(n * (LH - LT / 2) + Vector((0, 0, z0)), n, width, LZ, LT, ops, 'tower', seg=seg,
                    close_ends=front, back_region='tower')
        # columns before the piers, archivolts over each arch
        for uc in (-.9, .9):
            p = n * (LH + .22) + u * uc
            column(T, (p.x, p.y), z0, z0 + 3.55, .19, low)
        if not low:
            for uc, w, sill, spring in ops:
                archivolt(T, n * LH + Vector((0, 0, z0)), n, uc, spring, w / 2, .16, .05, 'tower_trim', seg)
            # impost band across the piers at springing
            for a, b in ((-3.1, -2.4), (-1.2, -.6), (.6, 1.2), (2.4, 3.1)):
                if not front:
                    a, b = max(a, -2.5 - .0), min(b, 2.5)
                cc = n * (LH + .03) + u * ((a + b) / 2) + Vector((0, 0, z0 + 2.9))
                size = (abs(u.x) * (b - a) + abs(n.x) * .08, abs(u.y) * (b - a) + abs(n.y) * .08, .14)
                T.box(cc, size, 'tower_trim')
        # corner pilasters (L)
        for s in (-1, 1):
            c = n * (LH + .04) + u * s * (LH - .35) + Vector((0, 0, z0 + LZ / 2))
            size = (abs(u.x) * .7 + abs(n.x) * .08, abs(u.y) * .7 + abs(n.y) * .08, LZ)
            T.box(c, size, 'tower_trim', bottom=False)
    # core, door, ceiling
    T.box((0, 0, z0 + LZ / 2), (3.6, 3.6, LZ), 'tower', bottom=False)
    T.face([(-.65, 1.805, z0), (.65, 1.805, z0), (.65, 1.805, z0 + 2.5), (-.65, 1.805, z0 + 2.5)], 'door',
           want=(0, 1, 0), uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
    T.box((0, 1.83, z0 + 2.62), (1.7, .06, .24), 'tower_trim')
    for s in (-1, 1):
        T.box((s * .76, 1.83, z0 + 1.25), (.2, .06, 2.5), 'tower_trim', bottom=False)
    T.face([(-2.5, -2.5, z0 + LZ - .01), (2.5, -2.5, z0 + LZ - .01), (2.5, 2.5, z0 + LZ - .01), (-2.5, 2.5, z0 + LZ - .01)],
           'ceiling', want=(0, 0, -1))
    if not low:
        T.face([(-.4, 1.84, z0 + 2.95), (.4, 1.84, z0 + 2.95), (.4, 1.84, z0 + 3.45), (-.4, 1.84, z0 + 3.45)], 'plaque',
               want=(0, 1, 0), uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
    # loggia entablature
    zc = z0 + LZ
    T.box((0, 0, zc + .16), (6.35, 6.35, .32), 'tower_trim', bevel=bev)
    T.box((0, 0, zc + .42), (6.75, 6.75, .2), 'tower_trim', bevel=bev)
    T.box((0, 0, zc + .6), (5.2, 5.2, .16), 'tower_trim', bevel=bev)
    zs = zc + .68                      # 5.78 shaft start
    # --- shaft
    SH, ST = 2.3, .4
    tiers = [(zs, 11.4 - zs, [(0, .78, 1.7, 4.15)]),
             (11.4, 17.0 - 11.4, [(-.52, .44, 1.45, 2.65), (.52, .44, 1.45, 2.65)])]
    for n, u in faces4():
        front = abs(n.y) > .5
        width = 2 * SH if front else 2 * (SH - ST)
        for zb, hh, op in tiers:
            T.arch_wall(n * (SH - ST / 2) + Vector((0, 0, zb)), n, width, hh, ST, op, 'tower', seg=seg,
                        close_ends=front, back_region='interior')
            for uc, w, sill, spring in op:
                # dark interior card behind each window
                O = n * (SH - ST - .35) + Vector((0, 0, zb))
                pts = [O + u * (uc - w / 2 - .1) + Vector((0, 0, sill - .1)), O + u * (uc + w / 2 + .1) + Vector((0, 0, sill - .1)),
                       O + u * (uc + w / 2 + .1) + Vector((0, 0, spring + w / 2 + .1)), O + u * (uc - w / 2 - .1) + Vector((0, 0, spring + w / 2 + .1))]
                T.face(pts, 'interior', want=n)
                if not low:
                    archivolt(T, n * SH + Vector((0, 0, zb)), n, uc, spring, w / 2, .12, .04, 'tower_trim', seg)
                    sc = n * (SH + .06) + u * uc + Vector((0, 0, zb + sill - .06))
                    T.box(sc, (abs(u.x) * (w + .3) + abs(n.x) * .16, abs(u.y) * (w + .3) + abs(n.y) * .16, .12), 'tower_trim')
        for s in (-1, 1):
            c = n * (SH + .045) + u * s * (SH - .28) + Vector((0, 0, (zs + 17.0) / 2))
            T.box(c, (abs(u.x) * .56 + abs(n.x) * .09, abs(u.y) * .56 + abs(n.y) * .09, 17.0 - zs), 'tower_trim', bottom=False)
        if not low:
            # Lombard corbel-arch friezes under the string course, belfry sill and main cornice
            for ztop in (11.28, 16.99, 21.9):
                count = 9
                span = 3.4
                w = span / count
                for k in range(count):
                    uc = -span / 2 + (k + .5) * w
                    archivolt(T, n * SH + Vector((0, 0, ztop - .30)), n, uc, 0, w / 2 - .045, .045, .045, 'tower_trim', 5)
                for k in range(count + 1):
                    uc = -span / 2 + k * w
                    c = n * (SH + .025) + u * uc + Vector((0, 0, ztop - .25))
                    T.box(c, (abs(u.x) * .07 + abs(n.x) * .05, abs(u.y) * .07 + abs(n.y) * .05, .16), 'tower_trim')
    T.box((0, 0, 11.4), (4.95, 4.95, .24), 'tower_trim', bevel=bev)
    # --- belfry sill cornice
    T.box((0, 0, 17.13), (5.1, 5.1, .26), 'tower_trim', bevel=bev)
    T.box((0, 0, 17.36), (5.45, 5.45, .2), 'tower_trim', bevel=bev)
    zb = 17.46
    BH, BT = 21.9 - zb, .42
    bops = [(-.66, 1.0, .5, 2.95), (.66, 1.0, .5, 2.95)]
    for n, u in faces4():
        front = abs(n.y) > .5
        width = 2 * SH if front else 2 * (SH - BT)
        T.arch_wall(n * (SH - BT / 2) + Vector((0, 0, zb)), n, width, BH, BT, bops, 'tower', seg=seg,
                    close_ends=front, back_region='belfry_inner', reveal='tower_trim')
        cz = zb + .5
        p = n * (SH + .1)
        column(T, (p.x, p.y), cz, zb + 2.95, .11, low)
        if not low:
            for uc, w, sill, spring in bops:
                archivolt(T, n * SH + Vector((0, 0, zb)), n, uc, spring, w / 2, .11, .05, 'tower_trim', seg)
                # balustrade across the opening
                rc = n * (SH - .05) + u * uc + Vector((0, 0, cz + .62))
                T.box(rc, (abs(u.x) * w + abs(n.x) * .14, abs(u.y) * w + abs(n.y) * .14, .08), 'tower_trim')
                for k in range(5):
                    bp = n * (SH - .05) + u * (uc - w / 2 + (k + .5) * w / 5)
                    T.cyl((bp.x, bp.y, cz), .035, .58, 'tower_trim', seg=6, caps=False)
            # bifora hood
            archivolt(T, n * SH + Vector((0, 0, zb)), n, 0, 2.95, 1.25, .14, .07, 'tower_trim', seg + 3)
        for s in (-1, 1):
            c = n * (SH + .045) + u * s * (SH - .28) + Vector((0, 0, zb + BH / 2))
            T.box(c, (abs(u.x) * .56 + abs(n.x) * .09, abs(u.y) * .56 + abs(n.y) * .09, BH), 'tower_trim', bottom=False)
    T.box((0, 0, zb + .45), (3.9, 3.9, .1), 'belfry_inner')
    T.face([(-1.9, -1.9, 21.88), (1.9, -1.9, 21.88), (1.9, 1.9, 21.88), (-1.9, 1.9, 21.88)], 'belfry_inner', want=(0, 0, -1))
    # bells and frame
    T.box((0, 0, 21.2), (3.7, .18, .2), 'fixture')
    T.box((0, 0, 21.2), (.18, 3.7, .2), 'fixture')
    for s in (-1, 1):
        T.box((s * 1.2, 0, 19.6), (.14, 3.6, .14), 'fixture')
    for x, y, z, r in ([(0, 0, 18.7, .62)] + ([] if low else [(-1.05, -.9, 19.75, .34), (1.05, .9, 19.75, .34),
                                                             (1.0, -1.0, 20.2, .26), (-1.0, 1.0, 20.2, .26),
                                                             (0, 1.25, 20.45, .2), (0, -1.25, 20.45, .2)])):
        bell(T, (x, y, z), r, low)
    # --- main cornice with modillions
    T.box((0, 0, 22.05), (4.85, 4.85, .3), 'tower_trim', bevel=bev)
    if not low:
        for n, u in faces4():
            for k in range(11):
                uc = -2.35 + k * .47
                c = n * (2.55) + u * uc + Vector((0, 0, 22.33))
                T.box(c, (abs(u.x) * .13 + abs(n.x) * .36, abs(u.y) * .13 + abs(n.y) * .36, .22), 'tower_trim', bevel=.02)
    T.box((0, 0, 22.55), (5.75, 5.75, .22), 'tower_trim', bevel=bev)
    # --- bell-cast copper pyramid roof
    zr = 22.66
    e0, e1, apex = 2.95, 2.45, 25.35
    ring0 = [Vector((sx * e0, sy * e0, zr)) for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
    ring1 = [Vector((sx * e1, sy * e1, zr + .42)) for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
    top = Vector((0, 0, apex))
    for i in range(4):
        j = (i + 1) % 4
        mid = (ring0[i] + ring0[j]) / 2
        out = Vector((mid.x, mid.y, 1.2))
        T.face([ring0[i], ring0[j], ring1[j], ring1[i]], 'copper', want=out)
        T.face([ring1[i], ring1[j], top], 'copper', want=Vector((mid.x, mid.y, 2.0)))
    T.face(list(reversed(ring0)), 'copper_dark', want=(0, 0, -1))
    for i in range(4):
        T.rod(ring0[i] + Vector((0, 0, .02)), ring1[i] + Vector((0, 0, .02)), .06, 'copper_dark', seg=4 if low else 6)
        T.rod(ring1[i] + Vector((0, 0, .02)), top + Vector((0, 0, -.15)), .06, 'copper_dark', seg=4 if low else 6)
    if not low:
        for i in range(4):
            j = (i + 1) % 4
            T.rod(ring0[i], ring0[j], .05, 'copper_dark', seg=4)
    # finial
    T.box((0, 0, 25.4), (.46, .46, .3), 'copper_dark', bevel=0 if low else .03)
    T.cyl((0, 0, 25.55), .1, .12, 'gilt', seg=8)
    T.sphere((0, 0, 25.87), .2, 'gilt', seg=8 if low else 14, rings=4 if low else 8)
    T.cyl((0, 0, 26.05), .06, TOWER_TOP - 26.05, 'gilt', seg=6 if low else 10, r2=0.0)
    if not low:
        T.cyl((0, 0, 26.3), .12, .05, 'gilt', seg=10, r2=.12)
    # uplight fixtures at the plinth edge, two per face
    lights = []
    for n, u in faces4():
        for s in (-1.5, 1.5):
            p = n * 4.15 + u * s
            T.box((p.x, p.y, .08), (.34, .34, .16), 'fixture', bevel=0 if low else .02, bottom=False)
            T.face([(p.x - .12, p.y - .12, .165), (p.x + .12, p.y - .12, .165), (p.x + .12, p.y + .12, .165), (p.x - .12, p.y + .12, .165)],
                   'lens', want=(0, 0, 1))
            lights.append(Vector((p.x, p.y, .17)))
    return T, lights


# ----------------------------------------------------------------------------- walk / peninsula
RX, RY, CY = 15.0, 16.0, 1.0      # peninsula ellipse (tip lobe)
NECK, SHORE_Y = 4.6, -26.0


def peninsula_outline(step=1.6):
    """Open polyline: shore at left neck, round the tip, back to shore at right neck (CW from above)."""
    ay = math.acos(NECK / RX)          # angle where x = NECK on lower half is -ay
    start = -math.pi + ay               # (-NECK, lower) ... we go through the top: -pi+ay -> ... -ay reversed
    pts = []
    y_join = CY - RY * math.sin(ay)
    # left neck line going from shore up to join
    n = max(2, int((y_join - SHORE_Y) / step))
    for i in range(n):
        pts.append((-NECK, SHORE_Y + (y_join - SHORE_Y) * i / n))
    # ellipse from angle (pi + ay) down through pi/2 (top) to (-ay)... param: x = RX cos t, y = CY + RY sin t
    t0, t1 = math.pi + ay, -ay
    # go clockwise from left-lower (t=pi+ay) up over the top to right-lower (t=-ay): decreasing t through pi/2
    L = RX * (t0 - t1) * 1.05
    m = max(8, int(L / step))
    for i in range(m + 1):
        t = t0 - (t0 - t1) * i / m
        pts.append((RX * math.cos(t), CY + RY * math.sin(t)))
    for i in range(1, n + 1):
        pts.append((NECK, y_join + (SHORE_Y - y_join) * i / n))
    return pts


def lamp(part, x, y, low, name_idx, markers):
    part.cyl((x, y, 0), .16, .42, 'iron', seg=6 if low else 10, r2=.1)
    part.cyl((x, y, .42), .06, 2.7, 'iron', seg=6 if low else 8, r2=.05)
    part.box((x, y, 3.3), (.3, .3, .46), 'lamp_glass')
    if not low:
        for sx in (-1, 1):
            for sy in (-1, 1):
                part.box((x + sx * .15, y + sy * .15, 3.3), (.035, .035, .48), 'iron')
        part.box((x, y, 3.05), (.36, .36, .06), 'iron')
    part.cyl((x, y, 3.53), .26, .26, 'iron', seg=4 if low else 8, r2=.02)
    markers.append((f'lamp_{name_idx}', Vector((x, y, 3.3))))


def bench(part, c, yaw, low):
    x, y = c
    R = Matrix.Rotation(yaw, 3, 'Z')
    def at(dx, dy, z):
        v = R @ Vector((dx, dy, 0))
        return (x + v.x, y + v.y, z)
    for k in range(3 if not low else 1):
        part.box(at(0, -.18 + k * .15, .45), (1.8, .12 if not low else .45, .05), 'bench_wood', rot=yaw)
    for k in range(2 if not low else 1):
        part.box(at(0, .2, .65 + k * .17), (1.8, .04, .12), 'bench_wood', rot=yaw)
    for dx in (-.75, .75):
        part.box(at(dx, 0, .22), (.07, .5, .44), 'iron', rot=yaw)
        part.box(at(dx, .21, .6), (.06, .05, .5), 'iron', rot=yaw)


def build_walk(kit, low):
    W = Part(kit, 'walk', sharp_deg=40)
    markers = []
    step = 3.0 if low else 1.5
    outline = peninsula_outline(step)
    shore_l = [(-44 + i * step, SHORE_Y) for i in range(int((44 - NECK) / step) + 1)] + [(-NECK, SHORE_Y)]
    shore_r = [(NECK, SHORE_Y)] + [(NECK + (i + 1) * step, SHORE_Y) for i in range(int((44 - NECK) / step))]
    walls = [shore_l + outline[1:] + shore_r[1:]]
    colliders = []
    for poly in walls:
        for i in range(len(poly) - 1):
            a, b = Vector((*poly[i], 0)), Vector((*poly[i + 1], 0))
            d = (b - a)
            if d.length < 1e-3:
                continue
            ext = d.normalized() * .06
            W.obox(a - ext + Vector((0, 0, .3)), b + ext + Vector((0, 0, .3)), .36, .6, 'brick')
            W.obox(a - ext * 1.4 + Vector((0, 0, .64)), b + ext * 1.4 + Vector((0, 0, .64)), .48, .08, 'coping',
                   bevel=0 if low else .012)
            colliders.append(((a + b) / 2 + Vector((0, 0, .34)), (d.length + .12, .4, .68), math.atan2(d.y, d.x)))
        piers = poly[::max(1, int(7.5 / step))]
        for x, y in piers:
            W.box((x, y, .4), (.58, .58, .8), 'brick', bottom=False)
            W.box((x, y, .85), (.7, .7, .1), 'coping', bevel=0 if low else .015)
            if not low:
                W.box((x, y, .95), (.42, .42, .1), 'coping', bevel=.015)
    # paths: plaza ring, neck path, peninsula loop, shore walk
    z = .03
    def ring_quads(cx, cy, r0, r1, a0, a1, n, region='paving'):
        for i in range(n):
            t0 = a0 + (a1 - a0) * i / n
            t1 = a0 + (a1 - a0) * (i + 1) / n
            pts = [(cx + r0 * math.cos(t0), cy + r0 * math.sin(t0), z), (cx + r1 * math.cos(t0), cy + r1 * math.sin(t0), z),
                   (cx + r1 * math.cos(t1), cy + r1 * math.sin(t1), z), (cx + r0 * math.cos(t1), cy + r0 * math.sin(t1), z)]
            W.face(pts, region, want=(0, 0, 1))
    ring_quads(0, 0, 3.9, 6.2, 0, math.tau, 12 if low else 32)
    # peninsula loop path follows the ellipse, 2.6 m inside the wall
    ay = math.acos(NECK / RX)
    n = 16 if low else 48
    t0, t1 = math.pi + ay - .1, -ay + .1
    for i in range(n):
        ta = t0 - (t0 - t1) * i / n
        tb = t0 - (t0 - t1) * (i + 1) / n
        def e(t, inset):
            return (math.cos(t) * (RX - inset), CY + math.sin(t) * (RY - inset), z)
        W.face([e(ta, 2.0), e(tb, 2.0), e(tb, 4.2), e(ta, 4.2)], 'paving', want=(0, 0, 1))
        if not low:
            for inset in (1.94, 4.26):
                a, b = Vector(e(ta, inset)), Vector(e(tb, inset))
                W.obox(a + Vector((0, 0, .02)), b + Vector((0, 0, .02)), .12, .07, 'curb')
    # neck path, front spoke and cross spokes to the loop
    W.face([(-1.5, SHORE_Y - .7, z), (1.5, SHORE_Y - .7, z), (1.5, -6.0, z), (-1.5, -6.0, z)], 'paving', want=(0, 0, 1))
    zs = .036
    W.face([(-1.3, 6.1, zs), (1.3, 6.1, zs), (1.3, CY + RY - 4.1, zs), (-1.3, CY + RY - 4.1, zs)], 'paving', want=(0, 0, 1))
    W.face([(6.1, -1.3, zs), (RX - 4.1, -1.3, zs), (RX - 4.1, 1.3, zs), (6.1, 1.3, zs)], 'paving', want=(0, 0, 1))
    W.face([(-RX + 4.1, -1.3, zs), (-6.1, -1.3, zs), (-6.1, 1.3, zs), (-RX + 4.1, 1.3, zs)], 'paving', want=(0, 0, 1))
    # shore walk
    xs = [-44 + i * 4 for i in range(23)]
    for a, b in zip(xs, xs[1:]):
        W.face([(a, SHORE_Y - 3.9, z), (b, SHORE_Y - 3.9, z), (b, SHORE_Y - .7, z), (a, SHORE_Y - .7, z)], 'paving', want=(0, 0, 1))
        if not low:
            W.obox(Vector((a, SHORE_Y - 3.96, .05)), Vector((b, SHORE_Y - 3.96, .05)), .12, .07, 'curb')
    # hedges round the plaza, gaps on the four path axes
    for q in range(4):
        for off in ((25, 45, 65) if not low else (45,)):
            ang = math.radians(q * 90 + off)
            W.sphere((6.9 * math.cos(ang), 6.9 * math.sin(ang), .35), .6, 'hedge', seg=6 if low else 12, rings=3 if low else 6,
                     scale=(1.5, 1.0, .75))
    # lamps on the loop and shore walk
    lamp_pos = []
    for k in range(8):
        t = math.pi + ay - .35 - (math.pi + 2 * ay - .7) * k / 7
        lamp_pos.append((math.cos(t) * (RX - 1.55), CY + math.sin(t) * (RY - 1.55)))
    lamp_pos += [(-36, SHORE_Y - 4.35), (-18, SHORE_Y - 4.35), (-5, SHORE_Y - 4.35), (5, SHORE_Y - 4.35), (18, SHORE_Y - 4.35), (36, SHORE_Y - 4.35)]
    for i, (x, y) in enumerate(lamp_pos):
        lamp(W, x, y, low, i, markers)
    # benches facing the water
    if not low:
        for t in (2.4, 1.2, .1, 2.9 + .4):
            x, y = math.cos(t) * (RX - 4.9), CY + math.sin(t) * (RY - 4.9)
            bench(W, (x, y), math.atan2(math.sin(t), math.cos(t)) - math.pi / 2 + math.pi, low)
        for x in (-30, -12, 12, 30):
            bench(W, (x, SHORE_Y - 1.2), math.pi, low)
    return W, markers, colliders


# ----------------------------------------------------------------------------- amphitheater
AMP = Vector((-20.0, -40.0, 0))   # stage centre; shell curves toward the lake (+Y), audience -Y


def build_amph(kit, low):
    A = Part(kit, 'amphitheater', sharp_deg=35)
    cx, cy = AMP.x, AMP.y
    n = 10 if low else 24
    # stage: half disc (back) + apron
    poly = [(cx + 8.8 * math.cos(math.pi * i / n), cy + 8.8 * math.sin(math.pi * i / n)) for i in range(n + 1)]
    poly = list(reversed(poly))  # from angle pi..0 -> make CCW overall: left, over top, right
    poly = [(cx - 8.8, cy - 3.2), (cx + 8.8, cy - 3.2)] + [(cx + 8.8 * math.cos(math.pi * i / n), cy + 8.8 * math.sin(math.pi * i / n)) for i in range(n + 1)]
    A.prism(poly, 0, 1.05, 'amph_white', top='stage_wood')
    A.prism([(p[0] + 0, p[1]) for p in [(cx - 9.05, cy - 3.45), (cx + 9.05, cy - 3.45), (cx + 9.05, cy - 3.0), (cx - 9.05, cy - 3.0)]],
            1.0, 1.12, 'amph_trim')
    # front steps
    for k in range(3):
        A.box((cx, cy - 3.2 - .35 * (3 - k) + .175, .175 + .35 * k), (5.0, .35 * (3 - k) + .01, .35), 'amph_trim', bottom=False)
    # curved rear wall
    zb = 1.05
    for i in range(n):
        a0, a1 = math.pi * i / n, math.pi * (i + 1) / n
        pa = Vector((cx + 8.4 * math.cos(a0), cy + 8.4 * math.sin(a0), zb + 2.1))
        pb = Vector((cx + 8.4 * math.cos(a1), cy + 8.4 * math.sin(a1), zb + 2.1))
        A.obox(pa, pb, .45, 4.2, 'amph_white')
    # colonnade on r 7.3
    cols = 9
    for k in range(cols):
        a = math.pi * (k + .5) / cols
        x, y = cx + 7.3 * math.cos(a), cy + 7.3 * math.sin(a)
        column(A, (x, y), zb, zb + 3.9, .23, low, region='amph_trim')
        if not low:  # pilasters on both faces of the rear wall behind each column
            for rr in (8.13, 8.67):
                px, py = cx + rr * math.cos(a), cy + rr * math.sin(a)
                A.box((px, py, zb + 2.1), (.5, .12, 4.2), 'amph_trim', rot=a + math.pi / 2, bottom=False)
            px, py = cx + 8.68 * math.cos(a), cy + 8.68 * math.sin(a)
    # curved entablature and cornice (annular sector prisms)
    def annulus(r0, r1, z0, z1, region, a0=0.0, a1=math.pi):
        pts = [(cx + r1 * math.cos(a0 + (a1 - a0) * i / n), cy + r1 * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]
        pts += [(cx + r0 * math.cos(a1 - (a1 - a0) * i / n), cy + r0 * math.sin(a1 - (a1 - a0) * i / n)) for i in range(n + 1)]
        A.prism(pts, z0, z1, region)
    annulus(6.95, 8.7, zb + 3.9, zb + 4.5, 'amph_white', -.03, math.pi + .03)
    annulus(6.8, 8.9, zb + 4.5, zb + 4.72, 'amph_trim', -.04, math.pi + .04)
    # end pylons
    for s in (-1, 1):
        A.box((cx + s * 9.6, cy + .2, 3.1), (1.4, 1.4, 6.2), 'amph_white', bevel=0 if low else .03, bottom=False)
        A.box((cx + s * 9.6, cy + .2, 6.3), (1.7, 1.7, .2), 'amph_trim', bevel=0 if low else .02)
        A.box((cx + s * 9.6, cy + .2, 6.55), (1.2, 1.2, .3), 'amph_trim', bevel=0 if low else .02)
        if not low:
            for k in range(4):
                A.box((cx + s * 9.6, cy + .2 - .71, 1.2 + k * 1.2), (1.2, .04, .05), 'amph_trim')
    # seat walls on the lawn, facing the stage
    for i, r in enumerate([13.0, 16.2, 19.4, 22.6, 25.8]):
        m = 8 if low else 22
        a0, a1 = math.radians(205), math.radians(335)
        for k in range(m):
            ta, tb = a0 + (a1 - a0) * k / m, a0 + (a1 - a0) * (k + 1) / m
            xa, xb = r * math.cos(ta), r * math.cos(tb)
            if min(xa, xb) < 1.7 and max(xa, xb) > -1.7:   # centre aisle
                continue
            pa = Vector((cx + r * math.cos(ta), cy + r * math.sin(ta), .22))
            pb = Vector((cx + r * math.cos(tb), cy + r * math.sin(tb), .22))
            A.obox(pa, pb, .55, .44, 'seat_stone', bevel=0 if low else .02)
    # aisle path from the shore walk to the stage steps and down the lawn
    A.face([(cx - 1.4, cy - 27, .03), (cx + 1.4, cy - 27, .03), (cx + 1.4, cy - 4.3, .03), (cx - 1.4, cy - 4.3, .03)], 'paving', want=(0, 0, 1))
    return A


# ----------------------------------------------------------------------------- build
def aim_rotation(pos, target):
    """Blender rotation so the empty's +Y (Godot -Z forward) points at target."""
    d = (Vector(target) - Vector(pos)).normalized()
    x = d.cross(Vector((0, 0, 1)))
    if x.length < 1e-6:
        x = Vector((1, 0, 0))
    x.normalize()
    z = x.cross(d).normalized()
    return Matrix((x, d, z)).transposed().to_euler()


def build(low=False):
    P.reset()
    kit = Kit(atlas, NAME, OUT)
    name = NAME + ('_lod1' if low else '')
    T, lights = build_tower(kit, low)
    Wk, lamp_markers, wall_cols = build_walk(kit, low)
    A = build_amph(kit, low)
    for part in (T, Wk, A):
        part.build()
    # markers
    marker('bell', (0, 0, 19.6))
    marker('entrance', (0, SHORE_Y - 2.3, 0))
    marker('tower_door', (0, 1.9, .5))
    marker('amphitheater_stage', (AMP.x, AMP.y, 1.05))
    marker('viewpoint_lake', (0, CY + RY - 3.0, 1.6))
    for i, p in enumerate(lights):
        o = marker(f'light_{i}', p)
        o.rotation_euler = aim_rotation(p, (0, 0, 12))
    for nm, p in lamp_markers:
        marker(nm, p)
    # colliders
    collider('tower-colonly', (0, 0, 11.3), (6.2, 6.2, 22.6))
    collider('plinth-colonly', (0, 0, .25), (7.0, 7.0, .5))
    collider('stage-colonly', (AMP.x, AMP.y + 2.5, .52), (17.6, 12.2, 1.05))
    bm = bmesh.new()
    for c, s, rot in wall_cols:
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        m = Matrix.Translation(c) @ Matrix.Rotation(rot, 4, 'Z') @ Matrix.Diagonal((s[0], s[1], s[2], 1))
        bmesh.ops.transform(tmp, matrix=m, verts=tmp.verts)
        me = bpy.data.meshes.new('t')
        tmp.to_mesh(me)
        bm.from_mesh(me)
        tmp.free()
    me = bpy.data.meshes.new('lake_wall-colonly')
    bm.to_mesh(me)
    bm.free()
    bpy.context.collection.objects.link(bpy.data.objects.new('lake_wall-colonly', me))
    meta = metadata(low)
    return K.export(name, meta, NAME)


def metadata(low):
    return {
        'family': NAME, 'lod': int(low),
        'footprint_m': [89, 84], 'tower_height_m': TOWER_TOP,
        'origin': 'Tower ground centre (landmark lat/lon); footprint is offset toward the shore (-Z front is the peninsula tip).',
        'entrance_godot_m': blender_to_godot((0, SHORE_Y - 2.3, 0)),
        'bell_godot_m': blender_to_godot((0, 0, 19.6)),
        'nodes': ['tower', 'amphitheater', 'walk'],
        'double_sided': False,
        'reference_status': ('Reference-informed stylisation. Height follows the published 88 ft (26.8 m) replica of the 1854 '
                             'Jones and Lee Florentine tower; colonnade, window rhythm, amphitheater form and walk layout are '
                             'modelled interpretations, not surveyed.'),
        'references': REFERENCES,
        'collision': 'Solid tower and plinth boxes, stage block, continuous lake wall. Loggia, colonnade and seat walls visual.',
        'emission': ('Warm uplight wash painted on the tower walls and trim (strongest at the base, eight cones), lit belfry '
                     'interior, loggia ceiling, lamp lanterns and uplight lenses. Scale emission 0 by day to 1 at night; '
                     'optional SpotLights at light_* markers (aimed at the tower via marker basis -Z).'),
        'layout': f'game/assets/v2/landmarks/{NAME}_layout.json',
    }


def write_layout(reports):
    outline = peninsula_outline(1.6)
    poly = [(-NECK, SHORE_Y)] + outline[1:-1] + [(NECK, SHORE_Y)]
    doc = {
        'name': NAME,
        'units': 'metres, Godot axes (Y up, -Z front); origin = tower ground centre',
        'size': atlas.size,
        'regions': atlas.layout(),
        'origin': 'top-left',
        'tower': {'height_m': TOWER_TOP, 'base_m': [7.8, 7.8], 'godot_m': [0, 0, 0]},
        'entrance': {'godot_m': blender_to_godot((0, SHORE_Y - 2.3, 0)), 'facing': 'toward the tower (-Z)'},
        'peninsula_footprint_godot_m': [blender_to_godot((x, y, 0)) for x, y in poly],
        'shoreline_godot_m': {'z': -SHORE_Y, 'x_range': [-44, 44],
                              'note': 'Lake wall runs along this line west and east of the neck; water lies at z < shoreline around the peninsula.'},
        'terrain_flat_pad_godot_m': [
            {'name': 'peninsula', 'polygon_ref': 'peninsula_footprint_godot_m', 'y': 0},
            {'name': 'shore_lawn', 'min': [-47, 0, 26.0], 'max': [44, 0, 67]},
        ],
        'water': {'suggested_surface_y': -.3,
                  'note': 'Lake is terrain/water, not in this asset. Keep water outside the brick wall line (outer face = footprint polygon offset 0.18 m).'},
        'markers': K.node_positions(['bell', 'entrance', 'tower_door', 'amphitheater_stage', 'viewpoint_lake', 'light_', 'lamp_']),
        'light_aim_target_godot_m': [0, 12, 0],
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
    print('FURMAN_DONE', reports[0]['triangles'], reports[1]['triangles'])
