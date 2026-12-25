"""Hampton Station: cotton warehouses of about 1919, now food, climbing and breweries by the trail. Long low
brick halls in equal bays with fire walls through the roof, the name painted large on the end wall, a covered
loading dock, wood siding and glass roll-up doors between the old steel windows. The water tower is a part
of its own: the game puts it on its real spot."""
import math

from kit import BRICK, FLUTE, LAMP, PAINT, SHOP, WINDOW, Hole, mix, rod, seed_of, window

BRICKS, DARK, STEEL, CEDAR = "95523f", "74402f", "35504d", "a8714a"
FLOOR = .85
WALL = 5.62
RUST, RUST2 = "a05a3e", "7d4636"
DOORS = ("3f8580", "c0603f", "dca03a", "33586a")


def boards(f, a, b, y, h, z, colour, pitch=.24):
    n = (b - a) / pitch
    f.sheet(a, b, y, h, z, colour, FLUTE, uv=((0., .5), (n, .5), (n, .5), (0., .5)))


def bay(m, f, x0, x1, kinds, base, i, awning=False):
    """One bay of a hall between two fire walls. kinds: what fills its two halves."""
    w = x1 - x0
    tint = mix(BRICKS, ("rust", "umber", "clay")[i % 3], .10 + .16 * seed_of("bay", f.key, i))
    holes = []
    for k, kind in enumerate(kinds):
        c = x0 + w * (.27 + .46 * k)
        half = {"steel": 1.75, "roll": 2.25, "wood": 2.05, "slide": 1.6, "": 0.}[kind]
        if kind:
            holes.append((kind, Hole(c - half, c + half, base + (1.0 if kind == "steel" else 0.), base + (3.75 if base else 4.3) if kind == "steel" else base + 3.45, deep=kind != "steel")))
    f.wall(base - (.05 if base else 0.), WALL, [h for _, h in holes], tint, BRICK, x0=x0, x1=x1)
    for kind, h in holes:
        key = (f.key, i, kind, round(h.a, 1))
        if kind == "steel":
            window(f, h, kind="mixed", across=3, up=3, frame=STEEL, depth=.2, border=.07, bars=.045, sill="stone", lit=.4)
            f.ledge(h.a - .16, h.b + .16, h.h, h.h + .26, .06, DARK)
        elif kind == "roll":        # a glass door on tracks, warm rooms behind it
            window(f, h, kind=SHOP, across=4, up=4, frame=STEEL, depth=.32, border=.12, bars=.07, room=.15 + .3 * seed_of(*key))
            f.block(h.a - .12, h.b + .12, h.h, h.h + .34, 0., .12, STEEL)
            if awning:
                f.awning(h.a - .35, h.b + .35, h.h + .75, ("teal_cloth", "coral_cloth", "mustard_cloth")[i % 3], out=1.5, drop=.7, stripe=.62)
        elif kind == "wood":        # cedar boards with a pair of doors
            f.reveal(h, .22, CEDAR)
            if m.low:
                f.sheet(h.a, h.b, h.y, h.h, .02, CEDAR)
                continue
            boards(f, h.a, h.b, h.y, h.h, -.22, CEDAR)
            f.door(h.x, 1.9, h.y, 2.4, -.17, DOORS[i % 4], key=str(key), leaves=2)
            f.sheet(h.a + .3, h.b - .3, h.y + 2.62, h.h - .22, -.18, "dusk", WINDOW, f.room(*key, lit=.8), uv=((.1, .45), (.45, .45), (.45, .1), (.1, .1)))
            f.bars(Hole(h.a + .3, h.b - .3, h.y + 2.62, h.h - .22), .18, 4, 1, STEEL, border=.07)
            f.block(h.a, h.b, h.h - .12, h.h + .2, -.2, .10, DARK)
        elif kind == "slide":       # the old warehouse door on its rail, pushed half open and glazed
            f.reveal(h, .3, "recess")
            f.sheet(h.a, h.b, h.y, h.h, .02 if m.low else -.3, "dusk", SHOP, .3, uv=((0., 1.), (1., 1.), (1., 0.), (0., 0.)))
            if m.low:
                continue
            c = DOORS[(i + 1) % 4]
            a, b = h.b - .35, h.b + 2.5
            boards(f, a, b, h.y + .06, h.h + .1, .17, c, .3)
            f.sheet(a, a + .02, h.y + .06, h.h + .1, .17, c)
            for y in (h.y + .06, h.y + 1.65, h.h - .12):
                f.block(a, b, y, y + .2, .1, .22, mix(c, "trim", .22))
            for p in (a, b - .2):
                f.block(p, p + .2, h.y + .06, h.h + .1, .1, .22, mix(c, "trim", .22))
            f.block(h.a - .1, b + .15, h.h + .16, h.h + .26, .05, .24, "black")


