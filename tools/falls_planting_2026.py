#!/usr/bin/env python3
"""What grows in Falls Park on its new ground (December 2026): game/data/falls_landscape.json.

    python3 tools/falls_planting_2026.py            plans the park, checks every plant and prints the numbers
    python3 tools/falls_planting_2026.py --write    the same, and writes the file; then bake the low flowers:
    godot --headless --path game -s ../tools/bake_river_garden.gd -- --write

Run both again after the ground, the paths or the bridge have changed. The same input gives the same park.

The rules: nothing in water, on stones, paths, steps, terrace, plaza or walls; nothing that floats on a slope; no crown within
1.5 m of the bridge's deck, cables and masts, and none at head height over a walk. The falls, the big rocks and the pool stay in
sight from the bridge, the brick overlook, the trail, the terrace, the plaza and the title picture: class Sights looks from all of
them and turns away every tree and shrub that hides more than a sliver.

The west side has the trees that really stand there, from the City's tree survey (data/geo/tree_inventory.geojson: its species in
TREES below, as near to its place as the rules allow). The survey leaves out the wooded east slope; that follows Bennett's photos.
Everything is planned in the falls' own frame (+x west, +z upriver, metres) and written in world metres.
"""
import json, math, random, struct, sys
from pathlib import Path
import numpy as np
from scipy.ndimage import distance_transform_edt, map_coordinates, maximum_filter, minimum_filter
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True; sys.path.insert(0, str(ROOT / "assets-src/landmarks"))
import falls_2026 as FP, liberty_2026 as LB            # the park's and the bridge's own numbers

OUT = ROOT / "game/data/falls_landscape.json"
MOST = dict(trees=60, shrubs=180, ground=800)          # what the Steam Deck draws without trouble
OY = FP.OY
DECK = np.polyfit(np.linspace(-1, 1, 9), [LB.deck_y(a) for a in np.linspace(-1, 1, 9)], 2)
def deck_y(a): return np.polyval(DECK, a)              # LB.deck_y for whole arrays

# ---------------------------------------------------------------- the plants
# metres at scale 1. foot: radius of what touches the ground, sink: how deep that goes, wide / high: the whole plant. The game sizes
# trees .85 to 1.15, shrubs .8 to 1.2 and ground plants .8 to 1.25, turned at random.
LOW = dict(
    shrub_round=dict(foot=.40, sink=.10, wide=.87, high=1.1), shrub_flowering=dict(foot=.70, sink=.12, wide=1.23, high=1.6),
    fern_cluster=dict(foot=.35, sink=.17, wide=.80, high=.64), grass_cluster_1=dict(foot=.70, sink=.11, wide=.80, high=.28), grass_cluster_2=dict(foot=1.0, sink=.11, wide=1.15, high=.41),
    grass_cluster_3=dict(foot=.85, sink=.11, wide=1.0, high=.31), wildflowers_black_eyed_susan=dict(foot=.65, sink=.11, wide=.80, high=.71), wildflowers_coneflower=dict(foot=.65, sink=.11, wide=.80, high=.82),
    river_cane=dict(foot=.60, sink=.02, wide=.80, high=2.3))
SHRUB, GROUND = 1.2, 1.25                              # largest scale
TRUNK = dict(willow_oak=(.27, .47, .61), red_maple=(.28, .38, .5), dogwood=(.24, .39, .6), crepe_myrtle=(.17, .21, .3), river_birch=(.28, .3, .35), southern_magnolia=(.21, .36, .5), loblolly_pine=(.25, .35, .5))
AGES = ("young", "medium", "mature")

# species, age, wanted x and z, how far it may move, what stands there in reality. First come, first served. "group": its neighbours
# may grow into it. "frame": one of the few small trees at the edge of the view; it may hide a little from the trail right beside it.
TREES = """
# --- the west side: the City's tree survey
willow_oak         mature  54.5  -1.6  4   London planetree by the terrace, 18-24 in
river_birch        mature  50.2  -5.6  4   tulip tree
willow_oak         medium  53.8 -10.5  4   American sycamore
southern_magnolia  young   46.0 -13.0  4   southern magnolia
river_birch        mature  54.9 -24.5  4   group: tulip trees, five of them close together
river_birch        medium  51.6 -20.5  5   group: tulip tree
willow_oak         mature  42.4 -26.0  4   tulip tree beside the lower path
dogwood            medium  35.4 -20.2  4   Kousa dogwood
dogwood            medium  47.0 -33.4  5   Kousa dogwood
dogwood            young   37.4 -31.0  4   Japanese maple
river_birch        medium  27.4 -13.6  4   river birch
willow_oak         mature  17.6 -27.0  5   red mulberry and blackgum, the lawn's one big shade
crepe_myrtle       medium  21.0 -14.6  4   river birch
dogwood            young   16.5 -36.5  4   Japanese maple
river_birch        mature  34.4  36.4  4   group: tulip tree above the trail
river_birch        mature  39.2  27.0  4   group: tulip tree
dogwood            young   19.0   0.0  3   frame: eastern redbud between trail and pool
# --- the plaza, the old mill wall and the bridge's east end
red_maple          young  -40.4  44.2  4   group: red maple
dogwood            young  -37.8  48.4  4   group: these two stand light green behind the old wall (photo V04)
dogwood            medium -51.4  27.0  3   on the round lawn
red_maple          young  -50.0   9.2  4   red maple, 12-18 in
crepe_myrtle       medium -57.0   9.6  4   red maple
willow_oak         young  -33.4  69.0  4   linden
# --- the wooded east slope (photos V01, V05, V06): slender ones by the water, broad ones uphill, small ones under the bridge's level
river_birch        young  -21.4 -14.5  4   group
river_birch        medium -20.6 -20.0  4   group
river_birch        young  -21.6 -26.5  4   group
river_birch        mature -21.0 -33.0  4   group
river_birch        medium -27.5 -35.5  4   group
red_maple          young  -31.0  -7.5  4   group
dogwood            medium -36.0  -3.6  4   group
dogwood            medium -41.0  -1.4  4   group
red_maple          young  -42.6  -8.0  4   group
southern_magnolia  medium -36.4 -12.0  5   group
red_maple          medium -41.4 -15.6  5   group
dogwood            medium -33.4 -17.8  5   group
willow_oak         medium -38.0 -21.8  5   group
southern_magnolia  young  -30.6 -28.4  5   group
red_maple          medium -34.6 -29.4  5   group
loblolly_pine      medium -43.4 -22.6  5   group
willow_oak         medium -43.6 -29.8  5   group
dogwood            medium -39.4 -34.4  5   group
river_birch        mature -50.6 -29.6  5   group
river_birch        medium -56.8 -33.6  5   group
southern_magnolia  young  -48.4 -35.4  5   group
dogwood            young  -24.6 -30.0  5   group
dogwood            young  -27.6 -12.6  5   group
"""

