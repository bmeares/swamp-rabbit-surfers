"""Travelers Rest Main Street shops and Scout's order window downtown.

    python3 assets-src/december24/north/shops.py [name ...]   -> game/assets/v3/north/{shop_*,scouts_window}.glb

Front +z at z = 0, floor at y = 0, walls go .9 m into the ground. place_shops.py owns the catalog.
Street details from Love to Explore More's Travelers Rest photo walk (2024), Travelers Rest Here's town
guide, Shortfields' Travelers Rest landing page and Topsoil's About page. Plain type in the game's fonts.
"""
import random, sys
from nkit import *

DEEP = -.9
IRON = "414449"


def canopy(m, a, b, y, drop, colour, far, ribs=True, out=1.06):
    """Sheet metal with a folded lip, or a straight canvas shade."""
    if far:
        m.fan([(a, y, .04), (a, y-drop, out+.04), (b, y-drop, out+.04), (b, y, .04)], colour)
        return
    with placed(m, ((a+b)/2, y, .04), lean=-math.atan2(drop, out)):
        length = math.hypot(out, drop)
        m.slab((0, 0, length/2), (b-a, .08, length), colour, bevel=0.)
        if ribs:
            for x in np.linspace(a+.08, b-.08, round((b-a)/.38)):
                m.slab((x-(a+b)/2, .05, length/2), (.024, .032, length), mix(colour, MILK, .24), bevel=0.)
    m.slab(((a+b)/2, y-drop-.04, out+.04), (b-a+.03, .15, .06), colour, bevel=.01)
    for x in (a+.09, b-.09):
        m.tube([(x, y-drop-.08, .04), (x, y-drop-.08, out)], .025, IRON, 5)


def order_bus(m):
    """A shallow cutout in Tandem's left window bay, behind the menu board. No sidewalk prop."""
    with placed(m, (-2.55, 0, .16)):
        sunny = "ffd034"
        body = soft(Polygon([(-1.56, .24), (1.54, .24), (1.54, 1.54), (-1.27, 1.54), (-1.56, .87)]), .135)
        cut(m, body, -.05, .24, MILK)
        cut(m, body.intersection(box(-2, 0, 2, .91)), .24, .26, sunny)
        cut(m, rrect(-1.36, 1.51, 1.58, 1.63, .055), 0, .25, MILK)
        cut(m, soft(Polygon([(-1.4, .99), (-.74, .99), (-.74, 1.45), (-1.21, 1.45)]), .045), .24, .26, "526564")
        for x in (-1.02, 1.01):
            cut(m, disc(x, .235, .23), .04, .28, "39343a")
            cut(m, disc(x, .235, .135), .28, .30, MILK)
            cut(m, disc(x, .235, .08), .30, .31, "a1b1af")
        for x in (-1.52, 1.51):
            cut(m, rrect(x-.13, .31, x+.13, .41, .04), .08, .29, MILK)
            cut(m, disc(x, .66, .075), .26, .28, "fff9c4" if x < 0 else CORAL)
        cut(m, rrect(-.66, .97, 1.0, 1.46, .045), .24, .265, "51423b")
        cut(m, rrect(1.07, .97, 1.44, 1.46, .045), .24, .265, "526564")
        m.slab((.17, .95, .34), (1.81, .065, .26), WOODC)
        paint(m, picture("coffee", .36, (.58, 1.15)), .27, .008)
        for i in range(4):
            cut(m, box(1.23, .54+.065*i, 1.42, .57+.065*i), .26, .27, "c88326")


def portico(m, x, far):
    """Shortfields' open timber truss, mirrored to follow the existing doorway."""
    pine = "bd8058"
    for s in (-1, 1):
        post = x+s*1.45
        m.slab((post, 1.49, .76), (.19, 2.98, .22), pine, bevel=0.)
        cut(m, Polygon([(x, 4.08), (post+s*.16, 2.96), (post+s*.16, 2.79), (x, 3.91)]), .02, 1., IRON)
        cut(m, Polygon([(x, 3.94), (post, 2.93), (post, 2.76), (x, 3.77)]), .83, 1.02, pine)
        if not far:
            for a, b in (((post, 2.16), (post-s*.54, 2.84)), ((x, 2.84), (x+s*.48, 3.55))):
                cut(m, LineString((a, b)).buffer(.065, cap_style="flat"), .79, .93, pine)
    m.slab((x, 2.83, .87), (3.12, .17, .25), pine, bevel=0.)
    m.slab((x, 3.38, .86), (.14, 1.05, .16), pine, bevel=0.)


