"""Small shops for the main street of Travelers Rest, where only menu boards stood on a lawn, and Scout's order window downtown.

    python3 assets-src/december24/north/shops.py [name ...]      -> game/assets/v3/north/shop_*.glb, scouts_window.glb, north_shops.json

One generator, one row per shop: modest wooden or brick fronts that could stand there, each with its own colours. Names only, no
logos. Front +z at z = 0, the floor at y = 0, the house behind it; walls go .9 m into the ground for a sloping lawn.
north_town.gd stands them up. Where they stand (x, z, yaw) is at the end of this file.
"""
import json, random, sys
from nkit import *

DEEP = -.9


def shop(name, title, wide, tall, wall, trim, accent, cloth, pics, side="board", roof="step", sub=None, topper=None, deep=7.5,
         blooms=(CORAL, GOLD, MILK), door_at=0., lamp=PINE):
    m = Mesh(name)
    rnd = random.Random(name)
    W = wide/2
    dx = door_at*W
    left, right = (-W+.45, dx-.85), (dx+.85, W-.45)
    wins = [w for w in (left, right) if w[1]-w[0] > 1.1]
    holes = [(a, b, .62, 2.36) for a, b in wins]+[(dx-.52, dx+.52, -1, 2.22)]
    skin = siding if side == "board" else bricks
    # front, sides, back
    skin(m, -W, W, .30, tall, 0., wall, rnd, holes=holes)
    plain = mix(wall, "5b4338", .06)
    for yaw, half, at in ((math.pi/2, deep/2, (W, 0, -deep/2)), (-math.pi/2, deep/2, (-W, 0, -deep/2)), (math.pi, W, (0, 0, -deep))):
        with placed(m, at, yaw):
            ws = [(-1.0, 1.0, 1.0, 2.2)] if yaw != math.pi else []
            siding(m, -half, half, .30, tall-(.0 if side == "board" else .0), 0., plain, rnd, .30, holes=ws)
            for a, b, c, d in ws:
                window(m, a, b, c, d, 0., trim, (2, 2))
            m.slab((0, (.30+DEEP)/2, .02), (half*2+.1, .30-DEEP, .16), "a59a8c", bevel=.03)
    m.slab((0, (.30+DEEP)/2, .02), (wide+.12, .30-DEEP, .16), "b3a797", bevel=.03)
    for x in (-W, W):
        for z in (0., -deep):
            m.slab((x, (tall+.2)/2, z+(.02 if z == 0 else -.02)), (.20, tall-.2, .20), trim, bevel=.03)
    # the shopfront
    for i, (a, b) in enumerate(wins):
        n = max(1, int((b-a)/.75))
        shown = [(pics[(i+j) % len(pics)], a+(b-a)*(j+.5)/n, .46) for j in range(n)]
        window(m, a, b, .62, 2.36, .02, trim, (max(2, round((b-a)/.8)), 2), inside=shown)
        m.slab(((a+b)/2, .46, .07), (b-a+.1, .24, .06), accent, bevel=.02)
        planter(m, ((a+b)/2, 0, .42), min(b-a, 2.1), rnd, blooms, mix(trim, WOODC, .5) if trim != CREAM else WOODC)
    door(m, dx, .06, .03, accent, trim)
    m.slab((dx, -.17, .50), (1.7, .42, 1.0), "cfc3b0", bevel=.04)
    with placed(m, (dx, 1.60, .105)):
        cut(m, rrect(-.20, -.10, .20, .10, .03), 0, .02, CORAL)
        words(m, "OPEN", (0, 0), .085, MILK, .03, "sans", .01)
    # awnings, the name board, lamps over it
    y0 = 2.78
    if len(wins) == 2 and door_at == 0.:
        awning(m, -W+.25, W-.25, y0, .05, cloth, 1.05, .46)
    else:
        for a, b in wins:
            awning(m, a-.15, b+.15, y0, .05, cloth, 1.0, .46)
        awning(m, dx-.72, dx+.72, y0+.02, .05, cloth[::-1], .85, .40)
    yb = 3.24
    bw = min(wide-.5, lettering(title, .37)[1]+1.6)
    board = soft(Polygon([(-bw/2, -.36), (bw/2, -.36), (bw/2, .30)]+[(bw/2*math.cos(t), .30+.10*math.sin(t)) for t in np.linspace(0, math.pi, 13)][1:-1]+[(-bw/2, .30)]), .06)
    with placed(m, (0, yb, .10)):
        cut(m, board, -.08, .06, mix(accent, "2a1c18", .15))
        cut(m, board.buffer(-.04), .06, .08, GOLD)
        cut(m, board.buffer(-.065), .08, .085, accent)
        words(m, title, (.0, .055 if sub else -.0), .33 if not sub else .27, MILK, .125, deep=.045, width=bw-1.15)
        if sub:
            words(m, sub, (0, -.225), .105, "ffd98a", .105, "sans", .02, bw-1.3, spread=.35, stout=.5)
        for s in (-1, 1):
            cut(m, disc(s*(bw/2-.32), 0, .245), .085, .10, CREAM, GOLD)
            paint(m, picture(pics[0], .40, (s*(bw/2-.32), 0)), .10, .008)
    for s in (-.55, .55):
        gooseneck(m, s*bw/2, 3.72 if tall > 3.9 else yb+.40, .06, lamp)
    # the top edge and the roof behind it
    if roof == "gable":
        P = tall-.05
        rise = wide*.27
        for z, back in ((0., 0), (-deep, 1)):
            with placed(m, (0, P, z), math.pi*back):
                tri = Polygon([(-W, 0), (W, 0), (0, rise)])
                n = round(rise/.21)
                for i in range(n):
                    a, b = rise*i/n, rise*(i+1)/n
                    g = tri.intersection(box(-W, a, W, b))
                    c = mix(wall, "ffffff" if i % 2 else "5b4338", .04)
                    for q in geoms(g):
                        cut(m, q, .0, .02+.012*(i % 2), c)
                if not back:
                    cut(m, disc(0, rise*.42, .36), .03, .10, trim)
                    cut(m, disc(0, rise*.42, .285), .10, .11, mix(accent, MILK, .85))
                    paint(m, picture(pics[0], .44, (0, rise*.42)), .11, .008)
        L = math.hypot(W+.45, rise*(W+.45)/W); ang = math.atan2(rise, W)
        for s in (-1, 1):
            rows = 7
            for i in range(rows):                       # broad shingle courses, a little uneven
                t0, t1 = i/rows, (i+1)/rows
                for zz in range(8):
                    za, zb = .45-(deep+.9)*zz/8, .45-(deep+.9)*(zz+1)/8
                    c = mix(ROOFS[name], rnd.choice(("ffffff", "3b2f2c")), rnd.random()*.12)
                    x0, x1 = s*L*math.cos(ang)*t0, s*L*math.cos(ang)*t1
                    ya, yb2 = P+rise+.13-L*math.sin(ang)*t0, P+rise+.13-L*math.sin(ang)*t1
                    q = [(x0, ya, za-.012), (x1, yb2+.035, za-.012), (x1, yb2+.035, zb+.012), (x0, ya, zb+.012)]
                    m.fan(q if s > 0 else q[::-1], c)
                    e = [(x1, yb2+.035, za), (x1, yb2-.01, za), (x1, yb2-.01, zb), (x1, yb2+.035, zb)]
                    m.fan(e if s > 0 else e[::-1], c, light=.7)
            for z in (.45, -deep-.45):
                a, b = np.array((0, P+rise+.05, z)), np.array((s*L*math.cos(ang), P+rise+.05-L*math.sin(ang), z))
                d = (b-a)/np.linalg.norm(b-a); up = np.array((-d[1]*s, d[0]*s, 0))*.13
                q = [a-up, b-up, b+up*.75, a+up*.75]
                zz = .07 if z > 0 else -.07
                f = [tuple(p+np.array((0, 0, zz))) for p in q]; g = [tuple(p-np.array((0, 0, zz))) for p in q]
                m.fan(f if (s > 0) == (z > 0) else f[::-1], trim)
                m.fan([f[0], f[1], g[1], g[0]], trim, light=.7)
                m.fan([f[3], f[2], g[2], g[3]], trim, light=1.05)
            m.fan([(0, P+rise-.0, .4), (s*L*math.cos(ang), P+rise-L*math.sin(ang), .4), (s*L*math.cos(ang), P+rise-L*math.sin(ang), -deep-.4), (0, P+rise, -deep-.4)], mix(trim, "6b5b4e", .3), light=.7)
        m.tube([(0, P+rise+.15, .47), (0, P+rise+.15, -deep-.47)], .07, trim, 7)
        top = P+rise+.2
    else:
        # a false front with a step in the middle, as old main streets have them
        mid = wide*.30
        up = .55 if roof == "step" else 0.
        skin(m, -mid, mid, tall, tall+up, 0., wall, rnd) if up else None
        if up:
            m.slab((0, tall+up/2, -.16), (mid*2, up, .26), plain, bevel=.01)
            m.slab((0, tall+up+.05, -.04), (mid*2+.30, .16, .50), trim, bevel=.04)
            for s in (-1, 1):
                m.slab((s*(mid+(W-mid)/2+.03), tall+.05, -.04), (W-mid+.18, .16, .50), trim, bevel=.04)
        else:
            m.slab((0, tall+.05, -.04), (wide+.30, .18, .52), trim, bevel=.04)
        n = round(wide/.42)
        for i in range(n):
            x = -W+wide*(i+.5)/n
            m.slab((x, tall-.10+(up if abs(x) < mid-.05 else 0.), .09), (.12, .15, .16), trim, bevel=.02)
        m.slab((0, tall-.25, -deep/2-.1), (wide-.1, .12, deep-.3), "8d8379", bevel=.02)
        for s in (-1, 1):
            m.slab((s*(W-.03), tall+.0, -deep/2), (.22, .14, deep+.1), trim, bevel=.03)
        m.slab((0, tall+.0, -deep+.02), (wide, .14, .22), trim, bevel=.03)
        m.slab((wide*.22, tall+.15, -deep*.62), (1.1, .72, .9), "b9ab98", bevel=.05)
        top = tall+up+.13
    if topper == "cone":
        big_cone(m, (0, top-.02, -.16))
    # beside the door
    bx = (W-.35) if door_at <= 0 else (-W+.35)
    pot(m, (dx+.98, 0, .62), .19, rnd, blooms, accent)
    if wide > 7:
        bench(m, (bx-(.9 if bx > 0 else -.9), 0, 1.02), 0., trim, accent)
    return m, top


