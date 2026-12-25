"""Greenville Downtown Airport. After a photo of the field from the ramp (Bennett's archive, looked at only):
the terminal is white and stepped, with a slanted glass room, a navy pylon and the tower on its right
shoulder; the hangars are white ribbed steel with grey sliding doors and round green awnings.
The game hangs the name boards itself (game/world/airport.gd): the portal and the gables leave room."""
import math

import shapely

from kit import LAMP, PAINT, SHOP, WINDOW, Hole, mix, rod, seed_of, window

WHITE, WARM, NAVY, FRAME, GREEN, DOOR = "f0e8d8", "ddd2bd", "2c4668", "3b4a58", "2f6b50", "a9b8b9"
FLOOR = .15


def ribbon(m, f, a, b, y, h, n, lit=.6, depth=.3, kind="mixed"):
    """A long dark window with white wall above and below."""
    for i in range(n):
        p, q = a + (b - a) * i / n, a + (b - a) * (i + 1) / n
        k = SHOP if kind == "mixed" and i % 3 == 0 else WINDOW
        room = f.room("rib", i, round(y, 1), lit=lit)
        uv = ((0., 1.), (1., 1.), (1., 0.), (0., 0.)) if k == SHOP else ((.1, .45), (.45, .45), (.45, .1), (.1, .1))
        f.sheet(p, q, y, h, .04 if m.low else -depth, "dusk" if k == SHOP else "4d6470", k, room, uv=uv)
    hole = Hole(a, b, y, h)
    f.reveal(hole, depth, mix(WHITE, "eggplant", .22), sill=True)
    f.bars(hole, depth, n, 1, FRAME, width=.1, border=.09)
    return hole


def white_wall(m, f, y0, y1, spans, edge=.55, out=.28, colour=WHITE):
    """Smooth white wall, ribbon windows, and the thick rounded roof edge that ties the steps together."""
    holes = [Hole(a, b, y, h) for a, b, y, h, _ in spans]
    f.shades = [(y1 - edge, .7, .22)]
    f.wall(y0, y1 - edge, holes, colour)
    for a, b, y, h, n in spans:
        ribbon(m, f, a, b, y, h, n)
        f.ledge(a - .1, b + .1, y - .14, y + .02, .12, "trim")
    r = .1
    f.moulding(0., f.width, [(0., y1 - edge), (out - .04, y1 - edge), (out, y1 - edge + .05), (out, y1 - r), (out - r, y1), (-.4, y1), (-.4, y1 - .35)], "f8f0de", crease=50., caps=False)


def slope(m, x0, x1, d0, y0, d1, y1, n):
    """The slanted glass room: white ribs over warm glass, from (d0, y0) up to (d1, y1)."""
    f = m.at()
    for i in range(n):
        a, b = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
        f.poly(((a, y0, d0), (b, y0, d0), (b, y1, d1), (a, y1, d1)), "6d8890", WINDOW, f.room("sun", i, lit=.8), mapping=((.1, .45), (.45, .45), (.45, .1), (.1, .1)))
    if not m.low:
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            rod(f, (x, y0, d0), (x, y1, d1), .11, "f8f0de", 4)
        for t in (0., .5, 1.):
            y, d = y0 + (y1 - y0) * t, d0 + (d1 - d0) * t
            rod(f, (x0, y, d), (x1, y, d), .1, "f8f0de", 4)
    for x, s in ((x0, -1), (x1, 1)):
        p = ((x, y0, d1), (x, y0, d0), (x, y1, d1))
        f.poly(p if s < 0 else (p[0], p[2], p[1]), WHITE, light=.92)


