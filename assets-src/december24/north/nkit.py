"""What the north end of town (Travelers Rest, the lakes, Scout's window) needs on top of assets-src/december24/unity/kit.py:
pieces built flat and then set in place, pictures cut from board, painted lettering, siding, awnings, shop windows.

Same vertex-colour paint and shader (game/world/park_grounds.gdshader). Front is +z, up is +y, feet at the origin, metres.
"""
import math, random, sys
from contextlib import contextmanager
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).resolve().parents[1]/"unity"))
from kit import *                                                     # noqa: F401,F403
from shapely import affinity, Polygon, constrained_delaunay_triangles
from shapely.geometry import LineString, Point, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

OUT = ROOT/"game/assets/v3/north"
CREAM, MILK, INK, WOODC, WOODD = "fff0d5", "fff8e8", "3b2f2c", "b9804f", "8a5b3a"
TEAL, PINE, NAVY, PLUM, CORAL, GOLD, HONEY, ROSE = "2f7f78", "24503f", "2c4a63", "6a3a4c", "e2725b", "eab54c", "d99a4e", "f2a0b0"
FONTS = {"serif": ("game/ui/fonts/fraunces/Fraunces.ttf", {"wght": 700}), "sans": ("game/ui/fonts/sourcesans3/SourceSans3.ttf", {"wght": 760})}
_fonts = {}


@contextmanager
def placed(m, at=(0, 0, 0), yaw=0., lean=0., scale=1.):
    """Everything added inside is leaned back (radians), turned and moved together."""
    k = len(m.pos)
    yield
    cy, sy, cl, sl = math.cos(yaw), math.sin(yaw), math.cos(lean), math.sin(lean)
    R = np.array(((cy, 0, sy), (0, 1, 0), (-sy, 0, cy)))@np.array(((1, 0, 0), (0, cl, sl), (0, -sl, cl)))
    if len(m.pos) > k:
        m.pos[k:] = [tuple(p) for p in (np.array(m.pos[k:])*scale)@R.T+np.array(at)]
        m.nrm[k:] = [tuple(n) for n in np.array(m.nrm[k:])@R.T]


def geoms(shape):
    return [g for g in getattr(shape, "geoms", [shape]) if isinstance(g, Polygon) and g.area > 1e-7]


def cut(m, shape, z0, z1, colour, side=None, kind=PAINT, glow=0., light=1.):
    """A picture piece sawn from board: a flat face at z1, its edge back to z0."""
    side = side or mix(colour, "2a1c18", .28)
    for g in geoms(shape):
        g = orient(g, 1.)
        seen = {}
        for t in constrained_delaunay_triangles(g).geoms:
            k = []
            for x, y in list(orient(t, 1.).exterior.coords)[:3]:
                if (x, y) not in seen:
                    seen[x, y] = m.v((x, y, z1), (0, 0, 1), rgb(colour, light), (glow, 0.), kind)
                k.append(seen[x, y])
            m.idx += k
        if z1-z0 > 1e-4:
            for ring in [g.exterior]+list(g.interiors):
                pts = list(ring.coords)
                for (ax, ay), (bx, by) in zip(pts, pts[1:]):
                    m.fan([(ax, ay, z0), (bx, by, z0), (bx, by, z1), (ax, ay, z1)], side)


def disc(x, y, r, ry=None, n=20):
    return Polygon([(x+r*math.cos(a), y+(ry or r)*math.sin(a)) for a in np.arange(n)*math.tau/n])


def stroke(pts, w, n=4):
    return LineString(pts).buffer(w/2, quad_segs=n)


def wavy(x, y0, y1, a, w, turns=1.):
    return stroke([(x+a*math.sin(t*math.tau*turns), y0+(y1-y0)*t) for t in np.linspace(0, 1, 9)], w, 3)


def soft(shape, r, n=4):
    return shape.buffer(-r, quad_segs=n).buffer(r, quad_segs=n)


def rrect(x0, y0, x1, y1, r):
    return box(x0+r, y0+r, x1-r, y1-r).buffer(r, quad_segs=4)