def bench(m, at, yaw, wood, iron):
    with placed(m, at, yaw):
        for z, y in ((-.02, .45), (.12, .46), (.26, .45)):
            m.slab((0, y, z), (1.35, .045, .12), WOODC, bevel=.015)
        for y, z in ((.66, -.16), (.82, -.20)):
            m.slab((0, y, z), (1.35, .12, .045), WOODC, bevel=.015)
        for s in (-1, 1):
            m.tube([(s*.55, 0, .30), (s*.55, .42, .26), (s*.55, .43, -.06), (s*.55, .0, -.16)], .026, "4a4340", 6)
            m.tube([(s*.55, .43, -.08), (s*.55, .90, -.24)], .024, "4a4340", 6)


def big_cone(m, at):
    """A cone as tall as a person on the roof edge."""
    x, y, z = at
    m.lathe(at, [(-.02, .34), (.10, .34), (.14, .27), (.18, .10)], WOODD, 14)
    waf = lambda i, j: HONEY if (i+j) % 2 else "c8843c"                # noqa: E731
    rows = [[(x+r*math.cos(t+i*.25), y+h, z-r*math.sin(t+i*.25)) for t in np.arange(12)*math.tau/12] for i, (h, r) in enumerate(((.12, .06), (.35, .14), (.58, .22), (.81, .30), (1.04, .38)))]
    m.grid(rows, waf, closed=True)
    m.lathe(at, [(1.02, .40), (1.10, .43), (1.16, .40)], HONEY, 14)

    def scoop(h, r, c):
        P = []
        for i in range(6):
            a = -.55+(math.pi/2+.55)*i/5
            P.append([(x+r*math.cos(a)*(1+(.07*math.sin(5*t) if i == 0 else 0))*math.cos(t), y+h+r*math.sin(a), z-r*math.cos(a)*(1+(.07*math.sin(5*t) if i == 0 else 0))*math.sin(t)) for t in np.arange(16)*math.tau/16])
        m.grid(P, c, closed=True, light=lambda i, j: .86+.18*i/5)
    scoop(1.32, .44, ROSE)
    scoop(1.86, .35, MILK)
    m.lathe((x, y+2.22, z), [(-.09, 0), (-.05, .08), (.03, .095), (.09, .06), (.11, 0)], "d8433f", 10)
    m.tube([(x, y+2.31, z), (x+.03, y+2.42, z), (x+.09, y+2.50, z)], .012, "6a4a2c", 5)


