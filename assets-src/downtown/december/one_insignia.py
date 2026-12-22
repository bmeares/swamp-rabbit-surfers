#!/usr/bin/env python3
"""One Liberty Square, 55 Beattie Place (1983, 17 storeys); the id one_insignia is
kept from the first catalogue.

Three sheets of near black glass held in a pale frame, and three narrow end
walls cut by one long deep window per storey, like the rungs of a ladder.
Metres in the frame of the City's block dt_p0467_m0934 (x east, y up, z south).
Heights of the pavement come from the game's own height map.

    python3 assets-src/downtown/december/one_insignia.py [OUT_DIR]

writes one_insignia.glb (near) and one_insignia_lod1.glb (far, same code with
low=True). Same input, same bytes. Shares its small tools with The Daniel.
"""
import math
import random
import sys
from pathlib import Path

import numpy as np
from shapely import Polygon, constrained_delaunay_triangles

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path[:0] = [str(HERE), str(HERE.parent)]
import glb                                                          # noqa: E402
import historic as kit                                              # noqa: E402
from historic import SHOP, WINDOW, LAMP, METAL, OFFICE, FLUTE, CREAM, shade  # noqa: E402
from landmark_building import (Mesh, Wall, normal, ground, glow, fan, planter, bollard, lounge, table, sconce, fig, bush, shrub,  # noqa: E402
                               flowers, body, box_body, CREAM_ROOM, WOOD_ROOM, DIM_ROOM, CONCRETE, WOOD, WOOD_DARK, BRASS,
                               PLATE, PLUM, TEAL, LEAF, UNIT_TINTS, TEAL_GLASS, TERRACOTTA)

IVORY = ("f8e8d0", "f3dfc4", "fbeedb")   # pale precast, warmed up from the photographs
IVORY_LOW = "e6cfb1"
HAZE, DEEP = (42, 62, 86), (13, 21, 39)  # what the glass shows: low sky near the street, deep navy above
LINE = "3d4f66"                          # thin ledges, one per storey
MULLION = "25334a"
SLOT = "253347"
ROOF = "dcbf98"
ROOF_LIGHT = "e7cfab"

FLOOR = 4.1            # the plaza in front of the doors
STOREY = 3.953
TOP = 71.33            # the City's parapet
DECK = 70.78
INSET = -.45           # glass behind the frame
HALL = 4.5             # lobby floor: just above the highest ground inside the walls


def level(i):
    return FLOOR + STOREY * i


BAND = level(16)


def tone(y):
    t = min(1., max(0., (y - FLOOR) / 66.))
    return (.95 + .06 * t) * (1. - .13 * math.exp(-max(0., y - FLOOR + .3) / 1.3))


# the City's outline, every edge from its left end to its right end as seen from outside
S = ((-22.05, 20.62), (28.96, 8.57))
E = ((28.98, 6.93), (25.77, -6.78))
NE = ((26.99, -6.95), (.27, -23.31))
N = ((.48, -22.30), (-10.50, -19.77))
NW = ((-10.82, -20.80), (-27.06, 5.74))
W = ((-26.04, 5.61), (-22.84, 19.24))
RETURNS = (((28.96, 8.57), (30.0, 6.77)), ((30.0, 6.77), (28.98, 6.93)), ((25.77, -6.78), (26.99, -6.95)), ((.27, -23.31), (.48, -22.30)),
           ((-10.50, -19.77), (-10.82, -20.80)), ((-27.06, 5.74), (-26.04, 5.61)), ((-22.84, 19.24), (-23.82, 19.56)), ((-23.82, 19.56), (-22.05, 20.62)))
RING = [S[0], S[1], (30.0, 6.77), E[0], E[1], NE[0], NE[1], N[0], N[1], NW[0], NW[1], W[0], W[1], (-23.82, 19.56)]


# ---------------------------------------------------------------- the glass
def rooms(rng, floor, count):
    """A seed per window, 0 where the light is off. Lamps burn in short runs."""
    busy = {2: .30, 4: .10, 5: .34, 7: .12, 8: .40, 10: .22, 12: .36, 13: .10, 15: .30}
    out = []
    while len(out) < count:
        run = rng.randint(2, 4)
        lit = rng.random() < busy.get(floor, .04)
        warm = rng.uniform(.03, .20)             # one lamp colour for the whole run
        out += [round(warm + rng.uniform(-.004, .004), 4) if lit else 0. for _ in range(run)]
    return out[:count]


def glass(i):
    t = min(1., max(0., (i - 1) / 14.)) ** .62
    return [a + (b - a) * t for a, b in zip(HAZE, DEEP)]


def tint(i, light=1.):
    return "%02x%02x%02x" % tuple(int(round(min(255., v * light))) for v in glass(i))


def lamp_room(w, a, b, y, h, z, seed, day):
    """An office with its light on: by day it keeps the colour `day` of the glass
    around it (the shader's window paint, worked backwards), at night it is a warm room."""
    c = [max(0., (v / 255.) ** 2 / (.63 + .54 * seed) - .3 * s) / .308 for v, s in zip(day, (.06, .11, .16))]
    colour = "%02x%02x%02x" % tuple(int(round(255. * min(1., v) ** .5)) for v in c)
    glow(w, ((a, y, z), (b, y, z), (b, h, z), (a, h, z)), colour, seed)


# Quiet shapes mirrored in each sheet: kind, left and right end (share of the
# width), foot and top in storeys, tint. South: the brick tower, the slim pale tower
# and the white decks that the drone picture shows in this glass. Elford Street: the
# round trees of the old cemetery. West: roofs and trees.
MIRROR = {
    55: (("box", .015, .235, 0, 10.3, "52404f"), ("box", .015, .235, 10.3, 10.8, "7d7682"), ("gable", .25, .335, 0, 2.5, "54616c"), ("box", .345, .44, 0, 4.4, "4c465e"),
         ("tree", .43, .53, 0, 2.3, "2d5148"), ("box", .57, .72, 0, 3.0, "7f9495"), ("box", .72, .865, 0, 7.7, "76909f"), ("box", .865, .90, 0, 3.0, "7f9495"), ("box", .905, .985, 0, 4.5, "8b9698")),
    56: (("tree", .02, .25, 0, 3.3, "2f5349"), ("tree", .19, .47, 0, 4.0, "274a42"), ("tree", .42, .66, 0, 4.7, "315850"), ("tree", .60, .84, 0, 3.5, "2b5048"), ("tree", .79, .985, 0, 4.4, "30564f")),
    57: (("gable", .03, .19, 0, 2.4, "51505f"), ("tree", .16, .37, 0, 3.4, "2d5047"), ("gable", .38, .56, 0, 2.9, "556271"), ("box", .52, .66, 0, 6.2, "514a60"),
         ("tree", .62, .86, 0, 4.1, "294b45"), ("gable", .83, .985, 0, 2.6, "564c5b")),
}


