"""Greenville Zoo entrance on Cleveland Park Drive: a low, welcoming entry plaza. Curved
"Greenville Zoo" sign on two fieldstone piers, ticket building with a mono-pitch (shed) roof
and three ticket windows, an original animal-silhouette frieze wall plus cut-out silhouettes,
turnstiles with guide rails, planters, perimeter fence, lamps and benches.

Run: OCIO=assets-src/preview.ocio blender -b --python-exit-code 1 -P assets-src/build_greenville_zoo_gate.py

Blender frame: Z up, +Y = asset front (Godot -Z) = the Cleveland Park Drive side; visitors walk
toward -Y into the zoo. Origin: centre of the gate line at grade.
"""
from pathlib import Path
import sys, math, json
import numpy as np
from mathutils import Vector, Matrix
sys.path.insert(0, str(Path(__file__).resolve().parent))
import opus_batch2_kit as B
from opus_batch2_kit import (Atlas, Painter, TPart as Part, Kit, marker, collider, blender_to_godot, lines_mask, P, K,
                             panel, framed_opening, shed_roof, bench, lamp_post, paint_image, mix, font, fit_text,
                             FONT_SERIF, FONT_SANS)
import bpy, bmesh

NAME = 'greenville_zoo_gate'
OUT = P.OUT / 'landmarks'
PZ = .08
PX0, PX1, PY0, PY1 = -14.0, 14.0, -6.5, 8.0
RAMP = .45
PIER_X = 3.3
PIER_W = 1.3
PIER_H = 3.3
TX0, TX1, TY0, TY1 = -11.8, -4.3, -3.8, 1.0    # ticket building
REFERENCES = [
    'https://www.greenvillezoo.com/',
    'https://www.greenvillesc.gov/1406/Greenville-Zoo',
]

# ----------------------------------------------------------------------------- atlas
atlas = Atlas(2048)
atlas.grid([
    ('stone', 2.0), ('cap', 1.5), ('paver', 3.0), ('paver_band', 1.5), ('stucco', 3.0), ('trim', 1.0), ('roof', 3.0), ('soffit', 2.0),
    ('steel', 1.0), ('lamp_glass', .4), ('bench_wood', 1.0), ('planter', 2.0), ('flowers', 1.0), ('shrub', 1.5), ('grass', 1.0), ('mulch', 2.0),
    ('ticket_window', 1.0, 'fit'), ('door', 1.0, 'fit'), ('awning', 1.0), ('counter', 1.0), ('silhouette', 4.0), ('rail', 1.0), ('rubber', 1.0), ('leaf', 1.5),
    ('fence', 2.0), ('paw', 1.2), ('terracotta', 2.0), ('bin', 1.0), ('lens', .3), ('bronze', 1.0), ('palm', 1.0), ('interior', 1.0),
], x0=0, y0=0, cols=8)
atlas.add('palm_trunk', (1792, 1632, 256, 208), 1.0, 'box')
atlas.add('spare', (1792, 1840, 256, 208), 1.0, 'box')
atlas.add('zoo_sign', (0, 1024, 2048, 256), 1.0, 'fit', inset=4)
atlas.add('zoo_sign_back', (0, 1280, 2048, 160), 1.0, 'fit', inset=4)
atlas.add('frieze', (0, 1440, 2048, 192), 1.0, 'fit', inset=4)
atlas.add('tickets_sign', (0, 1632, 1024, 160), 1.0, 'fit', inset=4)
atlas.add('map_board', (1024, 1632, 384, 416), 1.0, 'fit', inset=6)
atlas.add('hours', (1408, 1632, 384, 416), 1.0, 'fit', inset=6)
atlas.add('logo', (0, 1792, 256, 256), 1.0, 'fit', inset=6)
atlas.add('plaque', (256, 1792, 256, 256), 1.0, 'fit', inset=6)
atlas.add('welcome', (512, 1792, 512, 256), 1.0, 'fit', inset=6)

SAND = (224, 198, 150)
FOREST = (38, 74, 56)
CREAM = (246, 236, 208)
GOLD = (222, 180, 96)
TERRA = (178, 96, 64)
ROOF = (150, 80, 54)
SIL = (52, 44, 36)


# ----------------------------------------------------------------------------- silhouettes (original outlines)
# Unit outlines, feet at y=0, x centred; drawn as polygons (x right, y up).
def giraffe():
    return [(-.42, 0), (-.36, .78), (-.46, .9), (-.52, .98), (-.46, 1.02), (-.36, .96), (-.12, 1.0), (.2, 1.02), (.3, 1.08),
            (.42, 1.9), (.4, 2.02), (.46, 2.1), (.44, 2.18), (.5, 2.2), (.52, 2.14), (.6, 2.12), (.74, 2.06), (.76, 2.0),
            (.62, 1.98), (.52, 1.9), (.44, 1.1), (.4, .96), (.38, .78), (.44, 0), (.36, 0), (.3, .7), (.16, .74), (.1, .74),
            (-.2, .72), (-.26, .72), (-.3, 0)]


def elephant():
    return [(-.62, 0), (-.6, .52), (-.7, .6), (-.74, .7), (-.7, .96), (-.56, 1.1), (-.2, 1.18), (.2, 1.14), (.42, 1.2), (.56, 1.18),
            (.72, 1.06), (.78, .9), (.8, .62), (.86, .36), (.94, .16), (1.02, .1), (.98, .04), (.88, .08), (.8, .22), (.72, .44),
            (.64, .52), (.6, .5), (.6, 0), (.44, 0), (.44, .44), (.2, .5), (-.3, .5), (-.36, 0)]


def lion():
    return [(-.66, 0), (-.62, .34), (-.74, .42), (-.9, .5), (-.96, .62), (-.9, .64), (-.8, .54), (-.62, .5), (-.5, .56), (.2, .56),
            (.26, .72), (.36, .82), (.52, .84), (.64, .76), (.7, .64), (.66, .5), (.6, .4), (.52, .34), (.5, 0), (.38, 0), (.36, .3),
            (-.4, .3), (-.46, 0)]


def flamingo():
    return [(-.02, 0), (-.02, .56), (-.18, .64), (-.24, .78), (-.12, .86), (.08, .84), (.14, .78), (.1, 1.18), (.18, 1.3), (.3, 1.3),
            (.34, 1.22), (.28, 1.16), (.22, 1.2), (.2, 1.1), (.24, .8), (.18, .64), (.04, .56), (.04, 0)]


def monkey():
    return [(-.18, 0), (-.22, .3), (-.3, .5), (-.28, .7), (-.18, .78), (-.22, .9), (-.14, 1.0), (-.02, .98), (.02, .88), (-.04, .8),
            (.08, .72), (.2, .6), (.36, .7), (.46, .9), (.52, .88), (.42, .64), (.26, .46), (.14, .34), (.16, 0), (.06, 0), (.02, .3),
            (-.08, .3), (-.08, 0)]


def tortoise():
    return [(-.5, 0), (-.46, .08), (-.4, .26), (-.2, .38), (.1, .38), (.32, .26), (.4, .16), (.52, .2), (.62, .18), (.62, .1),
            (.5, .06), (.4, .06), (.36, 0), (.26, 0), (.24, .06), (-.2, .06), (-.24, 0)]


SILHOUETTES = {'giraffe': giraffe, 'elephant': elephant, 'lion': lion, 'flamingo': flamingo, 'monkey': monkey, 'tortoise': tortoise}


def draw_sil(d, fn, x, y, s, fill, flip=False):
    pts = fn()
    d.polygon([(x + (-px if flip else px) * s, y - py * s) for px, py in pts], fill=fill)


