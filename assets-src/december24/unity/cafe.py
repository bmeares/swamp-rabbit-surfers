"""Two bare spots at the Swamp Rabbit Cafe: the coffee bar in the yard had three flat orange walls (only its front was dressed),
and the lawn between patio, bakery door and yard was a hard-cornered rectangle. Boards, a service door, a shuttered window and
a bench of pots for the bar; a garden bed and a stone edge for the lawn. In the yard's own frame (mill_village.gd frame()).

    python3 assets-src/december24/unity/cafe.py      -> game/assets/v3/unity/cafe_corner.glb
"""
import math, random
import numpy as np
from shapely import Polygon, box
from kit import *
from grounds import bed

BASE, YAW = (-1901.8, 10.96875, -2703.7), math.pi*.04
G = Ground("cafe")


def foot(x, z):        # the lawn's height in the yard's frame
    c, s = math.cos(YAW), math.sin(YAW)
    return G(BASE[0]+c*x+s*z, BASE[2]-s*x+c*z)-BASE[1]


rnd = random.Random(12)
bar = Mesh("bar_walls")
X0, X1, Z0, Z1, LOW, TOP = 12.70, 17.38, 6.53, 17.03, -.19, 2.93
TONES = ("c79a6e", "bd8f63", "d0a67b", "c39468")
GREEN, CREAM = "24503f", "fff0d5"
H = TOP-LOW


def wall(along, fixed, a, b, out, holes=()):
    """Upright boards from a to b; out: which way the wall looks."""
    n = round((b-a)/.262); w = (b-a)/n
    for i in range(n):
        c = a+(i+.5)*w
        lo, hi = LOW, TOP
        for h0, h1, y0, y1 in holes:
            if h0 < c < h1:
                lo = y1 if y0 <= LOW+.01 else lo
        p, s = ((c, 0, fixed+out*.035), (w-.022, hi-lo, .07)) if along == "x" else ((fixed+out*.035, 0, c), (.07, hi-lo, w-.022))
        bar.slab((p[0], (lo+hi)/2, p[2]), s, rnd.choice(TONES), bevel=.014, kind=WOOD if False else PAINT)


wall("z", X0, Z0, Z1, -1, holes=((8.35, 9.45, LOW, 2.02),))
wall("x", Z1, X0, X1, 1)
wall("x", Z0, X0, X1, -1)
for x, z in ((X0-.04, Z0-.04), (X0-.04, Z1+.04), (X1+.02, Z0-.04), (X1+.02, Z1+.04)):
    bar.slab((x, (LOW+TOP)/2, z), (.17, H, .17), GREEN, bevel=.03)
for (cx, cz, sx, sz) in ((X0-.05, (Z0+Z1)/2, .11, Z1-Z0), ((X0+X1)/2, Z1+.05, X1-X0, .11), ((X0+X1)/2, Z0-.05, X1-X0, .11)):
    bar.slab((cx, LOW+.14, cz), (sx, .28, sz), "8d8379", bevel=.025)
    bar.slab((cx, TOP-.09, cz), (sx, .16, sz), GREEN, bevel=.025)
# the way in for whoever makes the coffee
d = X0-.06
bar.slab((d, 1.0+LOW+.02, 8.9), (.09, 2.04, 1.02), GREEN, bevel=.02)
for y in (.52, 1.42):
    bar.slab((d-.05, LOW+y, 8.9), (.03, .66 if y < 1 else .74, .74), "2f6450" if y < 1 else "ffd9a0", bevel=.015, kind=PAINT if y < 1 else LAMP)
for z in (8.33, 9.47):
    bar.slab((d-.01, LOW+1.05, z), (.12, 2.12, .11), CREAM, bevel=.02)
bar.slab((d-.01, LOW+2.12, 8.9), (.13, .13, 1.26), CREAM, bevel=.02)
bar.lathe((d-.10, LOW+1.0, 9.28), [(-.04, .0), (-.03, .035), (.03, .035), (.04, 0)], "d6b56a", 8)
bar.slab((d-.42, foot(d-.42, 8.9)+.05, 8.9), (.8, .14, 1.3), "cfc3b0", bevel=.04)
bar.tube([(d-.02, 2.32, 8.9), (d-.30, 2.42, 8.9), (d-.36, 2.30, 8.9)], .018, "3f3a38", 6)
bar.lathe((d-.36, 2.16, 8.9), [(-.02, .16), (.03, .15), (.10, .06), (.16, .03)], GREEN, 12)
bar.lathe((d-.36, 2.13, 8.9), [(-.06, 0), (-.05, .05), (.0, .075)], "ffd49a", 10, LAMP, 1.)


