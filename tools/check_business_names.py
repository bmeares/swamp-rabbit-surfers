#!/usr/bin/env python3
"""Guard shipped business lettering against its real-world source records."""

import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "assets-src"))
from build_v3_business_signs import assign, board_digest, real_businesses, sign_boards
from validate_assets import accessor, read_glb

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


def check_market_props(props):
    # Market Days uses modeled badges. Customer-facing vendor names belong
    # to seasonal menus and chalkboards, never the static storefront atlas.
    motifs = {"food_truck": ("dog", "scoops", "crepe"),
              "market_tent": ("bee", "carrot", "loaf", "pickle", "daisy", "wedge", "berry")}
    count = 0
    for base, badges in motifs.items():
        row = props[base]
        assert row["metadata"]["sign"] == "Generic peach badge in relief, no lettering."
        variants = row["variants"]
        assert {name: v["motif"] for name, v in variants.items()} == {
            f"{base}_{i}": badge for i, badge in enumerate(badges, 1)}
        assert ROOT / row["path"] == V2 / "props" / f"{base}.glb"
        for name, model in {base: row, **variants}.items():
            path = V2 / "props" / f"{name}.glb"
            assert sha(path) == model["sha256"], name
            doc, buf = read_glb(path)
            assert doc["asset"]["generator"] == "Sunday Rides / Market Days", name
            assert [m["name"] for m in doc["meshes"]] == [base, "structure-colonly"], name
            (primitive,) = doc["meshes"][0]["primitives"]
            uv = accessor(doc, buf, primitive["attributes"]["TEXCOORD_0"])
            indices = [i for i, in accessor(doc, buf, primitive["indices"])]
            assert len(indices) == 3 * model["triangles"], name
            # Only solid paint swatches. No face may span a texture label.
            assert set(uv) == {(0.625, 0.625), (0.875, 0.375)}, name
            assert all(uv[a] == uv[b] == uv[c] for a, b, c in zip(indices[::3], indices[1::3], indices[2::3])), name
            count += 1
    return count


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
    generic_props = check_market_props(props)
    gallery = props["gallery_sign"]
    assert sha(ROOT / gallery["path"]) == gallery["sha256"], "gallery_sign"
    for path in (V2 / "buildings/storefront_signs_atlas.json",
                 V2 / "buildings/warehouse_ghost_signs_atlas.json",
                 V2 / "props/street_prop_catalog.json"):
        upper = path.read_text().upper()
        assert not any(name in upper for name in FORBIDDEN), path
    return {"blank_storefront_cells": 24, "blank_ghost_cells": 8,
            "generic_vendor_props": generic_props}


def check_v3(path, frontages=None):
    cat = load(path)
    assert not (path.parent / "business_signs.png").exists()
    assert not (path.parent / "business_signs_emissive.png").exists()
    assert cat["schema_version"] == 2
    assert 0 < cat["max_distance_m"] <= 25
    for key, source in (("search_index", SEARCH), ("restaurants", RESTAURANTS),
                        ("generator", ROOT / "assets-src/build_v3_business_signs.py")):
        assert cat["source_sha256"][key] == sha(source), key
    assert cat["source_storefront_catalog_sha256"] == sha(V2 / "buildings/storefront_catalog.json")
    assert cat["source_frontage_count"] == len(cat["assignments"]) + len(cat["unmatched_frontage_keys"])
    real = source_records()
    # Also require the exact nearest OSM record chosen for repeated names.
    # The short Belladina's search entry no longer joins Belladina's Pizzeria.
    # Its authored Washington Street letters are independent of this atlas.
    candidates = {b["source_id"]: b for b in real_businesses()}
    assert cat["candidate_business_count"] == len(candidates) == 1099
    assert [p["index"] for p in cat["pages"]] == list(range(math.ceil(len(cat["cells"]) / 32)))
    assert [c["source_id"] for c in cat["cells"]] == sorted(c["source_id"] for c in cat["cells"])
    by_slot = {}
    by_id = {}
    for i, cell in enumerate(cat["cells"]):
        sid, label = cell["source_id"], cell["label"]
        assert sid in real and label.casefold() in real[sid], (sid, label)
        assert not NUMERIC.fullmatch(label) and not any(bad in label.upper() for bad in FORBIDDEN)
        slot = (cell["page"], cell["cell"])
        assert slot not in by_slot and sid not in by_id
        assert slot == divmod(i, 32)
        assert cell["uv_offset"] == [i % 4 / 4, i % 32 // 4 / 8]
        assert cell["uv_scale"] == [1 / 4, 1 / 8]
        assert (label, cell["xz"]) == (candidates[sid]["label"], candidates[sid]["xz"])
        by_slot[slot], by_id[sid] = cell, cell
    used_frontages, used_ids, origins = set(), set(), set()
    for row in cat["assignments"]:
        key, sid = row["frontage_key"], row["source_id"]
        assert key not in used_frontages and sid not in used_ids
        used_frontages.add(key)
        used_ids.add(sid)
        cell = by_id[sid]
        assert (row["page"], row["cell"]) == (cell["page"], cell["cell"])
        assert (row["label"], row["xz"]) == (cell["label"], cell["xz"])
        kind, x, z = key.split("|")
        origin = (int(x), int(z))
        assert kind == "storefront" and origin not in origins
        origins.add(origin)
        distance = math.dist(row["frontage_xz"], row["xz"])
        assert abs(distance - row["distance_m"]) < 1e-4
        assert distance <= cat["max_distance_m"] + 1e-6
    assert not used_frontages.intersection(cat["unmatched_frontage_keys"])
    assert len(set(cat["unmatched_frontage_keys"])) == len(cat["unmatched_frontage_keys"])
    assert "OSM way/45091932" in by_id  # Reedy Rides is reserved in the atlas.
    if frontages:
        inventory = load(frontages)
        boards = sign_boards(inventory)
        assert board_digest(boards) == cat["source_sha256"]["frontages"]
        assert inventory["builder_sha256"] == cat["source_builder_sha256"] == sha(ROOT / "game/world/world_builder.gd")
        assert inventory["catalog_sha256"] == cat["source_storefront_catalog_sha256"]
        assert inventory["search_sha256"] == cat["source_sha256"]["search_index"]
        matches, _ = assign(boards, candidates.values(), cat["max_distance_m"])
        expected = [m for m in matches if m["source_id"] in by_id]
        for m in expected:
            cell = by_id[m["source_id"]]
            m.update(page=cell["page"], cell=cell["cell"])
        assert cat["assignments"] == expected
        assert set(cat["unmatched_frontage_keys"]) == {r["key"] for r in boards} - used_frontages
    for page in cat["pages"]:
        stem = f"business_signs_{page['index']:03d}"
        assert (page["atlas"], page["emissive"]) == (stem + ".png", stem + "_emissive.png")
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
    parser.add_argument("--frontages", type=Path, help="Replay matches from probe_business_frontages.gd")
    parser.add_argument("--allow-v3-pending", action="store_true")
    args = parser.parse_args()
    report = {"v2": check_v2()}
    if args.v3.exists():
        report["v3"] = check_v3(args.v3, args.frontages)
    elif not args.allow_v3_pending:
        raise FileNotFoundError(args.v3)
    print("BUSINESS_NAMES_PASS", json.dumps(report, sort_keys=True))


if __name__ == "__main__":
    main()
