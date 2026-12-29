"""The street level of ONE Greenville, wall by wall."""
from onewf_street import *  # noqa: F401,F403
from historic import letters
from one_greenville import (TAN, TAN2, JOINT, CLAY, BOX, BOX2, SKYGLASS, TEAL, PALE, PALE2, STRIP, FIN, FIN2, LINE,
                            RIB, RIB2, ROSE, ROSE2, CEDAR, CEDAR2, CREAM, BRONZE, IVORY, ROOF, ROOF2, RIM, PANEL,
                            SW, SE, NE, NW, LINK, TIP_W, N2, N3, N4, N5, TIP_E, POD_S, POD_E, GLASS_W, GLASS_E, s_at)

ONE_X = GLASS_W                 # the glass starts here on Washington


def build(b):
    washington_tan(b)
    portal(b)
    box(b)
    corner_shops(b)
    main_tan(b)
    notch(b)
    podium_main(b)
    pavilion(b)
    plaza(b)
    laurens(b)


def seam(w, x0, x1, y, z=.012):
    w.quad(x0, x1, y-.022, y+.022, z, JOINT, light=.9)


def upright(w, x, y0, y1, z=.012):
    w.quad(x-.022, x+.022, y0, y1, z, JOINT, light=.9)


# ---------------------------------------------------------------- Washington, west half
def washington_tan(b):
    w = b.s.sub(0, GLASS_W)
    head = 4.62
    for x0, x1, c, k in ((0, 1.5, TAN, PAINT), (3.25, 4.75, CLAY, BRICK), (12.75, 14.70, TAN, PAINT), (22.70, GLASS_W, TAN, PAINT)):
        w.quad(x0, x1, -1.2, head, .05 if k == BRICK else 0, c, k)
    for x in (13.72, 24.4):
        w.bar(x-.62, x+.62, -.6, .34, 0, .10, TAN2, ends="tlr")
    # The narrow plant shop window.
    w.quad(1.5, 3.25, 3.75, head, -.02, TAN, light=.96)
    w.bar(1.42, 3.33, 3.68, 3.86, 0, .16, BOX)
    display(b, w, 1.5, 3.25, .55, 3.68, -.12, "plants", 11, split=0, frame=BOX2, riser=CLAY)
    # A wide shop: window, doors, window, under a red-brown slatted board.
    w.quad(4.75, 12.75, 3.45, head, -.10, "7c4d43", light=.9)
    for i in range(5):
        w.bar(4.75, 12.75, 3.50+.215*i, 3.64+.215*i, -.10, .0, CLAY, ends="tb")
    shingle(b, w, 8.75, 4.02, .05, "leaf", TEALC, .47)
    display(b, w, 4.75, 7.55, .42, 3.42, -.15, "dresses", 12)
    doors(b, w, 7.55, 9.95, -.10, 3.42, -.15, 13, ground=-.14)
    display(b, w, 9.95, 12.75, .42, 3.42, -.15, "lamps", 14)
    awning(b, w, 4.85, 7.50, 3.52, .62, 1.05, (TEALC, MILK))
    awning(b, w, 10.0, 12.65, 3.52, .62, 1.05, (TEALC, MILK))
    sign(b, w, 3.98, 2.95, .05, "leaf", TEALC)
    # The big folding glass front, like a garage door full of light.
    w.quad(14.7, 22.7, 3.72, head, -.14, BOX2, METAL)
    w.bar(14.7, 22.7, 3.66, 3.80, -.14, .04, BOX, ends="tb")
    w.reveal(14.7, 22.7, -.2, 3.66, 0, -.26, TAN2)
    for i in range(3):
        for j in range(2):
            a = 14.8+7.8*i/3
            w.quad(a, a+2.6, .08+1.79*j, 1.87+1.79*j, -.24, "d9e8dc", WINDOW, lit(15, i), uv=(0, 1, 0, 1))
    for i in range(7):
        x = 14.8+7.8*i/6
        w.bar(x-.045, x+.045, -.2, 3.66, -.26, -.15, IVORY, ends="lr")
    for i in range(5):
        y = .10+.89*i
        w.bar(14.8, 22.6, y-.04, y+.04, -.26, -.165, IVORY, ends="tb")
    planter(b, w, 2.35, .62, -.05, 1.3, key=1, spots=PINK)
    planter(b, w, 13.72, .72, -.08, 1.35, key=2)
    bench(b, w, 17.2, 19.9, .42, -.10)
    roundpot(b, *world(w, b.o, 16.4, .62), -.12, .30, .48, CORAL, key=4, spots=MILK)
    roundpot(b, *world(w, b.o, 20.7, .62), -.12, .30, .48, MUSTARD, key=5)
    for x in (12.98, 14.46):
        globe(b, w, x, 2.95)
    seam(w, 0, 1.5, 3.3)
    seam(w, 12.75, 14.7, 3.3)
    seam(w, 22.7, GLASS_W, 3.3)
    upright(w, 24.4, .34, head)


