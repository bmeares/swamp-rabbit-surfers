"""Vardry McBee statue: life-size bronze of the 19th-century founder of Greenville seated on a
bronze bench, top hat on the bench beside him, cane leaning on the bench arm, left arm along
the bench back toward the free half (a player sit spot). Granite plinth and a slanted granite
lectern with a bronze plaque in original raised lettering.

Matches the downtown bronze-hero family (statue_charles_townes, statue_joel_poinsett):
life scale, cast bronze with green patina (same base and patina colours as bronze_atlas),
pale granite base, one material, double-sided.

Run: OCIO=assets-src/preview.ocio blender -b --python-exit-code 1 -P assets-src/build_statue_vardry_mcbee.py

Blender frame: Z up, +Y = front (Godot -Z). Origin: plinth footprint centre at grade.
"""
from pathlib import Path
import sys, math, json
import numpy as np
from mathutils import Vector, Matrix, Quaternion
sys.path.insert(0, str(Path(__file__).resolve().parent))
import opus_batch2_kit as B
from opus_batch2_kit import (Atlas, Painter, TPart as Part, Kit, marker, collider, blender_to_godot, lines_mask, P, K,
                             panel, paint_image, mix, fit_text, FONT_SERIF, FONT_SANS, Sculpt, decimate_obj, bm_to_object)
import bpy, bmesh

NAME = 'statue_vardry_mcbee'
OUT = P.OUT / 'props'
ZP = .18             # plinth top
SEAT = ZP + .46      # bench seat surface
BY = -.35            # bench seat centre (y)
BL = 2.1             # bench length
FX = .30             # figure x on the bench (his right = +X)
PLX, PLY = 1.55, .9   # plinth half extents
LECT = Vector((1.18, .5, 0))   # lectern centre
REFERENCE = 'https://www.greenvillesc.gov/1614/Public-Art'

BRONZE = (72, 64, 47)      # bronze_atlas 'steel' base
PATINA = (48, 72, 60)
POLISH = (128, 100, 62)
GRANITE = (158, 158, 150)

atlas = Atlas(1024)
atlas.grid([
    ('bronze', 1.0), ('bronze_polish', 1.0), ('bench_bronze', 1.0), ('bronze_dark', 1.0),
    ('granite', 1.5), ('granite_top', 1.5), ('granite_dark', 1.0), ('plaque', 1.0, 'fit'),
], x0=0, y0=0, cols=4, cell=256)
for k in atlas.regions.values():
    k['inset'] = 8
atlas.add('figure', (0, 512, 512, 512), 1.0, 'box', inset=8)
atlas.add('figure_polish', (512, 512, 512, 512), 1.0, 'box', inset=8)


# ----------------------------------------------------------------------------- painting
def pat_bronze(amount=.55, polish=False):
    def f(p, name, u, v, base, height, rough, occ):
        sh = u.shape
        coarse = (p.blobs(*sh, sh[0] / 12) + 1) / 2
        fine = p.rng.normal(0, 1, sh).astype(np.float32)
        pat = np.clip((coarse - .48) * 2.8, 0, amount)
        if polish:
            pat *= .15
        base[:] = base * (1 - pat[..., None]) + np.array(PATINA, np.float32) * pat[..., None]
        base += fine[..., None] * 2.2
        # streaks of verdigris running down (rain)
        st = np.clip(p.blobs(sh[0], sh[1], 6), 0, 1)
        st = np.repeat(st.mean(axis=0, keepdims=True), sh[0], 0) * np.clip(p.blobs(*sh, sh[0] / 4), 0, 1)
        if not polish:
            mix(base, st * .6, (70, 104, 88), .5)
        height += fine * .08 + coarse * .6
        rough[:] = (130 + coarse * 35) if not polish else (95 + coarse * 20)
    return f


def pat_granite(p, name, u, v, base, height, rough, occ):
    sh = u.shape
    light = np.clip((p.blobs(*sh, 2.2) - .55) * 5, 0, 1)
    dark = np.clip((p.blobs(*sh, 1.8) - .6) * 5, 0, 1)
    mix(base, light, (190, 188, 180), .35)
    mix(base, dark, (110, 110, 108), .35)
    base *= (1 + p.blobs(*sh, 30)[..., None] * .025)
    height += (light - dark) * .3


