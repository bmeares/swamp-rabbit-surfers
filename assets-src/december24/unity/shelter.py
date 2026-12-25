"""Unity Park's picnic shelter, after the two beside the walk in the pictures of 2025-11-01 (looking only): five broad pleats of
pale metal that open like a fan towards the high side, wood underneath, on dark steel posts over a pale concrete floor.
Floor 7.4 x 11.4 m, its top .12 m over the origin; the high side looks to -X, the long side runs along Z.

    python3 assets-src/december24/unity/shelter.py      -> game/assets/v3/unity/unity_shelter.glb (near, far, solids)
"""
import math, random
import numpy as np
from kit import *

METAL, SEAM, UNDER, STEEL, FLOOR = "d3dcd8", "eef0e6", "d49a60", "4d4340", "eadfcb"
PLEATS = 5
LOW_X, HIGH_X = 4.0, -4.3


def edge(k, side):
    """One long edge of a pleat: from the low end to the high end. side 0: the valley of pleat k, side 1: its raised edge."""
    c = k+side-PLEATS/2
    zl, zh = c*2.02, c*2.42
    lift = .12 if side == 0 else .74
    return np.array((LOW_X, 2.62+.03*side, zl)), np.array((HIGH_X, 3.12+lift, zh))


def under(x, z):      # height of the lowest skin over a point, for posts and beams
    t = (LOW_X-x)/(LOW_X-HIGH_X)
    return 2.62+t*.62


def roof(m, steps, near):
    for k in range(PLEATS):
        (a0, a1), (b0, b1) = edge(k, 0), edge(k, 1)
        inset = .05
        b0, b1 = b0+(a0-b0)*inset/2, b1+(a1-b1)*inset/2
        top = [[a0+(a1-a0)*t+((b0+(b1-b0)*t)-(a0+(a1-a0)*t))*s+np.array((0, .11, 0)) for s in np.linspace(0, 1, 3)] for t in np.linspace(0, 1, steps)]
        m.grid([r[::-1] for r in top], METAL, light=lambda i, j: (1.04, .99, .93)[j])
        low = [[p-np.array((0, .13, 0)) for p in r] for r in top]
        m.grid(low, UNDER, WOOD, light=lambda i, j: (.96, .9, .84)[j], uv=lambda i, j: (i*8.3/(steps-1), j*1.1))
        # the rims: a folded edge all round
        for run in ([r[0] for r in top], [r[-1] for r in top], top[0], top[-1]):
            pts = [np.array(p) for p in run]
            if near:
                rows = [[p+np.array((0, .035, 0)), p-np.array((0, .165, 0))] for p in pts]
                d = pts[-1]-pts[0]; o = np.cross(d, (0, 1, 0)); o /= np.linalg.norm(o); o *= .035
                ring = [[r[0]-o, r[0]+o, r[1]+o, r[1]-o] for r in rows]
                m.grid(ring, SEAM, closed=True)
                for r, s in ((ring[0], 1), (ring[-1], -1)):
                    m.fan(r[::s], SEAM)
            else:
                for p, q in ((pts[0], pts[-1]),):
                    m.fan([p+(0, .03, 0), q+(0, .03, 0), q-(0, .16, 0), p-(0, .16, 0)], SEAM)
        if near:     # standing seams
            for s in (.2, .4, .6, .8):
                line = [a0+(a1-a0)*t+((b0+(b1-b0)*t)-(a0+(a1-a0)*t))*s+np.array((0, .125, 0)) for t in (0, 1)]
                m.tube(line, .022, SEAM, 4)


def posts(m, sides, near):
    for x in (-2.5, 2.3):
        for z in (-4.1, 0., 4.1):
            h = under(x, z)-.16
            m.lathe((x, .12, z), [(0, .24), (.16, .24), (.2, .2), (.2, .11), (h-.12, .095)] if near else [(0, .22), (.2, .2), (h-.12, .095)], STEEL, sides)
            if near:
                m.lathe((x, .12, z), [(0, .245, "c9b294"), (.15, .245, "d9c6aa"), (.19, .21, "eadfcb"), (.19, .1, "eadfcb")], "d9c6aa", sides)
                for s in (-1, 1):          # a brace to the beam
                    if abs(z+s*1.0) < 4.9:
                        m.tube([(x, .12+h*.70, z+s*.05), (x, .12+h*.96, z+s*.85)], .05, STEEL, 6)
        y = under(x, 0)-.09
        if near:
            m.slab((x, y, 0), (.17, .24, 10.2), STEEL, bevel=.03)
        else:
            m.slab((x, y, 0), (.17, .24, 10.2), STEEL, bevel=.0)
    if near:
        for k in range(PLEATS+1):          # a purlin under every valley
            zl, zh = (k-PLEATS/2)*2.02, (k-PLEATS/2)*2.42
            m.tube([(LOW_X-.3, 2.62-.03, zl), (HIGH_X+.3, 3.24-.06, zh)], .06, STEEL, 6)


