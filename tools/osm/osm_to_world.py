#!/usr/bin/env python3
"""OSM (Overpass) -> game/data/world.json. Stdlib only.
Run: python3 tools/osm/osm_to_world.py            (v2 default: --scale-1to1, full bounds, buildings everywhere)
     python3 tools/osm/osm_to_world.py --v1       (v1 corridor compression, hub buildings only)"""
import argparse, json, math, os, sys, urllib.parse, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.join(HERE, "cache", "overpass.json")
MILL_CACHE = os.path.join(HERE, "cache", "mills.json")  # footprints around mill landmarks outside the hubs
OUT = os.path.join(HERE, "..", "..", "game", "data", "world.json")
BLD_OUT = os.path.join(os.path.dirname(OUT), "buildings.json")  # footprints: only world_builder reads them (at build)


def write_world(world):
    """world.json without the 108k footprints (26 MB of the 30: main, weather and events parse world.json and main
    keeps it for the map) + buildings.json, one footprint object per line (JSON lines, so the builder parses one at
    a time instead of holding the whole tree); `churches` = centroids of church footprints (Audio bells)."""
    rest = {k: v for k, v in world.items() if k != "buildings"}
    rest["churches"] = [[sum(q[0] for q in b["pts"]) / len(b["pts"]), sum(q[1] for q in b["pts"]) / len(b["pts"])]
                        for b in world.get("buildings", []) if b.get("type", "") == "church"]
    json.dump(rest, open(OUT, "w"), separators=(",", ":"))
    with open(BLD_OUT, "w") as f:
        for b in world.get("buildings", []):
            f.write(json.dumps(b, separators=(",", ":")) + "\n")
FIXTURE = os.path.join(HERE, "fixture_world.json")

LAT0, LON0 = 34.84545, -82.40113          # Liberty Bridge (DESIGN.md)
M_LAT = 6371000 * math.pi / 180           # meters per degree latitude
M_LON = M_LAT * math.cos(math.radians(LAT0))
BBOX = (34.83, -82.46, 34.98, -82.38)     # s,w,n,e: Fluor Field/mills .. Travelers Rest (v1)
BBOX_V2 = (34.78, -82.50, 34.98, -82.30)  # DESIGN.md v2 bounds (widened round K): Travelers Rest .. KGMU and the east/south
CACHE_V2 = os.path.join(HERE, "cache", "overpass_v2.json")
SCALE_1TO1 = True                         # set from argv in __main__
# KGMU fallback when the cache has no aeroway=runway: runway 01/19, ~10 deg true, 1525 x 30 m
KGMU = (34.8483, -82.3500, 10.0, 1525.0, 30.0)
# Buildings only inside hubs (s,w,n,e); corridors get roads/trail only.
HUBS = {
    "downtown": (34.835, -82.435, 34.8724, -82.385),
    "furman": (34.9147, -82.45, 34.9345, -82.43),
    "travelers_rest": (34.9570, -82.455, 34.9760, -82.43),
}
# North-south compression, in true z meters (north is negative). Each band: (z_start, factor)
# applies from z_start northwards until the next band. Hubs 1, corridors 1/4.
BANDS = [(-3000, 0.25), (-7700, 1.0), (-9900, 0.25), (-12400, 1.0)]


def compress_z(z):
    if SCALE_1TO1 or z >= -3000:
        return z
    out, prev, f = -3000.0, -3000.0, 0.25
    for start, fac in BANDS[1:] + [(-1e9, None)]:
        if z >= start:
            return out + (z - prev) * f
        out += (start - prev) * f
        prev, f = start, fac
    return out


def project_shape(geom):
    """Footprints keep their true shape: only the centroid goes through the corridor compression."""
    if SCALE_1TO1:
        return [project(p["lat"], p["lon"]) for p in geom]
    n = len(geom)
    clat, clon = sum(p["lat"] for p in geom) / n, sum(p["lon"] for p in geom) / n
    cx, cz = project(clat, clon)
    return [[round(cx + (p["lon"] - clon) * M_LON, 1), round(cz - (p["lat"] - clat) * M_LAT, 1)] for p in geom]


_TM = []  # lazy pyproj transformer (v2 only; v1 stays stdlib)


def project(lat, lon):
    if SCALE_1TO1:  # same TM frame as tools/bwg (data/geo/frame.json), so layers and heightmap line up
        if not _TM:
            from pyproj import Transformer
            _TM.append(Transformer.from_crs("EPSG:4326", f"+proj=tmerc +lat_0={LAT0} +lon_0={LON0} +k=1 +x_0=0 +y_0=0 "
                                            "+ellps=WGS84 +units=m +no_defs", always_xy=True))
        e, n = _TM[0].transform(lon, lat)
        return [round(e, 1), round(-n, 1)]
    x = (lon - LON0) * M_LON
    z = -(lat - LAT0) * M_LAT
    return [round(x, 1), round(compress_z(z), 1)]


def query():
    s, w, n, e = BBOX_V2 if SCALE_1TO1 else BBOX
    b = f"({s},{w},{n},{e})"
    hubs = "".join(f'way["building"]({a},{b_},{c},{d});' for a, b_, c, d in HUBS.values())
    if SCALE_1TO1:
        hubs = f'way["building"]{b};way["aeroway"~"^(runway|taxiway|apron)$"]{b};'
    return f"""[out:json][timeout:300];
(
  way["highway"~"^(motorway|trunk|primary|secondary|tertiary|unclassified|residential|living_street|pedestrian|cycleway)$"]{b};
  way["highway"]["name"~"Swamp Rabbit"]{b};
  rel["route"="bicycle"]{b};
  way["waterway"="river"]["name"="Reedy River"]{b};
  way["leisure"="park"]{b};
  way["natural"="water"]{b};
  {hubs}
);
out geom;"""


MIRRORS = ["https://overpass-api.de/api/interpreter", "https://overpass.kumi.systems/api/interpreter",
           "https://overpass-api.de/api/interpreter"]


