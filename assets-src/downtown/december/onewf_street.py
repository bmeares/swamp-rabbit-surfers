"""The first six metres: shop windows with things in them, doors, awnings,
benches, planters and small stories for ONE Greenville and 15 S. Main.

There are no shop names. A shop is known by what stands in its window and by
a round hanging sign with a picture (a cup, a flower, a book, a wheel).
Things in a window stand in a real box behind the frame, so they shift when
the bicycle rolls past and become silhouettes when the room behind glows.
"""
from onewf_kit import *  # noqa: F401,F403

WOOD, WOOD2, WARM = "c98f58", "8f5f3f", "e8bd86"
DARK, BRASS, IRON = "4f3b36", "d9a75c", "46505a"
CORAL, MUSTARD, TEALC, PLUM, LEAF, LEAF2 = "e07a5f", "e9b44c", "3f8f8a", "7a4f6d", "6f9a57", "4f7f55"
MILK, PINK, SKY, GRANITE = "fff1d8", "f2b3b0", "9fc6cf", "6d5e62"
STONEW, SOIL = "eee0c6", "6b4a38"


# ---------------------------------------------------------------- things
def dress(b, x, z, y, h, colour, key=0):
    """A tailor's bust in a full skirt."""
    c2 = blend(colour, "fff1d8", .35)
    rod(b.m, (x, y, z), (x, y+h*.34, z), .018, WOOD2, b.o, 3)
    lathe(b.m, x, z, [(.27*h/1.6, y+h*.30), (.10*h/1.6, y+h*.66), (.165*h/1.6, y+h*.85), (.0, y+h)],
          [colour, c2, c2], b.o, 6, turn=pick(key, 2)*3)


def pot(b, x, z, y, r, h, colour, leaf=LEAF, tall=.5, key=0, bloomc=None):
    lathe(b.m, x, z, [(r*.72, y), (r, y+h)], colour, b.o, 6)
    shrub(b.m, x, z, y+h-.03, r*1.30, tall, leaf, b.o, key, 6, spots=bloomc, full=False)


def books(b, x, z, y, key=0, n=4):
    t = pick(key, 1)*.8
    for i in range(n):
        c = (CORAL, TEALC, MUSTARD, PLUM, SKY)[(i+int(key)) % 5]
        h = .055+.03*pick(key, i)
        block(b.m, rect(x+.02*pick(key, i, 3), z, .30-.02*i, .21, t+.25*pick(key, i, 7)), y, y+h, c, b.o, bevel=0)
        y += h
    return y


def cat(b, x, z, y, colour="d98f4e", turn=0.):
    """Asleep in the sun, as shop cats are."""
    m, o = b.m, b.o
    s, c = math.sin(turn), math.cos(turn)
    lathe(m, x, z, [(.17, y), (.20, y+.07), (.0, y+.19)], colour, o, 7)
    hx, hz = x+s*.19, z+c*.19
    lathe(m, hx, hz, [(.07, y+.01), (.095, y+.09), (0., y+.18)], blend(colour, "fff1d8", .25), o, 6)
    for k in (-1, 1):
        ex, ez = hx+c*.055*k, hz-s*.055*k
        m.poly([(ex-o[0]-.035, y+.13, ez-o[2]), (ex-o[0]+.035, y+.13, ez-o[2]), (ex-o[0], y+.225, ez-o[2])], colour)
    last = None
    for i in range(4):
        a = turn+math.pi*.55+i*.60
        p = (x+math.sin(a)*.22, y+.045, z+math.cos(a)*.22)
        if last:
            rod(m, last, p, .034, "c67a3c", o, 3)
        last = p


def cake(b, x, z, y, r, colour, tiers=2):
    lathe(b.m, x, z, [(.05, y), (r*1.25, y+.15), (0, y+.155)], MILK, b.o, 6)
    y += .155
    for i in range(tiers):
        q = r*(1.-.33*i)
        lathe(b.m, x, z, [(q, y), (q*.95, y+.14), (0, y+.155)], [colour if i % 2 == 0 else MILK, MILK if i % 2 == 0 else PINK], b.o, 7)
        y += .145
    bloom(b.m, x, y, z, .05, CORAL, b.o)


