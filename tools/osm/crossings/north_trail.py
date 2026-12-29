"""Duncan, Cedar Lane, Hampton, Watkins and the US 25 bypass at Travelers Rest.

FHWA 2024 NBI SC 7363, 867, 288, 7682, 2966, 7680. City 2026 aerials for
Cedar Lane, Hampton and Watkins, Esri World Imagery north of the city's
coverage. Profiles fit the local approach contours in the 4 m terrain grid.

West Washington Street, alongside the trail truss, is in washington.py.
"""
import numpy as np
import shapely
from scipy.interpolate import PchipInterpolator
from shapely.geometry import LineString
from shapely.ops import substring

from path_grade import PX, ROAD_W, key_of, nearest_on, polyline_frame, smoothstep

REACH = 5.7    # a raster cell's diagonal: no vertex past it shapes a pavement
TAPER = 32.0   # at most this far to return to the natural crossfall
BANK = 13.0    # m of graded bank past those vertices

# Knots are (station, height). None keeps the natural height there. Deck
# stations start at the way's first point, so approaches are negative or past
# its length. Lower stations are relative to the crossing. Bents are offsets
# from the lower line, parallel to it. Walks list where a surveyed sidewalk is
# drawn, by station and offset. An integer keeps that point of the survey.
SITES = [
    dict(key="-38342,-106089|-38589,-105707", name="West Duncan Road", kind="trunk", way=37299212,
         deck=[(-36, None), (0, 59.23), (45.5, 58.43), (130, None)], walk=1.7, thick=.9,
         side=[("-43540,-108078|-38662,-105586", 34.0)],
         # Begin at the low shoulder before the old road embankment. The
         # crest and long descent through the cut keep the riding grade
         # below 4% over 20 m. Match the existing slope on the far side.
         trail=[(-168, None), (-132, 56.36), (-10, 54.1), (12, 54.1),
                (135, 54.04), (176, 53.8), (200, None)], bents=[(0, -5.9), (0, 5.9)],
         # The real road is wider, so its kerbside walks were mapped over the
         # trail's cutting here. Keep both on the level shoulder. The north
         # one goes on to the corner of Foot Hills Road, on the kerb side
         # of the signal pole at the deck's end.
         walks={"-38634,-105380|-38603,-105429": [], "-38558,-105489|-38506,-105577": [],
                "-38506,-105577|-38283,-105908": [(75.4, -6.725), (47.5, -6.725), (-8, -6.725)],
                "-38640,-105868|-38268,-106423": [(48.7, 14.1), (50.2, 9.6), (48.2, 6.6), (46.6, 6.2), (44, 6.2), (40, 6.725),
                                                  (-2, 6.725), (-31.8, 6.725)]}),
    dict(key="-18183,-27955|-18617,-27827", name="Cedar Lane Road", kind="secondary", way=48191004,
         deck=[(-29, None), (0, 14.27), (45.2, 13.5), (92, None)], walk=1.7, thick=.9,
         trail=[(-62, None), (-9, 9.05), (12, 9.05), (42, None)],
         river=[(-58, None), (60, None)], bents=[(1, -9.0)],
         # The real deck is 31 m wide. Bring its walks in to this one, and
         # leave the shoulder only where the banks have flattened out.
         walks={"-18085,-28157|-19792,-27700": [0, (-12.5, 8.), (-8, 5.225), (47.2, 5.225), (66, 5.4), (80, 14.8), 4, 5, 6],
                "-19681,-27399|-18000,-27826": [0, (82, -13.55), (70, -5.4), (47.2, -5.225), (-2, -5.225), 3]}),
    # The map runs the Reedy under the corner of this way's east end. The deck
    # takes 13 m of that approach to reach the bank, as McDaniel's does.
    dict(key="-18211,-26056|-18358,-26118", name="Hampton Avenue Extension", kind="tertiary", way=58666693,
         borrow=13., deck=[(-26, None), (0, 9.72), (28.95, 9.76), (35, 9.79), (52, None)], walk=0., thick=.75,
         river=[(-58, None), (58, None)]),
    dict(key="-43274,-72553|-42991,-72781", name="Watkins Bridge Road", kind="tertiary", way=1163153639,
         deck=[(-30, None), (0, 14.58), (36.3, 14.4), (66, None)], walk=1.7, med=-1, thick=.85,
         river=[(-58, None), (56, None)]),
    dict(key="-34494,-123077|-34816,-122492", name="", kind="trunk", way=38160539,
         deck=[(-58, None), (0, 60.51), (66.8, 58.2), (166, None)], walk=0., thick=.9,
         under=[("-34743,-121335|-35111,-124099", "South Main Street",
                 [(-62, None), (-12, 52.7), (12, 52.9), (48, 55.2), (74, None)])],
         bents=[(0, -7.4), (0, 7.4)]),
    dict(key="-34130,-112296|-33746,-113508", name="", kind="trunk", way=38160547,
         deck=[(-54, None), (0, 57.23), (127.8, 54.15), (188, None)], walk=0., thick=.9,
         under=[("-34919,-115645|-32857,-110673", "Poinsett Highway",
                 [(-78, None), (-8, 48.8), (10, 48.9), (66, None)]),
                ("-33659,-112671|-34678,-115443", "Poinsett Highway",
                 [(-37, None), (-26, 49.2), (0, 48.8), (74, None)])],
         bents=[(0, 9.5), (0, -7.7), (1, 9.5)]),
]