def wall(m, f, n, kinds, base=0., awning=False, lamps=False):
    """A long side: n bays between piers, a corbelled top and a stone coping."""
    w = f.width
    f.shades = [(5.35, .8, .24)]
    for i in range(n):
        x0, x1 = w * i / n, w * (i + 1) / n
        bay(m, f, x0, x1, kinds[i % len(kinds)], base, i, awning)
        if lamps and i % 2 == 0:
            f.gooseneck(x0 + (x1 - x0) / 2, 4.75, out=.8)
    f.moulding(0., w, [(0., 5.18), (.09, 5.24), (.09, 5.40), (.18, 5.46), (.18, WALL), (0., WALL)], DARK, crease=20.)
    f.wall(WALL, 6.0, [], mix(BRICKS, DARK, .3), BRICK)
    f.coping(0., w, 6.0, "stone", thick=.42, over=.12, h=.14)
    if not base:
        f.moulding(0., w, [(0., 0.), (.07, 0.), (.07, .42), (0., .5)], "stone")
    if m.low:
        return
    for i in range(n + 1):          # the fire walls show as piers and rise above the parapet
        x = min(max(w * i / n, .36), w - .36)
        f.post(x, .72, base, 5.95, 0., .24, BRICKS, BRICK)
        f.block(x - .5, x + .5, 5.95, 6.5, -.5, .30, BRICKS, BRICK)
        f.block(x - .58, x + .58, 6.5, 6.64, -.58, .38, "stone")


def roof(m, x0, x1, d0, d1, n):
    """White shallow bays between brick fire walls, skylights and machines."""
    g = m.at()
    for i in range(n):
        a, b = d1 + (d0 - d1) * i / n, d1 + (d0 - d1) * (i + 1) / n
        k = .97 + .06 * seed_of("roof", x0, i)
        g.poly(((x0, 5.5, a), (x1, 5.5, a), (x1, 5.82, b), (x0, 5.82, b)), "e3d8c4", light=k)
        if m.low:
            continue
        if i:
            g.block(x0 + .3, x1 - .3, 5.4, 6.3, a - .2, a + .2, BRICKS)
            g.block(x0 + .3, x1 - .3, 6.3, 6.42, a - .28, a + .28, "stone", under=False)
        if i % 4 == 1:
            m.unit((x0 + x1) / 2 - 6, (a + b) / 2, 7.5, 3.2, 5.55, 1.0, "light")
        elif i % 4 == 3:
            m.unit((x0 + x1) / 2 + 7, (a + b) / 2, 2.6, 2., 5.6, 1.1)


def emblem(m, f, c, y, r):
    """A painted roundel with the water tower."""
    n = 12 if m.low else 28
    for i in range(n):
        a, b = math.tau * i / n, math.tau * (i + 1) / n
        for q, col, z in ((r, "trim", .02), (r * .9, "33586a", .027)):
            f.poly(((c, y, z), (c + q * math.cos(a), y + q * math.sin(a), z), (c + q * math.cos(b), y + q * math.sin(b), z)), col, mapping=[(.5, .5)] * 3)
    z = .036

    def p(pts, col):
        f.poly([(c + x * r, y + v * r, z) for x, v in pts], col, mapping=[(.5, .5)] * len(pts))
    p([(-.86, -.28), (-.52, -.12), (0., -.2), (.5, -.08), (.86, -.26), (.6, -.64), (0., -.88), (-.6, -.64)], "7ba255")
    p([(-.27, .16), (.27, .16), (.27, .5), (-.27, .5)], "e0a45c")
    p([(-.33, .5), (.33, .5), (0., .72)], "c0603f")
    p([(-.2, .06), (.2, .06), (.27, .16), (-.27, .16)], "c0603f")
    for s in (-1, 1):
        q = [(s * .2, .06), (s * .25, .06), (s * .36, -.52), (s * .3, -.52)]
        p(q[::-s], "trim")
    p([(-.03, .06), (.03, .06), (.03, -.52), (-.03, -.52)], "trim")
    p([(-.27, -.22), (.27, -.22), (.27, -.17), (-.27, -.17)], "trim")