def painted_brick(m, x0, x1, y0, y1, z, colour, rnd, holes=()):
    """Thin painted joints in the same hue, through the full breadth of each course."""
    openings = unary_union([box(a, c, b, d) for a, b, c, d in holes])
    cut(m, box(x0, y0, x1, y1).difference(openings), z, z, mix(colour, IRON, .23))
    rows = round((y1-y0)/.145)
    for j in range(rows):
        y = y0+(y1-y0)*j/rows
        for x in np.arange(x0-(j%2)*.22, x1, .44):
            start, end = max(x0, x)+.005, min(x1, x+.44)-.005
            if end-start > .01:
                block = box(start, y+.005, end, y+(y1-y0)/rows-.005)
                cut(m, block.difference(openings), z+.013, z+.013, mix(colour, IRON, rnd.random()*.065))


def frontage(m, name, title, W, dx, wins, trim, accent, pics, sub, far=False):
    """Share the main shapes and lettering across the 85 m switch."""
    def sign(text, x, y, h, colour, z=.11, font="sans", **kw):
        words(m, text, (x, y), h, colour, z, font, deep=0 if far else (.10 if z == .11 else .055),
              fine=.012 if far else .003, **kw)

    if name == "shop_tandem":
        canopy(m, -W, W, 2.97, .47, "e6e6db", far)
        sign(title.upper(), 0, 3.52, .72, MILK, font="serif", spread=.04)
        if not far:
            order_bus(m)
            m.slab((0, 2.46, 1.105), (3.64, .21, .065), MILK, bevel=.018)
            sign(sub, 0, 2.46, .13, INK, 1.16, spread=.22)
    elif name == "shop_brewery":
        # The low stone portal spans the entry and taproom. Only the serving bay has a shade.
        a, b = wins[1]
        m.slab((0, 2.98, .47), (2*W, .22, .94), "786350", bevel=0)
        for x in (-W+.24, dx+.74, W-.24):
            m.slab((x, 1.45, .42), (.46, 2.90, .74), "c9b79e", bevel=0)
            if not far:
                for i in range(15):
                    m.slab((x, .10+i*.19, .80), (.48, .18, .09),
                           ("cab8a0", "e1d6c6", "bdb2a3", "d9c6a8")[i % 4], bevel=.018)
        if far:
            canopy(m, a, b, 2.83, .36, "bca98a", True)
        else:
            awning(m, a, b, 2.83, .04, ("b7a78c", "cabda5"), 1.04, .36, .36, .09)
            for x in (-4., -.7, 2., 4.65):
                gooseneck(m, x, 3.08, .70, "d9d6bf")
        sign(title.upper(), 0, 4.18, .64, "c35d2f", width=2*W-.85, spread=.11)
        if not far:
            sign(sub, 0, 3.53, .21, "604c3d", spread=.38)
    elif name == "shop_shortfields":
        canopy(m, -W, dx-1.52, 3., .25, IRON, far, ribs=False)
        portico(m, dx, far)
        for x in (-W+.16, dx-1.93):
            m.slab((x, 1.36, .84), (.14, 2.72, .15), "744538", bevel=0)
        x = (dx-1.5-W)/2
        cut(m, box(x-1.92, 3.10, x+1.92, 3.94), .02, .18, "82453b", IRON)
        sign(title, x, 3.57, .47, CREAM, .23, "serif", width=3.57, spread=.035)
    elif name == "shop_topsoil":
        sign(title.upper(), 0, 3.40, .62, "267459", spread=.19)
        if far:
            # The bench marks the front edge at distance in lieu of an awning.
            m.slab((W-1.25, .22, .95), (1.35, .44, .30), WOODC, bevel=0)
        else:
            sign(sub, 0, 2.85, .21, "b67624", spread=.36)
            for s in (-1, 1):
                gooseneck(m, s*2.68, 3.82, .18, IRON)
                m.slab((s*3.65, 2.62, .055), (2.3, .11, .11), "f0dfbd")
    elif name == "shop_pink_mamas":
        canopy(m, -W, W, 3.93, .64, "767371", far)
        for s in (-1, 1):
            m.slab((s*(W-.24), 1.65, .91), (.11, 3.30, .11), MILK, bevel=0)
        cut(m, box(-2.96, 2.44, 2.96, 3.04), .06, .16, accent)
        sign(title, 0 if far else -1.04, 2.77, .37, MILK, .21, "serif", width=3.48)
        if not far:
            sign(sub, 1.86, 2.73, .26, MILK, .21, width=1.87)
    elif name == "shop_sidewall":
        canopy(m, -W-.12, W+.12, 3.29, .14, trim, far)
        cut(m, box(-W+.12, 3.37, -.10, 4.61), .02, .27, MILK, IRON)
        sign(title.upper(), -W/2, 4., .44, IRON, .32, width=W-.63, spread=.19)
    elif name == "shop_whistle":
        canopy(m, -W+.12, W-.12, 3.06, .66, "505852", far)
        sign(title, 0, 3.78, .49, IRON, font="serif", width=5.22)
        if not far:
            sign(sub, 0, 3.29, .16, IRON, spread=.20)
    elif name == "shop_treehouse":
        canopy(m, -W, W, 3.54, 1., "393947", far, ribs=False)
        cut(m, box(-3.23, 3.59, 3.23, 4.26), .05, .15, "536983", MILK)
        sign(title if far else title+" "+sub, 0, 3.97, .37, MILK, .20, "serif", width=6.15)
        for x, c in ((-W+.25, GOLD), (W-.25, CORAL)):
            m.slab((x, 1.26, .91), (.115, 2.52, .115), c, bevel=0)
    elif name == "shop_farmhouse":
        canopy(m, -2.65, 2.65, 3.09, .48, "767f7e", far)
        cut(m, box(-2., 4.02, 2., 5.47), .12, .24, "ffe6af", IRON)
        sign(title.upper(), 0, 4.77, .46, "46536a", .29, width=3.7)
        if not far:
            for x in (-1.65, 0., 1.65):
                gooseneck(m, x, 5.56, .16, IRON)
            cord = [(x, 2.37+.18*(x/2.45)**2, 1.095) for x in np.linspace(-2.55, 2.55, 16)]
            m.tube(cord, .011, INK, 4)
            for i in range(15):
                x = (i-7)*.34
                y = (cord[i][1]+cord[i+1][1])/2
                cut(m, Polygon([(x-.15, y), (x, y-.23), (x+.15, y)]), 1.09, 1.10,
                    (ROSE, GOLD, TEAL, CORAL, MILK)[i % 5])
    elif name == "shop_tipsy":
        # Tipsy Taco retains its original multicolour shopfront.
        cloth = ("2f9a8c", "f6d27a", "d9583f")
        bw = min(2*W-.5, lettering(title, .37)[1]+1.6)
        if far:
            n = round((2*W-.5)/.72)
            w = (2*W-.5)/n
            for i in range(n):
                x = -W+.25+i*w
                m.fan([(x, 2.78, .05), (x, 2.24, 1.1), (x+w, 2.24, 1.1), (x+w, 2.78, .05)], cloth[i % len(cloth)])
            cut(m, box(-bw/2, 2.90, bw/2, 3.60), .06, .16, accent, GOLD)
            words(m, title, (0, 3.26), .30, MILK, .18, deep=0., width=bw-1.15, fine=.012)
            return
        awning(m, -W+.25, W-.25, 2.78, .05, cloth, 1.05, .46)
        board = soft(Polygon([(-bw/2, -.36), (bw/2, -.36), (bw/2, .30)]+[(bw/2*math.cos(t), .30+.10*math.sin(t)) for t in np.linspace(0, math.pi, 13)][1:-1]+[(-bw/2, .30)]), .06)
        with placed(m, (0, 3.24, .10)):
            cut(m, board, -.08, .06, mix(accent, "2a1c18", .15))
            cut(m, board.buffer(-.04), .06, .08, GOLD)
            cut(m, board.buffer(-.065), .08, .085, accent)
            words(m, title, (0, 0), .33, MILK, .125, deep=.045, width=bw-1.15)
            for s in (-1, 1):
                cut(m, disc(s*(bw/2-.32), 0, .245), .085, .10, CREAM, GOLD)
                paint(m, picture(pics[0], .40, (s*(bw/2-.32), 0)), .10, .008)
        for s in (-.55, .55):
            gooseneck(m, s*bw/2, 3.72, .06, PINE)


