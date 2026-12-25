"""The flowers of downtown: the Main Street lamp with its hanging basket and the long planter on the sidewalk.

Both are drawn by the hundred, one mesh each, with the paint they always had (game/world/market/ironwork.gdshader and
lantern.gdshader): COLOR is linear, UV.x how strongly a lamp shines, UV.y how polished it is. Run: python3 flowers.py
"""
import math, random, sys
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).resolve().parents[1]/"north"))
from nkit import *                                                    # noqa: F401,F403

OUT = ROOT/"game/assets/v3/town"
IRON, ENAMEL, BRASS = "24302f", "2f5148", "c08a4a"
GREENS = ("3f7a4a", "5a9550", "7bac52", "4d8a55", "92b95a")
PETALS = ("e4573f", "f7e7cf", "f0803f", "ef8fa0", "f5b83f")


def shine(m, k, polish, glow=0.):
    """The polish (and the light) of everything made since vertex k."""
    m.uv[k:] = [(glow, polish)]*(len(m.pos)-k)


def turned(m, rows, sides=12):
    """Cast metal: every ring is a crisp step in the colour of its upper edge."""
    for (y0, r0, _), (y1, r1, c) in zip(rows, rows[1:]):
        m.lathe((0, 0, 0), [(y0, r0), (y1, r1)], c, sides)


def leaf(m, at, out, size, colour, wide=.42):
    """A broad leaf folded along its vein: it leaves the plant along `out` and bends down at the tip."""
    out = np.array(out, float); out /= np.linalg.norm(out)
    side = np.cross((0, 1, 0), out); side /= max(1e-6, np.linalg.norm(side))
    up = np.cross(out, side)
    at = np.array(at, float)
    rows = []
    for t, w, h in ((0., .10, 0.), (.38, .92, .15), (.74, .78, .10), (1., .04, -.14)):
        mid = at+size*(t*out+h*up)
        rows.append((mid-side*size*wide*w+up*size*.10*w, mid, mid+side*size*wide*w+up*size*.10*w))
    m.grid(rows, colour, PLANT, light=lambda i, j: (.70, .92, 1.06, 1.12)[i]*(.90 if j == 1 else 1.))


def blossom(m, at, n, r, colour, heart="f3c24d", petals=5, turn=0.):
    """Five round petals, a little cupped, and a button in the middle."""
    n = np.array(n, float); n /= np.linalg.norm(n)
    u = np.cross(n, (.3, .2, .9)); u /= np.linalg.norm(u); w = np.cross(n, u)
    at = np.array(at, float)
    for i in range(petals):
        a = turn+math.tau*i/petals
        d, s = math.cos(a)*u+math.sin(a)*w, math.cos(a)*w-math.sin(a)*u
        pts = [at+n*.02*r]+[at+r*(x*d+y*s)+n*r*z for x, y, z in ((.42, -.30, .10), (.80, -.36, .24), (1.02, 0., .26), (.80, .36, .24), (.42, .30, .10))]
        m.fan(pts, colour, PLANT, [.78, .94, 1.06, 1.1, 1.06, .94], normals=[n*.8+d*.3]*6)
    k = m.v(at+n*.24*r, n, rgb(heart, 1.05), (0, 0), PLANT)
    ring = [m.v(at+n*.10*r+.24*r*(math.cos(b)*u+math.sin(b)*w), n*.5+.6*(math.cos(b)*u+math.sin(b)*w), rgb(heart, .82), (0, 0), PLANT)
            for b in np.arange(6)*math.tau/6]
    for i in range(6):
        m.idx += [k, ring[i], ring[(i+1) % 6]]


def vine(m, at, out, drop, rnd, colour):
    """A strand that spills over the rim, with leaves on both sides."""
    out = np.array(out, float); at = np.array(at, float)
    pts = [at+out*.10*math.sin(min(1., t*1.7)*math.pi/2)+np.array((0, .05*math.sin(t*math.pi)-drop*t**1.35, 0)) for t in (0., .3, .62, 1.)]
    m.tube(pts, [.012, .011, .009, .004], "4d7d45", 3, PLANT)
    for i in range(6):
        t = (i+.8)/6.4*3
        p = pts[int(t)]*(1-t % 1)+pts[int(t)+1]*(t % 1)
        s = np.cross(out, (0, 1, 0))*(1 if i % 2 else -1)
        leaf(m, p, s*.9+out*.7+np.array((0, -.25, 0)), .105-.006*i, rnd.choice(colour), .46)