ROOFS = {"shop_tandem": "9c5a43", "shop_topsoil": "6f7d74", "shop_sidewall": "7d8a8f", "shop_treehouse": "7f9a63", "shop_farmhouse": "9c5a43", "shop_tipsy": "9c5a43"}
SHOPS = {
    "shop_pink_mamas": dict(title="Pink Mama’s", sub="ICE CREAM", wide=8.0, tall=4.0, wall="f3b6bd", trim=MILK, accent="c9546b", cloth=("e8798c", MILK), pics=("cone",), topper="cone", blooms=(MILK, ROSE, "f2bd3d")),
    "shop_topsoil": dict(title="Topsoil", sub="KITCHEN", wide=9.6, tall=4.1, wall="b0634a", trim="efe3cf", accent="3f6b4c", cloth=("5f8a58", MILK), pics=("plate",), side="brick", roof="flat", blooms=("e8674a", "fff3da", "f2bd3d")),
    "shop_brewery": dict(title="Swamp Rabbit Brewery", sub="TAPROOM", wide=11.5, tall=4.4, wall="a9573f", trim="ead9bd", accent="2c4a63", cloth=("35586f", "ead9bd"), pics=("mug",), side="brick", door_at=-.12),
    "shop_shortfields": dict(title="Shortfields", wide=8.4, tall=4.0, wall="6f97a0", trim=MILK, accent="8a4438", cloth=("c9593f", MILK), pics=("mug", "burger"), roof="flat", door_at=.30),
    "shop_tandem": dict(title="Tandem", sub="CREPERIE  &  COFFEE", wide=9.0, tall=3.9, wall="f0dfb4", trim=MILK, accent=TEAL, cloth=(TEAL, MILK), pics=("crepe", "coffee"), roof="gable", blooms=(ROSE, MILK, GOLD)),
    "shop_sidewall": dict(title="Sidewall Pizza", wide=9.0, tall=4.1, wall="b5674c", trim="efe3cf", accent="2f4f45", cloth=("c8462f", MILK), pics=("pizza",), side="brick"),
    "shop_whistle": dict(title="The Whistle Stop", sub="AT THE AMERICAN CAFE", wide=9.4, tall=4.0, wall="d9c28e", trim="7a3b30", accent="7a3b30", cloth=("9c4636", "f3e4c4"), pics=("plate", "cake"), blooms=(CORAL, GOLD, MILK)),
    "shop_tipsy": dict(title="Tipsy Taco", wide=8.4, tall=4.0, wall="e8a24c", trim=MILK, accent="2f7f78", cloth=("2f9a8c", "f6d27a", "d9583f"), pics=("taco",), roof="step"),
    "shop_treehouse": dict(title="TReehouse Cafe", sub="& STUDIO", wide=8.0, tall=3.9, wall="9db58a", trim=MILK, accent="6a4a34", cloth=("6f9440", MILK), pics=("coffee", "cake"), roof="gable"),
    "shop_farmhouse": dict(title="Farmhouse Tacos", wide=9.0, tall=3.9, wall="f1ead9", trim="55707a", accent="a5402f", cloth=("a5402f", "f1ead9"), pics=("taco",), roof="gable"),
}


