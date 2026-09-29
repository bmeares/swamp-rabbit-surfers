#!/usr/bin/env python3
"""Whole placed-anchor WP4 before table from a source-matched inventory."""
import argparse
import hashlib
import json
import math
from collections import defaultdict
from pathlib import Path


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def p99(values):
    values = sorted(values)
    return values[max(0, math.ceil(0.99 * len(values)) - 1)] if values else None


def summarize(sites, house_modules):
    gaps = [float(s["current_perimeter_gap_m"]) for s in sites]
    burials = [float(s["current_perimeter_burial_m"]) for s in sites]
    house_entrances = []
    for s in sites:
        if s["kind"] != "house":
            continue
        module = s["id"].rsplit("_", 1)[0]
        marker = house_modules[module]["markers_godot_m"]["entrance"] if module in house_modules else [0, 0, 0]
        house_entrances.append(float(s["entry_terrain_y"]) -
                               (float(s["current_anchor_y"]) + float(marker[1])))
    return {
        "sites": len(sites),
        "gap_max_m": max(gaps) if gaps else None, "gap_p99_m": p99(gaps),
        "burial_max_m": max(burials) if burials else None, "burial_p99_m": p99(burials),
        "current_exposed_gap_over_3m": sum(g > 3 for g in gaps),
        "house_entrances_evaluated": len(house_entrances),
        "house_entrances_buried_over_5cm": sum(d > 0.05 for d in house_entrances),
        "house_entrances_buried_over_50cm": sum(d > 0.5 for d in house_entrances),
        "house_entrance_max_burial_m": max(house_entrances) if house_entrances else None,
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("anchors", type=Path)
    ap.add_argument("--catalog", type=Path,
                    default=Path("game/assets/v2/buildings/house_catalog.json"))
    ap.add_argument("--out", type=Path, required=True)
    args = ap.parse_args()
    report = json.loads(args.anchors.read_text())
    assert report["complete"] and report["fingerprint_start"] == report["fingerprint_end"]
    modules = {m["name"]: m for m in json.loads(args.catalog.read_text())["modules"]}
    sites = report["sites"]
    groups = defaultdict(list)
    for site in sites:
        groups[f'{site["kind"]}:{site["plan_rule"]}'].append(site)
        groups[site["kind"]].append(site)
        groups[f'rule:{site["plan_rule"]}'].append(site)
    groups["all"] = sites
    table = {name: summarize(rows, modules) for name, rows in sorted(groups.items())}
    assert table["all"]["sites"] == 14732
    assert table["house"]["sites"] == 14684 and table["landmark"]["sites"] == 48
    out = {
        "schema": 1, "complete": True,
        "meaning_of_complete": "current-state perimeter metrics for every placed house-kit and landmark rectangle; landmark rectangles are not real bases",
        "source_anchor_sha256": sha(args.anchors), "source_catalog_sha256": sha(args.catalog),
        "source_fingerprints": report["fingerprint_start"],
        "metric": "perimeter terrain vs current anchor, sampled at <=1 m; p99 nearest rank; house entrance is catalog marker at anchor+0.45 m (two legacy house_small sites use anchor height); 0.05 m burial tolerance",
        "limitations": ["landmark rectangles are bounding boxes, not actual ground contours",
                        "landmark entry_xz is rectangle centre and is not an entrance",
                        "house perimeter is catalog body footprint, not porch/stairs"],
        "table": table,
    }
    args.out.write_text(json.dumps(out, indent=2) + "\n")
    print("FOUNDATION_POPULATION", {k: v for k, v in table.items() if k in ("all", "house", "landmark")})


if __name__ == "__main__":
    main()
