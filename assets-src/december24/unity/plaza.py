"""The Honor Tower's plaza at Unity Park, after the drone pictures of its dedication day (2025-11-11, for looking only).

Seen straight from above: a round of herringbone pavers under the tower, a broad concrete walk that leaves the park's main
walk, swings around the tower like a comma and comes in from the north; between the two a wedge of pavers with a planted
crescent behind a low wall; three broad stone steps between the round and the wedge; six pale stone bands that turn out of the
tower like a pinwheel; beds of bark with young planting; and a second walk down to Mayberry Street.
Traced in the pixels of that picture (18 to a metre, the tower at 730, 520), then turned into the map's directions.

    python3 assets-src/december24/unity/plaza.py       -> game/assets/v3/unity/honor_plaza.glb, honor_plaza.json
"""
import json, math, random
import numpy as np
from shapely import Polygon
from shapely.geometry import LineString, MultiPolygon, Point
from shapely.ops import unary_union
from kit import *

C = (-1129.8, -607.1)                  # game/data/landmarks.json, unity_park_observation_tower
LEVEL = 7.7052                         # the tower's foot
RIGHT, DOWN = (.76, .65), (-.65, .76)  # the picture's axes in the map
S = math.hypot(*RIGHT)
G = Ground("honor")
W = json.load(open(ROOT/"game/data/world.json"))
TRAIL = unary_union([LineString([p[:2] for p in W["trail"][i]]) for i in (14, 15, 22)])
LIFT = .07


def at(px, py):
    r, d = (px-730)/18/S, (py-520)/18/S
    return C[0]+RIGHT[0]*r+DOWN[0]*d, C[1]+RIGHT[1]*r+DOWN[1]*d


def polar(r, deg):
    return at(730+18*r*math.cos(math.radians(deg)), 520+18*r*math.sin(math.radians(deg)))


def soft(pts, step=.5):
    return spline([at(*p) for p in pts], step)


# --- the plan --------------------------------------------------------------------------------------------------
ROUND = 9.2
disc = Point(C).buffer(ROUND, 48)
walk_line = soft([(120, 580), (196, 652), (262, 716), (334, 775), (430, 838), (540, 885), (640, 906), (740, 907), (840, 880), (922, 829),
                  (987, 764), (1031, 690), (1047, 600), (1036, 512), (1000, 440), (940, 385), (868, 354), (790, 347), (735, 362)])
main_walk = [tuple(p[:2]) for p in W["trail"][22]]
BEYOND = Polygon(main_walk+[(x-60*RIGHT[0], z-60*RIGHT[1]) for x, z in reversed(main_walk)]).buffer(0)
walk = LineString(walk_line).buffer(1.55, 16, cap_style="flat")
street_line = soft([(920, 850), (1000, 960), (1100, 1062), (1240, 1160), (1370, 1236), (1450, 1320), (1488, 1440), (1494, 1530)])
street = LineString(street_line).buffer(1.35, 16, cap_style="flat")

RADII = [5.6, 7., 9.4, 13., 17.6, 22.6, 28., 33.2, 36.2, 41.]
TURNS = [-16., 0., 20., 40.5, 58., 71.5, 87.5, 105., 114., 124.]
ENDS = [18.9, 20.7, 27.4, 36., 31., 17.3]          # a, b, c, d, e, f in the picture; e runs on to the main walk
FIRST = [209., 269., 329., 29., 89., 149.]
arms = [[polar(r, a0+float(np.interp(r, RADII, TURNS))) for r in np.append(np.arange(5.6, end, .45), end)] for a0, end in zip(FIRST, ENDS)]
arms = [spline(a[::3]+[a[-1]], .45) for a in arms]
band = arms[4]

# the wedge of pavers lies between band e, the walk, and a straight joint on its east side
i0 = min(range(len(band)), key=lambda i: abs(math.dist(band[i], C)-ROUND))
wedge = Polygon(band[i0:]+[at(110, 560)]+walk_line[2:60]+[at(918, 822), at(836, 732)]).buffer(0)
wedge = max(getattr(wedge, "geoms", [wedge]), key=lambda g: g.area)
walk_axis = LineString(walk_line)
crescent_back = soft([(432, 772), (480, 802), (560, 832), (660, 849), (750, 843), (846, 818)], .4)
crescent = Polygon(crescent_back+soft([(846, 836), (760, 874), (650, 878), (545, 856), (450, 812), (420, 788)], .4)).buffer(0)
crescent = crescent.difference(walk.buffer(.12))
steps_outer = Polygon(soft([(596, 712), (650, 716), (710, 722), (770, 712), (818, 688), (846, 640), (852, 590)], .3)+[at(730, 560)])
steps = steps_outer.buffer(0).difference(disc)

