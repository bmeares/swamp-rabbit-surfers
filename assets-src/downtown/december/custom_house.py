#!/usr/bin/env python3
"""The Custom House, South Main Street at Wardlaw Street, West End.

Four storeys of mottled brick: two pavilions with arched corner loggias, a
raised porch with stone columns and a balustraded terrace between them.
Frame and heights are those of the City's block dt_m0510_p0151.

    python3 assets-src/downtown/december/custom_house.py
"""
import math
import random

from west_end_kit import (BLACK, BRICK, BRONZE, CANVAS, COPPER, CREAM, FRAME, FRET, GILT, GLAZE, IRON, LAMP, LEAF, LEAF_DARK,
                          METAL, PAINT, SHOP, SILL, STONE, WINDOW, WOOD, Hole, Model, Rooms, Wall, mix, offset)

NAME = "custom_house"
# Corners of the City's block, metres from its position (-510.102, 13.759, 150.588).
SW, SE = (-9.31, 19.33), (19.60, 9.24)
NW, NE = (-18.28, -7.02), (9.84, -19.32)
REAR = [(10.59, -17.11), (3.30, -14.62), (2.51, -16.92), (-12.03, -11.97), (-11.20, -9.50), (-18.22, -7.00)]
BAY_N = [(-19.22, -6.64), (-17.21, -.74), (-16.26, -1.07)]
BAY_S = [(-13.90, 5.84), (-14.86, 6.17), (-12.27, 13.78), (-11.31, 13.45)]

FOOT = 1.3           # the walls go below the lowest street corner (2.7)
HALL = 3.95          # ground floor and porch floor
BELT = (7.52, 8.0)
FLOOR2, FLOOR3, FLOOR4 = 8.06, 10.98, 14.17
DECK, TOP = 19.9, 20.15

WORLD = (-510.102, 13.759, 150.588)
ROSE, ROSE_DARK, ROSE_LIGHT = "b97c66", "a86a58", "c58c73"
SOLDIER = "985345"
ODD = ("dcb898", "d3a884", "8a5450", "94605a", "c98f6e", "e0c3a6")      # odd bricks from the mottled mix
PALE, PALE_SHADE = "f0e2c6", "dccaa8"
SAND = "e2cfa9"

FRONT = Wall(Model(), SW, SE)                      # rulers only: along Main Street and along Wardlaw Street
SIDE = Wall(Model(), NW, SW)
LEFT, RIGHT = 7.5, 22.7                            # inner edges of the two pavilions
SET = 3.6                                          # depth of the porch and of the terrace above it
P = lambda s, d=0.: FRONT.plan(s, -d)              # s metres from the corner, d metres in from Main Street
Q = lambda t, e=0.: SIDE.plan(SIDE.width - t, e)   # t metres from the corner up Wardlaw Street, e metres out


def tones(rng, base=ROSE):
    """Each stretch of wall came from its own load of bricks."""
    return mix(base, rng.choice((ROSE_DARK, ROSE_LIGHT, ROSE_LIGHT, "bd7660")), rng.uniform(.1, .55))


def pier(w, a, b, y, h, colour, out=.12):
    w.slab(a, b, y, h, 0., out, colour, BRICK, "f" if w.low else "flr")


def soldier_arch(w, hole, width=.24, out=.035, colour=SOLDIER):
    """Bricks on end around a segmental arch."""
    if w.low:
        return
    outer = Hole(hole.a - width * .55, hole.b + width * .55, hole.lo, hole.hi + width, hole.rise + .02, hole.steps).head()
    inner = hole.head()
    for i in range(hole.steps):
        w.shape([(*inner[i], out), (*outer[i], out), (*outer[i+1], out), (*inner[i+1], out)], colour, BRICK, light=1.06 if i % 2 else .97)


def table(m, x, z, y, colour="e9dcc0", radius=.42):
    m.lathe(x, z, [(.2, y, .7), (.045, y + .06, .8), (.045, y + .7, .9)], IRON, 5)
    m.lathe(x, z, [(radius, y + .69, .8), (radius, y + .745, 1.), (0., y + .75, 1.08)], colour, 10, smooth=False)


def chair(w, x, z, y, turn, colour="7e9c8c"):
    """A little bistro chair. `turn` in degrees, 0 looks along the wall to the right."""
    c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    def at(along, up, side):
        return x + along*c - side*s, y + up, z + along*s + side*c
    def panel(pts, facing, light=1.):
        n = (facing[0]*c - facing[2]*s, facing[1], facing[0]*s + facing[2]*c)
        w.shape([at(*p) for p in pts], colour, light=light, facing=n)
    r = .19
    panel(((-r, .45, -r), (r, .45, -r), (r, .45, r), (-r, .45, r)), (0, 1, 0), 1.1)
    for a, b, f in (((-r, -r), (r, -r), (0, 0, -1)), ((-r, r), (r, r), (0, 0, 1)), ((r, -r), (r, r), (1, 0, 0))):
        panel(((a[0], .4, a[1]), (b[0], .4, b[1]), (b[0], .45, b[1]), (a[0], .45, a[1])), f, .85)
    for px in (-r, r):
        for pz in (-r, r):
            top = .88 if px < 0 else .42
            panel(((px-.022, 0, pz), (px+.022, 0, pz), (px+.022, top, pz), (px-.022, top, pz)), (0, 0, 1), .85)
    panel(((-r, .6, -r), (-r, .6, r), (-r-.03, .88, r), (-r-.03, .88, -r)), (1, 0, 0), 1.05)


def umbrella(m, x, z, y, radius, height, colours=(CANVAS, "f7ecd2"), phase=0.):
    m.lathe(x, z, [(.035, y, .8), (.03, y + height + .5, 1.)], WOOD, 4)
    for i in range(8):
        a, b = math.tau * (i + phase) / 8, math.tau * (i + 1 + phase) / 8
        p = [(x + math.cos(k) * radius, y + height, z + math.sin(k) * radius) for k in (a, b)]
        mid = (a + b) / 2
        out = (math.cos(mid), .9, math.sin(mid))
        colour = colours[i % len(colours)]
        m.flat((p[0], p[1], (x, y + height + .52, z)), colour, light=(.96, .96, 1.1), facing=out)
        low = (x + math.cos(mid) * radius * .95, y + height - .2, z + math.sin(mid) * radius * .95)
        m.flat((p[0], p[1], low), colour, light=.9, facing=(out[0], 0, out[2]))