def cab(m, x, d):
    """The tower's glass room: eight sides that lean outwards, a walkway, aerials and the red beacon."""
    f = m.at(x, d)
    turn = math.pi / 8

    def ring(r):
        return [(r * math.sin(turn + math.tau * i / 8), r * math.cos(turn + math.tau * i / 8)) for i in range(8)]

    def band(r0, y0, r1, y1, colour, kind=PAINT, light=1.):
        for i, (a, b, c, e) in enumerate(zip(ring(r0), ring(r0)[1:] + ring(r0)[:1], ring(r1)[1:] + ring(r1)[:1], ring(r1))):
            u = ((.1, .45), (.45, .45), (.45, .1), (.1, .1)) if kind == WINDOW else [(.5, .5)] * 4
            f.poly(((a[0], y0, a[1]), (b[0], y0, b[1]), (c[0], y1, c[1]), (e[0], y1, e[1])), colour, kind, .2 + .5 * (i % 2), light, u)
    band(2.75, 10.6, 2.75, 11.35, WHITE)
    band(2.75, 11.35, 3.15, 13.0, "3f5866", WINDOW)
    band(3.2, 12.9, 3.55, 13.05, "f8f0de", light=.7)
    band(3.55, 13.05, 3.55, 13.6, "f8f0de")
    band(3.55, 13.6, 3.35, 13.68, "f8f0de", light=1.05)
    f.poly([(p[0], 13.68, p[1]) for p in ring(3.35)], "cfc3ae")
    if m.low:
        return
    for a, b in zip(ring(2.78), ring(3.18)):
        rod(f, (a[0], 11.35, a[1]), (b[0], 13.0, b[1]), .075, "f8f0de", 5)
    band(2.8, 11.28, 2.8, 11.4, "trim")
    ps = ring(3.2)
    for a, b in zip(ps, ps[1:] + ps[:1]):       # rail on the roof
        rod(f, (a[0], 14.4, a[1]), (b[0], 14.4, b[1]), .035, "steel", 4)
        rod(f, (a[0], 13.68, a[1]), (a[0], 14.4, a[1]), .035, "steel", 4)
    m.lathe(x, d, [(.55, 13.6), (.55, 14.3), (.45, 14.4), (0., 14.4)], WARM, 12)
    rod(f, (0., 14.4, 0.), (0., 15.3, 0.), .06, "steel", 5)
    m.lathe(x, d, [(.0, 15.2), (.24, 15.3), (.30, 15.52), (.2, 15.75), (0., 15.82)], "e2573f", 10, kind=LAMP, light=.9)
    for i, (px, pd, h) in enumerate(((-2., 1.2, 16.4), (2.1, .8, 15.9), (-1.5, -1.8, 15.7), (1.7, -1.7, 16.3))):
        rod(f, (px, 13.6, pd), (px, h, pd), .04, "trim", 4)
        rod(f, (px - .3, h - .5, pd), (px + .3, h - .5, pd), .025, "trim", 4)


def slab(m, x, d):
    """The ground at .15: warm slabs with a rounded kerb."""
    m.flat(-x, x, -d, d, FLOOR - .014, mix("e3d3b7", "recess", .28))
    m.paving(-x, x, -d, d, y=FLOOR, border="c3a586", slab=3.2)
    for f in m.box(-x, x, -d, d, key="kerb"):
        f.sheet(0., f.width, 0., FLOOR, 0., "c9b395")


