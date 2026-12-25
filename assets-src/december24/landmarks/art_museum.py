"""Greenville County Museum of Art. After two photos (SAH Archipedia, The Clio): ribbed concrete panels, almost no
windows, a tall splayed recess with the door up a flight of steps, red, blue and yellow at the entrance, the
name in small dark letters across the long wall."""
import math

import shapely

from kit import FLUTE, LAMP, OFFICE, PAINT, SHOP, WINDOW, Hole, mix, rod, seed_of, window

CON, JOINT, FRAME, STEEL = "e2d5b9", "a2927c", "363a48", "96503a"
RED, BLUE, YELLOW = "c9422f", "34568f", "e0b23c"
MOUTH = (-7.7, -.9, 10.5)        # left, right and top of the recess in the front wall
DEEP = 3.3
DROP = ()


def panels(m, f, y0, top, holes=(), key=""):
    """Tall ribbed panels with shadow joints. The wall behind them is the colour of the joint."""
    w = f.width
    n = max(1, round(w / 2.9))
    rows = [y0, 3.1, 6.2, 9.3, top] if top > 10 else [y0, top]
    if m.low:
        hole = holes[0] if holes else None
        for a, b, y, h in ([(0., w, y0, top)] if not hole else [(0., hole.a, y0, top), (hole.b, w, y0, top), (hole.a, hole.b, hole.h, top)]):
            f.sheet(a, b, y, h, 0., CON)
        return
    f.wall(y0, top, list(holes), JOINT)
    xs = [w * i / n for i in range(n + 1)]
    for h in holes:                            # joints line up with the recess
        xs = sorted([x for x in xs if not h.a - 1. < x < h.b + 1.] + [h.a, h.b])
    for a, b in zip(xs, xs[1:]):
        for j, (lo, hi) in enumerate(zip(rows, rows[1:])):
            parts = [(lo, hi)]
            for h in holes:
                if a >= h.a - .01 and b <= h.b + .01:
                    parts = [(max(lo, h.h), hi)] if hi > h.h + .1 else []
            for p, q in parts:
                k = .95 + .08 * seed_of(m.name, key, round(a, 1), j)
                g, o, e = .035, .07, .045
                c = mix(CON, "blush", .10 * seed_of(key, j, round(a)))
                A, B, P, Q = a + g, b - g, p + g, q - g
                u = round((B - A) / .29)
                f.poly(((A + e, P + e, o), (B - e, P + e, o), (B - e, Q - e, o), (A + e, Q - e, o)), c, FLUTE, light=k * 1.06, mapping=((0., .5), (u, .5), (u, .5), (0., .5)))
                for v, l in ((((A, P, 0.), (B, P, 0.), (B - e, P + e, o), (A + e, P + e, o)), .72), (((A + e, Q - e, o), (B - e, Q - e, o), (B, Q, 0.), (A, Q, 0.)), 1.06),
                             (((A, P, 0.), (A + e, P + e, o), (A + e, Q - e, o), (A, Q, 0.)), .9), (((B - e, P + e, o), (B, P, 0.), (B, Q, 0.), (B - e, Q - e, o)), .86)):
                    f.poly(v, c, light=l * k, mapping=[(.5, .5)] * 4)