def pat_granite_top(p, name, u, v, base, height, rough, occ):
    pat_granite(p, name, u, v, base, height, rough, occ)
    # thin polished margin line
    edge = ((u < .04) | (u > .96) | (v < .04) | (v > .96)).astype(np.float32)
    base *= (1 - edge[..., None] * .06)


def plaque_draw(im, d, W, H, ss, mask=False):
    fg = 255 if mask else (214, 176, 108)
    if not mask:
        d.rectangle([0, 0, W, H], fill=(58, 60, 46))
    d.rounded_rectangle([10 * ss, 10 * ss, W - 10 * ss, H - 10 * ss], 10 * ss, outline=fg, width=5 * ss)
    d.rounded_rectangle([20 * ss, 20 * ss, W - 20 * ss, H - 20 * ss], 6 * ss, outline=fg, width=2 * ss)
    fit_text(d, (W / 2, H * .30), 'VARDRY McBEE', FONT_SERIF, 64 * ss, 750, W * .8, fg, anchor='mm', opsz=72)
    fit_text(d, (W / 2, H * .53), '1775  -  1864', FONT_SERIF, 36 * ss, 600, W * .6, fg, anchor='mm', opsz=36)
    d.line([(W * .32, H * .64), (W * .68, H * .64)], fill=fg, width=2 * ss)
    fit_text(d, (W / 2, H * .77), 'Founder of Greenville', FONT_SERIF, 36 * ss, 500, W * .75, fg, anchor='mm', opsz=36)


def paint():
    p = Painter(atlas, seed=1775)
    p.paint('bronze', BRONZE, vary=.04, pattern=pat_bronze(), rough=.55, metal=.94)
    p.paint('figure', BRONZE, vary=.04, pattern=pat_bronze(), rough=.55, metal=.94, normal=.5)
    p.paint('bronze_polish', POLISH, vary=.05, pattern=pat_bronze(polish=True), rough=.4, metal=.96)
    p.paint('figure_polish', POLISH, vary=.05, pattern=pat_bronze(polish=True), rough=.4, metal=.96)
    p.paint('bench_bronze', (66, 58, 44), vary=.04, pattern=pat_bronze(.45), rough=.55, metal=.94, normal=.5)
    p.paint('bronze_dark', (48, 44, 36), vary=.04, pattern=pat_bronze(.3), rough=.6, metal=.9)
    p.paint('granite', GRANITE, vary=.03, pattern=pat_granite, rough=.8)
    p.paint('granite_top', (166, 166, 158), vary=.03, pattern=pat_granite_top, rough=.7)
    p.paint('granite_dark', (104, 104, 100), vary=.03, pattern=pat_granite, rough=.6)
    p.paint('plaque', (58, 60, 46), vary=0, rough=.5, metal=.9)
    sl, w, h = p.region('plaque')
    img = paint_image(p, 'plaque', lambda im, d, W, H, ss: plaque_draw(im, d, W, H, ss), ss=4)
    m = B.text_mask(p, 'plaque', lambda im, d, W, H, ss: plaque_draw(im, d, W, H, ss, mask=True), ss=4)
    # patina settles in the recessed field; raised letters stay rubbed bright
    field = np.array([60, 78, 64], np.float32)
    b = p.blobs(h, w, 20)
    img = img * (1 - m[..., None]) * (1 + b[..., None] * .06) + img * m[..., None]
    img = img * (1 - m[..., None]) + (img * .9 + np.array([30, 20, 8], np.float32)) * m[..., None]
    img = np.where(m[..., None] > .5, img, img * .6 + field * .4)
    p.alb[sl] = img
    p.hgt[sl] = m * 6
    p.orm[sl][..., 1] = 150 - m * 70
    p.orm[sl][..., 2] = 240
    p.normal_strength['plaque'] = 1.2
    p.save(OUT, NAME, emissive=False)


# ----------------------------------------------------------------------------- figure
def Q(axis, ang):
    return Matrix.Rotation(ang, 3, axis).to_quaternion()