# where shrubs and ground plants go: x from, to, z from, to, how many, what (kind:share), how close the clumps sit
SHRUBS = (
    ("east slope", -46, -18, -39, 6, 76, "shrub_round:3 shrub_flowering:1", 3.4),
    ("behind the lodge", -61, -46, -39, -25, 12, "shrub_round:3 shrub_flowering:1", 4.0),
    ("below the plaza", -47, -33, 4, 44, 14, "shrub_round:1", 2.6),
    ("along the falls", 11, 30, -3, 40, 24, "shrub_round:1", 2.8),
    ("under the terrace", 37, 57, -14, 18, 22, "shrub_round:4 shrub_flowering:1", 4.0),
    ("the lawn's upper rim", 9, 36, -17, -8, 10, "shrub_round:1", 4.2),
    ("lower path", 34, 58, -39, -14, 12, "shrub_round:3 shrub_flowering:1", 5.0),
    ("above the steps", 33, 57, 21, 40, 8, "shrub_round:1", 3.6),
)
PLANTS = (
    ("east slope", -46, -17, -40, 8, 226, "fern_cluster:62 grass_cluster_1:16 grass_cluster_3:8 wildflowers_coneflower:6 wildflowers_black_eyed_susan:3 grass_cluster_2:5"),
    ("behind the lodge", -61, -46, -40, -25, 36, "fern_cluster:7 grass_cluster_1:3"),
    ("below the plaza", -47, -33, 4, 44, 46, "fern_cluster:7 grass_cluster_1:3"),
    ("along the falls", 10, 30, -6, 40, 117, "fern_cluster:60 grass_cluster_1:22 grass_cluster_2:6 grass_cluster_3:12"),
    ("under the terrace", 36, 57, -14, 18, 76, "fern_cluster:5 grass_cluster_1:2 grass_cluster_3:1 wildflowers_coneflower:1"),
    ("the lawn's upper rim", 9, 36, -17, -8, 40, "fern_cluster:4 grass_cluster_1:3 grass_cluster_3:2 wildflowers_black_eyed_susan:1"),
    ("lower path", 34, 61, -39, -14, 65, "fern_cluster:3 grass_cluster_1:3 grass_cluster_3:2 wildflowers_black_eyed_susan:1 wildflowers_coneflower:1"),
    ("above the steps", 33, 61, 21, 40, 34, "fern_cluster:4 grass_cluster_1:3 grass_cluster_3:2"),
    ("the lawn's shore", 4, 12, -40, -8, 28, "grass_cluster_1:4 grass_cluster_3:3 river_cane:2"),
)


# Flowers: x from, to, z from, to, what the drifts lie along, how many, their colours. A drift is a loose lens of clumps: low ones in front,
# towards whoever walks by, tall ones behind. bake_river_garden.gd makes each clump: [x, z, kind, colour, radius].
DRIFTS = (
    ("the trail above the pool", 20, 32, -9, 26, "walk", 6, "rose sun lilac"),
    ("the trail's hill side", 29, 50, -24, 36, "walk", 8, "sun peach rose lilac"),
    ("the lower path", 38, 61, -39, -14, "walk", 4, "peach lilac sun rose"),
    ("the steps and the shelf path", 36, 61, 12, 27, "walk", 5, "sun rose lilac"),
    ("under the terrace", 48, 61, -4, 5, "wall", 2, "terrace"),
    ("the round lawn", -58, -43, 18, 34, "plaza", 3, "terrace sun lilac"),
    ("around the plaza", -62, -40, 5, 40, "walk", 4, "rose lilac sun"),
    ("the lawn's upper rim", 8, 34, -17, -9, "slope", 4, "peach sun rose"),
    ("the lawn's shore", 3, 14, -38, -9, "shore", 4, "shore"),
    ("the east shore", -23, -14, -37, -5, "shore", 4, "shore"),
    ("the south shore", -60, -22, -40, -33, "shore", 3, "shore peach"),
    ("glades on the east slope", -46, -21, -30, 8, "slope", 4, "lilac rose sun"),
    ("between the boulders", 12, 28, 2, 34, "stone", 5, "rose lilac"),
)
# front, middle and back of a drift: kind:colour, sometimes two to choose from
COLOURS = dict(
    rose=("mound:white mound:pink", "daisy:pink daisy:white", "spike:lilac tulip:red"), sun=("mound:cream daisy:white", "daisy:yellow tulip:yellow", "lily:orange daisy:yellow"),
    lilac=("mound:lilac mound:white", "spike:violet daisy:white", "globe:blue spike:lilac"), peach=("daisy:cream mound:pink", "tulip:coral daisy:coral", "lily:yellow tulip:yellow"),
    terrace=("mound:pink mound:white mound:red", "daisy:pink mound:pink", "lily:orange globe:white"), shore=("tuft:green daisy:white", "lily:yellow lily:orange", "spike:violet spike:blue"))
COST = dict(daisy=70, tulip=53, mound=58, spike=60, lily=47, globe=57, tuft=10, ivy=42)      # triangles in bake_river_garden.gd, about


# ---------------------------------------------------------------- the ground, every quarter metre
H, X0, Z0, NX, NZ = .25, -62.0, -40.0, 497, 449
GX, GZ = np.meshgrid(X0 + np.arange(NX) * H, Z0 + np.arange(NZ) * H)
def cell(x, z): return np.clip(np.rint((np.asarray(z) - Z0) / H).astype(int), 0, NZ - 1), np.clip(np.rint((np.asarray(x) - X0) / H).astype(int), 0, NX - 1)
def pick(A, x, z): return A[cell(x, z)]
def level(A, x, z):                                    # between the samples
    q = np.broadcast_arrays(np.asarray(z, float), np.asarray(x, float)); y = map_coordinates(A, [(np.ravel(q[0]) - Z0) / H, (np.ravel(q[1]) - X0) / H], order=1, mode="nearest"); return y.reshape(q[0].shape)


def read_field():
    """bank, top of the stones and water level, as game/world/reedy_field.gd has them; outside the model the City's ground"""
    raw = (ROOT / "game/data/falls_field.bin").read_bytes(); head = np.frombuffer(raw, "<f4", 16); at = 64 + int(head[15]) * 16; got = []
    for g in (head[:5], head[:5], head[5:10]):
        nx, nz = int(g[3]), int(g[4]); A = np.frombuffer(raw, "<f4", nx * nz, at).reshape(nz, nx).astype(float); at += nx * nz * 4
        got.append(map_coordinates(A, [(GZ - g[1]) / g[2], (GX - g[0]) / g[2]], order=1 if len(got) < 2 else 0, mode="constant", cval=np.nan))
    land, tops, water = got; out = ~FP.inside(GX, GZ, .001) | np.isnan(land)
    city = FP.ground(*FP.to_world(GX, GZ)) - OY
    return np.where(out, city, land), np.where(out | np.isnan(tops), np.where(out, city, land), tops), water, ~out


