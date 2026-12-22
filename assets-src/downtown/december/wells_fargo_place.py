"""The brown-brick block at Main and East Washington Street, with its passage and its courtyard.

A small quarter of a town in one City building (dt_p0214_m0525): the round
brick corner with two cream gables, a lower brick house with a sign over its
awning, a cream portal into a lantern-lit passage, a courtyard with a tree
behind it, and a row of four cream shops down the hill.
Sources (looked at, never copied):
  * photographs of the Main Street side: coursed pale piers on a rough stone
    plinth, tall plate windows with a low rail, black shed awnings, lanterns,
    cream mouldings, balconies with iron rails in the recesses, brick with
    white sashes, cream gables with half-round louvres, the portal with its
    square medallions, planters with a small evergreen;
  * a photograph from the courtyard: brick piers, low brick walls with rowlock
    caps under black rails, brick bands in pale paving, the round tree grate;
  * an aerial: pale roofs, blue-grey metal on the gables, the fan well.
Outline, roofs and gables follow the City block to the decimetre.
There are no names on it. Shops show what they sell on round picture signs.

Writes wells_fargo_place.glb and wells_fargo_place_lod1.glb. Same input, same bytes.
Run: python3 assets-src/downtown/december/wells_fargo_place.py [--out DIR] [--no-hulls] [--open-gate]
"""
import math
import random
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from porch_kit import *
from porch_kit import PLAIN

ID = "wells_fargo_place"
P = (213.904, 16.524, -525.322)
R = [(177.21, -493.39), (185.15, -514.5), (187.97, -513.48), (189.15, -516.69), (185.55, -518.07), (187.94, -524.26),
     (191.35, -522.97), (192.86, -526.39), (189.65, -527.6), (192.47, -535.64), (194.04, -534.98), (195.89, -539.5),
     (194.24, -540.01), (195.45, -543.57), (197.02, -542.97), (198.16, -545.97), (196.68, -546.54), (201.2, -558.86),
     (202.72, -558.0), (204.0, -561.38), (202.4, -561.58), (203.86, -565.35), (204.92, -566.72), (207.15, -568.13),
     (210.24, -567.83), (213.19, -566.65), (212.64, -565.04), (215.67, -563.9), (216.29, -565.59), (228.59, -561.11),
     (227.97, -559.31), (230.96, -558.06), (231.51, -559.55), (236.72, -557.6), (236.17, -556.18), (239.19, -555.01),
     (239.67, -556.46), (250.0, -552.7), (268.67, -545.74), (264.11, -533.59), (241.2, -542.04), (237.78, -533.23),
     (219.05, -540.28), (214.27, -538.2), (207.21, -519.88), (229.63, -511.43), (217.42, -479.09), (212.48, -480.16)]
OPEN_GATE = "--open-gate" in sys.argv

BROWN = "a2694f"       # the brick, browner than the photograph's orange sun
DEEP = "8a5140"        # brick in the shade of the recesses
JAMB = "7f4c3e"
PALE = "e3d3b7"        # cast-stone piers
ROUGH = "c9b594"       # rock-faced plinth
CREAM_ = "f3e6cb"      # mouldings, balconies
STUCCO = "eedfc1"      # gables, frieze, the southern shops
AWNING = "3c3143"      # black in the street, plum here
FRAME = "54444a"
SLATE = "7b8f9b"       # metal roofs
ROOF = "d3c3a6"
CAP = "bfae97"
WOODEN = "b78a60"
PAVE = ("a8705c", "9a6353")
FLAG = "d8c8ab"        # pale paving

N_TOP, M_TOP, S_TOP, I_TOP, E_TOP = 15.95, 12.40, 9.90, 9.50, 12.90
STREET, SIDE, HIDDEN = 0, 1, 2


def seed(*key):
    return room(ID, *key)


def ground_at(x, z, lift=.17):
    """The pavement at a point of the world, relative to the model's base."""
    return terrain(x, z)-P[1]+lift


def graded(f, n=2, lift=.17, out=.6):
    xs = [f.width*i/(n-1) for i in range(n)]
    ys = []
    for x in xs:
        px, _, pz = f.point(x, 0., out)
        ys.append(ground_at(px+P[0], pz+P[2], lift))
    return lambda x: float(np.interp(x, xs, ys))


def local(x, z):
    return x-P[0], z-P[2]


# --- walls ----------------------------------------------------------------------------------------------------
def brick(f, y0, y1, colour=BROWN, a=0., b=None, foot=.04, eaves=.14):
    b = f.width if b is None else b
    f.wall([(a, y0), (b, y0), (b, y1), (a, y1)], colour, BRICK, light=ground_tone(y0, y1, foot, eaves), cuts=(y1-1.5,))


def sashes(f, xs, levels, key, w=1.12, grade=STREET, stone=CREAM_, deep=.15):
    """White sash windows with their small panes, a cream lintel and a sill."""
    for level, (y, h) in enumerate(levels):
        for i, x in enumerate(xs):
            window(f, x, y, w, h, seed(key, round(x, 1), level), deep=deep, stone=stone, jamb=JAMB, head="flat" if grade == STREET else "ears",
                   split=False, cheap=grade, t=.24, ear=.14, drop=0.)


def plate(f, a, b, y, h, z, s, rail=None):
    """Plate glass in a dark frame. Below the rail the panes are lower and quieter."""
    split = rail is not None and rail-y > .25
    if f.low:
        shop_glass(f, a, b, y, h, z, s)
        return
    t = .075
    f.face(((a, y, z), (b, y, z), (b, h, z), (a, h, z)), FRAME, mapping=[PLAIN]*4)
    shop_glass(f, a+t, b-t, rail+.05 if split else y+t, h-t, z+.012, s)
    if split:
        c = (a+b)/2
        for p, q in ((a+t, c-.03), (c+.03, b-t)):
            f.face(((p, y+t, z+.012), (q, y+t, z+.012), (q, rail-.05, z+.012), (p, rail-.05, z+.012)), "9fb3ab", WINDOW, s,
                   mapping=((.2, .94), (.44, .94), (.44, .62), (.2, .62)))


def shop_door(f, c, y, s, w=1.05, h=2.35, leaf="4f6a68", deep=.42, transom=.55, plain=False):
    """A glazed door set back from the wall, a lit pane above it and a worn brass plate."""
    a, b = c-w/2-.10, c+w/2+.10
    top = y+h+transom
    if f.low:
        f.face(((a, y, .02), (b, y, .02), (b, top, .02), (a, top, .02)), leaf)
        return
    f.cut(rect(a, b, y, top))
    f.jambs(rect(a, b, y, top), 0., -deep, PALE, light=.88)
    f.face(((a, y, 0.), (b, y, 0.), (b, y, -deep), (a, y, -deep)), ROUGH, light=.9)
    z = -deep
    f.face(((a, y, z), (b, y, z), (b, top, z), (a, top, z)), FRAME)
    f.bar(c-w/2, c+w/2, y+.02, y+h, z, z+.05, leaf, top=False, bottom=False, ends=not plain)
    f.face(((c-w*.32, y+.62, z+.056), (c+w*.32, y+.62, z+.056), (c+w*.32, y+h-.2, z+.056), (c-w*.32, y+h-.2, z+.056)), "a9b0a0", WINDOW, s,
           mapping=((.2, .94), (.44, .94), (.44, .56), (.2, .56)))
    shop_glass(f, a+.06, b-.06, y+h+.08, top-.06, z+.03, s, False)
    if plain:
        return
    f.face(((c-w*.36, y+.10, z+.056), (c+w*.36, y+.10, z+.056), (c+w*.36, y+.28, z+.056), (c-w*.36, y+.28, z+.056)), GILT)
    f.bar(c+w*.36, c+w*.42, y+1.0, y+1.28, z+.05, z+.12, GILT, top=False)


def piers(f, xs, w, ground, rail, top, teeth=True):
    """Pale coursed piers with toothed edges; below the rail they are rough and a little wider."""
    if f.low:
        return
    for x in xs:
        g = ground(x+w/2)
        f.bar(x-.03, x+w+.03, g-.5, rail-.10, 0., .13, ROUGH, STONE, top=False, bottom=False, light=.95)
        f.bar(x-.08, x+w+.08, rail-.10, rail+.05, 0., .21, CREAM_, bottom=rail > 3.)
        f.bar(x, x+w, rail+.05, top, 0., .09, PALE, STONE, top=False, bottom=False)
        if teeth:
            n = int((top-rail-.05)/.48/2)
            for i in range(n):
                y = rail+.05+(2*i+1)*.48
                f.face(((x-.075, y, .10), (x+w+.075, y, .10), (x+w+.075, y+.46, .10), (x-.075, y+.46, .10)), mix(PALE, CREAM_, .5), light=1.02)


def shopfront(f, key, bays, *, head, rail, top, pier=.72, sill=(.95, .42), doors=(), teeth=True, boxes=(), leaf="4f6a68", lit=None):
    """Tall windows between stone piers on a plinth that takes up the slope of the street."""
    ground = graded(f)
    w = f.width
    pitch = (w-pier)/bays
    for i in range(bays):
        a, b = pier+i*pitch, (i+1)*pitch
        c = (a+b)/2
        g = ground(c)
        y = g+sill[0]+(sill[1]-sill[0])*c/w
        s = seed(key, "shop", i)*.5 if lit is None else lit
        if i in doors:
            shop_door(f, c, g+.03, s, 1.15, 2.35, leaf)
            if not f.low and b-a > 2.4:
                for p, q in ((a+.05, c-.80), (c+.80, b-.05)):
                    f.cut(rect(p, q, g+.6, head))
                    f.jambs(rect(p, q, g+.6, head), 0., -.2, PALE, light=.86, skip_floor=False)
                    shop_glass(f, p, q, g+.6, head, -.2, s, False)
                    frame(f, p, q, g+.6, head, -.18, FRAME, .06)
            continue
        if f.low:
            shop_glass(f, a, b, y, head, .03, s)
            continue
        f.cut(rect(a, b, y, head))
        f.jambs(rect(a, b, y, head), 0., -.22, PALE, light=.86)
        plate(f, a, b, y, head, -.2, s, rail)
        f.bar(a, b, g-.5, y-.09, 0., .09, ROUGH, STONE, top=False, bottom=False, ends=False, light=.93)
        f.bar(a, b, y-.11, y+.02, -.22, .17, CREAM_, ends=False, light=.98)
        if i in boxes:
            flower_box(f, (a+b)/2, y+.02, (b-a)*.74, .10, (key, i))
    lo = min(ground(0), ground(w))
    f.wall([(0, -2.), (w, -2.), (w, top), (0, top)], PALE, STONE, light=ground_tone(ground, top, .14, .05), cuts=(lo+.9,))
    piers(f, [i*pitch for i in range(bays+1)], pier, ground, rail, top, teeth)
    return ground, pitch


def flower_box(f, c, y, w, z, key, colours=("e98f7c", "f2c14e", "fff0c4")):
    """Leaves and felt-button flowers in a painted box."""
    f.bar(c-w/2, c+w/2, y, y+.22, z-.13, z+.13, "7d4b3c", bottom=False)
    n = max(1, round(w/.8))
    rng = random.Random("box %s" % (key,))
    for i in range(n):
        x = c-w/2+w*(i+.5)/n
        dome(f.mesh, f.point(x, y+.20, z+.02), (w/n*.60, .24, .20), "6f8d47" if i % 2 else LEAF, ("fb", key, i), .13, 7, 2, sink=.3)
    blossoms(f, [(c-w/2+w*(i+.5)/(2*n), z+.12, y+.33+rng.uniform(-.05, .07), (0., .6, 1.)) for i in range(2*n)], colours, ("fb", key), .075)