edge_right = soft([(722, 186), (820, 226), (900, 250), (990, 310), (1080, 400), (1130, 500), (1150, 600), (1143, 700), (1105, 800), (1050, 890), (962, 962),
                   (870, 1012), (750, 1050), (620, 1063), (480, 1045), (350, 1000), (250, 966), (200, 960)])
edge_left = soft([(522, 706), (482, 650), (449, 580), (444, 500), (468, 420), (520, 345), (575, 292), (640, 240), (700, 206), (722, 186)])
bed_all = Polygon(edge_right+[at(150, 900), at(170, 760)]+[p for p in band[::-1] if math.dist(p, C) > 13.2]+edge_left).buffer(0)
TRAIL_BED = TRAIL.buffer(2.9)
near_trail = TRAIL.buffer(2.)
paved = unary_union([disc, walk, street])
wedge = wedge.difference(unary_union([walk, disc, steps, crescent])).buffer(-.001)
wedge, walk, bed_all = (g.difference(BEYOND) for g in (wedge, walk, bed_all))
ribbon = TRAIL.buffer(1.93)
wedge, walk, street = (g.difference(ribbon) for g in (wedge, walk, street))
walk_only = walk.difference(disc)
street_only = street.difference(walk)
hard = unary_union([paved, wedge, steps])
beds = bed_all.difference(unary_union([hard.buffer(.02), TRAIL_BED]))
beds = unary_union([g for g in getattr(beds, "geoms", [beds]) if g.area > 1.5]).union(crescent)


# --- the ground it lies on --------------------------------------------------------------------------------------
SOFT = [(r*math.cos(a), r*math.sin(a)) for r in (1.2, 2.4, 3.4) for a in np.arange(8)*math.tau/8]+[(0., 0.)]
_soft = {}


def lie(x, z):
    """The lawn's height with the creases of its four-metre squares smoothed out, never below the lawn itself."""
    k = (round(x, 2), round(z, 2))
    if k not in _soft:
        near = TRAIL.distance(Point(x, z))
        t = min(1., max(0., (near-3.)/5.))
        _soft[k] = max(G(x, z)-.04, G(x, z)*(1-t)+t*sum(G(x+a, z+b) for a, b in SOFT)/len(SOFT))
    return _soft[k]


def height(x, z):
    r = math.dist((x, z), C)
    y = lie(x, z)+LIFT
    d = TRAIL.distance(Point(x, z))
    y += .13*max(0., 1-max(0., d-2.)/3.)       # rise to the asphalt of the main walk
    flat = max(LEVEL+.115, y) if r < ROUND else LEVEL+.115
    t = min(1., max(0., (r-7.6)/3.4))
    t = t*t*(3-2*t)
    return max(y, flat*(1-t)+y*t)


def pave(x, z):
    """Paving stands a little proud of the bark and the lawn, and meets the trail's asphalt level."""
    return height(x, z)+.012+.05*min(1., max(0., TRAIL.distance(Point(x, z))-2.)/2.)


def normal(x, z, e=.8):
    n = np.array([height(x-e, z)-height(x+e, z), 2*e, height(x, z-e)-height(x, z+e)])
    return n/np.linalg.norm(n)


def cells(shape):
    near = shape.intersection(Point(C).buffer(12.))
    far = shape.difference(Point(C).buffer(12.))
    if not near.is_empty:
        for c in fine_cells(1.)(near):
            c = c.intersection(Point(C).buffer(12.))
            if isinstance(c, Polygon) and c.area > 1e-6:
                yield c
    if not far.is_empty:
        bank = far.intersection(TRAIL.buffer(5.4))
        if not bank.is_empty:
            for c in fine_cells(1.)(bank):
                c = c.intersection(TRAIL.buffer(5.4))
                yield from (g for g in getattr(c, "geoms", [c]) if isinstance(g, Polygon) and g.area > 1e-6)
        far = far.difference(TRAIL.buffer(5.4))
        if not far.is_empty:
            yield from fine_cells(2.)(far)


