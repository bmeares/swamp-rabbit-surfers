#!/usr/bin/env python3
"""OSM (Overpass) -> game/data/world.json. Stdlib only. Run: python3 tools/osm/osm_to_world.py"""
import json, math, os, sys, urllib.parse, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.join(HERE, "cache", "overpass.json")
MILL_CACHE = os.path.join(HERE, "cache", "mills.json")  # footprints around mill landmarks outside the hubs
OUT = os.path.join(HERE, "..", "..", "game", "data", "world.json")
FIXTURE = os.path.join(HERE, "fixture_world.json")

LAT0, LON0 = 34.84545, -82.40113          # Liberty Bridge (DESIGN.md)
M_LAT = 6371000 * math.pi / 180           # meters per degree latitude
M_LON = M_LAT * math.cos(math.radians(LAT0))
BBOX = (34.83, -82.46, 34.98, -82.38)     # s,w,n,e: Fluor Field/mills .. Travelers Rest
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
    if z >= -3000:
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
    n = len(geom)
    clat, clon = sum(p["lat"] for p in geom) / n, sum(p["lon"] for p in geom) / n
    cx, cz = project(clat, clon)
    return [[round(cx + (p["lon"] - clon) * M_LON, 1), round(cz - (p["lat"] - clat) * M_LAT, 1)] for p in geom]


def project(lat, lon):
    x = (lon - LON0) * M_LON
    z = -(lat - LAT0) * M_LAT
    return [round(x, 1), round(compress_z(z), 1)]


def query():
    s, w, n, e = BBOX
    b = f"({s},{w},{n},{e})"
    hubs = "".join(f'way["building"]({a},{b_},{c},{d});' for a, b_, c, d in HUBS.values())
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
    s, w, n, e = BBOX
    return any(s <= p["lat"] <= n and w <= p["lon"] <= e for p in m["geometry"])


def mill_query(lms):
    boxes = "".join(f'way["building"]({l["lat"] - 0.0018},{l["lon"] - 0.0022},{l["lat"] + 0.0018},{l["lon"] + 0.0022});'
                    for l in lms if l.get("mill"))
    return f"[out:json][timeout:120];({boxes});out geom;"


def convert(osm):
    w = {"origin": [LAT0, LON0], "bands": BANDS, "roads": [], "trail": [], "river": [],
         "buildings": [], "parks": [], "water": [],
         "srt": []}  # srt: indices into trail of the SRT relation's ways, in member order (mile markers)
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
    return w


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
    lm_path = os.path.join(os.path.dirname(OUT), "landmarks.json")
    try:
        osm = fetch()
        osm["elements"] += fetch(MILL_CACHE, mill_query(json.load(open(lm_path))))["elements"]
        world = convert(osm)
    except Exception as ex:  # ponytail: any fetch failure -> fixture, rerun when online
        print(f"Overpass unreachable ({ex}); using {FIXTURE}", file=sys.stderr)
        world = json.load(open(FIXTURE))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    json.dump(world, open(OUT, "w"), separators=(",", ":"))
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
    json.dump(lms, open(lm_path, "w"), indent=1)
    print({k: len(v) for k, v in world.items() if isinstance(v, list)}, os.path.getsize(OUT), "bytes")