def balcony(f, a, b, y, front, out, key, rich=True, seat=False):
    """A cream slab with a stepped edge and an iron rail; the crossed panel sits in its middle. `front` is the line of the street wall."""
    if f.low:
        f.bar(a, b, y-.25, y+.05, 0., out, CREAM_, ends=False)
        f.face(((a, y+.05, out), (b, y+.05, out), (b, y+1.05, out), (a, y+1.05, out)), "5f4c52", FRET, .95, mapping=((0, 1), (2, 1), (2, 0), (0, 0)))
        return
    f.bar(a, b, y-.32, y-.08, 0., out-.10, CREAM_, top=False, light=.97)
    f.bar(a-.02, b+.02, y-.09, y+.05, 0., out, CREAM_)
    c, h, z = (a+b)/2, y+1.08, out-.07
    if rich:
        m = .52
        for p, q in ((a+.02, c-m), (c+m, b-.02)):
            railing(f, p, q, y+.05, h, z, pitch=.27, posts=False, thick=.045, light=True)
        for x in (c-m, c+m):
            f.face(((x-.03, y+.05, z+.02), (x+.03, y+.05, z+.02), (x+.03, h, z+.02), (x-.03, h, z+.02)), IRON)
        f.bar(c-m, c+m, h-.06, h, z-.035, z+.035, IRON, ends=False, bottom=False)
        for s in (1, -1):
            f.face(((c-m, y+.56-.44*s-.025, z), (c-m, y+.56-.44*s+.025, z), (c+m, y+.56+.44*s+.025, z), (c+m, y+.56+.44*s-.025, z)), IRON)
        n = 8
        for i in range(n):
            p, q = math.tau*i/n, math.tau*(i+1)/n
            f.face([(c+r*math.cos(t), y+.56+r*math.sin(t), z+.004) for r, t in ((.26, p), (.26, q), (.20, q), (.20, p))], IRON, mapping=[PLAIN]*4)
    else:
        railing(f, a+.02, b-.02, y+.05, h, z, pitch=.36, posts=False, thick=.055, light=True)
    for x, back in ((a+.02, False), (b-.02, True)):
        t = f.turn(x, z if back else front, back=back)
        railing(t, 0., z-front, y+.05, h, 0., pitch=.30, posts=False, thick=.045, light=True)
        f.bar(x-.035, x+.035, y+.05, h+.05, z-.035, z+.035, IRON, bottom=False)
    if seat:
        chair(f, c-.75, front+.35, y+.05, .5, "8f5a50")
        pot_plant(f, b-.42, front+.45, y+.05, 1.25, key=key)


def recess(mesh, low, i, key, top, colour=DEEP, y0=7.05, levels=((8.25, 10.05), (11.85, 13.65)), floors=(7.42, 11.15), reach=2.55, stone_top=6.2,
           inside="door", rich=True, seats=()):
    """A brick recess between two bays: a door at the bottom, balconies above, everything in warm shade."""
    pens = [Pen(mesh, R[i+k], R[i+k+1], P, low) for k in range(3)]
    for k, f in enumerate(pens):
        w = f.width
        c = w/2
        g = graded(f, lift=.17, out=.3)
        if k == 1 and inside == "door":
            shop_door(f, c, g(c)+.03, seed(key, "door")*.4, 1.2, 2.45, "6b4038", .30, .6)
            if not low:
                lamp(f, c+w*.34, g(c)+2.55, .24, 1.15, plain=True)
        elif k == 1:
            a, b, y = .45, w-.45, g(c)+.95
            if low:
                shop_glass(f, a, b, y, 5.4, .03, .3)
            else:
                f.cut(rect(a, b, y, 5.4))
                f.jambs(rect(a, b, y, 5.4), 0., -.2, PALE, light=.86, skip_floor=False)
                plate(f, a, b, y, 5.4, -.18, seed(key, "win")*.5)
        f.wall([(0, -2.), (w, -2.), (w, stone_top), (0, stone_top)], mix(PALE, "b08a70", .3), STONE, light=ground_tone(g, stone_top, .2, .1))
        if k == 1:
            for (y, h), floor in zip(levels, floors):
                window(f, c, floor+.06, min(2.1, w-1.1), h+.1, seed(key, "french", floor), deep=.14, stone=CREAM_, jamb=JAMB, head="flat", sill=False,
                       split=False, t=.2, shades=False, tint="c9d6cc")
        f.wall([(0, stone_top), (w, stone_top), (w, top), (0, top)], colour, BRICK, light=ground_tone(y0, top, 0., .16))
    f = pens[1]
    front = pens[0].width
    for n, floor in enumerate(floors):
        balcony(f, .03, f.width-.03, floor, front-.05, reach, (key, n), rich, n in seats)
    return pens


def pediment(f, base, apex, vent=True, back=1.7, over=.34, ribs=5):
    """A cream gable with a half-round louvre under a metal roof."""
    w = f.width
    c = w/2
    hole = arched(c-1.25, c+1.25, base+.62, base+.80, 1.18, 8 if not f.low else 5)
    face = Polygon([(0, base-.02), (w, base-.02), (c, apex)])
    if vent:
        if f.low:
            f.region(Polygon(hole), .03, "6a5a60")
        else:
            face = face.difference(Polygon(hole))
            f.jambs(hole, 0., -.22, CREAM_, light=.85, skip_floor=False)
            f.region(Polygon(hole), -.22, "4d414b")
            for i in range(5):
                y = base+.70+.24*i
                r = 1.25 if y < base+.8 else 1.25*math.sqrt(max(0., 1-((y+.12-base-.80)/1.18)**2))
                if r > .1:
                    f.face(((c-r, y, -.05), (c+r, y, -.05), (c+r, y+.17, -.20), (c-r, y+.17, -.20)), "b9a48d", light=[.9, .9, 1.05, 1.05])
            # the moulding around it
            n = 8
            for i in range(n):
                p, q = math.pi*i/n, math.pi*(i+1)/n
                f.face([(c+(1.25+d)*math.cos(t), base+.80+(1.18+d)*math.sin(t), .05) for d, t in ((0., p), (.17, p), (.17, q), (0., q))],
                       CREAM_, light=1. if i % 2 else .96, mapping=[PLAIN]*4)
            f.bar(c-1.5, c+1.5, base+.48, base+.62, 0., .12, CREAM_, bottom=False)
    f.region(face, 0., STUCCO, light=lambda x, y: .93+.09*(y-base)/(apex-base))
    slope = (apex-base)/c
    k = math.hypot(1., slope)
    t = .30
    for s in (-1, 1):
        def q(u, d, z):                     # u from the eave (0) to the ridge (1), d across the slope
            x = c*u-over*.9*(1-u)
            return (x if s < 0 else w-x), base+slope*x+d*k, z
        def quad(*pts, colour=CREAM_, light=1., **kw):
            f.face(pts if s < 0 else tuple(reversed(pts)), colour, light=light, mapping=[PLAIN]*4, **kw)
        quad(q(0, -.16, over), q(1, -.16, over), q(1, t-.16, over), q(0, t-.16, over))
        if not f.low:
            quad(q(0, -.16, 0.), q(1, -.16, 0.), q(1, -.16, over), q(0, -.16, over), light=.72)
            quad(q(0, -.30, .10), q(1, -.30, .10), q(1, -.16, .10), q(0, -.16, .10), light=.94)
        quad(q(0, t-.14, over+.03), q(1, t-.14, over+.03), q(1, t-.14, -back), q(0, t-.14, -back), colour=SLATE, light=1.02)
        if not f.low:
            for i in range(ribs):
                u = (i+.5)/ribs
                quad(q(u-.006, t-.09, over+.03), q(u+.006, t-.09, over+.03), q(u+.006, t-.09, -back), q(u-.006, t-.09, -back), colour=mix(SLATE, "dfe3df", .35))
    f.face(((w, base-.4, -back), (0, base-.4, -back), (0, base, -back), (c, apex, -back), (w, base, -back)), STUCCO, light=.85)


# --- the parts ------------------------------------------------------------------------------------------------
N_LEVELS = ((8.25, 10.05), (11.90, 13.70))
M_LEVELS = ((7.05, 8.70), (9.95, 11.35))
E_LEVELS = ((7.25, 8.85), (10.15, 11.65))


def gable_bay(mesh, low, i, key, sill, grade=STREET, apex=18.8, base=15.95, boxes=()):
    """One of the two bays with a gable: four tall shop windows, eight sashes, a cream pediment."""
    f = Pen(mesh, R[i], R[i+1], P, low)
    rail = 3.86
    ground, pitch = shopfront(f, key, 4, head=6.0, rail=rail, top=6.25, sill=sill, boxes=boxes, teeth=grade == STREET)
    w = f.width
    xs = [.36+pitch*(j+.5) for j in range(4)]
    sashes(f, xs, N_LEVELS[:1], key, 1.18, grade)
    sashes(f, xs, N_LEVELS[1:], key+"up", 1.18, grade if low else SIDE)
    brick(f, 6.25, 15.1)
    pediment(f, base, apex)
    if low:
        awning(f, .5, w-.5, 6.5, .95, 1.25, AWNING)
        return f
    for a, b in ((.52, w/2-.12), (w/2+.12, w-.52)):
        awning(f, a, b, 6.62, 1.0, 1.28, AWNING)
    for x in (pitch, 3*pitch) if grade == STREET else (2*pitch,):
        lamp(f, x+.36, 4.72, .34, 1.15, plain=True)
    return f


def corner(mesh, low):
    """The round corner: glass all round under one long awning, the door in its middle."""
    pens = [Pen(mesh, R[i], R[i+1], P, low) for i in range(20, 25)]
    head, rail, top = 6.0, 4.35, 6.25
    for k, f in enumerate(pens):
        w = f.width
        g = graded(f)
        if k == 2:
            shop_door(f, w/2, g(w/2)+.03, .1, 1.35, 2.45, "4f6a68", .35, .72)
        elif k != 1:
            a, b = .42, w-.42
            y = g(w/2)+.62
            if low:
                shop_glass(f, a, b, y, head, .03, .2)
            else:
                f.cut(rect(a, b, y, head))
                f.jambs(rect(a, b, y, head), 0., -.22, PALE, light=.86)
                plate(f, a, b, y, head, -.2, .12+.05*k, rail)
                f.bar(a, b, g(w/2)-.5, y-.09, 0., .09, ROUGH, STONE, top=False, bottom=False, ends=False, light=.93)
                f.bar(a, b, y-.11, y+.02, -.22, .17, CREAM_, ends=False)
        f.wall([(0, -2.), (w, -2.), (w, top), (0, top)], PALE, STONE, light=ground_tone(g, top, .14, .05), cuts=(g(0)+.9,))
        if k != 1:
            sashes(f, [w/2], N_LEVELS, ("corner", k), 1.12 if k != 2 else 1.0)
        brick(f, 6.25, 15.1)
    ring = R[20:26]
    sweep(mesh, ring, P, [(1.30, 5.34, "efe0c3", 1.), (1.30, 5.39, AWNING, .9), (1.29, 5.64, AWNING, 1.02), (.02, 6.62, AWNING, 1.)], closed=False)
    if not low:
        for f, x in ((pens[0], .2), (pens[1], .87), (pens[3], .12)):
            lamp(f, x, 4.75, .34, 1.15, plain=True)
    return pens