def bicycle(w, x, z, y, colour="6fae9b"):
    """Somebody rode here for coffee. It leans on the porch wall, basket full of flowers."""
    m, r = w.mesh, .33
    lean = lambda up: z + .12 - .16 * up
    at = lambda along, up: w.point(x + along, y + up, lean(up))
    for cx in (-.52, .52):
        steps = 14
        for i in range(steps):
            a, b = math.tau * i / steps, math.tau * (i + 1) / steps
            quad = [(cx + math.cos(k) * q, r + math.sin(k) * q) for k, q in ((a, r - .05), (a, r), (b, r), (b, r - .05))]
            m.flat([at(*p) for p in quad], "3a3033", light=1.05, facing=w.out)
        for i in range(5):
            a = math.tau * i / 5 + .3
            tip, side = (math.cos(a) * (r-.04), math.sin(a) * (r-.04)), (-math.sin(a) * .007, math.cos(a) * .007)
            m.flat([at(cx + side[0], r + side[1]), at(cx - side[0], r - side[1]), at(cx + tip[0], r + tip[1])], "d9d0bb", METAL, facing=w.out)
    frame = [((-.52, r), (-.16, .33)), ((-.16, .33), (-.3, .82)), ((-.52, r), (-.27, .72)), ((-.16, .33), (.36, .74)), ((-.27, .72), (.33, .84)),
             ((.31, .92), (.52, r))]
    for a, b in frame:
        m.tube(at(*a), at(*b), .024, colour, 4, METAL, 1.05)
    m.tube(at(-.3, .82), at(-.31, .9), .018, "d9d0bb", 4, METAL)
    w.slab(x - .44, x - .18, y + .9, y + .955, lean(.9) - .07, lean(.9) + .07, "8a5636", faces="ftlr")
    m.tube(at(.31, .92), at(.28, 1.02), .018, "d9d0bb", 4, METAL)
    m.tube(w.point(x + .22, y + 1.04, lean(1.02) - .26), w.point(x + .22, y + 1.04, lean(1.02) + .26), .018, "8a5636", 4)
    bx, bz = w.plan(x + .5, lean(.8))
    m.lathe(bx, bz, [(.1, y + .72, .7), (.155, y + .95, 1.05)], "c79a5f", 7, smooth=False)
    m.bush(bx, y + .9, bz, .17, .2, LEAF, 6)
    m.flowers(("f0a8a0", "f6d27a", "fbeedd"), random.Random(5), 9, .045)


def cornice(m, path, top, closed=True):
    """Heavy pale stone: fillet, broad fascia, cove and crown, then the cap of the parapet."""
    if m.low:
        profile = [(.0, top - 1.02), (.14, top - 1.0), (.14, top - .62), (.52, top - .42), (.58, top), (-.32, top), (-.32, top - .5)]
        m.sweep(path, profile, PALE, closed, lights=[.62, .93, .8, 1., 1.08, .7])
        return
    profile = [(.0, top - 1.06), (.15, top - 1.04), (.15, top - .66), (.24, top - .62), (.24, top - .55),
               (.36, top - .46), (.52, top - .4), (.52, top - .16), (.6, top - .08), (.6, top), (-.34, top), (-.34, top - .5)]
    m.sweep(path, profile, PALE, closed, lights=[.6, .97, .62, .92, .66, .74, 1.02, .96, 1.06, 1.1, .74])


def course(m, path, y, h, out=.16, colour=SOLDIER, kind=BRICK, closed=False):
    if m.low:
        m.sweep(path, [(out * .6, y), (out * .6, h)], colour, closed, kind)
    else:
        m.sweep(path, [(0., y), (out, y), (out, h), (0., h)], colour, closed, kind, lights=[.6, 1., 1.05])


def window(w, hole, seed, lights=1, sill=None, bars=True, back=-.2, brick=ROSE):
    """A dark sash in its reveal; far away a single pane on the wall."""
    if w.low:
        w.sheet(hole, .03, GLAZE, WINDOW, seed, crop=(.12, .88, .1, .9))
        return
    w.reveal(hole, 0., back, brick, BRICK, sill=not sill)
    w.sashes(hole, back, seed, lights, bars)
    if sill:
        w.slab(hole.a - .14, hole.b + .14, hole.lo - .15, hole.lo + .015, back, .13, sill)


def doorway(w, hole, seed, back=-.42, width=.25, sill=False):
    """French doors in a stone frame."""
    if w.low:
        outer = Hole(hole.a - width, hole.b + width, hole.lo, hole.hi + width)
        w.sheet(outer, .03, PALE)
        w.sheet(hole, .06, GLAZE, WINDOW, seed, crop=(.12, .88, .1, .9))
        return
    w.surround(hole, width, 0., .1, PALE, foot=sill)
    w.reveal(hole, .1, back, PALE_SHADE)
    w.french(hole, back, seed)


def sheet(w, a, b, y, h, holes, colour, light=1., odd=0., world=WORLD, others=ODD, ground=2.6):
    """Brick wall with openings. `odd` is the number of odd bricks for every square metre."""
    w.pierced(a, b, y, h, [] if w.low else holes, 0., colour, BRICK, light)
    if odd:
        low = max(y, ground)
        rng = random.Random(round(a * 91 + b * 53 + y * 17 + w.x * 7))
        w.odd_bricks(world, rng, a, b, low, h, holes, others, round((b - a) * (h - low) * odd))


def shopfront(w, hole, seed, kick=True, brick=ROSE_DARK, frame=FRAME):
    back = -.32
    if w.low:
        w.sheet(hole, .04, "5e5248", SHOP, seed, crop=(0, 1, 0, 1))
        return
    w.reveal(hole, 0., back, brick, BRICK, sill_colour=PALE)
    w.sheet(hole, back, frame)
    foot = hole.lo + (.42 if kick else .1)
    if kick:
        w.slab(hole.a, hole.b, hole.lo, foot, back, back + .09, "4f5a55", faces="ft")
        count = 3
        for i in range(count):
            step = (hole.b - hole.a) / count
            w.rect(hole.a + i*step + .14, hole.a + (i+1)*step - .14, hole.lo + .11, foot - .09, back + .1, "64726a", light=1.05)
    w.glass(hole.a + .07, hole.b - .07, foot, hole.hi - .08, back + .03, seed, (0, 1, 0, 1), SHOP, "5e5248")
    w.slab(hole.a, hole.b, hole.hi - .1, hole.hi, back, back + .12, frame, faces="fb")