def fetch(cache=CACHE, q=None):
    if os.path.exists(cache):
        return json.load(open(cache))
    data = urllib.parse.urlencode({"data": q or query()}).encode()
    for i, url in enumerate(MIRRORS):
        try:
            req = urllib.request.Request(url, data, headers={"User-Agent": "swamp-rabbit-surfers/0.1"})
            raw = urllib.request.urlopen(req, timeout=400).read()
            break
        except OSError as ex:
            print(f"{url}: {ex}", file=sys.stderr)
            if i == len(MIRRORS) - 1:
                raise
    os.makedirs(os.path.dirname(cache), exist_ok=True)
    open(cache, "wb").write(raw)
    return json.loads(raw)


def num(v):
    try:
        return float(str(v).split()[0].replace("m", ""))
    except (ValueError, IndexError):
        return None


def inside(m):  # relation members extend past the bbox; keep ways touching it
    s, w, n, e = BBOX_V2 if SCALE_1TO1 else BBOX
    return any(s <= p["lat"] <= n and w <= p["lon"] <= e for p in m["geometry"])


def mill_query(lms):
    boxes = "".join(f'way["building"]({l["lat"] - 0.0018},{l["lon"] - 0.0022},{l["lat"] + 0.0018},{l["lon"] + 0.0022});'
                    for l in lms if l.get("mill"))
    return f"[out:json][timeout:120];({boxes});out geom;"


def convert(osm):
    w = {"origin": [LAT0, LON0], "bands": [] if SCALE_1TO1 else BANDS, "scale_1to1": SCALE_1TO1, "roads": [], "trail": [], "river": [],
         "buildings": [], "parks": [], "water": [],
         "srt": [], "runways": [], "aprons": []}  # srt: indices into trail of the SRT relation's ways, in member order (mile markers)
    trail_ids, seen = set(), set()
    for el in osm["elements"]:
        if el["type"] == "relation":  # route=bicycle: take member way geometry as trail
            for m in el.get("members", []):
                if m["type"] == "way" and "geometry" in m and m["ref"] not in trail_ids and inside(m):
                    trail_ids.add(m["ref"])
                    if el.get("tags", {}).get("name") == "Swamp Rabbit Trail":
                        w["srt"].append(len(w["trail"]))
                    w["trail"].append([project(p["lat"], p["lon"]) for p in m["geometry"]])
    for el in osm["elements"]:
        if el["type"] != "way" or "geometry" not in el:
            continue
        t, pts = el.get("tags", {}), [project(p["lat"], p["lon"]) for p in el["geometry"]]
        if "Swamp Rabbit" in t.get("name", ""):
            if el["id"] not in trail_ids:
                trail_ids.add(el["id"])
                w["trail"].append(pts)
        elif el["id"] in trail_ids:
            pass
        elif t.get("aeroway") == "runway":
            w["runways"].append({"ref": t.get("ref", ""), "width": num(t.get("width")) or 30.0, "pts": pts})
        elif t.get("aeroway") == "apron" and pts[0] == pts[-1]:
            w["aprons"].append(pts[:-1])
        elif t.get("aeroway") == "taxiway":
            w.setdefault("taxiways", []).append(pts)
        elif t.get("aeroway") in ("hangar", "terminal") or t.get("building") in ("hangar", "terminal"):
            if pts[0] == pts[-1] and len(pts) > 3:  # KGMU: Codex hangar / terminal modules go on these footprints
                w.setdefault("aeroway_buildings", []).append({"kind": t.get("aeroway") or t.get("building"), "name": t.get("name", ""), "pts": pts[:-1]})
        elif "aeroway" in t:
            pass
        elif "building" in t:
            if el["id"] in seen:
                continue
            seen.add(el["id"])
            g = el["geometry"][:-1]
            clat, clon = sum(q["lat"] for q in g) / len(g), sum(q["lon"] for q in g) / len(g)
            hub = any(s_ <= clat <= n_ and w_ <= clon <= e_ for s_, w_, n_, e_ in HUBS.values())
            w["buildings"].append({"pts": project_shape(g), "type": t["building"], "hub": hub,
                                   "height": num(t.get("height")), "levels": num(t.get("building:levels"))})
        elif "highway" in t:
            w["roads"].append({"class": t["highway"], "name": t.get("name", ""), "pts": pts})
        elif t.get("waterway") == "river":
            w["river"].append(pts)
        elif t.get("leisure") == "park" and pts[0] == pts[-1]:
            w["parks"].append(pts[:-1])
        elif t.get("natural") == "water" and pts[0] == pts[-1]:
            w["water"].append(pts[:-1])
    if SCALE_1TO1 and not w["runways"]:  # no OSM aeroway data: one strip at KGMU's heading
        lat, lon, hdg, L, wd = KGMU
        cx, cz = project(lat, lon)
        dx, dz = math.sin(math.radians(hdg)) * L / 2, -math.cos(math.radians(hdg)) * L / 2
        w["runways"].append({"ref": "01/19", "width": wd, "synthetic": True,
                             "pts": [[round(cx - dx, 1), round(cz - dz, 1)], [round(cx + dx, 1), round(cz + dz, 1)]]})
    return w


ELEV = os.path.join(HERE, "..", "..", "data", "elevation")
HM_OUT = os.path.join(os.path.dirname(OUT), "heightmap_4m")


