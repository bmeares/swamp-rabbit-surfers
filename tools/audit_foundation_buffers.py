#!/usr/bin/env python3
"""Classify bounded foundation conflicts from a frozen actual-anchor report."""
import argparse
import hashlib
import json
from collections import Counter
from pathlib import Path

from shapely.geometry import LineString, Polygon
from shapely.strtree import STRtree


def sha256(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("report", type=Path)
    ap.add_argument("--world", type=Path, default=Path("game/data/world.json"))
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--limit", type=int, default=128)
    args = ap.parse_args()
    source = json.loads(args.report.read_text())
    world_hash_start = sha256(args.world)
    world = json.loads(args.world.read_text())
    assert source["complete"] and source["fingerprint_start"] == source["fingerprint_end"]
    sites = source["sites"]
    roads = [LineString([e["a"], e["b"]]).buffer(e["half_width_m"])
             for e in source["carriageways"]]
    road_tree = STRtree(roads)
    trails = [LineString(points).buffer(2.6) for points in world["trail"] if len(points) >= 2]
    trail_tree = STRtree(trails)
    neighbors = [(e["id"], Polygon(e["polygon_xz"])) for e in sites]
    neighbors += [(e["id"], Polygon(e["polygon_xz"])) for e in source["box_footprints"]]
    neighbor_tree = STRtree([p for _, p in neighbors])

    def collisions(poly, tree, geoms, labels=None, self_id=None):
        found = []
        for index in tree.query(poly):
            index = int(index)
            if self_id is not None and labels[index] == self_id:
                continue
            if poly.intersects(geoms[index]) and poly.intersection(geoms[index]).area > 1e-8:
                found.append(labels[index] if labels else index)
        return sorted(set(found), key=str)

    old = [e for e in sites if e["street_buffer_hits_on_footprint"] or
           e["street_buffer_hits_on_1p5m_apron"]]
    assert len(old) <= args.limit, "bounded guard exceeded"
    out = []
    neighbor_geoms = [p for _, p in neighbors]
    neighbor_ids = [id for id, _ in neighbors]
    for site in old:
        footprint = Polygon(site["polygon_xz"])
        apron = footprint.buffer(1.5, join_style="mitre")
        roads_foot = collisions(footprint, road_tree, roads)
        roads_apron = collisions(apron, road_tree, roads)
        trails_foot = collisions(footprint, trail_tree, trails)
        trails_apron = collisions(apron, trail_tree, trails)
        neighbors_foot = collisions(footprint, neighbor_tree, neighbor_geoms, neighbor_ids, site["id"])
        neighbors_apron = collisions(apron, neighbor_tree, neighbor_geoms, neighbor_ids, site["id"])
        zero_safe = not (roads_foot or trails_foot or neighbors_foot)
        out.append({"id": site["id"], "kind": site["kind"],
                    "classification": "zero_apron_candidate" if zero_safe else "excluded_bespoke",
                    "footprint": {"carriageways": roads_foot, "trail": trails_foot,
                                  "neighbors": neighbors_foot},
                    "apron_1p5m": {"carriageways": roads_apron, "trail": trails_apron,
                                   "neighbors": neighbors_apron},
                    "geometry_issue": site["apron_geometry_issue"]})
    counts = Counter(e["classification"] for e in out)
    result = {"schema": 1, "complete": False,
              "meaning_of_complete": "16-site bounded classification only; no citywide placement or patch installation",
              "source_report_sha256": sha256(args.report),
              "world_json_sha256_start": world_hash_start,
              "world_json_sha256_end": sha256(args.world),
              "diagnostic_sha256": sha256(__file__),
              "source_fingerprints": source["fingerprint_start"],
              "source_counts": source["counts"], "limit": args.limit,
              "evaluated": len(out), "counts": dict(counts), "sites": out}
    assert result["world_json_sha256_start"] == result["world_json_sha256_end"]
    args.out.write_text(json.dumps(result, indent=2) + "\n")
    print(f"WP4_BUFFER_GUARD evaluated={len(out)} counts={dict(counts)} report={args.out}")


if __name__ == "__main__":
    main()
