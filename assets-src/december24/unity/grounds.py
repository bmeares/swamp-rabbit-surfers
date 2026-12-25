"""The other paved places of Unity Park (December 2026 round): both landings of the Auro Bridge and the picnic shelters' floors,
walks and planting. All in map metres on the game's own terrain (heights.json).

Auro Bridge, after the drone pictures of 2025-11-01 (looking only): on the park's side the walk widens into a round concrete
landing, with a fan of curved steps on its north-west side; on the tower's side the walk forks in soft curves, and grey stones
lie under the bridge's end. The game's lawn is level there, so the steps are three broad low ones.

    python3 assets-src/december24/unity/grounds.py     -> game/assets/v3/unity/unity_grounds.glb, unity_grounds.json
"""
import json, math, random
import numpy as np
from shapely import Polygon
from shapely.geometry import LineString, Point, MultiPolygon
from shapely.ops import unary_union
from kit import *

W = json.load(open(ROOT/"game/data/world.json"))
T = [LineString([p[:2] for p in t]) if len(t) > 1 else None for t in W["trail"]]
AURO, AX, HALF = np.array((-1033.9, -644.9)), None, 25.5
AX = np.array((math.sin(math.radians(61.2)), -math.cos(math.radians(61.2))))      # towards the park side (north-east)
SIDE = np.array((-AX[1], AX[0]))
PALE, BANDS, BARK, STONE_GREY = "eadfcb", "fbf2e0", "705341", "b9b1a6"
G = {k: Ground(k) for k in ("auro", "shelters", "west", "spinx")}
O = {"auro": (-1033.9, 6.5, -644.9), "shelters": (-997., 6.13, -700.), "west": (-1156., 4.9, -727.), "spinx": (-1162.6, 5.6, -786.1)}


def smooth(a, b, x):
    t = min(1., max(0., (x-a)/(b-a)))
    return t*t*(3-2*t)


def lift(x, z):
    """How high the game draws a trail over the terrain (world_builder._deck_end_lift): .2 m, easing to nothing at a deck's end."""
    d = np.array((x, z))-AURO
    over, lat = abs(d@AX)-HALF, abs(d@SIDE)
    if -4.6 <= over < 10. and lat < 5.:
        w = 1-smooth(3.2, 5., lat)
        return .2+(.2*smooth(0, 1, max(over, 0)/10.)-.2)*w
    return .2


def parts(g):
    return [q for q in getattr(g, "geoms", [g]) if isinstance(q, Polygon) and q.area > .02]


def flat_normal(h):
    def n(x, z, e=.8):
        v = np.array([h(x-e, z)-h(x+e, z), 2*e, h(x, z-e)-h(x, z+e)])
        return v/np.linalg.norm(v)
    return n


def at(a, b):       # along the bridge, across it
    return tuple(AURO+AX*a+SIDE*b)


def ease(shape, r_in, r_out):     # round the inner corners by r_in and the outer ones by r_out
    return shape.buffer(r_in, 24).buffer(-r_in-r_out, 24).buffer(r_out, 24)


meshes, solids, plan = [], [], {"lamps": [], "shelters": [], "trees": [], "seats": [], "keep": []}

# ---- Auro Bridge ----------------------------------------------------------------------------------------------------
g = G["auro"]
near_trail = unary_union([T[i] for i in (11, 12, 18, 19, 20)])


FIT = json.load(open(Path(__file__).with_name("trail_fit.json")))     # trail_fit.py: where the real ribbon came through


def fit(name, x, z):
    """A gentle swell over those places."""
    return max([n*(1-smooth(.5, 2.4, math.dist((x, z), (a, b)))) for a, b, n in FIT.get(name, ()) if abs(a-x) < 2.4 and abs(b-z) < 2.4], default=0.)


def deck_h(x, z):
    return g(x, z)+max(lift(x, z), .046)+.035+fit("auro_ne", x, z)      # the trail's ribbon keeps .046 at a deck's end, its junctions 2 cm more