# ---------------------------------------------------------------- the cedar portal
def portal(b):
    s, m = b.s, b.m
    x0 = ONE_X+1.45
    p = s.sub(x0, x0+7.62, .46)
    W, L, R = 7.62, 1.75, 5.86
    top = 11.80
    back = -2.2
    for a, c, lo, hi in ((0, L, -1.2, top), (R, W, -1.2, top), (L, R, 9.75, top), (L, R, 4.86, 6.30), (L, R, 3.10, 3.86)):
        p.quad(a, c, lo, hi, 0, TAN, light=1.02)
    side = p.side(0, -.60, 0)
    side.quad(0, .60, -1.2, top, 0, TAN, light=.88)
    side = p.side(W, 0, -.60)
    side.quad(0, .60, -1.2, top, 0, TAN, light=.92)
    p.bar(-.03, W+.03, top-.10, top+.10, -.60, .05, RIM)
    for y in (9.75, 6.30, 4.86):
        seam(p, 0, L, y)
        seam(p, R, W, y)
    for lo, hi in ((6.30, 9.75), (3.86, 4.86)):
        # Cedar lining: the left side opens like a hand, the ceiling slopes.
        bl, br, bt, bb = 3.25, 5.78, hi-1.15 if hi > 6 else hi-.22, lo+.04
        p.poly(((L, lo, 0), (bl, bb, back), (bl, bt, back), (L, hi, 0)), CEDAR, light=(1.04, .74, .78, 1.0))
        p.poly(((bl, bt, back), (br, bt, back), (R, hi, 0), (L, hi, 0)), CEDAR, light=(.60, .60, .92, .88))
        p.poly(((br, bb, back), (R, lo, 0), (R, hi, 0), (br, bt, back)), CEDAR2, light=(.72, 1., .96, .68))
        p.poly(((L, lo, 0), (R, lo, 0), (br, bb, back), (bl, bb, back)), CEDAR, light=(1.1, 1.1, .8, .8))
        for t in ((.33, .66) if hi > 6 else ()):
            a = (L+(bl-L)*t, lo+(bb-lo)*t, back*t)
            c = (a[0], hi+(bt-hi)*t, back*t)
            p.poly(((a[0]-.02, a[1], a[2]+.03), (a[0]+.03, a[1], a[2]-.02), (c[0]+.03, c[1]-.02, c[2]-.02), (c[0]-.02, c[1]-.02, c[2]+.03)), CEDAR2, light=.62)
        for i in range(2):
            a = bl+(br-bl)*i/2
            p.panes(a, a+(br-bl)/2, bb, bt, back, SKYGLASS, lit(60, i, hi), rail=.30 if hi > 6 else .02)
    p.words("ONE", (L+R)/2, 10.28, .012, 1.95, .98, "8c6a4e", weight=520)
    # The doors, deep in the cedar.
    lo, hi, bk = -.12, 3.10, -1.75
    bl, br = 2.85, 5.80
    p.poly(((L, -.4, 0), (bl, -.4, bk), (bl, hi, bk), (L, hi, 0)), CEDAR, light=(.98, .72, .66, .92))
    p.poly(((br, -.4, bk), (R, -.4, 0), (R, hi, 0), (br, hi, bk)), CEDAR2, light=(.8, 1., .9, .66))
    p.poly(((bl, hi, bk), (br, hi, bk), (R, hi, 0), (L, hi, 0)), CEDAR, light=.62)
    p.poly(((L, lo, .3), (R, lo, .3), (br, lo, bk), (bl, lo, bk)), STONEW, light=1.02)
    for y in (.75, 1.55, 2.35):
        p.poly(((L, y-.02, .012), (bl, y-.02, bk+.02), (bl, y+.02, bk+.02), (L, y+.02, .012)), CEDAR2, light=.62)
    doors(b, p, bl+.12, br-.05, lo, hi-.12, bk+.02, 61, colour=IVORY, recess=.03, pull=BRASS, step=False, top=.48)
    for x in (L-.52, R+.60):
        globe(b, p, x, 2.05, 0, .17, .26)
    # The long canopy: white slab, cedar edge, the address in lights.
    c0, c1 = x0-1.80, x0+12.75
    out = 2.55
    s.bar(c0, c1, 3.12, 3.52, .02, out, CEDAR, ends="lr")
    s.poly(((c0, 3.12, 0), (c1, 3.12, 0), (c1, 3.12, out), (c0, 3.12, out)), CEDAR, light=(.60, .60, .86, .86))
    s.bar(c0+.10, c1-.10, 3.52, 3.84, .02, out-.22, IVORY)
    s.bar(c0-.02, c1+.02, 3.50, 3.56, 0, out+.05, RIM)
    s.words("2 WEST WASHINGTON", x0+3.45, 3.175, out+.014, 5.1, .285, CREAM, LAMP)
    for i in range(9):
        x = c0+(c1-c0)*(i+.5)/9
        s.poly(((x-.12, 3.108, 1.25), (x+.12, 3.108, 1.25), (x+.12, 3.108, 1.49), (x-.12, 3.108, 1.49)), "ffe2a8", LAMP)
    # Glass and close fins on both sides of the portal.
    fin_y = [4.06, 4.45, 4.90, 5.50, 6.15, 6.90, 7.72, 8.58, 9.30, 10.10, 11.0, 11.8]
    for a, c, k in ((ONE_X, x0, 62), (x0+7.62, ONE_X+15.45, 63)):
        s.quad(a, c, 3.8, 14.8, -.08, TEAL, WINDOW, lit(k, 2), (.95, .95, 1.02, 1.02), (.54, .82, .10, .455))
        s.quad(a, c, 8.9, 9.8, -.06, PALE, METAL, light=.98)
        s.quad(a, c, 12.9, 14.1, -.06, PALE, METAL, light=1.0)
        n = max(1, round((c-a)/1.55))
        for i in range(n+1):
            x = min(max(a+(c-a)*i/n, a+.04), c-.04)
            s.quad(x-.035, x+.035, 3.8, 14.42, -.03, LINE)
        for y in fin_y+[12.75, 14.05]:
            s.bar(a, c+.16*(k == 63), y, y+.12, -.05, .36, FIN, ends="tb" if k == 62 else "tbr")
    # Over the portal the glass runs on.
    s.quad(x0, x0+7.62, 11.8, 14.8, -.08, TEAL, WINDOW, dark(64), 1., (.54, .82, .10, .455))
    s.quad(x0, x0+7.62, 12.9, 14.1, -.06, PALE, METAL)
    for i in range(1, 5):
        x = x0+7.62*i/5
        s.quad(x-.035, x+.035, 11.8, 14.42, -.03, LINE)
    for y in (12.75, 14.05):
        s.bar(x0, x0+7.62, y, y+.12, -.05, .36, FIN, ends="tb")
    s.quad(ONE_X+15.45, 41.95, -1.2, 14.8, -.10, IVORY, light=.92)
    # Under the canopy: a strip of glass, the notice board, the side doors.
    s.quad(ONE_X, x0, -1.2, 3.8, -.08, STRIP, METAL)
    s.quad(ONE_X+.12, x0-.05, .25, 3.1, -.05, TEAL, WINDOW, lit(65), uv=(.54, .82, .1, .455))
    a = x0+7.62
    s.quad(a, ONE_X+15.45, -1.2, 3.8, -.10, TAN2)
    s.bar(a+.30, a+1.65, .85, 2.25, -.10, .0, WOOD2)
    s.quad(a+.38, a+1.57, .93, 2.17, .01, "d9a66e")
    for i in range(7):
        u, v = a+.46+.36*(i % 3)+.05*pick(i, 1), 1.02+.36*(i//3)+.06*pick(i, 2)
        s.quad(u, u+.24, v, v+.28, .02+.002*i, (MILK, "f7d9a0", PINK, SKY)[i % 4])
    doors(b, s, a+2.05, a+4.55, -.12, 3.05, -.02, 66, colour=IVORY, recess=.5, step=False)
    s.bar(a+1.97, a+2.05, -.2, 3.1, -.10, .03, IVORY)
    s.bar(a+4.55, a+4.63, -.2, 3.1, -.10, .03, IVORY)
    s.quad(a+4.75, ONE_X+15.35, .28, 3.05, -.05, SKYGLASS, WINDOW, lit(67), uv=(.0, .5, .10, 1.))
    planter(b, s, x0+.55, 1.32, -.16, 1.05, .52, key=6, spots=CORAL)
    planter(b, s, x0+7.05, 1.32, -.18, 1.05, .52, key=7, spots=CORAL)


# ---------------------------------------------------------------- the tan box over the corner
def box(b):
    m, o = b.m, b.o
    s, e = b.s, b.e
    line = [s_at(b, s, 41.9), SE, s_at(b, e, GLASS_E)]
    off = offsets(line, False)
    outer = [(p[0]+q[0]*.38, p[1]+q[1]*.38) for p, q in zip(line, off)]
    bs, be = b.wall(outer[0], outer[1]), b.wall(outer[1], outer[2])
    b.bs, b.be = bs, be
    lo, top = 4.95, 14.27
    rows = ((6.22, 8.78), (10.25, 12.80))
    d = -.36
    for w, spans, name in ((bs, [(1.55, 9.35), (10.85, 18.6), (20.05, bs.width)], 71), (be, [(0, 2.9), (4.5, 11.3), (12.7, 18.2)], 72)):
        w.quad(0, w.width, lo, rows[0][0], 0, TAN)
        w.quad(0, w.width, rows[1][1], top, 0, TAN, light=1.02)
        w.quad(0, w.width, rows[0][1], rows[1][0], -.05, CLAY, BRICK)
        seam(w, 0, w.width, 5.55)
        x = 0.
        for j, (a, c) in enumerate(spans+[(w.width, w.width)]):
            if a > x+.02:
                w.quad(x, a, rows[0][0], rows[1][1], 0, TAN)
            x = c
        for k, (y0, y1) in enumerate(rows):
            for j, (a, c) in enumerate(spans):
                wrap = (w is bs and j == 2) or (w is be and j == 0)
                if not wrap:
                    b.window(w, a, c, y0, y1, (name, j, k), True)
                    continue
                left = a if w is bs else a-d*.98
                right = c+d*.98 if w is bs else c
                room = lit(name, 9, k)
                w.quad(left, right, y0, y1, d, SKYGLASS, WINDOW, room, uv=(0, 1, .24, 1.))
                w.poly(((a, y0, 0), (c, y0, 0), (right, y0, d), (left, y0, d)), BOX, light=1.05)
                w.poly(((left, y1, d), (right, y1, d), (c, y1, 0), (a, y1, 0)), BOX2, light=.62)
                if w is bs:
                    w.poly(((a, y0, 0), (a, y0, d), (a, y1, d), (a, y1, 0)), BOX, light=.8)
                else:
                    w.poly(((c, y0, d), (c, y0, 0), (c, y1, 0), (c, y1, d)), BOX, light=.9)
        for a, c in spans:
            w.quad(a, c, rows[0][1]-.02, rows[0][1]+.10, .03, BOX, light=1.05)
            w.quad(a, c, rows[1][0]-.12, rows[1][0], .03, BOX, light=1.05)
    # A slim post where the corner windows meet.
    c = world(bs, o, bs.width+d*.98, d)
    for y0, y1 in rows:
        lathe(m, c[0], c[1], [(.09, y0), (.09, y1)], BOX, o, 6)
    sweep(m, outer, [(0, top-.14), (.07, top-.10), (.07, top+.06), (-.04, top+.14), (-.44, top+.14)], [RIM, RIM, RIM, RIM], o, closed=False, caps="lr")
    # Its west cheek, and the soffit over the pavement.
    cheek = bs.side(0, -1.62, 0)
    cheek.quad(0, 1.62, lo, top, 0, IVORY, light=.93)
    end = be.side(be.width, 0, -.40)
    end.quad(0, .40, lo, top, 0, TAN, light=.93)
    inner = [s_in2(b, s, 41.9, -1.30), s_in2(b, s, 63.9, -1.30), s_in2(b, e, 19.0, -1.30)]
    flat(m, Polygon(outer+inner[::-1]), lo, IVORY, o, light=.70, down=True)
    for w, xs in ((bs, (3.2, 7.4, 12.6, 16.8, 22.)), (be, (4.4, 9., 14.6))):
        for x in xs:
            w.poly(((x-.15, lo-.012, -.95), (x+.15, lo-.012, -.95), (x+.15, lo-.012, -.65), (x-.15, lo-.012, -.65)), "ffe2a8", LAMP)


def s_in2(b, w, x, z):
    return world(w, b.o, x, z)


def column(b, w, x, z=-.44, top=4.95, r=.44, base=.85):
    p = world(w, b.o, x, z)
    lathe(b.m, *p, [(r+.05, -1.), (r+.05, base), (r, base+.05)], GRANITE, b.o, 10)
    lathe(b.m, *p, [(r, base+.05), (r, top)], IVORY, b.o, 10)


def wing_canopy(b, w, x0, x1, step=1.75):
    """The upturned glass canopy on curved ribs along the shops."""
    zs, ys = (-1.22, .10, 1.28), (3.30, 3.38, 3.74)
    n = max(2, round((x1-x0)/step))
    for i in range(n+1):
        x = x0+.12+(x1-x0-.24)*i/n
        for k in range(2):
            h0, h1 = (.30, .17, .07)[k], (.30, .17, .07)[k+1]
            z0, z1, y0, y1 = zs[k], zs[k+1], ys[k], ys[k+1]
            for d in (-.045, .045):
                q = ((x+d, y0-h0, z0), (x+d, y1-h1, z1), (x+d, y1, z1), (x+d, y0, z0))
                w.poly(q if d < 0 else q[::-1], "e4e3c4", light=.94)
            w.poly(((x-.045, y0-h0, z0), (x+.045, y0-h0, z0), (x+.045, y1-h1, z1), (x-.045, y1-h1, z1)), "e4e3c4", light=.7)
    for k in range(2):
        w.poly(((x0, ys[k+1]+.02, zs[k+1]), (x1, ys[k+1]+.02, zs[k+1]), (x1, ys[k]+.02, zs[k]), (x0, ys[k]+.02, zs[k])), PALE, METAL, light=1.02)
    w.quad(x0, x1, ys[2]-.02, ys[2]+.10, zs[2], "7fc3b4", METAL)
    w.poly(((x0, ys[2]+.10, zs[2]), (x1, ys[2]+.10, zs[2]), (x1, ys[2]+.02, zs[2]-.12), (x0, ys[2]+.02, zs[2]-.12)), "7fc3b4", METAL)


# ---------------------------------------------------------------- shops at Main and Washington
def corner_shops(b):
    s, e, m, o = b.s, b.e, b.m, b.o
    z = -1.24
    r = s.sub(41.9, 61.35, z)           # the shop wall on Washington, set back
    q = e.sub(3.51, GLASS_E, z)         # and on Main
    head = 3.02
    for w in (r, q):
        w.quad(0, w.width, 3.55, 4.95, 0, IVORY, light=.80)
        w.bar(0, w.width, 3.02, 3.55, 0, .10, "3d4f63", ends="tb")
        w.bar(0, w.width, 3.50, 3.58, 0, .13, BRASS, ends="tb")
    ends = b.s.side(41.9, z, 0)
    ends.quad(0, -z, -1.2, 4.95, 0, IVORY, light=.86)
    # 1: pale block wall, a bench in the shade, then the dress shop.
    r.quad(0, 5.2, -1.2, head, 0, "f0e2c6", STONE)
    bench(b, r, 1.95, 4.55, .16, -.16)
    roundpot(b, *world(r, o, 5.02, .42), -.18, .29, .50, TEALC, key=8, spots=PINK)
    globe(b, r, 1.62, 2.25)
    globe(b, r, 4.86, 2.25)
    display(b, r, 5.3, 9.55, .25, head, 0, "dresses", 21, depth=.95, split=2)
    r.quad(9.55, 10.8, -1.2, head, 0, IVORY)
    # 2: cakes, the doughnut window, a door.
    display(b, r, 10.8, 13.35, .80, head, 0, "cakes", 22, split=1, riser=TEALC)
    doughnuts(b, r, 13.45, 16.45)
    r.quad(13.35, 13.45, -1.2, head, 0, IVORY)
    r.quad(16.45, 16.55, -1.2, head, 0, IVORY)
    doors(b, r, 16.55, 18.35, -.14, head, 0, 23, leaves=2, ground=-.2)
    r.quad(18.35, r.width, -1.2, head, 0, IVORY)
    hanging(b, s, 48.0, 2.72, .15, "dress", CORAL)
    hanging(b, s, 54.35, 2.72, .15, "cup", TEALC)
    for x in (42.95, 52.1, 60.75):
        column(b, s, x)
    # The corner door looks across the crossing.
    a, c = world(s, o, 61.35, z), world(e, o, 3.51, z)
    k = b.wall(a, c)
    k.quad(0, k.width, 3.55, 4.95, 0, IVORY, light=.80)
    k.quad(0, .55, -1.2, 3.55, 0, IVORY)
    k.quad(k.width-.55, k.width, -1.2, 3.55, 0, IVORY)
    doors(b, k, .55, k.width-.55, -.02, 3.25, 0, 24, colour=TEALC, recess=.35, ground=-.12)
    k.quad(.55, k.width-.55, 3.25, 3.55, 0, IVORY)
    shell(b, k, k.width/2, 2.98, 1.42, 1.12, (CORAL, MILK), 7)
    for x, c_, i in ((.10, PINK, 1), (.42, MUSTARD, 2), (k.width-.38, CORAL, 3), (k.width-.06, "f4ead6", 4)):
        bucket(b, *world(k, o, x, .42+.24*(i % 2)), -.06, c_, i, 1.15)
    column(b, e, 4.08)
    column(b, e, 12.45)
    column(b, e, 18.45)
    # Main Street: bicycles in the window, books and a cat, toys.
    display(b, q, 1.15, 4.85, .62, head, 0, "bike", 25, depth=.95, split=1)
    doors(b, q, 4.95, 6.75, .22, head, 0, 26, ground=.14)
    display(b, q, 6.85, 8.35, .95, head, 0, "books", 27, split=0, riser=PLUM)
    q.quad(0, 1.15, -1.2, head, 0, IVORY)
    for x0, x1 in ((4.85, 4.95), (6.75, 6.85), (8.35, 9.45), (12.6, 12.7), (14.5, q.width)):
        q.quad(x0, x1, -1.2, head, 0, IVORY)
    display(b, q, 9.45, 12.6, .95, head, 0, "toys", 28, split=1, riser=CORAL)
    doors(b, q, 12.7, 14.5, .46, head, 0, 29, colour=CORAL, ground=.36)
    hanging(b, e, 6.45, 2.86, .15, "wheel", TEALC)
    hanging(b, e, 11.2, 2.86, .15, "book", PLUM)
    wing_canopy(b, s, 42.3, 61.0)
    wing_canopy(b, e, 3.0, 18.75)
    bicycle(b, s, 47.6, -.18, .35, MUSTARD, -1)
    planter(b, e, 14.4, .55, .42, 1.3, .52, key=9, spots=PINK)
    planter(b, e, 8.4, .55, .26, 1.3, .52, key=10, spots=MUSTARD)


def doughnuts(b, w, x0, x1):
    """The bay for the walk-up doughnut window (the game hangs it here)."""
    out = 1.30
    f = w.sub(x0, x1, out)
    n = x1-x0
    f.quad(0, n, -1.2, 3.0, 0, "f7e3da")
    f.quad(0, n, -1.2, .34, .03, "d98f94")
    for i in range(1, 6):
        f.quad(n*i/6-.012, n*i/6+.012, .34, 3.0, .01, "ecc9c0")
    for y in (.95, 1.56, 2.17):
        f.quad(0, n, y-.012, y+.012, .012, "ecc9c0")
    f.quad(.35, n-.35, .98, 2.28, .02, MILK)
    f.quad(.45, n-.45, 1.08, 2.18, .03, "c9a070", SHOP, .1)
    disc(f, n/2, 2.62, .02, .27, "f0a3a8", MILK, 12)
    disc(f, n/2, 2.62, .034, .10, MILK, MILK, 8)
    w.side(x0, 0, out).quad(0, out, -1.2, 3.0, 0, "f7e3da", light=.88)
    w.side(x1, out, 0).quad(0, out, -1.2, 3.0, 0, "f7e3da", light=.92)
    w.poly(((x0, 3.0, out), (x1, 3.0, out), (x1, 3.0, 0), (x0, 3.0, 0)), RIM)
    awning(b, w, x0-.06, x1+.06, 3.30, .34, .72, ("f0a3a8", MILK), z=out, n=8, valance=.18)


# ---------------------------------------------------------------- Main Street, tan bay
def main_tan(b):
    w = b.e.sub(GLASS_E, b.e.width)
    k = w.width/11.7
    head = 4.75
    x = [v*k for v in (0, 1.2, 6.4, 7.9, 9.7, 11.7)]
    g = .5
    w.quad(x[0], x[1], -1.2, head, 0, TAN)
    w.quad(x[2], x[3], -1.2, head, .05, CLAY, BRICK)
    w.quad(x[4], x[5], -1.2, head, 0, TAN)
    w.quad(x[1], x[2], 3.75, head, -.03, TAN2)
    w.quad(x[3], x[4], 3.75, head, -.02, TAN, light=.97)
    display(b, w, x[1], x[1]+3.2*k, g+.45, 3.75, -.14, "cakes", 31, split=1, riser=CLAY)
    doors(b, w, x[1]+3.2*k, x[2], g+.06, 3.75, -.14, 32, colour=CLAY, ground=g-.04)
    display(b, w, x[3], x[4], g+.75, 3.70, -.14, "flowers", 33, split=0, riser=CLAY, transom=0)
    awning(b, w, x[1]+.05, x[2]-.05, 3.98, .80, 1.25, (CORAL, MILK))
    awning(b, w, x[3]-.05, x[4]+.05, 3.92, .62, .95, (CORAL, MILK))
    sign(b, w, x[2]+.72, 3.25, .05, "cup", CORAL)
    tableset(b, w, x[1]+1.45, .62, g+.02, MUSTARD)
    roundpot(b, *world(w, b.o, x[4]+.95, .48), g+.08, .33, .52, TEALC, tree=2.1, key=11)
    planter(b, w, x[0]+.55, .45, g-.05, .95, .5, key=12, spots=PINK)
    easel(b, w, x[2]+.75, .62, g+.02, "cup")
    globe(b, w, x[5]-.35, 2.95)
    seam(w, x[4], x[5], 3.3)


# ---------------------------------------------------------------- the pocket between the towers
def notch(b):
    m, o = b.m, b.o
    n = b.wall(NE, (193.0, -635.84))          # the south tower's side of it
    f = b.wall((193.0, -635.84), (195.72, -642.24))
    c = b.wall((195.72, -642.24), (198.23, -638.81))
    g = .60
    n.quad(0, n.width, -1.2, 7.25, 0, TAN)
    seam(n, 0, n.width, 4.75)
    seam(n, 0, n.width, 3.3)
    c.quad(0, c.width, -1.2, 7.25, 0, ROSE)
    W = f.width
    f.quad(0, .45, -1.2, 7.25, 0, TAN2)
    f.quad(W-.45, W, -1.2, 7.25, 0, TAN2)
    f.quad(.45, W-.45, 6.75, 7.25, 0, TAN2)
    f.reveal(.45, W-.45, g, 6.75, 0, -.35, TAN2)
    for i in range(3):
        a = .45+(W-.9)*i/3
        f.quad(a, a+(W-.9)/3, 3.75, 6.75, -.34, SKYGLASS, WINDOW, lit(81, i), uv=(0, 1, .12, 1.))
    display(b, f, .55, 2.35, g+.35, 3.45, -.25, "plants", 82, split=0, riser=TAN2)
    doors(b, f, 2.45, W-2.45, g+.06, 3.45, -.25, 83, colour=IVORY, recess=.12, ground=g-.06)
    display(b, f, W-2.35, W-.55, g+.35, 3.45, -.25, "lamps", 84, split=0, riser=TAN2)
    for x in (2.40, W-2.40):
        f.bar(x-.07, x+.07, g, 3.6, -.35, -.10, IVORY, ends="lr")
    f.bar(.2, W-.2, 3.45, 3.75, -.3, 1.15, CEDAR)
    f.bar(.15, W-.15, 3.73, 3.82, -.3, 1.22, RIM)
    for i in range(4):
        x = .9+(W-1.8)*i/3
        f.poly(((x-.10, 3.438, .5), (x+.10, 3.438, .5), (x+.10, 3.438, .7), (x-.10, 3.438, .7)), "ffe2a8", LAMP)
    f.bar(-.05, W+.05, 7.05, 7.45, -.5, .12, RIM, ends="tb")
    bench(b, n, 2.6, 5.0, .16, g+.04)
    for x in (1.9, 5.7):
        globe(b, n, x, 2.5)
    p, q = world(f, o, 1.0, 2.6), world(f, o, W-1.0, 2.6)
    roundpot(b, *p, g+.02, .42, .55, CORAL, tree=2.5, key=13, leaf="8fae57")
    roundpot(b, *q, g+.06, .42, .55, MUSTARD, tree=2.9, key=14, leaf="c98a4a")
    garland(b, world(n, o, .3, .05), world(c, o, c.width-.3, .1), 4.7, 5.1, .75, 9)
    garland(b, world(n, o, 3.6, .05), world(c, o, .6, .1), 4.9, 5.0, .60, 8)


# ---------------------------------------------------------------- the brown podium on Main
def podium_main(b):
    m, o = b.m, b.o
    a, c, d = (206.10, -649.82), (203.40, -654.10), (205.19, -658.27)
    w = b.wall(POD_S, a)
    g = .92
    W = w.width
    head = 5.15
    w.quad(0, W, 5.15, 6.7, -.10, BRONZE, light=.9)
    for i in range(6):
        w.bar(0, W, 5.26+.24*i, 5.38+.24*i, -.10, .02, FIN2, ends="tb")
    for x0, x1 in ((0, .7), (4.55, 4.75), (6.75, 6.95), (W-.55, W)):
        b.ribs(w, x0, x1, -1.2, 5.15) if x1-x0 > .5 else w.quad(x0, x1, -1.2, 5.15, .02, RIB)
    display(b, w, .7, 4.55, g+.30, head, -.12, "lamps", 41, depth=1.1, split=2, transom=1.4, riser=RIB2)
    doors(b, w, 4.75, 6.75, g+.05, head, -.12, 42, top=1.75, ground=g-.10)
    display(b, w, 6.95, W-.55, g+.30, head, -.12, "dresses", 43, depth=1.1, split=2, transom=1.4, riser=RIB2)
    sign(b, w, 5.75, 4.2, -.1, "leaf", MUSTARD, .40)
    planter(b, w, 2.6, .55, g-.05, 1.6, .52, key=15, spots=CORAL)
    roundpot(b, *world(w, o, 7.05, .5), g+.02, .32, .5, TEALC, key=16, spots=PINK)
    # Under the corner: cedar walls and wooden doors, lit from the ceiling.
    u, v = b.wall(a, c), b.wall(c, d)
    u.quad(0, u.width, -1.2, 6.7, 0, CEDAR, light=(.92, .82, .76, .86))
    for i in range(1, 8):
        u.quad(u.width*i/8-.02, u.width*i/8+.02, 0, 6.7, .012, CEDAR2, light=.75)
    bench(b, u, 1.3, 3.7, .18, g+.18)
    v.quad(0, v.width, 3.9, 6.7, 0, CEDAR, light=.80)
    v.quad(0, .5, -1.2, 3.9, 0, CEDAR, light=.85)
    v.quad(v.width-.5, v.width, -1.2, 3.9, 0, CEDAR, light=.85)
    doors(b, v, .5, v.width-.5, g+.25, 3.9, 0, 44, colour=CEDAR2, leaves=4, recess=.2, top=.75, ground=g+.1)
    flat(m, Polygon([a, POD_E, d, c]), 6.68, IVORY, o, light=.66, down=True)
    for t in ((205.2, -654.4), (206.8, -656.6)):
        flat(m, Polygon(rect(*t, .42, .42, .35)), 6.66, "ffe2a8", o, LAMP, down=True)


def pavilion(b):
    """The glass corner shop where Main meets the plaza: bicycles."""
    m, o = b.m, b.o
    A, B, C, D = (205.28, -657.39), (210.95, -658.02), (210.37, -665.60), (202.80, -664.92)
    g, top = 1.22, 6.80
    y0, y1 = g+.42, 5.62
    walls = [b.wall(A, B), b.wall(B, C), b.wall(C, D)]
    for w in walls:
        w.quad(0, w.width, -1.2, y0-.06, .02, "8a5a46")
        w.bar(-.02, w.width+.02, y0-.10, y0, -.05, .12, RIM, ends="tb")
        n = round(w.width/1.72)
        for i in range(n+1):
            x = min(max(w.width*i/n, .09), w.width-.09)
            t = .10 if i in (0, n) else .05
            w.bar(x-t, x+t, y0, y1, -.12, .03, BRONZE, ends="lr")
        w.bar(0, w.width, 4.55, 4.66, -.10, .02, BRONZE, ends="tb")
        w.quad(0, w.width, y1, 6.2, -.02, BRONZE)
    floor = Polygon([A, B, C, D])
    flat(m, floor, y0-.02, WOOD, o)
    flat(m, floor, y1+.02, "e3bd8a", o, light=.82, down=True)
    # Warm walls behind, a coral wall panel, lamps.
    s1 = b.wall((203.6, -664.6), (205.9, -658.0))
    s1.quad(-.6, s1.width+.4, y0-.02, y1+.02, 0, "b98a5e", SHOP, .12)
    inner = b.wall((209.9, -659.3), (206.2, -658.6))
    s2 = walls[1]
    p = s1.sub(1.2, 5.6, .06)
    p.quad(0, 4.4, y0+.55, y0+2.3, 0, CORAL)
    wheel(b, p, 1.15, y0+1.45, .02, .58, MILK, 12, 4)
    wheel(b, p, 3.05, y0+1.45, .02, .58, MILK, 12, 4)
    bicycle(b, s2, 2.0, y0, -1.15, TEALC, 1)
    bicycle(b, s2, 4.9, y0, -1.35, MUSTARD, -1)
    bicycle(b, walls[2], 3.3, y0, -1.2, CORAL, 1)
    for x, z in ((208.6, -660.8), (208.2, -663.4), (206.4, -661.6)):
        rod(m, (x, 4.7, z), (x, y1, z), .015, DARK, o, 3)
        lathe(m, x, z, [(.26, 4.45), (.05, 4.75), (0, 4.78)], MUSTARD, o, 8)
        lathe(m, x, z, [(0, 4.36), (.12, 4.44), (.10, 4.52)], "fff0c8", o, 6, kind=LAMP)
    slab = [A, B, C, D]
    sweep(m, slab, [(-.2, 6.05), (.34, 6.10), (.42, 6.24), (.42, 6.66), (.30, 6.80), (-.4, 6.80)], [IVORY, FIN2, FIN, RIM, RIM], o, closed=False,
          lights=(.7, .85, 1., 1.05, 1.06))
    flat(m, floor.buffer(-.3, join_style=2), 6.79, ROOF, o)
    shrubs = walls[1]
    planter(b, shrubs, 1.7, .50, g+.05, 1.5, .5, key=17, spots=MUSTARD)
    planter(b, shrubs, 5.2, .50, g+.12, 1.5, .5, key=18, spots=PINK)
    sign(b, walls[0], 4.7, 5.15, 0, "wheel", CORAL, .42)


# ---------------------------------------------------------------- the plaza side
def plaza(b):
    m, o = b.m, b.o
    ne, nn = b.pn, b.nn
    g = 1.10
    # Wooden doors between the pavilion and the tall window.
    d = b.wall((202.84, -664.95), (202.48, -668.51))
    d.quad(0, d.width, 4.2, 6.7, 0, CEDAR, light=.86)
    d.quad(0, .45, -1.2, 4.2, 0, CEDAR, light=.9)
    d.quad(d.width-.45, d.width, -1.2, 4.2, 0, CEDAR, light=.9)
    doors(b, d, .45, d.width-.45, g+.06, 4.2, 0, 51, colour=CEDAR2, leaves=3, recess=.2, top=.8, ground=g-.04)
    flat(m, Polygon([(202.84, -664.95), (206.3, -664.6), TIP_E, (202.48, -668.51)]), 6.68, IVORY, o, light=.66, down=True)
    # The tall bright window.
    t = ne.sub(11.96, 17.86, -.34)
    display(b, t, 0, t.width, g+.16, 6.62, 0, "plants", 52, depth=1.35, split=3, transom=0, riser=STONEW, frame=BRONZE)
    for y in (2.75, 3.95, 5.25):
        t.bar(0, t.width, y-.04, y+.04, -.04, .035, BRONZE, ends="tb")
    ne.side(17.86, -.34, .0).quad(0, .34, -1.2, 6.7, 0, RIB2)
    # The green wall, a bench under it, and a vine that is getting ahead.
    v = ne.sub(17.86, 23.95, -.30)
    v.quad(0, v.width, g+.18, 5.05, 0, PANEL, light=(.94, .94, 1.05, 1.05))
    v.quad(0, v.width, -1.2, g+.18, .03, GRANITE)
    v.quad(0, v.width, 5.05, 6.7, .02, FIN2, light=.8)
    for i in range(7):
        v.bar(0, v.width, 5.12+.22*i, 5.23+.22*i, .02, .13, FIN, ends="tb", light=.86)
    bench(b, v, .75, 3.25, .20, g)
    planter(b, v, 4.75, .48, g-.02, 1.9, .5, key=19, spots=PINK)
    climber(b, v, 4.05, 5.45, g+.5, 4.75, 0, key=3)
    # Shop doors under a glowing green fascia, round the corner to the north.
    k = ne.sub(23.95, ne.width, -.42)
    k.quad(0, k.width, 4.35, 5.05, .40, PANEL)
    k.quad(0, k.width, 5.05, 6.7, .30, FIN2, light=.8)
    for i in range(7):
        k.bar(0, k.width, 5.12+.22*i, 5.23+.22*i, .30, .42, FIN, ends="tb", light=.86)
    k.poly(((0, 4.35, 0), (k.width, 4.35, 0), (k.width, 4.35, .42), (0, 4.35, .42)), PANEL, light=.62)
    k.poly(((0, g, .42), (.75, g, 0), (.45, 4.35, 0), (0, 4.35, .42)), PANEL, light=.86)
    doors(b, k, .8, k.width-.35, g+.02, 4.35, 0, 53, leaves=3, recess=.3, top=.7, step=False, colour="3d3633")
    k.quad(k.width-.35, k.width, -1.2, 4.35, .02, "3d3633")
    # The same green fascia turns the corner over both doors. Plain text
    # in the game's typeface, visible in the view from the blue tables.
    for tri in letters("ANTHROPOLOGIE", 670):
        k.poly([(k.width*.5+u*3.76, 4.55+v*.31, .433) for u,v in tri], "201f1d")
    north_side(b, nn, g)


def north_side(b, nn, g):
    m, o = b.m, b.o
    z = -.40
    w = nn.sub(0, nn.width, z)
    W = w.width
    w.quad(0, W, 5.15, 6.7, .30, BRONZE, light=.85)
    for i in range(6):
        w.bar(0, W, 5.24+.245*i, 5.36+.245*i, .30, .42, FIN2, ends="tb")
    w.poly(((0, 5.15, 0), (W, 5.15, 0), (W, 5.15, .30), (0, 5.15, .30)), IVORY, light=.64)
    head = 5.15
    w.quad(0, 12.0, 4.35, head, .02, PANEL)
    for tri in letters("ANTHROPOLOGIE", 670):
        w.poly([(8.05+u*5.04, 4.55+v*.37, .052) for u,v in tri], "201f1d")
    display(b, w, .35, 3.75, g+.25, 4.35, 0, "flowers", 54, split=2, transom=.9, frame="3d3633", riser="3d3633")
    w.quad(0, .35, -1.2, 4.35, .02, "3d3633")
    w.quad(3.75, 4.1, -1.2, 4.35, .02, PANEL)
    display(b, w, 4.1, 7.0, g+.30, 4.35, -.35, None, 55, frame="3d3633")
    doors(b, w, 7.0, 9.1, g, 4.35, -.35, 56, recess=.2, top=.9, colour="3d3633", ground=g-.12)
    display(b, w, 9.1, 11.9, g+.30, 4.35, -.35, None, 57, frame="3d3633")
    w.poly(((4.1, 4.35, -.35), (11.9, 4.35, -.35), (11.9, 4.35, 0), (4.1, 4.35, 0)), PANEL, light=.62)
    w.side(4.1, 0, -.35).quad(0, .35, -1.2, 4.35, 0, PANEL)
    w.side(11.9, -.35, 0).quad(0, .35, -1.2, 4.35, 0, PANEL)
    # The green shop wraps the point. Its long windows have pale rails,
    # with the display set back behind them and a dark base at the pavement.
    w.quad(11.9, 13.2, -1.2, head, 0, PANEL)
    w.quad(19.6, 25.6, -1.2, head, 0, PANEL, light=(.96, .96, 1.08, 1.08))
    bench(b, w, 20.6, 23.0, .20, g-.12)
    planter(b, w, 24.4, .46, g-.18, 1.5, .5, key=20, spots=CORAL)
    globe(b, w, 20.2, 2.95+g*.2)
    globe(b, w, 25.1, 2.95+g*.2)
    for a, c, y, theme, key in ((13.2, 19.6, g+.05, "dresses", 58), (25.6, 32.4, g-.05, "plants", 59)):
        sill = y+.56
        w.quad(a, c, -1.2, y, .02, GRANITE)
        w.bar(a-.03, c+.03, y-.08, y+.02, -.02, .13, RIMC, ends="tb")
        w.reveal(a, c, y, head, 0, -.10, BRONZE)
        # Paired bronze panels below each dress form, one solid plinth below the pots.
        # Keep the face at the original glass line for the street collision bake.
        panels = 6 if theme == "dresses" else 1
        for i in range(panels):
            w.quad(a+(c-a)*i/panels, a+(c-a)*(i+1)/panels, .46, sill, -.10, BRONZE, light=.92 if i % 2 else 1.)
        w.reveal(a, c, sill, head, -.10, -1.08, WARM, sill=WOOD)
        w.quad(a, c, sill, head, -1.08, "bedaca", SHOP, lit(key))
        stock(b, w, a+.2, c-.2, sill+.01, -.60, theme, key)
        if theme == "plants":
            # The kit's hanging pot has a short cord. Continue it to this taller head.
            x, z = world(w, b.o, a+.2+(c-a-.4)*.30, -.55)
            rod(b.m, (x, sill+2.21, z), (x, head, z), .012, WOOD2, b.o, 3)
        for rail in (3.48, 4.35):
            w.bar(a, c, rail-.03, rail+.03, -.17, -.10, IVORY, ends="tb")
    w.quad(32.4, 33.6, -1.2, head, 0, PANEL)
    display(b, w, 33.6, 40.4, g-.1, head, 0, None, 60)
    w.quad(40.4, 42.5, -1.2, head, 0, ROSE)
    doors(b, w, 42.5, 44.9, g-.25, 4.2, 0, 61, recess=.7, colour=CEDAR2, ground=g-.38)
    w.quad(42.5, 44.9, 4.2, head, 0, ROSE)
    w.quad(44.9, W, -1.2, head, 0, ROSE)
    awning(b, w, 33.7, 40.3, 4.45, .85, 1.2, (CORAL, MILK), n=9)
    tableset(b, w, 16.4, .72, g-.05, MUSTARD)


# ---------------------------------------------------------------- Laurens, the walking street
def laurens(b):
    w1, w2, w3 = b.pw
    g = .62
    for w, rows in ((w1, ((1.4, 6.6, "display"), (7.4, 9.4, "door"), (10.2, 13.8, "display"))),
                    (w3, ((1.5, 7.3, "display"), (8.6, 10.8, "door"), (11.8, 16.2, "shutter")))):
        W = w.width
        z = -.06
        w.quad(0, W, 4.7, 6.7, 0, RIB2)
        x = 0.
        for i, (a, c, what) in enumerate(rows):
            w.quad(x, a, -1.2, 4.7, 0, ROSE)
            if what == "display":
                display(b, w, a, c, g+.4, 4.0, z, None, 90+i)
                awning(b, w, a+.05, c-.05, 4.32, .7, 1.05, ((TEALC, MILK), (MUSTARD, MILK))[w is w1])
                w.quad(a, c, 4.0, 4.7, 0, ROSE)
            elif what == "door":
                doors(b, w, a, c, g-.04, 3.6, z, 95+i, colour=TEALC, ground=g-.16)
                w.quad(a, c, 3.6, 4.7, 0, ROSE)
            else:
                w.quad(a, c, -1.2, 4.7, -.12, BOX2, METAL)
                for k in range(9):
                    w.bar(a+.1, c-.1, g+.1+.38*k, g+.38+.38*k, -.12, -.05, BOX, ends="tb")
            x = c
        w.quad(x, W, -1.2, 4.7, 0, ROSE)
    w2.quad(0, w2.width, -1.2, 6.7, 0, ROSE)
    bench(b, w3, 2.8, 5.4, .22, g-.10)
    # The low wing: shops on Laurens and on Washington.
    lw, ls = b.lw, b.ls
    plan = ((1.4, 8.4, "plants", TEALC, .50), (10.2, 17.2, "toys", MUSTARD, .42), (19.0, 26.0, "books", CORAL, .26))
    for i, (a, c, what, col, gr) in enumerate(plan):
        lw.quad(a, c, 4.0, 4.55, -.02, BRONZE)
        display(b, lw, a, a+4.4, gr+.42, 4.0, -.12, what if i == 2 else None, 100+i, split=2)
        doors(b, lw, a+4.5, c-.1, gr+.02, 4.0, -.12, 104+i, colour=(DARK, TEALC, CORAL)[i], ground=gr-.08)
        lw.quad(a+4.4, a+4.5, -1.2, 4.0, 0, BRONZE)
        lw.quad(c-.1, c, -1.2, 4.0, 0, BRONZE)
        awning(b, lw, a+.05, c-.05, 4.38, .72, 1.1, (col, MILK), n=9)
        if i:
            planter(b, lw, a-.9, .5, gr, 1.2, .5, key=23+i, spots=(PINK, CORAL, MUSTARD)[i])
    ls.quad(.95, 7.3, 4.0, 4.55, -.02, BRONZE)
    display(b, ls, .95, 4.6, .50, 4.0, -.12, "toys", 110, split=1)
    doors(b, ls, 4.7, 7.2, .02, 4.0, -.12, 111, colour=DARK, ground=-.06)
    ls.quad(4.6, 4.7, -1.2, 4.0, 0, BRONZE)
    ls.quad(7.2, 7.3, -1.2, 4.0, 0, BRONZE)
    awning(b, ls, 1.0, 7.25, 4.38, .72, 1.1, (PLUM, MILK), n=9)
