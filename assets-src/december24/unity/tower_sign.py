"""The Honor Tower's name in real letters, and small lights under its concrete beam. The older name on the beam is strokes of
round rods, hard to read; a plate covers it on both faces that carry it. In the tower's own frame (child of its node).

    python3 assets-src/december24/unity/tower_sign.py     -> game/assets/v3/unity/tower_sign.glb
"""
import math
import numpy as np
from fontTools.ttLib import TTFont
from matplotlib.font_manager import FontProperties
from matplotlib.textpath import TextPath
from shapely import Polygon, constrained_delaunay_triangles
from shapely.geometry.polygon import orient
from shapely.ops import unary_union
from kit import *

FONT = Path("/tmp/claude-1000/sign_bold.ttf")
if not FONT.exists():
    from fontTools.varLib.instancer import instantiateVariableFont
    instantiateVariableFont(TTFont(ROOT/"game/ui/fonts/sourcesans3/SourceSans3.ttf"), {"wght": 760}).save(FONT)
SIXTH = math.tau/6


def letters(text, height):
    fp = FontProperties(fname=str(FONT), weight="bold")
    x, out = 0., []
    cap = TextPath((0, 0), "H", size=100, prop=fp).get_extents().height
    k = height/cap
    for ch in text:
        if ch == " ":
            x += height*.36; continue
        rings = [Polygon(p) for p in TextPath((0, 0), ch, size=100, prop=fp).to_polygons() if len(p) > 3]
        rings.sort(key=lambda p: -p.area)
        g = Polygon()
        for r in rings:
            r = r.buffer(0); g = g.difference(r) if g.contains(r.representative_point()) else g.union(r)
        g = g.buffer(1.1)                       # a little stouter, softer corners
        x0, _, x1, _ = g.bounds
        from shapely import affinity
        out.append(affinity.translate(affinity.scale(g, k, k, origin=(0, 0)), x-x0*k, 0).simplify(.0022))
        x += (x1-x0)*k+height*.15
    w = x-height*.15
    from shapely import affinity
    return [affinity.translate(g, -w/2, -height/2) for g in out], w


m = Mesh("tower_sign")
text, width = letters("WONG HONOR TOWER", .228)
for i in (1, 4):
    a = (i+.5)*SIXTH
    n = np.array((math.cos(a), 0, math.sin(a)))
    u = np.cross((0, 1, 0), n)
    base = 3.67*n+np.array((0, 3.12, 0))

    def w(x, y, z):
        return base+u*x+np.array((0, y, 0))+n*z
    W2, H2 = width/2+.18, .235
    c = .10
    outline = [(-W2+c, -H2), (W2-c, -H2), (W2, -H2+c), (W2, H2-c), (W2-c, H2), (-W2+c, H2), (-W2, H2-c), (-W2, -H2+c)]
    m.fan([w(x, y, .30) for x, y in outline], "3f3a38", normals=[n]*8)
    for (x0, y0), (x1, y1) in zip(outline, outline[1:]+outline[:1]):
        m.fan([w(x1, y1, .30), w(x0, y0, .30), w(x0*1.0, y0, .18), w(x1, y1, .18)], "d6b56a")
    for g in text:
        for q in getattr(g, "geoms", [g]):
            for t in constrained_delaunay_triangles(q).geoms:
                m.fan([w(x, y, .335) for x, y in list(orient(t, 1.).exterior.coords)[:3]], "fff3da", normals=[n]*3)
            for r in [q.exterior]+list(q.interiors):
                pts = list(r.coords)
                for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
                    m.fan([w(x0, y0, .30), w(x1, y1, .30), w(x1, y1, .335), w(x0, y0, .335)], "d9c6aa", light=[.8, .8, 1, 1])
glow = Mesh("tower_lights")
for i in range(6):
    for s in (-1.15, 0, 1.15):
        a = (i+.5)*SIXTH
        n = np.array((math.cos(a), 0, math.sin(a))); u = np.cross((0, 1, 0), n)
        p = 3.60*n+u*s
        glow.lathe((p[0], 2.60, p[2]), [(-.045, 0), (-.045, .10), (.0, .13), (.05, .13)], "ffd49a", 10, LAMP, 1.)
# After dark the ground floor's glass glows from within (the game shows this node at night only).
panes = Mesh("tower_panes")
for i in (0, 2, 3, 5):
    a = (i+.5)*SIXTH
    n = np.array((math.cos(a), 0, math.sin(a))); u = np.cross((0, 1, 0), n)
    for j in range(5):
        p = 3.67*n-n*.314+u*((j-2)*.766)
        for y0, y1, g0, g1 in ((.34, 1.40, .10, .20), (1.45, 2.52, .20, .42)):
            k = [panes.v(p+u*s+np.array((0, y, 0)), n, rgb("ffc27a"), (g, 0.), LAMP) for s, y, g in ((-.34, y0, g0), (.34, y0, g0), (.34, y1, g1), (-.34, y1, g1))]
            panes.idx += [k[0], k[1], k[2], k[0], k[2], k[3]]
if __name__ == "__main__":
    print(m.tris, glow.tris, round(width, 2))
    write(ROOT/"game/assets/v3/unity/tower_sign.glb", [m.out(), glow.out(), panes.out()])