def pavilion(m, left, right, rooms, rng, shops, awnings):
    """Two bays between brick strips: shop, broad windows, a pair of arched sashes, an arched loggia with a balcony."""
    w = Wall(m, left, right)
    edge, mid = .94, .9
    open_ = (w.width - 2 * edge - mid) / 2
    bays = [(edge, edge + open_), (w.width - edge - open_, w.width - edge)]
    ground = [Hole(a, b, shops, 6.74) for a, b in bays]
    sheet(w, 0, w.width, FOOT, BELT[0] + .1, ground, tones(rng), lambda x, y: .74 if y < 3 else 1., .7)
    second = [Hole(a, b, 8.36, 9.98) for a, b in bays]
    sheet(w, 0, w.width, BELT[1] - .1, 10.7, second, tones(rng), odd=.5)
    third = [Hole(c - .43, c + .43, 11.5, 13.4, .17) for a, b in bays for c in ((a+b)/2 - .62, (a+b)/2 + .62)]
    sheet(w, 0, w.width, 10.7, 13.95, third, tones(rng), odd=.4)
    fourth = [Hole(a - .02, b + .02, FLOOR4 + .02, 17.12, .66, 7) for a, b in bays]
    sheet(w, 0, w.width, 13.95, TOP, fourth, tones(rng), lambda x, y: .78 if y > 19 else 1., .3)
    for a, b in ((-.12, edge - .14), (edge + open_ + .14, w.width - edge - open_ - .14), (w.width - edge + .14, w.width + (.12 if right == SE else 0.))):
        brick = tones(rng, ROSE_LIGHT)
        pier(w, a, b, FOOT, BELT[0] + .1, brick)
        pier(w, a, b, BELT[1] - .1, TOP - .95, brick)
    for hole in ground:
        shopfront(w, hole, rooms(1.), kick=shops > 3.9)
    for hole in second:
        window(w, hole, rooms(), 3)
        if not m.low:
            w.slab(hole.a - .05, hole.b + .05, hole.hi, hole.hi + .24, 0., .04, SOLDIER, BRICK, "fb")
            w.slab(hole.a - .05, hole.b + .05, hole.lo - .11, hole.lo, 0., .09, SOLDIER, BRICK)
    for i, hole in enumerate(third):
        window(w, hole, rooms() if i % 2 == 0 else rooms(.3), 1)
        soldier_arch(w, hole)
        if not m.low:
            w.slab(hole.a - .06, hole.b + .06, hole.lo - .1, hole.lo, 0., .09, SOLDIER, BRICK)
    for hole in fourth:
        soldier_arch(w, hole, .3, .04)
        if m.low:
            w.sheet(hole, .03, "6a5350", light=.8)
            w.glass(hole.a + .35, hole.b - .35, hole.lo + .1, hole.spring, .05, rooms(.6), (.12, .88, .1, .9))
        w.balcony(hole.a - .28, hole.b + .28, FLOOR4, 1.2, PALE, start=.0)
    if awnings and not m.low:
        for hole in ground:
            w.awning(hole.a - .16, hole.b + .16, 7.36, .92, 1.25, ("a9503f", "f0dfbd"), 9)
    return w, bays, fourth


def loggia(m, outline, walls, height=(FLOOR4 + .02, 17.5)):
    """The room behind the arches: boarded walls, a warm ceiling and a plank floor."""
    lo, hi = height
    m.deck(outline, lo, "b08a63", .92)
    m.deck(outline, hi, "e7d5b2", .72, up=False)
    for left, right in walls:
        w = Wall(m, left, right)
        w.rect(0, w.width, lo, hi, 0., "d9c9a6", light=(.8, .95))
        for k in range(1, 5):
            y = lo + (hi - lo) * k / 5
            w.rect(0, w.width, y, y + .03, .012, "bba984")


def house(low=False):
    m = Model(low)
    rng, rooms = random.Random(1510), Rooms(151)

    # The two pavilions on Main Street.
    west, bays_w, arches_w = pavilion(m, P(0), P(LEFT), rooms, rng, 3.98, False)
    east, bays_e, arches_e = pavilion(m, P(RIGHT), P(FRONT.width), rooms, rng, 3.98, True)
    for a, b in ((P(LEFT), P(LEFT, SET)), (P(RIGHT, SET), P(RIGHT))):
        w = Wall(m, a, b)
        w.rect(0, w.width, BELT[1], TOP, 0., tones(rng), BRICK, light=.97)
        if not low:
            pier(w, w.width - .75 if a == P(RIGHT, SET) else 0., w.width if a == P(RIGHT, SET) else .75, BELT[1], TOP - .95, ROSE)

    # Middle front, set back behind the terrace.
    w = Wall(m, P(LEFT, SET), P(RIGHT, SET))
    step = w.width / 4
    centres = [step * (i + .5) for i in range(4)]
    doors2 = [Hole(c - .98, c + .98, FLOOR2 + .06, 10.28) for c in centres]
    sash3 = [Hole(c - .98, c + .98, 11.38, 13.22) for c in centres]
    doors4 = [Hole(c - .98, c + .98, FLOOR4 + .02, 16.74) for c in centres]
    sheet(w, 0, w.width, FLOOR2, 10.7, doors2, tones(rng), odd=.4)
    sheet(w, 0, w.width, 10.7, 13.95, sash3, tones(rng), odd=.4)
    sheet(w, 0, w.width, 13.95, TOP - .3, doors4, tones(rng), lambda x, y: .78 if y > 19 else 1., .3)
    for i in range(1, 4):
        pier(w, step*i - .36, step*i + .36, FLOOR2, TOP - 1.2, tones(rng, ROSE_LIGHT), .1)
    for i, c in enumerate(centres):
        doorway(w, doors2[i], rooms(.5))
        window(w, sash3[i], rooms(), 2, PALE)
        doorway(w, doors4[i], rooms(.5))
        w.balcony(c - 1.3, c + 1.3, FLOOR4, .95, PALE)
        if i:
            w.sconce(step * i, 15.6, .1)
            w.sconce(step * i, 9.3, .1)
        if i in (1, 2):
            half = 1.38 if i == 1 else 1.14
            w.slab(c - half, c + half, 18.2, 18.82, 0., .07, PALE, STONE if not low else PAINT, "f" if low else "ftblr")
            if not low:
                w.text(("CUSTOM", "HOUSE")[i-1], c, 18.34, .085, half * 1.62, .34, "8d6f58", weight=600)
    west_side(m, rooms, rng)
    rear(m, rooms, rng)

    # The corner loggia opens on both streets; the other one only on Main.
    if not low:
        arch = Q(3.0)
        a, b, c, d, e, f = P(.3, .3), P(LEFT - .3, .3), P(LEFT - .3, 2.7), P(2.7, 2.7), P(2.7, 4.7), P(.3, 4.7)
        loggia(m, [a, b, c, d, e, f], [(c, b), (d, c), (e, d), (f, e)])
        w = Wall(m, d, c)
        hole = Hole(.7, 3.1, FLOOR4 + .02, 16.7)
        w.sheet(hole, .02, FRAME); w.french(hole, .02, rooms(1.), 3)
        w.sconce(3.55, 15.9)
        w = Wall(m, e, d)
        hole = Hole(.3, 1.75, FLOOR4 + .02, 16.7)
        w.french(hole, .02, rooms(0.), 2)
        a, b, c, d = P(RIGHT + .3, .3), P(FRONT.width - .3, .3), P(FRONT.width - .3, 2.7), P(RIGHT + .3, 2.7)
        loggia(m, [a, b, c, d], [(c, b), (d, c), (a, d)])
        w = Wall(m, d, c)
        w.french(Hole(1.1, 3.3, FLOOR4 + .02, 16.7), .02, rooms(0.), 3)
        w.french(Hole(4.4, 6.2, FLOOR4 + .02, 16.7), .02, rooms(1.), 2)
        balcony_life(m, west, arches_w, east, arches_e)
    porch(m, rooms, rng)
    roofs(m)
    return m