land = Mesh("auro_landings")
nrm = flat_normal(deck_h)
start = at(HALF+.02, 0)
gate = Polygon([at(HALF+.02, -60), at(HALF+60, -60), at(HALF+60, 60), at(HALF+.02, 60)])
centre = at(HALF+6.6, -2.2)
R = 7.4
arms = unary_union([LineString([p for p in l.coords]).intersection(Point(centre).buffer(13.5)).buffer(2.45, cap_style="flat") for l in (T[18], T[20])])
disc = Point(centre).buffer(R, 64)
# the last metres at the deck are as wide as the bridge
throat = Polygon([at(HALF, -2.5), at(HALF+5, -4.5), at(HALF+5, 4.5), at(HALF, 2.5)])
round_ = ease(unary_union([disc, throat, arms]), 2.4, .4).intersection(gate)
round_ = round_.difference(unary_union([T[11].buffer(1.93), T[19].buffer(1.93)]))
round_ = max(parts(round_), key=lambda q: q.area)
# steps: a fan that opens away from the deck on the north-west side
north = np.array(at(0, -1))-np.array(at(0, 0))
fan = []
for k in range(3):
    c = np.array(centre)+north*(.95*(k+1))*1.0-AX*(.18*(k+1))
    fan.append(Point(*c).buffer(R+.12*(k+1), 64))
half_plane = Polygon([at(HALF+1.6, -40), at(HALF+40, -40), at(HALF+40, -2.2), at(HALF+9, -4.), at(HALF+1.6, -3.2)])
trail_clear = near_trail.buffer(2.75)
steps, inner = [], round_
for f in fan:
    s = f.difference(inner).intersection(half_plane).difference(trail_clear.difference(disc))
    s = max(parts(s), key=lambda q: q.area)
    steps.append(s); inner = unary_union([inner, s])


def ring_uv(x, z):
    return math.atan2(z-centre[1], x-centre[0])*R, math.dist((x, z), centre)


def bay_uv(x, z):       # straight joints, square to the bridge
    d = np.array((x, z))-np.array(centre)
    return float(d@AX)+1.2, float(d@SIDE)


def rim(m, shape, h, colour, wide=.26, up=.012, skip=None):
    """A pale band along the edge, level with the floor, and a lip down into the lawn."""
    band = shape.difference(shape.buffer(-wide)) if wide else Polygon()
    if skip is not None:
        band = band.difference(skip)
    for q in parts(band):
        m.drape(q, lambda x, z: h(x, z)+up, flat_normal(h), colour, PAINT, cells=fine_cells(2.))
    for q in parts(shape):
        ring = list(q.exterior.segmentize(.6).coords)
        for a, b in zip(ring, ring[1:]):
            p, r = (a, b) if q.exterior.is_ccw else (b, a)
            m.fan([(r[0], h(*r)-.45, r[1]), (p[0], h(*p)-.45, p[1]), (p[0], h(*p)+up*.5, p[1]), (r[0], h(*r)+up*.5, r[1])], colour, light=[.55, .55, .84, .84])


road_ends = unary_union([LineString(l.coords).difference(Point(centre).buffer(13.1)).buffer(3.2, cap_style="flat") for l in (T[18], T[20])])
land.drape(round_, deck_h, nrm, PALE, CONCRETE, uv=bay_uv, cells=fine_cells(1.))
rim(land, round_, deck_h, BANDS, skip=unary_union([road_ends.buffer(.05), Polygon([at(HALF-1, -4), at(HALF+.35, -4), at(HALF+.35, 4), at(HALF-1, 4)])]))
for q, r in ((R*.62, .16), (R*.30, .13)):          # two quiet rings in the floor
    ring = Point(centre).buffer(q, 48).difference(Point(centre).buffer(q-r, 48))
    land.drape(ring, lambda x, z: deck_h(x, z)+.010, nrm, mix(PALE, "b9a68c", .55), PAINT, cells=fine_cells(2.))
for k, s in enumerate(steps):
    h = (lambda k: lambda x, z: g(x, z)+max(.045, .235-.065*(k+1)))(k)
    land.drape(s, h, flat_normal(h), "f1e7d3" if k % 2 == 0 else "e6d9c0", STONE, uv=ring_uv, cells=fine_cells(1.))
    edge = s.difference(s.buffer(-.14))
    rim(land, s, h, BANDS if k % 2 == 0 else "f3e7cf", wide=.14)

