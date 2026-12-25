"""Hughes Main Library. After a street photo of the drum (Commons, "Greenville - Hughes Main Library") and
one of the garden side: tan-red brick, pink stone columns before dark glass, a set-back ring of glass on top."""
import math

import shapely

from kit import BOOKS, BRICK, LAMP, OFFICE, PAINT, SHOP, WINDOW, Hole, mix, rod, window

BRICKS, FRAME, PINK, GLASS = "b4714f", "2b4a47", "dba88c", "557a7a"
BAND = "e4d1b0"


def wing(f, n, skip=None, low=False):
    """One long wall: square book windows below, a tall gallery of green-framed glass above."""
    w = f.width
    step = w / n
    lower, upper = [], []
    for i in range(n):
        x = (i + .5) * step
        if skip and skip(x):
            continue
        lower.append(Hole(x - step / 2 + .62, x + step / 2 - .62, 1.0, 3.9))
        upper.append(Hole(x - step / 2 + .2, x + step / 2 - .2, 5.35, 9.35))
    f.shades = [(10.3, 1.3, .30), (5.0, .7, .18)]
    f.wall(0., 5.0, lower, BRICKS, BRICK)
    f.wall(5.0, 10.3, upper, BRICKS, BRICK)
    f.moulding(0., w, [(0., 0.), (.10, 0.), (.10, .52), (.04, .60), (0., .60)], "stone")
    f.ledge(0., w, 4.72, 5.0, .15, BAND)
    for i, h in enumerate(lower):
        window(f, h, kind=BOOKS, frame=FRAME, depth=.34, sill="trim")
        f.ledge(h.a - .1, h.b + .1, h.h, h.h + .22, .07, mix(BRICKS, "wine", .5))
    for i, h in enumerate(upper):
        window(f, h, kind="mixed", across=3, up=2, frame=FRAME, depth=.3, border=.13, bars=.075, glass=GLASS, lit=.36)
    # a broad flat eave on short steel arms
    f.moulding(0., w, [(0., 10.02), (.12, 10.05), (.62, 10.32), (.78, 10.36), (.80, 10.62), (.72, 10.68), (0., 10.68)], FRAME)
    f.sheet(0., w, 10.42, 10.52, .806, BAND)
    if not low:
        for i in range(n + 1):
            x = min(max(i * step, .3), w - .3)
            f.bracket(x, .13, 9.45, 10.12, .56, FRAME)


