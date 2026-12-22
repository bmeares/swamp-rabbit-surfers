"""ONE Greenville beyond 150 m: the same outline, colours and lit rooms with
one plain wall for each face. Windows keep their finish codes and room
numbers, so the same rooms glow in the near and in the far model."""
from onewf_street import *  # noqa: F401,F403
from one_greenville import *  # noqa: F401,F403
from one_greenville import s_at, s_in

SHADE = blend(FIN2, FIN, .30)                      # a row of sun fins seen from far away
TANGLASS = blend(SKYGLASS, BOX, .45)


def build(b):
    south(b)
    north(b)
    podium(b)
    core(b)
    low_parts(b)
    street_level(b)


def bands(w, x0, x1, floors, top, key, step=1.52, group=2, chance=.26, fins=True, colour=TEAL, z=0.):
    """One strip of glass for each run of lit or dark rooms, one pale strip and
    the lines of the fins."""
    n = max(1, round((x1-x0)/step))
    d = (x1-x0)/n
    for i, (a, c) in enumerate(floors):
        runs = []
        for j in range(0, n, 2*group):
            on = pick(key, i, j//(2*group)) < chance
            p, q = x0+d*j, x0+d*min(n, j+2*group)
            if runs and runs[-1][2] == on:
                runs[-1][1] = q
            else:
                runs.append([p, q, on, j//group])
        lift = .90+.0045*a
        for p, q, on, j in runs:
            w.clear(p, q, a, c, z, colour, lit(key, i, j) if on else dark(key, i, j), False, lift)
        last = i+1 == len(floors)
        up = top if last else floors[i+1][0]
        w.quad(x0, x1, c, up-(0. if last else .30), z, PALE, METAL, light=lift)
        if not last:
            w.quad(x0, x1, up-.30, up, z, SHADE if fins else STRIP)
        if fins:
            w.quad(x0, x1, c-.05, c+.20, z+.10, SHADE)


def tan(b, w, windows, first, brick, name, y0, pier, last=8, strips=False):
    """`windows`: (left, right, column number in the near wall)."""
    row = [(FLOORS[i]+1.20, FLOORS[i]+3.76) for i in range(9)]
    w.quad(0, w.width, y0, 42.15, 0, TAN, light=(.98, .98, 1.02, 1.02))
    for i in range(first, last+1):
        if (i > first and (i-1) % 2 == 0) or (i == last and last % 2 == 0):
            lo = row[i-1][1] if i < last or (i-1) % 2 == 0 else row[i][1]
            w.quad(0, brick, lo, lo+1.46, .06, CLAY, light=.98)
    if last % 2 == 0:
        w.quad(0, brick, row[last][1], 42.10, .06, CLAY, light=.98)
    for p, q in pier:
        w.quad(p, q, y0, row[last][1], .06, CLAY, light=.98)
    for i in range(first, last+1):
        for p, q, j in windows:
            on = pick(name, j, i) < .30
            w.quad(p, q, row[i][0], row[i][1], .10, TANGLASS, WINDOW, lit(name, j, i) if on else dark(name, j, i), 1.,
                   (.0, 1., .16, 1.))


def south(b):
    o, m = b.o, b.m
    s, e, n, w = b.wall(SW, SE), b.wall(SE, NE), b.wall(NE, NW), b.wall(NW, SW)
    b.s, b.e = s, e
    tan(b, s.sub(0, GLASS_W), [(1.5, 3.25, 1), (4.75, 12.75, 3), (14.7, 22.7, 5)], 0, 22.7, 1, -1.2, [(3.25, 4.75)])
    k = (e.width-GLASS_E)/11.7
    tan(b, e.sub(GLASS_E, e.width), [(1.2*k, 6.4*k, 1), (7.9*k, 9.7*k, 3)], 0, e.width-GLASS_E, 2, -1.2, [(6.4*k, 7.9*k)])
    k = n.width/(1.5+1.75+1.6+9.8*6+1.65)
    tan(b, n, [((4.85+9.8*i)*k, (4.85+9.8*i+7.9)*k, 3+2*i) for i in range(6)], 1, 63.5, 3, 7.2, [(3.25*k, 4.85*k)])
    k = w.width/29.9
    tan(b, w, [(1.9*k, 3.6*k, 1), (5.2*k, 13.6*k, 3), (16.2*k, 24.6*k, 5), (26.2*k, 27.9*k, 7)], 2, w.width, 4, 7., [(3.6*k, 5.2*k), (24.6*k, 26.2*k)])
    glass = [(f+1.45, f+3.65) for f in FLOORS][2:]
    bands(s, GLASS_W, s.width, glass, 47.66, 11)
    bands(e, 0, GLASS_E, glass, 47.66, 12)
    for wl, xs in ((s, (GLASS_W+.6, 36.6, 46., 55.4)), (e, (9.5,))):
        for x in xs:
            wl.quad(x-.16, x+.16, 13.2, 47.6, .16, LINE)
    a, c, d = s_at(b, s, GLASS_W), SE, s_at(b, e, GLASS_E)
    back = [b.wall(c, a), b.wall(d, c)]
    for wl in back:
        wl.quad(0, wl.width, 45.7, 47.66, .10, PALE2)
    slab = [(152.01, -615.90), (125.47, -625.65), (137.68, -658.96), (202.93, -634.91), (198.02, -621.54), (195.96, -622.29)]
    for wl, p, q, key in ((s, 0, GLASS_W, 21), (e, GLASS_E, e.width, 22), (n, 0, n.width, 23), (w, 0, w.width, 24)):
        cut = 1 if q-p < 20 else 2 if q-p < 40 else 4
        for i in range(cut):
            on = i % 2 == 0
            wl.quad(p+(q-p)*i/cut, p+(q-p)*(i+1)/cut, 42.15, 44.75, -.72, SKYGLASS, WINDOW, lit(key, i) if on else dark(key, i), .95, (0., 1., .30, 1.))
    flat(m, Polygon([SW, SE, NE, NW]).buffer(0).difference(Polygon([SW, SE, NE, NW]).buffer(-.8, join_style=2)), 42.15, RIM, o)
    whole = Polygon(slab+[SE, a])
    edge = [slab[5], slab[4], slab[3], slab[2], slab[1], slab[0], a]
    sweep(m, edge, [(0, 44.70), (0, 45.75)], RIM, o, closed=False)
    flat(m, Polygon(slab[:5]+[slab[5], s_in(b, e, GLASS_E, -1.), s_in(b, s, GLASS_W, -1.)]), 44.70, IVORY, o, light=.72, down=True)
    flat(m, whole, 45.75, ROOF, o)
    for p, q in ((slab[3], slab[2]), (slab[2], slab[1]), (slab[1], slab[0])):
        w_ = b.wall(p, q)
        w_.poly(((.8, 44.66, -1.0), (w_.width-.8, 44.66, -1.0), (w_.width-.8, 44.66, -.6), (.8, 44.66, -.6)), IVORY, NEON)


def north(b):
    o, m = b.o, b.m
    s1, s2 = b.wall(TIP_W, CORE[3]), b.wall(CORE[2], TIP_E)
    ne, nn = b.wall(TIP_E, N5), b.wall(N5, N4)
    west = [b.wall(N4, N3), b.wall(N3, N2), b.wall(N2, TIP_W)]
    b.pn, b.nn, b.pw = ne, nn, west
    top = NORTH_TOP+.2
    bands(ne, 0, ne.width, NORTH, top, 33, 1.62, 2, .34, False)
    bands(nn, 0, nn.width, NORTH, top, 34, 1.66, 3, .34, False)
    for w, key, st in zip(west, (35, 36, 37), (1.7, 1.7, 1.76)):
        bands(w, 0, w.width, NORTH, top, key, st, 3, .24, False)
    for w, key in ((s1, 31), (s2, 32)):
        w.quad(0, w.width, 14.3, NORTH_TOP+.2, 0, TEAL, WINDOW, dark(key), 1., (.54, .80, .52, .93))
    cut = 5.9
    line = [CORE[2], TIP_E, s_at(b, ne, cut)]
    for y in (20.4, 22.1, 23.75, 26.0, 27.7, 29.25, 31.5, 33.35, 35.2, 37.35, 39.2, 41.2):
        sweep(m, line, [(.50, y-.16), (.50, y+.24)], FIN, o, closed=False)
    s1.quad(0, s1.width, 27.5, 28.0, .3, FIN)
    ringp = Polygon([TIP_W, CORE[3], CORE[2], TIP_E, N5, N4, N3, N2])
    flat(m, ringp, NORTH_TOP+.2, ROOF, o)


def podium(b):
    o, m = b.o, b.m
    main = b.wall(POD_S, POD_E)
    b.pm = main
    rows = ((8.05, 10.35), (11.90, 14.30))
    ne = b.wall(POD_E, N5)
    b.pn = ne
    south_ = b.wall(TIP_W, CORE[3])
    west = b.pw
    for w, spans, name, glow, colour, base, up in (
            (main, [(1.5, 6.5), (8.0, 13.0), (14.4, 18.8)], 41, .5, RIB, 5.15, 16.1),
            (ne, [(.55, 3.1), (4.4, 10.1), (11.3, 17.1), (18.4, 24.5), (25.8, 28.0)], 42, .5, RIB, 5.15, 16.1),
            (b.nn, [(.25, 1.9)]+[(3.3+7.6*i, 9.3+7.6*i) for i in range(6)], 43, .5, RIB, 5.15, 16.1),
            (west[0], [(1.5, 6.8), (8.4, 13.7)], 44, .5, RIB, 4.7, 16.1),
            (west[1], [], 0, 0, RIB, 4.7, 16.1),
            (west[2], [(1.4, 7.4), (9.1, 15.1)], 45, .5, RIB, 4.7, 16.1),
            (south_, [], 0, 0, ROSE, 5.2, 16.1)):
        w.quad(0, w.width, base, up, 0, colour, light=.93)
        for k, (s, h) in enumerate(rows):
            for j, (p, q) in enumerate(spans):
                room = lit(name, k, j) if pick(name, k, j) < glow else dark(name, k, j)
                w.clear(p, q, s, h, .08, SKYGLASS, room)
    for w, p, q, key in ((main, .4, main.width-.45, 47), (ne, .45, 11.9, 48)):
        for i in range(2):
            w.quad(p+(q-p)*i/2, p+(q-p)*(i+1)/2, 16.05, 19.0, -.62 if w is main else -.5, SKYGLASS, WINDOW,
                   lit(key, i) if i == (w is ne) else dark(key, i), 1., (0., 1., .2, 1.))
    eave = [(202.12, -638.70), (203.16, -639.45), (210.13, -658.38), (209.79, -659.57), (203.64, -669.25), (202.93, -668.79)]
    sweep(m, eave, [(-1.3, 19.0), (.10, 19.1), (.10, 20.0), (-.72, 20.0), (-.72, 19.03)], [BRONZE, RIM, RIM, IVORY], o, closed=False,
          lights=(1.05, 1., 1.08, .86))
    court = b.wall((191.98, -657.59), (196.43, -647.99))
    court.quad(0, court.width, 7.2, 20.0, 0, ROSE, light=.92)
    # Roof garden.
    deck = Polygon([(202.38, -639.78), (209.33, -658.69), (202.93, -668.79), (190.99, -667.66), (191.98, -657.59), (196.43, -647.99),
                    (197.21, -648.58), (202.21, -641.70)])
    flat(m, deck, 19.06, "c08a5c", o)
    lathe(m, 195.4, -654.6, [(3.6, 19.05), (3.4, 19.45), (0, 19.46)], [IVORY, "8a6347"], o, 5, smooth=False)
    for i, (x, z, h) in enumerate(((195.6, -656.9, 2.6), (194.2, -653.8, 2.9), (196.7, -652.3, 2.3))):
        lathe(m, x, z, [(h*.18, 19.4+h*.25), (h*.40, 19.4+h*.60), (0, 19.4+h*1.02)], ["8e3a40", "b84f42"], o, 5, turn=pick(i))


def core(b):
    o, m = b.o, b.m

    def height(p):
        c, d = CORE[0], CORE[3]
        return 49.9+5.5*((p[0]-c[0])*(d[0]-c[0])+(p[1]-c[1])*(d[1]-c[1]))/((d[0]-c[0])**2+(d[1]-c[1])**2)
    for k in range(4):
        w = b.wall(CORE[k], CORE[(k+1) % 4])
        y0 = NORTH_TOP if k == 2 else 19.0 if k == 1 else 7.1
        w.poly(((0, y0, 0), (w.width, y0, 0), (w.width, height(CORE[(k+1) % 4]), 0), (0, height(CORE[k]), 0)), ROSE, light=(.90, .90, 1., 1.))
        if k == 0:
            for i, x in enumerate((5.2, 21.0)):
                for f in range(0, 8, 2):
                    w.quad(x-.7, x+.4, 11.4+4.45*f+(.9 if i % 2 else 0), 13.2+4.45*f+(.9 if i % 2 else 0), .06, RIB2)
    pts = ring(list(Polygon(ring(CORE)).buffer(.35, join_style=2).exterior.coords))
    up = lambda p, d: (p[0]-o[0], height(p)+d, p[1]-o[2])
    m.poly([up(p, .16) for p in pts], RIM, light=1.05)
    for i in range(4):
        p, q = pts[i], pts[(i+1) % 4]
        m.poly((up(p, -.2), up(q, -.2), up(q, .16), up(p, .16)), RIM, light=.95)
    a, c, d = (np.array(CORE[i]) for i in (0, 1, 3))
    for j in range(3):
        v0, v1 = .06+.89*j/3, .03+.89*(j+1)/3
        m.poly([up(a+(c-a)*u+(d-a)*v, .26) for u, v in ((.03, v0), (.97, v0), (.97, v1), (.03, v1))], "3f527a", METAL)


def low_parts(b):
    o, m = b.o, b.m
    r = ring(STAIR)
    sweep(m, r, [(0, -1.2), (0, 23.95), (.14, 23.95), (.14, 24.45)], [ROSE, FIN, FIN], o, lights=(.96, .6, 1.))
    flat(m, Polygon(r).buffer(.14, join_style=2), 24.45, ROOF, o)
    # West wing with its green roof.
    s, w, n = b.wall(LINK[0], SW), b.wall(LINK[4], LINK[0]), b.wall(LINK[3], LINK[4])
    b.ls, b.lw = s, w
    for wl, bays, key in ((s, [(.95, 7.3)], 51), (w, [(1.4, 8.4), (10.2, 17.2), (19.0, 26.0)], 52), (n, [], 0)):
        wl.quad(0, wl.width, -1.2, 14.05, 0, TAN)
        for j, (p, q) in enumerate(bays):
            wl.quad(p, q, 5.35, 10.9, .08, SKYGLASS, WINDOW, lit(key, j) if j != 1 else dark(key, j), .95, (0, 1, .1, 1))
            wl.quad(p, q, 10.9, 12.2, .08, FIN2)
            wl.quad(p, q, -.2, 4.0, .08, "a07850", SHOP, .1+.1*j)
            wl.poly(((p, 3.6, 1.1), (q, 3.6, 1.1), (q, 4.35, .08), (p, 4.35, .08)), blend((TEALC, MUSTARD, CORAL)[j] if wl is w else PLUM, MILK, .45))
    field = Polygon([LINK[0], SW, NW, LINK[3], LINK[4]])
    flat(m, field, 14.05, ROOF, o)
    flat(m, field.buffer(-1.55, join_style=2), 14.12, "819c52", o)
    area = Polygon([(151.44, -651.10), (193.00, -635.84), (195.72, -642.24), (196.43, -647.99), (191.98, -657.59), (162.87, -654.84),
                    (161.92, -664.91), (139.37, -662.78), (139.51, -661.27), (153.31, -656.20)]).buffer(0)
    flat(m, area, 7.22, ROOF2, o)
    big = [(153.59, -631.69), (185.58, -619.71), (188.08, -626.40), (156.09, -638.38)]
    for c, y0, y1, side in ((big, 45.7, 48.80, blend(TAN2, FIN2, .35)),
                            ([(161.51, -624.22), (168.80, -621.48), (169.82, -624.18), (162.51, -626.92)], 45.7, 47.62, ROSE),
                            ([(163.52, -670.83), (174.99, -672.88), (175.73, -668.63), (164.29, -666.59)], NORTH_TOP, 45.88, TAN2),
                            ([(180.23, -675.38), (187.40, -676.65), (187.86, -674.00), (180.71, -672.73)], NORTH_TOP, 45.5, ROSE)):
        block(m, c, y0, y1, side, o, top=ROOF2, bevel=0)


def street_level(b):
    o, m, s, e = b.o, b.m, b.s, b.e
    x0 = GLASS_W+1.45
    # The portal between two panels of close fins.
    s.quad(GLASS_W, 41.95, -1.2, 13.2, 0, blend(TEAL, FIN, .15), WINDOW, lit(63), 1.10, (.54, .80, .52, .93))
    for y in (5.4, 7.2, 9.0, 10.9, 12.8):
        s.quad(x0+7.62, 41.9, y, y+.4, .2, FIN)
    p = s.sub(x0, x0+7.62, .46)
    p.quad(0, 7.62, 3.8, 11.8, 0, TAN)
    p.quad(1.75, 5.86, 6.30, 9.75, .06, CEDAR, light=(.95, .8, .7, .9))
    p.quad(3.4, 5.7, 6.5, 8.6, .12, SKYGLASS, WINDOW, lit(60), 1., (0, 1, .3, 1))
    p.quad(1.75, 5.86, 3.86, 4.86, .06, CEDAR, light=.75)
    # O, N, E in ten strokes.
    for u, v, w_, h in ((2.86, 9.95, .16, .75), (3.36, 9.95, .16, .75), (2.9, 9.92, .6, .14), (2.9, 10.62, .6, .14),
                        (3.68, 9.92, .14, .84), (4.12, 9.92, .14, .84), (4.42, 9.92, .14, .84), (4.42, 9.92, .44, .13), (4.42, 10.28, .38, .13), (4.42, 10.63, .44, .13)):
        p.quad(u, u+w_, v, v+h, .07, "8c6a4e")
    s.quad(x0, 41.9, -1.2, 3.12, .06, TAN2, light=.9)
    s.quad(x0+1.75, x0+5.86, -.2, 3.1, .12, CEDAR, light=.8)
    s.quad(x0+3.0, x0+5.7, -.1, 2.9, .16, "c9a070", SHOP, .1, 1., (.53, .75, .31, .62))
    s.bar(x0-1.80, x0+12.75, 3.12, 3.84, .02, 2.5, CEDAR, ends="lrb")
    s.poly(((x0-1.8, 3.84, 2.5), (x0+12.75, 3.84, 2.5), (x0+12.75, 3.84, 0), (x0-1.8, 3.84, 0)), IVORY)
    # The tan box on its columns.
    line = [s_at(b, s, 41.9), SE, s_at(b, e, GLASS_E)]
    off = offsets(line, False)
    outer = [(u[0]+v[0]*.38, u[1]+v[1]*.38) for u, v in zip(line, off)]
    bs, be = b.wall(outer[0], outer[1]), b.wall(outer[1], outer[2])
    for w, spans, name in ((bs, [(1.55, 9.35), (10.85, 18.6), (20.05, bs.width)], 71), (be, [(0, 2.9), (4.5, 11.3), (12.7, 18.2)], 72)):
        w.quad(0, w.width, 4.95, 14.4, 0, TAN)
        for j, (p0, p1) in enumerate(spans):
            w.quad(p0, p1, 8.78, 10.25, .07, CLAY)
            for k, (y0, y1) in enumerate(((6.22, 8.78), (10.25, 12.80))):
                wrap = (w is bs and j == 2) or (w is be and j == 0)
                on = wrap or pick(name, j, k) < .30
                key = (name, 9, k) if wrap else (name, j, k)
                w.quad(p0, p1, y0, y1, .10, TANGLASS, WINDOW, lit(*key) if on else dark(*key), 1., (0, 1, .16, 1))
    bs.side(0, -1.62, 0).quad(0, 1.62, 4.95, 14.4, 0, IVORY, light=.93)
    inner = [s_in(b, s, 41.9, -.6), s_in(b, s, 64.6, -.6), s_in(b, e, GLASS_E, -.6)]
    flat(m, Polygon(outer+inner[::-1]), 14.4, RIM, o)
    flat(m, Polygon(outer+[s_in(b, e, GLASS_E, -1.3), s_in(b, s, 63.9, -1.3), s_in(b, s, 41.9, -1.3)]), 4.95, IVORY, o, light=.7, down=True)
    for w, spans in ((s.sub(41.9, 61.35, -1.24), ((0, 5.2, None), (5.2, 16.6, .1), (16.6, 19.45, .2))), (e.sub(3.51, GLASS_E, -1.24), ((0, 8.9, .3), (8.9, 15.49, .15)))):
        w.quad(0, w.width, 3.0, 4.95, 0, "a79f92")
        for p0, p1, room in spans:
            if room is None:
                w.quad(p0, p1, -1.2, 3.0, 0, "f0e2c6")
            else:
                w.quad(p0, p1, .2, 3.0, 0, "a07850", SHOP, room)
                w.quad(p0, p1, -1.2, .2, 0, TEALC if room < .2 else CORAL)
    k = b.wall(world(s, o, 61.35, -1.24), world(e, o, 3.51, -1.24))
    k.quad(0, k.width, -1.2, 4.95, 0, IVORY, light=.88)
    k.quad(.6, k.width-.6, 0, 3., .05, TEALC, SHOP, .1, 1., (.53, .75, .31, .62))
    shell(b, k, k.width/2, 2.98, 1.42, 1.12, (CORAL, MILK), 3)
    for w, xs in ((s, (42.95, 52.1, 60.75)), (e, (4.08, 12.45, 18.45))):
        for x in xs:
            c = world(w, o, x, -.44)
            lathe(m, *c, [(.45, -1.2), (.45, 4.95)], IVORY, o, 4, turn=.35, smooth=False)
    for w, p0, p1 in ((s, 42.3, 61.0), (e, 3.0, 18.75)):
        w.poly(((p0, 3.80, 1.28), (p1, 3.80, 1.28), (p1, 3.34, -1.22), (p0, 3.34, -1.22)), PALE, METAL)
    f = s.sub(55.35, 58.35, .06)
    f.quad(0, 3., -1.2, 3.0, 0, "f7e3da")
    # Shops and doors along the tan walls.
    w = s.sub(0, GLASS_W, 0.)
    for p0, p1, y0, y1, c, kind, room in ((4.75, 12.75, 0., 3.4, "a07850", SHOP, .1), (4.75, 12.75, 3.4, 4.62, "7c4d43", PAINT, 0),
                                          (14.7, 22.7, 0., 3.7, "d9e8dc", WINDOW, lit(15)), (1.5, 3.25, .5, 3.7, "a07850", SHOP, .3)):
        w.quad(p0, p1, y0, y1, .10, c, kind, room)
    w.poly(((4.8, 2.9, 1.1), (12.7, 2.9, 1.1), (12.7, 3.5, .1), (4.8, 3.5, .1)), blend(TEALC, MILK, .45))
    w = e.sub(GLASS_E, e.width)
    w.quad(1.2, 6.4, .5, 3.8, .10, "a07850", SHOP, .1)
    w.quad(7.9, 9.7, 1.2, 3.7, .10, "a07850", SHOP, .3)
    w.poly(((1.2, 3.0, 1.2), (9.7, 3.0, 1.2), (9.7, 3.95, .1), (1.2, 3.95, .1)), blend(CORAL, MILK, .45))
    # The pocket between the towers.
    n = b.wall(NE, (193.0, -635.84))
    n.quad(0, n.width, -1.2, 7.25, 0, TAN, light=.95)
    f = b.wall((193.0, -635.84), (195.72, -642.24))
    f.quad(0, f.width, -1.2, 7.3, 0, TAN2)
    f.quad(.45, f.width-.45, .7, 3.4, .08, "a07850", SHOP, .1)
    f.quad(.45, f.width-.45, 3.75, 6.75, .08, SKYGLASS, WINDOW, lit(81), 1., (0, 1, .12, 1))
    # The podium's shops, the glass bicycle pavilion and the green wall.
    main, ne, nn = b.pm, b.pn, b.nn
    main.quad(0, 10.7, 5.15, 6.7, .06, FIN2)
    main.quad(0, 10.7, 1.1, 5.15, 0, "a07850", SHOP, .2)
    main.quad(0, 10.7, -1.2, 1.1, 0, RIB)
    u = b.wall((206.10, -649.82), (203.40, -654.10))
    u.quad(0, u.width, -1.2, 5.2, 0, CEDAR, light=.9)
    v = b.wall((203.40, -654.10), (205.19, -658.27))
    v.quad(0, v.width, -1.2, 5.2, 0, CEDAR, light=.85)
    A, B, C, D = (205.28, -657.39), (210.95, -658.02), (210.37, -665.60), (202.80, -664.92)
    for p0, p1 in ((A, B), (B, C), (C, D)):
        w = b.wall(p0, p1)
        w.quad(0, w.width, -1.2, 1.6, 0, "8a5a46")
        w.quad(0, w.width, 1.6, 6.1, 0, "b98a5e", SHOP, .12)
    sweep(m, [A, B, C, D], [(-.1, 6.1), (.42, 6.2), (.42, 6.8)], [IVORY, RIM], o, closed=False, lights=(.7, 1.))
    flat(m, Polygon([A, B, C, D]).buffer(.38, join_style=2), 6.80, ROOF, o)
    d = ne.sub(9.8, 11.96, .04)
    d.quad(0, d.width, -1.2, 6.7, 0, CEDAR, light=.9)
    ne.quad(11.96, 17.86, 1.2, 6.7, .04, "a07850", SHOP, .15)
    ne.quad(11.96, 17.86, -1.2, 1.2, .04, STONEW)
    ne.quad(17.86, ne.width, -1.2, 5.05, .04, PANEL)
    ne.quad(17.86, ne.width, 5.05, 6.7, .10, FIN2)
    ne.quad(24.7, ne.width-.35, 1.1, 4.3, .10, "a07850", SHOP, .2)
    nn.quad(0, nn.width, 5.05, 6.7, .10, FIN2)
    nn.quad(0, nn.width, -1.2, 5.05, 0, ROSE)
    for i, (p0, p1) in enumerate(((.4, 11.9), (13.2, 19.6), (25.6, 32.4), (33.6, 40.4))):
        nn.quad(p0, p1, 1.2, 5.05 if i else 4.35, .08, "a07850", SHOP, .1+.12*i)
        if i:
            nn.poly(((p0, 3.6, 1.2), (p1, 3.6, 1.2), (p1, 4.45, .08), (p0, 4.45, .08)), blend((None, TEALC, MUSTARD, CORAL)[i], MILK, .45))
    for w, col in ((b.pw[0], MUSTARD), (b.pw[1], None), (b.pw[2], TEALC)):
        w.quad(0, w.width, -1.2, 4.75, 0, ROSE)
        if col:
            w.quad(1.4, 6.8, .9, 4.0, .08, "a07850", SHOP, .2)
            w.poly(((1.4, 3.6, 1.1), (6.8, 3.6, 1.1), (6.8, 4.3, .08), (1.4, 4.3, .08)), blend(col, MILK, .45))
