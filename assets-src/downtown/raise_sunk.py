#!/usr/bin/env python3
"""Lift the houses of the City's massing that stood in the ground up to their eaves (West Washington Park and others).

The City drew some blocks on a lower sheet than the hill they stand on: 22 ft boxes whose base lies up to 8 m under the lawn, so
that only the roof looked out. Where less than one storey shows, the building goes up until its roof is as high as the county
survey says, or 2.6 m above the highest ground at its walls; never so far that daylight shows under it. Buildings with an authored
front are left alone. Changes the catalog and the two models of each building (their UV2 holds the ground line and the roof line in
world metres). Safe to run again: what is lifted carries "raised_m". Then bake the far city: tools/bake_downtown_far.gd.

  python3 assets-src/downtown/raise_sunk.py          list them
  python3 assets-src/downtown/raise_sunk.py --write
"""
import json, struct, sys
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
CATALOG = ROOT/"game/assets/v2/downtown/downtown_catalog.json"
STOREY, EAVES = 3.2, 2.6
LEFT_OUT = ("dt_m0055_p0153", "dt_p0311_p0454")     # never drawn (world_builder.gd, _dt_load)


def replace(path, data):
    part = path.with_suffix(path.suffix+".part")
    part.write_bytes(data)
    part.replace(path)              # never into the old file: many copies of the game share it by hard link


def relabel(path, grade, lift):
    data = bytearray(path.read_bytes())
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20+size])
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            if "TEXCOORD_1" not in prim["attributes"]:
                continue
            acc = doc["accessors"][prim["attributes"]["TEXCOORD_1"]]
            assert acc["componentType"] == 5126
            at = 28+size+doc["bufferViews"][acc["bufferView"]].get("byteOffset", 0)+acc.get("byteOffset", 0)
            uv = np.frombuffer(bytes(data[at:at+acc["count"]*8]), "<f4").reshape(-1, 2).copy()
            uv[:, 0] = grade
            uv[:, 1] += lift
            data[at:at+acc["count"]*8] = uv.astype("<f4").tobytes()
    replace(path, bytes(data))


def main():
    text = CATALOG.read_text()
    doc = json.loads(text)
    authored = (ROOT/"game/data/december_buildings.json").read_text()+(ROOT/"game/data/v3_hero_facades.json").read_text()
    n = 0
    for b in doc["buildings"]:
        if b["kind"] != "building" or b["under_landmark"] or "raised_m" in b or '"%s"' % b["slug"] in authored:
            continue
        low, high = b["terrain_under_footprint_y"]
        base, tall = b["position"][1], b["height_m"]
        shows = base+tall-(low+high)/2
        if shows >= STOREY or shows >= .72*tall or b["footprint_area_m2"] > 300 or b["slug"] in LEFT_OUT:   # a house, not a deck on a slope
            continue
        c, roof = b.get("county_match") or {}, high+EAVES
        if c.get("base_elev_m") and c.get("iou", 0) >= .3:
            roof = max(roof, c["base_elev_m"]-275.5+c["height_m"])
        lift = round(min(roof-base-tall, low-.3-base), 3)
        if lift < .4:
            continue
        n += 1
        print("%-18s up %4.1f m: %4.1f m of %4.1f looked out, now %4.1f" % (b["slug"], lift, shows, tall, shows+lift))
        if "--write" in sys.argv:
            b["raised_m"] = lift
            b["position"][1] = round(base+lift, 3)
            b["base_elev_m"] = round(b["base_elev_m"]+lift, 2)
            b["grade_y"] = round(min(max(base+lift, low), base+lift+.5*tall), 3)
            for key in ("path", "lod1"):
                relabel(ROOT/"game"/b[key].removeprefix("res://"), b["grade_y"], lift)
    if n and "--write" in sys.argv:
        indent = 1 if text.startswith("{\n ") else None
        replace(CATALOG, json.dumps(doc, indent=indent, separators=None if indent else ((",", ":") if '":"' in text[:400] or '":1' in text[:60] else (", ", ": "))).encode())
    print(n, "buildings")


if __name__ == "__main__":
    main()