def brick_house(mesh, low):
    """The lower brick house: a dark board with pictures over a black awning, a smaller bay beside it."""
    f = Pen(mesh, R[8], R[9], P, low)
    w = f.width
    ground = graded(f)
    pier = .62
    head, top = 4.2, 4.9
    third = (w-pier)/3
    for i in range(3):
        a, b = pier+i*third, (i+1)*third
        c = (a+b)/2
        g = ground(c)
        if i == 1:
            shop_door(f, c, g+.03, .15, 1.1, 2.3, "4f6a68", .5, .45)
            continue
        y = g+.62
        if low:
            shop_glass(f, a, b, y, head, .03, .2)
            continue
        vitrine(f, a, b, y, head, .2+.1*i, ("sweets", "cakes")[i > 1], "6d4a44")
        f.bar(a, b, g-.5, y-.09, 0., .09, ROUGH, STONE, top=False, bottom=False, ends=False, light=.93)
        f.bar(a, b, y-.11, y+.02, -.1, .17, CREAM_, ends=False)
    f.wall([(0, -2.), (w, -2.), (w, top), (0, top)], PALE, STONE, light=ground_tone(ground, top, .14, .05), cuts=(ground(0)+.9,))
    piers(f, [i*third for i in range(4)], pier, ground, 2.75, top)
    f.wall([(0, top), (w, top), (w, 6.0), (0, 6.0)], STUCCO, PAINT)
    a, b = w/2-2.55, w/2+2.55
    f.bar(a, b, 5.02, 5.92, 0., .09, "f7ecd8")
    if not low:
        f.face(((a+.10, 5.12, .10), (b-.10, 5.12, .10), (b-.10, 5.82, .10), (a+.10, 5.82, .10)), "3f5550")
        for x, kind in ((w/2-1.7, "cone"), (w/2-.57, "cup"), (w/2+.57, "cone"), (w/2+1.7, "cup")):
            s = Pen.at(mesh, 0, 0)
            s.x, _, s.z = f.point(x, 0, 0)
            s.dx, s.dz, s.lift = f.dx, f.dz, 5.475
            picture(s, kind, .11)
        lamp(f, .31, 3.62, .32, 1.1, plain=True)
        lamp(f, w-.31, 3.62, .32, 1.1, plain=True)
    awning(f, .45, w-.45, 4.98, .92, 1.25, AWNING)
    sashes(f, [w*(j+.5)/4 for j in range(4)], M_LEVELS, "m", 1.10)
    brick(f, 6.0, 11.9)
    # the narrow bay beside the recess
    f = Pen(mesh, R[12], R[13], P, low)
    w = f.width
    g = graded(f)
    y = g(w/2)+.75
    if low:
        shop_glass(f, .5, w-.5, y, 4.75, .03, .3)
    else:
        f.cut(rect(.55, w-.55, y, 4.75))
        f.jambs(rect(.55, w-.55, y, 4.75), 0., -.22, PALE, light=.86)
        plate(f, .55, w-.55, y, 4.75, -.2, .3, 3.1)
        f.bar(.55, w-.55, y-.11, y+.02, -.22, .17, CREAM_, ends=False)
    f.wall([(0, -2.), (w, -2.), (w, 4.9), (0, 4.9)], PALE, STONE, light=ground_tone(g, 4.9, .14, .05), cuts=(g(0)+.9,))
    piers(f, [0., w-.5], .5, g, 3.1, 4.9)
    f.wall([(0, 4.9), (w, 4.9), (w, 6.0), (0, 6.0)], STUCCO, PAINT)
    awning(f, .3, w-.3, 5.35, .9, 1.15, AWNING)
    sashes(f, [w/2], M_LEVELS, "m0", 1.3)
    brick(f, 6.0, 11.9)
    recess(mesh, low, 9, "mr", 11.9, y0=6.0, levels=((7.05, 8.70), (9.95, 11.35)), floors=(6.62, 9.55), reach=2.45, stone_top=4.9, seats=(0,))


# --- what stands in the windows ---------------------------------------------------------------------------------
def vitrine(f, a, b, y, h, s, goods, wood, deep=.62):
    """A real shop window: a lit back wall, a board, and things on it that move against each other as you pass."""
    f.cut(rect(a, b, y, h))
    f.jambs(rect(a, b, y, h), 0., -deep, mix(wood, "f0dcb8", .35), light=.9)
    f.face(((a, y, 0.), (b, y, 0.), (b, y, -deep), (a, y, -deep)), WOODEN, light=1.05)
    if goods == "books":
        f.face(((a, y, -deep), (b, y, -deep), (b, h, -deep), (a, h, -deep)), "8fa3a0", BOOKS, s)
    else:
        shop_glass(f, a, b, y, h, -deep, s, False)
    frame(f, a, b, y, h, -.05, wood, .085)
    c = (a+b)/2
    f.face(((c-.03, y+.08, -.05), (c+.03, y+.08, -.05), (c+.03, h-.08, -.05), (c-.03, h-.08, -.05)), wood)
    rng = random.Random("vitrine %s" % goods)
    w = b-a
    if goods == "books":
        x = a+.18
        while x < c-.15:
            t, hh = rng.uniform(.05, .085), rng.uniform(.24, .34)
            f.bar(x, x+t, y, y+hh, -.42, -.20, ("8f4a43", "4f7a78", "d9a24f", "6d5a7d", "e7d3b2")[rng.randrange(5)], bottom=False)
            x += t+.008
        cat(f, c+w*.30, y, -.30)
    elif goods == "bread":
        for i in range(5):
            x = a+w*(i+.6)/5.2
            dome(f.mesh, f.point(x, y+.10+.30*(i % 2), -.30), (.20, .13, .14), ("c98a4b", "d9a05f", "b5753c")[i % 3], ("loaf", i), .05, 7, 2, sink=.5)
            if i % 2:
                f.bar(x-.27, x+.27, y+.0, y+.30, -.46, -.14, "e8d3ad", bottom=False)
    elif goods == "cakes":
        for i, c1 in enumerate(("f3b7ae", "fbeed4", "cfe0c0")):
            x = a+w*(i+.5)/3
            f.lathe(x, -.32, [(y, .13), (y+.03, .15), (y+.05, .04), (y+.24, .04), (y+.26, .19, "f7ecd8"), (y+.40, .18, c1), (y+.42, 0., c1)], "f7ecd8", 7)
            dome(f.mesh, f.point(x, y+.45, -.32), .045, "c9584a", ("cherry", i), 0., 5, 2)
    elif goods == "sweets":
        for i in range(4):
            x = a+w*(i+.5)/4
            c1 = ("f2c14e", "e98f7c", "a9c7b0", "f3b7ae")[i]
            f.lathe(x, -.30, [(y, .10), (y+.24, .11), (y+.30, .06, "8f5a50"), (y+.36, .06, "8f5a50"), (y+.38, 0., "8f5a50")], c1, 6)
    elif goods == "flowers":
        for i in range(4):
            x = a+w*(i+.5)/4
            c1 = ("f4d9c4", "e98f7c", "f2c14e", "d9a0b4")[i]
            f.lathe(x, -.32, [(y, .09), (y+.26, .13)], ("6f8f8b", "d9c4a0")[i % 2], 6)
            dome(f.mesh, f.point(x, y+.46, -.32), (.20, .22, .20), c1, ("bunch", i), .16, 7, 2, sink=.5, sun="fff0cf")
    elif goods == "wheel":
        bicycle(f, c, -.30, y, 0., "4f7a78", .02)


def cat(f, x, y, z, coat="d99a5c"):
    """The shop's cat, asleep in the sun."""
    dome(f.mesh, f.point(x, y+.09, z), (.23, .13, .15), coat, "cat body", .05, 8, 2, sink=.5, sun="f0c07e")
    dome(f.mesh, f.point(x-.19, y+.10, z+.06), (.095, .085, .085), coat, "cat head", .0, 7, 2, sink=.6, sun="f0c07e")
    for d in (-.05, .03):
        f.face(((x-.19+d-.025, y+.15, z+.08), (x-.19+d+.03, y+.155, z+.08), (x-.19+d, y+.225, z+.07)), coat)
    f.tube((x+.18, y+.04, z+.08), (x-.05, y+.035, z+.17), (.03, .02), mix(coat, "8f5a3c", .3), 4)


def southern_shops(mesh, low):
    """Four small cream shops down the hill, each with its own floor, awning and window."""
    f = Pen(mesh, R[0], R[1], P, low)
    w = f.width
    ground = graded(f, 6)
    pier = .62
    pitch = (w-pier)/4
    shops = (("flowers", "flower", "56786a", AWNING, None), ("books", "book", "7a4640", "44605f", None),
             ("bread", "loaf", "8a5f3f", "b5604c", "f3e6cb"), ("wheel", "wheel", "3f5f63", AWNING, None))
    for i, (goods, sign, wood, cloth, stripe) in enumerate(shops):
        a, b = pier+i*pitch, (i+1)*pitch
        g = ground((a+b)/2)
        head = g+2.98
        d = a+.95 if i % 2 else b-.95                  # doors in pairs, windows in pairs
        p, q = (a+1.80, b-.12) if i % 2 else (a+.12, b-1.80)
        y = g+.62
        shop_door(f, d, ground(d)+.03, .2, 1.05, 2.2, wood, .55, .48)
        if low:
            shop_glass(f, p, q, y, head, .03, .1+.1*i)
        else:
            vitrine(f, p, q, y, head, .08+.1*i, goods, wood)
            f.bar(p-.10, q+.10, g-.4, y-.08, 0., .07, wood, top=False, bottom=False)
            for k in range(3):
                u = p+(q-p)*(k+.5)/3
                m = (q-p)/6-.12
                f.face(((u-m, g+.16, .075), (u+m, g+.16, .075), (u+m, y-.18, .075), (u-m, y-.18, .075)), mix(wood, "f0dcb8", .16))
            f.bar(p-.14, q+.14, y-.09, y+.02, -.05, .14, CREAM_)
        awning(f, a+.02, b-.02, head+.86, .84, 1.18, cloth, stripe=stripe)
        hanging_sign(f, a+.08 if i % 2 else b-.08, head+1.55, sign, ("4a5d5c", "6b3f3d", "4a5d5c", "6b3f3d")[i])
    top = 5.35
    f.wall([(0, -2.), (w, -2.), (w, top), (0, top)], STUCCO, PAINT, light=ground_tone(ground, top, .16, .06), cuts=(1.6,))
    if not low:
        for i in range(5):
            x = i*pitch
            g = ground(x+pier/2)
            f.bar(x, x+pier, g-.5, top, 0., .13, PALE, STONE, top=False, bottom=False)
            f.bar(x-.05, x+pier+.05, g-.5, g+.62, 0., .18, ROUGH, STONE, bottom=False)
            if i < 4 and i != 0:
                lamp(f, x+pier/2, g+3.1, .36, 1.05, plain=True)
        lamp(f, pier/2, ground(0)+3.1, .36, 1.05, plain=True)
    xs = [pier/2+pitch*(i+d) for i in range(4) for d in (.30, .72)]
    for j, x in enumerate(xs):
        window(f, x, 6.25, 1.12, 8.05, seed("s", j), deep=.16, stone=CREAM_, jamb="cdb891", head="flat", split=False, t=.22)
        if j in (1, 4) and not low:
            flower_box(f, x, 5.98, 1.2, .16, ("s", j), ("f4d9c4", "e98f7c", "fff0c4"))
    holes, f.holes = f.holes, []
    for i, tint in enumerate((STUCCO, "ead3ad", "f1e4cb", "e6d2b4")):
        x0, x1 = (0. if i == 0 else pier/2+i*pitch), (w if i == 3 else pier/2+(i+1)*pitch)
        f.holes = [h for h in holes if x0 < h.centroid.x < x1]
        f.wall([(x0, top), (x1, top), (x1, 9.0), (x0, 9.0)], tint, PAINT, light=ground_tone(top, 9.0, 0., .12), cuts=(7.6,))
    if not low:
        for i in range(5):
            f.bar(i*pitch+.12, i*pitch+pier-.12, 5.55, 8.92, 0., .09, CREAM_, top=False, bottom=False)
    sweep(mesh, [R[0], R[1], R[2]], P, [(0., 5.22, CREAM_, .8), (.10, 5.30, CREAM_, 1.), (.10, 5.42, CREAM_, .92), (.20, 5.52, CREAM_, 1.02), (0., 5.60, CREAM_, 1.)][:5 if not low else 3], closed=False)
    return f


