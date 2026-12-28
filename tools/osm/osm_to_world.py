#!/usr/bin/env python3
"""OSM (Overpass) -> game/data/world.json. Stdlib only.
Run: python3 tools/osm/osm_to_world.py            (v2 default: --scale-1to1, full bounds, buildings everywhere)
     python3 tools/osm/osm_to_world.py --v1       (v1 corridor compression, hub buildings only)"""
import argparse, json, math, os, sys, urllib.parse, urllib.request
import focus
import search_index

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.join(HERE, "cache", "overpass.json")
MILL_CACHE = os.path.join(HERE, "cache", "mills.json")  # footprints around mill landmarks outside the hubs
OUT = os.path.join(HERE, "..", "..", "game", "data", "world.json")
BLD_OUT = os.path.join(os.path.dirname(OUT), "buildings.json")  # footprints: only world_builder reads them (at build)
EXTRA_LAKES = os.path.join(HERE, "..", "..", "game", "interact", "lakes.json")


def filter_water_buildings(world, extra_lakes=None):
    """Drop generic footprints wholly in open water, including supplemental lakes.

    Furman Lake is drawn by interact/swim.gd rather than OSM world.water, so
    building generation must read the same supplemental shoreline. Requiring
    the entire footprint to be at least 5 m offshore preserves shoreline lots.
    Authored landmarks/bridges are separate data; explicit water structures stay.
    Returns the removed records, without reordering any retained footprint.
    """
    from shapely import STRtree
    from shapely.geometry import Polygon
    if extra_lakes is None:
        extra_lakes = []
        if world.get("scale_1to1", False) and os.path.exists(EXTRA_LAKES):
            extra_lakes = [lake["pts"] for lake in json.load(open(EXTRA_LAKES)).get("lakes", [])]
    waters = []
    for ring in list(world.get("water", [])) + list(extra_lakes):
        if len(ring) < 3:
            continue
        polygon = Polygon(ring)
        if not polygon.is_valid:
            continue
        interior = polygon.buffer(-5.0)
        if not interior.is_empty:
            waters.append(interior)
    if not waters:
        return []
    tree = STRtree(waters)
    retained, removed = [], []
    water_structures = {"bridge", "roof", "gazebo", "pavilion", "boathouse", "houseboat", "floating_home", "temple", "shrine"}
    for building in world.get("buildings", []):
        if building.get("type", "") in water_structures or len(building.get("pts", [])) < 3:
            retained.append(building)
            continue
        footprint = Polygon(building["pts"])
        if footprint.is_valid and any(waters[i].covers(footprint) for i in tree.query(footprint)):
            removed.append(building)
        else:
            retained.append(building)
    world["buildings"] = retained
    return removed


def write_world(world):
    """world.json without the 108k footprints (26 MB of the 30: main, weather and events parse world.json and main
    keeps it for the map) + buildings.json, one footprint object per line (JSON lines, so the builder parses one at
    a time instead of holding the whole tree); `churches` = centroids of church footprints (Audio bells)."""
    filter_water_buildings(world)
    rest = {k: v for k, v in world.items() if k != "buildings"}
    rest["churches"] = [[sum(q[0] for q in b["pts"]) / len(b["pts"]), sum(q[1] for q in b["pts"]) / len(b["pts"])]
                        for b in world.get("buildings", []) if b.get("type", "") == "church"]
    json.dump(rest, open(OUT, "w"), separators=(",", ":"))
    write_buildings(world.get("buildings", []))


def write_buildings(buildings):
    with open(BLD_OUT, "w") as f:
        for building in buildings:
            f.write(json.dumps(building, separators=(",", ":")) + "\n")
    write_buildings_bin(buildings)


def write_buildings_bin(blds):
    """game/data/buildings.bin (perf round, docs/CHECKPOINT-perf.md): the same footprints as buildings.json in packed
    little-endian arrays, read by world_builder._footprints() in one pass without JSON (the json stage was ~4.5 s and
    ~136 MB of Dictionaries). Layout: b"SRB1", u32 n, u32 total points, u32 string count, strings (u16 length + utf-8),
    u32 point offsets[n + 1], u16 type index[n], u16 src index[n] (0xFFFF = no src), u8 flags[n] (1 hub, 2 church,
    4 height null, 8 levels null), f32 height[n], f32 levels[n], i32 nb[n], f64 x/z pairs[total points]."""
    import struct
    strings, sidx = [], {}

    def si(v):
        if v not in sidx:
            sidx[v] = len(strings)
            strings.append(v)
        return sidx[v]
    offs, types, srcs, flags, hs, lvs, nbs, xy = [0], [], [], [], [], [], [], []
    for b in blds:
        pts = b["pts"]
        for q in pts:
            xy.extend((float(q[0]), float(q[1])))
        offs.append(offs[-1] + len(pts))
        types.append(si(str(b.get("type", ""))))
        srcs.append(si(str(b["src"])) if "src" in b and b["src"] is not None else 0xFFFF)
        fl = (1 if b.get("hub") else 0) | (2 if b.get("church") else 0)
        fl |= 4 if b.get("height") is None else 0
        fl |= 8 if b.get("levels") is None else 0
        flags.append(fl)
        hs.append(float(b.get("height") or 0.0))
        lvs.append(float(b.get("levels") or 0.0))
        nbs.append(int(b.get("nb", -1)))
    n = len(blds)
    out = bytearray(b"SRB1") + struct.pack("<III", n, offs[-1], len(strings))
    for st in strings:
        e = st.encode("utf-8")
        out += struct.pack("<H", len(e)) + e
    out += struct.pack("<%dI" % (n + 1), *offs)
    out += struct.pack("<%dH" % n, *types) + struct.pack("<%dH" % n, *srcs) + struct.pack("<%dB" % n, *flags)
    out += struct.pack("<%df" % n, *hs) + struct.pack("<%df" % n, *lvs) + struct.pack("<%di" % n, *nbs)
    out += struct.pack("<%dd" % len(xy), *xy)
    open(os.path.splitext(BLD_OUT)[0] + ".bin", "wb").write(bytes(out))
FIXTURE = os.path.join(HERE, "fixture_world.json")

LAT0, LON0 = 34.84545, -82.40113          # Liberty Bridge (DESIGN.md)
M_LAT = 6371000 * math.pi / 180           # meters per degree latitude
M_LON = M_LAT * math.cos(math.radians(LAT0))
BBOX = (34.83, -82.46, 34.98, -82.38)     # s,w,n,e: Fluor Field/mills .. Travelers Rest (v1)
BBOX_V2 = (34.78, -82.50, 34.98, -82.30)  # DESIGN.md v2 bounds (widened round K): Travelers Rest .. KGMU and the east/south
CACHE_V2 = os.path.join(HERE, "cache", "overpass_v2.json")
# The existing SRT at River St runs beneath the bridge's west slab overhang.
# OSM tags the road span but omits the deck's full width; this local measure is
# the narrowest slab that covers the trail and both shoulders.
BRIDGE_DECK_WIDTH_M = {"45759467": 28.0}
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


DRIVABLE_HIGHWAYS = {"motorway", "trunk", "primary", "secondary", "tertiary", "unclassified", "residential", "living_street"}


def convert(osm):
    w = {"origin": [LAT0, LON0], "bands": [] if SCALE_1TO1 else BANDS, "scale_1to1": SCALE_1TO1, "roads": [], "trail": [], "river": [],
         "buildings": [], "parks": [], "water": [],
         "srt": [], "runways": [], "aprons": []}  # srt: indices into trail of the SRT relation's ways, in member order (mile markers)
    way_hw = {el["id"]: el.get("tags", {}).get("highway", "") for el in osm["elements"] if el["type"] == "way"}
    trail_ids, srt_seen, seen = set(), set(), set()
    for el in osm["elements"]:
        if el["type"] == "relation":  # route=bicycle: only non-drivable ways / SRT members become trail; never swallow drivable streets
            is_srt = el.get("tags", {}).get("name") == "Swamp Rabbit Trail"
            for m in el.get("members", []):
                if m["type"] != "way" or "geometry" not in m or not inside(m):
                    continue
                ref = m["ref"]
                drivable = way_hw.get(ref, "") in DRIVABLE_HIGHWAYS
                if not is_srt and drivable:
                    continue
                if ref in trail_ids or ref in srt_seen:
                    continue
                if drivable:
                    srt_seen.add(ref)
                else:
                    trail_ids.add(ref)
                if is_srt:
                    w["srt"].append(len(w["trail"]))
                w["trail"].append([project(p["lat"], p["lon"]) for p in m["geometry"]])
    for el in osm["elements"]:
        if el["type"] != "way" or "geometry" not in el:
            continue
        t, pts = el.get("tags", {}), [project(p["lat"], p["lon"]) for p in el["geometry"]]
        drivable = t.get("highway", "") in DRIVABLE_HIGHWAYS
        if "Swamp Rabbit" in t.get("name", "") and not drivable:
            if el["id"] not in trail_ids:
                trail_ids.add(el["id"])
                w["trail"].append(pts)
        elif el["id"] in trail_ids and not drivable:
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
            # Keep the grade-separation tags: flattening a bridge into the DEM
            # makes it driveable only where the terrain happens to be level.
            road = {"class": t["highway"], "name": t.get("name", ""), "pts": pts}
            if t.get("bridge"):
                road["bridge"] = t["bridge"]
            if str(el["id"]) in BRIDGE_DECK_WIDTH_M:
                road["bridge_deck_width_m"] = BRIDGE_DECK_WIDTH_M[str(el["id"])]
            if str(t.get("layer", "0")).lstrip("-").isdigit() and int(t.get("layer", "0")) != 0:
                road["layer"] = int(t["layer"])
            w["roads"].append(road)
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


def heightmap(src=ELEV, lms=(), world=None):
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
    if world is not None and not meta.get("synthetic"):
        print("landmark pads", landmark_pads(rel, meta, lms))
        print("river carve", river_carve(rel, meta, world, lms))
        print("railbed", railbed_grade(rel, meta, world, lms))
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


FURMAN_COLLEGE_WAY = ("1072519367", "12409467")  # roundabout stub, then the hill up from the SRT in Falls Park


def furman_college_way(world):
    """b33 (Bennett: "the path to McHan St can also go through Falls Park"): Furman College Way, the closed-to-car lane
    (OSM highway=service, bicycle=designated) from the Swamp Rabbit Trail at the south edge of Falls Park up the hill to
    the Howe St / University St / University Ridge roundabout. The OSM road query skips service ways, so it is added
    here from data/geo/osm_paths.geojson as class "cycleway" (no traffic.gd cars, asphalt look) 5 m wide ("width_m")
    and "grade": 0.08 (tools/osm/path_grade.py projects it like a street, onto <= 8 %). Its east end is the shared SRT vertex and its
    west end the roundabout's vertex, so story_routes.json joins it at both ends. Its east half (way 41373264) is the
    SRT itself and is not added. Returns the length in m (0 when the inputs are missing)."""
    if any(r.get("name") == "Furman College Way" for r in world.get("roads", [])):
        return 0.0
    f = os.path.join(GEO, "osm_paths.geojson")
    if not os.path.exists(f) or not world.get("trail"):
        return 0.0
    ways = {str(ft["properties"].get("way_id")): ft["geometry"]["coordinates"] for ft in json.load(open(f))["features"]
            if str(ft["properties"].get("way_id")) in FURMAN_COLLEGE_WAY and ft["geometry"]["type"] == "LineString"}
    if len(ways) != 2:
        return 0.0
    to = lambda c: [round(v, 1) for v in project(c[1], c[0])]
    stub = [to(c) for c in ways["1072519367"]]   # from the hill's top (shared node) to the roundabout
    hill = [to(c) for c in ways["12409467"]]     # from the hill's top down to the SRT
    if math.dist(stub[0], hill[0]) > 1.0:
        return 0.0
    line = stub[::-1] + hill[1:]  # roundabout -> hill top -> SRT
    ring = min((q for r in world["roads"] if r["class"] not in ("pedestrian", "cycleway") for q in r["pts"]),
               key=lambda q: math.dist(q, line[0]))
    trail = min((q for l in world["trail"] for q in l), key=lambda q: math.dist(q, line[-1]))
    if math.dist(ring, line[0]) > 3.0 or math.dist(trail, line[-1]) > 6.0:
        return 0.0
    line[0] = list(ring)
    line[-1] = list(trail)  # OSM's node is 3.5 m off the SRT polyline's vertex: share the vertex itself
    world["roads"].append({"class": "cycleway", "name": "Furman College Way", "pts": line, "nb": -1, "width_m": 5.0,
                           "grade": 0.08, "access": "no_cars", "osm": list(FURMAN_COLLEGE_WAY)})
    return round(sum(math.dist(a, b) for a, b in zip(line, line[1:])), 1)


def furman_only():
    """Patch the checked-in game/data/world.json with furman_college_way() without a full rebuild (no Overpass)."""
    world = json.load(open(OUT))
    n = furman_college_way(world)
    if n:
        json.dump(world, open(OUT, "w"), separators=(",", ":"))
    return n


SOUTH_HUDSON_WAY = 421540033
SOUTH_HUDSON_ENDPOINTS = ([-830.0, -469.7], [-968.0, -230.7])  # HUDSON_B -> Birnie St / N Markley St junction


def _nb_at(point, places_path=None):
    """Neighborhood index for a world [x, z] point, matching neighborhoods()."""
    p = places_path or os.path.join(os.path.dirname(OUT), "places.json")
    if not os.path.exists(p):
        return -1
    nbs = json.load(open(p)).get("neighborhoods", [])
    if not nbs:
        return -1
    from shapely import STRtree
    from shapely.geometry import MultiPolygon, Point, Polygon
    geoms = [MultiPolygon([Polygon(r) for r in nb["rings"]]).buffer(0) for nb in nbs]
    tree = STRtree(geoms)
    pt = Point(point[0], point[1])
    hit = tree.query(pt, "within")
    if len(hit):
        return int(min(hit, key=lambda i: geoms[i].area))
    near = tree.query_nearest(pt, max_distance=150.0)
    return int(near[0]) if len(near) else -1