def parapet(m, name, wide, deep, tall, wall, trim, roof, rnd=None):
    """Fold the old gable envelope into a second storey or a high timber fascia."""
    far = rnd is None
    W = wide/2
    if roof == "high":
        # Same eave and ridge limits as the former pitched roof, including fascia and ridge cap.
        eave = .45 if far else .45+.13*.75*math.sin(math.atan(.54))
        back = .45 if far else .52
        top = tall+wide*.27+(.08 if far else .10+.07*math.sin(2*math.tau/7))
        step = .52 if name == "shop_tandem" else 0.
        line = top-step
        timber = name == "shop_farmhouse"
        colour = "937259" if timber else wall
        m.slab((0, (line+tall)/2, -deep/2-.065), (wide, line-tall, deep-.13), colour, bevel=0)
        if far:
            cut(m, box(-W, tall, W, line), .02, .02, colour)
        elif timber:
            for j in range(12):
                for i in range(5):
                    x = (i-2)*wide/5
                    m.slab((x, tall+(j+.5)*.2, .04), (wide/5-.02, .193, .115),
                           rnd.choice(("967962", "977758", "aa8f74", "846d5c")), bevel=0)
        else:
            (bricks if step else siding)(m, -W, W, tall, line, 0., colour, rnd)
        m.slab((0, line-.07, -deep/2), (wide+2*eave, .14, deep+2*back), mix(colour, IRON, .42), bevel=0)
        if step:
            m.slab((0, line+step/2, -.10), (wide*.56, step, .26), wall, bevel=0)
            m.slab((0, top-.045, -.08), (wide*.58, .09, .36), "85513e", bevel=0)
        if not timber:
            for x in ((-2.69, 2.69) if step else (-2.45, 0., 2.45)):
                a, b = x-.69, x+.69
                if far:
                    cut(m, box(a, 4.48, b, 5.70), .06, .06, trim)
                else:
                    m.slab((x, 5.09, .075), (1.53, 1.36, .055), trim, bevel=0)
                    # Glazing in front of the upper masonry. The sill casts its own shadow.
                    window(m, a, b, 4.48, 5.70, .215, trim, (4, 3))
                    if not step:
                        for s in (-1, 1):
                            m.slab((x+s*.87, 5.09, .105), (.27, 1.30, .12), IRON)
        return top

    # Keep each original low roof's bounds, including the rooftop unit and cap.
    stepped = roof == "step"
    raised = .55 if stepped else 0.
    top = tall+raised+.13
    if far:
        bevel = .01 if name == "shop_tipsy" else 0.
        if name == "shop_brewery":
            m.slab((0, tall+.33, -.14), (wide, .66, .28), wall, bevel=0)
            m.slab((0, tall-.1, -deep/2-.15), (wide+.25, .16, deep), wall, bevel=0)
        else:
            if raised:
                m.slab((0, tall+.3, -.15), (wide*.6, .72, .3), wall, bevel=bevel)
            # Keep the roof behind the raised letters across the Whistle Stop parapet.
            inset = .12 if name == "shop_whistle" else 0.
            m.slab((0, tall+.03, -deep/2-inset), (wide+.25, .16, deep+.3-2*inset), trim, bevel=bevel)
        return top
    if name == "shop_brewery":
        m.slab((0, tall+.28, -.14), (wide, .56, .27), wall, bevel=0)
        m.slab((0, top-.06, -.04), (wide+.38, .12, .5), wall)
    elif stepped:
        mid = wide*.30
        skin = bricks if name in ("shop_whistle", "shop_pink_mamas") else siding
        skin(m, -mid, mid, tall, tall+raised, 0., wall, rnd)
        m.slab((0, tall+raised/2, -.16), (mid*2, raised, .26), mix(wall, "5b4338", .06), bevel=.01)
        m.slab((0, tall+raised+.05, -.04), (mid*2+.30, .16, .50), trim, bevel=.04)
        for s in (-1, 1):
            m.slab((s*(mid+(W-mid)/2+.03), tall+.05, -.04), (W-mid+.18, .16, .50), trim, bevel=.04)
        if name == "shop_tipsy":
            n = round(wide/.42)
            for i in range(n):
                x = -W+wide*(i+.5)/n
                m.slab((x, tall-.10+(raised if abs(x) < mid-.05 else 0.), .09), (.12, .15, .16), trim, bevel=.02)
    else:
        m.slab((0, tall+.05, -.04), (wide+.38, .18, .52), wall, bevel=.04)
    m.slab((0, tall-.25, -deep/2-.1), (wide-.1, .12, deep-.3), "8d8379", bevel=.02)
    for s in (-1, 1):
        m.slab((s*(W-.03), tall+.0, -deep/2), (.22, .14, deep+.1), trim, bevel=.03)
    m.slab((0, tall+.0, -deep+.02), (wide, .14, .22), trim, bevel=.03)
    m.slab((wide*.22, tall+.15, -deep*.62), (1.1, .72, .9), "b9ab98", bevel=.05)
    return top