def terminal(m):
    slab(m, 19., 13.)
    # ground floor
    front, right, back, left = m.box(-17., 17., -8., 8., key="base", ground=FLOOR)
    white_wall(m, front, FLOOR, 4.35, [(1.2, 10.4, 1.0, 3.1, 6), (24.9, 32.8, 1.0, 3.1, 5)])
    white_wall(m, right, FLOOR, 4.35, [(1.4, 14.6, 1.0, 3.1, 8)])
    white_wall(m, left, FLOOR, 4.35, [(1.4, 14.6, 1.0, 3.1, 8)])
    white_wall(m, back, FLOOR, 4.35, [(2., 14., 1.0, 3.1, 7), (20., 32., 1.0, 3.1, 7)])
    if not m.low:
        back.door(17., 2.2, FLOOR, 2.5, .03, NAVY, leaves=2)
        back.awning(15.4, 18.6, 3.3, GREEN, kind="dome", second=GREEN, out=1.2, drop=.75, stripe=4.)
        for f in (front, right, back, left):
            f.moulding(0., f.width, [(0., FLOOR), (.07, FLOOR), (.07, .5), (0., .56)], "b9ab96")
    m.deck(-16.7, 16.7, -7.7, 7.7, 4.14, "d6c8b0")
    # the entrance: a white portal, with room for the game's name board on its brow
    p = m.front(-5.6, 9.04, 5.6, 9.04, key="portal", ground=FLOOR)
    gate = Hole(1.0, 10.2, FLOOR, 3.12, deep=True)
    p.shades = [(3.15, .5, .1)]
    p.wall(FLOOR, 5.05, [gate], "f6eedd")
    p.reveal(gate, 1.04, WHITE)
    p.coping(0., p.width, 5.05, "trim", thick=1.0, over=.07, h=.14)
    for x, a, b in ((-5.6, 7.9, 9.04), (5.6, 9.04, 7.9)):
        s = m.front(x, a, x, b, key="portalside", ground=FLOOR)
        s.sheet(0., s.width, FLOOR, 5.05, 0., "f6eedd")
    if m.low:
        p.sheet(1., 10.2, FLOOR, 3.1, .02, "dusk", SHOP, .1, uv=((0., 1.), (1., 1.), (1., 0.), (0., 0.)))
    else:
        g = m.front(-4.6, 8.05, 4.6, 8.05, key="doors", ground=FLOOR)
        g.sheet(0., 9.2, FLOOR, 3.12, 0., FRAME)
        for i, x in enumerate((1.25, 7.95)):
            g.sheet(x - 1.1, x + 1.1, .55, 2.95, .03, "dusk", SHOP, .12 + .1 * i, uv=((0., 1.), (1., 1.), (1., 0.), (0., 0.)))
        for x in (3.5, 5.7):
            g.door(x, 2.0, FLOOR + .01, 2.3, .03, NAVY, leaves=2, key=x)
            g.sheet(x - .95, x + .95, 2.56, 2.98, .03, "dusk", WINDOW, .1, uv=((.1, .45), (.45, .45), (.45, .1), (.1, .1)))
        for x in (2.2, 4.6, 7.):
            m.lathe(x - 4.6, 8.55, [(0., 3.08), (.15, 3.08), (.15, 3.13)], "lamp", 10, kind=LAMP)
    # the slanted glass room on the left
    slope(m, -15.4, -7.2, 7.4, 4.3, 3.0, 7.25, 7)
    # upper floor, two steps
    fr, ri, ba, le = m.box(-12., 3.4, -7., 3., key="up1", ground=4.2)
    white_wall(m, fr, 4.1, 7.35, [(5.6, 14.6, 5.1, 6.5, 5)], edge=.5)
    white_wall(m, le, 4.1, 7.35, [(1.2, 8.8, 5.1, 6.5, 4)], edge=.5)
    white_wall(m, ba, 4.1, 7.35, [(1.2, 14.2, 5.1, 6.5, 7)], edge=.5)
    m.deck(-11.7, 3.4, -6.7, 2.7, 7.2, "d6c8b0")
    fr, ri, ba, le = m.box(3.4, 12., -7., 3., key="up2", ground=4.2)
    white_wall(m, fr, 4.1, 7.75, [(1.1, 7.5, 5.0, 6.7, 4)], edge=.6)
    white_wall(m, ri, 4.1, 7.75, [(1.2, 8.8, 5.0, 6.7, 5)], edge=.6)
    white_wall(m, ba, 4.1, 7.75, [(1.1, 7.5, 5.0, 6.7, 4)], edge=.6)
    le.sheet(0., 10., 7.2, 7.75, 0., WHITE)
    m.flat(3.6, 11.8, -6.8, 2.8, 7.6, "d6c8b0")
    m.unit(-7.5, -3.5, 3.2, 2.2, 7.2, 1.1)
    m.unit(-1.5, -4, 4.4, 2.2, 7.2, .85, "light")
    # tower
    x0, x1, d0, d1 = 4.2, 11.5, -5.6, 1.7
    for i, f in enumerate(m.box(x0, x1, d0, d1, key="tower", ground=-9.)):
        w = f.width
        spots = [(1.1, 2.4, 8.5, 9.5, 1), (4.5, 6.2, 8.5, 9.5, 2)] if i % 2 == 0 else [(2.6, 4.7, 8.5, 9.5, 2)]
        f.shades = [(10.3, .9, .25)]
        f.wall(7.6, 10.3, [Hole(a, b, y, h) for a, b, y, h, _ in spots], WHITE)
        for a, b, y, h, n in spots:
            ribbon(m, f, a, b, y, h, n, kind="plain", depth=.2)
        if not m.low:           # shutter lines in the plaster
            f.sheet(0., w, 9.86, 9.9, .006, WARM)
            f.sheet(0., w, 8.16, 8.2, .006, WARM)
        f.moulding(0., w, [(0., 10.2), (.3, 10.32), (.42, 10.36), (.42, 10.6), (0., 10.62)], "f8f0de", crease=30.)
        if not m.low:
            n = 6
            for k in range(n + 1):
                rod(f, (w * k / n, 10.6, .34), (w * k / n, 11.3, .34), .03, "steel", 4)
            rod(f, (-.34, 11.3, .34), (w + .34, 11.3, .34), .04, "trim", 4)
            rod(f, (-.34, 10.95, .34), (w + .34, 10.95, .34), .025, "steel", 4)
    m.flat(x0 - .3, x1 + .3, d0 - .3, d1 + .3, 10.61, "d6c8b0")
    cab(m, (x0 + x1) / 2, (d0 + d1) / 2)
    # the navy pylon with a pair of wings
    a, b = 2.5, 3.6
    for i, f in enumerate(m.box(a, b, 2.4, 4.8, key="pylon", ground=FLOOR)):
        f.sheet(0., f.width, 4.1, 10.2, 0., NAVY)
        f.moulding(0., f.width, [(0., 10.1), (.08, 10.14), (.08, 10.32), (0., 10.36)], "brass", crease=20.)
        if not m.low:
            k_ = f.width / 2.3
            c, y = f.width / 2, 8.9
            for s in (-1, 1):
                for k in range(3):
                    q = [(c + s * k_ * .16, y + .12 - k * .16, .012), (c + s * k_ * (.95 - .2 * k), y + .34 - k * .2, .012), (c + s * k_ * (.8 - .2 * k), y + .16 - k * .2, .012), (c + s * k_ * .16, y - .0 - k * .16, .012)]
                    f.poly(q if s < 0 else q[::-1], "f6cf5c", mapping=[(.5, .5)] * 4)
            f.poly([(c + .17 * math.cos(math.tau * k / 10), y + .17 * math.sin(math.tau * k / 10), .02) for k in range(10)], "f7e8cb")
            f.sheet(.18, f.width - .18, 4.6, 8., .01, mix(NAVY, "teal", .25))
    m.flat(a, b, 2.4, 4.8, 10.36, NAVY)
    # life on the roof terrace and along the walk
    if not m.low:
        t = m.at()
        m.rail(((12.6, 4.14, 7.5), (16.5, 4.14, 7.5), (16.5, 4.14, -7.5), (12.6, 4.14, -7.5)), colour="steel", top="trim", pitch=1.3)
        for x, d, c in ((14.4, 4.6, "coral_cloth"), (14.4, -.6, "teal_cloth")):
            rod(t, (x, 4.14, d), (x, 6.6, d), .04, "trim", 5)
            for i in range(8):
                a, b = math.tau * i / 8, math.tau * (i + 1) / 8
                q = [(x + 1.5 * math.cos(v), 6.05, d + 1.5 * math.sin(v)) for v in (a, b)]
                t.poly((q[0], (x, 6.62, d), q[1]), c if i % 2 else "cream_cloth")
            m.lathe(x, d, [(.08, 4.14), (.08, 4.85), (.7, 4.87), (.7, 4.95), (0., 4.95)], "cedar", 10)
    m.bed(-11.2, 9.6, 9.6, 1.7, key="l", blooms=("yellow", "petal", "poppy"), lush=.8)
    m.bed(12.6, 10.0, 7.2, 1.7, key="r", blooms=("yellow", "petal", "poppy"), lush=.8)
    if not m.low:
        for x in (-16.4, 16.4, -6.6, 7.4):
            m.lamp(x, 11.8, 1.15)
        for x in (-9., 11.4):
            m.at(x, 11.0, base=FLOOR).block(-1., 1., .52, .6, -.24, .24, "cedar")
            for s in (-.75, .75):
                m.at(x, 11.0, base=FLOOR).block(s - .06, s + .06, FLOOR, .52, -.2, .2, NAVY, over=False, under=False)
    m.solid("terminal_tower-colonly", shapely.box(x0, d0, x1, d1), 7.55, 13.4)