BLEND = .42


def seen(seed, share, storey):
    """Colour of the sheet at one spot, mirrored shape included."""
    c = glass(storey)
    for kind, l, r, low, high, colour in MIRROR[seed]:
        edge = .1 * (r - l) if kind == "tree" else 0.
        if l + edge < share < r - edge and low <= storey - 1.2 < high * (.9 if kind == "tree" else 1.):
            c = [p + (int(colour[k:k + 2], 16) - p) * BLEND for p, k in zip(c, (0, 2, 4))]
    return c


def mirror(w, a, b, seed, z, blend=BLEND):
    """Each shape is mixed with the glass behind it, corner by corner."""
    for n, (kind, l, r, low, high, colour) in enumerate(MIRROR[seed]):
        foot = level(1) + .72
        l, r, y, h = a + (b - a) * l, a + (b - a) * r, foot + low * STOREY, foot + high * STOREY
        c = (l + r) / 2
        if kind == "tree":
            half, mid = (r - l) / 2, y + (h - y) * .42
            pts = [(l + .22 * half, y), (r - .22 * half, y)]
            pts += [(c + half * math.cos(math.pi * k / 7), mid + (h - mid) * math.sin(math.pi * k / 7)) for k in range(8)]
        else:
            pts = [(l, y), (r, y), (r, h)] + ([(c, h + .62 * STOREY)] if kind == "gable" else []) + [(l, h)]
        own = [int(colour[k:k + 2], 16) for k in (0, 2, 4)]
        cols = []
        for _, v in pts:
            behind = glass((v - FLOOR) / STOREY)
            cols.append(shade("%02x%02x%02x" % tuple(int(round(p + (q - p) * blend)) for p, q in zip(behind, own)), 1.))
        out = (-w.dz, 0., w.dx)
        w.mesh.add([w.point(x, v, z + .015 * (n % 2)) for x, v in pts], [out] * len(pts), cols, METAL, 0.,
                   faces=[(0, k, k + 1) for k in range(1, len(pts) - 1)])