# ----------------------------------------------------------------------------- painting
def pat_stone(p, name, u, v, base, height, rough, occ):
    from PIL import Image, ImageDraw
    sl, w, h = p.region(name)
    rng = np.random.default_rng(31)
    im = Image.new('L', (w * 2, h * 2), 0)
    tone = Image.new('L', (w * 2, h * 2), 128)
    d, dt = ImageDraw.Draw(im), ImageDraw.Draw(tone)
    y = 0
    while y < h * 2:
        rh = rng.uniform(34, 60)
        x = -rng.uniform(0, 40)
        while x < w * 2:
            rw = rng.uniform(50, 110)
            box = [x + 3, y + 3, x + rw - 3, y + rh - 3]
            d.rounded_rectangle(box, radius=12, fill=255)
            dt.rounded_rectangle(box, radius=12, fill=int(rng.uniform(80, 180)))
            x += rw
        y += rh
    m = np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255
    t = np.asarray(tone.resize((w, h), Image.LANCZOS), np.float32) / 128 - 1
    base *= (1 + t[..., None] * np.array([.2, .18, .16]))
    warm = np.clip(p.blobs(h, w, 30), 0, 1)
    mix(base, warm * m, (176, 148, 116), .3)
    mix(base, 1 - m, (118, 110, 98))
    height += m * 4
    occ -= (1 - m) * 60