def portal(mesh, low):
    """Two tall stone pilasters, a cream entablature with square medallions, a metal gable: the way to the courtyard."""
    f = Pen(mesh, R[4], R[5], P, low)
    w = f.width
    pw = 1.22
    ground = graded(f)
    if low:
        f.face(((pw, ground(w/2), -.9), (w-pw, ground(w/2), -.9), (w-pw, 6.9, -.9), (pw, 6.9, -.9)), "5b4348")
        shop_glass(f, w/2-1.2, w/2+1.2, ground(w/2)+.1, 4.6, -.85, .15, False)
    for a in (0., w-pw):
        b = a+pw
        g = ground((a+b)/2)
        inner = b if a < 1 else a
        f.bar(a, b, 2.0, 6.62, -.9, 0., PALE, STONE, top=False, bottom=False, ends=False)
        q = ((inner, g-.4, 0.), (inner, g-.4, -.9), (inner, 6.95, -.9), (inner, 6.95, 0.))
        f.face(q if a < 1 else tuple(reversed(q)), PALE, STONE, light=.86, mapping=[PLAIN]*4)
        if low:
            f.face(((a, -1., .0), (b, -1., .0), (b, 2., .0), (a, 2., .0)), ROUGH, STONE)
            continue
        f.bar(a-.06, b+.06, g-.5, 1.92, -.9, .09, ROUGH, STONE, top=False, bottom=False)
        f.bar(a-.10, b+.10, 1.92, 2.06, -.9, .14, CREAM_, bottom=False)
        f.bar(a-.05, b+.05, 6.30, 6.42, -.9, .05, CREAM_)
        f.bar(a-.08, b+.08, 6.62, 6.95, -.9, .09, CREAM_)
        lamp(f, (a+b)/2, 4.3, .34, 1.3)
    f.wall([(0, 6.95), (w, 6.95), (w, 8.62), (0, 8.62)], STUCCO, PAINT, z=.03, light=.98)
    if not low:
        f.face(((pw, 6.95, .03), (w-pw, 6.95, .03), (w-pw, 6.95, -.9), (pw, 6.95, -.9)), STUCCO, light=.7)
        f.bar(0., w, 7.28, 7.40, .03, .10, CREAM_, ends=False)
        for x in (pw/2, w-pw/2):
            r = .34
            y = 7.98
            f.bar(x-r, x+r, y-r, y+r, .03, .09, "cdb596")
            for p, q in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
                f.face(((x+p[0]*.25, y+p[1]*.25, .095), (x+q[0]*.25, y+q[1]*.25, .095), (x, y, .16)), "b79a7b",
                       light=1.1 if p[1]+q[1] > 0 else .82 if p[1]+q[1] < 0 else .96)
    rows = [(.03, 8.55, CREAM_, .72), (.16, 8.62, CREAM_, 1.), (.16, 8.82, CREAM_, .9), (.38, 9.0, CREAM_, 1.02), (.38, 9.14, CREAM_, 1.), (0., 9.2, CREAM_, 1.)]
    sweep(mesh, [R[3], R[4], R[5], R[6]], P, rows if not low else [(.03, 8.55, CREAM_, .8), (.38, 9.0, CREAM_, 1.), (0., 9.2, CREAM_, 1.)], closed=False)
    # gable end over the entrance and the long metal roof to the tower
    e, ridge = 9.42, 11.3
    c = w/2
    f.region(Polygon([(0, 9.1), (w, 9.1), (w, e), (c, ridge), (0, e)]), 0., STUCCO, light=.98)
    if not low:
        n = 10
        ring = [(c+.42*math.cos(math.tau*i/n), 10.0+.42*math.sin(math.tau*i/n)) for i in range(n)]
        f.region(Polygon(ring), .02, "6a5a60")
        for p, q in zip(ring, ring[1:]+ring[:1]):
            f.face(((p[0], p[1], .05), (c+(p[0]-c)*1.3, 10.0+(p[1]-10.)*1.3, .05), (c+(q[0]-c)*1.3, 10.0+(q[1]-10.)*1.3, .05), (q[0], q[1], .05)), CREAM_, mapping=[PLAIN]*4)
        for i in range(3):
            y = 9.78+.2*i
            r = math.sqrt(.42**2-(y-10.)**2)
            f.face(((c-r, y-.05, .03), (c+r, y-.05, .03), (c+r, y+.05, .03), (c-r, y+.05, .03)), "b9a48d")
    slope = (ridge-e)/c
    over, length = .42, 38.9
    for s in (-1, 1):
        def q(u, d, z):
            x = c*u-.42*(1-u)
            return (x if s < 0 else w-x), e+slope*x+d, z
        def quad(*pts, colour=CREAM_, light=1.):
            f.face(pts if s < 0 else tuple(reversed(pts)), colour, light=light, mapping=[PLAIN]*4)
        quad(q(0, .02, over), q(1, .02, over), q(1, .26, over), q(0, .26, over))
        if not low:
            quad(q(0, .02, 0.), q(1, .02, 0.), q(1, .02, over), q(0, .02, over), light=.72)
        quad(q(0, .28, over+.03), q(1, .28, over+.03), q(1, .28, -length), q(0, .28, -length), colour=SLATE, light=1.02)
        if not low:
            for i in range(17):
                z = -1.-2.3*i
                quad(q(0, .315, z), q(1, .315, z), q(1, .315, z-.09), q(0, .315, z-.09), colour=mix(SLATE, "dfe3df", .35))
    return f


def passage(mesh, f):
    """Behind the portal: shop windows and lanterns on both sides, then arches towards the courtyard."""
    w = f.width
    length, solid = 38.4, 19.6
    xa, xb = .30, w-.30
    top = 6.95
    def floor(x, z):
        px, _, pz = f.point(x, 0., z)
        return ground_at(px+P[0], pz+P[2], .20)
    # paving in broad bands, laid on the ground
    cuts = [0., 3.6, 7.2, 10.8, 14.4, 18., 21.6, 25.2, 28.8, 32.4, length]
    for i, (p, q) in enumerate(zip(cuts, cuts[1:])):
        for a, b, colour in ((xa, 1.5, FLAG), (1.5, w-1.5, PAVE[i % 2]), (w-1.5, xb, FLAG)):
            f.face(((a, floor(a, -p), -p), (b, floor(b, -p), -p), (b, floor(b, -q), -q), (a, floor(a, -q), -q)), colour, mapping=[PLAIN]*4)
    # wooden ceiling with cream beams
    f.face(((xa, top, -length), (xb, top, -length), (xb, top, -.9), (xa, top, -.9)), WOODEN, light=.86)
    for z in (4.5, 9.3, 14.1, 18.9, 23.7, 28.5, 33.3):
        f.bar(xa, xb, top-.34, top, -z-.14, -z+.14, CREAM_, top=False, ends=False, rear=True, light=.86)
    for z in (6.9, 16.5, 26.1):
        lamp(f, w/2, top-1.55, -z, 1.7, hang=.9)
    # north wall with a window and a door, then open to the court
    t = f.turn(xa, 0., back=True)
    for a, b in ((3.2, 6.6), (12.4, 15.8)):
        y = floor(xa, -a)+.75
        t.cut(rect(a, b, y, 4.3))
        t.jambs(rect(a, b, y, 4.3), 0., -.18, CREAM_, light=.85, skip_floor=False)
        plate(t, a, b, y, 4.3, -.16, .14)
    shop_door(t, 9.5, floor(xa, -9.5)+.02, .2, 1.1, 2.3, "6f8f86", .3, .5, plain=True)
    t.wall([(.9, -1.), (solid, -1.), (solid, top), (.9, top)], BROWN, BRICK, light=lambda x, y: .95)
    for x in (8.2, 10.8, 17.6):
        lamp(t, x, 3.3, .26, 1.0, plain=True)
    # south wall
    t = f.turn(xb, 0.)
    for a, b in ((-7.4, -3.4), (-16.6, -12.6), (-27., -23.)):
        y = floor(xb, a)+.75
        t.cut(rect(a, b, y, 4.3))
        t.jambs(rect(a, b, y, 4.3), 0., -.18, CREAM_, light=.85, skip_floor=False)
        plate(t, a, b, y, 4.3, -.16, .18)
    shop_door(t, -10., floor(xb, -10.)+.02, .2, 1.1, 2.3, "8a5f3f", .3, .5, plain=True)
    shop_door(t, -20., floor(xb, -20.)+.02, .2, 1.1, 2.3, "56786a", .3, .5, plain=True)
    t.wall([(-length, -1.), (-.9, -1.), (-.9, top), (-length, top)], BROWN, BRICK, light=lambda x, y: .95)
    for x in (-8.7, -11.3, -18.7, -21.3):
        lamp(t, x, 3.3, .26, 1.0, plain=True)
    # the far end glows: a tall half-round window over a pair of doors
    a, b = -2.9, xb
    c = w/2
    y = floor(c, -length)
    e = Pen.at(mesh, 0, 0)
    e.x, _, e.z = f.point(0, 0, -length)
    e.dx, e.dz, e.low = f.dx, f.dz, False
    e.face(((a, -1., 0.), (b, -1., 0.), (b, top, 0.), (a, top, 0.)), BROWN, BRICK)
    e.bar(c-1.75, c+1.75, y, y+2.95, 0., .12, CREAM_, bottom=False)
    for s in (-1, 1):
        p, q = sorted((c+s*.04, c+s*1.0))
        e.bar(p, q, y+.05, y+2.5, .12, .17, "6f8f86", top=False, bottom=False)
        shop_glass(e, p+.16, q-.16, y+.7, y+2.3, .18, .1, False)
    n = 8
    for i in range(n):
        p, q = math.pi*i/n, math.pi*(i+1)/n
        pts = ((c, y+3.0, .08), (c+1.45*math.cos(p), y+3.0+1.45*math.sin(p), .08), (c+1.45*math.cos(q), y+3.0+1.45*math.sin(q), .08))
        e.face(pts, GLAZE, FAN, .1, mapping=tuple((.5+(px-c)/2.9, 1-(py-y-3.)/1.45) for px, py, _ in pts))
        e.face([(c+r*math.cos(v), y+3.0+r*math.sin(v), .13) for r, v in ((1.45, p), (1.75, p), (1.75, q), (1.45, q))], CREAM_, light=1. if i % 2 else .95, mapping=[PLAIN]*4)