# tower side: the walk leaves the deck, bends and runs on; every corner soft
sw = -HALF-.02
line12 = LineString([at(sw, 0)]+[p for p in T[12].coords if (np.array(p)-AURO)@AX < sw-.3])
bend = LineString(spline(list(line12.intersection(Point(at(sw, 0)).buffer(22.)).coords)[:6], .5))
gate2 = Polygon([at(sw, -60), at(sw-60, -60), at(sw-60, 60), at(sw, 60)])
cut = Point(at(sw, 0)).buffer(17.5, 64)
yard = unary_union([bend.buffer(2.5, 16, cap_style="flat"), T[12].buffer(3.05, cap_style="flat", join_style="mitre"),
                    Polygon([at(sw, -2.6), at(sw-5, -3.), at(sw-5, 3.), at(sw, 2.6)])])
# (rounded with a piece to spare past the deck's end, then cut square there: the trail's grass shoulder showed at the corners)
yard = yard.union(Polygon([at(sw+4, -3.2), at(sw-5, -3.2), at(sw-5, 3.2), at(sw+4, 3.2)]))
yard = ease(yard.intersection(Polygon([at(sw+4, -60), at(sw-60, -60), at(sw-60, 60), at(sw+4, 60)])), 5., 1.1).intersection(cut).intersection(gate2)
grass_edge = unary_union([Point(p).buffer(.34) for p in FIT.get("auro_sw_grass", ())])
yard = max(parts(unary_union([yard, grass_edge]).buffer(1.5, 24).buffer(-2.1, 24).buffer(.6, 24).intersection(gate2)), key=lambda q: q.area)
axis = bend


def yard_uv(x, z):
    s = axis.project(Point(x, z)); q = axis.interpolate(s)
    return s, math.dist((x, z), (q.x, q.y))


land.drape(yard, deck_h, nrm, PALE, CONCRETE, uv=yard_uv, cells=fine_cells(1.))
rim(land, yard, deck_h, BANDS, skip=unary_union([Polygon([at(sw+1, -4), at(sw-.35, -4), at(sw-.35, 4), at(sw+1, 4)]), T[12].difference(cut.buffer(-.5)).buffer(3.4)]))


# stones under the bridge ends and at the feet of the towers
def stone(m, p, r, rnd, colour):
    x, y, z = p
    a0, sx, sz, h = rnd.random()*6.28, r*(.85+.4*rnd.random()), r*(.7+.3*rnd.random()), r*(.55+.25*rnd.random())
    lump = [1+.13*math.sin(2*a+a0)+.09*math.sin(3*a+2.3*a0) for a in np.arange(8)*math.tau/8]
    ca, sa = math.cos(a0), math.sin(a0)
    rows = []
    for t, l in ((-.5, .9), (.15, 1.), (.75, .80), (1.2, .42), (math.pi/2, 0.)):
        rows.append([(x+ca*u-sa*v, y+h*math.sin(t), z+sa*u+ca*v) for i, a in enumerate(-np.arange(8)*math.tau/8)
                     for u, v in ((sx*lump[i]*math.cos(t)*math.cos(a)*(l if t < 1.5 else 0), sz*lump[i]*math.cos(t)*math.sin(a)*(l if t < 1.5 else 0)),)])
    m.grid(rows, colour, light=lambda i, j: (.62, .86, 1., 1.06, 1.08)[i], closed=True)