def banner(m, f, x, y, w, h, z, base, kind):
    """A tall canvas on the wall: hills, a sun, a river, in flat cut-paper shapes."""
    f.block(x - w / 2 - .06, x + w / 2 + .06, y - .06, y + h + .06, 0., z, FRAME)
    a, b, o = x - w / 2, x + w / 2, z + .006
    f.sheet(a, b, y, y + h, o, base)
    if m.low:
        return
    pale, dark = mix(base, "f8ebcf", .62), mix(base, "3a2a44", .48)
    r = w * .22
    c = (x + (.14, -.16, .1)[kind] * w, y + h * .74)
    f.poly([(c[0] + r * math.cos(math.tau * i / 22), c[1] + r * math.sin(math.tau * i / 22), o + .006) for i in range(22)], "f8ebcf")
    for j, (lift, amp, ph, col) in enumerate(((.50, .06, .4, mix(base, pale, .6)), (.36, .05, 2.1, mix(base, dark, .35)), (.20, .045, 4., dark))):
        n = 12
        g = lambda t: y + h * (lift + amp * math.sin(ph + kind * 1.7 + t * 4.4))  # noqa: E731
        for i in range(n):
            p, q = i / n, (i + 1) / n
            f.poly(((a + w * p, y, o + .012 + .006 * j), (a + w * q, y, o + .012 + .006 * j), (a + w * q, g(q), o + .012 + .006 * j), (a + w * p, g(p), o + .012 + .006 * j)), col, mapping=[(.5, .5)] * 4)


