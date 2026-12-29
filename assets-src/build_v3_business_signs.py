#!/usr/bin/env python3
"""Bake source-linked real business signs for measured storefront frontages."""

import argparse
from collections import defaultdict
import hashlib
import json
import math
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
SEARCH = ROOT / "game/data/search_index.json"
RESTAURANTS = ROOT / "game/data/content/restaurants.json"
FONT = ROOT / "game/ui/fonts/sourcesans3/SourceSans3.ttf"
DEFAULT_OUT = ROOT / "game/assets/v3/business_signs"
PAGE_PX, COLS, ROWS = 2048, 4, 8
CELL_W, CELL_H = PAGE_PX // COLS, PAGE_PX // ROWS
SOURCE_ID = re.compile(r"(?:OSM\s+)?(way|node|relation)/(\d+)", re.I)
NUMERIC_NAME = re.compile(r"[\d\s#.,/-]+")
ORIGIN = (34.84545, -82.40113)


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def source_id(value):
    match = SOURCE_ID.search(str(value))
    return f"OSM {match[1].lower()}/{match[2]}" if match else None


def restaurant_xz(row):
    return ((float(row["lon"]) - ORIGIN[1]) * 111320 * math.cos(math.radians(ORIGIN[0])),
            -(float(row["lat"]) - ORIGIN[0]) * 110574)


def real_businesses():
    restaurants = defaultdict(list)
    for row in json.loads(RESTAURANTS.read_text())["restaurants"]:
        sid = source_id(row.get("osm", ""))
        if sid:
            restaurants[row["name"].casefold()].append((restaurant_xz(row), sid))
    entries = [e for e in json.loads(SEARCH.read_text())["entries"] if e.get("kind") == "business"]
    entries.sort(key=lambda e: ("restaurant" in e.get("source", "").lower(), e.get("name", ""), e.get("xz", [])))
    by_id = {}
    for entry in entries:
        label = str(entry.get("name", "")).strip()
        if not label or NUMERIC_NAME.fullmatch(label):
            continue
        xz = [float(v) for v in entry["xz"]]
        sid = source_id(entry.get("source", ""))
        if sid is None:
            options = restaurants.get(label.casefold(), [])
            if not options:
                continue
            _, sid = min(options, key=lambda row: (math.dist(xz, row[0]), row[1]))
        by_id.setdefault(sid, {"label": label, "xz": xz, "source_id": sid})
    return sorted(by_id.values(), key=lambda row: row["source_id"])


def sign_boards(inventory):
    """Identify the physical boards independently of a run's paint kit and draw order."""
    boards = {}
    for row in inventory["frontages"]:
        module, cx, cz = row["key"].split("|")
        x, z = int(cx), int(cz)
        if module != row["module"] or any(
                abs(coord - cm / 100) > .0051
                for coord, cm in zip(row["origin_xz"], (x, z), strict=True)):
            raise ValueError(f"Invalid frontage key {row['key']}")
        key = f"storefront|{x}|{z}"
        if key in boards:
            raise ValueError(f"Duplicate frontage at {key}")
        boards[key] = {"key": key, **{field: row[field] for field in (
            "origin_xz", "front_xz", "sign_xz", "sign_y")}}
    if len(boards) != inventory["frontage_count"]:
        raise ValueError("Incomplete storefront survey")
    return [boards[key] for key in sorted(boards)]


def board_digest(boards):
    data = json.dumps(boards, sort_keys=True, separators=(",", ":"), allow_nan=False)
    return hashlib.sha256(data.encode()).hexdigest()


def assign(frontages, records, radius):
    grid = defaultdict(list)
    for record in records:
        x, z = record["xz"]
        grid[math.floor(x / radius), math.floor(z / radius)].append(record)
    pairs = []
    for frontage in frontages:
        x, z = frontage["sign_xz"]
        cx, cz = math.floor(x / radius), math.floor(z / radius)
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for record in grid[cx + dx, cz + dz]:
                    distance = math.dist((x, z), record["xz"])
                    if distance <= radius:
                        pairs.append((distance, frontage["key"], record["source_id"], frontage, record))
    pairs.sort(key=lambda row: (row[0], row[1], row[2]))
    used_frontages, used_businesses, matches = set(), set(), []
    for distance, key, sid, frontage, record in pairs:
        if key in used_frontages or sid in used_businesses:
            continue
        used_frontages.add(key)
        used_businesses.add(sid)
        matches.append({"frontage_key": key,
                        "frontage_xz": frontage["sign_xz"], "source_id": sid,
                        "label": record["label"], "xz": record["xz"],
                        "distance_m": round(distance, 6)})
    matches.sort(key=lambda row: row["frontage_key"])
    unmatched = sorted(row["key"] for row in frontages if row["key"] not in used_frontages)
    return matches, unmatched


def font_for(draw, label):
    from PIL import ImageFont

    for size in range(57, 17, -2):
        font = ImageFont.truetype(str(FONT), size)
        bounds = draw.textbbox((0, 0), label, font=font)
        if bounds[2] - bounds[0] <= CELL_W - 46:
            return font
    return ImageFont.truetype(str(FONT), 18)