def read_mesh(name="falls_park_terrain"):
    """the same ground as it is drawn: height, and how much lawn is painted on it (COLOR_0 alpha)"""
    f = (ROOT / "game/assets/v3/falls_core.glb").read_bytes(); n = struct.unpack("<I", f[12:16])[0]; j = json.loads(f[20:20 + n]); base = 28 + n

    def acc(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        t = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}[a["componentType"]]
        return np.frombuffer(f, t, a["count"] * k, base + v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k)
    m = next(q for q in j["meshes"] if q["name"] == name)["primitives"][0]; P = acc(m["attributes"]["POSITION"]).astype(float); C = acc(m["attributes"]["COLOR_0"])
    lawn = C[:, 3] / (255 if C.dtype == np.uint8 else 65535 if C.dtype == np.uint16 else 1); Y = np.full((NZ, NX), np.nan); A = Y.copy()
    for t in acc(m["indices"]).astype(int).reshape(-1, 3):
        a, b, c = P[t][:, [0, 2]]; lo, hi = np.min((a, b, c), 0), np.max((a, b, c), 0); area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        i0, i1 = max(0, math.ceil((lo[0] - X0) / H - 1e-6)), min(NX - 1, math.floor((hi[0] - X0) / H + 1e-6)); j0, j1 = max(0, math.ceil((lo[1] - Z0) / H - 1e-6)), min(NZ - 1, math.floor((hi[1] - Z0) / H + 1e-6))
        if i1 < i0 or j1 < j0 or abs(area) < 1e-9: continue
        s = np.s_[j0:j1 + 1, i0:i1 + 1]; x, z = GX[s], GZ[s]
        u = ((x - a[0]) * (c[1] - a[1]) - (z - a[1]) * (c[0] - a[0])) / area; v = ((b[0] - a[0]) * (z - a[1]) - (b[1] - a[1]) * (x - a[0])) / area; ok = (u > -1e-6) & (v > -1e-6) & (u + v < 1 + 1e-6)
        for T, q in ((Y, P[t, 1]), (A, lawn[t])): T[s] = np.where(ok, q[0] + (q[1] - q[0]) * u + (q[2] - q[0]) * v, T[s])
    return Y, A


def around(A, r, most):                                # the highest (or lowest) of A within r of every place
    k = int(math.ceil(r / H)); y, x = np.mgrid[-k:k + 1, -k:k + 1]; return (maximum_filter if most else minimum_filter)(A, footprint=np.hypot(x, y) * H <= r + 1e-6, mode="nearest")
def away(mask): return distance_transform_edt(~mask) * H if mask.any() else np.full(mask.shape, 99.0)