def lettering(text, height, font="serif", spread=.10, stout=.8, fine=.0022):
    """Outlines of a line of text, centred on the origin; height is that of the capitals."""
    from matplotlib.font_manager import FontProperties
    from matplotlib.textpath import TextPath
    if font not in _fonts:
        from fontTools.ttLib import TTFont
        from fontTools.varLib.instancer import instantiateVariableFont
        import tempfile
        src, axes = FONTS[font]
        f = TTFont(ROOT/src)
        have = {a.axisTag: a for a in f["fvar"].axes}
        spec = {t: axes.get(t, a.defaultValue) for t, a in have.items()}
        p = Path(tempfile.mkdtemp())/(font+".ttf"); instantiateVariableFont(f, spec).save(p)
        _fonts[font] = FontProperties(fname=str(p))
    fp = _fonts[font]
    k = height/TextPath((0, 0), "H", size=100, prop=fp).get_extents().height
    x, out = 0., []
    for ch in text:
        if ch == " ":
            x += height*.42; continue
        rings = [Polygon(p).buffer(0) for p in TextPath((0, 0), ch, size=100, prop=fp).to_polygons() if len(p) > 3]
        rings.sort(key=lambda p: -p.area)
        g = Polygon()
        for r in rings:
            g = g.difference(r) if g.contains(r.representative_point()) else g.union(r)
        g = g.buffer(stout)
        x0, _, x1, _ = g.bounds
        out.append(affinity.translate(affinity.scale(g, k, k, origin=(0, 0)), x-x0*k, 0).simplify(fine))
        x += (x1-x0)*k+height*spread
    w = x-height*spread
    return unary_union([affinity.translate(g, -w/2, -height/2) for g in out]), w


def words(m, text, at, height, colour, z, font="serif", deep=.03, width=None, **kw):
    """Raised letters centred at x, y; narrowed to fit a width."""
    g, w = lettering(text, height, font, **kw)
    s = min(1., width/w) if width else 1.
    cut(m, affinity.translate(affinity.scale(g, s, s, origin=(0, 0)), *at), z-deep, z, colour)
    return w*s