def shop(name, title, wide, tall, wall, trim, accent, pics, side="board", roof="step", sub=None, topper=None, deep=7.5,
         blooms=(CORAL, GOLD, MILK), door_at=0.):
    m = Mesh(name)
    rnd = random.Random(name)
    W = wide/2
    dx = door_at*W
    left, right = (-W+.45, dx-.85), (dx+.85, W-.45)
    wins = [w for w in (left, right) if w[1]-w[0] > 1.1]
    holes = [(a, b, .62, 2.36) for a, b in wins]+[(dx-.52, dx+.52, -1, 2.22)]
    skin = {"board": siding, "brick": bricks, "painted": painted_brick}[side]
    # front, sides, back
    skin(m, -W, W, .30, tall, 0., wall, rnd, holes=holes)
    plain = mix(wall, "5b4338", .06)
    for yaw, half, at in ((math.pi/2, deep/2, (W, 0, -deep/2)), (-math.pi/2, deep/2, (-W, 0, -deep/2)), (math.pi, W, (0, 0, -deep))):
        with placed(m, at, yaw):
            ws = [(-1.0, 1.0, 1.0, 2.2)] if yaw != math.pi else []
            garage = name == "shop_tandem" and yaw != math.pi
            if garage:
                ws = [(x-.99, x+.99, .82, 2.71) for x in (-2.36, 0., 2.36)]
                canopy(m, -half, half, 3.15, .29, "b2b6b2", False, out=.40)
            siding(m, -half, half, .30, tall, 0., "9c9280" if garage else plain, rnd, .30, holes=ws)
            for a, b, c, d in ws:
                window(m, a, b, c, d, 0., trim, (2, 3) if garage else (2, 2))
            m.slab((0, (.30+DEEP)/2, .02), (half*2+.1, .30-DEEP, .16), "a59a8c", bevel=.03)
    m.slab((0, (.30+DEEP)/2, .02), (wide+.12, .30-DEEP, .16), "b3a797", bevel=.03)
    for x in (-W, W):
        for z in (0., -deep):
            m.slab((x, (tall+.2)/2, z+(.02 if z == 0 else -.02)), (.20, tall-.2, .20), trim, bevel=.03)
    # the shopfront
    for i, (a, b) in enumerate(wins):
        n = max(1, int((b-a)/.75))
        bus = name == "shop_tandem" and i == 0
        if name != "shop_tipsy":
            n = min(n, 2)
        shown = [] if bus else [(pics[(i+j) % len(pics)], a+(b-a)*(j+.5)/n, .46) for j in range(n)]
        bars = (max(2, round((b-a)/.8)), 2)
        if name == "shop_tandem":
            bars = (6, 4)
        elif name in ("shop_brewery", "shop_sidewall", "shop_shortfields", "shop_pink_mamas"):
            bars = (max(1, round((b-a)/1.65)), 1)
        window(m, a, b, .62, 2.36, .02, trim, bars, inside=shown)
        if bus:
            continue
        m.slab(((a+b)/2, .46, .07), (b-a+.1, .24, .06), accent, bevel=.02)
        planter(m, ((a+b)/2, 0, .42), min(b-a, 2.1), rnd, blooms, mix(trim, WOODC, .5) if trim != CREAM else WOODC)
    door(m, dx, .06, .03, accent, trim)
    m.slab((dx, -.17, .50), (1.7, .42, 1.0), "cfc3b0", bevel=.04)
    with placed(m, (dx, 1.60, .105)):
        cut(m, rrect(-.20, -.10, .20, .10, .03), 0, .02, CORAL)
        words(m, "OPEN", (0, 0), .085, MILK, .03, "sans", .01)
    frontage(m, name, title, W, dx, wins, trim, accent, pics, sub)
    top = parapet(m, name, wide, deep, tall, wall, trim, roof, rnd)
    if topper == "cone":
        big_cone(m, (0, top-.02, -.16))
    # beside the door
    bx = (W-.35) if door_at <= 0 else (-W+.35)
    pot_x = dx-.98 if name == "shop_brewery" else dx+.98
    pot(m, (pot_x, 0, .62), .19, rnd, blooms, accent)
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


