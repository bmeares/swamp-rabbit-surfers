#!/usr/bin/env python3
"""Match the local Overpass survey to world.json for native road paint and widths.

Verify with python tools/osm/arterial_paint.py after refreshing the v2 cache.
Pass --write to regenerate the standalone paint table.
GPATS Laurens Road corridor plan (2022 draft, PDF p.51) shows white lane
dividers. Greenville's Augusta Street Improvements documents the three-lane
section. Apply these patterns by explicit tags, never by street name alone.
"""
import argparse
import json
import math
from collections import Counter, defaultdict
from pathlib import Path

import focus
import osm_to_world as osm

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "game/world/arterial_paint.json"
# Ribbon widths in world_builder.gd. The runtime also checks the graded width.
WIDTH = {"motorway": 14, "trunk": 12, "primary": 10, "secondary": 9}


def profile(tags):
    """Return same-direction lane count or 'shared' for a 1+1+1 cross section."""
    if tags.get("highway") not in WIDTH or tags.get("surface") not in ("asphalt", "concrete", "paved"):
        return None
    if tags.get("junction") or tags.get("bridge") or tags.get("tunnel") or tags.get("lanes:reversible"):
        return None
    n = tags.get("lanes")
    if tags.get("oneway") == "yes" and n in ("2", "3", "4"):
        if tags.get("lanes:forward", n) == n and not tags.get("lanes:backward") and not tags.get("lanes:both_ways"):
            return int(n)
    if (n == "3" and tags.get("oneway", "no") == "no"
            and tags.get("lanes:forward") == tags.get("lanes:backward") == tags.get("lanes:both_ways") == "1"
            and tags.get("turn:lanes:both_ways") in (None, "left")):
        return "shared"
    return None


# Additional traffic-only OSM ways on either side of surveyed crossings.
# Include clipped I-85 and I-385 links separately by ref below. No paint
# changes on downtown, bridge, turn-pocket or narrowed sections.
APPROACHES = {
    48191039, 48191042, 711244785, 711528338,  # Pete Hollis Boulevard
    12406379, 308306607, 778713740, 778713741, 1062459860, 1062459861,  # East North
    37701403, 117831630, 117831632, 119709502, 183589378, 183589381, 183589382,
    310652432, 396476216,  # North Academy
    37794568, 244626538, 244626542, 244626543, 332287316, 359172255, 359172256,
    368520396, 671301305, 1177652195, 1177652196, 1177652217,  # Pleasantburg
    148875217, 477384935, 477384940, 477384943, 477384948, 477616370, 477616376,  # Roper
    148875893, 298351032, 298351036, 311499236, 311499237, 316565385, 316565386,
    316565387, 316565388, 316565390, 316565393, 1071822917,  # Haywood
    37435726, 655415109,  # Woodruff
    38160539, 38160547, 49292216, 49292219, 120086942,  # US 25 and Poinsett
}


# Reviewed OSM ways only. Omit bridge approaches, trail crossings, sections
# with uncertain lane assignments and ways narrowed in path_grade.json.
REVIEWED = {
    "Wade Hampton Boulevard": {
        41427388, 1359304436, 1359304437, 396474787,
    },
    "Laurens Road": {
        749827499, 1389266422, 749830433, 1358094370, 170996983, 750003295, 1171766792,
        750003300, 1171766789, 1171766785, 1171766786, 1171766787, 71337065, 1258855225,
        186582779, 1358090070, 876020198, 363380606, 1312832737, 363380627, 1474549936,
        606163919, 606163921, 363380644, 363380657, 1171460627, 111050965,
    },
    "North Pleasantburg Drive": {
        37721379, 1173431881, 1173431880, 113473339, 932447411, 1064848029, 932492714,
        750028663, 1412163132, 1412163131, 750028662, 1369914039, 12404028, 241572317,
        1184731263, 12453266, 244626536, 752281901, 752281899, 171616762,
    },
    "South Pleasantburg Drive": {
        186582784, 1171766806, 368520401, 1221415482, 1221415483, 1221415484, 1221415485,
        417191675, 1221415486, 106705428, 1221415489, 1221415488, 1221415490, 1221415491,
    },
    "Woodruff Road": {
        12432916,
        1165115059, 765867231, 1165115028, 1165115021, 1165115022, 368520405, 1165115005,
        1165115002, 1115590124, 1164679169, 1164679170, 368520406, 1164679172,
    },
    "Haywood Road": {
        1151096483, 316565394, 316565410, 1272147033, 1272147032, 118338352, 1272147034,
        1272147036, 1272147037, 750010587,
        # Green Line underpass and Halton Road, southwest to northeast.
        # City 2026 Pictometry shows three incoming lanes on 1167204740,
        # matching lanes:backward despite four entries in turn:lanes:backward.
        1167204746, 1167204739, 1167204741, 1167204740, 1167204747,
    },
}