class Park:
    def __init__(s):
        s.land, s.tops, s.water, s.model = read_field(); s.drawn, s.lawn = read_mesh(); s.lawn = np.where(np.isnan(s.lawn), 1.0, s.lawn)
        s.tops = np.where(s.model, s.tops, np.fmax(s.tops, read_mesh("granite_ledges")[0]))                                       # a few rocks reach over the model's edge
        s.rise = s.tops - s.land; s.stone = away(s.rise > .03); s.wet = away(~np.isnan(s.water)); s.gap = np.where(s.model, np.nan_to_num(np.abs(s.drawn - s.land), nan=1.0), 0.0); s.true = s.gap < .03; s.inner = (away(~s.model) > .6) & (np.abs(GX) < 61.4) & (GZ > -39.4) & (GZ < 71.4)
        s.drop = {r: s.land - around(s.land, r, False) for r in sorted({p["foot"] for p in LOW.values()} | {q for t in TRUNK.values() for q in t})}       # how far the ground falls away under a plant's edge
        s.high = {r: around(s.land, r, True) for r in (1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0)}
        gz, gx = np.gradient(s.land, H); s.slope = np.hypot(gx, gz); s.down = np.stack([-gx, -gz], -1) / np.maximum(s.slope, 1e-6)[..., None]
        s.walks(); s.fixed(); s.bridge()

    def walks(s):
        """every walk as (line with its height, half width of the paving, half width its bench and rails need, half width that world_builder keeps trees off)"""
        D = json.loads((ROOT / "game/data/falls_district.json").read_text()); T = D["tiers"]; s.D = D; W = []
        lift = lambda pts: np.array([(x, z, float(level(s.land, x, z)) + .1) for x, z in pts])
        for p in D["paths"]:
            q = np.array([FP.to_local((x, 0, z))[[0, 2]] for x, z in (c[:2] for c in p["pts"])])
            if ((np.abs(q[:, 0]) < 75) & (q[:, 1] > -55) & (q[:, 1] < 85)).any(): W.append((lift(q), p["width_m"] / 2, p["width_m"] / 2, p["width_m"] / 2 + .75))
        W.append((np.array(T["srt"]["core_pts"]), T["srt"]["hw"], T["srt"]["hw"], 2.9))
        for p in T["paths"]: W.append((lift([q[:2] for q in p["pts"]]), p["width_m"] / 2, p["width_m"] / 2 + .1, p["width_m"] / 2 + .75))
        for q in T["stairs"]:
            for f in q["flights"]: W.append((np.array([(*f["a"], f["y0"]), (*f["b"], f["y1"])]), q["width"] / 2, q["width"] / 2 + .45, q["width"] / 2 + .9))
        for c in T["carve"]: W.append((np.array(c["pts"]), c["hw"] - .25, None, c["hw"] + .5))      # the cut beside a walk: no trunk in it
        s.world = json.loads((ROOT / "game/data/world.json").read_text())
        for line in s.world["trail"]:
            q = np.array([FP.to_local((x, 0, z))[[0, 2]] for x, z in (c[:2] for c in line)]); near = (np.abs(q[:, 0]) < 90) & (np.abs(q[:, 1]) < 110)
            if near.any(): i = np.flatnonzero(near); q = q[max(0, i[0] - 1):i[-1] + 2]; s.trail = lift(q); W.append((s.trail, 2.1, 2.1, 2.7))
        for road in s.world["roads"]:                                                                       # the cafe's forecourt; the game lets nothing grow within 3.3 m of its line
            q = np.array([FP.to_local((x, 0, z))[[0, 2]] for x, z in road["pts"]])
            if road["class"] == "pedestrian" and "Overlook" not in road["name"] and (np.hypot(q[:, 0], q[:, 1] - 20) < 48).any(): W.append((lift(q), 3.35, 3.35, 3.6))
        s.W = W; s.walk = np.full(GX.shape, 99.0); s.verge = s.walk.copy()
        for pts, half, rails, trees in W:
            d = FP.chain(pts[:, :2], GX, GZ)[2]; s.verge = np.minimum(s.verge, d - trees)
            if rails: s.walk = np.minimum(s.walk, d - rails)
        ledge = np.zeros(GX.shape, bool)                # where the bank is higher than a walk, falls_district.gd sets a wall with a stone ledge 1.55 m wide behind it
        for q, half in [(np.array(T["srt"]["core_pts"]) + (0, 0, T["srt"]["lift"]), T["srt"]["hw"])] + [(np.array([(*f["a"], f["y0"]), (*f["b"], f["y1"])]), q["width"] / 2) for q in T["stairs"] for f in q["flights"]] + [(lift([c[:2] for c in p["pts"]]), p["width_m"] / 2) for p in T["paths"]]:
            at = np.r_[0, np.cumsum(np.hypot(*np.diff(q[:, :2], axis=0).T))]; g = np.linspace(0, at[-1], max(3, int(at[-1] * 2))); x, z, y = (np.interp(g, at, q[:, i]) for i in range(3)); dx, dz = np.gradient(x), np.gradient(z); long = np.maximum(np.hypot(dx, dz), 1e-6)
            along, aside, d = FP.chain(q[:, :2], GX, GZ); i = np.clip(np.rint(along / max(at[-1], 1e-6) * (len(g) - 1)).astype(int), 0, len(g) - 1)
            for side in (1, -1):
                high = level(s.land, x + side * dz / long * (half + 1.5), z - side * dx / long * (half + 1.5)) > y + .15; high = maximum_filter(high, 5)
                ledge |= (d > half - .1) & (d < half + 1.65) & (aside * side >= 0) & high[i]
        x, z = FP.to_local((-13.0, 0, 45.9))[[0, 2]]; ledge |= np.hypot(GX - x, GZ - z) < 3.2                                    # and one ramp instead of it
        s.walk = np.where(ledge, -1, np.minimum(s.walk, away(ledge) + .55)); s.ledge = ledge

    def fixed(s):
        """metres to whatever else is built or stands in the park"""
        from shapely import points, distance
        from shapely.geometry import Point, Polygon
        p = points(np.c_[GX.ravel(), GZ.ravel()]); far = lambda g: distance(p, g).reshape(GX.shape)
        px, pz = FP.to_local((FP.PLAZA[0], 0, FP.PLAZA[1]))[[0, 2]]; s.plaza = (px, pz); q = np.hypot(GX - px, GZ - pz); X, Z = FP.to_world(GX, GZ); turn = np.degrees(np.arctan2(Z - FP.PLAZA[1], FP.PLAZA[0] - X))      # 0 = west, 90 = south
        paved = (q > FP.PLAZA_IN - .75) & (q < FP.PLAZA_R + .35) & (turn > FP.P0 - 4) & (turn < FP.P1 + 4)                                       # with the bench along the lawn
        hill = np.array([(FP.WT[0] + 5.9 * math.cos(t), FP.WT[1] + 5.9 * math.sin(t)) for t in np.radians(np.arange(-60, 40, 8))])            # the terrace's flower bed on the hill side (falls_district.gd fills it)
        s.keep = np.minimum(away(paved), far(FP.terrace_poly().union(Polygon([FP.WT, *hill])).buffer(.45)))
        wall = [FP.to_local((x, 0, z))[[0, 2]] for x, z in FP.OLD_WALL]; s.keep = np.minimum(s.keep, FP.chain(wall, GX, GZ)[2] - 1.0); s.keep = np.minimum(s.keep, np.hypot(GX - wall[-1][0], GZ - wall[-1][1]) - 2.6)
        for x, z, r in [(-63.1, 105.8, 3.0), (-35.3, 102.8, 1.7), (62.6, 85.9, 1.7), (-5.1, 135.4, 5.0), (-35.1, 139.4, 7.5)] + [(*a["xz"], 2.2) for a in s.D["wildlife_anchors"] if a["kind"] == "geese"]:       # peach cart, two history markers, gazebo, picnic shelter, geese
            c = FP.to_local((x, 0, z))[[0, 2]]; s.keep = np.minimum(s.keep, np.hypot(GX - c[0], GZ - c[1]) - r)
        built = read_mesh("falls_built")[0]; s.keep = np.minimum(s.keep, away(np.nan_to_num(built, nan=-99) > s.land - .3) - .15)            # every wall and coping of the model itself
        s.houses = [Polygon([FP.to_local((x, 0, z))[[0, 2]] for x, z in f["footprint_xz"]]) for f in s.D["features"] if "footprint_xz" in f]
        s.houses.append(Polygon([FP.to_local((x, 0, z))[[0, 2]] for x, z in ((-59.4, 37), (-52, 37), (-38.4, 47), (-38.4, 64.8), (-59.4, 64.8))]))              # the Passerelle and its patio
        s.house = np.min([far(h) for h in s.houses], 0); s.keep = np.minimum(s.keep, s.house - 2.0); s.keep = np.where((GX > 59.5) & (GZ < 23), 0, s.keep)      # and its last strip in the west belongs to the upper path

    def bridge(s):
        """the bridge as points a quarter metre apart, the room under its deck, and metres to its feet"""
        A = np.linspace(LB.EAST, LB.WEST, 460); P = [[LB.at(a, u, y) for a in A] for u in (-2.1, -1, 0, 1, 2.1) for y in (-.35, 1.15)] + [[LB.at(a, 1.25, -1.45) for a in A]]
        run = lambda q: np.concatenate([a + (b - a) * np.linspace(0, 1, max(2, int(np.linalg.norm(b - a) / H)))[:, None] for a, b in zip(q, q[1:])])
        heads = [LB.head(i)[0] for i in (0, 1)]; P += [run(q) for q in ([LB.anchor(0), *map(LB.cable, range(1, 9)), heads[0]], [heads[0], *map(LB.cable, range(9, 25)), heads[1]], [heads[1], *map(LB.cable, range(25, 33)), LB.anchor(1)])]
        P += [run([LB.cable(k), LB.at(LB.bay(k), 2.09, .12)]) for k in range(1, 33)] + [run([heads[i], LB.stay(i)]) for i in (0, 1)]
        masts = np.concatenate([[LB.axis(i, y) for y in np.arange(LB.PAD_Y[i], LB.TIP_Y, H)] for i in (0, 1)]); s.steel, s.masts = cKDTree(np.concatenate([np.reshape(q, (-1, 3)) for q in P])), cKDTree(masts)
        s.keep = np.minimum(s.keep, FP.chain([LB.stay(0)[[0, 2]], *(LB.cable(k)[[0, 2]] for k in range(8, 26)), LB.stay(1)[[0, 2]]], GX, GZ)[2] - .4)        # under the main cable and its stays the game plants nothing either
        for z in json.loads((ROOT / "game/explore/shortcuts.json").read_text())["shortcuts"]:                                                  # nor within 5 m of a zip line
            if z.get("type") == "zip" and "top" in z and "bottom" in z: s.keep = np.minimum(s.keep, FP.chain([FP.to_local((z[q][0], 0, z[q][2]))[[0, 2]] for q in ("top", "bottom")], GX, GZ)[2] - 5.0)
        a = np.arctan2(GX - LB.CENTER[0], LB.CENTER[1] - GZ); s.aside = np.hypot(GX - LB.CENTER[0], GZ - LB.CENTER[1]) - LB.R; over = (np.abs(s.aside) < 3.2) & (a > LB.EAST - .02) & (a < LB.WEST + .02)
        s.room = np.where(over, deck_y(a) - 1.6 - s.land, 99.0)
        s.feet = np.min([np.hypot(GX - q[0], GZ - q[2]) for q in [LB.axis(i, LB.PAD_Y[i]) for i in (0, 1)] + [LB.stay(i) for i in (0, 1)]], 0)


# ---------------------------------------------------------------- crowns
class Crown:
    """lowest and highest leaf by distance from the trunk, for every size the game may give the tree. Near trees of any age are the
    medium mesh at the age's height, far ones the age's own, so both count."""
    ALL = json.loads((ROOT / "game/camera/crown_profiles.json").read_text())["trees"]
    STEP = .25

    def __init__(s, species, age, sizes=(.85, 1.0, 1.15)):
        own, mid = s.ALL[f"{species}_{age}"], s.ALL[f"{species}_medium"]; k = max(own["hi"]) / max(mid["hi"]); s.reach = len(own["lo"]) * .5; r = np.arange(0, 12, s.STEP) + s.STEP / 2
        s.lo, s.hi = np.full(len(r), np.inf), np.full(len(r), -np.inf); s.low = [(z, np.array(own["lo"]) * z, .5 * z) for z in sizes] + [(z, np.array(mid["lo"]) * z * k, .5 * z * k) for z in sizes]
        for c, m in ((own, 1.0), (mid, k)):
            for z in sizes:
                i = (r / (.5 * z * m)).astype(int); ok = i < len(c["lo"]); i = np.minimum(i, len(c["lo"]) - 1)
                s.lo = np.where(ok, np.minimum(s.lo, np.array(c["lo"])[i] * z * m), s.lo); s.hi = np.where(ok, np.maximum(s.hi, np.array(c["hi"])[i] * z * m), s.hi)
        n = int(np.isfinite(s.lo).sum()); s.lo, s.hi, s.r = s.lo[:n], s.hi[:n], r[:n]; s.R = n * s.STEP
        s.cloud = np.array([(q * math.cos(t), y, q * math.sin(t)) for q, a, b in zip(s.r[1::2], s.lo[1::2], s.hi[1::2]) for y in np.linspace(a, b, max(2, int((b - a) / .7))) for t in np.arange(max(6, int(q * 5))) * math.tau / max(6, int(q * 5))])


