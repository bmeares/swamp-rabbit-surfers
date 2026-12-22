"""Davenport Apartments, East Washington Street (1915), for the December round.

Three storeys of rosy brick around a court that opens to Washington Street.
Sources (looked at, never copied):
  * the public photograph of the street front on Wikimedia Commons: window
    rhythm, stone lintels with ears, twin-arched porches with their Mission
    parapets, scroll brackets, toothed cornice, court gable with the name;
  * the National Register photographs of May 1981 (NPS 82003855): the Church
    Street side with its balconies and stair arch, the court and its walk;
  * an aerial for the roof: tan membrane, three green stair houses, condensers.
Heights are fitted to the City block dt_p0530_m0427 (flat roof at 14.58 m).

Writes davenport.glb and davenport_lod1.glb. Same input, same bytes.
Run: python3 assets-src/downtown/december/davenport.py [--out DIR] [--no-hulls]
"""
import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from porch_kit import *
from porch_kit import PLAIN

ID = "davenport"
P = (529.811, 16.854, -426.934)
C = [(508.73, -412.77), (537.25, -402.83), (546.96, -429.6), (550.05, -428.48), (554.12, -439.71), (540.53, -444.65),
     (529.73, -414.9), (522.57, -417.5), (533.33, -447.15), (519.55, -452.15), (515.43, -440.81), (518.22, -440.02)]
RING = [C[i] for i in (11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0)]     # the street lies to the right of every edge

BRICK_RED = "ac6052"
BRICK_DEEP = "86443e"
JAMB = "864a42"
JOINT = "6b3a36"
LIME = "e6d6bb"        # limestone in the sun
LIME_OLD = "d2bfa3"    # copings and steps, weathered
TRIM = "f8ecd6"        # painted cornice, balconies and porch ceilings
CAPSTONE = "b5a69a"
PARAPET = "6d5f62"     # dark weathered brick above the cornice
ROOF = "c0a688"
SAGE = "a9b796"
TILE = "a5604f"
WALK = ("a3675b", "995d53")
STRAW_BED = "86604c"

FLOOR = 3.70
WATER = 3.42           # limestone water table, the line where the first floor starts
SILLS = (4.56, 7.80, 11.10)
HEADS = (6.42, 9.68, 12.98)
BAND = (11.80, 11.98)
TOP = 13.60
DECK = 14.55
LOW, HIGH = 15.20, 15.98   # parapet outline without its coping
STREET, SIDE, HIDDEN = 0, 1, 2   # how closely a wall is seen


def light(ground):
    return ground_tone(ground, TOP, .16, .12)


def slope(w, g0, g1):
    return lambda x: g0+(g1-g0)*x/w


def seed(*key):
    return room(ID, *key)


def flipped(f, mirrored):
    return (lambda x: f.width-x) if mirrored else (lambda x: x)


# --- walls ----------------------------------------------------------------------------------------------------
def band(f, spans, y, h, z, grade=STREET):
    """The cream course that runs from window to window."""
    if f.low or grade == HIDDEN:
        f.face(((0, y, .02), (f.width, y, .02), (f.width, h, .02), (0, h, .02)), LIME)
        return
    x = 0.
    for a, b in sorted(spans)+[(f.width, f.width)]:
        if a-x > .1:
            f.bar(x, a, y, h, 0., z, LIME, ends=False, top=False)
        x = b


def quoins(f, side, y, h):
    """Corner strips of brick with deep joints."""
    if f.low:
        return
    a, b = (0., .78) if side < 0 else (f.width-.78, f.width)
    f.bar(a, b, y, h, 0., .04, mix(BRICK_RED, "d0907a", .25), BRICK, top=False, bottom=False)
    n = round((h-y)/.74)
    for i in range(1, n+1):
        c = y+(h-y)*i/n
        f.face(((a, c-.035, .043), (b, c-.035, .043), (b, c+.035, .043), (a, c+.035, .043)), JOINT)


def body(f, ground, stone=True, bottom=-3., grade=STREET):
    """The brick wall with every opening registered so far, above its limestone or brick basement."""
    w = f.width
    lo = min(ground(0), ground(w))
    holes = f.holes
    f.wall([(0, WATER), (w, WATER), (w, TOP), (0, TOP)], BRICK_RED, BRICK, light=light(ground), cuts=(4.95, 12.4) if grade != HIDDEN else ())
    f.holes = [] if f.low else [h for h in holes if h.bounds[1] < WATER]
    f.wall([(0, bottom), (w, bottom), (w, WATER), (0, WATER)], LIME_OLD if stone else mix(BRICK_RED, BRICK_DEEP, .35),
           STONE if stone else BRICK, light=light(ground), cuts=(lo+.2,) if grade != HIDDEN else ())
    if f.low:
        f.face(((0, WATER-.02, .03), (w, WATER-.02, .03), (w, WATER+.27, .03), (0, WATER+.27, .03)), LIME, light=.96)
        return
    f.bar(0, w, WATER-.02, WATER+.27, 0., .07, LIME, ends=False, light=.96)


def archivolt(f, c, spring, rx, ry, t, back, front, colour=LIME, steps=8, rim=True):
    """Limestone voussoirs around an elliptical arch."""
    def at(i, d, z):
        a = math.pi*i/steps
        return c+(rx+d)*math.cos(a), spring+(ry+d)*math.sin(a), z
    rim = rim and not f.low
    for i in range(steps):
        f.face((at(i, 0, front), at(i, t, front), at(i+1, t, front), at(i+1, 0, front)), colour,
               light=1. if i % 2 else .955, mapping=[PLAIN]*4)
        if rim:
            f.face((at(i, t, front), at(i, t, back), at(i+1, t, back), at(i+1, t, front)), colour, light=1.02, mapping=[PLAIN]*4)
    if rim:
        for s in (1, -1):
            x0, x1 = sorted((c+s*rx, c+s*(rx+t)))
            f.face(((x0, spring, back), (x1, spring, back), (x1, spring, front), (x0, spring, front)), colour, light=.7)


def arch_opening(f, c, r, y, spring, rise, steps, front, back, proud=.05, vault=LIME, pier=BRICK_RED):
    """Cut an arched opening and line it: brick piers and a limestone vault up to the proud face of the stones."""
    hole = arched(c-r, c+r, y, spring, rise, steps)
    f.holes.append(Polygon(hole))
    for x, s in ((c+r, 1), (c-r, -1)):
        q = ((x, y, front), (x, spring, front), (x, spring, back), (x, y, back))
        f.face(q if s > 0 else tuple(reversed(q)), pier, BRICK, light=.82, mapping=[PLAIN]*4)
    head = hole[2:]
    for p, q in zip(head, head[1:]):
        f.face(((p[0], p[1], front+proud), (q[0], q[1], front+proud), (q[0], q[1], back), (p[0], p[1], back)), vault,
               light=.72, mapping=[PLAIN]*4)


def fanlight(f, c, y, rx, ry, z, s, steps=6):
    for i in range(steps):
        a, b = math.pi*i/steps, math.pi*(i+1)/steps
        pts = ((c, y, z), (c+rx*math.cos(a), y+ry*math.sin(a), z), (c+rx*math.cos(b), y+ry*math.sin(b), z))
        f.face(pts, GLAZE, FAN, s, mapping=tuple((.5+(px-c)/rx*.5, 1-(py-y)/ry) for px, py, _ in pts))


