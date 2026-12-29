#!/usr/bin/env python3
"""Place Greenlink stop furniture using GTFS, OSM and the current street network.

godot --headless --path game -s ../tools/probe_greenlink_clearance.gd -- --report="$PWD/build/greenlink.json"
python3 tools/build_greenlink_stops_data.py --audit build/greenlink.json --write
Omit --write to verify the existing file. To refresh amenities, pass --osm
with an Overpass JSON export of highway=bus_stop nodes for the region.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORLD_PATH = ROOT / "game/data/world.json"
PLACES_PATH = ROOT / "game/data/places.json"
ACCESS_PATH = ROOT / "game/data/content/street_access.json"
GEO_STOPS_PATH = ROOT / "data/geo/transit_stops.geojson"
OSM_PATH = ROOT / "tools/osm/greenlink_amenities.json"
OUT_PATH = ROOT / "game/data/content/greenlink_stops.json"


def ll_to_xz_fn(orig_lat: float, orig_lon: float):
    m_lat = 111320.0
    m_lon = 111320.0 * math.cos(math.radians(orig_lat))
    return lambda lat, lon: ((lon - orig_lon) * m_lon, -(lat - orig_lat) * m_lat)


def is_handbuilt_core(routes: list[str], names: list[str], x: float, z: float) -> bool:
    if "910" in routes:
        return True
    if any("Transit Center" in n or "Terminal" in n for n in names):
        return True
    # Downtown core (Main St, Falls Park, Peace Center, Heritage Green, West End core)
    if -450.0 <= x <= 350.0 and -950.0 <= z <= 250.0:
        return True
    # Unity Park hand-built grounds
    if -1300.0 <= x <= -850.0 and -860.0 <= z <= -520.0:
        return True
    # Travelers Rest hand-built shops/depot
    if -1700.0 <= x <= -1100.0 and -12500.0 <= z <= -11800.0:
        return True
    return False


def shorten_stop_name(name: str) -> str:
    s = name.strip()
    for old, new in [
        ("Greenlink Transit Center", "Transit Center"),
        ("Greenville Tech Front Entrance", "Greenville Tech"),
        ("PRISMA Health (ER Entrance)", "PRISMA Health ER"),
        ("Phillis Wheatley Community Ctr", "Phillis Wheatley Ctr"),
        ("Fluor Field Main St Entrance", "Fluor Field"),
        ("Social Security Administration", "Social Security"),
        (" (Outbound)", " (OB)"),
        (" (Inbound)", " (IB)"),
        (" (Southbound)", " (SB)"),
        (" (Northbound)", " (NB)"),
    ]:
        s = s.replace(old, new)
    if len(s) > 28:
        s = s[:27].rstrip(" &-/") + "."
    return s


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--audit", required=True, type=Path, help="Current output of probe_greenlink_clearance.gd")
    parser.add_argument("--osm", type=Path, default=OSM_PATH)
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--out", type=Path, default=OUT_PATH)
    args = parser.parse_args()
    world = json.loads(WORLD_PATH.read_text())
    places = json.loads(PLACES_PATH.read_text())
    access = json.loads(ACCESS_PATH.read_text())
    geo_stops = json.loads(GEO_STOPS_PATH.read_text())["features"]
    osm_elements = json.loads(args.osm.read_text())["elements"]
    sample = json.loads(args.audit.read_text())
    for path, key in ((ACCESS_PATH, "access_sha256"), (PLACES_PATH, "routes_sha256")):
        if sample.get(key) != hashlib.sha256(path.read_bytes()).hexdigest():
            parser.error(f"Clearance is stale for {path.name}. Run probe_greenlink_clearance.gd again.")
    audit = sample["stops"]

    ll_to_xz = ll_to_xz_fn(*world["origin"])

    route_colors = {r["id"]: r.get("color", "#218b6c") for r in places["routes"]}

    # Collect all 410 unique physical stops
    stop_meta: dict[str, dict] = {}
    for r in places["routes"]:
        rid = r["id"]
        for idx, st in enumerate(r["stops"]):
            key = f"{rid}_{idx}"
            row = access["stops"].get(key, [])
            pkey = row[0] if len(row) == 1 else key
            if pkey not in stop_meta:
                prow = access["stops"][pkey]
                stop_meta[pkey] = {
                    "x": float(prow[0]),
                    "z": float(prow[1]),
                    "routes": list(prow[3]),
                    "names": [],
                }
            if st[1] not in stop_meta[pkey]["names"]:
                stop_meta[pkey]["names"].append(st[1])

    if set(audit) != set(stop_meta):
        parser.error("Clearance keys differ from the physical stops in the game.")

    # Poles may move to the far side of a junction for boarding clearance.
    # The plaque belongs to the named stop, even if another pole is closer.
    by_name: dict[str, list] = {}
    for f in geo_stops:
        lon, lat = f["geometry"]["coordinates"]
        props = f["properties"]
        routes = {r.strip() for r in (props.get("routes") or "").split(",")}
        sid = str(props["stop_id"]).split("_", 1)[-1]
        by_name.setdefault(props["name"], []).append((routes, ll_to_xz(lat, lon), sid))
    for m in stop_meta.values():
        name = m["names"][0]
        if name not in by_name:
            parser.error(f"No GTFS stop named {name!r}")
        routes, location = set(m["routes"]), (m["x"], m["z"])
        m["stop_id"] = min(
            by_name[name],
            key=lambda g: (not routes.intersection(g[0]), math.dist(location, g[1]), g[2]),
        )[2]

    # Match OSM verified tags 1-to-1 to closest physical stop within 40m
    osm_pts = [(ll_to_xz(e["lat"], e["lon"]), e.get("tags", {})) for e in osm_elements]
    stop_osm: dict[str, tuple[tuple[int, int, float], dict]] = {}
    for (ox, oz), tags in osm_pts:
        if not any(tags.get(t) in ("yes", "no") for t in ("shelter", "bench", "bin", "lit")):
            continue
        best_k, best_d = min(
            ((k, math.hypot(m["x"] - ox, m["z"] - oz)) for k, m in stop_meta.items()),
            key=lambda t: t[1],
        )
        if best_d >= 40.0:
            continue
        rank = (
            1 if tags.get("shelter") == "yes" else 0,
            1 if tags.get("bench") == "yes" else 0,
            -best_d,
        )
        prev = stop_osm.get(best_k)
        if prev is None or rank > prev[0]:
            stop_osm[best_k] = (rank, tags)

    stops_out: dict[str, dict] = {}
    counts = {"shelter": 0, "bench": 0, "solstop": 0, "basic": 0, "trolley": 0}
    bins_pole = 0
    pads_basic = 0

    for k in sorted(stop_meta.keys()):
        m = stop_meta[k]
        au = audit[k]
        hb = is_handbuilt_core(m["routes"], m["names"], m["x"], m["z"])
        osm_tags = stop_osm[k][1] if k in stop_osm else {}
        is_trolley = "910" in m["routes"]

        tier = "trolley" if is_trolley else "basic"
        slot = None
        pole_bin = False
        pad = False

        if not hb:
            if osm_tags.get("shelter") == "yes" and au["shelter"]["ok"]:
                tier = "shelter"
                slot = [au["shelter"]["dx"], au["shelter"]["dz"]]
            elif osm_tags.get("bench") == "yes" and au["bench"]["ok"]:
                tier = "bench"
                slot = [au["bench"]["dx"], au["bench"]["dz"]]
            elif (
                len(m["routes"]) >= 2
                and osm_tags.get("bench") != "no"
                and osm_tags.get("shelter") != "yes"
                and au["solstop"]["ok"]
            ):
                # Multi-route suburban transfer stop beyond downtown: Greenlink
                # 2025 Bus Stop Design Guide §§2.2.2 & 3.2.5 Solar Bench Package.
                tier = "solstop"
                slot = [au["solstop"]["dx"], au["solstop"]["dz"]]
                pole_bin = True
            else:
                if osm_tags.get("bin") == "yes":
                    pole_bin = True
                # Basic stop ADA landing pad only where not already on a paved sidewalk
                if au["pad"] and au["walk_d"] > 0.35:
                    pad = True
        else:
            # Inside hand-built core: never place shelters, benches, SolStops, or pads.
            if not is_trolley and osm_tags.get("bin") == "yes":
                pole_bin = True

        counts[tier] += 1
        if pole_bin:
            bins_pole += 1
        if pad:
            pads_basic += 1

        rec: dict = {
            "id": m["stop_id"],
            "name": shorten_stop_name(m["names"][0]),
            "tier": tier,
        }
        if slot is not None:
            rec["slot"] = slot
        if pole_bin:
            rec["bin"] = True
        if pad:
            rec["pad"] = True
        stops_out[k] = rec

    payload = {
        "version": 1,
        "source": "Greenlink GTFS (data/geo/transit_stops.geojson), 2025 Greenlink Bus Stop Design Guide (greenvillesc.gov), stop amenities © OpenStreetMap contributors (https://www.openstreetmap.org/copyright), checked against game geometry.",
        "route_colors": route_colors,
        "stops": stops_out,
    }
    packed = json.dumps(payload, separators=(",", ":"), ensure_ascii=False) + "\n"
    if args.write:
        args.out.write_text(packed, encoding="utf-8")
    elif not args.out.is_file() or args.out.read_text(encoding="utf-8") != packed:
        parser.error(f"{args.out} differs. Review the current audit and regenerate with --write.")
    print(f"{'Wrote' if args.write else 'Verified'} {args.out} ({args.out.stat().st_size} bytes)")
    print("Tier counts:", counts, f"pole_bins={bins_pole} basic_pads={pads_basic}")


if __name__ == "__main__":
    main()
