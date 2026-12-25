#!/usr/bin/env python3
"""Which buildings of the City's massing (downtown_catalog.json) stand sunk into the game's ground?

The model's own base is the survey point it was drawn from; some islands were drawn on a lower sheet than the hill they
stand on, and then only the roof looks out of the lawn. Shown for each: how much of the walls is above the highest and the
lowest ground at the footprint, against the building's height. python3 tools/census_buried_buildings.py [--all]
"""
import json, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
B = [b for b in json.loads((ROOT/"game/assets/v2/downtown/downtown_catalog.json").read_text())["buildings"]
     if b["kind"] == "building" and not b["under_landmark"] and b["terrain_under_footprint_y"]]
rows = []
for b in B:
    low, high = b["terrain_under_footprint_y"]
    base, tall = b["position"][1], b["height_m"]
    rows.append((base+tall-(low+high)/2, tall, base, low, high, b))
rows.sort(key=lambda r: r[0]/max(r[1], .1))
buried = [r for r in rows if "--all" in sys.argv or r[0] < min(.72*r[1], r[1]-1.2)]
for out, tall, base, low, high, b in buried:
    c = b.get("county_match") or {}
    where = c.get("base_elev_m")
    print("%-18s %5.1f m tall, %5.1f m look out   base %6.2f  ground %6.2f to %6.2f  survey base %s height %s  %4.0f m2" % (
        b["slug"], tall, out, base, low, high, "%6.2f" % (where-275.5) if where else "  -   ", c.get("height_m", "-"), b["footprint_area_m2"]))
print(len(buried), "of", len(B), "buildings sunk")