# ---- little pictures, about one unit across, centred on the origin ---------------------------------------------
def picture(what, s=1., at=(0., 0.)):
    """[(shape, colour, layer)]"""
    P = []

    def a(shape, colour, layer=1):
        P.append((shape, colour, layer))
    if what == "coffee":
        a(disc(0, -.34, .46, .085), MILK)
        a(disc(.27, -.02, .17).difference(disc(.27, -.02, .09)), MILK)
        a(soft(Polygon([(-.33, .18), (.31, .18), (.27, -.16), (.17, -.33), (-.19, -.33), (-.29, -.16)]), .06), MILK, 2)
        a(rrect(-.325, .03, .305, .10, .02), CORAL, 3)
        for i, x in enumerate((-.17, 0, .17)):
            a(wavy(x, .25, .50 if i == 1 else .43, .035, .045), GOLD)
    elif what == "cone":
        cone = soft(Polygon([(-.23, .02), (.23, .02), (.02, -.52), (-.02, -.52)]), .02)
        a(cone, HONEY)
        for d in (-.16, .0, .16):
            a(stroke([(d-.14, .02), (d+.12, -.5)], .018).intersection(cone.buffer(-.01)), "a8672f", 2)
            a(stroke([(d+.14, .02), (d-.12, -.5)], .018).intersection(cone.buffer(-.01)), "a8672f", 2)
        a(unary_union([disc(-.12, .10, .185), disc(.13, .10, .185), disc(-.2, .03, .07), disc(0, .015, .08), disc(.2, .03, .07)]), ROSE, 3)
        a(unary_union([disc(0, .31, .19), disc(-.13, .23, .06), disc(.03, .21, .07), disc(.15, .23, .05)]), MILK, 4)
        a(disc(.02, .52, .062), "d8433f", 5)
    elif what == "pizza":
        a(soft(Polygon([(-.40, .27), (.40, .27), (.0, -.50)]), .03), "f3c04e")
        a(stroke([(-.38, .29), (-.15, .36), (.15, .36), (.38, .29)], .15), "c98240", 2)
        for x, y, r in ((-.14, .13, .085), (.15, .10, .085), (.0, -.13, .075), (.03, .20, .05)):
            a(disc(x, y, r), "c8462f", 3)
        for x, y in ((-.02, .02), (.12, -.05), (-.10, -.04)):
            a(disc(x, y, .035, .022, 8), "5f9a4a", 3)
    elif what == "taco":
        a(unary_union([disc(x, .08+.13*math.cos(x*2.6), .10) for x in np.linspace(-.38, .38, 9)]), "77a648")
        for x in (-.26, -.06, .15, .31):
            a(disc(x, .19+.10*math.cos(x*2.6), .065), "d8503a", 2)
        shell = Polygon([(.47*math.cos(t), -.28+.47*math.sin(t)) for t in np.linspace(0, math.pi, 20)])
        a(soft(shell, .03), "ecb04a", 3)
        for x, y in ((-.2, -.12), (.05, -.05), (.22, -.17), (-.05, -.2)):
            a(disc(x, y, .024, None, 8), "c98336", 4)
    elif what == "burger":
        a(rrect(-.40, -.36, .40, -.17, .08), "d99548")
        a(rrect(-.42, -.20, .42, -.05, .06), "7a4630", 2)
        a(Polygon([(-.40, -.04), (.40, -.04), (.25, -.15), (.12, -.05), (-.1, -.05), (-.22, -.14)]), GOLD, 3)
        a(unary_union([disc(x, .015, .075, .06, 10) for x in np.linspace(-.38, .38, 8)]), "7cac4b", 3)
        a(soft(Polygon([(.42*math.cos(t), .06+.36*math.sin(t)) for t in np.linspace(0, math.pi, 18)]), .05), "e3a254", 4)
        for x, y in ((-.18, .25), (.0, .33), (.18, .25), (-.06, .19), (.1, .18)):
            a(disc(x, y, .026, .018, 8), MILK, 5)
    elif what == "bowl":
        a(stroke([(-.02, .10), (.40, .50)], .035), "c98a4e")
        a(stroke([(.08, .08), (.50, .43)], .035), "c98a4e")
        a(unary_union([disc(x, .06+.05*abs(math.sin(x*9)), .085) for x in np.linspace(-.32, .32, 8)]), "f6dc9b")
        a(disc(-.15, .14, .10), MILK, 2); a(disc(-.15, .14, .052), "f0a43c", 3)
        a(disc(.17, .13, .07, .045), "6f9f4c", 2)
        a(soft(Polygon([(-.45, .06), (.45, .06), (.38, -.18), (.20, -.36), (-.20, -.36), (-.38, -.18)]), .05), "d2553f", 4)
        a(rrect(-.44, -.04, .44, .015, .02).intersection(box(-.42, -1, .42, 1)), MILK, 5)
    elif what == "mug":
        a(disc(.27, -.08, .20, .22).difference(disc(.27, -.08, .11, .13)), MILK)
        a(rrect(-.30, -.40, .24, .20, .06), "e8a63a", 2)
        for x in (-.18, -.03, .12):
            a(rrect(x-.028, -.31, x+.028, .08, .025), "f6c668", 3)
        a(unary_union([disc(-.24, .21, .12), disc(-.06, .27, .14), disc(.12, .24, .13), disc(.23, .18, .08), disc(-.20, .10, .07)]), MILK, 4)
    elif what == "cake":
        a(soft(Polygon([(-.27, -.02), (.27, -.02), (.19, -.42), (-.19, -.42)]), .03), "5b9c98")
        for x in (-.14, 0, .14):
            a(stroke([(x*1.15, -.05), (x*.85, -.38)], .025), "8cc4bd", 2)
        a(unary_union([rrect(-.35, -.08, .35, .10, .09), rrect(-.26, .06, .26, .23, .085), rrect(-.15, .19, .15, .34, .07)]), ROSE, 3)
        a(disc(0, .40, .068), "d8433f", 4)
        for x, y in ((-.2, .02), (.05, .13), (.2, .0), (-.06, .26)):
            a(disc(x, y, .024, None, 8), MILK, 4)
    elif what == "fish":
        a(soft(Polygon([(.20, 0), (.48, .22), (.42, 0), (.48, -.22)]), .03), "3f8fa0")
        a(soft(Polygon([(-.10, .16), (.10, .33), (.16, .12)]), .02), "3f8fa0")
        a(disc(-.10, 0, .37, .215, 24), "62b3bd", 2)
        a(disc(-.13, -.06, .27, .11), "a9d9d3", 3)
        a(disc(-.31, .06, .045), MILK, 4); a(disc(-.31, .06, .022, None, 8), INK, 5)
        a(stroke([(-.17, .12), (-.12, 0), (-.17, -.12)], .025), "3f8fa0", 4)
    elif what == "wing":
        a(stroke([(.16, -.16), (.38, -.36)], .10), MILK)
        a(unary_union([disc(.37, -.42, .07), disc(.44, -.33, .07)]), MILK)
        a(unary_union([disc(-.12, .13, .30, .27), disc(.08, -.06, .19)]), "c9752f", 2)
        a(disc(-.18, .20, .14, .10), "e39a4c", 3)
    elif what == "crepe":
        a(disc(0, -.10, .48, .30), MILK)
        a(disc(0, -.09, .40, .235), "dcebe4", 2)
        a(soft(Polygon([(-.30, -.17), (.33, -.20), (.15, .20), (.0, .27), (-.12, .18)]), .05), "edbd68", 3)
        for q in (((-.16, .08), (.17, -.17)), ((.02, .18), (-.17, -.16))):
            a(stroke(q, .022), "c98a3f", 4)
        for x, y in ((-.02, .05), (.10, -.03), (.02, -.09)):
            a(disc(x, y, .06), "d8433f", 5)
        a(disc(.13, .08, .05, .03), "6f9f4c", 5)
    elif what == "hammock":
        for x in (-1, 1):
            a(stroke([(x*.44, -.36), (x*.44, .36)], .07), "c98a4e")
        sag = lambda x: .20-.34*(1-(x/.44)**2)                         # noqa: E731
        xs = np.linspace(-.42, .42, 15)
        deep = lambda x: .03+.17*(1-(x/.44)**2)                        # noqa: E731
        a(Polygon([(x, sag(x)+.02) for x in xs]+[(x, sag(x)-deep(x)) for x in xs[::-1]]), CORAL, 2)
        for t in (.30, .72):
            a(Polygon([(x, sag(x)-deep(x)*t+.018) for x in xs[1:-1]]+[(x, sag(x)-deep(x)*t-.022) for x in xs[1:-1][::-1]]), GOLD, 3)
        a(disc(.0, .36, .085), GOLD)
    else:  # plate
        a(disc(0, 0, .31), MILK); a(disc(0, 0, .22), "cfe3d9", 2)
        a(disc(-.05, .02, .115, .09), "b8643c", 3); a(disc(.09, -.06, .07), "77a648", 3); a(disc(.07, .08, .055), GOLD, 3)
        a(unary_union([stroke([(-.46, -.32), (-.46, .12)], .055)]+[stroke([(-.46+d, .12), (-.46+d, .32)], .03) for d in (-.055, 0, .055)]+[rrect(-.53, .08, -.39, .16, .03)]), MILK)
        a(unary_union([stroke([(.45, -.32), (.45, .05)], .055), soft(Polygon([(.42, .0), (.52, .04), (.52, .25), (.44, .34), (.42, .34)]), .012)]), MILK)
    return [(affinity.translate(affinity.scale(g, s, s, origin=(0, 0)), *at), c, l) for g, c, l in P]