class Sights:
    """From where people look, and whether they still see the falls, the big rocks and the pool"""
    LEAST, SHARE, TITLE = .010, .030, .035             # of what one place sees: the most a single plant may hide, all together, all together in the title picture

    def __init__(s, park):
        s.eyes, s.names = [], []; add = lambda n, *q: (s.eyes.append(q), s.names.append(n))
        for a in np.linspace(LB.EAST + .03, LB.WEST - .03, 17):
            for y in (1.55, 2.7): add("bridge", *LB.at(a, -.5, y))                      # someone at the rail or on a bike, and the camera behind
        srt = np.r_[park.trail[:, :2], np.zeros((0, 2))]; at = np.r_[0, np.cumsum(np.hypot(*np.diff(srt, axis=0).T))]
        for d in np.arange(0, at[-1], 4.0):
            x, z = np.interp(d, at, srt[:, 0]), np.interp(d, at, srt[:, 1]); Z = FP.to_world(x, z)[1]
            if 40 <= Z <= 100: [add("trail", x, float(level(park.land, x, z)) + .2 + y, z) for y in (1.55, 2.7)]
        for x, z in ((25.4, 27.6), (25.0, 30.0), (24.4, 32.4), (27.6, 29.5)): add("overlook", x, 1.4 + 1.55, z)
        for t in (100, 135, 170, 205, 240): add("terrace", FP.WT[0] + 3.2 * math.cos(math.radians(t)), FP.WT_Y - OY + 1.55, FP.WT[1] + 3.2 * math.sin(math.radians(t)))
        for t in range(-55, 56, 11): x, z = FP.to_local((*np.insert(FP.ring(t, 11.4), 1, 0),))[[0, 2]]; add("plaza", x, FP.PLAZA_Y - OY + 1.55, z)
        add("title", 0.0, 20.0, -66.0)
        s.eyes = np.array(s.eyes); rng = random.Random(7); T, kind = [], []
        big = (park.tops - park.land > .8) & (GZ > 8) & (GX > -33.5) & (GX < 26); pool = ~np.isnan(park.water) & (park.stone > .4) & (GZ > 12) & (GZ < 40) & (GX > -34) & (GX < 18); fall = ~np.isnan(park.water) & (GZ > 30) & (GZ < 68)
        for k, m, top, n in (("rocks", big, park.tops, 150), ("pool", pool, park.water, 90), ("falls", fall, np.fmax(park.water, park.tops), 150)):
            c = np.argwhere(m); c = c[sorted(rng.sample(range(len(c)), n))]; T += [(GX[i, j], top[i, j] + .12, GZ[i, j]) for i, j in c]; kind += [k] * n
        T = np.array(T); E = np.repeat(np.arange(len(s.eyes)), len(T)); A, B = s.eyes[E], np.tile(T, (len(s.eyes), 1)); f = np.linspace(.01, .985, 90); seen = np.ones(len(A), bool)
        for t in f:                                                                                     # what ground, stones and the bridge itself hide does not count
            p = A + (B - A) * t; hit = level(park.tops, p[:, 0], p[:, 2]) > p[:, 1] + .05; a = np.arctan2(p[:, 0] - LB.CENTER[0], LB.CENTER[1] - p[:, 2])
            y = p[:, 1] - deck_y(a); seen &= ~hit & ~((np.abs(np.hypot(p[:, 0] - LB.CENTER[0], p[:, 2] - LB.CENTER[1]) - LB.R) < 2) & (y < .1) & (y > -1.4) & (a > LB.EAST) & (a < LB.WEST))
        n = np.bincount(E[seen], minlength=len(s.eyes)); seen &= n[E] >= 12; s.A, s.B, s.E = A[seen], B[seen], E[seen]; s.n = np.bincount(s.E, minlength=len(s.eyes)); s.hidden = np.zeros(len(s.A), bool)
        s.most = np.array([s.TITLE if q == "title" else s.SHARE for q in s.names]); s.trail = np.array([q == "trail" for q in s.names]); s.edge = 0

    def behind(s, x, z, R, lo, hi):                    # which sights cross a round thing; lo, hi: its bottom and top by distance, for an array of distances
        d = (s.B - s.A)[:, [0, 2]]; q = np.array((x, z)) - s.A[:, [0, 2]]; L = np.maximum((d * d).sum(1), 1e-9); t = np.clip((q * d).sum(1) / L, 0, 1); gap = np.linalg.norm(q - d * t[:, None], axis=1); i = np.flatnonzero(gap < R); out = np.zeros(len(s.A), bool)
        if len(i) == 0: return out
        half = np.sqrt(np.maximum(R * R - gap[i] ** 2, 0) / L[i]); u = np.clip(t[i, None] + half[:, None] * np.linspace(-1, 1, 15), .004, .996); p = s.A[i, None] + (s.B - s.A)[i, None] * u[..., None]
        r = np.hypot(p[..., 0] - x, p[..., 2] - z); a, b = lo(r), hi(r); out[i] = ((r < R) & (p[..., 1] > a) & (p[..., 1] < b)).any(1); return out

    def take(s, hit, commit=True):                     # may this one stand here?
        one = np.bincount(s.E[hit], minlength=len(s.eyes)); all_ = np.bincount(s.E[hit | s.hidden], minlength=len(s.eyes)); n = np.maximum(s.n, 1); new = np.bincount(s.E[hit & ~s.hidden], minlength=len(s.eyes))
        if ((one / n > np.maximum(np.where(s.trail, max(s.LEAST, s.edge), s.LEAST), 1.5 / n)) & (new > 0)).any() or ((all_ / n > np.maximum(s.most, np.where(s.trail, s.edge + .02, 0))) & (new > 0)).any(): return False
        if commit: s.hidden |= hit
        return True

    def report(s):
        n = np.bincount(s.E[s.hidden], minlength=len(s.eyes)) / np.maximum(s.n, 1); return {k: (sum(q == k for q in s.names), round(100 * max(n[i] for i, q in enumerate(s.names) if q == k), 1), round(100 * float(np.mean([n[i] for i, q in enumerate(s.names) if q == k])), 1)) for k in dict.fromkeys(s.names)}


