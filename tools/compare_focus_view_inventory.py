#!/usr/bin/env python3
"""Compare exact placed-instance inventories around accepted boundary views."""
import argparse
from collections import Counter
import json
from pathlib import Path


def key(row):
    # Both launches use the same authored data and seeded placement. A centimetre
    # bin absorbs only float serialization noise, while retaining real moves.
    return (row["category"], row["id"], round(row["x"], 2), round(row["z"], 2))


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("old", type=Path)
    parser.add_argument("new", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    old = json.loads(args.old.read_text())
    new = json.loads(args.new.read_text())
    assert old["schema"] == new["schema"] == 1
    assert old["far_m"] == new["far_m"] == 300
    assert old["near_m"] == new["near_m"] == 60
    assert old["views"].keys() == new["views"].keys()
    report = {"schema": 1, "old": str(args.old), "new": str(args.new), "views": {}}
    for view in old["views"]:
        a = old["views"][view]
        b = new["views"][view]
        assert a["camera_xz"] == b["camera_xz"]
        old_rows = {key(r): r for r in a["instances"]}
        new_rows = {key(r): r for r in b["instances"]}
        old_count = Counter(map(key, a["instances"]))
        new_count = Counter(map(key, b["instances"]))
        removed = old_count - new_count
        added = new_count - old_count
        per_category = {}
        for category in ("scatter", "forest", "npc", "vista"):
            rem = sum(n for k, n in removed.items() if k[0] == category)
            add = sum(n for k, n in added.items() if k[0] == category)
            near_rem = sum(n for k, n in removed.items() if k[0] == category and old_rows[k]["near_field"])
            near_add = sum(n for k, n in added.items() if k[0] == category and new_rows[k]["near_field"])
            per_category[category] = {"old": sum(n for k, n in old_count.items() if k[0] == category),
                                      "new": sum(n for k, n in new_count.items() if k[0] == category),
                                      "removed": rem, "added": add,
                                      "near_removed": near_rem, "near_added": near_add}
        changed = sum(removed.values()) + sum(added.values())
        near_changed = sum(v["near_removed"] + v["near_added"] for v in per_category.values())
        report["views"][view] = {"camera_xz": a["camera_xz"], "categories": per_category,
                                 "changed_within_300m": changed, "changed_within_60m": near_changed,
                                 "rerender_by_fable_100": changed > 5 or near_changed > 0,
                                 "removed": [[*k, n] for k, n in sorted(removed.items())],
                                 "added": [[*k, n] for k, n in sorted(added.items())]}
    args.out.write_text(json.dumps(report, indent=2) + "\n")
    for view, row in report["views"].items():
        print(f"{view}: changed300={row['changed_within_300m']} "
              f"changed60={row['changed_within_60m']} rerender={row['rerender_by_fable_100']}")


if __name__ == "__main__":
    main()
