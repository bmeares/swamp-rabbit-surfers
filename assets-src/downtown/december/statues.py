"""Four bronzes that people meet on foot: Max Heller, Shoeless Joe Jackson, Charles Townes, Sterling High School.

    python3 assets-src/downtown/december/statues.py [id ...] [--out=DIR]

Writes <id>.glb and <id>_lod1.glb. The technique (clay, mould, chasing, patina) is explained in statues_kit.py.
Every figure faces -Z: its right hand is at +X, and somebody who stands in front of it sees +X on the left.
Pose, clothes, objects and bases follow photographs of the real statues; see REPORT.md next to the models.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from statues_kit import *  # noqa: E402,F403

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..'))
OUT = os.path.join(ROOT, 'build', 'round-2026-12-21', 'models', 'statues')

# December's palette (tools/bake_court_bronzes.gd)
CAST, WORN, HAIR, AGED = '946f53', 'ad8353', '654532', '5a6655'
FROCK, FOLD, TROUSER, OXIDE = '4c4638', '65513d', '655643', '53685b'
BRASS, COAL, GRANITE = 'c79855', '312d29', '433837'
LIMESTONE, STONE_TOP, DARK_STONE = 'b19b85', 'd9c4a8', '81705d'
LETTER = 'eaca8a'


# ------------------------------------------------------------------ heads
def skull():
    """The face all of December's people share: a round egg, full cheeks, a button nose, small ears."""
    c = Clay(.1)
    c.ball((0, .055, .012), (.294, .262, .262))
    c.ball((0, -.095, -.02), (.268, .212, .23), k=.12)
    c.ball((0, -.24, -.13), (.08, .055, .065), k=.08)
    for s in (-1, 1):
        c.ball((s * .15, -.145, -.17), (.085, .07, .065), k=.07)
        c.fold([(s * .06, -.03, -.26), (s * .12, -.02, -.25), (s * .19, -.045, -.2)], .034, -.0075)
        c.ball((s * .286, -.075, .025), (.046, .074, .05), turn(UP, s * 22), k=.018)
        c.cut(Ball((s * .335, -.07, -.012), (.032, .044, .03)), k=.016)
    c.ball((0, -.1, -.262), (.041, .034, .036), k=.022)
    c.fold([(-.085, -.148, -.25), (0, -.178, -.262), (.085, -.148, -.25)], .014, -.009)
    return c


def face(yard, clay, brow=HAIR, bushy=1., lift=0., low=False, smile=.066, eye=COAL, lashes=False):
    """Eyes, glints, brows and smile, laid on the clay of the head (in the head's own frame)."""
    f = lambda x, y, out=0.: front(clay, x, y) - vec(0, 0, out)
    for s in (-1, 1):
        e = f(s * .117, -.062)
        yard.egg(e + vec(0, 0, .004), (.0275, .045, .017), eye, turn(UP, -s * 17), n=6 if low else 12, rings=3 if low else 6, half=(0, 0, -1), shine=.9)
        if low:
            continue
        yard.egg(f(s * .117 + .0085, -.045, .0145), (.0088, .0105, .006), 'f0cf8c', n=5, rings=3, half=(0, 0, -1), shine=.9)
        if lashes:
            yard.tube([f(s * .098, -.026, .006), f(s * .126, -.022, .009), f(s * .152, -.034, .008), f(s * .172, -.020, .006)], [.003, .0058, .0056, .002], eye, n=4, per=2, caps=False)
        b = [f(s * x, y + lift, .003) for x, y in ((.054, .006), (.078, .018), (.118, .03), (.160, .026), (.198, .004))]
        yard.tube(b, [.003, .0115 * bushy, .0165 * bushy, .013 * bushy, .003], brow, n=5, per=2, up=(0, 0, 1), caps=False)
    m = [f(x, y, .001) for x, y in ((-smile, -.148), (-smile * .5, -.166), (0, -.172), (smile * .5, -.166), (smile, -.148))]
    yard.tube(m, [.0035, .0075, .0085, .0075, .0035], COAL, n=4, per=1, caps=False)


def head_weight(V):
    """More triangles for the face than for the back of the head, most for the nose."""
    n = np.linalg.norm(V - vec(0, -.105, -.27), axis=1)
    return 3. + 9. * step(.02, -.2, V[:, 2]) * step(.24, .12, np.abs(V[:, 0])) * step(.12, .02, V[:, 1]) + 40. * step(.09, .05, n)


# ------------------------------------------------------------------ shoes and hands
def shoe(fig, yard, name, at, yaw, colour='5b4636', sole=COAL, pitch=0., low=False, size=1., lace=True, boot=0.):
    """A round-toed lace-up. `at` is the point of the sole under the ankle, the toe points along the yaw (0: -Z)."""
    m = turn(UP, yaw) @ turn((1, 0, 0), pitch)
    c = Clay(.04)
    c.ball((0, .075, .012), (.062, .075, .072))
    c.ball((0, .05, -.135), (.07, .05, .088), k=.06)
    c.limb([(0, .085, -.01), (0, .066, -.1)], [.05, .046], k=.05)
    if boot:
        c.limb([(0, .09, .012), (0, .09 + boot, .016)], [.064, .068], k=.03)
    c.fold([(-.06, .045, -.095), (0, .098, -.1), (.06, .045, -.095)], .012, -.006)
    c.plane((0, .018, 0), (0, -1, 0), k=.004)
    p = Posed(c, at, m, size)
    fig.add(name, p, colour, (p.lo, p.hi), h=.0085, weight=1.6)
    s = Clay()
    s.loft([[0, .064, .148, -.062], [.026, .068, .153, -.062]], power=2.5, lip=.008)
    p = Posed(s, at, m, size)
    fig.add(name + ' sole', p, sole, (p.lo, p.hi), h=.0085, weight=1., small=True, shine=.4)
    if lace and not low:
        with yard.within(at, m * size):
            for z in (-.036, -.062, -.088):
                y = .106 + z * .16
                yard.tube([(-.03, y - .008, z), (0, y + .009, z - .004), (.03, y - .008, z)], [.005, .006, .005], WORN, n=4, per=1, caps=False)


def hand(fig, name, at, rot, pose, side=1, colour=CAST, bar=.03, touch=(), weight=5., size=1.):
    """A chunky hand. Its frame: the wrist at 0, fingers towards -Z, the thumb side up (+Y), the back of the hand
    at +X for a right hand (side 1) and at -X for a left one. poses: point, fist (round an upright bar), flat, pen."""
    c = Clay(.014)
    v = lambda x, y, z: (x * side, y, z)
    c.limb([v(0, 0, .05), v(0, 0, -.02)], [.043, .043])
    if pose == 'point':
        c.ball(v(.004, -.004, -.064), (.040, .058, .055), k=.03)
        for i, y in enumerate((.010, -.026, -.060)):
            c.limb([v(.026, y, -.085), v(.014, y - .001, -.134 + i * .004), v(-.024, y - .002, -.134 + i * .004), v(-.036, y - .002, -.095)], .0205 - i * .001, k=.004, per=3)
        c.limb([v(.018, .046, -.07), v(.013, .052, -.14), v(.006, .060, -.222)], [.026, .0245, .0225], k=.006)
        c.limb([v(-.016, .036, -.035), v(-.044, .080, -.075), v(-.057, .116, -.118)], [.028, .026, .0235], k=.010)
    elif pose == 'fist':
        g = bar + .021
        z0 = -.045 - g
        c.ball(v(g * .55, 0, -.055), (.036, .06, .058), k=.03)
        for i, y in enumerate((.050, .017, -.017, -.050)):
            c.limb([v(g, y, z0 + g * .5), v(g * .75, y, z0 - g * .75), v(-g * .45, y, z0 - g * .95), v(-g, y, z0 - g * .1), v(-g * .75, y, z0 + g * .55)], [.0215, .0215, .0210, .020, .018], k=.004, per=3)
        c.limb([v(-.004, .05, -.03), v(-g * .9, .062, z0 + g * .45), v(-g * .75, .058, z0 - g * .45)], [.027, .025, .022], k=.012)
    elif pose == 'flat':
        c.ball(v(.0, 0, -.062), (.03, .056, .06), k=.03)
        for i, y in enumerate((.044, .015, -.015, -.043)):
            L = (.0, .012, .006, -.014)[i]
            c.limb([v(.006, y * .9, -.095), v(-.002, y, -.14), v(-.02, y, -.178 - L)], [.0235, .023, .02], k=.008, per=2)
        c.limb([v(-.004, .04, -.03), v(-.02, .082, -.07), v(-.034, .09, -.112)], [.027, .0245, .021], k=.014)
    elif pose == 'pen':
        c.ball(v(.004, 0, -.06), (.044, .052, .058), k=.03)
        for i, y in enumerate((.018, -.013, -.04)):
            c.limb([v(.03, y, -.092), v(.008, y - .008, -.138 + i * .008), v(-.026, y - .014, -.132 + i * .01)], .0225, k=.009, per=3)
        c.limb([v(.016, .036, -.085), v(-.006, .032, -.135), v(-.03, .004, -.165)], [.024, .0225, .02], k=.01)
        c.limb([v(-.018, .034, -.04), v(-.042, .034, -.095), v(-.04, .008, -.15)], [.026, .0235, .02], k=.012)
    p = Posed(c, at, rot, size)
    fig.add(name, p, colour, (p.lo, p.hi), h=.0065, weight=weight, touch=touch, soft=.004)
    return p


