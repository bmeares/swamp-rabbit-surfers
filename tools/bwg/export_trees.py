#!/usr/bin/env python3
"""City of Greenville street / park tree inventory (PlanIT Geo TreePlotter, Community Engagement Map) ->
data/geo/tree_inventory.geojson.

The public map (https://cem.pg-cloud.com/GreenvilleSC) is a Mapbox GL app. It reads
  https://cem.pg-cloud.com/customers/GreenvilleSC/tree_map_config.json   (fields + value -> name lookups, 24,598 trees)
and draws the points from Mapbox vector tiles (gzip'd protobuf, layer "trees", maxzoom 15):
  https://cem.pg-cloud.com/customers/GreenvilleSC/trees/{z}/{x}/{y}.pbf
Per point: species_common (code), landuse (code), status (0 alive, 1 dead, 2 removed, 3 stump, 4..6 proposed site),
dbh (class code: 1 = 0-3 in, 2 = 3-6, 3 = 6-12, 4 = 12-18, 5 = 18-24, 6 = 24-30, 7 = 30-36, 8 = 36+), i-Tree
benefit numbers. No height, no condition, no scientific name, no feature id in the tiles.
This script fetches every z15 tile over the game's road extent (LC bbox 34.745..35.004 N, -82.54..-82.269 W), decodes
them with a small stdlib MVT reader, dedupes the points repeated in tile buffers, and writes WGS84 GeoJSON with
species (common name), species_code, dbh_class, dbh_cm (class midpoint), landuse, status, source_id (sha1 of the
rounded position + codes; stable across runs). Cached raw tiles: tools/bwg/cache/trees_z15/.

    python3 tools/bwg/export_trees.py          # ~2 min first run (one request per tile, 0.1 s apart); stdlib only
Terms: the site states it "provides real-time access to our city's tree data"; neither the page, its config nor the
bundle carries a license or terms of use (checked 2026-09-25). Recorded in docs/DATA_SOURCES.md; used here to place
trees in the game only."""
import gzip, hashlib, json, math, os, struct, sys, time, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASE = "https://cem.pg-cloud.com/customers/GreenvilleSC"
CACHE = Path(__file__).resolve().parent / "cache" / "trees_z15"
OUT = ROOT / "data" / "geo" / "tree_inventory.geojson"
CFG_OUT = ROOT / "data" / "geo" / "tree_inventory_config.json"
BBOX = (34.745, -82.54, 35.004, -82.269)  # s, w, n, e
Z = 15
DBH_CM = {1: 3.8, 2: 11.4, 3: 22.9, 4: 38.1, 5: 53.3, 6: 68.6, 7: 83.8, 8: 100.0}  # class midpoints (36+ in: 100 cm)
UA = {"User-Agent": "swamp-rabbit-surfers/0.1 (game data pipeline)"}


# --- minimal Mapbox Vector Tile reader (points; stdlib) ---
def _varint(b, i):
    r = s = 0
    while True:
        c = b[i]; i += 1; r |= (c & 0x7F) << s; s += 7
        if c < 0x80: return r, i
def _fields(b):
    i = 0
    while i < len(b):
        k, i = _varint(b, i); f, w = k >> 3, k & 7
        if w == 0: v, i = _varint(b, i)
        elif w == 1: v = b[i:i+8]; i += 8
        elif w == 2:
            n, i = _varint(b, i); v = b[i:i+n]; i += n
        elif w == 5: v = b[i:i+4]; i += 4
        else: raise ValueError(w)
        yield f, w, v
def _packed(b):
    i, out = 0, []
    while i < len(b):
        v, i = _varint(b, i); out.append(v)
    return out
def _value(b):
    for f, w, v in _fields(b):
        if f == 1: return v.decode('utf-8', 'replace')
        if f == 2: return struct.unpack('<f', v)[0]
        if f == 3: return struct.unpack('<d', v)[0]
        if f in (4, 5): return v
        if f == 6: return (v >> 1) ^ -(v & 1)
        if f == 7: return bool(v)
