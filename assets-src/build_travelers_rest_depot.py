"""Travelers Rest trailhead at Trailblazer Park: depot-style trail pavilion (board-and-batten,
deep eaves on knee braces, green standing-seam roof, open waiting porch), the open-air farmers
market shed, "Travelers Rest" trailhead sign, map kiosk, bike racks, benches, a short heritage
rail display with a baggage cart, planters and bins, all on a brick platform with ramped edges.

Run: OCIO=assets-src/preview.ocio blender -b --python-exit-code 1 -P assets-src/build_travelers_rest_depot.py

Blender frame: Z up, +Y = asset front (Godot -Z) = the Swamp Rabbit Trail side. Origin is the
platform centre at grade.
"""
from pathlib import Path
import sys, math, json
import numpy as np
from mathutils import Vector, Matrix
sys.path.insert(0, str(Path(__file__).resolve().parent))
import opus_batch2_kit as B
from opus_batch2_kit import (Atlas, Painter, TPart as Part, Kit, marker, collider, blender_to_godot, lines_mask, P, K,
                             panel, framed_opening, gable_roof, gable_end, bench, bike_rack_hoop, lantern, lamp_post,
                             paint_image, mix, font, fit_text, FONT_SERIF, FONT_SANS)
import bpy, bmesh

NAME = 'travelers_rest_depot'
OUT = P.OUT / 'landmarks'
PZ = .12          # platform top
PX0, PX1, PY0, PY1 = -19.5, 19.5, -9.0, 7.6   # platform top rectangle
RAMP = .7
# depot
DX0, DX1, DY0, DY1 = -16.0, -6.0, -4.0, .5   # enclosed body
PORCH_X1 = -2.4
WALL_H = 3.5
PITCH = math.radians(33)
# market shed
SX0, SX1, SY0, SY1 = 2.5, 18.5, -7.5, -.5

REFERENCES = [
    'https://www.travelersrestsc.com/Facilities/Facility/Details/Trailblazer-Park-5',
    'https://www.trtrailheadmarket.com/',
    'https://greenvillerec.com/swamprabbit/',
]

# ----------------------------------------------------------------------------- atlas
atlas = Atlas(2048)
atlas.grid([
    ('board', 2.4), ('trim', 1.0), ('wainscot', 2.0), ('roof', 3.0), ('soffit', 2.0), ('brick', 3.0), ('brick_edge', 2.0), ('timber', 1.5),
    ('concrete', 4.0), ('stone', 2.0), ('iron', 1.0), ('lamp_glass', .4), ('bench_wood', 1.0), ('galv', 1.0), ('rail', 1.0), ('tie', 1.5),
    ('barrel', 1.0), ('flowers', 1.0), ('produce', 1.0), ('crate', .8), ('chalk', 1.0, 'fit'), ('cart', 1.0), ('chimney', 1.5), ('ridge', 1.0),
    ('window', 1.0, 'fit'), ('door', 1.0, 'fit'), ('door_men', 1.0, 'fit'), ('door_women', 1.0, 'fit'), ('window_bay', 1.0, 'fit'),
    ('cloth', 1.0), ('shrub', 1.5), ('post_cap', 1.0),
], x0=0, y0=0, cols=8)
atlas.add('depot_sign', (0, 1024, 1024, 256), 1.0, 'fit', inset=6)
atlas.add('market_sign', (1024, 1024, 1024, 256), 1.0, 'fit', inset=6)
atlas.add('trail_sign', (0, 1280, 1024, 512), 1.0, 'fit', inset=6)
atlas.add('kiosk_map', (1024, 1280, 512, 512), 1.0, 'fit', inset=6)
atlas.add('kiosk_back', (1536, 1280, 512, 512), 1.0, 'fit', inset=6)
atlas.grid([('wood_dark', 1.0), ('rubber', 1.0), ('bin_green', 1.0), ('leaf', 1.0), ('mulch', 2.0), ('repair', 1.0, 'fit'),
            ('route_sign', 1.0, 'fit'), ('crate_top', .8, 'fit')], x0=0, y0=1792, cols=8)

# palette (depot: buff body, deep green trim, oxblood wainscot/doors, green roof)
BUFF = (226, 200, 142)
GREEN = (40, 78, 58)
OXBLOOD = (118, 50, 40)
ROOF = (66, 112, 80)
CREAM = (244, 234, 208)
TIMBER = (120, 82, 54)