def draw(m):
    m.paving(-27.5, 27.5, -20.5, 22.5, keep=shapely.box(-20, -10, 0, 14).union(shapely.box(0, -16, 22, 14)))
    L, R, T = MOUTH
    hole = Hole(L + 20., R + 20., 0., T, deep=True)
    walls = [(m.front(-20, 14, 0, 14, key="f0", mitre=(1., 0.)), 13., (hole,)), (m.front(0, 14, 22, 14, key="f1", mitre=(0., 1.)), 12., ()),
             (m.front(22, 14, 22, -16, key="s1", mitre=(1., 1.)), 12., ()), (m.front(22, -16, 0, -16, key="b1", mitre=(1., 1.)), 12., ()),
             (m.front(0, -16, 0, -10, key="s2", mitre=(1., 0.)), 12., ()), (m.front(0, -10, -20, -10, key="b0", mitre=(0., 1.)), 13., ()),
             (m.front(-20, -10, -20, 14, key="s0", mitre=(1., 1.)), 13., ())]
    for i, (f, top, hs) in enumerate(walls):
        panels(m, f, .5, top - .2, hs, key=i)
        for a, b in ([(0., hs[0].a), (hs[0].b, f.width)] if hs else [(0., f.width)]):
            f.moulding(a, b, [(0., 0.), (.10, 0.), (.10, .42), (.05, .5), (0., .5)], "stone", caps=False)
        f.coping(0., f.width, top - .2, CON, thick=.5, over=.10, h=.28)
        f.parapet_back(0., f.width, top - .75, top - .2, JOINT, thick=.5)
    # the higher roof's wall over the lower one
    q = m.front(0, 14, 0, -10, key="step")
    q.sheet(0., q.width, 11.2, 13., 0., CON)
    q.coping(0., q.width, 12.8, CON, thick=.5, over=.05, h=.28)
    m.deck(-19.6, -.4, -9.6, 13.6, 12.3)
    m.deck(.1, 21.6, -15.6, 13.6, 11.3)
    m.unit(-10, -2, 9, 5.4, 12.3, 2.3, "light")
    m.unit(12, -7, 12, 5.4, 11.3, 2.2, "light")
    m.unit(6, 6.5, 4., 2.8, 11.3, 1.6)
    m.unit(15.5, 7.2, 2.6, 2.6, 11.3, 1.4)
    # clerestory on the back and the sides, where the galleries want north light
    for f, top in ((walls[3][0], 12.), (walls[5][0], 13.), (walls[2][0], 12.), (walls[6][0], 13.)):
        n = max(3, round(f.width / 2.9))
        for i in range(1, n - 1):
            a, b = f.width * i / n + .1, f.width * (i + 1) / n - .1
            if not m.low:
                f.block(a, b, top - 2.35, top - 1.05, 0., .11, FRAME)
                for k in (0, 1):
                    p = a + .07 + (b - a - .07) * k / 2
                    f.sheet(p, p + (b - a) / 2 - .12, top - 2.27, top - 1.13, .118, "6d8790", WINDOW, f.room(i, k, lit=.35), uv=((.1, .45), (.45, .45), (.45, .1), (.1, .1)))
            else:
                f.sheet(a, b, top - 2.3, top - 1.1, .05, "6d8790", WINDOW, f.room(i, lit=.35))

    # the recess: its left side runs in at a slant, the door stands at the back
    g = m.at()
    z = 14. - DEEP
    a, b = L, R
    ai = L + 2.3
    side = "d6c7a8"
    ribs = lambda n: ((0., .5), (n, .5), (n, .5), (0., .5))  # noqa: E731
    g.poly(((a, 2., 14.07), (ai, 2., z), (ai, T, z), (a, T, 14.07)), side, FLUTE, light=(.98, .84, .74, .9), mapping=ribs(13))
    g.poly(((b, 2., z), (b, 2., 14.07), (b, T, 14.07), (b, T, z)), side, FLUTE, light=(.7, .86, .78, .62), mapping=ribs(11))
    g.poly(((a, T, 14.07), (ai, T, z), (b, T, z), (b, T, 14.07)), side, light=(.7, .55, .55, .7), mapping=[(.5, .5)] * 4)
    m.area(shapely.Polygon([(a, 14.1), (ai, z), (b, z), (b, 14.1)]), 2., "d9c4a0")
    k = m.front(ai, z, b, z, key="glass", ground=2.)
    w = k.width
    k.sheet(0., w, 2., T, 0., FRAME)
    for j, (y0, y1) in enumerate(((4.75, 6.6), (6.65, 8.45), (8.5, 10.35))):
        for i in range(3):
            p, q = .1 + (w - .1) * i / 3, (w - .1) * (i + 1) / 3
            k.sheet(p, q, y0, y1, .03, "dusk" if j == 0 else "6d8790", SHOP if j == 0 else WINDOW, .12 if j == 0 else k.room(i, j, lit=.5),
                    uv=((0., 1.), (1., 1.), (1., 0.), (0., 0.)) if j == 0 else ((.1, .45), (.45, .45), (.45, .1), (.1, .1)))
    k.door(w / 2, 2.2, 2.02, 2.45, .04, "44505f", leaves=2, key="main")
    if not m.low:
        for s in (-1, 1):
            c = w / 2 + s * 1.62
            k.sheet(c - .42, c + .42, 2.1, 4.6, .03, "dusk", SHOP, .15, uv=((.1, 1.), (.45, 1.), (.45, .1), (.1, .1)))
        for x, d in ((-6, 12.6), (-3.9, 12.6), (-1.9, 12.6), (-3.9, 11.4), (-1.9, 11.4)):
            m.lathe(x, d, [(0., T - .05), (.17, T - .05), (.17, T)], "lamp", 10, kind=LAMP)
    k.block(w / 2 - 1.6, w / 2 + 1.6, 4.5, 4.7, 0., 1.1, FRAME)
    m.words(k, "GCMA", w / 2, 4.78, .9, .5, "f6ead0", deep=.08, side="brass")
    # three flat colours by the door, as in life, and three tall canvases on the wall beside the steps
    dx, dz = ai - a, z - 14.
    size = math.hypot(dx, dz)
    v = m.front(a, 14., ai, z, key="slant", ground=2.)
    v.block(.7, size - .5, 2.9, 4.6, 0., .09, FRAME)
    for i, c in enumerate((RED, BLUE, YELLOW)):
        t = .76 + (size - 1.32) * i / 3
        v.sheet(t, t + (size - 1.32) / 3, 2.96, 4.54, .096, c)
    f = walls[0][0]
    for i, c in enumerate((RED, BLUE, YELLOW)):
        banner(m, f, 2.5 + i * 3.5, 3.6, 2.5, 6.6, .16, c, i)
    f = walls[1][0]
    m.words(f, "GREENVILLE COUNTY MUSEUM OF ART", 9.3, 5.35, .075, .70, "33303e", deep=.08, side="7c6f66")
    if not m.low:
        for x in (2.6, 7.1, 11.5, 16.):              # small lamps that wash the letters
            f.gooseneck(x, 7.1, out=.7, colour=FRAME)

    # platform, steps, ramp
    m.flat(-8.7, .5, 14.1, 16.5, 2., "d9c4a0")
    m.steps(-8.7, .5, 16.5, 2., 5.5, 10)
    m.cheek(-9.1, .8, 14.1, 2., 7.9, colour=CON, cap="stone", lip=.5)
    m.cheek(.78, .56, 16.4, 2., 5.6, colour=CON, cap="stone", lip=.5)
    g.poly(((.5, 2., 16.3), (19., .01, 16.3), (19., .01, 14.1), (.5, 2., 14.1)), "d9c4a0", light=1.03, mapping=[(.5, .5)] * 4)
    g.poly(((.5, 0., 16.3), (19., 0., 16.3), (.5, 2., 16.3)), CON, light=.92)
    m.rail([(1.1, 1.94, 16.2), (18.9, .02, 16.2)], colour=FRAME, pitch=.42)
    for x in (-5.6, -2.6):
        m.rail([(x, 2., 16.6), (x, 0., 21.9)], colour=FRAME, pitch=1.4)
    # sculpture: three folded sails of weathering steel
    for q in m.box(14.65, 19.35, 17.5, 20.93, key="plinth"):
        q.moulding(0., q.width, [(0., 0.), (0., .44), (-.06, .5), (-.5, .5)], CON, crease=30.)
    m.flat(15., 19., 17.8, 20.6, .495, CON)
    n = 6 if m.low else 18
    for j, c in enumerate((STEEL, mix(STEEL, "cedar", .55), mix(STEEL, "eggplant", .35))):
        rows = []
        for i in range(n + 1):
            t = i / n
            a = j * math.tau / 3 + t * 2.3
            r, w = .95 * (1. - t) ** .8 + .12, (1.15 * (1. - t) + .06)
            y = .48 + (5.6 - j * .75) * t
            cx, cd = 17. + math.sin(a) * r * .8 + .5 * t * t, 19.2 + math.cos(a) * r * .55
            u = (math.cos(a), -math.sin(a))
            o = (math.sin(a), math.cos(a))
            rows.append([((cx + u[0] * w * s + o[0] * .10 * e - o[0] * .28 * abs(s), y, cd + u[1] * w * s * .8 + o[1] * .10 * e - o[1] * .28 * abs(s)), (o[0] * e - u[0] * s * -.5 * e, .15, o[1] * e - u[1] * s * -.5 * e))
                         for s, e in ((-1, 1), (0, 1), (1, 1), (1, -1), (0, -1), (-1, -1))])
        for lo, hi in zip(rows, rows[1:]):
            for k in range(6):
                q = (k + 1) % 6
                g.poly((lo[k][0], lo[q][0], hi[q][0], hi[k][0]), c, normals=(lo[k][1], lo[q][1], hi[q][1], hi[k][1]), mapping=[(.5, .5)] * 4)
    m.bed(-15.2, 17.4, 9.6, 2.4, key="l", blooms=("yellow", "petal", "poppy"))
    m.bed(7.6, 19.4, 9.4, 2.2, key="r", blooms=("yellow", "petal", "poppy"))
    for x in (-24, -12, 8, 24):
        for d in (18, 22):
            m.lamp(x, d)
    # colliders: the recess is open to walk into
    m.colliders = {}
    body = shapely.box(-20, -10, 0, 14)
    cut = shapely.Polygon([(L, 14.1), (ai, z), (R, z), (R, 14.1)])
    m.solid("gallery_right-colonly", body.difference(cut), 0., 13.)
    m.solid("recess-colonly", cut, 0., 2.)
    m.solid("lintel-colonly", cut, T, 13.)