def west_side(m, rooms, rng):
    """Wardlaw Street: the corner bay, a hanging brick bay, a recess with a long balcony, a second hanging bay."""
    w = Wall(m, NW, SW)
    X = lambda t: w.width - t
    def hole(t, width, *rest):
        return Hole(X(t) - width/2, X(t) + width/2, *rest)
    shops = [hole(3.05, 3.7, 4.3, 6.74), hole(10.6, 3.3, 4.4, 6.74)]
    sheet(w, 0, w.width, FOOT, BELT[0] + .1, shops, tones(rng), lambda x, y: .74 if y < 3 else 1., .7)
    for h in shops:
        shopfront(w, h, rooms(1.), kick=False)
    if not m.low:
        # Red valance inside the corner shop, as in the winter photo.
        h = shops[0]
        w.rect(h.a + .08, h.b - .08, 6.12, h.hi - .1, -.25, "a63c36", light=(.9, 1.05))
        for t in (15.6, 18.0, 20.4, 24.2):
            w.slab(X(t) - .5, X(t) + .5, 6.35, 6.8, 0., .06, PALE_SHADE)
            for k in range(3):
                w.rect(X(t) - .42, X(t) + .42, 6.42 + k*.12, 6.47 + k*.12, .068, "8f7b62")
    second = [hole(4.35, 1.6, 8.36, 10.0), hole(1.95, 1.6, 8.36, 10.0), hole(16.2, 1.75, 8.36, 10.0), hole(19.5, 1.75, 8.36, 10.0),
              hole(23.4, 1.6, 8.36, 10.0), hole(26.0, 1.6, 8.36, 10.0)]
    doors = [hole(8.55, 1.9, FLOOR2 - .02, 10.18), hole(11.75, 1.9, FLOOR2 - .02, 10.18)]
    sheet(w, 0, w.width, BELT[1] - .1, 10.7, second + doors, tones(rng), odd=.4)
    for h in second:
        window(w, h, rooms(), 2)
    for h in doors:
        doorway(w, h, rooms(.6))
    w.balcony(X(14.1), X(6.35), FLOOR2, 1.12, PALE, .34)
    if not m.low:
        w.sconce(X(10.15), 9.1)

    # Above: bays step in and out by a metre.
    corner = Wall(m, Q(6.21), SW)
    X = lambda t: corner.width - t
    arched = [Hole(X(t) - .45, X(t) + .45, 11.5, 13.4, .17) for t in (4.8, 3.35, 1.9)]
    broad = Hole(X(3.95), X(.95), FLOOR4 + .02, 17.12, .7, 8)
    sheet(corner, 0, corner.width, 10.7, 13.95, arched, tones(rng), odd=.4)
    sheet(corner, 0, corner.width, 13.95, TOP, [broad], tones(rng), lambda x, y: .78 if y > 19 else 1., .3)
    pier(corner, X(.72), corner.width, 10.7, TOP - .95, tones(rng, ROSE_LIGHT))
    pier(w, w.width - .72, w.width, FOOT, BELT[0] + .1, tones(rng, ROSE_LIGHT))
    pier(w, w.width - .72, w.width, BELT[1] - .1, 10.7, tones(rng, ROSE_LIGHT))
    for h in arched:
        window(corner, h, rooms(), 1)
        soldier_arch(corner, h)
        if not m.low:
            corner.slab(h.a - .06, h.b + .06, h.lo - .1, h.lo, 0., .09, SOLDIER, BRICK)
    soldier_arch(corner, broad, .3, .04)
    if m.low:
        corner.sheet(broad, .03, "6a5350", light=.8)
        corner.glass(broad.a + .3, broad.b - 1., broad.lo + .1, broad.spring, .05, rooms(1.), (.12, .88, .1, .9))
    corner.balcony(X(4.35), X(.55), FLOOR4, 1.2, PALE)

    bay = Wall(m, BAY_S[1], BAY_S[2])
    narrow = [2.45, 4.02, 5.59]
    for lo, hi, y, h in ((11.42, 13.25, 10.6, 13.95), (14.75, 16.6, 13.95, TOP)):
        holes = [Hole(c - .46, c + .46, lo, hi) for c in narrow]
        sheet(bay, 0, bay.width, y, h, holes, tones(rng), lambda x, y: .78 if y > 19 else 1., .35)
        for o in holes:
            window(bay, o, rooms(), 1)
            if not m.low:
                bay.slab(o.a - .06, o.b + .06, o.lo - .1, o.lo, 0., .09, SOLDIER, BRICK)
    for a, b in ((0., .7), (bay.width - .7, bay.width)):
        pier(bay, a, b, 10.6, TOP - .95, tones(rng, ROSE_LIGHT), .1)

    recess = Wall(m, BAY_N[2], BAY_S[0])
    double = [Hole(c - .95, c + .95, 11.42, 13.2) for c in (2.05, 5.25)]
    high = [Hole(c - 1., c + 1., FLOOR4 + .02, 16.7) for c in (2.2, 5.05)]
    sheet(recess, 0, recess.width, 10.7, 13.95, double, tones(rng), odd=.3)
    sheet(recess, 0, recess.width, 13.95, TOP, high, tones(rng), lambda x, y: .78 if y > 19 else 1.)
    for h in double:
        window(recess, h, rooms(), 2)
    for h in high:
        doorway(recess, h, rooms(.5))
    recess.balcony(.02, recess.width - .02, FLOOR4, 1.0, PALE, side_rails=False)
    recess.sconce(recess.width / 2, 15.7)

    last = Wall(m, BAY_N[0], BAY_N[1])
    a, b = Hole(1.3, 3.0, 11.42, 13.2), Hole(2.2, 3.05, 14.75, 16.7, .17)
    sheet(last, 0, last.width, 10.0, 13.95, [a], tones(rng), odd=.4)
    sheet(last, 0, last.width, 13.95, TOP, [b], tones(rng), lambda x, y: .78 if y > 19 else 1.)
    window(last, a, rooms(), 2)
    window(last, b, rooms(), 1)
    soldier_arch(last, b)

    # Sides and undersides of the hanging bays.
    for left, right, low_ in ((BAY_N[1], BAY_N[2], 10.0), (BAY_S[0], BAY_S[1], 10.6), (BAY_S[2], BAY_S[3], 10.6), (REAR[-1], BAY_N[0], 10.0)):
        s = Wall(m, left, right)
        s.rect(0, s.width, low_, TOP, 0., ROSE, BRICK, light=.95)
    m.deck([REAR[-1], BAY_N[0], BAY_N[1], BAY_N[2]], 10.0, PALE, .66, up=False)
    m.deck(BAY_S, 10.6, PALE, .66, up=False)
    if not m.low:
        for path, y in ((BAY_S, 10.6), ([REAR[-1]] + BAY_N, 10.0)):
            m.sweep(path, [(0., y - .02), (.1, y - .02), (.1, y + .22), (0., y + .22)], PALE, lights=[.7, 1., 1.05])