def name_wall(m, f):
    """The end wall towards the drive: the name in worn white paint across the bricks."""
    w = f.width
    f.shades = [(6.0, .8, .2)]
    f.wall(0., WALL, [], BRICKS, BRICK)
    # stepped parapet
    for a, b, y in ((0., w, 6.0), (w * .22, w * .78, 6.5), (w * .36, w * .64, 6.95)):
        f.wall(5.6 if y < 6.1 else 5.95, y, [], BRICKS, BRICK, x0=a, x1=b)
        f.coping(a, b, y, "stone", thick=.42, over=.12, h=.14)
        f.parapet_back(a, b, 5.5, y, BRICKS, thick=.42)
    f.moulding(0., w, [(0., 0.), (.07, 0.), (.07, .42), (0., .5)], "stone")
    f.sheet(1.0, w - 1.0, .95, 4.95, .008, mix(BRICKS, "33586a", .72), BRICK)
    for y in (1.05, 4.73):
        f.sheet(1.15, w - 1.15, y, y + .1, .014, "f0dfbf")
    emblem(m, f, 4.3, 2.96, 1.55)
    m.words(f, "HAMPTON", 14.3, 2.12, .016, 1.7, "f3e4c6", width=13.2, weight=800)
    m.words(f, "STATION", 27.2, 2.12, .016, 1.7, "f3e4c6", width=10.6, weight=800)
    if not m.low:
        for i in range(5):
            f.gooseneck(4.3 + (w - 8.6) * i / 4, 5.25, out=.95)
        f.bench(14.5, 1.8)
        f.bench(24., 1.8)
        f.bicycle(19.2, colour="teal_cloth")


def dock(m):
    """The raised loading dock with its long canopy, ramp at the front."""
    x0, x1 = 6.2, 9.
    g = m.front(x0, -80., x0, 70., key="dock")
    g.wall(0., FLOOR - .16, [], "b9a68c")
    g.block(0., 150., FLOOR - .2, FLOOR, -.1, .06, "stone")
    n = 1 if m.low else 50
    for i in range(n):          # planks
        a, b = -80. + 150. * i / n, -80. + 150. * (i + 1) / n
        k = .93 + .12 * seed_of("plank", i)
        m.flat(x0 - .02, 9.8, a, b - (.03 if n > 1 else 0.), FLOOR, "c08f66", k)
    if not m.low:
        m.flat(x0, 9.8, -80., 70., FLOOR - .02, "7d5a45")
        for i in range(25):     # rubber bumpers
            x = 3. + 6. * i
            g.block(x - .22, x + .22, .2, .62, 0., .1, "steel")
    f = m.at()
    # ramp
    f.poly(((x0, 0., 80.), (x1, 0., 80.), (x1, FLOOR, 70.), (x0, FLOOR, 70.)), "stone")
    for x, s in ((x0, -1), (x1, 1)):
        p = ((x, 0., 70.), (x, 0., 80.), (x, FLOOR, 70.))
        f.poly(p if s < 0 else (p[0], p[2], p[1]), "stone", light=.8)
    m.rail(((x1, 0., 80.), (x1, FLOOR, 70.15)), colour=STEEL, top="brass", pitch=1.25)
    if m.low:
        f.poly(((5.7, 4.5, -79.), (5.7, 4.5, 69.), (9.8, 4.8, 69.), (9.8, 4.8, -79.)), "tin")
        f.poly(((5.7, 4.36, 69.), (5.7, 4.36, -79.), (5.7, 4.5, -79.), (5.7, 4.5, 69.)), STEEL)
        return
    for i in range(12):
        d = -73 + 12 * i
        a, b = d - 5.8, d + 5.8
        out = m.front(9.8, a, 9.8, b, key=f"canopy{i}")
        w = out.width
        out.moulding(0., w, [(.0, 4.62), (4.1, 4.34), (4.16, 4.36), (4.16, 4.52), (4.08, 4.56), (0., 4.86)][2:], "tin", crease=20., caps=False)
        out.poly(((0., 4.62, 0.), (w, 4.62, 0.), (w, 4.34, 4.1), (0., 4.34, 4.1)), "d9b98c", FLUTE, light=1.25, mapping=((0., .5), (w / .4, .5), (w / .4, .5), (0., .5)))
        out.sheet(0., w, 4.33, 4.55, 4.17, DOORS[0] if i % 2 == 0 else "33586a")
        for x in (.5, w - .5):
            out.post(x, .2, FLOOR, 4.45, 3.3, 3.5, "8a5a3e")
            out.poly(((x - .07, 3.2, 3.42), (x + .07, 3.2, 3.42), (x + .07, 4.4, 2.2), (x - .07, 4.4, 2.2)), "8a5a3e", light=.9)
            out.poly(((x - .07, 4.4, 2.2), (x - .07, 4.4, 2.36), (x - .07, 3.2, 3.55), (x - .07, 3.2, 3.42)), "8a5a3e", light=.8)
            out.poly(((x + .07, 3.2, 3.42), (x + .07, 3.2, 3.55), (x + .07, 4.4, 2.36), (x + .07, 4.4, 2.2)), "8a5a3e", light=.8)
            out.block(x - .2, x + .2, FLOOR, FLOOR + .2, 3.2, 3.6, "stone")
        c = w / 2
        m.lathe(9.8 - 2.6, d, [(.0, 4.02), (.10, 4.03), (.22, 4.12)], "lamp", 8, kind=LAMP)
        m.lathe(9.8 - 2.6, d, [(.27, 4.10), (.24, 4.2), (.07, 4.3), (.04, 4.45)], STEEL, 8)
        # what stands on the dock: barrels, pots, a bench
        s = i % 4
        if s == 0:
            out.planter(c - .4, "pot", 1.1, key=str(i), out=.6)
            out.planter(c + .5, "pot", .85, key=f"b{i}", out=.5)
        elif s == 1:
            out.bench(c, 1.7)
        elif s == 2:
            for x, k in ((c - .4, 1.), (c + .42, 1.)):
                g2 = m.at(9.8 - .5, a + x)
                m.lathe(9.8 - .5, a + x, [(.27, FLOOR), (.34, FLOOR + .45), (.27, FLOOR + .9), (0., FLOOR + .9)], CEDAR, 9, crease=50.)
                m.lathe(9.8 - .5, a + x, [(.315, FLOOR + .18), (.33, FLOOR + .26)], STEEL, 9)
        else:
            out.bicycle(c, colour=("teal_cloth", "coral_cloth")[i % 2])


