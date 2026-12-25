"""Sigal Music Museum: the old bottling works on Buncombe Street. After the museum's own night photo: dark
red-brown brick, a wide hipped roof on curved cream brackets, dark windows, white rain pipes, a plum sign."""
import math

import shapely

from kit import BRICK, LAMP, PAINT, SHOP, Hole, mix, rod, window

BRICKS, WOOD, PLUM, ROOF = "85483b", "f0dfc0", "57254a", "66616b"


def piano(m, f, x0, x1, y, z):
    """A keyboard in relief: ivory keys, black keys in twos and threes."""
    n = 21
    w = (x1 - x0) / n
    for i in range(n):
        a = x0 + i * w
        f.moulding(a + .012, a + w - .012, [(z, y), (z + .10, y), (z + .13, y + .03), (z + .10, y + .34), (z, y + .34)], "f6ead0", caps=False, crease=60.)
    for i in range(n - 1):
        if i % 7 in (0, 1, 3, 4, 5):
            a = x0 + (i + 1) * w
            f.block(a - w * .28, a + w * .28, y + .12, y + .35, z + .08, z + .19, "black", under=True)


def wall(m, f, n, door=False):
    w = f.width
    step = (w - 1.6) / n
    xs = [.8 + (i + .5) * step for i in range(n)]
    low, high = [], []
    for i, x in enumerate(xs):
        if not (door and i == n // 2):
            low.append(Hole(x - .84, x + .84, 1.02, 3.22))
        high.append(Hole(x - .84, x + .84, 4.62, 6.72))
    mid = w / 2
    gate = Hole(mid - 1.3, mid + 1.3, .3, 3.3, deep=True)
    f.shades = [(7.3, 2.1, .34)]
    f.wall(0., 3.95, low + ([gate] if door else []), BRICKS, BRICK)
    f.wall(3.95, 7.6, high, BRICKS, BRICK)
    f.moulding(0., w, [(0., 0.), (.12, 0.), (.12, .56), (.05, .66), (0., .66)], "stone")
    f.ledge(0., w, 3.72, 3.95, .13, "stone")
    for i, h in enumerate(low + high):
        window(f, h, kind="mixed", across=2, up=2, frame="black", depth=.24, border=.10, lit=.5, reveal=mix(BRICKS, "eggplant", .35), sill="stone")
        # a flat brick arch with a stone key
        f.panel(h.a - .16, h.b + .16, h.h + .02, h.h + .30, 0., .045, mix(BRICKS, "clay", .5), bevel=.03)
        f.ledge(h.x - .14, h.x + .14, h.h - .02, h.h + .36, .11, "stone")
    # paired curved brackets that carry the roof
    if not m.low:
        for i in range(n + 1):
            x = min(max(.8 + i * step, .42), w - .42)
            f.panel(x - .17, x + .17, 5.62, 7.3, 0., .10, WOOD, bevel=.04)
            r = 1.02
            pts = [(.10 + r * (1. - math.cos(t * math.pi / 16)), 6.0 + 1.18 * math.sin(t * math.pi / 16)) for t in range(9)]
            for (o0, y0), (o1, y1) in zip(pts, pts[1:]):
                a, b = x - .10, x + .10
                f.poly(((a, y0, o0 + .1), (b, y0, o0 + .1), (b, y1 - .02, o1 + .1), (a, y1 - .02, o1 + .1)), WOOD, light=.95)
                for s, q in ((-1, a), (1, b)):
                    p = ((q, y0, o0 - .06), (q, y0, o0 + .1), (q, y1 - .02, o1 + .1), (q, y1 + .12, o1 - .06))
                    f.poly(p if s < 0 else p[::-1], WOOD, light=.84)
            f.block(x - .12, x + .12, 7.2, 7.42, 0., 1.12, WOOD)
        for s in (-1, 1):
            x = .28 if s < 0 else w - .28
            f.pipe(x, .5, 7.35, "f6ead0", r=.065)
    return xs, gate


def draw(m):
    m.paving(-16.5, 16.5, -12.5, 12.5, keep=shapely.box(-12.5, -10, 12.5, 6))
    front, right, back, left = m.box(-12.5, 12.5, -10, 6, key="wall")
    xs, gate = wall(m, front, 7, door=True)
    for f, n in ((right, 4), (back, 7), (left, 4)):
        wall(m, f, n)
    # hipped roof: soffit, gutter, four warm slate planes with a soft ridge
    e, y0 = 1.15, 7.52
    X, D0, D1 = 12.5 + e, -10 - e, 6 + e
    m.area(shapely.box(-X, D0, X, D1).difference(shapely.box(-12.4, -9.9, 12.4, 5.9)), 7.42, WOOD, light=.72, up=False)
    for f in m.box(-X, X, D0, D1, key="eave"):
        f.moulding(0., f.width, [(-.06, 7.42), (.0, 7.42), (.0, 7.62), (.10, 7.70), (.14, 7.86), (.06, 7.95), (-.2, 7.95)], WOOD, crease=30.)
    g = m.at()
    q = [(-X, D1), (X, D1), (X, D0), (-X, D0)]
    ridge = [(-5., -2.), (5., -2.)]
    planes = [(q[0], q[1], ridge[1], ridge[0]), (q[1], q[2], ridge[1], None), (q[2], q[3], ridge[0], ridge[1]), (q[3], q[0], ridge[0], None)]
    rows = 1 if m.low else 7
    for k, (a, b, c, dd) in enumerate(planes):
        dd = dd or c
        for i in range(rows):
            t, u = i / rows, (i + 1) / rows
            lerp = lambda p, r, v: (p[0] + (r[0] - p[0]) * v, p[1] + (r[1] - p[1]) * v)  # noqa: E731
            a0, b0, b1, a1 = lerp(a, dd, t), lerp(b, c, t), lerp(b, c, u), lerp(a, dd, u)
            h0, h1 = 7.95 + 1.30 * t, 7.95 + 1.30 * u
            up = 0. if m.low or not i else .045
            pts = [(a0[0], h0 + up, a0[1]), (b0[0], h0 + up, b0[1]), (b1[0], h1, b1[1]), (a1[0], h1, a1[1])]
            if math.dist(a1, b1) < .01:
                pts = pts[:3]
            g.poly(pts, mix(ROOF, "mauve", .10 + .12 * (i % 2)), light=(.93, .93, 1.05, 1.05)[:len(pts)], mapping=[(.5, .5)] * len(pts))
            if up:
                g.poly([(a0[0], h0 - .002, a0[1]), (b0[0], h0 - .002, b0[1]), (b0[0], h0 + up, b0[1]), (a0[0], h0 + up, a0[1])], ROOF, light=.7, mapping=[(.5, .5)] * 4)
    for p, r in zip(q, (ridge[0], ridge[1], ridge[1], ridge[0])):
        rod(g, (p[0], 7.97, p[1]), (r[0], 9.24, r[1]), .09, "slate", 6)
    rod(g, (-5., 9.23, -2.), (5., 9.23, -2.), .05, "slate", 6)

    # the way in: steps, a ramp, a plum door under a keyboard
    f = front
    mid = 12.5
    m.flat(-2.2, 2.2, 6., 8., .45, "sand")
    h = m.at(0, 8)
    m.steps(-2.2, 2.2, 8., .45, 1.2, 3)
    s = m.at()
    s.poly(((-2.2, 0., 8.), (-2.2, .45, 8.), (-2.2, .45, 6.), (-2.2, 0., 6.)), "stone", light=.88, mapping=[(.5, .5)] * 4)
    # ramp down to the right, along the wall
    s.poly(((2.2, .45, 7.8), (7., 0.01, 7.8), (7., 0.01, 6.4), (2.2, .45, 6.4)), "sand", light=1.02, mapping=[(.5, .5)] * 4)
    s.poly(((2.2, 0., 7.8), (7., 0., 7.8), (2.2, .45, 7.8)), "stone", light=.9)
    m.rail([(2.3, .45, 7.72), (6.9, .02, 7.72)])
    m.rail([(-2.1, .45, 6.2), (-2.1, .45, 7.95)])
    f.reveal(gate, .5, WOOD, sill=False)
    f.sheet(gate.a, gate.b, .45, 3.3, -.5, PLUM, light=.8)
    f.door(mid, 2.1, .45, 2.2, -.47, "7a3a66", leaves=2, key="main")
    f.sheet(gate.a + .2, gate.b - .2, 2.76, 3.2, -.46, "dusk", SHOP, .2, uv=((.1, .4), (.4, .4), (.4, .1), (.1, .1)))
    for a in (gate.a - .3, gate.b + .02):
        f.panel(a, a + .28, .45, 3.42, 0., .14, WOOD, bevel=.05)
    f.block(gate.a - .5, gate.b + .5, 3.36, 3.52, 0., 1.0, WOOD)
    f.moulding(gate.a - .62, gate.b + .62, [(0., 3.5), (1.05, 3.5), (1.16, 3.58), (1.16, 3.68), (1.05, 3.72), (0., 3.86)], "slate", crease=30.)
    if not m.low:
        piano(m, f, gate.a - .5, gate.b + .5, 3.86, .02)
    for x in (gate.a - .72, gate.b + .72):
        f.lantern(x, 2.2, 1.3)
    f.fascia(mid - 3.3, mid + 3.3, 4.02 + .22, 4.58 + .52, PLUM, z=.03, line="brass", dz=.12)
    # words sit on the board between the floors
    m.words(f, "Sigal", mid, 4.47, .165, .44, "f6ead0", font="serif", deep=.05, side="brass")
    for f2 in (left, right):
        x = f2.width / 2
        f2.panel(x - 5.4, x + 5.4, 3.32, 4.42, .02, .12, PLUM, bevel=.05)
        f2.sheet(x - 5.25, x + 5.25, 3.42, 3.46, .148, "brass")
        f2.sheet(x - 5.25, x + 5.25, 4.28, 4.32, .148, "brass")
        m.words(f2, "SIGAL MUSIC MUSEUM", x, 3.64, .145, .46, "f6ead0", deep=.05, side="brass", font="serif", width=9.4)
    # monument at the corner
    for turn in (0., math.pi):
        b = m.at(-10.05, 10.67, turn)
        b.mitre = (0., 0.)
        b.moulding(-2.3, 2.3, [(.30, 0.), (.34, .04), (.34, .24), (.26, .30), (.26, 2.44), (.20, 2.55), (0., 2.59)], "f3e7cf", crease=30.)
        b.poly(((-2.3, .62, .275), (2.42, .62, .275), (2.42, 2.12, .275), (-2.3, 1.72, .275)), PLUM, mapping=[(.5, .5)] * 4)
        m.words(b, "SIGAL", .55, 1.17, .28, .42, "f6ead0", font="serif", deep=.03, side="brass")
        m.words(b, "MUSIC MUSEUM", .55, .76, .28, .25, "f6ead0")
        if not m.low:
            for i in range(9):          # a sound wave
                x, k = -1.86 + i * .13, .1 + .32 * abs(math.cos(i * 1.3))
                b.sheet(x - .03, x + .03, 1.2 - k, 1.2 + k, .28, "brass", LAMP)
    m.bed(-9.4, 8.45, 5.4, 2.1, key="a", blooms=("violet", "pink", "petal"))
    m.bed(9.2, 9.6, 6.0, 2.0, key="b", blooms=("violet", "pink", "petal"))
    if not m.low:
        for s in (-1, 1):
            for d in (-7, 2, 10):
                m.lamp(s * 14.3, d)
