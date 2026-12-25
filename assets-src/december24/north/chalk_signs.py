"""The little easels in front of every restaurant: a name plate (the game letters it), a chalkboard with a picture of what is
cooked inside, a pot of flowers at its foot. One mesh a kind of kitchen, and the board at a hammock.

    python3 assets-src/december24/north/chalk_signs.py      -> game/assets/v3/north/chalk_signs.glb

The plate is 0.70 x 0.34 m around y = PLATE, leaning back LEAN; game/world/chalk_signs.gd letters both sides.
"""
import random
from nkit import *

W, LEAN, TOP = .80, .20, 1.40
KINDS = {"coffee": (NAVY, TEAL), "cone": (PLUM, ROSE), "pizza": (PINE, CORAL), "plate": (PINE, CORAL), "taco": (NAVY, GOLD), "burger": (PINE, GOLD),
         "bowl": (NAVY, CORAL), "mug": (PLUM, GOLD), "cake": (PLUM, TEAL), "fish": ("23424f", TEAL), "wing": (PINE, GOLD), "crepe": (NAVY, ROSE)}


def easel(what):
    board, trim = KINDS[what]
    m = Mesh("sign_"+what)
    rnd = random.Random(what)
    for side in (0, 1):
        with placed(m, (0, TOP, 0), math.pi*side):
            with placed(m, (0, 0, .045), 0., LEAN):
                # legs with little round feet, rails, the chalkboard sunk between them
                for s in (-1, 1):
                    m.slab((s*W/2, -.66, 0), (.075, 1.44, .06), WOODC, bevel=.018)
                    m.slab((s*W/2, -1.375, 0), (.095, .07, .08), WOODD, bevel=.02)
                m.slab((0, -.745, -.008), (W-.05, .70, .03), board, bevel=.004)
                for y, h in ((-.385, .05), (-1.12, .065)):
                    m.slab((0, y, .004), (W+.03, h, .065), WOODC, bevel=.018)
                m.slab((0, -1.085, .05), (W-.10, .025, .06), mix(WOODC, "ffffff", .2), bevel=.01)      # the ledge for the chalk
                m.tube([(.12, -1.062, .055), (.21, -1.062, .06)], .011, MILK, 5)
                m.tube([(.235, -1.062, .055), (.29, -1.062, .05)], .011, trim, 5)
                # name plate with a soft arched top
                arch = [(W/2+.045)*math.cos(t) for t in np.linspace(math.pi, 0, 15)]
                top = [.055*math.sin(t) for t in np.linspace(math.pi, 0, 15)]
                plate = soft(Polygon([(-W/2-.045, -.36), (W/2+.045, -.36)]+list(zip(arch, top))[::-1]), .035)
                cut(m, plate, -.015, .035, trim)
                cut(m, plate.buffer(-.028), .035, .044, CREAM)
                # the picture, a chalk line round it, three rows that say "menu" without words
                paint(m, picture(what, .40, (0, -.655)), .009, .005)
                ring = rrect(-W/2+.075, -1.055, W/2-.075, -.435, .05)
                cut(m, ring.difference(ring.buffer(-.009)), .0075, .0085, mix(board, MILK, .62))
                for i in range(2):
                    y, w = -.945-.052*i, (.20, .13)[i]
                    cut(m, stroke([(-w, y), (w, y)], .015, 2), .0075, .0085, mix(board, MILK, .80))
                    for s in (-1, 1):
                        cut(m, disc(s*(w+.045), y, .012, None, 8), .0075, .0085, GOLD)
    m.tube([(-W/2-.05, TOP-.02, 0), (W/2+.05, TOP-.02, 0)], .022, "4a4340", 7)
    for s in (-1, 1):
        m.tube([(s*(W/2-.0), .55, -.17), (s*(W/2-.0), .55, .17)], .010, "4a4340", 5)
    pot(m, (W/2+.10, 0, .30), .105, rnd, {"cone": (ROSE, MILK), "coffee": (GOLD, MILK), "cake": (ROSE, MILK)}.get(what, (CORAL, GOLD, MILK)))
    return m


def lake_board():
    """Two rounded posts, a routed board in the colours of the new park signs, the hammock in a little round window."""
    m = Mesh("place_board")
    rnd = random.Random(4)
    for s in (-1, 1):
        x = s*.80
        m.lathe((x, 0, 0), [(-.3, .062, WOODD), (.10, .062, WOODD), (.16, .055, WOODC), (1.62, .050, WOODC)], WOODC, 10)
        m.lathe((x, 0, 0), [(1.62, .064), (1.66, .070), (1.70, .064), (1.735, .040), (1.75, 0)], GOLD, 10)
        for i in range(5):
            a = i*math.tau/5+.4
            r = .055+.02*rnd.random()
            m.lathe((x+.10*math.cos(a), -.02, .10*math.sin(a)), [(0, r*1.05), (r*.7, r*.95), (r*1.15, r*.5), (r*1.2, 0)], rnd.choice(("b9ab98", "cfc3b0", "a59a8c")), 7)
    outline = soft(Polygon([(-.84, .86), (.84, .86), (.84, 1.44)]+[(.84*math.cos(t), 1.44+.13*math.sin(t)) for t in np.linspace(0, math.pi, 17)][1:-1]+[(-.84, 1.44)]), .045)
    cut(m, outline, -.03, .03, WOODC, WOODD)
    for z, flip in ((1, 0.), (-1, math.pi)):
        with placed(m, (0, 0, 0), flip):
            cut(m, outline.buffer(-.035), .03, .046, GOLD)
            cut(m, outline.buffer(-.052), .046, .052, TEAL)
            back = disc(-.60, 1.155, .185, None, 26)
            cut(m, back, .052, .060, CREAM, GOLD)
            paint(m, [(g, {MILK: "fff8e8"}.get(c, c), l) for g, c, l in picture("hammock", .27, (-.60, 1.155))], .060, .005)
    with placed(m, (0, 0, 0), math.pi):
        cut(m, outline, .0299, .030, WOODC)
    mound(m, (-.98, 0, .06), .20, .24, "6f9440", rnd, 8, 3, (GOLD, MILK), 6)
    grass(m, (.98, 0, -.03), .42, "7d9d4a", rnd, 9)
    return m


def far(m):
    """From 26 m on: the plate, the board and four legs."""
    what = m.name[5:]
    board, trim = KINDS[what]
    f = Mesh(m.name+"_far")
    for side in (0, 1):
        with placed(f, (0, TOP, 0), math.pi*side):
            with placed(f, (0, 0, .045), 0., LEAN):
                cut(f, box(-W/2-.03, -1.12, W/2+.03, -.36), 0, 0, WOODC)
                cut(f, box(-W/2+.04, -1.08, W/2-.04, -.40), .01, .01, board)
                cut(f, box(-W/2-.03, -.36, W/2+.03, .03), .02, .02, trim)
                cut(f, box(-W/2, -.33, W/2, .0), .03, .03, CREAM)
                for s in (-1, 1):
                    cut(f, box(s*W/2-.04, -1.41, s*W/2+.04, -1.1), 0, 0, WOODC)
                big = [(g, c, l) for g, c, l in picture(what, .42, (0, -.70)) if g.area > .004]
                paint(f, [(g.simplify(.02), c, l) for g, c, l in big], .012, .003)
    blob(f, (W/2+.10, .1, .30), .13, .26, "8a8f45")
    return f


if __name__ == "__main__":
    near = [easel(k) for k in KINDS]
    all_ = near+[far(m) for m in near]+[lake_board()]
    print({m.name: m.tris for m in all_})
    write(OUT/"chalk_signs.glb", [m.out() for m in all_])
