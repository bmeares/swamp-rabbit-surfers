"""Children's Museum of the Upstate (the former county library). After a street photo of 2017 (Commons): a long
buff-brick upper floor with one ribbon of windows, held over a porch by fat pale columns, a red beam line, a
railing with coloured bars, a totem of bright cubes on the lawn."""
import math

import shapely
import shapely.affinity

from kit import BRICK, LAMP, OFFICE, PAINT, SHOP, WINDOW, Hole, mix, rod, seed_of, window

BUFF, FRAME, RED, NAVY = "c9ab80", "3a4250", "c8432f", "2c3a5c"
PLAY = ["d9503a", "eaa636", "7fa24c", "3f8f96", "85578f"]
FRONT = 15.2          # the upper floor stands this far out over the porch
DROP = ()


def tiles(m, f, a, b, y, h, z, n=2, key=""):
    """A chequered strip of glazed tiles in the five play colours between buff ones."""
    size = h / n
    k = max(1, round((b - a) / size))
    w = (b - a) / k
    for i in range(k):
        for j in range(n):
            if (i + j) % 2:
                continue
            c = PLAY[(i // 2 + j * 3 + int(seed_of(key, i // 2) * 2)) % 5]
            f.panel(a + i * w + .02, a + (i + 1) * w - .02, y + j * size + .02, y + (j + 1) * size - .02, z, .035, c, bevel=.03)


def upper(m, f, key, name=False):
    """The buff upper floor: brick, ribbon of glass, brick, a thin dark coping."""
    w = f.width
    n = max(4, round(w / 2.9))
    e = .35
    strip = Hole(e, w - e, 6.5, 7.72)
    f.shades = [(10.95, .5, .12)]
    f.wall(4.86, 6.5, [], BUFF, BRICK)
    f.wall(6.5, 7.72, [strip], BUFF, BRICK)
    f.wall(7.72, 11., [], BUFF, BRICK)
    f.moulding(0., w, [(0., 4.42), (.10, 4.42), (.14, 4.48), (.14, 4.80), (.08, 4.88), (0., 4.88)], RED, crease=30.)
    f.reveal(strip, .28, FRAME, sill=True)
    for i in range(n):
        a, b = e + (w - 2 * e) * i / n, e + (w - 2 * e) * (i + 1) / n
        room = f.room("ribbon", key, i // 2, lit=.4)
        f.sheet(a, b, 6.5, 7.72, .04 if m.low else -.28, "6d8790", WINDOW, room, uv=((.1, .45), (.45, .45), (.45, .1), (.1, .1)))
        if not m.low:
            f.post(min(max(a, e + .06), w - e - .06), .13, 6.5, 7.72, -.28, -.16, FRAME)
            f.post((a + b) / 2, .06, 6.5, 7.72, -.28, -.2, FRAME)
    f.ledge(0., w, 6.32, 6.52, .10, "e7d3ae")
    f.ledge(0., w, 7.70, 7.86, .08, "e7d3ae")
    f.coping(0., w, 11., FRAME, thick=.4, over=.10, h=.16)
    f.parapet_back(0., w, 10.5, 11., BUFF, thick=.4)


def draw(m):
    m.paving(-27, 27, -21, 23, keep=shapely.box(-22, -17, 22, 16))
    # upper floor, all round
    fronts = [m.front(-22, FRONT, 22, FRONT, key="u0", mitre=(1., 1.)), m.front(22, FRONT, 22, -17, key="u1", mitre=(1., 1.)),
              m.front(22, -17, -22, -17, key="u2", mitre=(1., 1.)), m.front(-22, -17, -22, FRONT, key="u3", mitre=(1., 1.))]
    for i, f in enumerate(fronts):
        upper(m, f, i)
    m.deck(-21.7, 21.7, -16.7, FRONT - .3, 10.6)
    for x, d, w, p in ((-12, -9, 6.4, 4.2), (12, -9, 6.4, 4.2)):
        m.unit(x, d, w, p, 10.6, 1.75, "light")
    m.unit(0, -11, 4.2, 2.6, 10.6, 1.5)
    m.unit(5.2, -11.4, 2.2, 2.2, 10.6, 1.3)
    m.area(shapely.box(-22, 13, 22, FRONT), 4.44, "eedfc0", light=.72, up=False)       # ceiling of the porch
    # ground floor behind the porch
    f = m.front(-22, 13, 22, 13, key="porch", ground=1.5)
    w = f.width
    mid = w / 2
    holes = [Hole(mid - 6.4, mid + 6.4, 1.5, 4.2, deep=True)]
    for s in (-1, 1):
        for x in (9.6, 14.1, 18.6):
            holes.append(Hole(mid + s * x - 1.95, mid + s * x + 1.95, 2.0, 4.1))
    f.shades = [(4.5, 1.4, .30)]
    f.wall(1.3, 4.5, holes, BUFF, BRICK)
    f.reveal(holes[0], .3, FRAME)
    f.sheet(holes[0].a, holes[0].b, 1.5, 4.2, .02 if m.low else -.3, FRAME)
    if not m.low:
        for k, c in zip((-2, -1, 0, 1, 2), (PLAY[3], PLAY[2], PLAY[1], PLAY[0], PLAY[4])):
            x = mid + k * 2.5
            f.door(x, 2.1, 1.52, 2.1, -.26, c, leaves=2, key=k)
            f.sheet(x - 1.05, x + 1.05, 3.68, 4.1, -.26, "dusk", SHOP, .1 if k in (-1, 0, 2) else .3, uv=((.05, .5), (.6, .5), (.6, .08), (.05, .08)))
    for i, h in enumerate(holes[1:]):
        window(f, h, kind=SHOP, across=3, up=1, frame=FRAME, depth=.26, room=.12 + .13 * i, sill="trim")
    # the other three sides
    for k, (x0, d0, x1, d1, n) in enumerate(((22, 13, 22, -17, 6), (22, -17, -22, -17, 9), (-22, -17, -22, 13, 6))):
        f = m.front(x0, d0, x1, d1, key=f"g{k}", mitre=(0. if k == 0 else 1., 0. if k == 2 else 1.))
        w = f.width
        step = w / n
        hs = [Hole((i + .5) * step - 1.75, (i + .5) * step + 1.75, 1.05, 3.75) for i in range(n)]
        f.shades = [(4.4, .7, .24)]
        f.wall(0., 4.5, hs, BUFF, BRICK)
        f.moulding(0., w, [(0., 0.), (.09, 0.), (.09, .5), (.04, .58), (0., .58)], "stone")
        for i, h in enumerate(hs):
            window(f, h, kind="mixed", across=3, up=2, frame=FRAME, depth=.3, sill="trim", lit=.5)
            f.ledge(h.a - .12, h.b + .12, h.h, h.h + .26, .13, PLAY[(i + k) % 5])
    # porch: floor, wall with the chequered tiles, columns, steps, ramp
    m.flat(-22, 24.4 - 48.8 + 46.4, 13, 16, 1.5, "dcc7a4")
    m.flat(-24.4, -22, 13, 16, 1.5, "dcc7a4")
    for x0, x1 in ((-22., -6.), (6., 22.)):
        f = m.front(x0, 16, x1, 16, key=f"wall{x0}", mitre=(0., 0.))
        f.sheet(0., f.width, 0., 1.4, 0., BUFF, BRICK)
        f.moulding(0., f.width, [(0., 1.34), (.08, 1.36), (.12, 1.44), (.08, 1.52), (-.3, 1.52)], "trim", crease=60.)
        if not m.low:
            tiles(m, f, .4, f.width - .4, .3, 1.0, .0, 2, key=x0)
    for q in ((22., 16., 22., 13.), (-24.4, 13., -24.4, 16.)):
        g = m.front(*q, key="end")
        g.sheet(0., g.width, 0., 1.5, 0., BUFF, BRICK)
    m.steps(-6, 6, 16, 1.5, 5.5, 10)
    for s in (-1, 1):
        m.cheek(s * 6.22, .4, 16, 1.5, 5.5, colour="stone")
    r = m.at()
    r.poly(((-24.4, 0., 22.), (-22., 0., 22.), (-22., 1.5, 16.), (-24.4, 1.5, 16.)), "dcc7a4", light=1.02, mapping=[(.5, .5)] * 4)
    for x, s in ((-22., 1), (-24.4, -1)):
        p = ((x, 0., 22.), (x, 0., 16.), (x, 1.5, 16.))
        r.poly(p if s > 0 else p[::-1], BUFF, light=.9)
    bars = ["bronze", "bronze", "c8432f", "bronze", "bronze", "3f8f96", "bronze", "eaa636"]
    m.rail([(-22, 1.5, 15.86), (-6.1, 1.5, 15.86)], fill=bars, pitch=.3)
    m.rail([(6.1, 1.5, 15.86), (21.9, 1.5, 15.86), (21.9, 1.5, 13.1)], fill=bars, pitch=.3)
    m.rail([(-24.3, 1.5, 13.1), (-24.3, 1.5, 16), (-24.3, 0., 21.9)], fill=bars, pitch=.3)
    m.rail([(-22.1, 1.5, 16), (-22.1, 0., 21.9)], fill=bars, pitch=.3)
    for x in (-1.6, 1.6):
        m.rail([(x, 1.5, 16.1), (x, 0., 21.4)], pitch=1.4)
    for x in (-20, -14, -8, 8, 14, 20):
        m.lathe(x, 14.55, [(.50, 1.5), (.50, 1.66), (.42, 1.76), (.40, 1.9), (.40, 4.1), (.50, 4.26), (.50, 4.44)], "f0e2c6", 18)
    if not m.low:
        for x in (-17, -11, -5, 0, 5, 11, 17):
            m.lathe(x, 14.2, [(0., 4.36), (.2, 4.36), (.2, 4.44)], "lamp", 12, kind=LAMP)
    # the name, at the right end of the upper floor as in life
    f = fronts[0]
    m.words(f, "The Children’s Museum", 29.6, 9.05, .02, .98, NAVY, deep=.09, side="7f8aa0", weight=760)
    m.words(f, "OF THE UPSTATE", 33.2, 8.18, .02, .5, NAVY, deep=.06, side="7f8aa0")
    x, y = 41.0, 9.25          # a paper pinwheel
    if not m.low:
        for i in range(5):
            a = math.tau * i / 5 + .3
            q = lambda r, t: (x + r * math.cos(t), y + r * math.sin(t))  # noqa: E731
            p0, p1, p2 = (x, y), q(1.15, a), q(.80, a + .95)
            f.poly(((*p0, .14), (*p1, .22), (*p2, .12)), PLAY[i], mapping=[(.5, .5)] * 3)
            f.poly(((*p0, .15), (*p1, .24), (*q(.62, a - .05), .16)), mix(PLAY[i], "eggplant", .3), mapping=[(.5, .5)] * 3)
        b = m.at(-22 + x, FRONT)
        m_ring = [(.17 * math.cos(math.tau * k / 10), .17 * math.sin(math.tau * k / 10)) for k in range(10)]
        b.poly([(px, y + py, .28) for px, py in m_ring], "fff3d6", light=1.05)
    # totem of cubes on its plinth
    g = m.at(17, 18)
    for q in m.box(15, 19, 16.5, 19.5, key="plinth"):
        q.moulding(0., q.width, [(0., 0.), (0., .36), (-.05, .42), (-.4, .42)], "stone", crease=30.)
    m.flat(15.3, 18.7, 16.8, 19.2, .415, "stone")
    y = .42
    for i, (c, s, t) in enumerate((("d9503a", 1.24, .1), ("3f8f96", 1.12, .55), ("eaa636", 1.2, .2), ("7fa24c", 1.02, .8), ("85578f", .86, .35))):
        for k in range(4):
            a = t + k * math.pi / 2
            h = s / 2
            q = m.front(17 + h * (math.sin(a) - math.cos(a)), 18 + h * (math.cos(a) + math.sin(a)), 17 + h * (math.sin(a) + math.cos(a)), 18 + h * (math.cos(a) - math.sin(a)),
                        key=f"cube{i}{k}", ground=-9.)
            e = .07 if not m.low else 0.
            q.moulding(e, s - e, [(-e, y), (0., y + e), (0., y + s - e), (-e, y + s)], c, crease=60., caps=False) if not m.low else q.sheet(0., s, y, y + s, 0., c)
            if m.low:
                continue
            q.poly(((s - e, y + e, 0.), (s, y + e, -e), (s, y + s - e, -e), (s - e, y + s - e, 0.)), c, light=1.06, mapping=[(.5, .5)] * 4)
            cx, cy = s / 2, y + s / 2         # a plain shape on each side: ring, square, bar
            if (i + k) % 3 == 0:
                q.ring(cx, cy, .16, .30, .012, "f6e6c4", 14)
            elif (i + k) % 3 == 1:
                q.panel(cx - .24, cx + .24, cy - .24, cy + .24, 0., .03, "f6e6c4", bevel=.03)
            else:
                q.ring(cx, cy, 0., .27, .012, "f6e6c4", 14)
        for top in (y, y + s):
            m.area(shapely.affinity.rotate(shapely.box(17 - s / 2 + .06, 18 - s / 2 + .06, 17 + s / 2 - .06, 18 + s / 2 - .06), -math.degrees(t) + 90), top, c, up=top > y)
        y += s
    for s in (-1, 1):
        m.bed(s * 11.2, 18.4, 8.2, 2.3, key="porch", blooms=("poppy", "yellow", "petal", "violet"))
    m.bed(-17.6, 19.9, 6.2, 2.2, key="ramp", blooms=("poppy", "yellow", "petal", "violet"))
    m.colliders = {}
    m.solid("building-colonly", shapely.box(-22, -17, 22, 13), 0., 11.)
    m.solid("upper-colonly", shapely.box(-22, 13, 22, FRONT), 4.45, 11.)