def picnic(m, x, d, turn=0., cloth=None):
    f = m.at(x, d, turn)
    if m.low:
        f.block(-1.1, 1.1, .4, .78, -.7, .7, CEDAR)
        return
    f.block(-1.15, 1.15, .72, .79, -.38, .38, CEDAR)
    for s in (-1, 1):
        f.block(-1.15, 1.15, .42, .48, *sorted((s * .58, s * .86)), CEDAR)
        rod(f, (s * .75, 0., -.72), (s * .75, .72, -.2), .05, DARK, 4)
        rod(f, (s * .75, 0., .72), (s * .75, .72, .2), .05, DARK, 4)
        f.block(s * .75 - .04, s * .75 + .04, .36, .43, -.8, .8, DARK)
    if cloth:
        rod(f, (0., .1, 0.), (0., 2.7, 0.), .035, "trim", 5)
        n = 8
        for i in range(n):
            a, b = math.tau * i / n, math.tau * (i + 1) / n
            p, q = (1.45 * math.cos(a), 1.45 * math.sin(a)), (1.45 * math.cos(b), 1.45 * math.sin(b))
            c = cloth if i % 2 else "cream_cloth"
            f.poly(((p[0], 2.18, p[1]), (0., 2.72, 0.), (q[0], 2.18, q[1])), c)
            f.poly(((p[0], 2.02, p[1]), (p[0], 2.18, p[1]), (q[0], 2.18, q[1]), (q[0], 2.02, q[1])), c, light=.93)


