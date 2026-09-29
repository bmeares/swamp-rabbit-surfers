"""Conservative offline 4 m-grid feasibility screen for v3 foundations.

Requires Shapely; this is evidence tooling, not a runtime dependency.
"""

import json
from collections import Counter
from pathlib import Path

from shapely.geometry import LineString, Polygon
from shapely.strtree import STRtree


ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / ".claude/mailbox/game-v3-build/evidence"
BOXES = EVIDENCE / "codex-wp4-perimeter-before.json"
HOUSES = EVIDENCE / "codex-wp4-all-house-lots.json"
WORLD = ROOT / "game/data/world.json"
OUT = EVIDENCE / "codex-wp4-grid-feasibility.json"

# A changed 4 m grid vertex influences a square 4 m in each direction through
# bilinear interpolation. Reserve another 4 m for a controllable blend.
GRID_CLEARANCE_M = 8.0
NEIGHBOUR_BUFFER_M = 1.5
ROAD_BUFFER_M = 2.0
TRAIL_HALF_WIDTH_PLUS_BUFFER_M = 4.5
ROAD_W = {
    "motorway": 14.0, "trunk": 12.0, "primary": 10.0,
    "secondary": 9.0, "tertiary": 8.0, "residential": 6.0,
    "unclassified": 6.0, "living_street": 5.0,
    "pedestrian": 4.0, "cycleway": 3.0,
}


def main():
    boxes = json.loads(BOXES.read_text())["lots"]
    houses = json.loads(HOUSES.read_text())["candidates_span_ge_4m"]
    world = json.loads(WORLD.read_text())
    lots = [("box", lot) for lot in boxes] + [("house", lot) for lot in houses]
    polygons = [Polygon(lot["polygon_xz"]) for _, lot in lots]
    lot_tree = STRtree(polygons)
    roads = [r for r in world["roads"] if len(r["pts"]) >= 2 and r["class"] in ROAD_W]
    road_lines = [LineString(r["pts"]) for r in roads]
    road_tree = STRtree(road_lines)
    trail_lines = [LineString(points) for points in world["trail"] if len(points) >= 2]
    trail_tree = STRtree(trail_lines)

    counts = Counter()
    examples = []
    invalid = []
    dense_tiles = Counter()
    for idx, (kind, lot) in enumerate(lots):
        poly = polygons[idx]
        if poly.is_empty or not poly.is_valid:
            counts["invalid_polygon"] += 1
            invalid.append(lot["id"])
            continue
        current = lot["perimeter_current_floor_1m"]
        needs_work = max(current["max_buried_depth_m"], current["max_exposed_gap_m"]) > 0.5
        span = lot["span_m"]
        bucket = "flat" if span <= 1.5 else "moderate" if span <= 6.0 else "steep"
        counts[f"{kind}_total"] += 1
        counts[f"{kind}_{bucket}_total"] += 1
        if not needs_work:
            counts[f"{kind}_no_work"] += 1
            continue
        counts[f"{kind}_needs_work"] += 1
        dense_tiles[(int(lot["centre"][0] // 256), int(lot["centre"][1] // 256))] += 1
        influence = poly.buffer(GRID_CLEARANCE_M)
        neighbour_block = any(
            int(j) != idx and polygons[int(j)].distance(poly) < GRID_CLEARANCE_M + NEIGHBOUR_BUFFER_M
            for j in lot_tree.query(influence.buffer(NEIGHBOUR_BUFFER_M))
        )
        road_block = any(
            road_lines[int(j)].distance(poly)
            < GRID_CLEARANCE_M + ROAD_W[roads[int(j)]["class"]] / 2.0 + ROAD_BUFFER_M
            for j in road_tree.query(poly.buffer(GRID_CLEARANCE_M + 10.0))
        )
        trail_block = any(
            trail_lines[int(j)].distance(poly) < GRID_CLEARANCE_M + TRAIL_HALF_WIDTH_PLUS_BUFFER_M
            for j in trail_tree.query(poly.buffer(GRID_CLEARANCE_M + TRAIL_HALF_WIDTH_PLUS_BUFFER_M))
        )
        blockers = [name for name, yes in (("neighbour", neighbour_block), ("road", road_block), ("trail", trail_block)) if yes]
        path = "grid_candidate" if not blockers else "local_patch_or_raise"
        counts[f"{kind}_{path}"] += 1
        counts[f"{kind}_{bucket}_{path}"] += 1
        if path == "local_patch_or_raise":
            raise_m = max(0.0, lot["hi_y"] - lot["pad_y"])
            if raise_m <= 1.5:
                counts[f"{kind}_blocked_raise_le_1_5m_candidate"] += 1
            elif raise_m <= 3.0:
                counts[f"{kind}_blocked_raise_1_5_to_3m_candidate"] += 1
            else:
                counts[f"{kind}_blocked_raise_gt_3m_needs_terrace_or_cut"] += 1
        for blocker in blockers:
            counts[f"blocked_by_{blocker}"] += 1
        if lot["id"] in {
            "house_source_1942", "box_(-3, 1)_0", "box_(-1, 0)_1",
            "box_(2, 1)_2", "box_(19, -8)_6", "box_(-1, 0)_2",
        }:
            examples.append({"id": lot["id"], "kind": kind, "span_m": span,
                             "path": path, "blockers": blockers})
        if idx % 5000 == 0:
            print(f"screened {idx}/{len(lots)}")

    report = {
        "schema": 1,
        "complete": sum(counts[f"{kind}_total"] for kind in ("box", "house")) + counts["invalid_polygon"] == len(lots),
        "interpretation": "Conservative geometric candidate screen, not a proof that the 4 m grid can satisfy all 1 m perimeter contacts.",
        "grid_clearance_m": GRID_CLEARANCE_M,
        "neighbour_buffer_m": NEIGHBOUR_BUFFER_M,
        "road_buffer_m": ROAD_BUFFER_M,
        "trail_half_width_plus_buffer_m": TRAIL_HALF_WIDTH_PLUS_BUFFER_M,
        "counts": dict(counts),
        "invalid_footprint_ids": invalid,
        "six_examples": examples,
        "densest_256m_tiles": [
            {"tile": list(tile), "lots_needing_work": n}
            for tile, n in dense_tiles.most_common(10)
        ],
        "sources": [str(BOXES.relative_to(ROOT)), str(HOUSES.relative_to(ROOT)), str(WORLD.relative_to(ROOT))],
    }
    OUT.write_text(json.dumps(report, indent=2))
    print(f"FOUNDATION_FEASIBILITY {OUT} {counts}")


if __name__ == "__main__":
    main()
