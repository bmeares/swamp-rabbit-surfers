#!/usr/bin/env python3
"""Read-only, parcel-constrained proposals for the six known house conflicts."""
import argparse
import hashlib
import json
import math
from pathlib import Path

from shapely.affinity import translate
from shapely.geometry import LineString, Polygon, shape
from shapely.ops import transform
from shapely.strtree import STRtree
from pyproj import Transformer


IDS = ["house_craftsman_1515", "house_shotgun_alt_214", "house_colonial_alt_358",
       "house_small_0", "house_ranch_882", "house_cape_cod_36"]


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("anchors", type=Path)
    ap.add_argument("--parcels", type=Path, required=True,
                    help="bounded county.CAD_PARCEL_MP geometry export")
    ap.add_argument("--world", type=Path, default=Path("game/data/world.json"))
    ap.add_argument("--out", type=Path, required=True)
    args = ap.parse_args()
    start = {str(p): sha(p) for p in [args.anchors, args.parcels, args.world]}
    report = json.loads(args.anchors.read_text())
    assert report["complete"] and report["fingerprint_start"] == report["fingerprint_end"]
    sites = report["sites"]
    houses = {s["id"]: s for s in sites if s["kind"] == "house"}
    rects = [(s["id"], Polygon(s["polygon_xz"])) for s in sites]
    rects += [(s["id"], Polygon(s["polygon_xz"])) for s in report["box_footprints"]]
    neighbors = [p for _, p in rects]
    neighbor_tree = STRtree(neighbors)
    roads = [LineString([e["a"], e["b"]]).buffer(float(e["half_width_m"]) + 1.5)
             for e in report["carriageways"]]
    road_tree = STRtree(roads)
    world = json.loads(args.world.read_text())
    trails = [LineString(line).buffer(4.1) for line in world["trail"] if len(line) >= 2]
    trail_tree = STRtree(trails)
    parcel_export = json.loads(args.parcels.read_text())
    projector = Transformer.from_crs("EPSG:4326",
        "+proj=tmerc +lat_0=34.84545 +lon_0=-82.40113 +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m +no_defs",
        always_xy=True)

    def blockers(moved, own_id):
        road = [int(i) for i in road_tree.query(moved) if moved.intersection(roads[int(i)]).area > 1e-8]
        trail = [int(i) for i in trail_tree.query(moved) if moved.intersection(trails[int(i)]).area > 1e-8]
        near = [rects[int(i)][0] for i in neighbor_tree.query(moved.buffer(1.5))
                if rects[int(i)][0] != own_id and moved.buffer(1.5).intersection(neighbors[int(i)]).area > 1e-8]
        return road, trail, sorted(set(near))

    proposals = []
    for own_id in IDS:
        site = houses[own_id]
        house = Polygon(site["polygon_xz"])
        centre = house.centroid
        candidates = []
        for record in parcel_export[own_id]["candidates"]:
            parcel = transform(lambda x, y, z=None: (projector.transform(x, y)[0],
                            -projector.transform(x, y)[1]), shape(record["geometry"]))
            if not parcel.is_valid:
                parcel = parcel.buffer(0)
            for lot in getattr(parcel, "geoms", [parcel]):
                if lot.geom_type != "Polygon":
                    continue
                overlap = lot.intersection(house).area
                distance = centre.distance(lot)
                if overlap > 0 or distance < 5:
                    candidates.append((overlap, -distance, lot, record["pin"]))
        candidates.sort(key=lambda row: (row[0], row[1]), reverse=True)
        candidate_list = []
        solution = None
        for overlap, neg_dist, parcel, pin in candidates[:3]:
            candidate_list.append({"parcel_pin": pin, "area_m2": parcel.area,
                                   "current_house_overlap_m2": overlap,
                                   "centre_distance_m": -neg_dist})
            if solution is not None:
                continue
            # Search from the current anchor outward; exact containment, 1.5 m
            # protected clearance, and all current placed neighbours are required.
            offsets = [(math.hypot(dx, dz), dx, dz)
                       for xi in range(-40, 41) for zi in range(-40, 41)
                       for dx, dz in [(xi * 0.5, zi * 0.5)] if math.hypot(dx, dz) <= 20]
            offsets.sort()
            for distance, dx, dz in offsets:
                moved = translate(house, xoff=dx, yoff=dz)
                if not parcel.covers(moved):
                    continue
                road, trail, near = blockers(moved, own_id)
                if road or trail or near:
                    continue
                solution = {"action": "relocate", "source_parcel_pin": pin,
                            "shift_xz_m": [dx, dz], "distance_m": distance,
                            "new_anchor_xz": [round(float(centre.x + dx), 3),
                                              round(float(centre.y + dz), 3)],
                            "clearance_rule": "full body footprint in source parcel; 1.5 m from carriageway, trail protected width, and other placed footprints"}
                break
        if solution is None:
            solution = {"action": "drop", "reason": "no exact county-parcel-contained clearance within 20 m / 0.5 m search grid"}
        road, trail, near = blockers(house, own_id)
        proposals.append({"id": own_id, "current_polygon_xz": site["polygon_xz"],
                          "source_parcel_candidates": candidate_list,
                          "current_blockers": {"road_segment_count_at_1p5m": len(road),
                                               "trail_segment_count_at_1p5m": len(trail),
                                               "neighbor_ids_at_1p5m": near},
                          "proposal": solution})
    end = {str(p): sha(p) for p in [args.anchors, args.parcels, args.world]}
    assert start == end
    result = {"schema": 1, "complete": False,
              "meaning_of_complete": "six-site bounded proposal only; no source placements changed",
              "source_sha256": start, "source_fingerprints": report["fingerprint_start"],
              "search_radius_m": 20, "search_grid_m": 0.5, "proposals": proposals}
    args.out.write_text(json.dumps(result, indent=2) + "\n")
    print("HOUSE_RELOCATION", [(p["id"], p["proposal"]) for p in proposals])


if __name__ == "__main__":
    main()