def bouquet(m, at, rx, ry, rz, rnd, leaves, blooms, petals=PETALS, low=-.12):
    """A full round plant: a dark heart, leaves turned outward all over it, blossoms in between."""
    x, y, z = at
    rows = [[(x+.80*rx*math.cos(t)*math.cos(a), y+.80*ry*math.sin(t), z-.80*rz*math.cos(t)*math.sin(a)) for a in np.arange(9)*math.tau/9]
            for t in (-.25, .25, .8, math.pi/2)]
    m.grid(rows, "3c7547", PLANT, light=lambda i, j: (.62, .80, .95, 1.)[i], closed=True)
    turn = rnd.random()*6.28
    for i in range(leaves+blooms):
        h = low+(1.02-low)*(i+.5)/(leaves+blooms)            # evenly over the dome, by the golden angle
        a = turn+i*2.39996
        c = math.sqrt(max(0., 1-h*h))
        n = np.array((c*math.cos(a), h, c*math.sin(a)))
        p = np.array((x+n[0]*rx*.80, y+n[1]*ry*.80, z+n[2]*rz*.80))
        if blooms and i % max(1, (leaves+blooms)//blooms) == 1:
            blossom(m, p+n*np.array((rx, ry, rz))*.30, n+np.array((0, .30, 0)), rnd.uniform(.080, .104), petals[(i*3+int(turn*9)) % len(petals)], turn=rnd.random())
        else:
            d = np.array((math.cos(a), 0, math.sin(a)))            # like shingles: outward and over the leaf below
            leaf(m, p+n*.015-d*.05, d*.75+n*.45-np.array((0, .30*(1-h), 0)), rnd.uniform(.185, .235), rnd.choice(GREENS), .52)


def lamp():
    """The post stands where it stood: same height, arm and basket hook as the lamp it replaces (tools/bake_main_street.gd)."""
    m, rnd = Mesh("lantern"), random.Random(24)
    turned(m, [(0, .235, IRON), (.055, .235, IRON), (.055, .205, ENAMEL), (.12, .190, ENAMEL), (.42, .140, ENAMEL), (.42, .165, BRASS), (.47, .165, BRASS),
                        (.47, .150, ENAMEL), (.56, .140, ENAMEL), (.67, .090, IRON), (3.33, .068, IRON), (3.33, .094, BRASS), (3.38, .100, BRASS), (3.48, .094, BRASS),
                        (3.48, .070, IRON), (4.27, .064, IRON), (4.27, .086, BRASS), (4.32, .086, BRASS), (4.42, .090, IRON), (4.58, .250, ENAMEL), (4.61, .250, ENAMEL),
                        (4.61, .18, BRASS)])
    for a in np.arange(8)*math.tau/8:
        m.tube([(.193*math.cos(a), .125, .193*math.sin(a)), (.146*math.cos(a), .425, .146*math.sin(a))], [.016, .012], ENAMEL, 4)
    m.tube([(.436-.37*math.cos(t), 3.06+.37*math.sin(t), 0) for t in np.arange(8)*math.pi/14], .018, IRON, 5)
    m.tube([(0, 3.43, 0), (.42, 3.435, 0), (.79, 3.43, 0)], [.034, .031, .028], IRON, 6)
    m.lathe((.79, 3.385, 0), [(0, .004), (.02, .045), (.05, .055), (.08, .045), (.10, .004)], BRASS, 8)
    shine(m, 0, .61)
    k = len(m.pos)                                                    # the lantern: warm panes in an iron cage
    m.lathe((0, 0, 0), [(4.60, .186), (5.157, .278)], "ffda8b", 6)
    shine(m, k, .5, .74)
    k = len(m.pos)
    for a in np.arange(6)*math.tau/6:
        m.tube([(.196*math.cos(a), 4.59, .196*math.sin(a)), (.288*math.cos(a), 5.16, .288*math.sin(a))], .019, IRON, 4)
    turned(m, [(5.14, .285, IRON), (5.14, .330, BRASS), (5.175, .345, BRASS), (5.175, .350, ENAMEL), (5.21, .335, ENAMEL), (5.30, .220, ENAMEL), (5.44, .090, ENAMEL),
                        (5.44, .060, BRASS), (5.49, .072, BRASS), (5.54, .055, BRASS), (5.59, .004, BRASS)])
    shine(m, k, .61)
    k = len(m.pos)
    b = .70                                                           # the basket
    for a in np.arange(3)*math.tau/3+.5:
        m.tube([(b, 3.42, 0), (b+.355*math.cos(a), 2.80, .355*math.sin(a))], .009, IRON, 3)
    m.lathe((b, 0, 0), [(2.40, .004, "5c3a26"), (2.43, .130, "7a4e30"), (2.53, .250, "93623a"), (2.65, .322, "a97446"), (2.76, .352, "b98350"),
                        (2.76, .376, "d6a468"), (2.785, .388, "d6a468"), (2.81, .374, "d6a468"), (2.81, .33, "4e3626"), (2.82, .004, "4e3626")], "a97446", 12)
    shine(m, k, .15)
    k = len(m.pos)
    bouquet(m, (b, 2.85, 0), .41, .30, .41, rnd, 30, 13, low=-.05)
    for i, a in enumerate(np.arange(7)*math.tau/7+.3):
        d = np.array((math.cos(a), 0, math.sin(a)))
        vine(m, np.array((b, 2.84, 0))+d*.345, d, .27+.20*rnd.random(), rnd, GREENS[1:])
    shine(m, k, .05)
    return m


def planter():
    """A cast stone trough, 2.17 m by 1.28 m like the one before it, with a panel on each long side."""
    m, rnd = Mesh("planter"), random.Random(6)
    m.slab((0, .10, 0), (1.90, .20, 1.00), "a98a70", bevel=.03)
    m.slab((0, .425, 0), (1.98, .47, 1.08), "d2b592", bevel=.02)
    m.slab((0, .230, 0), (2.05, .075, 1.15), "e6cda9", bevel=.03)
    for s in (-1, 1):
        for x in (-.63, 0., .63):
            m.slab((x, .44, s*.541), (.50, .25, .030), "e2c8a4", bevel=.012)
            m.slab((x, .44, s*.553), (.40, .15, .030), "c39d78", bevel=.012)
    for s in (-1, 1):
        m.slab((0, .705, s*.560), (2.17, .11, .165), "f0dcba", bevel=.035)
        m.slab((s*1.003, .705, 0), (.165, .11, .96), "f0dcba", bevel=.035)
    m.fan([(-.94, .725, -.50), (-.94, .725, .50), (.94, .725, .50), (.94, .725, -.50)], "4e3626")
    shine(m, 0, .10)
    k = len(m.pos)
    for i in range(3):
        bouquet(m, ((i-1)*.62, .80+.03*(i % 2), .02*(-1)**i), .39, .36+.05*(i % 2), .42, rnd, 24, 9, PETALS[i:]+PETALS[:i], .02)
    for x, s in ((-.72, 1), (-.10, 1), (.55, 1), (-.45, -1), (.20, -1), (.78, -1)):
        vine(m, (x, .775, s*.52), (0, 0, s), .24+.12*rnd.random(), rnd, GREENS[1:])
    shine(m, k, .05)
    return m


def linear(m):
    """ironwork.gdshader takes a colour as light, not as paint."""
    m.col = [tuple(c**2.2 for c in q[:3])+(1.,) for q in m.col]
    return m


if __name__ == "__main__":
    for made in (lamp(), planter()):
        print(made.name, made.tris, "triangles")
        write(OUT/(made.name+".glb"), [linear(made).out()], "ironwork")