def south_hudson_way(world, cache=CACHE_V2, places_path=None):
    """Restore South Hudson Street south of the Reedy River (OSM way 421540033), which a route=bicycle relation
    (Augusta Road Bike Boulevard) previously swallowed in convert(). Projects from overpass_v2.json, pins HUDSON_B
    and the Birnie St / N Markley St junction, assigns nb, and appends idempotently without reordering existing roads."""
    a, b = SOUTH_HUDSON_ENDPOINTS
    for r in world.get("roads", []):
        pts = r.get("pts") or []
        if len(pts) >= 2 and (
            (math.dist(pts[0], a) < 1.0 and math.dist(pts[-1], b) < 1.0)
            or (math.dist(pts[0], b) < 1.0 and math.dist(pts[-1], a) < 1.0)
        ):
            return 0.0
    if not os.path.exists(cache):
        return 0.0
    osm = json.load(open(cache))
    el = next(
        (e for e in osm.get("elements", []) if e.get("type") == "way" and e.get("id") == SOUTH_HUDSON_WAY and "geometry" in e),
        None,
    )
    if el is None:
        return 0.0
    pts = [project(p["lat"], p["lon"]) for p in el["geometry"]]
    if len(pts) < 2:
        return 0.0
    if math.dist(pts[0], b) < math.dist(pts[0], a):
        pts.reverse()
    if math.dist(pts[0], a) > 3.0 or math.dist(pts[-1], b) > 3.0:
        return 0.0
    pts[0] = list(a)
    pts[-1] = list(b)
    t = el.get("tags", {})
    nb = _nb_at(pts[len(pts) // 2], places_path)
    if nb < 0:
        nb = next((r.get("nb", -1) for r in world.get("roads", []) if r.get("name") == "South Hudson Street" and r.get("nb", -1) >= 0), -1)
    road = {"class": t.get("highway", "tertiary"), "name": t.get("name", "South Hudson Street"), "pts": pts, "nb": nb}
    if t.get("bridge"):
        road["bridge"] = t["bridge"]
    if str(t.get("layer", "0")).lstrip("-").isdigit() and int(t.get("layer", "0")) != 0:
        road["layer"] = int(t["layer"])
    world["roads"].append(road)
    return round(sum(math.dist(p, q) for p, q in zip(pts, pts[1:])), 1)


def south_hudson_only(out_path=OUT, places_path=None):
    """Patch world.json with south_hudson_way() without a full rebuild (no Overpass)."""
    world = json.load(open(out_path))
    n = south_hudson_way(world, places_path=places_path)
    if n:
        json.dump(world, open(out_path, "w"), separators=(",", ":"))
    return n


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
    paths = load("osm_paths")
    if paths:  # OSM highway=traffic_signals nodes (tools/bwg osm_paths keeps them as 2-point stubs): the real signals.
        # world_builder snaps each to its junction (docs/CHECKPOINT-pack.md); fire-station (emergency) signals are left out.
        w["signals"] = [project(f["geometry"]["coordinates"][0][1], f["geometry"]["coordinates"][0][0]) for f in paths
                        if str(f["properties"].get("way_id", "")).startswith("node-") and "traffic_signals" in str(f["properties"].get("highway"))
                        and (f["properties"].get("tags") or {}).get("traffic_signals") != "emergency" and f["geometry"]]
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


def places(world, focus_geom=None):
    """res:// can't reach ../data, and the TM projection lives here: copy docs/CONTENT.md data into
    game/data/content/ and write game/data/places.json with Godot x/z for everything that has lat/lon:
    restaurants, hammock spots, BCycle stations, ambient OSM restaurants, and one Greenlink bus route per
    route_id (longest shape, merged) with the arc length of every stop within 20 m of it."""
    from shapely import LineString, Point, Polygon, line_merge, MultiLineString
    root = os.path.join(HERE, "..", "..", "data")
    dst = os.path.join(os.path.dirname(OUT), "content")
    os.makedirs(dst, exist_ok=True)
    data = {}
    for d, n in CONTENT:
        data[n] = json.load(open(os.path.join(root, d, n + ".json")))
        json.dump(data[n], open(os.path.join(dst, n + ".json"), "w"), separators=(",", ":"))

    def xz(lat, lon):
        return project(lat, lon)

    def within(p):
        return focus_geom is None or focus_geom.covers(Point(p))

    def feats(name):
        f = os.path.join(GEO, name + ".geojson")
        return json.load(open(f))["features"] if os.path.exists(f) else []
    out = {"restaurants": {r["id"]: xz(r["lat"], r["lon"]) for r in data["restaurants"]["restaurants"] if within(xz(r["lat"], r["lon"]))},
           "hammock_spots": {h["id"]: xz(h["lat"], h["lon"]) for h in data["hammock_spots"]["hammock_spots"] if within(xz(h["lat"], h["lon"]))},
           "bcycle": [{"name": f["properties"]["name"], "xz": xz(f["geometry"]["coordinates"][1], f["geometry"]["coordinates"][0])} for f in feats("bcycle_stations") if within(xz(f["geometry"]["coordinates"][1], f["geometry"]["coordinates"][0]))],
           "ambient_food": [{"name": f["properties"]["name"], "xz": xz(f["properties"]["lat"], f["properties"]["lon"])} for f in feats("restaurants") if within(xz(f["properties"]["lat"], f["properties"]["lon"]))],
           "routes": []}
    # approx restaurants: snap to the nearest building centroid within 60 m (docs/CONTENT.md)
    cents = [(sum(q[0] for q in b["pts"]) / len(b["pts"]), sum(q[1] for q in b["pts"]) / len(b["pts"])) for b in world["buildings"]]
    for r in data["restaurants"]["restaurants"]:
        if r.get("approx") and r["id"] in out["restaurants"] and cents:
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
    if focus_geom is not None:
        # Clip visible outlines as well as their labels. Keep profile indices
        # stable: buildings and roads refer to the original polygon slots.
        def clipped_rings(rings):
            pieces = []
            for ring in rings:
                g = Polygon(ring).buffer(0).intersection(focus_geom)
                polys = [g] if g.geom_type == "Polygon" else list(getattr(g, "geoms", []))
                pieces.extend([[list(q) for q in list(poly.exterior.coords)[:-1]] for poly in polys
                               if poly.geom_type == "Polygon" and poly.area > 1])
            return pieces
        for key in ("neighborhoods", "parks"):
            for entry in out[key]:
                entry["rings"] = clipped_rings(entry["rings"])
                if entry["rings"] and not within(entry["c"]):
                    c = Polygon(max(entry["rings"], key=lambda r: Polygon(r).area)).representative_point()
                    entry["c"] = [round(c.x, 1), round(c.y, 1)]
            kept = [entry for entry in out[key] if entry["rings"]]
            if key == "neighborhoods":
                remap = {i: kept.index(entry) for i, entry in enumerate(out[key]) if entry["rings"]}
                for item in world["buildings"] + world["roads"]:
                    item["nb"] = remap.get(item.get("nb", -1), -1)
            out[key] = kept
        out["plats"] = [p for p in out["plats"] if within(p["c"])]
        # The source copy is only for spawned authored restaurants. Keep source
        # JSON under data/ untouched; quest gating owns dangling references.
        data["restaurants"]["restaurants"] = [r for r in data["restaurants"]["restaurants"] if r["id"] in out["restaurants"]]
        json.dump(data["restaurants"], open(os.path.join(dst, "restaurants.json"), "w"), separators=(",", ":"))
    park_entries(out["parks"], world)
    # trail counters: removed from the game everywhere (Bennett, world-content round); data/geo keeps the export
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
    park_geo = [Polygon(p) for p in world.get("parks", []) if len(p) >= 3]
    park_geo = [g if g.is_valid else g.buffer(0) for g in park_geo]
    ptree = STRtree(park_geo)
    lm_pts = [Point(l["x"], l["z"]) for l in json.load(open(os.path.join(os.path.dirname(OUT), "landmarks.json"))) if "x" in l]
    ltree = STRtree(lm_pts)

    def no_church(pts):
        g = Polygon(pts)
        g = g if g.is_valid else g.buffer(0)
        if any(park_geo[k].intersection(g).area > 0.3 * g.area for k in ptree.query(g)):
            return True
        return len(ltree.query(g.buffer(40.0))) > 0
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
            # world-content round: never a park building (Unity Park's The Commons warehouse was one) or a lot holding /
            # beside a landmark; a church-sized lot (<= 1500 m2, the 3000 m2 warehouses were picked first)
            corner = [i for i in idx if 250 <= area(world["buildings"][i]["pts"]) <= 1500 and
                      len(rtree.query(Point(*cent(world["buildings"][i]["pts"])).buffer(30.0))) >= 2 and
                      not no_church(world["buildings"][i]["pts"])]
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


# --- Land cover, canopy, carving (docs/CHECKPOINT-terrain.md) ------------------------------------------------------
# NLCD 2021 Tree Canopy Cover + Land Cover (tools/bwg/export_canopy.py -> data/geo/nlcd_*.tif, public domain) give
# canopy density and class everywhere; OSM natural=wood / landuse=forest / scrub / meadow / golf ... polygons (Overpass,
# ODbL, cached in cache/landcover_overpass.json) give crisp edges and lawns. Both feed the Terrain3D control map and
# game/data/canopy_8m.bin (world_builder's tree scatter).
NLCD_META = os.path.join(GEO, "nlcd_2021.json")
LC_CACHE = os.path.join(HERE, "cache", "landcover_overpass.json")
LC_BBOX = (34.745, -82.54, 35.004, -82.269)  # s,w,n,e: the whole road extent (TM x -12.5..12 km, z -17.5..11 km)
CANOPY_OUT = os.path.join(os.path.dirname(OUT), "canopy_8m")
CANOPY_GRID = (-12492.0, -17492.0, 8.0, 3063, 3562)  # x0, z0 (pixel corner), px, cols, rows: 4 m heightmap grid multiples
LC_KINDS = {  # OSM tag value -> land cover kind
    "wood": "wood", "forest": "wood", "scrub": "scrub", "heath": "scrub", "wetland": "wetland",
    "grassland": "meadow", "meadow": "meadow", "farmland": "meadow", "orchard": "meadow",
    "grass": "lawn", "cemetery": "lawn", "recreation_ground": "lawn", "village_green": "lawn", "golf_course": "lawn",
    "pitch": "lawn", "bare_rock": "rock", "scree": "rock", "nature_reserve": None}
TEX = ["lawn", "forest_floor", "dirt", "meadow", "rock", "gravel"]  # Terrain3D texture ids (game/world/terrain.gd MATS)
RIVER_D = 2.2        # m: water surface below the smoothed natural river profile
RIVER_HALF = 7.5     # m: minimum channel half width (world_builder's river ribbon is 14 m: it never climbs the bank)
BANK_SLOPE = 0.6     # rise per m from the water's edge (about 1:1.7, ~31 deg)
RIVER_MAX_CUT = 6.0  # m below the original ground, at most (the gorge below the falls)


def landcover_query():
    s, w, n, e = LC_BBOX
    b = f"({s},{w},{n},{e})"
    return f"""[out:json][timeout:300];
(
  way["natural"~"^(wood|scrub|heath|grassland|bare_rock|scree|wetland)$"]{b};
  rel["natural"~"^(wood|scrub|wetland|grassland)$"]{b};
  way["landuse"~"^(forest|meadow|grass|farmland|orchard|cemetery|recreation_ground|village_green)$"]{b};
  rel["landuse"~"^(forest|meadow|grass|farmland)$"]{b};
  way["leisure"~"^(golf_course|pitch)$"]{b};
  rel["leisure"="golf_course"]{b};
);
out geom;"""


def fetch_json(cache, q):
    """Overpass with mirrors and retries; only a parsed JSON answer is cached (busy servers answer HTML)."""
    import time
    if os.path.exists(cache):
        return json.load(open(cache))
    data = urllib.parse.urlencode({"data": q}).encode()
    last = None
    for attempt in range(6):
        url = MIRRORS[attempt % len(MIRRORS)]
        try:
            req = urllib.request.Request(url, data, headers={"User-Agent": "swamp-rabbit-surfers/0.1"})
            raw = urllib.request.urlopen(req, timeout=400).read()
            out = json.loads(raw)
            os.makedirs(os.path.dirname(cache), exist_ok=True)
            open(cache, "wb").write(raw)
            return out
        except (OSError, ValueError) as ex:
            last = ex
            print(f"{url}: {str(ex)[:120]}", file=sys.stderr)
            time.sleep(20)
    raise OSError(f"Overpass land cover: {last}")


def landcover_polys():
    """OSM land cover -> {kind: [shapely Polygon in the TM frame]} (ways closed rings; multipolygon relations
    assembled from their member ways, inners subtracted)."""
    from shapely import Polygon, LineString
    from shapely.ops import polygonize, unary_union
    try:
        osm = fetch_json(LC_CACHE, landcover_query())
    except OSError as ex:  # ponytail: offline -> NLCD only, rerun when Overpass answers
        print(f"land cover: {ex}", file=sys.stderr)
        return {}
    out = {}
    for el in osm["elements"]:
        t = el.get("tags", {})
        kind = LC_KINDS.get(t.get("natural")) or LC_KINDS.get(t.get("landuse")) or LC_KINDS.get(t.get("leisure"))
        if not kind:
            continue
        try:
            if el["type"] == "way" and "geometry" in el and len(el["geometry"]) >= 4 and el["geometry"][0] == el["geometry"][-1]:
                g = Polygon([project(p["lat"], p["lon"]) for p in el["geometry"]]).buffer(0)
            elif el["type"] == "relation":
                rings = {"outer": [], "inner": []}
                for m in el.get("members", []):
                    if m["type"] == "way" and "geometry" in m and len(m["geometry"]) >= 2:
                        rings["inner" if m.get("role") == "inner" else "outer"].append(LineString([project(p["lat"], p["lon"]) for p in m["geometry"]]))
                outer = unary_union(list(polygonize(unary_union(rings["outer"])))) if rings["outer"] else None
                if outer is None or outer.is_empty:
                    continue
                inner = unary_union(list(polygonize(unary_union(rings["inner"])))) if rings["inner"] else None
                g = outer.difference(inner) if inner is not None and not inner.is_empty else outer
            else:
                continue
        except Exception:  # broken OSM geometry: skip it
            continue
        if not g.is_empty:
            out.setdefault(kind, []).extend(list(g.geoms) if hasattr(g, "geoms") else [g])
    return out


def _rast(geoms, grid, lines_w=None):
    """Rasterize shapely (Multi)Polygons (or, with lines_w = width m, LineStrings) onto grid = (x0, z0, px, cols, rows)."""
    import numpy as np
    from PIL import Image, ImageDraw
    x0, z0, px, cols, rows = grid
    img = Image.new("L", (cols, rows), 0)
    d = ImageDraw.Draw(img)
    pix = lambda cs: [((x - x0) / px - 0.5, (z - z0) / px - 0.5) for x, z, *_ in cs]
    for g in geoms:
        for p in (g.geoms if hasattr(g, "geoms") else [g]):
            if lines_w is not None:
                cs = list(p.coords)
                if len(cs) >= 2:
                    d.line(pix(cs), fill=1, width=max(1, int(round(lines_w / px))))
            elif p.geom_type == "Polygon" and len(p.exterior.coords) >= 3:
                d.polygon(pix(p.exterior.coords), fill=1)
                for hole in p.interiors:
                    d.polygon(pix(hole.coords), fill=0)
    return np.asarray(img).astype(bool)


def nlcd_sample(grid):
    """NLCD TCC (percent, bilinear) and land cover class (nearest) at the pixel centres of grid, from the EPSG:5070
    rasters: the TM -> Albers transform is evaluated on a 64-pixel lattice and interpolated (smooth at this scale)."""
    import numpy as np
    from PIL import Image
    from pyproj import Transformer
    from scipy.ndimage import map_coordinates
    x0, z0, px, cols, rows = grid
    meta = json.load(open(NLCD_META))
    tcc = np.asarray(Image.open(os.path.join(GEO, "nlcd_tcc_2021.tif")), dtype=np.float32)
    lcc = np.asarray(Image.open(os.path.join(GEO, "nlcd_landcover_2021.tif")))
    tcc = np.where(tcc > 100, 0, tcc)  # 254/255 no-data
    tr = Transformer.from_crs(f"+proj=tmerc +lat_0={LAT0} +lon_0={LON0} +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m +no_defs", "EPSG:5070", always_xy=True)
    step = 64
    li = np.arange(0, cols + step, step, dtype=np.float64)
    lj = np.arange(0, rows + step, step, dtype=np.float64)
    LI, LJ = np.meshgrid(li, lj)
    ax, ay = tr.transform(x0 + (LI + 0.5) * px, -(z0 + (LJ + 0.5) * px))
    ex, ny = meta["top_left"]
    ci = (np.asarray(ax) - ex) / meta["px_m"] - 0.5  # source column (pixel-centre coordinates)
    rj = (ny - np.asarray(ay)) / meta["px_m"] - 0.5
    out_t = np.empty((rows, cols), np.float32)
    out_c = np.empty((rows, cols), np.uint8)
    for r0 in range(0, rows, 512):  # strips: bounded memory on the 4 m grid
        r1 = min(rows, r0 + 512)
        jj, ii = np.mgrid[r0:r1, 0:cols].astype(np.float32)
        q = [jj / step, ii / step]
        sc = map_coordinates(ci, q, order=1)
        sr = map_coordinates(rj, q, order=1)
        out_t[r0:r1] = map_coordinates(tcc, [sr, sc], order=1, mode="nearest")
        out_c[r0:r1] = map_coordinates(lcc, [np.rint(sr), np.rint(sc)], order=0, mode="nearest")
    return out_t, out_c


def _vnoise(shape, cell, seed):
    """Smooth value noise in [0, 1] (bicubic zoom of a random lattice): breaks the straight 30 m NLCD edges."""
    import numpy as np
    from scipy.ndimage import zoom
    rng = np.random.default_rng(seed)
    g = rng.random((shape[0] // cell + 3, shape[1] // cell + 3)).astype(np.float32)
    z = zoom(g, cell, order=3)
    return np.clip(z[:shape[0], :shape[1]], 0, 1)


def _smoothstep(a, b, x):
    import numpy as np
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def water_geoms(world):
    """Open water: OSM natural=water rings + county PLN_HYDRO_P areas; streams: county PLN_HYDRO_L lines (TM)."""
    from shapely import Polygon, LineString
    areas, streams = [], []
    for pts in world.get("water", []):
        if len(pts) >= 3:
            areas.append(Polygon(pts).buffer(0))
    f = os.path.join(GEO, "water.geojson")
    if os.path.exists(f):
        for ft in json.load(open(f))["features"]:
            g = ft["geometry"]
            if g is None:
                continue
            if ft["properties"].get("kind") == "area":
                for poly in ([g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"]):
                    if len(poly[0]) >= 4:
                        areas.append(Polygon([project(la, lo) for lo, la, *_ in poly[0]]).buffer(0))
            else:
                for c in ([g["coordinates"]] if g["type"] == "LineString" else g["coordinates"]):
                    if len(c) >= 2:
                        streams.append(LineString([project(la, lo) for lo, la, *_ in c]))
    return areas, streams


def fused_canopy(grid, world, lc, areas=None):
    """Canopy percent (float32) + NLCD class (uint8) on grid: NLCD TCC, raised to >= 62 % inside OSM woods (crisp
    edges) and to >= 35 % in OSM scrub, 0 on open water (NLCD 11 or mapped water)."""
    import numpy as np
    tcc, cls = nlcd_sample(grid)
    if lc.get("wood"):
        tcc = np.where(_rast(lc["wood"], grid), np.maximum(tcc, 62.0), tcc)
    if lc.get("scrub"):
        tcc = np.where(_rast(lc["scrub"], grid), np.maximum(tcc, 35.0), tcc)
    if areas is None:
        areas, _ = water_geoms(world)
    wet = _rast(areas, grid) | (cls == 11)
    tcc[wet] = 0.0
    return tcc, cls


def canopy_raster(world, lc):
    """game/data/canopy_8m.bin: zlib(uint8 [rows][cols][2]) = (canopy percent 0..100, NLCD 2021 class, with 90 =
    riparian: within 40 m of the Reedy or a county stream and canopy >= 25 %) on CANOPY_GRID (Godot x/z, 8 m, north row
    first, pixel (i, j) centre = x0 + (i + 0.5) * 8, z0 + (j + 0.5) * 8); world.json "canopy" = the grid. For
    world_builder's tree scatter (docs/CHECKPOINT-terrain.md hand-off): Godot reads it as Image.FORMAT_RG8."""
    import zlib
    import numpy as np
    from shapely import LineString
    grid = CANOPY_GRID
    areas, streams = water_geoms(world)
    can, cls = fused_canopy(grid, world, lc, areas)
    rip = _rast(streams + [LineString(l) for l in world["river"] if len(l) >= 2], grid, lines_w=80.0)
    cls = np.where(rip & (can >= 25) & (cls != 11), 90, cls).astype(np.uint8)
    out = np.dstack([np.clip(np.rint(can), 0, 100).astype(np.uint8), cls])
    open(CANOPY_OUT + ".bin", "wb").write(zlib.compress(out.tobytes(), 9))
    x0, z0, px, cols, rows = grid
    meta = {"file": "res://data/canopy_8m.bin", "format": "zlib(uint8 [rows][cols][2]: canopy %, NLCD class (90 = riparian)), north row first; Godot Image.FORMAT_RG8",
            "top_left_x_m": x0, "top_left_z_m": z0, "px_m": px, "cols": cols, "rows": rows, "bytes": int(out.nbytes),
            "source": "NLCD 2021 Tree Canopy Cover (USFS) + NLCD 2021 Land Cover (MRLC), public domain; OSM woods/scrub (ODbL) edges",
            "classes": {"41": "deciduous", "42": "evergreen", "43": "mixed", "90": "riparian / woody wetland", "52": "shrub",
                        "21": "developed open", "22": "developed low", "23": "developed medium", "24": "developed high",
                        "71": "grassland", "81": "pasture", "82": "crops", "11": "water", "31": "barren", "95": "herbaceous wetland"}}
    json.dump(meta, open(CANOPY_OUT + ".json", "w"), indent=1)
    world["canopy"] = {k: v for k, v in meta.items() if k != "classes"}
    fr = lambda m: round(float(m.mean()) * 100, 1)
    return {"mean_canopy_pct": round(float(can.mean()), 1), "forest_ge40_pct": fr(can >= 40), "riparian_pct": fr(cls == 90), "bytes_zlib": os.path.getsize(CANOPY_OUT + ".bin")}


def _falls_frame(lm):
    a = -math.radians(lm["heading_deg"])  # same as falls_grid / world_builder falls transform
    to_w = lambda lx, lz: (lm["x"] + lx * math.cos(a) + lz * math.sin(a), lm["z"] - lx * math.sin(a) + lz * math.cos(a))
    to_l = lambda x, z: ((x - lm["x"]) * math.cos(a) - (z - lm["z"]) * math.sin(a), (x - lm["x"]) * math.sin(a) + (z - lm["z"]) * math.cos(a))
    return to_w, to_l


FALLS_HALF_M = (62.0, 40.0)  # falls_park.glb footprint half extents (world_builder FALLS_HALF)
FALLS_WATER = {-40.0: -8.44, 40.0: -0.44}  # falls_park.glb `water` mesh Y at its local z = -40 / +40 edges (parsed from the glb)


def _bilinear(rel, meta):
    tlx, tlz, px = meta.get("top_left_x_m", 0.0), meta.get("top_left_z_m", 0.0), meta["px_m"]
    H, W = rel.shape

    def h(x, z):
        u = min(max((x - tlx) / px, 0), W - 1.001)
        v = min(max((z - tlz) / px, 0), H - 1.001)
        i, j = int(u), int(v)
        fu, fv = u - i, v - j
        return float((rel[j, i] * (1 - fu) + rel[j, i + 1] * fu) * (1 - fv) + (rel[j + 1, i] * (1 - fu) + rel[j + 1, i + 1] * fu) * fv)
    return h


def landmark_pads(rel, meta, lms):
    """Flatten the Codex layout pads (game/assets/v2/landmarks/<id>_layout.json "terrain_flat_pad_godot_m" or
    "terrain_flat_pads_godot_m": a model-local rect {min, max} or a list of rects / {polygon_ref: <key of a
    [[x, y, z], ...] footprint in the layout>, y} or {shape: circle, centre, radius, y}; optional blend_m) to the terrain height at the landmark origin (+ the pad's y), which is
    where world_builder puts the model's Y 0, feathered back to the natural ground over 12 m."""
    import numpy as np
    import shapely
    tlx, tlz, px = meta.get("top_left_x_m", 0.0), meta.get("top_left_z_m", 0.0), meta["px_m"]
    h = _bilinear(rel, meta)
    done = {}
    by_id = {l["id"]: l for l in lms}
    ldir = os.path.join(HERE, "..", "..", "game", "assets", "v2", "landmarks")
    feather = 12.0
    for fn in sorted(os.listdir(ldir)) if os.path.isdir(ldir) else []:
        if not fn.endswith("_layout.json"):
            continue
        lid = fn[:-len("_layout.json")]
        lay = json.load(open(os.path.join(ldir, fn)))
        pads = lay.get("terrain_flat_pads_godot_m", lay.get("terrain_flat_pad_godot_m", []))
        pads = pads if isinstance(pads, list) else [pads]
        lm = by_id.get(lid)
        if not pads or lm is None or "x" not in lm:
            continue
        shapes = []  # (shapely polygon in model-local x/z, y offset)
        for p in pads:
            if "polygon_ref" in p:
                ring = lay.get(p["polygon_ref"])
                ring = json.loads(ring) if isinstance(ring, str) else ring
                if ring and len(ring) >= 3:
                    shapes.append((shapely.Polygon([(q[0], q[2]) for q in ring]).buffer(0), float(p.get("y", 0.0)), float(p.get("blend_m", feather))))
            elif "min" in p and "max" in p:
                shapes.append((shapely.box(p["min"][0], p["min"][2], p["max"][0], p["max"][2]), float(p.get("y", 0.0)), float(p.get("blend_m", feather))))
            elif p.get("shape") == "circle":
                shapes.append((shapely.Point(p["centre"][0], p["centre"][2]).buffer(float(p["radius"])), float(p.get("y", 0.0)), float(p.get("blend_m", feather))))
        if not shapes:
            continue
        h0 = h(lm["x"], lm["z"])
        r = max(math.hypot(*[max(abs(v) for v in c) for c in zip(*[(b[0], b[1]) for b in [g.bounds[:2], g.bounds[2:]]])]) for g, _, _ in shapes) + feather + px
        j0, j1 = max(0, int((lm["z"] - r - tlz) / px)), min(rel.shape[0] - 1, int((lm["z"] + r - tlz) / px) + 1)
        i0, i1 = max(0, int((lm["x"] - r - tlx) / px)), min(rel.shape[1] - 1, int((lm["x"] + r - tlx) / px) + 1)
        J, I = np.mgrid[j0:j1 + 1, i0:i1 + 1]
        X, Z = tlx + I * px, tlz + J * px  # the samples terrain.height() interpolates (pixel (i, j) at top_left + (i, j) * px)
        a = math.radians(lm["heading_deg"])  # model local X = (cos a, sin a), local Z = (-sin a, cos a) (Basis(UP, -heading))
        LX = (X - lm["x"]) * math.cos(a) + (Z - lm["z"]) * math.sin(a)
        LZ = -(X - lm["x"]) * math.sin(a) + (Z - lm["z"]) * math.cos(a)
        pts = shapely.points(LX.ravel(), LZ.ravel())
        blk = rel[j0:j1 + 1, i0:i1 + 1].copy()
        out = blk.copy()
        for g, dy, fe in shapes:  # nearest pad wins; each feathers to the natural ground over its blend_m (12 m)
            d = shapely.distance(g, pts).reshape(X.shape)
            t = _smoothstep(0.0, fe, d)
            out = np.where(d < fe, (h0 + dy) * (1 - t) + out * t, out)
        rel[j0:j1 + 1, i0:i1 + 1] = out
        done[lid] = {"pads": len(shapes), "y": round(h0, 2), "moved_max_m": round(float(np.abs(blk - out).max()), 2)}
    return done


def river_carve(rel, meta, world, lms):
    """Carve the Reedy (world["river"], OSM) into the heightmap so its water sits in a channel: along each chained line
    (flow = downhill end to end) the water level is the running minimum of the natural ground (sampled every 2 m) minus
    RIVER_D, never more than RIVER_MAX_CUT below it; pinned to falls_park.glb's water where the river leaves / enters
    the Falls Park footprint (the gorge below the falls). The flat water surface covers the channel (a 7 m half width
    buffer + the mapped water areas it runs through, <= 35 m); banks rise BANK_SLOPE per m to the natural ground. Not
    carved: inside the falls footprint (the glb brings its gorge; its corner heights stay), within 6 m + half a road
    width of a road crossing (feathered over 25 m: the road stays level on its bridge fill)."""
    import numpy as np
    from scipy.ndimage import distance_transform_edt
    from shapely import LineString, Point, STRtree, unary_union
    tlx, tlz, px = meta.get("top_left_x_m", 0.0), meta.get("top_left_z_m", 0.0), meta["px_m"]
    H, W = rel.shape
    h = _bilinear(rel, meta)
    lines = [l for l in chain(world.get("river", [])) if len(l) >= 2]
    if not lines:
        return {}
    falls = next((l for l in lms if l["id"] == "falls_park" and "x" in l), None)
    f_w, f_l = _falls_frame(falls) if falls else (None, None)
    model_y = sum(h(*f_w(sx * FALLS_HALF_M[0], sz * FALLS_HALF_M[1])) for sx in (-1, 1) for sz in (-1, 1)) / 4 if falls else 0.0
    in_falls = lambda x, z: falls is not None and abs(f_l(x, z)[0]) <= FALLS_HALF_M[0] + 2 and abs(f_l(x, z)[1]) <= FALLS_HALF_M[1] + 2
    seeds = []  # (x, z, water level)
    for line in lines:
        L = LineString(line)
        n = max(2, int(L.length / 2.0) + 1)
        pts = [L.interpolate(i / (n - 1), normalized=True) for i in range(n)]
        xs = np.array([p.x for p in pts])
        zs = np.array([p.y for p in pts])
        hs = np.array([h(x, z) for x, z in zip(xs, zs)])
        if hs[:20].mean() < hs[-20:].mean():  # flow runs downhill: start at the high end
            xs, zs, hs = xs[::-1], zs[::-1], hs[::-1]
        ok = np.array([not in_falls(x, z) for x, z in zip(xs, zs)])
        wl = np.minimum.accumulate(np.where(ok, hs, np.inf)) - RIVER_D
        if falls is not None and not ok.all():
            lz = np.array([f_l(x, z)[1] for x, z in zip(xs, zs)])
            s = np.r_[0, np.cumsum(np.hypot(np.diff(xs), np.diff(zs)))]
            for edge, wy in FALLS_WATER.items():
                pin = model_y + wy - 0.1
                side = (lz * np.sign(edge) > FALLS_HALF_M[1]) & ok
                if not side.any():
                    continue
                k0 = np.flatnonzero(~ok)
                dist = np.array([np.abs(s[k] - s[k0]).min() for k in range(len(s))])
                if wy < -4:  # downstream (the plunge pool): the river never rises above the pool again
                    wl = np.where(side, np.minimum(wl, pin), wl)
                else:  # upstream: never below the falls' crest water (it flows into it), always under the ground
                    wl = np.where(side & (dist < 400.0), np.minimum(np.maximum(wl, pin), hs - 0.3), wl)
        wl = np.maximum(wl, hs - RIVER_MAX_CUT)
        # perf/polish round: the running minimum is a staircase (flat reaches, then a drop where the ground dips): a
        # 40 m moving average, kept non-increasing downstream and under the ground, gives a smooth fall of the water
        fin = np.isfinite(wl)
        if fin.sum() > 25:
            k = 20
            wf = np.where(fin, wl, np.nan)
            idx = np.flatnonzero(fin)
            wf = np.interp(np.arange(len(wf)), idx, wf[idx])
            sm = np.convolve(np.pad(wf, k, mode="edge"), np.ones(2 * k + 1) / (2 * k + 1), mode="valid")
            sm = np.minimum.accumulate(np.minimum(sm, hs - 0.6))
            wl = np.where(fin, np.maximum(np.minimum(sm, wl + 0.8), hs - RIVER_MAX_CUT), wl)
        seeds += [(x, z, w_) for x, z, w_, o in zip(xs, zs, wl, ok) if o and np.isfinite(w_)]
    if not seeds:
        return {}
    # rasterize: seed pixels carry the water level; EDT gives every pixel its nearest seed
    S = np.array(seeds)
    si = np.clip(np.rint((S[:, 0] - tlx) / px).astype(int), 0, W - 1)
    sj = np.clip(np.rint((S[:, 1] - tlz) / px).astype(int), 0, H - 1)
    pad = int(60 / px)
    i0, i1, j0, j1 = max(0, si.min() - pad), min(W, si.max() + pad + 1), max(0, sj.min() - pad), min(H, sj.max() + pad + 1)
    sub = rel[j0:j1, i0:i1]
    lvl = np.full(sub.shape, np.inf, np.float32)
    np.minimum.at(lvl, (sj - j0, si - i0), S[:, 2].astype(np.float32))
    seed = np.isfinite(lvl)
    dc, (nj, ni) = distance_transform_edt(~seed, return_indices=True)
    wl = lvl[nj, ni]
    from scipy.ndimage import gaussian_filter
    wl = gaussian_filter(wl, sigma=6.0 / px)  # the nearest-seed level jumps across bends: smoothed laterally
    # channel: 7 m buffer + mapped water areas along the river (<= 35 m from its line)
    rl = unary_union([LineString(l) for l in lines])
    areas, _ = water_geoms(world)
    near = [a.intersection(rl.buffer(35.0)) for a in areas if a.intersects(rl.buffer(20.0))]
    grid = (tlx + i0 * px - px / 2, tlz + j0 * px - px / 2, px, i1 - i0, j1 - j0)  # vertex-centred: pixel (i, j) centre at the heightmap sample
    # m from the water's edge (0 inside): the exact distance of each pixel centre to the channel geometry (the river line
    # buffered + the mapped water areas). An EDT of the rasterized channel was quantized to the 4 m grid, and the banks
    # came out as a triangular sawtooth along every diagonal reach (title vista, falls_park_lawn)
    import shapely
    geo = unary_union([rl.buffer(RIVER_HALF)] + [g for g in near if not g.is_empty])
    shapely.prepare(geo)
    J0, I0 = np.mgrid[j0:j1, i0:i1]
    near_px = (distance_transform_edt(~np.isfinite(lvl)) * px) < 80.0  # only round the river (the rest is untouched)
    dout = np.full(sub.shape, 1e9, np.float64)
    xs_, zs_ = (tlx + I0 * px)[near_px], (tlz + J0 * px)[near_px]
    dout[near_px] = shapely.distance(shapely.points(xs_, zs_), geo)
    chan = dout <= 0.0
    # banks: a rounded profile (cosine toe at the water, then BANK_SLOPE) meeting the natural ground in a smooth
    # minimum (no crease / terrace where the bank plane cuts the 4 m heightmap)
    toe = 3.0
    rise = np.where(dout < toe, 0.35 + BANK_SLOPE * dout * dout / (2.0 * toe), 0.35 + BANK_SLOPE * (dout - toe * 0.5))
    target = np.where(chan, wl, wl + rise)
    # keep: the falls footprint, road crossings (feathered)
    J, I = np.mgrid[j0:j1, i0:i1]
    X, Z = tlx + I * px, tlz + J * px
    keep = np.zeros(sub.shape, np.float32)  # 1 = untouched
    if falls is not None:
        h_ = -math.radians(falls["heading_deg"])
        LX = (X - falls["x"]) * math.cos(h_) - (Z - falls["z"]) * math.sin(h_)
        LZ = (X - falls["x"]) * math.sin(h_) + (Z - falls["z"]) * math.cos(h_)
        keep = np.maximum(keep, ((np.abs(LX) <= FALLS_HALF_M[0] + 8) & (np.abs(LZ) <= FALLS_HALF_M[1] + 8)).astype(np.float32))
    crossings = []
    rtree_lines = [LineString(r["pts"]) for r in world["roads"] if len(r["pts"]) >= 2 and r["class"] in ROAD_HALF]
    cls_of = [r["class"] for r in world["roads"] if len(r["pts"]) >= 2 and r["class"] in ROAD_HALF]
    tree = STRtree(rtree_lines)
    for k in tree.query(rl.buffer(1.0)):
        x = rtree_lines[k].intersection(rl)
        for p in (x.geoms if hasattr(x, "geoms") else [x]):
            if p.geom_type == "Point" and not in_falls(p.x, p.y):
                crossings.append((p.x, p.y, ROAD_HALF[cls_of[k]] + 6.0))
    for cx, cz, r0 in crossings:
        d = np.hypot(X - cx, Z - cz)
        keep = np.maximum(keep, 1.0 - _smoothstep(r0, r0 + 25.0, d))
    # world-content round (the title vista: a Greenlink bus in the river under the Liberty Bridge, the trail diving into
    # the gorge): every road and trail line running near the river keeps its ground outside the water itself (the
    # carve never cuts under a street or the trail; a trail crossing the water is a bridge over the carved channel)
    corr = []
    for r in world["roads"]:
        if len(r["pts"]) >= 2 and r["class"] in ROAD_HALF:
            corr.append((LineString(r["pts"]), ROAD_HALF[r["class"]] * 0.5 + 2.0))
    for l in world.get("trail", []):
        if len(l) >= 2:
            corr.append((LineString(l), 2.0 + 3.0))
    zone = rl.buffer(80.0)
    ctree = STRtree([c[0] for c in corr])
    xs_all, zs_all = X.ravel(), Z.ravel()
    outside = (dout > 0.5).ravel()
    if falls is not None:  # round the falls the glb's gorge meets the carve as before (its own paths; the city's S Main deck)
        LXf = (X - falls["x"]) * math.cos(-math.radians(falls["heading_deg"])) - (Z - falls["z"]) * math.sin(-math.radians(falls["heading_deg"]))
        LZf = (X - falls["x"]) * math.sin(-math.radians(falls["heading_deg"])) + (Z - falls["z"]) * math.cos(-math.radians(falls["heading_deg"]))
        outside &= ~((np.abs(LXf) <= FALLS_HALF_M[0] + 60) & (np.abs(LZf) <= FALLS_HALF_M[1] + 60)).ravel()
    for k in ctree.query(zone):
        ln, half = corr[k]
        b0 = ln.intersection(zone).bounds if ln.intersects(zone) else None
        if b0 is None or len(b0) < 4:
            continue
        m = (xs_all > b0[0] - half - 12) & (xs_all < b0[2] + half + 12) & (zs_all > b0[1] - half - 12) & (zs_all < b0[3] + half + 12) & outside
        if not m.any():
            continue
        d = shapely.distance(ln, shapely.points(xs_all[m], zs_all[m]))
        kv = keep.ravel()
        kv[m] = np.maximum(kv[m], 1.0 - _smoothstep(half, half + 10.0, d))
        keep = kv.reshape(keep.shape)
    active = dc * px < 60.0
    kk = 1.2  # m: smooth-min radius (polynomial smin)
    hh = np.clip(0.5 + 0.5 * (target - sub) / kk, 0.0, 1.0)
    smin = target * (1 - hh) + sub * hh - kk * hh * (1 - hh)
    new = np.where(active, np.where(chan, np.minimum(sub, target), np.minimum(sub, smin)), sub)
    cut0 = gaussian_filter(sub - new, sigma=1.0)  # soften the 4 m facets of the cut (the water stays level: chan re-pinned)
    new = np.where(chan, new, sub - np.maximum(cut0, 0.0))
    new = sub * keep + new * (1 - keep)
    cut = sub - new
    rel[j0:j1, i0:i1] = new
    return {"lines": len(lines), "seeds": len(seeds), "crossings_kept": len(crossings), "max_cut_m": round(float(cut.max()), 2),
            "carved_px": int((cut > 0.05).sum()), "falls_model_y": round(model_y, 3)}


# SRT railbed (Bennett: "the SRT is a railbed and rides flat except the incline approaching Willard St from the north and
# the Paperclip switchbacks"). Per chained trail line (>= 200 m, not the Springer tunnel connector): the natural profile
# every 2 m, low-passed over RAIL_LP m, then the grade-limited profile nearest to it (the midpoint of the lowest
# RAIL_GRADE-Lipschitz majorant and the highest minorant: every stretch at most RAIL_GRADE), pinned to the natural ground
# where a street crosses (the road stays level) and faded back to the natural ground in the RAIL_EXCEPT zones. The
# Paperclip is the one exception to that exception: its two road-level crossings bound a constant-grade ramp,
# sampled along the trail rather than across the 4 m DEM (which mixes the adjacent switchback legs).
# terrain corridor then gets cut / filled to that bed: flat over the trail + shoulders (RAIL_FLAT m from the centre
# line), banked at RAIL_BANK beyond; never inside the river's water, the falls footprint or the tunnel cut.
RAIL_GRADE = 0.03
RAIL_LP = 60.0
RAIL_FLAT = 2.0 + 3.0
RAIL_BANK = 0.6
RAIL_EXCEPT = [((-1383.0, -1017.0), 420.0, "Willard St approach from the north", "north"),  # the incline to Willard St
               ((1680.0, -625.0), 280.0, "the Paperclip switchbacks", "")]
PAPERCLIP_C = (1680.0, -625.0)
PAPERCLIP_ROADS = ("Richland Way", "Ebaugh Avenue")


def rail_except_w(x, z):
    """0 inside an exception zone (natural ground), 1 well outside it."""
    w_ = 1.0
    for (cx, cz), r, _, side in RAIL_EXCEPT:
        d = math.hypot(x - cx, z - cz)
        if side == "north" and z > cz + 20.0:
            continue
        w_ = min(w_, _smoothstep(r, r + 80.0, d))
    return w_


def paperclip_profile(L, h, roads):
    """Road-pinned SRT1860 climb, with wall records for the cut/fill at each paved edge.

    The complete 280 m exception circle also meets Lakehurst, East Washington and Laurens;
    a line across all five road levels would miss some crossings by over four metres. Richland
    and Ebaugh bound the actual two-hairpin climb. Values are Liberty-ground-relative metres.
    """
    from shapely import Point, LineString
    if L.distance(Point(PAPERCLIP_C)) > 20.0:
        return None
    ends = []
    for name in PAPERCLIP_ROADS:
        contacts = []
        for road in roads:
            if road.get("name") != name or len(road["pts"]) < 2:
                continue
            cut = L.intersection(LineString(road["pts"]))
            for q in (cut.geoms if hasattr(cut, "geoms") else [cut]):
                if q.geom_type == "Point" and q.distance(Point(PAPERCLIP_C)) < 280.0:
                    contacts.append((L.project(q), q))
        if len(contacts) != 1:
            raise ValueError(f"Paperclip {name}: expected one road-level trail contact, got {len(contacts)}")
        ends.append(contacts[0])
    (s0, p0), (s1, p1) = sorted(ends)
    if s1 - s0 < 250.0 or s1 - s0 > 450.0:
        raise ValueError(f"Paperclip crossing span changed: {s1 - s0:.1f} m")
    y0, y1 = h(p0.x, p0.y), h(p1.x, p1.y)
    grade = (y1 - y0) / (s1 - s0)
    if not 0.02 <= grade <= 0.08:
        raise ValueError(f"Paperclip road-pinned climb changed: {grade:.3%}")
    samples = []
    walls = {"left": [], "right": []}
    n = int(math.ceil((s1 - s0) / 2.0))
    for i in range(n + 1):
        s = s0 + (s1 - s0) * i / n
        p = L.interpolate(s)
        y = y0 + grade * (s - s0)
        samples.append([round(p.x, 3), round(p.y, 3), round(y, 4)])
        a = L.interpolate(max(0.0, s - 0.25))
        b = L.interpolate(min(L.length, s + 0.25))
        dx, dz = b.x - a.x, b.y - a.y
        length = math.hypot(dx, dz)
        for name, sign in (("left", 1.0), ("right", -1.0)):
            # Trail pavement is 4 m wide. Place the retaining face just outside its edge.
            x, z = p.x - sign * dz / length * 2.25, p.y + sign * dx / length * 2.25
            natural = h(x, z)
            delta = y - natural
            walls[name].append([round(x, 3), round(z, 3), round(max(y, natural), 4),
                                round(min(y, natural), 4), "fill" if delta > 0.6 else "cut" if delta < -0.6 else "none"])
    spans = []
    for side, rows in walls.items():
        current = None
        for row in rows + [[0, 0, 0, 0, "none"]]:
            mode = row[4]
            if current is not None and mode != current["mode"]:
                if len(current["samples"]) >= 2:
                    spans.append(current)
                current = None
            if mode != "none":
                if current is None:
                    current = {"side": side, "mode": mode, "samples": []}
                current["samples"].append(row[:4])
    return {"id": "srt1860_paperclip", "source": "SRT official trail chain, Richland Way to Ebaugh Avenue",
            "entry_road": PAPERCLIP_ROADS[0], "exit_road": PAPERCLIP_ROADS[1],
            "entry": [p0.x, p0.y, y0], "exit": [p1.x, p1.y, y1],
            "s0_m": s0, "s1_m": s1, "grade": grade, "profile": samples,
            "wall_spans": spans, "wall_threshold_m": 0.6}


def paperclip_ribbon_clearance(rel, meta, L, ramp):
    """Keep 4 m DEM interpolation below the authored trail's 20 cm-high paved top.

    At the tight turns the raster interpolates neighbouring terrace legs and can poke
    more than half a metre through the constant-grade ribbon. Lower only the four DEM
    vertices of each sampled trail/edge contact, leaving the road crossing ends alone.
    """
    import numpy as np
    tlx, tlz, px = meta["top_left_x_m"], meta["top_left_z_m"], meta["px_m"]
    h = _bilinear(rel, meta)
    s0, s1 = ramp["s0_m"], ramp["s1_m"]
    touched = set()
    max_extra = 0.0
    for _ in range(3):
        for s in np.arange(s0 + 8.0, s1 - 8.0, 0.5):
            p = L.interpolate(float(s))
            a = L.interpolate(float(s) - 0.25)
            b = L.interpolate(float(s) + 0.25)
            dx, dz = b.x - a.x, b.y - a.y
            length = math.hypot(dx, dz)
            y = ramp["entry"][2] + ramp["grade"] * (s - s0)
            for across in (-2.05, -1.0, 0.0, 1.0, 2.05):
                x, z = p.x - dz / length * across, p.y + dx / length * across
                extra = h(x, z) - (y + 0.10)  # 10 cm below asphalt top (+0.20 m)
                if extra <= 0.0:
                    continue
                max_extra = max(max_extra, extra)
                i, j = int((x - tlx) / px), int((z - tlz) / px)
                rel[j:j + 2, i:i + 2] -= extra
                for jj in (j, j + 1):
                    for ii in (i, i + 1):
                        touched.add((jj, ii))
    return {"clearance_px": len(touched), "max_extra_cut_m": round(float(max_extra), 3)}


def railbed_grade(rel, meta, world, lms):
    import numpy as np
    import shapely
    from shapely import LineString, Point, STRtree, unary_union
    tlx, tlz, px = meta.get("top_left_x_m", 0.0), meta.get("top_left_z_m", 0.0), meta["px_m"]
    H, W = rel.shape
    h = _bilinear(rel, meta)
    conn = set(world.get("connectors", []))
    lines = [l for l in chain([l for i, l in enumerate(world.get("trail", [])) if i not in conn]) if len(l) >= 2]
    falls = next((l for l in lms if l["id"] == "falls_park" and "x" in l), None)
    f_w, f_l = _falls_frame(falls) if falls else (None, None)
    tun = next((l for l in lms if l["id"] == "springer_street_tunnel"), None)
    t_w, t_l = _tunnel_frame(tun) if tun else (None, None)
    roads = [LineString(r["pts"]) for r in world["roads"] if len(r["pts"]) >= 2 and r["class"] in ROAD_HALF]
    rtree = STRtree(roads)
    rivers = [LineString(l) for l in chain(world.get("river", [])) if len(l) >= 2]
    areas, _ = water_geoms(world)
    wet = unary_union([r.buffer(RIVER_HALF + 3.0) for r in rivers] + [a.buffer(3.0) for a in areas])
    shapely.prepare(wet)
    beds = []  # (LineString, s samples, dev samples)
    paperclip = None
    paperclip_line = None
    stats = {"lines": 0, "km": 0.0, "max_dev_m": 0.0}
    for l in lines:
        L = LineString(l)
        if L.length < 200.0:
            continue
        n = int(L.length / 2.0) + 1
        ds = L.length / (n - 1)
        P = [L.interpolate(i * ds) for i in range(n)]
        hs = np.array([h(p.x, p.y) for p in P])
        ramp = paperclip_profile(L, h, world["roads"])
        k = int(RAIL_LP / 2.0 / ds)
        lp = np.convolve(np.pad(hs, k, mode="edge"), np.ones(2 * k + 1) / (2 * k + 1), mode="valid")
        pins = np.zeros(n, bool)
        for ri in rtree.query(L.buffer(1.0)):
            x = roads[ri].intersection(L)
            for q in (x.geoms if hasattr(x, "geoms") else [x]):
                if q.geom_type == "Point":
                    s0 = L.project(q)
                    pins[max(0, int((s0 - 6.0) / ds)):min(n, int((s0 + 6.0) / ds) + 1)] = True
        # no bed inside the water (trail bridges span it), the falls footprint (the glb's own paths) or the tunnel cut: pins
        forced = np.array([wet.contains(Point(p.x, p.y)) or (falls and abs(f_l(p.x, p.y)[0]) < FALLS_HALF_M[0] + 10 and abs(f_l(p.x, p.y)[1]) < FALLS_HALF_M[1] + 10)
                           or (tun and abs(t_l(p.x, p.y)[0]) < TUNNEL_HALF[0] + 6 and abs(t_l(p.x, p.y)[1]) < TUNNEL_HALF[1] + 10) for p in P])
        pins |= forced
        pins[:4] = True  # chain ends (junctions with other chains, spurs): the natural ground, so the beds meet
        pins[-4:] = True
        ex = np.array([rail_except_w(p.x, p.y) for p in P])
        y = lp.copy()
        for _ in range(12):  # Lipschitz midpoint, then the pins back on the natural ground
            A, B = y.copy(), y.copy()
            for i in range(1, n):
                A[i] = max(A[i], A[i - 1] - RAIL_GRADE * ds); B[i] = min(B[i], B[i - 1] + RAIL_GRADE * ds)
            for i in range(n - 2, -1, -1):
                A[i] = max(A[i], A[i + 1] - RAIL_GRADE * ds); B[i] = min(B[i], B[i + 1] + RAIL_GRADE * ds)
            y = (A + B) / 2.0
            y = np.where(pins, hs, y)
        # the band every pin allows (a street crossing at its natural height, the grade cap from it): clipping the
        # Lipschitz midpoint into it keeps both the cap and the pins, unless two pins are too steep for each other
        S = np.arange(n) * ds
        pi_ = np.flatnonzero(pins)
        if len(pi_):
            lo = np.max(hs[pi_][None, :] - RAIL_GRADE * np.abs(S[:, None] - S[pi_][None, :]), axis=1)
            hi = np.min(hs[pi_][None, :] + RAIL_GRADE * np.abs(S[:, None] - S[pi_][None, :]), axis=1)
            A, B = y.copy(), y.copy()
            for i in range(1, n):
                A[i] = max(A[i], A[i - 1] - RAIL_GRADE * ds); B[i] = min(B[i], B[i - 1] + RAIL_GRADE * ds)
            for i in range(n - 2, -1, -1):
                A[i] = max(A[i], A[i + 1] - RAIL_GRADE * ds); B[i] = min(B[i], B[i + 1] + RAIL_GRADE * ds)
            mid = (A + B) / 2.0
            y = np.where(lo <= hi, np.clip(mid, np.minimum(lo, hi), np.maximum(lo, hi)), y)
        y = hs + (y - hs) * ex
        if ramp is not None:
            if paperclip is not None:
                raise ValueError("Paperclip matched multiple trail chains")
            s0, s1 = ramp["s0_m"], ramp["s1_m"]
            mask = (S >= s0) & (S <= s1)
            if np.any(forced & mask):
                raise ValueError("Paperclip ramp overlaps water, Falls or tunnel exclusion")
            y[mask] = ramp["entry"][2] + ramp["grade"] * (S[mask] - s0)
            paperclip = ramp
            paperclip_line = L
        dev = y - hs
        # no bed inside the water (trail bridges span it), the falls footprint (the glb's own paths) or the tunnel cut
        dev[forced] = 0.0  # pinned above (the bed meets the natural ground there within the grade)
        beds.append((L, np.arange(n) * ds, dev))
        stats["lines"] += 1
        stats["km"] += L.length / 1000.0
        stats["max_dev_m"] = max(stats["max_dev_m"], float(np.abs(dev).max()))
    # the corridor: nearest bed wins; flat to RAIL_FLAT, banked beyond (width = |dev| / RAIL_BANK)
    reach = RAIL_FLAT + 8.0 / RAIL_BANK + 2.0
    best_d = np.full(rel.shape, np.inf, np.float32)
    best_v = np.zeros(rel.shape, np.float32)
    for L, s_, dev in beds:
        if np.abs(dev).max() < 0.05:
            continue
        b = L.bounds
        i0, i1 = max(0, int((b[0] - reach - tlx) / px)), min(W - 1, int((b[2] + reach - tlx) / px) + 1)
        j0, j1 = max(0, int((b[1] - reach - tlz) / px)), min(H - 1, int((b[3] + reach - tlz) / px) + 1)
        J, I = np.mgrid[j0:j1 + 1, i0:i1 + 1]
        X, Z = tlx + I * px, tlz + J * px
        pts = shapely.points(X.ravel(), Z.ravel())
        d = shapely.distance(L, pts).reshape(X.shape)
        m = d < reach
        if not m.any():
            continue
        sl = shapely.line_locate_point(L, pts[m.ravel()])
        dv = np.interp(sl, s_, dev)
        wband = np.maximum(np.abs(dv) / RAIL_BANK, 2.0)
        f = 1.0 - _smoothstep(0.0, 1.0, np.clip((d[m] - RAIL_FLAT) / wband, 0.0, 1.0))
        val = dv * f
        sub_d = best_d[j0:j1 + 1, i0:i1 + 1]
        sub_v = best_v[j0:j1 + 1, i0:i1 + 1]
        cur = sub_d[m]
        take = d[m] < cur
        vv = sub_v[m]
        vv[take] = val[take]
        cur[take] = d[m][take]
        sub_v[m] = vv
        sub_d[m] = cur
    # never inside the water, the falls footprint or the tunnel (their own ground)
    J, I = np.nonzero(np.abs(best_v) > 0.01)
    X, Z = tlx + I * px, tlz + J * px
    ok = ~shapely.contains_xy(wet, X, Z)
    if falls:
        LX, LZ = f_l(X, Z)
        ok &= ~((np.abs(LX) < FALLS_HALF_M[0] + 8) & (np.abs(LZ) < FALLS_HALF_M[1] + 8))
    if tun:
        TX, TZ = t_l(X, Z)
        ok &= ~((np.abs(TX) < TUNNEL_HALF[0] + 2) & (np.abs(TZ) < TUNNEL_HALF[1] + 4))
    rel[J[ok], I[ok]] += best_v[J[ok], I[ok]]
    if paperclip is not None:
        stats.update(paperclip_ribbon_clearance(rel, meta, paperclip_line, paperclip))
    stats["px"] = int(ok.sum())
    stats["km"] = round(stats["km"], 1)
    stats["max_dev_m"] = round(stats["max_dev_m"], 2)
    if paperclip is None:
        raise ValueError("Paperclip SRT chain was not found")
    stats["paperclip_grade_pct"] = round(100.0 * paperclip["grade"], 3)
    stats["paperclip_wall_spans"] = len(paperclip["wall_spans"])
    json.dump({"grade": RAIL_GRADE, "lp_m": RAIL_LP, "flat_m": RAIL_FLAT, "bank": RAIL_BANK,
               "except": [{"c": list(c), "r": r, "name": nm, "side": sd} for c, r, nm, sd in RAIL_EXCEPT],
               "paperclip": paperclip,
               "lines": [[[round(x, 1), round(z, 1)] for x, z in L.coords] for L, _, _ in beds]},
              open(os.path.join(os.path.dirname(OUT), "railbed.json"), "w"), indent=1)
    return stats


def paperclip_only(candidate_dir=None):
    """Regenerate only the Paperclip raster cells and railbed profile from shipped data.

    A full heightmap rebuild with today's source also changes older accepted Falls cells.
    Keep every existing float16 sample outside the Paperclip's 350 m circle bit-for-bit.
    The temporary full pipeline still supplies the same pad/river state as a normal run.
    """
    import tempfile, zlib
    import numpy as np
    from shutil import copyfile
    current_dir = os.path.dirname(OUT)
    meta = json.load(open(HM_OUT + ".json"))
    baseline = np.frombuffer(zlib.decompress(open(HM_OUT + ".bin", "rb").read()), dtype="<f2").copy()
    baseline = baseline.reshape(meta["rows"], meta["cols"])
    world = json.load(open(OUT))
    lms = json.load(open(os.path.join(current_dir, "landmarks.json")))
    old_railbed = json.load(open(os.path.join(current_dir, "railbed.json")))
    original_out, original_hm = OUT, HM_OUT
    with tempfile.TemporaryDirectory(prefix="srs-paperclip-") as temp:
        try:
            globals()["OUT"] = os.path.join(temp, "world.json")
            globals()["HM_OUT"] = os.path.join(temp, "heightmap_4m")
            new_meta = heightmap(lms=lms, world=world)
        finally:
            globals()["OUT"], globals()["HM_OUT"] = original_out, original_hm
        if new_meta != meta:
            raise ValueError("Paperclip regeneration changed heightmap metadata")
        trial = np.frombuffer(zlib.decompress(open(os.path.join(temp, "heightmap_4m.bin"), "rb").read()),
                              dtype="<f2").reshape(meta["rows"], meta["cols"])
        new_railbed = json.load(open(os.path.join(temp, "railbed.json")))
        if {k: v for k, v in new_railbed.items() if k != "paperclip"} != \
                {k: v for k, v in old_railbed.items() if k != "paperclip"}:
            raise ValueError("Paperclip regeneration changed unrelated railbed metadata")
        pc = new_railbed["paperclip"]
        if not all(b[2] > a[2] for a, b in zip(pc["profile"], pc["profile"][1:])):
            raise ValueError("Paperclip sampled profile is not strictly monotonic")
        J, I = np.nonzero(baseline != trial)
        X = meta["top_left_x_m"] + I * meta["px_m"]
        Z = meta["top_left_z_m"] + J * meta["px_m"]
        keep = np.hypot(X - PAPERCLIP_C[0], Z - PAPERCLIP_C[1]) <= 350.0
        if not 100 <= int(keep.sum()) <= 2000:
            raise ValueError(f"Paperclip raster change count unexpected: {int(keep.sum())}")
        baseline[J[keep], I[keep]] = trial[J[keep], I[keep]]
        dest = candidate_dir or current_dir
        os.makedirs(dest, exist_ok=True)
        binary = os.path.join(dest, "heightmap_4m.bin")
        railbed = os.path.join(dest, "railbed.json")
        with open(binary + ".tmp", "wb") as f:
            f.write(zlib.compress(baseline.tobytes(), 6))
        copyfile(os.path.join(temp, "railbed.json"), railbed + ".tmp")
        os.replace(binary + ".tmp", binary)
        os.replace(railbed + ".tmp", railbed)
        return {"paperclip_changed_px": int(keep.sum()), "other_regen_px_rejected": int((~keep).sum()),
                "grade_pct": round(100.0 * pc["grade"], 3), "wall_spans": len(pc["wall_spans"]),
                "output_dir": dest}


ROAD_HALF = {"motorway": 12.0, "trunk": 10.0, "primary": 8.0, "secondary": 7.0, "tertiary": 6.0, "unclassified": 4.0,
             "residential": 4.0, "living_street": 3.0}


def clip_parks(world, lms):
    """world["parks"] minus the Falls Park footprint (falls_park.glb has its own lawns and gorge: a flat park polygon
    draped over it hid the plunge pool) and minus a 10 m buffer of the river (banks and water show the terrain's
    streambank). Parts with holes are split into simple rings (world_builder triangulates exteriors only)."""
    from shapely import Polygon, LineString, box, unary_union
    from shapely.affinity import rotate, translate
    from shapely.ops import split
    falls = next((l for l in lms if l["id"] == "falls_park" and "x" in l), None)
    cut = []
    if falls:
        f_w, _ = _falls_frame(falls)
        cut.append(Polygon([f_w(sx * FALLS_HALF_M[0], sz * FALLS_HALF_M[1]) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]))
    cut += [LineString(l).buffer(10.0) for l in world.get("river", []) if len(l) >= 2]
    cutu = unary_union(cut)

    def simple(g, depth=0):
        if g.is_empty:
            return []
        if g.geom_type == "MultiPolygon" or g.geom_type == "GeometryCollection":
            return [q for p in g.geoms for q in simple(p, depth)]
        if g.geom_type != "Polygon" or g.area < 20.0:
            return []
        if not g.interiors or depth > 8:
            return [g]
        c = Polygon(g.interiors[0]).centroid
        mnx, mny, mxx, mxy = g.bounds
        parts = split(g, LineString([(c.x, mny - 1), (c.x, mxy + 1)]))
        return [q for p in parts.geoms for q in simple(p, depth + 1)]
    out, n_in = [], len(world["parks"])
    for pts in world["parks"]:
        if len(pts) < 3:
            continue
        g = Polygon(pts).buffer(0)
        if not g.intersects(cutu):
            out.append(pts)
            continue
        for p in simple(g.difference(cutu)):
            out.append([[round(x, 1), round(z, 1)] for x, z in list(p.exterior.coords)[:-1]])
    world["parks"] = out
    return n_in, len(out)


def control_map(world, hm, lc):
    """Terrain3D control map, same grid as the heightmap: uint32 per pixel (Terrain3D bit layout: base id << 27,
    overlay id << 22, blend << 14), zlib'd to game/data/control_4m.bin. Ids = TEX: 0 lawn (parks, golf, cemeteries,
    yards: NLCD developed classes), 1 forest floor (canopy >= ~40 %, >= ~65 % in town and parks), 2 dirt (NLCD barren,
    bare steep banks), 3 meadow (open undeveloped land: NLCD grass / pasture / crops / shrub, OSM meadow / farmland,
    clearings), 4 rock (slope > ~34 deg, OSM bare rock), 5 gravel (river and stream banks, lake shores). Weights are
    soft (noise-broken, blurred 6 m); base = the strongest, overlay = the second, blend = its share."""
    import zlib
    import numpy as np
    from scipy.ndimage import gaussian_filter, distance_transform_edt
    from shapely import LineString
    W, H, px = hm["cols"], hm["rows"], hm["px_m"]
    x0, z0 = hm["top_left_x_m"], hm["top_left_z_m"]
    grid = (x0, z0, px, W, H)
    rel = np.frombuffer(zlib.decompress(open(HM_OUT + ".bin", "rb").read()), "<f2").reshape(H, W).astype(np.float32)
    gz, gx = np.gradient(rel, px)
    slope = np.degrees(np.arctan(np.hypot(gx, gz)))
    del gx, gz
    areas, streams = water_geoms(world)
    can, cls = fused_canopy(grid, world, lc, areas)
    can = gaussian_filter(can, 1.0)
    n1 = _vnoise((H, W), 12, 1)  # ~48 m blotches
    n2 = _vnoise((H, W), 4, 2)   # ~16 m
    nz = (n1 - 0.5) * 18 + (n2 - 0.5) * 10
    park = _rast([__import__("shapely").Polygon(p).buffer(0) for p in world["parks"] if len(p) >= 3] + lc.get("lawn", []), grid)
    meadow_osm = _rast(lc.get("meadow", []), grid) if lc.get("meadow") else np.zeros((H, W), bool)
    rock_osm = _rast(lc.get("rock", []), grid) if lc.get("rock") else np.zeros((H, W), bool)
    developed = (cls >= 21) & (cls <= 24)
    townish = developed | park
    open_land = np.isin(cls, [52, 71, 81, 82, 95]) | meadow_osm
    wF = np.where(townish, _smoothstep(55, 75, can + nz), _smoothstep(30, 48, can + nz))
    wR = np.maximum(_smoothstep(31, 40, slope + (n2 - 0.5) * 8), rock_osm * 1.0)
    wD = np.maximum((cls == 31) * 0.9, _smoothstep(24, 33, slope + (n1 - 0.5) * 8) * 0.8 * (1 - wF))
    wL = townish * (1 - wF) * 1.0
    wM = np.where(townish, 0.0, (1 - wF) * np.where(open_land, 1.0, 0.75))  # clearings and verges outside town
    # streambanks: the river's carved banks (7..12 m from the line), 6 m along county streams, 5 m around lake shores
    riv = _rast([LineString(l) for l in world["river"] if len(l) >= 2], grid, lines_w=4.0)
    d_riv = distance_transform_edt(~riv) * px
    st = _rast(streams, grid, lines_w=4.0)
    d_st = distance_transform_edt(~st) * px
    lake = _rast(areas, grid)
    d_lake = distance_transform_edt(~lake) * px
    wG = np.maximum.reduce([_smoothstep(4.0, 6.5, d_riv) * (1 - _smoothstep(10.5, 13.5, d_riv + (n2 - 0.5) * 3)),
                            1 - _smoothstep(2.0, 6.0, d_st + (n2 - 0.5) * 3),
                            (d_lake > 0) * (1 - _smoothstep(2.0, 6.0, d_lake + (n2 - 0.5) * 3))]) * 1.3
    wG = np.where(lake & (d_lake == 0), 0.0, wG)
    del d_riv, d_st, d_lake, riv, st
    stack = np.stack([wL, wF, wD, wM, wR, wG]).astype(np.float32)  # TEX order
    del wL, wF, wD, wM, wR, wG, can, slope
    for k in range(stack.shape[0]):
        stack[k] = gaussian_filter(stack[k], 1.5)
    order = np.argsort(-stack, axis=0)
    base = order[0].astype(np.uint32)
    over = order[1].astype(np.uint32)
    w1 = np.take_along_axis(stack, order[:1], 0)[0]
    w2 = np.take_along_axis(stack, order[1:2], 0)[0]
    blend = np.clip(np.rint(255 * w2 / np.maximum(w1 + w2, 1e-6)), 0, 255).astype(np.uint32)
    ctl = ((base << 27) | (over << 22) | (blend << 14)).astype("<u4")
    open(os.path.join(os.path.dirname(OUT), "control_4m.bin"), "wb").write(zlib.compress(ctl.tobytes(), 6))
    write_control_regions(ctl, hm)
    return {n: int((base == i).sum()) for i, n in enumerate(TEX)}


REGION_PX = 256  # Terrain3D region size (terrain.gd checks it against t3d.get_region_size())
FAR_STEP_PX = 16  # terrain.gd FAR_STEP


def write_control_regions(ctl, hm):
    """game/data/control_4m_regions.bin (perf round): the control map pre-cut into Terrain3D regions, each zlib'd, plus
    the far-field grid's base texture ids per region, so terrain.gd reads blobs instead of decompressing the whole map
    (~100 MB) and cutting / deflating ~440 regions at every launch. Layout: b"SRC1", u32 region px, u32 far step px,
    u32 count, then per region: i32 loc x, i32 loc z, u32 blob length, blob (zlib of float32-bitcast uint32 rs x rs),
    (rs / step + 1)^2 u8 base ids. Region grid as terrain.gd: corner = floor(origin / region m) * region m, the heightmap
    starting `pad` px into it."""
    import struct
    import zlib
    import numpy as np
    rows, cols, px = ctl.shape[0], ctl.shape[1], hm["px_m"]
    rs, fs = REGION_PX, FAR_STEP_PX
    reg_m = rs * px
    ox, oz = hm["top_left_x_m"], hm["top_left_z_m"]
    cx, cz = math.floor(ox / reg_m) * reg_m, math.floor(oz / reg_m) * reg_m
    padx, padz = int(round((ox - cx) / px)), int(round((oz - cz) / px))
    nx, nz = math.ceil((cols + padx) / rs), math.ceil((rows + padz) / rs)
    c0x, c0z = int(round(cx / reg_m)), int(round(cz / reg_m))
    k = rs // fs + 1
    out = bytearray(b"SRC1") + struct.pack("<III", rs, fs, nx * nz)
    for j in range(nz):
        for i in range(nx):
            ax, az = i * rs - padx, j * rs - padz  # heightmap pixel of the region's (0, 0)
            reg = np.zeros((rs, rs), "<u4")
            x0, x1, z0, z1 = max(ax, 0), min(ax + rs, cols), max(az, 0), min(az + rs, rows)
            if x1 > x0 and z1 > z0:
                reg[z0 - az:z1 - az, x0 - ax:x1 - ax] = ctl[z0:z1, x0:x1]
            blob = zlib.compress(reg.tobytes(), 6)
            ids = np.zeros((k, k), np.uint8)
            for jj in range(k):
                for ii in range(k):
                    wx = (c0x + i) * reg_m + ii * fs * px
                    wz = (c0z + j) * reg_m + jj * fs * px
                    qx = min(max(int(round((wx - ox) / px)), 0), cols - 1)
                    qz = min(max(int(round((wz - oz) / px)), 0), rows - 1)
                    ids[jj, ii] = min(int(ctl[qz, qx]) >> 27 & 0x1F, 5)
            out += struct.pack("<iiI", c0x + i, c0z + j, len(blob)) + blob + ids.tobytes()
    open(os.path.join(os.path.dirname(OUT), "control_4m_regions.bin"), "wb").write(bytes(out))


# --- Painted terrain textures (DESIGN.md art direction: Firewatch / Sable / A Short Hike) ----------------------------
TEX_OUT = os.path.join(os.path.dirname(OUT), "terrain_tex")
TEX_SIZE = 512
# name: uv_scale (Terrain3D repeats per m), roughness
TEX_INFO = {"lawn": (0.08, 0.92), "forest_floor": (0.05, 0.95), "dirt": (0.1, 0.97), "meadow": (0.07, 0.93),
            "rock": (0.06, 0.82), "gravel": (0.12, 0.88)}
FOREST_FAR_MIX = [0.0, 0.0, 0.15, 0.45, 0.8, 1.0, 1.0, 1.0, 1.0, 1.0]  # canopy share per mip level of forest_floor


def terrain_textures():
    """game/data/terrain_tex.bin: the six Terrain3D ground textures (TEX order), hand-painted look: flat colour fields
    with soft low-frequency variation and brush dabs (grass tufts, leaf litter, pebbles, rock facets), no photo noise.
    Per layer: albedo RGBA8 (rgb + height in a) then normal RGBA8 (OpenGL normal + roughness in a), each a full mip
    chain 512 -> 1 (Image.create_from_data(512, 512, true, FORMAT_RGBA8)). forest_floor's far mips turn into a painted
    canopy (FOREST_FAR_MIX): beyond the trees' draw range (~550 m) and on the far slopes of Paris Mountain the forest
    floor reads as treetops from above. Deterministic (seeded).
    December 2026: after this, run  python3 assets-src/december24/ground/turf.py --write  : it repaints the lawn and the
    meadow blade by blade and sets every layer's scale (what stands in TEX_INFO is only this function's own start)."""
    import zlib
    import numpy as np
    from scipy.ndimage import zoom
    N = TEX_SIZE
    hexc = lambda s: np.array([int(s[i:i + 2], 16) / 255.0 for i in (1, 3, 5)], np.float32)

    def tnoise(cells, seed):  # tileable smooth noise in [0, 1]
        rng = np.random.default_rng(seed)
        g = rng.random((cells, cells)).astype(np.float32)
        big = zoom(np.tile(g, (3, 3)), N / cells, order=3)
        z = big[N:2 * N, N:2 * N]
        return (z - z.min()) / max(1e-6, z.max() - z.min())

    def dabs(img, hgt, rng, n, rmin, rmax, cols, elong=1.0, alpha=(0.5, 0.9), hval=None, jitter=0.06, soft=0.6):
        """n soft elliptical dabs (wrapping), colour picked from cols (+ jitter), painted over img; height too."""
        for _ in range(n):
            r = rng.uniform(rmin, rmax)
            cx, cy = rng.uniform(0, N, 2)
            ang = rng.uniform(0, np.pi)
            a, b = r * elong, r
            R = int(np.ceil(max(a, b))) + 1
            yy, xx = np.mgrid[-R:R + 1, -R:R + 1].astype(np.float32)
            fx, fy = xx + (cx % 1), yy + (cy % 1)
            u = (fx * np.cos(ang) + fy * np.sin(ang)) / a
            v = (-fx * np.sin(ang) + fy * np.cos(ang)) / b
            d = np.sqrt(u * u + v * v)
            m = np.clip((1 - d) / soft, 0, 1)
            m = m * m * (3 - 2 * m) * rng.uniform(*alpha)
            iy = (np.arange(-R, R + 1) + int(cy)) % N
            ix = (np.arange(-R, R + 1) + int(cx)) % N
            c = cols[rng.integers(len(cols))] * (1 + rng.uniform(-jitter, jitter))
            sub = img[np.ix_(iy, ix)]
            img[np.ix_(iy, ix)] = sub * (1 - m[..., None]) + c * m[..., None]
            if hgt is not None and hval is not None:
                hs = hgt[np.ix_(iy, ix)]
                hgt[np.ix_(iy, ix)] = np.maximum(hs, hval * m / max(1e-3, m.max()) * (1 - 0.3 * d.clip(0, 1)))

    def field(base, alt, n1, n2, amt=0.5, bands=5):
        """Painted colour field: two colours mixed by soft-quantized noise (flat patches, soft edges)."""
        t = 0.65 * n1 + 0.35 * n2
        q = np.floor(t * bands) / bands
        f = q + np.clip((t * bands - np.floor(t * bands) - 0.75) * 4, 0, 1) / bands  # soft step between bands
        f = (f - f.min()) / max(1e-6, f.max() - f.min())
        return base * (1 - amt * f[..., None]) + alt * (amt * f[..., None])

    layers = {}
    # lawn: mown green, soft lighter/darker patches, short tuft strokes
    rng = np.random.default_rng(11)
    img = field(hexc("#587A3E"), hexc("#6E8C4A"), tnoise(4, 1), tnoise(12, 2), 0.7)
    h = 0.45 + 0.1 * tnoise(16, 3)
    dabs(img, h, rng, 2600, 2.0, 4.5, [hexc("#789752"), hexc("#4B6A36"), hexc("#648346"), hexc("#86A05F")], elong=2.2, alpha=(0.25, 0.55), hval=0.6)
    dabs(img, h, rng, 160, 3, 6, [hexc("#98A866")], elong=1.4, alpha=(0.15, 0.3), hval=0.55)  # sunlit clover
    layers["lawn"] = (img, h)
    # meadow: straw-green, taller strokes, warm straw patches
    rng = np.random.default_rng(12)
    img = field(hexc("#8E9B4B"), hexc("#B9AD62"), tnoise(3, 4), tnoise(10, 5), 0.8)
    h = 0.5 + 0.1 * tnoise(14, 6)
    dabs(img, h, rng, 3200, 2.0, 5.0, [hexc("#A7A45A"), hexc("#C4B36C"), hexc("#7F8E42"), hexc("#9AA650"), hexc("#B59C58")], elong=3.0, alpha=(0.3, 0.65), hval=0.7)
    dabs(img, h, rng, 90, 2, 3.5, [hexc("#E0C36A"), hexc("#D9D3B0")], alpha=(0.4, 0.7), hval=0.72)  # seed heads
    layers["meadow"] = (img, h)
    # forest floor: brown-olive, leaf litter dots, moss patches, twigs
    rng = np.random.default_rng(13)
    img = field(hexc("#4E4029"), hexc("#665A33"), tnoise(3, 7), tnoise(9, 8), 0.75)
    h = 0.35 + 0.1 * tnoise(12, 9)
    dabs(img, h, rng, 60, 18, 40, [hexc("#56602E"), hexc("#4B5628")], alpha=(0.25, 0.45), hval=0.4, soft=0.9)  # moss
    dabs(img, h, rng, 4200, 2.0, 4.2, [hexc("#8C5A2A"), hexc("#A67A3B"), hexc("#6E4524"), hexc("#3B2E1D"), hexc("#7D6A36"), hexc("#94693A")], elong=1.6, alpha=(0.5, 0.9), hval=0.55)
    dabs(img, h, rng, 120, 1.2, 1.8, [hexc("#3A2C1C")], elong=9.0, alpha=(0.5, 0.8), hval=0.6)  # twigs
    floor_img, floor_h = img, h
    # canopy seen from above (forest_floor far mips): painted crowns, lit from the upper left
    rng = np.random.default_rng(14)
    cimg = field(hexc("#2C4222"), hexc("#3C5A2A"), tnoise(3, 10), tnoise(8, 11), 0.7)
    ch = 0.3 + 0.1 * tnoise(8, 12)
    crowns = [hexc("#365529"), hexc("#41602C"), hexc("#2F4A25"), hexc("#4A6932"), hexc("#29421F"), hexc("#526C31")]
    for _ in range(170):
        r = rng.uniform(40, 80)
        cx, cy = rng.uniform(0, N, 2)
        R = int(r) + 2
        yy, xx = np.mgrid[-R:R + 1, -R:R + 1].astype(np.float32)
        d = np.sqrt(xx ** 2 + yy ** 2) / r
        m = np.clip((1 - d) / 0.25, 0, 1)
        lit = np.clip(0.5 + 0.5 * (-(xx + yy) / (1.41 * r)), 0, 1)  # upper left lit, lower right in shade
        c = crowns[rng.integers(len(crowns))]
        col = c[None, None, :] * (0.72 + 0.5 * lit[..., None])
        iy = (np.arange(-R, R + 1) + int(cy)) % N
        ix = (np.arange(-R, R + 1) + int(cx)) % N
        sub = cimg[np.ix_(iy, ix)]
        cimg[np.ix_(iy, ix)] = sub * (1 - m[..., None]) + col * m[..., None]
        hs = ch[np.ix_(iy, ix)]
        ch[np.ix_(iy, ix)] = np.maximum(hs, m * (1 - d.clip(0, 1) ** 2) * 0.9)
    # dirt: warm bare earth, a few pebbles
    rng = np.random.default_rng(15)
    img = field(hexc("#86653F"), hexc("#A07C52"), tnoise(3, 13), tnoise(10, 14), 0.7)
    h = 0.3 + 0.15 * tnoise(12, 15)
    dabs(img, h, rng, 900, 1.5, 3.5, [hexc("#B08E62"), hexc("#6E5234"), hexc("#9C7A4E")], alpha=(0.4, 0.8), hval=0.5)
    layers["dirt"] = (img, h)
    # rock: grey granite facets (voronoi cells shaded flat), cool/warm greys, dark cracks
    rng = np.random.default_rng(16)
    pts = rng.uniform(0, N, (28, 2))
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    best = np.full((N, N), np.inf, np.float32)
    second = np.full((N, N), np.inf, np.float32)
    idx = np.zeros((N, N), np.int32)
    for k, (px_, py_) in enumerate(pts):
        dx = np.minimum(np.abs(xx - px_), N - np.abs(xx - px_))
        dy = np.minimum(np.abs(yy - py_), N - np.abs(yy - py_))
        d = np.sqrt(dx * dx + dy * dy)
        closer = d < best
        second = np.where(closer, best, np.minimum(second, d))
        idx = np.where(closer, k, idx)
        best = np.where(closer, d, best)
    greys = np.array([hexc(c) for c in ["#8A8A86", "#9E9C95", "#77797A", "#938674", "#A8A59D", "#6F7274"]])
    cell = greys[idx % len(greys)] * (0.92 + 0.16 * rng.random(len(pts))[idx][..., None])
    edge = np.clip((second - best) / 14.0, 0, 1)
    img = cell * (0.78 + 0.22 * edge[..., None])
    img = img * (0.9 + 0.2 * tnoise(6, 17)[..., None])
    h = 0.55 + 0.35 * edge * (0.7 + 0.3 * rng.random(len(pts))[idx])
    layers["rock"] = (img, h)
    # gravel: river stones, rounded pebbles on silty sand
    rng = np.random.default_rng(18)
    img = field(hexc("#8C8270"), hexc("#A39880"), tnoise(4, 19), tnoise(12, 20), 0.6)
    h = 0.25 + 0.1 * tnoise(10, 21)
    dabs(img, h, rng, 2200, 2.5, 6.0, [hexc("#B6AC98"), hexc("#7C746A"), hexc("#8E9494"), hexc("#A08E74"), hexc("#C7C0AE"), hexc("#6A635A")],
         elong=1.3, alpha=(0.7, 1.0), hval=0.75, soft=0.35)
    layers["gravel"] = (img, h)

    def normal_rough(h, strength, rough):
        dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
        dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
        n = np.dstack([-dx, dy, np.ones_like(h)])
        n /= np.linalg.norm(n, axis=2, keepdims=True)
        return np.dstack([n * 0.5 + 0.5, np.full(h.shape, rough, np.float32)])

    def chain_(rgba):  # linear-light box-filter mip chain of an [N, N, 4] float image
        out = [rgba]
        while out[-1].shape[0] > 1:
            a = out[-1]
            out.append(0.25 * (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]))
        return out

    def to_lin(c):
        return np.power(np.clip(c, 0, 1), 2.2)

    def to_srgb(c):
        return np.power(np.clip(c, 0, 1), 1 / 2.2)
    blob = bytearray()
    info = {"size": N, "layers": TEX, "mips": int(np.log2(N)) + 1, "uv_scale": {}, "format": "zlib: per layer albedo chain then normal chain, RGBA8, mip 0 first"}
    for name in TEX:
        uv, rough = TEX_INFO[name]
        if name == "forest_floor":
            A = chain_(np.dstack([to_lin(floor_img), floor_h]))
            C = chain_(np.dstack([to_lin(cimg), ch]))
            NA = chain_(normal_rough(floor_h, 1.2, rough))
            NC = chain_(normal_rough(ch, 3.0, 0.9))
            alb = [a * (1 - t) + c * t for a, c, t in zip(A, C, FOREST_FAR_MIX + [1.0] * 10)]
            nrm = [a * (1 - t) + c * t for a, c, t in zip(NA, NC, FOREST_FAR_MIX + [1.0] * 10)]
        else:
            img, h = layers[name]
            alb = chain_(np.dstack([to_lin(img), h]))
            nrm = chain_(normal_rough(h, 1.6 if name in ("rock", "gravel") else 1.0, rough))
        for lvl in alb:
            blob += (np.dstack([to_srgb(lvl[..., :3]), lvl[..., 3:]]) * 255 + 0.5).clip(0, 255).astype(np.uint8).tobytes()
        for lvl in nrm:
            n = lvl.copy()
            v = n[..., :3] * 2 - 1
            v /= np.maximum(np.linalg.norm(v, axis=2, keepdims=True), 1e-6)  # renormalize the averaged normals
            n[..., :3] = v * 0.5 + 0.5
            blob += (n * 255 + 0.5).clip(0, 255).astype(np.uint8).tobytes()
        info["uv_scale"][name] = uv
        # preview (build/, not shipped): mip 0 albedo
    open(TEX_OUT + ".bin", "wb").write(zlib.compress(bytes(blob), 9))
    json.dump(info, open(TEX_OUT + ".json", "w"), indent=1)
    prev = os.path.join(HERE, "..", "..", "build", "renders_terrain", "debug")
    try:
        from PIL import Image
        os.makedirs(prev, exist_ok=True)
        tiles = [layers[n][0] if n != "forest_floor" else floor_img for n in TEX] + [cimg]
        Image.fromarray((np.hstack([np.tile(t, (2, 2, 1))[:N, :N] for t in tiles]) * 255).clip(0, 255).astype(np.uint8)).save(os.path.join(prev, "terrain_tex.png"))
    except OSError:
        pass
    return {"bytes_zlib": os.path.getsize(TEX_OUT + ".bin"), "raw": len(blob)}


# --- Tree inventory (City of Greenville TreePlotter, tools/bwg/export_trees.py) --------------------------------------
TREE_INV = os.path.join(GEO, "tree_inventory.geojson")
TREE_MAP = os.path.join(GEO, "tree_species_map.json")
TREES_OUT = os.path.join(os.path.dirname(OUT), "trees_inventory")
TREE_MODELS = ["willow_oak", "red_maple", "southern_magnolia", "crepe_myrtle", "loblolly_pine", "dogwood"]  # v2 foliage tree glbs
# (keyword in the common name, lower case) -> (form, model); first match wins, so specific names come first.
TREE_RULES = [
    ("cherrybark", "broadleaf large", "willow_oak"), ("crepe", "ornamental", "crepe_myrtle"), ("myrtle", "ornamental", "crepe_myrtle"),
    ("southern magnolia", "broadleaf evergreen", "southern_magnolia"), ("sweetbay", "broadleaf evergreen", "southern_magnolia"),
    ("bigleaf magnolia", "broadleaf evergreen", "southern_magnolia"),
    ("magnolia", "ornamental", "dogwood"),  # star / saucer / lily / Jane: small flowering
    ("dogwood", "ornamental", "dogwood"), ("redbud", "ornamental", "dogwood"), ("cherry", "ornamental", "dogwood"),
    ("pear", "ornamental", "dogwood"), ("plum", "ornamental", "dogwood"), ("peach", "ornamental", "dogwood"),
    ("apple", "ornamental", "dogwood"), ("serviceberry", "ornamental", "dogwood"), ("fringe", "ornamental", "dogwood"),
    ("hawthorn", "ornamental", "dogwood"), ("mimosa", "ornamental", "dogwood"), ("japanese maple", "ornamental", "dogwood"),
    ("trident maple", "ornamental", "dogwood"), ("paperbark maple", "ornamental", "dogwood"), ("amur maple", "ornamental", "dogwood"),
    ("hornbeam", "ornamental", "dogwood"), ("hophornbeam", "ornamental", "dogwood"), ("silverbell", "ornamental", "dogwood"),
    ("snowbell", "ornamental", "dogwood"), ("stewartia", "ornamental", "dogwood"), ("smoke tree", "ornamental", "dogwood"),
    ("chaste", "ornamental", "dogwood"), ("viburnum", "ornamental", "dogwood"), ("wayfaring", "ornamental", "dogwood"),
    ("black haw", "ornamental", "dogwood"), ("buckeye", "ornamental", "dogwood"), ("witch hazel", "ornamental", "dogwood"),
    ("hazel", "ornamental", "dogwood"), ("sourwood", "ornamental", "dogwood"), ("pawpaw", "ornamental", "dogwood"),
    ("rose-of-sharon", "ornamental", "dogwood"), ("hydrangea", "ornamental", "dogwood"), ("goldenrain", "ornamental", "dogwood"),
    ("glorybower", "ornamental", "dogwood"), ("persimmon", "ornamental", "dogwood"), ("fig", "ornamental", "dogwood"),
    ("buttonbush", "ornamental", "dogwood"), ("azalea", "ornamental", "dogwood"), ("deutzia", "ornamental", "dogwood"),
    ("fringe-flower", "ornamental", "dogwood"), ("ironwood", "ornamental", "dogwood"), ("katsura", "ornamental", "dogwood"),
    ("holly", "broadleaf evergreen", "southern_magnolia"), ("dahoon", "broadleaf evergreen", "southern_magnolia"),
    ("laurelcherry", "broadleaf evergreen", "southern_magnolia"), ("privet", "broadleaf evergreen", "southern_magnolia"),
    ("olive", "broadleaf evergreen", "southern_magnolia"), ("osmanthus", "broadleaf evergreen", "southern_magnolia"),
    ("camellia", "broadleaf evergreen", "southern_magnolia"), ("camelia", "broadleaf evergreen", "southern_magnolia"),
    ("photinia", "broadleaf evergreen", "southern_magnolia"), ("bayberry", "broadleaf evergreen", "southern_magnolia"),
    ("loquat", "broadleaf evergreen", "southern_magnolia"), ("anise", "broadleaf evergreen", "southern_magnolia"),
    ("mahonia", "broadleaf evergreen", "southern_magnolia"), ("palm", "broadleaf evergreen", "southern_magnolia"),
    ("eucalyptus", "broadleaf evergreen", "southern_magnolia"), ("live oak", "broadleaf evergreen", "willow_oak"),
    ("pine", "conifer", "loblolly_pine"), ("cedar", "conifer", "loblolly_pine"), ("cypress", "conifer", "loblolly_pine"),
    ("hemlock", "conifer", "loblolly_pine"), ("arborvitae", "conifer", "loblolly_pine"), ("juniper", "conifer", "loblolly_pine"),
    ("spruce", "conifer", "loblolly_pine"), ("redwood", "conifer", "loblolly_pine"), ("yew", "conifer", "loblolly_pine"),
    ("fir", "conifer", "loblolly_pine"), ("torreya", "conifer", "loblolly_pine"),
    ("maple", "broadleaf large", "red_maple"), ("boxelder", "broadleaf large", "red_maple"), ("sweetgum", "broadleaf large", "red_maple"),
    ("blackgum", "broadleaf large", "red_maple"), ("pistache", "broadleaf large", "red_maple"), ("sassafras", "broadleaf large", "red_maple"),
    ("ginkgo", "broadleaf large", "red_maple"), ("tulip", "broadleaf large", "red_maple"), ("yellowwood", "broadleaf large", "red_maple"),
    ("oak", "broadleaf large", "willow_oak"), ("elm", "broadleaf large", "willow_oak"), ("zelkova", "broadleaf large", "willow_oak"),
    ("sycamore", "broadleaf large", "willow_oak"), ("planetree", "broadleaf large", "willow_oak"), ("birch", "broadleaf large", "willow_oak"),
    ("beech", "broadleaf large", "willow_oak"), ("hickory", "broadleaf large", "willow_oak"), ("pecan", "broadleaf large", "willow_oak"),
    ("walnut", "broadleaf large", "willow_oak"), ("ash", "broadleaf large", "willow_oak"), ("hackberry", "broadleaf large", "willow_oak"),
    ("sugarberry", "broadleaf large", "willow_oak"), ("linden", "broadleaf large", "willow_oak"), ("basswood", "broadleaf large", "willow_oak"),
    ("willow", "broadleaf large", "willow_oak"), ("poplar", "broadleaf large", "willow_oak"), ("locust", "broadleaf large", "willow_oak"),
    ("mulberry", "broadleaf large", "willow_oak"), ("catalpa", "broadleaf large", "willow_oak"), ("paulownia", "broadleaf large", "willow_oak"),
    ("tree of heaven", "broadleaf large", "willow_oak"), ("chinaberry", "broadleaf large", "willow_oak"), ("osage", "broadleaf large", "willow_oak"),
    ("coffeetree", "broadleaf large", "willow_oak"), ("chestnut", "broadleaf large", "willow_oak"), ("horsechestnut", "broadleaf large", "willow_oak"),
    ("alder", "broadleaf large", "willow_oak"),
]
# DBH class (1 = 0-3 in .. 8 = 36+ in) -> [age variant, scale]; ornamentals top out at medium x 1.1 (they stay small).
TREE_SIZE = {1: ["young", 0.7], 2: ["young", 0.9], 3: ["medium", 0.9], 4: ["medium", 1.05], 5: ["mature", 1.0], 6: ["mature", 1.1],
             7: ["mature", 1.2], 8: ["mature", 1.3]}


def tree_species_map():
    """data/geo/tree_species_map.json: every inventory species -> form, model (TREE_RULES; blank / unmatched ->
    broadleaf large willow_oak), plus the DBH size rule. Returns (map, counts of alive trees per species)."""
    import collections
    feats = json.load(open(TREE_INV))["features"]
    alive = collections.Counter(f["properties"]["species"] for f in feats if f["properties"]["status"] == "Alive")
    table = {}
    for sp in sorted(set(f["properties"]["species"] for f in feats)):
        low = (sp or "").lower()
        form, model = next(((f, m) for k, f, m in TREE_RULES if k in low), ("broadleaf large", "willow_oak"))
        table[sp or "(blank)"] = {"model": model, "form": form, "alive": alive.get(sp, 0)}
    out = {"models": TREE_MODELS, "size_rule": {"dbh_class -> [age, scale]": TREE_SIZE, "ornamental": "age capped at medium, scale <= 1.1"},
           "note": "No sycamore / river birch / tulip poplar / conifer-specific assets yet: they map to the nearest form "
                   "(willow_oak broadleaf large, red_maple broadleaf with fall colour, loblolly_pine every conifer, dogwood "
                   "small flowering, southern_magnolia broadleaf evergreen). Regenerate: python3 tools/osm/osm_to_world.py --trees-only",
           "species": table}
    json.dump(out, open(TREE_MAP, "w"), indent=1)
    return table, alive


def trees_inventory():
    """game/data/trees_inventory.bin (+ .json): every Alive inventory tree as a 12-byte record, sorted by 256 m tile:
    float32 x, float32 z (Godot, the TM frame), uint8 model (TREE_MODELS index), uint8 age (0 young, 1 medium,
    2 mature), uint8 scale x 100, uint8 form (0 broadleaf large, 1 ornamental, 2 broadleaf evergreen, 3 conifer);
    .json `tiles` = {"tx,tz": [first record, count]} with tile = floor(x / 256), floor(z / 256) (world_builder TILE)."""
    import struct
    table, alive = tree_species_map()
    forms = ["broadleaf large", "ornamental", "broadleaf evergreen", "conifer"]
    recs = []
    from shapely.geometry import Polygon, MultiPolygon, Point
    mask_data = json.load(open(os.path.join(os.path.dirname(OUT), "focus.json")))
    mask = MultiPolygon([Polygon(p["outer"], p["holes"]) for p in mask_data["polygons"]])
    from shapely.prepared import prep
    covered = prep(mask)
    for f in json.load(open(TREE_INV))["features"]:
        p = f["properties"]
        if p["status"] != "Alive":
            continue
        e = table[p["species"] or "(blank)"]
        age, sc = TREE_SIZE.get(p["dbh_class"] or 3, ["medium", 1.0])
        if e["form"] == "ornamental" and age == "mature":
            age, sc = "medium", min(sc, 1.1)
        lon, lat = f["geometry"]["coordinates"]
        x, z = project(lat, lon)
        if not covered.covers(Point(x, z)):
            continue
        recs.append((math.floor(x / 256.0), math.floor(z / 256.0), x, z, TREE_MODELS.index(e["model"]), ["young", "medium", "mature"].index(age),
                     int(round(sc * 100)), forms.index(e["form"])))
    recs.sort()
    tiles, blob = {}, bytearray()
    for i, r in enumerate(recs):
        k = f"{r[0]},{r[1]}"
        tiles.setdefault(k, [i, 0])[1] += 1
        blob += struct.pack("<ffBBBB", r[2], r[3], r[4], r[5], r[6], r[7])
    open(TREES_OUT + ".bin", "wb").write(bytes(blob))
    json.dump({"file": "res://data/trees_inventory.bin", "record": "<ffBBBB: x, z, model, age, scale*100, form (12 bytes)",
               "models": TREE_MODELS, "ages": ["young", "medium", "mature"], "forms": forms, "count": len(recs), "tile_m": 256.0,
               "source": "City of Greenville TreePlotter inventory (cem.pg-cloud.com/GreenvilleSC), Alive trees; data/geo/tree_inventory.geojson",
               "tiles": tiles}, open(TREES_OUT + ".json", "w"), separators=(",", ":"))
    return {"trees": len(recs), "tiles": len(tiles), "bytes": len(blob)}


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
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("game/data/world.json, landmarks, heightmaps, focus.json, search_index, trees")  # b36: real data build only with --write (docs/TESTING.md)
    ap = argparse.ArgumentParser()
    ap.add_argument("--scale-1to1", dest="one", action="store_true", default=True, help="v2 default: no corridor compression")
    ap.add_argument("--v1", dest="one", action="store_false", help="v1 corridor compression + hub-only buildings")
    ap.add_argument("--trees-only", action="store_true", help="only data/geo/tree_species_map.json + game/data/trees_inventory.*")
    ap.add_argument("--paperclip-only", action="store_true", help="regenerate only the Paperclip heightmap cells and railbed profile")
    ap.add_argument("--paperclip-candidate-dir", help="with --paperclip-only, write candidate files here instead of game/data")
    ap.add_argument("--furman-only", action="store_true", help="b33: add Furman College Way to the existing world.json only")
    ap.add_argument("--south-hudson-only", action="store_true", help="restore South Hudson Street (OSM way 421540033) in the existing world.json only")
    ap.add_argument("--clean-water-buildings-only", action="store_true", help="remove inland-water footprints from existing world/building data, without fetching or rebuilding terrain")
    args = ap.parse_args()
    SCALE_1TO1 = args.one
    if args.clean_water_buildings_only:
        world = json.load(open(OUT))
        world["buildings"] = [json.loads(line) for line in open(BLD_OUT) if line.strip()]
        removed = filter_water_buildings(world)
        if removed:
            write_buildings(world.pop("buildings"))
            # Current world data can have a separately curated church list.
            # Remove only a matching deleted bell location, preserving it and
            # all roads/places verbatim when no such location was present.
            old_churches = world.get("churches", [])
            deleted_churches = [[sum(q[i] for q in building["pts"]) / len(building["pts"]) for i in (0, 1)]
                               for building in removed if building.get("type") == "church"]
            churches = [p for p in old_churches if not any(math.dist(p, q) < 0.001 for q in deleted_churches)]
            if churches != old_churches:
                world["churches"] = churches
                json.dump(world, open(OUT, "w"), separators=(",", ":"))
        print("inland-water buildings removed", len(removed))
        for building in removed:
            print(json.dumps(building, separators=(",", ":")))
        sys.exit(0)
    if args.furman_only:
        print("furman college way m", furman_only())
        sys.exit(0)
    if args.south_hudson_only:
        print("south hudson street m", south_hudson_only())
        sys.exit(0)
    if args.paperclip_only:
        print("paperclip", paperclip_only(args.paperclip_candidate_dir))
        sys.exit(0)
    if args.trees_only:
        print("tree inventory", trees_inventory())
        sys.exit(0)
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
        print("furman college way m", furman_college_way(world))
        print("parks clipped (falls footprint, river) %d -> %d rings" % clip_parks(world, lms))
        focus_geom, focus_data = focus.build(write=True)  # b36: write-gated in __main__ (srs_write_gate)
        before = {k: len(world.get(k, [])) for k in ("buildings", "roads", "sidewalks", "lamps", "trail", "signals")}
        focus.apply(world, focus_geom, focus_data)
        print("focus detail", before, {k: len(world.get(k, [])) for k in before})
    write_world(world)
    json.dump(lms, open(lm_path, "w"), indent=1)
    if SCALE_1TO1:
        try:
            print("restaurants", restaurants())
        except OSError as ex:  # ponytail: offline is fine, rerun later
            print(f"restaurants: Overpass unreachable ({ex})", file=sys.stderr)
        hm = heightmap(lms=lms, world=world)
        json.dump(lms, open(lm_path, "w"), indent=1)  # + springer_street_tunnel floor_m (tunnel_cut)
        print("heightmap %dx%d synthetic=%s rel %.1f..%.1f m" % (hm["cols"], hm["rows"], hm.get("synthetic", False), hm["rel_min"], hm["rel_max"]))
        lc = landcover_polys()
        print("land cover polygons", {k: len(v) for k, v in lc.items()})
        print("canopy raster", canopy_raster(world, lc))
        print("control map px", control_map(world, hm, lc))
        print("terrain textures", terrain_textures())
        if os.path.exists(TREE_INV):
            print("tree inventory", trees_inventory())
        write_world(world)  # + "canopy" grid
        print("falls grid corners, model y", falls_grid(lms, hm))
        print("places", places(world, focus_geom))
        print("search index", search_index.build(world, focus_geom, lms))
    print({k: len(v) for k, v in world.items() if isinstance(v, list)}, os.path.getsize(OUT), "bytes")
    if SCALE_1TO1:
        print("srt_official lines chained into %d trail ribbons" % len(world["trail"]))