def gate(f):
    """A low garden gate across the portal: you see the courtyard, and why the bicycle stops here."""
    w = f.width
    g = graded(f)
    a, b = 1.22, w-1.22
    z = -.45
    y = g(w/2)+.05
    if OPEN_GATE:
        for x, back in ((a+.05, True), (b-.05, False)):
            t = f.turn(x, z, back=back)
            railing(t, *((0., 1.9) if back else (-1.9, 0.)), y, y+1.12, 0., pitch=.19, posts=True)
        return
    c = w/2
    for p, q in ((a+.06, c-.05), (c+.05, b-.06)):
        railing(f, p, q, y, y+1.12, z, pitch=.19, posts=True)
        f.bar(p, q, y+.62, y+.67, z-.02, z+.02, IRON, ends=False, top=False, bottom=False)
    n = 10
    for i in range(n):                       # a ring where the two leaves meet
        p, q = math.tau*i/n, math.tau*(i+1)/n
        f.face([(c+r*math.cos(v), y+.90+r*math.sin(v), z+.045) for r, v in ((.19, p), (.19, q), (.145, q), (.145, p))], GILT, mapping=[PLAIN]*4)


def niche(mesh, low, i, key, south):
    """The two green corners beside the portal."""
    pens = [Pen(mesh, R[i+k], R[i+k+1], P, low) for k in range(3)]
    for k, f in enumerate(pens):
        w = f.width
        g = graded(f, lift=.17, out=.3)
        top = 9.0 if (south and k == 0) else 11.9 if (not south and k == 2) else 9.55
        shop = (south and k == 0)
        if k == 1:
            y = g(w/2)+1.35
            window(f, w/2, y, 1.7, y+1.75, .18 if south else .25, stone=CREAM_, jamb=JAMB, head="flat", split=False, t=.24)
            window(f, w/2, 6.3, 1.12, 8.05, seed(key, "up"), stone=CREAM_, jamb=JAMB, head="flat", split=False, t=.24)
        if shop or (not south and k == 0) or (south and k == 2):
            f.wall([(0, -2.), (w, -2.), (w, top), (0, top)], STUCCO if shop else PALE, PAINT if shop else STONE, light=ground_tone(g, top, .18, .05), cuts=(g(0)+1.,))
        else:
            f.wall([(0, -2.), (w, -2.), (w, top), (0, top)], BROWN, BRICK, light=ground_tone(g, top, .18, .10), cuts=(g(0)+1.2, 8.))
    if low:
        return pens
    f = pens[1]
    w = f.width
    g = graded(f, lift=.17, out=1.6)(w/2)
    # its own paving, a hand's breadth above the ground
    corners = [f.point(x, 0, z) for x, z in ((0., 0.), (w, 0.), (w, 3.0), (0., 3.0))]
    lay(mesh, [(p[0], p[2]) for p in corners], PAVE[0])
    if south:
        bench(f, w/2, .55, g+.02, 1.8)
        lamp(f, .38, g+2.5, .24, 1.1, plain=True)
        x, z = w*.5, 2.15
        f.block(x-.58, x+.58, g-.2, g+.52, z-.58, z+.58, "b9705a", .05, rear=True)
        px, _, pz = f.point(x, 0, z)
        tree(mesh, (px, g+.42, pz), 4.3, 3.0, "8a9a4c", "niche tree", False, "8b6a58", 6, None, .40, sides=12, rings=5)
        blossoms(f, [(x+.42*math.cos(a), z+.42*math.sin(a), g+.60) for a in (.3, 1.4, 2.6, 3.7, 4.6, 5.6)], ("f2c14e", "e98f7c", "fff0c4"), "niche", .10)
    else:
        cafe_table(f, w*.52, 1.05, g+.02, .9, 2, "3f5f63")
        lamp(f, w-.38, g+2.5, .24, 1.1, plain=True)
        # jasmine on the wall
        rng = random.Random("jasmine")
        s = pens[0]
        for j in range(5):
            x, yy = .7+.42*j, g+1.1+.52*j+rng.uniform(-.1, .1)
            dome(mesh, s.point(x, yy, .10), (.42, .46, .17), LEAF if j % 2 else LEAF_DEEP, ("jasmine", j), .18, 8, 2, sink=1.2)
        blossoms(s, [(.6+.42*j+rng.uniform(-.2, .2), .27, g+1.2+.52*j+rng.uniform(-.2, .3), (0., .2, 1.)) for j in range(5)], ("fff6e6",), "jasmine", .07)
        bowl(f, .62, 2.55, g, .8, "round", "niche", flowers=("f4d9c4", "fff0c4"))
    return pens


def lay(mesh, pts, colour, lift=.21, light=1.):
    """A small area of paving that follows the ground."""
    f = Pen.at(mesh, 0, 0)
    q = [(x, ground_at(x+P[0], z+P[2], lift), z) for x, z in pts]
    if sum(a[0]*b[2]-b[0]*a[2] for a, b in zip(q, q[1:]+q[:1])) > 0:
        q.reverse()
    f.face(q, colour, light=light, mapping=[PLAIN]*len(q))


# --- Washington Street and the lane -----------------------------------------------------------------------------
def washington(mesh, low):
    """The quieter side street: the same piers and awnings, plainer windows above."""
    f = Pen(mesh, R[32], R[33], P, low)
    w = f.width
    shopfront(f, "w2", 2, head=5.9, rail=3.9, top=6.25, sill=(.6, .6), doors=(1,), teeth=False)
    awning(f, .4, w-.4, 6.55, .95, 1.2, AWNING)
    sashes(f, [w*.27, w*.73], N_LEVELS, "w2", 1.18, SIDE)
    brick(f, 6.25, 15.1)
    f = Pen(mesh, R[36], R[37], P, low)
    w = f.width
    shopfront(f, "w3", 4, head=5.9, rail=3.8, top=6.25, sill=(.6, .6), doors=(2,), teeth=False)
    awning(f, .4, w*.5-.1, 6.55, .95, 1.2, AWNING)
    awning(f, w*.5+.1, w-.4, 6.55, .95, 1.2, AWNING)
    sashes(f, [w*(j+.5)/4 for j in range(4)], N_LEVELS, "w3", 1.18, SIDE)
    brick(f, 6.25, 15.1)
    f = Pen(mesh, R[37], R[38], P, low)
    w = f.width
    shopfront(f, "w4", 6, head=5.0, rail=3.5, top=5.45, sill=(.6, .6), doors=(2,), teeth=False)
    awning(f, .5, w*.5-.4, 5.62, .85, 1.15, AWNING)
    awning(f, w*.5+.4, w-.5, 5.62, .85, 1.15, AWNING)
    if not low:
        for j in (1, 3, 5):
            lamp(f, .36+(w-.72)/6*j, 4.0, .30, 1.05, plain=True)
    sashes(f, [.36+(w-.72)*(j+.5)/6 for j in range(6)], E_LEVELS, "w4", 1.15, SIDE)
    brick(f, 5.45, 12.3)


def lane_side(mesh, low):
    """East end and the lane behind: plain brick with sashes, a back door, a lamp."""
    f = Pen(mesh, R[38], R[39], P, low)
    w = f.width
    g = graded(f)
    lower = ((g(w/2)+1.1, g(w/2)+2.75),)
    sashes(f, [w*(j+.5)/4 for j in range(4)], (() if low else lower)+E_LEVELS, "x1", 1.15, HIDDEN)
    brick(f, -2., 12.3, foot=.0)
    f = Pen(mesh, R[39], R[40], P, low)
    w = f.width
    g = graded(f)
    split = 4.6                                     # the tall building begins here
    xs = [split+1.6+(w-split-2.2)*(j+.5)/6 for j in range(6)]
    for j, x in enumerate(xs):
        if j in (1, 4):
            shop_door(f, x, g(x)+.03, .3, 1.05, 2.25, ("8a5f3f", "56786a")[j > 1], .3, .45, plain=True)
            if not low:
                lamp(f, x+.95, g(x)+2.4, .22, 1.05, plain=True)
        else:
            window(f, x, g(x)+1.1, 1.15, g(x)+2.75, seed("lane", j), stone=CREAM_, jamb=JAMB, head="ears", split=False, cheap=SIDE, t=.24, ear=.14, drop=0.)
    sashes(f, xs, E_LEVELS, "lane", 1.15, HIDDEN)
    brick(f, -2., 12.3, a=split, foot=0.)
    sashes(f, [split/2], ((g(1)+1.1, g(1)+2.75),)+N_LEVELS, "lane2", 1.15, HIDDEN)
    brick(f, -2., 15.1, b=split, foot=0.)
    f = Pen(mesh, R[40], R[41], P, low)
    w = f.width
    sashes(f, [w*(j+.5)/3 for j in range(3)], ((2.9, 4.6),)+N_LEVELS, "lane3", 1.15, SIDE)
    brick(f, -2., 15.1, foot=0.)


# --- the courtyard ----------------------------------------------------------------------------------------------
def court_walls(mesh, low):
    """Three brick sides around the tree."""
    f = Pen(mesh, R[41], R[42], P, low)             # north side, tall
    w = f.width
    g = graded(f)
    pitch = w/5
    for j in range(5):
        c = pitch*(j+.5)
        if j in (1, 3):
            shop_door(f, c, g(c)+.03, .2, 1.2, 2.4, ("56786a", "6b4038")[j > 1], .35, .55, plain=True)
            if not low:
                lamp(f, c+1.05, g(c)+2.6, .24, 1.1, plain=True)
        else:
            y = g(c)+.8
            if low:
                shop_glass(f, c-1.35, c+1.35, y, 4.6, .03, .2)
            else:
                f.cut(rect(c-1.35, c+1.35, y, 4.6))
                f.jambs(rect(c-1.35, c+1.35, y, 4.6), 0., -.2, CREAM_, light=.85, skip_floor=False)
                plate(f, c-1.35, c+1.35, y, 4.6, -.18, .12+.12*j, y+.75)
                f.bar(c-1.5, c+1.5, 4.6, 4.86, 0., .07, CREAM_, top=False)
                f.bar(c-1.5, c+1.5, y-.16, y+.01, -.1, .12, CREAM_)
    sashes(f, [pitch*(j+.5) for j in range(5)], N_LEVELS, "q1", 1.18, SIDE)
    brick(f, -2., 15.1, foot=0.)
    f = Pen(mesh, R[42], R[43], P, low)             # the slanted corner
    w = f.width
    g = graded(f)
    shop_door(f, w/2, g(w/2)+.03, .25, 1.2, 2.4, "8a5f3f", .35, .55, plain=True)
    sashes(f, [w/2], N_LEVELS, "q2", 1.18, SIDE)
    brick(f, -2., 15.1, foot=0.)
    f = Pen(mesh, R[43], R[44], P, low)             # west side: the low house in front, the tall one at the right
    w = f.width
    g = graded(f, 4)
    m = 14.39
    for c, kind in ((2.6, "win"), (6.1, "door"), (9.6, "win"), (12.9, "win"), (17.0, "win")):
        if kind == "door":
            shop_door(f, c, g(c)+.03, .15, 1.3, 2.35, "4f6a68", .4, .5)
            continue
        y = g(c)+.75
        if low:
            shop_glass(f, c-1.2, c+1.2, y, 4.1, .03, .2)
            continue
        f.cut(rect(c-1.2, c+1.2, y, 4.1))
        f.jambs(rect(c-1.2, c+1.2, y, 4.1), 0., -.2, CREAM_, light=.85, skip_floor=False)
        plate(f, c-1.2, c+1.2, y, 4.1, -.18, .1+.03*c, y+.7)
        f.bar(c-1.35, c+1.35, y-.16, y+.01, -.1, .12, CREAM_)
    awning(f, 1.0, 11.2, 4.75, .8, 1.2, "44605f")
    if not low:
        for x in (.5, 11.6):
            lamp(f, x, g(x)+2.45, .24, 1.1, plain=True)
    sashes(f, [1.9, 5.1, 9.3, 12.6], M_LEVELS, "q3", 1.12, SIDE)
    brick(f, -2., 11.9, b=m, foot=0.)
    sashes(f, [m+2.6], N_LEVELS, "q3n", 1.18, SIDE)
    brick(f, -2., 15.1, a=m, foot=0.)
    # its small gable
    a, b = 9.95, 14.1
    f.region(Polygon([(a, 12.4), (b, 12.4), (b, 13.05), ((a+b)/2, 14.0), (a, 13.05)]), .04, STUCCO)
    for p, q in (((a-.12, 13.0), ((a+b)/2, 14.06)), (((a+b)/2, 14.06), (b+.12, 13.0))):
        f.face(((p[0], p[1], .16), (q[0], q[1], .16), (q[0], q[1]+.16, .16), (p[0], p[1]+.16, .16)), CREAM_)
        f.face(((p[0], p[1]+.16, .16), (q[0], q[1]+.16, .16), (q[0], q[1]+.16, -.5), (p[0], p[1]+.16, -.5)), SLATE)
    # south side: the arches of the passage
    f = Pen(mesh, R[44], R[45], P, low)
    w = f.width
    g = graded(f)
    n, span = 5, 3.35
    pier = (w-n*span)/(n+1)
    spring, rise = 3.7, 1.25
    for i in range(n):
        a = pier+i*(span+pier)
        c = a+span/2
        hole = arched(a, a+span, -1., spring, rise, 4 if low else 8)
        if low:
            f.region(Polygon(arched(a, a+span, g(c), spring, rise, 4)), .03, "5b4348")
        else:
            f.holes.append(Polygon(hole))
            f.jambs(hole, .05, -.45, CREAM_, light=.80)
            for k in range(8):
                p, q = math.pi*k/8, math.pi*(k+1)/8
                f.face([(c+(span/2+d)*math.cos(t), spring+(rise+d)*math.sin(t), .05) for d, t in ((0., p), (.30, p), (.30, q), (0., q))],
                       CREAM_, light=1. if k % 2 else .95, mapping=[PLAIN]*4)
            for p, q in ((a-.42, a), (a+span, a+span+.42)):
                f.bar(p, q, spring-.14, spring+.04, 0., .10, CREAM_, ends=False)
    if not low:
        for i in range(n+1):
            x = i*(span+pier)
            f.bar(x-.04, x+pier+.04, g(x)-.5, g(x)+.62, -.5, .08, ROUGH, STONE, bottom=False)
            if 0 < i < n:
                lamp(f, x+pier/2, 3.25, .26, 1.1, plain=True)
    f.wall([(0, -1.), (w, -1.), (w, 9.0), (0, 9.0)], BROWN, BRICK, light=ground_tone(g, 9., .08, .12), cuts=(5.4,))
    sashes(f, [pier+span/2+i*(span+pier) for i in range(n)], ((6.3, 8.0),), "q4", 1.18, SIDE)