def curtained(f, a, b, y, h, z, s, tint="cfc0a6"):
    """Door glass with a curtain behind it: the calm part of the shader's window, without its bars."""
    f.face(((a, y, z), (b, y, z), (b, h, z), (a, h, z)), tint, WINDOW, s, mapping=((.2, .94), (.44, .94), (.44, .56), (.2, .56)))


def front_door(f, c, y, s, width=2.0, leaf="f3e6cf"):
    """White entrance: a leaf with tall glass between curtained sidelights, under a fanlight."""
    h = width/2
    top = y+2.26
    if f.low:
        f.face(((c-h, y, .03), (c+h, y, .03), (c+h, top+.3, .03), (c-h, top+.3, .03)), WHITE)
        f.face(((c-.5, y+.4, .04), (c+.5, y+.4, .04), (c+.5, top, .04), (c-.5, top, .04)), GLAZE, WINDOW, s)
        return
    f.bar(c-h, c+h, y, top, 0., .07, "dccdb2", top=False, bottom=False)
    fanlight(f, c, top+.05, h-.12, .42, .03, s)
    archivolt(f, c, top+.05, h-.12, .42, .13, 0., .09, WHITE, 6, rim=False)
    f.bar(c-h-.06, c+h+.06, top-.05, top+.06, 0., .13, WHITE, ends=False)
    f.bar(c-.46, c+.46, y+.03, top-.09, .07, .115, leaf, top=False, bottom=False)
    curtained(f, c-.30, c+.30, y+.80, top-.26, .12, s)
    f.face(((c-.022, y+.80, .124), (c+.022, y+.80, .124), (c+.022, top-.26, .124), (c-.022, top-.26, .124)), leaf)
    for d in (-1, 1):
        x0, x1 = sorted((c+d*(h-.10), c+d*(h-.38)))
        curtained(f, x0, x1, y+.62, top-.20, .075, s)
    f.face(((c-.40, y+.10, .12), (c+.40, y+.10, .12), (c+.40, y+.26, .12), (c-.40, y+.26, .12)), GILT)
    f.bar(c+.36, c+.42, y+1.0, y+1.10, .115, .17, GILT, top=False)


def pot(f, x, z, y, s=1., clay="efe3cd", kind="fern", key=0):
    """A glazed pot with something green in it."""
    if f.low:
        return
    f.lathe(x, z, [(y, .16*s), (y+.31*s, .22*s), (y+.37*s, .25*s), (y+.35*s, .12*s, SOIL)], clay, 6)
    centre = f.point(x, y+.45*s, z)
    if kind == "fern":
        dome(f.mesh, centre, (.31*s, .30*s, .31*s), "6d8a45", ("pot", key), .16, 7, 2, sink=.5)
    else:
        centre = f.point(x, y+.57*s, z)
        dome(f.mesh, centre, (.24*s, .52*s, .24*s), LEAF, ("pot", key), .06, 7, 3, sink=.7)


def bracket(f, x, w=.36):
    """The scrolled console under the cornice's corners."""
    if f.low:
        return
    t = f.turn(x-w/2)
    pts = [(0., 12.70), (.20, 12.72), (.17, 13.10), (.28, 13.46), (.62, 13.66), (.80, 13.84), (.80, 14.15), (0., 14.15)]
    t.solid(pts, -w, 0., TRIM, both=True, skip=lambda nx, ny: nx < -.9 or ny > .9)


def balcony(f, a, b, y, key, depth=1.12, grade=STREET):
    """White platform on scrolled brackets with an iron rail and somebody's plants."""
    if f.low or grade == HIDDEN:
        f.bar(a, b, y-.10, y+.08, 0., depth, TRIM, top=not f.low, ends=not f.low)
        f.face(((a, y+.1, depth), (b, y+.1, depth), (b, y+1.0, depth), (a, y+1.0, depth)), "6b4f4c", FRET, .95,
               mapping=((0, 1), (2, 1), (2, 0), (0, 0)))
        return
    f.bar(a, b, y-.10, y, 0., depth-.05, TRIM, top=False)
    f.bar(a-.05, b+.05, y-.01, y+.09, 0., depth+.05, TRIM, bottom=False)
    for x in (a+.12, b-.42):
        t = f.turn(x)
        t.solid([(0., y-.92), (.20, y-.86), (.29, y-.62), (.44, y-.36), (.80, y-.24), (1.0, y-.10), (0., y-.10)],
                -.30, 0., TRIM, both=grade == STREET, skip=lambda nx, ny: nx < -.9 or ny > .9)
    railing(f, a+.04, b-.04, y+.09, y+1.05, depth-.05, pitch=.33, thick=.055)
    for x, back in ((a+.04, False), (b-.04, True)):
        t = f.turn(x, depth-.05 if back else 0., back=back)
        railing(t, 0. if back else .02, depth-.07, y+.09, y+1.05, 0., pitch=.36, posts=False, thick=.055)
    # a planter with its leaves hanging over the rail
    rng = random.Random("balcony %s" % (key,))
    x = a+.30+(b-a-1.9)*rng.random()
    z = depth-.26
    f.bar(x, x+1.3, y+.09, y+.35, z-.15, z+.15, "a5684f", bottom=False)
    for i in range(2 if grade == STREET else 1):
        dome(f.mesh, f.point(x+(.35+.62*i if grade == STREET else .65), y+.34, z), (.38 if grade == STREET else .6, .31, .27), "6d8a45" if i else LEAF, ("box", key, i), .14, 7, 2, sink=.5)


def openings(f, table, key, grade=lambda x, level: STREET):
    """Rows of (x, w, level[, kind]); returns the spans that interrupt the third-floor band."""
    spans = []
    for x, w, level, *more in table:
        kind = more[0] if more else ""
        y, h = SILLS[level], HEADS[level]
        g = grade(x, level)
        flat = g if g else False
        if f.low and kind == "small":
            continue
        if f.low and kind == "pair":
            w, kind = 2*w+.2, ""
        if kind == "small":
            y += .55
        if kind == "door":
            y, h = (7.06, 9.42) if level == 1 else (10.42, 12.80)
        if kind == "pair":
            d = w/2+.17
            for q in (-d, d):
                window(f, x+q, y, w, h, seed(key, round(x, 1), level, q > 0), head=None, jamb=JAMB, cheap=flat, stone=LIME)
            eared(f, 0, 0, h+(.02 if flat else 0.), LIME, .34, flat=bool(flat), splits=((x-d-w/2, x-d+w/2), (x+d-w/2, x+d+w/2)))
            a, b = x-d-w/2-.02, x+d+w/2+.02
        else:
            window(f, x, y, w, h, seed(key, round(x, 1), level), jamb=JAMB, cheap=flat, sill=kind != "door", stone=LIME)
            if kind == "door" and not f.low:
                z = .035 if flat else -.12
                f.bar(x-w/2+.05, x+w/2-.05, y, y+.62, z-.03, z, WHITE, bottom=False, ends=False)
            a, b = x-w/2-.02, x+w/2+.02
        if level == 2:
            spans.append((a, b))
    return spans