# ---------------------------------------------------------------- planting
class Plan:
    def __init__(s):
        s.p = Park(); s.see = Sights(s.p); s.trees, s.shrubs, s.ground, s.flowers, s.lost = [], [], [], [], []
        s.taken = []                                   # [x, z, room it wants] of everything planted
        s.bare = (s.p.lawn < .5) & (s.p.slope > .5) & (s.p.slope < 3.2) & (GX > -36) & (GX < 48) & (GZ > -18) & (GZ < 45)           # steep places that are painted as bare earth
        inv = json.loads((ROOT / "game/data/trees_inventory.json").read_text()); raw = (ROOT / "game/data/trees_inventory.bin").read_bytes(); s.old = []
        for x, z, m, a, k, _ in struct.iter_unpack("<ffBBBB", raw):                                                 # the City's trees that the game plants by itself around the model
            q = FP.to_local((x, 0, z))[[0, 2]]
            if abs(q[0]) < 80 and -60 < q[1] < 90 and not FP.inside(*q, .001): s.old.append((*q, len(Crown.ALL[f"{inv['models'][m]}_{inv['ages'][a]}"]["lo"]) * .5 * k / 100))

    # --- trees
    def tree_clash(s, c, x, z, y, group):              # what is in this tree's way, "" for nothing
        p = s.p
        for ax, az, R in s.old:
            if math.hypot(x - ax, z - az) < max(3.4, (.38 if group else .5) * (R + c.reach)): return "a City tree"
        for t in s.trees:
            storeys = t["y"] + t["crown"].hi.max() < y + c.lo.min() + .6 or y + c.hi.max() < t["y"] + t["crown"].lo.min() + .6          # one crown wholly over the other
            if math.hypot(x - t["x"], z - t["z"]) < max(3.4, 0 if storeys else (.58 if group and t["group"] else .85) * (t["crown"].reach + c.reach)): return "a tree"
        for pts, half, _, _ in p.W:                    # world_builder._crown_over_walk, for every size
            d = float(FP.chain(pts[:, :2], x, z)[2])
            if d - half > c.R: continue
            k = int(np.argmin(np.hypot(pts[:, 0] - x, pts[:, 1] - z))); dy = y - float(pts[k, 2]) - .23
            for _, lo, ring in c.low:
                low = np.flatnonzero(lo + dy < 2.65)
                if len(low) and d - max(.5, half) < (low[-1] + 1) * ring + .05: return "a walk under its crown"
        q = c.cloud + (x, y, z)
        if p.steel.query(q, distance_upper_bound=1.56)[0].min() < 1.55 or p.masts.query(q, distance_upper_bound=2.05)[0].min() < 2.0: return "the bridge"
        for r, top in p.high.items():                  # uphill the crown may touch the slope, not grow into it
            if r <= c.reach and float(pick(top, x, z)) - y > c.lo[min(len(c.lo) - 1, int(r / c.STEP))] + .9: return "the slope above"
        return "" if all(h.distance(point(x, z)) > c.reach * .95 for h in p.houses) else "a house"

    def tree(s, species, age, x, z, reach, note=""):
        p, c, foot = s.p, Crown(species, age), TRUNK[species][AGES.index(age)]; group = note.startswith("group"); s.see.edge = .11 if note.startswith("frame") else 0
        g = np.arange(-reach, reach + .01, .5); q = np.stack(np.meshgrid(g, g), -1).reshape(-1, 2); q = q[np.hypot(*q.T) <= reach]; q = q[np.argsort(np.hypot(*q.T), kind="stable")] + (x, z); X, Z = q.T
        ok = (pick(p.wet, X, Z) > 1.2) & (pick(p.stone, X, Z) > foot + .5) & (pick(p.walk, X, Z) > foot + .6) & (pick(p.verge, X, Z) > .1) & pick(p.true, X, Z) & (pick(p.drop[foot], X, Z) < .24) & (pick(p.keep, X, Z) > foot + .5) & (pick(p.feet, X, Z) > 2.5)
        ok &= (np.abs(X) < 61.5) & (Z > -39.5) & (Z < 71.5) & (X < 57); why = {} if ok.any() else {"the ground": 1}
        for x_, z_ in q[ok]:
            x_, z_ = round(float(x_), 2), round(float(z_), 2); y = float(level(p.land, x_, z_)); bad = s.tree_clash(c, x_, z_, y, group)
            if not bad:
                f = lambda A: (lambda r: np.where(r < c.R, A[np.minimum((r / c.STEP).astype(int), len(A) - 1)] + y, np.nan))
                bad = "" if s.see.take(s.see.behind(x_, z_, c.R, f(c.lo), f(c.hi))) else "the view"
            if not bad: s.trees.append(dict(x=x_, z=z_, y=y, species=species, age=age, crown=c, foot=foot, group=group, note=note)); s.taken.append((x_, z_, foot + .55)); return True
            why[bad] = why.get(bad, 0) + 1
        s.lost.append(f"{species} {age} at {x:g}, {z:g} ({max(why, key=why.get)})"); return False

    # --- everything low
    def free(s, x, z, room):
        if float(level(s.p.gap, x, z)) > .03 or float(level(s.p.rise, x, z)) > .03: return False
        if not s.taken: return True
        T = np.array(s.taken); return bool((np.hypot(T[:, 0] - x, T[:, 1] - z) >= T[:, 2] + room).all())

    def allowed(s, kind, scale, shrub):                # where in the park this kind can stand at all
        p, k = s.p, LOW[kind]; w = k["wide"] * scale
        m = (p.wet > (.9 if shrub else .5)) & (p.stone > (.55 if shrub else .35)) & (p.walk > w * (.95 if shrub else .8)) & (p.keep > w * .8) & p.true & (p.drop[k["foot"]] < k["sink"] + (.10 if shrub else .08)) & (p.room > k["high"] * scale + .4) & (p.feet > 1.1 + w) & (p.house > 1.6)
        if kind == "shrub_flowering": m &= p.walk > 5      # an azalea is a picture from afar, close by it is a plain green ball
        return m & (np.abs(GX) < 61.6) & (GZ > -39.6) & (GZ < 71.6) & (np.hypot(GX - p.plaza[0], GZ - p.plaza[1]) > FP.PLAZA_IN + .6)      # the round lawn keeps to its tree and flowers

    def shrub(s, kind, x, z):
        k = LOW[kind]; y = float(level(s.p.land, x, z)); w, h = k["wide"], k["high"] * 1.05
        hit = s.see.behind(x, z, w, lambda r: np.full(r.shape, y), lambda r: np.full(r.shape, y + h))
        if not s.see.take(hit): return False
        s.shrubs.append(dict(x=x, z=z, y=y, kind=kind)); s.taken.append((x, z, .62 * w * SHRUB)); return True

    def shrub_groups(s, name, x0, x1, z0, z1, count, kinds, gap):
        """clumps of two to four of one kind, close enough to grow into each other, with room between the clumps"""
        r = random.Random("shrubs " + name); names, share = zip(*((k, float(v)) for k, v in (q.split(":") for q in kinds.split()))); ok = {k: s.allowed(k, SHRUB, True) for k in names}; box = (GX >= x0) & (GX <= x1) & (GZ >= z0) & (GZ <= z1)
        spots = {k: np.argwhere(m & box) for k, m in ok.items()}; mids, done, start = [], 0, len(s.shrubs)
        for _ in range(4000):
            if done >= count: break
            kind = r.choices(names, share)[0]
            if not len(spots[kind]): continue
            j, i = spots[kind][r.randrange(len(spots[kind]))]; x, z = GX[j, i], GZ[j, i]
            if any(math.hypot(x - a, z - b) < gap for a, b in mids): continue
            got = 0
            for n in range(r.choice((2, 3, 3, 4))):
                for _ in range(14):
                    a, d = r.uniform(0, math.tau), 0 if n == 0 else r.uniform(1.25, 2.1) * LOW[kind]["wide"]; u, v = round(float(x + d * math.cos(a)), 2), round(float(z + d * math.sin(a)), 2)
                    if done < count and pick(ok[kind] & box, u, v) and s.free(u, v, .62 * LOW[kind]["wide"]) and s.shrub(kind, u, v): got += 1; done += 1; break
            if got: mids.append((x, z))
        return len(s.shrubs) - start

    def feet(s):
        """a fern on the lower side of every trunk that stands on a slope: it hides the wedge of air under the root"""
        ok = s.allowed("fern_cluster", 1.0, False)
        for t in s.trees:
            if float(pick(s.p.drop[t["foot"]], t["x"], t["z"])) < .07: continue
            d = pick(s.p.down, t["x"], t["z"])
            for turn in (0, .5, -.5, .9, -.9):
                a = math.atan2(d[1], d[0]) + turn; x, z = round(t["x"] + (t["foot"] + .22) * math.cos(a), 2), round(t["z"] + (t["foot"] + .22) * math.sin(a), 2)
                if pick(ok, x, z): s.low("fern_cluster", x, z); break

    def plants(s, name, x0, x1, z0, z1, count, kinds):
        """ferns and grass where they would settle: in patches, at the foot of stones, under trees, along the shore; the lawn's middle stays open"""
        r = random.Random("plants " + name); names, share = zip(*((k, float(v)) for k, v in (q.split(":") for q in kinds.split()))); box = (GX >= x0) & (GX <= x1) & (GZ >= z0) & (GZ <= z1); ok = {k: s.allowed(k, 1.1, False) & box for k in names}; p, start = s.p, len(s.ground)
        shade = np.zeros(GX.shape)
        for t in s.trees + [dict(x=q["x"], z=q["z"], crown=None) for q in s.shrubs]:
            R = t["crown"].reach if t["crown"] else 1.9; shade = np.maximum(shade, np.clip(1.15 - np.hypot(GX - t["x"], GZ - t["z"]) / (R * 1.15), 0, 1))
        near = np.exp(-(np.maximum(p.stone - .4, 0) / .7) ** 2); edge = np.exp(-(np.maximum(p.wet - .6, 0) / 1.2) ** 2); rim = np.exp(-(np.maximum(p.walk - .9, 0) / .9) ** 2); patch = np.clip(noise(GX, GZ, .21, 5) * 3.4 - 1.3, 0, 1)
        fern = .10 + .9 * shade + .8 * near + .35 * edge + .5 * np.clip(p.slope - .25, 0, 1); grass = .06 + .8 * near + .7 * edge + .35 * rim + .25 * np.clip(p.slope - .15, 0, .6)
        want = {k: (fern if k == "fern_cluster" else edge ** 2 if k == "river_cane" else grass if k.startswith("grass") else .15 + .5 * rim + .3 * shade) * (.05 + .95 * patch) * ok[k] for k in names}; cells = {}
        for k, w in want.items(): i = np.flatnonzero(w > 0); cells[k] = (i, np.cumsum(w.ravel()[i])) if len(i) else None
        for _ in range(count * 60):
            if len(s.ground) - start >= count: break
            k = r.choices(names, share)[0]
            if cells[k] is None: continue
            i, c = cells[k]; n = int(i[min(len(i) - 1, int(np.searchsorted(c, r.random() * c[-1])))]); x, z = round(float(GX.ravel()[n]) + r.uniform(-.12, .12), 2), round(float(GZ.ravel()[n]) + r.uniform(-.12, .12), 2)
            if not (pick(ok[k], x, z) and s.free(x, z, .5)): continue
            s.low(k, x, z)
            for _ in range(r.choice((0, 1, 2, 2, 3, 4)) if k == "fern_cluster" else 0):                       # ferns stand in families
                a, d = r.uniform(0, math.tau), r.uniform(.56, .95); u, v = round(x + d * math.cos(a), 2), round(z + d * math.sin(a), 2)
                if len(s.ground) - start < count and pick(ok[k], u, v) and s.free(u, v, .13): s.low(k, u, v)
        return len(s.ground) - start

    def low(s, kind, x, z): s.ground.append(dict(x=x, z=z, kind=kind)); s.taken.append((x, z, .42))

    def bank(s, name, count, where):
        """bare earth too steep for anything else: ferns close together, on it and along its foot, hanging over as they do in the woods"""
        r = random.Random("bank " + name); p, n = s.p, 0; m = where & (s.bare | (away(s.bare) < .45) & s.allowed("fern_cluster", 1.0, False)) & p.true & p.inner & (p.wet > .5) & (p.stone > .3) & (p.walk > .72) & (p.keep > .8) & (p.room > 1.2) & (p.feet > 1.9) & (p.house > 1.6)
        spots = np.argwhere(m).tolist(); r.shuffle(spots)
        for j, i in spots:
            x, z = round(float(GX[j, i]) + r.uniform(-.1, .1), 2), round(float(GZ[j, i]) + r.uniform(-.1, .1), 2)
            if n < count and pick(m, x, z) and s.free(x, z, .30): s.low("fern_cluster", x, z); n += 1
        return n

    # --- flowers
    def drifts(s, name, x0, x1, z0, z1, along, count, palettes):
        p, r = s.p, random.Random("flowers " + name); start = len(s.flowers); ring = np.hypot(GX - p.plaza[0], GZ - p.plaza[1]); box = (GX >= x0) & (GX <= x1) & (GZ >= z0) & (GZ <= z1)
        far = {"walk": p.walk, "shore": p.wet, "stone": p.stone, "wall": p.keep, "plaza": FP.PLAZA_IN - .85 - ring, "slope": -p.land}[along]; gz, gx = np.gradient(far, H); lean = np.maximum(np.hypot(gx, gz), 1e-6)       # grows away from what the drift follows
        base = p.true & (p.wet > .55) & (p.stone > .22) & (p.room > 1.3) & (p.feet > 1.1) & (p.house > 1) & (p.slope < 1.25) & p.inner
        near = {"walk": (.55, .95), "shore": (.7, 1.1), "stone": (.3, .8), "wall": (.35, .8), "plaza": (.1, .5)}.get(along); starts = np.argwhere(base & box & (p.walk > .55) & (p.keep > .3) & ((far > near[0]) & (far < near[1]) if near else (p.slope > .16) & (p.slope < .5) & (p.walk > 2)))
        mids, tones = [], palettes.split(); r.shuffle(tones)
        for _ in range(900):
            if len(mids) >= count or not len(starts): break
            j, i = starts[r.randrange(len(starts))]; x, z = float(GX[j, i]), float(GZ[j, i]); out = np.array((gx[j, i], gz[j, i])) / lean[j, i]; side = np.array((-out[1], out[0]))
            if any(math.hypot(x - a, z - b) < 6.2 for a, b in mids): continue
            long, deep, rows = r.uniform(2.3, 4.0) * (.62 if along == "stone" else 1), r.uniform(1.0, 1.7), COLOURS[tones[len(mids) % len(tones)]]; pickm = [r.choice(q.split()) for q in rows]; new = []
            for row, want in enumerate(pickm):
                kind, colour = want.split(":"); u = -long / 2 + r.uniform(0, .3)
                while u < long / 2:
                    wide = r.uniform(.30, .42) * (.9 if row == 0 else 1); v = (row * .5 + r.uniform(-.12, .16)) * deep * math.sqrt(max(0, 1 - (2 * u / long) ** 2)) + (.05 if row else 0)
                    a, b = np.array((x, z)) + side * (u + r.uniform(-.1, .1)) + out * v; a, b = round(float(a), 2), round(float(b), 2); u += wide * r.uniform(1.35, 2.0) * (1.5 if r.random() < .12 else 1)
                    if pick(base, a, b) and pick(p.walk, a, b) > wide + .16 and pick(p.keep, a, b) > wide * .7 and s.free(a, b, wide * .75) and all(math.hypot(a - q[0], b - q[1]) > (wide + q[4]) * .78 for q in new): new.append((a, b, kind, colour, round(wide, 2)))
            if len(new) < 5: continue
            mids.append((x, z))
            for q in new: s.flowers.append(dict(x=q[0], z=q[1], kind=q[2], colour=q[3], r=q[4])); s.taken.append((q[0], q[1], q[4] * .75))
        return len(mids), len(s.flowers) - start

    def cover(s, count, kind, m, gap, size, name, under=False):     # single clumps wherever m wants them: vines on bare steep earth (under the ferns), soft grass between stones
        r = random.Random("cover " + name); p = s.p; w = np.where(p.inner & p.true & (p.walk > .55) & (p.keep > .5) & (p.house > 1) & (p.feet > 1.0) & (p.room > .8), m, 0).ravel(); i = np.flatnonzero(w > 0); c = np.cumsum(w[i]); n, mats = 0, []
        for _ in range(count * 40):
            if n >= count or not len(i): break
            q = int(i[min(len(i) - 1, int(np.searchsorted(c, r.random() * c[-1])))]); x, z, wide = round(float(GX.ravel()[q]) + r.uniform(-.1, .1), 2), round(float(GZ.ravel()[q]) + r.uniform(-.1, .1), 2), round(r.uniform(*size), 2)
            if s.free(x, z, gap) and all(math.hypot(x - a, z - b) > gap * 2 for a, b in mats): s.flowers.append(dict(x=x, z=z, kind=kind, colour="green", r=wide)); (mats.append((x, z)) if under else s.taken.append((x, z, gap))); n += 1
        if under: s.flowers = [q for q in s.flowers if q["kind"] != kind or sum(math.hypot(q["x"] - a, q["z"] - b) < 1.7 for a, b in mats) > 3]; n = sum(q["kind"] == kind for q in s.flowers)      # no lonely ones
        return n