def heightmap(src=ELEV, lms=()):
    """data/elevation/heightmap_4m.png (16-bit) + .json -> game/data/heightmap_4m.bin (zlib'd half floats,
    meters relative to the Liberty Bridge ground) + .json. Godot's PNG loader drops 16-bit to 8-bit, hence this.
    No real heightmap yet: a synthetic 512x512 hill at 4 m/px centered on the origin (json "synthetic": true)."""
    import zlib
    import numpy as np
    png, js = os.path.join(src, "heightmap_4m.png"), os.path.join(src, "heightmap_4m.json")
    if os.path.exists(png) and os.path.exists(js):
        from PIL import Image
        meta = json.load(open(js))
        v = np.asarray(Image.open(png), dtype=np.float64)
        scale = meta.get("vertical_scale_m", meta.get("vertical_scale", meta["max_m"] - meta["min_m"]))
        m = meta["min_m"] + v / 65535.0 * scale
        frame = os.path.join(src, "..", "geo", "frame.json")
        ground = json.load(open(frame))["origin"]["ground_m"] if os.path.exists(frame) else None
        if ground is None:  # bridge pixel
            c = int((0 - meta.get("top_left_x_m", meta.get("offset_x_m", 0))) / meta["px_m"])
            r = int((0 - meta.get("top_left_z_m", meta.get("offset_z_m", 0))) / meta["px_m"])
            ground = float(m[r, c])
    else:  # ponytail: synthetic test terrain until tools/bwg delivers
        meta = {"min_m": 280.0, "max_m": 330.0, "px_m": 4.0, "width": 512, "height": 512, "synthetic": True,
                "origin_lat": LAT0, "origin_lon": LON0, "top_left_x_m": -1024.0, "top_left_z_m": -1024.0}
        gx, gz = np.meshgrid(np.arange(512) * 4.0 - 1022, np.arange(512) * 4.0 - 1022)
        m = 280.0 + 50.0 * np.exp(-((gx - 400) ** 2 + (gz + 400) ** 2) / 2 / 250.0 ** 2) + 10.0 * np.sin(gx / 90.0)
        ground = 280.0
    rel = m - ground
    tunnel_cut(rel, meta, lms)
    rel = rel.astype("<f2")
    out = dict(meta, ground_m=round(ground, 3), rel_min=float(rel.min()), rel_max=float(rel.max()), rows=m.shape[0], cols=m.shape[1],
               top_left_x_m=meta.get("top_left_x_m", meta.get("offset_x_m", 0.0)), top_left_z_m=meta.get("top_left_z_m", meta.get("offset_z_m", 0.0)),
               format="zlib(float16 LE, row-major, north row first), meters above ground_m", bytes=rel.nbytes)
    open(HM_OUT + ".bin", "wb").write(zlib.compress(rel.tobytes(), 6))
    json.dump(out, open(HM_OUT + ".json", "w"), indent=1)
    return out


# Springer St tunnel (Codex glb: 40 m on local Z, portals at z = +-20, 6 m clear, roof 3.76 m). world_builder raises
# S Church St on an embankment over it; here the ground is cut to the tunnel floor so the trail goes through.
TUNNEL_HALF = (9.0, 24.0)  # m: the tube plus its wing walls (|x| < 9), out past each portal to the approach (|z| < 24)


def _tunnel_frame(lm):
    h = math.radians(lm["heading_deg"])  # Godot Basis(UP, -heading): local X = (cos h, sin h), local Z = (-sin h, cos h)
    ax, az = (math.cos(h), math.sin(h)), (-math.sin(h), math.cos(h))
    to_w = lambda lx, lz: (lm["x"] + lx * ax[0] + lz * az[0], lm["z"] + lx * ax[1] + lz * az[1])
    to_l = lambda x, z: ((x - lm["x"]) * ax[0] + (z - lm["z"]) * ax[1], (x - lm["x"]) * az[0] + (z - lm["z"]) * az[1])
    return to_w, to_l


def tunnel_cut(rel, meta, lms):
    """Lower the heightmap inside TUNNEL_HALF to the floor line between the two portal heights (terrain there, so
    the approaches meet the portals), 5 cm under it. Writes lm["floor_m"] = [north, south] for world_builder."""
    lm = next((l for l in lms if l["id"] == "springer_street_tunnel"), None)
    if lm is None:
        return
    import numpy as np
    to_w, to_l = _tunnel_frame(lm)
    tlx, tlz, px = meta.get("top_left_x_m", 0.0), meta.get("top_left_z_m", 0.0), meta["px_m"]

    def h(x, z):  # world_builder terrain.height(): pixel (i, j) at top_left + (i, j) * px, bilinear
        u, v = (x - tlx) / px, (z - tlz) / px
        i, j = int(u), int(v)
        fu, fv = u - i, v - j
        return float((rel[j, i] * (1 - fu) + rel[j, i + 1] * fu) * (1 - fv) + (rel[j + 1, i] * (1 - fu) + rel[j + 1, i + 1] * fu) * fv)
    hn, hs = h(*to_w(0, -20)), h(*to_w(0, 20))
    lm["floor_m"] = [round(hn, 3), round(hs, 3)]
    r = math.hypot(*TUNNEL_HALF) + px
    j0, j1 = int((lm["z"] - r - tlz) / px), int((lm["z"] + r - tlz) / px) + 1
    i0, i1 = int((lm["x"] - r - tlx) / px), int((lm["x"] + r - tlx) / px) + 1
    for j in range(j0, j1 + 1):
        for i in range(i0, i1 + 1):
            lx, lz = to_l(tlx + i * px, tlz + j * px)
            if abs(lx) < TUNNEL_HALF[0] and abs(lz) < TUNNEL_HALF[1]:
                rel[j, i] = min(rel[j, i], hn + (hs - hn) * (lz + 20) / 40 - 0.05)