SHOPS = {
    "shop_pink_mamas": dict(title="Pink Mama’s", sub="ICE CREAM", wide=8.0, tall=4.0, wall="b9634d", trim=MILK, accent="e73c88", pics=("cone",), side="brick", topper="cone", blooms=(MILK, ROSE, "f2bd3d")),
    "shop_topsoil": dict(side="painted", title="Topsoil", sub="KITCHEN", wide=9.6, tall=4.1, wall="fff3db", trim=IRON, accent="365c4d", pics=("plate",), roof="flat", blooms=("e8674a", "fff3da", "f2bd3d")),
    "shop_brewery": dict(side="painted", title="Swamp Rabbit Brewery", sub="TAPROOM", wide=11.5, tall=4.4, wall="dde4df", trim=IRON, accent="374541", pics=("mug",), door_at=-.12),
    "shop_shortfields": dict(side="painted", title="Shortfields", wide=8.4, tall=4.0, wall="abb4b9", trim=IRON, accent="6a4030", pics=("mug", "burger"), roof="flat", door_at=.30),
    "shop_tandem": dict(title="Tandem", sub="CREPERIE  &  COFFEE", wide=9.0, tall=3.9, wall="b96b4e", trim=MILK, accent="e5a934", pics=("crepe", "coffee"), side="brick", roof="high", blooms=(ROSE, MILK, GOLD)),
    "shop_sidewall": dict(title="Sidewall Pizza", wide=9.0, tall=4.1, wall="426665", trim="304d4d", accent="476261", pics=("pizza",)),
    "shop_whistle": dict(title="The Whistle Stop", sub="AT THE AMERICAN CAFE", wide=9.4, tall=4.0, wall="dbc6ab", trim=IRON, accent="713729", pics=("plate", "cake"), side="brick", blooms=(CORAL, GOLD, MILK)),
    "shop_tipsy": dict(title="Tipsy Taco", wide=8.4, tall=4.0, wall="e8a24c", trim=MILK, accent="2f7f78", pics=("taco",), roof="step"),
    "shop_treehouse": dict(title="TReehouse Cafe", sub="& STUDIO", wide=8.0, tall=3.9, wall="99bbcb", trim="a35446", accent="6a4a34", pics=("coffee", "cake"), roof="high"),
    "shop_farmhouse": dict(side="painted", title="Farmhouse Tacos", wide=9.0, tall=3.9, wall="798893", trim=MILK, accent="a67242", pics=("taco",), roof="high"),
}