def rear(m, rooms, rng):
    """Alley side and party wall. No photo shows them: plain brick, quiet windows, a service door."""
    ground = Wall(m, NE, REAR[3])
    hole = Hole(9.2, 11.4, 4.4, 6.7)
    sheet(ground, 0, ground.width, FOOT, 7.35, [hole], tones(rng, ROSE_DARK), lambda x, y: .74 if y < 3 else 1.)
    if m.low:
        ground.sheet(hole, .03, "5d6f69")
    else:
        ground.reveal(hole, 0., -.2, ROSE_DARK, BRICK)
        ground.sheet(hole, -.2, "5d6f69")
        ground.rect(10.27, 10.33, 4.4, 6.7, -.18, "46544f")
        ground.slab(8.9, 11.7, 6.95, 7.08, 0., .9, "6a5a50", METAL)
        ground.sconce(12.1, 6.3)
    corner = (-19.08, -9.37)
    for a, b in ((REAR[3], corner), (corner, NW)):
        w = Wall(m, a, b)
        w.rect(0, w.width, FOOT, 7.35, 0., tones(rng, ROSE_DARK), BRICK, light=(.74, 1.))
    levels = [(8.4, 10.0), (11.42, 13.2), (14.75, 16.6)]
    for (left, right), centres in zip(zip(REAR, REAR[1:]), ((2.0, 5.7), (), (2.0, 5.8, 9.6, 13.4), (), (1.9, 5.5))):
        w = Wall(m, left, right)
        base = 6.9
        for i, (lo, hi) in enumerate(levels):
            y0, y1 = (base, 10.7, 13.95)[i], (10.7, 13.95, TOP)[i]
            holes = [Hole(c - .85, c + .85, lo, hi) for c in centres]
            sheet(w, 0, w.width, y0, y1, holes, tones(rng), .96)
            for h in holes:
                window(w, h, rooms(.3), 2, PALE, bars=False, back=-.14)
    east = Wall(m, SE, NE)
    exposed = east.width - 6.2        # north of the wing the party wall stands free
    east.rect(0, exposed, 12.6, TOP, 0., tones(rng), BRICK, light=(.92, .97))
    holes = [Hole(exposed + 3.1 - .8, exposed + 3.1 + .8, lo, hi) for lo, hi in levels]
    sheet(east, exposed, east.width, FOOT, TOP, holes, tones(rng))
    for h in holes:
        window(east, h, rooms(.3), 2, PALE, bars=False, back=-.14)
    end = Wall(m, NE, REAR[0])
    end.rect(0, end.width, 6.9, TOP, 0., tones(rng), BRICK)
    for x in (.5, 8.4, 16.4):
        pier(east, x - .45, x + .45, 12.6, TOP - .95, tones(rng, ROSE_LIGHT), .1)


def balcony_life(m, west, arches_w, east, arches_e):
    """Flower boxes at the corner flat, chairs and a lemon tree at the other: every balcony belongs to somebody."""
    rng = random.Random(33)
    for h in arches_w:
        w = west
        w.slab(h.a + .05, h.b - .05, FLOOR4 + .06, FLOOR4 + .42, .74, 1.02, "7b5443")
        count = 4
        for i in range(count):
            x = h.a + .3 + (h.b - h.a - .6) * i / (count - 1)
            px, pz = w.plan(x, .9)
            m.bush(px, FLOOR4 + .4, pz, .34, .52 + .12 * (i % 2), (LEAF, "84964f")[i % 2], 6, phase=i * .37)
            m.flowers(("f3c14f", "f7dc8b", "e88a5a"), rng, 5, .06)
        x, z = w.plan((h.a + h.b) / 2, -.55)
        m.tube((x, FLOOR4, z), (x, FLOOR4 + 1.3, z), .05, "6b4a3c", 4)
        m.bush(x, FLOOR4 + 1.05, z, .66, 1.25, "7c3f48", 7)
    for i, h in enumerate(arches_e):
        x = h.a + .32 if i == 0 else h.b - .32
        px, pz = east.plan(x, .75)
        m.pot(px, FLOOR4, pz, .24, .5, "efe5d2", LEAF_DARK if i else LEAF, (.42, .95 if i == 0 else .75))
        c = (h.a + h.b) / 2 + (.25 if i == 0 else -.2)
        px, pz = east.plan(c, .35)
        table(m, px, pz, FLOOR4 + .01, radius=.34)
        chair(east, c - .62, .35, FLOOR4 + .01, 0, "f1e4c8")
        chair(east, c + .62, .35, FLOOR4 + .01, 180, "f1e4c8")