def _touching(world, road, point):
    """The one road that carries on from this end of the bridge, leading away."""
    found = []
    for r in world["roads"]:
        pts = r["pts"]
        if r is road or r["class"] != road["class"] or len(pts) < 2:
            continue
        for line in (pts, pts[::-1]):
            if np.hypot(line[0][0] - point[0], line[0][1] - point[1]) < .06:
                found.append((r, line))
    if len(found) != 1:
        raise ValueError(f"Resurvey the approach at {point}")
    return found[0]


def _coords(line):
    return [[round(x, 3), round(z, 3)] for x, z in line.coords]


def _beside(line, station, offset):
    p, q = (np.array(line.interpolate(station + e).coords[0]) for e in (-.5, .5))
    x, z = (p + q) / 2 + offset * np.array([p[1] - q[1], q[0] - p[0]]) / np.linalg.norm(q - p)
    return [round(float(x), 3), round(float(z), 3)]


def _heights(R, line, knots, origin):
    s = [k[0] + origin for k in knots]
    y = [R.at(*line.interpolate(u).coords[0]) if k[1] is None else k[1] for u, k in zip(s, knots)]
    ends = [min(TAPER, .75 * (s[1] - s[0])), min(TAPER, .75 * (s[-1] - s[-2]))]
    return PchipInterpolator(s, y), s[0], s[-1], ends


def _hit(line, deck, what):
    point = line.intersection(deck)
    if point.geom_type != "Point":
        raise ValueError(f"Resurvey {what}")
    return line.project(point)


def _shapes(X, Z, shape):
    """Vertices with a terrain triangle on this shape (diagonals run NW to SE)."""
    fan = PX * np.array([(1, 0), (1, 1), (0, 1), (-1, 0), (-1, -1), (0, -1)])
    return shapely.intersects(shape, shapely.polygons(np.stack([X, Z], -1)[..., None, :] + fan))


