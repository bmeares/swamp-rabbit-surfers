#!/usr/bin/env python3
"""Protected-buffer audit of selected actual GLB collision-base contours."""
import argparse
import hashlib
import json
import math
from pathlib import Path

from shapely.geometry import LineString, Polygon
from shapely.ops import unary_union
from shapely.strtree import STRtree


BASES = {
    "landmark_rect_4": ("hyatt_regency", "hyatt-glb-base.json"),
    "landmark_rect_8": ("childrens_museum_upstate", "childrens-glb-base.json"),
    "landmark_rect_13": ("hampton_station", "hampton-glb-base.json"),
}
NO_FLAT_PAD = {
    "landmark_rect_1": "Falls Park terrain and Liberty Bridge: WP5 terrain/bridge contact",
    "landmark_rect_5": "Fluor Field playing surface and stands: separate graded contacts",
    "landmark_rect_6": "Sirrine Stadium bowl: hero base follows carved terrain",
    "landmark_rect_12": "Springer Street trail underpass: portal/grade placement",
    "landmark_rect_20": "Unity Park splash pad: authored ground surface, not building foundation",
}


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("anchors", type=Path)
    ap.add_argument("--bases-dir", type=Path, required=True)
    ap.add_argument("--world", type=Path, default=Path("game/data/world.json"))
    ap.add_argument("--landmarks", type=Path, default=Path("game/data/landmarks.json"))
    ap.add_argument("--out", type=Path, required=True)
    args = ap.parse_args()
    source_files = [args.anchors, args.world, args.landmarks]
    source_files += [args.bases_dir / filename for _, filename in BASES.values()]
    start = {str(p): sha(p) for p in source_files}
    source = json.loads(args.anchors.read_text())
    assert source["complete"] and source["fingerprint_start"] == source["fingerprint_end"]
    sites = {s["id"]: s for s in source["sites"]}
    landmarks = {x["id"]: x for x in json.loads(args.landmarks.read_text())}
    roads = [LineString([e["a"], e["b"]]).buffer(e["half_width_m"])
             for e in source["carriageways"]]
    road_tree = STRtree(roads)
    world = json.loads(args.world.read_text())
    trails = [LineString(line).buffer(2.6) for line in world["trail"] if len(line) >= 2]
    trail_tree = STRtree(trails)
    neighbors = [(s["id"], Polygon(s["polygon_xz"])) for s in source["sites"] if s["kind"] == "house"]
    neighbors += [(s["id"], Polygon(s["polygon_xz"])) for s in source["box_footprints"]]
    neighbor_geoms = [g for _, g in neighbors]
    neighbor_tree = STRtree(neighbor_geoms)

    def contacts(poly, tree, geoms, names=None):
        hits = []
        for index in tree.query(poly):
            index = int(index)
            overlap = poly.intersection(geoms[index]).area
            if overlap > 1e-8:
                hits.append({"id": names[index] if names else index, "overlap_m2": round(overlap, 5)})
        return sorted(hits, key=lambda h: str(h["id"]))

    results = []
    for site_id, (landmark_id, filename) in BASES.items():
        lm = landmarks[landmark_id]
        base = json.loads((args.bases_dir / filename).read_text())
        h = math.radians(lm["heading_deg"])
        shapes = []
        for contour in base["contours"]:
            world_pts = [(lm["x"] + math.cos(h) * x - math.sin(h) * z,
                          lm["z"] + math.sin(h) * x + math.cos(h) * z)
                         for x, z in contour["polygon_local_xz"]]
            shapes.append(Polygon(world_pts))
        actual = unary_union(shapes)
        bbox = Polygon(sites[site_id]["polygon_xz"])
        road = contacts(actual, road_tree, roads)
        trail = contacts(actual, trail_tree, trails)
        neighbor = contacts(actual, neighbor_tree, neighbor_geoms, [x[0] for x in neighbors])
        apron = actual.buffer(1.5, join_style="mitre")
        results.append({"id": site_id, "landmark": landmark_id,
                        "decision": "actual_glb_collision_base",
                        "base_meshes": [c["mesh"] for c in base["contours"]],
                        "base_area_m2": actual.area, "bbox_area_m2": bbox.area,
                        "base_polygons_world_xz": [list(g.exterior.coords) for g in getattr(actual, "geoms", [actual])],
                        "footprint": {"carriageways": road, "trail": trail, "neighbors": neighbor},
                        "apron_1p5m": {"carriageways": contacts(apron, road_tree, roads),
                                       "trail": contacts(apron, trail_tree, trails),
                                       "neighbors": contacts(apron, neighbor_tree, neighbor_geoms,
                                                             [x[0] for x in neighbors])}})
    for site_id, reason in NO_FLAT_PAD.items():
        results.append({"id": site_id, "decision": "no_flat_building_pad", "reason": reason})
    end = {str(p): sha(p) for p in source_files}
    assert start == end
    out = {"schema": 1, "complete": False,
           "meaning_of_complete": "eight returned landmark sites only; no pad installed or placement changed",
           "source_sha256": start, "source_fingerprints": source["fingerprint_start"],
           "sites": sorted(results, key=lambda r: int(r["id"].rsplit("_", 1)[-1]))}
    args.out.write_text(json.dumps(out, indent=2) + "\n")
    print("GLB_BASE_AUDIT", [(r["id"], r["decision"],
                             len(r.get("footprint", {}).get("carriageways", []))) for r in out["sites"]])


if __name__ == "__main__":
    main()
