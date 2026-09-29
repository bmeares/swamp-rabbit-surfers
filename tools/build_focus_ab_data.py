#!/usr/bin/env python3
"""Rebuild matched cropped/uncropped world inputs from one local source snapshot.

Writes only to the given evidence directory. Use the two outputs in separate
copies of the same current game tree for the WP1 load attribution experiment.
"""

import copy
import hashlib
import json
import sys
from pathlib import Path

from shapely.geometry import MultiPolygon, Polygon

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools/osm"))
import focus  # noqa: E402
import osm_to_world as osm  # noqa: E402


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main(destination):
    dest = Path(destination).resolve()
    dest.mkdir(parents=True, exist_ok=True)
    current_focus = ROOT / "game/data/focus.json"
    cached_osm = Path(osm.CACHE_V2)
    cached_mills = Path(osm.MILL_CACHE)
    landmarks = ROOT / "game/data/landmarks.json"
    source = json.loads(cached_osm.read_text())
    source["elements"].extend(json.loads(cached_mills.read_text())["elements"])
    world = osm.geo_layers(osm.convert(source))
    lms = json.loads(landmarks.read_text())
    osm.springer(world, lms)
    osm.clip_parks(world, lms)
    focus_data = json.loads(current_focus.read_text())
    mask = MultiPolygon([Polygon(p["outer"], p.get("holes", [])) for p in focus_data["polygons"]])
    outputs = {}
    for variant in ("uncropped", "cropped"):
        item = copy.deepcopy(world)
        if variant == "cropped":
            focus.apply(item, mask, focus_data)
            focus_payload = focus_data
        else:
            # This polygon covers the complete 1:1 source frame while leaving
            # all runtime FOCUS.contains code paths active for the same-tree A/B.
            focus_payload = {"version": 1, "coordinate_system": "world_xz_m",
                             "source": "WP1 diagnostic uncropped control",
                             "polygons": [{"outer": [[-20000, -20000], [20000, -20000],
                                                     [20000, 20000], [-20000, 20000]]}]}
            item["focus"] = focus_payload
        target = dest / variant
        target.mkdir(exist_ok=True)
        (target / "landmarks.json").write_bytes(landmarks.read_bytes())
        (target / "focus.json").write_text(json.dumps(focus_payload, separators=(",", ":")))
        osm.OUT = str(target / "world.json")
        osm.BLD_OUT = str(target / "buildings.json")
        osm.places(item, mask if variant == "cropped" else None)
        outputs[variant] = {"counts": {k: len(v) for k, v in item.items() if isinstance(v, list)},
                            "files": {p.name: {"bytes": p.stat().st_size, "sha256": sha(p)}
                                      for p in target.iterdir() if p.is_file()}}
    manifest = {"source_sha256": {"overpass_v2.json": sha(cached_osm), "mills.json": sha(cached_mills),
                                   "landmarks.json": sha(landmarks), "focus.json": sha(current_focus)},
                "variants": outputs,
                "scope": "world.json, buildings.bin, places.json and runtime focus.json; other generated data held constant"}
    (dest / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(json.dumps({k: v["counts"] for k, v in outputs.items()}, indent=2))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: build_focus_ab_data.py <evidence-directory>")
    main(sys.argv[1])