def springer(world, lms):
    """OSM's two short Springer Street ways are the underpass itself (the tunnel has a bollard: no cars), so they leave
    the road net, and a synthetic trail connector joins the SRT: from the nearest trail chain end (~330 m west) across
    S Church St, east along its south side (clear of the sidewalk and the houses), through the tunnel on its axis and
    14 m out of the north portal. Appended to trail + srt (ribbons, crowds, Three Parks graph, map); its index is
    world["connectors"]. The waypoints are in the tunnel frame (x along Church St, z along the tunnel)."""
    lm = next((l for l in lms if l["id"] == "springer_street_tunnel"), None)
    if lm is None or not world.get("trail"):
        return 0.0
    c = (lm["x"], lm["z"])
    world["roads"] = [r for r in world["roads"] if not (r.get("name") == "Springer Street" and all(math.dist(p, c) < 40.0 for p in r["pts"]))]
    to_w, to_l = _tunnel_frame(lm)
    start = min((l[e] for l in world["trail"] for e in (0, -1)), key=lambda p: math.dist(p, c))
    sx, sz = to_l(*start)
    local = [(sx + 2, 12.0), (sx + 8, 23.5), (-60.0, 23.5), (-9.0, 23.5), (-3.5, 24.0), (0.0, 23.0), (0.0, 20.2), (0.0, -20.2),
             (0.0, -26.0), (3.0, -34.0)]  # square into both portals, so the 4 m ribbon ends at the headwalls
    line = [list(start)] + [[round(q, 1) for q in to_w(*p)] for p in local]
    world["connectors"] = [len(world["trail"])]
    world.setdefault("srt", []).append(len(world["trail"]))
    world["trail"].append(line)
    return round(sum(math.dist(a, b) for a, b in zip(line, line[1:])), 1)


GEO = os.path.join(HERE, "..", "..", "data", "geo")  # tools/bwg exports (read only here)


def chain(lines, tol=1.0):
    """Join lines whose endpoints meet (within tol m) where exactly two ends meet, so the ribbon's U (meters
    along) runs on through the joint and the 2 m / 2 m dash keeps its phase. Junctions (3+ ends) break chains."""
    key = lambda p: (round(p[0] / tol), round(p[1] / tol))
    ends = {}
    for i, l in enumerate(lines):
        for e in (0, -1):
            ends.setdefault(key(l[e]), []).append(i)
    used, out = set(), []
    for i in range(len(lines)):
        if i in used:
            continue
        used.add(i)
        cur = list(lines[i])
        for grow_end in (True, False):  # extend forward from the tail, then backward from the head
            while True:
                p = cur[-1] if grow_end else cur[0]
                j = next((j for j in ends.get(key(p), []) if j not in used), None)
                if j is None or len(ends.get(key(p), [])) != 2:
                    break
                used.add(j)
                nxt = lines[j] if key(lines[j][0]) == key(p) else lines[j][::-1]
                cur = cur + nxt[1:] if grow_end else nxt[::-1][:-1] + cur
        out.append(cur)
    return out