def courtyard(mesh):
    """The tree in its round grate, benches around it, low brick walls with planting, tables, a bicycle rack, bulbs overhead."""
    f = Pen.at(mesh, *local(221.3, -526.6), math.atan2(-511.43+519.88, 229.63-207.21))
    ox, oz = f.x, f.z
    def g(x, z, lift=.20):
        px, _, pz = f.point(x, 0, z)
        return ground_at(px+P[0], pz+P[2], lift)
    # paving: two brick rings around the tree and two bands that lead to it
    n = 16
    for r0, r1, colour in ((1.25, 1.75, FLAG), (1.75, 3.2, PAVE[0]), (4.6, 5.1, PAVE[1])):
        for i in range(n):
            a, b = math.tau*i/n, math.tau*(i+1)/n
            pts = [(r*math.cos(t), r*math.sin(t)) for r, t in ((r0, a), (r0, b), (r1, b), (r1, a))]
            f.face([(x, g(x, z, .235), z) for x, z in pts], colour if i % 2 else mix(colour, FLAG, .10), mapping=[PLAIN]*4)
    y = g(0, 0)
    grate = 14
    f.face([(1.25*math.cos(math.tau*i/grate), y+.045, -1.25*math.sin(math.tau*i/grate)) for i in range(grate)], "4b4048", mapping=[PLAIN]*grate)
    f.face([(.42*math.cos(math.tau*i/8), y+.055, -.42*math.sin(math.tau*i/8)) for i in range(8)], SOIL, mapping=[PLAIN]*8)
    for r in (.80,):
        for i in range(grate):
            a, b = math.tau*i/grate, math.tau*(i+1)/grate
            f.face([(q*math.cos(t), y+.056, q*math.sin(t)) for q, t in ((r, a), (r, b), (r+.09, b), (r+.09, a))], "6a5b5f", mapping=[PLAIN]*4)
    tree(mesh, (ox, y, oz), 8.6, 7.6, "7f9446", "court tree", False, "7b5847", 9, None, .40, sides=16, rings=6)
    # small lights in the crown
    rng = random.Random("court lights")
    for i in range(18):
        a, u = math.tau*(i*.382)+rng.uniform(-.2, .2), rng.uniform(-.25, .75)
        r = 3.35*math.sqrt(max(.1, 1-u*u))
        x, z, h = r*math.cos(a), r*math.sin(a), y+5.9+1.9*u
        s = .06
        f.face(((x-s, h, z), (x, h-s*1.4, z), (x+s, h, z), (x, h+s*1.4, z)), "ffe0a0", LAMP, mapping=[PLAIN]*4)
        f.face(((x, h, z-s), (x, h-s*1.4, z), (x, h, z+s), (x, h+s*1.4, z)), "ffe0a0", LAMP, mapping=[PLAIN]*4)
    # four benches look at the tree
    for i in range(4):
        a = math.pi/4+math.pi/2*i
        x, z = 3.9*math.cos(a), 3.9*math.sin(a)
        px, _, pz = f.point(x, 0, z)
        s = Pen.at(mesh, px, pz, 0., False, g(x, z)+.02)
        # its front (+z) turned to the middle
        dx, dz = (ox-px)/3.9, (oz-pz)/3.9
        s.dx, s.dz = dz, -dx
        bench(s, 0, 0, 0, 1.7)
    # low walls with planting along the north and the west side
    for x0, x1, z0, z1, key in ((-3.2, 6.4, -9.0, -7.7, "north"), (-10.6, -9.2, -3.5, 3.6, "west")):
        low_wall(f, x0, x1, z0, z1, g, key)
    # tables under the awning of the west side and one with an umbrella near the arches
    for x, z, t in ((-7.6, 2.0, .3), (-7.3, -1.6, 1.2)):
        cafe_table(f, x, z, g(x, z)+.01, t, 2, "3f5f63")
    cafe_table(f, 6.0, 4.9, g(6., 4.9)+.01, .6, 3, "3f5f63")
    umbrella(f, 6.0, 4.9, g(6., 4.9))
    # bicycle rack with one bicycle
    x, z = 7.4, -4.4
    y = g(x, z)
    for k in range(3):
        u = x-.75+.75*k
        f.bar(u-.03, u+.03, y, y+.80, z-.40, z-.34, "8d9aa0", rear=True, bottom=False)
        f.bar(u-.03, u+.03, y+.74, y+.80, z-.34, z+.34, "8d9aa0", rear=True, ends=False)
        f.bar(u-.03, u+.03, y, y+.80, z+.34, z+.40, "8d9aa0", rear=True, bottom=False)
    bicycle(f, x+.38, z, y, math.pi/2, "c9584a", .06)
    for x, z, k in ((-4.2, 6.4, 0), (9.6, 5.2, 1)):
        bowl(f, x, z, g(x, z), 1., "cone" if k != 1 else "round", ("court", k), flowers=("f2c14e", "e98f7c", "fff0c4"))
    # garlands from the low house to the tall one and to the arches
    def at(x, z, wx, wy):
        q = Pen(mesh, x, z, P)
        return q.point(wx, wy, .12)
    west, north, south = (R[43], R[44]), (R[41], R[42]), (R[44], R[45])
    crown = f.point(0, y+6.4, 0)
    lights(mesh, at(*west, 3.0, 6.2), at(*north, 12.0, 6.6), .9, 11)
    lights(mesh, at(*north, 5.0, 6.6), at(*south, 6.0, 5.75), 1.0, 12)
    lights(mesh, at(*west, 9.5, 6.2), at(*south, 14.5, 5.75), .8, 11)


def low_wall(f, x0, x1, z0, z1, g, key):
    """A seat-high brick wall with a rowlock cap, full of leaves."""
    ys = [g(x, z) for x in (x0, x1) for z in (z0, z1)]
    y, t = max(ys), .26
    h = y+.48
    b = [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]
    s = [(x0+t, z0+t), (x1-t, z0+t), (x1-t, z1-t), (x0+t, z1-t)]
    for (p, q), (u, v) in zip(zip(b, b[1:]+b[:1]), zip(s, s[1:]+s[:1])):
        f.face(((q[0], y-.6, q[1]), (p[0], y-.6, p[1]), (p[0], h, p[1]), (q[0], h, q[1])), BROWN, BRICK, mapping=[PLAIN]*4)
        f.face(((q[0], h, q[1]), (p[0], h, p[1]), (u[0], h, u[1]), (v[0], h, v[1])), "b77a5f", light=1.05, mapping=[PLAIN]*4)
    f.face([(x, h-.07, z) for x, z in reversed(s)], SOIL, mapping=[PLAIN]*4)
    long_x = x1-x0 > z1-z0
    n = round(max(x1-x0, z1-z0)/1.6)
    spots = []
    for i in range(n):
        u = (i+.5)/n
        x, z = (x0+t+(x1-x0-2*t)*u, (z0+z1)/2) if long_x else ((x0+x1)/2, z0+t+(z1-z0-2*t)*u)
        dome(f.mesh, f.point(x, h+.10, z), (.78, .50+.12*(i % 2), .44), (LEAF, LEAF_DEEP, "7f9a4c")[i % 3], (key, i), .13, 8, 2, sink=.4)
        spots += [(x+.3, z+.25, h+.40), (x-.25, z-.2, h+.45)]
    blossoms(f, spots[::2], ("f4d9c4", "f2c14e", "e98f7c"), key, .09)


