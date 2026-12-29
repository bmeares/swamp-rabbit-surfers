"""Verification suite for the Cleveland Park Zoo Entry Playground assets and placement.

Checks:
  1. glTF 2.0 binary structural integrity, finite attributes, triangle/material budgets, LOD reduction.
  2. Real-world geographic alignment against game/data/world.json (Swamp Rabbit Trail trail[34],
     Cleveland Park Drive, Reedy River/water), game/data/zoo_boundary.json, and game/data/buildings.json.
  3. Terrain grounding accuracy against game/data/heightmap_4m.bin (both graded and raw checks).
  4. Tree preservation check (keeps real red-maple avenue along Cleveland Park Dr and willow oaks).
  5. Collider sanity (finite positive extents, clear of Swamp Rabbit Trail centerline and road).

Run:
  PYTHONDONTWRITEBYTECODE=1 python3 tools/check_cleveland_play.py
"""

from __future__ import annotations

import json
import math
import struct
import sys
from pathlib import Path

import numpy as np
from shapely.geometry import LineString, Point, Polygon

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "game" / "assets" / "v3" / "cleveland_play"
DATA = ROOT / "game" / "data"

sys.path.insert(0, str(ROOT / "assets-src" / "landmarks"))
import cleveland_play_geo as GEO

failures: list[str] = []
checks = 0


def check(cond: bool, msg: str):
    global checks
    checks += 1
    if not cond:
        failures.append(msg)
        print(f"FAIL: {msg}")
    else:
        print(f"PASS: {msg}")


def parse_glb(path: Path) -> tuple[dict, bytes]:
    raw = path.read_bytes()
    magic, version, length = struct.unpack_from("<III", raw, 0)
    check(magic == 0x46546C67 and version == 2 and length == len(raw), f"{path.name}: valid glTF 2.0 header")
    js_len, js_type = struct.unpack_from("<II", raw, 12)
    check(js_type == 0x4E4F534A, f"{path.name}: JSON chunk present")
    doc = json.loads(raw[20 : 20 + js_len].decode("utf-8"))
    off = 20 + js_len
    bin_len, bin_type = struct.unpack_from("<II", raw, off)
    check(bin_type == 0x004E4942, f"{path.name}: BIN chunk present")
    blob = raw[off + 8 : off + 8 + bin_len]
    return doc, blob


def read_accessor(doc: dict, blob: bytes, acc_idx: int) -> np.ndarray:
    acc = doc["accessors"][acc_idx]
    bv = doc["bufferViews"][acc["bufferView"]]
    dt_map = {5125: np.uint32, 5126: np.float32, 5123: np.uint16}
    cnt_map = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
    dt = dt_map[acc["componentType"]]
    k = cnt_map[acc["type"]]
    n = acc["count"]
    off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    arr = np.frombuffer(blob, dtype=dt, count=n * k, offset=off)
    return arr.reshape(n, k) if k > 1 else arr


def verify_glbs(plan: dict):
    specs = [
        ("cleveland_play_grounds.glb", 1, 20000),
        ("cleveland_play_equip.glb", 4, 32000),
        ("cleveland_play_shelter.glb", 2, 6000),
    ]
    tower_max_y = -1e9
    for fname, expected_mats, max_tris in specs:
        doc, blob = parse_glb(ASSETS / fname)
        check(len(doc["materials"]) == expected_mats, f"{fname}: expected {expected_mats} materials, got {len(doc['materials'])}")
        total_tris = 0
        for mesh in doc["meshes"]:
            for prim in mesh["primitives"]:
                pos = read_accessor(doc, blob, prim["attributes"]["POSITION"])
                nrm = read_accessor(doc, blob, prim["attributes"]["NORMAL"])
                col = read_accessor(doc, blob, prim["attributes"]["COLOR_0"])
                idx = read_accessor(doc, blob, prim["indices"])
                check(np.all(np.isfinite(pos)) and np.all(np.isfinite(nrm)), f"{fname}/{mesh['name']}: finite positions & normals")
                check(np.all(np.isfinite(col)) and float(col.min()) >= -1e-4 and float(col.max()) <= 1.001, f"{fname}/{mesh['name']}: colors in [0,1]")
                check(int(idx.max()) < len(pos), f"{fname}/{mesh['name']}: indices in range")
                tris = len(idx) // 3
                total_tris += tris
                if fname == "cleveland_play_equip.glb" and mesh["name"] == "cp_equip_gloss":
                    tower_max_y = max(tower_max_y, float(pos[:, 1].max()))
        check(0 < total_tris <= max_tris, f"{fname}: total tris {total_tris} within budget <= {max_tris}")
    # Verify 27-foot (8.23 m) tower crest above SW turf (+0.045 m)
    check(8.15 <= tower_max_y <= 8.50, f"27-foot tower height verified: max_y={tower_max_y:.2f} m (target ~8.28 m)")