def build_figure(kit, low):
    """Seated gentleman in frock coat, stock and trousers; figure frame origin = seat point under the pelvis."""
    F = B.Body((FX, BY - .02, SEAT))
    seg = 12 if low else 20
    # torso in a frock coat
    F.ell((0, -.03, .11), (.17, .16, .11), seg=seg)
    F.ell((0, -.045, .26), (.155, .12, .13), seg=seg)
    F.ell((0, -.07, .43), (.185, .12, .15), seg=seg)
    F.cap((-.15, -.08, .525), (.15, -.08, .525), .068, seg=seg)
    for s in (-1, 1):
        F.ball((s * .19, -.08, .505), .07, seg=seg)
        F.cap((s * .05, .0, .585), (s * .08, .055, .47), .009, .011, seg=10)                 # lapel roll
        F.cap((s * .08, .055, .47), (s * .025, .078, .36), .011, .008, seg=10)
        F.ell((s * .19, .04, .03), (.03, .17, .12), seg=seg)                                # coat skirts at the sides
        F.ell((s * .13, .13, .135), (.075, .15, .022), rot=Q('X', -.05), seg=seg)          # coat fronts over the thighs
    F.ell((0, .02, .40), (.09, .052, .1), seg=seg)                                           # waistcoat
    if not low:
        for z in (.2, .27, .34):
            F.ball((.03, .07 - (z - .2) * .1, z), .012, seg=8, rings=6)
        F.ball((-.03, .058, .40), .006, seg=6, rings=4)                                     # watch chain fob
    F.ell((0, -.165, .1), (.17, .04, .12), seg=seg)                                          # coat tails behind
    # collar, high stock and a small cravat bow
    F.cap((0, -.07, .57), (0, -.06, .64), .058, seg=seg)
    F.ell((0, -.055, .615), (.07, .068, .045), seg=seg)
    F.ell((0, .0, .612), (.03, .02, .016), seg=12)
    for s in (-1, 1):
        F.ell((s * .022, .004, .612), (.022, .012, .014), rot=Q('Y', s * .5), seg=10)
    # head (scaled 1.1 about the chin pivot)
    F.scaled_about((0, -.05, .66), 1.1, (0, .005, -.03))
    F.ell((0, -.06, .815), (.08, .094, .1), seg=seg)
    F.ell((0, -.03, .765), (.064, .066, .064), seg=seg)
    F.ell((0, .02, .724), (.028, .02, .02), seg=12)
    F.cap((0, .038, .81), (0, .052, .788), .010, .013, seg=12)
    F.ell((0, .028, .834), (.054, .014, .012), seg=12)
    F.ell((0, .034, .758), (.022, .008, .006), seg=10)
    for s in (-1, 1):
        F.ell((s * .078, -.06, .80), (.01, .02, .03), seg=10)
        F.ell((s * .064, -.03, .775), (.012, .024, .04), seg=10)
        F.ell((s * .055, -.04, .862), (.032, .05, .026), rot=Q('Y', s * .4), seg=12)
    F.ell((0, -.075, .85), (.086, .094, .074), seg=seg)
    F.ell((0, -.12, .80), (.068, .04, .068), seg=seg)
    F.scaled_about((0, 0, 0), 1.0)
    # legs
    ankle_z = -(SEAT - ZP) + .09
    for s in (-1, 1):
        hip = Vector((s * .095, 0, .1))
        knee = Vector((s * .12, .42, .1))
        ankle = Vector((s * .135, .50, ankle_z))
        F.cap(hip, knee, .092, .08, seg=seg)
        F.ball(knee, .08, seg=seg)
        F.cap(knee + Vector((0, .01, -.02)), ankle, .07, .058, seg=seg)
        F.ell(ankle + Vector((0, .015, 0)), (.058, .058, .025), seg=seg)
        F.ell(ankle + Vector((0, .075, -.05)), (.05, .12, .038), seg=seg)
        F.box(ankle + Vector((0, -.02, -.07)), (.08, .07, .035))
    # right arm (+X), hand on the right thigh
    sh, el, wr = Vector((.2, -.08, .5)), Vector((.25, .07, .32)), Vector((.17, .33, .2))
    F.cap(sh, el, .058, .052, seg=seg)
    F.cap(el, wr, .05, .042, seg=seg)
    F.ell(wr, (.048, .03, .04), seg=seg)
    F.ell(wr + Vector((-.01, .07, -.01)), (.04, .06, .02), seg=seg)
    F.cap(wr + Vector((-.03, .1, -.015)), wr + Vector((.0, .135, -.03)), .016, .013, seg=10)
    F.cap(wr + Vector((-.045, .04, -.005)), wr + Vector((-.055, .085, -.012)), .012, seg=10)
    # left arm (-X) along the bench back, hand over the top rail
    sh, el, wr = Vector((-.2, -.08, .5)), Vector((-.42, -.2, .49)), Vector((-.64, -.28, .47))
    F.cap(sh, el, .058, .052, seg=seg)
    F.cap(el, wr, .05, .042, seg=seg)
    F.ell(wr, (.03, .05, .04), seg=seg)
    F.ell(wr + Vector((-.06, -.02, 0)), (.06, .045, .02), seg=seg)
    F.ell(wr + Vector((-.07, -.06, -.035)), (.045, .018, .04), seg=seg)
    return F.realise('figure', kit.material, voxel=.011 if low else .0055, smooth_iters=4 if low else 6, smooth_factor=.5)