# --- along the street -------------------------------------------------------------------------------------------
def street_things(mesh):
    """Planters, tables and small stories close to the walls; the way along the shops stays free."""
    m = Pen(mesh, R[8], R[9], P)                     # in front of the brick house
    g = graded(m, out=1.2)
    cafe_table(m, 1.75, .95, g(1.75), .5, 2)
    cafe_table(m, 6.85, .95, g(6.85), -.4, 2)
    n = Pen(mesh, R[16], R[17], P)
    g = graded(n, out=1.)
    bowl(n, .25, .95, g(.2), 1., "cone", "n", flowers=("f2c14e", "e98f7c", "fff0c4"))
    bowl(n, n.width-.25, .95, g(n.width), .95, "cone", "s", flowers=("f4d9c4", "f2c14e", "e98f7c"))
    c = Pen(mesh, R[22], R[23], P)                   # both sides of the corner door
    g = graded(c, out=1.)
    for x in (-.15, c.width+.15):
        bowl(c, x, .85, g(x), .9, "cone", ("door", x > 0), flowers=("f2c14e", "e98f7c", "fff0c4"))
    s = Pen(mesh, R[0], R[1], P)
    pitch = (s.width-.62)/4
    g = graded(s, 6, out=1.)
    # flower stand
    x = .62+.35
    for k in range(2):
        y = g(x+1.2)+.02
        s.bar(x, x+2.5, y+.16+.24*k, y+.21+.24*k, .92-.34*k-.17, .92-.34*k+.17, "b78a60", ends=k == 1)
        for j in range(4):
            q = x+.32+.62*j
            pot_plant(s, q, .92-.34*k, y+.21+.24*k, .85, ("b9705a", "d9c4a0", "6f8f8b")[(j+k) % 3], ("e98f7c", "f2c14e", "f4d9c4", "d9a0b4", "7f9a4c")[(2*j+3*k) % 5], (k, j),
                      "fff0cf")
    for q in (x+.03, x+2.47):
        s.bar(q-.03, q+.03, g(q), g(q)+.46, .44, .50, "8f6a48", bottom=False)
        s.bar(q-.03, q+.03, g(q), g(q)+.24, .98, 1.04, "8f6a48", bottom=False)
    # a bench at the bookshop, a bicycle at the bicycle shop, a bay tree at the baker's
    x = .62+pitch*1+2.45
    bench(s, x, .42, g(x), 1.35)
    x = .62+pitch*3+3.0
    bicycle(s, x, .62, g(x), .0, "d9a24f", .16)
    x = pitch*2+.62+2.1
    bowl(s, x+1.9, .55, g(x+1.9), .72, "round", "baker", "a5684f")
    # a chalk board
    k = Pen(mesh, R[8], R[9], P)
    t = k.turn(4.9, 1.55)
    y = graded(k, out=1.5)(4.9)
    for z0, z1, back in ((.20, .03, False), (-.20, -.03, True)):
        q = ((-.27, y, z0), (.27, y, z0), (.27, y+.92, z1), (-.27, y+.92, z1))
        t.face(q if not back else tuple(reversed(q)), "8f6a48")
        q = ((-.21, y+.10, z0*.93+(.012 if not back else -.012)), (.21, y+.10, z0*.93+(.012 if not back else -.012)),
             (.21, y+.84, z1*1.6+(.012 if not back else -.012)), (-.21, y+.84, z1*1.6+(.012 if not back else -.012)))
        t.face(q if not back else tuple(reversed(q)), "43393f")
    for q, colour in (((-.05, .30, .05, .30), "f3b7ae"),):
        t.face(((0., y+.24, .175), (.07, y+.46, .14), (-.07, y+.46, .14)), "d9a05f")
        t.face([(.10*math.cos(math.tau*i/7), y+.52+.10*math.sin(math.tau*i/7), .135) for i in range(7)], colour, mapping=[PLAIN]*7)


# --- roofs ------------------------------------------------------------------------------------------------------
def rim(mesh, ring, y, top, thick=.34, colour=CAP, low=False, inner=STUCCO):
    """Parapet: a coping with thickness and the inner face down to the deck. The ring has its outside where walls look."""
    q = grow(ring, -thick)
    f = Pen.at(mesh, 0, 0)
    n = len(ring)
    for i in range(n):
        j = (i+1) % n
        a, b = local(*ring[i]), local(*ring[j])
        c, d = local(*q[i]), local(*q[j])
        f.face(((b[0], top, b[1]), (a[0], top, a[1]), (c[0], top, c[1]), (d[0], top, d[1])), colour, light=1.03, mapping=[PLAIN]*4)
        if not low:
            f.face(((d[0], top, d[1]), (c[0], top, c[1]), (c[0], y, c[1]), (d[0], y, d[1])), inner, light=.86, mapping=[PLAIN]*4)


def slab(mesh, ring, y, key, low, size=12.):
    membrane(mesh, Polygon([local(*p) for p in ring]).buffer(0), y, ROOF, "e6d8bb", "b8a68e", 90. if low else size, key)


def cooler(mesh, x, z, y, angle, low, w=1.5, d=1., h=.95, fans=1):
    f = Pen.at(mesh, *local(x, z), angle, low, y)
    f.bar(-w/2, w/2, .0, h, -d/2, d/2, "cdbfa8", bottom=False, rear=not low)
    if low:
        return
    f.face(((-w*.40, .2, d/2+.01), (w*.40, .2, d/2+.01), (w*.40, h-.18, d/2+.01), (-w*.40, h-.18, d/2+.01)), "917f77")
    for i in range(fans):
        c = -w/2+w*(i+.5)/fans
        r = min(d, w/fans)*.38
        f.face([(c+r*math.cos(math.tau*k/8), h+.012, -r*math.sin(math.tau*k/8)) for k in range(8)], "6f5f61", mapping=[PLAIN]*8)


def roofs(mesh, low):
    turn = math.atan2(-480.16+493.39, 212.48-177.21)        # along the southern shops' long side
    # southern shops
    s_ring = [(177.21, -493.39), (185.15, -514.5), (220.9, -501.7), (212.48, -480.16)]
    slab(mesh, s_ring, S_TOP, "s", low)
    rim(mesh, s_ring, S_TOP, 10.22, low=low)
    pts = [Pen(mesh, s_ring[i], s_ring[(i+1) % 4], P, low) for i in range(4)]
    for f in pts[1:]:
        f.face(((0, 9.4, 0), (f.width, 9.4, 0), (f.width, 10.22, 0), (0, 10.22, 0)), STUCCO)
    # the roof around the passage
    infill = [(185.55, -518.07), (187.94, -524.26), (191.35, -522.97), (192.86, -526.39), (207.21, -519.88), (229.63, -511.43), (217.42, -479.09), (212.48, -480.16),
              (220.9, -501.7), (187.97, -513.48), (189.15, -516.69)]
    slab(mesh, infill, I_TOP, "i", low)
    for a, b in (((229.63, -511.43), (217.42, -479.09)), ((217.42, -479.09), (212.48, -480.16))):
        f = Pen(mesh, a, b, P, low)
        f.face(((0, -2, 0), (f.width, -2, 0), (f.width, 9.7, 0), (0, 9.7, 0)), BROWN, BRICK)
    f = Pen(mesh, R[47], R[0], P, low)
    f.face(((0, -2, 0), (f.width, -2, 0), (f.width, 9.6, 0), (0, 9.6, 0)), STUCCO)
    # brick house
    m_ring = [(192.86, -526.39), (189.65, -527.6), (192.47, -535.64), (194.04, -534.98), (195.89, -539.5), (212.41, -533.3), (207.21, -519.88)]
    slab(mesh, m_ring, M_TOP, "m", low)
    rim(mesh, m_ring, M_TOP, 12.70, low=low)
    f = Pen(mesh, (207.21, -519.88), (192.86, -526.39), P, low)      # its south wall above the lower roof
    if not low:
        for x in (4., 8.):
            window(f, x, 10.1, 1.1, 11.5, seed("ms", x), cheap=SIDE, stone=CREAM_, jamb=JAMB, t=.24, ear=.14, drop=0., split=False)
    f.face(((0, 9.3, 0), (f.width, 9.3, 0), (f.width, 12.70, 0), (0, 12.70, 0)), BROWN, BRICK, mapping=[PLAIN]*4)
    bay = [(195.89, -539.5), (194.24, -540.01), (195.45, -543.57), (197.02, -542.97)]
    slab(mesh, bay, 12.38, "bay", low)
    if not low:
        rim(mesh, bay, 12.38, 12.66, .28)
    # tall building
    n_ring = [(195.7, -539.6), (197.02, -542.97), (198.16, -545.97), (202.72, -558.0), (204.0, -561.38)]+R[20:26]+[(212.64, -565.04), (215.67, -563.9),
              (227.97, -559.31), (230.96, -558.06)]+R[32:37]+[(250.0, -552.7), (245.5, -540.5), (241.2, -542.04), (237.78, -533.23), (219.05, -540.28), (214.27, -538.2),
              (212.41, -533.3)]
    slab(mesh, n_ring, N_TOP, "n", low, 11.)
    rim(mesh, n_ring, N_TOP, 16.24, low=low)
    for a, b, y in (((212.41, -533.3), (195.7, -539.6), 12.3), ((195.7, -539.6), (197.02, -542.97), 12.3), ((250.0, -552.7), (245.5, -540.5), 12.8)):
        f = Pen(mesh, a, b, P, low)
        f.face(((0, y, 0), (f.width, y, 0), (f.width, 16.24, 0), (0, 16.24, 0)), BROWN, BRICK, mapping=[PLAIN]*4)
        if not low:
            f.bar(0, f.width, 15.88, 16.25, 0., .14, CREAM_, ends=False)
    # east wing
    e_ring = [(250.0, -552.7), (268.67, -545.74), (264.11, -533.59), (245.5, -540.5)]
    slab(mesh, e_ring, E_TOP, "e", low)
    rim(mesh, e_ring, E_TOP, 13.2, low=low)
    # the well with four fans on the southern roof
    f = Pen.at(mesh, *local(198.95, -497.2), turn, low, S_TOP)
    a, h = 3.7, 1.05
    if low:
        f.bar(-a, a, 0., h, -a, a, "c9b89c", bottom=False, rear=True)
        f.face(((-3.2, h+.01, 3.2), (3.2, h+.01, 3.2), (3.2, h+.01, -3.2), (-3.2, h+.01, -3.2)), "8d7a72")
    else:
        t = .22
        for s in range(4):
            q = Pen.at(mesh, f.x, f.z, turn+math.pi/2*s, False, S_TOP)
            q.face(((-a, 0., a), (a, 0., a), (a, h, a), (-a, h, a)), "c9b89c", light=.97)
            q.face(((-a, h, a), (a, h, a), (a-t, h, a-t), (-a+t, h, a-t)), CREAM_, light=1.04, mapping=[PLAIN]*4)
            q.face(((a-t, h, a-t), (a-t, .1, a-t), (-a+t, .1, a-t), (-a+t, h, a-t)), "a38f7e", light=.85, mapping=[PLAIN]*4)
            fan(q, 1.6, 1.6, .06, 1.25, .75)
        f.face(((-a, .05, a), (a, .05, a), (a, .05, -a), (-a, .05, -a)), "8d7a72")
    n_dir = math.atan2(-552.7+556.46, 250-239.67)
    for i, (x, z) in enumerate(((213., -553.6), (216.2, -552.4), (219.4, -551.3), (212.1, -556.4), (222.5, -553.9), (227., -545.6))[:3 if low else 6]):
        cooler(mesh, x, z, N_TOP, n_dir, low, 1.7, 1.05, .95, 2 if i % 2 else 1)
    for x, z, w in ((254.5, -545.6, 2.6), (260.6, -543.4, 1.8)):
        cooler(mesh, x, z, E_TOP, n_dir, low, w, 1.5, 1.15, 2)
    cooler(mesh, 201.3, -530.6, M_TOP, n_dir, low, 3.6, 1.4, 1.1, 3)
    if low:
        return
    cooler(mesh, 206., -487.6, S_TOP, turn, low, 2.2, 1.3, 1.0, 2)
    for x, z, y, r in ((231., -549., N_TOP, .16), (206.5, -548.5, N_TOP, .13), (236.5, -541.2, N_TOP, .13), (204.4, -526.4, M_TOP, .12), (187.5, -502.6, S_TOP, .13),
                       (215.4, -493.2, S_TOP, .12), (223., -500., I_TOP, .12), (257.6, -540.4, E_TOP, .13)):
        Pen.at(mesh, *local(x, z), 0., False, y).lathe(0, 0, [(0., r), (.62, r), (.72, 0.)], "9c8b80", 6)
    # a hatch with a slanting lid
    f = Pen.at(mesh, *local(224.5, -548.4), n_dir, False, N_TOP)
    f.block(-.9, .9, 0., .75, -.7, .7, "b9705a", .06, rear=True)