def point(x, z):
    from shapely.geometry import Point
    return Point(x, z)


def noise(x, z, f, o):                                 # soft patches, 0 to 1
    x, z = np.asarray(x) * f + o, np.asarray(z) * f - o; i, j = np.floor(x).astype(np.int64), np.floor(z).astype(np.int64); u, v = x - i, z - j; u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    def h(a, b): q = (a * 374761393 + b * 668265263) & 0xffffffff; q = ((q ^ (q >> 13)) * 1274126177) & 0xffffffff; return ((q ^ (q >> 16)) & 0xffff) / 65535.0
    return (h(i, j) * (1 - u) + h(i + 1, j) * u) * (1 - v) + (h(i, j + 1) * (1 - u) + h(i + 1, j + 1) * u) * v


def plan():
    s = Plan()
    for line in TREES.strip().splitlines():
        if not line.startswith("#"): w = line.split(None, 5); s.tree(w[0], w[1], *map(float, w[2:5]), w[5] if len(w) > 5 else "")
    for z in SHRUBS: print("  shrubs, %s: %d of %d" % (z[0], s.shrub_groups(*z), z[5]))
    s.feet()
    for z in DRIFTS: print("  flowers, %s: %d drifts, %d clumps" % (z[0], *s.drifts(*z)))
    p = s.p; print("  vines:", s.cover(60, "ivy", s.bare & (p.slope < 1.9) & (p.stone > .5) & (p.wet > 1.0) & (p.walk > 6) & (p.keep > 1), .46, (.90, 1.20), "ivy", True))
    print("  ferns on bare banks:", s.bank("beside the walks", 60, p.walk < 6), "beside the walks,", s.bank("by the pool", 62, p.walk >= 6), "by the pool")
    for z in PLANTS: print("  ground, %s: %d of %d" % (z[0], s.plants(*z), z[5]))
    joints = np.exp(-(np.maximum(p.stone - .25, 0) / .5) ** 2) * (p.stone > .15) * (p.wet > .3) * (p.slope < 1.4); print("  tufts:", s.cover(70, "tuft", joints, .3, (.22, .34), "tufts"))
    return s