def _grade(R, surfaces, deck, level, keep):
    """Hold each pavement on its profile and relax the banks between them."""
    shapes = [s["shape"] for s in surfaces] + [deck]
    x0, z0, x1, z1 = shapely.union_all(shapes).buffer(REACH + BANK + 5).bounds
    J, I, X, Z = R.box(x0, z0, x1, z1)
    old = R.h[J, I]
    points = shapely.points(X, Z)
    best = np.full(X.shape, REACH)
    held = old.copy()
    near = shapely.distance(deck, points)
    for s in surfaces:
        d = shapely.distance(s["shape"], points)
        _, u = nearest_on(*polyline_frame(s["line"].coords), X, Z)
        a, b = s["taper"]
        w = smoothstep(s["start"], s["start"] + a, u) * (1 - smoothstep(s["end"] - b, s["end"], u))
        level_here = old + (s["y"](np.clip(u, s["start"], s["end"])) - old) * w
        near = np.minimum(near, d)
        # Pavement first, then the river's centre, then either one's shoulder.
        d = np.where(_shapes(X, Z, s["shape"]), d - (100 if s["shape"].area else 50), d)
        take = d < best
        held = np.where(take, level_here, held)
        best = np.where(take, d, best)
    free = (best >= REACH) & (near < REACH + BANK)
    # Other streets and trails keep the ground they already have.
    for shape in keep:
        d = shapely.distance(shape, points)
        mine = np.where(_shapes(X, Z, shape), d - 100, d) < best
        held = np.where(mine, old, held)
        free &= ~mine
    free[[0, -1]] = free[:, [0, -1]] = False
    h = held.copy()
    for _ in range(1500):
        mean = np.zeros_like(h)
        mean[1:-1, 1:-1] = (h[:-2, 1:-1] + h[2:, 1:-1] + h[1:-1, :-2] + h[1:-1, 2:]) / 4
        h = np.where(free, mean, h)
    # The bank under a sloping deck stays below its slab.
    d = shapely.distance(deck, points)
    top, inset = level(X, Z)
    h = np.where(free & (d < REACH), np.minimum(h, top - np.clip(.35 * (inset - REACH), .05, 1.2)), h)
    R.h[J, I] = h


def _bent(R, lower, at, offset, deck, y):
    p, q = (np.array(lower.interpolate(at + e).coords[0]) for e in (-1, 1))
    axis = (q - p) / np.linalg.norm(q - p)
    normal = np.array([-axis[1], axis[0]])
    middle = (p + q) / 2 + normal * offset
    centre = LineString([middle - 40 * axis, middle + 40 * axis]).intersection(deck)
    if centre.geom_type != "Point":
        raise ValueError("Resurvey the bridge supports")
    centre = np.array(centre.coords[0])
    cols = [centre - 3.3 * axis, centre + 3.3 * axis]
    top = max(float(y(deck.project(shapely.Point(c)))) for c in cols)
    return dict(cols=[[round(float(v), 3) for v in (x, z, R.at(x, z))] for x, z in cols],
                dir=[float(axis[1]), float(-axis[0])], top=round(top, 3))