rnd = random.Random(61)
rocks = Mesh("auro_stones")
srt = T[17].buffer(2.7)
bank = [Polygon([at(-HALF-.4, -3.6), at(-HALF+11, -4.6), at(-HALF+11, 4.6), at(-HALF-.4, 3.6)]), Polygon([at(HALF+.2, -3.4), at(HALF-9, -4.4), at(HALF-9, 4.4), at(HALF+.2, 3.4)])]
for b in bank:
    zone = b.difference(srt)
    for x, z in scatter(zone, .78, rnd):
        d = np.array((x, z))-AURO
        r = .34+.34*rnd.random()
        top = 6.13+(7.72-6.13)*(1-(d@AX+HALF)/(2*HALF))-.75      # stay under the deck
        y = g(x, z)
        if y+r*.5 > top and abs(d@SIDE) < 2.6:
            continue
        if abs(d@AX) > HALF-.3 and abs(d@SIDE) < 2.8:
            continue
        stone(rocks, (x, y+r*.10, z), r, rnd, rnd.choice(("b9b1a6", "c8bdab", "a79f97", "bfb09b")))

# beds beside the landings
beds = Mesh("auro_beds"); beds_far = Mesh("auro_beds_far")


def bed(m, f, shape, h, rnd, kinds, gap=.8, tree=None):
    for q in parts(shape):
        e = q.boundary
        m.drape(q, lambda x, z: h(x, z)+.05, flat_normal(h), BARK, MULCH, cells=terrain_cells, light=lambda x, z: .74+.26*min(1, e.distance(Point(x, z))/.6))
        curb(m, list(q.exterior.segmentize(.6).coords)[:-1], h, "d9c6aa", .2, .13, .035, closed=True)
        for x, z in scatter(q.buffer(-.36), gap, rnd):
            p, k, s = (x, h(x, z)+.03, z), rnd.choice(kinds), .84+.36*rnd.random()
            if tree and math.dist(tree, (x, z)) < .5:
                continue
            if k == "edge": grass(m, p, .34*s, rnd.choice(("869c4c", "93a657")), rnd, 6, 1., "c3c987", .06); c = (.26, .26, "8fa15a")
            elif k == "gold": grass(m, p, 1.0*s, "a3a057", rnd, 9, .74, "eccb82", .066); c = (.36, .72, "d6b56a")
            elif k == "cone": perennials(m, p, .58*s, "6f8f3f", rnd.choice(("e39bb0", "eebcc4")), "a5562f", rnd, 4); c = (.34, .46, "b97f86")
            elif k == "susan": perennials(m, p, .50*s, "76923f", rnd.choice(("f2bd3d", "f6cd58")), "6a3b2a", rnd, 4); c = (.34, .42, "cfa63f")
            else: mound(m, p, .46*s, .56*s, rnd.choice(("6f9440", "5f8640")), rnd, 9, 4, ("fff3da", "f3c9c9"), 4); c = (.44, .56, "6f8d42")
            blob(f, p, c[0]*s*1.1, c[1]*s, c[2])


ALL = ("gold", "gold", "cone", "susan", "round", "edge")
paved = unary_union([round_, yard]+steps)
trails = unary_union([t for t in T if t is not None and t.distance(Point(*AURO)) < 90]).buffer(2.95)
for spot, rx, turn in ((at(HALF+4.6, 9.6), 2.2, 0), (at(-HALF-3.2, -6.0), 2.0, 0), (at(-HALF-2.4, 6.4), 1.7, 0)):
    s = Polygon([(spot[0]+rx*1.45*math.cos(t)*AX[0]-rx*.78*math.sin(t)*AX[1], spot[1]+rx*1.45*math.cos(t)*AX[1]+rx*.78*math.sin(t)*AX[0]) for t in np.arange(28)*math.tau/28])
    s = s.difference(unary_union([paved.buffer(.25), trails, T[17].buffer(3.)])).buffer(-.3).buffer(.3)
    print("bed", [round(q.area, 1) for q in parts(s)])
    bed(beds, beds_far, s, g, rnd, ALL)
o = O["auro"]
meshes += [land.out(o), rocks.out(o), beds.out(o), beds_far.out(o)]
floor_ = Mesh("auro_floor")
hull = unary_union([round_, yard])
floor_.drape(hull, lambda x, z: deck_h(x, z)-.004, nrm, PALE, 0, cells=fine_cells(2.))
for k, s in enumerate(steps):
    floor_.drape(s, lambda x, z, k=k: g(x, z)+max(.045, .235-.065*(k+1)), nrm, PALE, 0, cells=fine_cells(2.))