def draw(m):
    m.paving(-30, 30, -25, 25, keep=shapely.box(-27, -23.5, 27, 5.5).union(shapely.Point(0, 0).buffer(14)))
    front, right, back, left = m.box(-27, 27, -23.5, 5.5, key="wing")
    wing(front, 12, skip=lambda x: abs(x - 27.) < 15., low=m.low)
    for f, n in ((right, 7), (back, 12), (left, 7)):
        wing(f, n, low=m.low)
    # roof
    for f in (front, right, back, left):
        f.coping(0., f.width, 10.68, "stone", thick=.4, over=.02, h=.12)
        f.parapet_back(0., f.width, 10.3, 10.7, BRICKS, thick=.4)
    m.deck(-26.8, 26.8, -23.3, 5.3, 10.35)
    m.unit(-18, -14, 8, 4.5, 10.35, 1.5, "light")
    m.unit(18, -14, 8, 4.5, 10.35, 1.5, "light")
    m.unit(-6, -18.5, 3.4, 2.2, 10.35, 1.5)
    m.unit(4.5, -18.8, 2.4, 2.4, 10.35, 1.35)

    # the drum ---------------------------------------------------------------------------------
    open_ = 1.04
    n = 20 if m.low else 48
    for a, f in m.facets(0, 0, 16, n, -math.pi, math.pi, "drum"):
        f.shades = [(11.75, .5, .2)]
        f.sheet(0., f.width, 8.62, 11.8, 0., BRICKS, BRICK, uv=((.5, 1.), (.5, 1.), (.5, 0.), (.5, 0.)))
    for s in (-1, 1):       # brick cheeks from the ground up, on both sides of the glass
        a0, a1 = sorted((s * open_, s * 1.58))
        for a, f in m.facets(0, 0, 16, 2 if m.low else 7, a0, a1, f"cheek{s}"):
            f.sheet(0., f.width, 0., 8.7, 0., BRICKS, BRICK, uv=((.5, 1.), (.5, 1.), (.5, 0.), (.5, 0.)))
        g = m.at()
        c, q = math.sin(s * open_), math.cos(s * open_)
        p = ((16 * c, 0., 16 * q), (14.6 * c, 0., 14.6 * q), (14.6 * c, 8.7, 14.6 * q), (16 * c, 8.7, 16 * q))
        g.poly(p[::-1] if s < 0 else p, BRICKS, PAINT, light=.8)
        m.lathe(0, 0, [(16., 0.), (16.1, 0.), (16.1, .52), (16.04, .6), (16., .6)], "stone", 7, a0, a1)
    m.lathe(0, 0, [(14.7, 8.58), (15.9, 8.42), (16.17, 8.46), (16.17, 8.8), (16., 8.86)], BAND, 48)
    m.lathe(0, 0, [(16., 11.62), (16.09, 11.68), (16.2, 11.84), (16.2, 12.02), (15.5, 12.08), (15.45, 11.98)], "stone", 48)
    m.lathe(0, 0, [(15.5, 11.98), (13.8, 12.02)], "roof_warm", 48)
    # ring of glass
    k = 16 if m.low else 40
    for i, (a, f) in enumerate(m.facets(0, 0, 13.6, k, -math.pi, math.pi, "ring")):
        f.sheet(0., f.width, 12.0, 13.4, 0., "7fa39b", OFFICE, .1 + .85 * ((i * 37) % 40) / 40.)
        if not m.low:
            f.post(0., .11, 12., 13.36, 0., .07, "trim")
    m.lathe(0, 0, [(13.6, 12.0), (13.72, 12.02), (13.72, 12.14), (13.6, 12.16)], "trim", 48)
    m.lathe(0, 0, [(13.55, 13.28), (14.0, 13.36), (14.0, 13.49), (13.3, 13.50)], "trim", 48)
    m.lathe(0, 0, [(13.3, 13.46), (0., 13.57)], "roof_warm", 36)
    if not m.low:
        g = m.at()
        for i in range(12):
            a = math.tau * i / 12
            rod(g, (1.2 * math.sin(a), 13.56, 1.2 * math.cos(a)), (13.2 * math.sin(a), 13.47, 13.2 * math.cos(a)), .06, "roof", 4)
        m.lathe(0, 0, [(1.3, 13.5), (1.3, 13.565), (0., 13.57)], "trim", 16)

    # dark glass between the columns, reading rooms behind it
    doors = .19
    f0 = m.at()
    k = 9 if m.low else 22
    for i, (a, f) in enumerate(m.facets(0, 0, 14.9, k, -open_, open_, "glass")):
        w = f.width
        mid = abs(a) < doors
        up = SHOP if (i // 2) % 3 else WINDOW
        rows = ((.55, 3.05, BOOKS), (3.05, 5.75, up), (5.75, 8.5, WINDOW)) if not mid else ((3.6, 5.75, SHOP), (5.75, 8.5, WINDOW))
        for j, (y0, y1, kind) in enumerate(rows):
            uv = ((0., 1.), (1., 1.), (1., 0.), (0., 0.)) if kind in (BOOKS, SHOP) else ((.1, .45), (.45, .45), (.45, .1), (.1, .1))
            f.sheet(0., w, y0, y1, 0., "dusk" if kind in (BOOKS, SHOP) else GLASS, kind, f.room("r", i // 2, j, lit=(.8, .5, .3)[j]), uv=uv)
        if not mid:
            f.sheet(0., w, 0., .56, .02, FRAME)
        if m.low:
            continue
        for x in (0.,):
            f.post(x, .1, 0. if not mid else 3.5, 8.5, 0., .13, FRAME)
        for y in (.55, 3.05, 5.75):
            if y > 3.5 or not mid:
                f.block(0., w, y - .055, y + .055, 0., .1, FRAME, ends=False)
    # the entrance: a steel canopy, two pairs of doors
    e = m.front(-2.9, 14.55, 2.9, 14.55, key="door")
    e.sheet(0., 5.8, 0., 3.62, 0., FRAME)
    for x in (1.5, 4.3):
        e.door(x, 2.3, .02, 2.72, .05, "3c6460", key=f"d{x}", leaves=2)
        e.sheet(x - 1.15, x + 1.15, 2.86, 3.36, .05, "dusk", WINDOW, .1, uv=((.1, .45), (.45, .45), (.45, .1), (.1, .1)))
    c = m.at(0, 14.3)
    c.block(-3.5, 3.5, 3.52, 3.80, 0., 2.72, FRAME)
    c.sheet(-3.5, 3.5, 3.60, 3.72, 2.728, "brass")
    if not m.low:
        for x in (-2.4, -.8, .8, 2.4):
            m.lathe(x, 15.9, [(0., 3.49), (.17, 3.49), (.17, 3.53)], "lamp", 10, kind=LAMP)
    m.words(c, "WELCOME", 0., 3.93, 2.5, .34, "trim", deep=.06)
    # columns
    for i in (-3, -2, -1, 1, 2, 3):
        a = i * .3
        x, d = 15.45 * math.sin(a), 15.45 * math.cos(a)
        m.lathe(x, d, [(.50, 0.), (.50, .22), (.37, .40), (.345, 7.86), (.42, 7.98), (.52, 8.16), (.52, 8.46)], PINK, 16)
    # the name, cream letters on the brick
    m.words(f0, "HUGHES MAIN", 0., 11.02, .02, .36, "trim", curve=16., deep=.06)
    m.words(f0, "Library", 0., 9.55, .03, 1.24, "fff3d6", curve=16., deep=.2, side="54606e", kind=PAINT, weight=700)
    m.words(f0, "GREENVILLE COUNTY LIBRARY SYSTEM", 0., 9.0, .03, .25, "trim", curve=16.)

    # garden ----------------------------------------------------------------------------------------
    for s in (-1, 1):
        m.bed(s * 20.6, 7.1, 10.6, 2.1, key="wing", blooms=("poppy", "yellow", "petal"), lush=.62)
        m.bed(s * 14.6, 19.0, 7.6, 2.3, key="walk", blooms=("pink", "petal", "violet"), lush=.62)
        for i in range(2):
            m.lamp(s * 22, 11 + 3.5 * i)
    # book return, beside the walk
    b = m.at(-7.2, 18.93)
    b.moulding(-.78, .78, [(.36, .0), (.40, .1), (.40, 1.42), (.30, 1.62), (-.30, 1.70), (-.40, 1.62), (-.40, .0)], "teal_cloth", crease=35.)
    if not m.low:
        b.block(-.56, .56, 1.08, 1.30, .38, .43, FRAME)
        b.ledge(-.62, .62, .98, 1.08, .56, "brass", back=.38)
        m.words(b, "BOOK RETURN", 0., 1.42, .385, .1, "trim")
        for q in (-1, 1):
            b.poly(((q * .02, .34, .412), (q * .36, .42, .412), (q * .36, .76, .412), (q * .02, .68, .412))[::q], "trim")
    # the garden side towards the corner: a sign, and shelves behind the glass
    r = back
    r.fascia(1.0, 9.4, 4.05, 4.68, FRAME, z=.05)
    m.words(r, "HUGHES MAIN LIBRARY", 5.2, 4.21, .14, .3, "trim")