def wheel(b, w, x, y, z, r, colour=DARK, sides=11, spokes=3):
    for i in range(sides):
        a0, a1 = math.tau*i/sides, math.tau*(i+1)/sides
        w.poly(((x+math.cos(a0)*r*.86, y+math.sin(a0)*r*.86, z), (x+math.cos(a0)*r, y+math.sin(a0)*r, z),
                (x+math.cos(a1)*r, y+math.sin(a1)*r, z), (x+math.cos(a1)*r*.86, y+math.sin(a1)*r*.86, z)), colour)
    for i in range(spokes):
        a = math.pi*(i+.35)/spokes
        s, c = math.sin(a), math.cos(a)
        w.poly(((x-c*r*.86+s*.008, y-s*r*.86-c*.008, z), (x+c*r*.86+s*.008, y+s*r*.86-c*.008, z),
                (x+c*r*.86-s*.008, y+s*r*.86+c*.008, z), (x-c*r*.86-s*.008, y-s*r*.86+c*.008, z)), "d8c8a8")


def bicycle(b, w, x, y, z, colour, flip=1, basket=True):
    """Side on to the wall: two wheels, a loop frame, a basket with flowers."""
    r = .34

    def at(u, v, d=0.):
        p = world(w, b.o, x+flip*u, z+d)
        return p[0], y+v, p[1]
    for u in (-.52, .52):
        wheel(b, w, x+flip*u, y+r, z, r, sides=10, spokes=2)
    for p, q, t in (((-.52, r), (-.05, r-.03), .020), ((-.05, r-.03), (.42, .86), .026), ((-.05, r-.03), (-.20, .80), .024),
                    ((-.20, .72), (.40, .78), .020), ((-.52, r), (-.20, .72), .018), ((.52, r), (.40, .98), .024)):
        rod(b.m, at(*p), at(*q), t, colour, b.o, 3)
    rod(b.m, at(.40, .98, -.24), at(.40, .98, .24), .020, DARK, b.o, 3)
    block(b.m, [at(-.32, 0, -.06)[::2], at(-.08, 0, -.04)[::2], at(-.08, 0, .04)[::2], at(-.32, 0, .06)[::2]], y+.83, y+.90, WOOD2, b.o, bevel=0)
    if basket:
        c = at(.60, 0)
        lathe(b.m, c[0], c[2], [(.10, y+.74), (.16, y+.98)], WOOD, b.o, 6)
        shrub(b.m, c[0], c[2], y+.94, .17, .18, LEAF, b.o, 5, 6, spots=CORAL, full=False)


def tablelamp(b, x, z, y, colour=CORAL):
    rod(b.m, (x, y, z), (x, y+.27, z), (.07, .02), colour, b.o, 4)
    lathe(b.m, x, z, [(.17, y+.25), (.09, y+.46), (0, y+.46)], "ffdf9f", b.o, 6, kind=LAMP)


def bear(b, x, z, y, colour="b98350", s=1.):
    lathe(b.m, x, z, [(.11*s, y), (.15*s, y+.11*s), (.0, y+.31*s)], colour, b.o, 6)
    lathe(b.m, x, z, [(.05*s, y+.24*s), (.115*s, y+.35*s), (0., y+.47*s)], blend(colour, "fff1d8", .15), b.o, 6)
    for k in (-1, 1):
        lathe(b.m, x+.09*s*k, z, [(.045*s, y+.41*s), (0., y+.50*s)], colour, b.o, 4)