solids.append(floor_.solid(o))
for p in (at(HALF+4.2, 5.6), at(-HALF-3.4, 4.6), (-1003.6, -671.6)):
    plan["lamps"].append(p)
print("auro: landings", land.tris, "stones", rocks.tris, "beds", beds.tris, beds_far.tris)

# ---- Spinx Bridge: a small round landing where each end meets the trails (it was a patch with hard corners) ----------------
SP, SX, SH = np.array((-1162.6, -786.1)), np.array((math.sin(math.radians(40.4)), -math.cos(math.radians(40.4)))), 17.
SS = np.array((-SX[1], SX[0])); gs = G["spinx"]


def spinx_h(x, z):
    d = np.array((x, z))-SP
    over, lat = abs(d@SX)-SH, abs(d@SS)
    l = .2
    if -4.6 <= over < 10. and lat < 5.:
        l = .2+(.2*smooth(0, 1, max(over, 0)/10.)-.2)*(1-smooth(3.2, 5., lat))
    return gs(x, z)+max(l, .046)+.04+fit("spinx", x, z)


spinx_keep = []
sp = Mesh("spinx_landings"); sp_floor = Mesh("spinx_floor")
at2 = lambda a, b: tuple(SP+SX*a+SS*b)
for sign, lines in ((1, (T[11], T[24])), (-1, (T[7], T[10]))):
    mid = Point(at2(sign*(SH+4.6), 0))
    # the bank's trail passes right at the deck's end: the landing reaches round both corners of the deck, as wide as the trail
    side = Polygon([at2(sign*(SH-3.2), -30), at2(sign*(SH+30), -30), at2(sign*(SH+30), 30), at2(sign*(SH-3.2), 30)])
    side = side.difference(Polygon([at2(sign*(SH-9), -2.12), at2(sign*(SH+.02), -2.12), at2(sign*(SH+.02), 2.12), at2(sign*(SH-9), 2.12)]))
    strips = unary_union([l.intersection(mid.buffer(7.6)).buffer(2.4, cap_style="flat") for l in lines])
    s = unary_union([mid.buffer(4.7, 48), strips, Polygon([at2(sign*SH, -1.9), at2(sign*(SH+4), -4), at2(sign*(SH+4), 4), at2(sign*SH, 1.9)])])
    s = max(parts(ease(s.intersection(side), 3., .5).intersection(side)), key=lambda q: q.area)
    # where the trails go on, the edge is only a joint in the asphalt, not a pale band
    onward = unary_union([l.difference(mid.buffer(7.)).buffer(3.1, cap_style="flat") for l in lines]+[Polygon([at2(sign*(SH-1), -4), at2(sign*(SH+.35), -4), at2(sign*(SH+.35), 4), at2(sign*(SH-1), 4)])])
    c0 = np.array((mid.x, mid.y))
    uv = lambda x, z: (float((np.array((x, z))-c0)@SX)+1.2, float((np.array((x, z))-c0)@SS))
    sp.drape(s, spinx_h, flat_normal(spinx_h), PALE, CONCRETE, uv=uv, cells=fine_cells(1.))
    ring = mid.buffer(3., 48).difference(mid.buffer(2.85, 48))
    sp.drape(ring, lambda x, z: spinx_h(x, z)+.01, flat_normal(spinx_h), mix(PALE, "b9a68c", .55), PAINT, cells=fine_cells(2.))
    rim(sp, s, spinx_h, BANDS, skip=onward)
    sp_floor.drape(s, lambda x, z: spinx_h(x, z)-.004, flat_normal(spinx_h), PALE, 0, cells=fine_cells(2.))
    spinx_keep.append(s)
meshes.append(sp.out(O["spinx"])); solids.append(sp_floor.solid(O["spinx"]))
print("spinx", sp.tris)

# ---- picnic shelters ----------------------------------------------------------------------------------------------
walk_l = LineString([(-977.7, -741), (-984., -723.), (-993.6, -693.6), (-997.2, -683.)])     # left edge of the walk from the splash pad