def ground(m):
    # the court between the halls, in big warm slabs; gravel round the outside
    m.paving(-12., 6.2, -80., 8., colour="dccbb0", slab=4.4)
    f = m.at()
    for x0, x1, d0, d1 in ((-52., 46., 70., 82.), (46., 58., -82., 70.), (-52., 2., 8., 11.5), (2., 6.2, 8., 70.)):
        soft = x0 == 2.
        nx, nd = (1, 1) if m.low else (max(1, round((x1 - x0) / 9)), max(1, round((d1 - d0) / 9)))
        for i in range(nx):
            for j in range(nd):
                m.flat(x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx, d0 + (d1 - d0) * j / nd, d0 + (d1 - d0) * (j + 1) / nd, 0.,
                       "dccbb0" if soft else "cdb592", .97 + .05 * seed_of("gravel", x0, i, j))
    # the putting green, with a fringe, a stone edge and three little flags
    n = 20 if m.low else 48
    cx, cd = -13.5, 35.5       # clear of the trail, which cuts across the meadow, and of the water tower
    ring = [((1 + .05 * math.sin(3 * t) + .03 * math.sin(2 * t + 1)) * math.cos(t), (1 + .05 * math.sin(3 * t) + .03 * math.sin(2 * t + 1)) * math.sin(t)) for t in (math.tau * i / n for i in range(n))]
    for i in range(n):
        (a, b), (p, q) = ring[i], ring[(i + 1) % n]
        m.tri(((cx, .05, cd), (cx + 10. * a, .05, cd + 12. * b), (cx + 10. * p, .05, cd + 12. * q)), "8fb35f")
        for r0, r1, y0, y1, c in ((0., 1.6, .05, .035, "6f9a4e"), (1.6, 2.0, .10, .10, "stone")):
            v = [(cx + (10. + r) * u, y, cd + (12. + r) * w) for r, u, w, y in ((r0, a, b, y0), (r1, a, b, y1), (r1, p, q, y1), (r0, p, q, y0))]
            m.tri(v[:3], c)
            m.tri((v[0], v[2], v[3]), c)
    if m.low:
        return
    for x, d, c in ((-8, 29, "poppy"), (-17, 33, "yellow"), (-11, 43, "poppy")):
        m.lathe(x, d, [(.12, .055), (0., .06)], "black", 10)
        rod(f, (x, .05, d), (x, 1.5, d), .022, "trim", 5)
        for s in (1, -1):
            f.poly(((x, 1.48, d), (x, 1.1, d), (x + .55, 1.3, d))[::s], c)
    for x, d, r in ((-19, 40, 1.4), (-12, 26.5, 1.2)):      # sand
        k = 14
        for i in range(k):
            a, b = math.tau * i / k, math.tau * (i + 1) / k
            m.tri(((x, .06, d), (x + r * 1.4 * math.cos(a), .06, d + r * math.sin(a)), (x + r * 1.4 * math.cos(b), .06, d + r * math.sin(b))), "f0ddb2")
    for x, d in ((-1, 18), (-1, 58), (-49, 25), (-49, 52)):         # tree pits; the game plants the trees
        m.flat(x - 1, x + 1, d - 1, d + 1, .02, "6a4a3d")
        for a, b, c, e in ((-1.16, 1.16, 1., 1.16), (-1.16, 1.16, -1.16, -1.), (-1.16, -1., -1., 1.), (1., 1.16, -1., 1.)):
            g = m.at(x, d)
            g.block(a, b, 0., .13, c, e, "stone", under=False)


def court(m):
    for i, (x, d, c) in enumerate(((-2, -48, "teal_cloth"), (-7, -36, None), (-2, -24, "coral_cloth"), (-7, -12, "mustard_cloth"), (-3, 2, None), (.5, 65, "teal_cloth"), (-24, 72, None), (-42, 72, "coral_cloth"))):
        picnic(m, x, d, .12 * (seed_of("table", i) - .5) + (math.pi / 2 if i in (1, 3) else 0.), c)
    for i, (x, d) in enumerate(((-10, -54), (-10, -18), (-4, 9), (-50, 15), (-50, 60))):
        m.bed(x, d, 2.5, 1.4, key=str(i), curb=CEDAR, wall=.82, high=.9, lush=.69)
    if m.low:
        return
    # beds between the doors along the drive
    for i in (1, 3, 5, 8, 10):
        m.bed(45.3, 70. - 12.5 * i, 5.2, 1.5, key=f"drive{i}", blooms=("yellow", "poppy", "petal"), lush=.62, turn=-math.pi / 2)
    # warm bulbs over the court, from poles in half barrels
    f = m.at()
    for d in (-45, -25, -5):
        for x in (5., -11.):
            rod(f, (x, 0., d), (x, 4.3, d), .07, "8a5a3e", 7)
            m.lathe(x, d, [(.30, 0.), (.36, .3), (.33, .5), (.26, .5), (0., .46)], CEDAR, 9)
        f.string_lights((5., 4.2, d), (-11., 4.2, d), sag=.6, n=14)
    for a, b in ((-45, -25), (-25, -5)):
        f.string_lights((5., 4.2, a), (-11., 4.2, b), sag=.7, n=14)