def porch(f, c, key):
    """One-storey stone-arched porch: two arches to the street, one at each side, a balcony on top."""
    W, D, T = 7.7, 2.55, .46
    a, b = c-W/2, c+W/2
    span, pier = 2.66, (7.7-2*2.66)/3
    spring, rise = 5.46, .90
    hi, lo = 7.98, 7.50
    low = f.low
    steps, s = (4, 1) if low else (9, 3)
    top = [(a, hi), (a+1.12, hi)]+swoop(a+1.12, hi, a+1.72, lo, s)[1:]+swoop(b-1.72, lo, b-1.12, hi, s)+[(b, hi)]
    centres = [a+pier+span/2, b-pier-span/2]
    for x in centres:
        if low:
            f.region(Polygon(arched(x-span/2, x+span/2, 3.3, spring, rise, steps)), D+.02, "7b4640")
            curtained(f, x-.42, x+.42, 3.8, 5.9, D+.03, seed("door", key, 1) if x == centres[1] else .12, "e6d3b4")
        else:
            arch_opening(f, x, span/2, 1.8, spring, rise, steps, D, D-T)
        archivolt(f, x, spring, span/2, rise, .40, D, D+.05, steps=steps)
    crest(f, top, 1.8, D-T, D, BRICK_RED, LIME_OLD, thick=.13, lip=.08, rear=False if low else 7.0)
    # side walls: an arch each, the parapet dips and rises again towards the corner
    for side in (-1, 1):
        t = f.turn(a) if side < 0 else f.turn(b, D, back=True)
        m = (lambda x: x) if side < 0 else (lambda x: D-x)
        depth = D-T
        line = [(m(x), y) for x, y in [(0., lo), (depth-.95, lo)]+swoop(depth-.95, lo, depth-.42, hi, s)[1:]+[(depth, hi)]]
        if side > 0:
            line.reverse()
        x = m(depth*.5-.02)
        if low:
            t.face(((0., 1.8, 0.), (D, 1.8, 0.), (D, hi-.2, 0.), (0., hi-.2, 0.)), BRICK_RED, BRICK)
            t.face(((x-.62, 3.72, .02), (x+.62, 3.72, .02), (x+.62, 5.9, .02), (x-.62, 5.9, .02)), "5a3a36")
        if not low:
            arch_opening(t, x, .62, 3.72, spring, .66, 7, 0., -T)
            archivolt(t, x, spring, .62, .66, .30, 0., .05, steps=7, rim=False)
            crest(t, line, 1.8, -T, 0., BRICK_RED, LIME_OLD, thick=.13, lip=.08, ends=False, rear=7.0, under=False)
    f.face(((a, FLOOR, D), (b, FLOOR, D), (b, FLOOR, 0), (a, FLOOR, 0)), TILE, light=.92)
    f.face(((a+T, 7.02, D-T), (b-T, 7.02, D-T), (b-T, 7.02, 0), (a+T, 7.02, 0)), "b98a6a")
    if low:
        f.bar(a+.3, b-.3, 2.2, 3.3, D, D+.95, LIME_OLD, bottom=False)
        return
    f.face(((a+T, 6.94, 0), (b-T, 6.94, 0), (b-T, 6.94, D-T), (a+T, 6.94, D-T)), TRIM, light=.80)
    # limestone feet of the piers, sloping cheek blocks and the steps between them
    for i in range(3):
        x0 = a+i*(pier+span)
        f.block(x0-.05, x0+pier+.05, 1.8, 4.02, D-T-.05, D+.08, LIME, .05)
        t = f.turn(x0+.08)
        cheek = [(D+.05, 1.8), (D+1.12, 1.8), (D+1.12, 3.36), (D+.36, 3.86), (D+.05, 3.86)]
        t.solid(cheek, -(pier-.16), 0., LIME_OLD, both=True, skip=lambda nx, ny: ny < -.9 or abs(nx) > .9)
        f.block(x0+.02, x0+pier-.02, 1.8, 3.38, D+1.08, D+1.62, LIME_OLD, .05)
    for i in range(5):
        y, z = FLOOR-.19*i, D+.33*i
        f.face(((a+.3, y-.19, z), (b-.3, y-.19, z), (b-.3, y, z), (a+.3, y, z)), LIME_OLD, light=.84)
        if i:
            f.face(((a+.3, y, z), (b-.3, y, z), (b-.3, y, z-.33), (a+.3, y, z-.33)), LIME, light=.98)
    for i, x in enumerate(centres):
        front_door(f, x, FLOOR, seed("door", key, i) if i else .12)
        lamp(f, x, 6.26, D-1.15, 1.0, hang=.40)
        f.bar(x-.55, x+.55, FLOOR+.005, FLOOR+.03, .28, .92, "7a4a42", bottom=False, ends=False)
    pot(f, a+T+.42, .62, FLOOR, 1.15, key=(key, 1))
    pot(f, c, .52, FLOOR, 1.35, "8f5a50", "bay", key=(key, 2))
    # two chairs on the balcony
    for x, col in ((c-1.0, "7f9b6a"), (c+.95, "d9a35a")):
        f.bar(x-.28, x+.28, 7.05, 7.42, .75, 1.25, col, bottom=False)
        f.bar(x-.28, x+.28, 7.42, 7.98, .70, .80, col, bottom=False)


def wing_front(f, mirrored, ground, key):
    """The street end of a wing. Positions were measured on the eastern wing and mirrored on the western one."""
    w = f.width
    at = flipped(f, mirrored)
    table = [(at(x), 1.04, 2) for x in (2.73, 6.12, 8.50, 11.86)]
    table += [(at(2.05), 1.00, 1), (at(4.86), .94, 1, "door"), (at(6.34), 1.0, 1), (at(8.30), 1.0, 1), (at(9.80), .94, 1, "door"),
              (at(12.66), 1.0, 1)]
    table += [(at(12.62), .95, 0, "pair"), (at(1.95), .95, 0, "pair")]
    band(f, openings(f, table, key), *BAND, .055)
    body(f, ground)
    for side in (-1, 1):
        quoins(f, side, WATER+.27, BAND[0])
        bracket(f, .27 if side < 0 else w-.27)
    dentils(f, .5, w-.5, 13.94, 14.15, .10, .24, TRIM, .48, .22)
    porch(f, at(7.40), key)
    if not f.low:
        for x, s in ((4.86, -1), (9.80, 1)):
            lamp(f, at(x+.82*s), 9.40, .20, .9)