def shelter(area, m, f, centre, along, to, rnd, bends=None):
    """along: which way its long side runs; to: where its walk ends (on the edge of a path)."""
    h0 = max(G[area](centre[0]+a, centre[1]+b) for a in (-4, 0, 4) for b in (-5, 0, 5))
    gr = G[area]
    c = np.array(centre); u = np.array(along)/np.linalg.norm(along); v = np.array((-u[1], u[0]))
    if (np.array(to)-c)@v < 0: v = -v
    # model frame: +Z along the long side, +X the low side; the low side looks at the lawn, the high one at the walk
    yaw = math.atan2(-v[0], -v[1])-math.pi/2           # -X of the model points to v
    pad = Polygon([tuple(c+u*a+v*b) for a, b in ((5.6, 3.6), (-5.6, 3.6), (-5.6, -3.6), (5.6, -3.6))])
    top = lambda x, z: gr(x, z)+(h0+.09-gr(x, z))*(1-smooth(0., 2.2, pad.distance(Point(x, z))))+.0
    top2 = lambda x, z: max(gr(x, z)+.07, top(x, z))
    away = float((np.array(to)-c)@v)
    slide = float((np.array(to)-c)@u)
    if bends is None:
        apron = Polygon([tuple(c+u*a+v*b) for a, b in ((4.4, 3.5), (-4.4, 3.5), (-4.9, away+.24), (4.9, away+.24))])
    else:
        apron = LineString(spline([tuple(c+v*3.4)]+bends+[to], .5)).buffer(1.5, 16, cap_style="flat").union(Polygon([tuple(c+u*a+v*b) for a, b in ((2.8, 3.5), (-2.8, 3.5), (-1.5, 5.), (1.5, 5.))]))
        apron = ease(apron, .8, .1)
    apron = apron.difference(pad)
    for q in parts(apron):
        walks[area].drape(q, lambda x, z: top2(x, z)-.004, flat_normal(top2), PALE, 0, cells=fine_cells(2.))
        m.drape(q, top2, flat_normal(top2), PALE, CONCRETE, uv=lambda x, z: (float((np.array((x, z))-c)@v), float((np.array((x, z))-c)@u)), cells=fine_cells(1.))
        rim(m, q, top2, PALE, 0.)
    # planting at both ends and along the low side
    for s in (1, -1):
        b = Polygon([tuple(c+u*(s*(7.0+1.05*math.sin(t)))+v*(-.2+2.9*math.cos(t))) for t in np.arange(24)*math.tau/24])
        b = b.difference(unary_union([pad.buffer(.35), apron.buffer(.3)])).difference(walk_l.buffer(.5)).buffer(-.25).buffer(.25)
        bed(m, f, b, gr, rnd, ("round", "gold", "cone", "susan", "edge"), .86)
    plan["shelters"].append([round(c[0], 2), round(h0-.03, 3), round(c[1], 2), round(yaw, 4)])
    plan["keep"].append([[round(q, 1) for q in p] for p in unary_union([pad, apron]).buffer(2.4).simplify(.5).exterior.coords[:-1]])


walks = {"shelters": Mesh("shelter_floor"), "west": Mesh("west_floor")}
sh, sh_far = Mesh("shelter_grounds"), Mesh("shelter_grounds_far")
rnd = random.Random(8)
WALK = np.array((-9.6, 29.4))/np.linalg.norm((-9.6, 29.4))
for z in (-711.2, -692.2):
    s = (z+723.)/29.4
    e = np.array((-984.-9.6*s, z))
    n = np.array((-WALK[1], WALK[0])); n = n if n[0] < 0 else -n
    shelter("shelters", sh, sh_far, tuple(e+n*5.4), tuple(WALK), tuple(e+n*.02), rnd)
meshes += [sh.out(O["shelters"]), sh_far.out(O["shelters"])]
we, we_far = Mesh("west_grounds"), Mesh("west_grounds_far")
d = np.array((-1155.9+1142.1, -738.9+726.2)); d /= np.linalg.norm(d)
n = np.array((-d[1], d[0])); n = n if n[1] > 0 else -n
foot = np.array((-1149.0, -732.55))
shelter("west", we, we_far, tuple(foot+n*9.6), tuple(d), tuple(foot+n*2.02), rnd, bends=[tuple(foot+n*4.4)])
meshes += [we.out(O["west"]), we_far.out(O["west"])]
solids += [walks["shelters"].solid(O["shelters"]), walks["west"].solid(O["west"])]
print("shelters", sh.tris, sh_far.tris, "west", we.tris, we_far.tris)