def shell(name, d, top):
    """What is walked against, and what is seen from 90 m on: the box, the roof, the colours of the front."""
    W, deep = d["wide"]/2, d.get("deep", 7.5)
    solid = Mesh(name)
    solid.slab((0, (d["tall"]+DEEP)/2, -deep/2+.1), (d["wide"]+.1, d["tall"]-DEEP, deep+.2), CREAM, bevel=0)
    solid.slab(((0 if d.get("door_at", 0.) == 0 else d["door_at"]*W), -.17, .50), (1.7, .42, 1.0), CREAM, bevel=0)
    f = Mesh(name+"_far")
    f.slab((0, (d["tall"]+DEEP)/2, -deep/2), (d["wide"], d["tall"]-DEEP, deep), d["wall"], bevel=.01)
    dx = d.get("door_at", 0.)*W
    for a, b in ((-W+.45, dx-.85), (dx+.85, W-.45)):
        if b-a > 1.1:
            cut(f, box(a, .62, b, 2.36), .03, .03, "d9c79c", kind=LAMP, glow=.36)
    cut(f, box(dx-.5, .06, dx+.5, 2.2), .03, .03, d["accent"])
    n = max(2, round((d["wide"]-.5)/.72)); w = (d["wide"]-.5)/n
    for i in range(n):
        x = -W+.25+i*w
        f.fan([(x, 2.78, .05), (x, 2.24, 1.1), (x+w, 2.24, 1.1), (x+w, 2.78, .05)], d["cloth"][i % len(d["cloth"])])
    bw = min(d["wide"]-.5, lettering(d["title"], .37)[1]+1.6)
    cut(f, box(-bw/2, 2.90, bw/2, 3.60), .06, .16, d["accent"], GOLD)
    words(f, d["title"], (0, 3.26), .30, MILK, .18, deep=0., width=bw-1.15, fine=.012)
    if d.get("roof", "step") == "gable":
        P, rise = d["tall"]-.05, d["wide"]*.27
        for z in (.45, -deep-.45):
            cut(f, Polygon([(-W-.45, P-.12), (W+.45, P-.12), (0, P+rise+.12)]), z-.45*np.sign(z+1), z-.45*np.sign(z+1), d["wall"])
        for s in (-1, 1):
            f.fan([(0, P+rise+.13, .45), (s*(W+.45), P-.10, .45), (s*(W+.45), P-.10, -deep-.45), (0, P+rise+.13, -deep-.45)][::s], ROOFS[name])
    else:
        up = .55 if d.get("roof", "step") == "step" else 0.
        if up:
            f.slab((0, d["tall"]+.3, -.15), (d["wide"]*.6, .72, .3), d["wall"], bevel=.01)
        f.slab((0, d["tall"]+.03, -deep/2), (d["wide"]+.25, .16, deep+.3), d["trim"], bevel=.01)
    if d.get("topper"):
        big_cone(f, (0, top-.02, -.16))
    return solid, f