def geo_layers(w):
    """v2: prefer the county/city layers from tools/bwg where they exist (docs/DATA_SOURCES.md):
    buildings.geojson footprints (+ OSM only where no county footprint covers the OSM centroid),
    srt_official.geojson as the trail (replaces OSM bike relations), duke_lighting.geojson (20,246 Duke Energy lights) as lamp posts.
    ponytail: roads, parks, water stay OSM for now (names/classes feed the v1 storefront + scatter rules)."""
    def load(name):
        f = os.path.join(GEO, name + ".geojson")
        return json.load(open(f))["features"] if os.path.exists(f) else None

    def ring(coords):
        return [project(lat, lon) for lon, lat, *_ in coords]

    def hub_of(lat, lon):
        return any(s_ <= lat <= n_ and w_ <= lon <= e_ for s_, w_, n_, e_ in HUBS.values())

    bl = load("buildings")
    if bl:
        from shapely import STRtree, Point, Polygon
        county = []
        for f in bl:
            g = f["geometry"]
            for poly in ([g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"]):
                ext = poly[0][:-1] if poly[0][0] == poly[0][-1] else poly[0]
                if len(ext) < 3:
                    continue
                lat = sum(q[1] for q in ext) / len(ext)
                lon = sum(q[0] for q in ext) / len(ext)
                h = f["properties"].get("height_ft")
                county.append({"pts": ring(ext), "type": "yes", "hub": hub_of(lat, lon), "src": "county",
                               "height": round(h * 0.3048, 1) if h else None, "levels": None})
        tree = STRtree([Polygon(b["pts"]) for b in county])
        osm = [b for b in w["buildings"] if len(b["pts"]) >= 3 and
               tree.query(Point(sum(q[0] for q in b["pts"]) / len(b["pts"]), sum(q[1] for q in b["pts"]) / len(b["pts"])), "within").size == 0]
        w["buildings"] = county + osm
    srt = load("srt_official")
    if srt:
        w["trail"] = chain([ring(f["geometry"]["coordinates"]) for f in srt if f["geometry"]["type"] == "LineString"])
        w["srt"] = list(range(len(w["trail"])))  # ponytail: chain order, so mile markers are approximate
    sw = load("sidewalks")
    if sw:  # county sidewalk centerlines -> concrete ribbons
        w["sidewalks"] = [ring(c) for f in sw if f["geometry"] for c in
                          ([f["geometry"]["coordinates"]] if f["geometry"]["type"] == "LineString" else f["geometry"]["coordinates"]) if len(c) >= 2]
    lamps = load("duke_lighting")
    if lamps:
        w["lamps"] = [project(f["geometry"]["coordinates"][1], f["geometry"]["coordinates"][0]) for f in lamps]
    return w


RESTAURANTS = os.path.join(GEO, "restaurants.geojson")


def restaurants():
    """Overpass amenity=restaurant|cafe|bar|ice_cream + shop=bakery in the v2 bounds -> data/geo/restaurants.geojson
    (the DB has no restaurants). Cached in cache/restaurants_overpass.json."""
    s, w_, n, e = BBOX_V2
    b = f"({s},{w_},{n},{e})"
    osm = fetch(os.path.join(HERE, "cache", "restaurants_overpass.json"),
                f'[out:json][timeout:120];(nwr["amenity"~"^(restaurant|cafe|bar|ice_cream)$"]{b};nwr["shop"="bakery"]{b};);out center;')
    feats = []
    for el in osm["elements"]:
        lat, lon = (el["lat"], el["lon"]) if "lat" in el else (el.get("center", {}).get("lat"), el.get("center", {}).get("lon"))
        t = el.get("tags", {})
        if lat is None or not t.get("name"):
            continue
        feats.append({"type": "Feature", "geometry": {"type": "Point", "coordinates": [lon, lat]},
                      "properties": {"name": t["name"], "kind": t.get("amenity") or t.get("shop"), "cuisine": t.get("cuisine"),
                                     "lat": lat, "lon": lon, "osm": f'{el["type"]}/{el["id"]}'}})
    json.dump({"type": "FeatureCollection", "features": feats}, open(RESTAURANTS, "w"), indent=0)
    return len(feats)


CONTENT = [("npc", "npcs"), ("npc", "dialogue"), ("activities", "quests"), ("activities", "restaurants"),
           ("activities", "hammock_spots"), ("activities", "tips"), ("activities", "parks"), ("neighborhoods", "profiles"),
           ("events", "events"), ("events", "events_content"), ("activities", "lore"), ("npc", "rides")]


def places(world):
    """res:// can't reach ../data, and the TM projection lives here: copy docs/CONTENT.md data into
    game/data/content/ and write game/data/places.json with Godot x/z for everything that has lat/lon:
    restaurants, hammock spots, BCycle stations, ambient OSM restaurants, and one Greenlink bus route per
    route_id (longest shape, merged) with the arc length of every stop within 20 m of it."""
    from shapely import LineString, Point, line_merge, MultiLineString
    root = os.path.join(HERE, "..", "..", "data")
    dst = os.path.join(os.path.dirname(OUT), "content")
    os.makedirs(dst, exist_ok=True)
    data = {}
    for d, n in CONTENT:
        data[n] = json.load(open(os.path.join(root, d, n + ".json")))
        json.dump(data[n], open(os.path.join(dst, n + ".json"), "w"), separators=(",", ":"))

    def xz(lat, lon):
        return project(lat, lon)

    def feats(name):
        f = os.path.join(GEO, name + ".geojson")
        return json.load(open(f))["features"] if os.path.exists(f) else []
    out = {"restaurants": {r["id"]: xz(r["lat"], r["lon"]) for r in data["restaurants"]["restaurants"]},
           "hammock_spots": {h["id"]: xz(h["lat"], h["lon"]) for h in data["hammock_spots"]["hammock_spots"]},
           "bcycle": [{"name": f["properties"]["name"], "xz": xz(f["geometry"]["coordinates"][1], f["geometry"]["coordinates"][0])} for f in feats("bcycle_stations")],
           "ambient_food": [{"name": f["properties"]["name"], "xz": xz(f["properties"]["lat"], f["properties"]["lon"])} for f in feats("restaurants")],
           "routes": []}
    # approx restaurants: snap to the nearest building centroid within 60 m (docs/CONTENT.md)
    cents = [(sum(q[0] for q in b["pts"]) / len(b["pts"]), sum(q[1] for q in b["pts"]) / len(b["pts"])) for b in world["buildings"]]
    for r in data["restaurants"]["restaurants"]:
        if r.get("approx"):
            p = out["restaurants"][r["id"]]
            c = min(cents, key=lambda c: (c[0] - p[0]) ** 2 + (c[1] - p[1]) ** 2)
            if math.dist(c, p) < 60:
                out["restaurants"][r["id"]] = [round(c[0], 1), round(c[1], 1)]
    stops = [(f["properties"]["name"], Point(*xz(f["geometry"]["coordinates"][1], f["geometry"]["coordinates"][0]))) for f in feats("transit_stops")]
    best = {}
    for f in feats("transit_routes"):
        g = f["geometry"]
        parts = [g["coordinates"]] if g["type"] == "LineString" else g["coordinates"]
        line = line_merge(MultiLineString([[xz(la, lo) for lo, la, *_ in c] for c in parts]))
        if line.geom_type != "LineString":
            line = max(line.geoms, key=lambda l: l.length)  # ponytail: longest connected piece
        rid = f["properties"]["route_id"]
        if rid not in best or line.length > best[rid][1].length:
            best[rid] = (f["properties"], line)
    for rid, (pr, line) in sorted(best.items()):
        at = sorted({round(line.project(pt), 1): n for n, pt in stops if line.distance(pt) < 20}.items())
        out["routes"].append({"id": rid, "name": pr.get("long_name") or rid, "color": pr.get("color") or "#2A6EBB",
                              "pts": [[round(x, 1), round(z, 1)] for x, z in line.simplify(1.0).coords],
                              "stops": [[a, n] for a, n in at]})
    # existing painted/protected lanes only (crowd cyclists ride them); sharrows and planned lanes are skipped
    out["bike_lanes"] = [[[round(q, 1) for q in xz(la, lo)] for lo, la, *_ in c] for f in feats("bike_lanes") if f["geometry"]
                         and f["properties"].get("status") == "EXISTING" and f["properties"].get("bike_type") != "SHARROW"
                         for c in ([f["geometry"]["coordinates"]] if f["geometry"]["type"] == "LineString" else f["geometry"]["coordinates"])]
    out.update(neighborhoods(world, data["profiles"]))
    out["parks"] = parks(data["parks"])
    park_entries(out["parks"], world)
    tc = feats("trail_counters")
    if tc:  # real counter sites (tools/bwg); else world_builder spaces six along the SRT
        out["trail_counters"] = [{"name": f["properties"]["name"], "xz": xz(f["properties"]["lat"], f["properties"]["lon"]),
                                  "heading": f["properties"].get("heading") or 0.0, "daily_avg": f["properties"].get("daily_avg"),
                                  "install_date": f["properties"].get("install_date", "")} for f in tc]
    json.dump(out, open(os.path.join(os.path.dirname(OUT), "places.json"), "w"), separators=(",", ":"))
    write_world(world)  # buildings / roads now carry "nb", churches flagged
    return {k: len(v) for k, v in out.items()}


def _norm(s):
    import re
    return re.sub("[^A-Z0-9]", "", str(s).upper())


def _rings(geom, simplify=3.0):
    """GeoJSON (Multi)Polygon -> exterior rings in Godot x/z, simplified (shapely) to `simplify` m."""
    from shapely import Polygon
    polys = [geom["coordinates"]] if geom["type"] == "Polygon" else geom["coordinates"]
    out = []
    for poly in polys:
        pts = [project(la, lo) for lo, la, *_ in poly[0]]
        if len(pts) >= 4:
            sp = Polygon(pts).simplify(simplify)
            if not sp.is_empty and sp.geom_type == "Polygon":
                out.append([[round(x, 1), round(z, 1)] for x, z in list(sp.exterior.coords)[:-1]])
    return out


def neighborhoods(world, profiles):
    """Neighborhood layer (docs/CONTENT.md profiles lookup): profile polygons = neighborhoods.geojson features whose
    `iconic` (or `name`) resolves to a profile, neighborhoods_manual.geojson, and boundaries.geojson neighborhoods;
    the other subdivision plats get the light treatment (a map name + the nearest profile). Every building and
    road gets "nb" = the profile polygon containing it (else the nearest within 150 m); churches are flagged on
    the largest OSM church footprints per polygon, else the church_count_hint largest corner lots; each polygon's
    entry sign goes where its highest-class road crosses the boundary."""
    from shapely import Polygon, MultiPolygon, Point, STRtree, LineString
    keys = {}
    for k, v in profiles.items():
        keys[_norm(k)] = k
        for a in v.get("aka", []):
            keys[_norm(a)] = k
    polys, plats = [], []
    for name in ("neighborhoods", "neighborhoods_manual", "boundaries"):
        f = os.path.join(GEO, name + ".geojson")
        if not os.path.exists(f):
            continue
        for ft in json.load(open(f))["features"]:
            pr = ft["properties"]
            if name == "boundaries" and pr.get("kind") != "neighborhood":
                continue
            key = keys.get(_norm(pr.get("iconic") or "")) or keys.get(_norm(pr.get("name") or ""))
            rings = _rings(ft["geometry"])
            if not rings:
                continue
            if key and key != "CLEVELAND PARK":  # a park, not a street grid (profiles note)
                polys.append({"key": key, "name": profiles[key]["display_name"], "rings": rings, "approx": bool(pr.get("approx"))})
            elif pr.get("name"):
                c = Polygon(rings[0]).centroid
                plats.append({"name": pr["name"].title() if pr["name"].isupper() else pr["name"], "c": [round(c.x, 1), round(c.y, 1)], "key": key})
    # profiles with no polygon in the data: a park of the same name (Paris Mountain -> the state park), else a
    # 700 m disc around their first notable place that is a landmark (Downtown -> Main Street); approx.
    have = {p["key"] for p in polys}
    lms = {l["id"]: l for l in json.load(open(os.path.join(os.path.dirname(OUT), "landmarks.json")))}
    pk_path = os.path.join(GEO, "parks.geojson")
    park_feats = json.load(open(pk_path))["features"] if os.path.exists(pk_path) else []
    for k, v in profiles.items():
        if k in have or k == "CLEVELAND PARK":
            continue
        rings = []
        for ft in park_feats:
            if _norm(ft["properties"]["name"]).startswith(_norm(k)):
                rings = _rings(ft["geometry"])
                break
        if not rings:
            lm = next((lms[pl] for pl in v.get("notable_places", []) if pl in lms), None)
            if lm:
                disc = Point(lm["x"], lm["z"]).buffer(700.0, 16)
                rings = [[[round(x, 1), round(z, 1)] for x, z in list(disc.exterior.coords)[:-1]]]
        if rings:
            polys.append({"key": k, "name": v["display_name"], "rings": rings, "approx": True, "synthesized": True})
    geoms = [MultiPolygon([Polygon(r) for r in p["rings"]]).buffer(0) for p in polys]
    for p, g in zip(polys, geoms):
        c = g.representative_point()
        p["c"] = [round(c.x, 1), round(c.y, 1)]
    tree = STRtree(geoms)

    def which(x, z):
        pt = Point(x, z)
        hit = tree.query(pt, "within")
        if len(hit):
            return int(min(hit, key=lambda i: geoms[i].area))  # the most specific polygon
        near = tree.query_nearest(pt, max_distance=150.0)
        return int(near[0]) if len(near) else -1
    cent = lambda pts: (sum(q[0] for q in pts) / len(pts), sum(q[1] for q in pts) / len(pts))
    for b in world["buildings"]:
        b["nb"] = which(*cent(b["pts"]))
    for r in world["roads"]:
        r["nb"] = which(*r["pts"][len(r["pts"]) // 2])
    for pl in plats:  # light treatment: nearest profile polygon's profile
        if not pl["key"] and polys:
            i = which(*pl["c"])
            if i < 0:
                i = int(tree.query_nearest(Point(*pl["c"]))[0])
            pl["key"] = polys[i]["key"]
    # churches
    area = lambda pts: abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1]))) / 2
    by_nb = {}
    for i, b in enumerate(world["buildings"]):
        if b["nb"] >= 0:
            by_nb.setdefault(b["nb"], []).append(i)
    named = [LineString(r["pts"]) for r in world["roads"] if r.get("name") and len(r["pts"]) > 1]
    rtree = STRtree(named)
    for ni, p in enumerate(polys):
        want = int(profiles[p["key"]].get("church_count_hint", 0))
        idx = by_nb.get(ni, [])
        osm = sorted((i for i in idx if world["buildings"][i].get("type") in ("church", "chapel", "cathedral")), key=lambda i: -area(world["buildings"][i]["pts"]))
        pick = osm[:max(want, 1)] if osm else []
        if not pick and want:
            corner = [i for i in idx if 250 <= area(world["buildings"][i]["pts"]) <= 3000 and
                      len(rtree.query(Point(*cent(world["buildings"][i]["pts"])).buffer(30.0))) >= 2]
            pick = sorted(corner, key=lambda i: -area(world["buildings"][i]["pts"]))[:want]
        for i in pick:
            world["buildings"][i]["church"] = True
        p["churches"] = len(pick)
    rank = {"trunk": 6, "primary": 5, "secondary": 4, "tertiary": 3, "residential": 2, "unclassified": 1}
    for p, g in zip(polys, geoms):
        best = None
        for r in world["roads"]:
            rk = rank.get(r["class"], 0)
            if rk == 0 or (best and rk < best[0]) or len(r["pts"]) < 2:
                continue
            ln = LineString(r["pts"])
            if not ln.intersects(g.boundary) or ln.distance(g) > 1.0:
                continue
            x = ln.intersection(g.boundary)
            q = x if x.geom_type == "Point" else (list(x.geoms)[0] if hasattr(x, "geoms") else x.centroid)
            if best is None or rk > best[0]:
                best = (rk, [round(q.x, 1), round(q.y, 1)])
        p["entry"] = best[1] if best else p["c"]
    return {"neighborhoods": polys, "plats": plats}


