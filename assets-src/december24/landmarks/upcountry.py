"""Upcountry History Museum. After two photos (SC Picture Project, The Clio): plain red brick under a wide
barrel roof, a pale blue-grey glass link with the door, and to its right the clock tower that recalls the
old City Hall. The model before this one had the tower left of the door and a flat roof."""
import math

import numpy as np
import shapely

from kit import BRICK, CLOCK, FLUTE, LAMP, OFFICE, PAINT, SHOP, WINDOW, Hole, arc, mix, rod, window

BRICKS, DARK, PANEL, FRAME, TRIM = "87483c", "6c372f", "a3b1b4", "384852", "ead9ba"
X0, X1, D0, D1 = -20., 20., -17., 13.
LINK = (-3.5, 7.5)
TOWER = (7.5, 15.5, 5.5, 14.5)
EAVE, TOP = 9.0, 12.6
DROP = ()


def roof(x):
    """Height of the barrel roof."""
    w, r = (X1 - X0) / 2, TOP - EAVE
    big = (w * w + r * r) / (2 * r)
    return EAVE + r - big + math.sqrt(big * big - x * x)


def curved(m, f, x_of, holes, a=0., b=None, cap=True):
    """A brick wall whose top follows the roof."""
    b = f.width if b is None else b
    f.wall(0., 8.6, holes, BRICKS, BRICK, x0=a, x1=b)
    n = max(2, round((b - a) / (5. if m.low else 1.6)))
    xs = [a + (b - a) * i / n for i in range(n + 1)]
    h = [roof(x_of(x)) + .45 for x in xs]
    for (p, y0), (q, y1) in zip(zip(xs, h), zip(xs[1:], h[1:])):
        f.poly(((p, 8.6, 0.), (q, 8.6, 0.), (q, y1, 0.), (p, y0, 0.)), BRICKS, BRICK, mapping=[(f.u(p), .5), (f.u(q), .5), (f.u(q), .5), (f.u(p), .5)])
        # a dark coping with a shadow line, and a brick belt below it
        for lo, hi, o, c in ((0., .22, .16, "slate"), (-1.3, -1.02, .09, DARK)) if cap else ():
            if m.low and o < .1:
                continue
            f.poly(((p, y0 + lo, o), (q, y1 + lo, o), (q, y1 + hi, o), (p, y0 + hi, o)), c, mapping=[(.5, .5)] * 4)
            f.poly(((p, y0 + hi, o), (q, y1 + hi, o), (q, y1 + hi, -.45 if o > .1 else 0.), (p, y0 + hi, -.45 if o > .1 else 0.)), c, light=1.08, mapping=[(.5, .5)] * 4)
            f.poly(((p, y0 + lo, 0.), (q, y1 + lo, 0.), (q, y1 + lo, o), (p, y0 + lo, o)), c, light=.6, mapping=[(.5, .5)] * 4)
        if cap and not m.low:
            f.poly(((q, y1 - .5, -.45), (p, y0 - .5, -.45), (p, y0 + .22, -.45), (q, y1 + .22, -.45)), DARK, light=.85, mapping=[(.5, .5)] * 4)


def plinth(f, a=0., b=None):
    f.moulding(a, f.width if b is None else b, [(0., 0.), (.10, 0.), (.10, .62), (.04, .72), (0., .72)], "stone")


def big_arch(m, f, h):
    window(f, h, across=3, up=4, frame=FRAME, depth=.36, border=.12, bars=.07, lit=.6)
    f.arch_band(h, .34, .09, mix(BRICKS, "clay", .55), key=False)
    f.sill(h.a - .22, h.b + .22, h.y + .02, .2, TRIM, back=-.3, h=.24)