def paint(m, pic, z, step=.006):
    """Lay the picture's pieces over each other as thin cut-outs."""
    for g, c, l in pic:
        cut(m, g.simplify(.002), z+(l-1)*step, z+l*step, c)


# ---- shop pieces ------------------------------------------------------------------------------------------------
def siding(m, x0, x1, y0, y1, z, colour, rnd, step=.21, holes=()):
    """Lap boards across a wall looking at +z; holes: (x0, x1, y0, y1) left open."""
    n = max(1, round((y1-y0)/step)); h = (y1-y0)/n
    for i in range(n):
        a, b = y0+i*h, y0+(i+1)*h
        runs = [(x0, x1)]
        for hx0, hx1, hy0, hy1 in holes:
            if hy0 < b-.02 and hy1 > a+.02:
                runs = [r for u, v in runs for r in ((u, min(v, hx0)), (max(u, hx1), v)) if r[1]-r[0] > .01]
        c = mix(colour, "ffffff" if rnd.random() < .5 else "5b4338", rnd.random()*.07)
        for u, v in runs:
            m.fan([(u, a, z+.035), (v, a, z+.035), (v, b, z), (u, b, z)], c, light=[.93, .93, 1., 1.])
            m.fan([(u, a, z), (v, a, z), (v, a, z+.035), (u, a, z+.035)], c, light=.55)


