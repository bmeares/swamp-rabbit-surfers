#!/usr/bin/env python3
"""Guard shipped business lettering against its real-world source records."""

import argparse
import hashlib
import json
import math
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
V2 = ROOT / "game/assets/v2"
V3 = ROOT / "game/assets/v3/business_signs/business_signs.json"
SEARCH = ROOT / "game/data/search_index.json"
RESTAURANTS = ROOT / "game/data/content/restaurants.json"
OSM = re.compile(r"(?:OSM\s+)?(way|node|relation)/(\d+)", re.I)
NUMERIC = re.compile(r"[\d\s#.,/-]+")
FORBIDDEN = (
    "REEDY YOGA", "RIVER BITES", "REEDY GROWERS", "TRAIL SUPPLY",
    "THE BOOKSHOP", "RIVER MARKET", "VILLAGE GALLERY",
)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def canonical(value):
    match = OSM.search(str(value))
    return f"OSM {match[1].lower()}/{match[2]}" if match else None


def load(path):
    return json.loads(path.read_text())


def source_records():
    restaurants = {}
    for row in load(RESTAURANTS)["restaurants"]:
        sid = canonical(row.get("osm", ""))
        if sid:
            restaurants.setdefault(row["name"].casefold(), set()).add(sid)
    labels = {}
    for row in load(SEARCH)["entries"]:
        if row.get("kind") != "business":
            continue
        label = str(row.get("name", "")).strip()
        if not label or NUMERIC.fullmatch(label):
            continue
        sid = canonical(row.get("source", ""))
        if sid:
            labels.setdefault(sid, set()).add(label.casefold())
        else:
            for sid in restaurants.get(label.casefold(), ()):
                labels.setdefault(sid, set()).add(label.casefold())
    return labels


def check_v2():
    signs = load(V2 / "buildings/storefront_signs_atlas.json")
    assert len(signs["cells"]) == 30
    assert signs["fictional"] is False
    assert all(c["kind"] == "sign" and not c["label"] and c["source_id"] is None
               for c in signs["cells"][:24])
    assert all(c["kind"] == "awning" and not c.get("label")
               for c in signs["cells"][24:])
    ghosts = load(V2 / "buildings/warehouse_ghost_signs_atlas.json")
    assert len(ghosts["cells"]) == 8
    assert all(not c["label"] and c["verified_historic"] is False
               for c in ghosts["cells"])
    props = {m["name"]: m for m in load(V2 / "props/street_prop_catalog.json")["modules"]}
    assert props["food_truck"]["metadata"]["sign"] == "Generic TACOS food descriptor."
    assert props["market_tent"]["metadata"]["sign"] == "Generic PRODUCE market descriptor."
    for name in ("food_truck", "market_tent", "gallery_sign"):
        row = props[name]
        assert sha(ROOT / row["path"]) == row["sha256"], name
    for path in (V2 / "buildings/storefront_signs_atlas.json",
                 V2 / "buildings/warehouse_ghost_signs_atlas.json",
                 V2 / "props/street_prop_catalog.json"):
        upper = path.read_text().upper()
        assert not any(name in upper for name in FORBIDDEN), path
    return {"blank_storefront_cells": 24, "blank_ghost_cells": 8,
            "generic_vendor_props": 2}


def check_v3(path):
    cat = load(path)
    assert not (path.parent / "business_signs.png").exists()
    assert not (path.parent / "business_signs_emissive.png").exists()
    assert cat["schema_version"] == 2
    assert cat["max_distance_m"] <= 25
    for key, source in (("search_index", SEARCH), ("restaurants", RESTAURANTS),
                        ("generator", ROOT / "assets-src/build_v3_business_signs.py")):
        assert cat["source_sha256"][key] == sha(source), key
    assert cat["source_storefront_catalog_sha256"] == sha(V2 / "buildings/storefront_catalog.json")
    assert cat["source_frontage_count"] == len(cat["assignments"]) + len(cat["unmatched_frontage_keys"])
    real = source_records()
    # Restaurant names can recur at several OSM nodes. The generator chooses
    # the closest one; this guard admits every source-backed name/ID pair.
    assert cat["candidate_business_count"] == 1100  # b40: 1101 -> 1100 with the regenerated search index
    by_slot = {}
    by_id = {}
    for cell in cat["cells"]:
        sid, label = cell["source_id"], cell["label"]
        assert sid in real and label.casefold() in real[sid], (sid, label)
        assert not NUMERIC.fullmatch(label) and not any(bad in label.upper() for bad in FORBIDDEN)
        slot = (cell["page"], cell["cell"])
        assert slot not in by_slot and sid not in by_id
        assert 0 <= cell["cell"] < 32
        by_slot[slot], by_id[sid] = cell, cell
    used_frontages, used_ids = set(), set()
    for row in cat["assignments"]:
        key, sid = row["frontage_key"], row["source_id"]
        assert key not in used_frontages and sid not in used_ids
        used_frontages.add(key)
        used_ids.add(sid)
        cell = by_id[sid]
        assert (row["page"], row["cell"]) == (cell["page"], cell["cell"])
        assert row["label"].casefold() == cell["label"].casefold()
        distance = math.dist(row["frontage_xz"], row["xz"])
        assert abs(distance - row["distance_m"]) < 1e-4
        assert distance <= cat["max_distance_m"] + 1e-6
    assert not used_frontages.intersection(cat["unmatched_frontage_keys"])
    assert len(set(cat["unmatched_frontage_keys"])) == len(cat["unmatched_frontage_keys"])
    assert "OSM way/45091932" in by_id  # Reedy Rides is reserved in the atlas.
    for page in cat["pages"]:
        for kind in ("atlas", "emissive"):
            asset = path.parent / page[kind]
            assert asset.exists() and sha(asset) == page[f"{kind}_sha256"], asset
    return {"real_source_id_name_pairs": sum(map(len, real.values())),
            "candidate_businesses": cat["candidate_business_count"],
            "sign_cells": len(cat["cells"]),
            "matched_frontages": len(cat["assignments"]),
            "unmatched_frontages": len(cat["unmatched_frontage_keys"])}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--v3", type=Path, default=V3)
    parser.add_argument("--allow-v3-pending", action="store_true")
    args = parser.parse_args()
    report = {"v2": check_v2()}
    if args.v3.exists():
        report["v3"] = check_v3(args.v3)
    elif not args.allow_v3_pending:
        raise FileNotFoundError(args.v3)
    print("BUSINESS_NAMES_PASS", json.dumps(report, sort_keys=True))


if __name__ == "__main__":
    main()