def tower(m):
    x0, x1, d0, d1 = TOWER
    for i, f in enumerate(m.box(x0, x1, d0, d1, key="tower")):
        w = f.width
        c = w / 2
        big = Hole(c - 1.75, c + 1.75, 3.9, 7.7, rise=1.75, deep=True)
        door = Hole(c - 1.75, c + 1.75, .72, 3.2)
        holes = [big, door] if i in (0, 1) else []
        slots = [Hole(c + s * 1.15 - .5, c + s * 1.15 + .5, 10.0, 13.3) for s in (-1, 1)]
        f.shades = [(18.5, 1.2, .3), (14.1, .5, .16)]
        f.wall(0., 14.2, holes + slots, BRICKS, BRICK)
        f.wall(14.2, 18.6, [], mix(BRICKS, "rust", .3), BRICK)
        plinth(f)
        if holes:
            big_arch(m, f, big)
            window(f, door, kind=SHOP, across=3, up=2, frame=FRAME, depth=.3, sill=TRIM, room=.2)
            f.ledge(door.a - .2, door.b + .2, 3.2, 3.5, .10, mix(BRICKS, "clay", .5))
        for h in slots:         # tall louvres in cream surrounds
            f.reveal(h, .16, TRIM, sill=True)
            f.sheet(h.a, h.b, h.y, h.h, .02 if m.low else -.16, "d9c7a6", FLUTE, uv=((0., .5), (0., .5), (17., .5), (17., .5)))
            f.ledge(h.a - .14, h.b + .14, h.y - .2, h.y + .02, .13, TRIM)
            f.ledge(h.a - .14, h.b + .14, h.h, h.h + .2, .10, TRIM)
        f.moulding(0., w, [(0., 14.05), (.14, 14.08), (.18, 14.24), (.34, 14.32), (.36, 14.50), (.28, 14.56), (0., 14.62)], TRIM, crease=45.)
        # clock: a stone ring, the dial that the paint turns with the hour of the game
        y, r = 16.35, 1.32
        k = 12 if m.low else 28
        g = [(math.cos(math.tau * j / k), math.sin(math.tau * j / k)) for j in range(k)]
        for j in range(k):
            (a, b), (p, q) = g[j], g[(j + 1) % k]
            o = .16
            f.poly(((c, y, o - .05), (c + a * r, y + b * r, o - .05), (c + p * r, y + q * r, o - .05)), "fff3dc", CLOCK,
                   mapping=((.5, .5), (.5 + a * .5, .5 - b * .5), (.5 + p * .5, .5 - q * .5)), light=1.)
            if m.low:
                continue
            R = r + .24
            f.poly(((c + a * r, y + b * r, o), (c + a * R, y + b * R, o), (c + p * R, y + q * R, o), (c + p * r, y + q * r, o)), TRIM, mapping=[(.5, .5)] * 4)
            f.poly(((c + a * R, y + b * R, o), (c + a * R, y + b * R, 0.), (c + p * R, y + q * R, 0.), (c + p * R, y + q * R, o)), TRIM, light=.8, mapping=[(.5, .5)] * 4)
        f.moulding(0., w, [(0., 17.98), (.10, 18.02), (.12, 18.24), (0., 18.26)], TRIM, crease=20.)
        f.dentils(.12, w - .12, 18.28, 18.78, .02, .42, TRIM, pitch=.62)
        f.moulding(0., w, [(0., 18.76), (.46, 18.80), (.62, 18.92), (.74, 18.96), (.76, 19.10), (.70, 19.14), (0., 19.14)], TRIM, crease=40.)
    e = .86
    g = m.at()
    a, b, c, d = x0 - e, x1 + e, d0 - e, d1 + e
    mx, md = (a + b) / 2, (c + d) / 2
    ring = [(a, d), (b, d), (b, c), (a, c)]
    for p, q in zip(ring, ring[1:] + ring[:1]):
        g.poly(((p[0], 19.12, p[1]), (q[0], 19.12, q[1]), (q[0], 19.2, q[1]), (p[0], 19.2, p[1])), "slate", mapping=[(.5, .5)] * 4)
        g.poly(((p[0], 19.2, p[1]), (q[0], 19.2, q[1]), (mx, 19.575, md)), mix("slate", "sage", .18))