def window(at, out, axis):
    """A small closed window with a crossbar, shutters and a flower box."""
    x, y, z = at

    def b(u, v, o, su, sv, so, c, kind=PAINT, bevel=.018):
        p = (x+out*o, y+v, z+u) if axis == "z" else (x+u, y+v, z+out*o)
        s = (so, sv, su) if axis == "z" else (su, sv, so)
        bar.slab(p, s, c, bevel=bevel, kind=kind)
    b(0, 0, .08, 1.02, .98, .05, "ffd9a0", LAMP)
    for u in (-.53, 0, .53): b(u, 0, .10, .09 if u else .05, 1.10, .07, CREAM)
    for v in (-.52, 0, .52): b(0, v, .10, 1.14, .09 if v else .05, .07, CREAM)
    for u in (-.86, .86):
        b(u, 0, .095, .50, 1.12, .06, GREEN)
        for v in (-.36, -.12, .12, .36): b(u, v, .13, .38, .05, .03, "2f6450", bevel=.01)
    b(0, -.74, .22, 1.35, .24, .30, "9a6a42", bevel=.03)
    for i in range(6):
        u = -.52+i*.208
        p = (x+out*.24, y-.60, z+u) if axis == "z" else (x+u, y-.60, z+out*.24)
        mound(bar, p, .15, .17, rnd.choice(("6f9440", "7d9d4a")), rnd, 7, 3, ("e8674a", "fff3da", "f2bd3d"), 3)


window((X0, 1.52, 13.1), -1, "z")
window(((X0+X1)/2, 1.52, Z1), 1, "x")
# pots along the end that looks at the bakery
for i, (x, r, h) in enumerate(((13.2, .27, .46), (13.75, .20, .34), (16.75, .25, .42))):
    z = Z1+.48; y = foot(x, z)
    bar.lathe((x, y, z), [(0, r*.72), (h*.8, r*.95), (h*.8, r*1.08), (h, r*1.08), (h, r*.9), (h*.86, r*.86)], ("c8744d", "3f6b5c", "c8744d")[i], 14)
    bar.lathe((x, y, z), [(h*.88, r*.88), (h*.9, 0)], "705341", 14)
    mound(bar, (x, y+h*.86, z), r*1.15, r*1.35, rnd.choice(("6f9440", "5f8640")), rnd, 9, 4, ("e39bb0", "fff3da"), 6)

lawn, lawn_far = Mesh("lawn_garden"), Mesh("lawn_garden_far")
kidney = Polygon([(7.35+(3.35+.35*math.cos(2*t+.6))*math.cos(t), 14.75+(1.52+.28*math.cos(t*2))*math.sin(t)-.35*math.cos(t)**2) for t in np.arange(40)*math.tau/40])
bed(lawn, lawn_far, kidney, foot, rnd, ("gold", "cone", "susan", "round", "edge", "round"), .78)
edge = [(2.6, 17.72), (11.2, 17.72), (11.62, 17.58), (11.86, 17.28), (11.92, 16.9), (11.92, 11.9)]
line = []
for a, b in zip(edge, edge[1:]):
    n = max(1, round(math.dist(a, b)/.6)); line += [tuple(np.array(a)+(np.array(b)-a)*i/n) for i in range(n)]
curb(lawn, line+[edge[-1]], foot, "d9c6aa", .24, .09, .035)

if __name__ == "__main__":
    solid = Mesh("bar_steps")
    solid.slab((d-.42, foot(d-.42, 8.9)+.05, 8.9), (.8, .14, 1.3), CREAM, bevel=0)
    print("bar", bar.tris, "garden", lawn.tris, lawn_far.tris, "lawn height", round(float(foot(7, 15)), 3), round(float(foot(12, 17)), 3))
    write(ROOT/"game/assets/v3/unity/cafe_corner.glb", [bar.out(), lawn.out(), lawn_far.out(), solid.solid()])
