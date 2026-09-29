"""Keep the authored zoo inside Greenville's published parcel boundary.

Run from the repository root: python3 tools/check_zoo_footprint.py
The boundary is a projected copy of the City ParksGrounds Zoo polygon; its
source URL and projection are recorded in game/data/zoo_boundary.json.
"""

import json
import math
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "game/world/zoo.gd").read_text()
BOUNDARY = json.loads((ROOT / "game/data/zoo_boundary.json").read_text())["ring"]
PATHS = json.loads((ROOT / "game/data/zoo_paths.json").read_text())["paths"]


def inside(x, z):
    hit = False
    previous = BOUNDARY[-1]
    for current in BOUNDARY:
        ax, az = previous
        bx, bz = current
        if (az > z) != (bz > z) and x < (bx - ax) * (z - az) / (bz - az) + ax:
            hit = not hit
        previous = current
    return hit


def segment_inside(a, b):
    length = math.dist(a, b)
    return all(
        inside(a[0] + (b[0] - a[0]) * t / max(1, math.ceil(length)),
               a[1] + (b[1] - a[1]) * t / max(1, math.ceil(length)))
        for t in range(max(1, math.ceil(length)) + 1)
    )


failures = []
for row in PATHS:
    points = row["points"]
    if not all(segment_inside(a, b) for a, b in zip(points, points[1:])):
        failures.append(f"path {row['name']} leaves parcel")

habitats = re.findall(
    r'"([a-z_]+)": \{"name":"[^"]+", "at":Vector2\(([-\d.]+),([-\d.]+)\),'
    r' "size":Vector2\(([-\d.]+),([-\d.]+)\)\}', SOURCE
)
for name, sx, sz, sw, sh in habitats:
    x, z, w, h = map(float, (sx, sz, sw, sh))
    corners = [(x - w / 2, z - h / 2), (x + w / 2, z - h / 2),
               (x + w / 2, z + h / 2), (x - w / 2, z + h / 2)]
    if not all(segment_inside(a, b) for a, b in zip(corners, corners[1:] + corners[:1])):
        failures.append(f"habitat {name} leaves parcel")

animal_block = SOURCE.split("const ANIMAL_PLACES := {", 1)[1].split("}", 1)[0]
animals = re.findall(r'"([a-z_]+)":Vector2\(([-\d.]+),([-\d.]+)\)', animal_block)
for name, sx, sz in animals:
    if not inside(float(sx), float(sz)):
        failures.append(f"animal {name} leaves parcel")

gate_match = re.search(r'const GATE := Vector2\(([-\d.]+), ([-\d.]+)\)', SOURCE)
gate = tuple(map(float, gate_match.groups())) if gate_match else None
landmarks = json.loads((ROOT / "game/data/landmarks.json").read_text())
landmark = next(row for row in landmarks if row["id"] == "greenville_zoo_gate")
if gate != (landmark["x"], landmark["z"]) or not inside(*gate):
    failures.append("zoo gate disagrees with landmark or parcel")

print(f"ZOO_FOOTPRINT paths={len(PATHS)} habitats={len(habitats)} animals={len(animals)} gate={gate}")
for failure in failures:
    print("FAIL", failure)
print("ZOO_FOOTPRINT", "PASS" if not failures and len(habitats) == 6 and len(animals) == 10 else "FAIL")
raise SystemExit(int(bool(failures) or len(habitats) != 6 or len(animals) != 10))