def check(s):
    """Every plant once more, after rounding, straight from the numbers: what is wrong with it, or nothing."""
    p, bad = s.p, []
    for name, L in (("tree", s.trees), ("shrub", s.shrubs), ("ground", s.ground), ("flower", s.flowers)):
        for q in L:
            x, z = q["x"], q["z"]; foot = q.get("foot", .1)
            for wrong, how in (("in water", pick(p.wet, x, z) <= .05), ("on stone", float(level(p.rise, x, z)) > .03), ("on a walk", pick(p.walk, x, z) <= foot), ("on something built", pick(p.keep, x, z) <= 0), ("off the drawn ground", not pick(p.true, x, z)),
                               ("under the bridge", pick(p.room, x, z) < .7)):
                if how: bad.append(f"{name} {q.get('species', q.get('kind'))} at {x:g}, {z:g}: {wrong}")
    for name, most in MOST.items():
        if len(getattr(s, name)) > most: bad.append(f"{len(getattr(s, name))} {name}, allowed are {most}")
    return bad


def main():
    s = plan(); bad = check(s); cost = sum(COST[q["kind"]] for q in s.flowers); w = lambda q: [round(float(v), 2) for v in FP.to_world(q["x"], q["z"])]
    print(len(s.trees), "trees,", len(s.shrubs), "shrubs,", len(s.ground), "ground plants,", len(s.flowers), "flower clumps, about", cost, "triangles"); print("not planted:", "; ".join(s.lost) or "none")
    print("hidden, in percent of what each place sees (places, worst, mean):", s.see.report()); print("wrong:", "; ".join(bad) or "nothing")
    if bad: sys.exit(1)
    if "--write" not in sys.argv: return
    rows = dict(trees=[[*w(q), q["species"], q["age"]] for q in s.trees], shrubs=[[*w(q), q["kind"]] for q in s.shrubs], ground=[[*w(q), q["kind"]] for q in s.ground], flowers=[[*w(q), q["kind"], q["colour"], q["r"]] for q in s.flowers])
    note = "tools/falls_planting_2026.py. World metres. trees: x, z, species, age; shrubs and ground: x, z, kind; flowers: x, z, kind, colour, radius (tools/bake_river_garden.gd makes them into world/market/reedy_garden.res)"
    text = '{"version":1,' + json.dumps("source") + ":" + json.dumps(note) + "".join(",\n" + json.dumps(k) + ":[\n" + ",\n".join(json.dumps(r, separators=(",", ":")) for r in v) + "\n]" for k, v in rows.items()) + "\n}\n"
    fresh = OUT.with_suffix(".new"); fresh.write_text(text); json.loads(fresh.read_text()); fresh.replace(OUT)          # a new file under the old name: other folders share the old one's data
    print("written:", OUT.relative_to(ROOT))


if __name__ == "__main__": main()