def along(line):
    axis = LineString(line)

    def uv(x, z):
        s = axis.project(Point(x, z))
        a, b = axis.interpolate(max(0, s-.1)), axis.interpolate(min(axis.length, s+.1))
        o = ((x-a.x)*(b.y-a.y)-(z-a.y)*(b.x-a.x))/max(1e-6, math.dist((a.x, a.y), (b.x, b.y)))
        return s, o
    return uv


def turned(x, z):
    dx, dz = x-C[0], z-C[1]
    return dx*RIGHT[0]+dz*RIGHT[1], dx*DOWN[0]+dz*DOWN[1]


PALE, SLATE, BARK, BANDS, WALL = "eadfcb", "aca6a3", "705341", "fbf2e0", "d9c6aa"
base = Mesh("honor_ground")
bed_edge = beds.boundary
base.drape(beds, height, normal, BARK, MULCH, cells=cells, light=lambda x, z: .72+.28*min(1., bed_edge.distance(Point(x, z))/.7))
base.drape(walk_only, pave, normal, PALE, CONCRETE, uv=along(walk_line), cells=cells)
base.drape(street_only.difference(disc), pave, normal, PALE, CONCRETE, uv=along(street_line), cells=cells)


def foot(x, z):   # the tower's shadow gathers at its walls
    return .80+.20*min(1., max(0., math.dist((x, z), C)-5.)/2.2)


base.drape(disc, pave, normal, SLATE, BRICK, uv=turned, cells=cells, light=foot)
base.drape(wedge, pave, normal, mix(SLATE, "c2ad92", .30), BRICK, uv=turned, cells=cells)

# the paving's own edge, down into bark and lawn
def lip(shape, colour, other):
    for g in getattr(shape, "geoms", [shape]):
        if not isinstance(g, Polygon) or g.area < .2:
            continue
        for ring in [g.exterior]+list(g.interiors):
            pts = list(ring.segmentize(.7).coords)
            for a, b in zip(pts, pts[1:]):
                mid = Point((a[0]+b[0])/2, (a[1]+b[1])/2)
                if other.distance(mid) < .03 or TRAIL.distance(mid) < 2.1:
                    continue
                p, q = (a, b) if ring.is_ccw == (ring is g.exterior) else (b, a)
                base.fan([(q[0], pave(*q)-.3, q[1]), (p[0], pave(*p)-.3, p[1]), (p[0], pave(*p), p[1]), (q[0], pave(*q), q[1])], colour, light=[.7, .7, .9, .9])


lip(walk_only, PALE, unary_union([disc, wedge, street_only])); lip(street_only, PALE, walk); lip(disc, SLATE, unary_union([walk_only, wedge, steps])); lip(wedge, SLATE, unary_union([walk_only, disc, steps]))

# three broad stone steps, each one lower than the last towards the wedge
ledge = Mesh("honor_ledge")
rows = [steps.intersection(Point(C).buffer(ROUND+d1, 48)).difference(Point(C).buffer(ROUND+d0, 48)) for d0, d1 in ((0., .62), (.62, 1.24), (1.24, 4.))]
for n, row in enumerate(rows):
    top = (lambda n: lambda x, z: pave(x, z)+(.13, .085, .04)[n])(n)
    for g in getattr(row, "geoms", [row]):
        if isinstance(g, Polygon) and g.area > .1:
            base.drape(g, top, normal, BANDS if n % 2 == 0 else "e9dabd", STONE, uv=lambda x, z: (math.atan2(z-C[1], x-C[0])*10., 0.), cells=cells)
            ring = list(g.exterior.coords)
            for a, b in zip(ring, ring[1:]):
                p, q = (a, b) if g.exterior.is_ccw else (b, a)
                base.fan([(q[0], top(*q)-.16, q[1]), (p[0], top(*p)-.16, p[1]), (p[0], top(*p), p[1]), (q[0], top(*q), q[1])], "cdb799", light=[.6, .6, .85, .85])