def block_side(f, mirrored, ground, key, grade=STREET):
    """Outer side of the front block: one single bay, a balcony on the third floor, three windows below."""
    at = flipped(f, mirrored)
    table = [(at(2.55), 1.02, 2), (at(6.10), .94, 2, "door"), (at(7.55), .98, 2), (at(9.75), .98, 2),
             (at(2.55), 1.02, 1), (at(8.20), 1.0, 1), (at(2.55), 1.02, 0)]
    spans = openings(f, table, key, lambda x, level: grade or (SIDE if level else STREET))
    # three first-floor windows under one stone
    trio = sorted((at(x), .92 if x == 8.35 else .72) for x in (7.05, 8.35, 9.65))
    for i, (x, w) in enumerate(trio if not f.low else [(trio[1][0], 3.3)]):
        window(f, x, SILLS[0], w, HEADS[0], seed(key, "trio", i), head=None, jamb=JAMB, cheap=grade, stone=LIME)
    eared(f, 0, 0, HEADS[0], LIME, .34, flat=bool(grade), splits=[(x-w/2, x+w/2) for x, w in trio])
    band(f, spans, *BAND, .055, grade)
    body(f, ground, grade=grade)
    if grade == STREET:
        quoins(f, 1 if mirrored else -1, WATER+.27, BAND[0])
    bracket(f, at(.27))
    if grade == STREET:
        bracket(f, at(f.width-.30))
    dentils(f, .5, f.width-.5, 13.94, 14.15, .10, .24, TRIM, painted=True)
    a, b = sorted((at(5.2), at(10.7)))
    balcony(f, a, b, 10.36, key, grade=grade)


def long_wall(f, mirrored, ground, key, grade=STREET):
    """Recessed outer side of a wing, going downhill: pairs, singles and small bathroom windows around the stair arch."""
    at = flipped(f, mirrored)
    w = f.width
    table = []
    for level in (0, 1, 2):
        table += [(at(5.95), .72, level, "small"), (at(8.35), .92, level), (at(15.05), .92, level), (at(17.35), .72, level, "small"),
                  (at(20.75), .90, level, "pair"), (at(23.95), .72, level, "small"), (at(26.55), .92, level)]
        if level < 2:
            table.append((at(2.35), .92, level, "pair"))
    table += [(at(1.70), .92, 2), (at(3.10), .92, 2, "door"), (at(11.70), .92, 2, "pair")]
    spans = openings(f, table, key, lambda x, level: grade or SIDE)
    band(f, spans, *BAND, .055, grade)
    # the tall stair arch
    x = at(11.7)
    if f.low or grade == HIDDEN:
        f.region(Polygon(arched(x-1.05, x+1.05, 3.72, 8.30, 1.05, 6)), .02, "5b3f45")
        archivolt(f, x, 8.30, 1.05, 1.05, .34, 0., .03, steps=6, rim=False)
    else:
        hole = arched(x-1.05, x+1.05, 3.72, 8.30, 1.05, 8)
        arch_opening(f, x, 1.05, 3.72, 8.30, 1.05, 8, 0., -.55, .07)
        f.region(Polygon(hole), -.55, WHITE, light=.74)
        archivolt(f, x, 8.30, 1.05, 1.05, .34, 0., .07, steps=8)
        for y, h, k in ((4.70, 6.45, 0), (7.10, 8.25, 1)):
            glass(f, x-.86, x+.86, y, h, -.53, .18+.5*k, False)
        fanlight(f, x, 8.42, .86, .74, -.53, .30)
        f.bar(x-1.05, x+1.05, 6.62, 6.86, -.55, -.38, WHITE, ends=False)
        f.bar(x-1.30, x+1.30, 3.62, 3.76, 0., .62, IRON)
        railing(f, x-1.27, x+1.27, 3.76, 4.72, .58, pitch=.26, thick=.05)
    # basement openings where the ground has fallen far enough
    for q, width in () if f.low else ((8.35, .86), (15.05, .92), (17.35, .7), (20.2, .86), (21.3, .86), (26.55, .92)):
        q = at(q)
        if WATER-ground(q) > 1.45:
            window(f, q, max(ground(q)+.62, 1.05), width, 2.98, seed(key, "base", round(q, 1)), head=None, jamb=JAMB,
                   cheap=max(grade, SIDE), stone=LIME)
    body(f, ground, stone=False, grade=grade)
    dentils(f, .2, w-.2, 13.94, 14.15, .10, .24, TRIM, painted=True)
    a, b = sorted((at(.35), at(4.6)))
    balcony(f, a, b, 10.36, key, grade=grade)
    if not f.low and grade == STREET:
        for q in (4.75, 19.0):
            downspout(f, at(q), ground(at(q))-.2)


def downspout(f, x, y):
    f.bar(x-.06, x+.06, y, 13.4, 0., .16, TRIM, top=False, bottom=False)
    f.bar(x-.15, x+.15, 13.3, 13.6, 0., .26, TRIM, top=False)


def south(f, ground, key):
    """The rear faces the trees below. Plain sashes, four storeys because of the slope."""
    w = f.width
    for i in range(8):
        x = 1.95+(w-3.9)*i/7
        for level in range(3):
            window(f, x, SILLS[level], 1.02, HEADS[level], seed(key, i, level), cheap=HIDDEN, stone=LIME)
        if i not in (3, 4) and not f.low:
            window(f, x, max(1.15, ground(x)+.6), 1.02, 2.92, seed(key, i, "b"), cheap=HIDDEN, head=None, stone=LIME)
    band(f, [], *BAND, .05, HIDDEN)
    c = w/2
    front_door(f, c, ground(c)+.12, .2, 1.9)
    if not f.low:
        f.bar(c-1.4, c+1.4, -1., ground(c)+.10, 0., 1.5, LIME_OLD, bottom=False)
    body(f, ground, stone=False, grade=HIDDEN)
    dentils(f, .2, w-.2, 13.94, 14.15, .10, .24, TRIM, painted=True)


def step(f, ground, key):
    """The short return where the front block stands forward."""
    for level in (0, 1):
        window(f, f.width*.5, SILLS[level], .8, HEADS[level], seed(key, level), cheap=SIDE, stone=LIME)
    band(f, [], *BAND, .05, HIDDEN)
    body(f, ground, grade=HIDDEN)
    dentils(f, .1, f.width-.1, 13.94, 14.15, .10, .24, TRIM, painted=True)


def side_porch(f, c, key, street):
    """Low arched porch over a stair door in the court."""
    D, T, half = 1.55, .36, 1.75
    a, b = c-half, c+half
    if f.low:
        f.bar(a, b, 1.4, 6.9, 0., D, BRICK_RED, BRICK, bottom=False)
        f.region(Polygon(arched(c-1.2, c+1.2, 2.72, 4.95, 1.1, 4)), D+.02, LIME)
        f.region(Polygon(arched(c-.95, c+.95, 2.72, 4.95, .85, 3)), D+.05, "7b4640")
        return
    lo, hi = 6.55, 6.95
    s = 3
    top = [(a, hi), (a+.55, hi)]+swoop(a+.55, hi, a+1.05, lo, s)[1:]+swoop(b-1.05, lo, b-.55, hi, s)+[(b, hi)]
    arch_opening(f, c, .95, 1.6, 4.95, .85, 7, D, D-T)
    archivolt(f, c, 4.95, .95, .85, .32, D, D+.05, steps=7)
    crest(f, top, 1.4, D-T, D, BRICK_RED, LIME_OLD, thick=.12, lip=.07, rear=6.2)
    for side in (-1, 1):
        t = f.turn(a) if side < 0 else f.turn(b, D, back=True)
        m = (lambda x: x) if side < 0 else (lambda x: D-x)
        line = sorted([(m(0.), lo), (m(D-T-.35), lo), (m(D-T), hi)])
        x = m((D-T)*.5)
        if side == street:
            arch_opening(t, x, .40, 1.6, 5.05, .40, 5, 0., -T)
            archivolt(t, x, 5.05, .40, .40, .24, 0., .05, steps=5, rim=False)
        crest(t, line, 1.4, -T, 0., BRICK_RED, LIME_OLD, thick=.12, lip=.07, ends=False, rear=6.2)
    f.face(((a+T, 6.1, 0), (b-T, 6.1, 0), (b-T, 6.1, D-T), (a+T, 6.1, D-T)), TRIM, light=.8)
    f.face(((a+T, 6.2, D-T), (b-T, 6.2, D-T), (b-T, 6.2, 0), (a+T, 6.2, 0)), "b98a6a")
    front_door(f, c, 3.10, seed("side", key), 1.7)
    f.bar(a+T, b-T, 1.4, 3.10, 0., D-.06, LIME_OLD, bottom=False, ends=False)
    f.bar(c-.95, c+.95, 1.4, 2.92, D-.06, D+.34, LIME_OLD, bottom=False)
    lamp(f, c, 5.35, D-.72, 1.1, hang=.42)