def link(m):
    """The glass and metal bay between the brick halves, with the entrance."""
    x0, x1 = LINK
    f = m.front(x0, 15.1, x1, 15.1, key="link", mitre=(0., 0.))
    w = f.width
    mid = w / 2
    gate = Hole(mid - 3.1, mid + 3.1, 0., 3.35, deep=True)
    lights = [Hole(.55 + i * (w - 1.1) / 5 + .1, .55 + (i + 1) * (w - 1.1) / 5 - .1, 6.1, 7.15) for i in range(5)]
    f.shades = [(7.6, .5, .2)]
    f.wall(0., 7.6, [gate] + lights, PANEL)
    if not m.low:
        for y in (3.7, 5.95):
            f.sheet(0., w, y - .025, y + .025, .012, mix(PANEL, "navy", .4))
        for i in range(1, 6):
            x = w * i / 6
            for lo, hi in ((3.4, 6.1), (7.15, 7.6)):
                f.sheet(x - .02, x + .02, lo, hi, .012, mix(PANEL, "navy", .4))
    for h in lights:
        window(f, h, across=1, up=1, frame=FRAME, depth=.2, lit=.8, glass="7fa0a6")
    # deep glazed porch
    f.reveal(gate, .9, PANEL)
    f.sheet(gate.a, gate.b, 0., 3.35, .02 if m.low else -.9, FRAME)
    if not m.low:
        for x in (mid - 1.95, mid, mid + 1.95):
            f.door(x, 1.78, .02, 2.35, -.86, "56707c", leaves=2, key=x)
            f.sheet(x - .87, x + .87, 2.46, 3.22, -.86, "dusk", SHOP, .12, uv=((.05, .55), (.6, .55), (.6, .02), (.05, .02)))
        f.flat = Hole.__init__ and f.flat
    # a gently curved canopy on two posts
    g = m.at((x0 + x1) / 2, 15.1)
    n = 4 if m.low else 14
    cv = lambda x: 4.05 - .55 * (x / 4.6) ** 2  # noqa: E731
    for i in range(n):
        a, b = -4.6 + 9.2 * i / n, -4.6 + 9.2 * (i + 1) / n
        ya, yb, o = cv(a), cv(b), 2.45
        g.poly(((a, ya - .22, o), (b, yb - .22, o), (b, yb, o), (a, ya, o)), FRAME, mapping=[(.5, .5)] * 4)
        g.poly(((a, ya - .15, o + .012), (b, yb - .15, o + .012), (b, yb - .07, o + .012), (a, ya - .07, o + .012)), "brass", mapping=[(.5, .5)] * 4)
        g.poly(((a, ya, o), (b, yb, o), (b, yb, 0.), (a, ya, 0.)), "7f9298", light=1.05, mapping=[(.5, .5)] * 4)
        g.poly(((a, ya - .22, 0.), (b, yb - .22, 0.), (b, yb - .22, o), (a, ya - .22, o)), "f1e2c4", light=.8, mapping=[(.5, .5)] * 4)
    if not m.low:
        for x in (-3.0, 0., 3.0):
            m.lathe(2 + x, 16.4, [(0., cv(x) - .27), (.16, cv(x) - .27), (.16, cv(x) - .22)], "lamp", 10, kind=LAMP)
    f.fascia(mid - 4.2, mid + 4.2, 4.42, 5.80, "3a3140", z=.03, dz=.1, line="brass")
    m.words(f, "UPCOUNTRY", mid, 5.02, .14, .5, "f6ead0", font="serif", deep=.05, side="brass")
    m.words(f, "HISTORY MUSEUM", mid, 4.60, .14, .25, "f6ead0")
    f.moulding(0., w, [(0., 7.4), (.16, 7.46), (.22, 7.6), (.22, 7.76), (.14, 7.8), (-.4, 7.8)], TRIM, crease=40.)
    m.flat(x0, x1, 12.6, 15.1, 7.79, "tin")
    for s, x in ((-1, x0),):
        q = m.front(x, 13., x, 15.1, key="linkside")
        q.sheet(0., q.width, 0., 7.6, 0., PANEL)