def water_tower(m):
    """A riveted tank on four legs, rust red with a pale band."""
    x, d = -92.64, -88.76
    f = m.at(x, d)
    top = 23.6
    legs = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    at = lambda s, y: (s[0] * (4. - 1.35 * y / 24.), y, s[1] * (4. - 1.35 * y / 24.))  # noqa: E731
    for s in legs:
        if m.low:
            a, b = at(s, 0.), at(s, top)
            for q in ((.2, 0., 0.), (0., 0., .2)):
                f.poly([tuple(a[i] - q[i] for i in range(3)), tuple(a[i] + q[i] for i in range(3)), tuple(b[i] + q[i] for i in range(3)), tuple(b[i] - q[i] for i in range(3))], RUST2)
            continue
        rod(f, at(s, 0.), at(s, top), .24, RUST2, 8)
        f.block(s[0] * 4. - .42, s[0] * 4. + .42, -.02, .42, s[1] * 4. - .42, s[1] * 4. + .42, "stone")
    if not m.low:
        for k, y in enumerate((.6, 8., 15.6)):
            y1 = (8., 15.6, 22.8)[k]
            for a, b in zip(legs, legs[1:] + legs[:1]):
                rod(f, at(a, y), at(b, y1), .06, RUST2, 4)
                rod(f, at(b, y), at(a, y1), .06, RUST2, 4)
                rod(f, at(a, y1), at(b, y1), .11, RUST2, 5)
        rod(f, (0., 0., 0.), (0., 22., 0.), .3, RUST2, 8)
    m.lathe(x, d, [(0., 21.6), (1.6, 21.9), (2.9, 22.7), (3.5, 23.7), (3.5, 28.7)], RUST, 28, crease=50.)
    m.lathe(x, d, [(3.52, 25.2), (3.54, 25.22), (3.54, 27.2), (3.52, 27.22)], "e9d5ae", 28)
    m.lathe(x, d, [(3.5, 28.6), (3.86, 28.62), (3.9, 28.76), (2.2, 30.0), (.5, 30.75), (.0, 30.8)], RUST2, 28, crease=30.)
    if m.low:
        return
    for y in (23.75, 24.9, 27.6):
        m.lathe(x, d, [(3.5, y), (3.58, y + .03), (3.58, y + .15), (3.5, y + .18)], RUST2, 28)
    # the walkway round the tank, and the ladder
    m.lathe(x, d, [(3.5, 12.), (4.35, 12.2), (4.35, 23.62), (3.5, 23.66)], RUST2, 24)
    for y in (24.05, 24.55):
        m.lathe(x, d, [(4.28, y), (4.33, y), (4.33, y + .06), (4.28, y + .06)], RUST2, 24)
    for i in range(12):
        a = math.tau * i / 12
        rod(f, (4.3 * math.sin(a), 23.6, 4.3 * math.cos(a)), (4.3 * math.sin(a), 24.6, 4.3 * math.cos(a)), .035, RUST2, 4)
    for s in (-.26, .26):
        rod(f, (s, .3, 4.15), (s, 24.6, 3.62), .045, RUST2, 4)
    for i in range(26):
        y = .7 + i * .92
        o = 4.15 - .53 * (y - .3) / 24.3
        f.sheet(-.26, .26, y, y + .06, o, RUST2)
    m.lathe(x, d, [(.12, 30.7), (.16, 30.85), (.0, 31.)], RUST2, 8)


def draw(m):
    ground(m)
    front, right, back, left = m.box(9.8, 44.2, -80., 70., key="hall0")
    name_wall(m, front)
    wall(m, right, 12, (("steel", "steel"), ("roll", "steel"), ("steel", "slide"), ("steel", "wood")), awning=True, lamps=True)
    wall(m, back, 3, (("steel", "steel"), ("slide", "steel"), ("steel", "steel")))
    wall(m, left, 12, (("steel", "roll"), ("wood", "steel"), ("roll", "roll"), ("slide", "steel")), base=FLOOR)
    roof(m, 10.1, 43.9, -79.7, 69.7, 12)
    front, right, back, left = m.box(-50., -12., -57.5, 7.5, key="hall1")
    wall(m, front, 3, (("steel", "roll"), ("roll", "roll"), ("roll", "steel")), awning=True, lamps=True)
    wall(m, right, 5, (("steel", "wood"), ("roll", "steel"), ("steel", "steel"), ("steel", "roll"), ("wood", "steel")), awning=True, lamps=True)
    wall(m, back, 3, (("steel", "steel"),))
    wall(m, left, 5, (("steel", "steel"), ("steel", "slide")))
    roof(m, -49.7, -12.3, -57.2, 7.2, 5)
    dock(m)
    court(m)
    with m.part("water_tower"):
        water_tower(m)