def bake_page(page, cells, out):
    from PIL import Image, ImageDraw

    image = Image.new("RGB", (PAGE_PX, PAGE_PX), (18, 25, 23))
    emission = Image.new("RGB", image.size, (0, 0, 0))
    draw, glow = ImageDraw.Draw(image), ImageDraw.Draw(emission)
    backs = [(33, 64, 53), (40, 53, 72), (91, 48, 47), (102, 76, 47)]
    for row in cells:
        slot = row["cell"]
        x, y = slot % COLS * CELL_W, slot // COLS * CELL_H
        draw.rectangle((x, y, x + CELL_W - 1, y + CELL_H - 1), fill=backs[slot % len(backs)])
        draw.rounded_rectangle((x + 12, y + 16, x + CELL_W - 13, y + CELL_H - 17),
                               radius=11, outline=(218, 199, 159), width=4)
        label = row["label"].upper()
        font = font_for(draw, label)
        bounds = draw.textbbox((0, 0), label, font=font)
        tx = x + (CELL_W - (bounds[2] - bounds[0])) // 2 - bounds[0]
        ty = y + (CELL_H - (bounds[3] - bounds[1])) // 2 - bounds[1]
        draw.text((tx, ty), label, font=font, fill=(244, 226, 190))
        glow.text((tx, ty), label, font=font, fill=(94, 77, 50))
    atlas = f"business_signs_{page:03d}.png"
    emissive = f"business_signs_{page:03d}_emissive.png"
    image.save(out / atlas, optimize=True)
    emission.save(out / emissive, optimize=True)
    return {"index": page, "atlas": atlas, "emissive": emissive,
            "size_px": [PAGE_PX, PAGE_PX], "atlas_sha256": digest(out / atlas),
            "emissive_sha256": digest(out / emissive)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--frontages", type=Path, required=True)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--max-m", type=float, default=25.0)
    parser.add_argument("--reuse-atlas", action="store_true",
                        help="Refresh only assignments in --out, retaining the verified pages and UVs.")
    args = parser.parse_args()
    if not 0 < args.max_m <= 25:
        parser.error("--max-m must be within (0,25]")
    inventory = json.loads(args.frontages.read_text())
    if inventory["builder_sha256"] != digest(ROOT / "game/world/world_builder.gd"):
        raise ValueError("Re-probe frontages with the current world builder")
    if inventory["search_sha256"] != digest(SEARCH) or inventory["catalog_sha256"] != digest(
            ROOT / "game/assets/v2/buildings/storefront_catalog.json"):
        raise ValueError("Re-probe frontages with the current search and storefront catalogs")
    frontages = sign_boards(inventory)
    records = real_businesses()
    matches, unmatched = assign(frontages, records, args.max_m)
    by_id = {row["source_id"]: row for row in records}
    reserved = "OSM way/45091932"  # Reedy Rides, 50 S Richardson St
    if reserved not in by_id:
        raise ValueError("Reedy Rides source ID absent from search index")
    selected = sorted({row["source_id"] for row in matches} | {reserved})
    if args.reuse_atlas:
        previous = json.loads((args.out / "business_signs.json").read_text())
        selected = sorted({row["source_id"] for row in previous["cells"]})
        if reserved not in selected or not set(selected) <= by_id.keys():
            raise ValueError("Atlas contains missing or retired business IDs")
        # Choose nearest pairs from the full inventory first. Leave a blank
        # board if its winning business has no lettering on the shipped pages.
        available = set(selected)
        unmatched = sorted(unmatched + [m["frontage_key"] for m in matches if m["source_id"] not in available])
        matches = [m for m in matches if m["source_id"] in available]
    args.out.mkdir(parents=True, exist_ok=True)
    cells = []
    for ordinal, sid in enumerate(selected):
        page, cell = divmod(ordinal, COLS * ROWS)
        cells.append({"page": page, "cell": cell,
                      "uv_offset": [cell % COLS / COLS, cell // COLS / ROWS],
                      "uv_scale": [1 / COLS, 1 / ROWS], **by_id[sid]})
    cell_by_id = {row["source_id"]: row for row in cells}
    for match in matches:
        match["page"] = cell_by_id[match["source_id"]]["page"]
        match["cell"] = cell_by_id[match["source_id"]]["cell"]
    page_count = math.ceil(len(cells) / (COLS * ROWS))
    if args.reuse_atlas:
        pages = previous["pages"]
        if cells != previous["cells"] or [p["index"] for p in pages] != list(range(page_count)):
            raise ValueError("Business labels, coordinates or atlas layout changed")
        for page in pages:
            stem = f"business_signs_{page['index']:03d}"
            if (page["atlas"], page["emissive"]) != (stem + ".png", stem + "_emissive.png"):
                raise ValueError("Unexpected atlas page names")
            for kind in ("atlas", "emissive"):
                if digest(args.out / page[kind]) != page[kind + "_sha256"]:
                    raise ValueError(f"Modified atlas asset: {page[kind]}")
    else:
        pages = [bake_page(page, [row for row in cells if row["page"] == page], args.out)
                 for page in range(page_count)]
    catalog = {"schema_version": 2, "max_distance_m": args.max_m,
               "source_sha256": {"search_index": digest(SEARCH), "restaurants": digest(RESTAURANTS),
                                  "frontages": board_digest(frontages), "generator": digest(Path(__file__))},
               "source_builder_sha256": inventory["builder_sha256"],
               "source_storefront_catalog_sha256": inventory["catalog_sha256"],
               "source_frontage_count": len(frontages), "candidate_business_count": len(records),
               "pages": pages, "cells": cells, "assignments": matches,
               "unmatched_frontage_keys": unmatched, "reserved_source_ids": [reserved]}
    # Release staging trees can hard-link the source catalog.
    tmp = args.out / "business_signs.json.tmp"
    tmp.write_text(json.dumps(catalog, indent=2, ensure_ascii=False) + "\n")
    tmp.replace(args.out / "business_signs.json")
    print(f"BUSINESS_SIGNS frontages={len(frontages)} matched={len(matches)} "
          f"unmatched={len(unmatched)} pages={len(pages)} records={len(records)}")


if __name__ == "__main__":
    main()