def cuff(fig, name, a, b, r0, r1, colour, **kw):
    """A short band round an arm between two points."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    L = np.linalg.norm(b - a)
    m = frame(b - a, (0, 0, 1))
    c = Clay()
    c.loft([[0, r0, r0], [L, r1, r1]], a, m, lip=.008)
    fig.add(name, c, colour, h=.0075, **kw)


# ------------------------------------------------------------------ Max Heller
SUIT = '6d6048'


def greened(amount, size=.26, seed=7, colour='6b9c8a', deep=.55, stretch=(1, .55, 1)):
    """Verdigris in soft patches where rain runs, as on the weathered bronzes; still darker green in the folds."""
    verd = linear(colour)

    def f(p, V, N, light, curve):
        n = noise(V * np.array(stretch), size, seed) + .45 * noise(V, size * .42, seed + 5)
        a = step(.0, .5, n + .35 * N[:, 1]) * step(.25, .8, light) * amount * p.green
        base = patina(p, V, N, light, curve, green=.5, gold=.34, dark=deep)
        return rub(p, V, light, base * (1 - a[:, None]) + verd * (.62 + .38 * light[:, None]) * a[:, None])
    return f


def heller(low=False):
    fig, y = Figure(), Yard()
    H = .60                                         # top of the bronze plate
    O = vec(-.02, H, .05)
    P = lambda *a: vec(*a) + O
    fr = lambda poly: [(a + O[0], b + O[1]) for a, b in poly]

    # Trousers: his weight is on the left leg, the right one is set out to the side and forward. Wide, with a front
    # crease, long folds from the hip to the inside of the knee, and a break on the shoe.
    t = Clay(.05)
    t.ball(P(-.02, .84, .015), (.225, .15, .168))
    t.limb([P(-.112, .82, .02), P(-.135, .47, .0), P(-.15, .0, .045)], [.142, .113, .112], k=.05, per=5)
    t.limb([P(.090, .84, .0), P(.120, .66, -.03), P(.200, .45, -.085), P(.315, .0, -.135)], [.140, .132, .113, .112], k=.05, per=4)
    t.fold([P(.10, .74, -.14), P(.19, .52, -.21), P(.27, .28, -.235), P(.33, .06, -.25)], .017, .013)
    t.fold([P(-.10, .70, -.125), P(-.128, .47, -.118), P(-.142, .24, -.085), P(-.15, .06, -.07)], .017, .012)
    t.fold([P(.0, .68, -.13), P(.10, .56, -.165), P(.135, .42, -.15)], .02, -.014)
    t.fold([P(.24, .66, -.10), P(.235, .50, -.17), P(.20, .36, -.19)], .02, -.012)
    t.fold([P(.115, .36, -.12), P(.205, .30, -.205), P(.31, .32, -.17)], .018, .012)
    t.fold([P(-.045, .60, -.085), P(-.055, .44, -.09), P(-.09, .30, -.08)], .018, -.012)
    t.fold([P(-.235, .52, -.05), P(-.19, .42, -.105), P(-.10, .38, -.105)], .018, .011)
    for x, z, s in ((.300, -.13, 1), (-.148, .04, -1)):
        t.fold([P(x - .11, .15, z - .02), P(x, .115, z - .115), P(x + .11, .16, z - .02)], .017, -.014)
        t.fold([P(x - .11, .105, z - .02), P(x, .06, z - .118), P(x + .11, .10, z - .02)], .02, .013)
    t.plane(P(0, .034, 0), (0, -1, 0), k=.012)
    fig.add('trousers', t, SUIT, h=.0105)

    # Jacket
    right = [P(.232, 1.262, .012), P(.33, 1.12, .055), P(.385, .985, .03), P(.375, 1.04, -.12), P(.342, 1.125, -.262)]
    left = [P(-.232, 1.262, .012), P(-.335, 1.12, .055), P(-.392, .985, .07), P(-.352, .885, .045), P(-.275, .79, .015)]
    R, L = Clay(.02), Clay(.02)
    R.limb(right, [.098, .102, .094, .083, .078], per=4)
    R.fold([P(.30, .99, -.03), P(.40, .955, -.03), P(.47, 1.0, .0)], .017, .012)
    R.fold([P(.285, 1.045, -.03), P(.36, 1.05, -.075), P(.45, 1.02, -.07)], .016, -.014)
    R.fold([P(.29, 1.09, -.06), P(.37, 1.125, -.10), P(.46, 1.06, -.10)], .016, .011)
    R.fold([P(.25, 1.15, -.05), P(.34, 1.14, -.045), P(.42, 1.11, .03)], .017, -.010)
    R.plane(P(.342, 1.125, -.262), unit(vec(-.033, .085, -.142)), k=.008)
    L.limb(left, [.098, .102, .094, .083, .078], per=4)
    L.fold([P(-.29, .99, -.02), P(-.40, .945, -.02), P(-.48, 1.0, .04)], .017, .012)
    L.fold([P(-.29, 1.035, -.03), P(-.40, 1.0, -.04), P(-.47, 1.045, .03)], .016, -.014)
    L.fold([P(-.27, 1.07, -.045), P(-.37, 1.06, -.055), P(-.45, 1.09, .03)], .016, .011)
    L.fold([P(-.29, .90, -.04), P(-.37, .90, -.06), P(-.44, .93, .0)], .015, -.011)
    J = Clay(.04)
    J.loft([[.655, .316, .222, -.004, -.008], [.80, .282, .204, .0, -.018], [.94, .240, .175, .0, -.022], [1.08, .266, .186, -.006, -.012],
            [1.20, .285, .182, .002, 0], [1.30, .256, .156, .012, 0], [1.365, .17, .118, .018, 0], [1.41, .10, .09, .02, 0]], O, power=2.35, lip=.014)
    # folds that pull at the closed button, and the ones that fall from it
    hub = P(.045, .955, -.185)
    for q, w, h in (((.10, .915, -.19), .018, .014), ((.085, .87, -.20), .017, -.013), ((.075, 1.02, -.19), .017, .011)):
        pass
    J.fold([hub, P(.13, .90, -.175), P(.215, .835, -.115), P(.262, .80, -.03)], .019, .016)
    J.fold([hub + vec(.01, -.035, 0), P(.115, .845, -.185), P(.19, .765, -.15), P(.25, .72, -.07)], .018, -.013)
    J.fold([hub + vec(0, -.05, 0), P(.075, .81, -.20), P(.13, .72, -.195), P(.16, .665, -.18)], .02, .013)
    J.fold([hub + vec(.02, .03, 0), P(.14, 1.0, -.175), P(.22, 1.045, -.11)], .018, -.012)
    J.fold([hub + vec(.02, .06, 0), P(.15, 1.06, -.175), P(.235, 1.12, -.10)], .02, .010)
    J.fold([P(-.02, .955, -.18), P(-.10, .93, -.175), P(-.19, .88, -.135), P(-.255, .83, -.05)], .019, .016)
    J.fold([P(-.02, .92, -.185), P(-.10, .875, -.185), P(-.185, .80, -.15), P(-.24, .74, -.07)], .018, -.014)
    J.fold([P(-.03, .985, -.18), P(-.12, 1.0, -.17), P(-.21, 1.03, -.11)], .018, -.011)
    J.fold([P(-.10, .83, -.19), P(-.16, .74, -.18), P(-.19, .665, -.165)], .02, .012)
    J.fold([P(-.268, .82, -.03), P(-.285, .74, -.03), P(-.30, .65, -.02)], .016, -.022)
    # back: a long middle seam, a vent, and a sag in the waist
    J.fold([P(0, 1.30, .165), P(-.01, 1.08, .17), P(-.02, .92, .165), P(-.03, .67, .215)], .012, -.007)
    J.fold([P(.02, .98, .16), P(.12, .95, .15), P(.21, .99, .08)], .02, -.010)
    J.fold([P(-.05, .97, .16), P(-.14, .94, .15), P(-.22, .985, .08)], .02, -.010)
    J.add(R, k=.022)
    J.add(L, k=.022)
    V = fr([(.012, .955), (.078, 1.16), (.10, 1.45), (-.10, 1.45), (-.088, 1.16)])
    gap = fr([(.0, .895), (.062, .60), (-.105, .60)])
    region = lambda q: np.minimum(drawn(V, .03)(q), drawn(gap, .0)(q))
    coat = opening(J, region, .05)
    fig.add('jacket', coat, SUIT, (J.lo, J.hi), h=.0095, weight=1.25)
    front_box = lambda x0, x1, y0, y1: (P(x0, y0, -.30), P(x1, y1, .06))
    shirt = shell(J, drawn(fr([(.012, .92), (.10, 1.16), (.12, 1.40), (-.12, 1.40), (-.11, 1.16)]), .03), out=-.018, inn=.05)
    fig.add('shirt', shirt, WORN, front_box(-.14, .14, .90, 1.42), h=.009, green=.6)
    # wide peaked lapels; the left front lies over the right one
    lap_r = fr([(.012, .952), (.079, 1.155), (.094, 1.30), (.105, 1.375), (.150, 1.330), (.142, 1.268), (.208, 1.262), (.178, 1.17), (.118, 1.03)])
    lap_l = fr([(.052, .944), (.012, .958), (-.088, 1.155), (-.097, 1.30), (-.105, 1.375), (-.150, 1.330), (-.142, 1.268), (-.210, 1.262), (-.182, 1.17), (-.112, 1.02), (-.03, .962)])
    fig.add('lapel r', shell(J, drawn(lap_r), out=.013, k=.007), '7a6a4d', front_box(0, .24, .92, 1.40), h=.0075, weight=2.)
    fig.add('lapel l', shell(J, drawn(lap_l), out=.015, k=.007), '7a6a4d', front_box(-.24, .08, .92, 1.40), h=.0075, weight=2.)
    fig.add('handkerchief', shell(J, drawn(fr([(-.128, 1.118), (-.212, 1.136), (-.214, 1.178), (-.193, 1.160), (-.172, 1.200), (-.158, 1.158), (-.136, 1.182)])), out=.012, k=.003), 'c0a373', front_box(-.24, -.1, 1.1, 1.22), h=.0055, weight=2.5, small=True, green=.3)
    c = Clay(.01)                                   # collar of the jacket, round the back of the neck
    c.loft([[1.325, .165, .15, .026], [1.375, .15, .14, .03], [1.412, .132, .126, .032]], O, lip=.012)
    c.plane(P(0, 1.37, -.05), (0, 0, -1), k=.01)
    fig.add('jacket collar', c, '7a6a4d', h=.009)

    # soft shirt collar, knitted tie, handkerchief
    n = Clay()
    n.loft([[1.23, .215, .20, .018], [1.32, .15, .162, .018], [1.43, .118, .122, .02]], O)
    for s in (-1, 1):
        fig.add('collar %d' % s, shell(n, drawn(fr([(s * .006, 1.40), (s * .024, 1.342), (s * .098, 1.268), (s * .135, 1.335), (s * .12, 1.42)]), .02), out=.012, inn=.02, k=.006), 'b8925f',
                (P(min(0, s * .15), 1.25, -.24), P(max(0, s * .15), 1.43, .04)), h=.0075, weight=1.6, small=True, green=.5)
    if not low:
        w = lambda k: .030 + .022 * k
        rows = []
        for i in range(23):
            k = i / 22
            yy = 1.318 - .345 * k
            z = front(shirt, *(P(0, yy, 0)[:2]), z0=-.4, z1=.1)[2] if 1.30 > yy > .97 else None
            rows.append([yy, w(k), z])
        zs = [r[2] for r in rows if r[2] is not None]
        for r in rows:
            r[2] = (r[2] if r[2] is not None else (zs[0] if r[0] > 1.2 else zs[-1])) - .012 - (.006 if rows.index(r) % 2 else 0.)
        Pt, Nt, F = [], [], []
        for i, (yy, ww, z) in enumerate(rows):
            for x, dz in ((-1, .012), (-.45, 0), (.45, 0), (1, .012)):
                Pt.append(vec(O[0] + .006 + x * ww, O[1] + yy, z + dz))
                Nt.append(unit(vec(x * .5, -.12 if i % 2 else .3, -1)))
            if i:
                for c4 in range(3):
                    a = (i - 1) * 4 + c4
                    F += [(a, a + 1, a + 5), (a, a + 5, a + 4)]
        col = np.array([linear('5f7f70') if i // 4 % 2 else linear('8a7a55') for i in range(len(Pt))])
        y.put(np.array(Pt), np.array(Nt), F, col, 1., .7)
        k0 = front(shirt, *(P(.004, 1.31, 0)[:2]), z0=-.4, z1=.1)
        y.egg(k0 + vec(0, .012, -.012), (.036, .034, .026), '6f8a72', n=8, rings=4, half=(0, 0, -1))
        # six round buttons, two and two and two
        for a, b in ((.15, 1.095), (-.125, 1.09), (.047, .953), (-.088, .963), (.158, .795), (-.128, .80)):
            f = front(coat, *(P(a, b, 0)[:2]), z0=-.4)
            nn = -unit(gradient(coat, f[None], .012)[0])
            y.egg(f - nn * .002, (.024, .024, .0145), '93784c', frame(np.cross(nn, (1, 0, 0)), nn), n=9, rings=4, half=-nn)

    # hands
    fwd = unit(vec(-.10, .16, -1))
    tip = frame(np.cross(fwd, (1, 0, 0)), -fwd)
    wr = P(.340, 1.133, -.285)
    m = np.stack([np.cross(np.cross(-fwd, (1, 0, 0)), -fwd), unit(np.cross(-fwd, (1, 0, 0))), -fwd], 1)
    q = hand(fig, 'right hand', wr, m, 'point', 1)
    fig.parts[-1].touch = [(q.out((.006, .060, -.222)), .10, 1.), (q.out((-.057, .116, -.118)), .075, 1.)]
    cuff(fig, 'right cuff', wr + unit(-fwd) * .052, wr + fwd * .004, .064, .066, 'c09a66', green=.4)

    # head: bald on top, waves of hair round the sides; turned to his right, as if somebody just called him
    hr = turn(UP, -20) @ turn((1, 0, 0), 3)
    hc = P(0, 1.688, -.012)
    sk = skull()
    sk.limb([(0, -.2, .03), (0, -.38, .045)], [.112, .115], k=.04)
    head = Posed(sk, hc, hr)
    fig.add('head', head, '96795a', h=.009, weight=lambda V: head_weight((V - hc) @ hr), green=.3)
    waves = Clay(.05)
    waves.ops = list(sk.ops[:3])
    waves.lo, waves.hi = sk.lo, sk.hi
    for s in (-1, 1):
        o = .010 * (s > 0)                          # the two sides do not match exactly
        for i, (yy, start) in enumerate(((.108, 60), (.048, 61), (-.012, 108), (-.072, 116), (-.130, 118), (-.186, 124))):
            q = [scalp(sk, yy + o, s * start, .016), scalp(sk, yy + .020 + o, s * (start + (178 - start) * .28), .020), scalp(sk, yy - .012 + o, s * (start + (178 - start) * .56), .024),
                 scalp(sk, yy + .006 - o, s * (start + (178 - start) * .8), .022), scalp(sk, yy - .020 + o, s * 184, .020)]
            waves.fold(q, .0165, .026)
    side = [(-.112, .112), (-.06, .134), (-.02, .128), (.03, .146), (.09, .140), (.14, .158), (.40, .158), (.40, -.245), (.10, -.235), (.072, -.16), (.075, -.03), (.03, .004), (-.03, -.004), (-.042, -.10), (-.066, -.112), (-.084, -.09), (-.092, .02)]
    part = lambda q: outline(q, side, right=(0, 0, 1))

    class Hair:
        lo, hi = sk.lo - .05, sk.hi + .05

        def __call__(self, q):                      # thin where it starts, full behind the ears
            d, e = waves(q), part(q)
            return smax(smax(d - .003 - .014 * step(.0, -.07, e), -(d + .03), .01), e + .003, .012)
    hair = Hair()
    ph = Posed(hair, hc, hr)
    fig.add('hair', ph, '5d5540', (ph.lo, ph.hi), h=.008, weight=3.)
    with y.within(hc, hr):
        face(y, sk, brow='5d5540', bushy=1.15, low=low, smile=.075)

    shoe(fig, y, 'left shoe', P(-.15, 0, .035), 17, '5f5138', low=low)
    shoe(fig, y, 'right shoe', P(.312, 0, -.14), -13, '5f5138', low=low)

    # base: a bronze plate on two steps of pale stone, and his name on a slanted plate
    y.block((0, H - .05, 0), (.95, .1, .95), '4f7566', cast=1., shine=.6, skip='y', top='5f8471')
    y.block((0, .40, .0), (1.55, .24, 1.3), 'b8a28a', top='dcc9ac', edge=.026, skip='y')
    tones = ('b19b85', 'b59f88', 'ac967f')
    tops = ('d9c4a8', 'dcc8ad', 'd4bea2')
    if low:
        y.block((0, .1, .0), (2.3, .5, 1.9), tones[0], top=tops[0], edge=.025, skip='y')
    else:
        g = .006
        i = 0
        for z0, z1, xs in ((-.95, -.55, (-1.15, -.36, .40, 1.15)), (.55, .95, (-1.15, -.42, .34, 1.15))):
            for x0, x1 in zip(xs[:-1], xs[1:]):
                y.block(((x0 + x1) / 2, .11, (z0 + z1) / 2), (x1 - x0 - g, .48, z1 - z0 - g), tones[i % 3], top=tops[i % 3], edge=.02, skip='y')
                i += 1
        for x0, x1 in ((-1.15, -.70), (.70, 1.15)):
            y.block(((x0 + x1) / 2, .11, 0), (x1 - x0 - g, .48, 1.1 - g), tones[(i + 1) % 3], top=tops[(i + 1) % 3], edge=.02, skip='y')
            i += 1
        tilt = turn((1, 0, 0), 30)
        y.block((0, .452, -.735), (1.16, .30, .06), GRANITE, tilt, edge=.012, skip='yZ')
        plaque(y, vec(0, .452, -.735) + tilt @ vec(0, .008, -.046), 1.04, .215, [('MAX HELLER', .86, .092, .032), ('MAYOR 1971-1979', .62, .040, -.066)], tilt)
    m = fig.cast(620 if low else 6300, low, finish=greened(.52, .17), log=print)
    return join(m, y.mesh()), [hull_box((0, .1, 0), (2.3, .5, 1.9))], {}


# ------------------------------------------------------------------ Shoeless Joe Jackson
def facing(deg):
    """Unit vectors (forward, right) of somebody who has turned deg degrees from -Z towards his right (+X)."""
    a = np.radians(deg)
    return vec(np.sin(a), 0, -np.cos(a)), vec(np.cos(a), 0, np.sin(a))


def joe(low=False):
    """He has just finished his swing and watches the ball: a left-handed batter seen from his left, as the City and
    most visitors photograph him. Hands together in front, the bat over his right shoulder and up behind his head."""
    fig, y = Figure(), Yard()
    TOP = .66
    O = vec(-.02, TOP, .13)
    P = lambda *a: vec(*a) + O
    seen = lambda f, pts, out=0.: [front(f, *(P(a, b, 0)[:2]), z0=-.6, z1=.4) - vec(0, 0, out) for a, b in pts]
    fh, rh = facing(64)                             # hips
    fc, rc = facing(76)                             # chest

    # knickers
    t = Clay(.045)
    t.loft([[.70, .20, .165, .0], [.80, .222, .178, .0], [.880, .196, .156, .0], [.925, .186, .146, .0]], O, turn(UP, -64), power=2.2, lip=.012)
    rk, lk = P(.180, .47, .105), P(-.050, .465, -.155)
    ra, la = P(.272, .10, .085), P(-.250, .20, -.115)
    t.limb([P(.050, .80, .085), P(.120, .63, .100), rk, rk + (ra - rk) * .22], [.140, .134, .112, .080], k=.05, per=4)
    t.limb([P(-.045, .80, -.080), P(-.045, .63, -.125), lk, lk + (la - lk) * .22], [.140, .134, .114, .080], k=.05, per=4)
    for q, h, w in ((((-.14, .80), (-.12, .71), (-.10, .58), (-.09, .50)), .015, .018), (((-.075, .80), (-.055, .70), (-.03, .57), (-.02, .48)), -.013, .018),
                    (((.0, .80), (.03, .70), (.045, .56), (.03, .47)), .014, .018), (((.10, .80), (.12, .68), (.15, .58)), -.012, .018),
                    (((-.15, .56), (-.06, .535), (.035, .57)), .013, .016)):
        t.fold(seen(t, q), w, h)
    t.fold([P(.26, .62, .02), P(.27, .53, .04), P(.24, .46, .02)], .017, .012)
    t.fold([P(.10, .55, .0), P(.19, .50, -.01), P(.26, .52, .05)], .017, -.012)
    fig.add('knickers', t, '7b6144', h=.0105, weight=1.1)
    for n, k, a in (('r', rk, ra), ('l', lk, la)):
        s = Clay()
        d = a - k
        s.limb([k + d * .12, k + d * .42, k + d * .75, a], [.068, .071, .056, .048], per=3)
        fig.add('stocking ' + n, s, '523f2e', h=.0095, weight=1.2)
        cuff(fig, 'band ' + n, k + d * .17, k + d * .255, .083, .082, '57462f')
    shoe(fig, y, 'right shoe', P(.272, 0, .085), -80, '46382c', low=low, boot=.045)
    shoe(fig, y, 'left shoe', P(-.268, .128, -.118), -72, '46382c', low=low, boot=.045, pitch=-39)

    # jersey: loose, no collar, sleeves to the middle of the forearm
    J = Clay(.05)
    J.loft([[.922, .214, .172, .0], [.965, .240, .190, .0], [1.08, .246, .190, .0], [1.20, .250, .182, .0], [1.30, .222, .154, .004], [1.375, .140, .118, .006], [1.41, .100, .09, .008]], O, turn(UP, -76), power=2.25, lip=.014)
    K = P(.600, .985, -.095)
    d = unit(vec(-.93, .80, .55))
    T = K + d * 1.31
    HR, HL = K + d * .078, K + d * .190
    SL, SR = P(0, 1.268, 0) - rc * .222, P(0, 1.268, 0) + rc * .222
    EL, ER = P(.215, 1.205, -.305), P(.315, .945, .215)

    def grip(E, H):
        u = unit(H - E)
        u = unit(u - (u @ d) * d)
        m = np.stack([np.cross(d, -u), d, -u], 1)
        return H - u * .092, m
    WL, mL = grip(EL, HL)
    WR, mR = grip(ER, HR)
    for n, S, E, W in (('l', SL, EL, WL), ('r', SR, ER, WR)):
        u = unit(W - E)
        end = E + u * .135
        sl = Clay(.03)
        sl.limb([S - (E - S) * .05, S + (E - S) * .5, E - u * .012, end + u * .05], [.104, .106, .100, .105], per=5)
        side = unit(np.cross(E - S, W - E))
        out = unit(np.cross(side, u)) * (1 if n == 'l' else 1)
        for a, w, h in ((-.060, .016, .013), (-.020, .015, -.015), (.022, .016, .014), (.066, .016, -.011)):
            c0 = E + u * a
            x0 = unit(np.cross(u, UP))
            y0 = np.cross(x0, u)
            sl.fold([c0 + x0 * .10 + y0 * .02, c0 + x0 * .055 + y0 * .085, c0 - x0 * .055 + y0 * .085 + u * .02, c0 - x0 * .10 + y0 * .0], w, h)
            sl.fold([c0 + x0 * .10 - y0 * .02 + u * .02, c0 + x0 * .05 - y0 * .09, c0 - x0 * .05 - y0 * .09 + u * .01, c0 - x0 * .10], w, h * .8)
        sl.plane(end, u, k=.008)
        sl.cut(Limb([end - u * .035, end + u * .06], [.076, .092], 1), k=.008)
        J.add(sl, k=.03)
        arm = Clay()
        arm.limb([E + u * .02, E + u * .16, W, W + u * .02], [.060, .062, .047, .046], per=3)
        fig.add('forearm ' + n, arm, CAST, h=.009, weight=1.8)
    for q, h, w in ((((-.165, 1.20), (-.165, 1.09), (-.125, .97)), .014, .019), (((-.115, 1.19), (-.105, 1.08), (-.050, .97)), -.014, .018),
                    (((-.065, 1.17), (-.040, 1.07), (.020, .965)), .015, .019), (((-.010, 1.155), (.025, 1.06), (.085, .97)), -.014, .018),
                    (((.045, 1.15), (.085, 1.06), (.140, .975)), .014, .018), (((.09, 1.15), (.135, 1.07), (.175, 1.00)), -.011, .016)):
        J.fold(seen(J, q), w, h)
    for q, h, w in ((((-.16, 1.27), (-.05, 1.285), (.07, 1.245)), .010, .016), (((-.17, 1.225), (-.05, 1.232), (.08, 1.205)), -.013, .017), (((-.12, 1.175), (-.02, 1.180), (.09, 1.165)), .011, .016)):
        J.fold(seen(J, q), w, h)
    for a, w, h in ((-.10, .02, .012), (-.045, .019, -.012), (.01, .02, .012), (.07, .019, -.011), (.125, .018, .010)):
        q = [P(0, yy, 0) - fc * r + rc * (a + s) for yy, r, s in ((1.24, .165, .03), (1.10, .18, .0), (.965, .175, -.035))]
        J.fold(q, w, h)
    fig.add('jersey', J, '94754e', h=.0105, weight=1.3)
    # placket and buttons, towards his front; a flat band at the neck
    pl = lambda q: np.maximum(np.maximum(np.abs((q - O) @ rc) - .022, (q - O) @ -fc), np.maximum(.98 - (q - O)[:, 1], (q - O)[:, 1] - 1.36))
    fig.add('placket', shell(J, pl, out=.010, k=.005), '9b7d56', (P(-.05, .97, -.26), P(.30, 1.38, .12)), h=.007, small=True)
    nb = Clay()
    nb.loft([[1.352, .150, .128, .004], [1.392, .124, .112, .004]], O, turn(UP, -76), lip=.008)
    fig.add('neck band', nb, '5a4833', h=.008)

    # belt with its loops and the loose end, seen on the photograph
    B = Clay()
    B.loft([[.880, .211, .171, .0], [.938, .208, .168, .0]], O, turn(UP, -66), power=2.2, lip=.006)
    fig.add('belt', B, '3f3226', h=.008, weight=1.3)
    if not low:
        for a in (-150, -95, -35, 25):
            q = scalp(lambda q: B(q + P(0, 0, 0)), .917, a + 66 - 0, .004)
            n = unit(q * vec(1, 0, 1))
            y.block(P(*q), (.030, .066, .014), '57462f', frame(UP, n), edge=.005, cast=1., shine=.7, skip='zxX')
        q = scalp(lambda q: B(q + P(0, 0, 0)), .917, 48, .006)
        n = unit(q * vec(1, 0, 1))
        y.block(P(*q), (.066, .056, .016), BRASS, frame(UP, n), edge=.006, cast=1., shine=.9, skip='z')

    # his glove, stuck in the back pocket
    g = Clay(.012)
    g.ball((0, .015, 0), (.084, .085, .040))
    for i, x in enumerate((-.060, -.021, .020, .058)):
        L = (.118, .140, .138, .112)[i]
        g.limb([(x, .03, .0), (x * 1.14, .02 + L * .6, .006), (x * 1.22, .02 + L, .018)], [.029, .031, .027], k=.003, per=3)
    g.limb([(-.066, -.01, .012), (-.114, .045, .024), (-.112, .100, .036)], [.032, .033, .028], k=.008, per=3)
    g.limb([(-.108, .070, .030), (-.080, .078, .024), (-.062, .078, .016)], [.014, .014, .014], k=.006, per=2)
    back = unit(-fh * .72 - rh * .70)
    gp = P(0, .900, 0) + back * .196
    gm = frame(unit(UP + back * .22), -back) @ turn((0, 0, 1), -10)
    G = Posed(g, gp, gm, .98)
    fig.add('glove', G, 'a5713f', (G.lo, G.hi), h=.0065, weight=3., green=.5)
    pc = P(0, .84, 0) + back * .17
    along = np.cross(UP, back)
    pocket = lambda q: np.maximum(np.abs((q - pc) @ along) - .078, np.maximum(np.abs((q - pc)[:, 1]) - .066, -(q - pc) @ back - .06))
    fig.add('pocket', shell(t, pocket, out=.013, k=.006), '7b6144', (pc - .13, pc + .13), h=.0075, small=True)

    # hands and bat
    for n, W, m, sd in (('left', WL, mL, -1), ('right', WR, mR, 1)):
        hand(fig, n + ' hand', W, m, 'fist', sd, bar=.026, weight=5.)
    L = np.linalg.norm(T - K)
    b = Clay()
    b.limb([K + d * .0, K + d * .3, K + d * .62, K + d * .92, K + d * (L - .03)], [.024, .026, .040, .056, .058], per=4)
    b.ball(K - d * .004, (.044, .024, .044), frame(d, (0, 0, 1)), k=.012)
    fig.add('bat', b, 'a8814f', h=.010, weight=.8, green=.4, touch=[(K + d * .3, .1, .3)])

    # head: turned to where the ball goes, chin up
    hr = turn(UP, -27) @ turn((1, 0, 0), 8) @ turn((0, 0, 1), -3)
    hc = P(.045, 1.705, -.012)
    sk = skull()
    sk.limb([(0, -.2, .03), (.0, -.40, .05)], [.112, .112], k=.04)
    head = Posed(sk, hc, hr)
    fig.add('head', head, CAST, h=.009, weight=lambda V: head_weight((V - hc) @ hr), green=.35)
    # cap: six panels, a button, a short round brim
    cap = Clay(.02)
    cap.ball((0, .098, .012), (.316, .243, .290))
    for a in (0, 60, 120, 180, 240, 300):
        cap.fold([scalp(cap, yy, a + 0, 0) for yy in (.11, .20, .27, .315, .334)], .010, -.0075, ends=False)
    cap.plane((0, .072, 0), turn((1, 0, 0), 9) @ vec(0, -1, 0), k=.012)
    cap.ball((0, .345, .012), (.030, .018, .030), k=.008)
    C = Posed(cap, hc, hr)
    fig.add('cap', C, '6b533a', (C.lo, C.hi), h=.0095, weight=2.)
    brim = Clay(.01)
    bm = turn((1, 0, 0), -9)
    brim.ball((0, .072, -.255), (.222, .036, .190), bm)
    brim.cut(Ball((0, -.060, -.27), (.25, .118, .24), bm), k=.008)
    brim.plane((0, 0, -.21), (0, 0, 1), k=.01)
    C = Posed(brim, hc, hr)
    fig.add('brim', C, '4a3b2c', (C.lo, C.hi), h=.0075, weight=2.5)
    side = [(-.085, .16), (.45, .16), (.45, -.20), (.13, -.215), (.078, -.15), (.077, -.03), (.03, .004), (-.028, -.004), (-.038, -.085), (-.075, -.080)]
    part = lambda q: outline(q, side, right=(0, 0, 1))
    comb = Clay()
    comb.ops, comb.lo, comb.hi = list(sk.ops[:3]), sk.lo, sk.hi
    for s in (-1, 1):
        for i, a in enumerate((108, 124, 140, 156, 172)):
            comb.fold([scalp(sk, yy, s * (a + e), .012) for yy, e in ((.07, 0), (-.03, 3), (-.11, 5), (-.20, 6))], .015, .014)

    class Short:
        lo, hi = sk.lo - .05, sk.hi + .05

        def __call__(self, q):
            dd, e = comb(q), part(q)
            return smax(smax(dd - .003 - .011 * step(.0, -.06, e), -(dd + .03), .01), e + .003, .012)
    ph = Posed(Short(), hc, hr)
    fig.add('hair', ph, HAIR, (ph.lo, ph.hi), h=.0085, weight=2.)
    with y.within(hc, hr):
        face(y, sk, brow=HAIR, bushy=1., low=low, smile=.07)

    # the monument: a round wall of old ball-park bricks, flowers, a dark drum, home plate
    ground = lambda x, z: min(.117 * x + .125 * z, .244)
    brick_ring(y, 1.26, 1.01, .44, -.46, ground, low)
    y.drum(.30, .37, 1.03, '4a3a2e', n=20 if low else 26, edge=.004, hole=.70)
    y.drum(.34, .52, .77, '463a36', top='5c4d47', n=20 if low else 34, edge=.028, hole=.58, shine=.35)
    y.drum(.50, TOP, .645, '463a36', top='5c4d47', n=20 if low else 34, edge=.028, shine=.35)
    pz, w = -.235 - .02, .205                       # home plate, its point towards the catcher (his right hand side from the front)
    plate = [(-.215, pz), (-.02, pz - w), (.205, pz - w), (.205, pz + w), (-.02, pz + w)]
    y.prism(plate, TOP - .01, TOP + .022, '3a322e', top='e8dcc2', edge=.014)
    if not low:
        flower_bed(y, .372, .80, .99)
        arch_plate(y, (0, .560, -.925), 38)
    m = fig.cast(600 if low else 5600, low, finish=lambda *a: patina(*a, green=.5, gold=.5, dark=.58), log=print)
    a = np.arange(12) * np.pi / 6 + np.pi / 12
    ring = np.stack([np.cos(a), np.sin(a)], 1) * 1.27
    return join(m, y.mesh()), [hull_prism(ring, -.45, .44), hull_box((0, .9, .12), (.86, 1.0, .5)), hull_box((.12, 1.95, .1), (1.0, 1.2, .62))], {}


BRICKS = ('9d5c46', 'a8674e', '8f5241', 'b07459', '96573f', 'a35f4b', 'c4a088')


def brick_ring(y, R, r, top, foot, ground, low, n=44, m=34, seed=11):
    """A round garden wall of old bricks: a rowlock course on top, stretchers below, some still whitewashed."""
    g = np.random.Generator(np.random.PCG64(seed))
    cap = .115
    ring = lambda a, rad, yy: vec(np.cos(a) * rad, yy, np.sin(a) * rad)
    if low:
        y.drum(foot, top - cap, R - .02, '9a5e49', n=20, edge=.004, hole=r)
        y.drum(top - cap, top, R, 'a5684f', n=20, edge=.02, hole=r)
        y.drum(.30, top, r, '8f5241', n=20, edge=.004, hole=r - .01)
        return
    # mortar behind and between
    wall(y, foot, top - cap, R - .034, 'b3a08a', n=m)
    y.drum(top - cap - .02, top - .014, R - .012, 'b3a08a', n=n, edge=.004, hole=r + .012)
    wall(y, .30, top - .02, r + .012, 'a08d78', n=26, inward=True)
    a = np.arange(n + 1) * 2 * np.pi / n
    for i in range(n):
        e = .055 * 2 * np.pi / n
        a0, a1 = a[i] + e, a[i + 1] - e
        c = BRICKS[int(g.integers(0, 6)) if g.uniform() > .14 else 6]
        lift = g.uniform(-.004, .004)
        t, b = top + lift, .020
        o = ring((a0 + a1) / 2, 1, 0)
        P = [ring(a0, R + .004, top - cap), ring(a1, R + .004, top - cap), ring(a1, R + .004, t - b), ring(a0, R + .004, t - b)]
        pillow(y, P, o, c, .3)
        P2 = [P[3], P[2], ring(a1, R - b, t), ring(a0, R - b, t)]
        s = np.array([unit(o + .1 * UP)] * 2 + [unit(UP + .15 * o)] * 2)
        y.put(P2, s, [(0, 1, 2), (0, 2, 3)], c)
        P3 = [P2[3], P2[2], ring(a1, r + b, t), ring(a0, r + b, t)]
        pillow(y, P3, UP, c, .22)
        P4 = [P3[3], P3[2], ring(a1, r, t - b), ring(a0, r, t - b)]
        s = np.array([unit(UP - .1 * o)] * 2 + [unit(-o + .4 * UP)] * 2)
        y.put(P4, s, [(0, 1, 2), (0, 2, 3)], c)
        y.put([P4[3], P4[2], ring(a1, r, t - .09), ring(a0, r, t - .09)], [-o] * 4, [(0, 1, 2), (0, 2, 3)], c)
        # the joints' cheeks, so a brick is solid from the side
    h = .0885
    a = np.arange(m + 1) * 2 * np.pi / m
    rows = int((top - cap - foot) / h)
    for j in range(rows):
        y1 = top - cap - .012 - j * h
        y0 = y1 - h + .013
        for i in range(m):
            sh = .5 * (j % 2) * 2 * np.pi / m
            e = .03 * 2 * np.pi / m
            a0, a1 = a[i] + sh + e, a[i + 1] + sh - e
            am = (a0 + a1) / 2
            if y1 < ground(np.cos(am) * R, np.sin(am) * R) - .05:
                continue
            c = BRICKS[int(g.integers(0, 6)) if g.uniform() > .13 else 6]
            rad = R - .016 + g.uniform(-.004, .004)
            pillow(y, [ring(a0, rad, y0), ring(a1, rad, y0), ring(a1, rad, y1), ring(a0, rad, y1)], ring(am, 1, 0), c, .42)


def flower_bed(y, soil, r0, r1, seed=5):
    """Pink, purple and yellow flowers on green cushions, as they were planted round him."""
    g = np.random.Generator(np.random.PCG64(seed))
    k = 21
    for i in range(k):
        a = 2 * np.pi * (i + g.uniform(-.16, .16)) / k
        if abs(np.degrees(np.arctan2(np.cos(a), -np.sin(a)))) < 26:        # the plate stands here
            continue
        rad = (r0 + r1) / 2 + g.uniform(-.018, .018)
        at = vec(np.cos(a) * rad, soil - .015, np.sin(a) * rad)
        h, w = g.uniform(.085, .125), g.uniform(.100, .122)
        cushion(y, at, w, h, ('3a5234', '455f37', '334c37')[i % 3], ('7a8f4c', '879a54', '6b844d')[i % 3], seed=100 + i, n=8)
        c = ('d9709c', '9a5b98', 'e8b84a', 'e892ab', 'f0e3c4')[int(g.integers(0, 5))]
        for j in range(3 if i % 2 else 2):
            b = 2 * np.pi * (j + g.uniform(-.2, .2)) / 3 + i
            o = vec(np.cos(b), 0, np.sin(b))
            n = unit(o * .55 + UP + g.uniform(-.15, .15, 3))
            blossom(y, at + o * w * .50 + UP * (h * .98 + .012), n, g.uniform(.044, .054), c, 'f2c14e' if c != 'e8b84a' else '9b5a2c', spin=g.uniform(0, 6))


def arch_plate(y, at, lean):
    """The slanted plate with a round top in the front of the flower bed."""
    m = turn((1, 0, 0), lean)
    flip = np.array([[1., 0, 0], [0, 0, 1.], [0, -1., 0]])        # outline drawn in (x, height), its face towards the reader

    def shape(w, h, rise):
        t = np.linspace(0, 1, 9)
        return [(-w, -h), (w, -h)] + [(w - 2 * w * u, h + rise * np.sin(np.pi * u) ** .8) for u in t]
    with y.within(at, m @ flip):
        y.prism(shape(.485, .142, .085), -.03, .012, GRANITE, top='5a4a44', edge=.012)
        y.prism(shape(.458, .117, .080), .010, .026, BRASS, top=BRASS, edge=.006, shine=.7)
        y.prism(shape(.438, .099, .074), .024, .032, COAL, top=COAL, edge=.004, shine=.3)
    with y.within(at, m):
        lettering(y, 'SHOELESS JOE', (0, .058, -.0335), .77, .088)
        lettering(y, 'JACKSON', (0, -.046, -.0335), .49, .076)


# ------------------------------------------------------------------ Charles Townes
def townes(low=False):
    """He sits at one end of a park bench and writes on the back of an envelope; the other end is free. His head is
    turned to whoever sits down there."""
    fig, y = Figure(), Yard()
    SLAB, SEAT = .28, .745
    O = vec(-.47, SEAT, -.025)
    P = lambda *a: vec(*a) + O
    fr = lambda poly: [(a + O[0], b + O[1]) for a, b in poly]
    drop = SLAB - SEAT                              # the ground under his soles, seen from the seat
    fig.solid.append(lambda q: np.maximum(np.abs(q[:, 1] - SEAT + .03) - .03, np.maximum(np.abs(q[:, 0]) - .95, np.abs(q[:, 2] + .05) - .25)))

    # trousers with turn-ups
    t = Clay(.05)
    t.ball(P(0, .085, .015), (.225, .115, .19))
    knee = {1: P(.150, .105, -.405), -1: P(-.225, .105, -.375)}
    foot = {1: P(.165, drop + .02, -.405), -1: P(-.265, drop + .02, -.335)}
    for s in (1, -1):
        k, f = knee[s], foot[s]
        t.limb([P(s * .115, .095, -.02), P(s * .115, .095, -.02) * .45 + k * .55 + UP * .012, k + vec(0, -.008, .012), k * .62 + f * .38 + vec(0, 0, -.012), f], [.128, .126, .112, .098, .098], k=.05, per=5)
        t.fold([k + vec(-.10, .035, .09), k + vec(-.02, .088, .035), k + vec(.09, .055, .06)], .017, .012)
        t.fold([k + vec(-.10, -.02, .055), k + vec(-.085, -.06, -.02), k + vec(.0, -.075, -.085)], .017, -.011)
        t.fold([k + vec(s * .02, .112, .20), k + vec(s * .01, .118, .09), k + vec(0, .085, -.055), k + vec(0, -.02, -.115), k * .5 + f * .5 + vec(0, 0, -.115), f + vec(0, .09, -.105)], .013, .009)
        t.fold([k + vec(-.09, -.07, .03), k + vec(-.03, -.11, -.085), k + vec(.08, -.15, -.04)], .018, .011)
        t.fold([f + vec(-.095, .21, -.02), f + vec(0, .17, -.105), f + vec(.095, .20, -.02)], .018, -.010)
    t.plane(P(0, drop + .085, 0), (0, -1, 0), k=.008)
    fig.add('trousers', t, '6a5a45', h=.0105, weight=1.1)
    for s in (1, -1):
        f, k = foot[s], knee[s]
        band = lambda q, f=f: np.maximum(np.abs(q[:, 1] - O[1] - drop - .108) - .026, np.linalg.norm((q - f) * vec(1, 0, 1), axis=1) - .15)
        fig.add('turn-up %d' % s, shell(t, band, out=.011, k=.005), '776549', (f - vec(.16, -.03, .16), f + vec(.16, .17, .16)), h=.0085)
        sock = Clay()
        sock.limb([f + vec(0, .15, .01), f + vec(0, .04, .015)], .050)
        fig.add('sock %d' % s, sock, '4b4334', h=.010, small=True)

    # coat: open, with notched lapels and patch of tweed in its colour
    J = Clay(.04)
    J.loft([[-.012, .235, .165, .045], [.030, .298, .208, .042], [.14, .280, .200, .034], [.28, .258, .184, .022], [.43, .280, .187, .008], [.54, .284, .168, .008],
            [.625, .245, .142, .014], [.685, .160, .114, .018], [.73, .10, .09, .02]], O, turn((1, 0, 0), -2.5), power=2.35, lip=.02)
    arms = {1: [P(.232, .562, .012), P(.318, .43, .055), P(.352, .305, .045), P(.300, .262, -.09), P(.205, .235, -.225)],
            -1: [P(-.232, .562, .012), P(-.318, .43, .055), P(-.362, .300, .045), P(-.330, .255, -.10), P(-.250, .228, -.245)]}
    for s in (1, -1):
        A = Clay(.02)
        q = arms[s]
        A.limb(q, [.098, .100, .093, .083, .077], per=4)
        A.fold([P(s * .24, .315, -.03), P(s * .33, .262, -.03), P(s * .425, .30, .03)], .017, .012)
        A.fold([P(s * .24, .355, -.03), P(s * .33, .315, -.05), P(s * .43, .345, .02)], .016, -.013)
        A.fold([P(s * .24, .405, -.04), P(s * .32, .385, -.055), P(s * .41, .40, .02)], .017, .011)
        A.fold([P(s * .27, .26, -.12), P(s * .32, .33, -.12), P(s * .37, .26, -.10)], .015, -.010)
        A.plane(q[-1], q[-1] - q[-2], k=.008)
        J.add(A, k=.022)
    for a, b, h in (((.10, .30, -.2), (.20, .235, -.17), .013), ((.11, .22, -.2), (.22, .15, -.17), -.012), ((.10, .36, -.2), (.20, .37, -.16), -.010),
                    ((-.10, .30, -.2), (-.20, .235, -.17), .013), ((-.11, .21, -.2), (-.22, .15, -.17), -.012), ((-.10, .37, -.2), (-.20, .38, -.16), -.010)):
        p0, p1 = P(*a), P(*b)
        J.fold([front(J, p0[0], p0[1]), front(J, (p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2 - .008), front(J, p1[0], p1[1])], .018, h)
    J.fold([P(0, .62, .16), P(0, .40, .19), P(0, .10, .22)], .012, -.007)
    V = fr([(.060, .055), (.066, .24), (.098, .45), (.108, .75), (-.108, .75), (-.098, .45), (-.072, .24), (-.075, .055)])
    coat = opening(J, drawn(V, .03), .05)
    fig.add('coat', coat, '6d5d44', (J.lo, J.hi), h=.0095, weight=1.3)
    box = lambda x0, x1, y0, y1: (P(x0, y0, -.32), P(x1, y1, .06))
    shirt = shell(J, drawn(fr([(.075, .04), (.08, .24), (.115, .45), (.125, .71), (-.125, .71), (-.115, .45), (-.085, .24), (-.09, .04)]), .03), out=-.017, inn=.05)
    fig.add('shirt', shirt, 'a58a5e', box(-.14, .14, .02, .73), h=.0095, green=.7)
    lap = [(.066, .27), (.098, .455), (.106, .585), (.112, .668), (.158, .628), (.150, .575), (.190, .560), (.172, .47), (.120, .355)]
    for s in (1, -1):
        fig.add('lapel %d' % s, shell(J, drawn(fr([(s * a, b) for a, b in lap])), out=.013, k=.007), '7d6b4e', box(min(0, s * .22), max(0, s * .22), .24, .70), h=.0075, weight=2.)
    pk = drawn(fr([(-.118, .452), (-.200, .470), (-.196, .500), (-.114, .482)]))
    fig.add('breast pocket', shell(J, pk, out=.009, k=.004), '7d6b4e', box(-.23, -.09, .43, .52), h=.0065, small=True)
    c = Clay(.01)
    c.loft([[.635, .172, .146, .024], [.685, .156, .138, .030], [.722, .136, .126, .034]], O, lip=.012)
    c.plane(P(0, .68, -.045), (0, 0, -1), k=.01)
    fig.add('coat collar', c, '7d6b4e', h=.009)
    n = Clay()
    n.loft([[.53, .225, .205, .012], [.63, .155, .160, .014], [.745, .118, .120, .018]], O)
    for s in (-1, 1):
        fig.add('collar %d' % s, shell(n, drawn(fr([(s * .012, .672), (s * .040, .625), (s * .118, .552), (s * .150, .635), (s * .122, .735)]), .02), out=.012, inn=.02, k=.006), 'b89a6a',
                (P(min(0, s * .16), .53, -.25), P(max(0, s * .16), .745, .04)), h=.0075, weight=1.8, small=True, green=.5)
    if not low:
        for b in (.545, .435, .325, .215):
            f = front(shirt, *(P(.0, b, 0)[:2]), z0=-.4, z1=.1)
            y.egg(f, (.0125, .0125, .008), BRASS, turn((1, 0, 0), 90), n=7, rings=2, half=(0, 0, -1))
        y.tube([front(shirt, *(P(.018, b, 0)[:2]), z0=-.4, z1=.1) for b in (.60, .45, .30, .15)], .0035, '6f5a3c', n=4, per=1, caps=False)

    # the envelope, the pen and the hands that hold them
    pm = turn(UP, 16) @ turn((1, 0, 0), 7) @ turn((0, 0, 1), 5)
    pc = P(-.070, .268, -.350)
    e = Clay()
    e.slab((0, 0, 0), (.105, .0065, .070), edge=.004)
    p = Posed(e, pc, pm)
    fig.add('envelope', p, 'cbaa70', (p.lo, p.hi), h=.0065, weight=.7, green=.3)
    if not low:
        with y.within(pc, pm):
            for q in ([(-.100, .0082, -.066), (0, .0088, .006), (.100, .0082, -.066)], ):
                y.tube(q, .0028, '6b4f30', n=4, per=1, caps=False)
            for i, (x0, x1) in enumerate(((-.070, .058), (-.066, .030))):
                y.tube([(x0, .0078, .026 + i * .019), (x1, .0078, .026 + i * .019)], .0018, '6b4f30', n=4, per=1, caps=False)
    W = P(.182, .236, -.248)
    fw = unit(pc + vec(.075, .035, .0) - W)
    m = frame(np.cross(fw, np.cross(UP, fw)) * 1. + 0., -fw)
    m = np.stack([np.cross(unit(np.cross(-fw, np.cross(UP, -fw))), -fw), unit(np.cross(-fw, np.cross(UP, -fw))), -fw], 1) @ turn((0, 0, 1), 38)
    h = hand(fig, 'right hand', W, m, 'pen', 1, touch=[(W + fw * .10, .07, .45)])
    pinch = h.out((-.034, .006, -.158))
    tip = pc + pm @ vec(.030, .012, .034)
    ax = unit(pinch - tip)
    if not low:
        y.tube([tip, tip + ax * .022, tip + ax * .05, tip + ax * .235, tip + ax * .25], [.003, .0085, .0115, .0115, .007], BRASS, n=6, per=1, shine=.95)
    cuff(fig, 'right cuff', W - fw * .060, W + fw * .002, .060, .062, 'b89a6a', green=.4)
    W2 = P(-.232, .226, -.262)
    f2 = unit(pc + pm @ vec(-.070, -.020, .010) - W2)
    y2 = unit(np.cross(-f2, np.cross(UP, -f2)))
    m2 = np.stack([np.cross(y2, -f2), y2, -f2], 1) @ turn((0, 0, 1), 52)
    hand(fig, 'left hand', W2, m2, 'flat', -1)
    cuff(fig, 'left cuff', W2 - f2 * .055, W2 + f2 * .002, .060, .062, 'b89a6a', green=.4)

    # head: a neighbourly look to the free end of the bench
    hr = turn(UP, -24) @ turn((1, 0, 0), -3) @ turn((0, 0, 1), 2)
    hc = P(.004, .990, -.030)
    sk = skull()
    sk.limb([(0, -.2, .03), (0, -.40, .045)], [.110, .112], k=.04)
    head = Posed(sk, hc, hr)
    fig.add('head', head, CAST, h=.009, weight=lambda V: head_weight((V - hc) @ hr), green=.35)
    comb = Clay(.03)
    comb.ops, comb.lo, comb.hi = list(sk.ops[:3]), sk.lo - .05, sk.hi + .05
    comb.limb([dome(sk, -44, 34, .002), dome(sk, -14, 46, .016), dome(sk, 22, 46, .022), dome(sk, 52, 36, .006)], [.030, .046, .046, .026], k=.05)
    for a0, h0 in ((-52, .021), (-30, -.017), (-12, .021), (8, -.017), (27, .022), (46, -.017), (64, .020)):
        comb.fold([dome(sk, a0, 34, .02), dome(sk, a0 * .95 - 6, 58, .02), dome(sk, a0 * .8 - 12, 78, .02), dome(sk, 180 - a0 * .6, 66, .015), dome(sk, 180 - a0 * .75, 36, .012)], .017, h0)
    for s in (-1, 1):
        for i, a in enumerate((100, 118, 136, 154, 172)):
            comb.fold([scalp(sk, .10, s * (a - 8), .012), scalp(sk, .0, s * a, .012), scalp(sk, -.10, s * (a + 5), .012), scalp(sk, -.20, s * (a + 7), .012)], .015, .014)
    line = [(-.35, .200), (-.235, .176), (-.185, .150), (-.128, .092), (-.100, .030), (-.088, -.066), (-.046, -.078), (-.034, -.004), (.03, .008), (.078, -.03), (.080, -.15), (.12, -.212), (.45, -.212), (.45, .55), (-.35, .55)]
    part = lambda q: outline(q, line, right=(0, 0, 1))

    class Combed:
        lo, hi = sk.lo - .06, sk.hi + .07

        def __call__(self, q):
            d, e = comb(q), part(q)
            return smax(smax(d - .003 - .017 * step(.0, -.06, e), -(d + .03), .01), e + .003, .012)
    ph = Posed(Combed(), hc, hr)
    fig.add('hair', ph, '64503a', (ph.lo, ph.hi), h=.0085, weight=2.2)
    with y.within(hc, hr):
        face(y, sk, brow='5b4632', bushy=.95, low=low, smile=.062, lift=.016)
        if not low:                                 # round glasses
            for s in (-1, 1):
                c0 = front(sk, s * .117, -.062)
                q = []
                for i in range(13):
                    a = 2 * np.pi * i / 12
                    q.append(vec(s * .117 + np.cos(a) * .070, -.060 + np.sin(a) * .070, c0[2] - .026 + .012 * abs(np.cos(a)) + (.018 if np.cos(a) * s > .5 else 0)))
                y.tube(q, .0072, BRASS, n=5, per=1, caps=False, shine=.95)
                ear = scalp(sk, -.045, s * 84, .004)
                y.tube([vec(s * .187, -.052, c0[2] + .006), vec(s * .246, -.050, -.125), ear], [.006, .006, .005], BRASS, n=4, per=1, caps=False, shine=.95)
            z = front(sk, 0, -.050)[2]
            y.tube([(-.048, -.052, z - .020), (0, -.040, z - .028), (.048, -.052, z - .020)], .0062, BRASS, n=5, per=2, caps=False, shine=.95)

    for s in (1, -1):
        f = foot[s]
        shoe(fig, y, 'shoe %d' % s, vec(f[0], SLAB, f[2] - .012), -6 if s == 1 else 22, '54412f', low=low)

    bench(y, SLAB, SEAT, low)
    # a raised terrace of flagstones with a kerb
    flags(y, SLAB, low)
    if not low:                                     # his name on the back rest, as on the bench next to his
        back = turn((1, 0, 0), 11)
        plaque(y, vec(.44, SEAT + .185 + 1.5 * .122, .247 + 1.5 * .024) + back @ vec(0, 0, -.034), .86, .165, [('CHARLES TOWNES', .90, .088, 0.)], back)
    m = fig.cast(600 if low else 6000, low, finish=tweed, log=print)
    hulls = [hull_box((0, .08, 0), (2.4, .40, 1.5)), hull_box((0, SEAT - .06, -.05), (1.9, .12, .52)), hull_box((0, SEAT + .33, .285), (1.9, .60, .10)),
             hull_box((-.47, SEAT + .62, -.06), (.66, 1.30, .46)), hull_box((-.47, SEAT - .16, -.36), (.62, .62, .42))]
    return join(m, y.mesh()), hulls, {'seat': [.50, SEAT, -.06]}


def tweed(p, V, N, light, curve):
    """Bronze with green in the folds; the woollen coat has a mottled weave."""
    c = patina(p, V, N, light, curve, green=.55, gold=.42, dark=.58)
    if p.name == 'coat' or p.name.startswith('lapel'):
        c = c * (1 + .16 * noise(V, .045, 3))[:, None]
    return c


def bench(y, slab, seat, low):
    """A park bench of bronze slats on arched iron ends, rubbed to gold where people sit down."""
    dark, mid, gold = '4f4a3a', '6d5a3c', 'c99a55'
    lean = turn((1, 0, 0), -11)
    if low:
        y.block((0, seat - .02, -.055), (1.88, .04, .50), 'a5804c', edge=.01, cast=1., shine=.6)
        for i in range(4):
            q = vec(0, seat + .185 + i * .122, .247 + i * .024)
            y.block(q, (1.88, .088, .034), dark, turn((1, 0, 0), 11), edge=.008, cast=1., shine=.6)
        for s in (-1, 1):
            y.block((s * .86, (slab + seat) / 2 - .02, -.03), (.06, seat - slab - .04, .50), '3f3c33', edge=.01, cast=1., shine=.6, skip='yY')
        return
    n = 5
    for i in range(n):
        z = -.262 + i * .104
        yy = seat - .019 - .012 * np.sin(np.pi * i / (n - 1)) + (.004 if i == 0 else 0)
        cols = [mid, 'b98c4e', gold, 'd3a65e', 'b98c4e', mid, mid]
        plank(y, (.95, yy, z), (-.95, yy, z), .092, .038, UP, cols, (0, .10, .20, .33, .46, .56, 1), cast=1., shine=.75)
    for i in range(4):
        q = vec(0, seat + .185 + i * .122, .247 + i * .024)
        upv = turn((1, 0, 0), 11) @ vec(0, 0, -1)
        plank(y, q + vec(.95, 0, 0), q - vec(.95, 0, 0), .088, .034, upv, ['5a513d', '6b5b40', '6b5b40', dark, dark], (0, .12, .42, .55, 1), cast=1., shine=.6)
    iron = '3f3c33'
    for s in (-1, 1):
        x = s * .80
        y.tube([(x, seat - .03, -.285), (x, seat - .13, -.262), (x, (seat + slab) / 2 - .06, -.225), (x, slab + .05, -.245)], [.030, .027, .024, .030], iron, n=6, per=2, flat=1.25, up=(1, 0, 0))
        y.tube([(x, seat + .60, .350), (x, seat + .30, .292), (x, seat + .02, .235), (x, (seat + slab) / 2 - .02, .215), (x, slab + .05, .265)], [.022, .026, .030, .026, .030], iron, n=6, per=2, flat=1.25, up=(1, 0, 0))
        y.tube([(x, slab + .13, -.225), (x, seat - .17, -.150), (x, seat - .075, -.01), (x, seat - .17, .130), (x, slab + .13, .212)], [.014, .017, .018, .017, .014], iron, n=5, per=2, up=(1, 0, 0), caps=False)
        y.tube([(x, seat - .045, -.29), (x, seat - .05, -.05), (x, seat - .045, .24)], .020, iron, n=4, per=1, up=(1, 0, 0), caps=False)
        q = [vec(x, seat - .072 + np.sin(a) * .030 * (1 - i * .07), -.318 + np.cos(a) * .030 * (1 - i * .07)) for i, a in enumerate(np.linspace(.6, -4.9, 8))]
        y.tube(q, .0125, iron, n=5, per=1, up=(1, 0, 0))
        y.block((x, slab + .028, .008), (.085, .056, .64), iron, edge=.014, cast=1., shine=.6, skip='y')


def flags(y, top, low):
    """Flagstones in warm tans, laid by eye, inside a kerb of paler stone."""
    foot = -.12
    if low:
        y.block((0, (top + foot) / 2, 0), (2.4, top - foot, 1.5), 'a5978a', top='cdb892', edge=.02, skip='y')
        return
    g = .007
    i = 0
    kerb = ('aa9b8a', 'b1a292', 'a49585')
    lid = ('c6b8a4', 'cdbfab', 'c0b19c')
    for z0, z1, xs in ((-.75, -.545, (-1.2, -.52, .08, .70, 1.2)), (.60, .75, (-1.2, -.40, .46, 1.2))):
        for x0, x1 in zip(xs[:-1], xs[1:]):
            y.block(((x0 + x1) / 2, (top + foot) / 2, (z0 + z1) / 2), (x1 - x0 - g, top - foot, z1 - z0 - g), kerb[i % 3], top=lid[i % 3], edge=.018, skip='y')
            i += 1
    for x0, x1 in ((-1.2, -1.03), (1.03, 1.2)):
        for z0, z1 in ((-.545, .06), (.06, .60)):
            y.block(((x0 + x1) / 2, (top + foot) / 2, (z0 + z1) / 2), (x1 - x0 - g, top - foot, z1 - z0 - g), kerb[i % 3], top=lid[i % 3], edge=.018, skip='y')
            i += 1
    y.face([(-1.04, top - .016, -.55), (1.04, top - .016, -.55), (1.04, top - .016, .61), (-1.04, top - .016, .61)], UP, '8d7c68')
    stones = [(-1.03, -.545, -.56, -.06), (-.56, -.545, -.10, -.24), (-.10, -.545, .36, -.02), (.36, -.545, .72, -.20), (.72, -.545, 1.03, .10),
              (-.56, -.24, -.10, .16), (.36, -.20, .72, .22), (-1.03, -.06, -.56, .30), (-.10, -.02, .36, .30), (.72, .10, 1.03, .60),
              (-1.03, .30, -.30, .60), (-.56, .16, -.10, .30), (-.30, .30, .20, .60), (.20, .30, .36, .60), (.36, .22, .72, .60)]
    tint = ('d6c29d', 'cbb48c', 'dfcba8', 'c2b094', 'd1bb96', 'c7ae86', 'd9c7a6')
    for j, (x0, z0, x1, z1) in enumerate(stones):
        e = .009
        h = top - .003 + (.004 if j % 3 == 0 else 0)
        pillow(y, [(x0 + e, h, z0 + e), (x1 - e, h, z0 + e), (x1 - e, h, z1 - e), (x0 + e, h, z1 - e)], UP, tint[(j * 3) % 7], .12)


# ------------------------------------------------------------------ Sterling High School
SKIN = '87593d'                                     # the dark chestnut bronze of this pair


def sterling(low=False):
    """Two students come down the school steps between two low brick walls that swoop towards the street: he in his
    letter sweater, she with her books and her handbag, one foot already on the next step."""
    fig, y = Figure(), Yard()
    LAND, RISE = .66, .15
    # ---- the boy, on the landing
    O = vec(.47, LAND, .10)
    P = lambda *a: vec(*a) + O
    fr = lambda poly: [(a + O[0], b + O[1]) for a, b in poly]
    t = Clay(.05)
    t.ball(P(0, .84, .015), (.205, .14, .155))
    la, ra = P(-.105, .02, -.155), P(.115, .02, .075)
    t.limb([P(-.098, .82, .0), P(-.112, .46, -.115), la], [.128, .104, .098], k=.05, per=5)
    t.limb([P(.098, .82, .0), P(.118, .46, -.025), ra], [.128, .104, .098], k=.05, per=5)
    for s, k, a in ((-1, P(-.112, .46, -.115), la), (1, P(.118, .46, -.025), ra)):
        t.fold([P(s * .095, .74, -.125), k + vec(0, 0, -.104), (k + a) / 2 + vec(0, 0, -.10), a + vec(0, .10, -.10)], .014, .011)
        t.fold([k + vec(-.10, .05, -.02), k + vec(0, .015, -.105), k + vec(.10, .06, -.02)], .018, .012)
        t.fold([k + vec(-.10, .0, -.02), k + vec(0, -.035, -.10), k + vec(.10, .01, -.02)], .017, -.012)
        t.fold([a + vec(-.10, .20, -.02), a + vec(0, .15, -.10), a + vec(.10, .21, -.02)], .018, .011)
        t.fold([a + vec(-.10, .14, -.02), a + vec(0, .10, -.10), a + vec(.10, .15, -.02)], .016, -.012)
    t.fold([P(-.17, .73, -.06), P(-.06, .67, -.13), P(.0, .70, -.12)], .018, -.012)
    t.fold([P(.17, .73, -.06), P(.06, .66, -.11), P(.0, .69, -.12)], .018, -.012)
    t.plane(P(0, .125, 0), (0, -1, 0), k=.010)
    fig.add('trousers', t, '6b4632', h=.011)
    shoe(fig, y, 'boot l', P(-.105, 0, -.165), 6, '54372a', low=low, boot=.09)
    shoe(fig, y, 'boot r', P(.115, 0, .065), -9, '54372a', low=low, boot=.09)
    # sweater
    J = Clay(.04)
    J.loft([[.805, .216, .172, .0], [.838, .262, .208, -.004], [.94, .264, .198, -.004], [1.08, .272, .190, -.004], [1.20, .282, .180, .002], [1.30, .252, .154, .010], [1.365, .165, .118, .016], [1.41, .10, .09, .02]], O, power=2.3, lip=.02)
    R = [P(.230, 1.262, .012), P(.325, 1.13, .05), P(.380, .99, .045), P(.380, .90, -.03), P(.360, .825, -.085)]
    L = [P(-.230, 1.262, .012), P(-.315, 1.13, .04), P(-.355, 1.0, .0), P(-.350, .950, -.11), P(-.325, .915, -.215)]
    for q, s in ((R, 1), (L, -1)):
        A = Clay(.02)
        A.limb(q, [.100, .106, .098, .088, .078], per=4)
        for i, (h, w) in enumerate(((.015, .015), (-.015, .015), (.016, .015), (-.014, .015), (.013, .016), (-.011, .016))):
            c = q[2] + (q[1] - q[2]) * (.36 * i - .72)
            A.fold([c + vec(-s * .10, .025, -.045), c + vec(-s * .02, -.012, -.105), c + vec(s * .10, .035, -.03)], w, h)
        A.plane(q[-1], q[-1] - q[-2], k=.008)
        J.add(A, k=.025)
    for pts, h in ((((.10, 1.10), (.16, .99), (.205, .875)), .015), (((.05, 1.03), (.10, .94), (.14, .865)), -.014), (((-.02, 1.0), (.03, .92), (.07, .86)), .013), (((-.06, .97), (-.03, .91), (.0, .86)), -.012),
                   (((-.20, .98), (-.15, .92), (-.09, .86)), .014), (((-.23, 1.04), (-.18, .98), (-.15, .93)), -.013), (((.22, 1.12), (.15, 1.13), (.09, 1.17)), -.012), (((-.22, 1.13), (-.17, 1.19), (-.12, 1.22)), -.011)):
        J.fold([front(J, *(P(a, b, 0)[:2])) for a, b in pts], .02, h)
    V = fr([(0, 1.165), (.098, 1.42), (-.098, 1.42)])
    fig.add('sweater', opening(J, drawn(V, .03), .05), '8a5a3c', (J.lo, J.hi), h=.0105, weight=1.3)
    fig.add('shirt', shell(J, drawn(fr([(0, 1.13), (.115, 1.41), (-.115, 1.41)]), .03), out=-.017, inn=.05), 'b0835a', (P(-.13, 1.12, -.28), P(.13, 1.42, .05)), h=.009, green=.5, small=True)
    rim = lambda q: np.maximum(np.abs(outline(q, V) - .010) - .016, np.maximum(q[:, 2] - .03 - O[2], q[:, 1] - O[1] - 1.385))
    fig.add('neck rib', shell(J, rim, out=.011, k=.005), '6e4430', (P(-.15, 1.11, -.28), P(.15, 1.42, .06)), h=.007, weight=1.6)
    n = Clay()
    n.loft([[1.23, .205, .195, .016], [1.32, .148, .158, .018], [1.43, .116, .120, .02]], O)
    for s in (-1, 1):
        fig.add('collar b%d' % s, shell(n, drawn(fr([(s * .004, 1.395), (s * .022, 1.345), (s * .082, 1.285), (s * .128, 1.345), (s * .118, 1.425)]), .02 + O[2]), out=.012, inn=.02, k=.006), 'b0835a',
                (P(min(0, s * .14), 1.26, -.24), P(max(0, s * .14), 1.43, .04)), h=.0075, weight=1.8, small=True, green=.5)
    hem = Clay()
    hem.loft([[.742, .216, .172, .0], [.83, .224, .180, -.001]], O, power=2.3, lip=.012)
    fig.add('hem rib', hem, '6e4430', h=.010, weight=1.2)
    for s, q in ((1, R), (-1, L)):
        d = unit(q[-1] - q[-2])
        cuff(fig, 'rib %d' % s, q[-1] - d * .018, q[-1] + d * .036, .070, .064, '6e4430')
    if not low:                                     # the letter he earned
        S7 = [(1.3, 10), (5.7, 10), (7, 8.7), (7, 6.9), (4.9, 6.9), (4.9, 8.2), (2.1, 8.2), (2.1, 5.9), (5.7, 5.9), (7, 4.6), (7, 1.3), (5.7, 0), (1.3, 0), (0, 1.3), (0, 3.1), (2.1, 3.1),
              (2.1, 1.8), (4.9, 1.8), (4.9, 4.1), (1.3, 4.1), (0, 5.4), (0, 8.7)]
        u = .0162
        q = np.array([front(J, *(P(-.135 - (a - 3.5) * u, 1.128 + (b - 5) * u, 0)[:2])) for a, b in S7])
        g = np.array([unit(gradient(J, p[None], .02)[0]) for p in q])
        top = q + g * .015
        k = len(q)
        y.put(top, g, ears(np.array(S7)), 'dcae66', 1., .9)
        for i in range(k):
            j = (i + 1) % k
            e = np.cross(q[j] - q[i], g[i])
            y.put([q[i], q[j], top[j], top[i]], [unit(e)] * 4 if e @ e else [g[i]] * 4, [(0, 1, 2), (0, 2, 3)], '9a6c3c', 1., .7)
    # a folder under his right arm, the hand below it; a book in the left one, out in front
    f = Clay()
    f.slab((0, 0, 0), (.017, .165, .118), edge=.005)
    W = R[-1] + unit(R[-1] - R[-2]) * .040
    dn = unit(vec(-.34, -1, -.18))
    m = np.stack([np.cross(vec(0, 0, -1), -dn), vec(0, 0, -1), -dn], 1)
    m[:, 0] = unit(m[:, 0])
    m[:, 1] = np.cross(m[:, 2], m[:, 0])
    h = hand(fig, 'boy right hand', W, m, 'fist', 1, SKIN, bar=.016)
    grip = h.out((0, 0, -.082))
    fm = turn((1, 0, 0), -9) @ turn((0, 0, 1), 7)
    f1 = Posed(f, grip + fm @ vec(0, .150, .030), fm)
    fig.add('folder r', f1, '6b4a35', (f1.lo, f1.hi), h=.009, weight=.8)
    W = L[-1] + unit(L[-1] - L[-2]) * .040
    fw = unit(vec(.16, -.12, -1))
    up = unit(UP - (UP @ fw) * fw)
    m = np.stack([np.cross(up, -fw), up, -fw], 1)
    h = hand(fig, 'boy left hand', W, m, 'fist', -1, SKIN, bar=.014)
    fm = turn(UP, -14) @ turn((1, 0, 0), 14)
    f2 = Posed(f, h.out((0, 0, -.082)) + fm @ vec(.004, -.010, .088), fm, .92)
    fig.add('book l', f2, '96683f', (f2.lo, f2.hi), h=.009, weight=.8, green=.6)
    # head
    hr = turn(UP, 13) @ turn((1, 0, 0), 2)
    hc = P(0, 1.688, -.012)
    sk = skull()
    sk.ball((0, -.106, -.256), (.050, .032, .034), k=.022)
    sk.limb([(0, -.2, .03), (0, -.38, .045)], [.112, .115], k=.04)
    head = Posed(sk, hc, hr)
    fig.add('boy head', head, SKIN, h=.0095, weight=lambda V, c=hc, r=hr: 2 * head_weight((V - c) @ r), green=.35)
    fig.add('boy hair', *curls(sk, hc, hr), h=.009, weight=1.1)
    with y.within(hc, hr):
        face(y, sk, brow='3c2a20', bushy=1.05, low=low, smile=.070)

    # ---- the girl: left foot on the landing, right foot on the step below
    O = vec(-.46, LAND, -.02)
    G = lambda *a: vec(*a) + O
    fg = lambda poly: [(a + O[0], b + O[1]) for a, b in poly]
    sole = -RISE
    for n, a, b, w in (('r', G(.070, .40, -.110), G(.075, sole + .09, -.245), -4), ('l', G(-.085, .42, .055), G(-.090, .09, .085), 12)):
        c = Clay()
        c.limb([a, a * .6 + b * .4, b], [.070, .066, .043], per=3)
        fig.add('shin ' + n, c, SKIN, h=.010, small=(n == 'l'))
        g = sole if n == 'r' else 0.
        q = G(0, g, 0) * vec(0, 1, 0) + b * vec(1, 0, 1)
        cuff(fig, 'sock ' + n, q + UP * .075, q + UP * .150, .058, .062, 'b98d63', green=.6)
        shoe(fig, y, 'shoe g' + n, q + vec(0, 0, -.012), w, '54372a', low=low, size=.92)
    sk2 = Clay(.03)
    sk2.loft([[.275, .352, .322, -.032], [.47, .296, .268, -.028], [.70, .222, .196, -.012], [.84, .176, .150, -.004], [.925, .152, .128, .0]], O, lip=.012, pleats=(13, .075, .010, .4))
    for a, b, c in ((-.13, -.02, .012), (.13, .20, .012), (.04, .10, -.010)):
        sk2.fold([front(sk2, *(G(a * .55, .84, 0)[:2])), front(sk2, *(G((a * .6 + b * .4), .64, 0)[:2])), front(sk2, *(G(b, .38, 0)[:2]))], .02, c)
    fig.add('skirt', sk2, '7a4f37', h=.0115, weight=1.1)
    # blouse and open cardigan
    B = Clay(.04)
    B.loft([[.89, .150, .126, .0], [.96, .168, .142, -.002], [1.06, .200, .172, -.010], [1.13, .212, .172, -.006], [1.21, .206, .146, .004], [1.275, .142, .112, .014], [1.32, .092, .084, .02]], O, power=2.15, lip=.012)
    fig.add('blouse', B, 'a8764e', h=.0095, weight=1.2, green=.6)
    belt = Clay()
    belt.loft([[.880, .162, .138, .0], [.922, .160, .136, .0]], O, lip=.006)
    fig.add('belt', belt, '4a3125', h=.008)
    K = Clay(.035)
    K.loft([[.775, .226, .188, -.002], [.86, .200, .168, .0], [.96, .196, .166, .0], [1.06, .222, .186, -.008], [1.14, .234, .184, -.004], [1.215, .216, .156, .006], [1.275, .150, .120, .015], [1.315, .10, .09, .02]], O, power=2.2, lip=.015)
    R = [G(.188, 1.178, .012), G(.265, 1.06, .045), G(.300, .945, .015), G(.275, .940, -.115), G(.225, .965, -.212)]
    L = [G(-.188, 1.178, .012), G(-.262, 1.05, .045), G(-.312, .925, .045), G(-.336, .820, .005), G(-.350, .735, -.040)]
    for q, s in ((R, 1), (L, -1)):
        A = Clay(.02)
        A.limb(q, [.083, .087, .079, .070, .062], per=4)
        for i, (h, w) in enumerate(((.011, .015), (-.012, .014), (.010, .014))):
            c = q[2] + (q[1] - q[2]) * (.5 * i - .4)
            A.fold([c + vec(-s * .08, .02, -.035), c + vec(-s * .01, -.01, -.088), c + vec(s * .085, .03, -.02)], w, h)
        A.plane(q[-1], q[-1] - q[-2], k=.007)
        K.add(A, k=.022)
    gap = fg([(.030, .70), (.048, .90), (.082, 1.08), (.098, 1.34), (-.098, 1.34), (-.090, 1.08), (-.078, .90), (-.092, .70)])
    # open all the way down the front
    card = opening(K, drawn(gap, .03 + O[2]), .12, k=.012)
    fig.add('cardigan', card, '895a3d', (K.lo, K.hi), h=.0095, weight=1.3)
    edge = lambda q: np.maximum(np.abs(outline(q, gap) - .012) - .014, np.maximum(q[:, 2] - O[2] - .02, q[:, 1] - O[1] - 1.29))
    fig.add('cardigan edge', shell(K, edge, out=.008, k=.005), '6e4430', (G(-.14, .76, -.28), G(.13, 1.30, .06)), h=.0075, weight=1.2, small=True)
    for s, q in ((1, R), (-1, L)):
        d = unit(q[-1] - q[-2])
        cuff(fig, 'g rib %d' % s, q[-1] - d * .015, q[-1] + d * .030, .056, .052, '6e4430', small=True)
    n = Clay()
    n.loft([[1.13, .190, .175, .006], [1.22, .140, .140, .014], [1.325, .098, .104, .02]], O)
    for s in (-1, 1):
        fig.add('collar g%d' % s, shell(n, drawn(fg([(s * .010, 1.262), (s * .030, 1.205), (s * .112, 1.168), (s * .138, 1.235), (s * .104, 1.330)]), .02 + O[2]), out=.012, inn=.02, k=.006), 'bd8d60',
                (G(min(0, s * .15), 1.15, -.24), G(max(0, s * .15), 1.335, .04)), h=.007, weight=1.8, small=True, green=.5)
    if not low:
        for b in (1.135, 1.055, .975):
            y.egg(front(B, *(G(-.012, b, 0)[:2])), (.011, .011, .008), BRASS, n=6, rings=2, half=(0, 0, -1))
        q = front(belt, *(G(-.01, .901, 0)[:2]))
        y.block(q, (.046, .040, .014), BRASS, edge=.005, cast=1., shine=.9, skip='Z')
    # books held to her chest
    f = Clay()
    f.slab((0, 0, 0), (.108, .150, .024), edge=.006)
    bm = turn((0, 0, 1), -4) @ turn((1, 0, 0), 6)
    b1 = Posed(f, G(.105, 1.020, -.222), bm)
    fig.add('book 1', b1, '5a3c2c', (b1.lo, b1.hi), h=.009, weight=.8)
    b2 = Posed(f, G(.094, .995, -.262), bm @ turn((0, 0, 1), 3), .90)
    fig.add('book 2', b2, '96683f', (b2.lo, b2.hi), h=.009, weight=.8, green=.6)
    if not low:
        with y.within(b2.at, b2.m):                 # the page edge of the front one
            y.block((0, .1335, 0), (.186, .006, .030), 'e3cfa6', edge=.002, skip='yzZxX')
    W = R[-1] + unit(R[-1] - R[-2]) * .032 + vec(0, 0, -.012)
    fw = unit(vec(-1, .04, -.30))
    up = unit(UP - (UP @ fw) * fw)
    m = np.stack([np.cross(up, -fw), up, -fw], 1)
    hand(fig, 'girl right hand', W, m, 'flat', 1, SKIN, size=.93)
    d = unit(L[-1] - L[-2])
    W = L[-1] + d * .034
    fw = unit(d + vec(0, -.6, 0))
    th = unit(vec(0, 0, -1) - (vec(0, 0, -1) @ fw) * fw)
    m = np.stack([np.cross(th, -fw), th, -fw], 1)
    h = hand(fig, 'girl left hand', W, m, 'fist', -1, SKIN, bar=.010, size=.93)
    hold = h.out((0, 0, -.076))
    bm = turn(UP, 62)                               # its face towards the street
    bag = Clay(.02)
    bag.loft([[-.095, .058, .138, 0], [-.03, .056, .130, 0], [.045, .040, .108, 0], [.075, .022, .092, 0]], power=3., lip=.016)
    bc = hold + vec(-.012, -.205, -.012)
    pb = Posed(bag, bc, bm)
    fig.add('handbag', pb, '5c3e2e', (pb.lo, pb.hi), h=.009, weight=1.1, shine=.9)
    B_ = lambda *a: bc + bm @ vec(*a)
    y.tube([B_(0, .060, -.082), B_(0, .130, -.074), hold + bm @ vec(0, .000, -.034), hold + vec(0, .006, .0), hold + bm @ vec(0, .000, .034), B_(0, .130, .074), B_(0, .060, .082)], .0085, '4d3327', n=4 if low else 5, per=1 if low else 2, up=(1, 0, 0), caps=False)
    if not low:
        for x in (-1, 1):
            y.egg(B_(x * .012, .082, 0), (.011, .013, .013), BRASS, n=6, rings=3)
        y.tube([B_(-.046, .036, -.106), B_(-.056, .004, -.055), B_(-.059, -.010, .0), B_(-.056, .004, .055), B_(-.046, .036, .106)], .0055, '8a5f42', n=4, per=1, caps=False)
    # head, with her hair in waves
    hr = turn(UP, 19) @ turn((1, 0, 0), 2) @ turn((0, 0, 1), -2)
    hc = G(0, 1.560, -.012)
    size = .93
    sk3 = skull()
    sk3.ball((0, -.106, -.254), (.046, .031, .034), k=.022)
    sk3.limb([(0, -.2, .03), (0, -.38, .045)], [.098, .100], k=.04)
    head = Posed(sk3, hc, hr, size)
    fig.add('girl head', head, SKIN, h=.0095, weight=lambda V, c=hc, r=hr: 2.4 * head_weight((V - c) @ r / size), green=.35)
    fig.add('girl hair', *waves(sk3, hc, hr, size), h=.009, weight=1.5)
    with y.within(hc, hr * size):
        face(y, sk3, brow='3c2a20', bushy=.78, low=low, smile=.066, lift=.008, lashes=True)

    steps(y, LAND, RISE, low)
    m = fig.cast(620 if low else 6000, low, finish=lambda *a: patina(*a, green=.42, gold=.5, dark=.62), log=print)
    wallp = swoop()
    p, _, n = wallp(np.linspace(0, .5, 60))
    side = p - n * TH
    at_z = lambda z: float(np.interp(z, side[:, 1], side[:, 0]))
    land = [(at_z(z), z) for z in (-.235, .10, .30, .46, .60)]
    hulls = [hull_prism(land + [(-x, z) for x, z in land[::-1]], -.12, LAND), hull_box((0, .195, -.40), (2.8, .63, .56)), hull_box((0, .12, -.64), (2.8, .48, .27))]
    for i0, i1 in ((0, 8), (8, 16), (16, 24), (24, 32)):
        q = wallp(np.linspace(i0 / 32, i1 / 32, 2))
        a, b = q[0][0], q[0][1]
        c = (a + b) / 2
        L_ = np.linalg.norm(b - a)
        ang = np.degrees(np.arctan2(-(b - a)[1], (b - a)[0]))
        t = float(min(q[1]))
        hulls.append(hull_box((c[0], (t - .12) / 2, c[1]), (L_ + .1, t + .12, .26), turn(UP, ang)))
    hulls += [hull_box((.47, LAND + .95, .02), (.74, 1.95, .50)), hull_box((-.46, LAND + .88, -.06), (.78, 1.85, .60))]
    return join(m, y.mesh()), hulls, {}


def curls(sk, hc, hr):
    """Short tight curls: many small rounds, close to the head."""
    line = [(-.35, .192), (-.225, .172), (-.165, .135), (-.112, .085), (-.090, .030), (-.080, -.050), (-.046, -.060), (-.034, -.004), (.03, .008), (.078, -.03), (.080, -.14), (.12, -.205), (.45, -.205), (.45, .55), (-.35, .55)]
    part = lambda q: outline(q, line, right=(0, 0, 1))
    c = Clay(.012)
    c.ops.append(('add', Cap(sk, .017), .01))
    c.lo, c.hi = sk.lo - .05, sk.hi + .06
    k = 150
    for i in range(k):                              # evenly spread over the head
        e = 1 - 2 * (i + .5) / k
        p = dome(sk, (137.50776 * i) % 360, np.degrees(np.arcsin(e)), -.010)
        if part(p[None])[0] > -.012 or e < -.75:
            continue
        c.ops.append(('add', Ball(p, (.049, .047, .049)), .008))
    p = Posed(Trim(c, sk, part), hc, hr)
    return p, '4a3226', (p.lo, p.hi)


class Cap:
    """A head a little larger: what hair lies on."""
    c, r = np.array([0, .05, .02]), .42

    def __init__(self, sk, out):
        self.f, self.out = Clay(.03), out
        self.f.ops, self.f.lo, self.f.hi = list(sk.ops[:3]), sk.lo - .1, sk.hi + .1

    def __call__(self, q):
        return self.f(q) - self.out


class Trim:
    """Hair kept inside a hairline, and only as deep as it has to be."""

    def __init__(self, hair, sk, part):
        self.hair, self.sk, self.part, self.lo, self.hi = hair, sk, part, hair.lo, hair.hi

    def __call__(self, q):
        return smax(smax(self.hair(q), -(self.sk(q) + .03), .01), self.part(q) + .001, .010)


def waves(sk, hc, hr, size):
    """Her hair: parted on her left, brushed back from the forehead in waves, with curls at the neck."""
    line = [(-.35, .200), (-.215, .180), (-.160, .135), (-.108, .078), (-.075, .000), (-.050, -.10), (.0, -.22), (.10, -.30), (.45, -.30), (.45, .6), (-.35, .6)]
    part = lambda q: outline(q, line, right=(0, 0, 1))
    c = Clay(.012)

    class Under(Cap):
        def __call__(self, q):
            return smax(Cap.__call__(self, q), part(q) + .004, .03)
    c.ops.append(('add', Under(sk, .020), .01))
    c.lo, c.hi = sk.lo - vec(.10, .06, .05), sk.hi + vec(.10, .07, .11)
    a, b = .037, .055                               # in and out again: the waves
    right = [[(-14, 49, .006), (8, 58, b), (42, 64, a), (80, 57, b), (111, 39, a), (131, 15, b), (141, -9, a), (136, -31, b), (122, -43, .040)],
             [(5, 47, .006), (27, 54, b), (57, 54, a), (87, 42, b), (109, 22, a), (121, 0, b), (122, -20, a), (112, -36, b), (98, -44, .036)],
             [(24, 42, .006), (45, 47, b), (70, 42, a), (92, 27, b), (105, 8, a), (110, -11, b), (103, -28, .046), (90, -36, .032)],
             [(41, 33, .004), (59, 36, .048), (79, 26, a), (93, 11, b), (98, -5, .040), (94, -21, .050), (81, -28, .030)],
             [(53, 19, .002), (69, 20, .040), (83, 9, .036), (87, -5, .046), (78, -15, .026)]]
    left = [[(-21, 49, .006), (-44, 59, b), (-76, 58, a), (-104, 42, b), (-124, 20, a), (-134, -4, b), (-130, -26, a), (-116, -41, .040)],
            [(-33, 42, .006), (-54, 48, b), (-78, 42, a), (-98, 26, b), (-111, 6, a), (-114, -14, b), (-106, -31, .046), (-92, -38, .032)],
            [(-45, 31, .004), (-62, 35, .048), (-80, 25, a), (-94, 10, b), (-99, -6, .040), (-94, -22, .050), (-81, -29, .030)],
            [(-55, 17, .002), (-71, 19, .040), (-84, 8, .036), (-88, -6, .046), (-78, -16, .026)]]
    back = [[(120, 82, .020), (152, 62, b), (149, 39, a), (157, 15, b), (151, -8, a), (158, -28, b), (147, -45, .036)],
            [(170, 84, .020), (178, 58, a), (174, 36, b), (181, 12, a), (175, -10, b), (182, -31, a), (171, -47, .040)],
            [(-120, 82, .020), (-154, 62, b), (-150, 39, a), (-158, 15, b), (-151, -8, a), (-157, -28, b), (-143, -44, .036)]]
    for q in right + left + back:
        n = len(q)
        r = np.interp(np.arange(n) / (n - 1), [0, .12, .3, .8, .93, 1], [.018, .036, .047, .046, .040, .024])
        c.limb([dome(sk, *t) for t in q], list(r), k=.007, per=3)
    p = Posed(c, hc, hr, size)
    return p, '53372a', (p.lo, p.hi)


# the walls beside the steps: half of the path (x, z, height of the top), from the front end to the middle of the back
WALL = [(1.52, -.80, .44), (1.515, -.48, .465), (1.48, -.12, .58), (1.37, .27, .80), (1.13, .575, .99), (.76, .715, 1.06), (.36, .74, 1.075), (0, .74, 1.075)]
TH, CAP = .105, .085                                # half its thickness, height of its top course


def swoop():
    half = np.array(WALL, float)
    full = np.vstack([half, (half * [-1, 1, 1])[-2::-1]])
    q, _ = spline(full, 8)
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q[:, :2], axis=0), axis=1))]

    def at(u):
        """Points, heights and outward normals at the shares u of the length."""
        s = np.asarray(u, float) * L[-1]
        p = lambda s: np.stack([np.interp(s, L, q[:, 0]), np.interp(s, L, q[:, 1])], 1)
        d = p(np.minimum(s + .04, L[-1])) - p(np.maximum(s - .04, 0))
        d /= np.linalg.norm(d, axis=1)[:, None]
        return p(s), np.interp(s, L, q[:, 2]), np.stack([d[:, 1], -d[:, 0]], 1)
    at.length = L[-1]
    return at


RED = ('8a4a3a', '95523f', '7d4336', '9f5b45', '844840', 'a5644c', '74403a')
TREAD = ('b57356', 'c07e5f', 'a9684e', 'bd8263', 'a5614a')


def steps(y, LAND, RISE, low, seed=23):
    """Brick steps between two walls that swoop down to the street, all with a course of bricks on edge on top."""
    g = np.random.Generator(np.random.PCG64(seed))
    foot = -.12
    front_z = [-.235, -.505, -.775]
    tops = [LAND, LAND - RISE, LAND - 2 * RISE]
    path = swoop()
    mortar = 'a3907c'
    p, t, n = path(np.linspace(0, .5, 60))
    q = p - n * TH
    inner = lambda z: float(np.interp(z, q[:, 1], q[:, 0])) + .02       # half the room between the walls
    lay = lambda q, h: np.stack([q[:, 0], np.broadcast_to(h, len(q)), q[:, 1]], 1)

    def floor(h, z0, z1, colour, k=2):              # a flat of a step from wall to wall
        z = np.linspace(z0, z1, k)
        x = np.array([inner(v) for v in z])
        y.put(np.vstack([np.stack([x, np.full(k, h), z], 1), np.stack([-x, np.full(k, h), z], 1)]), [UP] * (2 * k), [f for i in range(k - 1) for f in ((i, i + 1, k + i + 1), (i, k + i + 1, k + i))], colour)

    def run(k, a=0., b=1.):                         # the wall as two smooth faces, for the far model and as mortar
        u = np.linspace(a, b, k)
        p, t, n = path(u)
        return p, t, n, [f for i in range(k - 1) for f in ((i, i + 1, k + i + 1), (i, k + i + 1, k + i))]
    if low:
        for i in range(3):
            W = inner(front_z[i])
            y.face([(-W, tops[i] - RISE - (.3 if i == 2 else 0), front_z[i]), (W, tops[i] - RISE - (.3 if i == 2 else 0), front_z[i]), (W, tops[i], front_z[i]), (-W, tops[i], front_z[i])], (0, 0, -1), RED[1])
            floor(tops[i], front_z[i], front_z[i - 1] if i else .60, TREAD[1], 2 if i else 4)
        k = 15
        p, t, n, F = run(k)
        for s in (1, -1):
            y.put(np.vstack([lay(p + n * s * TH, foot), lay(p + n * s * TH, t)]), np.vstack([lay(n * s, 0.)] * 2), F, RED[1])
        y.put(np.vstack([lay(p + n * TH, t), lay(p - n * TH, t)]), [UP] * (2 * k), F, RED[3])
        for i in (0, k - 1):
            a, b = p[i] + n[i] * TH, p[i] - n[i] * TH
            y.face([(a[0], foot, a[1]), (b[0], foot, b[1]), (b[0], t[i], b[1]), (a[0], t[i], a[1])], (0, 0, -1), RED[1])
        return
    pick = lambda pal: pal[int(g.integers(0, len(pal)))]

    def brick(h, z0, z1, j, k, sh, colours, bulge=.14):   # one paver of a row of k between the walls
        W = inner((z0 + z1) / 2)
        x = [-W + 2 * W * (j + sh) / k + .006, -W + 2 * W * min(j + 1 + sh, k) / k - .006]
        lim = [inner(z0), inner(z1)]
        c = [(max(min(x[0], lim[0]), -lim[0]), h, z0), (max(min(x[1], lim[0]), -lim[0]), h, z0), (max(min(x[1], lim[1]), -lim[1]), h, z1), (max(min(x[0], lim[1]), -lim[1]), h, z1)]
        if x[1] - x[0] > .03:
            pillow(y, c, UP, pick(colours), bulge)
    # steps: bricks on edge along the front of every tread, stretchers under them
    for i in range(3):
        z, t = front_z[i], tops[i]
        W = inner(z + .03)
        under = tops[i + 1] if i < 2 else foot
        y.face([(-W, under, z + .030), (W, under, z + .030), (W, t - .07, z + .030), (-W, t - .07, z + .030)], (0, 0, -1), mortar)
        floor(t - .014, z + .01, front_z[i - 1] + .04 if i else .64, mortar, 2 if i else 6)
        e, b, k = .0055, .014, 26
        for j in range(k):
            x0, x1 = -W + 2 * W * j / k + e, -W + 2 * W * (j + 1) / k - e
            c, l = pick(TREAD), g.uniform(-.003, .003)
            zf, zb = z + g.uniform(-.004, .004), z + .205
            pillow(y, [(x0, t - .082, zf), (x1, t - .082, zf), (x1, t - b + l, zf), (x0, t - b + l, zf)], (0, 0, -1), c, .3)
            y.put([(x0, t - b + l, zf), (x1, t - b + l, zf), (x1, t + l, zf + b), (x0, t + l, zf + b)], [unit(vec(0, .1, -1))] * 2 + [unit(vec(0, 1, -.15))] * 2, [(0, 1, 2), (0, 2, 3)], c)
            pillow(y, [(x0, t + l, zf + b), (x1, t + l, zf + b), (x1, t + l, zb), (x0, t + l, zb)], UP, c, .15)
        k = 12
        for r, h1 in enumerate((t - .090,) if i < 2 else (t - .090, t - .173)):       # risers
            h0 = max(h1 - .072, under + .004)
            for j in range(k + r % 2):
                a, c = max(-W + 2 * W * (j - .5 * (r % 2)) / k + .006, -W), min(-W + 2 * W * (j + 1 - .5 * (r % 2)) / k - .006, W)
                pillow(y, [(a, h0, z + .018), (c, h0, z + .018), (c, h1, z + .018), (a, h1, z + .018)], (0, 0, -1), pick(RED), .4)
        if i:
            for j in range(k):
                brick(t - .001, z + .213, z + .287, j, k, 0., TREAD)
        else:
            for r, (z0, z1) in enumerate(((-.022, .132), (.140, .294), (.302, .456), (.464, .618))):
                for j in range(-(r % 2), 11):
                    brick(t - .001, z0, z1, j, 11, .5 * (r % 2), TREAD)
    # walls
    k = 33
    p, t, n, F = run(k)
    for s in (1, -1):
        q = p + n * s * (TH - .012)
        y.put(np.vstack([lay(q, foot if s > 0 else .30), lay(q, t - CAP + .01)]), np.vstack([lay(n * s, 0.)] * 2), F, mortar)
    for i in (0, k - 1):                            # the two ends towards the street
        o = vec(0, 0, -1)
        x0, x1 = sorted((p[i] + n[i] * TH)[0:1].tolist() + (p[i] - n[i] * TH)[0:1].tolist())
        z = p[i, 1]
        y.face([(x0, foot, z), (x1, foot, z), (x1, t[i] - .012, z), (x0, t[i] - .012, z)], o, mortar)
        h = foot + .083
        while h < t[i] - CAP - .02:
            h1 = min(h + .072, t[i] - CAP - .006)
            pillow(y, [(x0, h, z - .008), (x1, h, z - .008), (x1, h1, z - .008), (x0, h1, z - .008)], o, pick(RED), .35)
            h += .083
        pillow(y, [(x0 - .012, t[i] - CAP, z - .012), (x1 + .012, t[i] - CAP, z - .012), (x1 + .012, t[i] - .010, z - .012), (x0 - .012, t[i] - .010, z - .012)], o, pick(RED), .3)
    L = path.length
    course, k = .083, int(round(L / .222))
    for s in (1, -1):
        for r in range(1, 14):
            h0 = foot + r * course
            h1 = h0 + course - .011
            for j in range(k):
                sh = .5 * (r % 2)
                u = [(j + sh) / k + .0013, min((j + 1 + sh) / k, 1.) - .0013]
                if u[1] - u[0] < .004:
                    continue
                q, top, nn = path(u)
                lim = top - CAP - .004
                if h0 > lim.min() - .012:
                    continue
                if s < 0:                           # inside: nothing under the steps
                    z = q[:, 1].max()
                    if h1 < (tops[0] if z > front_z[0] else tops[1] if z > front_z[1] else tops[2]):
                        continue
                elif h1 < .13:
                    continue
                o = nn * s
                q = q + o * (TH - .001 + g.uniform(-.003, .003))
                pillow(y, [(q[0, 0], h0, q[0, 1]), (q[1, 0], h0, q[1, 1]), (q[1, 0], min(h1, lim[1]), q[1, 1]), (q[0, 0], min(h1, lim[0]), q[0, 1])], (o[:, 0].mean(), 0, o[:, 1].mean()), pick(RED), .42)
    k = int(round(L / .106))
    for j in range(k):                              # the top course, bricks on edge, following the sweep
        q, top, nn = path([j / k + .0011, (j + 1) / k - .0011])
        c, l, b, W = pick(RED if g.uniform() < .72 else TREAD), g.uniform(-.003, .003), .014, TH + .014
        o = unit(nn.mean(0))
        slope = unit(vec(q[1][0] - q[0][0], top[1] - top[0], q[1][1] - q[0][1]))
        nup = np.cross(slope, vec(o[0], 0, o[1]))
        nup = unit(nup if nup[1] > 0 else -nup)
        pt = lambda i, side, dy: vec(q[i][0] + nn[i][0] * side, top[i] + l + dy, q[i][1] + nn[i][1] * side)
        for s in (1, -1):
            on = vec(o[0], 0, o[1]) * s
            pillow(y, [pt(0, s * W, -CAP), pt(1, s * W, -CAP), pt(1, s * W, -b), pt(0, s * W, -b)], on, c, .3)
            y.put([pt(0, s * W, -b), pt(1, s * W, -b), pt(1, s * (W - b), 0), pt(0, s * (W - b), 0)], [unit(on + .1 * nup)] * 2 + [unit(nup + .15 * on)] * 2, [(0, 1, 2), (0, 2, 3)], c)
        pillow(y, [pt(0, W - b, 0), pt(1, W - b, 0), pt(1, -(W - b), 0), pt(0, -(W - b), 0)], nup, c, .2)
    # the name along the lowest step
    plaque(y, (0, tops[2] - .084, front_z[2] - .010), 1.78, .108, [('STERLING HIGH SCHOOL', .94, .078, 0.)])


def build(id_, low):
    return dict(max_heller_statue=heller, shoeless_joe_statue=joe, charles_townes_statue=townes, sterling_high_statue=sterling)[id_](low)


IDS = ['max_heller_statue', 'shoeless_joe_statue', 'charles_townes_statue', 'sterling_high_statue']


def main():
    want = [a for a in sys.argv[1:] if not a.startswith('--')] or IDS
    out = next((a[6:] for a in sys.argv[1:] if a.startswith('--out=')), OUT)
    os.makedirs(out, exist_ok=True)
    for i in want:
        for low in (False, True):
            if low and '--near' in sys.argv:
                continue
            mesh, hulls, marks = build(i, low)
            path = os.path.join(out, i + ('_lod1' if low else '') + '.glb')
            size = write_glb(path, i, mesh, () if low else hulls, marks)
            p = mesh['pos']
            print('%-22s %-4s %5d triangles %5d corners %4d kB  x %.2f..%.2f  y %.2f..%.2f  z %.2f..%.2f' % (
                i, 'far' if low else 'near', len(mesh['idx']), len(p), size // 1024, *[f for k in range(3) for f in (p[:, k].min(), p[:, k].max())]))


if __name__ == '__main__':
    main()