def court_side(f, mirrored, key):
    """A wing's court side. x runs from the street (0) to the back of the court."""
    at = flipped(f, mirrored)
    w = f.width
    gx = 20.4
    table = []
    for level in (0, 1, 2):
        table += [(at(1.45), .96, level), (at(8.0), .92, level), (at(14.6), .92, level), (at(25.4), .92, level, "pair")]
        if level < 2:
            table += [(at(4.55), .92, level, "pair"), (at(11.3), .92, level, "pair")]
        else:
            table += [(at(3.65), .92, 2, "door"), (at(5.10), .92, 2), (at(10.6), .92, 2, "door"), (at(12.05), .92, 2)]
        if level:
            table += [(at(gx), .92, level, "pair")]
    near = lambda x, level: STREET if (level == 0 and at(x) < 13.) or at(x) < 3. else HIDDEN if level == 2 and at(x) > 14. else SIDE
    band(f, openings(f, table, key, near), *BAND, .055)
    body(f, lambda x: 2.75)
    quoins(f, 1 if mirrored else -1, WATER+.27, BAND[0])
    bracket(f, at(.27))
    dentils(f, .3, w-.3, 13.94, 14.15, .10, .24, TRIM, painted=True)
    for x0, x1, g in ((2.75, 6.1, STREET), (9.7, 13.0, SIDE)):
        a, b = sorted((at(x0), at(x1)))
        balcony(f, a, b, 10.36, (key, x0), 1.05, g)
    side_porch(f, at(gx), key, 1 if mirrored else -1)
    if not f.low:
        for q in (2.35, 16.1):
            downspout(f, at(q), 2.5)


def gable_line(c, half, height, y, low=False):
    """The Flemish outline over the court: shoulders, a step and a round crown."""
    n, k = (1, 4) if low else (3, 7)
    left = [(-half, .25*height), (-.83*half, .25*height)]
    left += [(-.83*half+.31*half*(1-math.cos(t*math.pi/2/n)), .25*height+.28*height*math.sin(t*math.pi/2/n)) for t in range(1, n+1)]
    left += [(-.52*half, .64*height), (-.36*half, .64*height)]
    head = [(-.36*half*math.cos(math.pi*i/k), .64*height+.36*height*math.sin(math.pi*i/k)) for i in range(1, k)]
    return [(c+x, y+h) for x, h in left+head+[(-x, h) for x, h in reversed(left)]]


def gable(f, c, half, height, named=False):
    base = 14.52
    y0, y1 = base+.29*height, base+.52*height
    for i in (-1, 0, 1):
        x, w = c+i*.19*half, .125*half
        z = .02 if f.low else -.16
        if not f.low:
            f.cut(rect(x-w/2, x+w/2, y0, y1))
            f.jambs(rect(x-w/2, x+w/2, y0, y1), 0., -.16, JAMB)
        f.face(((x-w/2, y0, z), (x+w/2, y0, z), (x+w/2, y1, z), (x-w/2, y1, z)), GLAZE, WINDOW, .25+.1*i)
    if not f.low:
        f.bar(c-.31*half, c+.31*half, y1, y1+.24, 0., .06, LIME)
        f.bar(c-.29*half, c+.29*half, y0-.13, y0+.01, -.1, .08, LIME)
    crest(f, gable_line(c, half, height, base, f.low), base, -.42, 0., BRICK_RED, LIME_OLD, thick=.14, lip=.08, light=.98,
          under=False, rear=False if f.low else base+1.6)
    if named:
        a, b = c-.50*half, c+.50*half
        f.bar(a, b, base+.17, base+.88, 0., .09, LIME)
        if not f.low:
            f.text("DAVENPORT", c, base+.35, .10, .84*half, .36, "6d5048", weight=640)


def stair_house(f, c, half, depth, high=2.35, low_=1.65):
    """The stair head behind each gable, under a pale green roof."""
    y = DECK-.05
    a, b = c-half, c+half
    z0, z1 = -.42, -.42-depth
    wall = mix(BRICK_RED, "c98a6c", .35)
    for x, s in ((a, -1), (b, 1)):
        pts = ((x, y, z1), (x, y, z0), (x, y+high, z0), (x, y+low_, z1))
        f.face(pts if s < 0 else tuple(reversed(pts)), wall, BRICK, light=.95, mapping=[PLAIN]*4)
    f.face(((b, y, z1), (a, y, z1), (a, y+low_, z1), (b, y+low_, z1)), wall, BRICK, mapping=[PLAIN]*4)
    e = .22
    def r(x, t, d=0.):
        return (x, y+high+(low_-high)*t+.10+d, z0+(z1-z0)*t)
    f.face((r(a-e, 0), r(b+e, 0), r(b+e, 1.05), r(a-e, 1.05)), SAGE, light=1.02)
    f.face((r(b+e, 1.05, -.16), r(a-e, 1.05, -.16), r(a-e, 1.05), r(b+e, 1.05)), SAGE, light=.85)
    if f.low:
        return
    for x, s in ((a-e, -1), (b+e, 1)):
        pts = (r(x, 1.05, -.16), r(x, 0, -.16), r(x, 0), r(x, 1.05))
        f.face(pts if s < 0 else tuple(reversed(pts)), SAGE, light=.85)
    for i in range(1, 6):
        x = a-e+(b-a+2*e)*i/6
        f.face((r(x-.03, 0, .035), r(x+.03, 0, .035), r(x+.03, 1.05, .035), r(x-.03, 1.05, .035)), mix(SAGE, "f7ecd8", .35))
    f.face(((a+1.35, y, z1-.02), (a+.6, y, z1-.02), (a+.6, y+1.45, z1-.02), (a+1.35, y+1.45, z1-.02)), "6d7f72")