def table(m, at, yaw, rnd, near=True):
    x, y, z = at
    c, s = math.cos(yaw), math.sin(yaw)

    def w(px, py, pz):
        return (x+c*px+s*pz, y+py, z-s*px+c*pz)
    wood = "c98f58"
    if not near:
        m.slab(w(0, .72, 0), (.8, .08, 2.0), wood, yaw, .0)
        for q in (-.72, .72):
            m.slab(w(q, .43, 0), (.3, .07, 2.0), wood, yaw, .0)
        return
    for i in range(3):
        m.slab(w((i-1)*.27, .735, 0), (.255, .065, 2.05), mix(wood, "a86f3f", .5*rnd.random()), yaw, .02, WOOD)
    for q in (-.72, .72):
        for i in (0, 1):
            m.slab(w(q+(i-.5)*.17, .445, 0), (.16, .055, 2.05), mix(wood, "a86f3f", .5*rnd.random()), yaw, .018, WOOD)
    for e in (-.7, .7):
        for q in (-1, 1):
            m.tube([w(q*.62, .0, e), w(q*.18, .70, e)], .042, STEEL, 6)
        m.tube([w(-.80, .405, e), w(.80, .405, e)], .038, STEEL, 6)
        m.tube([w(-.36, .69, e), w(.36, .69, e)], .035, STEEL, 6)


def bin_(m, at, colour):
    x, y, z = at
    m.lathe(at, [(.0, .25), (.05, .29), (.05, .29), (.86, .31), (.90, .335), (.97, .335), (1.03, .28), (1.03, .28), (1.05, .17), (1.05, .17), (.98, .15), (.98, 0)], colour, 14)
    m.lathe((x, y+.55, z), [(0, .312), (.08, .314)], "f2e6cf", 14)


def pendant(m, at):
    x, y, z = at
    m.tube([(x, y+.42, z), (x, y+.12, z)], .014, STEEL, 5)
    m.lathe(at, [(-.02, .24), (.03, .22), (.12, .11), (.16, .05), (.16, 0)], "47695c", 12)
    m.lathe(at, [(-.09, .0), (-.075, .06), (-.02, .10), (.0, .10)][::1], "ffd9a0", 10, LAMP, 1.)


def floor(m, near):
    b = .5
    # a floor with round corners: the fan is laid out as one ring
    pts = []
    for cx, cz, a in ((3.7-b, 5.7-b, 0), (-3.7+b, 5.7-b, 90), (-3.7+b, -5.7+b, 180), (3.7-b, -5.7+b, 270)):
        for t in np.linspace(0, 90, 5 if near else 2):
            r = math.radians(a+t); pts.append((cx+b*math.cos(r), cz+b*math.sin(r)))
    ring = pts[::-1]
    m.fan([(x, .12, z) for x, z in ring], FLOOR, CONCRETE, uv=[(z+.6, x) for x, z in ring])
    n = len(ring)
    for i in range(n):
        (x0, z0), (x1, z1) = ring[i], ring[(i+1) % n]
        m.fan([(x1, -.4, z1), (x0, -.4, z0), (x0, .12, z0), (x1, .12, z1)][::1], "d3c1a4", light=[.8, .8, 1, 1])


if __name__ == "__main__":
    rnd = random.Random(7)
    near, far = Mesh("unity_shelter"), Mesh("unity_shelter_far")
    for m, ok in ((near, True), (far, False)):
        floor(m, ok); posts(m, 10 if ok else 5, ok); roof(m, 5 if ok else 2, ok)
        for z in (-2.75, 0.75):
            table(m, (.05, .12, z+.95), 0, rnd, ok)
    bin_(near, (-3.1, .12, 4.75), "3f6b5c"); bin_(near, (-3.1, .12, 3.98), "4d7f9a")
    for z in (-1.8, 1.8):
        pendant(near, (-.1, 2.44, z))
    solid = Mesh("shelter")
    solid.slab((0, -.14, 0), (7.4, .52, 11.4), FLOOR, bevel=.0)
    for x in (-2.5, 2.3):
        for z in (-4.1, 0., 4.1):
            solid.slab((x, 1.4, z), (.3, 2.6, .3), STEEL, bevel=.0)
    for z in (-1.8, 1.7):
        solid.slab((.05, .5, z), (.8, .78, 2.05), STEEL, bevel=.0)
        for q in (-.72, .72):
            solid.slab((.05+q, .35, z), (.33, .5, 2.05), STEEL, bevel=.0)
    solid.slab((-3.1, .65, 4.36), (.62, 1.06, 1.4), STEEL, bevel=.0)
    t0, t1 = np.array((LOW_X, 2.62)), np.array((HIGH_X, 3.24))
    solid.fan([(4., 2.72, 5.0), (-4.3, 3.6, 6.0), (-4.3, 3.6, -6.0), (4., 2.72, -5.0)], METAL)
    print("near", near.tris, "far", far.tris)
    write(ROOT/"game/assets/v3/unity/unity_shelter.glb", [near.out(), far.out(), solid.solid()])