def scouts():
    """The walk-up window at 2 N Main: pink boards, a hatch with a counter, the name in raised letters under a doughnut."""
    m = Mesh("scouts_window")
    rnd = random.Random(2)
    PINK, DARK = "f3aab6", "3a2f38"
    m.slab((0, 1.62, .0), (2.62, 3.28, .14), "7a4452", bevel=.04)
    siding(m, -1.22, 1.22, .08, 2.42, .08, PINK, rnd, .20, holes=((-.92, .92, 1.10, 2.18),))
    for x in (-1.26, 1.26):
        m.slab((x, 1.60, .10), (.13, 3.10, .14), MILK, bevel=.03)
    m.slab((0, .05, .12), (2.66, .16, .22), "b3a797", bevel=.03)
    window(m, -.92, .92, 1.14, 2.14, .14, MILK, (1, 1), sill=False, glow=.45)
    # shelves with doughnuts behind the counter
    icing = (ROSE, MILK, "8a5a3c", "f0b64c", "9ad0c4")
    for row, y in enumerate((1.36, 1.74)):
        m.slab((0, y-.10, .075), (1.76, .035, .06), "e8cfa8", bevel=.01)
        for i in range(6):
            x = -.72+i*.288
            with placed(m, (x, y+.015, .09)):
                cut(m, disc(0, 0, .098, None, 18).difference(disc(0, 0, .034, None, 10)), 0, .018, "d99a4e")
                c = icing[(i*2+row) % 5]
                cut(m, unary_union([disc(.012*math.cos(k), .012*math.sin(k), .080, None, 14) for k in range(3)]).difference(disc(0, 0, .040, None, 10)), .018, .030, c)
                for k in range(5):
                    a = k*1.256+i
                    cut(m, disc(.060*math.cos(a), .060*math.sin(a), .010, None, 6), .030, .034, icing[(k+i) % 5])
    m.slab((0, 1.06, .34), (2.34, .085, .60), "c08a5a", bevel=.03)
    m.slab((0, 1.115, .34), (2.26, .03, .54), "d9a878", bevel=.012)
    for s in (-1, 1):
        m.tube([(s*.92, .66, .12), (s*.92, .84, .40), (s*.92, 1.01, .52)], .028, "4a4340", 6)
    m.lathe((.82, 1.13, .38), [(0, .055), (.13, .07), (.13, .06), (.03, .05)], MILK, 12)                # a paper cup and napkins
    m.slab((.62, 1.17, .40), (.16, .09, .12), TEAL, bevel=.02)
    awning(m, -1.30, 1.30, 2.50, .12, (ROSE, MILK), .82, .34, .29, .13)
    # the sign, wide enough for its name
    plate = soft(Polygon([(-1.36, 0), (1.36, 0), (1.36, .60)]+[(1.36*math.cos(t), .60+.17*math.sin(t)) for t in np.linspace(0, math.pi, 17)][1:-1]+[(-1.36, .60)]), .07)
    with placed(m, (0, 2.62, .10)):
        cut(m, plate, -.05, .06, "a8485f")
        cut(m, plate.buffer(-.035), .06, .078, MILK)
        cut(m, plate.buffer(-.058), .078, .084, "c9546b")
        words(m, "Scout’s", (.0, .485), .245, MILK, .125, deep=.042)
        words(m, "DOUGHNUTS", (.0, .185), .150, "ffe3b0", .115, "sans", .03, spread=.24)
        for s in (-1, 1):
            with placed(m, (s*1.02, .50, .084)):
                cut(m, disc(0, 0, .165, None, 26).difference(disc(0, 0, .055, None, 14)), 0, .05, "d99a4e")
                cut(m, unary_union([disc(.02*math.cos(k*1.05), .02*math.sin(k*1.05), .135, None, 20) for k in range(6)]).difference(disc(0, 0, .066, None, 14)), .05, .068, ROSE if s < 0 else MILK)
                for k in range(8):
                    a = k*.785+.3
                    cut(m, affinity.rotate(rrect(-.018, -.006, .018, .006, .005), k*50, origin=(0, 0)).buffer(0) if False else affinity.translate(affinity.rotate(rrect(-.018, -.006, .018, .006, .005), k*50, origin=(0, 0)), .102*math.cos(a), .102*math.sin(a)), .068, .075, icing[(k+2) % 5])
    pot(m, (-1.02, 0, .42), .17, rnd, (ROSE, MILK), MILK)
    pot(m, (1.06, 0, .40), .14, rnd, (GOLD, MILK), TEAL)
    return m


if __name__ == "__main__":
    want = sys.argv[1:]
    for name, d in SHOPS.items():
        if want and name not in want:
            continue
        m, top = shop(name, **d)
        solid, f = shell(name, d, top)
        print(name, m.tris, f.tris)
        write(OUT/(name+".glb"), [m.out(), f.out(), solid.solid()])
    if not want or "scouts_window" in want:
        s = scouts(); print("scouts", s.tris); write(OUT/"scouts_window.glb", [s.out()])