# the pinwheel: flush with the paving, a low kerb where it crosses a bed or the lawn
raised = beds.buffer(-.05)
for line in arms:
    strip = LineString(line).buffer(.17, cap_style="flat")
    flush = strip.intersection(hard.difference(steps)).difference(Point(C).buffer(5.7)).difference(near_trail)
    base.drape(flush, lambda x, z: pave(x, z)+.012, normal, BANDS, PAINT, cells=cells)
    out = LineString(line).difference(hard.buffer(-.02)).difference(TRAIL_BED)
    for g in getattr(out, "geoms", [out]):
        if g.length > .6:
            curb(base, list(g.segmentize(.5).coords), height, BANDS, .34, .15)
# a thin stone edge where bark meets lawn
rim = bed_all.boundary.difference(unary_union([hard.buffer(.3), TRAIL_BED, unary_union([LineString(a) for a in arms]).buffer(.35)]))
from shapely.ops import linemerge
rim = linemerge(rim) if hasattr(rim, "geoms") else rim
for g in getattr(rim, "geoms", [rim]):
    if g.length > 1.5:
        curb(base, list(g.simplify(.02).segmentize(.6).coords), height, "c9b294", .2, .085, .03)

# the wall behind the crescent, a seat for tired riders
walls = Mesh("honor_wall")
back = LineString(crescent_back).segmentize(.45)
curb(base, list(back.coords), height, WALL, .46, .40, .05)
curb(base, list(back.coords), lambda x, z: height(x, z)+.40, BANDS, .56, .075, .028, sink=.0)
curb(walls, list(back.coords), height, WALL, .5, .47, .02)

# --- planting ----------------------------------------------------------------------------------------------------
rnd = random.Random(20251111)
band_lines = unary_union([LineString(a) for a in arms])
soil = beds.difference(band_lines.buffer(.42)).buffer(-.34)
plants = []
drift = [(rnd.uniform(-24, 24), rnd.uniform(-24, 24), k) for k in ("gold", "cone", "susan", "sage", "round", "gold", "cone", "susan", "sage", "gold", "round", "cone", "susan", "gold")]
border = soil.boundary
for x, z in scatter(soil, .80, rnd):
    d = border.distance(Point(x, z))
    r = math.dist((x, z), C)
    if d < .32 and rnd.random() < .86:
        kind = "edge"
    else:
        if rnd.random() < .16:
            continue
        dx, dz = x-C[0]+rnd.gauss(0, 1.4), z-C[1]+rnd.gauss(0, 1.4)
        kind = min(drift, key=lambda q: (q[0]-dx)**2+(q[1]-dz)**2)[2]
        if r < 11.2 and kind in ("gold", "round"):
            kind = "sage"
    plants.append((x, z, kind))
SECT = 6
near = [Mesh(f"honor_garden_{i}") for i in range(SECT)]
far = [Mesh(f"honor_garden_{i}_far") for i in range(SECT)]
FAR = {"edge": (.24, .24, "8fa15a"), "gold": (.36, .72, "d6b56a"), "cone": (.34, .46, "b97f86"), "susan": (.34, .42, "cfa63f"), "sage": (.34, .36, "a4b38b"), "round": (.46, .62, "6f8d42")}
for x, z, kind in plants:
    i = int((math.atan2(z-C[1], x-C[0])/math.tau % 1.)*SECT) % SECT
    m, p = near[i], (x, height(x, z)-.02, z)
    s = .84+.36*rnd.random()
    if kind == "edge":
        grass(m, p, .42*s, rnd.choice(("869c4c", "93a657", "7c9450")), rnd, 6, 1.05, "c3c987", .055)
    elif kind == "gold":
        grass(m, p, 1.08*s, "a3a057", rnd, 9, .74, "eccb82", .066)
    elif kind == "cone":
        perennials(m, p, .72*s, "6f8f3f", rnd.choice(("e39bb0", "d9849f", "eebcc4")), "a5562f", rnd, 4)
    elif kind == "susan":
        perennials(m, p, .64*s, "76923f", rnd.choice(("f2bd3d", "f6cd58")), "6a3b2a", rnd, 4)
    elif kind == "sage":
        mound(m, p, .34*s, .36*s, "9fb089", rnd, 7, 3, ("b9a6d8", "e8dff0"), 5)
    else:
        mound(m, p, .50*s, .62*s, rnd.choice(("6f9440", "5f8640", "7d9d4a")), rnd, 9, 4, ("fff3da", "f3c9c9"), 4)
    w, h, c = FAR[kind]
    blob(far[i], p, w*s*1.1, h*s, c)

