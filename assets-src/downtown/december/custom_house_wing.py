#!/usr/bin/env python3
"""The lower wing of the Custom House on South Main Street.

Two storeys of warm grey brick with arched balconies, and a sand coloured
top floor set back behind a roof terrace, its doors under small metal roofs.
Frame and heights are those of the City's block dt_m0488_p0145.

    python3 assets-src/downtown/december/custom_house_wing.py
"""
import math
import random

from custom_house import chair, sheet, shopfront, soldier_arch, table, tones, umbrella, window
from west_end_kit import (BLACK, BRICK, BRONZE, CANVAS, CREAM, FRAME, GLAZE, IRON, LAMP, LEAF, LEAF_DARK, METAL, PAINT, SHOP, STONE,
                          WINDOW, WOOD, Hole, Model, Rooms, Wall, mix, offset)

NAME = "custom_house_wing"
WORLD = (-487.843, 16.186, 145.314)
# The City's outline, metres from the block's position.
A, B, C, D = (-2.62, 14.60), (5.42, 11.84), (4.07, 7.92), (10.48, 5.71)
E, F = (3.96, -13.25), (-10.53, -8.38)
U0, U1 = (-4.87, 8.07), (9.58, 3.10)          # front of the top floor

FOOT = -1.6
TERRACE, COPING = 10.25, 10.6
ROOF, TOP = 14.15, 14.5

STONE_BRICK, STONE_DARK, STONE_LIGHT = "b8a58b", "a08d77", "c7b69b"
ODD = ("d6c6aa", "9a8773", "c4a98a", "8f7b6b", "ddd0b6")
STUCCO, JOINT = "dcb995", "c09a78"
PALE = "f0e2c6"
PLUM = "4a4150"


def grey(rng):
    return mix(STONE_BRICK, rng.choice((STONE_DARK, STONE_LIGHT)), rng.uniform(.05, .5))


def brick(w, a, b, y, h, holes, rng, light=1., odd=.4):
    sheet(w, a, b, y, h, holes, grey(rng), light, odd, WORLD, ODD, .1)


def arched_doors(w, hole, seed, back=-.75):
    """A shallow balcony room behind an arch, with glazed doors at the back."""
    if w.low:
        w.sheet(hole, .03, FRAME, light=.9)
        w.glass(hole.a + .16, hole.b - .16, hole.lo + .12, hole.spring, .05, seed, (.12, .88, .1, .9))
        return
    w.reveal(hole, 0., back, STONE_LIGHT, BRICK, sill_colour="b08a63")
    lights = 2 if hole.b - hole.a < 2.5 else 4
    w.sheet(hole, back, FRAME)
    inner = Hole(hole.a + .1, hole.b - .1, hole.lo, hole.spring - .05)
    w.french(inner, back + .01, seed, lights)
    w.sheet(Hole(hole.a + .16, hole.b - .16, hole.spring + .04, hole.hi - .08, hole.rise * .8, hole.steps), back + .015, GLAZE, WINDOW, seed,
            crop=(.3, .48, .06, .4))
    soldier_arch(w, hole, .26, .035, STONE_DARK)