def parks(pdata):
    """data/geo/parks.geojson + data/activities/parks.json -> Park Finder zones (docs/CONTENT.md: blurb or a
    template chosen by crc32(name) mod 12)."""
    import zlib
    from shapely import Polygon
    f = os.path.join(GEO, "parks.geojson")
    out = []
    for ft in (json.load(open(f))["features"] if os.path.exists(f) else []):
        pr = ft["properties"]
        rings = _rings(ft["geometry"], 2.0)
        if not rings:
            continue
        info = pdata.get("parks", {}).get(pr["name"], {})
        disp = info.get("display_name") or pr["name"].title()
        blurb = info.get("blurb") or pdata["templates"][zlib.crc32(pr["name"].encode()) % len(pdata["templates"])].replace("{name}", disp)
        c = max((Polygon(r) for r in rings), key=lambda g: g.area).representative_point()
        out.append({"name": pr["name"], "display": disp, "class": pr.get("park_class") or "neighborhood", "blurb": blurb,
                    "rings": rings, "c": [round(c.x, 1), round(c.y, 1)], "area_ha": pr.get("area_ha"), "owner": pr.get("owner") or "city",
                    "dog_park": bool(pr.get("dog_park")) or "DOG" in str(pr.get("amenities") or "").upper()})
    return out