def glass_wall(m, ends, panes, seed, low, lowest=1):
    """A sheet of dark glass inside a pale frame."""
    w = Wall(m, *ends, tone)
    rng = random.Random(seed)
    n = w.width
    edge = 1.05
    a, b = edge, n - edge
    foot = -2.6
    at = [a + (b - a) * k / panes for k in range(panes + 1)]
    dice = random.Random(seed * 7)
    lamps = {i: rooms(dice, i, panes) for i in range(lowest, 16)}      # the same for near and far
    if low:
        for x0, x1 in ((0, edge), (b, n)):
            w.pane(x0, x1, foot, BAND, 0., IVORY[0])
        w.pane(0, n, BAND, TOP + .12, 0., IVORY[2])
        for i in range(lowest, 16):
            y, top = level(i) + (.65 if i == lowest else .8), level(i + 1) + .8 if i < 15 else BAND
            w.pane(a, b, y, top, INSET, tint(i, .98), METAL)
            if i > lowest:
                w.pane(a, b, y - .10, y + .06, INSET + .12, LINE, METAL, light=.8)
        mirror(w, a, b, seed, INSET + .06)
        for k in range(4, panes, 4):
            w.pane(at[k] - .07, at[k] + .07, level(lowest) + .7, BAND, INSET + .12, MULLION, METAL)
        for i in range(lowest, 16):
            for k, s in enumerate(lamps[i]):
                if s:
                    lamp_room(w, at[k], at[k + 1], level(i) + .8, level(i) + 3.25, INSET + .16, s, seen(seed, (k + .5) / panes, i + .5))
        return w
    # frame: two slender posts and a deep band, in lengths that differ a little
    for x0, x1, left, right in ((0, edge, False, True), (b, n, True, False)):
        for i in range(-1, 16, 4):
            y, h = (foot if i < 0 else level(i)), min(BAND, level(i + 4))
            w.pier(x0, x1, y, h, INSET - .1, 0., IVORY[(i + 1) // 4 % 3], 1., left, right, .88)
    band = 7
    for i in range(band):
        w.pane(n * i / band, n * (i + 1) / band, BAND, TOP - .95, 0., IVORY[(i * 2) % 3])
    w.flat(a, b, BAND, INSET - .1, 0., IVORY[1], .60, up=False)
    # the glass itself, storey by storey
    for i in range(lowest, 16):
        y, h = level(i) + .8, level(i) + 3.25
        for k, s in enumerate(lamps[i]):
            v = rng.uniform(.93, 1.07)
            w.pane(at[k], at[k + 1], y, h, INSET, tint(i, v), METAL, light=(1.10, 1.10, .90, .90))
            if s:
                lamp_room(w, at[k] + .03, at[k + 1] - .03, y + .02, h - .04, INSET + .08, s, seen(seed, (k + .5) / panes, i + .5))
        w.pane(a, b, h, level(i + 1) + .8 if i < 15 else BAND, INSET, tint(i + .5), METAL, light=rng.uniform(.80, .90))
        w.pane(a, b, y - .12, y, INSET + .13, LINE, METAL)
        w.flat(a, b, y, INSET, INSET + .13, LINE, 1.25, kind=METAL)
        w.flat(a, b, y - .12, INSET, INSET + .13, MULLION, .8, up=False)
    mirror(w, a, b, seed, INSET + .035)
    for k in range(2, panes, 2):
        w.pier(at[k] - .045, at[k] + .045, level(lowest) + .7, BAND, INSET, INSET + .10, MULLION, kind=METAL)
    return w


# ------------------------------------------------------------ the end walls
def ladder(m, ends, x0, x1, seed, low, start=1):
    """A pale end wall with one long, deep window on every storey."""
    w = Wall(m, *ends, tone)
    rng = random.Random(seed)
    n = w.width
    deep = -.62
    spans = [(level(i) + (.75 if i == 15 else 1.05), level(i) + (3.35 if i == 15 else 2.85)) for i in range(start, 16)]
    if low:
        w.pane(0, n, -3., TOP + .12, 0., IVORY[0])
        for i, (y, h) in enumerate(spans):
            seeds = [round(rng.uniform(.03, .2), 4) if rng.random() < .15 else 0. for _ in range(3)]
            w.pane(x0, x1, y, h, .03, SLOT, METAL, light=.92)
            for k, lit in enumerate(seeds):
                if lit:
                    lamp_room(w, x0 + k * (x1 - x0) / 3, x0 + (k + 1) * (x1 - x0) / 3, y, h, .06, lit, (37, 51, 71))
        return w
    foot = spans[0][0]
    if start:
        w.pane(0, n, -3., foot, 0., IVORY[1])
    else:                                        # the ground falls away here: a darker stone foot
        w.pane(0, n, -3., FLOOR + .02, .0, IVORY_LOW, light=(.86, .86, .98, .98))
        w.pane(0, n, FLOOR + .02, foot, 0., IVORY[1])
        w.block(-.02, n + .02, FLOOR - .16, FLOOR + .12, -.05, .12, IVORY[2], bottom=True)
    for i, (y, h) in enumerate(spans):
        nxt = spans[i + 1][0] if i < len(spans) - 1 else TOP - .95
        c = IVORY[i % 3]
        w.pane(0, x0, y, nxt, 0., c)
        w.pane(x1, n, y, nxt, 0., c)
        w.pane(x0, x1, h, nxt, 0., c)
        third = (x1 - x0) / 3
        seeds = [round(rng.uniform(.03, .2), 4) if rng.random() < .15 else 0. for _ in range(3)]
        for k, lit in enumerate(seeds):
            if lit:
                lamp_room(w, x0 + k * third, x0 + (k + 1) * third, y, h, deep, lit, (37, 51, 71))
            else:
                w.pane(x0 + k * third, x0 + (k + 1) * third, y, h, deep, SLOT, METAL, light=(1.1, 1.1, .75, .75))
        for k in (1, 2):
            w.pane(x0 + k * third - .06, x0 + k * third + .06, y, h, deep + .06, MULLION, METAL)
        w.flat(x0, x1, y, deep, 0., c, 1.05)
        w.flat(x0, x1, h, deep, 0., c, .58, up=False)
        w.side(x0, y, h, deep, 0., c, True, .82)
        w.side(x1, y, h, deep, 0., c, False, .82)
    return w


# ------------------------------------------------------------- street level
BAYS_S = (4.2, None, None, None, 4.4, 3.65)      # foot of the glass in each bay, None: the open lobby


def lobby_bays(m, w, x0, x1, bays, seed, low, feet=None):
    """Street storey under the glass: square piers, a deep soffit with lamps and
    warm rooms behind bronze frames."""
    rng = random.Random(seed)
    top, back = level(1) - .25, -1.75
    feet = feet or (FLOOR - 1.2,) * bays
    if low:
        w.pane(x0, x1, top, level(1) + .7, 0., IVORY[1])
        for k, foot in enumerate(feet):
            a, b = x0 + (x1 - x0) * k / bays, x0 + (x1 - x0) * (k + 1) / bays
            if foot is None:
                w.poly(((a, FLOOR - 1., -.9), (b, FLOOR - 1., -.9), (b, top, -.9), (a, top, -.9)), "f6dcae", WINDOW, CREAM_ROOM, .8, [(.3, .62)] * 4)
                w.pane(a, b, FLOOR - 1., HALL + .4, -.86, IVORY_LOW, light=.8)
                w.pane(a, b, HALL + .4, HALL + 1.9, -.85, "3f7178")          # the painted hills
            else:
                w.pane(a, b, foot, top, -.9, "6b5a4c", SHOP, .3)
        for k in range(1, bays):
            x = x0 + (x1 - x0) * k / bays
            w.pane(x - .42, x + .42, -1., top, -.2, IVORY[0])
        return
    w.pane(x0, x1, top, level(1) + .70, .0, IVORY[1])
    w.flat(x0, x1, level(1) + .70, INSET, 0., IVORY[2], 1.05)
    w.flat(x0, x1, top, back, 0., IVORY[1], .66, up=False)
    w.side(x0, -2., top, back, INSET, IVORY[0], True, .80)
    w.side(x1, -2., top, back, INSET, IVORY[0], False, .80)
    for k, foot in enumerate(feet):
        a, b = x0 + (x1 - x0) * k / bays, x0 + (x1 - x0) * (k + 1) / bays
        if k:
            w.pier(a - .42, a + .42, -2., top, back, -.04, IVORY[k % 3], flank=.86)
        third = (b - a) / 3
        for c in (a + third * .5 + .2, b - third * .5 - .2):         # lamps in the soffit
            w.poly(((c - .17, top - .02, -1.05), (c + .17, top - .02, -1.05), (c + .17, top - .02, -.71), (c - .17, top - .02, -.71)), CREAM, LAMP)
        if foot is None:
            continue
        glass = ("6b5a4c", kit.GLAZE)[(k + seed) % 2]
        for j in range(3):
            w.pane(a + j * third, a + (j + 1) * third, foot, top, back, glass, SHOP, round(rng.uniform(.08, .66), 3))
            if j:
                w.pier(a + j * third - .06, a + j * third + .06, foot, top, back, back + .13, kit.BRONZE)
        w.pane(a, b, foot, foot + .42, back + .10, IVORY_LOW)


HILLS = (  # the picture on the lobby wall: a warm evening behind blue hills
    ("6f9a98", ((0, .50), (.10, .60), (.20, .73), (.29, .62), (.40, .55), (.52, .69), (.62, .80), (.72, .66), (.84, .58), (1, .66))),
    ("3f7178", ((0, .36), (.09, .48), (.20, .40), (.33, .52), (.46, .42), (.58, .46), (.70, .55), (.82, .43), (1, .50))),
    ("57465c", ((0, .20), (.12, .26), (.26, .34), (.38, .24), (.52, .20), (.66, .33), (.80, .27), (1, .18))),
)


def hall(m, w):
    """The lobby behind the porch, open to view: hills painted on the long wall,
    a teal desk, a sitting corner on a plum rug, two brass lift doors."""
    x0, x1 = 9.43 + .3, 34.59 - .3
    deep, front, top = -6.7, -1.75, level(1) - .27
    w.flat(x0 - .4, x1 + .4, HALL, deep, front + .05, "e3c7a2", .94)
    w.pane(x0 - .4, x1 + .4, FLOOR - .3, HALL + .10, front + .06, IVORY_LOW)
    w.flat(x0 - .4, x1 + .4, top, deep, front, IVORY[1], .86, up=False)
    for z in (-5.7, -3.3):                                         # two long lamps in the ceiling
        w.poly(((x0 + .8, top - .03, z), (x1 - .8, top - .03, z), (x1 - .8, top - .03, z + .16), (x0 + .8, top - .03, z + .16)), CREAM, LAMP)
    for x, side in ((x0 - .3, -1), (x1 + .3, 1)):                  # warm wood on the end walls
        pts = ((x, HALL, front), (x, HALL, deep), (x, top, deep), (x, top, front))
        glow(w, pts if side < 0 else (pts[1], pts[0], pts[3], pts[2]), "d08a4c", WOOD_ROOM)
    glow(w, ((x0 - .4, HALL, deep), (x1 + .4, HALL, deep), (x1 + .4, top, deep), (x0 - .4, top, deep)), "f6dcae", CREAM_ROOM)
    # the picture
    l, r, y, h = 10.6, 30.4, HALL + .55, top - .30
    w.pane(l - .12, r + .12, y - .12, h + .12, deep + .03, BRASS, METAL)
    glow(w, ((l, y, deep + .05), (r, y, deep + .05), (r, h, deep + .05), (l, h, deep + .05)), "f7c98d", WOOD_ROOM)
    cx, cy = l + (r - l) * .36, y + (h - y) * .70
    pts = [(cx + .52 * math.cos(math.tau * k / 10), cy + .52 * math.sin(math.tau * k / 10), deep + .07) for k in range(10)]
    for k in range(1, 9):
        w.poly((pts[0], pts[k], pts[k + 1]), CREAM, LAMP)
    for j, (colour, line) in enumerate(HILLS):
        z = deep + .09 + .02 * j
        for (u, p), (v, q) in zip(line, line[1:]):
            w.poly(((l + (r - l) * u, y, z), (l + (r - l) * v, y, z), (l + (r - l) * v, y + (h - y) * q, z), (l + (r - l) * u, y + (h - y) * p, z)),
                   colour, light=(.86, .86, 1.06, 1.06))
    # lifts
    for x in (31.0, 32.75):
        w.pier(x - .12, x + 1.42, HALL, HALL + 2.55, deep, deep + .10, IVORY[2])
        w.pane(x, x + 1.3, HALL, HALL + 2.42, deep + .12, BRASS, METAL, light=.92)
        w.pane(x + .63, x + .67, HALL, HALL + 2.42, deep + .14, WOOD_DARK)
    # desk with a lamp and a small plant
    w.block(18.3, 22.6, HALL, HALL + 1.02, -4.6, -3.8, TEAL, kind=FLUTE)
    w.block(18.15, 22.75, HALL + 1.02, HALL + 1.14, -4.75, -3.65, WOOD, bottom=True)
    w.pane(18.3, 22.6, HALL + .16, HALL + .24, -3.77, BRASS, METAL)
    w.billet((19.2, HALL + 1.14, -4.2), (19.2, HALL + 1.55, -4.2), .035, BRASS, 3)
    w.billet((19.2, HALL + 1.46, -4.2), (19.2, HALL + 1.76, -4.2), (.24, .10), CREAM, 6, LAMP)
    pot(m, w, 22.0, -4.25, HALL + 1.14, .13, .22, .24)
    # sitting corner
    w.flat(11.2, 16.6, HALL + .015, -4.9, -2.5, PLUM, 1.1)
    w.flat(11.5, 16.3, HALL + .02, -4.65, -2.75, "7b6480", 1.1)
    for x, z, colour, wide in ((12.3, -4.2, TERRACOTTA, .62), (14.4, -4.3, TEAL, .95), (16.0, -3.5, TERRACOTTA, .5)):
        w.block(x - wide, x + wide, HALL + .14, HALL + .50, z - .45, z + .45, colour)
        w.block(x - wide, x + wide, HALL + .50, HALL + 1.0, z - .52, z - .26, colour)
    table(w, 13.4, -3.2, HALL, .46, .42)
    pot(m, w, 10.5, -5.4, HALL, .36, .55, .72)
    pot(m, w, 17.3, -5.6, HALL, .34, .55, .66)
    pot(m, w, 30.2, -3.2, HALL, .36, .55, .72)
    # frames of the glass front, left open so the room can be seen
    for k in (1, 2, 3):
        a = 1.05 + 8.385 * k
        for j in (1, 2):
            x = a + 8.385 * j / 3
            if not 23.2 < x < 28.9:
                w.pier(x - .06, x + .06, HALL + .1, top, front, front + .13, kit.BRONZE)
    for a, b in ((9.85, 17.4), (18.24, 23.4), (28.7, 34.17)):
        w.pane(a, b, 7.0, 7.10, front + .11, kit.BRONZE)


def pot(m, w, x, z, y, r, h, size):
    """A round leafy plant in a clay tub."""
    w.block(x - r, x + r, y, y + h, z - r, z + r, "c98d66")
    px, _, pz = w.point(x, 0., z)
    bush(m, px, y + h + size * .34, pz, size, size * 1.1, LEAF[2], x, 8)


def vestibule(m, low):
    """The glazed porch on the plaza. The City's covered walk runs into its roof."""
    front = Wall(m, (2.19, 21.07), (7.17, 19.93), tone)
    west = Wall(m, (.82, 15.22), (2.19, 21.07), tone)
    east = Wall(m, (7.17, 19.93), (5.79, 14.04), tone)
    y0, y1, roof, sill = FLOOR - .8, 8.82, 9.66, FLOOR + 2.62
    for w in (front, west, east):
        n = w.width
        w.pane(-.18, n + .18, y1, roof, .18, IVORY[2])
        w.flat(-.18, n + .18, y1, -.35, .18, IVORY[1], .62, up=False)
        if low:
            w.pane(0, n, y0, sill, 0., "8a6d58", SHOP, .5)
            w.pane(0, n, sill, y1, 0., MULLION, METAL)
            continue
        for a, b, l, r in ((0, .62, False, True), (n - .62, n, True, False)):
            w.pier(a, b, y0, y1, -.35, 0., IVORY[0], 1., l, r, .86)
        k = 4 if w is front else 3
        step = (n - 1.24) / k
        for i in range(k):
            a = .62 + i * step
            w.pane(a, a + step, sill, y1, -.30, MULLION, OFFICE, round(.2 + .09 * i, 3))
            if i:
                w.pier(a - .06, a + .06, y0, y1, -.30, -.14, kit.BRONZE)
        w.pane(.62, n - .62, sill - .10, sill + .10, -.12, kit.BRONZE)
        w.flat(.62, n - .62, sill - .10, -.30, -.12, kit.BRONZE, .6, up=False)
        if w is not front:
            w.pane(.62, n - .62, y0, FLOOR + .62, -.13, kit.BRONZE)
    ring = ((2.19 - .1, 21.07 + .2), (7.17 + .2, 19.93 + .1), (5.79 + .2, 14.0), (.82 - .2, 15.2))
    ground(m, ring, roof, ROOF_LIGHT)
    if low:
        return
    inner = ((2.35, 20.7), (6.95, 19.65), (5.6, 13.6), (.95, 14.7))
    ground(m, inner, FLOOR + .24, "d9b78f")
    n, mid = front.width, front.width / 2
    front.flat(.4, n - .4, y1 - .30, -5.8, -.3, IVORY[1], .8, up=False)
    front.poly(((mid - .9, y1 - .32, -3.6), (mid + .9, y1 - .32, -3.6), (mid + .9, y1 - .32, -2.4), (mid - .9, y1 - .32, -2.4)), CREAM, LAMP)
    front.flat(mid - 1.3, mid + 1.3, FLOOR + .26, -2.6, -.5, PLUM, 1.05)          # door mat
    front.pane(.62, n - .62, y0, FLOOR + .24, -.32, IVORY_LOW)
    step = (n - 1.24) / 4
    for i in range(4):                                    # door leaves: bronze rails and brass pulls
        a = .62 + i * step
        front.pane(a + .06, a + step - .06, FLOOR + .24, FLOOR + .50, -.20, kit.BRONZE)
        front.pane(a + .06, a + step - .06, FLOOR + .50, FLOOR + .54, -.19, BRASS, METAL)
    for x in (mid - .16, mid + .16):
        front.billet((x, FLOOR + 1.0, -.08), (x, FLOOR + 1.9, -.08), .035, BRASS, 4)
    front.pane(mid - 2.3, mid + 2.3, 9.0, 9.48, .20, PLATE)
    front.text("ONE LIBERTY SQUARE", mid, 9.13, .22, 4.1, .25, CREAM, LAMP)
    front.text("55", .31, 6.9, .03, .36, .30, "8a5a34", METAL)


def west_foot(m, w):
    """Insignia Place: a side door under a small roof, lamps, clipped green."""
    g = 4.7
    w.block(-.02, 14.02, g - 1., g + .62, -.05, .10, IVORY_LOW)
    l, r = 5.3, 7.1
    w.pier(l - .22, r + .22, g - .3, g + 2.75, 0., .16, IVORY[2])
    w.pane(l, r, g - .3, g + 2.5, .18, "2f6165", METAL)
    w.pane(l + .87, l + .93, g - .3, g + 2.5, .20, PLATE)
    for a in (l + .16, l + 1.06):
        w.pane(a, a + .58, g + 1.15, g + 2.2, .20, "6b5a4c", SHOP, .2 if a < 6 else .5)
        w.pane(a, a + .58, g + .22, g + .92, .20, "3f787b", METAL)
    for x in (l + .78, l + 1.02):
        w.pane(x - .03, x + .03, g + .9, g + 1.3, .23, BRASS, METAL)
    w.block(l - .75, r + .75, g + 3.02, g + 3.26, 0., 1.25, IVORY[2], bottom=True)
    w.poly(((l + .3, g + 3.0, .35), (r - .3, g + 3.0, .35), (r - .3, g + 3.0, .65), (l + .3, g + 3.0, .65)), CREAM, LAMP)
    for x in (l - .62, r + .62):
        sconce(w, x, g + 1.75, .0)
    w.flat(l - .3, r + .3, g + .06, .1, 1.3, "cfae8c")
    w.pane(l - .3, r + .3, g - .2, g + .06, 1.3, "cfae8c", light=.9)


def green_banks(east, north):
    for w, a, b, y0, y1, seed in ((east, .8, 4.4, 2.6, .8, 2), (east, 6.2, 12.8, .0, -.75, 4), (north, 1.6, 8.6, 2.0, 2.7, 9)):
        fig(w, a, b, y0, y1, seed, .0)


def elford_foot(m, low):
    """Elford Street runs a storey lower on the north east side: a stone base with
    a way in for cars, louvres and a hedge that climbs with the pavement."""
    w = Wall(m, *NE, tone)
    n = w.width
    w.pane(0, n, -3., FLOOR + .02, 0., IVORY_LOW, light=(.86, .86, .98, .98))
    if low:
        w.pane(4.0, 10.2, -1.6, 2.7, .03, MULLION, OFFICE, .8)
        return
    w.block(-.02, n + .02, FLOOR - .16, FLOOR + .12, -.05, .12, IVORY[2], bottom=True)
    w.pane(4.0, 10.2, -1.6, 2.75, .02, kit.BRONZE)
    glow(w, ((4.25, -1.6, .03), (9.95, -1.6, .03), (9.95, 2.5, .03), (4.25, 2.5, .03)), "c99a66", DIM_ROOM)
    for a, b in ((3.7, 4.25), (9.95, 10.5)):
        w.pier(a, b, -2., 3.1, 0., .35, IVORY[0])
    w.block(3.7, 10.5, 2.5, 3.1, .0, .45, IVORY[2], bottom=True)
    for i in range(7):                                    # striped bar over the drive
        w.pane(4.3 + i * .8, 4.3 + (i + 1) * .8, 2.05, 2.25, .10, (TERRACOTTA, "f6e2c2")[i % 2])
    for x in (3.0, 11.2):
        sconce(w, x, 1.7)
    for x, y in ((13.4, 1.55), (18.2, 1.85), (23.0, 2.2)):
        w.pane(x, x + 3.4, y, y + 1.35, .03, "6d5b66", kit.FRET, .95)
        w.block(x - .15, x + 3.55, y - .2, y, .0, .2, IVORY[0])
    rng = random.Random(83)
    for i in range(10):
        x = 12.6 + i * 1.72
        y = -.02 + .125 * max(0., x - 12.) + .15 * max(0., min(1., (x - 17.) / 6.)) - max(0., x - 25.) * .10
        px, _, pz = w.point(x, 0., .78)
        bush(m, px, y + .26, pz, .92, rng.uniform(.70, .84), LEAF[i % 3], rng.random() * 3, 9)


# ----------------------------------------------------------------- the roof
def offset(d):
    """The City's outline moved outwards by d, corners kept sharp."""
    ring = list(Polygon(RING).buffer(d, join_style="mitre", mitre_limit=8.).simplify(.004).exterior.coords)[:-1]
    return ring if Polygon(ring).exterior.is_ccw else ring[::-1]


def ledge(m, out, inn, y, colour, light, up=True):
    """The level strip between two outlines."""
    for t in constrained_delaunay_triangles(Polygon(out).difference(Polygon(inn))).geoms:
        pts = [(x, y, z) for x, z in t.exterior.coords[:3]]
        if (normal(*pts)[1] > 0) != up:
            pts.reverse()
        m.add(pts, [(0., 1. if up else -1., 0.)] * 3, [shade(colour, light)] * 3, faces=[(0, 1, 2)])


def band_wall(m, ring, y, h, colour, light=1., inside=False):
    for a, b in zip(ring, ring[1:] + ring[:1]):
        w = Wall(m, *((a, b) if inside else (b, a)))
        w.pane(0, w.width, y, h, 0., colour, light=light)


def parapet(m, low):
    """Shadow joint, coping and inner wall as rings, so every corner is closed."""
    edge, inner = offset(0. if low else .10), offset(-.62)
    top = TOP + .12
    if not low:
        joint, face = offset(-.10), offset(0.)
        ledge(m, face, joint, TOP - .95, IVORY[1], 1.02)
        band_wall(m, joint, TOP - .95, TOP - .78, IVORY_LOW, .72)
        ledge(m, edge, joint, TOP - .78, IVORY[1], .62, up=False)
        band_wall(m, edge, TOP - .78, top, IVORY[2])
    ledge(m, edge, inner, top, IVORY[2], 1.05)
    band_wall(m, inner, DECK - .05, top, IVORY[1], .84, inside=True)


def roof(m, low):
    ground(m, RING, DECK, ROOF)
    parapet(m, low)
    for ends in RETURNS:                                    # the narrow turns between the six walls
        w = Wall(m, *ends, None)
        w.pane(0, w.width, -3., TOP + .12 if low else TOP - .95, 0., IVORY[1], light=.97)

    # The City's own plant: cooling tower, stepped penthouse, lower units.
    def boxed(ring, h, colour, y=DECK, lid=None):
        for a, b in zip(ring, ring[1:] + ring[:1]):
            w = Wall(m, a, b)
            w.pane(0, w.width, y, h, 0., colour)
        ground(m, ring, h, lid or colour, 1.06)

    pent = [(-5.44, -3.68), (-3.42, 4.53), (5.28, 2.35), (3.26, -5.86)]
    step = [(-10.41, 3.14), (-9.80, 5.95), (11.71, .96), (11.05, -1.93)]
    tower = [(-7.32, -13.10), (-5.53, -5.24), (2.79, -7.11), (1.04, -14.93)]
    boxed(step, 75.05, IVORY_LOW, lid=ROOF_LIGHT)
    boxed(pent, 75.80, IVORY[1], lid=ROOF_LIGHT)
    boxed([(-1.57, -2.44), (-1.12, -.38), (1.05, -.83), (.60, -2.92)], 76.75, UNIT_TINTS[1], 75.8)
    boxed(tower, 74.5, UNIT_TINTS[2], lid=UNIT_TINTS[2])
    boxed([(14.43, -3.15), (14.99, -.95), (22.17, -2.76), (21.61, -4.93)], 71.95, UNIT_TINTS[2])
    boxed([(-21.58, 5.51), (-21.02, 7.67), (-13.76, 5.89), (-14.29, 3.69)], 72.10, UNIT_TINTS[0])
    sides = list(zip(tower, tower[1:] + tower[:1]))
    if low:
        for a, b in sides:
            o = Wall(m, a, b)
            o.pane(.5, o.width - .5, DECK + .7, 73.8, .03, TEAL_GLASS, kit.FRET, .95)
        return
    c = Wall(m, *sides[1])
    n = c.width
    for a, b in ((.5, n / 2 - .2), (n / 2 + .2, n - .5)):         # sea green slats on the cooling tower
        c.pane(a, b, DECK + .7, 73.8, .03, TEAL_GLASS, kit.FRET, .95)
    for a, b in sides[:1] + sides[2:]:
        o = Wall(m, a, b)
        o.pane(.5, o.width - .5, DECK + .7, 73.8, .03, TEAL_GLASS, kit.FRET, .95)
    for fx, fz in ((n * .27, -2.2), (n * .73, -2.2), (n * .27, -5.8), (n * .73, -5.8)):
        fan(c, fx, 74.5, fz, 1.45)
    p = Wall(m, step[1], step[2])
    p.pane(3.2, 4.4, DECK, DECK + 2.3, .03, "7d5b52")
    for x in (7.0, 11.0, 15.0):
        p.pane(x, x + 2.6, DECK + 1.2, DECK + 3.2, .03, "8a7480", kit.FRET, .95)
    # eight small cabinets west of the cooling tower, and a path of pads to the door
    q = Wall(m, (-12.6, -9.6), (-8.9, -10.5))
    for i in range(4):
        for j in range(2):
            q.block(j * 2.0, j * 2.0 + 1.3, DECK, DECK + .95, -i * 1.9, -i * 1.9 + 1.2, UNIT_TINTS[(i + j) % 3])
    for i in range(9):
        p.flat(3.8 - i * 1.55, 4.9 - i * 1.55, DECK + .02, 1.5, 2.6, "b8957c", 1. + .04 * (i % 2))
    # a small secret for glider pilots: two chairs, a table and some green, facing the evening sun
    s = Wall(m, *S)
    s.flat(3.2, 8.4, DECK + .015, -6.2, -2.6, "c49a72", 1.)
    lounge(s, 4.7, -4.1, .5, DECK)
    lounge(s, 6.9, -4.1, .35, DECK)
    table(s, 5.8, -4.4, DECK, .34, .42)
    pot(m, s, 3.6, -5.6, DECK, .36, .5, .66)
    pot(m, s, 8.0, -5.6, DECK, .36, .5, .60)


# ---------------------------------------------------------------- the plaza
WATER = (14.8, 24.3, 4.75)


def fountain(m, x, z, y, low=False):
    """The round fountain on the lawn side of the walk: pale rim, sea green water."""
    n = 10 if low else 24
    ring = [(math.cos(math.tau * i / n), math.sin(math.tau * i / n)) for i in range(n)]
    # rounded rim: each ring of corners is shared, so the light runs round it
    rim = [(4.40, -.80, 1., .0, .82), (4.40, .24, .90, .43, .98), (4.24, .42, .0, 1., 1.04), (3.84, .42, .0, 1., 1.04), (3.72, .20, -.8, .6, .92)]
    if low:
        rim = [rim[0], rim[2], rim[4]]
    verts, norms, cols, faces = [], [], [], []
    for r, h, out, up, v in rim:
        for c, s in ring:
            verts.append((x + r * c, y + h, z + r * s))
            norms.append((c * out, up, s * out))
            cols.append(shade(IVORY[2] if out > -.5 else "e8c79c", v))
    for k in range(len(rim) - 1):
        for i in range(n):
            a, b = k * n + i, k * n + (i + 1) % n
            faces += [(b, a, a + n), (b, a + n, b + n)]
    m.add(verts, norms, cols, faces=faces)
    r, h = 3.74, y + .24
    pts = [(x, h, z)] + [(x + r * c, h, z + r * s) for c, s in ring]
    uv = [(.5, .5)] + [(.5 + c / 2, .5 + s / 2) for c, s in ring]
    m.add(pts, [(0., 1., 0.)] * (n + 1), [shade("8fdccf", 1.)] + [shade("6cc2b8", 1.)] * n, 15, .3, uv,
          [(0, 1 + (i + 1) % n, 1 + i) for i in range(n)])
    if low:
        return
    w = Wall(m, (x - 1., z), (x + 1., z))
    for r, t, high in [(0., 0., 1.7)] + [(2.2, math.tau * k / 8, .7) for k in range(8)]:
        cx, cz = 1. + r * math.cos(t), r * math.sin(t)
        s = .07 if r else .11
        for u, v in ((1, 0), (0, 1)):
            w.poly(((cx - s * u, h, cz - s * v), (cx + s * u, h, cz + s * v),
                    (cx + .3 * s * u, h + high, cz + .3 * s * v), (cx - .3 * s * u, h + high, cz - .3 * s * v)), "d9f3ec", 16, .1 * r)
    for t, g in ((.35, 5.02), (1.15, 5.02), (2.5, 4.62)):           # three timber benches round it
        c, s = math.cos(t), math.sin(t)
        b = Wall(m, (x + 5.9 * c + 1.1 * s, z + 5.9 * s - 1.1 * c), (x + 5.9 * c - 1.1 * s, z + 5.9 * s + 1.1 * c))
        b.block(0, 2.2, g + .34, g + .50, -.24, .24, WOOD, bottom=True)
        for q in (.25, 1.75):
            b.block(q, q + .2, g - .3, g + .34, -.18, .18, CONCRETE)


def bike(m, w, x, z, y, turn, colour, basket=False):
    """A parked town bicycle: fat tyres, a low swept frame, high handlebars."""
    c, s = math.cos(turn), math.sin(turn)

    def at(u, v, d=0.):
        return x + u * c - d * s, y + v, z + u * s + d * c

    def tube(p, q, r=.026, tint=colour, sides=3):
        w.billet(at(*p), at(*q), r, tint, sides)
    for hub in (-.54, .54):
        n = 12
        rim = [(math.cos(math.tau * i / n), math.sin(math.tau * i / n)) for i in range(n + 1)]
        for (a, b), (e, f) in zip(rim, rim[1:]):
            w.poly((at(hub + .27 * a, .345 + .27 * b), at(hub + .34 * a, .345 + .34 * b), at(hub + .34 * e, .345 + .34 * f), at(hub + .27 * e, .345 + .27 * f)), "4a3b4c")
            w.poly((at(hub + .345 * a, .345 + .345 * b, .035), at(hub + .345 * a, .345 + .345 * b, -.035), at(hub + .345 * e, .345 + .345 * f, -.035), at(hub + .345 * e, .345 + .345 * f, .035)), "3b2f40")
        for t in (.3, 1.35, 2.4):
            a, b = .28 * math.cos(t), .28 * math.sin(t)
            w.poly((at(hub - a - .008, .345 - b), at(hub - a + .008, .345 - b), at(hub + a + .008, .345 + b), at(hub + a - .008, .345 + b)), "e8d3b4")
    crank, head, seat = (-.06, .32), (.34, .80), (-.24, .78)
    for p, q in ((crank, head), ((-.17, .56), (.31, .70)), (crank, seat), (crank, (-.54, .345)), ((-.22, .70), (-.54, .345)), (head, (.54, .345))):
        tube(p, q, .03 if q != (-.54, .345) else .02)
    tube(head, (.27, 1.02), .022, "e8d3b4")
    for side in (-1, 1):
        tube((.27, 1.02), (.16, 1.06, .27 * side), .02, "e8d3b4")
        tube((.16, 1.06, .27 * side), (.05, 1.05, .28 * side), .026, WOOD_DARK)
    tube(seat, (-.27, .92), .022, "e8d3b4")
    p = [at(-.42, .96, -.10), at(-.42, .96, .10), at(-.08, .95, .035), at(-.08, .95, -.035)]
    q = [(a, b - .07, e) for a, b, e in p]
    w.poly(p, WOOD_DARK, light=1.1)
    for i in range(4):
        w.poly((p[i], q[i], q[(i + 1) % 4], p[(i + 1) % 4]), WOOD_DARK, light=.85)
    if basket:
        a = [at(.38, 1.02, -.17), at(.72, 1.02, -.17), at(.72, 1.02, .17), at(.38, 1.02, .17)]
        b = [at(.42, .78, -.12), at(.66, .78, -.12), at(.66, .78, .12), at(.42, .78, .12)]
        for i in range(4):
            j = (i + 1) % 4
            w.poly((b[j], b[i], a[i], a[j]), "c98d4e", light=(.85, .85, 1.05, 1.05))
        w.poly([(e, f - .03, g) for e, f, g in reversed(a)], "8a5f3a")
        for k, (u, d, tint_) in enumerate(((.47, -.06, "e0785a"), (.60, .05, "f7e3b8"), (.52, .08, "e9b44c"), (.62, -.08, "f7e3b8"))):
            e, f, g = at(u, 1.02, d)
            px, _, pz = w.point(e, 0., g)
            flowers(m, [(px, f, pz)], (tint_,), .11)


def cat(m, w, x, z, y, turn=0.):
    """Someone always sleeps on the warm end of the bench."""
    c, s = math.cos(turn), math.sin(turn)

    def at(u, v, d):
        return x + u * c - d * s, y + v, z + u * s + d * c

    def ball(u, v, d, size, tall, colour, n=8):
        p = at(u, v, d)
        px, _, pz = w.point(p[0], 0., p[2])
        bush(m, px, p[1], pz, size, tall, colour, .7, n)
    fur, pale = "dd9550", "f6dcb0"
    ball(-.05, .06, 0., .235, .17, fur)
    ball(-.20, .05, .02, .16, .14, fur, 7)
    ball(.18, .07, .09, .115, .12, fur, 7)
    ball(.235, .035, .125, .05, .05, pale, 5)
    for d in (.03, .15):                                  # ears
        a, b, e, tip = at(.15, .15, d - .035), at(.15, .15, d + .035), at(.21, .15, d), at(.165, .255, d)
        for p, q in ((a, b), (b, e), (e, a)):
            w.poly((p, q, tip), "b9703a")
    ring = [at(-.06 + .33 * math.cos(t), .0, .27 * math.sin(t)) for t in (3.0, 2.5, 2.0, 1.5, 1.05, .7)]
    for i, (p, q) in enumerate(zip(ring, ring[1:])):      # tail curled round the front
        tint_ = pale if i == 4 else fur
        w.poly((p, q, (q[0], q[1] + .075, q[2]), (p[0], p[1] + .075, p[2])), tint_, light=.95)
        p2, q2 = [(v[0] + (x - v[0]) * .25, y + .085, v[2] + (z - v[2]) * .25) for v in (p, q)]
        w.poly(((p[0], p[1] + .075, p[2]), (q[0], q[1] + .075, q[2]), q2, p2), tint_, light=1.06)


def boxes(south, nw, west, bench=.5):
    """Where the plaza's furniture stands: wall, ends, offsets, pavement, timber seat."""
    return ((south, 3.2, 11.6, 1.0, 2.5, 4.35, (5.0, 9.6)), (south, 13.6, 21.0, 1.0, 2.5, 4.05, (15.4, 19.4)), (south, 35.4, 42.2, 1.0, 2.5, 4.92, None),
            (nw, 3.6, 7.8, .9, 2.1, 3.42, None), (nw, 8.8, 13.0, .9, 2.1, 3.80, None), (nw, 17.0, 27.0, .9, 2.1, 4.36, None),
            (west, .9, 3.9, .25, 1.35, 4.72, None), (west, 8.6, 13.0, .25, 1.35, 4.78, None))


def plaza(m, south, nw, west, low=False):
    rng = random.Random(55)
    for w, a, b, z0, z1, floor, bench in boxes(south, nw, west):
        if low:
            w.block(a, b, floor - .5, floor + .62, z0, z1, CONCRETE)
            w.block(a + .3, b - .3, floor + .62, floor + 1.35, z0 + .2, z1 - .2, LEAF[0])
        else:
            planter(m, w, a, b, z0, z1, rng, bench, floor, apart=.62, sides=9)
    fountain(m, *WATER, low)
    if low:
        return
    for x, g in ((12.6, 4.09), (22.3, FLOOR - .05), (34.3, 4.55)):
        bollard(south, x, 1.9, g)
    cat(m, south, 18.5, 2.76, 4.55, .5)
    # two bicycles at brass hoops beside the porch
    for x, z, g, turn in ((30.9, 3.3, 4.34, .10), (33.2, 3.6, 4.52, -.16)):
        for p, q in (((x - .36, g - .2, z), (x - .36, g + .72, z)), ((x - .36, g + .72, z), (x + .36, g + .72, z)), ((x + .36, g + .72, z), (x + .36, g - .2, z))):
            south.billet(p, q, .035, "8c6a54", 4)
        bike(m, south, x + .05, z + .16, g, turn, *((TEAL, True) if x < 32 else (TERRACOTTA, False)))


def build(low):
    m = Mesh()
    south = glass_wall(m, S, 24, 55, low)
    ne = glass_wall(m, NE, 14, 56, low)
    nw = glass_wall(m, NW, 14, 57, low)
    m.mark("glass walls")
    west = ladder(m, W, 1.15, 11.1, 58, low)
    east = ladder(m, E, 2.9, 12.95, 59, low, 0)
    north = ladder(m, N, 1.15, 10.1, 60, low, 0)
    m.mark("end walls")
    lobby_bays(m, south, 1.05, south.width - 1.05, 6, 61, low, BAYS_S)
    lobby_bays(m, nw, 1.05, nw.width - 1.05, 4, 62, low)
    lobby_bays(m, ne, 1.05, ne.width - 1.05, 4, 63, low)
    elford_foot(m, low)
    vestibule(m, low)
    if not low:
        west_foot(m, west)
        green_banks(east, north)
    m.mark("street level")
    if not low:
        hall(m, south)
        m.mark("lobby")
    roof(m, low)
    m.mark("roof")
    plaza(m, south, nw, west, low)
    m.mark("plaza")
    return m


def bodies():
    """Invisible bodies: the plaza's furniture stands outside the City's hull, and that
    hull closes the roof at 72.2 m, 1.4 m above the real deck. `tower` has the true roof
    and can take over when the City's hull is switched off as well."""
    west, south, nw = (Wall(Mesh(), *e) for e in (W, S, NW))
    out = [box_body("planter_%d" % i, w, a, b, floor - .5, floor + .62, z0, z1 + (.5 if bench else 0.))
           for i, (w, a, b, z0, z1, floor, bench) in enumerate(boxes(south, nw, west))]
    x, z, y = WATER
    out.append(body("fountain", [(x + 4.4 * math.cos(math.tau * i / 12), z + 4.4 * math.sin(math.tau * i / 12)) for i in range(12)], y - .8, y + .6))
    t = Mesh()
    roof(t, True)
    for ends in (S, E, NE, N, NW, W):
        Wall(t, *ends).pane(0, math.dist(*ends), -3., TOP + .12, 0., IVORY[0])
    out.append({"name": "tower-colonly", "pos": np.array(t.pos, np.float32), "idx": np.array(t.idx, np.uint32), "collision_only": True})
    out.append(body("porch", [(.82, 15.22), (2.19, 21.07), (7.17, 19.93), (5.79, 14.04)], 3., 9.66))
    return out


def main():
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "build/round-2026-12-21/models/one_insignia"
    out.mkdir(parents=True, exist_ok=True)
    for low, name in ((False, "one_insignia.glb"), (True, "one_insignia_lod1.glb")):
        m = build(low)
        size = glb.write(str(out / name), [m.arrays("one_insignia")] + ([] if low else bodies()), material_name="december_tower")
        print("%s: %d triangles, %d bytes (%s)" % (name, len(m.idx) // 3, size, m.table()))


if __name__ == "__main__":
    main()