def mouldings(mesh, low):
    """The cream lines that hold the block together."""
    north = R[14:38]
    if low:
        sweep(mesh, north, P, [(0., 6.75, CREAM_, 1.), (.20, 7.2, CREAM_, 1.)], closed=False)
        sweep(mesh, north, P, [(0., 15.0, CREAM_, .85), (.50, 15.85, CREAM_, 1.), (.50, 16.25, CREAM_, 1.), (-.1, 16.25, CREAM_, 1.)], closed=False)
        sweep(mesh, R[8:15], P, [(0., 5.9, CREAM_, .85), (.36, 6.4, CREAM_, 1.), (0., 6.55, CREAM_, 1.)], closed=False)
        sweep(mesh, R[7:15], P, [(0., 11.8, CREAM_, .85), (.38, 12.4, CREAM_, 1.), (.38, 12.7, CREAM_, 1.)], closed=False)
        sweep(mesh, [R[0], R[1], R[2]], P, [(0., 8.9, CREAM_, .85), (.40, 9.7, CREAM_, 1.), (.40, 10.22, CREAM_, 1.)], closed=False)
        sweep(mesh, R[37:41], P, [(0., 12.2, CREAM_, .85), (.36, 12.9, CREAM_, 1.), (.36, 13.2, CREAM_, 1.)], closed=False)
        sweep(mesh, R[40:44]+[(212.41, -533.3)], P, [(0., 15.2, CREAM_, .85), (.36, 16.0, CREAM_, 1.), (.36, 16.25, CREAM_, 1.)], closed=False)
        return
    # frieze and string course of the tall building
    sweep(mesh, north, P, [(.03, 6.22, STUCCO, 1.), (.03, 6.86, CREAM_, .80), (.16, 6.94, CREAM_, .98), (.24, 7.12, CREAM_, 1.03), (0., 7.24, CREAM_, 1.)], closed=False)
    # main cornice
    sweep(mesh, north, P, [(0., 14.92, CREAM_, .74), (.10, 14.98, CREAM_, .98), (.12, 15.40, CREAM_, .80), (.32, 15.56, CREAM_, .98), (.32, 15.72, CREAM_, .84), (.54, 15.92, CREAM_, 1.02),
                              (.54, 16.26, CREAM_, 1.), (-.02, 16.26, CREAM_, 1.)], closed=False)
    # brick house
    sweep(mesh, R[8:15], P, [(0., 5.93, CREAM_, .72), (.10, 5.99, CREAM_, 1.), (.12, 6.14, CREAM_, .82), (.34, 6.34, CREAM_, 1.03), (.34, 6.48, CREAM_, 1.), (0., 6.56, CREAM_, 1.)], closed=False)
    sweep(mesh, R[7:15], P, [(0., 11.76, CREAM_, .72), (.09, 11.82, CREAM_, 1.), (.11, 12.10, CREAM_, .82), (.38, 12.36, CREAM_, 1.03), (.38, 12.56, CREAM_, 1.), (.30, 12.70, CREAM_, 1.),
                               (-.02, 12.70, CREAM_, 1.)], closed=False)
    # southern shops
    sweep(mesh, [R[47], R[0], R[1], R[2]], P, [(0., 8.86, CREAM_, .74), (.09, 8.92, CREAM_, 1.), (.11, 9.22, CREAM_, .82), (.36, 9.46, CREAM_, 1.03), (.40, 9.66, CREAM_, 1.), (.12, 9.74, STUCCO, 1.),
                                             (.12, 10.10, CREAM_, 1.), (.18, 10.12, CREAM_, 1.), (.18, 10.24, CREAM_, 1.), (-.02, 10.24, CREAM_, 1.)], closed=False)
    # east wing
    sweep(mesh, R[37:39], P, [(.03, 5.42, STUCCO, 1.), (.03, 6.0, CREAM_, .8), (.20, 6.16, CREAM_, 1.), (.20, 6.28, CREAM_, 1.), (0., 6.34, CREAM_, 1.)], closed=False)
    sweep(mesh, R[37:41], P, [(0., 12.2, CREAM_, .74), (.10, 12.26, CREAM_, .98), (.12, 12.56, CREAM_, .82), (.36, 12.80, CREAM_, 1.02), (.36, 13.2, CREAM_, 1.), (-.02, 13.2, CREAM_, 1.)], closed=False)
    # lane and courtyard
    sweep(mesh, R[40:44]+[(212.41, -533.3)], P, [(0., 15.1, CREAM_, .76), (.12, 15.2, CREAM_, .96), (.14, 15.62, CREAM_, .82), (.36, 15.86, CREAM_, 1.02), (.36, 16.25, CREAM_, 1.), (-.02, 16.25, CREAM_, 1.)], closed=False)
    sweep(mesh, [(212.41, -533.3), R[44]], P, [(0., 11.85, CREAM_, .76), (.12, 11.95, CREAM_, .9), (.30, 12.2, CREAM_, 1.02), (.30, 12.7, CREAM_, 1.), (-.02, 12.7, CREAM_, 1.)], closed=False)
    sweep(mesh, [R[44], R[45]], P, [(0., 8.9, CREAM_, .76), (.12, 9.0, CREAM_, .9), (.30, 9.25, CREAM_, 1.02), (.30, 9.62, CREAM_, 1.), (-.3, 9.62, CREAM_, 1.)], closed=False)
    sweep(mesh, [R[44], R[45]], P, [(0., 5.5, CREAM_, .8), (.10, 5.56, CREAM_, 1.), (.10, 5.72, CREAM_, 1.), (0., 5.78, CREAM_, 1.)], closed=False)


# --- bodies -----------------------------------------------------------------------------------------------------
def hulls(mesh):
    out = []
    def prism(name, ring, y0, y1):
        out.append(hull_mesh("%s_%s" % (ID, name), [(x-P[0], y, z-P[2]) for x, z in ring for y in (y0, y1)]))
    def box(name, f, a, b, y0, y1, z0, z1):
        out.append(hull_mesh("%s_%s" % (ID, name), [f.point(x, y, z) for x in (a, b) for y in (y0, y1) for z in (z0, z1)]))
    # things in front of the walls and in the courtyard
    n, c, s = Pen(mesh, R[16], R[17], P), Pen(mesh, R[22], R[23], P), Pen(mesh, R[0], R[1], P)
    for name, f, x, z in (("bowl_n", n, .25, .95), ("bowl_s", n, n.width-.25, .95), ("bowl_c1", c, -.15, .85), ("bowl_c2", c, c.width+.15, .85)):
        g = graded(f, out=1.)(x)
        box(name, f, x-.5, x+.5, g-.3, g+1.6, z-.5, z+.5)
    pitch = (s.width-.62)/4
    g = graded(s, 6, out=1.)
    box("flower_stand", s, .95, 3.5, g(2.)-.3, g(2.)+.9, .0, 1.1)
    x = .62+pitch+2.45
    box("bench", s, x-.7, x+.7, g(x)-.3, g(x)+.9, 0., .7)
    m = Pen(mesh, R[8], R[9], P)
    for k, x in enumerate((1.75, 6.85)):
        g = graded(m, out=1.2)(x)
        box("table%d" % k, m, x-.45, x+.45, g-.3, g+.8, .5, 1.4)
    a = Pen(mesh, R[2], R[3], P)
    g = graded(a, out=1.6)(a.width/2)
    box("niche_tree", a, a.width/2-.6, a.width/2+.6, g-.3, g+2.6, 1.55, 2.75)
    if not OPEN_GATE:
        q = Pen(mesh, R[4], R[5], P)
        g = graded(q)(q.width/2)
        box("gate", q, 1.2, q.width-1.2, g-.5, g+1.2, -.55, -.35)
    f = Pen.at(mesh, *local(221.3, -526.6), math.atan2(-511.43+519.88, 229.63-207.21))
    y = ground_at(221.3, -526.6, .2)
    box("court_tree", f, -.4, .4, y-.3, y+4., -.4, .4)
    for i in range(4):
        t = math.pi/4+math.pi/2*i
        x, z = 3.9*math.cos(t), 3.9*math.sin(t)
        box("court_bench%d" % i, f, x-.6, x+.6, y-.3, y+.8, z-.6, z+.6)
    box("court_wall_n", f, -3.2, 6.4, y-.6, y+.75, -9.0, -7.7)
    box("court_wall_w", f, -10.6, -9.2, y-.6, y+.75, -3.5, 3.6)
    # the building itself, for the day when the City's one tall hull is taken away
    prism("south", [(177.21, -493.39), (185.15, -514.5), (220.9, -501.7), (212.48, -480.16)], -3., 9.9)
    prism("house", [(192.86, -526.39), (189.65, -527.6), (192.47, -535.64), (194.04, -534.98), (195.89, -539.5), (212.41, -533.3), (207.21, -519.88)], -3., 12.4)
    prism("tall_w", [(195.7, -539.6), (204.0, -561.38), (202.4, -561.58), (203.86, -565.35), (204.92, -566.72), (207.15, -568.13), (210.24, -567.83), (213.19, -566.65), (219.05, -540.28),
                     (214.27, -538.2), (212.41, -533.3)], -3., 15.95)
    prism("tall_e", [(212.64, -565.04), (250., -552.7), (245.5, -540.5), (241.2, -542.04), (237.78, -533.23), (219.05, -540.28)], -3., 15.95)
    prism("gable_w", [R[16], R[17], R[18], R[15]], -3., 15.95)
    prism("gable_n", [R[28], R[29], R[30], R[27]], -3., 15.95)
    prism("east", [(250., -552.7), (268.67, -545.74), (264.11, -533.59), (245.5, -540.5)], -3., 12.9)
    return out


def build(low=False):
    mesh = Mesh()
    southern_shops(mesh, low)
    niche(mesh, low, 1, "na", True)
    p = portal(mesh, low)
    niche(mesh, low, 5, "nb", False)
    brick_house(mesh, low)
    recess(mesh, low, 13, "r1", 15.1, seats=(1,))
    gable_bay(mesh, low, 16, "n1", (.95, .42), boxes=(0, 1))
    recess(mesh, low, 17, "r2", 15.1, reach=2.6, seats=(0,))
    corner(mesh, low)
    recess(mesh, low, 25, "r3", 15.1, inside="window", rich=False)
    gable_bay(mesh, low, 28, "w1", (.6, .6), SIDE, base=16.1)
    recess(mesh, low, 29, "r4", 15.1, rich=False)
    recess(mesh, low, 33, "r5", 15.1, inside="window", rich=False)
    washington(mesh, low)
    lane_side(mesh, low)
    court_walls(mesh, low)
    mouldings(mesh, low)
    roofs(mesh, low)
    if low:
        x, z = local(221.3, -526.6)
        tree(mesh, (x, ground_at(221.3, -526.6), z), 8.6, 7.6, "7f9446", "court tree", True, "7b5847", 9, None, .40)
    else:
        passage(mesh, p)
        gate(p)
        courtyard(mesh)
        street_things(mesh)
        for i in (9, 13, 17, 25, 29, 33):        # floors of the recesses
            lay(mesh, [local(*R[i+k]) for k in range(4)], FLAG, .19)
    return mesh


def main():
    out = Path(sys.argv[sys.argv.index("--out")+1]) if "--out" in sys.argv else ROOT/"build/round-2026-12-21/models"/ID
    for low in (False, True):
        mesh = build(low)
        name = ID+("_lod1" if low else "")
        size = save(out/(name+".glb"), name, mesh, () if low or "--no-hulls" in sys.argv else hulls(mesh))
        print(name, mesh.triangles, "triangles", len(mesh.pos), "corners", size, "bytes")


if __name__ == "__main__":
    main()