# ----------------------------------------------------------------------------- painting
def pat_board(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    X, Z = u * s, v * s
    m = np.mod(X, .3)
    bat = (m < .055).astype(np.float32)
    shadow = ((m >= .055) & (m < .075)).astype(np.float32)
    base *= (1 + bat[..., None] * .045)
    base *= (1 - shadow[..., None] * .16)
    height += bat * 3
    occ -= shadow * 40
    # faint board seams between battens
    seam = lines_mask(X + .15, .3, .006)
    base *= (1 - seam[..., None] * .05)
    tone = p.blobs(*u.shape, 70) * .02
    base *= (1 + tone[..., None])


def pat_wainscot(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    Z = v * s
    bead = lines_mask(Z, .1, .012)
    base *= (1 - bead[..., None] * .22)
    height -= bead * 1.5


def pat_roof(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    X = u * s
    m = np.mod(X, .45)
    seam = (m < .035).astype(np.float32)
    sh = ((m >= .035) & (m < .06)).astype(np.float32)
    base[:] = base * (1 - seam[..., None]) + np.array([96, 146, 108], np.float32) * seam[..., None]
    base *= (1 - sh[..., None] * .14)
    pan = np.floor(X / .45)
    tone = ((pan * 7 % 5) / 4 - .5) * .035
    base *= (1 + tone[..., None])
    height += seam * 4
    rough -= seam * 30


def pat_soffit(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    X = u * s
    bead = lines_mask(X, .1, .01)
    base *= (1 - bead[..., None] * .12)
    height -= bead


def pat_brick(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    X, Z = u * s, v * s
    # herringbone-free running bond, bricks laid across the platform
    row = np.floor(Z / .1)
    bx = X + (row % 2) * .1
    col = np.floor(bx / .2)
    mortar = np.maximum(lines_mask(Z, .1, .012), lines_mask(bx, .2, .012))
    tone = (((row * 17 + col * 31) % 11) / 10 - .5) * .18
    base *= (1 + tone[..., None])
    worn = p.blobs(*u.shape, 50)
    base *= (1 + worn[..., None] * .04)
    mix(base, mortar, (176, 160, 140))
    height -= mortar * 1.5
    occ -= mortar * 35


def pat_brick_edge(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    X, Z = u * s, v * s
    mortar = np.maximum(lines_mask(X, .1, .012), lines_mask(Z, .2, .012))
    tone = (((np.floor(X / .1) * 13) % 7) / 6 - .5) * .12
    base *= (1 + tone[..., None])
    mix(base, mortar, (170, 154, 136))
    height -= mortar


def pat_timber(p, name, u, v, base, height, rough, occ):
    sh = u.shape
    g = p.blobs(sh[0], sh[1], 6)
    g = np.repeat(g.mean(axis=0, keepdims=True), sh[0], 0)
    base *= (1 + g[..., None] * .08)
    knots = np.clip(p.blobs(*sh, 18) - .55, 0, 1) * 1.5
    base *= (1 - knots[..., None] * .2)
    height += g * .8


def pat_concrete(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    X, Z = u * s, v * s
    j = np.maximum(lines_mask(X, 2.0, .012), lines_mask(Z, 2.0, .012))
    base *= (1 + p.blobs(*u.shape, 30)[..., None] * .03)
    base *= (1 - j[..., None] * .22)
    height -= j * 1.5


def pat_stone(p, name, u, v, base, height, rough, occ):
    from PIL import Image, ImageDraw
    sl, w, h = p.region(name)
    rng = np.random.default_rng(7)
    im = Image.new('L', (w * 2, h * 2), 0)
    tone = Image.new('L', (w * 2, h * 2), 128)
    d, dt = ImageDraw.Draw(im), ImageDraw.Draw(tone)
    y = 0
    while y < h * 2:
        rh = rng.uniform(40, 70)
        x = -rng.uniform(0, 40)
        while x < w * 2:
            rw = rng.uniform(60, 120)
            box = [x + 4, y + 4, x + rw - 4, y + rh - 4]
            d.rounded_rectangle(box, radius=14, fill=255)
            dt.rounded_rectangle(box, radius=14, fill=int(rng.uniform(90, 170)))
            x += rw
        y += rh
    m = np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255
    t = np.asarray(tone.resize((w, h), Image.LANCZOS), np.float32) / 128 - 1
    base *= (1 + t[..., None] * .18)
    mix(base, 1 - m, (122, 114, 102))
    height += m * 4
    occ -= (1 - m) * 60


def pat_iron(p, name, u, v, base, height, rough, occ):
    pass


def pat_barrel(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    X, Z = u * s, v * s
    stave = lines_mask(X, .09, .008)
    base *= (1 - stave[..., None] * .3)
    hoop = ((np.abs(Z - .12) < .03) | (np.abs(Z - .42) < .03)).astype(np.float32)
    mix(base, hoop, (58, 54, 50))


def pat_flowers(p, name, u, v, base, height, rough, occ):
    sh = u.shape
    b = p.blobs(*sh, 5)
    mix(base, np.clip((b - .1) * 3, 0, 1), (70, 116, 58))
    for col, thr, sc in (((224, 92, 108), .45, 4), ((250, 204, 84), .5, 3), ((246, 240, 230), .55, 3), ((168, 104, 196), .55, 4)):
        f = p.blobs(*sh, sc)
        mix(base, np.clip((f - thr) * 8, 0, 1), col)
    height += b * 3


def pat_leaf(p, name, u, v, base, height, rough, occ):
    sh = u.shape
    b = p.blobs(*sh, 6) * .6 + p.blobs(*sh, 2.5) * .4
    base *= (1 + b[..., None] * .22)
    mix(base, np.clip((p.blobs(*sh, 4) - .4) * 4, 0, 1), (110, 150, 70), .6)
    height += b * 3
    occ += b * 20


def pat_produce(p, name, u, v, base, height, rough, occ):
    """Crate tops: rows of tomatoes, peaches, greens and squash."""
    sh = u.shape
    X, Z = u * 4, v * 4
    q = (np.floor(X) + np.floor(Z) * 3) % 4
    cols = [(206, 58, 42), (240, 150, 80), (86, 140, 58), (236, 196, 72)]
    fx, fz = np.mod(X * 5, 1) - .5, np.mod(Z * 5, 1) - .5
    ball = np.clip(1 - (fx ** 2 + fz ** 2) * 6, 0, 1)
    for i, c in enumerate(cols):
        mask = (q == i).astype(np.float32)
        mix(base, mask, c)
    base *= (.55 + .6 * ball[..., None])
    height += ball * 5


def pat_crate(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    Z = v * s
    slat = lines_mask(Z, .1, .015)
    base *= (1 - slat[..., None] * .4)
    height -= slat * 2


def pat_cloth(p, name, u, v, base, height, rough, occ):
    s = p.atlas.regions[name]['scale']
    X, Z = u * s, v * s
    check = ((np.floor(X / .08) + np.floor(Z / .08)) % 2).astype(np.float32)
    mix(base, check, (236, 226, 204), .85)


def pat_window(p, name, u, v, base, height, rough, occ):
    """2-over-2 double-hung sash, cream sash bars on dark sky-reflecting glass."""
    sl, w, h = p.region(name)
    glass_top = np.array([88, 112, 130], np.float32)
    glass_bot = np.array([44, 56, 66], np.float32)
    g = glass_bot + (glass_top - glass_bot) * v[..., None]
    streak = np.clip(1 - np.abs((u - v * .6) - .25) * 8, 0, 1) * .25
    g = g * (1 + streak[..., None])
    base[:] = g
    fr = .07
    bar = ((u < fr) | (u > 1 - fr) | (v < fr) | (v > 1 - fr) | (np.abs(v - .5) < .035) | (np.abs(u - .5) < .02)).astype(np.float32)
    mix(base, bar, CREAM)
    height += bar * 4
    rough[:] = np.where(bar > .5, 200, 40)
    glassm = 1 - bar
    p._win_glass = glassm


def win_emit(u, v, base, strength=1.0):
    fr = .07
    bar = ((u < fr) | (u > 1 - fr) | (v < fr) | (v > 1 - fr) | (np.abs(v - .5) < .035) | (np.abs(u - .5) < .02))
    e = np.zeros(u.shape + (3,), np.float32)
    warm = np.array([255, 188, 110], np.float32) * strength
    grad = (.55 + .45 * (1 - v))[..., None]
    e[:] = warm * grad
    e[bar] = 0
    return e


def pat_door(color, glass=True, label=None):
    def f(p, name, u, v, base, height, rough, occ):
        base[:] = np.array(color, np.float32)
        # stiles and rails
        pan = []
        if glass:
            gl = ((u > .18) & (u < .82) & (v > .6) & (v < .9)).astype(np.float32)
            gcol = np.array([60, 76, 88], np.float32) + np.array([40, 44, 48], np.float32) * v[..., None]
            base[:] = base * (1 - gl[..., None]) + gcol * gl[..., None]
            height += (1 - gl) * 1
        for (a, b, c, d) in ((.18, .82, .12, .28), (.18, .82, .34, .52)) + (() if glass else ((.18, .82, .58, .88),)):
            inner = ((u > a) & (u < b) & (v > c) & (v < d)).astype(np.float32)
            edge = (((np.abs(u - a) < .02) | (np.abs(u - b) < .02)) & (v > c) & (v < d)) | (((np.abs(v - c) < .012) | (np.abs(v - d) < .012)) & (u > a) & (u < b))
            base *= (1 - edge[..., None] * .3)
            height -= inner * 2
        knob = ((u - .88) ** 2 * 4 + (v - .46) ** 2 < .0012).astype(np.float32)
        mix(base, knob, (196, 168, 96))
        frame = ((u < .05) | (u > .95) | (v > .96)).astype(np.float32)
        mix(base, frame, GREEN)
        if label:
            from PIL import Image, ImageDraw
            sl, w, h = p.region(name)
            im = Image.new('L', (w * 3, h * 3), 0)
            d = ImageDraw.Draw(im)
            cx, cy = w * 1.5, h * 3 * .2 + 0
            cy = h * 3 * (1 - .76)
            d.rounded_rectangle([cx - 90, cy - 70, cx + 90, cy + 70], 16, fill=255)
            im2 = Image.new('L', (w * 3, h * 3), 0)
            d2 = ImageDraw.Draw(im2)
            # simple pictogram
            d2.ellipse([cx - 14, cy - 58, cx + 14, cy - 30], fill=255)
            if label == 'men':
                d2.rectangle([cx - 22, cy - 26, cx + 22, cy + 18], fill=255)
                d2.rectangle([cx - 20, cy + 18, cx - 4, cy + 58], fill=255)
                d2.rectangle([cx + 4, cy + 18, cx + 20, cy + 58], fill=255)
            else:
                d2.polygon([(cx - 10, cy - 26), (cx + 10, cy - 26), (cx + 34, cy + 30), (cx - 34, cy + 30)], fill=255)
                d2.rectangle([cx - 16, cy + 30, cx - 4, cy + 58], fill=255)
                d2.rectangle([cx + 4, cy + 30, cx + 16, cy + 58], fill=255)
            m1 = np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255
            m2 = np.asarray(im2.resize((w, h), Image.LANCZOS), np.float32) / 255
            mix(base, m1, CREAM)
            mix(base, m2, GREEN)
            height += m1 * 2
    return f


def pat_bay(p, name, u, v, base, height, rough, occ):
    """Operator's bay: tall 1-over-1 sash."""
    glass_top = np.array([96, 120, 138], np.float32)
    glass_bot = np.array([46, 58, 70], np.float32)
    base[:] = glass_bot + (glass_top - glass_bot) * v[..., None]
    fr = .06
    bar = ((u < fr) | (u > 1 - fr) | (v < fr) | (v > 1 - fr) | (np.abs(v - .55) < .03)).astype(np.float32)
    mix(base, bar, CREAM)
    height += bar * 4
    rough[:] = np.where(bar > .5, 200, 40)


def bay_emit(u, v, base):
    fr = .06
    bar = ((u < fr) | (u > 1 - fr) | (v < fr) | (v > 1 - fr) | (np.abs(v - .55) < .03))
    e = np.zeros(u.shape + (3,), np.float32)
    e[:] = np.array([255, 190, 112], np.float32) * (.5 + .5 * (1 - v))[..., None]
    e[bar] = 0
    return e


def draw_rabbit(d, cx, cy, s, fill):
    """Original running-rabbit mark (simple ellipses): body, head, ears, tail, legs."""
    d.ellipse([cx - 1.1 * s, cy - .55 * s, cx + .7 * s, cy + .45 * s], fill=fill)            # body
    d.ellipse([cx + .35 * s, cy - 1.0 * s, cx + 1.25 * s, cy - .15 * s], fill=fill)          # head
    d.polygon([(cx + .55 * s, cy - .8 * s), (cx + .2 * s, cy - 2.0 * s), (cx + .5 * s, cy - 2.05 * s), (cx + .85 * s, cy - .9 * s)], fill=fill)
    d.polygon([(cx + .8 * s, cy - .85 * s), (cx + .75 * s, cy - 2.1 * s), (cx + 1.05 * s, cy - 2.0 * s), (cx + 1.1 * s, cy - .8 * s)], fill=fill)
    d.ellipse([cx - 1.45 * s, cy - .55 * s, cx - .95 * s, cy - .05 * s], fill=fill)          # tail
    d.polygon([(cx - .9 * s, cy + .2 * s), (cx - 1.9 * s, cy + .75 * s), (cx - 1.7 * s, cy + .95 * s), (cx - .5 * s, cy + .45 * s)], fill=fill)
    d.polygon([(cx + .3 * s, cy + .2 * s), (cx + 1.3 * s, cy + .7 * s), (cx + 1.2 * s, cy + .9 * s), (cx + .05 * s, cy + .45 * s)], fill=fill)


def paint_signs(p):
    from PIL import Image, ImageDraw

    def depot(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=GREEN)
        d.rectangle([14 * ss, 14 * ss, W - 14 * ss, H - 14 * ss], outline=CREAM, width=5 * ss)
        d.rectangle([26 * ss, 26 * ss, W - 26 * ss, H - 26 * ss], outline=(214, 182, 110), width=2 * ss)
        fit_text(d, (W / 2, H / 2 + 4 * ss), 'TRAVELERS REST', FONT_SERIF, 150 * ss, 700, W * .88, CREAM, anchor='mm')
    sl, w, h = p.region('depot_sign')
    p.alb[sl] = paint_image(p, 'depot_sign', depot)
    p.orm[sl][..., 1] = 150

    def market(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=(236, 226, 198))
        d.rectangle([10 * ss, 10 * ss, W - 10 * ss, H - 10 * ss], outline=OXBLOOD, width=6 * ss)
        fit_text(d, (W / 2, H * .36), 'FARMERS MARKET', FONT_SERIF, 108 * ss, 700, W * .88, OXBLOOD, anchor='mm')
        fit_text(d, (W / 2, H * .76), 'TRAILBLAZER PARK  ·  SATURDAYS', FONT_SANS, 52 * ss, 600, W * .88, GREEN, anchor='mm')
        # peach and tomato marks
        for x, c in ((70, (238, 146, 78)), (W / ss - 70, (206, 58, 42))):
            d.ellipse([(x - 34) * ss, (H / ss * .5 - 34) * ss, (x + 34) * ss, (H / ss * .5 + 34) * ss], fill=c)
            d.polygon([((x + 2) * ss, (H / ss * .5 - 34) * ss), ((x + 26) * ss, (H / ss * .5 - 58) * ss), ((x + 12) * ss, (H / ss * .5 - 30) * ss)], fill=(86, 140, 58))
    sl, w, h = p.region('market_sign')
    p.alb[sl] = paint_image(p, 'market_sign', market)
    p.orm[sl][..., 1] = 170

    def trail(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=(46, 76, 56))
        d.rectangle([16 * ss, 16 * ss, W - 16 * ss, H - 16 * ss], outline=(228, 206, 150), width=6 * ss)
        fit_text(d, (W / 2, H * .30), 'TRAVELERS REST', FONT_SERIF, 132 * ss, 750, W * .88, (244, 234, 208), anchor='mm')
        d.line([(120 * ss, H * .47), (W - 120 * ss, H * .47)], fill=(228, 206, 150), width=4 * ss)
        fit_text(d, (W / 2 + 60 * ss, H * .60), 'Swamp Rabbit Trail', FONT_SERIF, 72 * ss, 500, W * .88, (228, 206, 150), anchor='mm')
        draw_rabbit(d, W / 2 - 330 * ss, H * .62, 26 * ss, (228, 206, 150))
        fit_text(d, (W / 2, H * .80), 'TRAILBLAZER PARK TRAILHEAD   ·   GREENVILLE 9.6 MI  ›', FONT_SANS, 40 * ss, 600, W * .88, (244, 234, 208), anchor='mm')
    sl, w, h = p.region('trail_sign')
    p.alb[sl] = paint_image(p, 'trail_sign', trail)
    p.orm[sl][..., 1] = 160

    def kmap(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=(238, 230, 206))
        d.rectangle([0, 0, W, 70 * ss], fill=GREEN)
        fit_text(d, (W / 2, 36 * ss), 'SWAMP RABBIT TRAIL', FONT_SERIF, 42 * ss, 700, W * .88, CREAM, anchor='mm')
        # stylised map: Reedy River blue, trail line north-south with stops
        d.rectangle([24 * ss, 90 * ss, W - 24 * ss, H - 70 * ss], fill=(214, 226, 190))
        pts = [(W * .62, 110 * ss), (W * .55, 170 * ss), (W * .58, 230 * ss), (W * .46, 290 * ss), (W * .50, 350 * ss), (W * .40, 420 * ss)]
        river = [(x + 44 * ss, y + 10 * ss) for x, y in pts]
        d.line(river, fill=(110, 160, 196), width=10 * ss, joint='curve')
        d.line(pts, fill=(206, 94, 44), width=8 * ss, joint='curve')
        for (x, y), lab in zip(pts, ['Travelers Rest', 'Furman', 'Sulphur Springs', 'Swamp Rabbit Cafe', 'Unity Park', 'Downtown']):
            d.ellipse([x - 9 * ss, y - 9 * ss, x + 9 * ss, y + 9 * ss], fill=(255, 250, 240), outline=(60, 50, 40), width=3 * ss)
            fit_text(d, (x - 16 * ss, y), lab, FONT_SANS, 22 * ss, 600, W * .88, (50, 50, 44), anchor='rm')
        d.ellipse([pts[0][0] - 20 * ss, pts[0][1] - 20 * ss, pts[0][0] + 20 * ss, pts[0][1] + 20 * ss], outline=(206, 60, 44), width=4 * ss)
        fit_text(d, (W / 2, H - 36 * ss), 'YOU ARE HERE  ·  TRAILBLAZER PARK', FONT_SANS, 26 * ss, 700, W * .88, GREEN, anchor='mm')
    sl, w, h = p.region('kiosk_map')
    p.alb[sl] = paint_image(p, 'kiosk_map', kmap)
    p.orm[sl][..., 1] = 120

    def kback(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=(238, 230, 206))
        d.rectangle([0, 0, W, 70 * ss], fill=OXBLOOD)
        fit_text(d, (W / 2, 36 * ss), 'TRAIL ETIQUETTE', FONT_SERIF, 40 * ss, 700, W * .88, CREAM, anchor='mm')
        lines = ['Keep right, pass left', 'Call out "on your left"', 'Bikes yield to walkers', 'Leash and clean up after pets',
                 'Trail open dawn to dusk', 'Lights after sunset']
        for i, t in enumerate(lines):
            y = (120 + i * 58) * ss
            d.ellipse([34 * ss, y - 9 * ss, 52 * ss, y + 9 * ss], fill=GREEN)
            fit_text(d, (66 * ss, y), t, FONT_SANS, 30 * ss, 600, W * .88, (50, 48, 42), anchor='lm')
        draw_rabbit(d, W / 2, H - 70 * ss, 22 * ss, GREEN)
    sl, w, h = p.region('kiosk_back')
    p.alb[sl] = paint_image(p, 'kiosk_back', kback)
    p.orm[sl][..., 1] = 120

    def chalk(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=(42, 48, 44))
        d.rectangle([8 * ss, 8 * ss, W - 8 * ss, H - 8 * ss], outline=(150, 110, 70), width=10 * ss)
        fit_text(d, (W / 2, H * .22), 'TODAY', FONT_SERIF, 44 * ss, 700, W * .88, (240, 236, 220), anchor='mm')
        for i, (t, c) in enumerate((('peaches', (244, 170, 110)), ('tomatoes', (236, 110, 96)), ('honey', (244, 208, 110)), ('okra', (160, 210, 140)))):
            fit_text(d, (W / 2, H * (.42 + i * .14)), t, FONT_SANS, 34 * ss, 600, W * .88, c, anchor='mm')
    sl, w, h = p.region('chalk')
    p.alb[sl] = paint_image(p, 'chalk', chalk)
    p.orm[sl][..., 1] = 230

    def repair(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=(58, 104, 132))
        fit_text(d, (W / 2, H * .3), 'BIKE', FONT_SANS, 70 * ss, 800, W * .88, (244, 240, 230), anchor='mm')
        fit_text(d, (W / 2, H * .55), 'REPAIR', FONT_SANS, 70 * ss, 800, W * .88, (244, 240, 230), anchor='mm')
        fit_text(d, (W / 2, H * .8), 'tools + air', FONT_SANS, 40 * ss, 600, W * .88, (210, 226, 236), anchor='mm')
    sl, w, h = p.region('repair')
    p.alb[sl] = paint_image(p, 'repair', repair)

    def route(im, d, W, H, ss):
        d.rectangle([0, 0, W, H], fill=(46, 76, 56))
        d.rectangle([6 * ss, 6 * ss, W - 6 * ss, H - 6 * ss], outline=(244, 234, 208), width=5 * ss)
        fit_text(d, (W / 2, H * .3), 'SRT', FONT_SANS, 70 * ss, 800, W * .88, (244, 234, 208), anchor='mm')
        draw_rabbit(d, W / 2, H * .68, 22 * ss, (228, 206, 150))
    sl, w, h = p.region('route_sign')
    p.alb[sl] = paint_image(p, 'route_sign', route)

    def ctop(im, d, W, H, ss):
        cols = [(206, 58, 42), (240, 150, 80), (86, 140, 58), (236, 196, 72)]
        d.rectangle([0, 0, W, H], fill=(128, 92, 58))
        q = W // 2
        for i in range(4):
            x0, y0 = (i % 2) * q, (i // 2) * q
            d.rectangle([x0 + 6 * ss, y0 + 6 * ss, x0 + q - 6 * ss, y0 + q - 6 * ss], fill=(70, 50, 34))
            for a in range(4):
                for b in range(4):
                    cx = x0 + (a + .5) * q / 4
                    cy = y0 + (b + .5) * q / 4
                    r = q / 9.5
                    c = cols[i]
                    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=c)
                    d.ellipse([cx - r * .45, cy - r * .6, cx - r * .05, cy - r * .2], fill=tuple(min(255, int(k * 1.25)) for k in c))
    sl, w, h = p.region('crate_top')
    p.alb[sl] = paint_image(p, 'crate_top', ctop)


def paint():
    p = Painter(atlas, seed=1886)
    p.paint('board', BUFF, vary=.025, pattern=pat_board, rough=.85, normal=.9)
    p.paint('trim', GREEN, vary=.02, rough=.7)
    p.paint('wainscot', OXBLOOD, vary=.03, pattern=pat_wainscot, rough=.75)
    p.paint('roof', ROOF, vary=.03, pattern=pat_roof, rough=.5, metal=.35, normal=1.0)
    p.paint('soffit', (232, 218, 184), vary=.02, pattern=pat_soffit, rough=.85, emissive=(46, 32, 18))
    p.paint('brick', (156, 76, 56), vary=.05, pattern=pat_brick, rough=.9, normal=1.2)
    p.paint('brick_edge', (128, 62, 46), vary=.04, pattern=pat_brick_edge, rough=.9)
    p.paint('timber', TIMBER, vary=.05, pattern=pat_timber, rough=.85)
    p.paint('concrete', (178, 174, 164), vary=.04, pattern=pat_concrete, rough=.92)
    p.paint('stone', (156, 146, 128), vary=.04, pattern=pat_stone, rough=.92, normal=1.2)
    p.paint('iron', (36, 44, 40), vary=.02, rough=.5, metal=.7)
    p.paint('lamp_glass', (255, 232, 180), vary=0, rough=.3, emissive=(255, 196, 120))
    p.paint('bench_wood', (150, 102, 62), vary=.04, pattern=pat_timber, rough=.75)
    p.paint('galv', (150, 156, 158), vary=.04, rough=.45, metal=.8)
    p.paint('rail', (92, 80, 70), vary=.08, rough=.6, metal=.6)
    p.paint('tie', (84, 66, 52), vary=.08, pattern=pat_timber, rough=.95)
    p.paint('barrel', (132, 92, 58), vary=.05, pattern=pat_barrel, rough=.85)
    p.paint('flowers', (70, 116, 58), vary=.05, pattern=pat_flowers, rough=.9, normal=.8)
    p.paint('produce', (200, 80, 50), vary=.02, pattern=pat_produce, rough=.6)
    p.paint('crate', (176, 134, 88), vary=.04, pattern=pat_crate, rough=.85)
    p.paint('chalk', (42, 48, 44), vary=0, rough=.9)
    p.paint('cart', (150, 52, 40), vary=.03, rough=.6)
    p.paint('chimney', (146, 70, 52), vary=.04, pattern=pat_brick_edge, rough=.9)
    p.paint('ridge', (84, 128, 96), vary=.02, rough=.45, metal=.35)
    p.paint('window', CREAM, vary=0, pattern=pat_window, rough=.3, emissive=lambda u, v, b: win_emit(u, v, b, .9))
    p.paint('door', OXBLOOD, vary=0, pattern=pat_door(OXBLOOD, glass=True), rough=.6)
    p.paint('door_men', GREEN, vary=0, pattern=pat_door(GREEN, glass=False, label='men'), rough=.6)
    p.paint('door_women', GREEN, vary=0, pattern=pat_door(GREEN, glass=False, label='women'), rough=.6)
    p.paint('window_bay', CREAM, vary=0, pattern=pat_bay, rough=.3, emissive=bay_emit)
    p.paint('cloth', (58, 108, 150), vary=.02, pattern=pat_cloth, rough=.9)
    p.paint('shrub', (58, 98, 56), vary=.06, pattern=pat_leaf, rough=.9)
    p.paint('post_cap', (30, 36, 32), vary=.02, rough=.5, metal=.6)
    for n in ('depot_sign', 'market_sign', 'trail_sign', 'kiosk_map', 'kiosk_back'):
        p.paint(n, (200, 200, 200), vary=0, rough=.6)
    p.paint('wood_dark', (78, 58, 42), vary=.05, pattern=pat_timber, rough=.85)
    p.paint('rubber', (30, 30, 30), vary=.02, rough=.9)
    p.paint('bin_green', (46, 84, 62), vary=.02, rough=.55, metal=.5)
    p.paint('leaf', (72, 112, 60), vary=.06, pattern=pat_leaf, rough=.9)
    p.paint('mulch', (92, 64, 44), vary=.1, pattern=pat_leaf, rough=.97)
    p.paint('repair', (58, 104, 132), vary=0, rough=.5)
    p.paint('route_sign', (46, 76, 56), vary=0, rough=.5)
    p.paint('crate_top', (128, 92, 58), vary=0, rough=.7)
    paint_signs(p)
    p.save(OUT, NAME, emissive=True)


# ----------------------------------------------------------------------------- geometry
def platform(part, low):
    """Brick platform with a ramped soldier-course edge on all sides."""
    x0, x1, y0, y1 = PX0, PX1, PY0, PY1
    r = RAMP
    part.face([(x0, y0, PZ), (x1, y0, PZ), (x1, y1, PZ), (x0, y1, PZ)], 'brick', want=(0, 0, 1))
    top = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    bot = [(x0 - r, y0 - r), (x1 + r, y0 - r), (x1 + r, y1 + r), (x0 - r, y1 + r)]
    for i in range(4):
        j = (i + 1) % 4
        a, b = top[i], top[j]
        c, d = bot[j], bot[i]
        mid = Vector(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, 0))
        out = Vector((mid.x, mid.y, .5))
        part.face([(a[0], a[1], PZ), (b[0], b[1], PZ), (c[0], c[1], 0), (d[0], d[1], 0)], 'brick_edge', want=out)


def depot(part, low, lights):
    z0 = PZ
    zt = z0 + WALL_H
    half = (DY1 - DY0) / 2
    zr = zt + half * math.tan(PITCH)
    # stone-and-brick foundation plinth
    part.box(((DX0 + DX1) / 2, (DY0 + DY1) / 2, z0 + .2), (DX1 - DX0 + .16, DY1 - DY0 + .16, .4), 'chimney', bottom=False)
    # wainscot (lower walls) and board-and-batten upper walls
    part.box(((DX0 + DX1) / 2, (DY0 + DY1) / 2, z0 + .4 + .5), (DX1 - DX0, DY1 - DY0, 1.0), 'wainscot', bottom=False, top='trim')
    part.box(((DX0 + DX1) / 2, (DY0 + DY1) / 2, z0 + 1.4 + (WALL_H - 1.4) / 2), (DX1 - DX0 - .06, DY1 - DY0 - .06, WALL_H - 1.4), 'board', bottom=False)
    # chair rail between wainscot and boards
    part.box(((DX0 + DX1) / 2, (DY0 + DY1) / 2, z0 + 1.42), (DX1 - DX0 + .08, DY1 - DY0 + .08, .08), 'trim')
    # corner boards
    if not low:
        for x in (DX0, DX1):
            for y in (DY0, DY1):
                part.box((x, y, z0 + .4 + (WALL_H - .4) / 2), (.16, .16, WALL_H - .4), 'trim')
        # frieze board under the eaves
        part.box(((DX0 + DX1) / 2, (DY0 + DY1) / 2, zt - .12), (DX1 - DX0 + .06, DY1 - DY0 + .06, .24), 'trim')
    # gable ends: west (enclosed) board; east gable over the porch is boarded too (above tie beam)
    gable_end(part, DX0 - .03, DY0, DY1, zt, zr, 'board', -1)
    gable_end(part, PORCH_X1, DY0, DY1, zt, zr, 'board', 1)
    gable_end(part, DX1 + .03, DY0, DY1, zt, zr, 'board', 1)
    # roof: deep eaves
    gable_roof(part, DX0, PORCH_X1, DY0, DY1, zt, zr, .9, 1.7, .16, 'roof', 'soffit', 'trim', low)
    # windows and doors
    nF, nB = (0, 1, 0), (0, -1, 0)
    wz = z0 + 1.95
    for x in (-14.6, -7.4):
        framed_opening(part, (x, DY1 + .03, wz), .9, 1.5, nF, 'window', 'trim', low=low)
    for x in (-10.0, -8.0):
        pass
    framed_opening(part, (-8.9 + 0.0, DY1 + .03, z0 + 1.2 + .0), 1.0, 2.2, nF, 'door', 'trim', sill=False, low=low)
    # operator's bay (projecting), centred at x=-11.6
    bx, bw, bd = -11.6, 2.6, .8
    part.box((bx, DY1 + bd / 2, z0 + .2), (bw + .12, bd + .08, .4), 'chimney', bottom=False)
    part.box((bx, DY1 + bd / 2, z0 + .4 + .5), (bw, bd, 1.0), 'wainscot', bottom=False, top='trim')
    bay_top = zt - bd * math.tan(PITCH) - .12
    part.box((bx, DY1 + bd / 2, z0 + 1.4 + (bay_top - z0 - 1.4) / 2), (bw - .04, bd - .04, bay_top - z0 - 1.4), 'board', bottom=False)
    part.box((bx, DY1 + bd / 2, z0 + 1.42), (bw + .08, bd + .08, .08), 'trim')
    part.box((bx, DY1 + bd / 2, bay_top - .1), (bw + .1, bd + .1, .2), 'trim')
    framed_opening(part, (bx, DY1 + bd + .01, wz - .05), 1.6, 1.5, nF, 'window_bay', 'trim', low=low)
    for s in (-1, 1):
        framed_opening(part, (bx + s * (bw / 2 + .01), DY1 + bd / 2, wz - .05), .5, 1.5, (s, 0, 0), 'window_bay', 'trim', frame=.06, low=low)
    # back: restrooms and a window
    framed_opening(part, (-14.2, DY0 - .03, z0 + 1.2), 1.0, 2.2, nB, 'door_men', 'trim', sill=False, low=low)
    framed_opening(part, (-12.4, DY0 - .03, z0 + 1.2), 1.0, 2.2, nB, 'door_women', 'trim', sill=False, low=low)
    framed_opening(part, (-9.6, DY0 - .03, wz), .9, 1.5, nB, 'window', 'trim', low=low)
    framed_opening(part, (-7.5, DY0 - .03, wz), .9, 1.5, nB, 'window', 'trim', low=low)
    # west gable: window pair + name board; east (porch-side) wall: door + window
    for y in (-2.6, -.9):
        framed_opening(part, (DX0 - .03, y, wz), .9, 1.5, (-1, 0, 0), 'window', 'trim', low=low)
    framed_opening(part, (DX1 + .03, -2.9, z0 + 1.2), 1.0, 2.2, (1, 0, 0), 'door', 'trim', sill=False, low=low)
    framed_opening(part, (DX1 + .03, -.6, wz), .9, 1.5, (1, 0, 0), 'window', 'trim', low=low)
    for x, nx in ((DX0 - .06, -1), (PORCH_X1 + .06, 1)):
        c = Vector((x, (DY0 + DY1) / 2, zt + .75))
        part.box(c - Vector((nx * .03, 0, 0)), (.06, 3.3, .82), 'trim')
        panel(part, c, 3.0, .7, (nx, 0, 0), 'depot_sign', off=.005)
    # front name board over the door
    c = Vector((-8.4, DY1 + .06, zt - .62))
    part.box(c, (3.6, .06, .74), 'trim')
    panel(part, c, 3.3, .62, (0, 1, 0), 'depot_sign', off=.035)
    # porch: posts, beams, knee braces, tie beam, porch floor boards
    part.box(((DX1 + PORCH_X1) / 2, (DY0 + DY1) / 2, z0 + .06), (PORCH_X1 - DX1 + .2, DY1 - DY0 + .2, .12), 'bench_wood', bottom=False)
    posts = [(PORCH_X1 - .1, DY1 - .1), (PORCH_X1 - .1, DY0 + .1), (PORCH_X1 - .1, (DY0 + DY1) / 2)]
    for x, y in posts:
        part.box((x, y, z0 + .12 + (WALL_H - .12) / 2), (.22, .22, WALL_H - .12), 'trim', bevel=0 if low else .02)
        if not low:
            part.box((x, y, z0 + .22), (.3, .3, .2), 'trim')
    part.box((PORCH_X1 - .1, (DY0 + DY1) / 2, zt - .15), (.24, DY1 - DY0 + .3, .3), 'trim')
    for y in (DY1 - .1, DY0 + .1):
        part.box(((DX1 + PORCH_X1) / 2, y, zt - .15), (PORCH_X1 - DX1, .24, .3), 'trim')
    if not low:
        # knee braces under the eaves along both long walls and at the porch
        for x in (DX0 + .4, -13.0, -10.0, DX1 - .3, -4.2, PORCH_X1 - .1):
            for y, s in ((DY1, 1), (DY0, -1)):
                a = Vector((x, y + s * .05, zt - 1.1))
                b = Vector((x, y + s * 1.2, zt - 1.2 * math.tan(PITCH) - .1))
                part.obox(a, b, .12, .12, 'trim')
                part.obox(Vector((x, y + s * .04, zt - 1.2)), Vector((x, y + s * .04, zt - .1)), .14, .08, 'trim')
        for yy in ((DY0 + DY1) / 2 - .9, (DY0 + DY1) / 2 + .9):
            pass
        # rafter tails along both eaves
        half_y = (DY1 - DY0) / 2
        slope = math.tan(PITCH)
        x = DX0 - .7
        while x < PORCH_X1 + .75:
            for s in (1, -1):
                yw = DY1 if s > 0 else DY0
                a = Vector((x, yw, zt - .12))
                b = Vector((x, yw + s * 1.62, zt - 1.62 * slope - .1))
                part.obox(a, b, .07, .14, 'trim')
            x += .8
        # chimney
        part.box((-13.6, -2.4, zr), (.62, .62, 2.2), 'chimney')
        part.box((-13.6, -2.4, zr + 1.14), (.78, .78, .12), 'trim')
    else:
        part.box((-13.6, -2.4, zr), (.62, .62, 2.2), 'chimney')
    # barn lights: front wall, porch, back (restrooms), west gable
    for x, y, n in ((-14.6, DY1, (0, 1, 0)), (-10.0, DY1, (0, 1, 0)), (-7.4 + .9, DY1, (0, 1, 0)),
                    (-13.3, DY0, (0, -1, 0)), (-8.6, DY0, (0, -1, 0))):
        c = Vector((x, y + n[1] * .5, zt - .45))
        if not low:
            lantern(part, c, 'lamp_glass', 'iron', low, 'barn', n=n)
        lights.append(c - Vector((0, 0, .08)))
    for x in (-4.4,):
        for y in (-.4, -3.1):
            c = Vector((x, y, zt - .55))
            if not low:
                lantern(part, c, 'lamp_glass', 'iron', low, 'pendant')
            lights.append(c - Vector((0, 0, .08)))
    return zr


def market_shed(part, low, lights):
    z0 = PZ
    zslab = z0 + .06
    part.box(((SX0 + SX1) / 2, (SY0 + SY1) / 2, z0 + .03), (SX1 - SX0 + 1.6, SY1 - SY0 + 1.6, .06), 'concrete', bottom=False)
    zeave = zslab + 3.5
    half = (SY1 - SY0) / 2
    zr = zeave + half * math.tan(math.radians(26))
    xs = [SX0 + i * 4 for i in range(5)]
    for x in xs:
        for y in (SY0, SY1):
            if not low:
                part.box((x, y, zslab + .15), (.44, .44, .3), 'concrete', bevel=.02, bottom=False)
            part.box((x, y, zslab + .3 + 1.6), (.3, .3, 3.2), 'timber', bevel=0 if low else .02)
            if not low:
                for s in (-1, 1):   # knee braces to the eave beam
                    if (x == SX0 and s < 0) or (x == SX1 and s > 0):
                        continue
                    part.obox((x + s * .1, y, zeave - 1.2), (x + s * 1.0, y, zeave - .2), .12, .12, 'timber')
        # truss: tie beam, king post, struts
        part.box((x, (SY0 + SY1) / 2, zeave - .1), (.2, SY1 - SY0 + .3, .24), 'timber')
        if not low:
            part.box((x, (SY0 + SY1) / 2, (zeave + zr) / 2), (.18, .18, zr - zeave), 'timber')
            for s in (-1, 1):
                yy = (SY0 + SY1) / 2
                part.obox((x, yy, zeave), (x, yy + s * half, zeave), .18, .01, 'timber')
                part.obox((x, yy + s * .1, zeave + .1), (x, yy + s * half * .55, zeave + half * .45 * math.tan(math.radians(26))), .14, .14, 'timber')
                part.obox((x, yy + s * half * .98, zeave + .02), (x, yy + s * .05, zr - .02), .18, .2, 'timber')
    for y in (SY0, SY1):
        part.box(((SX0 + SX1) / 2, y, zeave - .2), (SX1 - SX0 + .3, .28, .34), 'timber')
    if not low:   # purlins
        for t in (.25, .55, .85):
            for s in (-1, 1):
                yy = (SY0 + SY1) / 2 + s * half * (1 - t)
                zz = zeave + half * t * math.tan(math.radians(26)) - .12
                part.box(((SX0 + SX1) / 2, yy, zz), (SX1 - SX0 + .8, .1, .14), 'timber')
    gable_roof(part, SX0, SX1, SY0, SY1, zeave + .08, zr + .08, .8, 1.0, .12, 'roof', 'timber', 'trim', low)
    # hanging market sign on the front eave beam
    c = Vector(((SX0 + SX1) / 2 - 2.0, SY1 + .32, zeave - .95))
    part.box(c, (5.4, .08, 1.06), 'wood_dark')
    panel(part, c, 5.2, 1.3 * .75, (0, 1, 0), 'market_sign', off=.045)
    panel(part, c, 5.2, 1.3 * .75, (0, -1, 0), 'market_sign', off=.045)
    if not low:
        for s in (-1, 1):
            part.rod((c.x + s * 2.4, c.y, c.z + .5), (c.x + s * 2.4, c.y, zeave - .38), .015, 'iron', seg=4)
            part.box((c.x + s * 2.4, SY1 + .2, zeave - .3), (.06, .3, .06), 'iron')
    # pendant lights inside
    for x in (SX0 + 2, SX0 + 6, SX0 + 10, SX0 + 14):
        cc = Vector((x, (SY0 + SY1) / 2, zeave - .75))
        if not low:
            lantern(part, cc, 'lamp_glass', 'iron', low, 'pendant')
        lights.append(cc - Vector((0, 0, .08)))
    # market tables with crates, cloth and a chalkboard
    if not low:
        for i, x in enumerate((SX0 + 2, SX0 + 6, SX0 + 10, SX0 + 14)):
            y = (SY0 + SY1) / 2 + (.8 if i % 2 else -.6)
            part.box((x, y, zslab + .76), (2.4, .9, .06), 'cloth')
            part.box((x, y + .45, zslab + .62), (2.4, .02, .26), 'cloth')
            for sx in (-1.1, 1.1):
                for sy in (-.38, .38):
                    part.box((x + sx, y + sy, zslab + .37), (.05, .05, .74), 'iron')
            for k, dx in enumerate((-.75, 0, .75)):
                cz = zslab + .79
                part.box((x + dx, y - .05, cz + .09), (.58, .4, .18), 'crate', top='crate_top')
            # crates stacked on the ground
            part.box((x - .6, y - .9, zslab + .15), (.6, .42, .3), 'crate', top='crate_top')
            part.box((x + .2, y - .95, zslab + .15), (.6, .42, .3), 'crate', top='crate_top')
            part.box((x + .2, y - .95, zslab + .45), (.6, .42, .3), 'crate', top='crate_top', rot=.12)
        # chalkboard A-frame at the shed front
        cx, cy = SX0 + 4, SY1 + 1.1
        for s in (-1, 1):
            m = Matrix.Rotation(s * .22, 4, 'X')
            part.box((cx, cy + s * .14, zslab + .45), (.64, .04, .9), 'chalk', tilt=m)
        panel(part, (cx, cy + .2, zslab + .47), .56, .8, (0, .97, .24), 'chalk', off=.0)


def trail_sign(part, low):
    cx, cy = -.6, 5.2
    z0 = PZ
    part.box((cx, cy, z0 + .3), (3.6, .8, .6), 'stone', bevel=0 if low else .05, top='concrete')
    part.box((cx, cy, z0 + .63), (3.75, .9, .06), 'concrete')
    for s in (-1, 1):
        part.box((cx + s * 1.5, cy, z0 + .66 + 1.2), (.26, .26, 2.4), 'timber', bevel=0 if low else .02)
    c = Vector((cx, cy, z0 + 1.95))
    part.box(c, (2.84, .12, 1.48), 'wood_dark', bevel=0 if low else .015)
    panel(part, c, 2.7, 1.35, (0, 1, 0), 'trail_sign', off=.062)
    panel(part, c, 2.7, 1.35, (0, -1, 0), 'trail_sign', off=.062)
    # little gable cap
    zt = z0 + 3.1
    part.face([(cx - 1.9, cy + .45, zt), (cx + 1.9, cy + .45, zt), (cx + 1.9, cy, zt + .35), (cx - 1.9, cy, zt + .35)], 'roof', want=(0, 1, 1))
    part.face([(cx - 1.9, cy - .45, zt), (cx + 1.9, cy - .45, zt), (cx + 1.9, cy, zt + .35), (cx - 1.9, cy, zt + .35)], 'roof', want=(0, -1, 1))
    part.face([(cx - 1.9, cy + .45, zt), (cx + 1.9, cy + .45, zt), (cx + 1.9, cy, zt + .3), (cx - 1.9, cy, zt + .3)], 'soffit', want=(0, -1, -1))
    part.face([(cx - 1.9, cy - .45, zt), (cx + 1.9, cy - .45, zt), (cx + 1.9, cy, zt + .3), (cx - 1.9, cy, zt + .3)], 'soffit', want=(0, 1, -1))
    part.box((cx, cy, zt - .06), (3.1, .2, .14), 'timber')
    # flowers in front of the stone base
    if not low:
        part.box((cx, cy + .75, z0 + .15), (3.4, .6, .3), 'brick_edge', top='flowers')
        for k in range(7):
            part.sphere((cx - 1.5 + k * .5, cy + .75, z0 + .34), .2, 'flowers', seg=6, rings=3, scale=(1.3, 1.1, .7))
    return c


def kiosk(part, low):
    cx, cy = -.6, 1.4
    z0 = PZ
    for s in (-1, 1):
        part.box((cx + s * .95, cy, z0 + 1.3), (.2, .2, 2.6), 'timber', bevel=0 if low else .02)
    c = Vector((cx, cy, z0 + 1.55))
    part.box(c, (1.72, .1, 1.72), 'wood_dark')
    panel(part, c, 1.5, 1.5, (0, 1, 0), 'kiosk_map', off=.052)
    panel(part, c, 1.5, 1.5, (0, -1, 0), 'kiosk_back', off=.052)
    zt = z0 + 2.62
    for s in (1, -1):
        part.face([(cx - 1.25, cy + s * .7, zt), (cx + 1.25, cy + s * .7, zt), (cx + 1.25, cy, zt + .45), (cx - 1.25, cy, zt + .45)], 'roof', want=(0, s, 1))
        part.face([(cx - 1.25, cy + s * .7, zt), (cx + 1.25, cy + s * .7, zt), (cx + 1.25, cy, zt + .4), (cx - 1.25, cy, zt + .4)], 'soffit', want=(0, -s, -1))
    part.box((cx, cy, zt - .05), (2.1, .2, .12), 'timber')
    if not low:
        # brochure box
        part.box((cx + .55, cy + .12, z0 + .55), (.3, .16, .36), 'bin_green')
    return Vector((cx, cy + 1.0, 0))


def rail_display(part, low):
    """Short heritage rail panel in front of the depot: ties, two rails, bumper posts."""
    y = 4.6
    x0, x1 = -17.2, -8.2
    z0 = PZ
    part.box(((x0 + x1) / 2, y, z0 + .03), (x1 - x0 + .4, 2.8, .06), 'mulch', bottom=False)
    if not low:
        x = x0
        while x <= x1 + 1e-6:
            part.box((x, y, z0 + .1), (.22, 2.5, .1), 'tie')
            x += .6
    else:
        part.box(((x0 + x1) / 2, y, z0 + .1), (x1 - x0, 2.5, .1), 'tie')
    for s in (-1, 1):
        yy = y + s * .72
        part.box(((x0 + x1) / 2, yy, z0 + .2), (x1 - x0 + .3, .07, .1), 'rail')
        if not low:
            part.box(((x0 + x1) / 2, yy, z0 + .27), (x1 - x0 + .3, .12, .05), 'rail')
    if not low:
        # timber bumper at the west end
        part.box((x0 - .3, y, z0 + .45), (.3, 2.2, .3), 'cart')
        for s in (-1, 1):
            part.box((x0 - .3, y + s * .9, z0 + .3), (.28, .28, .6), 'timber')
        # route marker post
        part.box((x1 + .9, y + 1.3, z0 + .6), (.1, .1, 1.2), 'iron')
        panel(part, (x1 + .9, y + 1.36, z0 + 1.05), .36, .4, (0, 1, 0), 'route_sign')


def baggage_cart(part, low, c, yaw):
    R = Matrix.Rotation(yaw, 4, 'Z')
    C = Vector(c)

    def T(x, y, z):
        return C + R @ Vector((x, y, z))
    part.box(T(0, 0, .62), (2.2, 1.0, .08), 'bench_wood', rot=yaw)
    for s in (-1, 1):
        part.box(T(0, s * .48, .78), (2.2, .05, .24), 'cart', rot=yaw)
        part.box(T(s * 1.08, 0, .78), (.05, 1.0, .24), 'cart', rot=yaw)
    for sx in (-.7, .7):
        for sy in (-.52, .52):
            cc = T(sx, sy, .0)
            if low:
                part.box(cc + Vector((0, 0, .3)), (.6, .08, .6), 'iron', rot=yaw)
            else:
                # spoked iron wheel approximated as a thick disc (axis along local Y)
                a = T(sx, sy - .04, .3)
                b = T(sx, sy + .04, .3)
                part.rod(a, b, .3, 'iron', seg=12)
    part.box(T(0, 0, .5), (2.0, .12, .12), 'iron', rot=yaw)
    part.obox(T(1.1, 0, .6), T(1.9, 0, .25), .06, .06, 'iron')
    if not low:
        # a couple of trunks and a sack on the cart
        part.box(T(-.5, .05, .86), (.8, .5, .4), 'wood_dark', rot=yaw + .05, bevel=.02)
        part.box(T(.4, -.1, .8), (.6, .45, .28), 'barrel', rot=yaw - .1, bevel=.02)
        part.sphere(T(.6, .2, .78), .2, 'crate', seg=8, rings=4, scale=(1.3, 1, .7))


def barrel_planter(part, c, low):
    c = Vector(c)
    part.cyl(c, .4, .55, 'barrel', seg=8 if low else 14, r2=.36, top='mulch')
    if not low:
        part.sphere(c + Vector((0, 0, .6)), .42, 'flowers', seg=8, rings=4, scale=(1, 1, .7))


def bin_pair(part, c, low):
    c = Vector(c)
    for k, reg in enumerate(('bin_green', 'galv')):
        cc = c + Vector((k * .7, 0, 0))
        part.cyl(cc, .3, .95, reg, seg=8 if low else 12)
        part.cyl(cc + Vector((0, 0, .95)), .33, .06, 'iron', seg=8 if low else 12)


def repair_stand(part, c, low):
    c = Vector(c)
    part.box(c + Vector((0, 0, .6)), (.12, .12, 1.2), 'bin_green')
    part.obox(c + Vector((0, 0, 1.15)), c + Vector((.45, 0, 1.4)), .06, .06, 'bin_green')
    panel(part, c + Vector((0, .07, .75)), .1 + .1, .34, (0, 1, 0), 'repair')
    if not low:
        part.cyl(c + Vector((.35, .3, 0)), .08, .95, 'bin_green', seg=8)
        part.rod(c + Vector((.35, .3, .9)), c + Vector((.1, .4, .6)), .012, 'rubber', seg=4)


def picnic_table(part, c, yaw, low):
    R = Matrix.Rotation(yaw, 4, 'Z')
    C = Vector(c)

    def T(x, y, z):
        return C + R @ Vector((x, y, z))
    part.box(T(0, 0, .74), (1.9, .78, .05), 'bench_wood', rot=yaw, bevel=0 if low else .01)
    for s in (-1, 1):
        part.box(T(0, s * .62, .45), (1.9, .28, .045), 'bench_wood', rot=yaw, bevel=0 if low else .01)
        if not low:
            for sy in (-1, 1):
                part.obox(T(s * .7, sy * .75, 0), T(s * .7, sy * .05, .72), .06, .08, 'iron')
            part.obox(T(s * .7, -.8, .42), T(s * .7, .8, .42), .06, .06, 'iron')


def planter_tree(part, c, low, seed=0):
    c = Vector(c)
    part.box(c + Vector((0, 0, .25)), (1.3, 1.3, .5), 'brick_edge', top='mulch', bevel=0 if low else .02)
    part.box(c + Vector((0, 0, .5)), (1.42, 1.42, .06), 'concrete')
    part.cyl(c + Vector((0, 0, .5)), .09, 2.0, 'tie', seg=6, r2=.06, caps=False)
    part.sphere(c + Vector((0, 0, 3.0)), 1.25, 'leaf', seg=8 if low else 12, rings=4 if low else 7, scale=(1, 1, .85))
    if not low:
        part.sphere(c + Vector((.55, .25, 3.55)), .8, 'leaf', seg=10, rings=5, scale=(1, 1, .85))
        part.sphere(c + Vector((-.5, -.2, 2.6)), .75, 'leaf', seg=10, rings=5, scale=(1, 1, .8))
        part.sphere(c + Vector((0, 0, .58)), .45, 'flowers', seg=8, rings=3, scale=(1.4, 1.4, .4))


def build(low=False):
    P.reset()
    kit = Kit(atlas, NAME, OUT)
    name = NAME + ('_lod1' if low else '')
    Part.only = {'brick', 'roof', 'board', 'wainscot'} if low else None
    lights = []
    plat = Part(kit, 'platform', sharp_deg=40)
    platform(plat, low)
    D = Part(kit, 'depot', sharp_deg=35)
    zr = depot(D, low, lights)
    S = Part(kit, 'market_shed', sharp_deg=35)
    market_shed(S, low, lights)
    F = Part(kit, 'furnishings', sharp_deg=40)
    sign_c = trail_sign(F, low)
    kiosk_front = kiosk(F, low)
    rail_display(F, low)
    benches = [((-4.4, -1.8, PZ + .12), 0.0), ((-14.3, 1.35, PZ), 0.0), ((3.2, 5.3, PZ), 0.0), ((-9.2, -5.2, PZ), math.pi)]
    for (bx, by, bz), yaw in benches:
        bench(F, (bx, by, bz), yaw, 'bench_wood', 'iron', low)
    for i in range(7):
        if low:
            F.box((6.0 + i * 1.1, 4.4, PZ + .42), (.06, .7, .84), 'iron', bottom=False)
        else:
            bike_rack_hoop(F, (6.0 + i * 1.1, 4.4, PZ), math.pi / 2, 'iron', seg=6)
    if low:
        for x in (8.0, 13.6):
            picnic_table(F, (x, 2.1, PZ), 0.0, low)
        for i, (x, y) in enumerate(((1.6, 3.2), (17.6, 3.2), (-18.2, 3.4))):
            planter_tree(F, (x, y, PZ), low, i)
        baggage_cart(F, low, (-5.2, 2.3, PZ), .3)
    if not low:
        baggage_cart(F, low, (-5.2, 2.3, PZ), .3)
        for c in ((-16.9, 1.3, PZ), (-16.9, -5.3, PZ), (1.3, 4.9, PZ), (19.0, 1.9, PZ), (1.6, -7.8, PZ)):
            barrel_planter(F, c, low)
        bin_pair(F, (13.9, 4.6, PZ), low)
        for x in (8.0, 13.6):
            picnic_table(F, (x, 2.1, PZ), 0.0, low)
        for i, (x, y) in enumerate(((1.6, 3.2), (17.6, 3.2), (-18.2, 3.4))):
            planter_tree(F, (x, y, PZ), low, i)
        repair_stand(F, (15.8, 4.6, PZ), low)
        # shrub row behind the depot
        for k in range(8):
            F.sphere((-16 + k * 1.45, -6.6, PZ + .35), .62, 'shrub', seg=8, rings=4, scale=(1.3, 1.0, .85))
    lamps = []
    for x, y in ((-18.6, 6.8), (-6.0, 6.8), (8.0, 6.8), (18.6, 6.8), (18.6, -8.2), (-18.6, -8.2)):
        if low:
            F.box((x, y, PZ + 1.55), (.1, .1, 3.1), 'iron', bottom=False)
            F.box((x, y, PZ + 3.36), (.26, .26, .38), 'lamp_glass')
            lamps.append(Vector((x, y, PZ + 3.36)))
        else:
            lamps.append(lamp_post(F, (x, y, PZ), 'lamp_glass', 'iron', h=3.6, low=low))
    for part in (plat, D, S, F):
        o = part.build()
        o.data.calc_loop_triangles()
        print('PART_TRIS', name, o.name, len(o.data.loop_triangles))
    # markers (Blender coords; exported as empties)
    marker('entrance', (0, PY1 + RAMP + .4, 0))
    marker('kiosk', kiosk_front)
    marker('trail_sign', (sign_c.x, sign_c.y + 1.4, 0))
    marker('depot_door', (-8.9, DY1 + .8, PZ))
    marker('market', ((SX0 + SX1) / 2, (SY0 + SY1) / 2, PZ + .06))
    marker('bike_racks', (9.3, 4.4, PZ))
    for i, ((bx, by, bz), yaw) in enumerate(benches):
        m = marker(f'bench_{i}', (bx, by + (.05 if yaw == 0 else -.05), bz + .44), yaw)
    for i, c in enumerate(lights):
        marker(f'light_{i}', c)
    for i, c in enumerate(lamps):
        marker(f'lamp_{i}', c)
    # colliders
    cz = PZ
    collider('depot-colonly', ((DX0 + DX1) / 2, (DY0 + DY1) / 2, cz + WALL_H / 2), (DX1 - DX0, DY1 - DY0, WALL_H))
    collider('bay-colonly', (-11.6, DY1 + .4, cz + WALL_H / 2), (2.6, .8, WALL_H))
    for x, y in ((PORCH_X1 - .1, DY1 - .1), (PORCH_X1 - .1, DY0 + .1), (PORCH_X1 - .1, (DY0 + DY1) / 2)):
        collider(f'porch_post_{int(abs(y) * 10)}-colonly', (x, y, cz + WALL_H / 2), (.24, .24, WALL_H))
    for i in range(5):
        for j, y in enumerate((SY0, SY1)):
            collider(f'shed_post_{i}{j}-colonly', (SX0 + i * 4, y, cz + 1.8), (.44, .44, 3.6))
    collider('trail_sign-colonly', (sign_c.x, sign_c.y, cz + 1.5), (3.6, .8, 3.0))
    collider('kiosk-colonly', (-.6, 1.4, cz + 1.3), (2.1, .3, 2.6))
    # rideable platform: frustum hull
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
    return K.export(name, metadata(low, zr), NAME)


def metadata(low, zr):
    return {
        'family': NAME, 'lod': int(low),
        'footprint_m': [round(PX1 - PX0 + 2 * RAMP, 2), round(PY1 - PY0 + 2 * RAMP, 2)],
        'height_m': round(zr + .2, 2),
        'origin': 'Brick platform centre at grade. -Z front faces the Swamp Rabbit Trail.',
        'entrance_godot_m': blender_to_godot((0, PY1 + RAMP + .4, 0)),
        'nodes': ['platform', 'depot', 'market_shed', 'furnishings'],
        'double_sided': False,
        'reference_status': ('Stylised interpretation of the Trailblazer Park trailhead in Travelers Rest: depot-style trail '
                             'pavilion, the open farmers market shed, trail sign and kiosk. Layout, colours and sign wording '
                             'are original design, not a survey of the real structures.'),
        'references': REFERENCES,
        'collision': ('platform-colonly ramped hull (rideable, 12 cm top with 0.7 m ramps), depot and bay boxes, porch posts, '
                      'ten shed posts, trail sign and kiosk boxes. Benches, racks, cart and planters are visual only.'),
        'emission': ('Barn lights and pendants (lamp glass), lamp-post lanterns and warm depot windows. Scale emission 0 by '
                     'day to 1 at night; optional OmniLights at light_* (eaves/shed) and lamp_* (posts).'),
        'layout': f'game/assets/v2/landmarks/{NAME}_layout.json',
        'placement': ('Place at the trailblazer_park landmark (34.95413 N, -82.4434 W); rotate so -Z faces the trail '
                      'centreline; the platform ramps meet the trail edge at the entrance marker.'),
    }


def write_layout(reports):
    doc = {
        'name': NAME,
        'units': 'metres, Godot axes (Y up, -Z front); origin = platform centre at grade',
        'size': atlas.size,
        'regions': atlas.layout(),
        'origin': 'top-left',
        'landmark_id': 'trailblazer_park',
        'entrance': {'godot_m': blender_to_godot((0, PY1 + RAMP + .4, 0)), 'facing': 'toward the depot (+Z)'},
        'footprint_godot_m': {'min': blender_to_godot((PX0 - RAMP, PY1 + RAMP, 0)), 'max': blender_to_godot((PX1 + RAMP, PY0 - RAMP, 0))},
        'terrain_flat_pad_godot_m': [
            {'name': 'platform', 'min': [PX0 - RAMP - 1.0, 0, -(PY1 + RAMP + 1.0)], 'max': [PX1 + RAMP + 1.0, 0, -(PY0 - RAMP - 1.0)], 'y': 0,
             'note': 'Flatten to y=0 under the platform and its ramps plus 1 m apron; blend beyond.'},
        ],
        'trail': {'note': 'The Swamp Rabbit Trail runs along the -Z edge (asset front), roughly parallel to X.',
                  'suggested_centreline_z': -(PY1 + RAMP + 2.5)},
        'markers': K.node_positions(['entrance', 'kiosk', 'trail_sign', 'depot_door', 'market', 'bike_racks', 'bench_', 'light_', 'lamp_']),
        'marker_notes': {'bench_*': 'Seat centre at seat height; marker basis -Z is the direction a seated player faces.',
                         'light_*': 'Under-eave barn lights and shed pendants (bulb position).',
                         'lamp_*': 'Lamp-post lantern centres.'},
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
    print('DEPOT_DONE', reports[0]['triangles'], reports[1]['triangles'])