def court_back(f, key):
    """The head of the court: a two-storey arcade under the gable that carries the name."""
    w = f.width
    c = w/2
    top = [(c+x*.82, .62) for x in (-1, 0, 1)]
    for i, (x, width) in enumerate(top):
        window(f, x, SILLS[2], width, HEADS[2], (.2, .92, .33)[i], head=None, stone=LIME)
    eared(f, 0, 0, HEADS[2], LIME, .34, ear=.2, splits=[(x-q/2, x+q/2) for x, q in top])
    for x in (-2.55, 2.55):
        window(f, c+x, SILLS[2]+.25, .78, HEADS[2], seed(key, "side", x), t=.34, stone=LIME)
    band(f, [(c-1.15, c+1.15), (c-2.96, c-2.14), (c+2.14, c+2.96)], *BAND, .05)
    body(f, lambda x: 2.4)
    dentils(f, .8, w-.8, 13.94, 14.15, .10, .24, TRIM, painted=True)
    # one broad elliptical arch between two narrow round ones, above and below
    D, T = 1.85, .40
    a, b = .05, w-.05
    lo, hi = 11.12, 11.62
    s = 2 if f.low else 3
    p, q = c-2.02, c+2.02
    line = [(a, hi-.12), (p-.5, hi-.12), (p-.42, hi), (p+.12, hi)]+swoop(p+.12, hi, p+.80, lo, s)[1:]
    line += swoop(q-.80, lo, q-.12, hi, s)+[(q+.42, hi), (q+.5, hi-.12), (b, hi-.12)]
    arches = [(c, 1.58, 9.35, .92, 7.10), (c, 1.58, 5.62, .86, 1.5), (c-2.86, .54, 9.40, .54, 7.95), (c+2.86, .54, 9.40, .54, 7.95),
              (c-2.86, .54, 5.55, .54, 4.35), (c+2.86, .54, 5.55, .54, 4.35)]
    for x, r, spring, rise, y in arches[:2] if f.low else arches:
        n = 4 if f.low else 8 if r > 1 else 5
        if f.low:
            f.region(Polygon(arched(x-r, x+r, max(y, 2.6), spring, rise, n)), D+.015, "58373a")
        else:
            arch_opening(f, x, r, y, spring, rise, n, D, D-T)
        if r > 1 or not f.low:
            archivolt(f, x, spring, r, rise, .34 if r > 1 else .26, D, D+.05, steps=n, rim=r > 1)
    crest(f, line, 1.2, D-T, D, BRICK_RED, LIME_OLD, thick=.13, lip=.08, rear=11.0, ends=False)
    f.bar(a, b, 6.92, 7.10, D, D+.10, LIME, ends=False)
    if f.low:
        return
    for y, col in ((7.10, TILE), (11.0, "b98a6a")):
        f.face(((a, y, D-T), (b, y, D-T), (b, y, 0), (a, y, 0)), col)
    for y in (6.9, 10.9):
        f.face(((a, y, 0), (b, y, 0), (b, y, D-T), (a, y, D-T)), TRIM, light=.78)
    railing(f, c-1.58, c+1.58, 7.10, 8.02, D-T/2, pitch=.26, posts=False, thick=.05)
    front_door(f, c, FLOOR, .10, 2.5)
    front_door(f, c, 7.10, .52, 1.7)
    lamp(f, c, 6.10, D-1.0, 1.3, hang=.5)
    lamp(f, c, 9.75, D-1.0, 1.1, hang=.6)
    # steps down to the garden
    f.face(((a, FLOOR, D-.3), (b, FLOOR, D-.3), (b, FLOOR, 0), (a, FLOOR, 0)), TILE)
    for i in range(5):
        y, z = FLOOR-.2*i, D+.34*i
        f.face(((c-1.58, y-.2, z), (c+1.58, y-.2, z), (c+1.58, y, z), (c-1.58, y, z)), LIME_OLD, light=.84)
        f.face(((c-1.58, y, z), (c+1.58, y, z), (c+1.58, y, z-.34), (c-1.58, y, z-.34)), LIME, light=.98)
    for s_ in (-1, 1):
        x = c+s_*1.86
        t = f.turn(x-.24)
        t.solid([(D, 1.2), (D+1.75, 1.2), (D+1.75, 3.05), (D+1.35, 3.18), (D+.3, 3.95), (D, 3.95)], -.48, 0., LIME_OLD, both=True,
                skip=lambda nx, ny: ny < -.9 or nx < -.9)
        pot(f, x, D+1.52, 3.10, 1.35, "8f5a50", "bay", (key, s_))


# --- roof -----------------------------------------------------------------------------------------------------
def parapets(pens):
    """Dark weathered brick above the cornice. It rises in a swoop at the corners of the front blocks."""
    def lay(f, line):
        crest(f, line, DECK-.05, -.36, -.03, PARAPET, CAPSTONE, thick=.11, lip=.05, under=False)
    def run(name, left, right, l_len=1.95, r_len=1.95):
        f = pens[name]
        w = f.width
        s = 1 if f.low else 3
        line = [(0., left), (l_len, left)]+swoop(l_len, left, l_len+.75, LOW, s)[1:] if left > LOW else [(0., LOW)]
        line += swoop(w-r_len-.75, LOW, w-r_len, right, s)+[(w, right)] if right > LOW else [(w, LOW)]
        lay(f, line)
    run("west_front", HIGH, HIGH)
    run("east_front", HIGH, HIGH)
    run("west_block", HIGH, HIGH, 1.95, 1.3)
    run("east_block", HIGH, HIGH, 1.3, 1.95)
    run("step_w", HIGH, LOW, .5)
    run("step_e", LOW, HIGH, r_len=.5)
    run("west_long", LOW, 15.62, r_len=1.3)
    run("east_long", 15.62, LOW, l_len=1.3)
    run("south", 15.62, 15.62, 1.3, 1.3)
    for name, flip in (("court_e", False), ("court_w", True)):
        f = pens[name]
        w = f.width
        s = 1 if f.low else 3
        for line in ([(0., HIGH), (1.2, HIGH)]+swoop(1.2, HIGH, 1.95, LOW, s)[1:]+[(20.4-2.55, LOW)], [(20.4+2.55, LOW), (w, LOW)]):
            lay(f, [(w-x, y) for x, y in reversed(line)] if flip else line)


def deck(mesh, low):
    """Tan membrane, a little uneven in tone, as the aerial shows it."""
    area = Polygon([(x-P[0], z-P[2]) for x, z in grow(RING, -.3)])
    membrane(mesh, area, DECK, ROOF, "ddc6a5", "a18672", 60. if low else 7.6, "davenport roof")


def condenser(mesh, x, z, low=False):
    f = Pen.at(mesh, x-P[0], z-P[2], .345, low, DECK)
    if low:
        f.bar(-1.05, 1.05, 0., .9, -.42, .42, "cbbca6", bottom=False)
        return
    f.bar(-1.05, 1.05, 0., .92, -.44, .44, "cbbca6", bottom=False, rear=True)
    f.face(((-.035, 0., .445), (.035, 0., .445), (.035, .92, .445), (-.035, .92, .445)), "8f7d75")
    for c in (-.54, .54):
        f.face([(c+.33*math.cos(math.tau*i/8), .93, -.33*math.sin(math.tau*i/8)) for i in range(8)], "6f5f61", mapping=[PLAIN]*8)
        f.face(((c-.34, .26, .445), (c+.34, .26, .445), (c+.34, .74, .445), (c-.34, .74, .445)), "8f7d75")