# ---------------------------------------------------------------- shop windows
def stock(b, w, x0, x1, y, z, theme, key, bays=0):
    """Put things on the floor of a window box. z is the middle of the box.
    `bays` is the number of openings when the building's fins stand in front."""
    span = x1-x0
    spot = lambda t, d=0.: world(w, b.o, x0+span*t, z+d)
    if bays and theme in ("dresses", "toys"):
        mid = [(i+.5)/bays for i in range(bays)]
        if theme == "dresses":
            for i, t in enumerate(mid):
                dress(b, *spot(t, -.05), y, (1.66, 1.50, 1.72, 1.58)[i % 4], (CORAL, MUSTARD, TEALC, PLUM)[i % 4], key+i)
        else:
            bear(b, *spot(mid[0]), y, s=1.7)
            bear(b, *spot(mid[0]+.07, .22), y, "8f6a5a", 1.0)
            for i, c in enumerate((CORAL, MUSTARD, TEALC)):
                block(b.m, rect(*spot(mid[1]+.075*(i % 2)-.035*(i < 2), .1), .24, .24, .3*i), y+.24*(i // 2), y+.24+.24*(i // 2), c, b.o, bevel=0)
            q = x0+span*mid[2]
            w.poly(((q-.36, y+1.65, z), (q, y+1.10, z), (q+.36, y+1.65, z), (q, y+2.10, z)), CORAL)
            w.poly(((q-.36, y+1.65, z+.01), (q, y+1.60, z+.01), (q, y+2.10, z+.01)), MUSTARD)
            lathe(b.m, *spot(mid[-1]), [(.02, y), (.26, y+.38), (0., y+.56)], [CORAL, MUSTARD], b.o, 6)
        return
    if theme == "dresses":
        for t, h, c, k in ((.20, 1.66, CORAL, 1), (.50, 1.52, MUSTARD, 2), (.79, 1.70, TEALC, 3)) if span > 2.6 else ((.33, 1.6, PLUM, 1), (.70, 1.5, MUSTARD, 2)):
            dress(b, *spot(t, -.05), y, h, c, key+k)
        p = spot(.35, .16)
        lathe(b.m, *p, [(.17, y), (.17, y+.17), (0, y+.18)], [PINK, MILK], b.o, 6)
        lathe(b.m, *p, [(.12, y+.18), (.12, y+.31), (0, y+.32)], [SKY, MILK], b.o, 6)
    elif theme == "bike":
        bicycle(b, w, x0+span*.34, y, z, CORAL, 1)
        if span > 3.2:
            bicycle(b, w, x0+span*.76, y, z-.12, TEALC, -1, basket=False)
        for i, t in enumerate((.12, .56, .93)):
            wheel(b, w, x0+span*t, y+1.72+.2*(i % 2), z-.2, .19, MUSTARD if i % 2 else SKY, 8, 2)
    elif theme == "books":
        for i, t in enumerate((.14, .70, .90)):
            p = spot(t, .02 if i % 2 else -.10)
            top = books(b, *p, y, key+i, 3)
            if i == 1:
                lathe(b.m, *p, [(.02, top), (.14, top+.14), (0, top+.31)], [SKY, TEALC], b.o, 7)
        cat(b, *spot(.42, .10), y, turn=.6)
    elif theme == "cakes":
        for i, (t, c, r, n) in enumerate(((.18, PINK, .21, 2), (.50, MUSTARD, .18, 1), (.82, CORAL, .22, 2))):
            cake(b, *spot(t, .05*(i % 2)), y, r, c, n)
    elif theme == "plants":
        n = bays or max(2, min(5, round(span/.75)))
        for i in range(n):
            pot(b, *spot((i+.5)/n, .12*((i % 2)-.5)), y, .15+.05*pick(key, i), .25, (CORAL, MILK, TEALC, MUSTARD)[i % 4],
                LEAF if i % 2 else LEAF2, .38+.40*pick(key, i, 2), key+i, MUSTARD if i % 3 == 1 else None)
        p = spot(.30, .05)
        rod(b.m, (p[0], y+1.55, p[1]), (p[0], y+2.2, p[1]), .012, WOOD2, b.o, 3)
        lathe(b.m, *p, [(.0, y+1.22), (.18, y+1.46), (0, y+1.64)], [LEAF, LEAF2], b.o, 6)
    elif theme == "toys":
        bear(b, *spot(.22), y, s=1.4)
        for i, c in enumerate((CORAL, MUSTARD)):
            block(b.m, rect(*spot(.56+.10*i, .1), .18, .18, .3*i), y, y+.18, c, b.o, bevel=0)
        block(b.m, rect(*spot(.61, .1), .18, .18, .5), y+.18, y+.36, SKY, b.o, bevel=0)
        lathe(b.m, *spot(.86), [(.02, y), (.20, y+.30), (0., y+.44)], [CORAL, MUSTARD], b.o, 6)
        # A paper kite on a thread.
        q = x0+span*.66
        w.poly(((q-.36, y+1.55, z), (q, y+1.05, z), (q+.36, y+1.55, z), (q, y+1.95, z)), CORAL)
        w.poly(((q-.36, y+1.55, z+.01), (q, y+1.50, z+.01), (q, y+1.95, z+.01)), MUSTARD)
    elif theme == "lamps":
        for i, t in enumerate((.17, .5, .83)):
            p = spot(t, .06*(i % 2))
            h = .34 if i % 2 else .55
            lathe(b.m, *p, [(.05, y), (.19, y+h), (0, y+h)], WOOD, b.o, 6)
            tablelamp(b, *p, y+h, (CORAL, TEALC, MUSTARD)[i])
    elif theme == "flowers":
        n = max(3, min(5, round(span/.60)))
        for i in range(n):
            lift = .26 if i % 2 else 0.
            p = spot((i+.5)/n, -.14 if i % 2 else .12)
            if lift:
                block(b.m, rect(*p, .34, .30), y, y+lift, WOOD, b.o, bevel=0)
            bucket(b, *p, y+lift, (CORAL, MUSTARD, PINK, "f4ead6", PLUM)[(i+int(key)) % 5], key+i)


def bucket(b, x, z, y, colour, key=0, s=1.):
    """A zinc bucket full of one kind of flower."""
    lathe(b.m, x, z, [(.10*s, y), (.145*s, y+.27*s)], "b9c3bd", b.o, 6)
    lathe(b.m, x, z, [(.16*s, y+.25*s), (0., y+.46*s)], LEAF, b.o, 6)
    for i in range(5):
        a = math.tau*i/4+pick(key, 1)*2
        r = .125*s if i < 4 else 0.
        bloom(b.m, x+math.sin(a)*r, y+(.36+.10*pick(key, i, 3)+(.10 if i == 4 else 0))*s, z+math.cos(a)*r, .10*s, colour, b.o, a)


BACKS = ("f0d3a6", "e6cfa8", "f2cdb2", "d9d6b2")          # painted back walls of the window boxes


def display(b, w, x0, x1, y0, y1, z, theme, key, depth=.80, ground=-1.2, riser=None, frame=DARK, split=1, transom=.62,
            back=None):
    """A shop window: riser, sill, frame, and a lit box with things in it.
    Without a theme it is the kit's flat shop glass, for the quieter sides."""
    riser = riser or blend(frame, TEALC, .35)
    w.quad(x0, x1, ground, y0-.05, z+.02, riser)
    w.bar(x0-.03, x1+.03, y0-.08, y0+.02, z-.02, z+.13, RIMC, ends="tb")
    t = .075
    if theme is None:
        n = max(1, round((x1-x0)/3.4))
        for i in range(n):
            w.quad(x0+(x1-x0)*i/n, x0+(x1-x0)*(i+1)/n, y0, y1, z-.10, "a07850", SHOP, .06+.5*pick(key, i))
        w.reveal(x0, x1, y0, y1, z, z-.10, frame)
        return
    w.reveal(x0, x1, y0, y1, z, z-depth, WARM, sill=WOOD, head="c79f73")
    w.quad(x0, x1, y0, y1, z-depth, back or BACKS[int(key) % 4], SHOP, .08+.45*pick(key, 4))
    w.bar(x0, x0+t, y0, y1, z-.05, z+.05, frame, ends="r")
    w.bar(x1-t, x1, y0, y1, z-.05, z+.05, frame, ends="l")
    w.bar(x0+t, x1-t, y1-t, y1, z-.05, z+.05, frame, ends="b")
    for i in range(1, split+1):
        x = x0+(x1-x0)*i/(split+1)
        w.bar(x-t*.45, x+t*.45, y0, y1-t, z-.04, z+.04, frame, ends="lr")
    if transom:
        w.bar(x0+t, x1-t, y1-transom-.03, y1-transom+.03, z-.04, z+.035, frame, ends="b")
    if not b.low:
        stock(b, w, x0+.12, x1-.12, y0+.012, z-depth*.48, theme, key)


RIMC = "f3e4c8"


def doors(b, w, x0, x1, y0, y1, z, key, colour=DARK, leaves=2, recess=.45, jamb=None, pull=BRASS, top=.55, step=True, ground=None):
    """Glazed doors in a shallow recess with brass pulls and a warm hall."""
    jamb = jamb or blend(colour, WARM, .35)
    if recess > .05:
        w.reveal(x0, x1, y0, y1, z, z-recess, jamb, sill=STONEW, head=jamb)
    zz = z-recess
    room = .06+.3*pick(key, 1)
    head = y1-top if top else y1
    if top:
        w.quad(x0, x1, head, y1, zz, "c9a070", SHOP, room, uv=(.53, .75, .31, .45))
        w.bar(x0, x1, head-.05, head+.05, zz, zz+.09, colour, ends="b")
    n = leaves
    d = (x1-x0)/n
    for i in range(n):
        a, c = x0+d*i+.012, x0+d*(i+1)-.012
        w.quad(a, c, y0, head, zz+.03, colour)
        w.quad(a+.11, c-.11, y0+.34, head-.13, zz+.045, "c9a070", SHOP, room, uv=(.53, .75, .31, .62))
        px = c-.09 if i < n/2 and n > 1 else a+.09
        w.quad(px-.025, px+.025, y0+.80, y0+1.60, zz+.09, pull, light=1.1)
    if step:
        g = ground if ground is not None else y0-.16
        w.bar(x0-.10, x1+.10, g-.4, y0+.005, zz, z+.22, STONEW, ends="tlr")


def awning(b, w, x0, x1, y, drop, out, colours, z=0., n=None, valance=.22, sides=True):
    """Striped canvas on a sloping frame with a scalloped edge."""
    n = n or max(3, round((x1-x0)/.52))
    d = (x1-x0)/n
    for i in range(n):
        a, c = x0+d*i, x0+d*(i+1)
        col = colours[i % 2]
        w.poly(((a, y-drop, z+out), (c, y-drop, z+out), (c, y, z), (a, y, z)), col, light=(1., 1., 1.06, 1.06))
        lo = y-drop-valance
        mid = (a+c)/2
        w.poly(((a, y-drop-valance*.55, z+out+.01), (mid, lo, z+out+.01), (c, y-drop-valance*.55, z+out+.01), (c, y-drop, z+out+.01)), col, light=.95)
        w.poly(((a, y-drop-valance*.55, z+out+.01), (c, y-drop, z+out+.01), (a, y-drop, z+out+.01)), col, light=.95)
    if sides:
        w.poly(((x0, y-drop, z), (x0, y-drop, z+out), (x0, y, z)), colours[0], light=.86)
        w.poly(((x1, y-drop, z+out), (x1, y-drop, z), (x1, y, z)), colours[(n-1) % 2], light=.88)


def sign(b, w, x, y, z, emblem, colour=TEALC, r=.36):
    """A round picture sign on an iron arm, square to the wall."""
    out = z+.12+r
    c = world(w, b.o, x, z)
    e = world(w, b.o, x, out+r*.6)
    rod(b.m, (c[0], y+r+.08, c[1]), (e[0], y+r+.08, e[1]), .024, DARK, b.o, 4)
    for face, cx in ((w.side(x-.04, 0, 3.), out), (w.side(x+.04, 3., 0), 3.-out)):
        disc(face, cx, y, 0, r, colour, MILK)
        picture(face, cx, y, .016, r*.62, emblem)


def disc(f, x, y, z, r, colour, edge, n=12):
    for q, d, c in ((r, 0., edge), (r*.86, .008, colour)):
        p = [(x+math.cos(math.tau*i/n)*q, y+math.sin(math.tau*i/n)*q, z+d) for i in range(n)]
        for i in range(1, n-2, 2):
            f.poly((p[0], p[i], p[i+1], p[i+2]), c)
        if n % 2:
            f.poly((p[0], p[n-2], p[n-1]), c)


def picture(f, x, y, z, s, what, c=None):
    c = c or MILK
    q = lambda pts, col=c: f.poly([(x+u*s, y+v*s, z) for u, v in pts], col)
    if what == "cup":
        q(((-.52, .30), (-.36, -.52), (.30, -.52), (.46, .30)))
        q(((.42, .20), (.36, -.10), (.72, -.02), (.74, .18)))
        q(((-.62, -.62), (.58, -.62), (.50, -.74), (-.54, -.74)))
        for u in (-.22, .10):
            q(((u, .44), (u+.09, .44), (u+.20, .86), (u+.11, .86)))
    elif what == "flower":
        for i in range(5):
            a = math.tau*i/5+math.pi/2
            d, e = (math.cos(a), math.sin(a)), (-math.sin(a), math.cos(a))
            q(((d[0]*.12, d[1]*.12), (d[0]*.5-e[0]*.27, d[1]*.5-e[1]*.27), (d[0]*.86, d[1]*.86), (d[0]*.5+e[0]*.27, d[1]*.5+e[1]*.27)))
        f.poly([(x+math.cos(math.tau*i/4)*s*.2, y+math.sin(math.tau*i/4)*s*.2, z+.005) for i in range(4)], MUSTARD)
    elif what == "wheel":
        for i in range(10):
            a, k = math.tau*i/10, math.tau*(i+1)/10
            q(((math.cos(a)*.62, math.sin(a)*.62), (math.cos(a)*.82, math.sin(a)*.82), (math.cos(k)*.82, math.sin(k)*.82), (math.cos(k)*.62, math.sin(k)*.62)))
        for i in range(3):
            a = math.pi*i/3+.2
            u, v = math.cos(a), math.sin(a)
            q(((-u*.62+v*.04, -v*.62-u*.04), (u*.62+v*.04, v*.62-u*.04), (u*.62-v*.04, v*.62+u*.04), (-u*.62-v*.04, -v*.62+u*.04)))
    elif what == "book":
        q(((-.80, -.42), (-.04, -.56), (-.04, .34), (-.80, .48)))
        q(((.04, -.56), (.80, -.42), (.80, .48), (.04, .34)))
        for k in range(2):
            q(((-.66, .14-.24*k), (-.18, .05-.24*k), (-.18, .12-.24*k), (-.66, .21-.24*k)), TEALC)
    elif what == "leaf":
        q(((-.10, -.80), (.52, -.10), (.34, .46), (-.02, .84)))
        q(((-.10, -.80), (-.02, .84), (-.42, .40), (-.50, -.14)), blend(c, LEAF, .3))
    elif what == "dress":
        q(((-.58, -.72), (.58, -.72), (.16, .10), (-.16, .10)))
        q(((-.16, .10), (.16, .10), (.32, .60), (-.32, .60)))
        q(((-.32, .60), (-.12, .60), (-.18, .84), (-.26, .84)))
        q(((.12, .60), (.32, .60), (.26, .84), (.18, .84)))


def shingle(b, w, x, y, z, what, colour, r=.42):
    """The same picture flat above a door."""
    disc(w, x, y, z, r, colour, MILK, 14)
    picture(w, x, y, z+.016, r*.62, what)


def hanging(b, w, x, y, z, what, colour, r=.30, drop=.42):
    """A picture sign on two short chains under a canopy, square to the shops,
    so it meets the rider who comes along the street."""
    for d in (-r*.55, r*.55):
        p = world(w, b.o, x, z+d)
        rod(b.m, (p[0], y+r*.80, p[1]), (p[0], y+r*.80+drop, p[1]), .012, DARK, b.o, 3)
    for face, cx in ((w.side(x-.03, z-1., z+1.), 1.), (w.side(x+.03, z+1., z-1.), 1.)):
        disc(face, cx, y, 0, r, colour, MILK, 12)
        picture(face, cx, y, .016, r*.62, what)


def shell(b, w, x, y, r, h, colours, n=6, z=0., out=.86, valance=.20):
    """A round canvas shell over a door."""
    def at(i, j):
        t, p = math.pi*i/n, math.pi/2*j/3
        return x-math.cos(t)*r*math.cos(p), y+h*math.sin(p), z+math.sin(t)*r*out*math.cos(p)
    for i in range(n):
        c = colours[i % 2]
        for j in range(3):
            w.poly((at(i, j), at(i+1, j), at(i+1, j+1), at(i, j+1)), c, light=.96+.05*j)
        p, q = at(i, 0), at(i+1, 0)
        w.poly(((p[0], y-valance, p[2]), (q[0], y-valance, q[2]), q, p), c, light=.92)


def climber(b, w, x0, x1, y0, y1, z, key=0, spots=PINK):
    """A timber trellis with a vine that is getting ahead."""
    n = max(2, round((x1-x0)/.55))
    for i in range(n+1):
        x = x0+(x1-x0)*i/n
        w.quad(x-.03, x+.03, y0, y1, z+.03, WOOD, light=.98)
    k = max(2, round((y1-y0)/.62))
    for i in range(1, k+1):
        y = y0+(y1-y0)*(i-.3)/k
        w.quad(x0-.08, x1+.08, y-.03, y+.03, z+.045, WOOD, light=1.05)
    for i in range(3*n):
        t = (i+.5)/(3*n)
        x = x0+(x1-x0)*(.5+.55*math.sin(i*2.4+key))
        y = y0+(y1-y0)*(t**.85)*.97
        r = .30-.12*t+.05*pick(key, i)
        a = pick(key, i, 2)*3
        p = [(x+math.cos(a+math.tau*q/6)*r*(1.+.15*(q % 2)), y+math.sin(a+math.tau*q/6)*r*.86, z+.07+.03*(i % 3)) for q in range(6)]
        c = (LEAF, LEAF2, "86ad62")[i % 3]
        w.poly((p[0], p[1], p[2], p[3]), c, light=1.05)
        w.poly((p[0], p[3], p[4], p[5]), c, light=.92)
        if spots and i % 3 == 1:
            q = world(w, b.o, x, z+.14)
            bloom(b.m, q[0], y, q[1], .085, spots, b.o, a)


# ---------------------------------------------------------------- on the pavement
def bench(b, w, x0, x1, z, y, colour=WOOD):
    """Slatted seat and back on two iron frames, its back to the wall."""
    for i in range(3):
        w.bar(x0, x1, y+.42, y+.465, z+.13*i, z+.13*i+.105, colour, ends="t" if i < 2 else "tblr", light=1.-.03*i)
    for i in range(2):
        w.bar(x0, x1, y+.56+.16*i, y+.68+.16*i, z-.045-.02*i, z-.01-.02*i, colour, ends="t", light=1.+.03*i)
    for x in (x0+.18, x1-.18):
        p = [world(w, b.o, x, z+d) for d in (.0, .36, -.05)]
        rod(b.m, (p[0][0], y, p[0][1]), (p[2][0], y+.86, p[2][1]), .03, IRON, b.o, 3)
        rod(b.m, (p[1][0], y, p[1][1]), (p[1][0], y+.43, p[1][1]), .03, IRON, b.o, 3)


def planter(b, w, x, z, y, wide=1.15, deep=.56, high=.50, key=0, colour=STONEW, spots=None, step=.56):
    """A square concrete planter with clipped shrubs, as on W. Washington."""
    c = [world(w, b.o, x+u, z+v) for u, v in ((-wide/2, -deep/2), (wide/2, -deep/2), (wide/2, deep/2), (-wide/2, deep/2))]
    r = ring(c)
    sweep(b.m, r, [(-.05, y-.25), (.0, y+high-.08), (.03, y+high), (-.10, y+high)], [colour, RIMC, RIMC], b.o, lights=(.94, 1., 1.08))
    flat(b.m, Polygon(r).buffer(-.09, join_style=2), y+high-.02, SOIL, b.o)
    n = max(1, round(wide/step))
    for i in range(n):
        px, pz = world(w, b.o, x-wide/2+wide*(i+.5)/n, z)
        shrub(b.m, px, pz, y+high-.05, (.30+.03*pick(key, i))*(wide/n/.56)**.6, .44+.12*pick(key, i, 1), LEAF if (i+key) % 2 else LEAF2, b.o,
              key*7+i, 6, spots=spots, blooms=2+(i+key) % 2)


def roundpot(b, x, z, y, r=.36, h=.56, colour=CORAL, tree=0., key=0, spots=None, leaf=LEAF):
    lathe(b.m, x, z, [(r*.66, y-.1), (r, y+h*.84), (r*1.10, y+h), (0, y+h-.03)], [colour, blend(colour, MILK, .3), SOIL], b.o, 8)
    if tree:
        rod(b.m, (x, y+h-.05, z), (x, y+h+tree*.55, z), (.055, .04), "8a6448", b.o, 4)
        t = y+h+tree*.38
        q = tree*.30
        lathe(b.m, x, z, [(q*.45, t), (q*.98, t+tree*.18), (q*.98, t+tree*.36), (q*.60, t+tree*.54), (0, t+tree*.62)],
              [LEAF2 if leaf == LEAF else blend(leaf, "4a3f3a", .25), leaf, blend(leaf, "e6cf6a", .14), blend(leaf, "e6cf6a", .24)], b.o, 8, turn=pick(key))
    else:
        shrub(b.m, x, z, y+h-.05, r*1.12, .46, leaf, b.o, key, 7, spots)


def tableset(b, w, x, z, y, colour=CORAL, chairs=(-1, 1)):
    """A small round table and folding chairs along the wall."""
    p = world(w, b.o, x, z)
    rod(b.m, (p[0], y, p[1]), (p[0], y+.71, p[1]), (.06, .03), IRON, b.o, 4)
    lathe(b.m, *p, [(.10, y+.68), (.34, y+.72), (.34, y+.75), (0, y+.755)], [IRON, colour, MILK], b.o, 8)
    q = world(w, b.o, x+.07, z+.04)
    lathe(b.m, *q, [(.03, y+.755), (.055, y+.84)], MILK, b.o, 5)
    for k in chairs:
        cx = x+k*.68
        w.bar(cx-.19, cx+.19, y+.42, y+.46, z-.19, z+.19, colour, ends="tblr")
        for s in (.20, .17):
            f = w.side(cx+k*s, z-.19, z+.19) if (k < 0) == (s > .18) else w.side(cx+k*s, z+.19, z-.19)
            f.quad(0, .38, y+.60, y+.88, 0, colour, light=1. if s > .18 else .9)
        for u, v in ((-.17, -.17), (.17, -.17), (.17, .17), (-.17, .17)):
            a = world(w, b.o, cx+u, z+v)
            rod(b.m, (a[0], y, a[1]), (a[0], y+(.88 if u*k > 0 else .43), a[1]), .018, IRON, b.o, 3)


def easel(b, w, x, z, y, what="cup"):
    """A folding chalkboard with a drawing."""
    for s in (1, -1):
        p = [(x-.27, y, z+.20*s), (x+.27, y, z+.20*s), (x+.24, y+.86, z+.02*s), (x-.24, y+.86, z+.02*s)]
        w.poly(p if s > 0 else p[::-1], WOOD)
        i = [(x-.21, y+.10, z+.183*s), (x+.21, y+.10, z+.183*s), (x+.19, y+.79, z+.040*s), (x-.19, y+.79, z+.040*s)]
        w.poly(i if s > 0 else i[::-1], "3f4a4a")
    f = w.sub(x-1, x+1, z+.115)
    picture(f, 1., y+.44, .02, .15, what)


def globe(b, w, x, y, z=0., r=.15, arm=.30):
    """A milk-glass globe lamp on a brass arm."""
    p, q = world(w, b.o, x, z), world(w, b.o, x, z+arm)
    rod(b.m, (p[0], y-.04, p[1]), (q[0], y-.04, q[1]), .03, BRASS, b.o, 3)
    lathe(b.m, *q, [(.05, y-.04), (r*.94, y+r*.52), (r*.80, y+r*1.40), (0, y+r*1.86)], "fff0c8", b.o, 7, kind=LAMP)


def garland(b, p, q, y0, y1, sag, n, colour="ffe0a0"):
    """A string of bulbs between two world points."""
    last = None
    for i in range(n+1):
        t = i/n
        x, z = p[0]+(q[0]-p[0])*t, p[1]+(q[1]-p[1])*t
        y = y0+(y1-y0)*t-sag*4*t*(1-t)
        if last:
            rod(b.m, last, (x, y, z), .010, DARK, b.o, 3)
        last = (x, y, z)
        if 0 < i < n:
            lathe(b.m, x, z, [(0, y-.17), (.055, y-.10), (0, y-.02)], colour, b.o, 5, kind=LAMP)


# ---------------------------------------------------------------- ONE Greenville
def one(b):
    import one_street
    one_street.build(b)