# ---- the walk around the playground ended three metres short of the plaza's walk (market/unity_walk.res): the missing piece, in
# that mesh's own frame, colours and surface kind (uv.y 6 = its tiles), so unity_grounds.gd gives it the same material
join = Mesh("play_walk_join")
rows = []
TOP = [(32.10, 11.02, -.690), (32.75, 11.52, -.728), (33.55, 11.50, -.700), (34.40, 11.40, -.655), (35.31, 11.33, -.609)]
LOW = [(34.25, 15.02, -1.052), (34.25, 14.62, -1.018), (34.62, 14.54, -1.004), (35.10, 14.50, -.985), (35.73, 14.47, -.953)]
for a, b in zip(TOP, LOW):
    a, b = np.array(a), np.array(b); d = (b-a)/np.linalg.norm(b-a)
    rows.append([(p[0], p[2]+.014, p[1]) for p in (a-d*.215, a, a+(b-a)*.25, a+(b-a)*.5, a+(b-a)*.75, b, b+d*.215)])
join.grid([r[:2] for r in rows], "7b301b", 0, uv=lambda i, j: (0., 6.))
join.grid([r[1:6] for r in rows], "cba66b", 0, uv=lambda i, j: (0., 6.))
join.grid([r[5:] for r in rows], "7b301b", 0, uv=lambda i, j: (0., 6.))
n = np.array(join.nrm)
if n[:, 1].mean() < 0:
    join.nrm = [tuple(-q) for q in n]; join.idx = [v for i in range(0, len(join.idx), 3) for v in (join.idx[i], join.idx[i+2], join.idx[i+1])]
meshes.append(join.out())

if __name__ == "__main__":
    # every mesh keeps its own origin as the node's place
    where = {"auro": O["auro"], "shelter": O["shelters"], "west": O["west"], "spinx": O["spinx"], "play": (0, 0, 0)}
    for m in meshes+solids:
        m["translation"] = next(v for k, v in where.items() if m["name"].startswith(k))
    write(ROOT/"game/assets/v3/unity/unity_grounds.glb", meshes+solids)
    plan["lamps"] = [[round(float(v), 2) for v in p] for p in plan["lamps"]]
    keep = unary_union([hull]+steps+spinx_keep).buffer(1.6).simplify(.5)
    plan["keep"] += [[[round(q, 1) for q in p] for p in k.exterior.coords[:-1]] for k in parts(keep)]
    json.dump(plan, open(ROOT/"game/assets/v3/unity/unity_grounds.json", "w"))
    from PIL import Image, ImageDraw
    im = Image.new("RGB", (1500, 900), "#c9cf9c"); dr = ImageDraw.Draw(im)
    for (cx, cz), ox in ((at(HALF+6, 0), 375), (at(-HALF-6, 0), 1125)):
        f = lambda p: (ox+(p[0]-cx)*24, 450+(p[1]-cz)*24)
        clip = Point(cx, cz).buffer(15)
        for t in T:
            if t is not None and t.distance(Point(cx, cz)) < 15:
                for q in parts(t.buffer(2.).intersection(clip)): dr.polygon([f(p) for p in q.exterior.coords], fill="#777")
        for s, c in [(round_, "#ece0cb"), (yard, "#ece0cb")]+[(s, "#fff" if i % 2 else "#d8c9ae") for i, s in enumerate(steps)]:
            for q in parts(s.intersection(clip)): dr.polygon([f(p) for p in q.exterior.coords], fill=c)
        dr.line([f(at(-HALF, -2.4)), f(at(HALF, -2.4))], fill="#833"); dr.line([f(at(-HALF, 2.4)), f(at(HALF, 2.4))], fill="#833")
    im.save("/tmp/claude-1000/plan2.png")