def roof(mesh, pens, low):
    deck(mesh, low)
    parapets(pens)
    f = pens["court_back"]
    gable(f, f.width/2, f.width/2-.02, 3.75, True)
    stair_house(f, f.width/2, 2.6, 4.4)
    for name, g in (("court_w", pens["court_w"].width-20.4), ("court_e", 20.4)):
        gable(pens[name], g, 2.62, 3.30)
        stair_house(pens[name], g, 2.35, 5.4)
    for x, z in ((523.6, -444.6), (521.2, -437.2), (518.0, -424.6), (543.2, -437.3), (524.0, -411.0))[:3 if low else 5]:
        condenser(mesh, x, z, low)
    if low:
        return
    for x, z, r in ((526.5, -439.8, .1), (516.0, -419.5, .1), (545.8, -432.6, .1), (533.8, -412.2, .12), (512.8, -414.8, .1)):
        Pen.at(mesh, x-P[0], z-P[2], 0., False, DECK).lathe(0, 0, [(0., r*1.2), (.62, r), (.62, 0.)], "8c7a72", 6)
    Pen.at(mesh, 547.2-P[0], -437.2-P[2], .345, False, DECK).block(-.6, .6, 0., .5, -.5, .5, "d8c6a8", .06, rear=True)


# --- ground ---------------------------------------------------------------------------------------------------
def bed(mesh, pts, h=.10, colour=STRAW_BED, edge="6f4c40"):
    """A low mounded planting bed. pts are model (x, z, ground)."""
    n = len(pts)
    cx, cz, cy = (sum(p[i] for p in pts)/n for i in range(3))
    f = Pen.at(mesh, 0, 0)
    if sum(a[0]*b[1]-b[0]*a[1] for a, b in zip(pts, pts[1:]+pts[:1])) < 0:
        pts = list(reversed(pts))
    def inner(p, k=.90):
        return cx+(p[0]-cx)*k, p[2]+h, cz+(p[1]-cz)*k
    for a, b in zip(pts, pts[1:]+pts[:1]):
        f.face(((b[0], b[2]-.30, b[1]), (a[0], a[2]-.30, a[1]), inner(a), inner(b)), [edge, edge, colour, colour], light=.95, mapping=[PLAIN]*4)
        f.face((inner(b), inner(a), (cx, cy+h*1.6, cz)), [colour, colour, mix(colour, "a87c5c", .5)], mapping=[PLAIN]*3)


def garden(mesh, pens, low):
    """Pine-straw beds from the porches to the walk, hollies, two dogwoods and a row of pansies along the pavement."""
    e, w = pens["east_front"], pens["west_front"]
    def ge(x, z):                         # both sampled from the game's ground; x runs from the outer corner to the court
        return 2.68+(2.90-2.68)*x/14.46+z*.030*max(0., x/14.46)
    def gw(x, z):
        return 3.07+(2.97-3.07)*x/14.66+z*.050
    for f, g, at in ((e, ge, lambda x: x), (w, gw, lambda x: w.width-x)):
        wide = f.width                    # the court corner; the walk's edge is 2.6 m further
        def spot(x, z):
            px, _, pz = f.point(at(x), 0, z)
            return px, pz, g(x, z)
        def bush(x, z, size, colour, k, squash=.86):
            shrub(f, at(x), z, g(x, z), size, colour, (f is e, k), squash, sides=10 if size > 1.5 else 8)
        bush(1.75, 1.45, 2.35, LEAF_DEEP, 0, .98)
        if not low:
            bush(12.25, 1.15, 1.70, LEAF_DEEP, 1)
        px, _, pz = f.point(at(wide+.65), 0, 2.05)
        tree(mesh, (px, g(wide+.65, 2.05)+.08, pz), 3.7, 3.2, "7c9250", ("dogwood", f is e), low, "8b6a58", 6, None, .36,
             ("fbe9df", "f6d3cb", "fff6e6"), stems=3, sides=12, rings=5, blooms=11)
        if low:
            continue
        bed(mesh, [spot(*q) for q in ((11.45, .05), (wide+1.1, .22), (wide+2.55, .10), (wide+2.55, 4.2), (13.0, 4.45), (11.7, 4.3), (11.45, 3.0))])
        bed(mesh, [spot(*q) for q in ((.1, .05), (3.35, .05), (3.35, 3.0), (2.6, 4.0), (1.0, 4.1), (.1, 3.2))])
        bush(2.95, 3.0, 1.15, LEAF, 2, .7)
        bush(1.0, 3.15, 1.25, LEAF, 3, .7)
        bush(12.15, 3.05, 1.35, LEAF, 4, .72)
        bush(wide+1.75, 1.15, .75, LEAF_DEEP, 5)
        rng = random.Random("pansies")
        row = [(12.9+(wide+2.2-12.9)*(i+.5)/11+rng.uniform(-.08, .08), 3.92+rng.uniform(-.13, .13)) for i in range(11)]
        for x, z in row[1::3]:
            dome(mesh, f.point(at(x), g(x, z)+.06, z), (.62, .16, .27), LEAF, ("pansy", round(x, 1)), .1, 7, 2, sink=.3)
        blossoms(f, [(at(x), z, g(x, z)+.20) for x, z in row], ("f2c14e", "fff0c4", "f2c14e", "e8a04a"), (f is e), .11)
    walk(mesh, low)
    if not low:
        court(mesh, pens)


def court_frame(mesh, low=False):
    """x across the court (0 = its middle), z towards the street from the line of the wing ends."""
    m = [(C[8][i]+C[5][i])/2 for i in (0, 1)]
    b = [(C[7][i]+C[6][i])/2 for i in (0, 1)]
    l = math.dist(m, b)
    f = Pen.at(mesh, m[0]-P[0], m[1]-P[2], 0., low)
    f.dx, f.dz = (m[1]-b[1])/l, -(m[0]-b[0])/l
    return f, l


def court_ground(z):
    """The game's ground in the court: level, rising a hand's width to the street."""
    return 2.94+.045*z if z > 0 else max(2.69, 2.94+z*.075)


def walk(mesh, low):
    """Brick walk from the pavement to the back of the court, laid on the ground so that a bicycle can roll in."""
    f, l = court_frame(mesh, low)
    half = 1.05
    edges = [4.9, 0., -3.4, -l+3.4] if low else [4.95, 1.6, 0., -3.4, -l+3.4]
    for a, b in zip(edges, edges[1:]):
        n = 1 if low else max(1, round((a-b)/1.0))
        for i in range(n):
            p, q = a+(b-a)*i/n, a+(b-a)*(i+1)/n
            yp, yq = court_ground(p)+.045, court_ground(q)+.045
            f.face(((-half, yp, p), (half, yp, p), (half, yq, q), (-half, yq, q)), WALK[i % 2], mapping=[PLAIN]*4)
        if low:
            continue
        ya, yb = court_ground(a)+.045, court_ground(b)+.045
        for s in (-1, 1):
            x0, x1 = sorted((s*half, s*(half+.16)))
            f.face(((x0, ya+.03, a), (x1, ya+.03, a), (x1, yb+.03, b), (x0, yb+.03, b)), LIME_OLD, mapping=[PLAIN]*4)
            o = s*(half+.16)
            side = ((o, ya-.25, a), (o, yb-.25, b), (o, yb+.03, b), (o, ya+.03, a))
            f.face(side if s > 0 else tuple(reversed(side)), LIME_OLD, light=.8, mapping=[PLAIN]*4)