def figure_object(kit, low):
    obj = build_figure(kit, low)
    tris = decimate_obj(obj, 1100 if low else 8200)
    # cylindrical UVs around the figure axis (continuous patina), polished touch points
    me = obj.data
    uvl = me.uv_layers.get('UVMap') or me.uv_layers.new(name='UVMap')
    c0 = Vector((FX, BY, 0))
    touch = [Vector((FX + s * .12, BY + .40, SEAT + .17)) for s in (-1, 1)] + [Vector((FX, BY + .05, SEAT + .79))]
    for poly in me.polygons:
        cc = poly.center
        pol = False
        reg = 'figure_polish' if pol else 'figure'
        us = []
        for li in poly.loop_indices:
            p = me.vertices[me.loops[li].vertex_index].co
            us.append((math.atan2(p.y - c0.y, p.x - c0.x) / math.tau + .5, (p.z - ZP) / 1.4))
        umin = min(u for u, _ in us)
        if max(u for u, _ in us) - umin > .5:
            us = [(u + 1 if u < .5 else u, v) for u, v in us]
        for li, (u, v) in zip(poly.loop_indices, us):
            uu = (u % 1.0) if u <= 1 else min(u - 1 + 0, 1)
            uu = min(max(u if u <= 1 else u - 1, 0), 1)
            uvl.data[li].uv = atlas.uv(reg, uu * .96 + .02, min(max(v, 0), 1) * .96 + .02)
        poly.use_smooth = True
    return obj, tris


# ----------------------------------------------------------------------------- hard surface
def plinth(part, low):
    ch = .03
    part.box((0, 0, ZP / 2), (2 * PLX, 2 * PLY, ZP), 'granite', bevel=0 if low else ch, top='granite_top', bottom=False)
    if not low:
        # a darker polished border reveal at the foot
        part.box((0, 0, .02), (2 * PLX + .06, 2 * PLY + .06, .04), 'granite_dark', bottom=False)


def lectern(part, low):
    """Slanted granite lectern on the plinth with the bronze plaque."""
    c = LECT
    w, d = .7, .3
    zf, zb = ZP + .32, ZP + .46
    y0, y1 = c.y - d / 2, c.y + d / 2
    x0, x1 = c.x - w / 2, c.x + w / 2
    V = [(x0, y1, ZP), (x1, y1, ZP), (x1, y1, zf), (x0, y1, zf), (x0, y0, ZP), (x1, y0, ZP), (x1, y0, zb), (x0, y0, zb)]
    V = [Vector(v) for v in V]
    part.face([V[0], V[1], V[2], V[3]], 'granite', want=(0, 1, 0))
    part.face([V[4], V[5], V[6], V[7]], 'granite', want=(0, -1, 0))
    part.face([V[0], V[4], V[7], V[3]], 'granite', want=(-1, 0, 0))
    part.face([V[1], V[5], V[6], V[2]], 'granite', want=(1, 0, 0))
    part.face([V[3], V[2], V[6], V[7]], 'granite_top', want=(0, 1, 2.5))
    # plaque: thin bronze slab on the slanted top
    tilt = math.atan2(zb - zf, d)
    n = Vector((0, math.sin(tilt), math.cos(tilt)))
    along = Vector((0, -math.cos(tilt), math.sin(tilt)))
    ctr = Vector((c.x, c.y, (zf + zb) / 2)) + n * .012
    pw, ph = .6, .25
    corners = [ctr - Vector((pw / 2, 0, 0)) - along * ph / 2, ctr + Vector((pw / 2, 0, 0)) - along * ph / 2,
               ctr + Vector((pw / 2, 0, 0)) + along * ph / 2, ctr - Vector((pw / 2, 0, 0)) + along * ph / 2]
    part.face(corners, 'plaque', want=n, uvs=[(1, 0), (0, 0), (0, 1), (1, 1)])
    if not low:
        # plaque edges
        for a, b in zip(corners, corners[1:] + corners[:1]):
            part.face([a, b, b - n * .012, a - n * .012], 'bronze_dark', want=(a + b) / 2 - ctr)
    return ctr + n * .01, n