def front_left(m, rooms, rng):
    """In line with the big house: shopfront, three arches on one long balcony, a framed panel, a pale coping."""
    w = Wall(m, A, B)
    shops = [Hole(.72, 2.2, .75, 3.75), Hole(2.75, 5.75, .42, 3.75), Hole(6.3, 7.78, .75, 3.75)]
    brick(w, 0, w.width, FOOT, 4.9, shops, rng, lambda x, y: .74 if y < 0 else 1., .7)
    for i, h in enumerate(shops):
        shopfront(w, h, rooms(1.), i != 1, STONE_DARK)
    if not m.low:
        middle = shops[1]
        for x in (3.72, 4.78):
            w.slab(x - .04, x + .04, middle.lo, middle.hi - .75, -.32, -.2, FRAME, faces="flr")
        w.slab(4.6, 4.65, 1.35, 1.95, -.2, -.13, "e2aa5e", METAL, "flr")
        w.level(3.5, 5.0, .43, -.3, .1, "8a6a55")
        w.awning(.5, 8.0, 4.72, .85, 1.2, ("8a4640", "984f45"), 15)
        for x in (.36, 8.14):
            w.sconce(x, 2.6, 0., 1.2)
    arches = [Hole(c - .85, c + .85, 5.27, 7.95, .3, 5) for c in (1.6, 4.25, 6.9)]
    brick(w, 0, w.width, 4.9, COPING - .2, arches, rng, 1., .5)
    for h in arches:
        arched_doors(w, h, rooms(.5))
    w.balcony(.45, 8.05, 5.25, .95, PLUM, .2, 1.0, .24, lip=False)
    if not m.low:
        for x in (.62, 2.92, 5.58, 7.88):
            w.shape(((x - .03, 5.05, .9), (x + .03, 5.05, .9), (x + .03, 4.45, .02), (x - .03, 4.45, .02)), PLUM, METAL, light=.8, facing=(0, -1, 1))
        for x in (.9, 7.6):
            px, pz = w.plan(x, .62)
            m.pot(px, 5.25, pz, .19, .32, "b5714c", LEAF if x < 2 else "8a9a52", (.32, .5))
    # Framed panel under the coping.
    w.slab(.75, 7.75, 8.62, 9.72, 0., .07, "cdb48c", faces="f" if m.low else "fblr")
    if not m.low:
        w.slab(.6, 7.9, 9.68, 9.86, 0., .24, "b89a72")
        w.slab(.66, 7.84, 8.52, 8.66, 0., .13, "b89a72")
        for x in (.72, 7.78):
            w.slab(x - .12, x + .12, 8.66, 9.68, 0., .16, "c3a67d", faces="flr")
            w.slab(x - .14, x + .14, 9.36, 9.68, 0., .22, "b89a72", faces="fblr")


def front_right(m, rooms, rng):
    """Four metres back: a side door below, one wide arch above, a pale stone without words."""
    side = Wall(m, B, C)
    side.rect(0, side.width, FOOT, COPING - .2, 0., grey(rng), BRICK, (.8, .98))
    w = Wall(m, C, D)
    shop, door = Hole(.8, 3.5, .5, 3.7), Hole(4.5, 5.75, -.05, 3.0)
    brick(w, 0, w.width, FOOT, 4.9, [shop, door], rng, lambda x, y: .74 if y < 0 else 1., .7)
    shopfront(w, shop, rooms(1.), True, STONE_DARK)
    if m.low:
        w.sheet(door, .03, "5f7f7c")
    else:
        w.reveal(door, 0., -.22, STONE_DARK, BRICK, sill_colour=PALE)
        w.sheet(door, -.22, "5f7f7c")
        w.glass(door.a + .22, door.b - .22, 1.5, 2.75, -.2, rooms(1.), (.27, .48, .3, .98), SHOP, "5e5248")
        w.slab(door.a + .2, door.b - .2, .2, 1.2, -.22, -.19, "6f918d")
        w.slab(door.a - .16, door.b + .16, door.hi, door.hi + .2, 0., .1, PALE)
        w.tin_awning(door.a - .3, door.b + .3, 3.85, .45, .85)
        w.sconce(4.1, 2.35)
        px, pz = w.plan(6.25, .35)
        m.pot(px, -.2, pz, .27, .5, "4f6f70", LEAF_DARK, (.36, .95))
    arch = Hole(1.55, 5.25, 5.27, 8.1, .75, 7)
    brick(w, 0, w.width, 4.9, COPING - .2, [arch], rng, 1., .5)
    arched_doors(w, arch, rooms(1.), -1.1)
    w.fence([(1.57, -.06), (5.23, -.06)], 5.27, 1.0, .22, posts=False)
    if m.low:
        w.rect(2.7, 4.1, 8.95, 9.45, .03, PALE)
        return
    w.slab(2.7, 4.1, 8.95, 9.45, 0., .06, PALE, STONE)
    w.sconce(6.2, 8.4)
    px, pz = w.plan(2.1, -.5)
    m.pot(px, 5.27, pz, .22, .4, "e7dcc6", LEAF, (.36, .8))