# --- lamps: the park's own, a dark mast with a lit bowl on a concrete foot (docs/refs/unity_sign_ref.jpg) -----------
lamps = []
for s, side in ((8.5, 1), (21., 1), (34., 1), (61., 1), (74., 1)):
    q, n = walk_axis.interpolate(s), walk_axis.interpolate(s+.2)
    t = np.array((n.x-q.x, n.y-q.y)); t /= np.linalg.norm(t)
    lamps.append((q.x-t[1]*side*2.35, q.y+t[0]*side*2.35))
axis = LineString(street_line)
for s, side in ((13., 1), (28., -1)):
    q, n = axis.interpolate(s), axis.interpolate(s+.2)
    t = np.array((n.x-q.x, n.y-q.y)); t /= np.linalg.norm(t)
    lamps.append((q.x-t[1]*side*2.2, q.y+t[0]*side*2.2))

if __name__ == "__main__":
    o = (C[0], LEVEL, C[1])
    floor = Mesh("honor_round")
    floor.drape(unary_union([Point(C).buffer(11.4, 24), hard, beds.buffer(.05)]).simplify(.03), lambda x, z: pave(x, z)-.006, normal, PALE, 0, cells=fine_cells(2.))
    print("floor", floor.tris, "ground", base.tris, "garden", [m.tris for m in near], "far", [m.tris for m in far], "plants", len(plants))
    write(ROOT/"game/assets/v3/unity/honor_plaza.glb", [base.out(o)]+[m.out(o) for m in near+far]+[floor.solid(o), walls.solid(o)])
    keep = unary_union([bed_all, hard, street.buffer(1.4), walk.buffer(1.)]).buffer(1.2).simplify(.6)
    keep = max(getattr(keep, "geoms", [keep]), key=lambda g: g.area)
    # the floor's height on a 1 m lattice, in centimeters: people the game sets down stand on the paving, not in it (honor_plaza.gd)
    from shapely.prepared import prep
    stand = unary_union([Point(C).buffer(11.4, 24), hard, beds]).buffer(.3).difference(TRAIL.buffer(2.2)); inside = prep(stand)
    fx, fz = (math.floor(v) for v in stand.bounds[:2]); wide, deep = math.ceil(stand.bounds[2])-fx+1, math.ceil(stand.bounds[3])-fz+1
    lattice = [round(100*(pave(fx+i, fz+j)-.006)) if inside.contains(Point(fx+i, fz+j)) else 0 for j in range(deep) for i in range(wide)]
    json.dump({"floor": {"x": fx, "z": fz, "wide": wide, "deep": deep, "cm": lattice},
               "lamps": [[round(v, 2) for v in p] for p in lamps], "keep": [[round(v, 1) for v in p] for p in keep.exterior.coords[:-1]],
               "trees": [[round(v, 2) for v in at(*p)] for p in ((275, 775), (300, 860), (395, 905), (520, 945), (285, 940))]},
              open(ROOT/"game/assets/v3/unity/honor_plaza.json", "w"))
    from PIL import Image, ImageDraw
    im = Image.new("RGB", (1200, 1100), "#c9cf9c"); d = ImageDraw.Draw(im)
    f = lambda p: (600+(p[0]-C[0])*14, 420+(p[1]-C[1])*10)
    for shape, c in ((beds, "#8a6550"), (walk_only, "#ece0cb"), (street_only, "#ece0cb"), (wedge, "#b9b2ab"), (disc, "#b9b2ab"), (steps, "#fff"), (TRAIL.buffer(2), "#666")):
        for g in getattr(shape, "geoms", [shape]):
            if isinstance(g, Polygon):
                d.polygon([f(p) for p in g.exterior.coords], fill=c)
    for a in arms: d.line([f(p) for p in a], fill="#fffbe8", width=4)
    for p in lamps: d.ellipse([f(p)[0]-5, f(p)[1]-5, f(p)[0]+5, f(p)[1]+5], fill="#222")
    d.line([f(p) for p in keep.exterior.coords], fill="#d33")
    im.save("/tmp/claude-1000/plan.png")