def decode(data):
    if data[:2] == b'\x1f\x8b': data = gzip.decompress(data)
    layers = {}
    for f, w, lb in _fields(data):
        if f != 3: continue
        name, keys, vals, feats, extent = '', [], [], [], 4096
        for g, w2, v in _fields(lb):
            if g == 1: name = v.decode()
            elif g == 2: feats.append(v)
            elif g == 3: keys.append(v.decode())
            elif g == 4: vals.append(_value(v))
            elif g == 5: extent = v
        out = []
        for fb in feats:
            fid, tags, typ, geom = None, [], 0, []
            for g, w2, v in _fields(fb):
                if g == 1: fid = v
                elif g == 2: tags = _packed(v)
                elif g == 3: typ = v
                elif g == 4: geom = _packed(v)
            props = {keys[tags[k]]: vals[tags[k + 1]] for k in range(0, len(tags), 2)}
            pts, x, y, i = [], 0, 0, 0
            while i < len(geom):
                cmd, cnt = geom[i] & 7, geom[i] >> 3; i += 1
                for _ in range(cnt if cmd in (1, 2) else 0):
                    dx, dy = geom[i], geom[i + 1]; i += 2
                    x += (dx >> 1) ^ -(dx & 1); y += (dy >> 1) ^ -(dy & 1); pts.append((x, y))
            out.append({'id': fid, 'type': typ, 'props': props, 'pts': pts})
        layers[name] = {'extent': extent, 'features': out}
    return layers


def get(url, dst=None):
    if dst is not None and dst.exists():
        return dst.read_bytes()
    for attempt in range(4):
        try:
            data = urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60).read()
            if dst is not None:
                dst.parent.mkdir(parents=True, exist_ok=True)
                dst.write_bytes(data)
            time.sleep(0.1)
            return data
        except OSError as ex:
            print(f"{url}: {ex}", file=sys.stderr)
            time.sleep(5 * (attempt + 1))
    raise OSError(url)


def tile_xy(lat, lon):
    n = 2 ** Z
    return int((lon + 180) / 360 * n), int((1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n)


def to_ll(tx, ty, px, py, extent):
    n = 2 ** Z
    x = (tx + px / extent) / n
    y = (ty + py / extent) / n
    return x * 360 - 180, math.degrees(math.atan(math.sinh(math.pi * (1 - 2 * y))))


def main():
    cfg = json.loads(get(f"{BASE}/tree_map_config.json"))
    CFG_OUT.write_text(json.dumps({k: cfg[k] for k in ("fields", "map") if k in cfg}, indent=0))
    names = {f["name"]: {v["value"]: v["alias"] for v in f.get("values", [])} for f in cfg["fields"]}
    s, w, n, e = BBOX
    x0, y0 = tile_xy(n, w)
    x1, y1 = tile_xy(s, e)
    seen, feats, tiles, stat = set(), [], 0, {}
    for tx in range(x0, x1 + 1):
        for ty in range(y0, y1 + 1):
            raw = get(f"{BASE}/trees/{Z}/{tx}/{ty}.pbf", CACHE / f"{tx}_{ty}.pbf")
            tiles += 1
            if raw[:1] == b"<" or not raw:  # the SPA answers HTML where there is no tile
                continue
            lay = decode(raw).get("trees")
            if not lay:
                continue
            for f in lay["features"]:
                p = f["props"]
                for px, py in f["pts"]:
                    if not (0 <= px < lay["extent"] and 0 <= py < lay["extent"]):
                        continue  # tile buffer: the neighbour tile owns it
                    lon, lat = to_ll(tx, ty, px, py, lay["extent"])
                    if not (s <= lat <= n and w <= lon <= e):
                        continue
                    key = (round(lat, 6), round(lon, 6), p.get("species_common"), p.get("dbh"), p.get("status"))
                    if key in seen:
                        continue
                    seen.add(key)
                    st = names["status"].get(p.get("status"), str(p.get("status")))
                    stat[st] = stat.get(st, 0) + 1
                    feats.append({"type": "Feature", "geometry": {"type": "Point", "coordinates": [round(lon, 7), round(lat, 7)]},
                                  "properties": {"species": names["species_common"].get(p.get("species_common"), ""),
                                                 "species_code": p.get("species_common"), "dbh_class": p.get("dbh"),
                                                 "dbh_cm": DBH_CM.get(p.get("dbh")), "dbh_range": names["dbh"].get(p.get("dbh")),
                                                 "height_m": None, "condition": None, "status": st,
                                                 "landuse": names["landuse"].get(p.get("landuse")),
                                                 "source_id": hashlib.sha1(repr(key).encode()).hexdigest()[:12]}})
    OUT.write_text(json.dumps({"type": "FeatureCollection", "source": f"{BASE}/trees/{{z}}/{{x}}/{{y}}.pbf (z{Z})",
                               "features": feats}, separators=(",", ":")))
    print(f"tiles {tiles} ({x0}..{x1} x {y0}..{y1}), points {len(feats)} (config says {cfg.get('aggregateData', {}).get('treeCount')}), status {stat}")


if __name__ == "__main__":
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("data/geo/tree_inventory*.json")  # b36: real data build only with --write (docs/TESTING.md)
    sys.exit(main())