def porch(m, rooms, rng):
    """The covered cafe front: brick pedestals, stone columns, a boarded ceiling and the terrace on top."""
    front = Wall(m, P(LEFT), P(RIGHT))
    width = front.width
    columns = [.42, 3.99, width / 2, width - 3.99, width - .42]
    back = Wall(m, P(LEFT, SET), P(RIGHT, SET))
    ceiling = 7.14
    arched = [Hole(c - .6, c + .6, HALL + .02, 6.5, .22) for c in (1.2, 2.75)]
    shops = [Hole(4.35, 7.2, 4.5, 6.7), Hole(8.0, 10.85, 4.5, 6.7)]
    home = Hole(11.98, 14.42, HALL + .02, 6.72, .4, 6)
    sheet(back, 0, back.width, FOOT + 2, ceiling + .05, arched + shops + [home], ROSE, .9, .6)
    if m.low:
        for h in arched + shops + [home]:
            back.sheet(h, .03, "5e5248", SHOP, rooms(1.), crop=(0, 1, 0, 1))
        for a, b in ((P(LEFT), P(LEFT, SET)), (P(RIGHT, SET), P(RIGHT))):
            Wall(m, a, b).rect(0, SET, FOOT, BELT[1], 0., ROSE, BRICK, .85)
        floor = [front.plan(0, -.3), front.plan(width, -.3), P(RIGHT, SET), P(LEFT, SET)]
        m.deck(floor, HALL, SAND, .8)
        m.deck([P(LEFT), P(RIGHT), P(RIGHT, SET), P(LEFT, SET)], ceiling, "e4cfa6", .62, up=False)
        front.rect(0, width, FOOT, HALL, -.3, ROSE_DARK, BRICK, (.74, .95))
        for x in columns:
            front.slab(x - .24, x + .24, HALL, ceiling, -.5, -.02, PALE, faces="flr")
        path = [P(LEFT - .25, .1), P(LEFT - .25, -.12), P(RIGHT + .25, -.12), P(RIGHT + .25, .1)]
        m.sweep(path, [(-.4, 7.1), (0, 7.1), (.0, 7.5), (.3, 7.72), (.3, 8.02), (-.1, 8.02)], PALE, lights=[.6, .97, .7, 1., 1.05])
        m.deck([P(LEFT), P(RIGHT), P(RIGHT, SET), P(LEFT, SET)], FLOOR2 + .02, "c99a75", 1.)
        m.sweep(path, [(-.02, 8.16), (-.02, 8.84), (.03, 8.84), (.03, 9.0), (-.3, 9.0), (-.25, 8.84), (-.25, 8.16)], PALE, lights=[.8, .7, 1.02, 1.08, .9, .75])
        return

    # Floor with two flights of steps: three risers at the corner, five at the lower end.
    west = [(.86, 3.55)]
    flights = [(.9, 3.5, 3, .3), (width - 3.5, width - .9, 5, .3)]
    notch = [[front.plan(a, .4), front.plan(b, .4), front.plan(b, -.04 - (n - 1) * run), front.plan(a, -.04 - (n - 1) * run)] for a, b, n, run in flights]
    m.deck([front.plan(0, -.04), front.plan(width, -.04), P(RIGHT, SET), P(LEFT, SET)], HALL, SAND, .92, holes=notch)
    for a, b, n, run in flights:
        rise = .172 if n == 3 else .19
        for i in range(n):
            y = HALL - i * rise
            z = -.04 - (n - 1 - i) * run
            front.rect(a, b, y - rise - (.7 if i == n - 1 else 0), y, z, PALE_SHADE, light=.86)
            if i:
                front.level(a, b, y, z - run, z, PALE, True, 1.02)
                front.slab(a, b, y - .035, y, z, z + .03, PALE, faces="ftb")
        for x, side in ((a, 1), (b, -1)):
            front.cheek(x, HALL - n * rise - .6, HALL, -.04 - (n-1) * run, -.04, ROSE_DARK, side, .85, BRICK)
    # Porch wall between the flights, with a planted trough and an iron rail.
    lo, hi = flights[0][1], flights[1][0]
    front.rect(0, .9, FOOT, HALL, -.04, ROSE_DARK, BRICK, (.74, 1.))
    front.rect(width - .9, width, FOOT, HALL, -.04, ROSE_DARK, BRICK, (.74, 1.))
    front.rect(lo, hi, FOOT, 4.36, -.02, ROSE, BRICK, (.74, 1.))
    front.slab(lo, hi, 4.36, 4.46, -.62, .06, PALE, faces="fblr")
    front.level(lo, hi, 4.44, -.12, .06, PALE)
    front.level(lo, hi, 4.44, -.62, -.5, PALE)
    front.level(lo, hi, 4.40, -.52, -.1, "6a4a3b")
    front.shape(((lo, HALL, -.62), (hi, HALL, -.62), (hi, 4.44, -.62), (lo, 4.44, -.62)), ROSE, BRICK, light=.85, facing=(0, 0, -1))
    planted = random.Random(8)
    spots = [lo + .3 + i * (hi - lo - .6) / 15 for i in range(16)]
    for i, x in enumerate(spots):
        if min(abs(x - c) for c in columns) < .4:
            continue
        px, pz = front.plan(x, -.3 + planted.uniform(-.05, .05))
        r, tall = planted.uniform(.27, .35), planted.uniform(.38, .6)
        m.bush(px, 4.36, pz, r, tall, ("6f8f50", "587a4a", "87985a")[i % 3], 6, phase=i * .31)
        if i % 2:
            m.flowers(("ee8f86", "f4b2a3") if i % 4 == 1 else ("f3c456", "f7dd8e"), planted, 6, .07)

    for x in columns:
        px, pz = front.plan(x, -.3)
        front.slab(x - .37, x + .37, FOOT, 4.62, -.67, .07, ROSE_LIGHT, BRICK, "fklr")
        front.slab(x - .42, x + .42, 4.62, 4.74, -.72, .12, PALE)
        m.lathe(px, pz, [(.33, 4.74, .82), (.345, 4.85, 1.02), (.268, 4.96, .88), (.264, 5.6, 1.), (.222, 6.64, 1.), (.252, 6.7, .95), (.232, 6.76, .82),
                         (.315, 6.9, 1.04)], PALE, 12)
        front.slab(x - .35, x + .35, 6.9, 7.12, -.65, .05, PALE)

    # Beam, boarded ceiling, lamps and a string of bulbs.
    path = [P(LEFT - .25, .1), P(LEFT - .25, -.12), P(RIGHT + .25, -.12), P(RIGHT + .25, .1)]
    m.sweep(path, [(-.02, 7.1), (0, 7.1), (0, 7.42), (.07, 7.46), (.07, 7.58), (.17, 7.68), (.31, 7.74), (.31, 7.98), (.26, 8.03), (-.5, 8.03)],
            PALE, lights=[.6, .98, .7, .95, .74, .7, 1.02, 1.06, 1.05])
    front.level(0, width, 7.1, -.66, .12, PALE_SHADE, False, .72)
    front.shape(((0, 7.1, -.66), (width, 7.1, -.66), (width, ceiling + .06, -.66), (0, ceiling + .06, -.66)), PALE_SHADE, light=.8, facing=(0, 0, -1))
    boards = 7
    for i in range(boards):
        z0, z1 = -.6 - (SET - .6) * i / boards, -.6 - (SET - .6) * (i + 1) / boards
        front.level(0, width, ceiling, z1, z0, "d9b98a" if i % 2 else "cfae80", False, .8)
    for i in range(4):
        x = width * (i + .5) / 4
        px, pz = front.plan(x, -1.75)
        m.lathe(px, pz, [(.0, 6.62, .8), (.13, 6.66, 1.), (.15, 6.78, 1.)], "ffdf9a", 7, smooth=False, kind=LAMP)
        m.lathe(px, pz, [(.24, 6.76, .9), (.07, 6.94, 1.05), (.02, 7.12, 1.)], COPPER, 8, kind=METAL)
    for a, b in zip(columns, columns[1:]):
        sag = .3
        pts = [(a + (b-a) * t, 6.98 - sag * 4 * t * (1-t)) for t in [k / 6 for k in range(7)]]
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            front.shape(((x0, y0, .09), (x1, y1, .09), (x1, y1 + .022, .09), (x0, y0 + .022, .09)), IRON)
        for x, y in pts[1:-1]:
            px, pz = front.plan(x, .09)
            m.lathe(px, pz, [(0., y - .13, 1.), (.05, y - .07, 1.), (0., y, 1.)], "ffe0a0", 4, kind=LAMP)

    # The wall under the terrace.
    for a, b in ((P(LEFT), P(LEFT, SET)), (P(RIGHT, SET), P(RIGHT))):
        Wall(m, a, b).rect(0, SET, FOOT, ceiling + .1, 0., ROSE, BRICK, .86)
    for h in arched:
        back.reveal(h, 0., -.18, ROSE_DARK, BRICK, sill=False)
        back.sheet(h, -.18, "5b4038")
        back.sheet(Hole(h.a + .13, h.b - .13, h.lo + .75, h.hi - .13, .18), -.15, GLAZE, SHOP, rooms(1.), crop=(.26, .49, .3, .98))
        back.rect(h.a + .16, h.b - .16, h.lo + .16, h.lo + .6, -.16, "704e42")
        back.slab(h.b - .2, h.b - .15, 4.85, 5.35, -.15, -.09, GILT, METAL, "flr")
        soldier_arch(back, h)
    back.sconce(1.975, 5.75, 0., 1.25)
    for h in shops:
        shopfront(back, h, rooms(1.), kick=False)
    # The way up to the flats: a warm panelled door between side lights.
    h = home
    back.reveal(h, 0., -.3, PALE_SHADE, sill=False)
    back.sheet(h, -.3, FRAME)
    mid = (h.a + h.b) / 2
    for a, b in ((h.a + .08, mid - .56), (mid + .56, h.b - .08)):
        back.glass(a, b, HALL + .5, 6.2, -.27, rooms(1.), (.27, .48, .3, .98), SHOP, "5e5248")
    back.sheet(Hole(h.a + .5, h.b - .5, 6.18, h.hi - .1, .3, 6), -.27, GLAZE, SHOP, rooms(1.), crop=(.27, .48, .3, .98))
    back.rect(mid - .5, mid + .5, HALL + .03, 6.1, -.27, "96503c", light=(.9, 1.05))
    for y, t in ((4.2, 4.75), (4.92, 5.9)):
        back.slab(mid - .34, mid + .34, y, t, -.27, -.235, "a65d46")
    back.slab(mid + .37, mid + .43, 4.92, 5.12, -.27, -.2, GILT, METAL)
    back.level(mid - .75, mid + .75, HALL + .015, .1, 1., "7c5140")
    soldier_arch(back, h, .28)
    for x, k in ((h.a - .34, 0), (h.b + .34, 1)):
        back.sconce(x, 5.7, 0., 1.35)
        px, pz = back.plan(x + (.12 if k == 0 else -.1), .42)
        m.pot(px, HALL, pz, .26, .48, "4f6f70", LEAF_DARK, (.36, 1.05), phase=k * .4)

    # Coffee outside: three tables, a menu board, a bicycle against the porch wall.
    rng = random.Random(4)
    for x, z, colour in ((4.7, -1.75, "7e9c8c"), (7.6, -1.6, "c9694f"), (10.45, -1.8, "7e9c8c")):
        px, pz = front.plan(x, z)
        table(m, px, pz, HALL)
        chair(front, x - .68, z, HALL, 0, colour)
        chair(front, x + .68, z + .05, HALL, 180, colour)
        m.lathe(px + .1, pz + .08, [(.035, HALL + .75, .9), (.05, HALL + .84, 1.05), (.0, HALL + .83, .5)], "f7efe0", 6, smooth=False)
        m.lathe(px - .12, pz - .05, [(.04, HALL + .75, .8), (.05, HALL + .86, 1.)], "5f8a86", 6, smooth=False)
        m.bush(px - .12, HALL + .84, pz - .05, .07, .13, "f2b6a8", 5)
    x, z = flights[0][1] + .1, -1.0
    for side in (-1, 1):
        front.shape(((x - .3, HALL, z + side*.24), (x + .3, HALL, z + side*.24), (x + .3, HALL + .98, z + side*.03), (x - .3, HALL + .98, z + side*.03)),
                    "7a5138", facing=(0, .2, side))
        front.shape(((x - .24, HALL + .16, z + side*.225), (x + .24, HALL + .16, z + side*.225), (x + .24, HALL + .9, z + side*.065), (x - .24, HALL + .9, z + side*.065)),
                    "2f3b3a", facing=(0, .2, side))
    f = Wall(m, front.plan(x - .3, z + .0), front.plan(x + .3, z + .0))
    f.text("COFFEE", .3, HALL + .7, .135, .36, .085, CREAM, weight=700)
    for k in range(3):
        f.rect(.12, .48 - .07 * k, HALL + .54 - k * .12, HALL + .56 - k * .12, .17 + k * .028, "d9c7a4")
    bicycle(front, 9.35, .2, 3.3)

    # The terrace: tiles, a stone balustrade, umbrellas, tables and pots.
    m.deck([P(LEFT), P(RIGHT), P(RIGHT, SET), P(LEFT, SET)], FLOOR2 + .02, "c99a75", 1.)
    rail = [P(LEFT - .25, .0), P(LEFT - .25, -.18), P(RIGHT + .25, -.18), P(RIGHT + .25, .0)]
    m.sweep(rail, [(-.13, 8.03), (.13, 8.03), (.13, 8.2), (-.13, 8.2), (-.13, 8.03)], PALE, lights=[.6, 1., 1.05, .85])
    m.sweep(rail, [(-.1, 8.86), (.12, 8.86), (.15, 8.94), (.15, 9.04), (-.15, 9.04), (-.15, 8.94), (-.1, 8.86)], PALE,
            lights=[.62, .8, 1.02, 1.1, .9, .8])
    posts = [-.25] + columns[1:-1] + [width + .25]
    lean = math.atan2(front.dz, front.dx)
    for x in posts:
        front.slab(x - .24, x + .24, 8.03, 9.08, -.06, .42, PALE, faces="fklr")
        front.slab(x - .29, x + .29, 9.08, 9.2, -.11, .47, PALE)
        px, pz = front.plan(x, .18)
        m.lathe(px, pz, [(.3, 9.2, .95), (0., 9.36, 1.1)], PALE, 4, smooth=False, phase=.5, turn=lean)
    for a, b in zip(posts, posts[1:]):
        count = round((b - a - .5) / .32)
        for i in range(count):
            x = a + .25 + (b - a - .5) * (i + .5) / count
            px, pz = front.plan(x, .18)
            m.lathe(px, pz, [(.055, 8.2, .72), (.1, 8.4, 1.04), (.046, 8.66, .92), (.078, 8.86, .82)], PALE, 4, phase=.5, turn=lean)
    for x, z, r, ph in ((2.9, -1.5, 1.35, .1), (11.6, -1.55, 1.35, .3)):
        px, pz = front.plan(x, z)
        umbrella(m, px, pz, FLOOR2, r, 2.12, phase=ph)
        table(m, px, pz, FLOOR2 + .02, radius=.5)
        for k, turn in ((-.8, 0), (.8, 180)):
            chair(front, x + k, z, FLOOR2 + .02, turn, "8c5a43")
    for x, z, r, h, c in ((.75, -.55, .4, .85, LEAF), (1.55, -.5, .3, .6, "8a9a52"), (6.6, -.55, .34, .7, LEAF_DARK), (7.4, -.5, .3, .5, "b7746e"),
                          (width - .8, -.55, .42, 1.0, LEAF), (width - 1.65, -.5, .3, .55, "d39a5b")):
        px, pz = front.plan(x, z)
        m.pot(px, FLOOR2 + .02, pz, r * .62, .42, "b5714c" if h < .8 else "e7dcc6", c, (r, h))