def park_entries(parks_out, world):
    """Park sign spot per park: the boundary point nearest a named road (the entrance), or the centroid."""
    from shapely import Polygon, Point, LineString, STRtree
    from shapely.ops import nearest_points
    roads = [LineString(r["pts"]) for r in world["roads"] if r.get("name") and len(r["pts"]) > 1]
    tree = STRtree(roads)
    for pk in parks_out:
        g = max((Polygon(r) for r in pk["rings"]), key=lambda x: x.area).buffer(0)
        i = tree.query_nearest(g.boundary, max_distance=120.0)
        if len(i):
            a, b = nearest_points(g.boundary, roads[int(i[0])])
            pk["entry"] = [round(a.x, 1), round(a.y, 1)]
            pk["entry_dir"] = [round(b.x - a.x, 2), round(b.y - a.y, 2)]  # toward the road
        else:
            pk["entry"], pk["entry_dir"] = pk["c"], [0.0, -1.0]


def control_map(world, hm):
    """Terrain3D control map, same grid as the heightmap: uint32 per pixel (Terrain3D bit layout: base id
    << 27, overlay id << 22, blend << 14). 0 grass (default, parks, lawns), 1 forest floor (above 350 m and
    within 40 m of the Reedy), 2 bare dirt (5 m band along the trail). zlib'd to game/data/control_4m.bin."""
    import zlib
    import numpy as np
    from PIL import Image, ImageDraw
    W, H, px = hm["cols"], hm["rows"], hm["px_m"]
    x0, z0 = hm["top_left_x_m"], hm["top_left_z_m"]
    rel = np.frombuffer(zlib.decompress(open(HM_OUT + ".bin", "rb").read()), "<f2").reshape(H, W)
    ids = np.zeros((H, W), np.uint8)
    ids[rel + hm["ground_m"] > 350.0] = 1
    img = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(img)
    pix = lambda pts: [((x - x0) / px, (z - z0) / px) for x, z in pts]
    for line in world["river"]:
        d.line(pix(line), fill=1, width=int(80 / px))
    for poly in world["parks"]:
        if len(poly) >= 3:
            d.polygon(pix(poly), fill=3)  # parks back to grass, even on the mountain
    for line in world["trail"]:
        d.line(pix(line), fill=2, width=max(1, int(10 / px)))
    m = np.asarray(img)
    ids[m == 1] = 1
    ids[m == 3] = 0
    ids[m == 2] = 2
    ctl = ((ids.astype(np.uint32) << 27) | (ids.astype(np.uint32) << 22)).astype("<u4")
    open(os.path.join(os.path.dirname(OUT), "control_4m.bin"), "wb").write(zlib.compress(ctl.tobytes(), 6))
    return {n: int((ids == i).sum()) for i, n in enumerate(["grass", "forest", "dirt"])}


FALLS_GRID = os.path.join(ELEV, "falls_park_footprint.json")