def ribs(f, pts, colour, width, light=1.):
    """Painted steel on a wall that starts at x = 0: flat, with raised seams you can count from the bike."""
    f.poly(pts, colour, light=light, mapping=[(.5, .5)] * len(pts))
    if f.low:
        return
    (x0, y0, z), (x1, _, _) = pts[0], pts[1]
    n = round((x1 - x0) / 1.25)
    lit = light if isinstance(light, float) else light[0]
    for i in range(1, n):
        x = x0 + (x1 - x0) * i / n
        if len(pts) == 3:       # a gable: up to its slope
            top = y0 + (pts[2][1] - y0) * (1 - abs(2 * i / n - 1))
        else:
            top = pts[2][1]
        f.poly(((x - .035, y0, z + .05), (x + .035, y0, z + .05), (x + .035, top, z + .05), (x - .035, top, z + .05)), colour, light=1.1 * lit, mapping=[(.5, .5)] * 4)
        for q, r in ((x + .1, .84), (x - .035, .9)):
            f.poly(((q - .065 if r < .9 else q - .02, y0, z + .012), (q, y0, z + .012), (q, top, z + .012), (q - .065 if r < .9 else q - .02, top, z + .012)), colour, light=r * lit, mapping=[(.5, .5)] * 4)


def hangar(m, W, D, eave, ridge, bays):
    """An open steel hangar: half width, half depth, heights."""
    big = W > 15
    ax, ad = (20.5, 19.) if big else (12.5, 12.)
    f = m.at()
    # floor: pale concrete in fields with a yellow line to the parking spot
    m.flat(-ax, ax, -ad, ad, FLOOR - .012, "b9ad9b")
    n = (1, 1) if m.low else (round(ax / 2.6), round(ad / 2.6))
    for i in range(n[0]):
        for j in range(n[1]):
            a, b, c, d = -ax + 2 * ax * i / n[0], -ax + 2 * ax * (i + 1) / n[0], -ad + 2 * ad * j / n[1], -ad + 2 * ad * (j + 1) / n[1]
            m.flat(a + .02, b - .02, c + .02, d - .02, FLOOR, "d3c7b2", .96 + .06 * seed_of(m.name, i, j))
    for g in m.box(-ax, ax, -ad, ad, key="kerb"):
        g.sheet(0., g.width, 0., FLOOR, 0., "b9a98f")
    if not m.low:
        m.flat(-.09, .09, -D * .3, ad - .1, FLOOR + .008, "e3b23c")
        m.flat(-1.6, 1.6, -D * .3 - .18, -D * .3, FLOOR + .008, "e3b23c")
    top = lambda x: eave + (ridge - eave) * (1 - abs(x) / W)  # noqa: E731
    # side walls outside and inside
    for s in (-1, 1):
        g = m.front(s * W, -D if s < 0 else D, s * W, D if s < 0 else -D, key=f"side{s}", ground=FLOOR)
        w = g.width
        g.shades = [(eave, .8, .2)]
        ribs(g, ((0., FLOOR, 0.), (w, FLOOR, 0.), (w, eave, 0.), (0., eave, 0.)), WHITE, w)
        g.moulding(0., w, [(0., FLOOR), (.08, FLOOR), (.08, .85), (0., .93)], DOOR)
        g.moulding(0., w, [(0., eave - .1), (.22, eave - .1), (.26, eave + .02), (.22, eave + .12), (0., eave + .12)], "f8f0de", crease=30.)
        for i in range(bays):
            c = w * (i + .5) / bays
            if i == bays // 2:      # a door under a round green awning, as on the field
                g.sheet(c - 1.6, c + 1.6, FLOOR, 2.9, .03, "f8f0de")
                g.door(c, 2.4, FLOOR, 2.3, .05, GREEN, leaves=2, key=c)
                g.awning(c - 1.9, c + 1.9, 3.35, GREEN, kind="dome", second=GREEN, out=1.35, drop=.9, stripe=5.)
            else:
                g.pane(c - 1.35, c + 1.35, 2.5, 3.9, .03, "4d6470", WINDOW, g.room("h", i, lit=.5), uv=((.1, .45), (.45, .45), (.45, .1), (.1, .1)))
                if not m.low:
                    for y in (2.44, 3.88):
                        g.block(c - 1.45, c + 1.45, y, y + .12, 0., .08, "f8f0de")
                    for x in (-1.4, 0., 1.4):
                        g.block(c + x - .05, c + x + .05, 2.5, 3.9, 0., .07, "f8f0de")
        # inside: turn the wall round
        q = m.front(s * (W - .12), D if s < 0 else -D, s * (W - .12), -D if s < 0 else D, key=f"in{s}", ground=FLOOR)
        ribs(q, ((0., FLOOR, 0.), (w, FLOOR, 0.), (w, eave, 0.), (0., eave, 0.)), "f1e7d2", w, light=(.98, .98, .9, .9))
        q.sheet(0., w, FLOOR, 1.25, .02, DOOR, light=.85)
        if not m.low:
            for i in range(bays):
                c = w * (i + .5) / bays
                q.sheet(c - 1.35, c + 1.35, 2.5, 3.9, .03, "cfdad2", light=1.02)
                q.sheet(c - .04, c + .04, 2.5, 3.9, .04, WARM)
    # back wall, both sides, with the gable
    for sign, key in ((1, "back"), (-1, "inner")):
        g = m.front(W if sign > 0 else -W, -D if sign > 0 else -D + .12, -W if sign > 0 else W, -D if sign > 0 else -D + .12, key=key, ground=FLOOR)
        c = WHITE if sign > 0 else "f1e7d2"
        l = 1. if sign > 0 else .95
        ribs(g, ((0., FLOOR, 0.), (2 * W, FLOOR, 0.), (2 * W, eave, 0.), (0., eave, 0.)), c, 2 * W, l)
        ribs(g, ((0., eave, 0.), (2 * W, eave, 0.), (W, ridge, 0.)), c, 2 * W, l)
        if sign > 0:
            g.moulding(0., 2 * W, [(0., FLOOR), (.08, FLOOR), (.08, .85), (0., .93)], DOOR)
            continue
        g.sheet(0., 2 * W, FLOOR, 1.25, .02, DOOR, light=.85)
        for i in range(4 if big else 3):    # light panels high on the back wall
            n_ = 4 if big else 3
            x = 2 * W * (i + .5) / n_
            g.pane(x - W * .17, x + W * .17, eave - 2.5, eave - .9, .03, "8fa9ab", WINDOW, .2 + .1 * i, uv=((.1, .45), (.45, .45), (.45, .1), (.1, .1)))
            if not m.low:
                for q in (-.17, 0., .17):
                    g.block(x + W * q - .05, x + W * q + .05, eave - 2.5, eave - .9, 0., .07, "f8f0de")
                for y in (eave - 2.55, eave - .95):
                    g.block(x - W * .17 - .05, x + W * .17 + .05, y, y + .1, 0., .08, "f8f0de")
        if not m.low:
            workshop(m, g, W)
    # roof: two ribbed slopes with an overhang, light strips and ridge vents; the underside stays warm
    e, o = .5, .42
    for s in (-1, 1):
        n_ = 1 if m.low else bays * 2
        for j in range(n_):
            a, b = D + o - (2 * D + 2 * o) * j / n_, D + o - (2 * D + 2 * o) * (j + 1) / n_
            light_strip = not m.low and j % 4 == 1
            v = [(0., ridge + .14, a), (s * (W + e), top(W + e) + .14, a), (s * (W + e), top(W + e) + .14, b), (0., ridge + .14, b)]
            v = v if s > 0 else v[::-1]
            f.poly(v, "e4dccb" if j % 2 else "ece4d3", light=1.02, mapping=[(.5, .5)] * 4)
            if light_strip:
                t0, t1 = .22, .72
                q = [(s * W * t0, top(W * t0) + .17, a - .5), (s * W * t1, top(W * t1) + .17, a - .5), (s * W * t1, top(W * t1) + .17, b + .5), (s * W * t0, top(W * t0) + .17, b + .5)]
                f.poly(q if s > 0 else q[::-1], "9fb8b6", WINDOW, .3, mapping=((.1, .45), (.45, .45), (.45, .1), (.1, .1)))
            if j and not m.low:
                rod(f, (0., ridge + .16, a), (s * (W + e), top(W + e) + .16, a), .06, "f8f0de", 4)
        v = [(0., ridge - .02, D + o), (s * (W + e), top(W + e) - .02, D + o), (s * (W + e), top(W + e) - .02, -D - o), (0., ridge - .02, -D - o)]
        f.poly(v[::-1] if s > 0 else v, "f3e9d4", light=.98, mapping=[(.5, .5)] * 4)
        # white edge along gable and eave
        for d, k in ((D + o, 1), (-D - o, -1)):
            v = [(0., ridge - .12, d), (s * (W + e), top(W + e) - .12, d), (s * (W + e), top(W + e) + .2, d), (0., ridge + .2, d)]
            f.poly(v if s * k > 0 else v[::-1], "f8f0de")
        x = s * (W + e)
        v = [(x, top(W + e) - .06, D + o), (x, top(W + e) - .06, -D - o), (x, top(W + e) + .2, -D - o), (x, top(W + e) + .2, D + o)]
        f.poly(v if s > 0 else v[::-1], "f8f0de", light=.9)
    if not m.low:
        rod(f, (0., ridge + .16, D + o), (0., ridge + .16, -D - o), .13, "f8f0de", 6)
        for j in range(2 if not big else 3):
            d = -D * .55 + D * 1.1 * j / (1 if not big else 2)
            m.lathe(0., d, [(.42, ridge), (.42, ridge + .42), (.62, ridge + .5), (.5, ridge + .72), (0., ridge + .8)] if big is False else [(.5, ridge), (.5, ridge + .0), (0., ridge + .02)], WARM, 12)
        # steel frames inside
        for j in range(bays + 1):
            d = -D + .35 + (2 * D - .8) * j / bays
            for s in (-1, 1):
                x = s * (W - .32)
                f.block(x - .13, x + .13, FLOOR, eave - .2, d - .16, d + .16, "8a5a44" if big else "7d8f93", over=False, under=False)
                f.poly(((x, FLOOR, d - .161), (x, eave - .2, d - .161), (x - s * .26, eave - .2, d - .161), (x - s * .26, FLOOR, d - .161))[::s], "7d8f93", light=.8)
                p, q = (s * (W - .3), eave - .25, d), (0., ridge - .3, d)
                rod(f, p, q, .13, "7d8f93", 4)
                rod(f, (s * (W - .3), eave - 1.3, d), (s * (W - 1.8), top(W - 1.8) - .35, d), .08, "7d8f93", 4)
        for x in ((-13., 0., 13.) if big else (-8., 0., 8.)):      # hanging lamps where the game has its lights
            for d in ((9., -9.) if big else (1.,)):
                y = 8.49 if big and x else 10.27 if big else 7.0
                y = min(y, top(x) - .8)
                rod(f, (x, y, d), (x, top(x) - .1, d), .02, "black", 4)
                m.lathe(x, d, [(0., y - .28), (.2, y - .26), (.34, y - .16)], "lamp", 9, kind=LAMP)
                m.lathe(x, d, [(.44, y - .18), (.34, y), (.08, y + .1), (0., y + .1)], GREEN, 9)
    # front: gable board above the opening and the sliding doors pushed aside
    g = m.front(-W, D, W, D, key="front", ground=FLOOR)
    head = eave - (.75 if big else .35)
    ribs(g, ((0., head, .08), (2 * W, head, .08), (2 * W, eave, .08), (0., eave, .08)), WHITE, 2 * W)
    ribs(g, ((0., eave, .08), (2 * W, eave, .08), (W, ridge, .08)), WHITE, 2 * W)
    g.block(0., 2 * W, head - .16, head, -.3, .1, "f8f0de")
    ribs(m.front(W, D - .05, -W, D - .05, key="lintelback"), ((0., head, 0.), (2 * W, head, 0.), (2 * W, eave, 0.), (0., eave, 0.)), "f1e7d2", 2 * W, .75)
    leaf = W * .1
    for s in (-1, 1):
        for i in range(3 if not m.low else 1):
            c = W + s * (W - leaf * (.62 + .42 * i))
            z = .02 + .1 * (2 - i)
            a, b = c - leaf * .62, c + leaf * .62
            if m.low:
                a, b = sorted((W + s * W, W + s * (W - leaf * 2.2)))
            g.block(a, b, FLOOR + .02, head - .05, z - .08, z, mix(DOOR, "navy", .07 * i))
            if not m.low:
                g.sheet(a + .12, b - .12, 1.4, 1.52, z + .01, "f8f0de")
                g.sheet(a + .12, b - .12, head - 1.6, head - 1.48, z + .01, "f8f0de")
                g.pane(a + .22, b - .22, 2.3, 3.3, z + .01, "4d6470", WINDOW, g.room("leaf", s, i, lit=.3), uv=((.1, .45), (.45, .45), (.45, .1), (.1, .1)))
        # striped guard posts at the corners of the opening
        x = s * (W - leaf * 2.6)
        if not m.low:
            for y, c in ((FLOOR, "f6cf5c"), (.5, "2f292b"), (.7, "f6cf5c"), (.9, "2f292b")):
                m.lathe(x, D + .45, [(.12, y), (.12, y + .2 if y > .2 else .5)], c, 8)
            m.lathe(x, D + .45, [(.12, 1.1), (.08, 1.18), (0., 1.2)], "f6cf5c", 8)