def bricks(m, x0, x1, y0, y1, z, colour, rnd, holes=(), row=.105, long=.32):
    """Painted-looking brick: a mortar wall and every brick a soft face in front of it."""
    H = [box(a, c, b, d) for a, b, c, d in holes]
    wall = box(x0, y0, x1, y1).difference(unary_union(H)) if H else box(x0, y0, x1, y1)
    cut(m, wall, z, z, mix(colour, "e6d3bd", .55))
    n = round((y1-y0)/row); h = (y1-y0)/n
    for j in range(n):
        x = x0-(long/2 if j % 2 else 0)
        while x < x1:
            u, v = max(x0, x)+.006, min(x1, x+long)-.006
            y = y0+j*h
            if v-u > .05 and not any(u < b-.0 and v > a+.0 and y+h > c+.02 and y < d-.02 for a, b, c, d in holes):
                m.fan([(u, y+.007, z+.012), (v, y+.007, z+.012), (v, y+h-.007, z+.012), (u, y+h-.007, z+.012)],
                      mix(colour, rnd.choice(("7c3a2c", "d98d66", "a8553e")), rnd.random()*.35), light=[.95, .95, 1.03, 1.03])
            x += long


def frame_bar(m, at, size, colour, bevel=.018):
    m.slab(at, size, colour, bevel=bevel)


def window(m, x0, x1, y0, y1, z, trim, bars=(3, 2), sill=True, glow=.36, inside=()):
    """Warm glass in a deep frame. inside: pictures standing on the sill, (what, x, size)."""
    w, h = x1-x0, y1-y0
    for i in range(6):                      # the room behind: warm above, dimmer to the floor
        a, b = y0+h*i/6, y0+h*(i+1)/6
        q = [mix("86a9a0", "ffdca6", t) for t in ((i/6)**1.2, ((i+1)/6)**1.2)]
        k = [m.v(p, (0, 0, 1), rgb(c), (glow, 0.), LAMP) for p, c in (((x0, a, z-.10), q[0]), ((x1, a, z-.10), q[0]), ((x1, b, z-.10), q[1]), ((x0, b, z-.10), q[1]))]
        m.idx += [k[0], k[1], k[2], k[0], k[2], k[3]]
    for x in (x0, x1):
        m.fan([(x, y0, z-.10), (x, y1, z-.10), (x, y1, z+.02), (x, y0, z+.02)][::1 if x == x0 else -1], trim, light=.8)
    for what, x, s in inside:
        with placed(m, (x, y0+.50*s, z-.075)):
            paint(m, picture(what, s), 0, .008)
    t = .09
    for x in (x0, x1):
        frame_bar(m, (x, (y0+y1)/2, z+.02), (t, h+t, .12), trim)
    for y in (y0, y1):
        frame_bar(m, ((x0+x1)/2, y, z+.02), (w+t, t, .12), trim)
    for i in range(1, bars[0]):
        frame_bar(m, (x0+w*i/bars[0], (y0+y1)/2, z-.02), (.045, h, .06), trim, .01)
    for i in range(1, bars[1]):
        frame_bar(m, ((x0+x1)/2, y0+h*(i/bars[1]) if bars[1] != 2 else y0+h*.70, z-.02), (w, .045, .06), trim, .01)
    if sill:
        frame_bar(m, ((x0+x1)/2, y0-.075, z+.08), (w+.26, .075, .22), trim, .025)


def door(m, x, y0, z, colour, trim, wide=1.0, high=2.15, glass=.62):
    frame_bar(m, (x, y0+high/2, z-.02), (wide, high, .07), colour)
    a = y0+high*(1-glass)
    k = [m.v(p, (0, 0, 1), rgb(c), (.36, 0.), LAMP) for p, c in (((x-wide*.33, a, z+.03), "a9bba4"), ((x+wide*.33, a, z+.03), "a9bba4"), ((x+wide*.33, y0+high-.16, z+.03), "ffdca6"), ((x-wide*.33, y0+high-.16, z+.03), "ffdca6"))]
    m.idx += [k[0], k[1], k[2], k[0], k[2], k[3]]
    for s in (-1, 1):
        frame_bar(m, (x+s*wide*.36, (a+y0+high-.16)/2, z+.035), (.06, y0+high-.16-a+.08, .05), mix(colour, "ffffff", .12), .012)
        frame_bar(m, (x+s*(wide/2+.055), y0+high/2+.03, z+.03), (.12, high+.06, .15), trim, .025)
    for y in (a, y0+high-.16):
        frame_bar(m, (x, y, z+.035), (wide*.78, .06, .05), mix(colour, "ffffff", .12), .012)
    frame_bar(m, (x, y0+(a-y0)*.52, z+.025), (wide*.62, (a-y0)*.55, .04), mix(colour, "ffffff", .10), .015)
    frame_bar(m, (x, y0+high+.09, z+.03), (wide+.34, .15, .17), trim, .03)
    m.tube([(x+wide*.41, y0+.88, z+.03), (x+wide*.41, y0+.90, z+.10), (x+wide*.41, y0+1.22, z+.10), (x+wide*.41, y0+1.24, z+.03)], .017, GOLD, 6)