def pat_paver(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    X, Z = u * s, v * s
    # 30x60 cm running bond pavers, three warm tones
    row = np.floor(Z / .3)
    bx = X + (row % 2) * .3
    col = np.floor(bx / .6)
    j = np.maximum(lines_mask(Z, .3, .012), lines_mask(bx, .6, .012))
    k = (row * 5 + col * 3) % 3
    tones = np.array([[0, 0, 0], [-10, -8, -6], [8, 6, 2]], np.float32)
    base += tones[k.astype(int)]
    base *= (1 + p.blobs(*u.shape, 30)[..., None] * .03)
    mix(base, j, (150, 138, 120))
    height -= j * 1.5
    occ -= j * 30


def pat_band(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    X, Z = u * s, v * s
    j = np.maximum(lines_mask(Z, .15, .012), lines_mask(X, .15, .012))
    base *= (1 + (((np.floor(X / .15) + np.floor(Z / .15)) % 2) * .06 - .03)[..., None])
    mix(base, j, (110, 70, 50))
    height -= j


def pat_paw(p, name, u, v, base, height, rough, occ):
    """Paw prints along a path (cell = 1.2 m of path), alternating left/right."""
    from PIL import Image, ImageDraw
    sl, w, h = p.region(name)
    im = Image.new('L', (w * 3, h * 3), 0)
    d = ImageDraw.Draw(im)
    W, H = w * 3, h * 3
    for k, (cx, cy) in enumerate(((W * .36, H * .72), (W * .64, H * .24))):
        r = W * .075
        d.ellipse([cx - r, cy - r * .8, cx + r, cy + r * .9], fill=255)
        for a in (-50, -18, 18, 50):
            t = math.radians(a - 90)
            px, py = cx + math.cos(t) * r * 1.55, cy + math.sin(t) * r * 1.45
            d.ellipse([px - r * .38, py - r * .45, px + r * .38, py + r * .45], fill=255)
    m = np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255
    pat_paver(p, name, u, v, base, height, rough, occ)
    mix(base, m, (120, 74, 52))
    height -= m * 1.5


def pat_stucco(p, name, u, v, base, height, rough, occ):
    sh = u.shape
    b = p.blobs(*sh, 3) * .5 + p.blobs(*sh, 1.5) * .5
    base *= (1 + b[..., None] * .025)
    height += b * 1.2
    s = p.atlas.regions[name]['scale']
    Z = v * s
    grime = np.clip(1 - Z / .6, 0, 1)
    base *= (1 - grime[..., None] * .05)


def pat_roof(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    X = u * s
    m = np.mod(X, .4)
    seam = (m < .03).astype(np.float32)
    sh = ((m >= .03) & (m < .05)).astype(np.float32)
    mix(base, seam, (186, 108, 76))
    base *= (1 - sh[..., None] * .14)
    height += seam * 4


def pat_fence(p, name, u, v, base, height, rough, occ):
    pass


def pat_flowers(p, name, u, v, base, height, rough, occ):
    sh = u.shape
    b = p.blobs(*sh, 5)
    mix(base, np.clip((b - .1) * 3, 0, 1), (70, 116, 58))
    for col, thr, sc in (((236, 96, 72), .45, 4), ((250, 204, 84), .5, 3), ((244, 150, 180), .55, 3), ((250, 244, 236), .6, 3)):
        f = p.blobs(*sh, sc)
        mix(base, np.clip((f - thr) * 8, 0, 1), col)
    height += b * 3


def pat_leaf(p, name, u, v, base, height, rough, occ):
    sh = u.shape
    b = p.blobs(*sh, 6) * .6 + p.blobs(*sh, 2.5) * .4
    base *= (1 + b[..., None] * .22)
    mix(base, np.clip((p.blobs(*sh, 4) - .4) * 4, 0, 1), (120, 160, 74), .5)
    height += b * 3
    occ += b * 20


def pat_palm(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    X = u * s
    rib = lines_mask(X, .12, .02)
    base *= (1 - rib[..., None] * .25)
    base *= (1 + p.blobs(*u.shape, 10)[..., None] * .08)


def pat_boots(p, name, u, v, base, height, rough, occ):
    X, Z = u * 1.0, v * 1.0
    a = np.mod(X * 6 + Z * 5, 1)
    b = np.mod(X * 6 - Z * 5, 1)
    cross = np.minimum(np.abs(a - .5), np.abs(b - .5))
    ridge = np.clip(1 - cross * 6, 0, 1)
    base *= (1 - ridge[..., None] * .3)
    height -= ridge * 3
    occ -= ridge * 40


def pat_grass(p, name, u, v, base, height, rough, occ):
    sh = u.shape
    st = np.sin(u * 220 + p.blobs(*sh, 8) * 4) * .5 + .5
    base *= (.8 + .35 * st[..., None])
    mix(base, np.clip((p.blobs(*sh, 6) - .45) * 3, 0, 1), (196, 176, 110), .4)


def pat_ticket_window(p, name, u, v, base, height, rough, occ):
    """Ticket window: glazed upper, talk grille, a brass tray slot; interior glimpse."""
    g0 = np.array([54, 66, 72], np.float32)
    g1 = np.array([112, 136, 148], np.float32)
    base[:] = g0 + (g1 - g0) * v[..., None]
    streak = np.clip(1 - np.abs((u - v * .7) - .2) * 7, 0, 1) * .3
    base *= (1 + streak[..., None])
    fr = .06
    bar = ((u < fr) | (u > 1 - fr) | (v < fr) | (v > 1 - fr) | (np.abs(u - .5) < .02) & (v > .5)).astype(np.float32)
    mix(base, bar, FOREST)
    grille = ((np.hypot((u - .5) * 1.4, v - .4) < .09) & (np.mod(u * 60, 1) < .5)).astype(np.float32)
    mix(base, grille, (180, 160, 110))
    tray = ((np.abs(u - .5) < .18) & (v < .12) & (v > .06)).astype(np.float32)
    mix(base, tray, (190, 160, 90))
    height += bar * 3
    rough[:] = np.where(bar > .5, 170, 40)


def tw_emit(u, v, base):
    fr = .06
    bar = ((u < fr) | (u > 1 - fr) | (v < fr) | (v > 1 - fr))
    e = np.zeros(u.shape + (3,), np.float32)
    e[:] = np.array([255, 196, 122], np.float32) * (.55 + .45 * v)[..., None]
    e[bar] = 0
    return e


def pat_door(p, name, u, v, base, height, rough, occ):
    base[:] = np.array(FOREST, np.float32)
    for (a, b, c, d) in ((.16, .84, .1, .44), (.16, .84, .52, .9)):
        edge = (((np.abs(u - a) < .02) | (np.abs(u - b) < .02)) & (v > c) & (v < d)) | (((np.abs(v - c) < .012) | (np.abs(v - d) < .012)) & (u > a) & (u < b))
        base *= (1 - edge[..., None] * .35)
    knob = ((u - .86) ** 2 * 4 + (v - .48) ** 2 < .0012).astype(np.float32)
    mix(base, knob, GOLD)
    mix(base, ((np.abs(u - .5) < .3) & (np.abs(v - .7) < .06)).astype(np.float32), CREAM)


def paint_signs(p):
    def zsign(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=FOREST)
        d.rectangle([10 * ss, 10 * ss, W - 10 * ss, H - 10 * ss], outline=GOLD, width=6 * ss)
        d.rectangle([24 * ss, 24 * ss, W - 24 * ss, H - 24 * ss], outline=(92, 128, 92), width=2 * ss)
        fit_text(d, (W / 2, H * .5), 'GREENVILLE  ZOO', FONT_SERIF, 190 * ss, 800, W * .68, CREAM, anchor='mm', opsz=144)
        # little silhouettes each side of the name
        draw_sil(d, giraffe, W * .09, H * .86, 88 * ss, GOLD)
        draw_sil(d, elephant, W * .91, H * .86, 110 * ss, GOLD, flip=True)
    sl, w, h = p.region('zoo_sign')
    p.alb[sl] = paint_image(p, 'zoo_sign', zsign, ss=2)
    p.orm[sl][..., 1] = 140

    def zback(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=FOREST)
        d.rectangle([8 * ss, 8 * ss, W - 8 * ss, H - 8 * ss], outline=GOLD, width=5 * ss)
        fit_text(d, (W / 2, H * .52), 'THANKS FOR VISITING  ·  COME BACK SOON', FONT_SERIF, 96 * ss, 700, W * .8, CREAM, anchor='mm', opsz=96)
    sl, w, h = p.region('zoo_sign_back')
    p.alb[sl] = paint_image(p, 'zoo_sign_back', zback, ss=2)
    p.orm[sl][..., 1] = 140

    def frieze(im, d, W, H, ss):
        # terracotta band, dark cut-metal silhouettes, grass line, sun discs
        for i in range(H):
            t = i / H
            c = tuple(int(TERRA[k] * (1.06 - .12 * t)) for k in range(3))
            d.line([(0, i), (W, i)], fill=c)
        d.rectangle([0, 0, W, 10 * ss], fill=(120, 64, 44))
        d.rectangle([0, H - 12 * ss, W, H], fill=(120, 64, 44))
        base = H - 22 * ss
        d.rectangle([0, base, W, base + 10 * ss], fill=SIL)
        order = [('tortoise', 60), ('giraffe', 70), ('flamingo', 72), ('elephant', 88), ('monkey', 80), ('lion', 84),
                 ('giraffe', 64), ('tortoise', 58), ('elephant', 80), ('flamingo', 66), ('lion', 80), ('monkey', 74)]
        x = 90 * ss
        step = (W - 180 * ss) / (len(order) - 1)
        for i, (k, sc) in enumerate(order):
            draw_sil(d, SILHOUETTES[k], x, base, sc * ss, SIL, flip=(i % 2 == 1))
            x += step
        for i in range(8):
            cx = (130 + i * 250) * ss
            d.ellipse([cx - 16 * ss, 26 * ss, cx + 16 * ss, 58 * ss], fill=(236, 170, 96))
    sl, w, h = p.region('frieze')
    p.alb[sl] = paint_image(p, 'frieze', frieze, ss=2)
    p.orm[sl][..., 1] = 180
    mask = B.text_mask(p, 'frieze', lambda im, d, W, H, ss: [draw_sil(d, SILHOUETTES[k], (90 + i * (W / ss - 180) / 11) * ss, H - 22 * ss, sc * ss, 255, flip=i % 2 == 1)
                                                             for i, (k, sc) in enumerate([('tortoise', 60), ('giraffe', 70), ('flamingo', 72), ('elephant', 88), ('monkey', 80), ('lion', 84),
                                                                                          ('giraffe', 64), ('tortoise', 58), ('elephant', 80), ('flamingo', 66), ('lion', 80), ('monkey', 74)])], ss=2)
    p.hgt[sl] += mask * 4
    p.orm[sl][..., 2] = mask * 160
    p.orm[sl][..., 1] = 180 - mask * 60

    def tickets(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=FOREST)
        d.rectangle([6 * ss, 6 * ss, W - 6 * ss, H - 6 * ss], outline=GOLD, width=4 * ss)
        fit_text(d, (W * .56, H * .52), 'TICKETS  ·  ADMISSION', FONT_SERIF, 96 * ss, 700, W * .7, CREAM, anchor='mm', opsz=96)
        draw_sil(d, lion, W * .1, H * .82, 70 * ss, GOLD)
    sl, w, h = p.region('tickets_sign')
    p.alb[sl] = paint_image(p, 'tickets_sign', tickets)

    def zmap(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=(238, 230, 204))
        d.rectangle([0, 0, W, 64 * ss], fill=FOREST)
        fit_text(d, (W / 2, 33 * ss), 'ZOO MAP', FONT_SERIF, 44 * ss, 700, W * .8, CREAM, anchor='mm')
        d.rounded_rectangle([24 * ss, 84 * ss, W - 24 * ss, H - 24 * ss], 20 * ss, fill=(196, 214, 164))
        path = [(W * .5, H * .9), (W * .5, H * .7), (W * .3, H * .55), (W * .35, H * .32), (W * .62, H * .26), (W * .75, H * .48), (W * .5, H * .7)]
        d.line(path, fill=(236, 214, 170), width=16 * ss, joint='curve')
        for (x, y), (k, c) in zip(path[2:6], [('giraffe', (206, 150, 70)), ('elephant', (120, 120, 126)), ('lion', (206, 150, 70)), ('monkey', (110, 80, 60))]):
            d.ellipse([x - 34 * ss, y - 34 * ss, x + 34 * ss, y + 34 * ss], fill=(250, 244, 226), outline=FOREST, width=3 * ss)
            draw_sil(d, SILHOUETTES[k], x, y + 22 * ss, 22 * ss if k != 'giraffe' else 18 * ss, c)
        d.ellipse([W * .5 - 12 * ss, H * .9 - 12 * ss, W * .5 + 12 * ss, H * .9 + 12 * ss], fill=(206, 60, 44))
        fit_text(d, (W * .5 + 20 * ss, H * .9), 'YOU ARE HERE', FONT_SANS, 22 * ss, 700, W * .4, (60, 50, 40), anchor='lm')
    sl, w, h = p.region('map_board')
    p.alb[sl] = paint_image(p, 'map_board', zmap)

    def hours(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=(238, 230, 204))
        d.rectangle([0, 0, W, 64 * ss], fill=TERRA)
        fit_text(d, (W / 2, 33 * ss), 'OPEN DAILY', FONT_SERIF, 44 * ss, 700, W * .8, CREAM, anchor='mm')
        for i, t in enumerate(['9:30 am  -  4:30 pm', 'Last admission 4:00 pm', '', 'Please do not feed', 'the animals', '', 'Strollers and wagons', 'welcome']):
            fit_text(d, (W / 2, (110 + i * 38) * ss), t, FONT_SANS, 30 * ss, 600, W * .86, (56, 52, 44), anchor='mm')
    sl, w, h = p.region('hours')
    p.alb[sl] = paint_image(p, 'hours', hours)

    def logo(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=FOREST)
        d.ellipse([12 * ss, 12 * ss, W - 12 * ss, H - 12 * ss], outline=GOLD, width=6 * ss)
        draw_sil(d, giraffe, W * .5, H * .82, 42 * ss, GOLD)
    sl, w, h = p.region('logo')
    p.alb[sl] = paint_image(p, 'logo', logo)

    def plaque(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=(96, 72, 44))
        d.rectangle([8 * ss, 8 * ss, W - 8 * ss, H - 8 * ss], outline=(214, 180, 110), width=4 * ss)
        fit_text(d, (W / 2, H * .3), 'GREENVILLE', FONT_SERIF, 34 * ss, 700, W * .8, (230, 200, 130), anchor='mm')
        fit_text(d, (W / 2, H * .5), 'ZOO', FONT_SERIF, 50 * ss, 800, W * .8, (230, 200, 130), anchor='mm')
        fit_text(d, (W / 2, H * .72), 'CLEVELAND PARK', FONT_SANS, 22 * ss, 700, W * .8, (230, 200, 130), anchor='mm')
    sl, w, h = p.region('plaque')
    p.alb[sl] = paint_image(p, 'plaque', plaque)
    p.orm[sl][..., 2] = 200
    p.orm[sl][..., 1] = 110

    def welcome(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=CREAM)
        d.rectangle([6 * ss, 6 * ss, W - 6 * ss, H - 6 * ss], outline=FOREST, width=5 * ss)
        fit_text(d, (W / 2, H * .38), 'WELCOME', FONT_SERIF, 72 * ss, 800, W * .8, FOREST, anchor='mm')
        fit_text(d, (W / 2, H * .7), 'Entrance  ›', FONT_SANS, 44 * ss, 700, W * .8, TERRA, anchor='mm')
    sl, w, h = p.region('welcome')
    p.alb[sl] = paint_image(p, 'welcome', welcome)


def paint():
    p = Painter(atlas, seed=1960)
    p.paint('stone', (156, 140, 118), vary=.04, pattern=pat_stone, rough=.92, normal=1.3)
    p.paint('cap', (184, 176, 162), vary=.03, rough=.85)
    p.paint('paver', (206, 186, 156), vary=.03, pattern=pat_paver, rough=.9)
    p.paint('paver_band', (164, 98, 70), vary=.03, pattern=pat_band, rough=.9)
    p.paint('stucco', SAND, vary=.03, pattern=pat_stucco, rough=.92)
    p.paint('trim', FOREST, vary=.02, rough=.65)
    p.paint('roof', ROOF, vary=.03, pattern=pat_roof, rough=.5, metal=.3)
    p.paint('soffit', (236, 222, 190), vary=.02, rough=.85, emissive=(40, 28, 16))
    p.paint('steel', (40, 56, 48), vary=.02, rough=.45, metal=.7)
    p.paint('lamp_glass', (255, 234, 186), vary=0, rough=.3, emissive=(255, 200, 124))
    p.paint('bench_wood', (152, 104, 64), vary=.05, rough=.75)
    p.paint('planter', (160, 144, 122), vary=.04, pattern=pat_stone, rough=.9)
    p.paint('flowers', (70, 116, 58), vary=.05, pattern=pat_flowers, rough=.9)
    p.paint('shrub', (58, 98, 58), vary=.06, pattern=pat_leaf, rough=.9)
    p.paint('grass', (122, 132, 70), vary=.06, pattern=pat_grass, rough=.95)
    p.paint('mulch', (92, 64, 44), vary=.1, pattern=pat_leaf, rough=.97)
    p.paint('ticket_window', FOREST, vary=0, pattern=pat_ticket_window, rough=.3, emissive=tw_emit)
    p.paint('door', FOREST, vary=0, pattern=pat_door, rough=.6)
    p.paint('awning', (40, 92, 70), vary=.02, pattern=lambda p_, n, u, v, b, h, r, o: mix(b, (np.mod(u * 1.0 * 8, 1) < .5).astype(np.float32), CREAM, .9), rough=.8)
    p.paint('counter', (190, 176, 150), vary=.03, rough=.6)
    p.paint('silhouette', SIL, vary=.03, rough=.5, metal=.6)
    p.paint('rail', (60, 64, 64), vary=.02, rough=.35, metal=.85)
    p.paint('rubber', (34, 34, 34), vary=.02, rough=.9)
    p.paint('leaf', (64, 112, 58), vary=.06, pattern=pat_leaf, rough=.9)
    p.paint('fence', (34, 52, 42), vary=.02, rough=.5, metal=.6)
    p.paint('paw', (206, 186, 156), vary=.03, pattern=pat_paw, rough=.9)
    p.paint('terracotta', TERRA, vary=.04, rough=.85)
    p.paint('bin', (46, 84, 62), vary=.02, rough=.55, metal=.5)
    p.paint('lens', (255, 240, 200), vary=0, rough=.2, emissive=(255, 214, 150))
    p.paint('bronze', (110, 80, 46), vary=.06, rough=.4, metal=.85)
    p.paint('palm', (76, 124, 62), vary=.05, pattern=pat_palm, rough=.85)
    p.paint('interior', (70, 58, 46), vary=.04, rough=.9, emissive=(90, 60, 30))
    p.paint('palm_trunk', (112, 92, 68), vary=.05, pattern=pat_boots, rough=.95, normal=1.3)
    p.paint('spare', (128, 128, 128), vary=0)
    for n in ('zoo_sign', 'zoo_sign_back', 'frieze', 'tickets_sign', 'map_board', 'hours', 'logo', 'plaque', 'welcome'):
        p.paint(n, (200, 200, 200), vary=0, rough=.6)
    paint_signs(p)
    # soft warm night glow on the sign face (washed by the pier uplights)
    for n in ('zoo_sign',):
        sl, w, h = p.region(n)
        u, v = p.local(n)
        wash = np.clip(1.1 - v, .2, 1)[..., None] * (.45 + .55 * np.clip(1 - np.abs(u - .5) * 1.4, 0, 1))[..., None]
        p.emi[sl] = p.alb[sl] * wash * np.array([1.0, .84, .62]) * 1.0
    sl, w, h = p.region('frieze')
    p.emi[sl] = p.alb[sl] * .12
    p.save(OUT, NAME, emissive=True)


# ----------------------------------------------------------------------------- geometry
def plaza(part, low):
    x0, x1, y0, y1 = PX0, PX1, PY0, PY1
    r = RAMP
    part.face([(x0, y0, PZ), (x1, y0, PZ), (x1, y1, PZ), (x0, y1, PZ)], 'paver', want=(0, 0, 1))
    top = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    bot = [(x0 - r, y0 - r), (x1 + r, y0 - r), (x1 + r, y1 + r), (x0 - r, y1 + r)]
    for i in range(4):
        j = (i + 1) % 4
        a, b = top[i], top[j]
        c, d = bot[j], bot[i]
        mid = Vector(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, .5))
        part.face([(a[0], a[1], PZ), (b[0], b[1], PZ), (c[0], c[1], 0), (d[0], d[1], 0)], 'paver_band', want=mid)
    zz = PZ + .004
    # accent bands and the paw-print path through the gate
    part.face([(x0 + .6, PY1 - 1.4, zz), (x1 - .6, PY1 - 1.4, zz), (x1 - .6, PY1 - .8, zz), (x0 + .6, PY1 - .8, zz)], 'paver_band', want=(0, 0, 1))
    part.face([(-.6, y0, zz), (.6, y0, zz), (.6, PY1 - 1.4, zz), (-.6, PY1 - 1.4, zz)], 'paw', want=(0, 0, 1))
    # circular medallion in front of the gate
    n = 12 if low else 28
    c = Vector((0, 4.2, zz + .001))
    ring = [c + Vector((math.cos(i * math.tau / n) * 2.2, math.sin(i * math.tau / n) * 2.2, 0)) for i in range(n)]
    inner = [c + Vector((math.cos(i * math.tau / n) * 1.8, math.sin(i * math.tau / n) * 1.8, 0)) for i in range(n)]
    for i in range(n):
        j = (i + 1) % n
        part.face([inner[i], ring[i], ring[j], inner[j]], 'paver_band', want=(0, 0, 1))


def pier(part, x, y, w, h, low, cap=True):
    part.box((x, y, PZ + h / 2), (w, w, h), 'stone', bevel=0 if low else .04, bottom=False)
    if cap:
        part.box((x, y, PZ + h + .08), (w + .2, w + .2, .16), 'cap', bevel=0 if low else .02)
        if not low:
            part.box((x, y, PZ + h + .22), (w - .1, w - .1, .12), 'cap', bevel=.02)
        part.box((x, y, PZ + .15), (w + .12, w + .12, .3), 'cap', bottom=False)


def arch_sign(part, low):
    """Curved sign panel spanning the two main piers; bottom edge arcs from the pier tops."""
    span = 2 * PIER_X + PIER_W * .7
    x0, x1 = -span / 2, span / 2
    zb0 = PZ + PIER_H + .3      # at the ends (sitting on pier caps)
    rise = .75
    H = 1.0
    t2 = .09
    n = 10 if low else 28

    def zb(x):
        t = x / (span / 2)
        return zb0 + rise * (1 - t * t)
    xs = [x0 + (x1 - x0) * i / n for i in range(n + 1)]
    for i in range(n):
        xa, xb = xs[i], xs[i + 1]
        ua, ub = i / n, (i + 1) / n
        za, zbb = zb(xa), zb(xb)
        # front (+Y) painted face
        part.face([(xa, t2, za), (xb, t2, zbb), (xb, t2, zbb + H), (xa, t2, za + H)], 'zoo_sign', want=(0, 1, 0),
                  uvs=[(1 - ua, 0), (1 - ub, 0), (1 - ub, 1), (1 - ua, 1)])
        # back (-Y)
        part.face([(xa, -t2, za), (xb, -t2, zbb), (xb, -t2, zbb + H), (xa, -t2, za + H)], 'zoo_sign_back', want=(0, -1, 0),
                  uvs=[(ua, 0), (ub, 0), (ub, 1), (ua, 1)])
        # top and bottom edges
        part.face([(xa, -t2, za + H), (xb, -t2, zbb + H), (xb, t2, zbb + H), (xa, t2, za + H)], 'trim', want=(0, 0, 1))
        part.face([(xa, -t2, za), (xb, -t2, zbb), (xb, t2, zbb), (xa, t2, za)], 'trim', want=(0, 0, -1))
        if not low:
            # raised frame rails front and back (top and bottom)
            for yy in (t2 + .03, -t2 - .03):
                part.obox((xa, yy, za + H - .04), (xb, yy, zbb + H - .04), .06, .09, 'trim')
                part.obox((xa, yy, za + .04), (xb, yy, zbb + .04), .06, .09, 'trim')
            # steel arch truss below the sign
            part.obox((xa, 0, za - .22), (xb, 0, zbb - .22), .1, .1, 'steel')
    for s in (-1, 1):
        part.face([(s * span / 2, -t2, zb0), (s * span / 2, t2, zb0), (s * span / 2, t2, zb0 + H), (s * span / 2, -t2, zb0 + H)], 'trim', want=(s, 0, 0))
    if not low:
        # truss verticals and pier brackets
        for i in range(1, 8):
            x = x0 + (x1 - x0) * i / 8
            part.box((x, 0, zb(x) - .12), (.06, .06, .22), 'steel')
        for s in (-1, 1):
            part.box((s * PIER_X, 0, PZ + PIER_H + .26), (.7, .5, .12), 'steel')
            part.obox((s * (span / 2 - .1), 0, zb0 - .22), (s * PIER_X, 0, PZ + PIER_H + .3), .1, .1, 'steel')
    return Vector((0, t2, zb(0) + H / 2))


def extrude_outline(part, pts, scale, origin, depth, region, face_region=None, yaw=0.0):
    """Flat cut-out: outline (x right, y up) in the local XZ plane, thickness along local Y."""
    R = Matrix.Rotation(yaw, 4, 'Z')
    O = Vector(origin)
    P3 = lambda x, z, y: O + R @ Vector((x * scale, y, z * scale))
    front = [P3(x, z, depth / 2) for x, z in pts]
    back = [P3(x, z, -depth / 2) for x, z in pts]
    nrm = R @ Vector((0, 1, 0))
    part.face(front, face_region or region, want=nrm)
    part.face(back, face_region or region, want=-nrm)
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        e = front[j] - front[i]
        out = e.cross(nrm)
        part.face([front[i], front[j], back[j], back[i]], region, want=out)


def ticket_building(part, low, lights):
    z0 = PZ
    zfront, zback = z0 + 3.1, z0 + 4.0
    # stone base course and stucco walls (front lower, back higher: mono-pitch)
    part.box(((TX0 + TX1) / 2, (TY0 + TY1) / 2, z0 + .3), (TX1 - TX0 + .1, TY1 - TY0 + .1, .6), 'stone', bottom=False)
    # walls as prisms clipped to the slope: build four walls by hand
    slope = (zback - zfront) / (TY1 - TY0)
    zat = lambda y: zfront + (TY1 - y) * slope
    zw = z0 + .6
    part.face([(TX0, TY1, zw), (TX1, TY1, zw), (TX1, TY1, zfront), (TX0, TY1, zfront)], 'stucco', want=(0, 1, 0))
    part.face([(TX0, TY0, zw), (TX1, TY0, zw), (TX1, TY0, zback), (TX0, TY0, zback)], 'stucco', want=(0, -1, 0))
    for x, s in ((TX0, -1), (TX1, 1)):
        part.face([(x, TY0, zw), (x, TY1, zw), (x, TY1, zfront), (x, TY0, zback)], 'stucco', want=(s, 0, 0))
    shed_roof(part, TX0, TX1, TY0, TY1, zfront + .05, zback + .05, .9, .18, 'roof', 'soffit', 'trim')
    # fascia band and trim
    if not low:
        part.box(((TX0 + TX1) / 2, TY1 + .03, zfront - .2), (TX1 - TX0 + .06, .06, .4), 'trim')
        part.box(((TX0 + TX1) / 2, (TY0 + TY1) / 2, zw + .03), (TX1 - TX0 + .14, TY1 - TY0 + .14, .06), 'cap')
    # three ticket windows with awnings and counters
    for i, x in enumerate((-10.0, -8.05, -6.1)):
        c = Vector((x, TY1 + .02, z0 + 1.65))
        framed_opening(part, c, 1.3, 1.25, (0, 1, 0), 'ticket_window', 'trim', low=low)
        part.box((x, TY1 + .22, z0 + 1.0), (1.6, .4, .08), 'counter', bevel=0 if low else .01)
        if not low:
            # striped awning (sloped slab) and brackets
            a0 = Vector((x - .95, TY1 + .05, z0 + 2.62))
            part.face([a0, a0 + Vector((1.9, 0, 0)), a0 + Vector((1.9, .9, -.45)), a0 + Vector((0, .9, -.45))], 'awning', want=(0, .5, 1))
            part.face([a0, a0 + Vector((1.9, 0, 0)), a0 + Vector((1.9, .9, -.45)), a0 + Vector((0, .9, -.45))], 'awning', want=(0, -.5, -1))
            part.face([a0 + Vector((0, .9, -.45)), a0 + Vector((1.9, .9, -.45)), a0 + Vector((1.9, .9, -.7)), a0 + Vector((0, .9, -.7))], 'awning', want=(0, 1, 0))
            for s in (0, 1.9):
                part.obox(a0 + Vector((s, 0, -.35)), a0 + Vector((s, .85, -.45)), .03, .03, 'steel')
            L = Vector((x, TY1 + .3, z0 + 2.45))
            lights.append(L)
        else:
            lights.append(Vector((x, TY1 + .3, z0 + 2.45)))
    # tickets sign on the fascia
    c = Vector((-8.05, TY1 + .08, zfront - .45))
    part.box(c, (4.9, .06, .62), 'trim')
    panel(part, c, 4.7, .55, (0, 1, 0), 'tickets_sign', off=.035)
    # staff door on the west end, logo roundel on the east end
    framed_opening(part, (TX0 - .02, -1.4, z0 + 1.7), 1.0, 2.2, (-1, 0, 0), 'door', 'trim', sill=False, low=low)
    panel(part, (TX1 + .02, -2.4, z0 + 2.4), 1.1, 1.1, (1, 0, 0), 'logo', off=.01)
    panel(part, (TX0 - .02, 0.1, z0 + 2.3), 1.1, 1.1, (-1, 0, 0), 'logo', off=.01)
    # frieze band along the back wall (seen from inside the zoo)
    panel(part, ((TX0 + TX1) / 2, TY0 - .02, z0 + 2.1), TX1 - TX0 - .6, .75, (0, -1, 0), 'frieze', off=.01)
    if not low:
        # downspout and a vent
        part.cyl((TX1 - .15, TY1 + .12, z0), .05, zfront - z0, 'trim', seg=6, caps=False)
        # zoo gift/queue rail in front of the windows
        for x in (TX0 + .4, TX1 - .4):
            part.cyl((x, TY1 + 1.9, z0), .04, .95, 'rail', seg=8)
        part.rod((TX0 + .4, TY1 + 1.9, z0 + .95), (TX1 - .4, TY1 + 1.9, z0 + .95), .03, 'rail', seg=6)
        part.rod((TX0 + .4, TY1 + 1.9, z0 + .5), (TX1 - .4, TY1 + 1.9, z0 + .5), .025, 'rail', seg=6)


def turnstiles(part, low):
    z0 = PZ
    xs = (-2.0, -.66, .66, 2.0)
    y = -.9
    for x in xs:
        # cabinet post
        part.box((x + .32, y, z0 + .5), (.22, .5, 1.0), 'rail', bevel=0 if low else .03)
        if not low:
            part.box((x + .32, y, z0 + 1.02), (.26, .54, .05), 'rubber')
            # three tripod arms at 120 degrees from a hub
            hub = Vector((x + .2, y, z0 + .9))
            part.sphere(hub, .07, 'rail', seg=8, rings=4)
            for k in range(3):
                a = k * math.tau / 3 + .3
                d = Vector((-.48 * abs(math.cos(a)) - .1, math.sin(a) * .45, math.cos(a) * .25 - .1))
                part.rod(hub, hub + Vector((-.46, math.sin(a) * .1, math.cos(a) * .22)), .022, 'rail', seg=6)
            panel(part, (x + .32, y + .26, z0 + .82), .12, .12, (0, 1, 0), 'lens', off=.005)
    # guide rails between lanes and to the piers
    for x in (-2.95, -1.33, 0.0, 1.33, 2.95):
        a, b = Vector((x, y - .9, z0)), Vector((x, y + .9, z0))
        if not low:
            for yy in (a.y, b.y):
                part.cyl((x, yy, z0), .035, 1.0, 'rail', seg=6)
            part.rod((x, a.y, z0 + 1.0), (x, b.y, z0 + 1.0), .03, 'rail', seg=6)
            part.rod((x, a.y, z0 + .55), (x, b.y, z0 + .55), .025, 'rail', seg=6)
        else:
            part.box((x, y, z0 + .5), (.05, 1.8, 1.0), 'rail', bottom=False)


def planter(part, c, s, low, kind='flowers'):
    c = Vector(c)
    part.box(c + Vector((0, 0, .3)), (s[0], s[1], .6), 'planter', bevel=0 if low else .03, top='mulch', bottom=False)
    part.box(c + Vector((0, 0, .62)), (s[0] + .12, s[1] + .12, .06), 'cap', bevel=0 if low else .01)
    if low:
        part.box(c + Vector((0, 0, .75)), (s[0] - .2, s[1] - .2, .3), 'shrub')
        return
    nx = max(1, int(s[0] / .8))
    ny = max(1, int(s[1] / .8))
    for i in range(nx):
        for j in range(ny):
            p = c + Vector(((i - (nx - 1) / 2) * s[0] / nx, (j - (ny - 1) / 2) * s[1] / ny, .7))
            if kind == 'flowers' or (i + j) % 2:
                part.sphere(p, .34, 'flowers', seg=8, rings=4, scale=(1.2, 1.2, .7))
            else:
                part.sphere(p + Vector((0, 0, .15)), .42, 'shrub', seg=8, rings=4, scale=(1.1, 1.1, 1.0))
    if kind == 'palm':
        # stylised sabal palmetto (the SC state tree): booted trunk, drooping fan fronds
        base = c + Vector((0, 0, .6))
        part.cyl(base, .17, 2.8, 'palm_trunk', seg=10, r2=.14, caps=False)
        top = base + Vector((0, 0, 2.8))
        part.sphere(top, .24, 'palm_trunk', seg=8, rings=4)
        for k in range(13):
            a = k * math.tau / 13 + .2
            el = .35 + .35 * math.sin(k * 1.7)      # upward angle of the petiole
            d = Vector((math.cos(a), math.sin(a), 0))
            side = Vector((-d.y, d.x, 0))
            p0 = top
            p1 = top + d * .55 + Vector((0, 0, .45 * el + .1))
            p2 = p1 + d * .75 + Vector((0, 0, .05))
            p3 = p2 + d * .55 + Vector((0, 0, -.45))
            w1, w2 = .38, .5
            for A, Bq, wa, wb in ((p0, p1, .03, w1), (p1, p2, w1, w2), (p2, p3, w2, .06)):
                q = [A - side * wa, Bq - side * wb, Bq + side * wb, A + side * wa]
                part.face(q, 'palm', want=(0, 0, 1))
                part.face(list(reversed(q)), 'palm', want=(0, 0, -1))


def grasses(part, c, n, low):
    c = Vector(c)
    if low:
        return
    for k in range(n):
        a = k * 2.4
        p = c + Vector((math.cos(a) * .25 * (k % 3), math.sin(a) * .25 * (k % 3), .64))
        part.cyl(p, .18, .7, 'grass', seg=6, r2=.28, caps=True)


def fence_run(part, a, b, low, h=1.8):
    a, b = Vector(a), Vector(b)
    L = (b - a).length
    d = (b - a).normalized()
    n = max(1, int(L / 2.4))
    for i in range(n + 1):
        p = a + d * (L * i / n)
        part.box((p.x, p.y, PZ + h / 2), (.1, .1, h), 'fence', bottom=False)
    for zz in (PZ + .15, PZ + h - .1):
        part.obox((a.x, a.y, zz), (b.x, b.y, zz), .05, .05, 'fence')
    if not low:
        k = max(2, int(L / .14))
        for i in range(1, k):
            p = a + d * (L * i / k)
            part.box((p.x, p.y, PZ + h / 2), (.025, .025, h - .25), 'fence', bottom=False)
            part.box((p.x, p.y, PZ + h - .02), (.05, .05, .08), 'fence')


def build(low=False):
    P.reset()
    kit = Kit(atlas, NAME, OUT)
    name = NAME + ('_lod1' if low else '')
    Part.only = {'paver', 'stone', 'roof', 'paw'} if low else None
    lights = []
    G = Part(kit, 'plaza', sharp_deg=40)
    plaza(G, low)
    Gt = Part(kit, 'gate', sharp_deg=35)
    for s in (-1, 1):
        pier(Gt, s * PIER_X, 0, PIER_W, PIER_H, low)
    # east: low frieze wall out to a secondary pier; west: the ticket building joins the gate line
    pier(Gt, 8.4, 0, 1.0, 2.5, low)
    wall_c = (PIER_X + 8.4) / 2
    L = 8.4 - PIER_X - 1.0
    WH = 1.9
    Gt.box((wall_c, 0, PZ + WH / 2), (L + .1, .5, WH), 'stone', bottom=False)
    Gt.box((wall_c, 0, PZ + WH + .08), (L + .3, .66, .14), 'cap', bevel=0 if low else .02)
    fc = Vector((wall_c, .28, PZ + 1.2))
    Gt.box(fc - Vector((0, .01, 0)), (L - .2, .04, 1.0), 'terracotta')
    panel(Gt, fc, L - .3, .9, (0, 1, 0), 'frieze', off=.012)
    if not low:
        Gt.box(fc + Vector((0, .03, .52)), (L - .1, .07, .06), 'cap')
        Gt.box(fc + Vector((0, .03, -.52)), (L - .1, .07, .06), 'cap')
    panel(Gt, (8.4, .51, PZ + 1.5), .6, .6, (0, 1, 0), 'plaque', off=.005)
    if not low:
        panel(Gt, (wall_c, -.26, PZ + .74), .92, 1.0, (0, -1, 0), 'hours', off=.005)
    # west connector wall between the main pier and the ticket building
    Gt.box(((-PIER_X - PIER_W / 2 + TX1) / 2, -.6, PZ + .7), (abs(TX1 + PIER_X + PIER_W / 2) + .1, .5, 1.4), 'stone', bottom=False)
    sign_c = arch_sign(Gt, low)
    # cut-out silhouettes on the secondary piers and the arch
    sil_z = PZ + 2.1 + .3
    extrude_outline(Gt, giraffe(), 1.25, (-5.2, TY1 - .2, PZ + 3.35), .06, 'silhouette')
    extrude_outline(Gt, elephant(), 1.0, (8.4 - .1, 0, PZ + 2.5 + .3), .06, 'silhouette')
    if not low:
        extrude_outline(Gt, monkey(), .55, (-1.1, 0, sign_c.z + .5), .05, 'silhouette')
        extrude_outline(Gt, flamingo(), .5, (1.3, 0, sign_c.z + .48), .05, 'silhouette')
        extrude_outline(Gt, tortoise(), .6, (4.8, 0, PZ + 2.05), .05, 'silhouette')
        extrude_outline(Gt, lion(), .6, (6.9, 0, PZ + 2.05), .05, 'silhouette')
    # pier uplights (sign wash) and lanterns on the pier fronts
    uplights = []
    frieze_ups = []
    for s in (-1, 1):
        for dx in (-.35, .35):
            p = Vector((s * PIER_X + dx, PIER_W / 2 + .35, PZ))
            if not low:
                Gt.cyl(p, .12, .12, 'rail', seg=8)
                Gt.cyl(p + Vector((0, 0, .12)), .09, .01, 'lens', seg=8)
            uplights.append(p + Vector((0, 0, .14)))
        c = Vector((s * PIER_X, PIER_W / 2 + .16, PZ + 2.4))
        if not low:
            Gt.box(c + Vector((0, -.06, 0)), (.2, .12, .5), 'steel')
            Gt.box(c + Vector((0, .1, 0)), (.26, .26, .4), 'lamp_glass')
            Gt.box(c + Vector((0, .1, .24)), (.34, .34, .08), 'steel')
        lights.append(c + Vector((0, .1, 0)))
    for x in (wall_c - 1.4, wall_c + 1.4):
        p = Vector((x, 1.05, PZ))
        if not low:
            Gt.cyl(p, .1, .1, 'rail', seg=8)
            Gt.cyl(p + Vector((0, 0, .1)), .075, .01, 'lens', seg=8)
        frieze_ups.append((p + Vector((0, 0, .12)), fc + Vector((0, .3, 0))))
    Tk = Part(kit, 'ticket_building', sharp_deg=35)
    ticket_building(Tk, low, lights)
    Ts = Part(kit, 'turnstiles', sharp_deg=40)
    turnstiles(Ts, low)
    F = Part(kit, 'furnishings', sharp_deg=40)
    # planters: front pair with palms, flowers along the plaza front, grasses by the piers
    planter(F, (-6.0, 5.0, PZ), (2.4, 1.2), low, 'palm')
    planter(F, (6.0, 5.0, PZ), (2.4, 1.2), low, 'palm')
    for x in (-11.5, 11.5):
        planter(F, (x, 6.4, PZ), (3.0, 1.0), low)
    planter(F, (5.9, 2.7, PZ), (3.4, .8), low, 'flowers')
    # benches on the east edge facing the plaza
    benches = [((13.1, 2.6, PZ), math.pi / 2), ((13.1, 5.0, PZ), math.pi / 2)]
    if not low:
        for (bx, by, bz), yaw in benches:
            bench(F, (bx, by, bz), yaw, 'bench_wood', 'steel', low)
        # map board on the east side
        for x in (10.8 - .66, 10.8 + .66):
            F.box((x, 1.2, PZ + 1.0), (.1, .1, 2.0), 'steel')
        panel(F, (10.8, 1.24, PZ + 1.35), 1.1, 1.2, (0, 1, 0), 'map_board', off=.0)
        F.box((10.8, 1.2, PZ + 1.35), (1.22, .04, 1.32), 'trim')
        F.box((10.8, 1.2, PZ + 2.06), (1.6, .5, .08), 'steel')
        # bins
        for x in (3.6, 4.2):
            F.cyl((x + 3.0, 6.9, PZ), .28, .95, 'bin', seg=12)
            F.cyl((x + 3.0, 6.9, PZ + .95), .31, .06, 'steel', seg=12)
        # stroller-rental style bollards across the front (not blocking the path)
        for x in (-4.4, -3.2, 3.2, 4.4):
            F.cyl((x, 7.4, PZ), .12, .8, 'steel', seg=10, r2=.1)
            F.sphere((x, 7.4, PZ + .82), .1, 'steel', seg=8, rings=4)
    lamps = []
    for x, y in ((-13.3, 7.3), (-4.0, 6.6), (4.0, 6.6), (13.3, 7.3), (12.6, -5.8), (-2.8, -5.6)):
        if low:
            F.box((x, y, PZ + 1.55), (.1, .1, 3.1), 'steel', bottom=False)
            F.box((x, y, PZ + 3.36), (.26, .26, .38), 'lamp_glass')
            lamps.append(Vector((x, y, PZ + 3.36)))
        else:
            lamps.append(lamp_post(F, (x, y, PZ), 'lamp_glass', 'steel', h=3.6, low=low))
    # perimeter fence behind the secondary piers, returning into the zoo
    Fe = Part(kit, 'fence', sharp_deg=40)
    fence_run(Fe, (8.9, 0, 0), (14.0, 0, 0), low)
    fence_run(Fe, (TX0, -.6, 0), (-14.0, -.6, 0), low)
    for s in (-1, 1):
        fence_run(Fe, (s * 14.0, -.6 if s < 0 else 0, 0), (s * 14.0, PY0, 0), low)
    parts = (G, Gt, Tk, Ts, F, Fe)
    for part in parts:
        o = part.build()
        o.data.calc_loop_triangles()
        print('PART_TRIS', name, o.name, len(o.data.loop_triangles))
    # markers
    marker('entrance', (0, PY1 + RAMP + .4, 0))
    marker('sign', sign_c)
    marker('turnstiles', (0, -.9, PZ))
    marker('ticket_window', (-8.05, TY1 + .9, PZ))
    marker('map_board', (10.8, 2.2, PZ))
    for i, ((bx, by, bz), yaw) in enumerate(benches):
        marker(f'bench_{i}', (bx, by, bz + .44), yaw)
    for i, c in enumerate(lights):
        marker(f'light_{i}', c)
    for i, c in enumerate(uplights):
        m = marker(f'uplight_{i}', c)
        m.rotation_euler = aim_rotation(c, sign_c)
    for j, (c, tgt) in enumerate(frieze_ups):
        m = marker(f'uplight_{len(uplights) + j}', c)
        m.rotation_euler = aim_rotation(c, tgt)
    for i, c in enumerate(lamps):
        marker(f'lamp_{i}', c)
    # colliders
    for s in (-1, 1):
        collider(f'pier_main_{"w" if s < 0 else "e"}-colonly', (s * PIER_X, 0, PZ + PIER_H / 2), (PIER_W + .2, PIER_W + .2, PIER_H + .3))
        collider(f'planter_front_{"w" if s < 0 else "e"}-colonly', (s * 6.0, 5.0, PZ + .33), (2.52, 1.32, .66))
        collider(f'fence_side_{"w" if s < 0 else "e"}-colonly', (s * 14.0, PY0 / 2, .95), (.12, -PY0, 1.9))
    collider('pier_side_e-colonly', (8.4, 0, PZ + 1.4), (1.2, 1.2, 2.8))
    collider('frieze_wall_e-colonly', ((PIER_X + 8.4) / 2, 0, PZ + 1.0), (8.4 - PIER_X - .9, .66, 2.0))
    collider('connector_wall_w-colonly', ((-PIER_X + TX1) / 2 - .3, -.6, PZ + .7), (1.0, .5, 1.4))
    collider('fence_e-colonly', (11.45, 0, .95), (5.1, .12, 1.9))
    collider('fence_w-colonly', ((TX0 - 14.0) / 2, -.6, .95), (14.0 + TX0, .12, 1.9))
    collider('planter_gate_e-colonly', (5.9, 2.7, PZ + .33), (3.52, .92, .66))
    collider('tickets-colonly', ((TX0 + TX1) / 2, (TY0 + TY1) / 2, PZ + 2.0), (TX1 - TX0, TY1 - TY0, 4.0))
    collider('turnstile_rails-colonly', (0, -.9, PZ + .5), (6.0, .1, 1.0))
    bm = bmesh.new()
    top = [(PX0, PY0, PZ), (PX1, PY0, PZ), (PX1, PY1, PZ), (PX0, PY1, PZ)]
    bot = [(PX0 - RAMP, PY0 - RAMP, 0), (PX1 + RAMP, PY0 - RAMP, 0), (PX1 + RAMP, PY1 + RAMP, 0), (PX0 - RAMP, PY1 + RAMP, 0)]
    vt = [bm.verts.new(p) for p in top]
    vb = [bm.verts.new(p) for p in bot]
    bm.faces.new(vt)
    for i in range(4):
        j = (i + 1) % 4
        bm.faces.new([vb[i], vb[j], vt[j], vt[i]])
    bm.faces.new(list(reversed(vb)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new('platform-colonly')
    bm.to_mesh(me)
    bm.free()
    bpy.context.collection.objects.link(bpy.data.objects.new('platform-colonly', me))
    return K.export(name, metadata(low, sign_c), NAME)


def aim_rotation(pos, target):
    d = (Vector(target) - Vector(pos)).normalized()
    x = d.cross(Vector((0, 0, 1)))
    if x.length < 1e-6:
        x = Vector((1, 0, 0))
    x.normalize()
    z = x.cross(d).normalized()
    return Matrix((x, d, z)).transposed().to_euler()


def metadata(low, sign_c):
    return {
        'family': NAME, 'lod': int(low),
        'footprint_m': [round(PX1 - PX0 + 2 * RAMP, 2), round(PY1 - PY0 + 2 * RAMP, 2)],
        'height_m': round(sign_c.z + 1.2, 2),
        'origin': 'Centre of the gate line (between the main piers) at grade. -Z front faces Cleveland Park Drive.',
        'entrance_godot_m': blender_to_godot((0, PY1 + RAMP + .4, 0)),
        'sign_godot_m': blender_to_godot(sign_c),
        'nodes': ['plaza', 'gate', 'ticket_building', 'turnstiles', 'furnishings', 'fence'],
        'double_sided': False,
        'reference_status': ('Stylised interpretation of the Greenville Zoo entrance at Cleveland Park. Sign wording, '
                             'silhouette frieze and cut-outs, ticket building and layout are original design, not a survey.'),
        'references': REFERENCES,
        'collision': ('platform-colonly ramped plaza hull (8 cm, rideable), piers, frieze walls, fence runs, planters, '
                      'ticket building and a turnstile rail line (the zoo side is behind the rails).'),
        'emission': ('Arch sign face wash, ticket windows, soffit glow, pier lanterns, uplight lenses and lamp posts. '
                     'Scale emission 0 by day to 1 at night; optional SpotLights at uplight_* (aimed at the sign via '
                     'marker basis -Z) and OmniLights at light_* / lamp_*.'),
        'layout': f'game/assets/v2/landmarks/{NAME}_layout.json',
        'placement': ('No greenville_zoo entry exists in game/data/landmarks.json yet. Real entrance: Cleveland Park Drive at '
                      'about 34.8446 N, -82.3872 W (approximate); rotate so -Z faces the road.'),
    }


def write_layout(reports):
    doc = {
        'name': NAME,
        'units': 'metres, Godot axes (Y up, -Z front); origin = gate-line centre at grade',
        'size': atlas.size,
        'regions': atlas.layout(),
        'origin': 'top-left',
        'entrance': {'godot_m': blender_to_godot((0, PY1 + RAMP + .4, 0)), 'facing': 'toward the gate (+Z)'},
        'footprint_godot_m': {'min': blender_to_godot((PX0 - RAMP, PY1 + RAMP, 0)), 'max': blender_to_godot((PX1 + RAMP, PY0 - RAMP, 0))},
        'terrain_flat_pad_godot_m': [
            {'name': 'plaza', 'min': [PX0 - RAMP - 1.0, 0, -(PY1 + RAMP + 1.0)], 'max': [PX1 + RAMP + 1.0, 0, -(PY0 - RAMP - 1.0)], 'y': 0},
        ],
        'road': {'note': 'Cleveland Park Drive runs parallel to X in front (-Z) of the plaza; sidewalk meets the entrance marker.',
                 'suggested_centreline_z': -(PY1 + RAMP + 10.5)},
        'markers': K.node_positions(['entrance', 'sign', 'turnstiles', 'ticket_window', 'map_board', 'bench_', 'light_', 'uplight_', 'lamp_']),
        'marker_notes': {'sign': 'Centre of the arch sign front face.',
                         'uplight_*': 'Ground uplights: 0-3 at the pier fronts aim at the sign, 4-5 wash the frieze; marker basis -Z is the aim.',
                         'light_*': 'Ticket-window awning lights and pier lanterns.',
                         'bench_*': 'Seat centre; marker basis -Z is the seated facing.'},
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
    print('ZOO_DONE', reports[0]['triangles'], reports[1]['triangles'])