def shell(name, d, top):
    """What is walked against, and what is seen from 85 m on: the box, the roof, the colours of the front."""
    W, deep = d["wide"]/2, d.get("deep", 7.5)
    solid = Mesh(name)
    solid.slab((0, (d["tall"]+DEEP)/2, -deep/2+.1), (d["wide"]+.1, d["tall"]-DEEP, deep+.2), CREAM, bevel=0)
    solid.slab(((0 if d.get("door_at", 0.) == 0 else d["door_at"]*W), -.17, .50), (1.7, .42, 1.0), CREAM, bevel=0)
    f = Mesh(name+"_far")
    f.slab((0, (d["tall"]+DEEP)/2, -deep/2), (d["wide"], d["tall"]-DEEP, deep), d["wall"], bevel=.01 if name == "shop_tipsy" else 0.)
    dx = d.get("door_at", 0.)*W
    wins = [(-W+.45, dx-.85), (dx+.85, W-.45)]
    for a, b in wins:
        if b-a > 1.1:
            cut(f, box(a, .62, b, 2.36), .03, .03, "d9c79c", kind=LAMP, glow=.36)
    cut(f, box(dx-.5, .06, dx+.5, 2.2), .03, .03, d["accent"])
    frontage(f, name, d["title"], W, dx, wins, d["trim"], d["accent"], d["pics"], d.get("sub"), far=True)
    parapet(f, name, d["wide"], deep, d["tall"], d["wall"], d["trim"], d.get("roof", "step"))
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