def bench(part, low):
    """Cast bronze bench: slatted seat and reclined back, scrolled end frames."""
    L = BL
    y0 = BY
    zs = SEAT
    if low:
        part.box((0, y0, zs - .03), (L, .48, .06), 'bench_bronze')
        part.box((0, y0 - .25, zs + .23), (L, .05, .42), 'bench_bronze')
        for s in (-1, 1):
            part.box((s * (L / 2 - .07), y0, (zs + ZP) / 2), (.06, .5, zs - ZP), 'bronze_dark')
        return
    for k in range(5):
        yy = y0 - .19 + k * .095
        part.box((0, yy, zs - .02), (L, .085, .04), 'bench_bronze', bevel=.008)
    back_tilt = math.radians(10)
    for k in range(4):
        zz = .1 + k * .1
        yy = y0 - .25 - zz * math.tan(back_tilt)
        part.box((0, yy, zs + zz), (L, .03, .085), 'bench_bronze', bevel=.008, tilt=Matrix.Rotation(-back_tilt, 4, 'X'))
    for s in (-1, 1):
        x = s * (L / 2 - .07)
        # legs, seat rail, back post, scrolled arm
        part.obox((x, y0 + .2, ZP), (x, y0 + .17, zs - .04), .06, .06, 'bronze_dark')
        part.obox((x, y0 - .2, ZP), (x, y0 - .22, zs - .04), .06, .06, 'bronze_dark')
        part.obox((x, y0 - .23, zs - .04), (x, y0 - .33, zs + .45), .06, .05, 'bronze_dark')
        part.obox((x, y0 + .25, zs - .045), (x, y0 - .25, zs - .045), .07, .05, 'bronze_dark')
        part.obox((x, y0 + .21, zs + .21), (x, y0 - .26, zs + .23), .06, .045, 'bronze_dark')
        part.obox((x, y0 + .19, zs - .03), (x, y0 + .21, zs + .21), .045, .045, 'bronze_dark')
        # scroll at the arm front
        part.cyl((x - .03, y0 + .23, zs + .19), .045, .06, 'bronze_dark', seg=10) if False else \
            part.rod((x - .03, y0 + .23, zs + .19), (x + .03, y0 + .23, zs + .19), .045, 'bronze_dark', seg=10)
        # foot pads
        for yy in (y0 + .2, y0 - .21):
            part.box((x, yy, ZP + .015), (.1, .1, .03), 'bronze_dark')
    # stretcher under the seat
    part.obox((-(L / 2 - .07), y0, ZP + .12), ((L / 2 - .07), y0, ZP + .12), .04, .04, 'bronze_dark')


def hat_and_cane(part, low):
    # top hat standing upright on the bench to his right
    hx, hy = FX + .43, BY - .04
    seg = 10 if low else 22
    part.cyl((hx, hy, SEAT), .145, .012, 'bronze', seg=seg)                  # brim
    if not low:
        part.cyl((hx, hy, SEAT + .012), .145, .018, 'bronze', seg=seg, r2=.11)  # curled brim edge
    part.cyl((hx, hy, SEAT + .012), .088, .03, 'bronze_dark', seg=seg, r2=.088, caps=False)   # band
    part.cyl((hx, hy, SEAT + .042), .088, .135, 'bronze', seg=seg, r2=.095)                   # crown
    # cane leaning against the right arm of the bench
    if not low:
        a = Vector((BL / 2 + .05, BY + .34, ZP))
        b = Vector((BL / 2 - .02, BY + .16, SEAT + .2))
        part.rod(a, b, .012, 'bronze_dark', seg=8)
        prev = b
        for k in range(1, 7):
            t = k / 6 * math.pi
            p = b + Vector((0, -.04 + .04 * math.cos(t), .04 * math.sin(t)))
            part.rod(prev, p, .013, 'bronze_polish', seg=8)
            prev = p
        part.cyl((a.x, a.y, ZP), .015, .03, 'bronze_dark', seg=8)