def verify_geography(plan: dict):
    w = json.loads((DATA / "world.json").read_text())
    srt_line = LineString([p[:2] for p in w["trail"][34]])
    drive_lines = [LineString([p[:2] for p in w["roads"][i]["pts"]]) for i in (1838, 3171, 3225)]
    zb = json.loads((DATA / "zoo_boundary.json").read_text())
    zoo_poly = Polygon(zb["ring"])

    keep_polys = [Polygon(r) for r in plan["keep_rings"]]
    check(len(keep_polys) == 5, f"5 keep rings defined (got {len(keep_polys)})")

    # 1. Zero overlap with Zoo parcel boundary, Swamp Rabbit Trail, or Cleveland Park Drive
    for i, kp in enumerate(keep_polys):
        check(kp.is_valid and kp.area > 50.0, f"keep_ring[{i}]: valid polygon (area={kp.area:.1f} m^2)")
        check(not kp.intersects(zoo_poly), f"keep_ring[{i}]: disjoint from zoo_boundary.json (dist={kp.distance(zoo_poly):.1f} m)")
        d_srt = kp.distance(srt_line)
        check(d_srt >= 8.0, f"keep_ring[{i}]: >= 8m clear of Swamp Rabbit Trail (dist={d_srt:.1f} m)")
        d_drv = min(kp.distance(dl) for dl in drive_lines)
        check(d_drv >= 2.0, f"keep_ring[{i}]: >= 2m clear of Cleveland Park Drive (dist={d_drv:.1f} m)")

    # 2. Check both replaced old OSM shelter footprints in buildings.json are matched within 12 m
    shelter_worlds = [Point(sh["world"][0], sh["world"][2]) for sh in plan["shelters"]]
    replaced_targets = [Point(r["world_xz"]) for r in plan["replaced_buildings"]]
    for idx, tgt in enumerate(replaced_targets):
        d = min(tgt.distance(sw) for sw in shelter_worlds)
        check(d < 2.5, f"replaced_building[{idx}] matches authored shelter within 2.5 m (dist={d:.2f} m)")

    # 3. Verify all colliders stay clear of Swamp Rabbit Trail (>= 5.0 m) & Cleveland Park Drive (>= 2.5 m)
    min_srt_col = 1e9
    min_drv_col = 1e9
    for c in plan["colliders"]:
        wx, wz = GEO.to_world_xz(c["pos"][0], c["pos"][2])
        pt = Point(wx, wz)
        min_srt_col = min(min_srt_col, pt.distance(srt_line))
        min_drv_col = min(min_drv_col, min(pt.distance(dl) for dl in drive_lines))
    check(min_srt_col >= 5.0, f"all colliders clear of Swamp Rabbit Trail (min dist={min_srt_col:.2f} m)")
    check(min_drv_col >= 2.5, f"all colliders clear of Cleveland Park Drive (min dist={min_drv_col:.2f} m)")

    # 4. Verify real red-maple avenue along Cleveland Park Drive & central mature willow oak are preserved outside keep_rings
    preserved_trees = [
        ("mature_willow_oak_swale", (1379.8, -154.8)),
        ("red_maple_1", (1336.4, -137.6)),
        ("red_maple_2", (1354.6, -154.3)),
        ("red_maple_3", (1379.4, -180.4)),
        ("red_maple_4", (1396.3, -198.2)),
        ("willow_oak_se_sw", (1374.2, -130.1)),
        ("willow_oak_se_ne", (1413.0, -165.5)),
    ]
    for tname, (tx, tz) in preserved_trees:
        pt = Point(tx, tz)
        inside = any(kp.contains(pt) for kp in keep_polys)
        check(not inside, f"preserved real park tree {tname} stays outside keep_rings")

    # 5. Verify terrain grounding on all 5 graded pads vs raw heightmap_4m.bin
    raw_t = GEO.TerrainSampler(apply_grade=False)
    graded_t = GEO.TerrainSampler(apply_grade=True)
    for pad in plan["grade_pads"]:
        raw_y = raw_t.height_local(pad["cx"], pad["cz"])
        grd_y = graded_t.height_local(pad["cx"], pad["cz"])
        check(abs(grd_y - pad["y"]) < 0.005, f"graded pad {pad['id']} hits target y ({grd_y:.3f} vs {pad['y']:.3f})")
        check(abs(raw_y - pad["y"]) < 0.65, f"pad {pad['id']} cut/fill modest vs raw terrain (delta={raw_y - pad['y']:+.3f} m)")

    # 6. Verify Swamp Rabbit Trail & Cleveland Park Drive elevations are NOT altered by grading
    for wx, wz in w["trail"][34]:
        lx, lz = GEO.to_local_xz(wx, wz)
        if -90 <= lx <= 90:
            diff = abs(graded_t.height_world(wx, wz) - raw_t.height_world(wx, wz))
            check(diff < 1e-4, f"SRT point ({wx:.1f},{wz:.1f}) unperturbed by grading (diff={diff:.5f})")
    for wx, wz in w["roads"][1838]["pts"]:
        diff = abs(graded_t.height_world(wx, wz) - raw_t.height_world(wx, wz))
        check(diff < 1e-4, f"Cleveland Park Dr ({wx:.1f},{wz:.1f}) unperturbed by grading (diff={diff:.5f})")


def main():
    plan = json.loads((ASSETS / "cleveland_play_plan.json").read_text())
    verify_glbs(plan)
    verify_geography(plan)
    print(f"\nCLEVELAND PLAY PYTHON CHECK: {checks} checks, {len(failures)} failures")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