def awning(m, x0, x1, y, z, colours, out=1.05, drop=.52, stripe=.36, scallop=.17):
    """A striped cloth roof with a rounded hem, on two iron arms."""
    n = max(2, round((x1-x0)/stripe)); w = (x1-x0)/n
    up = np.array((0, out, drop)); up = up/np.linalg.norm(up)
    for i in range(n):
        a, b, c = x0+i*w, x0+(i+1)*w, colours[i % len(colours)]
        rows = [(0., 0.), (.5, .06), (1., 0.)]
        P = [(z+out*t, y-drop*t+s) for t, s in rows]
        for (z0, y0), (z1, y1) in zip(P, P[1:]):
            m.fan([(a, y0, z0), (a, y1, z1), (b, y1, z1), (b, y0, z0)], c, normals=[up]*4, light=[.98, 1.04, 1.04, .98])
            m.fan([(a, y0-.02, z0), (b, y0-.02, z0), (b, y1-.02, z1), (a, y1-.02, z1)], c, light=.62)
        hem = Polygon([(a, y-drop+.005), (a, y-drop-scallop*.35)]+[(a+w/2-w/2*math.cos(t), y-drop-scallop*.35-scallop*.65*math.sin(t)) for t in np.linspace(.0, math.pi, 7)][1:-1]+[(b, y-drop-scallop*.35), (b, y-drop+.005)])
        cut(m, hem, z+out-.02, z+out, c, mix(c, "3b2f2c", .3), light=.98)
    for x in (x0, x1):
        q = [(x, y, z), (x, y-drop, z), (x, y-drop, z+out), (x, y-drop*.5+.06, z+out*.5)]
        m.fan(q if x == x0 else q[::-1], colours[0], light=.85)
        m.tube([(x, y-drop-.02, z+.02), (x, y-drop-.02, z+out-.03)], .018, "4a4340", 5)


def planter(m, at, wide, rnd, blooms, colour="9a6a42", n=None):
    x, y, z = at
    m.slab((x, y+.20, z), (wide, .40, .42), colour, bevel=.035)
    m.slab((x, y+.40, z), (wide+.06, .06, .48), mix(colour, "ffffff", .15), bevel=.02)
    n = n or max(2, round(wide/.34))
    for i in range(n):
        mound(m, (x-wide/2+wide*(i+.5)/n, y+.40, z), .21, .27, rnd.choice(("6f9440", "5f8640", "7d9d4a")), rnd, 8, 3, blooms, 5)


def pot(m, at, r, rnd, blooms, colour="c8744d", bush=1.):
    x, y, z = at
    h = r*1.5
    m.lathe((x, y, z), [(0, r*.70), (h*.78, r*.95), (h*.78, r*1.08), (h, r*1.08), (h, r*.88), (h*.86, r*.84)], colour, 12)
    m.lathe((x, y, z), [(h*.86, r*.86), (h*.88, 0)], "705341", 12)
    mound(m, (x, y+h*.84, z), r*1.15*bush, r*1.3*bush, rnd.choice(("6f9440", "5f8640")), rnd, 8, 3, blooms, 6)


def gooseneck(m, x, y, z, colour=PINE):
    """A shop lamp over the sign."""
    m.tube([(x, y, z), (x, y+.20, z+.05), (x, y+.27, z+.24), (x, y+.17, z+.40)], .017, "4a4340", 6)
    m.lathe((x, y+.03, z+.42), [(-.02, .15), (.03, .14), (.09, .06), (.15, .03)], colour, 10)
    m.lathe((x, y+.0, z+.42), [(-.05, 0), (-.04, .045), (.0, .07)], "ffd49a", 8, LAMP, 1.)