def falls_grid(lms, hm):
    """data/elevation/falls_park_footprint.json for Codex: terrain height minus the Falls Park model's Y on a
    4 m grid in the model's local frame (X along the Liberty Bridge span, Z across, origin at the model
    origin). Same terrain sampler (bilinear, pixel (0,0) at top_left) and model Y (mean of the four
    footprint-corner heights) as game/world/world_builder.gd."""
    import zlib
    import numpy as np
    rel = np.frombuffer(zlib.decompress(open(HM_OUT + ".bin", "rb").read()), "<f2").reshape(hm["rows"], hm["cols"]).astype(float)
    x0, z0, px = hm["top_left_x_m"], hm["top_left_z_m"], hm["px_m"]

    def h(x, z):
        u = min(max((x - x0) / px, 0), hm["cols"] - 1.001)
        v = min(max((z - z0) / px, 0), hm["rows"] - 1.001)
        i, j, fu, fv = int(u), int(v), u - int(u), v - int(v)
        return (rel[j, i] * (1 - fu) + rel[j, i + 1] * fu) * (1 - fv) + (rel[j + 1, i] * (1 - fu) + rel[j + 1, i + 1] * fu) * fv
    lm = next(l for l in lms if l["id"] == "falls_park")
    a = -math.radians(lm["heading_deg"])
    world = lambda lx, lz: (lm["x"] + lx * math.cos(a) + lz * math.sin(a), lm["z"] - lx * math.sin(a) + lz * math.cos(a))
    corners = {"NW": (-62, -40), "NE": (62, -40), "SE": (62, 40), "SW": (-62, 40)}
    model_y = sum(h(*world(*c)) for c in corners.values()) / 4
    nx, nz, sp = 32, 20, 4.0
    ox, oz = -62.0, -38.0  # z: 20 rows x 4 m = 76 m, centred on the 80 m footprint
    grid = [[round(h(*world(ox + i * sp, oz + k * sp)) - model_y, 2) for i in range(nx)] for k in range(nz)]
    out = {"schema": "heights[k][i] = terrain height (m) minus the model's Y at model-local (x0 + i*spacing_m, "
                     "z0 + k*spacing_m); x along the bridge span (-62..62), z across (-38..38; the 80 m footprint's "
                     "outer 2 m strips are off-grid, see corners). Local frame = falls_park.glb with the landmark "
                     "heading (152.3 deg) applied at the Liberty Bridge origin. Positive = terrain above the model's Y 0.",
           "spacing_m": sp, "nx": nx, "nz": nz, "origin_local": [ox, oz], "model_y_m": round(model_y, 3),
           "heading_deg": lm["heading_deg"],
           "corners": {k: round(h(*world(*c)) - model_y, 2) for k, c in corners.items()},
           "heights": grid}
    json.dump(out, open(FALLS_GRID, "w"), indent=1)
    return out["corners"], out["model_y_m"]


def face_road(lm, roads):
    """Heading (deg clockwise from north) that points the landmark's -Z front at the nearest road
    segment; optional "face_road" in landmarks.json restricts the search to a road name."""
    px, pz = lm["x"], lm["z"]
    best = (1e18, 0.0)
    for r in roads:
        if r["class"] == "motorway" or (lm.get("face_road") and r.get("name") != lm["face_road"]):
            continue
        for (ax, az), (bx, bz) in zip(r["pts"], r["pts"][1:]):
            dx, dz = bx - ax, bz - az
            L2 = dx * dx + dz * dz or 1e-9
            u = max(0.0, min(1.0, ((px - ax) * dx + (pz - az) * dz) / L2))
            cx, cz = ax + u * dx - px, az + u * dz - pz
            d2 = cx * cx + cz * cz
            if d2 < best[0]:
                if d2 < 1.0:  # standing on the road: face perpendicular to it
                    cx, cz = -dz, dx
                best = (d2, math.degrees(math.atan2(cx, -cz)) % 360)
    return round(best[1], 1)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--scale-1to1", dest="one", action="store_true", default=True, help="v2 default: no corridor compression")
    ap.add_argument("--v1", dest="one", action="store_false", help="v1 corridor compression + hub-only buildings")
    SCALE_1TO1 = ap.parse_args().one
    lm_path = os.path.join(os.path.dirname(OUT), "landmarks.json")
    try:
        osm = fetch(CACHE_V2 if SCALE_1TO1 else CACHE)
        osm["elements"] += fetch(MILL_CACHE, mill_query(json.load(open(lm_path))))["elements"]
        world = convert(osm)
        if SCALE_1TO1:
            world = geo_layers(world)
    except Exception as ex:  # ponytail: any fetch failure -> fixture, rerun when online
        print(f"Overpass unreachable ({ex}); using {FIXTURE}", file=sys.stderr)
        world = json.load(open(FIXTURE))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    # landmarks.json: lat/lon is the source; add game x/z
    lms = json.load(open(lm_path))
    for lm in lms:
        lm["x"], lm["z"] = project(lm["lat"], lm["lon"])
        if lm.get("heading_auto") or not lm.get("heading_deg"):  # non-zero hand value wins
            lm["heading_deg"], lm["heading_auto"] = face_road(lm, world["roads"]), True
    by_id = {lm["id"]: lm for lm in lms}
    for lm in lms:  # "same_as": share another landmark's origin + heading exactly (falls_park = liberty_bridge)
        if lm.get("same_as"):
            src = by_id[lm["same_as"]]
            lm["x"], lm["z"], lm["heading_deg"] = src["x"], src["z"], src["heading_deg"]
            lm.pop("heading_auto", None)
    if SCALE_1TO1:
        print("springer tunnel trail connector m", springer(world, lms))
    write_world(world)
    json.dump(lms, open(lm_path, "w"), indent=1)
    if SCALE_1TO1:
        try:
            print("restaurants", restaurants())
        except OSError as ex:  # ponytail: offline is fine, rerun later
            print(f"restaurants: Overpass unreachable ({ex})", file=sys.stderr)
        hm = heightmap(lms=lms)
        json.dump(lms, open(lm_path, "w"), indent=1)  # + springer_street_tunnel floor_m (tunnel_cut)
        print("heightmap %dx%d synthetic=%s rel %.1f..%.1f m" % (hm["cols"], hm["rows"], hm.get("synthetic", False), hm["rel_min"], hm["rel_max"]))
        print("control map px", control_map(world, hm))
        print("falls grid corners, model y", falls_grid(lms, hm))
        print("places", places(world))
    print({k: len(v) for k, v in world.items() if isinstance(v, list)}, os.path.getsize(OUT), "bytes")
    if SCALE_1TO1:
        print("srt_official lines chained into %d trail ribbons" % len(world["trail"]))