def court(mesh, pens):
    """Quarter-round garden walls with an iron fence and an open gate; grass, shrubs, a lamp and a bench on each side."""
    f, l = court_frame(mesh)
    g = court_ground
    y = 2.92
    rows = [(0., y-.9, LIME, .92), (.05, y+.36, LIME, 1.04), (0., y+.40, BRICK_RED, .98, BRICK), (0., y+.92, LIME_OLD, .72),
            (.07, y+.92, LIME, 1.), (.07, y+1.05, LIME, 1.06), (-.38, y+1.05, BRICK_RED, .9, BRICK), (-.31, y-.6, LIME, 1.)]
    for s in (-1, 1):
        path = [(s*3.78, .15), (s*2.55, .10), (s*1.68, -.28), (s*1.36, -1.0)]
        ring = [(q[0], q[2]) for q in (f.point(x, 0, z) for x, z in (path if s < 0 else reversed(path)))]
        ring.reverse()
        sweep(mesh, ring, (0., 0., 0.), rows, closed=False)
        for a, b in zip(ring, ring[1:]):
            t = Pen(mesh, a, b, (0., 0., 0.))
            railing(t, 0., t.width, y+1.05, y+2.0, -.15, pitch=.30, posts=False, thick=.05)
        x, z = path[-1]
        f.bar(x-.10, x+.10, y-.6, y+2.15, z-.10, z+.10, IRON, rear=True, bottom=False)
        f.lathe(x, z, [(y+2.13, .15), (y+2.22, .13), (y+2.42, 0.)], IRON, 6)
        t = f.turn(s*1.36, -1.08, back=True)
        railing(t, .06, 1.2, y-.02, y+1.9, 0., pitch=.23, thick=.05)
        for a, b in ((-1.9, -9.3), (-10.4, -17.6)):
            corners = [(f.point(s*x, 0, z), g(z)) for x, z in ((1.32, a), (3.7, a), (3.7, b), (1.32, b))]
            bed(mesh, [(q[0], q[2], h) for q, h in corners], .09, "8a9a55", "6d6f45")
        for k, (x, z, size, col) in enumerate(((3.2, -2.6, 1.05, LEAF_DEEP), (3.25, -7.9, 1.15, LEAF), (3.2, -11.2, 1.0, LEAF),
                                               (3.2, -16.6, 1.2, LEAF_DEEP))):
            shrub(f, s*x, z, g(z)+.05, size, col, ("court", s, k), sides=8)
        rng = random.Random("court %d" % s)
        blossoms(f, [(s*rng.uniform(1.5, 2.1), z+rng.uniform(-.2, .2), g(z)+.16) for z in (-2.3, -2.8, -8.6, -11.1)],
                 ("f4d9c4", "f2c14e", "e7a0a0"), ("court", s), .09)
        lamppost(f, s*1.62, -5.6 if s < 0 else -13.9, g(-5.6))
        q = f.point(s*2.75, 0, -5.9 if s > 0 else -13.4)
        seat = Pen.at(mesh, q[0], q[2], 0., False, g(-6.)+.07)
        seat.dx, seat.dz = f.dz*s, -f.dx*s               # facing the walk
        bench(seat, 0, 0, 0, 1.75)


def lamppost(f, x, z, y, h=2.7):
    f.lathe(x, z, [(y-.2, .13), (y+.16, .12), (y+.30, .055), (y+h-.38, .042), (y+h-.33, .09)], IRON, 6)
    lamp(f, x, y+h, z, 1.25, hang=.01)


def hulls(pens):
    """Bodies for what stands in front of the City block: the porch floors with a ramp over their steps, and the piers."""
    out = []
    for name, c in (("east_front", 7.40), ("west_front", pens["west_front"].width-7.40)):
        f = pens[name]
        a, b = c-3.85, c+3.85
        def box(n, x0, x1, y0, y1, z0, z1):
            out.append(hull_mesh("davenport_%s_%s" % (name, n), [f.point(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]))
        box("floor", a, b, 1.5, FLOOR, 0., 2.55)
        out.append(hull_mesh("davenport_%s_ramp" % name, [f.point(x, y, z) for x in (a+.3, b-.3)
                                                         for y, z in ((1.5, 2.5), (FLOOR, 2.5), (2.70, 4.25), (1.5, 4.25))]))
        for i in range(3):
            x0 = a+i*(2.66+.7933)
            box("pier%d" % i, x0, x0+.793, FLOOR, 7.98, 2.09, 2.55)
        box("top", a, b, 6.94, 7.02, 0., 2.55)
    return out


def build(low=False):
    mesh = Mesh()
    names = ("step_w", "west_block", "west_front", "court_w", "court_back", "court_e", "east_front", "east_block", "step_e",
             "east_long", "south", "west_long")
    pens = {n: Pen(mesh, a, b, P, low) for n, a, b in zip(names, RING, RING[1:]+RING[:1])}
    wing_front(pens["east_front"], False, slope(14.46, 2.68, 2.90), "east")
    wing_front(pens["west_front"], True, slope(14.66, 2.97, 3.07), "west")
    block_side(pens["west_block"], False, slope(12.06, 3.07, 2.29), "wb")
    block_side(pens["east_block"], True, slope(11.94, 1.9, 2.7), "eb", HIDDEN)
    step(pens["step_w"], slope(2.9, 2.29, 2.5), "sw")
    step(pens["step_e"], slope(3.3, 2.07, 1.9), "se")
    long_wall(pens["west_long"], False, slope(28.85, 2.45, 0.), "wl")
    long_wall(pens["east_long"], True, slope(28.48, .5, 2.07), "el", HIDDEN)
    south(pens["south"], slope(30.2, 0., .5), "s")
    court_side(pens["court_e"], False, "ce")
    court_side(pens["court_w"], True, "cw")
    court_back(pens["court_back"], "cb")
    if low:
        rows = [(0., TOP-.02, TRIM, .94), (.12, 14.15, TRIM, .80), (.94, 14.15, TRIM, 1.), (.98, 14.56, "d9c3a0", 1.02), (-.1, 14.62, TRIM, 1.)]
    else:
        rows = [(0., TOP-.02, TRIM, .7), (.10, TOP-.02, TRIM, .98), (.10, 13.93, LIME_OLD, .92), (.13, 14.15, TRIM, .80),
                (.86, 14.15, TRIM, 1.), (.86, 14.27, TRIM, .90), (.98, 14.42, TRIM, 1.03), (.98, 14.53, "d9c3a0", 1.02), (-.1, 14.62, TRIM, 1.)]
    sweep(mesh, RING, P, rows)
    roof(mesh, pens, low)
    garden(mesh, pens, low)
    return mesh, pens


def main():
    out = Path(sys.argv[sys.argv.index("--out")+1]) if "--out" in sys.argv else ROOT/"build/round-2026-12-21/models"/ID
    for low in (False, True):
        mesh, pens = build(low)
        name = ID+("_lod1" if low else "")
        size = save(out/(name+".glb"), name, mesh, () if low or "--no-hulls" in sys.argv else hulls(pens))
        print(name, mesh.triangles, "triangles", len(mesh.pos), "corners", size, "bytes")


if __name__ == "__main__":
    main()
