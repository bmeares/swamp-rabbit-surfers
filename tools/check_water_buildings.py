#!/usr/bin/env python3
"""Supplemental-lake building regression, without a world boot or data writes."""
import copy
import importlib.util
import json
from pathlib import Path
import struct
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools/osm"))
spec = importlib.util.spec_from_file_location("osm_to_world", ROOT / "tools/osm/osm_to_world.py")
osm = importlib.util.module_from_spec(spec)
spec.loader.exec_module(osm)


def check(value, message):
    print("WATER_BUILDINGS", "PASS" if value else "FAIL", message)
    if not value:
        raise AssertionError(message)


# The exact two OSM footprints previously visible in the middle of Furman Lake.
bad = [
    {"pts": [[-3624.3, -9110.6], [-3610.9, -9092.7], [-3613.1, -9091.0], [-3611.4, -9088.7], [-3617.2, -9084.4], [-3618.9, -9086.7], [-3621.0, -9085.2], [-3634.4, -9103.1]], "type": "church", "hub": True, "height": None, "levels": None},
    {"pts": [[-3606.5, -9130.2], [-3597.7, -9117.7], [-3607.7, -9110.8], [-3616.5, -9123.3]], "type": "yes", "hub": False, "height": None, "levels": None},
]
world = json.loads((ROOT / "game/data/world.json").read_text())
world["buildings"] = copy.deepcopy(bad)
check(osm.filter_water_buildings(world) == bad and not world["buildings"],
      "both actual Furman footprints are rejected using the supplemental shoreline")

# No centroid-only deletion: a shore-crossing footprint and a near-shore lot stay.
lake = [[0, 0], [100, 0], [100, 100], [0, 100]]
deep = {"pts": [[40, 40], [50, 40], [50, 50], [40, 50]], "type": "yes"}
shore = {"pts": [[-5, 40], [10, 40], [10, 50], [-5, 50]], "type": "yes"}
edge = {"pts": [[1, 40], [3, 40], [3, 50], [1, 50]], "type": "yes"}
legitimate = [dict(copy.deepcopy(deep), type=kind) for kind in ["bridge", "roof", "gazebo", "pavilion", "boathouse", "temple", "shrine"]]
fixture = {"buildings": [deep, shore, edge] + legitimate, "water": [lake]}
check(osm.filter_water_buildings(fixture, []) == [deep]
      and fixture["buildings"] == [shore, edge] + legitimate,
      "shore lots and explicit bridges, lake shelters, boathouses and temples stay unchanged")

# Current shipped JSON and compact binary both have the repaired building count.
buildings = [json.loads(line) for line in (ROOT / "game/data/buildings.json").read_text().splitlines() if line]
world = json.loads((ROOT / "game/data/world.json").read_text())
world["buildings"] = buildings
check(not osm.filter_water_buildings(world), "shipped footprint data contains no remaining deep-water building")
check(all(building not in buildings for building in bad), "both offending Furman records are absent from shipped data")
data = (ROOT / "game/data/buildings.bin").read_bytes()
check(data[:4] == b"SRB1" and struct.unpack_from("<I", data, 4)[0] == len(buildings),
      "packed footprint count matches repaired JSON")
n, points, strings = struct.unpack_from("<III", data, 4)
offset = 16
for _ in range(strings):
    length = struct.unpack_from("<H", data, offset)[0]
    offset += 2 + length
starts = struct.unpack_from(f"<{n + 1}I", data, offset)
xy_offset = offset + 4 * (n + 1) + 17 * n
same_geometry = True
for i, building in enumerate(buildings):
    packed = struct.unpack_from(f"<{2 * (starts[i + 1] - starts[i])}d", data, xy_offset + 16 * starts[i])
    expected = tuple(value for point in building["pts"] for value in point)
    same_geometry = same_geometry and packed == expected
check(same_geometry and starts[-1] == points, "every retained packed footprint exactly matches its JSON geometry/order")
old_bell = [sum(p[i] for p in bad[0]["pts"]) / len(bad[0]["pts"]) for i in [0, 1]]
check(old_bell not in world["churches"], "removed lake church no longer creates a phantom noon bell")
landmarks = json.loads((ROOT / "game/data/landmarks.json").read_text())
check(any(lm["id"] == "furman_bell_tower" for lm in landmarks), "authored Furman Bell Tower remains in landmark data")
print("WATER_BUILDINGS DONE")
