#!/usr/bin/env python3
"""Combine disjoint, source-matched audit_city_face_winding.gd batches."""
import argparse
import json
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("reports", nargs="+", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    reports = [json.loads(path.read_text()) for path in args.reports]
    reports.sort(key=lambda row: row["tile_offset"])
    source_fields = ("builder_sha256", "falls_sha256", "terrain_sha256", "plan_sha256")
    planned = reports[0]["tiles_planned"]
    source = {name: reports[0][name] for name in source_fields}
    next_offset = 0
    totals = {name: 0 for name in (
        "tiles_attempted", "tiles_empty", "tiles_visited", "triangles",
        "positive_cross_y", "negative_cross_y", "vertical_or_near_vertical", "degenerate"
    )}
    kinds = {}
    examples = []
    for report in reports:
        if report["tiles_planned"] != planned or any(report[name] != source[name] for name in source_fields):
            raise SystemExit("batch source/planned count mismatch")
        if report["tile_offset"] != next_offset:
            raise SystemExit(f"batch gap/overlap at {next_offset}: got {report['tile_offset']}")
        attempted = report["tiles_attempted"]
        if attempted != min(report["tile_count_requested"], planned - next_offset):
            raise SystemExit(f"incomplete batch at {next_offset}: attempted {attempted}")
        next_offset += attempted
        for name in totals:
            totals[name] += report[name]
        for kind, counts in report["by_kind"].items():
            dst = kinds.setdefault(kind, {name: 0 for name in counts})
            for name, value in counts.items():
                dst[name] += value
        examples.extend(report["examples_positive"])
    if next_offset != planned or totals["tiles_attempted"] != planned:
        raise SystemExit(f"citywide coverage incomplete: {next_offset}/{planned}")
    if totals["tiles_visited"] + totals["tiles_empty"] != planned:
        raise SystemExit("visited+empty does not equal planned")
    if sum(k["triangles"] for k in kinds.values()) != totals["triangles"]:
        raise SystemExit("kind triangle total mismatch")
    output = {
        "complete": True, "tiles_planned": planned, "batches": len(reports),
        "source": source, "totals": totals, "by_kind": kinds,
        "positive_examples": examples[:64],
        "godot_clockwise_front_face_gate_pass": totals["positive_cross_y"] == 0,
        "reports": [str(path) for path in args.reports],
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(output, indent=2) + "\n")
    print(f"CITY_WINDING_SUMMARY tiles={planned} triangles={totals['triangles']} "
          f"positive={totals['positive_cross_y']} batches={len(reports)}")
    return 0 if output["godot_clockwise_front_face_gate_pass"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