def back_walls(m, rooms, rng):
    """East and north sides are in no photo: plain brick, three windows on each floor, one service door."""
    e = Wall(m, D, E)
    low = [Hole(c - .7, c + .7, 5.6, 7.6) for c in (4.2, 9.6, 15.)]
    shops = [Hole(4.0 - 1.1, 4.0 + 1.1, .9, 3.5)]
    brick(e, 0, e.width, FOOT, 4.9, shops, rng, lambda x, y: .74 if y < 0 else 1., .5)
    brick(e, 0, e.width, 4.9, COPING - .2, low, rng, 1., .3)
    window(e, shops[0], rooms(.8), 2, PALE, brick=STONE_DARK)
    for h in low:
        window(e, h, rooms(), 2, PALE, brick=STONE_DARK)
    for x in (.4, 6.9, 12.3, e.width - .4):
        e.slab(x - .4, x + .4, FOOT, COPING - .2, 0., .1, grey(rng), BRICK, "f" if m.low else "flr")
    n = Wall(m, E, F)
    door = Hole(9.6, 11.2, .75, 3.2)
    high = [Hole(c - .7, c + .7, 5.6, 7.6) for c in (3., 7.6, 12.2)]
    brick(n, 0, n.width, FOOT, 4.9, [door], rng, lambda x, y: .74 if y < 0 else 1., 0.)
    brick(n, 0, n.width, 4.9, TERRACE, high, rng, 1., 0.)
    if m.low:
        n.sheet(door, .03, "5d6f69")
    else:
        n.reveal(door, 0., -.2, STONE_DARK, BRICK)
        n.sheet(door, -.2, "5d6f69")
        n.sconce(11.7, 2.6)
    for h in high:
        window(n, h, rooms(.3), 2, PALE, bars=False, back=-.14, brick=STONE_DARK)


def top_floor(m, rooms, rng):
    """Sand coloured plaster with joints; doors and a broad window to the terrace."""
    w = Wall(m, U0, U1)
    openings = [Hole(.55, 1.7, TERRACE + .02, 12.6), Hole(3.5, 5.7, TERRACE + .02, 12.6), Hole(8.7, 12.8, TERRACE + .3, 12.6)]
    w.pierced(0, w.width, TERRACE - .2, TOP - .15, [] if m.low else openings, 0., STUCCO, PAINT, lambda x, y: .86 if y > 14 or y < 10.2 else 1.)
    for i, h in enumerate(openings):
        seed = rooms((.0, 1., .5)[i])
        if m.low:
            w.sheet(h, .03, GLAZE, WINDOW, seed, crop=(.12, .88, .1, .9))
        else:
            w.reveal(h, 0., -.18, STUCCO)
            w.french(h, -.18, seed, (1, 2, 4)[i], rail=i == 2)
            for x in (h.a - .34, h.b + .34):
                w.sconce(x, 11.75, 0., 1.05)
        w.tin_awning(h.a - .28, h.b + .28, 13.25, .5, .95, PLUM)
    if not m.low:
        for x in (2.6, 7.2, 13.9):
            w.rect(x - .015, x + .015, TERRACE, TOP - .15, .006, JOINT)
        w.rect(0, w.width, 13.55, 13.58, .006, JOINT)
    for left, right in ((U1, E), (E, F), (F, U0)):
        s = Wall(m, left, right)
        s.rect(0, s.width, TERRACE - .2, TOP - .15, 0., mix(STUCCO, JOINT, .25), light=(.92, .98))
        if left == U1 and not m.low:
            for x in (4., 8., 12.):
                s.rect(x - .015, x + .015, TERRACE, TOP - .15, .006, JOINT)
    path = [U0, U1, E, F]
    if m.low:
        m.sweep(path, [(.02, TOP - .28), (.12, TOP - .24), (.12, TOP), (-.3, TOP), (-.3, ROOF)], PLUM, True, lights=[.7, 1.05, 1.3, .9])
    else:
        m.sweep(path, [(0., TOP - .45), (.09, TOP - .42), (.09, TOP - .2), (.16, TOP - .16)], "c9a57f", True, lights=[.66, 1., .8])
        m.sweep(path, [(.0, TOP - .16), (.2, TOP - .16), (.2, TOP), (-.32, TOP), (-.32, ROOF)], PLUM, True, lights=[.7, 1.1, 1.35, .9])
    m.deck(path, ROOF, "ddc7a0", .96)