def build(low=False):
    P.reset()
    kit = Kit(atlas, NAME, OUT)
    name = NAME + ('_lod1' if low else '')
    Part.only = None
    base = Part(kit, 'plinth', sharp_deg=40)
    plinth(base, low)
    plaque_c, plaque_n = lectern(base, low)
    bn = Part(kit, 'bench', sharp_deg=40)
    bench(bn, low)
    hat_and_cane(bn, low)
    for part in (base, bn):
        o = part.build()
        o.data.calc_loop_triangles()
        print('PART_TRIS', name, o.name, len(o.data.loop_triangles))
    fig, t = figure_object(kit, low)
    print('PART_TRIS', name, 'figure', t)
    marker('plaque', plaque_c)
    marker('seat', (-.46, BY + .02, SEAT))
    marker('photo', (0, PLY + 2.6, 1.5))
    collider('plinth-colonly', (0, 0, ZP / 2), (2 * PLX, 2 * PLY, ZP))
    collider('bench_seat-colonly', (0, BY, (SEAT + ZP) / 2), (BL, .5, SEAT - ZP))
    collider('bench_back-colonly', (0, BY - .28, SEAT + .23), (BL, .08, .46))
    collider('figure-colonly', (FX, BY + .1, SEAT + .45), (.5, .6, .9))
    collider('lectern-colonly', (LECT.x, LECT.y, ZP + .23), (.7, .3, .46))
    meta = {
        'family': 'downtown bronze heroes', 'lod': int(low),
        'reference': REFERENCE,
        'representation': ('Original modeled study: a seated 19th-century gentleman in frock coat and stock, top hat on the '
                           'bench and cane at the arm. Not a scan or reproduction of the Main Street sculpture.'),
        'materials': 'Original procedural cast bronze with green patina (bronze_atlas colours), rubbed-bright touch points, granite; no photographic pixels.',
        'footprint_m': [2 * PLX, 2 * PLY],
        'origin': 'Plinth footprint centre at grade. -Z front: the figure faces the viewer.',
        'plaque_text': 'VARDRY McBEE / 1775 - 1864 / Founder of Greenville (original raised lettering)',
        'seat': ('seat marker: free (west, -X) half of the bench at seat height; marker basis -Z is the seated facing. '
                 'The figure leaves the left half open and rests his arm on the bench back toward it.'),
        'collision': 'Plinth, bench seat and back, figure block, lectern. Rideable plinth is 18 cm.',
        'double_sided': True,
        'placement': ('No statue_vardry_mcbee entry exists in game/data/landmarks.json yet. The McBee statue sits on Main '
                      'Street downtown (approximately 34.8497 N, -82.3990 W, near Court Street); face -Z to the sidewalk.'),
    }
    return P.export('props', name, meta, texture_stem=NAME)


def write_layout(reports):
    doc = {
        'name': NAME,
        'units': 'metres, Godot axes (Y up, -Z front); origin = plinth footprint centre at grade',
        'size': atlas.size,
        'regions': atlas.layout(),
        'origin': 'top-left',
        'markers': K.node_positions(['plaque', 'seat', 'photo']),
        'marker_notes': {'seat': 'Player sit point (seat surface), -Z facing.', 'plaque': 'Front of the plaque face (read point).',
                         'photo': 'Suggested photo-hunt camera spot, eye height.'},
        'footprint_godot_m': {'min': [-PLX, 0, -PLY], 'max': [PLX, 0, PLY]},
        'terrain_flat_pad_godot_m': [{'name': 'plinth', 'min': [-PLX - .5, 0, -PLY - .5], 'max': [PLX + .5, 0, PLY + .5], 'y': 0}],
        'lod1': f'game/assets/v2/props/{NAME}_lod1.glb',
        'triangles': {'lod0': reports[0]['triangles'], 'lod1': reports[1]['triangles']},
    }
    path = OUT / f'{NAME}_layout.json'
    path.write_text(json.dumps(doc, indent=2) + '\n')
    return path


if __name__ == '__main__':
    paint()
    reports = [build(False), build(True)]
    layout = write_layout(reports)
    B.write_props_catalog(B.props_catalog_entry(NAME, reports, layout))
    print('MCBEE_DONE', reports[0]['triangles'], reports[1]['triangles'])