def workshop(m, g, W):
    """The back wall of the hangar: bench, tool chests, tires, a ladder, and painted wings."""
    c = W
    for s in (-1, 1):
        x = c + s * W * .52
        g.block(x - 1.9, x + 1.9, .95, 1.06, .1, .85, "cedar")
        for q in (-1.7, 0., 1.7):
            g.block(x + q - .06, x + q + .06, FLOOR, .95, .15, .8, "5e3d2c", over=False, under=False)
        g.sheet(x - 1.8, x + 1.8, 1.25, 2.35, .05, "a5673f", light=.95)
        for i in range(6):
            q = x - 1.5 + i * .6
            g.sheet(q - .05, q + .05, 1.5, 1.95 + .15 * (i % 2), .07, ("trim", "poppy", "yellow")[i % 3])
            g.sheet(q - .11, q + .11, 1.9 + .15 * (i % 2), 2.05 + .15 * (i % 2), .075, "steel")
        k = c + s * W * .22
        g.block(k - .45, k + .45, .3, 1.25, .15, .75, "c0503a")
        for y in (.5, .74, .98):
            g.sheet(k - .38, k + .38, y, y + .03, .76, "f7e8cb")
    for i in range(3):          # tires
        m.lathe(-W + 1.3, -11.0 + 2.4 + i * .0 if W < 15 else -15.2, [(.22, FLOOR + .22 * i), (.42, FLOOR + .22 * i), (.46, FLOOR + .08 + .22 * i), (.42, FLOOR + .2 + .22 * i), (.2, FLOOR + .2 + .22 * i)], "3d3438", 12)
    y = 2.35 if W < 15 else 3.
    r = .5 if W < 15 else .75
    for s in (-1, 1):
        for k in range(4):
            q = [(c + s * r * .8, y + r * (.5 - .3 * k), .05), (c + s * r * (4.4 - .8 * k), y + r * (1.0 - .42 * k), .05), (c + s * r * (4. - .8 * k), y + r * (.66 - .42 * k), .05), (c + s * r * .8, y + r * (.26 - .3 * k), .05)]
            g.poly(q if s < 0 else q[::-1], ("e0a45c", NAVY)[k % 2], mapping=[(.5, .5)] * 4)
    for q, col, z in ((r, NAVY, .06), (r * .82, "f7e8cb", .07), (r * .5, "c0503a", .08)):
        g.poly([(c + q * math.cos(math.tau * i / 16), y + q * math.sin(math.tau * i / 16), z) for i in range(16)], col)


def draw(m):
    if m.name == "kgmu_terminal":
        terminal(m)
    elif m.name == "kgmu_hangar":
        hangar(m, 12., 11., 6.05, 8.36, 4)
    else:
        hangar(m, 20., 18., 7.95, 10.65, 5)


MOVED = {"kgmu_terminal": {"light": (7.85, 14.46, -1.95)}}