def draw(m):
    m.paving(-25, 25, -21, 23, keep=shapely.box(X0, D0, X1, D1))
    left = [Hole(5.6, 9.6, .72, 3.2), Hole(6.1, 9.1, 4.3, 7.9, rise=1.5, deep=True)]
    f = m.front(X0, D1, LINK[0], D1, key="west", mitre=(1., 0.))
    curved(m, f, lambda x: X0 + x, left)
    plinth(f)
    big_arch(m, f, left[1])
    window(f, left[0], kind=SHOP, across=3, up=2, frame=FRAME, depth=.3, sill=TRIM, room=.24)
    f.ledge(left[0].a - .2, left[0].b + .2, 3.2, 3.5, .10, mix(BRICKS, "clay", .5))
    for a, b in ((1.4, 4.4), (11.2, 14.6)):        # blind brick panels keep the wide wall quiet but not empty
        f.panel(a, b, 1.5, 7.2, 0., -.10 if m.low else .06, mix(BRICKS, "clay", .42), bevel=.06, kind=BRICK)
    f = m.front(TOWER[1], D1, X1, D1, key="east", mitre=(0., 1.))
    curved(m, f, lambda x: TOWER[1] + x, [])
    plinth(f)
    f.panel(.9, 3.6, 1.5, 7.0, 0., .06, mix(BRICKS, "clay", .42), bevel=.06, kind=BRICK)
    # what of the front shows above the link and beside the tower
    f = m.front(LINK[0], D1, TOWER[0], D1, key="over")
    n = 3 if m.low else 6
    for i in range(n):
        a, b = f.width * i / n, f.width * (i + 1) / n
        ya, yb = roof(LINK[0] + a) + .45, roof(LINK[0] + b) + .45
        f.poly(((a, 7.6, 0.), (b, 7.6, 0.), (b, yb, 0.), (a, ya, 0.)), BRICKS, BRICK, mapping=[(.5, .5)] * 4)
        f.poly(((a, ya, .16), (b, yb, .16), (b, yb + .22, .16), (a, ya + .22, .16)), "slate", mapping=[(.5, .5)] * 4)
        f.poly(((a, ya + .22, .16), (b, yb + .22, .16), (b, yb + .22, -.45), (a, ya + .22, -.45)), "slate", light=1.08, mapping=[(.5, .5)] * 4)
    # long sides and back: arched windows between brick piers, as before
    for f, n, side in ((m.front(X1, D1, X1, D0, key="right", mitre=(1., 1.)), 5, 1), (m.front(X1, D0, X0, D0, key="back", mitre=(1., 1.)), 7, 0),
                       (m.front(X0, D0, X0, D1, key="left", mitre=(1., 1.)), 5, 1)):
        w = f.width
        step = w / n
        low = [Hole((i + .5) * step - 1.4, (i + .5) * step + 1.4, .95, 3.2) for i in range(n)]
        high = [Hole((i + .5) * step - 1.4, (i + .5) * step + 1.4, 4.2, 7.7, rise=1.4, deep=True) for i in range(n)]
        if side:
            f.shades = [(8.9, 1., .28)]
            f.wall(0., EAVE, low + high, BRICKS, BRICK)
            f.moulding(0., w, [(0., 8.42), (.10, 8.46), (.14, 8.62), (.34, 8.80), (.42, 8.84), (.44, 9.04), (.36, 9.12), (0., 9.14)], TRIM, crease=45.)
        else:
            curved(m, f, lambda x: X1 - x, low + high)
        plinth(f)
        for h in high:
            big_arch(m, f, h)
        for h in low:
            window(f, h, kind="mixed", across=2, up=2, frame=FRAME, depth=.3, sill=TRIM, lit=.5)
            f.ledge(h.a - .16, h.b + .16, h.h, h.h + .24, .08, mix(BRICKS, "clay", .5))
        if not m.low:
            for i in range(n + 1):
                x = min(max(i * step, .32), w - .32)
                f.block(x - .3, x + .3, .7, 8.1, 0., .14, mix(BRICKS, "wine", .25), BRICK)
                f.ledge(x - .36, x + .36, 8.1, 8.34, .22, TRIM)
    # barrel roof with standing seams
    g = m.at()
    n = 8 if m.low else 26
    xs = [X0 + (X1 - X0) * i / n for i in range(n + 1)]
    tin = mix("tin", "sage", .35)
    for i in range(n):
        a, b = xs[i], xs[i + 1]
        na, nb = [(math.sin(x / 60.), math.cos(x / 60.), 0.) for x in (a, b)]
        g.poly(((a, roof(a), D1 - .4), (b, roof(b), D1 - .4), (b, roof(b), D0 + .4), (a, roof(a), D0 + .4)), tin, normals=(na, nb, nb, na), mapping=[(.5, .5)] * 4)
        if i and not m.low:
            y = roof(a) + .05
            g.poly(((a - .05, y, D1 - .4), (a + .05, y, D1 - .4), (a + .05, y, D0 + .4), (a - .05, y, D0 + .4)), tin, light=1.16, mapping=[(.5, .5)] * 4)
    for x, d in ((-11, -8), (3, -8)):
        m.unit(x, d, 6, 4, roof(x) - .1, .95, "light")
    link(m)
    tower(m)
    for x in (-5, 9):
        for d in (18, 22):
            m.lamp(x, d)
    m.bed(-13.0, 15.0, 11.0, 2.1, key="w", blooms=("yellow", "poppy", "petal"))
    m.bed(13.6, 16.6, 6.8, 2.0, key="e", blooms=("yellow", "poppy", "petal"))
    for s in (-1, 1):
        m.bed(s * 18.2, 20.4, 7.6, 2.0, key="walk", blooms=("poppy", "yellow", "petal"))
    # colliders: walls and barrel roof as drawn
    m.colliders = {}
    line = [(x, roof(x) + .2) for x in np.linspace(X0, X1, 17)]
    tris = []
    for (a, ya), (b, yb) in zip(line, line[1:]):
        tris += [[(a, ya, D0), (a, ya, D1), (b, yb, D1)], [(a, ya, D0), (b, yb, D1), (b, yb, D0)]]
        for d in (D0, D1):
            tris += [[(a, 0., d), (b, 0., d), (b, yb, d)], [(a, 0., d), (b, yb, d), (a, ya, d)]]
    for x in (X0, X1):
        y = roof(x) + .2
        tris += [[(x, 0., D0), (x, 0., D1), (x, y, D1)], [(x, 0., D0), (x, y, D1), (x, y, D0)]]
    m.soup("building-colonly", tris)
    x0, x1, d0, d1 = TOWER
    m.solid("tower-colonly", shapely.box(x0, d0, x1, d1), 0., 19.2)