def two_way(tags, way_id):
    """[forward, backward, shared left, metres curb to curb] or no change."""
    name = tags.get("name")
    if way_id not in REVIEWED.get(name, ()) or tags.get("highway") not in ("primary", "secondary"):
        return None
    if tags.get("oneway", "no") != "no" or tags.get("lanes") not in ("4", "5", "6", "7"):
        return None
    if any(tags.get(t) for t in ("junction", "bridge", "tunnel", "lanes:reversible", "width")):
        return None
    # GPATS Laurens Road plan, pp. 27–28, nodes 3 and 4: pavement
    # visible on these particular ways even though OSM omits surface.
    if tags.get("surface") not in ("asphalt", "concrete", "paved"):
        if "surface" in tags or way_id not in (186582779, 1358090070, 876020198):
            return None
    count = int(tags["lanes"])
    f, b = tags.get("lanes:forward"), tags.get("lanes:backward")
    shared = tags.get("lanes:both_ways", "0")
    if not count % 2 and f is None and b is None:
        f = b = str(count // 2)
    if f not in ("2", "3", "4") or b not in ("2", "3", "4") or shared not in ("0", "1"):
        return None
    f, b, shared = int(f), int(b), int(shared)
    if f + b + shared != count or abs(f - b) + shared != count % 2:
        return None
    if tags.get("turn:lanes:both_ways") not in (None, "left"):
        return None
    # Nominal widths, not measured by OSM. Keep both 30 cm margins.
    # Wade Hampton's mapped walks leave a wider verge. The Expo block
    # and its continuations have tight walks on the west curb.
    lane = 3.2 if name == "Wade Hampton Boulevard" else 3.0
    if way_id in (171616762, 752281899, 752281901, 750010587):
        lane = 2.9
    return [f, b, shared, round(0.6 + count * lane, 2)]


def endpoints(pts):
    return "%d,%d|%d,%d" % tuple(round(x * 10) for x in (*pts[0], *pts[-1]))


def build(survey, roads, half_widths, downtown, boundary):
    tagged = defaultdict(list)
    for way in survey["elements"]:
        tags = way.get("tags", {})
        if way["type"] == "way" and tags.get("highway") in WIDTH and way.get("geometry"):
            # Apply the same clipping as world.json so split ways at the city
            # boundary still match exactly, down to the last tenth of a metre.
            pts = [osm.project(p["lat"], p["lon"]) for p in way["geometry"]]
            for line in focus.clip_lines([pts], boundary):
                tagged[tuple(map(tuple, line))].append((tags, way["id"]))

    by_way = {}
    one_way_hw = {}
    sections = {}
    lengths = Counter()
    keys = Counter((r["class"], endpoints(r["pts"])) for r in roads if r["pts"])
    for road in roads:
        kind, name, pts = road["class"], road["name"], road["pts"]
        if kind not in WIDTH or len(pts) < 2 or name in ("North Main Street", "South Main Street", "South Church Street"):
            continue
        key = endpoints(pts)
        matches = tagged.get(tuple(map(tuple, pts)), [])
        if keys[kind, key] != 1 or len(matches) != 1:
            continue
        tags, way_id = matches[0]
        if tags["highway"] != kind or tags.get("name", "") != name:
            continue
        width = min(road.get("width_m", WIDTH[kind]), 2 * half_widths.get(key, WIDTH[kind]))
        freeway = kind == "motorway" and tags.get("ref") in ("I 85", "I 385")
        if ((freeway or way_id in APPROACHES) and tags.get("oneway") == "yes"
                and not any(tags.get(t) for t in ("lanes:backward", "lanes:both_ways", "lanes:reversible"))):
            one_way_hw[kind + "|" + key] = width / 2
        if road.get("bridge") or any(math.dist(p, downtown) < 1500 for p in pts):
            continue
        section = two_way(tags, way_id)
        if section and key not in half_widths and "width_m" not in road:
            sections[kind + "|" + key] = section
            lengths[name, tuple(section)] += sum(map(math.dist, pts, pts[1:]))
            continue
        paint = profile(tags)
        # Allow for the shader's 30 cm margins before measuring lane space.
        if not paint or width < 0.6 + 2.8 * (3 if paint == "shared" else paint):
            continue
        by_way[kind + "|" + key] = paint
        lengths[name or kind, paint] += sum(map(math.dist, pts, pts[1:]))
        # Numeric paint profiles already prove forward travel. Only retain
        # widths that differ from the traffic graph's road class defaults.
        if paint != "shared":
            if width != WIDTH[kind]:
                one_way_hw[kind + "|" + key] = width / 2
            else:
                one_way_hw.pop(kind + "|" + key, None)
    return by_way, sections, one_way_hw, lengths


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    data = ROOT / "game/data"
    survey = json.loads(Path(osm.CACHE_V2).read_text())
    roads = json.loads((data / "world.json").read_text())["roads"]
    widths = json.loads((data / "path_grade.json").read_text())["road_hw"]
    main = next(p for p in json.loads((data / "landmarks.json").read_text()) if p["id"] == "main_street")
    boundary, _ = focus.build(write=False)
    ways, sections, one_way_hw, lengths = build(survey, roads, widths, (main["x"], main["z"]), boundary)
    if not ways:
        raise SystemExit("No matching OSM ways. Check the v2 cache and game projection.")
    out = {"source": "© OpenStreetMap contributors, ODbL, " + survey["osm3s"]["timestamp_osm_base"], "ways": ways, "two_way": sections, "one_way_hw": one_way_hw}
    payload = json.dumps(out, indent=2, sort_keys=True, ensure_ascii=False) + "\n"
    if args.write:
        OUTPUT.write_text(payload)
    elif not OUTPUT.exists() or OUTPUT.read_text() != payload:
        raise SystemExit("Arterial paint differs from the cached survey. Run with --write to regenerate.")
    print(f"{len(ways)} paint-only + {len(sections)} two-way sections, {sum(lengths.values()) / 1000:.2f} km (both carriageways counted separately)")
    for (name, paint), metres in lengths.most_common():
        print(f"{metres:7.0f} m  {paint!s:>6}  {name}")