def _cross(R, world, roads, site, spans):
    road = roads.get(site["key"])
    if road is None or road["name"] != site["name"] or road["class"] != site["kind"]:
        raise ValueError(f"Resurvey {site['key']}")
    pts, ribbons = road["pts"], {}
    half = ROAD_W[road["class"]] / 2
    first, lead = _touching(world, road, pts[0])
    last, tail = _touching(world, road, pts[-1])
    route = LineString(lead[::-1] + pts[1:] + tail[1:])
    if "borrow" in site:
        lead = _coords(substring(LineString(lead), site["borrow"], np.inf))
        pts = _coords(substring(route, LineString(lead).length, route.length - LineString(tail).length))
        lead[0] = pts[0]
        ends = first["pts"][0], first["pts"][-1]
        ribbons = {site["key"]: pts, key_of(*ends): lead if ends[1] == lead[-1] else lead[::-1]}
    deck = LineString(pts)
    length = deck.length
    origin = LineString(lead).length
    y, start, end, ends = _heights(R, route, site["deck"], origin)

    surfaces, beyond = [], []

    def surface(line, width, y, start, end, taper, a, b):
        shape = substring(line, a, b)
        if width:
            shape = shape.buffer(width, cap_style="flat")
        surfaces.append(dict(line=line, y=y, start=start, end=end, taper=taper, shape=shape))
        # The same line keeps its own ground past the graded stretch.
        beyond.extend(substring(line, *piece).buffer(max(width, .1), cap_style="flat")
                      for piece in ((0, start), (end, line.length)) if piece[1] - piece[0] > .5)

    # Level shoulders carry the deck's walks onto both banks.
    surface(route, half + site["walk"], y, start, end, ends, start, origin)
    surface(route, half + site["walk"], y, start, end, ends, origin + length, end)
    used = [road, first, last]
    lower, under = [], []
    for key, name, knots in site.get("under", []):
        r = roads[key]
        if r["name"] != name:
            raise ValueError(f"Resurvey {name} under {site['key']}")
        used.append(r)
        under.append(key)
        lower.append((LineString(r["pts"]), ROAD_W[r["class"]] / 2, knots))
    trails = [LineString(t) for t in world["trail"] if len(t) > 1]
    if "trail" in site:
        crossing, = [t for t in trails if t.intersects(deck)]
        trails.remove(crossing)
        lower.append((crossing, 2., site["trail"]))
    if "river" in site:
        lower.append((_river(world, deck), 0., site["river"]))
    crossings = []
    for line, width, knots in lower:
        at = _hit(line, deck, f"the crossing under {site['key']}")
        crossings.append((line, at))
        profile, a, b, taper = _heights(R, line, knots, at)
        surface(line, width, profile, a, b, taper if width else (12., 12.), a, b)
    # A side street meets the raised approach at its new level.
    for key, run in site.get("side", []):
        r = roads[key]
        used.append(r)
        line = LineString(r["pts"][::-1])
        knots = [(0, float(y(route.project(shapely.Point(line.coords[0]))))), (run, None)]
        profile, a, b, taper = _heights(R, line, knots, 0)
        surface(line, ROAD_W[r["class"]] / 2, profile, a, b, (0, taper[1]), a, b)

    slab = deck.buffer(half + site["walk"], cap_style="flat")
    area = shapely.union_all([s["shape"] for s in surfaces] + [slab]).buffer(REACH + BANK)
    keep = [LineString(r["pts"]).buffer(ROAD_W[r["class"]] / 2, cap_style="flat") for r in world["roads"]
            if r["class"] in ROAD_W and len(r["pts"]) > 1 and not any(r is u for u in used)]
    keep += [t.buffer(2., cap_style="flat") for t in trails]
    keep = [k for k in keep + beyond if k.intersects(area)]

    def level(X, Z):
        _, u = nearest_on(*polyline_frame(pts), X, Z)
        return y(u + origin), np.minimum(u, length - u)

    _grade(R, surfaces, slab, level, keep)

    def height(u):
        return y(np.asarray(u) + origin)

    steps = np.linspace(0, length, int(np.ceil(length / 4)) + 1)
    rec = dict(way=site["way"], hw=half, walk_m=site["walk"], thick=site["thick"], paint=1,
               y=[float(v) for v in height(steps)], under=under,
               piers=[_bent(R, *crossings[i], offset, deck, height) for i, offset in site.get("bents", [])])
    if "med" in site:
        rec["med"] = site["med"]
    surveyed = {key_of(p[0], p[-1]): p for p in world["sidewalks"] if len(p) > 1}
    for key, points in site.get("walks", {}).items():
        ribbons[key] = [surveyed[key][p] if isinstance(p, int) else _beside(route, origin + p[0], p[1])
                        for p in points]
    if ribbons:
        rec["ribbons"] = ribbons
    spans[site["key"]] = rec


def _river(world, deck):
    """The reach under this deck, joined across the map's way ends."""
    lines = [LineString(r) for r in world["river"] if len(r) > 1 and LineString(r).distance(deck) < 60]
    reach = shapely.line_merge(shapely.union_all(lines))
    if reach.geom_type != "LineString":
        raise ValueError("Resurvey the river")
    return reach


def apply(R, world, spans):
    roads = {key_of(r["pts"][0], r["pts"][-1]): r for r in world["roads"] if len(r["pts"]) > 1}
    for site in SITES:
        _cross(R, world, roads, site, spans)