def outline():
    return ([P(0), P(LEFT), P(LEFT, SET), P(RIGHT, SET), P(RIGHT), P(FRONT.width)] + REAR + BAY_N + BAY_S)


def roofs(m):
    """Warm sand roof behind a pale cornice; pavilions and bays stand a little higher."""
    around = outline()
    m.deck(around, DECK, SAND, .96)
    blocks = [[P(0), P(LEFT), P(LEFT, 6.2), P(0, 6.2)], [P(RIGHT), P(FRONT.width), P(FRONT.width, 6.2), P(RIGHT, 6.2)],
              [BAY_S[1], BAY_S[2], Q(6.35, -4.2), Q(14.1, -4.2)]]
    cornice(m, around, TOP)
    for block in blocks:
        cornice(m, block, TOP + .27)
        m.deck(offset(block, -.33), DECK + .12, SAND, 1.)
    below = [REAR[-1]] + BAY_N + BAY_S + [P(0), P(LEFT), P(LEFT, SET), P(RIGHT, SET), P(RIGHT), P(FRONT.width), NE]
    course(m, below, 17.78, 17.94)
    course(m, below, 18.98, 19.1, .15)
    course(m, [Q(6.21), P(0), P(LEFT), P(LEFT, SET), P(RIGHT, SET), P(RIGHT), P(FRONT.width)], 10.62, 10.8)
    # Pale stone belt over the ground floor.
    for path in ([NW, P(0), P(LEFT + .0)], [P(RIGHT), P(FRONT.width)]):
        if m.low:
            m.sweep(path, [(.14, BELT[0]), (.14, BELT[1])], PALE)
        else:
            m.sweep(path, [(0., BELT[0]), (.15, BELT[0]), (.15, BELT[1] - .16), (.23, BELT[1] - .1), (.23, BELT[1]), (0., BELT[1] + .03)], PALE,
                    lights=[.62, .97, .72, 1.02, 1.06])
    # Low roofs at the back.
    for low_roof in ([NE, REAR[0], REAR[1], REAR[2]], [REAR[3], REAR[4], REAR[5], NW, (-19.08, -9.37)]):
        area = low_roof[::-1] if low_roof[0] == NE else low_roof
        m.deck(low_roof, 7.1, SAND, .85)
    for path in ([NE, REAR[2]], [REAR[3], (-19.08, -9.37), NW]):
        m.sweep(path, [(0., 7.18), (.08, 7.18), (.08, 7.4), (-.25, 7.4), (-.25, 7.1)], PALE_SHADE, lights=[.7, 1., 1.06, .8])

    # Two pale stair boxes and seven small coolers, as in the aerial photo.
    roof = Wall(m, P(0, 0), P(FRONT.width, 0))
    for a, b, near, far, h in ((7.2, 10.8, -6.6, -10.6, 2.5), (19.2, 22.2, -6.6, -10.2, 2.4)):
        roof.slab(a, b, DECK, DECK + h, far, near, "eee2cb", faces="fklrt")
        roof.slab(a - .12, b + .12, DECK + h, DECK + h + .16, far - .12, near + .12, PALE, faces="fklrtb" if not m.low else "ft")
        if not m.low:
            roof.slab(a + .5, a + 1.45, DECK + .05, DECK + 2.05, near, near + .05, "8fa59a", faces="ftlr")
            roof.sconce(a + 1.75, DECK + 1.6, near)
    for i, (x, z) in enumerate(((3.2, -11.5), (4.7, -11.6), (6.2, -11.7), (12.4, -9.0), (14.0, -9.0), (15.6, -9.0), (17.2, -9.0))):
        roof.slab(x, x + .92, DECK, DECK + .14, z - .92, z, "8a7663", faces="flrk")
        roof.slab(x + .04, x + .88, DECK + .14, DECK + .95, z - .88, z - .04, "b3a18c", FRET if False else PAINT, "fklrt")
        if not m.low:
            px, pz = roof.plan(x + .46, z - .46)
            m.lathe(px, pz, [(.34, DECK + .96, .55), (.3, DECK + 1.02, 1.), (.0, DECK + 1.0, .7)], "6f6157", 8, smooth=False)
            for k in range(4):
                roof.rect(x + .1, x + .82, DECK + .26 + k*.15, DECK + .32 + k*.15, z - .03, "7f6f60")


if __name__ == "__main__":
    for low in (False, True):
        house(low).write(NAME, "_lod1" if low else "")