def terrace(m):
    """Coping, tiles, and what the neighbours leave outside."""
    ring = [A, B, C, D, U1]
    m.deck([A, B, C, D, U1, U0], TERRACE, "c8a486", 1.)
    path = [U0, A, B, C, D, E, F]
    if m.low:
        m.sweep(path[1:5] + [U1], [(.1, COPING - .3), (.1, COPING), (-.32, COPING), (-.32, TERRACE)], PALE, lights=[1., 1.08, .8])
        return
    m.sweep([A, B, C, D, U1], [(0., COPING - .32), (.14, COPING - .3), (.14, COPING - .02), (.1, COPING), (-.36, COPING), (-.36, TERRACE)], PALE,
            lights=[.66, 1., 1.05, 1.1, .8])
    m.sweep([U1, E, F], [(0., COPING - .32), (.1, COPING - .3), (.1, COPING - .06), (0., COPING - .02)], PALE, lights=[.66, 1., 1.06])
    w = Wall(m, A, B)
    # A low sofa group with cushions, a table, a parasol and herbs in tubs.
    for a, b, z0, z1, back in ((1.0, 3.2, -4.2, -3.4, "k"), (1.0, 1.8, -3.4, -2.0, "l")):
        w.slab(a, b, TERRACE, TERRACE + .3, z0, z1, "7d5a47", faces="fklr")
        w.slab(a + .03, b - .03, TERRACE + .3, TERRACE + .48, z0 + .03, z1 - .03, "f4e8d0", faces="fklrt")
        if back == "k":
            w.slab(a, b, TERRACE + .48, TERRACE + .86, z0, z0 + .22, "ead9ba", faces="fklrt")
            for i, c in enumerate(("c9694f", "7e9c8c", "e2b565")):
                w.slab(a + .5 + i * .58, a + .86 + i * .58, TERRACE + .48, TERRACE + .8, z0 + .22, z0 + .36, c, faces="flrt")
        else:
            w.slab(a, a + .22, TERRACE + .48, TERRACE + .86, z0, z1, "ead9ba", faces="fklrt")
    px, pz = w.plan(2.75, -2.4)
    table(m, px, pz, TERRACE, WOOD, .45)
    px, pz = w.plan(5.9, -3.2)
    umbrella(m, px, pz, TERRACE, 1.4, 2.0, ("6d8f8a", "7c9d97"), .2)
    table(m, px, pz, TERRACE, radius=.5)
    for x, turn, c in ((5.1, 0, "f1e4c8"), (6.7, 180, "f1e4c8")):
        chair(w, x, -3.2, TERRACE, turn, c)
    for x, z, r, h, c in ((.75, -.75, .3, .7, LEAF_DARK), (1.5, -.72, .26, .45, "9aa458"), (4.4, -.72, .28, .55, "b7746e"), (7.7, -.8, .34, .95, LEAF),
                          (7.75, -6.2, .3, .8, LEAF_DARK)):
        px, pz = w.plan(x, z)
        m.pot(px, TERRACE, pz, r * .66, .4, "b5714c" if h < .8 else "e7dcc6", c, (r, h))
    r = Wall(m, C, D)
    for x, h in ((1.2, .5), (2.4, .62), (3.6, .5)):
        px, pz = r.plan(x, -.75)
        m.bush(px, TERRACE + .28, pz, .34, h, (LEAF, "84964f")[int(x) % 2])
    r.slab(.6, 4.2, TERRACE, TERRACE + .32, -1.05, -.48, "8a5f49", faces="fklrt")


def roof_things(m):
    w = Wall(m, U0, U1)
    for x, z, s in ((1.4, -4.2, 1.), (3.1, -4.3, 1.15), (10.6, -7.5, 1.)):
        w.slab(x, x + s, ROOF, ROOF + .12, z - s, z, "8a7663", faces="flrk")
        w.slab(x + .04, x + s - .04, ROOF + .12, ROOF + .85 * s, z - s + .04, z - .04, "b3a18c", faces="fklrt")
        if not m.low:
            px, pz = w.plan(x + s/2, z - s/2)
            m.lathe(px, pz, [(.36 * s, ROOF + .85 * s + .01, .55), (.31 * s, ROOF + .85 * s + .07, 1.), (0., ROOF + .85 * s + .05, .7)], "6f6157", 8, smooth=False)
            for k in range(4):
                w.rect(x + .12, x + s - .12, ROOF + .24 + k*.14, ROOF + .3 + k*.14, z - .03, "7f6f60")
    w.slab(6.6, 7.7, ROOF, ROOF + .34, -9.0, -7.6, PALE, faces="fklr")
    w.slab(6.55, 7.75, ROOF + .34, ROOF + .42, -9.05, -7.55, "8fa59a", faces="fklrt")


def wing(low=False):
    m = Model(low)
    rng, rooms = random.Random(488), Rooms(145, .4)
    front_left(m, rooms, rng)
    front_right(m, rooms, rng)
    back_walls(m, rooms, rng)
    top_floor(m, rooms, rng)
    terrace(m)
    roof_things(m)
    return m


if __name__ == "__main__":
    for low in (False, True):
        wing(low).write(NAME, "_lod1" if low else "")
