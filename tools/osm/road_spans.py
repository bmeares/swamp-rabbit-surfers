#!/usr/bin/env python3
"""Fit reviewed grade separations missing from the native road snapshot.

Run after changing path_grade.json. Use --write to refresh the local overlay.
Profiles use the game's existing metre units, stations and end keys.
"""

import argparse
import json
import math
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np

from crossings import cleveland_trail, downtown, east_fwy, green_line, laurens, little_creek, mcdaniel, north_trail, pete_hollis, reedy, small_crossings, southern_fwy, stone, washington, woodland
from path_grade import Raster, key_of

DATA = Path(__file__).resolve().parents[2] / "game/data"
OUT = DATA / "content/road_spans.json"
SITES = (stone, east_fwy, green_line, laurens, mcdaniel, reedy, downtown, small_crossings, southern_fwy, north_trail, woodland, washington, pete_hollis, cleveland_trail, little_creek)


def validate(world, grade, spans):
    roads = defaultdict(list)
    for r in world["roads"]:
        pts = r["pts"]
        if len(pts) > 1:
            roads[key_of(pts[0], pts[-1])].append(r)
    existing = {b["key"] for b in grade["bridges"]}
    # The engine merges fitted street and sidewalk geometry into one table
    # keyed by the original directed endpoints. Never let an edit silently
    # miss its target, replace two lines or depend on dictionary order.
    lines = Counter(key_of(p[0], p[-1]) for p in world["sidewalks"] if len(p) > 1)
    lines.update({key: len(records) for key, records in roads.items()})
    fitted, lanes = set(), set()
    for key, rec in spans.items():
        if len(roads[key]) != 1 or key in existing or roads[key][0].get("bridge"):
            raise ValueError(f"Conflicting or missing road {key}. Check the map for a replacement bridge.")
        if not rec["way"] or len(rec["y"]) < 2 or not all(map(math.isfinite, rec["y"])):
            raise ValueError(f"Invalid deck profile at {key}")
        if not 0 < rec["hw"] <= 18 or not 0 <= rec["walk_m"] <= 4 or not 0 < rec["thick"] <= 4:
            raise ValueError(f"Bad dimensions at {key}")
        for low in rec["under"]:
            if len(roads[low]) != 1 or low in spans:
                raise ValueError(f"Ambiguous lower road {low} under {key}")
        for line, points in rec.get("ribbons", {}).items():
            if lines[line] != 1 or line in fitted or (line in spans and line != key):
                raise ValueError(f"Ambiguous street or walk {line} at {key}")
            if rec.get("reroute") and len(roads[line]) != 1:
                raise ValueError(f"Routed ribbon {line} must be a unique road")
            fitted.add(line)
            # An empty walk removes a duplicate strip over the cut. A road
            # must still provide the two distinct ends used by the mesh.
            if not points and line not in roads:
                continue
            if (len(points) < 2 or any(len(p) != 2 or not all(map(math.isfinite, p)) for p in points)
                    or any(math.dist(a, b) < .01 for a, b in zip(points, points[1:]))):
                raise ValueError(f"Invalid geometry for {line} at {key}")
        for line, offsets in rec.get("lanes", {}).items():
            if len(roads[line]) != 1 or line in lanes or len(offsets) not in (1, 2) or not all(
                    math.isfinite(v) and v > 0 for v in offsets):
                raise ValueError(f"Bad traffic offset for {line} at {key}")
            lanes.add(line)
        starts = rec.get("walk_start", [0., 0.])
        if len(starts) != 2 or not all(math.isfinite(v) and v >= 0 for v in starts):
            raise ValueError(f"Invalid sidewalk offsets at {key}")
        if rec.get("med", 0) not in (-1, 0, 1):
            raise ValueError(f"Unknown median side at {key}")
        rec["y"] = [round(h, 4) for h in rec["y"]]


def build():
    terrain = Raster()
    world = json.loads((DATA / "world.json").read_text())
    grade = json.loads((DATA / "path_grade.json").read_text())
    if grade["size"] != [terrain.cols, terrain.rows]:
        raise ValueError("Path grades do not match the height map")
    for i, j, y in grade["edits"]:
        terrain.h[j, i] = y
    before = terrain.h.copy()
    spans = {}
    for group in SITES:
        deck = {}
        group.apply(terrain, world, deck)
        if spans.keys() & deck.keys():
            raise ValueError(f"Duplicate bridge in {group.__name__}")
        spans.update(deck)
    validate(world, grade, spans)
    rows, cols = np.where(np.abs(terrain.h - before) > .0005)
    edits = [[int(i), int(j), round(terrain.h[j, i], 3)] for j, i in zip(rows, cols)]
    return {"size": grade["size"], "spans": spans, "edits": edits}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    data = build()
    payload = json.dumps(data, separators=(",", ":"), sort_keys=True, allow_nan=False) + "\n"
    if args.write:
        OUT.write_text(payload)
    elif not OUT.is_file() or OUT.read_text() != payload:
        raise SystemExit("Road spans are stale. Rebuild with tools/osm/road_spans.py --write.")
    print(f"{len(data['spans'])} surveyed carriageways, {len(data['edits'])} local elevation edits")


if __name__ == "__main__":
    main()
